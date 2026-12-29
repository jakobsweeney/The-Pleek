--!strict
-- Emotes
-- What survivors can pick from the emote wheel, clockwise from the top. The wheel
-- makes room by itself when you add or remove some; up to about 8 fit.

export type Emote = {
	Name: string,
	-- The ID of your own animation. It must belong to the owner of the game.
	Id: number?,
	-- Or the name of an emote in the Animate script that Roblox gives every character.
	Default: string?,
	-- Repeats until they move. Otherwise it plays once.
	IsLooped: boolean,
}

local Emotes: { Emote } = {
	{ Name = "Wave", Default = "wave", IsLooped = false },
	{ Name = "Cheer", Default = "cheer", IsLooped = false },
	{ Name = "Dance", Default = "dance", IsLooped = true },
	{ Name = "Groove", Default = "dance2", IsLooped = true },
	{ Name = "Party", Default = "dance3", IsLooped = true },
	{ Name = "Laugh", Default = "laugh", IsLooped = false },
	{ Name = "Point", Default = "point", IsLooped = false },
}

return table.freeze(Emotes)
