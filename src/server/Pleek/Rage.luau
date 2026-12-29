--!strict
-- Rage

--[=[
	The Pleek at the end of a round: at its fastest, killing with one throw and
	screaming. It cannot be suppressed meanwhile.

	Sets the attribute "Enraged" on the model. Speed and Grab read it here, Voice and
	RageView on the clients.
]=]

local ServerStorage = game:GetService("ServerStorage")

local Suppression = require(ServerStorage.Scene.Pleek.Suppression)

local Rage = {}

function Rage.IsOn(model: Model): boolean
	return model:GetAttribute("Enraged") == true
end

function Rage.Begin(model: Model)
	model:SetAttribute("Enraged", true)
	Suppression.Cancel(model)
end

function Rage.Stop(model: Model)
	model:SetAttribute("Enraged", nil)
end

return table.freeze(Rage)
