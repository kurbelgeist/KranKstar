-- probe.lua: every shipped sky is solvable through the real Game.tick by a
-- pilot that only walks and cranks (no hints), inside its par.  lua tests/probe.lua
dofile("tests/load.lua")
local DT = 1 / 30
local fails, slowest, count = 0, 0, 0
-- a person's pace: slow crank, a pause per cursor step, 4 s of thought per star
local PACE = { 6, 0.3, 4 }
local function run(d, i)
	count = count + 1
	local G = Game.new({ day = (d == "daily") and (i - 1) or 0 })
	Game.start(G, {}, d, i)
	local pilot = Pilot.new(PACE[1], PACE[2], PACE[3])
	local frames = 0
	while G.state == "play" and frames < 30 * 600 do
		Game.tick(G, Pilot.input(pilot, G, DT), DT)
		frames = frames + 1
	end
	local p = G.play
	if G.state ~= "solved" or p.hints > 0 or p.time > p.B.p.par then
		fails = fails + 1
		print("FAIL", d, i, G.state, p.hints)
	end
	slowest = math.max(slowest, p.time / p.B.p.par)
end
for d, D in ipairs(Districts) do for i = 1, #D.puzzles do run(d, i) end end
-- the daily index runs over days; drive each pool sky directly
for i = 1, #Daily do
	local G = Game.new({ day = 0 })
	local saved = Game.dailyPuzzle
	Game.dailyPuzzle = function() return Daily[i] end
	run("daily", 0)
	Game.dailyPuzzle = saved
end
print(string.format("probe: %d skies, %d failed; the pilot's slowest sky took %.2f of par", count, fails, slowest))
os.exit(fails == 0 and 0 or 1)
