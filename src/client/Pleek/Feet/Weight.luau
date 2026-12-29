--!strict
-- Weight

--[=[
	Makes the body carry its own weight by moving the hips: they sink as a foot
	takes the load, rise and shift over the planted foot while the other one
	swings, and lean when the Pleek speeds up or stops.

	Only the hips bone moves. The feet stay where Stepping puts them.
]=]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local PleekConfig = require(ReplicatedStorage.Configs.Pleek)

local Targets = require("./Targets")

export type Weight = {
	Hips: Bone,
	-- The hips and their parent in the unanimated rig, relative to the root.
	Rest: CFrame,
	Parent: CFrame,
	OriginalCFrame: CFrame,

	-- Sideways and downwards, in studs. Follows its target like a spring.
	Offset: Vector3,
	OffsetSpeed: Vector3,
	-- The body's velocity a moment ago. The difference shows how hard it pushes.
	SlowVelocity: Vector3,
}

-- Studs the body shifts over the planted foot.
local SWAY = 0.3
-- Lean at full push, and how much push counts as full, as a share of WalkSpeed.
local LEAN = math.rad(8)
local MAX_PUSH = 0.6
local PUSH_SMOOTHING = 3
-- The spring: stiffer follows faster, less damping overshoots more.
local STIFFNESS = 196
local DAMPING = 17
-- Longer frames than this would make the spring jump.
local MAX_DT = 1 / 20

local Weight = {}

--[=[
	@return Weight? -- nil when the rig has no hips bone.
]=]
function Weight.Create(model: Model, root: BasePart): Weight?
	local hips = model:FindFirstChild(PleekConfig.HipsBone, true)
	if not (hips and hips:IsA("Bone")) then
		return nil
	end

	local rest = Targets.GetRest(root, hips)
	return {
		Hips = hips,
		Rest = rest,
		Parent = rest * hips.CFrame:Inverse(),
		OriginalCFrame = hips.CFrame,
		Offset = Vector3.zero,
		OffsetSpeed = Vector3.zero,
		SlowVelocity = Vector3.zero,
	}
end

function Weight.Update(weight: Weight, feet: { Targets.Foot }, rootCFrame: CFrame, velocity: Vector3, dt: number)
	dt = math.min(dt, MAX_DT)
	local pace = math.min(velocity.Magnitude / PleekConfig.WalkSpeed, 1)

	-- 0 as a foot lands, 1 while the body passes over the planted one.
	local passing = 0
	local side = 0
	for _, foot in feet do
		if foot.StepProgress then
			local swing = math.sin(foot.StepProgress * math.pi)
			passing = math.min(passing + swing, 1)
			side -= math.sign(foot.Rest.X) * swing
		end
	end

	local sink = PleekConfig.MaxCrouch * feet[1].LegLength
	local target = Vector3.new(side * SWAY, -(1 - passing) * sink, 0) * pace
	local pull = (target - weight.Offset) * STIFFNESS - weight.OffsetSpeed * DAMPING
	weight.OffsetSpeed += pull * dt
	weight.Offset += weight.OffsetSpeed * dt

	weight.SlowVelocity = weight.SlowVelocity:Lerp(velocity, 1 - math.exp(-PUSH_SMOOTHING * dt))
	local push = rootCFrame:VectorToObjectSpace(velocity - weight.SlowVelocity) / PleekConfig.WalkSpeed
	local lean = CFrame.identity
	if push.Magnitude > 0.001 then
		local angle = math.min(push.Magnitude, MAX_PUSH) * LEAN
		lean = CFrame.fromAxisAngle(Vector3.yAxis:Cross(push.Unit), angle)
	end

	-- The bone's own CFrame, because the animation writes its Transform.
	local moved = CFrame.new(weight.Rest.Position + weight.Offset) * lean * weight.Rest.Rotation
	weight.Hips.CFrame = weight.Parent:Inverse() * moved
end

function Weight.Destroy(weight: Weight)
	weight.Hips.CFrame = weight.OriginalCFrame
end

return table.freeze(Weight)
