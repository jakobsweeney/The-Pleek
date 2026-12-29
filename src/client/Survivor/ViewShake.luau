--!strict
-- ViewShake

--[=[
	Knocks, shakes and lowers the first-person view of a survivor. A knock pushes the
	view and lets it spring back. Players who asked Roblox for less motion only get
	the lowering.
]=]

local GuiService = game:GetService("GuiService")
local Workspace = game:GetService("Workspace")

-- The spring that brings the view back.
local STIFFNESS = 170
local DAMPING = 15
-- A slow frame must not make the spring explode.
local MAX_STEP = 1 / 30

-- At a shake of 1.
local SHAKE_ANGLE = math.rad(2)
local SHAKE_SPEED = 14
local SHAKE_FADE = 4

-- For something heavy that hits the ground nearby. The roll goes to a random side.
local THUD_KNOCK = Vector3.new(-1, -1.2, 0)
local THUD_ROLL = 0.8

-- X is the pitch in radians, Y the height in studs and Z the roll in radians.
local offset = Vector3.zero
local speed = Vector3.zero
local shake = 0
-- The view comes back up from this many studs lower.
local lowered = 0
local lowerTime = 1
local lowerProgress = 1

local ViewShake = {}

--[=[
	@param push Vector3 -- Pitch, height and roll, per second.
	@param strength number -- How much it trembles, about 0 to 1.
]=]
function ViewShake.Knock(push: Vector3, strength: number)
	speed += push
	shake = math.max(shake, strength)
end

--[=[
	Knocks the view because something heavy hit the ground. Closer is harder.

	@param strength number -- Right next to it, about 0 to 1.
	@param range number -- Studs from which nothing is felt.
]=]
function ViewShake.Thud(position: Vector3, strength: number, range: number)
	local camera = Workspace.CurrentCamera
	if not camera then
		return
	end
	local felt = strength * (1 - (camera.CFrame.Position - position).Magnitude / range)
	if felt > 0 then
		local roll = (math.random() * 2 - 1) * THUD_ROLL
		ViewShake.Knock((THUD_KNOCK + Vector3.new(0, 0, roll)) * felt, felt)
	end
end

--[=[
	Forgets everything that is going on, for a view that starts.
]=]
function ViewShake.Reset()
	offset = Vector3.zero
	speed = Vector3.zero
	shake = 0
	lowerProgress = 1
end

--[=[
	Puts the view lower at once and lets it rise again smoothly.
]=]
function ViewShake.RiseFrom(studs: number, time: number)
	lowered = studs
	lowerTime = time
	lowerProgress = 0
end

--[=[
	Call this every frame.

	@return CFrame, number -- The turning, to put on top of the camera, and how many
	studs higher the camera belongs.
]=]
function ViewShake.Update(dt: number): (CFrame, number)
	lowerProgress = math.min(lowerProgress + dt / lowerTime, 1)
	local risen = lowerProgress * lowerProgress * (3 - 2 * lowerProgress)
	local height = -lowered * (1 - risen)

	local step = math.min(dt, MAX_STEP)
	speed += (offset * -STIFFNESS - speed * DAMPING) * step
	offset += speed * step
	shake *= math.exp(-SHAKE_FADE * dt)
	if GuiService.ReducedMotionEnabled then
		return CFrame.identity, height
	end

	local now = os.clock() * SHAKE_SPEED
	local angle = SHAKE_ANGLE * shake
	local turn = CFrame.Angles(
		offset.X + math.noise(now, 1) * angle,
		math.noise(now, 2) * angle,
		offset.Z + math.noise(now, 3) * angle
	)
	return turn, height + offset.Y
end

return table.freeze(ViewShake)
