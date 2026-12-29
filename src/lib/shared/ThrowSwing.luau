--!strict
-- ThrowSwing

--[=[
	The movement of a survivor in the Pleek's hands during the wind-up and the
	throw. Clients show it. The server uses it to let go in the same place, or the
	survivor would jump at that moment.
]=]

-- How far a full wind-up pulls the survivor back, in studs, and tips them over. A
-- little to the side, so the Pleek can see past them.
local PULL_BACK = Vector3.new(0.6, 0.15, 0.7)
local PULL_TILT = math.rad(8)
-- Where the swing goes. The arms are nearly straight by then.
local THROW_FORWARD = Vector3.new(0, 0.5, -1)
local THROW_TILT = math.rad(25)
-- Even a quick throw first goes back this far, 1 being a full wind-up.
local MIN_PULL = 0.5
-- When the swing turns forward and when it ends; 1 is the moment of letting go. It
-- ends later, so that the hands are still fast when they let go.
local SWING_TURN = 0.35
local SWING_END = 1.4

local ThrowSwing = {}

local function smoothstep(x: number): number
	return x * x * (3 - 2 * x)
end

--[=[
	@param charge number -- How long the wind-up was, from 0 to 1.
	@return number -- How far back that pulls the survivor, from 0 to 1.
]=]
function ThrowSwing.GetPull(charge: number): number
	-- Fast at first, then slower, like pulling something heavy.
	return 1 - (1 - charge) ^ 2
end

--[=[
	@param rest CFrame -- Where the survivor is held, seen from the Pleek's root.
	@param pull number -- From GetPull.
	@param progress number -- 0 before the throw, 1 when the hands let go.
]=]
function ThrowSwing.Apply(rest: CFrame, pull: number, progress: number): CFrame
	local back = math.sin(math.min(progress / SWING_TURN, 1) * math.pi / 2)
	local fullPull = pull + (math.max(pull, MIN_PULL) - pull) * back
	local swing = smoothstep(math.clamp((progress - SWING_TURN) / (SWING_END - SWING_TURN), 0, 1))

	local offset = (PULL_BACK * fullPull):Lerp(THROW_FORWARD, swing)
	local tilt = -PULL_TILT * fullPull * (1 - swing) + THROW_TILT * swing
	return CFrame.new(offset) * rest * CFrame.Angles(tilt, 0, 0)
end

return table.freeze(ThrowSwing)
