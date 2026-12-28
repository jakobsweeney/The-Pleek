--!strict
-- Timer

local Workspace = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Util = ReplicatedStorage.Util
local Log = require(Util.Debug).Log
local logger = Log:ForContext("Runtime")

local function isNan(value: number): boolean
	return value ~= value
end

local function normalizeTimeout(timeout: number?): number
	if timeout == nil or timeout == 0 or isNan(timeout :: number) then
		return 0
	end
	return timeout :: number
end

local Timer = {}
Timer.__index = Timer

export type Timer = typeof(setmetatable(
	{} :: {
		timeout: number,
		next_time: number,
	},
	Timer
))

--[=[
	@class Timer
	A one-shot, real-time expiry timer measured against `Workspace:GetServerTimeNow()`.
	"""lua
	local timer = Timer.new(5)
	while not timer:Expired() do
		task.wait()
	end
	timer:Reset() -- reuses the 5-second default
	"""
]=]

--[=[
	@param timeout number? -- default seconds until expiry, reused by `Reset()` when called with no argument
	@return Timer
	Creates a Timer that expires `timeout` seconds from now.
]=]
function Timer.new(timeout: number?): Timer
	local normalized = normalizeTimeout(timeout)
	local now = Workspace:GetServerTimeNow()

	return setmetatable({
		timeout = normalized,
		next_time = now + normalized,
	}, Timer)
end

--[=[
	@return boolean
	True once the server clock has reached the timer's target time.
]=]
function Timer.Expired(self: Timer): boolean
	return Workspace:GetServerTimeNow() >= self.next_time
end

--[=[
	Forces the timer into an expired state immediately.
]=]
function Timer.Expire(self: Timer)
	self.next_time = 0
end

--[=[
	@param timeout number? -- nil, 0, or NaN reuse the timer's default timeout
	Restarts the countdown from now, using `timeout` if given, otherwise the
	default set in `Timer.new`.
]=]
function Timer.Reset(self: Timer, timeout: number?)
	if timeout == nil and self.timeout == nil then
		logger:Error("Timer reset called without a timeout value and no default timeout set.")
		return
	end

	local resolved = normalizeTimeout(timeout)
	if resolved == 0 then
		resolved = self.timeout
	end

	self.next_time = Workspace:GetServerTimeNow() + resolved
end

return Timer