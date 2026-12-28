--!nocheck
--[=[
	@class Tween

	A network-replicated wrapper around Roblox tweens.

	Constructing a [Tween] on the **client** just hands you back a real
	`Tween` from `TweenService:Create` - use its normal `Play` / `Pause`
	/ `Cancel` API directly.

	Constructing one on the **server** returns a lightweight proxy with
	its own [Tween:Play], [Tween:QueuePlay], [Tween:Pause] and
	[Tween:Stop] methods, which replicate the corresponding command to
	clients.
]=]

local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local IS_CLIENT = RunService:IsClient()
local Net = if IS_CLIENT then require(ReplicatedStorage.Scene.Net) else require(game:GetService("ServerStorage").Scene.Net)

export type PropertyTable = { [string]: any }
local latestFinish: { [Instance]: number } = {}

--[=[
	@within Tween
	@private
	Flattens a real `TweenInfo` into the plain struct Blink's
	`TweenInfoData` expects (`Enum` values become their `.Name` string,
	since Blink enums are sent as plain strings).
]=]
local function serializeTweenInfo(tweenInfo: TweenInfo)
	return {
		Time = tweenInfo.Time,
		EasingStyle = tweenInfo.EasingStyle.Name,
		EasingDirection = tweenInfo.EasingDirection.Name,
		RepeatCount = tweenInfo.RepeatCount,
		Reverses = tweenInfo.Reverses,
		DelayTime = tweenInfo.DelayTime,
	}
end

--[=[
	@within Tween
	@private
	Rebuilds a real `TweenInfo` from the struct Blink delivered.
]=]
local function deserializeTweenInfo(data): TweenInfo
	return TweenInfo.new(
		data.Time,
		Enum.EasingStyle[data.EasingStyle],
		Enum.EasingDirection[data.EasingDirection],
		data.RepeatCount,
		data.Reverses,
		data.DelayTime
	)
end

--[=[
	@within Tween
	@private
	Directly assigns a property table onto an instance. Used server-side
	to snap the instance to its final tweened values once a broadcast
	tween finishes, since the server never actually runs the tween
	itself.
]=]
local function assignProperties(instance: Instance, properties: PropertyTable)
	for property, value in properties do
		(instance :: any)[property] = value
	end
end

local Tween = {}
Tween.__index = Tween

export type Tween = typeof(setmetatable(
	{} :: {
		Paused: boolean,
		Stopped: boolean,
		_instance: Instance,
		_properties: PropertyTable,
		_tweenInfo: TweenInfo,
	},
	Tween
))

--[=[
	@within Tween
	@param instance -- The instance to tween.
	@param tweenInfo -- Standard `TweenInfo` describing the animation curve.
	@param properties -- Property name -> target value.
	@return Tween

	Constructs a tween. See the [Tween] class docs for how the return
	value differs between client and server.
]=]
function Tween.new(instance: Instance, tweenInfo: TweenInfo, properties: PropertyTable): Tween
	if IS_CLIENT then
		return (TweenService:Create(instance, tweenInfo, properties) :: any) :: Tween
	end

	return setmetatable({
		Paused = false,
		Stopped = false,
		_instance = instance,
		_properties = properties,
		_tweenInfo = tweenInfo,
	}, Tween) :: Tween
end

--[=[
	@within Tween
	@param shouldYield -- If true, yields the calling thread until the tween finishes.
	@param targetPlayer -- If given, only that player's client runs the tween.

	Runs the tween immediately.
]=]
function Tween:Play(shouldYield: boolean?, targetPlayer: Player?)
	self:_internalPlay(shouldYield, targetPlayer, false)
end

--[=[
	@within Tween
	@param shouldYield -- If true, yields the calling thread until the tween finishes.
	@param targetPlayer -- If given, only that player's client queues the tween.

	Queues the tween to start automatically the instant the previous
	tween on the same instance finishes, instead of starting right away.
	Behaves exactly like [Tween:Play] once it actually starts - the only
	difference is when the client is told to start it, which is decided
	up front on the server. Firing this repeatedly in a short window can
	let clients drift out of sync, so fire it as close as possible to
	when you actually want it to begin.
]=]
function Tween:QueuePlay(shouldYield: boolean?, targetPlayer: Player?)
	self:_internalPlay(shouldYield, targetPlayer, true)
end

--[=[
	@within Tween
	@param targetPlayer -- If given, only that player's client pauses.

	Pauses the tween.
]=]
function Tween:Pause(targetPlayer: Player?)
	local instance = self._instance
	if not targetPlayer then
		self.Paused = true
		Net.Tween_PauseTween.FireAll({ Instance = instance })
	else
		Net.Tween_PauseTween.Fire(targetPlayer, { Instance = instance })
	end
