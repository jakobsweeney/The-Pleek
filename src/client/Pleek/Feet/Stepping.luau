--!strict
-- Stepping

--[=[
	Decides when and where the feet step.

	- Moving: all feet share one clock, the Gait. Each foot has its own turn on
	  it, so they can never drift out of step.
	- Standing: a foot stays planted until the body has moved or turned too far
	  away from it, then it steps back under the body. One foot at a time.
]=]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local PleekConfig = require(ReplicatedStorage.Configs.Pleek)

local Targets = require("./Targets")

export type Gait = {
	-- The clock, 0 to 1. One round is a step with every foot.
	Phase: number,
	IsMoving: boolean,
	-- The body's velocity, a little delayed. Keeps a foot in the air from jumping to
	-- the other side when the Pleek changes direction.
	Velocity: Vector3,
}

-- Timing. Seconds a foot is in the air; higher gives longer, slower steps.
local WALK_STEP_TIME = 0.7
local RUN_STEP_TIME = 0.55
local STANDING_STEP_TIME = 0.5
-- Studs per second. Two limits, so it cannot flicker between the two modes.
local START_SPEED = 1
local STOP_SPEED = 0.6

-- Reach. How much longer the steps may get above WalkSpeed.
local MAX_STRIDE = 1.15
-- How far in front a foot lands, compared to how far behind it lifts. Higher
-- kicks further forward.
local FRONT_SHARE = 0.7
-- Steps get shorter before the leg passes this share of its length. Legs softens
-- what is left.
local MAX_STRETCH = 0.98
-- A planted foot is dragged along beyond this many times its reach.
local MAX_DRAG = 1.25
-- Never shorter than this, in leg lengths.
local MIN_REACH = 0.2
local REACH_SMOOTHING = 4

-- Standing. How far a foot may be off, in leg lengths, and how far the body may
-- turn before a foot follows.
local STANDING_SLACK = 0.12
local MAX_TURN = math.rad(35)
-- A foot this many leg lengths away was left behind by a teleport.
local TELEPORT_DISTANCE = 2

-- Shape of a step. Above 1 the foot peels off slowly, then swings through.
local SWING_DELAY = 1.2
-- How much a foot in the air moves with the body, 0 to 1. Higher is calmer.
local SWING_CALM = 0.6
-- Below 1 the foot is highest early and comes down slowly.
local LIFT_EARLY = 0.9
-- Lowest step height, as a share of the full one, for small steps.
local MIN_LIFT = 0.4

-- Seconds a foot in the air takes to follow a change of direction.
local TURN_SMOOTHING = 0.1

-- Ankle. How much the foot tilts with a leg behind and in front of the body.
local HEEL_FOLLOW = 0.8
local TOE_FOLLOW = 0.15
-- How far the toes hang while the foot is up.
local TOE_DROP = math.rad(14)
-- Lower is softer, but too low makes the ankle lag behind and snap.
local ANKLE_SMOOTHING = 18

local Stepping = {}

local function smoothstep(alpha: number): number
	return alpha * alpha * (3 - 2 * alpha)
end

-- 0 on the ground, 1 at the top of a step.
local function getLift(progress: number): number
	return math.sin(progress ^ LIFT_EARLY * math.pi) ^ 2
end

local function getStepTime(speed: number): number
	if speed > PleekConfig.RunSpeed then
		-- The steps cannot get longer any more, only quicker.
		return RUN_STEP_TIME * PleekConfig.RunSpeed / speed
	end
	local run = (speed - PleekConfig.WalkSpeed) / (PleekConfig.RunSpeed - PleekConfig.WalkSpeed)
	return WALK_STEP_TIME + (RUN_STEP_TIME - WALK_STEP_TIME) * math.clamp(run, 0, 1)
end

-- How far behind the body a foot lifts.
local function getReach(foot: Targets.Foot, speed: number): number
	local stride = math.min(math.sqrt(speed / PleekConfig.WalkSpeed), MAX_STRIDE)
	return math.min(PleekConfig.StrideLength * foot.LegLength / 4 * stride, foot.MaxReach)
end

-- The higher the animation holds the hips, the less far the feet can reach.
local function updateMaxReach(foot: Targets.Foot, home: CFrame, dt: number)
	local height = foot.Hip.TransformedWorldCFrame.Position.Y - (home * foot.ToAnkle).Y
	local longest = foot.BoneLength * MAX_STRETCH
	local reach = math.max(math.sqrt(math.max(longest ^ 2 - height ^ 2, 0)), foot.LegLength * MIN_REACH)
	foot.MaxReach += (reach - foot.MaxReach) * (1 - math.exp(-REACH_SMOOTHING * dt))
