--!strict
-- Core
-- Detects prod/canary, server type, and current user at startup.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local isProd = game.PlaceId == 1234

export type ServerType = number

local ServerType = {
	VIPServer = 0,
	ReservedServer = 1,
	StandardServer = 2,
}

local function getServerType(): ServerType
	if game.PrivateServerId ~= "" then
		if game.PrivateServerOwnerId ~= 0 then
			return ServerType.VIPServer
		else
			return ServerType.ReservedServer
		end
	else
		return ServerType.StandardServer
	end
end

export type CoreType = {
	IS_PROD: boolean,
	IS_CANARY: boolean,
	IS_EDIT: boolean,
	SERVER_TYPE: ServerType,
	USER_ID: number,
	USER_NAME: string,
}

local Core: CoreType = {
	IS_PROD = isProd,
	IS_CANARY = not isProd,

	IS_EDIT = RunService:IsStudio() and not RunService:IsRunning(),

	SERVER_TYPE = getServerType(),

	USER_ID = if Players.LocalPlayer then Players.LocalPlayer.UserId else 0,
	USER_NAME = if Players.LocalPlayer then Players.LocalPlayer.Name else "(server)",
}

return Core