--!strict
-- Blackout

--[=[
	Turns off every light in the map while a Pleek is suppressed, and the lights on
	the Pleek itself: Lights, neon parts and glowing surfaces. Lights that survivors
	carry stay on, and so do the ones tagged "StaysLit", like those of the doors. Glow does the surfaces of the Pleek.
]=]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local DoorConfig = require(ReplicatedStorage.Configs.Doors)
local PleekConfig = require(ReplicatedStorage.Configs.Pleek)

type Dimmed = {
	Property: string,
	-- What it was before the blackout.
	Value: any,
}

local TAG = "Pleek"
local FADE = TweenInfo.new(PleekConfig.SuppressionFadeTime, Enum.EasingStyle.Sine)

local dimmed: { [Instance]: Dimmed } = {}
local isDark = false
-- Goes up with every change, so an old fade does not clean up after a newer one.
local changes = 0
local addedConnection: RBXScriptConnection? = nil

local function fade(instance: Instance, property: string, value: any)
	TweenService:Create(instance, FADE, { [property] = value }):Play()
end

local function isOnCharacter(instance: Instance, pleekToo: boolean): boolean
	for _, player in Players:GetPlayers() do
		local character = player.Character
		if character and instance:IsDescendantOf(character) then
			return pleekToo or not character:GetAttribute("IsPleek")
		end
	end
	return false
end

local function staysLit(instance: Instance): boolean
	local parent = instance.Parent
	return instance:HasTag(DoorConfig.StaysLitTag)
		or (instance:IsA("Light") and parent ~= nil and parent:HasTag(DoorConfig.StaysLitTag))
end

local function dim(instance: Instance)
	local property: string
	local dark: any
	if instance:IsA("Light") then
		property, dark = "Brightness", 0
	elseif instance:IsA("BasePart") and instance.Material == Enum.Material.Neon then
		property, dark = "Color", Color3.new(0, 0, 0)
	elseif instance:IsA("SurfaceAppearance") then
		property, dark = "EmissiveStrength", 0
	else
		return
	end
	if staysLit(instance) or isOnCharacter(instance, property == "EmissiveStrength") then
		return
	end

	-- Still fading back from the last time: then the value now is not the real one.
	if not dimmed[instance] then
		dimmed[instance] = { Property = property, Value = (instance :: any)[property] }
	end
	fade(instance, property, dark)
end

local function turnOff()
	-- Parts of the map can still arrive while it is dark.
	addedConnection = Workspace.DescendantAdded:Connect(dim)
	for _, descendant in Workspace:GetDescendants() do
		dim(descendant)
	end
end

local function turnOn()
	if addedConnection then
		addedConnection:Disconnect()
		addedConnection = nil
	end
	for instance, before in dimmed do
		fade(instance, before.Property, before.Value)
	end
	local change = changes
	task.delay(FADE.Time + 0.1, function()
		if changes == change then
			table.clear(dimmed)
		end
	end)
end

local function update()
	local wantsDark = false
	for _, model in CollectionService:GetTagged(TAG) do
		if model:GetAttribute("Suppressed") and model:IsDescendantOf(Workspace) then
			wantsDark = true
		end
	end
	if wantsDark == isDark then
		return
	end
	isDark = wantsDark
	changes += 1
	if isDark then
		turnOff()
	else
		turnOn()
	end
end

local function onPleekAdded(instance: Instance)
	instance:GetAttributeChangedSignal("Suppressed"):Connect(update)
	update()
end

CollectionService:GetInstanceAddedSignal(TAG):Connect(onPleekAdded)
-- A Pleek who leaves must not take the light with it.
CollectionService:GetInstanceRemovedSignal(TAG):Connect(update)
for _, instance in CollectionService:GetTagged(TAG) do
	onPleekAdded(instance)
end

return nil
