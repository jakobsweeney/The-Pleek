--!strict
-- Vaist
-- Sound
-- September 26, 2026

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local Workspace = game:GetService("Workspace")

local Util = ReplicatedStorage.Util
local Configs = ReplicatedStorage.Configs

local Runtime = require(Util.Runtime)
local Mathf = require(Util.Math).Mathf
local Log = require(Util.Debug).Log

local SoundChannels = require(Configs.Sound.SoundChannels)
local SoundManifest = require(Configs.Sound.SoundManifest)
local SoundPresets = require(Configs.Sound.SoundPresets)
local Environment = require(Configs.FFlags.Environment)

local Stepper = Runtime.Stepper
local setProperty = Runtime.RawLib.instance_newindex

local logger = Log:ForContext("Sounds")

local DEFAULT_ROLLOFF_MIN = 10
local DEFAULT_ROLLOFF_MAX = 10000
local REGION_END_TRIM = 0.01

local NON_PLAYER_KEYS: { [string]: boolean } = {
	preset = true,
	FadeIn = true,
	RollOffMinDistance = true,
	RollOffMaxDistance = true,
}

export type SoundNode = {
	_sound: number?,
	preset: string?,
	_region: { number }?,
	_regions: { number }?,
	Looping: boolean?,
	Volume: number?,
	RollOffMinDistance: number?,
	RollOffMaxDistance: number?,
	FadeIn: number?,
	[string]: any,
}

type ChannelData = {
	Volume: number,
	Channels: { [string]: ChannelData },
}

type Fade = {
	Volume: number,
	Start: number,
	Finish: number,
	Kind: "in" | "out",
}

local function create(className: string, properties: { [string]: any }, parent: Instance?): any
	local instance = Instance.new(className)
	for key, value in properties do
		setProperty(instance, key, value)
	end
	setProperty(instance, "Parent", parent)
	return instance
end

local function wire(source: Instance, target: Instance)
	create("Wire", { SourceInstance = source, TargetInstance = target }, source)
end

local SoundChannel = {}
SoundChannel.__index = SoundChannel

type SoundChannelFields = {
	Name: string,
	Fader: AudioFader,
	Listener: AudioListener,
	_baseVolume: number,
	_mix: number,
}
export type SoundChannel = typeof(setmetatable({} :: SoundChannelFields, SoundChannel))

local channels: { [string]: SoundChannel } = {}

function SoundChannel._apply(self: SoundChannel)
	setProperty(self.Fader, "Volume", self._baseVolume * self._mix)
end

function SoundChannel.SetVolume(self: SoundChannel, volume: number)
	self._baseVolume = volume
	self:_apply()
end

function SoundChannel.SetMix(self: SoundChannel, mix: number)
	self._mix = mix
	self:_apply()
end

local function buildChannel(name: string, data: ChannelData, output: Instance)
	logger:Debug("Building audio channel {Channel}", name)

	local fader: AudioFader = create("AudioFader", { Name = name, Volume = data.Volume }, SoundService)
	wire(fader, output)

	local listener: AudioListener =
		create("AudioListener", { Name = name, AudioInteractionGroup = name }, Workspace.CurrentCamera)
	wire(listener, fader)

	channels[name] = setmetatable({
		Name = name,
		Fader = fader,
		Listener = listener,
		_baseVolume = data.Volume,
		_mix = 1,
	}, SoundChannel)

	for childName, childData in data.Channels do
		buildChannel(childName, childData, fader)
	end
end

local function getChannel(name: string): SoundChannel
	local channel = channels[name]
	assert(channel, `unknown sound channel "{name}"`)
	return channel
end

local candidateCache: { [string]: { SoundNode } } = {}
local propsCache: { [SoundNode]: { [string]: any } } = {}
local lastRegion: { [SoundNode]: number } = {}

