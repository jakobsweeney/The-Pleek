--!strict
-- Jiggle

--[=[
	Makes the loose parts of every Pleek wobble with SmartBone2.

	- PARTS says what wobbles and how much.
	- Chains connects the bones to SmartBone2.
	- This module starts SmartBone2, finds the Pleeks and runs it every frame.

	SmartBone2 is not in the repository. It may be anywhere in ReplicatedStorage.
	Never add leg bones or Hips to PARTS; Pleek/Feet moves those.
]=]

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Log = require(ReplicatedStorage.Util.Debug).Log

local Chains = require("@self/Chains")

local logger = Log:ForContext("PleekJiggle")

type Part = {
	-- First bone of each chain; the bones below it follow. All bones in one
	-- entry must have the same parent bone.
	Bones: { string },
	Settings: Chains.Settings,
}

-- Elasticity: how hard it springs back. Lower is floppier and slower.
-- Damping: 0 to 1, how quickly the wobble dies down. Higher also trails more.
-- Stiffness: 0 to 1, how far it may bend. 1 does not bend at all.
local PARTS: { Part } = {
	{
		Bones = { "Fan_L", "Fan_Mid", "Fan_R" },
		Settings = { Elasticity = 5.5, Damping = 0.08, Stiffness = 0.65 },
	},
	{
		Bones = { "Stalk_1" },
		Settings = { Elasticity = 6, Damping = 0.05, Stiffness = 0.75 },
	},
	{
		Bones = { "Feeler_1" },
		Settings = { Elasticity = 10, Damping = 0.06, Stiffness = 0.82 },
	},
	-- One bone, so the whole clump moves together.
	{
		Bones = { "Bristles" },
		Settings = { Elasticity = 3.5, Damping = 0.04, Stiffness = 0.8 },
	},
	{
		Bones = { "Tendrils_1_A", "Tendrils_2_A", "Tendrils_4_A" },
		Settings = { Elasticity = 3.5, Damping = 0.05, Stiffness = 0.65 },
	},
	-- The short one under the hips.
	{
		Bones = { "Tendrils_3_A" },
		Settings = { Elasticity = 5.5, Damping = 0.05, Stiffness = 0.65 },
	},
}

local TAG = "Pleek"
local FIND_ATTEMPTS = 50
local FIND_INTERVAL = 0.2

local pleeks: { [Instance]: { Chains.Group } } = {}
local folder: Folder

local function findSmartBone(): ModuleScript?
	for _, instance in ReplicatedStorage:GetDescendants() do
		if
			instance:IsA("ModuleScript")
			and string.find(string.lower(instance.Name), "smartbone", 1, true)
			and instance:FindFirstChild("Components")
			and instance:FindFirstChild("Dependencies")
		then
			return instance
		end
	end
	return nil
end

local function startSmartBone(): boolean
	local module = findSmartBone()
	if not module then
		logger:Warn("SmartBone2 is not in ReplicatedStorage, so nothing jiggles")
		return false
	end
	local success, result = pcall(function()
		local smartBone = (require :: any)(module)
		-- Another script may have started it already.
		if not smartBone.Running then
			smartBone.Start()
		end
	end)
	if not success then
		logger:Warn("SmartBone2 did not start: {Error}", tostring(result))
	end
	return success
end

local function findBones(model: Instance, names: { string }): { Bone }?
	local bones: { Bone } = {}
	for _, name in names do
		local bone = model:FindFirstChild(name, true)
		if not (bone and bone:IsA("Bone")) then
			return nil
		end
		table.insert(bones, bone)
	end
	return bones
end

local function createGroup(model: Instance, part: Part): Chains.Group?
	-- The rig can arrive a moment after the model.
	for _ = 1, FIND_ATTEMPTS do
		if not pleeks[model] then
			return nil
		end
		local bones = findBones(model, part.Bones)
		if bones then
			return Chains.Create(bones, part.Settings, folder)
		end
		task.wait(FIND_INTERVAL)
	end
	logger:Warn("{Model} is missing one of the bones {Bones}", model.Name, table.concat(part.Bones, ", "))
	return nil
end

local function onPleekAdded(model: Instance)
	-- A display copy in the map can carry the tag too.
	if pleeks[model] or not model:GetAttribute("IsPleek") then
		return
	end
	local groups: { Chains.Group } = {}
	pleeks[model] = groups

	for _, part in PARTS do
		local group = createGroup(model, part)
		if pleeks[model] ~= groups then
			if group then
				Chains.Destroy(group)
			end
			return
		end
		if group then
			table.insert(groups, group)
		end
	end
end

local function onPleekRemoved(model: Instance)
	local groups = pleeks[model]
	if groups then
		pleeks[model] = nil
		for _, group in groups do
			Chains.Destroy(group)
		end
	end
end

local function start()
	if not startSmartBone() then
		return
	end

	folder = Instance.new("Folder")
	folder.Name = "PleekJiggle"
	folder.Parent = Workspace

	CollectionService:GetInstanceAddedSignal(TAG):Connect(onPleekAdded)
	CollectionService:GetInstanceRemovedSignal(TAG):Connect(onPleekRemoved)
	for _, instance in CollectionService:GetTagged(TAG) do
		task.spawn(onPleekAdded, instance)
	end

	-- After the animation, which would overwrite the bones, and before physics.
	RunService.PreSimulation:Connect(function()
		for _, groups in pleeks do
			for _, group in groups do
				Chains.Update(group)
			end
		end
	end)
end

-- Starting SmartBone2 can yield, and the other modules should not wait for it.
task.spawn(start)

return nil
