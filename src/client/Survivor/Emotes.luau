--!strict
-- Emotes

--[=[
	Plays the emotes of the local player. Everyone sees them, because a player's own
	animations are replicated by Roblox. Moving, jumping, diving or getting hurt ends
	an emote. The Pleek has none.
]=]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local EmoteConfig = require(ReplicatedStorage.Configs.Emotes)
local GrabTarget = require(ReplicatedStorage.Util.GrabTarget)
local Log = require(ReplicatedStorage.Util.Debug).Log
local Maid = require(ReplicatedStorage.Util.Maid)
local Character = require(ReplicatedStorage.Scene.Core.Player.Character)

local logger = Log:ForContext("Emotes")

local FADE_TIME = 0.2

-- Of the emote that is playing.
local maid = Maid.new()
local playing: AnimationTrack? = nil
-- By the name of the emote, for the current character.
local tracks: { [string]: AnimationTrack } = {}

local Emotes = {}

local function getCharacter(): (Model?, Humanoid?)
	local character = (Character.GetCharacter() :: any) :: Model?
	return character, if character then character:FindFirstChildOfClass("Humanoid") else nil
end

local function getAnimation(character: Model, emote: EmoteConfig.Emote): Animation?
	if emote.Id then
		local animation = Instance.new("Animation")
		animation.AnimationId = `rbxassetid://{emote.Id}`
		return animation
	end
	local animate = character:FindFirstChild("Animate")
	local folder = if animate and emote.Default then animate:FindFirstChild(emote.Default) else nil
	return if folder then folder:FindFirstChildWhichIsA("Animation") else nil
end

local function getTrack(character: Model, humanoid: Humanoid, emote: EmoteConfig.Emote): AnimationTrack?
	local known = tracks[emote.Name]
	if known then
		return known
	end
	local animator = humanoid:FindFirstChildOfClass("Animator")
	local animation = getAnimation(character, emote)
	if not animator or not animation then
		logger:Warn("{Emote} has no animation for this character", emote.Name)
		return nil
	end
	local track = animator:LoadAnimation(animation)
	track.Priority = Enum.AnimationPriority.Action
	track.Looped = emote.IsLooped
	tracks[emote.Name] = track
	return track
end

-- Whether they stand still on the floor, in control of their own body.
local function isStandingStill(character: Model, humanoid: Humanoid): boolean
	return humanoid.Health > 0
		and not humanoid.PlatformStand
		and not humanoid.Sit
		and not character:GetAttribute(GrabTarget.TAKEN_ATTRIBUTE)
		and humanoid.FloorMaterial ~= Enum.Material.Air
		and humanoid.MoveDirection.Magnitude < 0.1
end

--[=[
	@return boolean -- Whether this player has emotes at all right now.
]=]
function Emotes.AreAvailable(): boolean
	local character, humanoid = getCharacter()
	return character ~= nil
		and humanoid ~= nil
		and humanoid.Health > 0
		and not character:GetAttribute("IsPleek")
		and not character:GetAttribute(GrabTarget.TAKEN_ATTRIBUTE)
end

--[=[
	@return boolean -- Whether an emote would play now. Not while moving.
]=]
function Emotes.CanPlay(): boolean
	local character, humanoid = getCharacter()
	return Emotes.AreAvailable()
		and character ~= nil
		and humanoid ~= nil
		and isStandingStill(character, humanoid)
end

function Emotes.IsPlaying(): boolean
	return playing ~= nil
end

function Emotes.Stop()
	maid:DoCleaning()
	if playing then
		playing:Stop(FADE_TIME)
		playing = nil
	end
end

function Emotes.Play(emote: EmoteConfig.Emote)
	Emotes.Stop()
	local character, humanoid = getCharacter()
	if not (character and humanoid and Emotes.CanPlay()) then
		return
	end
	local track = getTrack(character, humanoid, emote)
	if not track then
		return
	end

	playing = track
	track:Play(FADE_TIME)
	local health = humanoid.Health
	maid:Add(track.Stopped:Connect(function()
		if playing == track then
			Emotes.Stop()
		end
	end))
	maid:Add(RunService.Heartbeat:Connect(function()
		if humanoid.Health < health or not isStandingStill(character, humanoid) then
			Emotes.Stop()
		end
		health = humanoid.Health
	end))
end

Character.BindToCharacter(function()
	Emotes.Stop()
	table.clear(tracks)
end)

return table.freeze(Emotes)
