--!strict
-- GrabHighlight

--[=[
	Outlines the survivor a click would pick up right now. Only the Pleek's own
	player sees it.
]=]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local PleekConfig = require(ReplicatedStorage.Configs.Pleek)
local RoundConfig = require(ReplicatedStorage.Configs.Round)
local GrabTarget = require(ReplicatedStorage.Util.GrabTarget)

export type GrabHighlight = {
	Highlight: Highlight,
	WasHolding: boolean,
	-- By os.clock().
	ReadyAt: number,
	NextSearch: number,
}

local COLOR = Color3.fromRGB(255, 70, 50)
local FILL_TRANSPARENCY = 0.75
-- Seconds. Every frame would be a waste.
local SEARCH_INTERVAL = 0.05

local GrabHighlight = {}

local function getTargets(): { Model }
	local targets: { Model } = {}
	for _, dummy in CollectionService:GetTagged(GrabTarget.DUMMY_TAG) do
		if dummy:IsA("Model") and dummy:IsDescendantOf(Workspace) then
			table.insert(targets, dummy)
		end
	end
	-- Roles stay for a moment after the round is decided.
	if Workspace:GetAttribute("RoundPhase") == "Playing" or not RoundConfig.Enabled then
		for _, player in Players:GetPlayers() do
			local character = player.Character
			if character and player:GetAttribute("Role") == "Survivor" then
				table.insert(targets, character)
			end
		end
	end
	return targets
end

function GrabHighlight.Create(): GrabHighlight
	local highlight = Instance.new("Highlight")
	highlight.Name = "PleekGrabHighlight"
	highlight.FillColor = COLOR
	highlight.FillTransparency = FILL_TRANSPARENCY
	highlight.OutlineColor = COLOR
	-- Not through walls, or over the Pleek's own hands.
	highlight.DepthMode = Enum.HighlightDepthMode.Occluded
	highlight.Enabled = false
	highlight.Parent = Workspace.Terrain
	return { Highlight = highlight, WasHolding = false, ReadyAt = 0, NextSearch = 0 }
end

function GrabHighlight.Destroy(state: GrabHighlight)
	state.Highlight:Destroy()
end

local function show(state: GrabHighlight, model: Model?)
	state.Highlight.Adornee = model
	state.Highlight.Enabled = model ~= nil
end

--[=[
	Call this when the Pleek tries to grab, which it cannot do again for a moment.
]=]
function GrabHighlight.StartCooldown(state: GrabHighlight)
	state.ReadyAt = os.clock() + PleekConfig.GrabCooldown
end

--[=[
	Call this every frame.
]=]
function GrabHighlight.Update(state: GrabHighlight, model: Model, root: BasePart, isHolding: boolean)
	if state.WasHolding and not isHolding then
		GrabHighlight.StartCooldown(state)
	end
	state.WasHolding = isHolding

	local now = os.clock()
	if isHolding or now < state.ReadyAt then
		show(state, nil)
		return
	end
	if now >= state.NextSearch then
		state.NextSearch = now + SEARCH_INTERVAL
		local target = GrabTarget.Find(model, root, getTargets())
		show(state, if target then target.Model else nil)
	end
end

return table.freeze(GrabHighlight)
