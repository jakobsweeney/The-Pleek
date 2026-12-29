--!strict
-- Feet

--[=[
	Walks every Pleek's legs by moving the targets of the IKControls in its rig.
	The body animations leave the legs alone, so the steps are made here, on each
	client, for every Pleek it can see.

	While moving, a gait cycle advances with the distance travelled. Each foot
	stays planted in the world, then swings to where the body will be. While
	standing, a foot only steps when the body has turned or drifted away from it.

	The targets live in Terrain, so a planted foot does not follow the body.
]=]

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Util = ReplicatedStorage.Util
local Configs = ReplicatedStorage.Configs

local Log = require(Util.Debug).Log
local Mathf = require(Util.Math).Mathf
local PleekConfig = require(Configs.Pleek)

local logger = Log:ForContext("PleekFeet")

type Leg = {
	Control: IKControl,
	EndEffector: Bone,
	Target: Attachment,
	Thigh: Bone,
	Length: number,
	-- Position in the gait cycle relative to the other leg, 0 to 1.
	PhaseOffset: number,

	-- Ground point under the ankle. nil until the first update.
	Ground: Vector3?,
	Normal: Vector3,
	Lift: number,
	-- Extra toe-down angle during a swing, in radians.
	Roll: number,

	-- Where the current step began, and how far into the swing it did.
	StepFrom: Vector3,
	SwingStart: number?,
	-- Progress of a step taken while standing, 0 to 1.
	SettleProgress: number?,
}

type Body = {
	Model: Model,
	Root: BasePart,
	Humanoid: Humanoid,
	Hips: Bone,
	-- The hips' CFrame before they are lowered, and how far they are now.
	HipsRest: CFrame,
	HipsDrop: number,
	Velocity: Vector3,
	Phase: number,
	IsMoving: boolean,
	Legs: { Leg },
	Params: RaycastParams,
	-- false while the camera is too far away to animate the legs.
	IsActive: boolean,
}

local TAG = "Pleek"
local FIND_ATTEMPTS = 50
local FIND_INTERVAL = 0.2
local MAX_CAMERA_DISTANCE = 200
local SMOOTHING = 14
local LIFT_SMOOTHING = 22
-- Lower is calmer, higher follows sudden speed and direction changes faster.
local VELOCITY_SMOOTHING = 14
-- Studs per second. Two limits, so it cannot flicker between the states.
local START_SPEED = 1
local STOP_SPEED = 0.5
-- The walking values below are measured from Pleek_Walk_60_v2 in Blender.
-- Part of the cycle each foot spends on the ground, walking and at MaxSpeed.
local WALK_GROUNDED_SHARE = 0.5
local RUN_GROUNDED_SHARE = 0.42
-- Shortest and longest stride, as a share of the one at WalkSpeed.
local MIN_STRIDE_SHARE = 0.35
local MAX_STRIDE_SHARE = 1.25
-- Never fully straighten a leg, that makes the knee pop.
local MAX_STRETCH = 0.96
-- Share of that a foot may be away sideways or lengthways.
local MAX_SIDE_REACH = 0.8
-- Above 1 holds a swinging foot back at first, then brings it through quickly.
local SWING_TRAVEL_BIAS = 1.35
-- Extra toe-down angle after lift-off, and the part of the swing it lasts.
local TOE_DROP = math.rad(16)
local TOE_DROP_SHARE = 0.65
-- How far a swinging foot moves outwards, per stud it is lifted.
local SWING_OUT_PER_LIFT = 0.2
-- How much a foot tilts along with its leg. 0 keeps it flat.
local FOOT_FOLLOW = 0.5
-- Extra reach for a foot that is only just lifting off behind the body.
local REACH_MARGIN = 1.1
-- A planted foot is only dragged along beyond this.
local MIN_DRAG_DISTANCE = 0.7
local HIPS_SMOOTHING = 8
local SETTLE_TIME = 0.4
-- As a share of the leg length:
local SETTLE_DISTANCE = 0.2
local SETTLE_LIFT = 0.1
local SNAP_DISTANCE = 3
-- Steeper surfaces count as walls and do not tilt the foot.
local MIN_NORMAL_Y = 0.6
local EPSILON = 1e-3

