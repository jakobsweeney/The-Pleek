--!strict
-- Game Client

local TIMEOUT = 10

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local GuiService = game:GetService("GuiService")

local Content = ReplicatedStorage.Content
local Gui = Content.UI.GameGui

local Scene = ReplicatedStorage.Scene

local Player = Players.LocalPlayer
local PlayerGui = Player:WaitForChild("PlayerGui", 180) :: PlayerGui
Gui.Parent = PlayerGui

local function GetMemoryUsage(): number
	return gcinfo()
end

local function SafeRequire(moduleScript: ModuleScript): ()
	local moduleName = moduleScript:GetFullName()

	local start = os.clock()
	local memoryBefore = GetMemoryUsage()

	debug.setmemorycategory(`ClientModule:{moduleName}`)

	local timeoutThread = task.delay(TIMEOUT, function()
		warn(`"{moduleName}" require timed out`)
	end)

	local success, result = pcall(require, moduleScript)

	task.cancel(timeoutThread)

	local elapsed = (os.clock() - start) * 1000
	local memoryAfter = GetMemoryUsage()
	local memoryDelta = memoryAfter - memoryBefore

	debug.resetmemorycategory()

	if success then
		print(
			string.format(
				"[CLIENT] Loaded `%s` in %.2f ms | Lua memory: %+0.2f KB (%+0.2f MB)",
				moduleName,
				elapsed,
				memoryDelta,
				memoryDelta / 1024
			)
		)
	else
		warn(
			string.format(
				"[CLIENT] Failed to load `%s` in %.2f ms | Lua memory: %+0.2f KB (%+0.2f MB): %s",
				moduleName,
				elapsed,
				memoryDelta,
				memoryDelta / 1024,
				tostring(result)
			)
		)
	end
end

local function Bootstrap(): ()
	local modules = {}

	for _, descendant in Scene:GetDescendants() do
		if descendant:IsA("ModuleScript") then
			table.insert(modules, descendant)
		end
	end

	table.sort(modules, function(a, b)
		return a:GetFullName() < b:GetFullName()
	end)

	print(string.format("[CLIENT] Bootstrapping %d modules...", #modules))

	local bootstrapMemoryBefore = GetMemoryUsage()
	local bootstrapStart = os.clock()

	for _, moduleScript in modules do
		SafeRequire(moduleScript)
	end

	local bootstrapElapsed = os.clock() - bootstrapStart
	local bootstrapMemoryAfter = GetMemoryUsage()
	local bootstrapMemoryDelta = bootstrapMemoryAfter - bootstrapMemoryBefore

	print(
		string.format(
			"[CLIENT] Bootstrap complete in %.2f ms | Lua memory: %+0.2f KB (%+0.2f MB)",
			bootstrapElapsed * 1000,
			bootstrapMemoryDelta,
			bootstrapMemoryDelta / 1024
		)
	)
end

local function Startup(): ()
	Gui.Parent = PlayerGui :: any
	Bootstrap()
end

local function OnFail(err: string): ()
	warn("Failed to start client:", err)
end

-- Wait for server to start
if not workspace:GetAttribute("ServerStarted") then
	local timeoutThread = task.delay(TIMEOUT, function()
		warn("Server load timeout")
	end)

	workspace:GetAttributeChangedSignal("ServerStarted"):Wait()

	task.cancel(timeoutThread)
end

GuiService.AutoSelectGuiEnabled = false
-- Optional: without it, Roblox uses its default gamepad selection box.
local gamepadSelection = Gui:FindFirstChild("GamepadSelection")
if gamepadSelection and gamepadSelection:IsA("GuiObject") then
	PlayerGui.SelectionImageObject = gamepadSelection
end

xpcall(Startup, OnFail)
