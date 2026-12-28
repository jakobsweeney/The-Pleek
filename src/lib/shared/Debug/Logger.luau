--!strict
-- Logger
-- Vadym Maist
-- September 17, 2026

local HttpService = game:GetService("HttpService")
local RunService = game:GetService("RunService")

export type LogLevel = number

local LogLevel = {
	Verbose = 0,
	Debug = 1,
	Information = 2,
	Warning = 3,
	Error = 4,
	Fatal = 5,
}

local LEVEL_NAMES: { [number]: string } = {
	[LogLevel.Verbose] = "VRB",
	[LogLevel.Debug] = "DBG",
	[LogLevel.Information] = "INF",
	[LogLevel.Warning] = "WRN",
	[LogLevel.Error] = "ERR",
	[LogLevel.Fatal] = "FTL",
}

--[=[
	@interface LogEvent
	.Level LogLevel
	.LevelName string
	.Category string?
	.Message string -- the rendered message, with placeholders already filled in
	.Template string -- the original template, before rendering
	.Args {any} -- the raw arguments passed alongside the template
	.Timestamp number
	The payload handed to every `Sink:Emit`.
]=]
export type LogEvent = {
	Level: LogLevel,
	LevelName: string,
	Category: string?,
	Message: string,
	Template: string,
	Args: { any },
	Timestamp: number,
}

--[=[
	@interface Sink
	.Emit (self: Sink, event: LogEvent) -> ()
	Anything that can receive log events. Implement this to write to a
	webhook, a DataStore, an analytics service, and so on.
]=]
export type Sink = {
	Emit: (self: Sink, event: LogEvent) -> (),
}

-- Fills a template's {Placeholder}s with args, in order of appearance.
-- "Player {Player} joined" + {"Cap"} -> "Player Cap joined"
local function renderTemplate(template: string, args: { any }): string
	local index = 0
	local ok, result = pcall(function()
		return (
			template:gsub("{[^{}]*}", function()
				index += 1
				local value = args[index]
				if value == nil then
					return "{nil}"
				end
				local vType = typeof(value)
				if vType == "string" or vType == "number" or vType == "boolean" then
					return tostring(value)
				end
				local encodeOk, encoded = pcall(function()
					return HttpService:JSONEncode(value)
				end)
				return if encodeOk then encoded else tostring(value)
			end)
		)
	end)
	return if ok then result else template
end

-- A Sink that writes events to Roblox's standard output (print/warn).
-- Line format: [Category] [LVL] Message
local function RobloxOutput(): Sink
	local sink = {} :: Sink

	function sink:Emit(event: LogEvent)
		local prefix = ""
		if event.Category then
			prefix ..= string.format(" [%s]", event.Category)
		end
		prefix ..= string.format(" [%s]", event.LevelName)

		local line = prefix .. " " .. event.Message

		if event.Level >= LogLevel.Warning then
			warn(line)
		else
			print(line)
		end
	end

	return sink
end

--[=[
	@class Logger
	A structured logger with log levels, contextual categories, and pluggable sinks.
	"""lua
	local logger = Logger.configure()
		:WriteTo(Log.RobloxOutput())
		:SetMinLogLevel(Log.LogLevel.Debug)
		:Create()

	local NetworkLog = logger:ForContext("Network")
	NetworkLog:Info("Player {Player} joined", player.Name)
	-- [Network] [INF] Player Cap joined
	"""
]=]
local Logger = {}
Logger.__index = Logger

export type Logger = typeof(setmetatable(
	{} :: {
		_sinks: { Sink },
		_minLevel: LogLevel,
		_categoryLevels: { [string]: LogLevel },
		_category: string?,
	},
	Logger
))

--[=[
	@private
	@param sinks {Sink}
	@param minLevel LogLevel
	@param categoryLevels {[string]: LogLevel}
	@param category string?
	@return Logger
	Constructs a Logger object. Use `Logger.configure()` instead of calling this directly.
]=]
function Logger.new(
	sinks: { Sink },
	minLevel: LogLevel,
	categoryLevels: { [string]: LogLevel },
	category: string?
): Logger
	return setmetatable({
		_sinks = sinks,
		_minLevel = minLevel,
		_categoryLevels = categoryLevels,
		_category = category,
	}, Logger)
end

--[=[
	@param level LogLevel
	@return Logger
	Sets the minimum log level. Called on a logger obtained through `ForContext`,
	this overrides the level for that category only — every other category keeps
	using the shared/parent level.
]=]
function Logger.SetMinLogLevel(self: Logger, level: LogLevel): Logger
	if self._category then
		self._categoryLevels[self._category] = level
	else
		self._minLevel = level
	end
	return self