local bodies: { [Model]: Body } = {}

local function findBone(model: Model, name: string): Bone?
	local bone = model:FindFirstChild(name, true)
	if bone and bone:IsA("Bone") then
		return bone
	end
	return nil
end

local function getLegLength(control: IKControl): number
	local length = 0
	local current = control.EndEffector
	while current and current ~= control.ChainRoot do
		local parent = current.Parent
		if not (current:IsA("Bone") and parent and parent:IsA("Bone")) then
			break
		end
		length += current.CFrame.Position.Magnitude
		current = parent
	end
	return math.max(length, EPSILON)
end

local function getParentWorld(bone: Bone): CFrame
	local parent = bone.Parent
	if parent and parent:IsA("Bone") then
		return getParentWorld(parent) * parent.CFrame * parent.Transform
	elseif parent and parent:IsA("BasePart") then
		return parent.CFrame
	end
	return CFrame.identity
end

local function getWorld(bone: Bone): CFrame
	return getParentWorld(bone) * bone.CFrame * bone.Transform
end

-- Where a bone would be if no animation moved the body.
local function getRestWorld(bone: Bone): CFrame
	local parent = bone.Parent
	if parent and parent:IsA("Bone") then
		return getRestWorld(parent) * bone.CFrame
	end
	return getParentWorld(bone) * bone.CFrame
end

local function createBody(model: Model): Body?
	local root = model:FindFirstChild("HumanoidRootPart")
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	local hips = findBone(model, PleekConfig.HipsBone)
	if not (root and root:IsA("BasePart") and humanoid and hips) then
		return nil
	end

	local legs: { Leg } = {}
	for index, name in PleekConfig.LegControls do
		local control = model:FindFirstChild(name, true)
		if not (control and control:IsA("IKControl")) then
			return nil
		end
		local endEffector = control.EndEffector
		local thigh = control.ChainRoot
		if not (endEffector and endEffector:IsA("Bone") and thigh and thigh:IsA("Bone")) then
			return nil
		end

		local target = Instance.new("Attachment")
		target.Name = `{name}_Target`

		table.insert(legs, {
			Control = control,
			EndEffector = endEffector,
			Target = target,
			Thigh = thigh,
			Length = getLegLength(control),
			PhaseOffset = (index - 1) / #PleekConfig.LegControls,
			Ground = nil,
			Normal = Vector3.yAxis,
			Lift = 0,
			Roll = 0,
			StepFrom = Vector3.zero,
			SwingStart = nil,
			SettleProgress = nil,
		})
	end

	-- Only once every leg is complete, so a retry leaves nothing behind.
	for _, leg in legs do
		leg.Target.Parent = Workspace.Terrain
		-- The steps are already eased; smoothing them again makes the feet lag.
		leg.Control.SmoothTime = 0
		-- No Pole on purpose: it rolls the whole thigh over when the leg is
		-- nearly straight. Without one the IK keeps the rig's own knee bend.
	end

	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { model }
	params.RespectCanCollide = true

	return {
		Model = model,
		Root = root,
		Humanoid = humanoid,
		Hips = hips,
		HipsRest = hips.CFrame,
		HipsDrop = 0,
		Velocity = Vector3.zero,
		Phase = 0,
		IsMoving = false,
		Legs = legs,
		Params = params,
		IsActive = true,
	}
end

