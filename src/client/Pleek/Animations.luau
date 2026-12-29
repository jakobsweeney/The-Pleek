--!strict
-- Animations

--[=[
	Animates the Pleek while the local player controls it.

	The controlling player owns the character, so tracks played here show up for
	everyone else too. Damage is decided separately by the server.
]=]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")
local Workspace = game:GetService("Workspace")

local Util = ReplicatedStorage.Util
local Configs = ReplicatedStorage.Configs
local Scene = ReplicatedStorage.Scene

local Log = require(Util.Debug).Log
local Maid = require(Util.Maid)
local Mathf = require(Util.Math).Mathf
local Stepper = require(Util.Runtime).Stepper
local PleekConfig = require(Configs.Pleek)
local Character = require(Scene.Core.Player.Character)
local Keybind = require(Scene.Core.Keybind)

local logger = Log:ForContext("PleekAnimations")

type AnimationName = PleekConfig.AnimationName
type Tracks = { [AnimationName]: AnimationTrack }

local LOAD_TIMEOUT = 10
local FADE_TIME = 0.2
local MOVING_SPEED = 0.5
-- Higher follows speed changes faster.
local SPEED_SMOOTHING = 12
-- Smaller speed changes are not worth replicating.
local SPEED_STEP = 0.05
local GRAPH_CHECK_DELAY = 5
local CLIP_CHECK_DELAY = 3

local maid = Maid.new()

local function loadTracks(animator: Animator): Tracks
	local tracks: Tracks = {}

	for name, id in PleekConfig.Animations do
		if id == 0 then
			continue
		end

		local animation = Instance.new("Animation")
		animation.AnimationId = `rbxassetid://{id}`

		local track = animator:LoadAnimation(animation)
		track.Looped = name ~= "Attack"
		track.Priority = if name == "Attack" or name == "Dance"
			then Enum.AnimationPriority.Action
			else Enum.AnimationPriority.Movement
		tracks[name] = track
	end

	if not (tracks.Locomotion or tracks.Walk) then
		logger:Warn("No Locomotion or Walk animation ID is set in Configs.Pleek")
	end
	return tracks
end

-- Yields until the animations of this frame have been applied.
local function hasPosedBone(character: Model): boolean
	RunService.PreSimulation:Wait()

	-- The legs are also posed by IK, so they prove nothing.
	local legRoots: { Instance } = {}
	for _, descendant in character:GetDescendants() do
		if descendant:IsA("IKControl") and descendant.ChainRoot then
			table.insert(legRoots, descendant.ChainRoot)
		end
	end

	for _, descendant in character:GetDescendants() do
		if not descendant:IsA("Bone") or descendant.Transform:FuzzyEq(CFrame.identity, 1e-3) then
			continue
		end

		local isLeg = false
		for _, legRoot in legRoots do
			isLeg = isLeg or descendant == legRoot or descendant:IsDescendantOf(legRoot)
		end
		if not isLeg then
			return true
		end
	end
	return false
end

-- A graph that did not load, has another parameter name or does not match the
-- rig fails silently, so report which one it is.
-- Returns whether the graph works.
local function checkGraph(character: Model, graph: AnimationTrack): boolean
	local names = {}
	local hasParameter = false
	for name in graph:GetParameterDefaults() do
		hasParameter = hasParameter or name == PleekConfig.SpeedParameter
		table.insert(names, name)
	end

	if #names == 0 then
		logger:Warn("The graph did not load. Check that it is published and owned by the game's owner")
	elseif not hasParameter then
		logger:Warn(
			"The graph has no parameter {Parameter}; it has: {Names}",
			PleekConfig.SpeedParameter,
			table.concat(names, ", ")
		)
	elseif not hasPosedBone(character) then
		logger:Warn("The graph loaded but moves no bones. Check the clips inside it and who owns them")
	else
		logger:Info("The graph is loaded and moving the body")
		return true
	end
	return false
end

-- Tells a clip that never arrived apart from one that does not fit the rig.
local function checkClip(character: Model, name: AnimationName, track: AnimationTrack?)
	if not track then
		logger:Warn("No animation ID is set for {Name}", name)
	elseif track.Length == 0 then
		logger:Warn("{Name} did not load. Look for a red error about its ID or permissions", name)
	elseif not hasPosedBone(character) then
		logger:Warn(
			"{Name} loaded ({Length} seconds) but moves no bones, so its bone names do not match this rig",
			name,
			track.Length
		)
	else
		logger:Info("{Name} is moving the body", name)
	end
end

local function setBackpackEnabled(enabled: boolean)
	StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Backpack, enabled)
