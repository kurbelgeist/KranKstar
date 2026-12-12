-- constants.lua: every tuning number. Plain Lua.
Const = {
	FPS = 30,
	BPM = 76,

	-- crank degrees per column the star slides; system menu "crank" picks one (SKILL §0)
	PRESETS = { A = 40, B = 60, C = 90 },
	PRESET_DEFAULT = "A",
	SELECT_STEP = 36,      -- degrees per lot on the select screen

	-- d-pad auto-repeat
	REPEAT_DELAY = 0.28,
	REPEAT_EVERY = 0.085,

	-- board geometry by size: cell px; the board sits in the left 236 px
	CELL = { [5] = 44, [6] = 38, [7] = 32, [8] = 28, [9] = 25 },
	PANEL_X = 240,         -- the chart panel starts here

	-- solved ceremony beats (seconds from solve)
	BEAT_STAR = 0.22,      -- per star lighting up, row by row
	BEAT_LINES = 0.8,      -- the constellation lines draw
	BEAT_STAMP = 1.0,      -- then the name, time and stars
	CEREMONY_MIN = 1.2,    -- A before this only skips ahead

	-- one tier table: shake and note count move together (SKILL §8)
	TIERS = {
		{ shake = 0, notes = 1 }, -- a slide
		{ shake = 1, notes = 2 }, -- a region gets its star
		{ shake = 3, notes = 5 }, -- the sky
	},

	UNLOCK_AHEAD = 3,      -- skies open past the number solved in a district
}

-- feats; id, title, how. Mapped to Playdate Achievements ids of the same name.
Const.FEATS = {
	{ id = "first_light", name = "First Light", how = "Chart any sky" },
	{ id = "dusk", name = "Dusk Watch", how = "Every Dusk sky" },
	{ id = "evening", name = "Evening Star", how = "Every Evening sky" },
	{ id = "night", name = "Night Owl", how = "Every Night sky" },
	{ id = "midnight", name = "Midnight Oil", how = "Every Midnight sky" },
	{ id = "deep", name = "Deep Field", how = "Every Deep Sky" },
	{ id = "first_deep", name = "Far Away", how = "Chart a Deep Sky" },
	{ id = "no_hint_deep", name = "Naked Eye", how = "A Deep Sky, no hint" },
	{ id = "fast_night", name = "Shooting Star", how = "A Night sky in 1:30" },
	{ id = "stars_10", name = "Star Chart", how = "3 stars on 10 skies" },
	{ id = "daily", name = "Night Watch", how = "Chart a daily sky" },
	{ id = "streak_7", name = "Full Week", how = "Dailies 7 days running" },
	{ id = "slides", name = "Star Hand", how = "Slide stars 1000 times" },
	{ id = "astronomer", name = "Astronomer", how = "100 skies charted" },
}
