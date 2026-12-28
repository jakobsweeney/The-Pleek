--!strict
-- Maid
-- Nota
-- February 28, 2024


type MaidTask = any


--[=[
	@class Maid
	Manages the cleaning of events and other things.
	Useful for encapsulating state and make deconstructors easy
]=]
local Maid = {}
Maid.__index = Maid


--[=[
	Creates a new Maid
	@return Maid
]=]
function Maid.new()
	return setmetatable({
		_tasks = {} :: { MaidTask }
	}, Maid)
end


--[=[
	Will ingest any type of [MaidTask] for later cleaning through [Maid:DoCleaning()].
]=]
function Maid.Add(self: Maid, ...: MaidTask)
	for _,t in { ... } do
		table.insert(self._tasks, t)
	end
end


--[=[
	Will listen for the provided Instance's destruction, and run [Maid:DoCleaning()] when this takes place.
	
	:::note
	During cleanup, whether invoked by the object's destruction or another method
	call; the maid will destroy any connections used to listen for destruction.
	:::
]=]
function Maid.LinkToInstance(self: Maid, object: Instance)
	self:Add(object.Destroying:Connect(function()
		self:DoCleaning()
	end))
end


--[=[
	Will empty the current task table, and iterate over the previously
	given tasks and clean them up, depending on the type of [MaidTask].
	
	- tasks of type `RBXScriptConnection`, or tables with a `Disconnect` method
	will have `::Disconnect()` called upon them.
	
	- tasks of type `thread` will be terminated through `coroutine.close(Task)`.
	
	- tasks of type `Instance`, or tables with a `Destroy` method will have
	`::Destroy()` called upon them.
	
	- **Any other tasks** will be called as a function.
	
	:::tip
	Because the default fallback behaviour is to call a given task like
	a function, tables with a `__call` metamethod can be given as a task.
	:::
	
	:::info
	Only tasks given up to this method's initial invocation will be cleaned,
	even if this method is still running while another task is being given.
	:::
	
	@yields
]=]
function Maid.DoCleaning(self: Maid)
	local tasks = self._tasks
	for _, t in tasks do
		local taskType = typeof(t)
		local isTable = taskType == "table"
		
		if taskType == "RBXScriptConnection" then
			(t :: RBXScriptConnection):Disconnect()
		elseif taskType == "thread" then
			coroutine.close(t :: thread)
		elseif taskType == "Instance" or (isTable and (t :: any).Destroy) then
			(t :: Instance):Destroy()
		else
			(t :: () -> ())()
		end
	end

	table.clear(tasks)
end


Maid.Destroy = Maid.DoCleaning


export type Maid = typeof(Maid.new(...))
return table.freeze(Maid)
