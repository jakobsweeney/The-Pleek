--!strict

export type ActionName = "Interact" | "Sprint" | "Suppress" | "Dive" | "Emote" | "TestRage" | "TestRole"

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
	-- Only for the Pleek. Front/SuppressionButton is its touch button and names
	-- these keys.
	Suppress = {
		Keyboard = { Enum.KeyCode.Q },
		Gamepad = { Enum.KeyCode.ButtonL2 },
	},
	-- Only for survivors.
	Dive = {
		Keyboard = { Enum.KeyCode.F },
		Gamepad = { Enum.KeyCode.ButtonB },
		Touch = { Text = "Dive", Position = UDim2.new(1, -70, 1, -260), Size = 64 },
	},
	-- Only for survivors. Hold it to open the wheel of Front/EmoteWheel.
	Emote = {
		Keyboard = { Enum.KeyCode.G },
		Gamepad = { Enum.KeyCode.DPadDown },
		Touch = { Text = "Emote", Position = UDim2.new(1, -160, 1, -220), Size = 64 },
	},
	-- Only for testers. Front/TestButtons names these keys.
	TestRage = {
		Keyboard = { Enum.KeyCode.K },
	},
	TestRole = {
		Keyboard = { Enum.KeyCode.J },
	},
}

return table.freeze(Actions)