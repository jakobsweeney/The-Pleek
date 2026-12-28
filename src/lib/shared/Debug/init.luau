--!strict
-- Debug
-- Vadym Maist
-- September 17, 2026

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Configs = ReplicatedStorage.Configs
local FFlags = require(Configs.FFlags.Environment)
local dbg_log_level = FFlags.dbg_log_level

local Logger = require("@self/Logger")
local Log = Logger.Configure()
    :WriteTo(Logger.RobloxOutput())
    :SetMinLogLevel(FFlags.dbg_log_level:get())
    :Create()

dbg_log_level:onChanged(function(level: number)
    Log:SetMinLogLevel(level)
end)

return {
    Logger = Logger,
    Log = Log,
}