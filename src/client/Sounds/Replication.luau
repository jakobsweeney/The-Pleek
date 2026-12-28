--!strict
-- Vaist
-- Sound Replication
-- September 26, 2026

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Net = require(ReplicatedStorage.Scene.Net)
local SoundManager = require(ReplicatedStorage.Scene.Sounds)
local Log = require(ReplicatedStorage.Util.Debug).Log

local logger = Log:ForContext("Replication")

Net.Sound.PlaySound.On(function(data)
	logger:Verbose("Replicating {Sound} on {Channel}", data.Asset, data.Channel)

	local handle = SoundManager.Play(data.Channel, data.Parent, true, table.unpack(string.split(data.Asset, "/")))
	handle:DestroyAfter(data.DestroyDelay)
end)

return nil