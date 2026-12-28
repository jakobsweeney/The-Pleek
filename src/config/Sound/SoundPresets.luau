--!strict

export type SoundConfig = {
	Volume: number,
	Looping: boolean?,
	FadeIn: number?,
    FadeOut: number?,
	RollOffMinDistance: number?,
	RollOffMaxDistance: number?,
}

return {
	room_ambient_control = {
		Looping = true,
		Volume = 1,
		RollOffMinDistance = 5,
		RollOffMaxDistance = 20,
	},

	music = {
		Volume = 1,
		FadeIn = 1,
		Looping = true,
	},

	ambient = {
		Volume = 1,
	},

	pawn = {
		Volume = 0.8,
		RollOffMinDistance = 10,
		RollOffMaxDistance = 150,
	},
	pawn_extended = {
		Volume = 1,
		RollOffMinDistance = 20,
		RollOffMaxDistance = 250,
	},

	door_control = {
		Volume = 1,
		RollOffMinDistance = 5,
		RollOffMaxDistance = 40,
	},

	weapon_interaction = {
		Volume = 1,
		RollOffMinDistance = 5,
		RollOffMaxDistance = 60,
	},

	background_music = {
		Volume = 0.1,
	},
}