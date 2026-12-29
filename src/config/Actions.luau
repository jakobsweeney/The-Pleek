--!strict

export type ActionName = "Interact" | "Sprint" | "Dance" | "Suppress" | "TestRage"

export type TouchButton = {
	Text: string,
	Position: UDim2,
	Size: number,
}

export type Action = {
	Keyboard: { Enum.KeyCode | Enum.UserInputType }?,
	Gamepad: { Enum.KeyCode }?,
	Touch: TouchButton?,
}

local Actions: { [ActionName]: Action } = {
	Interact = {
		Keyboard = { Enum.KeyCode.E },
		Gamepad = { Enum.KeyCode.ButtonX },
		Touch = { Text = "Use", Position = UDim2.new(1, -70, 1, -180), Size = 64 },
	},
	Sprint = {
		Keyboard = { Enum.KeyCode.LeftShift },
		Gamepad = { Enum.KeyCode.ButtonL3 },
		Touch = { Text = "Run", Position = UDim2.new(1, -180, 1, -60), Size = 64 },
	},
	Dance = {
		Keyboard = { Enum.KeyCode.G },
		Gamepad = { Enum.KeyCode.DPadDown },
	},
	-- Only for the Pleek. Front/SuppressionButton is its touch button and names
	-- these keys.
	Suppress = {
		Keyboard = { Enum.KeyCode.Q },
		Gamepad = { Enum.KeyCode.ButtonL2 },
	},
	-- Only for testers. Front/TestButtons names this key.
	TestRage = {
		Keyboard = { Enum.KeyCode.K },
	},
}

return table.freeze(Actions)