-- Ground below a point, or nil when there is none within reach.
local function findGround(body: Body, point: Vector3, groundY: number, reach: number): (Vector3?, Vector3)
	local origin = Vector3.new(point.X, groundY + reach, point.Z)
	local hit = Workspace:Raycast(origin, Vector3.new(0, -2 * reach, 0), body.Params)
	if not hit then
		return nil, Vector3.yAxis
	end
	return hit.Position, if hit.Normal.Y >= MIN_NORMAL_Y then hit.Normal else Vector3.yAxis
end

local function smoothstep(alpha: number): number
	return alpha * alpha * (3 - 2 * alpha)
end

-- Height of a step: leaves and meets the ground without a sudden start or stop.
local function stepArc(progress: number): number
	return (1 - math.cos(progress * 2 * math.pi)) / 2
end

-- Distance covered by one cycle, and the part of it a foot is on the ground.
-- Faster means longer strides as well as quicker ones, and more time in the air.
local function getGait(legLength: number, speed: number): (number, number)
	local pace = math.sqrt(speed / PleekConfig.WalkSpeed)
	local strideShare = math.clamp(pace, MIN_STRIDE_SHARE, MAX_STRIDE_SHARE)
	-- Clamped, so very slow or very fast movement stays between the two gaits.
	local groundedShare = Mathf.Map(
		math.clamp(speed, PleekConfig.WalkSpeed, PleekConfig.MaxSpeed),
		PleekConfig.WalkSpeed,
		PleekConfig.MaxSpeed,
		WALK_GROUNDED_SHARE,
		RUN_GROUNDED_SHARE
	)
	return legLength * PleekConfig.StrideLength * strideShare, groundedShare
end

-- Sinks the hips just enough for the feet to reach. While walking that is the
-- longest reach of the stride, because following every step would bob the body.
local function updateHips(body: Body, speed: number, groundY: number, legLength: number, bodyMove: Vector3, dt: number)
	local strideReach = 0
	if body.IsMoving then
		local cycleLength, groundedShare = getGait(legLength, speed)
		strideReach = cycleLength * groundedShare / 2 * REACH_MARGIN
	end

	local neededDrop = 0
	for _, leg in body.Legs do
		local foot = getRestWorld(leg.EndEffector).Position + bodyMove
		local reach = strideReach
		if leg.Ground then
			local offset = leg.Ground - foot
			-- Setting off and stopping leave a foot further out than the stride.
			reach = math.max(reach, Vector3.new(offset.X, 0, offset.Z).Magnitude)
		end

		local stretch = leg.Length * MAX_STRETCH
		local reachableHeight = math.sqrt(math.max(stretch * stretch - reach * reach, 0))
		local footY = foot.Y + body.HipsDrop
		local thighY = getWorld(leg.Thigh).Position.Y + body.HipsDrop
		neededDrop = math.max(neededDrop, thighY - math.max(footY, groundY) - reachableHeight)
	end
	neededDrop = math.min(neededDrop, legLength * PleekConfig.MaxCrouch)
	body.HipsDrop = Mathf.Smooth(body.HipsDrop, neededDrop, HIPS_SMOOTHING, dt)

	-- The bone's own CFrame, because the animation only writes its Transform.
	local parentWorld = getParentWorld(body.Hips)
	local lowered = CFrame.new(0, -body.HipsDrop, 0) * parentWorld * body.HipsRest
	body.Hips.CFrame = parentWorld:Inverse() * lowered
end

