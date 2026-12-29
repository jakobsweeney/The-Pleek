--!strict
-- Legs

--[=[
	Works out the hip, knee and ankle angles that bring each foot to its target in
	Terrain. The knee always bends forward, so it cannot flip, and the bones never
	roll around their own length.

	Replaces the rig's leg IKControls, which choose the bend by themselves. Set
	UseIKControls in Configs.Pleek to go back to those.
]=]

local Targets = require("./Targets")

export type Leg = {
	Foot: Targets.Foot,
	Thigh: Bone,
	Shin: Bone,
	Ankle: Bone,

	-- In the resting rig, relative to the root: how the bones are turned and which
	-- way they point.
	ThighRest: CFrame,
	ShinRest: CFrame,
	ThighAxis: Vector3,
	ShinAxis: Vector3,
	ThighLength: number,
	ShinLength: number,
	KneeDirection: Vector3,
}

-- How far the knees point outwards while they bend forward. 0 is straight ahead.
local KNEE_OUT = 0.1
-- A completely straight leg makes the knee snap. From the first share of its
-- length the leg gives way softly, and it never gets longer than the second.
local SOFT_STRETCH = 0.85
local FULL_STRETCH = 0.96
-- Studs. Keeps a leg from folding up completely.
local MIN_FOLD = 0.05

local Legs = {}

-- Shortens the distance from hip to ankle, more the straighter the leg gets.
local function soften(distance: number, fullLength: number): number
	local soft = fullLength * SOFT_STRETCH
	if distance <= soft then
		return distance
	end
	local room = fullLength * (FULL_STRETCH - SOFT_STRETCH)
	return soft + room * (1 - math.exp(-(distance - soft) / room))
end

-- The resting bone, turned the shortest way until it points along "direction".
local function aim(root: CFrame, rest: CFrame, axis: Vector3, direction: Vector3): CFrame
	local wanted = root:VectorToObjectSpace(direction).Unit
	return root.Rotation * CFrame.fromRotationBetweenVectors(axis, wanted) * rest.Rotation
end

--[=[
	@return Leg? -- nil when the leg is not built as thigh, shin, ankle, foot.
]=]
function Legs.Create(foot: Targets.Foot, root: BasePart): Leg?
	local thigh = foot.Hip
	local ankle = foot.Bone.Parent
	local shin = ankle and ankle.Parent
	if not (ankle and ankle:IsA("Bone") and shin and shin:IsA("Bone") and shin.Parent == thigh) then
		return nil
	end

	local thighRest = Targets.GetRest(root, thigh)
	local shinRest = Targets.GetRest(root, shin)
	local ankleRest = Targets.GetRest(root, ankle)
	local thighOffset = shinRest.Position - thighRest.Position
	local shinOffset = ankleRest.Position - shinRest.Position
	return {
		Foot = foot,
		Thigh = thigh,
		Shin = shin,
		Ankle = ankle,
		ThighRest = thighRest,
		ShinRest = shinRest,
		ThighAxis = thighOffset.Unit,
		ShinAxis = shinOffset.Unit,
		ThighLength = thighOffset.Magnitude,
		ShinLength = shinOffset.Magnitude,
		KneeDirection = Vector3.new(math.sign(foot.Rest.X) * KNEE_OUT, 0, -1),
	}
end

--[=[
	Poses one leg. Call it after the animation has moved the bones, because the
	animation writes the same Transforms.
]=]
function Legs.Update(leg: Leg, root: CFrame)
	local parent = leg.Thigh.Parent :: Bone
	local thighStart = parent.TransformedWorldCFrame * leg.Thigh.CFrame
	local hip = thighStart.Position

	local ankleGoal = leg.Foot.Target.WorldCFrame * leg.Foot.ToAnkle
	local toAnkle = ankleGoal.Position - hip
	if toAnkle.Magnitude < 0.01 then
		return
	end

	local thighLength, shinLength = leg.ThighLength, leg.ShinLength
	local along = toAnkle.Unit
	local distance = soften(toAnkle.Magnitude, thighLength + shinLength)
	distance = math.max(distance, math.abs(thighLength - shinLength) + MIN_FOLD)

	-- Two bones of known length: the knee lies this far down the line from hip to
	-- ankle, and this far in front of it.
	local down = (thighLength ^ 2 + distance ^ 2 - shinLength ^ 2) / (2 * distance)
	local front = math.sqrt(math.max(thighLength ^ 2 - down ^ 2, 0))
	local bend = root:VectorToWorldSpace(leg.KneeDirection)
	bend = (bend - along * bend:Dot(along)).Unit

	local knee = hip + along * down + bend * front
	local anklePosition = hip + along * distance

	local thigh = CFrame.new(hip) * aim(root, leg.ThighRest, leg.ThighAxis, knee - hip)
	local shin = CFrame.new(knee) * aim(root, leg.ShinRest, leg.ShinAxis, anklePosition - knee)
	local ankle = CFrame.new(anklePosition) * ankleGoal.Rotation

	leg.Thigh.Transform = thighStart:ToObjectSpace(thigh)
	leg.Shin.Transform = (thigh * leg.Shin.CFrame):ToObjectSpace(shin)
	leg.Ankle.Transform = (shin * leg.Ankle.CFrame):ToObjectSpace(ankle)
	leg.Foot.Bone.Transform = CFrame.identity
end

return table.freeze(Legs)
