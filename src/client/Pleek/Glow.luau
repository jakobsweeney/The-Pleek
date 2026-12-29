--!strict
-- Glow

--[=[
	Fades the glow of every Pleek away while it is suppressed, and back afterwards.
	The glow is the EmissiveStrength of the SurfaceAppearances in the model.
]=]

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Maid = require(ReplicatedStorage.Util.Maid)
local PleekConfig = require(ReplicatedStorage.Configs.Pleek)

local TAG = "Pleek"
local FADE = TweenInfo.new(PleekConfig.SuppressionFadeTime, Enum.EasingStyle.Sine)

local maids: { [Instance]: Maid.Maid } = {}

local function onPleekAdded(instance: Instance)
	-- A display copy in the map can carry the tag too.
	if maids[instance] or not instance:GetAttribute("IsPleek") then
		return
	end
	local maid = Maid.new()
	maids[instance] = maid

	-- How strong each surface normally glows.
	local strengths: { [SurfaceAppearance]: number } = {}

	local function fade(surface: SurfaceAppearance)
		local goal = if instance:GetAttribute("Suppressed") then 0 else strengths[surface]
		TweenService:Create(surface, FADE, { EmissiveStrength = goal }):Play()
	end

	-- Parts of the model can arrive later.
	local function add(descendant: Instance)
		if descendant:IsA("SurfaceAppearance") and not strengths[descendant] then
			strengths[descendant] = descendant.EmissiveStrength
			if instance:GetAttribute("Suppressed") then
				fade(descendant)
			end
		end
	end

	maid:Add(instance.DescendantAdded:Connect(add))
	for _, descendant in instance:GetDescendants() do
		add(descendant)
	end
	maid:Add(instance:GetAttributeChangedSignal("Suppressed"):Connect(function()
		for surface in strengths do
			fade(surface)
		end
	end))
end

local function onPleekRemoved(instance: Instance)
	local maid = maids[instance]
	if maid then
		maids[instance] = nil
		maid:DoCleaning()
	end
end

CollectionService:GetInstanceAddedSignal(TAG):Connect(onPleekAdded)
CollectionService:GetInstanceRemovedSignal(TAG):Connect(onPleekRemoved)
for _, instance in CollectionService:GetTagged(TAG) do
	onPleekAdded(instance)
end

return nil
