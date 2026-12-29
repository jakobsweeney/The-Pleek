--!strict
-- Hands

--[=[
	Bends the Pleek's arms: up in front of the camera for the player who controls
	it, and around a survivor it carries for everyone.

	It moves the real arms, but only on this screen. Without a survivor, other
	players see the arms move with the animation.
]=]

local Targets = require("../Feet/Targets")

type Arm = {
	-- -1 for the left arm, 1 for the right one.
	Side: number,
	Roll: number,
	Upper: Bone,
	Fore: Bone,
	-- Second half of the forearm. It stays straight.
	Middle: Bone,
	Hand: Bone,

	-- In the resting rig, relative to the root: how the bones are turned and which
	-- way they point.
	UpperRest: CFrame,
	ForeRest: CFrame,
	HandRest: CFrame,
	UpperAxis: Vector3,
	ForeAxis: Vector3,
	UpperLength: number,
	ForeLength: number,
}

export type Hands = {
	Arms: { Arm },
	-- From shoulder to wrist, in studs.
	ArmLength: number,
	-- The direction of the view, a little delayed.
	Look: CFrame?,
	Time: number,
	Stride: number,
	-- 0 is the normal pose, 1 is holding someone.
	Holding: number,
	-- Where the survivor is, seen from the root, and how fast they move there.
	Grip: CFrame?,
	GripVelocity: Vector3,
	-- Seconds left of the follow-through after a throw.
	Following: number,
	-- Seconds since the hands shot forward to grab.
	ReachTime: number,
}

-- Where the wrists are, seen from the eyes and measured in arm lengths:
-- sideways, down and forward.
local WRIST_SIDE = 0.37
local WRIST_DOWN = 0.26
local WRIST_FORWARD = 0.62
-- Which way the hands point, seen from the eyes. X is outwards.
local HAND_DIRECTION = Vector3.new(-0.12, 0.45, -1)
-- How far the hands are turned around their own length.
local ROLL_LEFT = math.rad(30)
local ROLL_RIGHT = math.rad(-60)
-- Where the elbows go, seen from the body. X is outwards.
local ELBOW_DIRECTION = Vector3.new(0.85, -0.9, 0)

-- How far the hands follow the view up and down before they stay behind.
local MAX_UP = math.rad(40)
local MAX_DOWN = math.rad(50)
-- Lower makes the hands trail further behind a turn, up to the limit.
local FOLLOW = 16
local MAX_TRAIL = math.rad(12)

-- Movement of the hands, in arm lengths. Breathing never stops; the swing grows
-- with the speed and is full at this many studs per second.
local BREATH = 0.012
local BREATH_SPEED = 1.6
local SWING = 0.045
local SWING_FULL_SPEED = 20
-- Radians per stud travelled.
local SWING_RATE = 0.3

-- Where the hands hold a survivor, in studs from the middle of their body, seen
-- from the Pleek. X is outwards. The hands point inwards.
local GRIP_OFFSET = Vector3.new(0.95, 0.4, 0.5)
local GRIP_DIRECTION = Vector3.new(-0.55, 0.15, -1)
-- Higher closes and opens the hands faster.
local GRIP_SMOOTHING = 14
-- After a throw the hands swing on for this long, in seconds. Letting go slower
-- than this, in studs per second, is not a throw.
local FOLLOW_LENGTH = 0.22
local FOLLOW_MIN_SPEED = 5
-- How fast that swing dies out, and how fast it drops, in studs per second squared.
local FOLLOW_DRAG = 6
local FOLLOW_DROP = 35
-- The lunge of a grab: how far forward and inward, in arm lengths, and how long.
local REACH = Vector3.new(-0.12, 0.08, -0.35)
local REACH_LENGTH = 0.45

-- A completely straight arm makes the elbow snap.
local FULL_STRETCH = 0.97
-- Studs. Keeps an arm from folding up completely.
local MIN_FOLD = 0.05

local Hands = {}

local function findBone(model: Model, name: string): Bone?
	local bone = model:FindFirstChild(name, true)
	return if bone and bone:IsA("Bone") then bone else nil
end

