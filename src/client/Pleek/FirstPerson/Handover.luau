--!strict
-- Handover

--[=[
	Bridges the moment after a throw. The survivor is free on this screen a little
	before the server's throw arrives, and would drop and then jump back up.
]=]

export type Handover = {
	Survivor: Model?,
	IsThrown: boolean,
	-- By os.clock(), when the survivor was let go.
	ReleasedAt: number,
}

-- Seconds the server's throw may take to arrive.
local MAX_WAIT = 0.25

local Handover = {}

function Handover.Create(): Handover
	return { Survivor = nil, IsThrown = false, ReleasedAt = 0 }
end

--[=[
	Call this every frame, before the physics.

	@param survivor Model? -- Who is held now, or nil.
	@param isThrowing boolean -- Whether the throwing swing is going on.
]=]
function Handover.Update(handover: Handover, survivor: Model?, isThrowing: boolean)
	if survivor then
		handover.Survivor = survivor
		handover.IsThrown = isThrowing
		handover.ReleasedAt = os.clock()
		return
	end

	local released = handover.Survivor
	if not released then
		return
	end
	local root = released:FindFirstChild("HumanoidRootPart")
	-- A throw always starts upwards, so that is the server's.
	local hasArrived = root and root:IsA("BasePart") and root.AssemblyLinearVelocity.Y > 1
	if not handover.IsThrown or hasArrived or os.clock() - handover.ReleasedAt > MAX_WAIT then
		handover.Survivor = nil
		return
	end

	for _, part in released:GetDescendants() do
		if part:IsA("BasePart") and part.AssemblyRootPart == part then
			part.AssemblyLinearVelocity *= Vector3.new(1, 0, 1)
		end
	end
end

return table.freeze(Handover)