end

-- Moves a foot position up or down onto the floor below it.
local function placeOnGround(pose: CFrame, floorY: number, reach: number, params: RaycastParams): CFrame
	local origin = Vector3.new(pose.X, floorY + reach, pose.Z)
	local hit = Workspace:Raycast(origin, Vector3.new(0, -2 * reach, 0), params)
	return if hit then pose + Vector3.new(0, hit.Position.Y - floorY, 0) else pose
end

local function startStep(foot: Targets.Foot, home: CFrame, rootCFrame: CFrame)
	foot.StepFrom = foot.Pose
	foot.StepOffset = rootCFrame:VectorToObjectSpace(foot.Pose.Position - home.Position)
	foot.StepTurn = home.Rotation:ToObjectSpace(foot.Pose.Rotation)
	foot.StepProgress = 0
end

-- Moves a foot that is in the air. "front" is where it lands, from under the body.
local function moveStep(
	foot: Targets.Foot,
	rootCFrame: CFrame,
	velocity: Vector3,
	front: Vector3,
	progress: number,
	secondsLeft: number,
	floorY: number,
	params: RaycastParams
)
	local home = rootCFrame * foot.Rest
	local landing =
		placeOnGround(home + velocity * secondsLeft + front, floorY, foot.LegLength * PleekConfig.FootReach, params)
	local swing = smoothstep(progress ^ SWING_DELAY)
	-- Turned relative to the body. Aiming at the landing itself makes the foot spin
	-- the other way round when the body turns far during one step.
	local rotation = home.Rotation * foot.StepTurn:Lerp(CFrame.identity, swing)
	local position = foot.StepFrom.Position:Lerp(landing.Position, swing)
	local pose = CFrame.new(position) * rotation

	-- Aiming at the landing spot alone swings the foot past it and back, like a
	-- kick. In the middle of the step it mostly travels along with the body.
	local offset = rootCFrame:VectorToWorldSpace(foot.StepOffset):Lerp(front, smoothstep(progress))
	local calm = home.Position + offset - pose.Position
	local share = SWING_CALM * math.sin(progress * math.pi) ^ 2

	local size = math.clamp(velocity.Magnitude / PleekConfig.WalkSpeed, MIN_LIFT, 1)
	local height = foot.LegLength * PleekConfig.StepHeight * size * getLift(progress)

	foot.Pose = pose + Vector3.new(calm.X * share, height, calm.Z * share)
	foot.StepProgress = if progress < 1 then progress else nil
end

-- Lets a planted foot slide or pivot only when the leg could not keep up, for
-- example in a sharp turn.
local function holdPlanted(foot: Targets.Foot, home: CFrame)
	local offset = (foot.Pose.Position - home.Position) * Vector3.new(1, 0, 1)
	local limit = foot.MaxReach * MAX_DRAG
	if offset.Magnitude > limit then
		foot.Pose -= offset.Unit * (offset.Magnitude - limit)
	end

	local _, turn = (foot.Pose.Rotation:Inverse() * home.Rotation):ToAxisAngle()
	if turn > MAX_TURN then
		local rotation = foot.Pose.Rotation:Lerp(home.Rotation, 1 - MAX_TURN / turn)
		foot.Pose = CFrame.new(foot.Pose.Position) * rotation
	end
end

-- How badly a planted foot needs a step while standing. 1 means "now".
local function getNeed(foot: Targets.Foot, home: CFrame): number
	local distance = (foot.Pose.Position - home.Position).Magnitude
	local _, turn = (foot.Pose.Rotation:Inverse() * home.Rotation):ToAxisAngle()
	return math.max(distance / (foot.LegLength * STANDING_SLACK), turn / MAX_TURN)
end

-- Tilts the foot with its leg. It only depends on where the foot is, so nothing
-- changes suddenly when the foot lifts or lands.
local function updateHeel(foot: Targets.Foot, rootCFrame: CFrame, dt: number)
	local behind = rootCFrame:PointToObjectSpace(foot.Pose.Position).Z - foot.Rest.Z
	local heel = math.atan2(behind, foot.LegLength) * (if behind > 0 then HEEL_FOLLOW else TOE_FOLLOW)
	if foot.StepProgress then
		heel += TOE_DROP * getLift(foot.StepProgress)
	end
	foot.Heel += (heel - foot.Heel) * (1 - math.exp(-ANKLE_SMOOTHING * dt))
