--!strict
-- Round
-- Round timing, player count and map tags.

export type Phase = "Waiting" | "Intermission" | "Playing" | "Ended"
export type Role = "Pleek" | "Survivor"

return table.freeze({
	-- false turns rounds off and spawns everyone as the Pleek, to test movement.
	-- Change it in this file, not in Studio: Rojo does not notice changes made there.
	Enabled = true,
	-- Shows testers the button that enrages the Pleek.
	TestButtons = false,
	-- Seconds the Pleek takes to reach its top speed while rounds are off.
	TestSpeedUpLength = 60,

	MinPlayers = 2,
	-- Studs per second, for everyone who is not the Pleek.
	SurvivorSpeed = 24,

	-- Seconds
	IntermissionLength = 15,
	RoundLength = 180,
	-- The Pleek is enraged for this long at the end of the round.
	RageLength = 30,
	EndedLength = 6,
	-- How long survivors are shielded at the start and after a revive.
	ShieldTime = 8,

	-- Everyone has one life per round. A revive is a developer product; put its ID
	-- here. 0 means there are no revives.
	ReviveProductId = 0,
	-- When the last survivor is caught, the round waits this long for a revive.
	ReviveTime = 10,

	-- CollectionService tags on the parts players are moved to.
	SurvivorSpawnTag = "SurvivorSpawn",
	PleekSpawnTag = "PleekSpawn",
})
