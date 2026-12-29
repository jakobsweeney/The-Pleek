--!strict
-- Grab

--[=[
	Lets the Pleek pick up a survivor and throw them.

	- Click: grab the closest survivor in front.
	- Hold the button while carrying someone: wind up.
	- Release: swing and throw. A longer wind-up throws harder.

	A Tool carries the input: Roblox already sends its press and release to the
	server. The client only says "pressed" and "released"; range, facing, walls,
	timing and damage are all decided here. Thrown does the flight and the damage.

	Clients read ObjectValue "HeldVictim" and the attributes "ChargeStart" and
	"ThrowStart" on the model, and "PullFrom" on the weld. They show the pull-in, the
	wind-up and the swing; here the survivor is in the hands at once.
]=]

local PhysicsService = game:GetService("PhysicsService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

local PleekConfig = require(ReplicatedStorage.Configs.Pleek)
local GrabTarget = require(ReplicatedStorage.Util.GrabTarget)
local ThrowSwing = require(ReplicatedStorage.Util.ThrowSwing)

local Solid = require(ServerStorage.Scene.Bodies.Solid)
local Rig = require(ServerStorage.Scene.Pleek.Rig)
local Suppression = require(ServerStorage.Scene.Pleek.Suppression)
local Thrown = require(ServerStorage.Scene.Pleek.Thrown)

export type GetTargets = () -> { Model }

type Victim = GrabTarget.Target

local TOOL_NAME = "PleekGrab"
local WELD_NAME = "PleekGrip"
local CHEST_BONE = "Torso"
-- Used when the rig has no chest bone. Studs, from the root.
local DEFAULT_CHEST = Vector3.new(0, 1.5, 0)
local CHECK_INTERVAL = 0.1
-- Studs between a thrown survivor and a wall they were held through.
local WALL_MARGIN = 1.5

local PLEEK_GROUP = "Pleek"
local HELD_GROUP = "PleekHeld"

for _, group in { PLEEK_GROUP, HELD_GROUP } do
	if not PhysicsService:IsCollisionGroupRegistered(group) then
		PhysicsService:RegisterCollisionGroup(group)
	end
end
PhysicsService:CollisionGroupSetCollidable(PLEEK_GROUP, Thrown.COLLISION_GROUP, false)
PhysicsService:CollisionGroupSetCollidable(PLEEK_GROUP, Solid.COLLISION_GROUP, false)

-- Someone who is carried must not push the Pleek out of walls. Groups can be
-- added later, so this runs again for every grab.
local function updateHeldGroup()
	for _, group in PhysicsService:GetRegisteredCollisionGroups() do
		PhysicsService:CollisionGroupSetCollidable(HELD_GROUP, group.name, false)
	end
end

local Grab = {}

-- Where a survivor is held, from the Pleek's root. They face the Pleek.
local function getHoldCFrame(rig: Rig.Rig): CFrame
	local chest = rig.Model:FindFirstChild(CHEST_BONE, true)
	local position = if chest and chest:IsA("Bone")
		then rig.Root.CFrame:PointToObjectSpace(chest.WorldPosition)
		else DEFAULT_CHEST
	return CFrame.new(position + PleekConfig.HoldOffset) * CFrame.Angles(0, math.pi, 0)
end

--[=[
	Gives a Pleek that is already in the Workspace the ability to grab.

	@param rig Rig -- The Pleek that grabs.
	@param getTargets () -> { Model } -- Characters that can be grabbed and hurt right now.
]=]
function Grab.Equip(rig: Rig.Rig, getTargets: GetTargets)
	rig.Root.CollisionGroup = PLEEK_GROUP

	local heldValue = Instance.new("ObjectValue")
	heldValue.Name = "HeldVictim"
	heldValue.Parent = rig.Model

	local tool = Instance.new("Tool")
	tool.Name = TOOL_NAME
	tool.RequiresHandle = false
	tool.CanBeDropped = false

	local held: Victim? = nil
	local weld: Weld? = nil
	local body: Thrown.Body? = nil
	local chargeStart: number? = nil
	local isThrowing = false
	local nextGrab = 0

	local function isAlive(): boolean
		return rig.Humanoid.Health > 0 and rig.Root:IsDescendantOf(Workspace)
	end

	local function setChargeStart(start: number?)
		chargeStart = start
		rig.Model:SetAttribute("ChargeStart", start)
	end

	-- Lets go. Without a velocity the survivor just drops, unhurt. "pull" is how far
	-- the wind-up of a throw went, from 0 to 1. "damage" is the share of their health.
	local function release(velocity: Vector3?, pull: number?, damage: number?)
		local victim, victimBody = held, body
		if not (victim and victimBody) then
			return
		end
		held, body = nil, nil
		heldValue.Value = nil
		setChargeStart(nil)
		isThrowing = false
		rig.Model:SetAttribute("ThrowStart", nil)
		nextGrab = os.clock() + PleekConfig.GrabCooldown
		local rest: CFrame? = nil
		if weld then
			rest = weld.C0
			weld:Destroy()
			weld = nil
		end

		if not victim.Root:IsDescendantOf(Workspace) then
			return
		end
		if isAlive() then
			if rest and pull then
				-- Only the clients moved them with the swing. Go to where they show them.
				local place = rig.Root.CFrame * ThrowSwing.Apply(rest, pull, 1)
				victim.Model:PivotTo(place * victim.Root.CFrame:Inverse() * victim.Model:GetPivot())
			end
			-- They were held through a wall when the Pleek stands close to it.
			local origin = rig.Root.Position
			local offset = victim.Root.Position - origin
			local wall = Workspace:Raycast(origin, offset, GrabTarget.GetWallParams(rig.Model, victim.Model))
			if wall then
				local distance = math.max(wall.Distance - WALL_MARGIN, 0)
				-- The whole model, or its loose arms and legs stay behind.
				victim.Model:PivotTo(victim.Model:GetPivot() + offset.Unit * (distance - offset.Magnitude))
			end
		end
		Thrown.Launch(victimBody, velocity or Vector3.zero, damage or 0, function(): boolean
			return velocity ~= nil and table.find(getTargets(), victim.Model) ~= nil
		end)
	end

	local function hold(victim: Victim)
		updateHeldGroup()
		-- Attacking gives the Pleek away.
		Suppression.Cancel(rig.Model)
		local pullFrom = rig.Root.CFrame:ToObjectSpace(victim.Root.CFrame)
		held = victim
		local newBody = Thrown.TakeControl(victim.Model, victim.Root, victim.Humanoid, HELD_GROUP)
		body = newBody

		local newWeld = Instance.new("Weld")
		newWeld.Name = WELD_NAME
		newWeld.Part0 = rig.Root
		newWeld.Part1 = victim.Root
		newWeld.C0 = getHoldCFrame(rig)
		newWeld:SetAttribute("PullFrom", pullFrom)
		newWeld.Parent = rig.Root
		weld = newWeld
		heldValue.Value = victim.Model
		-- Both bodies are one now, and the Pleek's player moves it, with the loose
		-- arms and legs.
		local owner = Players:GetPlayerFromCharacter(rig.Model)
		rig.Root:SetNetworkOwner(owner)
		for _, limb in newBody.Ragdoll.Limbs do
			limb:SetNetworkOwner(owner)
		end

		local dropTime = os.clock() + PleekConfig.MaxHoldTime
		task.spawn(function()
			while held == victim do
				local isGone = victim.Humanoid.Health <= 0 or not victim.Root:IsDescendantOf(Workspace)
				if isGone or not isAlive() or os.clock() > dropTime then
					release(nil)
					return
				end
				task.wait(CHECK_INTERVAL)
			end
		end)
	end

	tool.Activated:Connect(function()
		if not isAlive() then
			return
		end
		if held then
			if not isThrowing then
				setChargeStart(Workspace:GetServerTimeNow())
			end
			return
		end

		local now = os.clock()
		if now < nextGrab then
			return
		end
		nextGrab = now + PleekConfig.GrabCooldown
		task.wait(PleekConfig.GrabWindup)
		if held or not isAlive() then
			return
		end
		local victim = GrabTarget.Find(rig.Model, rig.Root, getTargets())
		if victim then
			hold(victim)
		end
	end)

	tool.Deactivated:Connect(function()
		-- The release of the click that grabbed them does not throw.
		local victim = held
		if not (victim and chargeStart) or isThrowing then
			return
		end
		local now = Workspace:GetServerTimeNow()
		local charge = math.clamp((now - chargeStart) / PleekConfig.ThrowChargeTime, 0, 1)
		local speed = PleekConfig.ThrowMinSpeed + (PleekConfig.ThrowMaxSpeed - PleekConfig.ThrowMinSpeed) * charge

		isThrowing = true
		Suppression.Cancel(rig.Model)
		rig.Model:SetAttribute("ThrowStart", now)
		task.wait(PleekConfig.ThrowReleaseTime)
		if held ~= victim then
			return
		end
		if not isAlive() then
			release(nil)
			return
		end
		-- Where the Pleek looks now, so it can still aim during the swing.
		local direction = rig.Root.CFrame * CFrame.Angles(math.rad(PleekConfig.ThrowLift), 0, 0)
		local isCharged = charge >= PleekConfig.ChargedFrom
		local throws = if isCharged then PleekConfig.ChargedThrowsToKill else PleekConfig.ThrowsToKill
		if rig.Model:GetAttribute("Enraged") then
			throws = 1
		end
		release(direction.LookVector * speed, ThrowSwing.GetPull(charge), 1 / throws)
	end)

	tool.Parent = rig.Model
end

return table.freeze(Grab)
