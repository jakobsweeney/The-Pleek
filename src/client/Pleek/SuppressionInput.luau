--!strict
-- SuppressionInput

--[=[
	Tells the server when the Pleek's player holds and releases the suppression key.
	The server decides whether it may be used.
]=]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Scene = ReplicatedStorage.Scene

local Maid = require(ReplicatedStorage.Util.Maid)
local Character = require(Scene.Core.Player.Character)
local Keybind = require(Scene.Core.Keybind)
local Net = require(Scene.Net)

local maid = Maid.new()

Character.BindToCharacter(function(character)
	maid:DoCleaning()
	if not character:GetAttribute("IsPleek") then
		return
	end
	maid:Add(Keybind.Bind("Suppress", {
		Start = function()
			Net.Pleek.Suppress.Fire(true)
		end,
		Stop = function()
			Net.Pleek.Suppress.Fire(false)
		end,
	}))
end)

return nil