end

local function updateMoving(
	gait: Gait,
	feet: { Targets.Foot },
	rootCFrame: CFrame,
	velocity: Vector3,
	floorY: number,
	params: RaycastParams,
	dt: number
)
	local speed = velocity.Magnitude
	-- One reach for all feet, so they share one rhythm.
	local reach = math.huge
	for _, foot in feet do
		reach = math.min(reach, getReach(foot, speed))
	end

	local stepTime = getStepTime(speed)
	local cycle = stepTime + reach * (1 + FRONT_SHARE) / speed
	local stepShare = stepTime / cycle
	gait.Phase = (gait.Phase + dt / cycle) % 1

	for index, foot in feet do
		local home = rootCFrame * foot.Rest
		local position = (gait.Phase + (index - 1) / #feet) % 1
		local progress = position / stepShare

		-- Only near the start of its turn, so no foot joins in halfway.
		if not foot.StepProgress and progress < 0.25 then
			startStep(foot, home, rootCFrame)
		end

		if foot.StepProgress then
			progress = math.clamp(progress, foot.StepProgress, 1)
			local secondsLeft = math.max(stepShare - position, 0) * cycle
			local heading = if gait.Velocity.Magnitude > 0.01 then gait.Velocity.Unit else velocity.Unit
			local front = heading * reach * FRONT_SHARE
			moveStep(foot, rootCFrame, gait.Velocity, front, progress, secondsLeft, floorY, params)
		else
			holdPlanted(foot, home)
		end
	end
end

local function updateStanding(
	feet: { Targets.Foot },
	rootCFrame: CFrame,
	velocity: Vector3,
	floorY: number,
	params: RaycastParams,
	dt: number
)
	local nextFoot: Targets.Foot? = nil
	local nextNeed = 1
	local isStepping = false

	for _, foot in feet do
		if foot.StepProgress then
			local progress = math.min(foot.StepProgress + dt / STANDING_STEP_TIME, 1)
			local secondsLeft = (1 - progress) * STANDING_STEP_TIME
			moveStep(foot, rootCFrame, velocity, Vector3.zero, progress, secondsLeft, floorY, params)
			isStepping = true
		else
			local need = getNeed(foot, rootCFrame * foot.Rest)
			if need >= nextNeed then
				nextFoot = foot
				nextNeed = need
			end
		end
	end

	if nextFoot and not isStepping then
		startStep(nextFoot, rootCFrame * nextFoot.Rest, rootCFrame)
	end
end

function Stepping.CreateGait(): Gait
	return { Phase = 0, IsMoving = false, Velocity = Vector3.zero }
end

--[=[
	Moves every foot for one frame.

	@param rootCFrame CFrame -- Where the body will be when this frame is drawn.
	@param velocity Vector3 -- Of the body, along the ground.
	@param floorY number -- Height of the floor the body stands on.
]=]
function Stepping.Update(
	gait: Gait,
	feet: { Targets.Foot },
	rootCFrame: CFrame,
	velocity: Vector3,
	floorY: number,
	params: RaycastParams,
	dt: number
)
	for _, foot in feet do
		local home = rootCFrame * foot.Rest
		updateMaxReach(foot, home, dt)
		if (foot.Pose.Position - home.Position).Magnitude > foot.LegLength * TELEPORT_DISTANCE then
			foot.Pose = home
			foot.StepProgress = nil
		end
	end

	gait.Velocity = gait.Velocity:Lerp(velocity, 1 - math.exp(-dt / TURN_SMOOTHING))
	local wasMoving = gait.IsMoving
	gait.IsMoving = velocity.Magnitude > (if wasMoving then STOP_SPEED else START_SPEED)
	if gait.IsMoving and not wasMoving then
		-- Set off with the first foot, or carry on with the one already stepping.
		gait.Phase = 0
		for index, foot in feet do
			if foot.StepProgress then
				gait.Phase = -(index - 1) / #feet % 1
			end
		end
	end

	if gait.IsMoving then
		updateMoving(gait, feet, rootCFrame, velocity, floorY, params, dt)
	else
		updateStanding(feet, rootCFrame, velocity, floorY, params, dt)
	end

	for _, foot in feet do
		updateHeel(foot, rootCFrame, dt)
	end
end

return table.freeze(Stepping)
