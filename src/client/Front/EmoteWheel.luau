--!strict
-- EmoteWheel

--[=[
	The wheel survivors pick an emote from. Hold the key, point at one with the mouse
	or the right stick, and let go. Letting go in the middle picks nothing. On a touch
	screen the button opens it, and a tap picks.

	The view does not turn along while the wheel is open.
]=]

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Scene = ReplicatedStorage.Scene

local EmoteConfig = require(ReplicatedStorage.Configs.Emotes)
local Maid = require(ReplicatedStorage.Util.Maid)
local Keybind = require(Scene.Core.Keybind)
local Look = require(Scene.Core.Player.Look)
local Emotes = require(Scene.Survivor.Emotes)

-- Pixels, on a screen that is at least FULL_HEIGHT high. Smaller ones scale it down.
local RADIUS = 150
local BUTTON_SIZE = 96
local FULL_HEIGHT = 480
-- Mouse movement in pixels before it points at something, and the most that counts.
-- A lower maximum makes it quicker to change to another one.
local MIN_POINT = 25
local MAX_POINT = 80
-- The same for a stick, which goes up to 1.
local STICK_MIN = 0.5

local COLOR = Color3.new(0, 0, 0)
local PICKED_COLOR = Color3.fromRGB(150, 25, 20)
local TRANSPARENCY = 0.4
local PICKED_TRANSPARENCY = 0.1

local screen = Instance.new("ScreenGui")
screen.Name = "EmoteWheel"
screen.ResetOnSpawn = false
screen.IgnoreGuiInset = true
screen.DisplayOrder = 10
screen.Enabled = false

local wheel = Instance.new("Frame")
wheel.Name = "Wheel"
wheel.AnchorPoint = Vector2.new(0.5, 0.5)
wheel.Position = UDim2.fromScale(0.5, 0.5)
wheel.Size = UDim2.fromOffset(2 * RADIUS, 2 * RADIUS)
wheel.BackgroundTransparency = 1
wheel.Parent = screen

local scale = Instance.new("UIScale")
scale.Parent = wheel

local label = Instance.new("TextLabel")
label.Name = "Hint"
label.AnchorPoint = Vector2.new(0.5, 0.5)
label.Position = UDim2.fromScale(0.5, 0.5)
label.Size = UDim2.fromOffset(RADIUS, 40)
label.BackgroundTransparency = 1
label.Font = Enum.Font.SpecialElite
label.TextSize = 22
label.TextColor3 = Color3.new(1, 1, 1)
label.TextStrokeTransparency = 0.5
label.Parent = wheel

local buttons: { TextButton } = {}
-- While the wheel is open.
local maid = Maid.new()
local picked: number? = nil
local pointer = Vector2.zero
local stick = Vector2.zero

local function isTouch(): boolean
	return UserInputService.PreferredInput == Enum.PreferredInput.Touch
end

-- Not that of the ScreenGui, which may have no size while it is hidden.
local function getScreenSize(): Vector2
	local camera = Workspace.CurrentCamera
	return if camera then camera.ViewportSize else Vector2.new(FULL_HEIGHT, FULL_HEIGHT)
end

local function close()
	screen.Enabled = false
	maid:DoCleaning()
end

local function choose(index: number?)
	close()
	local emote = if index then EmoteConfig[index] else nil
	if emote then
		Emotes.Play(emote)
	end
end

-- Clockwise from the top, with y down like on the screen.
local function getIndex(direction: Vector2): number
	local count = #EmoteConfig
	local turn = math.atan2(direction.X, -direction.Y) / (2 * math.pi)
	return math.round(turn * count) % count + 1
end

local function readPointer(): number?
	if stick.Magnitude > STICK_MIN then
		return getIndex(stick)
	end
	if isTouch() then
		return nil
	end
	if UserInputService.MouseBehavior == Enum.MouseBehavior.LockCenter then
		pointer += UserInputService:GetMouseDelta()
		if pointer.Magnitude > MAX_POINT then
			pointer = pointer.Unit * MAX_POINT
		end
	else
		-- The mouse is free in the lobby.
		pointer = UserInputService:GetMouseLocation() - getScreenSize() / 2
	end
	return if pointer.Magnitude > MIN_POINT then getIndex(pointer) else nil
end

local function update()
	if not Emotes.AreAvailable() or GuiService.MenuIsOpen then
		close()
		return
	end
	picked = readPointer()
	for index, button in buttons do
		local isPicked = index == picked
		button.BackgroundColor3 = if isPicked then PICKED_COLOR else COLOR
		button.BackgroundTransparency = if isPicked then PICKED_TRANSPARENCY else TRANSPARENCY
	end
	label.Text = if Emotes.CanPlay() then "Emotes" else "Stand still"
end

local function open()
	if screen.Enabled then
		-- The touch button closes it again.
		close()
		return
	end
	if not Emotes.AreAvailable() then
		return
	end
	picked = nil
	pointer = Vector2.zero
	stick = Vector2.zero
	scale.Scale = math.min(getScreenSize().Y / FULL_HEIGHT, 1)
	Look.SetPaused(true)
	maid:Add(function()
		Look.SetPaused(false)
	end)
	maid:Add(UserInputService.InputChanged:Connect(function(input: InputObject)
		if input.KeyCode == Enum.KeyCode.Thumbstick2 then
			-- Up is positive on a stick.
			stick = Vector2.new(input.Position.X, -input.Position.Y)
		end
	end))
	maid:Add(RunService.PreRender:Connect(update))
	screen.Enabled = true
	-- Closes it again when the menu is open.
	update()
end

local function release()
	if screen.Enabled and not isTouch() then
		choose(picked)
	end
end

for index, emote in EmoteConfig do
	local angle = (index - 1) / #EmoteConfig * 2 * math.pi
	local button = Instance.new("TextButton")
	button.Name = emote.Name
	button.AnchorPoint = Vector2.new(0.5, 0.5)
	button.Position = UDim2.new(0.5, math.sin(angle) * RADIUS, 0.5, -math.cos(angle) * RADIUS)
	button.Size = UDim2.fromOffset(BUTTON_SIZE, BUTTON_SIZE)
	button.AutoButtonColor = false
	button.Font = Enum.Font.SpecialElite
	button.TextSize = 20
	button.TextColor3 = Color3.new(1, 1, 1)
	button.Text = emote.Name

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(1, 0)
	corner.Parent = button

	button.Activated:Connect(function()
		choose(index)
	end)
	button.Parent = wheel
	buttons[index] = button
end

screen.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
Keybind.Bind("Emote", { Start = open, Stop = release })

return nil