end

--[=[
	@param category string
	@return Logger
	Returns a child logger tagged with a category. Nested contexts are
	joined with a dot:
	"""lua
	local ReplicationLog = Log:ForContext("Network"):ForContext("Replication")
	-- category: "Network.Replication"
	"""
]=]
function Logger.ForContext(self: Logger, category: string): Logger
	local combined = if self._category then self._category .. "." .. category else category
	return Logger.new(self._sinks, self._minLevel, self._categoryLevels, combined)
end

--[=[
	@private
	@return LogLevel
	Returns this logger's effective minimum level: its own category
	override if one was set, otherwise the parent/config level.
]=]
function Logger._effectiveMinLevel(self: Logger): LogLevel
	if self._category and self._categoryLevels[self._category] ~= nil then
		return self._categoryLevels[self._category]
	end
	return self._minLevel
end

--[=[
	@param level LogLevel
	@return boolean
	Checks whether a message at this level would actually be written —
	useful for skipping expensive formatting when the level is disabled:
	"""lua
	if NetworkLog:IsEnabled(Log.LogLevel.Verbose) then
		NetworkLog:Verbose("Dump: {Data}", ExpensiveDump())
	end
	"""
]=]
function Logger.IsEnabled(self: Logger, level: LogLevel): boolean
	return level >= self:_effectiveMinLevel()
end

--[=[
	@private
	Renders the template, builds a LogEvent, and dispatches it to every
	connected sink, provided the level is enabled.
]=]
function Logger._write(self: Logger, level: LogLevel, template: string, ...: any)
	if not self:IsEnabled(level) then
		return
	end

	local args = { ... }
	local event: LogEvent = {
		Level = level,
		LevelName = LEVEL_NAMES[level] or "???",
		Category = self._category,
		Message = renderTemplate(template, args),
		Template = template,
		Args = args,
		Timestamp = os.time(),
	}

	for _, sink in self._sinks do
		local ok, err = pcall(function()
			sink:Emit(event)
		end)
		if not ok then
			warn("[Log] Sink error: " .. tostring(err))
		end
	end
end

--[=[
	@param template string -- e.g. "Player {Player} joined"
	@param ... any -- values substituted into the placeholders, in order
	Writes a message at the `Verbose` level (VRB) — the most detailed trace.
]=]
function Logger.Verbose(self: Logger, template: string, ...: any)
	self:_write(LogLevel.Verbose, template, ...)
end

--[=[
	@param template string
	@param ... any
	Writes a message at the `Debug` level (DBG).
]=]
function Logger.Debug(self: Logger, template: string, ...: any)
	self:_write(LogLevel.Debug, template, ...)
end

--[=[
	@param template string
	@param ... any
	Writes a message at the `Information` level (INF) — regular informational events.
]=]
function Logger.Info(self: Logger, template: string, ...: any)
	self:_write(LogLevel.Information, template, ...)
end

--[=[
	@param template string
	@param ... any
	Writes a message at the `Warning` level (WRN).
]=]
function Logger.Warn(self: Logger, template: string, ...: any)
	self:_write(LogLevel.Warning, template, ...)
end

--[=[
	@param template string
	@param ... any
	Writes a message at the `Error` level (ERR) — a non-fatal error.
]=]
function Logger.Error(self: Logger, template: string, ...: any)
	self:_write(LogLevel.Error, template, ...)
end

--[=[
	@param template string
	@param ... any
	Writes a message at the `Fatal` level (FTL) and immediately calls
	`error()`, unwinding the current thread.
]=]
function Logger.Fatal(self: Logger, template: string, ...: any)
	self:_write(LogLevel.Fatal, template, ...)
	error(renderTemplate(template, { ... }), 2)
end

--[=[
	@class LoggerConfiguration
	A builder used to assemble a `Logger`. Get an instance through
	`Logger.configure()` or `Log.Configure()`:
	"""lua
	local logger = Log.Configure()
		:WriteTo(Log.RobloxOutput())
		:SetMinLogLevel(Log.LogLevel.Information)
		:Create()
	"""
]=]
local LoggerConfiguration = {}
LoggerConfiguration.__index = LoggerConfiguration

export type LoggerConfiguration = typeof(setmetatable(
	{} :: {
		_sinks: { Sink },
		_minLevel: LogLevel,
		_categoryLevels: { [string]: LogLevel },
	},
	LoggerConfiguration
))

