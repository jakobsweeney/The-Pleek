--!strict
-- Survivor
-- How survivors move. Their normal speed is SurvivorSpeed in Configs.Round.

return table.freeze({
	-- Studs per second after getting hurt, and for how many seconds.
	InjuredSpeed = 15,
	InjuredTime = 5,

	-- How much the view wobbles like a camcorder in the hand. 1 is normal, 0 is off.
	HandheldStrength = 1,

	-- Studs the camera moves back during an emote, so they see themselves. 0 keeps
	-- first person.
	EmoteCameraDistance = 8,

	-- The dive. Its key is in Configs.Actions. Speeds are in studs per second.
	DiveSpeed = 45,
	DiveLift = 20,
	-- Pulls the body down harder than normal, which makes it feel heavy.
	DiveExtraGravity = 60,
	-- Seconds to slide over the floor after landing. Longer also goes further.
	DiveSlideTime = 1.5,
	-- Seconds to lie still after that, and for the view to come back up.
	DiveDownTime = 0.3,
	DiveGetUpTime = 0.5,
})
