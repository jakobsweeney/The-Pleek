--!strict
-- Attack

--[=[
	Gives the Pleek its attack.

	A Tool carries the input: Roblox already sends its activation to the server
	for mouse, touch and gamepad. The client only says "I clicked"; cooldown,
	range, facing and walls are all checked here.
]=]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

local Util = ReplicatedStorage.Util
local Configs = ReplicatedStorage.Configs

local Stepper = require(Util.Runtime).Stepper
local PleekConfig = require(Configs.Pleek)
local Rig = require(ServerStorage.Scene.Pleek.Rig)

export type GetTargets = () -> { Model }

local TOOL_NAME = "PleekAttack"

local Attack = {}

local function isReachable(rig: Rig.Rig, target: Model, targetRoot: BasePart): boolean
	local origin = rig.Root.Position
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { rig.Model, target }
	params.RespectCanCollide = true

	return Workspace:Raycast(origin, targetRoot.Position - origin, params) == nil
end

local function findVictim(rig: Rig.Rig, targets: { Model }): Humanoid?
	local origin = rig.Root.Position
	local look = rig.Root.CFrame.LookVector
	local flatLook = Vector3.new(look.X, 0, look.Z)
	local closest: Humanoid? = nil
	local closestDistance = PleekConfig.AttackRange

	for _, target in targets do
		local targetRoot = target:FindFirstChild("HumanoidRootPart")
		local humanoid = target:FindFirstChildOfClass("Humanoid")
		if not (targetRoot and targetRoot:IsA("BasePart") and humanoid) then
			continue
		end

		local offset = targetRoot.Position - origin
		local distance = offset.Magnitude
		if humanoid.Health <= 0 or distance > closestDistance then
			continue
		end

		local flatOffset = Vector3.new(offset.X, 0, offset.Z)
		-- Too close to have a direction counts as in front.
		if flatOffset.Magnitude > 1 and flatLook.Magnitude > 0 then
			if flatLook.Unit:Dot(flatOffset.Unit) < PleekConfig.AttackMinFacing then
				continue
			end
		end

		if isReachable(rig, target, targetRoot) then
			closest = humanoid
			closestDistance = distance
		end
	end

	return closest
end

--[=[
	Equips the attack on a Pleek that is already in the Workspace.

	@param rig Rig -- The Pleek that attacks.
	@param getTargets () -> { Model } -- Characters that can be hit right now.
]=]
function Attack.Equip(rig: Rig.Rig, getTargets: GetTargets)
	local tool = Instance.new("Tool")
	tool.Name = TOOL_NAME
	tool.RequiresHandle = false
	tool.CanBeDropped = false

	local nextAttack = 0

	tool.Activated:Connect(function()
		local now = os.clock()
		if now < nextAttack or rig.Humanoid.Health <= 0 then
			return
		end
		nextAttack = now + PleekConfig.AttackCooldown / math.max(Stepper.GetSpeed(), 1e-4)

		Stepper.Delay(PleekConfig.AttackWindup, function()
			if rig.Humanoid.Health <= 0 or not rig.Root:IsDescendantOf(Workspace) then
				return
			end

			local victim = findVictim(rig, getTargets())
			if victim then
				victim:TakeDamage(PleekConfig.AttackDamage)
			end
		end)
	end)

	tool.Parent = rig.Model
end

return table.freeze(Attack)