local function createArm(model: Model, root: BasePart, letter: string, side: number, roll: number): Arm?
	local upper = findBone(model, `Arm_{letter}_1`)
	local fore = findBone(model, `Arm_{letter}_2`)
	local middle = findBone(model, `Arm_{letter}_3`)
	local hand = findBone(model, `Arm_{letter}_4`)
	if not (upper and fore and middle and hand and upper.Parent and upper.Parent:IsA("Bone")) then
		return nil
	end

	local upperRest = Targets.GetRest(root, upper)
	local foreRest = Targets.GetRest(root, fore)
	local handRest = Targets.GetRest(root, hand)
	local upperOffset = foreRest.Position - upperRest.Position
	local foreOffset = handRest.Position - foreRest.Position
	return {
		Side = side,
		Roll = roll,
		Upper = upper,
		Fore = fore,
		Middle = middle,
		Hand = hand,
		UpperRest = upperRest,
		ForeRest = foreRest,
		HandRest = handRest,
		UpperAxis = upperOffset.Unit,
		ForeAxis = foreOffset.Unit,
		UpperLength = upperOffset.Magnitude,
		ForeLength = foreOffset.Magnitude,
	}
end

-- The resting bone, turned the shortest way until it points along "direction".
local function aim(root: CFrame, rest: CFrame, axis: Vector3, direction: Vector3): CFrame
	local wanted = root:VectorToObjectSpace(direction).Unit
	return root.Rotation * CFrame.fromRotationBetweenVectors(axis, wanted) * rest.Rotation
end

-- "share" is how much of the pose to use, 0 leaves the animation as it is.
local function updateArm(arm: Arm, root: CFrame, wrist: Vector3, handDirection: Vector3, share: number)
	local parent = arm.Upper.Parent :: Bone
	local upperStart = parent.TransformedWorldCFrame * arm.Upper.CFrame
	local shoulder = upperStart.Position
	local toWrist = wrist - shoulder
	if toWrist.Magnitude < 0.01 then
		return
	end

	local upperLength, foreLength = arm.UpperLength, arm.ForeLength
	local along = toWrist.Unit
	local distance = math.clamp(
		toWrist.Magnitude,
		math.abs(upperLength - foreLength) + MIN_FOLD,
		(upperLength + foreLength) * FULL_STRETCH
	)

	-- Two bones of known length: the elbow lies this far down the line from
	-- shoulder to wrist, and this far beside it.
	local down = (upperLength ^ 2 + distance ^ 2 - foreLength ^ 2) / (2 * distance)
	local beside = math.sqrt(math.max(upperLength ^ 2 - down ^ 2, 0))
	local bend = root:VectorToWorldSpace(ELBOW_DIRECTION * Vector3.new(arm.Side, 1, 1))
	bend = (bend - along * bend:Dot(along)).Unit
	local elbow = shoulder + along * down + bend * beside

	local upper = CFrame.new(shoulder) * aim(root, arm.UpperRest, arm.UpperAxis, elbow - shoulder)
	local fore = CFrame.new(elbow) * aim(root, arm.ForeRest, arm.ForeAxis, shoulder + along * distance - elbow)
	local handStart = fore * arm.Middle.CFrame * arm.Hand.CFrame
	local hand = CFrame.fromAxisAngle(handDirection, arm.Roll)
		* aim(root, arm.HandRest, arm.HandRest.UpVector, handDirection)

	arm.Upper.Transform = arm.Upper.Transform:Lerp(upperStart:ToObjectSpace(upper), share)
	arm.Fore.Transform = arm.Fore.Transform:Lerp((upper * arm.Fore.CFrame):ToObjectSpace(fore), share)
	arm.Middle.Transform = arm.Middle.Transform:Lerp(CFrame.identity, share)
	arm.Hand.Transform = arm.Hand.Transform:Lerp(handStart.Rotation:ToObjectSpace(hand), share)
end

-- Returns the direction the hands are held in.
local function followLook(hands: Hands, look: CFrame, dt: number): CFrame
	local current = (hands.Look or look):Lerp(look, 1 - math.exp(-FOLLOW * dt))
	local _, trail = current:ToObjectSpace(look):ToAxisAngle()
	if trail > MAX_TRAIL then
		current = current:Lerp(look, 1 - MAX_TRAIL / trail)
	end
	hands.Look = current

	local pitch, yaw = current:ToOrientation()
	return CFrame.fromOrientation(math.clamp(pitch, -MAX_DOWN, MAX_UP), yaw, 0)
end

