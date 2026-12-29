--!strict
-- Pleek
-- Tuning for the player-controlled monster.

export type AnimationName = "Locomotion" | "Idle" | "Walk" | "Attack" | "Dance"

-- Roblox animation asset IDs. 0 means "not uploaded yet" and is skipped.
local Animations: { [AnimationName]: number } = {
	-- The published animation graph that blends idle and walk by itself.
	Locomotion = 134776362764152,
	-- Separate clips, used when Locomotion is 0 or the graph does not work.
	Idle = 70844601256897,
	Walk = 132870704646932,
	Attack = 0,
	Dance = 0,
}

local Pleek = {
	-- Path under ServerStorage.Content.Prefabs
	PrefabPath = { "Characters", "Pleek" },

	-- Studs. nil keeps the size the model was imported at.
	Height = nil :: number?,
	-- Degrees. Change this if the Pleek walks sideways or backwards.
	YawOffset = 0,
	-- Collision box that has to fit through doors and corridors.
	RootSize = Vector3.new(3, 3, 3),

	-- Studs per second. Survivors run at 16. The Pleek starts the round at
	-- WalkSpeed and reaches MaxSpeed when it ends.
	WalkSpeed = 10,
	MaxSpeed = 20,
	-- Seconds to reach full speed and to come to a stop. Higher feels heavier.
	StartTime = 1.1,
	StopTime = 0.7,

	-- Name of the graph parameter that blends from idle to walk.
	SpeedParameter = "Velocity",
	-- What the graph expects at full walking speed; 0 is standing still. Anything
	-- above it exaggerates the walk until the body folds over.
	SpeedParameterMax = 1,
	-- Without a graph: speed at which the walk animation plays at normal rate.
	-- Raise it if the feet move too fast for the ground, lower it if they slide.
	WalkAnimationSpeed = 10,

	-- Procedural legs, measured in leg lengths.
	-- Distance covered by one full cycle (a step with each foot) at WalkSpeed.
	-- Raise it if the legs move too fast. Much longer needs a higher MaxCrouch,
	-- or the feet cannot reach.
	StrideLength = 1.2,
	-- How far the body may sink to let the feet reach. Lower it if the arms
	-- touch the ground.
	MaxCrouch = 0.06,
	-- Distance between the feet. 1 = as wide as the rig stands, 0 = in one line.
	StanceWidth = 0.9,
	-- How high a foot lifts during a step.
	StepHeight = 0.17,
	-- How far above or below the body a foot may find ground.
	FootReach = 0.4,
	HipsBone = "Hips",
	-- IKControls in the rig, one per leg. The Feet module moves their targets.
	LegControls = { "IK_Leg_L", "IK_Leg_R" },

	AttackDamage = 50,
	AttackRange = 9,
	-- Seconds between the click and the hit landing.
	AttackWindup = 0.35,
	AttackCooldown = 1.2,
	-- 1 = only straight ahead, 0 = the whole front half.
	AttackMinFacing = 0.3,

	Animations = table.freeze(Animations),
}

return table.freeze(Pleek)