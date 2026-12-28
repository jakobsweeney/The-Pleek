--!strict
-- Sound Channels
-- Vadym Maist
-- September 17, 2026

export type Channel = {
	Volume: number,
	Channels: { [string]: Channel },
}

local function createChannel(volume: number, channels: { [string]: Channel }? ): Channel
	return {
		Volume = volume,
		Channels = channels or {},
	}
end

return {
	NonDiegetic = createChannel(1, {
		Music = createChannel(1),
		UI = createChannel(1),
	}),

	Diegetic = createChannel(1, {
		World = createChannel(1, {
			Ambience = createChannel(1),
			SFX = createChannel(1),
		}),
	}),
}