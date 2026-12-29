--!strict
-- Voice

--[=[
	The sounds that come from a Pleek's body, heard in 3D by everyone near it.

	They are Sound objects in ReplicatedStorage.Content.Sounds.PleekVoice:
	- Loops: all of them play all the time.
	- Calls: one of them plays every now and then.
]=]

local CollectionService = game:GetService("CollectionService")
local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Util = ReplicatedStorage.Util

local Log = require(Util.Debug).Log
local Maid = require(Util.Maid)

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

local maids: { [Instance]: Maid.Maid } = {}

local function startLoops(root: BasePart, maid: Maid.Maid): number
	local loops = SoundFolders.GetSounds(SoundFolders.Find(FOLDER, "Loops"))
	for _, template in loops do
		local sound = template:Clone()
		sound.Looped = true
		sound.Parent = root
		sound:Play()
		maid:Add(sound)
	end
	return #loops
end

-- Time is cut into slots with one call in each. The slot's number decides when
-- and which, so every player hears the same call without any network traffic.
local function runCalls(root: BasePart, calls: { Sound })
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
			sound.Parent = root
			sound:Play()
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

	local loopCount = startLoops(root, maid)
	local calls = SoundFolders.GetSounds(SoundFolders.Find(FOLDER, "Calls"))
	if #calls > 0 then
		maid:Add(task.spawn(runCalls, root, calls))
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
