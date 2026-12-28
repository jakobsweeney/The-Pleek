--!strict
-- Character
-- Vaist
-- March 21, 2024

--[=[

	Tracks the local player's character.

	Use BindToCharacter to run code for the current and every future
	character, or GetCharacter to read the current one. A character is
	only exposed once its Humanoid, HumanoidRootPart and Head exist.

]=]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")

local Util = ReplicatedStorage.Util
local Types = require(Util.Types)
local Log = require(Util.Debug).Log

type RobloxCharacter = Types.RobloxCharacter
type RobloxHumanoid = Types.RobloxHumanoid
export type CharacterSignal = (char: RobloxCharacter, humanoid: RobloxHumanoid, hrp: BasePart, head: BasePart) -> ()

type Rig = {
	Character: RobloxCharacter,
	Humanoid: RobloxHumanoid,
	HRP: BasePart,
	Head: BasePart,
}

type Binding = {
	Callback: CharacterSignal,
	Connected: boolean,
}

local LOAD_TIMEOUT = 30

local logger = Log:ForContext("Character")
local player = Players.LocalPlayer

local bindings: { Binding } = {}
local waiting: { thread } = {}
local currentRig: Rig? = nil
local latestCharacter: RobloxCharacter? = nil

local function Invoke(binding: Binding, rig: Rig)
	if binding.Connected and currentRig == rig then
		binding.Callback(rig.Character, rig.Humanoid, rig.HRP, rig.Head)
	end
end

local function OnCharacterAdded(char: RobloxCharacter)
	if latestCharacter == char then
		return
	end
	latestCharacter = char
	currentRig = nil

	local humanoid = char:WaitForChild("Humanoid", LOAD_TIMEOUT) :: RobloxHumanoid?
	local hrp = char:WaitForChild("HumanoidRootPart", LOAD_TIMEOUT) :: BasePart?
	local head = char:WaitForChild("Head", LOAD_TIMEOUT) :: BasePart?

	if latestCharacter ~= char then
		return
	end

	if not (humanoid and hrp and head) then
		logger:Warn("Character {Character} did not finish loading", char.Name)
		return
	end

	local rig: Rig = {
		Character = char,
		Humanoid = humanoid,
		HRP = hrp,
		Head = head,
	}
	currentRig = rig

	for _, binding in bindings do
		task.defer(Invoke, binding, rig)
	end

	local resumable = waiting
	waiting = {}
	for _, thread in resumable do
		if coroutine.status(thread) == "suspended" then
			task.spawn(thread, char)
		end
	end
end

local function OnCharacterRemoving(char: RobloxCharacter)
	if latestCharacter == char then
		latestCharacter = nil
		currentRig = nil
	end
end

--[=[
	Binds a callback that runs for every new character.
	Also runs immediately if a character is already loaded.

	@param callback CharacterSignal -- The function to call with each loaded character.
	@return () -> () -- Unbinds the callback. Safe to call more than once.

	@error "Invalid callback (expected function, got {type})" -- If `callback` is not a function.
]=]
local function BindToCharacter(callback: CharacterSignal): () -> ()
	assert(typeof(callback) == "function", `Invalid callback (expected function, got {typeof(callback)})`)

	local binding: Binding = {
		Callback = callback,
		Connected = true,
	}
	table.insert(bindings, binding)

	if currentRig then
		task.spawn(Invoke, binding, currentRig)
	end

	return function()
		if not binding.Connected then
			return
		end
		binding.Connected = false

		local index = table.find(bindings, binding)
		if index then
			table.remove(bindings, index)
		end
	end
end

--[=[
	Returns the current loaded character.

	@param yieldUntilLoaded boolean? -- Yield until a character is loaded.
	@return RobloxCharacter? -- nil only when not yielding and nothing is loaded.
]=]
local function GetCharacter(yieldUntilLoaded: boolean?): RobloxCharacter?
	if currentRig then
		return currentRig.Character
	end

	if yieldUntilLoaded then
		table.insert(waiting, coroutine.running())
		return coroutine.yield()
	end

	return nil
end

player.CharacterAdded:Connect(OnCharacterAdded)
player.CharacterRemoving:Connect(OnCharacterRemoving)

if player.Character then
	task.spawn(OnCharacterAdded, player.Character)
end

return {
	GetCharacter = GetCharacter,
	BindToCharacter = BindToCharacter,
}
