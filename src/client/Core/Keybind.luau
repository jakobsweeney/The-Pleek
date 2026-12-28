--!strict

--[=[

	Routes inputs to named actions defined in Configs.Actions.

	```lua
	local unbind = Keybind.Bind("Sprint", {
		Start = function() print("sprint on") end,
		Stop = function() print("sprint off") end,
	})
	```

	Start runs when the first input for an action goes down, Stop when
	the last one is released.

]=]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local GuiService = game:GetService("GuiService")

local Actions = require(ReplicatedStorage.Configs.Actions)

type ActionName = Actions.ActionName
type Action = Actions.Action

export type Handlers = {
	Start: (() -> ())?,
	Stop: (() -> ())?,
}

type Listener = {
	Handlers: Handlers,
	Active: boolean,
}

local listeners: { [ActionName]: { Listener } } = {}
local holds: { [any]: { [ActionName]: true } } = {}
local holdCounts: { [ActionName]: number } = {}

local function StartListener(listener: Listener)
	listener.Active = true
	if listener.Handlers.Start then
		task.spawn(listener.Handlers.Start)
	end
end

local function StopListener(listener: Listener)
	if not listener.Active then
		return
	end
	listener.Active = false
	if listener.Handlers.Stop then
		task.spawn(listener.Handlers.Stop)
	end
end

local function Press(action: ActionName, source: any)
	local held = holds[source]
	if not held then
		held = {}
		holds[source] = held
	end
	if held[action] then
		return
	end
	held[action] = true

	local count = (holdCounts[action] or 0) + 1
	holdCounts[action] = count

	if count == 1 then
		for _, listener in table.clone(listeners[action] or {}) do
			StartListener(listener:: Listener)
		end
	end
end

local function Release(source: any)
	local held = holds[source]
	if not held then
		return
	end
	holds[source] = nil

	for action in held do
		local count = (holdCounts[action:: ActionName] or 1) - 1
		holdCounts[action:: ActionName] = count

		if count == 0 then
			for _, listener in table.clone(listeners[action:: ActionName] or {}) do
				StopListener(listener:: Listener)
			end
		end
	end
end

local function ReleaseAll()
	for source in table.clone(holds) do
		Release(source)
	end
end

local function Bind(action: ActionName, handlers: Handlers): () -> ()
	assert(Actions[action], `Unknown action {action}`)

	local list = listeners[action]
	if not list then
		list = {}
		listeners[action] = list
	end

	local listener: Listener = { Handlers = handlers, Active = false }
	table.insert(list, listener)

	return function()
		local index = table.find(list, listener)
		if index then
			table.remove(list, index)
			StopListener(listener)
		end
	end
end

local function GetSource(input: InputObject): Enum.KeyCode | Enum.UserInputType
	if input.KeyCode ~= Enum.KeyCode.None then
		return input.KeyCode
	end
	return input.UserInputType
end

UserInputService.InputBegan:Connect(function(input, gameProcessed)
	if gameProcessed then
		return
	end

	local source = GetSource(input)
	for name, action in Actions do
		if
			(action.Keyboard and table.find(action.Keyboard, source))
			or (action.Gamepad and table.find(action.Gamepad, source :: any))
		then
			Press(name:: ActionName, source)
		end
	end
end)

UserInputService.InputEnded:Connect(function(input)
	Release(GetSource(input))
	Release(input)
end)

UserInputService.WindowFocusReleased:Connect(ReleaseAll)
GuiService.MenuOpened:Connect(ReleaseAll)

return {
	Bind = Bind,
	Press = Press,
	Release = Release,
}