--!strict
-- Doors
-- Shutters that survivors can close in front of the Pleek.

export type DoorSound = {
	Id: string,
	Volume: number,
	-- Playback speed. Lower is deeper.
	Speed: number,
}

return table.freeze({
	-- CollectionService tags for the map. "Door" is the part or model that moves; place
	-- it shut, exactly in the doorway. "DoorButton" is a button in the same model.
	Tag = "Door",
	ButtonTag = "DoorButton",
	-- On the prompts the server makes. Do not use it in the map.
	PromptTag = "DoorPrompt",
	-- Lights with this tag stay on while the Pleek is suppressed.
	StaysLitTag = "StaysLit",

	-- Seconds it takes to move.
	ShutTime = 2.5,
	OpenTime = 3,
	-- Seconds it stays shut, and then has to stay open.
	ShutLength = 6,
	CooldownLength = 15,
	-- Studs of an open door that still show in the doorway.
	OpenHeight = 0.6,

	-- Studs from a button, or from the middle of a door without buttons.
	ButtonDistance = 7,
	UseDistance = 15,

	-- Of the parts called "Light".
	ReadyColor = Color3.fromRGB(70, 255, 110),
	MovingColor = Color3.fromRGB(255, 170, 40),
	BusyColor = Color3.fromRGB(255, 45, 35),

	-- Placeholders that come with Roblox. Put your own as "rbxassetid://123". A Sound
	-- with one of these names inside a shutter replaces it for that shutter only.
	Sounds = {
		Accept = { Id = "rbxasset://sounds/volume_slider.ogg", Volume = 1, Speed = 1.5 } :: DoorSound,
		Deny = { Id = "rbxasset://sounds/volume_slider.ogg", Volume = 1.2, Speed = 0.55 } :: DoorSound,
		-- These two repeat while it moves.
		Close = { Id = "rbxasset://sounds/action_falling.ogg", Volume = 0.6, Speed = 0.5 } :: DoorSound,
		Open = { Id = "rbxasset://sounds/action_falling.ogg", Volume = 0.5, Speed = 0.65 } :: DoorSound,
		-- When it hits the end.
		Slam = { Id = "rbxasset://sounds/impact_explosion_03.mp3", Volume = 0.5, Speed = 1.3 } :: DoorSound,
	},
})
