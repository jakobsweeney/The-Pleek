--!strict
-- Game Server

local TIMEOUT = 10

local ServerStorage = game:GetService("ServerStorage")

local Scene = ServerStorage.Scene

local function SafeRequire(moduleScript: ModuleScript): ()
	local timeoutThread = task.delay(TIMEOUT, function()
		warn(`"{moduleScript.Name}" require timed out`)
	end);
	(require :: any)(moduleScript)
	task.cancel(timeoutThread)
end

local function Bootstrap(): ()
	for _, v in Scene:GetDescendants() do
		if v:IsA("ModuleScript") then
			SafeRequire(v)
		end
	end

	workspace:SetAttribute("ServerStarted", true)
end

local function Startup(): ()
	Bootstrap()
end

local function OnFail(err: string): ()
	warn("Failed to start server:", err)
end

xpcall(Startup, OnFail)
