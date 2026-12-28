--!strict
-- Vaist
-- Sound Replication
-- September 26, 2026

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Net = require(ReplicatedStorage.Scene.Net)
local SoundManager = require(ReplicatedStorage.Scene.Sounds)
local Log = require(ReplicatedStorage.Util.Debug).Log

local logger = Log:ForContext("REPLICATION")

Net.Sound.PlaySound.On(function(Data)
	logger:Verbose(`Replicating once: {Data.Asset}`)

	local handle = SoundManager.Play(Data.Channel, Data.Parent, true, table.unpack(string.split(Data.Asset, "/")))
	handle:Destroy(Data.DestroyDelay)
end)

return nil
