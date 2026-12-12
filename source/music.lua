-- music.lua: one loop per state (SKILL §8), all in F major at Const.BPM, on
-- playdate.sound.sequence. Patterns are plain tables of {step, midi, length}
-- in 16ths. A puzzle game: the play loop is quiet, sparse and long, a clear
-- night, so a person can think over it for twenty minutes.

local snd <const> = playdate.sound

Music = {}

local STEPS_PER_S <const> = Const.BPM / 60 * 4
-- F2 41 A2 45 C3 48 D3 50 F3 53 G3 55 A3 57 Bb3 58 C4 60 D4 62 E4 64 F4 65 G4 67 A4 69 C5 72
local PATTERNS = {
	-- the title: a slow music-box figure over a walking bass, stars coming out
	title = {
		len = 64,
		bass = { {1, 41, 14}, {17, 45, 14}, {33, 50, 14}, {49, 46, 14} },
		pad = { {1, 60, 14}, {1, 65, 14}, {17, 60, 14}, {17, 64, 14}, {33, 62, 14}, {33, 65, 14}, {49, 58, 14}, {49, 62, 14} },
		lead = { {1, 77, 2}, {3, 81, 2}, {5, 84, 4}, {11, 81, 2}, {13, 79, 2}, {17, 77, 6}, {25, 72, 2}, {27, 74, 2},
		         {33, 77, 2}, {35, 81, 2}, {37, 86, 4}, {43, 84, 2}, {45, 81, 2}, {49, 79, 6}, {57, 77, 6} },
		hat = { 9, 25, 41, 57 },
	},
	-- play: long and sparse, a quiet night to think in
	play = {
		len = 128,
		bass = { {1, 41, 14}, {17, 48, 14}, {33, 46, 14}, {49, 45, 14}, {65, 41, 14}, {81, 50, 14}, {97, 46, 14}, {113, 48, 14} },
		pad = { {1, 60, 28}, {1, 65, 28}, {33, 58, 28}, {33, 62, 28}, {65, 57, 28}, {65, 60, 28}, {97, 58, 28}, {97, 65, 28} },
		lead = { {13, 84, 3}, {17, 81, 3}, {45, 79, 3}, {49, 77, 6}, {77, 81, 3}, {81, 84, 3}, {109, 86, 3}, {113, 84, 8} },
		hat = { 9, 41, 73, 105 },
	},
	-- the ceremony: a short bright fanfare that loops softly under the stamp
	solved = {
		len = 32,
		bass = { {1, 41, 6}, {9, 48, 6}, {17, 46, 6}, {25, 48, 6} },
		pad = { {1, 60, 14}, {1, 65, 14}, {17, 62, 14}, {17, 65, 14} },
		lead = { {1, 77, 2}, {3, 81, 2}, {5, 84, 4}, {11, 86, 2}, {13, 84, 2}, {17, 81, 2}, {19, 84, 2}, {21, 89, 6} },
		hat = { 5, 13, 21, 29 },
	},
}

local seqs, current = {}, nil
Music.enabled = true

local function instrument(wave, a, d, s, r, vol, voices)
	local inst = snd.instrument.new()
	for _ = 1, voices or 1 do
		local syn = snd.synth.new(wave)
		syn:setADSR(a, d, s, r)
		syn:setVolume(vol)
		inst:addVoice(syn)
	end
	return inst
end

local function track(inst, notes, drum)
	local t = snd.track.new()
	t:setInstrument(inst)
	for _, n in ipairs(notes) do
		if drum then t:addNote(n, drum, 1, 1) else t:addNote(n[1], n[2], n[3], 1) end
	end
	return t
end

function Music.init()
	local bassI = instrument(snd.kWaveTriangle, 0.02, 0.4, 0.4, 0.3, 0.45)
	local leadI = instrument(snd.kWaveSine, 0.01, 0.3, 0.25, 0.3, 0.3)
	local hatI = instrument(snd.kWaveNoise, 0.001, 0.02, 0, 0.01, 0.06)
	for name, p in pairs(PATTERNS) do
		local s = snd.sequence.new()
		local padI = instrument(snd.kWaveSine, 0.4, 0.5, 0.5, 0.8, 0.12, 2) -- two voices: chords
		s:addTrack(track(bassI, p.bass))
		s:addTrack(track(padI, p.pad))
		s:addTrack(track(leadI, p.lead))
		s:addTrack(track(hatI, p.hat, 90))
		s:setTempo(STEPS_PER_S)
		s:setLoops(1, p.len, 0)
		seqs[name] = s
	end
end

function Music.play(name)
	if name == current or not seqs[name] then return end
	if current then seqs[current]:stop() end
	current = name
	if Music.enabled then seqs[name]:play() end
end

function Music.setEnabled(on)
	Music.enabled = on
	if current then
		if on then seqs[current]:play() else seqs[current]:stop() end
	end
end

function Music.current() return current end
Music.PATTERNS = PATTERNS
