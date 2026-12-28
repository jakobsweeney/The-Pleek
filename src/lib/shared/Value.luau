--!strict
-- Value

type ChangedCallback<V> = (value: V, oldValue: V) -> ()
type CancelCallback = () -> ()
type StateObject<V> = {
	_currentValue: V,
	_valueType: string,
	_changedListeners: { ChangedCallback<V> },
	onChanged: (self: StateObject<V>, callback: ChangedCallback<V>) -> CancelCallback,
	set: (self: StateObject<V>, newValue: V, force: boolean?) -> (),
	get: (self: StateObject<V>) -> V,
}

--[=[
    @class Value
    A mutable state object for easy single-state management.
]=]
local function Value<V>(value: V)
	local state = {
		_currentValue = value,
		_valueType = typeof(value),
		_changedListeners = {},
	} :: StateObject<V>

	--[=[
        Binds a function to the state that is called whenever the state is changed.

        @param callback (value: V) -> () -- The function that is called when the state changes.
        @return CancelCallback -- A function to unbind the callback.

        @error "Invalid onChanged callback" -- `callback` is not a `function`.
        @error "onChanged callback already cancelled" -- Callback was already cancelled prior to calling the cancel function
    ]=]
	function state:onChanged(callback: ChangedCallback<V>): CancelCallback
		assert(typeof(callback) == "function", "Invalid onChanged callback")

		-- Bind onChanged listener
		local listeners = self._changedListeners
		local idx = #listeners + 1
		table.insert(listeners, idx, callback)
		task.defer(callback, self._currentValue, self._currentValue)

		-- Return cancel function
		local cancelled = false
		return function()
			assert(not cancelled, "onChanged callback already cancelled")
			cancelled = true
			table.remove(listeners, idx)
		end
	end

	--[=[
        Returns the current value of the state.
        @return V -- The state's value.
    ]=]
	function state:get(): V
		return self._currentValue
	end

	--[=[
        Changes the state's value to a new value of the same type, and
        spawns any bound onChanged listeners.
    
        @param newValue V -- The new value.
        @param force boolean? -- If enabled, this will skip equality
            checks and always update the state value - use this with care as
            this can lead to unnecessary updates.

        @error "Invalid value type (expected {valueType}, got {newType})" -- The new value does not have the same type as the initial state value
    ]=]
	function state:set(newValue: V, force: boolean?): ()
		local valueType = self._valueType
		local newType = typeof(newValue)
		assert(newType == valueType, `Invalid value type (expected {valueType}, got {newType}`)
		if self._currentValue == newValue and not force then
			return
		end

		-- Change state
		local oldValue = self._currentValue
		self._currentValue = newValue

		-- Fire onchanged events
		for _, callback in self._changedListeners do
			task.spawn(callback, newValue, oldValue)
		end
	end

	return state
end

export type Value<V> = typeof(Value(... :: V))
return Value
