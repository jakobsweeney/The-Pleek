--!strict
-- Round
-- Round timing, player count and map tags.

export type Phase = "Waiting" | "Intermission" | "Playing" | "Ended"
export type Role = "Pleek" | "Survivor"

return table.freeze({
	-- false turns rounds off and spawns everyone as the Pleek, to test movement.
	Enabled = false,
	-- Seconds the Pleek takes to reach its top speed while rounds are off.
	TestSpeedUpLength = 60,

	MinPlayers = 2,

	-- Seconds
	IntermissionLength = 15,
	RoundLength = 300,
	EndedLength = 6,

	-- CollectionService tags on the parts players are moved to.
	SurvivorSpawnTag = "SurvivorSpawn",
	PleekSpawnTag = "PleekSpawn",
})
