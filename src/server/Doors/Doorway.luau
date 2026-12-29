--!strict
-- Doorway

--[=[
	Measures a door and makes the invisible wall that fills its doorway as far as it
	is shut. The wall is what stops the Pleek and its grabs, so a door with a window or
	gaps works as well.
]=]

local Workspace = game:GetService("Workspace")

export type Doorway = {
	-- The middle of the door. X is along its width, Y up and Z through it.
	Box: CFrame,
	Size: Vector3,
}

-- Studs. Something fast could slip through a thinner wall.
local MIN_THICKNESS = 1

local Doorway = {}

local folder = Instance.new("Folder")
folder.Name = "DoorWalls"
folder.Parent = Workspace

--[=[
	Works out which way a door faces from its shape, because models are often built
	lying down or sideways.
]=]
function Doorway.Measure(door: PVInstance): Doorway
	local box: CFrame
	local size: Vector3
	if door:IsA("Model") then
		box, size = door:GetBoundingBox()
	else
		local part = door :: BasePart
		box, size = part.CFrame, part.Size
	end

	local axes = {
		{ Direction = box.XVector, Length = size.X },
		{ Direction = box.YVector, Length = size.Y },
		{ Direction = box.ZVector, Length = size.Z },
	}
	table.sort(axes, function(a, b)
		return math.abs(a.Direction.Y) > math.abs(b.Direction.Y)
	end)
	local up, width, thickness = axes[1], axes[2], axes[3]
	if thickness.Length > width.Length then
		width, thickness = thickness, width
	end

	local upDirection = if up.Direction.Y < 0 then -up.Direction else up.Direction
	return {
		Box = CFrame.fromMatrix(box.Position, width.Direction, upDirection),
		Size = Vector3.new(width.Length, up.Length, math.max(thickness.Length, MIN_THICKNESS)),
	}
end

--[=[
	@return Part -- Lets everything through until CanCollide is turned on.
]=]
function Doorway.CreateWall(doorway: Doorway): Part
	local wall = Instance.new("Part")
	wall.Name = "DoorWall"
	wall.Anchored = true
	wall.CanCollide = false
	wall.CanTouch = false
	wall.CastShadow = false
	wall.Transparency = 1
	wall.Size = doorway.Size
	wall.CFrame = doorway.Box
	wall.Parent = folder
	return wall
end

--[=[
	Makes the wall as high as the shut part of the door, and solid.

	@param gap number -- How high the opening is, in studs.
	@param isBelow boolean -- Whether the opening is below the door, or above it.
]=]
function Doorway.SetGap(doorway: Doorway, wall: Part, gap: number, isBelow: boolean)
	wall.Size = Vector3.new(wall.Size.X, math.max(doorway.Size.Y - gap, 0.05), wall.Size.Z)
	wall.CFrame = doorway.Box * CFrame.new(0, if isBelow then gap / 2 else -gap / 2, 0)
	wall.CanCollide = true
end

return table.freeze(Doorway)
