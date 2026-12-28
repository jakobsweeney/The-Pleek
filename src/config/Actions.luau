--!strict

export type ActionName = "Interact" | "Sprint"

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
}

return table.freeze(Actions)