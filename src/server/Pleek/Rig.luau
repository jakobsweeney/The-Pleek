--!strict
-- Rig

--[=[
	Turns the Pleek prefab into a model a player can control.

	Whatever the prefab already has is kept: its HumanoidRootPart, Humanoid,
	Animator and IKControls. Only missing pieces are added.
]=]

local ServerStorage = game:GetService("ServerStorage")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Util = ReplicatedStorage.Util
local Configs = ReplicatedStorage.Configs

local Log = require(Util.Debug).Log
local PleekConfig = require(Configs.Pleek)

local logger = Log:ForContext("PleekRig")

export type Rig = {
	Model: Model,
	Root: BasePart,
	Humanoid: Humanoid,
}

local HEAD_SIZE = Vector3.one
local ROOT_PRIORITY = 127
-- How far up the root's top side has to point, 1 being straight up.
local MIN_ROOT_UP = 0.9

local Rig = {}

-- Looked up by hand because AssetPipeline errors on require when Content is
-- missing, which would stop the whole server from starting.
local function findPrefab(): Model?
	local current: Instance? = ServerStorage:FindFirstChild("Content")
	current = current and current:FindFirstChild("Prefabs")
	for _, name in PleekConfig.PrefabPath do
		current = current and current:FindFirstChild(name)
	end

	if current and current:IsA("Model") then
		return current
	end
	return nil
end

local function weld(part0: BasePart, part1: BasePart)
	local constraint = Instance.new("WeldConstraint")
	constraint.Part0 = part0
	constraint.Part1 = part1
	constraint.Parent = part0
end

local function createHiddenPart(name: string, size: Vector3, cframe: CFrame): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.CFrame = cframe
	part.Transparency = 1
	part.CastShadow = false
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	return part
end

-- Joins everything to the root. Parts that already hang together share one weld,
-- so the joints that animate them stay free to move.
local function prepareParts(model: Model, root: BasePart)
	local neighbours: { [BasePart]: { BasePart } } = {}
	local parts: { BasePart } = {}

	for _, descendant in model:GetDescendants() do
		if descendant:IsA("BasePart") then
			table.insert(parts, descendant)
			neighbours[descendant] = {}
		end
	end

	for _, descendant in model:GetDescendants() do
		local part0: BasePart? = nil
		local part1: BasePart? = nil
		if descendant:IsA("JointInstance") or descendant:IsA("WeldConstraint") then
			part0 = descendant.Part0
			part1 = descendant.Part1
		end
		if part0 and part1 and neighbours[part0] and neighbours[part1] then
			table.insert(neighbours[part0], part1)
			table.insert(neighbours[part1], part0)
		end
	end

	local visited: { [BasePart]: boolean } = {}
	local function visitConnected(start: BasePart)
		visited[start] = true
		local stack = { start }
		while #stack > 0 do
			local current = table.remove(stack) :: BasePart
			for _, neighbour in neighbours[current] do
				if not visited[neighbour] then
					visited[neighbour] = true
					table.insert(stack, neighbour)
				end
			end
		end
	end

	visitConnected(root)
	for _, part in parts do
		part.Anchored = false
		if part ~= root then
			part.CanCollide = false
			part.CanTouch = false
			part.Massless = true
		end
		if not visited[part] then
			weld(root, part)
			visitConnected(part)
		end
	end
end

