--!strict
-- Flinch

--[=[
	Lets the view of a survivor react to what happens to their own body: getting hurt
	and landing after a fall. Doors and the steps of the Pleek knock the view
	themselves, and so does the dive.
]=]

local ViewShake = require("./ViewShake")

export type Flinch = {
	Health: number,
	-- The highest speed of the fall that is going on, in studs per second.
	FallSpeed: number,
}

-- Knocks: pitch, height and roll per second. The roll goes to a random side.
local HURT_KNOCK = Vector3.new(-2, -1.5, 0)
local HURT_ROLL = 3
local HURT_SHAKE = 1
-- Health. Less than this is not worth a flinch.
local MIN_DAMAGE = 1

-- For a fall of HARD_FALL studs per second. A normal jump is a little softer.
local LAND_KNOCK = Vector3.new(-2, -3.5, 0.7)
local LAND_SHAKE = 0.5
local HARD_FALL = 60
local MIN_FALL = 15
local MAX_LANDING = 1.5

local Flinch = {}

function Flinch.Create(humanoid: Humanoid): Flinch
	return { Health = humanoid.Health, FallSpeed = 0 }
end

--[=[
	Call this every frame.

	@param isLimp boolean -- Diving, carried or thrown. A fall does not count then.
]=]
function Flinch.Update(flinch: Flinch, humanoid: Humanoid, velocity: Vector3, isLimp: boolean)
	if flinch.Health - humanoid.Health > MIN_DAMAGE then
		local side = if math.random() < 0.5 then -1 else 1
		ViewShake.Knock(HURT_KNOCK + Vector3.new(0, 0, HURT_ROLL * side), HURT_SHAKE)
	end
	flinch.Health = humanoid.Health

	if isLimp then
		flinch.FallSpeed = 0
	elseif humanoid.FloorMaterial == Enum.Material.Air then
		flinch.FallSpeed = math.max(flinch.FallSpeed, -velocity.Y)
	else
		if flinch.FallSpeed > MIN_FALL then
			local hardness = math.min(flinch.FallSpeed / HARD_FALL, MAX_LANDING)
			ViewShake.Knock(LAND_KNOCK * hardness, LAND_SHAKE * hardness)
		end
		flinch.FallSpeed = 0
	end
end

return table.freeze(Flinch)
