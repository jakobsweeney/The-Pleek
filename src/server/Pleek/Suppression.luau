--!strict
-- Suppression

--[=[
	The Pleek's special ability: while its player holds the key it is silent and dark,
	and the lights of the map are off. Letting go, attacking someone or running out of
	time ends it and starts the cooldown.

	Clients read two attributes on the model: "Suppressed", and "SuppressionReadyAt",
	the server time from which it can be used again. Glow, Voice and Blackout show it.
]=]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

local PleekConfig = require(ReplicatedStorage.Configs.Pleek)

local Net = require(ServerStorage.Scene.Net)
local Rig = require(ServerStorage.Scene.Pleek.Rig)

type State = {
	Rig: Rig.Rig,
	IsOn: boolean,
	ReadyAt: number,
	-- How often it was used.
	Uses: number,
}

local states: { [Model]: State } = {}

local Suppression = {}

local function stop(state: State)
	if not state.IsOn then
		return
	end
	state.IsOn = false
	state.ReadyAt = Workspace:GetServerTimeNow() + PleekConfig.SuppressionCooldown
	state.Rig.Model:SetAttribute("SuppressionReadyAt", state.ReadyAt)
	state.Rig.Model:SetAttribute("Suppressed", nil)
end

local function start(state: State)
	local rig = state.Rig
	-- An enraged Pleek cannot hide.
	if rig.Model:GetAttribute("Enraged") then
		return
	end
	if state.IsOn or rig.Humanoid.Health <= 0 or Workspace:GetServerTimeNow() < state.ReadyAt then
		return
	end
	state.IsOn = true
	rig.Model:SetAttribute("Suppressed", true)

	state.Uses += 1
	local use = state.Uses
	task.delay(PleekConfig.SuppressionMaxTime, function()
		if state.Uses == use then
			stop(state)
		end
	end)
end

--[=[
	Gives a Pleek that is already in the Workspace the ability.
]=]
function Suppression.Equip(rig: Rig.Rig)
	states[rig.Model] = { Rig = rig, IsOn = false, ReadyAt = 0, Uses = 0 }
	rig.Model.Destroying:Once(function()
		states[rig.Model] = nil
	end)
end

--[=[
	Ends the suppression of a Pleek, if it is on.
]=]
function Suppression.Cancel(model: Model)
	local state = states[model]
	if state then
		stop(state)
	end
end

Net.Pleek.Suppress.On(function(player: Player, isPressed: boolean)
	-- Only the player who is this Pleek right now.
	local character = player.Character
	local state = character and states[character]
	if not state then
		return
	end
	if isPressed then
		start(state)
	else
		stop(state)
	end
end)

return table.freeze(Suppression)
