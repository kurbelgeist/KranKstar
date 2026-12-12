-- sfx.lua: every cue, in F major pentatonic (the music's key), played at once
-- (Kai's CrankOrbit verdict: the player's own sounds never wait for the beat).
-- A star's column is its pitch: sliding a star along its row plays a scale,
-- and the ceremony plays the finished sky's stars back, row by row.

local snd <const> = playdate.sound

Sfx = {}

local v = {}
local function voice(name, wave, a, d, s, r, vol)
	local syn = snd.synth.new(wave)
	syn:setADSR(a, d, s, r)
	syn:setVolume(vol)
	v[name] = syn
end

-- F major pentatonic from C5: columns 1..9 climb this ladder
local LADDER <const> = { 72, 74, 77, 79, 81, 84, 86, 89, 91 }
Sfx.LADDER = LADDER

function Sfx.init()
	voice("slide", snd.kWaveSine, 0, 0.1, 0.1, 0.15, 0.5)
	voice("glint", snd.kWaveTriangle, 0, 0.05, 0, 0.1, 0.25)
	voice("down", snd.kWaveTriangle, 0, 0.06, 0, 0.05, 0.35)
	voice("tick", snd.kWaveSquare, 0, 0.015, 0, 0.01, 0.12)
	voice("buzz", snd.kWaveSquare, 0, 0.07, 0, 0.03, 0.22)
	voice("chime", snd.kWaveSine, 0, 0.3, 0.2, 0.3, 0.5)
	voice("bell", snd.kWaveTriangle, 0, 0.5, 0.1, 0.4, 0.5)
	voice("light", snd.kWaveSine, 0, 0.25, 0.1, 0.3, 0.45)
	voice("thud", snd.kWaveNoise, 0, 0.12, 0, 0.05, 0.35)
	voice("pad", snd.kWaveSine, 0.2, 0.6, 0.3, 0.8, 0.3)
end

local function seq(name, notes, gap, len, vel)
	local now = snd.getCurrentTime()
	for i, n in ipairs(notes) do v[name]:playMIDINote(n, vel or 0.8, len or gap, now + (i - 1) * gap) end
end

function Sfx.play(e, G)
	local k = e.kind
	if k == "slide" then
		if e.c == 0 then v.down:playMIDINote(53, 0.6, 0.06)
		else
			v.slide:playMIDINote(LADDER[e.c], 0.8, 0.1)
			v.glint:playMIDINote(LADDER[e.c] + 12, 0.3, 0.03, snd.getCurrentTime() + 0.04)
		end
	elseif k == "refuse" then seq("buzz", { 41, 40 }, 0.05, 0.04)
	elseif k == "move" then v.tick:playMIDINote(84, 0.5, 0.015)
	elseif k == "edge" then v.thud:playMIDINote(40, 0.5, 0.04)
	elseif k == "dot" then v.tick:playMIDINote(e.on and 89 or 77, 0.6, 0.02)
	elseif k == "region_ok" then seq("chime", { 77, 84 }, 0.07, 0.12)
	elseif k == "unit_bad" then seq("buzz", { 47, 46 }, 0.09, 0.08)
	elseif k == "hint" then seq("chime", { 79, 84, 89 }, 0.05, 0.08, 0.5)
	elseif k == "restart" then seq("down", { 72, 67, 60 }, 0.06)
	elseif k == "solved" then seq("bell", { 65, 69, 72, 77 }, 0.08, 0.2)
	elseif k == "light" then
		-- the sky plays its stars back, row by row, each at its column's pitch
		local P = G and G.play
		if P and P.B.star[e.r] and P.B.star[e.r] > 0 then v.light:playMIDINote(LADDER[P.B.star[e.r]], 0.6, 0.15) end
	elseif k == "lines" then seq("pad", { 53, 60, 65, 69 }, 0.02, 1.2, 0.5)
	elseif k == "stamp" then
		v.thud:playMIDINote(36, 1, 0.12)
		local notes = { 72, 77, 81 }
		local out = {}
		for s = 1, e.stars do out[s] = notes[s] end
		seq("bell", out, 0.18, 0.25)
	elseif k == "feat" then seq("chime", { 72, 77, 81, 84 }, 0.09, 0.2)
	elseif k == "tab" or k == "lot" or k == "focus" then v.tick:playMIDINote(k == "tab" and 77 or 84, 0.5, 0.02)
	elseif k == "locked" then seq("buzz", { 41, 40 }, 0.05, 0.04)
	elseif k == "start" then seq("slide", { 72, 77, 81 }, 0.07, 0.1, 0.6)
	elseif k == "ask" then seq("tick", { 84, 79 }, 0.05)
	end
end
