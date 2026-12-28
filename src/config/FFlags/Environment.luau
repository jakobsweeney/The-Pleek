--!strict
-- Game

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Util = ReplicatedStorage.Util
local Value = require(Util.Value)

local Environment = {
	game_version = "0.0.1",
	game_branch = "staging",

	dbg_log_level = Value(0),
	dbg_profiling = Value(false),
	dbg_check_for_thread_yielding = Value(false),

	sv_creation_time = Value(workspace:GetServerTimeNow()),
	sv_timescale = Value(1),
}

return Environment