-- Follows the survivor. Once they are gone the hands keep going the way they went,
-- and then let go.
local function updateGrip(hands: Hands, root: CFrame, victim: CFrame?, dt: number)
	local last = hands.Grip
	if victim then
		local grip = root:ToObjectSpace(victim)
		if last and dt > 0 then
			hands.GripVelocity = hands.GripVelocity:Lerp((grip.Position - last.Position) / dt, 0.5)
			hands.Following = if hands.GripVelocity.Magnitude > FOLLOW_MIN_SPEED then FOLLOW_LENGTH else 0
		end
		hands.Grip = grip
	elseif last then
		hands.Following -= dt
		if hands.Following > 0 then
			hands.Grip = last + hands.GripVelocity * dt
			hands.GripVelocity = hands.GripVelocity * math.exp(-FOLLOW_DRAG * dt) - Vector3.new(0, FOLLOW_DROP * dt, 0)
		elseif hands.Holding < 0.01 then
			hands.Grip = nil
			hands.GripVelocity = Vector3.zero
		end
	end

	local target = if victim or hands.Following > 0 then 1 else 0
	hands.Holding += (target - hands.Holding) * (1 - math.exp(-GRIP_SMOOTHING * dt))
end

-- Wrist position and hand direction for holding a survivor.
local function getGrip(arm: Arm, root: CFrame, grip: CFrame): (Vector3, Vector3)
	local mirror = Vector3.new(arm.Side, 1, 1)
	return root * (grip.Position + GRIP_OFFSET * mirror),
		root:VectorToWorldSpace(GRIP_DIRECTION * mirror).Unit
end

--[=[
	@return Hands? -- nil when the rig has no complete arms.
]=]
function Hands.Create(model: Model, root: BasePart): Hands?
	local left = createArm(model, root, "L", -1, ROLL_LEFT)
	local right = createArm(model, root, "R", 1, ROLL_RIGHT)
	if not (left and right) then
		return nil
	end
	return {
		Arms = { left, right },
		ArmLength = (left.UpperLength + left.ForeLength + right.UpperLength + right.ForeLength) / 2,
		Look = nil,
		Time = 0,
		Stride = 0,
		Holding = 0,
		Grip = nil,
		GripVelocity = Vector3.zero,
		Following = 0,
		ReachTime = math.huge,
	}
end

--[=[
	Makes the hands shoot forward once, to grab.
]=]
function Hands.Reach(hands: Hands)
	hands.ReachTime = 0
end

--[=[
	Bends the arms around a survivor and leaves them to the animation otherwise.
	Call it after the animation. For Pleeks seen from outside.

	@param victim CFrame? -- The survivor's root, or nil when nobody is held.
]=]
function Hands.Hold(hands: Hands, root: CFrame, victim: CFrame?, dt: number)
	updateGrip(hands, root, victim, dt)
	local grip = hands.Grip
	if not grip or hands.Holding < 0.01 then
		return
	end
	for _, arm in hands.Arms do
		local wrist, direction = getGrip(arm, root, grip)
		updateArm(arm, root, wrist, direction, hands.Holding)
	end
end

--[=[
	Poses both arms in view of the camera. Pass 0 for dt to pose them again without moving on in time.

	@param view CFrame -- The eyes: where they are and where they look.
	@param victim CFrame? -- The root of a survivor who is held.
	@param speed number -- Of the body, along the ground.
]=]
function Hands.Update(hands: Hands, root: CFrame, view: CFrame, victim: CFrame?, speed: number, dt: number)
	updateGrip(hands, root, victim, dt)
	hands.ReachTime += dt
	local reach = math.sin(math.clamp(hands.ReachTime / REACH_LENGTH, 0, 1) * math.pi)
	hands.Time += dt
	hands.Stride += speed * SWING_RATE * dt
	local held = CFrame.new(view.Position) * followLook(hands, view.Rotation, dt)
	local swing = SWING * math.min(speed / SWING_FULL_SPEED, 1)
	local breath = BREATH * math.sin(hands.Time * BREATH_SPEED)

	for _, arm in hands.Arms do
		-- The arms swing in turns.
		local phase = hands.Stride + arm.Side * math.pi / 2
		local offset = Vector3.new(
			arm.Side * WRIST_SIDE,
			-WRIST_DOWN + breath + swing * 0.5 * math.cos(phase * 2),
			-WRIST_FORWARD - swing * math.sin(phase)
		) + REACH * Vector3.new(arm.Side, 1, 1) * reach
		local wrist = held * (offset * hands.ArmLength)
		local direction = held:VectorToWorldSpace(HAND_DIRECTION * Vector3.new(arm.Side, 1, 1)).Unit
		if hands.Grip and hands.Holding > 0.01 then
			local gripWrist, gripDirection = getGrip(arm, root, hands.Grip)
			wrist = wrist:Lerp(gripWrist, hands.Holding)
			direction = direction:Lerp(gripDirection, hands.Holding).Unit
		end
		updateArm(arm, root, wrist, direction, 1)
	end
end

return table.freeze(Hands)