-- Takes one leg through its walking cycle. Returns how high the foot is lifted
-- and how far its toes point down.
local function updateWalkingLeg(
	body: Body,
	leg: Leg,
	home: Vector3,
	velocity: Vector3,
	groundY: number,
	dt: number
): (number, number)
	local speed = velocity.Magnitude
	local cycleLength, groundedShare = getGait(leg.Length, speed)
	local swingShare = 1 - groundedShare
	local phase = (body.Phase + leg.PhaseOffset) % 1
	local ground = leg.Ground :: Vector3
	leg.SettleProgress = nil

	if phase >= swingShare then
		leg.SwingStart = nil
		-- Drag a foot the body has outrun, for example after a sharp turn.
		local offset = ground - home
		local flatOffset = Vector3.new(offset.X, 0, offset.Z)
		local limit = math.max(cycleLength * groundedShare * 0.75, leg.Length * MIN_DRAG_DISTANCE)
		if flatOffset.Magnitude > limit then
			local dragged = home + flatOffset.Unit * limit
			leg.Ground = Vector3.new(dragged.X, ground.Y, dragged.Z)
		end
		return 0, 0
	end

	local swing = phase / swingShare
	if not leg.SwingStart then
		leg.SwingStart = swing
		leg.StepFrom = ground
	end

	-- Land ahead of the body, so it passes over the foot halfway through.
	local timeLeft = (1 - swing) * swingShare * cycleLength / speed
	local target = home + velocity * timeLeft + velocity.Unit * (cycleLength * groundedShare / 2)
	local landing, normal = findGround(body, target, groundY, leg.Length * PleekConfig.FootReach)
	landing = landing or Vector3.new(target.X, groundY, target.Z)

	local start = leg.SwingStart :: number
	local progress = math.clamp((swing - start) / math.max(1 - start, EPSILON), 0, 1)
	local travel = smoothstep(progress ^ SWING_TRAVEL_BIAS)
	leg.Ground = leg.StepFrom:Lerp(landing :: Vector3, travel)
	leg.Normal = leg.Normal:Lerp(normal, 1 - math.exp(-SMOOTHING * dt)).Unit

	local lift = stepArc(progress) * leg.Length * PleekConfig.StepHeight
	local roll = math.sin(math.min(progress / TOE_DROP_SHARE, 1) * math.pi) * TOE_DROP
	return lift, roll
end

-- Brings a foot back under a standing body, one foot at a time.
local function updateStandingLeg(body: Body, leg: Leg, home: Vector3, groundY: number, dt: number): number
	local ground = leg.Ground :: Vector3
	local target, normal = findGround(body, home, groundY, leg.Length * PleekConfig.FootReach)
	target = target or Vector3.new(home.X, groundY, home.Z)

	if leg.SwingStart then
		-- Stopped in the middle of a step: finish it here.
		leg.SwingStart = nil
		leg.StepFrom = ground
		leg.SettleProgress = 0
	elseif not leg.SettleProgress then
		if (ground - (target :: Vector3)).Magnitude < leg.Length * SETTLE_DISTANCE then
			return 0
		end
		for _, other in body.Legs do
			if other.SettleProgress then
				return 0
			end
		end
		leg.StepFrom = ground
		leg.SettleProgress = 0
	end

	local progress = math.min((leg.SettleProgress :: number) + dt / SETTLE_TIME, 1)
	leg.Ground = leg.StepFrom:Lerp(target :: Vector3, smoothstep(progress))
	leg.Normal = leg.Normal:Lerp(normal, 1 - math.exp(-SMOOTHING * dt)).Unit
	leg.SettleProgress = if progress < 1 then progress else nil
	return stepArc(progress) * leg.Length * SETTLE_LIFT
end

-- Hands a foot position to the IK in a way that cannot twist the leg.
local function placeTarget(body: Body, leg: Leg, position: Vector3, footRotation: CFrame)
	local thigh = getWorld(leg.Thigh).Position
	local offset = position - thigh
	local flat = Vector3.new(offset.X, 0, offset.Z)

	-- A straight leg has no knee direction. At the end of a step the heel comes
	-- up instead, which leaves a slight bend.
	local maxLength = leg.Length * MAX_STRETCH
	if offset.Magnitude > maxLength then
		if flat.Magnitude > maxLength * MAX_SIDE_REACH then
			flat = flat.Unit * maxLength * MAX_SIDE_REACH
		end
		offset = flat - Vector3.yAxis * math.sqrt(maxLength ^ 2 - flat.Magnitude ^ 2)
	end

	-- A foot held flat would turn the whole leg, so let it follow the swing a
	-- little. Forwards and backwards only.
	local right = body.Root.CFrame.RightVector
	local swing = offset - right * offset:Dot(right)
	local pitch = CFrame.identity
	if swing.Magnitude > EPSILON and swing.Y < 0 then
		pitch = CFrame.new():Lerp(CFrame.fromRotationBetweenVectors(-Vector3.yAxis, swing.Unit), FOOT_FOLLOW)

	end
	local roll = CFrame.fromAxisAngle(right, -leg.Roll)
	leg.Target.WorldCFrame = CFrame.new(thigh + offset) * roll * pitch * footRotation
