--!strict
-- Look

--[=[
	Turns the mouse, a gamepad stick or a finger into the direction a
	player in first person looks in.

	It keeps that direction itself and never reads the camera, so another camera
	script cannot make the view spin.
]=]

local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Maid = require(ReplicatedStorage.Util.Maid)

export type Look = {
	-- Radians.
	Yaw: number,
	Pitch: number,
	-- Finger movement since the last frame, in pixels.
	Swipe: Vector2,
	Stick: Vector2,
	Maid: Maid.Maid,
}

-- Radians per pixel, and per second for a stick that is pushed all the way.
-- The player's own mouse sensitivity comes on top.
local MOUSE_SPEED = math.rad(0.5)
local TOUCH_SPEED = math.rad(0.7)
local STICK_SPEED = math.rad(200)
-- Up and down, compared to sideways.
local VERTICAL_SHARE = 0.77
-- A stick at rest is never exactly in the middle.
local STICK_DEADZONE = 0.15
local MAX_PITCH = math.rad(80)

local isPaused = false

local Look = {}

--[=[
	@param yaw number -- The direction to start in, in radians.
]=]
function Look.Create(yaw: number): Look
	local look: Look = {
		Yaw = yaw,
		Pitch = 0,
		Swipe = Vector2.zero,
		Stick = Vector2.zero,
		Maid = Maid.new(),
	}

	look.Maid:Add(UserInputService.InputChanged:Connect(function(input: InputObject, isProcessed: boolean)
		if input.KeyCode == Enum.KeyCode.Thumbstick2 then
			look.Stick = Vector2.new(input.Position.X, input.Position.Y)
		elseif input.UserInputType == Enum.UserInputType.Touch and not isProcessed then
			look.Swipe += Vector2.new(input.Delta.X, input.Delta.Y)
		end
	end))
	look.Maid:Add(function()
		UserInputService.MouseBehavior = Enum.MouseBehavior.Default
	end)
	return look
end

--[=[
	Keeps the view where it is while something else uses the mouse, which stays locked.
]=]
function Look.SetPaused(paused: boolean)
	isPaused = paused
end

--[=[
	Call this every frame, last, because it also locks the mouse for the next one.
]=]
function Look.Update(look: Look, dt: number): CFrame
	if GuiService.MenuIsOpen then
		UserInputService.MouseBehavior = Enum.MouseBehavior.Default
	else
		local turn = UserInputService:GetMouseDelta() * MOUSE_SPEED + look.Swipe * TOUCH_SPEED
		if look.Stick.Magnitude > STICK_DEADZONE then
			-- Up is positive on a stick and negative on a mouse.
			turn += look.Stick * Vector2.new(1, -1) * STICK_SPEED * dt
		end
		if isPaused then
			turn = Vector2.zero
		end
		look.Yaw = (look.Yaw - turn.X) % (2 * math.pi)
		look.Pitch = math.clamp(look.Pitch - turn.Y * VERTICAL_SHARE, -MAX_PITCH, MAX_PITCH)
		UserInputService.MouseBehavior = Enum.MouseBehavior.LockCenter
	end
	look.Swipe = Vector2.zero
	return CFrame.fromOrientation(look.Pitch, look.Yaw, 0)
end

function Look.Destroy(look: Look)
	look.Maid:DoCleaning()
end

return table.freeze(Look)
