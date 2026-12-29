--!strict
-- Pleek
-- Tuning for the player-controlled monster.

export type AnimationName = "Locomotion" | "Idle" | "Walk" | "Attack" | "Dance"

-- Roblox animation asset IDs. 0 means "not uploaded yet" and is skipped.
local Animations: { [AnimationName]: number } = {
	-- The published animation graph that blends idle and walk by itself.
	Locomotion = 100043474655675,
	-- Separate clips, used when Locomotion is 0 or the graph does not work.
	Idle = 119846033537635,
	Walk = 117800128410647,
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

	-- Studs per second. Survivors run at SurvivorSpeed in Configs.Round. The Pleek
	-- starts the round at StartSpeed and reaches MaxSpeed just before it is enraged,
	-- slowly at first and then faster and faster. EnragedSpeed is for the last
	-- seconds; how many is RageLength in Configs.Round.
	StartSpeed = 25,
	MaxSpeed = 32,
	EnragedSpeed = 40,
	-- How uneven that speeding up is. Near 0 it is steady, higher leaves more of it
	-- for the end.
	SpeedCurve = 3,
	-- Not a real speed limit: the pace the legs count as walking. Above it they
	-- change to running, up to RunSpeed.
	WalkSpeed = 12,
	RunSpeed = 26,
	-- Seconds to reach full speed and to come to a stop. Higher feels heavier.
	StartTime = 1.1,
	StopTime = 0.7,

	-- The player who controls the Pleek sees through its eyes, with its hands in
	-- view. false gives the normal camera, for looking at the Pleek itself.
	FirstPerson = true,
	-- How much that view shows, in degrees from top to bottom. Roblox uses 70.
	FieldOfView = 85,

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
	-- Raise it if the legs move too fast. Above 2 the feet cannot reach.
	StrideLength = 1.8,
	-- How far the body sinks onto each foot. Lower it if the arms
	-- touch the ground.
	MaxCrouch = 0.06,
	-- Distance between the feet. 1 = as wide as the rig stands, 0 = in one line.
	StanceWidth = 0.9,
	-- How high a foot lifts during a step.
	StepHeight = 0.17,
	-- How far above or below the body a foot may find ground.
	FootReach = 0.4,
	HipsBone = "Hips",
	-- IKControls in the rig, one per leg. Feet/Targets gives them their targets.
	LegControls = { "IK_Leg_L", "IK_Leg_R" },
	-- false: Feet/Legs works out the leg angles. true: the rig's IKControls do, but
	-- they choose which way the knees and ankles bend by themselves.
	UseIKControls = false,

	-- Grabbing. Range in studs, times in seconds.
	GrabRange = 14,
	-- 1 = only straight ahead, 0 = the whole front half.
	GrabMinFacing = 0.3,
	-- Between the click and the hands closing.
	GrabWindup = 0.25,
	-- How long it takes to pull a survivor into the hands.
	PullInTime = 0.18,
	GrabCooldown = 1.2,
	-- How long a thrown survivor stays limp after the first hit.
	LandedTime = 1,
	-- How long the shield lasts after getting up from a throw or slipping free.
	ShieldTime = 5,
	-- A survivor who is not thrown by then slips free.
	MaxHoldTime = 8,
	-- Where a survivor is held, in studs from the Pleek's chest.
	HoldOffset = Vector3.new(0, -1.6, -4.9),

	-- Throwing. Speeds in studs per second. A quick click throws at the lowest
	-- speed, holding the button for ThrowChargeTime at the highest.
	ThrowChargeTime = 1,
	-- From letting go of the button to letting go of the survivor.
	ThrowReleaseTime = 0.2,
	ThrowMinSpeed = 45,
	ThrowMaxSpeed = 110,
	-- Degrees upwards.
	ThrowLift = 12,
	-- How many throws it takes to kill, for normal throws and for charged ones.
	-- Damage from throws does not heal, or slow Pleeks would need one more.
	ThrowsToKill = 3,
	ChargedThrowsToKill = 2,
	-- The wind-up that counts as charged, from 0 to 1. A little below full, because
	-- the timing over the internet is never exact.
	ChargedFrom = 0.9,

	-- Suppression: silent, dark and with the lights of the map off while the key is
	-- held. It ends by itself after SuppressionMaxTime or when the Pleek attacks; then
	-- the cooldown starts. Times in seconds.
	SuppressionMaxTime = 15,
	SuppressionCooldown = 20,
	SuppressionFadeTime = 0.5,

	Animations = table.freeze(Animations),
}

return table.freeze(Pleek)