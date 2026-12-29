--!strict
-- Revives

--[=[
	Sells revives. A purchase stays open until the revive is really used, so Roblox
	keeps it for a player who leaves before that: it comes back when they rejoin.

	Roblox allows one ProcessReceipt in the whole game. Another product for sale has
	to be handled here too.

	Clients read Player.Revives, how many are bought and not used yet.
]=]

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Log = require(ReplicatedStorage.Util.Debug).Log
local RoundConfig = require(ReplicatedStorage.Configs.Round)

local logger = Log:ForContext("Revives")

type ReceiptInfo = {
	PlayerId: number,
	PurchaseId: string,
	ProductId: number,
}

local POLL_INTERVAL = 0.25

-- Purchases by ID. Roblox can report the same one twice.
local open: { [string]: Player } = {}
local used: { [string]: true } = {}

local Revives = {}

local function updateCount(player: Player)
	local count = 0
	for _, owner in open do
		if owner == player then
			count += 1
		end
	end
	player:SetAttribute("Revives", count)
end

local function processReceipt(info: ReceiptInfo): Enum.ProductPurchaseDecision
	if info.ProductId ~= RoundConfig.ReviveProductId then
		logger:Warn("Nothing handles product {Product}", info.ProductId)
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end

	local id = info.PurchaseId
	local player = Players:GetPlayerByUserId(info.PlayerId)
	if player and not used[id] then
		open[id] = player
		updateCount(player)
		-- Roblox allows waiting here for as long as the server runs.
		while open[id] == player and player.Parent == Players do
			task.wait(POLL_INTERVAL)
		end
		if open[id] == player then
			open[id] = nil
		end
	end
	return if used[id]
		then Enum.ProductPurchaseDecision.PurchaseGranted
		else Enum.ProductPurchaseDecision.NotProcessedYet
end

function Revives.AreForSale(): boolean
	return RoundConfig.ReviveProductId > 0
end

function Revives.Has(player: Player): boolean
	for _, owner in open do
		if owner == player then
			return true
		end
	end
	return false
end

--[=[
	Uses up one bought revive.

	@return boolean -- false when the player has none.
]=]
function Revives.Use(player: Player): boolean
	for id, owner in open do
		if owner == player then
			used[id] = true
			open[id] = nil
			updateCount(player)
			return true
		end
	end
	return false
end

if Revives.AreForSale() then
	MarketplaceService.ProcessReceipt = processReceipt :: any
end

return table.freeze(Revives)