local function ensureCharacterParts(model: Model): (BasePart, Humanoid)
	-- Without a PrimaryPart the bounds line up with the world, so an imported
	-- mesh with a rotated root still measures its real height.
	model.PrimaryPart = nil
	local boundsCFrame, boundsSize = model:GetBoundingBox()
	local center = boundsCFrame.Position
	local bottomY = center.Y - boundsSize.Y / 2

	local existingRoot = model:FindFirstChild("HumanoidRootPart")
	if existingRoot and existingRoot:IsA("BasePart") and existingRoot.CFrame.UpVector.Y < MIN_ROOT_UP then
		-- A Humanoid turns its root upright, which would lay the body down.
		logger:Warn("The rig's HumanoidRootPart lies on its side; using an upright root instead")
		existingRoot.Name = "RigRoot"
		existingRoot = nil
	end
	local root: BasePart
	if existingRoot and existingRoot:IsA("BasePart") then
		root = existingRoot
	else
		local facing = CFrame.new(center) * CFrame.Angles(0, math.rad(PleekConfig.YawOffset), 0)
		root = createHiddenPart("HumanoidRootPart", PleekConfig.RootSize, facing)
		root.Parent = model
	end
	root.CanCollide = true
	root.RootPriority = ROOT_PRIORITY

	-- The client's Character module waits for a Head.
	if not model:FindFirstChild("Head") then
		local headHeight = center.Y + boundsSize.Y / 2 - HEAD_SIZE.Y / 2
		local headPosition = Vector3.new(center.X, headHeight, center.Z)
		local head = createHiddenPart("Head", HEAD_SIZE, root.CFrame.Rotation + headPosition)
		head.CanQuery = false
		head.Parent = model
	end

	prepareParts(model, root)

	local humanoid = model:FindFirstChildOfClass("Humanoid")
	if not humanoid then
		local newHumanoid = Instance.new("Humanoid")
		newHumanoid.RigType = Enum.HumanoidRigType.R15
		newHumanoid.Parent = model
		humanoid = newHumanoid
	end
	assert(humanoid, "Humanoid was just created")
	humanoid.AutomaticScalingEnabled = false
	humanoid.RequiresNeck = false
	humanoid.BreakJointsOnDeath = false
	if humanoid.HipHeight == 0 then
		humanoid.HipHeight = math.max(root.Position.Y - root.Size.Y / 2 - bottomY, 0)
	end

	model.PrimaryPart = root
	return root, humanoid
end

-- A player's character is animated through its Humanoid. Imported models come
-- with an AnimationController instead; keeping both leaves two owners for the
-- same bones, so its IKControls move over to the Humanoid. The server creates
-- the Animator, otherwise animations the player starts are not shown to others.
local function setUpAnimator(model: Model, humanoid: Humanoid)
	for _, descendant in model:GetDescendants() do
		if descendant:IsA("IKControl") and descendant.Parent ~= humanoid then
			-- An IKControl does nothing anywhere else.
			descendant.Parent = humanoid
		end
	end

	for _, descendant in model:GetDescendants() do
		if descendant:IsA("AnimationController") then
			descendant:Destroy()
		end
	end

	if not humanoid:FindFirstChildOfClass("Animator") then
		local animator = Instance.new("Animator")
		animator.Parent = humanoid
	end
end

--[=[
	Builds a new Pleek. The model is not parented yet.

	@return Rig? -- nil when the prefab is missing.
]=]
function Rig.Create(): Rig?
	local prefab = findPrefab()
	if not prefab then
		logger:Warn(
			"No Pleek model at ServerStorage.Content.Prefabs.{Path}",
			table.concat(PleekConfig.PrefabPath, ".")
		)
		return nil
	end

	local model = prefab:Clone()
	local height = PleekConfig.Height
	if height then
		local primaryPart = model.PrimaryPart
		model.PrimaryPart = nil
		local _, size = model:GetBoundingBox()
		model:ScaleTo(model:GetScale() * height / size.Y)
		model.PrimaryPart = primaryPart
	end

	local root, humanoid = ensureCharacterParts(model)
	humanoid.WalkSpeed = PleekConfig.StartSpeed
	-- Too heavy to jump. This also hides the jump button on phones.
	humanoid.UseJumpPower = false
	humanoid.JumpHeight = 0
	humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	humanoid.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
	setUpAnimator(model, humanoid)

	return {
		Model = model,
		Root = root,
		Humanoid = humanoid,
	}
end

return table.freeze(Rig)