--[=[
	@return LoggerConfiguration
	Creates a new configuration. The default level is `Debug` in Studio
	and `Information` in a live game (decided via `RunService:IsStudio()`).
]=]
function LoggerConfiguration.new(): LoggerConfiguration
	return setmetatable({
		_sinks = {},
		_minLevel = if RunService:IsStudio() then LogLevel.Debug else LogLevel.Information,
		_categoryLevels = {},
	}, LoggerConfiguration)
end

--[=[
	@param sink Sink
	@return LoggerConfiguration
	Connects a sink that events will be written to. Can be called more
	than once, to write to several places at once (console + webhook, etc).
]=]
function LoggerConfiguration.WriteTo(self: LoggerConfiguration, sink: Sink): LoggerConfiguration
	table.insert(self._sinks, sink)
	return self
end

--[=[
	@param level LogLevel
	@return LoggerConfiguration
	Sets the minimum log level for the logger this configuration will produce.
]=]
function LoggerConfiguration.SetMinLogLevel(self: LoggerConfiguration, level: LogLevel): LoggerConfiguration
	self._minLevel = level
	return self
end

--[=[
	@return Logger
	Builds and returns the finished `Logger`. If no sink was connected via
	`:WriteTo`, `RobloxOutput()` is added by default.
]=]
function LoggerConfiguration.Create(self: LoggerConfiguration): Logger
	if #self._sinks == 0 then
		table.insert(self._sinks, RobloxOutput())
	end
	return Logger.new(self._sinks, self._minLevel, self._categoryLevels, nil)
end

-- A "static" method on Logger — an alias for LoggerConfiguration.new()
Logger.configure = LoggerConfiguration.new

--[=[
	@class Log
	A global facade over `Logger` — analogous to `@rbxts/log`'s default
	export. Holds one "current" logger (`defaultLogger`), which the static
	methods `Log.Info`, `Log.Warn`, and so on write through.
	"""lua
	local Log = require(path.to.Log)
	local Logger = Log.Logger

	Log.SetLogger(
		Logger.configure()
			:WriteTo(Log.RobloxOutput())
			:Create()
	)

	Log.Info("Hello, Log!")
	"""
]=]
local Log = {}
Log.Logger = Logger
Log.LoggerConfiguration = LoggerConfiguration
Log.LogLevel = LogLevel

local defaultLogger: Logger = LoggerConfiguration.new():WriteTo(RobloxOutput()):Create()

--[=[
	@return LoggerConfiguration
	Alias for `Logger.configure()`, so you can write
	`Log.Configure():WriteTo(...):Create()` without a separate `Logger` import.
]=]
function Log.Configure(): LoggerConfiguration
	return LoggerConfiguration.new()
end

--[=[
	@return Sink
	Factory for a sink that writes to Roblox's standard output
	(`print`/`warn` in Studio's Output panel, or the server log).
]=]
function Log.RobloxOutput(): Sink
	return RobloxOutput()
end

--[=[
	@param logger Logger
	Replaces the global logger used by `Log.Info`/`Log.Warn`/`Log:ForContext`, etc.
]=]
function Log.SetLogger(logger: Logger)
	defaultLogger = logger
end

--[=[
	@return Logger
	Returns the current global logger.
]=]
function Log.GetLogger(): Logger
	return defaultLogger
end

--[=[
	@param category string
	@return Logger
	Returns a logger tagged with a category, created from the current
	global logger. Equivalent to `Log.GetLogger():ForContext(category)`.
]=]
function Log:ForContext(category: string): Logger
	return defaultLogger:ForContext(category)
end

--[=[
	@param template string
	@param ... any
	Writes a `Verbose` message through the global logger.
]=]
function Log.Verbose(template: string, ...: any)
	defaultLogger:Verbose(template, ...)
end

--[=[
	@param template string
	@param ... any
	Writes a `Debug` message through the global logger.
]=]
function Log.Debug(template: string, ...: any)
	defaultLogger:Debug(template, ...)
end

--[=[
	@param template string
	@param ... any
	Writes an `Information` message through the global logger.
]=]
function Log.Info(template: string, ...: any)
	defaultLogger:Info(template, ...)
end

--[=[
	@param template string
	@param ... any
	Writes a `Warning` message through the global logger.
]=]
function Log.Warn(template: string, ...: any)
	defaultLogger:Warn(template, ...)
end

--[=[
	@param template string
	@param ... any
	Writes an `Error` message through the global logger.
]=]
function Log.Error(template: string, ...: any)
	defaultLogger:Error(template, ...)
end

--[=[
	@param template string
	@param ... any
	Writes a `Fatal` message through the global logger and unwinds the
	thread (`error()`).
]=]
function Log.Fatal(template: string, ...: any)
	defaultLogger:Fatal(template, ...)
end

return Log