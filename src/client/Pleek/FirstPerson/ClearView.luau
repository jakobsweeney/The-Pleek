--!strict
-- ClearView

--[=[
	Fades the parts of a carried or thrown survivor that come too close to the
	camera, so they never fill the Pleek's view. Only on this screen.

	A running Pleek can catch up with someone it just let go of, so this goes on for
	a moment after the throw.
]=]

export type ClearView = {
	Survivor: Model?,
	Parts: { BasePart },
	-- By os.clock(), when to stop looking at a survivor who was let go.
	Until: number,
}

-- Studs between the camera and the nearest side of a part: invisible at the first,
-- normal at the second.
local HIDDEN_DISTANCE = 0.8
local VISIBLE_DISTANCE = 2
local TIME_AFTER_THROW = 1

local ClearView = {}

local function getDistance(part: BasePart, position: Vector3): number
	local offset = part.CFrame:PointToObjectSpace(position)
	local half = part.Size / 2
	return Vector3.new(
		math.max(math.abs(offset.X) - half.X, 0),
		math.max(math.abs(offset.Y) - half.Y, 0),
		math.max(math.abs(offset.Z) - half.Z, 0)
	).Magnitude
end

function ClearView.Create(): ClearView
	return { Survivor = nil, Parts = {}, Until = 0 }
end

-- Shows everything again.
function ClearView.Reset(clearView: ClearView)
	for _, part in clearView.Parts do
		part.LocalTransparencyModifier = 0
	end
	clearView.Survivor = nil
	clearView.Parts = {}
end

--[=[
	Call this every frame.

	@param survivor Model? -- Who is held now, or nil.
	@param eye Vector3 -- Where the camera is.
]=]
function ClearView.Update(clearView: ClearView, survivor: Model?, eye: Vector3)
	if survivor then
		if survivor ~= clearView.Survivor then
			ClearView.Reset(clearView)
			clearView.Survivor = survivor
			for _, descendant in survivor:GetDescendants() do
				if descendant:IsA("BasePart") then
					table.insert(clearView.Parts, descendant)
				end
			end
		end
		clearView.Until = os.clock() + TIME_AFTER_THROW
	elseif clearView.Survivor and os.clock() > clearView.Until then
		ClearView.Reset(clearView)
	end

	for _, part in clearView.Parts do
		local shown = (getDistance(part, eye) - HIDDEN_DISTANCE) / (VISIBLE_DISTANCE - HIDDEN_DISTANCE)
		part.LocalTransparencyModifier = 1 - math.clamp(shown, 0, 1)
	end
end

return table.freeze(ClearView)