end

local function controlPleek(character: Model, humanoid: Humanoid, root: BasePart)
	-- The server swaps the character directly, so the camera has to be told.
	local camera = Workspace.CurrentCamera
	if camera then
		camera.CameraSubject = humanoid
	end

	-- Hides the hotbar, which would let the player put their attack away.
	setBackpackEnabled(false)
	maid:Add(function()
		setBackpackEnabled(true)
	end)

	local animator = character:FindFirstChildWhichIsA("Animator", true)
	if not animator then
		logger:Warn("The Pleek has no Animator")
		return
	end

	local tracks = loadTracks(animator)
	local current: AnimationTrack? = nil

	local function setLoop(name: AnimationName)
		local track = tracks[name]
		if track == current then
			return
		end
		if current then
			current:Stop(FADE_TIME)
		end
		if track then
			track:Play(FADE_TIME)
		end
		current = track
	end

	local graph: AnimationTrack? = tracks.Locomotion
	local dance = tracks.Dance
	local isMoving = false
	local smoothedSpeed = 0
	local appliedSpeed = -1

	if graph then
		local startedGraph = graph
		startedGraph:Play(FADE_TIME)
		task.delay(GRAPH_CHECK_DELAY, function()
			if not character:IsDescendantOf(Workspace) or checkGraph(character, startedGraph) then
				return
			end
			logger:Info("Using the separate Idle and Walk animations instead")
			startedGraph:Stop(FADE_TIME)
			graph = nil
			appliedSpeed = -1
			local name: AnimationName = if isMoving then "Walk" else "Idle"
			setLoop(name)

			task.wait(CLIP_CHECK_DELAY)
			if character:IsDescendantOf(Workspace) then
				name = if isMoving then "Walk" else "Idle"
				checkClip(character, name, tracks[name])
			end
		end)
	else
		setLoop("Idle")
	end

	maid:Add(Stepper.Renderstep("PleekLocomotion", function(dt: number)
		local velocity = root.AssemblyLinearVelocity
		local speed = Vector3.new(velocity.X, 0, velocity.Z).Magnitude
		smoothedSpeed = Mathf.Smooth(smoothedSpeed, speed, SPEED_SMOOTHING, dt)
		if smoothedSpeed < SPEED_STEP then
			smoothedSpeed = 0
		end

		local wasMoving = isMoving
		isMoving = smoothedSpeed > MOVING_SPEED
		if isMoving and dance and dance.IsPlaying then
			dance:Stop(FADE_TIME)
		end
		if not graph and isMoving ~= wasMoving then
			setLoop(if isMoving then "Walk" else "Idle")
			appliedSpeed = -1
		end

		if smoothedSpeed == appliedSpeed then
			return
		end
		if smoothedSpeed ~= 0 and math.abs(smoothedSpeed - appliedSpeed) < SPEED_STEP then
			return
		end
		appliedSpeed = smoothedSpeed

		if graph then
			local walkShare = math.clamp(smoothedSpeed / PleekConfig.WalkSpeed, 0, 1)
			graph:SetParameter(PleekConfig.SpeedParameter, walkShare * PleekConfig.SpeedParameterMax)
		elseif isMoving and tracks.Walk then
			tracks.Walk:AdjustSpeed(smoothedSpeed / PleekConfig.WalkAnimationSpeed)
		end
	end))

	maid:Add(Keybind.Bind("Dance", {
		Start = function()
			if not dance or isMoving then
				return
			end
			if dance.IsPlaying then
				dance:Stop(FADE_TIME)
			else
				dance:Play(FADE_TIME)
			end
		end,
	}))

	local tool = character:WaitForChild("PleekAttack", LOAD_TIMEOUT)
	if not (tool and tool:IsA("Tool")) then
		if character:IsDescendantOf(Workspace) then
			logger:Warn("The Pleek's attack did not load")
		end
		return
	end

	local nextAttack = 0
	-- Tied to the tool, which is destroyed together with the character.
	tool.Activated:Connect(function()
		local now = os.clock()
		if now < nextAttack or humanoid.Health <= 0 then
			return
		end
		nextAttack = now + PleekConfig.AttackCooldown

		local attack = tracks.Attack
		if attack then
			attack:Play(0.05)
		end
	end)
end

Character.BindToCharacter(function(character, humanoid, root)
	maid:DoCleaning()

	local model = (character :: any) :: Model
	if model:GetAttribute("IsPleek") then
		controlPleek(model, (humanoid :: any) :: Humanoid, root)
	end
end)

return nil
