--!strict
-- Voice

--[=[
	The sounds that come from a Pleek's body, heard in 3D by everyone near it.

	They are Sound objects in ReplicatedStorage.Content.Sounds.PleekVoice:
	- Loops: all of them play all the time.
	- Calls: one of them plays every now and then.
	- Scream: all of them repeat while the Pleek is enraged.
	They fade out while the Pleek is suppressed.
]=]

local CollectionService = game:GetService("CollectionService")
local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Util = ReplicatedStorage.Util

local Log = require(Util.Debug).Log
local Maid = require(Util.Maid)
local PleekConfig = require(ReplicatedStorage.Configs.Pleek)

local SoundFolders = require("./SoundFolders")

local logger = Log:ForContext("PleekVoice")

local TAG = "Pleek"
local FOLDER = "PleekVoice"
-- Seconds to wait for the body to arrive after the model.
local ROOT_TIMEOUT = 10

-- Average seconds between two calls.
local CALL_INTERVAL = 14
-- 0 calls like clockwork, 1 makes the gaps completely uneven.
local CALL_UNEVENNESS = 0.6
-- How much higher or lower each call may sound.
local PITCH_CHANGE = 0.1
-- Seconds until a played call is removed. Leaves time for echo and reverb.
local CALL_LIFETIME = 30

local FADE = TweenInfo.new(PleekConfig.SuppressionFadeTime)

-- The sounds of one Pleek that exist now, and how loud they normally are.
type Volumes = { [Sound]: number }

local maids: { [Instance]: Maid.Maid } = {}

local function isSuppressed(root: BasePart): boolean
	local model = root.Parent
	return model ~= nil and model:GetAttribute("Suppressed") == true
end

local function fadeAll(root: BasePart, volumes: Volumes)
	local loudness = if isSuppressed(root) then 0 else 1
	for sound, volume in volumes do
		TweenService:Create(sound, FADE, { Volume = volume * loudness }):Play()
	end
end

local function play(sound: Sound, root: BasePart, volumes: Volumes)
	volumes[sound] = sound.Volume
	sound.Destroying:Once(function()
		volumes[sound] = nil
	end)
	if isSuppressed(root) then
		sound.Volume = 0
	end
	sound.Parent = root
	sound:Play()
end

local function startLoops(folderName: string, root: BasePart, maid: Maid.Maid, volumes: Volumes): number
	local loops = SoundFolders.GetSounds(SoundFolders.Find(FOLDER, folderName))
	for _, template in loops do
		local sound = template:Clone()
		sound.Looped = true
		play(sound, root, volumes)
		maid:Add(sound)
	end
	return #loops
end

-- Time is cut into slots with one call in each. The slot's number decides when
-- and which, so every player hears the same call without any network traffic.
local function runCalls(root: BasePart, calls: { Sound }, volumes: Volumes)
	local slot = math.floor(Workspace:GetServerTimeNow() / CALL_INTERVAL)
	while true do
		local random = Random.new(slot)
		local callTime = (slot + random:NextNumber() * CALL_UNEVENNESS) * CALL_INTERVAL
		local template = calls[random:NextInteger(1, #calls)]
		local pitch = 1 + random:NextNumber(-PITCH_CHANGE, PITCH_CHANGE)
		slot += 1

		local delay = callTime - Workspace:GetServerTimeNow()
		if delay > 0 then
			task.wait(delay)
			local sound = template:Clone()
			sound.PlaybackSpeed *= pitch
			play(sound, root, volumes)
			Debris:AddItem(sound, CALL_LIFETIME)
		end
	end
end

local function onPleekAdded(instance: Instance)
	-- A display copy in the map can carry the tag too.
	if maids[instance] or not instance:GetAttribute("IsPleek") then
		return
	end
	local maid = Maid.new()
	maids[instance] = maid

	local root = instance:WaitForChild("HumanoidRootPart", ROOT_TIMEOUT)
	if maids[instance] ~= maid or not (root and root:IsA("BasePart")) then
		return
	end

	local volumes: Volumes = {}
	maid:Add(instance:GetAttributeChangedSignal("Suppressed"):Connect(function()
		fadeAll(root, volumes)
	end))

	local scream = Maid.new()
	maid:Add(scream)
	local function updateScream()
		scream:DoCleaning()
		if instance:GetAttribute("Enraged") and startLoops("Scream", root, scream, volumes) == 0 then
			logger:Warn("No sounds in ReplicatedStorage.Content.Sounds.{Folder}.Scream", FOLDER)
		end
	end
	maid:Add(instance:GetAttributeChangedSignal("Enraged"):Connect(updateScream))
	updateScream()

	local loopCount = startLoops("Loops", root, maid, volumes)
	local calls = SoundFolders.GetSounds(SoundFolders.Find(FOLDER, "Calls"))
	if #calls > 0 then
		maid:Add(task.spawn(runCalls, root, calls, volumes))
	elseif loopCount == 0 then
		logger:Warn("No sounds in Loops or Calls of ReplicatedStorage.Content.Sounds.{Folder}", FOLDER)
	end
end

local function onPleekRemoved(instance: Instance)
	local maid = maids[instance]
	if maid then
		maids[instance] = nil
		maid:DoCleaning()
	end
end

CollectionService:GetInstanceAddedSignal(TAG):Connect(onPleekAdded)
CollectionService:GetInstanceRemovedSignal(TAG):Connect(onPleekRemoved)
for _, instance in CollectionService:GetTagged(TAG) do
	task.spawn(onPleekAdded, instance)
end

return nil
