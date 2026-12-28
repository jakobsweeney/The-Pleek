--!strict
-- Vaist
-- Sound
-- September 26, 2026

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local Workspace = game:GetService("Workspace")

local Configs = ReplicatedStorage.Configs
local SoundData = Configs.Sound

local Util = ReplicatedStorage.Util

local soundChannels = require(SoundData.SoundChannels)
local soundManifest = require(SoundData.SoundManifest)
local soundPresets = require(SoundData.SoundPresets)
local Timescale = require(Util.Runtime).Stepper
local RawLib = require(Util.Runtime).RawLib
local SharedState = require(Configs.FFlags.Environment)
local mathf = require(Util.Math).Mathf
local Log = require(Util.Debug).Log

local instance_newindex = RawLib.instance_newindex

local logger = Log:ForContext("SOUNDS")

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

type Channel = {
	Volume: number,
	Channels: { [string]: Channel },
}

type Fade = {
	Volume: number,
	Start: number,
	Finish: number,
	Kind: "in" | "out",
}

local function wire(source: Instance, target: Instance)
	local w = Instance.new("Wire")
	instance_newindex(w, "SourceInstance", source)
	instance_newindex(w, "TargetInstance", target)
	instance_newindex(w, "Parent", source)
	return w
end

type SoundChannelFields = {
	Name: string,
	Fader: AudioFader,
	Listener: AudioListener,
	_baseVolume: number,
	_mix: number,
}

local SoundChannel = {}
SoundChannel.__index = SoundChannel
export type SoundChannel = typeof(setmetatable({} :: SoundChannelFields, SoundChannel))

local channels: { [string]: SoundChannel } = {}

function SoundChannel:SetVolume(volume: number)
	self._baseVolume = volume
	instance_newindex(self.Fader, "Volume", volume * self._mix)
end

function SoundChannel:SetMix(mix: number)
	self._mix = mix
	instance_newindex(self.Fader, "Volume", self._baseVolume :: number * mix)
end

local function buildChannel(name: string, data: Channel, parentFader: Instance): SoundChannel
	logger:Debug(`Building audio channel: {name}`)

	local fader = Instance.new("AudioFader")
	instance_newindex(fader, "Name", name)
	instance_newindex(fader, "Volume", data.Volume)
	instance_newindex(fader, "Parent", SoundService)
	wire(fader, parentFader)

	local listener = Instance.new("AudioListener")
	instance_newindex(listener, "Name", name)
	instance_newindex(listener, "AudioInteractionGroup", name)
	instance_newindex(listener, "Parent", Workspace.CurrentCamera)
	wire(listener, fader)

	local self = setmetatable({
		Name = name,
		Fader = fader,
		Listener = listener,
		_baseVolume = data.Volume,
		_mix = 1,
	}, SoundChannel)

	channels[name] = self

	for childName, childData in data.Channels do
		buildChannel(childName, childData, fader)
	end

	return self
end

type SoundHandleFields = {
	Player: AudioPlayer,
	BaseSpeed: number,
	Destroyed: boolean,
	_ancestryConn: RBXScriptConnection?,
	_delayThread: thread?,
}

local SoundHandle = {}
SoundHandle.__index = SoundHandle
export type SoundHandle = typeof(setmetatable({} :: SoundHandleFields, SoundHandle))

local activePlayers: { [AudioPlayer]: SoundHandle } = {}
local activeFades: { [AudioPlayer]: Fade } = {}

function SoundHandle.Play(self: SoundHandle)
	if self.Destroyed then
		return
	end
	self.Player:Play()
end

function SoundHandle.FadeOut(self: SoundHandle, duration: number?)
	if self.Destroyed then
		return
	end
	local now = Timescale.GetTime()
	activeFades[self.Player] = {
		Volume = self.Player.Volume,
		Start = now,
		Finish = now + (duration or 1),
		Kind = "out",
	}
end

function SoundHandle._finalize(self: SoundHandle)
	if self.Destroyed then
		return
	end
	self.Destroyed = true

	activePlayers[self.Player] = nil
	activeFades[self.Player] = nil

	if self._delayThread then
		task.cancel(self._delayThread)
		self._delayThread = nil
	end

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

	self._delayThread = task.delay(fadeTime / Timescale.GetSpeed(), function()
		self._delayThread = nil
		self:_finalize()
	end)
end

-- Single global timescale hook instead of one subscription per sound.
SharedState.sv_timescale:onChanged(function(speed: number)
	for player, handle in activePlayers do
		instance_newindex(player, "PlaybackSpeed", handle.BaseSpeed * speed)
	end
end)

-- Single mixer loop: only touches players that are actually fading.
Timescale.Renderstep("SoundMixing", function()
	local now = Timescale.GetTime()

	for player, fade in activeFades do
		if fade.Finish <= now then
			activeFades[player] = nil
			if fade.Kind == "out" then
				local handle = activePlayers[player]
				if handle then
					handle:_finalize()
				else
					player:Destroy()
				end
			else
				instance_newindex(player, "Volume", fade.Volume)
			end
		else
			local t = mathf.Map(now, fade.Start, fade.Finish, 0, 1)
			instance_newindex(player, "Volume", if fade.Kind == "out" then fade.Volume * (1 - t) else fade.Volume * t)
		end
	end
end)

local pathCache: { [string]: any } = {}
local groupValuesCache: { [any]: { SoundNode } } = {}
local propsCache: { [SoundNode]: { [string]: any } } = {}
local regionState: { [SoundNode]: number } = {}

