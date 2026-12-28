--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local AssetPipeline = require(ReplicatedStorage.Util.AssetPipeline)

export type SoundNode = {
	-- Sound properties
	_sound: number?,
	preset: string?,
	_region: { number }?, -- [number, number]
	_regions: { number }?,
	Looping: boolean?,
	Volume: number?,
	RollOffMinDistance: number?,
	RollOffMaxDistance: number?,
	FadeIn: number?,

	[string]: any,
}

local Sounds = {
	ui = {
		Click = {
			_sound = 15438549043,
			Volume = 0.3,
		},
		Hover = {
			_sound = 15438549193,
			Volume = 0.1,
		},
		CloseMenu = {
			_sound = 76002085558847,
			_region = { 5.549, 7.407 },
		},
		OpenMenu = {
			_sound = 76002085558847,
			_region = { 3.28, 5.549 },
		},
		Back = {
			_sound = 76002085558847,
			_region = { 0, 0.567 },
		},
		MenuMusic = {
			_sound = 17394173380,
		},
		GameVictory = {
			_sound = 80099977104499,
		},
		BloopNotification = {
			_sound = 111804260525943,
			Volume = 0.2,
			_region = { 0, 3.48 },
		},
		FeedbackWoop = {
			_sound = 133068588235001,
		},
		RollDice = {
			_sound = 500839327,
		},
	},

	background_music = {
		Velcro = {
			_sound = 78985494146114,
			preset = "background_music",
		},
		ThisMakesEverythingBetter = {
			_sound = 135165811869536,
			preset = "background_music",
		},
		LofiOnTheBass = {
			_sound = 126566140343557,
			preset = "background_music",
		},
		SoDull = {
			_sound = 93602945638457,
			preset = "background_music",
		},
		ComeWithMe = {
			_sound = 100315335933152,
			preset = "background_music",
		},
		LoFiJazzBeat = {
			_sound = 140277562613590,
			preset = "background_music",
		},
	},

	ludo = {
		PawnScored = {
			_sound = 137502807803779,
		},
		PawnMove = {
			_sound = 112372657764848,
			preset = "pawn",
		},
		PawnCapture = {
			_sound = 100161976053104,
			preset = "pawn_extended",
		},
		PawnFlyBack = {
			_sound = 131567333221717,
			preset = "pawn_extended",
		},
		PawnReturn = {
			_sound = 91509970926905,
			preset = "pawn",
		},
		PawnSafe = {
			_sound = 123491344479626,
			preset = "pawn_extended",
		},

		death = {
			OldChurchBell = {
				_sound = 139726388352120,
				preset = "pawn_extended",
			},
			Ahhhh = {
				_sound = 105114600855336,
				preset = "pawn_extended",
			},
			GlassTableBreaking = {
				_sound = 124535399374012,
				preset = "pawn_extended",
			},
			Thunder = {
				_sound = 132341585381383,
				preset = "pawn_extended",
			},
			CatMeow = {
				_sound = 97634940045228,
				preset = "pawn_extended",
			},
			OhhMyPC = {
				_sound = 133789315328542,
				preset = "pawn_extended",
			},
			RobloxTV = {
				_sound = 117905991299279,
				preset = "pawn_extended",
			},
			Plantkton = {
				_sound = 138459150292660,
				preset = "pawn_extended",
			},
			MetalPipe = {
				_sound = 99625865510664,
				preset = "pawn_extended",
			},
			VineBoom = {
				_sound = 118531391229948,
				preset = "pawn_extended",
			},
			FortaMeme = {
				_sound = 137441523128179,
				preset = "pawn_extended",
			},
			BrokenBone = {
				_sound = 114844647575480,
				preset = "pawn_extended",
			},
			GuyScreaming = {
				_sound = 95013093976842,
				preset = "pawn_extended",
			},
			RobberScream = {
				_sound = 102902863887986,
				preset = "pawn_extended",
			},
			EmotionalDamage = {
				_sound = 133501419833644,
				preset = "pawn_extended",
			},
			SlapYell = {
				_sound = 83173557723197,
				preset = "pawn_extended",
			},
		}
	},
}

return Sounds