end

--[=[
	@within Tween
	@param targetPlayer -- If given, only that player's client stops.

	Stops the tween outright (as opposed to pausing it).
]=]
function Tween:Stop(targetPlayer: Player?)
	local instance = self._instance
	if not targetPlayer then
		self.Stopped = true
		Net.Tween_StopTween.FireAll({ Instance = instance })
	else
		Net.Tween_StopTween.Fire(targetPlayer, { Instance = instance })
	end
end

--[=[
	@within Tween
	@private
	Shared implementation behind [Tween:Play] and [Tween:QueuePlay].
]=]
function Tween:_internalPlay(shouldYield: boolean?, targetPlayer: Player?, queue: boolean?)
	local tweenInfo = self._tweenInfo
	local instance = self._instance
	local properties = self._properties

	local waitTime = tweenInfo.Time * (if tweenInfo.RepeatCount ~= 0 then tweenInfo.RepeatCount else 1) * (if tweenInfo.Reverses then 2 else 1)
	local finishTime = os.time() + waitTime

	latestFinish[instance] = latestFinish[instance] or os.time() -- cannot be nil
	queue = queue or false
	self.Paused = false

	local data = {
		Instance = instance,
		Info = serializeTweenInfo(tweenInfo),
		Properties = properties,
	}

	if not targetPlayer and not queue then
		latestFinish[instance] = finishTime
		Net.Tween_RunTween.FireAll(data)
	elseif queue and not targetPlayer then
		waitTime += latestFinish[instance] - os.time()
		latestFinish[instance] = finishTime + (latestFinish[instance] - os.time())
		Net.Tween_QueueTween.FireAll(data)
	elseif queue then
		Net.Tween_QueueTween.Fire(targetPlayer :: Player, data)
	else
		Net.Tween_RunTween.Fire(targetPlayer :: Player, data)
	end

	if targetPlayer then
		return
	end

	local function finishAndAssign()
		local elapsed, existingFinish = 0, latestFinish[instance]
		repeat
			task.wait(0.1)
			elapsed += 0.1
		until elapsed >= waitTime or self.Stopped

		if latestFinish[instance] == existingFinish then
			latestFinish[instance] = nil -- nothing re-tweened this instance since we started waiting
		end

		if not self.Paused then
			assignProperties(instance, properties)
		end
	end

	if shouldYield then
		finishAndAssign()
	else
		task.spawn(finishAndAssign)
	end
end

if IS_CLIENT then
	local runningTweens: { [Instance]: Tween } = {}

	--[=[
		@within Tween
		@private
		@client
		Plays (or queues) a replicated tween on the client, cancelling
		whatever was previously running on the same instance.
	]=]
	local function runTween(instance: Instance?, tweenInfo: TweenInfo, properties: PropertyTable, queued: boolean)
		if not instance then
			return
		end

		local finishTime = os.time() + tweenInfo.Time
		latestFinish[instance] = latestFinish[instance] or os.time() -- cannot be nil

		local existingFinish = latestFinish[instance]
		if queued and latestFinish[instance] >= os.time() then
			local waitTime = latestFinish[instance] - os.time()
			latestFinish[instance] = finishTime + waitTime
			existingFinish = latestFinish[instance]
			task.wait(waitTime)
		else
			latestFinish[instance] = finishTime
		end

		if runningTweens[instance] then
			(runningTweens[instance] :: any):Cancel() -- stop the previous tween so this one can run
		end

		local tween = TweenService:Create(instance, tweenInfo, properties)
		runningTweens[instance] = (tween :: any) :: Tween
		tween:Play()

		task.wait(tweenInfo.Time)
		if latestFinish[instance] == existingFinish then
			latestFinish[instance] = nil -- nothing re-tweened this instance while we waited
		end
		if runningTweens[instance] == (tween :: any) then
			runningTweens[instance] = nil
		end
	end

	Net.Tween_PauseTween.On(function(data)
		local tween = data.Instance and runningTweens[data.Instance]
		if tween then
			(tween :: any):Pause()
		else
			warn("Tween being paused does not exist")
		end
	end)

	Net.Tween_StopTween.On(function(data)
		local tween = data.Instance and runningTweens[data.Instance]
		if tween then
			(tween :: any):Cancel()
			runningTweens[data.Instance :: Instance] = nil
		else
			warn("Tween being stopped does not exist")
		end
	end)

	Net.Tween_RunTween.On(function(data)
		runTween(data.Instance, deserializeTweenInfo(data.Info), data.Properties, false)
	end)

	Net.Tween_QueueTween.On(function(data)
		runTween(data.Instance, deserializeTweenInfo(data.Info), data.Properties, true)
	end)
end

return { new = Tween.new }