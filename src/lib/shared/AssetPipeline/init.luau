--!strict
-- AssetPipeline
-- Vadym Maist
-- September 16, 2026

local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local DebugLog = require(ReplicatedStorage.Util.Debug).Log
local Logger = DebugLog:ForContext("ASSETPIPELINE")

local SharedContent = ReplicatedStorage.Content
local ServerContent = if RunService:IsServer() then ServerStorage.Content else nil
local Content = if RunService:IsServer() then ServerContent else SharedContent
local Prefabs = Content.Prefabs

local Assets = require("@self/assets")

local function GetPrefabFromArgs(...: string): any?
	local PrefabPath = Prefabs

	for _, path in ipairs({ ... }) do
		local FoundInstance = PrefabPath:FindFirstChild(path)
		if FoundInstance then
			PrefabPath = FoundInstance
		else
			Logger:Warn(`Prefab of {table.concat({ ... }, "/")} not found at path {PrefabPath:GetFullName() .. "." .. path}`)
			return nil
		end
	end

	return PrefabPath
end

local function GetPrefabFromPath(path: string): any?
	return GetPrefabFromArgs(table.unpack(string.split(path, "/")))
end

local function GetAssetFromArgs(...: string): string
	local AssetPath = table.concat({ ... }, "/")

	local SpriteId = Assets[AssetPath]
	if not SpriteId then
		Logger:Warn(`Asset not found for {AssetPath}`)
		return ""
	end
	return SpriteId
end

local function GetPawnModel(PawnName: string): Model?
	local PawnModel = SharedContent.Pawns:FindFirstChild(PawnName)
	if not PawnModel then
		Logger:Warn(`Pawn model '{PawnName}' does not exist`)
		return nil
	end
	return PawnModel
end

return {
	GetAssetFromArgs = GetAssetFromArgs,
	GetPrefabFromArgs = GetPrefabFromArgs,
	GetPrefabFromPath = GetPrefabFromPath,

	GetPawnModel = GetPawnModel,

	Assets = Assets,
}
