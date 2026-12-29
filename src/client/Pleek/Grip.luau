--!strict
-- Grip

--[=[
	Tells where the survivor a Pleek carries is, and moves them: pulled in after a
	grab, back during the wind-up and forward in the throw. The server's Grab decides
	who is held and when; this only shows it.
]=]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local PleekConfig = require(ReplicatedStorage.Configs.Pleek)
local ThrowSwing = require(ReplicatedStorage.Util.ThrowSwing)

-- The eyes of the player who controls the Pleek, seen from its root.
export type Eyes = {
	Position: Vector3,
	-- How far the eyes are from where they are at rest.
	Move: Vector3,
	-- Radians, up is positive.
	Pitch: number,
}

type Hold = {
	Weld: Weld,
	-- The grip without any movement.
	Rest: CFrame,
	PullFrom: CFrame,
	-- When this client saw them, by os.clock(). The server's times are already past
	-- when they arrive, which would skip the start of a movement.
	StartedAt: number,
	ThrownAt: number?,
}

local WELD_NAME = "PleekGrip"

-- Trembling at full strength, in studs, so the player feels it is ready.
local TREMBLE = 0.05
local TREMBLE_SPEED = 45

-- The survivor goes up with the view this far, or they drop out of it.
local MAX_PITCH = math.rad(35)

-- By Pleek. Not a weak table: Roblox may drop an instance from one while it still
-- exists, and the survivor would be pulled in all over again.
local holds: { [Model]: Hold } = {}

local Grip = {}

local function findWeld(root: BasePart): Weld?
	local weld = root:FindFirstChild(WELD_NAME)
	return if weld and weld:IsA("Weld") then weld else nil
end

local function smoothstep(x: number): number
	return x * x * (3 - 2 * x)
end

local function getHold(model: Model, weld: Weld): Hold
	local hold = holds[model]
	if not hold or hold.Weld ~= weld then
		local pullFrom = weld:GetAttribute("PullFrom")
		hold = {
			Weld = weld,
			Rest = weld.C0,
			PullFrom = if typeof(pullFrom) == "CFrame" then pullFrom else weld.C0,
			StartedAt = os.clock(),
			ThrownAt = nil,
		}
		holds[model] = hold
	end
	return hold
end

-- How far the survivor is pulled back by the wind-up, from 0 to 1.
local function getPull(model: Model): number
	local chargeStart = model:GetAttribute("ChargeStart")
	if typeof(chargeStart) ~= "number" then
		return 0
	end
	local throwStart = model:GetAttribute("ThrowStart")
	local now = if typeof(throwStart) == "number" then throwStart else Workspace:GetServerTimeNow()
	local charge = math.clamp((now - chargeStart) / PleekConfig.ThrowChargeTime, 0, 1)
	return ThrowSwing.GetPull(charge)
end

function Grip.GetSurvivor(model: Model): Model?
	local value = model:FindFirstChild("HeldVictim")
	local survivor = if value and value:IsA("ObjectValue") then value.Value else nil
	return if survivor and survivor:IsA("Model") then survivor else nil
end

function Grip.IsHolding(model: Model): boolean
	return Grip.GetSurvivor(model) ~= nil
end

--[=[
	Call this when a Pleek is gone.
]=]
function Grip.Forget(model: Model)
	holds[model] = nil
end

--[=[
	@return CFrame? -- The survivor's root in the world, or nil when nobody is held.
]=]
function Grip.Get(model: Model, root: BasePart): CFrame?
	local weld = if Grip.IsHolding(model) then findWeld(root) else nil
	return if weld then root.CFrame * weld.C0 else nil
end

--[=[
	Moves the survivor. Call it every frame.

	@param eyes Eyes? -- Keeps the survivor in this view. Only for the local Pleek.
	@return CFrame? -- The same as Get.
]=]
function Grip.Update(model: Model, root: BasePart, eyes: Eyes?): CFrame?
	local weld = if Grip.IsHolding(model) then findWeld(root) else nil
	if not weld then
		holds[model] = nil
		return nil
	end

	local now = os.clock()
	local hold = getHold(model, weld)
	if not hold.ThrownAt and model:GetAttribute("ThrowStart") then
		hold.ThrownAt = now
	end

	local pullIn = smoothstep(math.clamp((now - hold.StartedAt) / PleekConfig.PullInTime, 0, 1))
	local rest = hold.PullFrom:Lerp(hold.Rest, pullIn)
	local pull = getPull(model)
	local thrownAt = hold.ThrownAt
	local progress = if thrownAt then (now - thrownAt) / PleekConfig.ThrowReleaseTime else 0
	local grip = ThrowSwing.Apply(rest, pull, progress)

	if pull >= 1 and not thrownAt then
		grip = CFrame.new(math.sin(now * TREMBLE_SPEED) * TREMBLE, 0, 0) * grip
	end
	if eyes then
		-- Back to the real place by the time the hands let go: the server does not
		-- know the view.
		local follow = pullIn * (1 - smoothstep(math.clamp(progress, 0, 1)))
		local pitch = math.clamp(eyes.Pitch, 0, MAX_PITCH) * follow
		grip = CFrame.new(eyes.Position + eyes.Move * follow)
			* CFrame.Angles(pitch, 0, 0)
			* CFrame.new(-eyes.Position)
			* grip
	end
	weld.C0 = grip
	return root.CFrame * weld.C0
end

return table.freeze(Grip)