end

-- Gives the legs and hips back to the rig. Without this a Pleek that walks out
-- of range keeps reaching for the spot where its feet were last placed.
local function suspendBody(body: Body)
	if not body.IsActive then
		return
	end

	body.IsActive = false
	body.IsMoving = false
	body.Velocity = Vector3.zero
	body.HipsDrop = 0
	body.Hips.CFrame = body.HipsRest
	for _, leg in body.Legs do
		leg.Control.Enabled = false
		leg.Control.Target = nil
		leg.Ground = nil
		leg.Normal = Vector3.yAxis
		leg.Lift = 0
		leg.Roll = 0
		leg.SwingStart = nil
		leg.SettleProgress = nil
	end
end

local function removeBody(model: Model)
	local body = bodies[model]
	if not body then
		return
	end

	bodies[model] = nil
	-- The model may live on without the tag, so leave its rig as it was.
	suspendBody(body)
	for _, leg in body.Legs do
		leg.Target:Destroy()
	end
end

local function updateBody(body: Body, dt: number)
	local root = body.Root
	-- Where the ground would be if it were flat.
	local groundY = root.Position.Y - root.Size.Y / 2 - body.Humanoid.HipHeight

	local rawVelocity = root.AssemblyLinearVelocity
	local flatVelocity = Vector3.new(rawVelocity.X, 0, rawVelocity.Z)
	body.Velocity = body.Velocity:Lerp(flatVelocity, 1 - math.exp(-VELOCITY_SMOOTHING * dt))
	local velocity = body.Velocity
	-- Physics moves the body after the legs are solved. Aim for where the body
	-- will be drawn, otherwise planted feet shake as the frame time varies.
	local bodyMove = flatVelocity * dt

	local averageLength = 0
	for _, leg in body.Legs do
		averageLength += leg.Length / #body.Legs
	end

	local isGrounded = findGround(body, root.Position, groundY, averageLength * PleekConfig.FootReach) ~= nil
	local wasMoving = body.IsMoving
	body.IsMoving = isGrounded and velocity.Magnitude > (if wasMoving then STOP_SPEED else START_SPEED)
	if body.IsMoving then
		if wasMoving then
			-- The real distance: a smoothed one falls behind while speeding up.
			local distance = flatVelocity.Magnitude * dt
			local cycleLength = getGait(averageLength, velocity.Magnitude)
			body.Phase = (body.Phase + distance / cycleLength) % 1
		else
			-- Always set off by lifting a foot.
			body.Phase = 0
		end
	end

	updateHips(body, velocity.Magnitude, groundY, averageLength, bodyMove, dt)

	-- Read after updateHips, which moves the bones these depend on.
	local rests: { CFrame } = {}
	local center = Vector3.zero
	for index, leg in body.Legs do
		rests[index] = getRestWorld(leg.EndEffector)
		center += rests[index].Position / #body.Legs
	end
	local right = root.CFrame.RightVector

	for index, leg in body.Legs do
		-- The feet belong under the unanimated body. Measured from the animated
		-- one, they would sink into the floor whenever it crouches or leans.
		local rest = rests[index]
		local foot = rest.Position + Vector3.new(0, body.HipsDrop, 0) + bodyMove
		local sideways = (rest.Position - center):Dot(right)
		foot -= right * sideways * (1 - PleekConfig.StanceWidth)
		local home = Vector3.new(foot.X, groundY, foot.Z)
		local ground = leg.Ground
		if not ground or (ground - home).Magnitude > leg.Length * SNAP_DISTANCE then
			leg.Ground = home
			leg.SwingStart = nil
			leg.SettleProgress = nil
		end

		local lift, roll = 0, 0
		if not isGrounded then
			-- In the air the legs hang from the body.
			leg.SwingStart = nil
			leg.SettleProgress = nil
			leg.Ground = home + ((leg.Ground :: Vector3) - home) * math.exp(-SMOOTHING * dt)
		elseif body.IsMoving then
			lift, roll = updateWalkingLeg(body, leg, home, velocity, groundY, dt)
		else
			lift = updateStandingLeg(body, leg, home, groundY, dt)
		end
		leg.Lift = Mathf.Smooth(leg.Lift, lift, LIFT_SMOOTHING, dt)
		leg.Roll = Mathf.Smooth(leg.Roll, roll, LIFT_SMOOTHING, dt)

		local height = Vector3.new(0, foot.Y - groundY + leg.Lift, 0)
		local outwards = right * (math.sign(sideways) * leg.Lift * SWING_OUT_PER_LIFT)
		local position = (leg.Ground :: Vector3) + height + outwards - bodyMove
		local tilt = CFrame.fromRotationBetweenVectors(Vector3.yAxis, leg.Normal)
		placeTarget(body, leg, position, tilt * rest.Rotation)

		if leg.Control.Target ~= leg.Target then
			leg.Control.Target = leg.Target
			leg.Control.Enabled = true
		end
	end