-- A path names either one sound or a group of sounds
local function getCandidates(key: string, path: { string }): { SoundNode }
	local cached = candidateCache[key]
	if cached then
		return cached
	end

	local node: any = SoundManifest
	for _, segment in path do
		node = node[segment]
		assert(node ~= nil, `invalid sound path "{key}" (missing "{segment}")`)
	end

	local candidates: { SoundNode } = {}
	if node._sound ~= nil then
		table.insert(candidates, node)
	else
		for _, child in node do
			table.insert(candidates, child)
		end
	end
	assert(#candidates > 0, `sound group "{key}" has no children`)

	candidateCache[key] = candidates
	return candidates
end

local function getProps(node: SoundNode): { [string]: any }
	local cached = propsCache[node]
	if cached then
		return cached
	end

	local props: { [string]: any } = {}
	if node.preset then
		local preset = (SoundPresets :: any)[node.preset]
		if preset then
			for key, value in preset do
				props[key] = value
			end
		else
			logger:Warn("Unknown sound preset {Preset}", node.preset)
		end
	end

	for key, value in node :: { [any]: any } do
		if type(key) == "string" and string.sub(key, 1, 1) ~= "_" then
			props[key] = value
		end
	end

	propsCache[node] = props
	return props
end

local function pickRegion(node: SoundNode, regions: { number }): NumberRange
	local count = #regions
	local last = lastRegion[node]
	local pick: number

	if last and count > 1 then
		pick = math.random(1, count - 1)
		if pick >= last then
			pick += 1
		end
	else
		pick = math.random(1, count)
	end
	lastRegion[node] = pick

	local start = if pick == 1 then 0 else regions[pick - 1]
	return NumberRange.new(start, regions[pick] - REGION_END_TRIM)
end

local SoundHandle = {}
SoundHandle.__index = SoundHandle

type SoundHandleFields = {
	Player: AudioPlayer,
	BaseSpeed: number,
	Destroyed: boolean,
	_fade: Fade?,
	_ancestryConn: RBXScriptConnection?,
	_delayThread: thread?,
}
export type SoundHandle = typeof(setmetatable({} :: SoundHandleFields, SoundHandle))

local activeHandles: { [SoundHandle]: true } = {}
local fadingHandles: { [SoundHandle]: true } = {}

function SoundHandle.Play(self: SoundHandle)
	if not self.Destroyed then
		self.Player:Play()
	end
end

function SoundHandle._startFade(self: SoundHandle, kind: "in" | "out", volume: number, duration: number)
	local now = Stepper.GetTime()
	self._fade = { Volume = volume, Start = now, Finish = now + duration, Kind = kind }
	fadingHandles[self] = true
end

function SoundHandle.FadeOut(self: SoundHandle, duration: number?)
	if not self.Destroyed then
		self:_startFade("out", self.Player.Volume, duration or 1)
	end
end

function SoundHandle._cancelDelay(self: SoundHandle)
	if self._delayThread then
		task.cancel(self._delayThread)
		self._delayThread = nil
	end
end

function SoundHandle._finalize(self: SoundHandle)
	if self.Destroyed then
		return
	end
	self.Destroyed = true

	activeHandles[self] = nil
	fadingHandles[self] = nil
	self:_cancelDelay()

	if self._ancestryConn then
		self._ancestryConn:Disconnect()
		self._ancestryConn = nil
	end

	self.Player:Stop()
	self.Player:Destroy()
end

function SoundHandle.Destroy(self: SoundHandle, fadeTime: number?)
	if self.Destroyed then
		return
	end

	if fadeTime == nil then
		self:_finalize()
		return
	end

	self:_cancelDelay()
	self:FadeOut(fadeTime)
end

function SoundHandle.DestroyAfter(self: SoundHandle, delayTime: number?)
	if self.Destroyed then
		return
	end

	if delayTime == nil then
		self:_finalize()
		return
	end

	self:_cancelDelay()
	self._delayThread = task.delay(delayTime / Stepper.GetSpeed(), function()
		self._delayThread = nil
		self:_finalize()
	end)
end

local SoundManager = {}

function SoundManager.SetChannelMix(channelName: string, mix: number)
	getChannel(channelName):SetMix(mix)
end

local function getEmitter(parent: BasePart, channelName: string): AudioEmitter
	local name = `Emitter_{channelName}`
	local existing = parent:FindFirstChild(name)
	if existing then
		return existing :: AudioEmitter
	end
	return create("AudioEmitter", { Name = name, AudioInteractionGroup = channelName }, parent)
end

function SoundManager.Play(channelName: string, parent: BasePart?, autoPlay: boolean, ...: string): SoundHandle
	local path = { ... }
	local key = table.concat(path, "/")
	logger:Verbose("Playing {Sound} on {Channel}", key, channelName)

	local channel = getChannel(channelName)
	local candidates = getCandidates(key, path)
	local node = candidates[math.random(1, #candidates)]
	local props = getProps(node)

	local player: AudioPlayer = create("AudioPlayer", {
		Name = `A_{key}`,
		Asset = `rbxassetid://{node._sound}`,
	}, parent or SoundService)

	for property, value in props do
		if not NON_PLAYER_KEYS[property] then
			local ok, err = pcall(setProperty, player, property, value)
			if not ok then
				logger:Warn("Could not set {Property} on {Sound}: {Error}", property, key, err)
			end
		end
	end

	if node._regions then
		setProperty(player, "PlaybackRegion", pickRegion(node, node._regions))
	elseif node._region then
		local region = NumberRange.new(node._region[1], node._region[2] - REGION_END_TRIM)
		setProperty(player, "PlaybackRegion", region)
	end

	if parent then
		local emitter = getEmitter(parent, channelName)
		emitter:SetDistanceAttenuation({
			[props.RollOffMinDistance or DEFAULT_ROLLOFF_MIN] = 1,
			[props.RollOffMaxDistance or DEFAULT_ROLLOFF_MAX] = 0,
		})
		wire(player, emitter)
	else
		wire(player, channel.Fader)
	end

	local handle: SoundHandle = setmetatable({
		Player = player,
		BaseSpeed = player.PlaybackSpeed,
		Destroyed = false,
		_fade = nil :: Fade?,
		_ancestryConn = nil :: RBXScriptConnection?,
		_delayThread = nil :: thread?,
	}, SoundHandle)

	activeHandles[handle] = true
	setProperty(player, "PlaybackSpeed", handle.BaseSpeed * Stepper.GetSpeed())

	handle._ancestryConn = player.AncestryChanged:Connect(function(_, newParent)
		if newParent == nil then
			handle:_finalize()
		end
	end)

	if props.FadeIn then
		local volume = player.Volume
		setProperty(player, "Volume", 0)
		handle:_startFade("in", volume, props.FadeIn)
	end

	if autoPlay then
		player:Play()
	end

	return handle
end

local audioOutput = create("AudioDeviceOutput", {}, SoundService)

for name, data in SoundChannels :: { [string]: ChannelData } do
	buildChannel(name, data, audioOutput)
end

Environment.sv_timescale:onChanged(function(speed: number)
	for handle in activeHandles do
		setProperty(handle.Player, "PlaybackSpeed", handle.BaseSpeed * speed)
	end
end)

Stepper.Renderstep("SoundMixing", function()
	local now = Stepper.GetTime()

	for handle in fadingHandles do
		local fade = handle._fade :: Fade
		local finished = now >= fade.Finish

		if finished and fade.Kind == "out" then
			handle:_finalize()
			continue
		end

		local alpha = if finished then 1 else Mathf.Map(now, fade.Start, fade.Finish, 0, 1)
		local gain = if fade.Kind == "in" then alpha else 1 - alpha
		setProperty(handle.Player, "Volume", fade.Volume * gain)

		if finished then
			handle._fade = nil
			fadingHandles[handle] = nil
		end
	end
end)

return SoundManager