local function walkPath(path: { string }): (any, string)
	local key = table.concat(path, "/")
	local cached = pathCache[key]
	if cached ~= nil then
		return cached, key
	end

	local node: any = soundManifest
	for _, segment in path do
		node = node[segment]
		assert(node ~= nil, `invalid sound path "{key}" (missing "{segment}")`)
	end

	pathCache[key] = node
	return node, key
end

local function resolveNode(path: { string }): SoundNode
	local node = walkPath(path)

	if (node :: SoundNode)._sound ~= nil then
		return node :: SoundNode
	end

	local values = groupValuesCache[node]
	if not values then
		local collected: { SoundNode } = {}
		for _, v: SoundNode in node :: { [any]: SoundNode } do
			table.insert(collected, v)
		end
		values = collected
		groupValuesCache[node] = collected
	end

	assert(#values > 0, `sound group "{table.concat(path, "/")}" has no children`)
	return values[math.random(1, #values)]
end

local function getResolvedProps(node: SoundNode): { [string]: any }
	local cached = propsCache[node]
	if cached then
		return cached
	end

	local props: { [string]: any } = {}

	if node.preset then
		local preset = (soundPresets :: any)[node.preset]
		if preset then
			for k, v in preset do
				props[k] = v
			end
		end
	end

	for k, v in node :: { [string]: any } do
		if type(k) == "string" and k:sub(1, 1) ~= "_" then
			props[k] = v
		end
	end

	propsCache[node] = props
	return props
end

local function pickRegionIndex(node: SoundNode, count: number): number
	if count <= 1 then
		regionState[node] = 1
		return 1
	end

	local last = regionState[node]
	local pick: number
	repeat
		pick = math.random(1, count)
	until pick ~= last

	regionState[node] = pick
	return pick
end

local function applyRegion(player: AudioPlayer, node: SoundNode, regions: { number })
	local pick = pickRegionIndex(node, #regions)
	local start = if pick == 1 then 0 else regions[pick - 1]
	instance_newindex(player, "PlaybackRegion", NumberRange.new(start, regions[pick] - 0.01))
end

local SoundManager = {}

function SoundManager.SetChannelMix(channelName: string, mix: number)
	local channel = channels[channelName]
	assert(channel, `unknown sound channel "{channelName}"`)
	channel:SetMix(mix)
end

local function flushCaches()
	table.clear(pathCache)
	table.clear(groupValuesCache)
	table.clear(propsCache)
	table.clear(regionState)
end

function SoundManager.Play(channelName: string, parent: BasePart?, autoPlay: boolean, ...: string): SoundHandle
	local path = { ... }
	logger:Verbose(`Playing sound: {table.concat(path, "/")} on channel: {channelName}`)

	local channel = channels[channelName]
	assert(channel, `unknown sound channel "{channelName}"`)

	local node = resolveNode(path)

	local emitter: AudioEmitter? = nil
	if parent then
		local existing = parent:FindFirstChild(`Emitter_{channelName}`)
		if existing then
			emitter = existing :: AudioEmitter
		else
			local e = Instance.new("AudioEmitter")
			instance_newindex(e, "Name", `Emitter_{channelName}`)
			instance_newindex(e, "AudioInteractionGroup", channelName)
			instance_newindex(e, "Parent", parent)
			emitter = e
		end
	end

	local assetId = `rbxassetid://{node._sound}`

	local player = Instance.new("AudioPlayer")
	instance_newindex(player, "Asset", assetId)
	instance_newindex(player, "Name", `A_{table.concat(path, "/")}`)
	instance_newindex(player, "Parent", parent or SoundService)

	local props = getResolvedProps(node)
	local applied, err = pcall(function()
		for key, value in props do
			if key == "preset" then
				continue
			elseif key == "RollOffMinDistance" or key == "RollOffMaxDistance" then
				if not emitter then
					continue
				end

				emitter:SetDistanceAttenuation({
					[props.RollOffMinDistance or 10] = 1,
					[props.RollOffMaxDistance or 10000] = 0,
				})
			else
				instance_newindex(player, key, value)
			end
		end
	end)
	if not applied then
		logger:Warn(`Properties failed to apply for {player.Name}: {err}`)
	end

	local baseSpeed = player.PlaybackSpeed
	player.PlaybackSpeed = baseSpeed * Timescale.GetSpeed()

	if parent and emitter then
		emitter:SetDistanceAttenuation({
			[props.RollOffMinDistance or 10] = 1,
			[props.RollOffMaxDistance or 10000] = 0,
		})
		wire(player, emitter)
	else
		wire(player, channel.Fader)
	end

	if node._regions then
		applyRegion(player, node, node._regions)
	elseif node._region then
		instance_newindex(player, "PlaybackRegion", NumberRange.new(node._region[1], node._region[2] - 0.01))
	end

	local handle = setmetatable({
		Player = player,
		BaseSpeed = baseSpeed,
		Destroyed = false,
		_ancestryConn = nil,
		_delayThread = nil,
	}, SoundHandle) :: SoundHandle

	activePlayers[player] = handle

	handle._ancestryConn = player.AncestryChanged:Connect(function(_, newParent)
		if newParent == nil then
			handle:_finalize()
		end
	end)

	if node.FadeIn then
		local now = Timescale.GetTime()
		activeFades[player] = {
			Volume = player.Volume,
			Start = now,
			Finish = now + node.FadeIn,
			Kind = "in",
		}
	end

	if autoPlay then
		player:Play()
	end

	return handle
end

local audioOutput = Instance.new("AudioDeviceOutput")
audioOutput.Parent = SoundService

for name, channelData in soundChannels :: { [string]: Channel } do
	buildChannel(name, channelData, audioOutput)
end

task.spawn(function()
	while true do
		task.wait(300)
		flushCaches()
	end
end)

return SoundManager