end

local function onPleekAdded(instance: Instance)
	-- Other models, such as a display copy in the map, can carry the tag too.
	if not instance:IsA("Model") or not instance:GetAttribute("IsPleek") then
		return
	end

	-- The bones can arrive a moment after the model.
	for _ = 1, FIND_ATTEMPTS do
		-- The tag can be removed, or another call can finish, while this waits.
		if bodies[instance] or not instance:IsDescendantOf(Workspace) or not CollectionService:HasTag(instance, TAG) then
			return
		end

		local body = createBody(instance)
		if body then
			bodies[instance] = body
			return
		end
		task.wait(FIND_INTERVAL)
	end

	local found = {}
	for _, descendant in instance:GetDescendants() do
		if descendant:IsA("IKControl") then
			table.insert(found, descendant.Name)
		end
	end
	logger:Warn(
		"The rig needs a {Hips} bone and complete IKControls {Expected}; it has IKControls: {Found}",
		PleekConfig.HipsBone,
		table.concat(PleekConfig.LegControls, ", "),
		if #found > 0 then table.concat(found, ", ") else "none"
	)
end

CollectionService:GetInstanceAddedSignal(TAG):Connect(onPleekAdded)
CollectionService:GetInstanceRemovedSignal(TAG):Connect(function(instance: Instance)
	removeBody(instance :: Model)
end)
for _, instance in CollectionService:GetTagged(TAG) do
	task.spawn(onPleekAdded, instance)
end

-- Not a Stepper event: IK is solved in the animation step, and PreAnimation is
-- the last event before it.
RunService.PreAnimation:Connect(function(dt: number)
	local camera = Workspace.CurrentCamera
	if not camera then
		return
	end

	local cameraPosition = camera.CFrame.Position
	for model, body in bodies do
		if not (model:IsDescendantOf(Workspace) and body.Root:IsDescendantOf(model)) then
			removeBody(model)
		elseif (body.Root.Position - cameraPosition).Magnitude < MAX_CAMERA_DISTANCE then
			body.IsActive = true
			updateBody(body, dt)
		else
			suspendBody(body)
		end
	end
end)

return nil