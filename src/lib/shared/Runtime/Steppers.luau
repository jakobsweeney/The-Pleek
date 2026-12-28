--!strict
-- Stepper

local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Packages = ReplicatedStorage.Packages
local Signal = require(Packages.Signal)

local Configs = ReplicatedStorage.Configs
local Environment = require(Configs.FFlags.Environment)

local Util = ReplicatedStorage.Util
local Log = require(Util.Debug).Log
local logger = Log:ForContext("Runtime")

local MIN_TIMESCALE = 1e-4

export type StepCallback = (dt: number) -> ()
export type StepKind = "Renderstep" | "Heartbeat"

local localTimescaleChanged = Signal.new()
local localTimescale = 0
local time = 0
local syncedTime = 0
local dbg_profiling_enabled = Environment.dbg_profiling:get()

local function getSpeed(): number
	return Environment.sv_timescale:get()
end

local function safeSpeed(): number
	return math.max(getSpeed(), MIN_TIMESCALE)
end

local function hasYielded(callback: () -> ()): boolean
	local thread = coroutine.create(callback)
	coroutine.resume(thread)
	return coroutine.status(thread) ~= "dead"
end

--[=[
	Sets the local (client-only) timescale and fires `LocalTimescaleChanged`
	if it actually changed. This is separate from the server-synced
	timescale (`GetSpeed`) — use it for purely local, client-side effects.
]=]
local function setLocalTimescale(value: number)
	if value == localTimescale then
		return
	end

	logger:Debug("Timescale changed from {From} to {To}", localTimescale, value)
	localTimescale = value
	localTimescaleChanged:Fire()
end

-- Shared body for Renderstep/Heartbeat: profiling wrapper + optional
-- yield-check, scaled by the current timescale. Pulled out so the two
-- connectors don't duplicate this logic line-for-line.
local function runStep(kind: StepKind, label: string, callback: StepCallback, dt: number)
	if dbg_profiling_enabled then
		debug.profilebegin(label)
	end

	local scaledDt = dt * getSpeed()

	if Environment.dbg_check_for_thread_yielding:get() then
		local didNotYield = not hasYielded(function()
			callback(scaledDt)
		end)
		if not didNotYield then
			logger:Error("{Kind} yielded under label {Label}", kind, label)
		end
		assert(didNotYield, string.format("%s yielded under label %s", kind, label))
	else
		callback(scaledDt)
	end

	if dbg_profiling_enabled then
		debug.profileend()
	end
end

local function connectStep(signal: RBXScriptSignal, kind: StepKind, label: string, callback: StepCallback): RBXScriptConnection
	logger:Debug("{Kind} registered: {Label}", kind, label)
	return signal:Connect(function(dt: number)
		runStep(kind, label, callback, dt)
	end)
end

local Stepper = {
	LocalTimescaleChanged = localTimescaleChanged,
	SetLocalTimescale = setLocalTimescale,
	GetSpeed = getSpeed,
}

--[=[
	@param label string -- used for profiling and yield-check error messages
	@param callback (dt: number) -> ()
	@return RBXScriptConnection
	Connects `callback` to RenderStepped, scaling `dt` by the current
	server-synced timescale.
]=]
function Stepper.Renderstep(label: string, callback: StepCallback): RBXScriptConnection
	return connectStep(RunService.RenderStepped, "Renderstep", label, callback)
end

--[=[
	@param label string
	@param callback (dt: number) -> ()
	@return RBXScriptConnection
	Connects `callback` to Heartbeat, scaling `dt` by the current
	server-synced timescale.
]=]
function Stepper.Heartbeat(label: string, callback: StepCallback): RBXScriptConnection
	return connectStep(RunService.Heartbeat, "Heartbeat", label, callback)
end

--[=[
	@param duration number
	@param callback () -> ()
	Schedules `callback` after `duration` real seconds, adjusted for the
	timescale at the moment this is called. If the timescale changes again
	before the delay fires, the delay does NOT re-adjust — it's scaled once.
]=]
function Stepper.Delay(duration: number, callback: () -> ())
	task.delay(duration / safeSpeed(), callback)
end

--[=[
	@param duration number
	@return boolean -- always true; mirrors task.wait's return for drop-in use
	Yields for `duration` real seconds, adjusted for the current timescale.
	Same one-shot caveat as `Delay`: the wait doesn't re-adjust mid-yield.
]=]
function Stepper.Wait(duration: number): boolean
	task.wait(duration / safeSpeed())
	return true
end

function Stepper.GetTime(): number
	return time
end

function Stepper.GetSyncedTime(): number
	return syncedTime
end

--[=[
	@param dt number
	Advances the internal clock. Call this once per Heartbeat, from
	whatever drives your simulation loop.
]=]
function Stepper.UpdateHeartbeat(dt: number)
	local timescale = getSpeed()
	time += dt * timescale
	syncedTime = Workspace:GetServerTimeNow() * timescale
end

Environment.dbg_profiling:onChanged(function()
    dbg_profiling_enabled = Environment.dbg_profiling:get()
end)

return Stepper