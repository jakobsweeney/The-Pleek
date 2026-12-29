--!strict
-- Handheld

--[=[
	Makes the view of a survivor look filmed with a camcorder in someone's hand. It
	never holds quite still, bobs with every step, trails behind when they look
	around and swings a little too far. Players who asked Roblox for less motion get
	none of it.
]=]

local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local RoundConfig = require(ReplicatedStorage.Configs.Round)
local SurvivorConfig = require(ReplicatedStorage.Configs.Survivor)

local Look = require(ReplicatedStorage.Scene.Core.Player.Look)

export type Handheld = {
	Time: number,
	-- Where they looked a frame ago, in radians.
	Yaw: number,
	Pitch: number,
	-- How far the camera is behind: pitch, yaw and roll in radians.
	Lag: Vector3,
	LagSpeed: Vector3,
	-- Grows by pi with every step.
	Stride: number,
	-- 0 is standing still and 1 is running.
	Pace: number,
	-- Follows the real velocity slowly, to notice starts and stops.
	SlowVelocity: Vector3,
}

-- A slow frame must not make the spring explode.
local MAX_STEP = 1 / 30

-- The hand that is never still: changes per second, and the angle.
local DRIFT_SPEED, DRIFT_ANGLE = 0.4, math.rad(1.8)
local SWAY_SPEED, SWAY_ANGLE = 1.4, math.rad(0.8)
local TREMBLE_SPEED, TREMBLE_ANGLE = 7, math.rad(0.2)
-- How much stronger that gets while running.
local RUN_SHARE = 0.8

-- Steps: studs per step, the angles for pitch, yaw and roll, and studs.
local STEP_LENGTH = 7.5
local STEP_ANGLES = Vector3.new(0.7, 0.7, 0.9) * math.rad(1)
local STEP_SIDE, STEP_HEIGHT = 0.05, 0.06
-- How different one step is from the next.
local STEP_CHANGE = 0.8
local PACE_SMOOTHING = 6

-- Looking around: the share of a turn it stays behind, and the spring that catches up.
local LAG_SHARE = 0.25
local LAG_ROLL = 0.1
local LAG_STIFFNESS = 90
local LAG_DAMPING = 9
local MAX_LAG = math.rad(5)

-- Tips when they start, stop or change direction.
local LEAN_ANGLE = math.rad(2)
local LEAN_SMOOTHING = 5

local Handheld = {}

function Handheld.Create(look: Look.Look): Handheld
	return {
		Time = 0,
		Yaw = look.Yaw,
		Pitch = look.Pitch,
		Lag = Vector3.zero,
		LagSpeed = Vector3.zero,
		Stride = 0,
		Pace = 0,
		SlowVelocity = Vector3.zero,
	}
end

-- Smooth and random, for pitch, yaw and roll.
local function wander(time: number, seed: number): Vector3
	return Vector3.new(math.noise(time, seed), math.noise(time, seed + 10), math.noise(time, seed + 20))
end

local function updateLag(handheld: Handheld, look: Look.Look, dt: number)
	-- Yaw jumps from a full turn to 0.
	local yawTurn = (look.Yaw - handheld.Yaw + math.pi) % (2 * math.pi) - math.pi
	local pitchTurn = look.Pitch - handheld.Pitch
	handheld.Yaw = look.Yaw
	handheld.Pitch = look.Pitch

	local step = math.min(dt, MAX_STEP)
	local lag = handheld.Lag - Vector3.new(pitchTurn * LAG_SHARE, yawTurn * LAG_SHARE, -yawTurn * LAG_ROLL)
	handheld.LagSpeed += (lag * -LAG_STIFFNESS - handheld.LagSpeed * LAG_DAMPING) * step
	lag += handheld.LagSpeed * step
	if lag.Magnitude > MAX_LAG then
		lag = lag.Unit * MAX_LAG
	end
	handheld.Lag = lag
end

--[=[
	Call this every frame, after Look.

	@param velocity Vector3 -- Of the body, in studs per second.
	@param isWalking boolean -- False in the air and while lying down: no steps then.
	@return CFrame -- To put on top of the camera.
]=]
function Handheld.Update(
	handheld: Handheld,
	look: Look.Look,
	velocity: Vector3,
	isWalking: boolean,
	dt: number
): CFrame
	updateLag(handheld, look, dt)

	local flat = Vector3.new(velocity.X, 0, velocity.Z)
	local wantedPace = if isWalking then math.min(flat.Magnitude / RoundConfig.SurvivorSpeed, 1.2) else 0
	handheld.Pace += (wantedPace - handheld.Pace) * (1 - math.exp(-PACE_SMOOTHING * dt))
	if isWalking then
		handheld.Stride += flat.Magnitude * dt / STEP_LENGTH * math.pi
	end
	handheld.Time += dt
	handheld.SlowVelocity = handheld.SlowVelocity:Lerp(flat, 1 - math.exp(-LEAN_SMOOTHING * dt))
	if GuiService.ReducedMotionEnabled then
		return CFrame.identity
	end

	local time = handheld.Time
	local pace = handheld.Pace
	local hand = wander(time * DRIFT_SPEED, 0.5) * DRIFT_ANGLE
		+ wander(time * SWAY_SPEED, 40.5) * SWAY_ANGLE
		+ wander(time * TREMBLE_SPEED, 80.5) * TREMBLE_ANGLE
	hand *= 1 + pace * RUN_SHARE

	-- Down and up with every step, and from side to side with every two.
	local stride = handheld.Stride
	local weight = pace * (1 + math.noise(stride / math.pi, 120.5) * STEP_CHANGE)
	local side, bounce = math.sin(stride) * weight, math.cos(stride * 2) * weight
	local steps = Vector3.new(bounce, side, -side) * STEP_ANGLES

	local push = CFrame.fromOrientation(0, look.Yaw, 0):VectorToObjectSpace(flat - handheld.SlowVelocity)
	local lean = Vector3.new(-push.Z, 0, -push.X) / RoundConfig.SurvivorSpeed * LEAN_ANGLE

	local strength = SurvivorConfig.HandheldStrength
	local turn = (hand + steps + handheld.Lag + lean) * strength
	return CFrame.new(side * STEP_SIDE * strength, bounce * STEP_HEIGHT * strength, 0)
		* CFrame.Angles(turn.X, turn.Y, turn.Z)
end

return table.freeze(Handheld)
