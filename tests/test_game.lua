-- test_game.lua: the real controller, driven through Game.tick. No stub.
--   lua tests/test_game.lua
dofile("tests/load.lua")
local passes, fails = 0, 0
local function ok(c, m) if c then passes = passes + 1 else fails = fails + 1; print("FAIL: " .. m) end end
local DT = 1 / 30
local function tick(G, inp) return Game.tick(G, inp or { crank = 0 }, DT) end
local function has(evs, kind) for _, e in ipairs(evs) do if e.kind == kind then return e end end end

-- title -> select -> play
local G = Game.new({ day = 20799 })
ok(G.state == "title", "boots to the title")
for _ = 1, 120 do tick(G) end
ok(G.demo.k > 0, "the attract title charts stars by itself")
tick(G, { crank = 0, a = true, any = true })
ok(G.state == "select" and Game.TABS[G.tab] == 1, "A leaves the title for the Dusk lots")
G.tab = 3
tick(G, { crank = 0, a = true })
ok(G.state == "play" and G.play.d == 2 and G.play.i == 1, "A opens Evening 1")

-- the crank slides the cursor row's star, and the cursor rides with it
local P = G.play
local B = P.B
P.r, P.c = 1, 1
local step = Const.PRESETS[G.preset]
local evs = tick(G, { crank = step })
ok(B.star[1] == 1 and has(evs, "slide"), "one detent puts row 1's star in column 1")
tick(G, { crank = step })
ok(B.star[1] == 2 and P.c == 2, "the next detent slides it to column 2; the cursor follows")
tick(G, { crank = -step }); tick(G, { crank = -step })
ok(B.star[1] == 0, "turning back past column 1 takes the star down")
evs = tick(G, { crank = -step })
ok(has(evs, "refuse"), "the dial refuses below an empty row")

-- a star below skips the touching columns and blinks the star that caused it
P.r = 1
B.star[1] = 0
Board.setStar(B, 2, 2)
tick(G, { crank = step })
ok(B.star[1] == 4 and P.block[Board.cell(B, 2, 2)], "row 1 skips columns 1..3 next to row 2's star, which blinks")
B.star[1], B.star[2] = 0, 0

-- B dots a cell, the dial skips it; A places and takes down
P.r, P.c = 3, 1
tick(G, { crank = 0, b = true })
ok(B.dot[Board.cell(B, 3, 1)], "B dots the cursor cell")
tick(G, { crank = step })
ok(B.star[3] == 2, "the dial skips the dotted column")
P.c = 5
tick(G, { crank = 0, a = true })
ok(B.star[3] == 5, "A puts the row's star under the cursor")
tick(G, { crank = 0, a = true })
ok(B.star[3] == 0, "A on the star takes it down")
Board.setStar(B, 2, 4)
P.r, P.c = 3, 4
evs = tick(G, { crank = 0, a = true })
ok(B.star[3] == 0 and has(evs, "refuse") and P.block[Board.cell(B, 2, 4)], "A refuses a clashing cell and blinks the star in the way")
Board.reset(B)
P.S = Board.states(B)

-- moving spends the half-turned residue (SKILL §10)
P.r = 1
tick(G, { crank = step * 0.8 })
tick(G, { crank = 0, downP = true })
tick(G, { crank = step * 0.3 })
ok(B.star[2] == 0, "a half turn is not banked across a move")

-- a region getting its star chimes; two stars in one region buzz once
Board.reset(B)
P.S = Board.states(B)
local r1 = B.order[1]
P.r, P.c = r1, 1
local chimed, buzzed = false, 0
for _ = 1, 20 do
	if B.star[r1] == B.sol[r1] then break end
	evs = tick(G, { crank = step })
	if has(evs, "region_ok") then chimed = true end
end
-- judged once the crank rests, not on every column the star passes
for _ = 1, 40 do if has(tick(G, {}), "region_ok") then chimed = true end end
ok(B.star[r1] == B.sol[r1], "the crank reaches the first proved column")
ok(chimed, "its region chimes when it gets a star")
-- a wrong second star in the same region
local k = B.reg[Board.cell(B, r1, B.sol[r1])]
local wr, wc
for _, cell in ipairs(B.regCells[k]) do
	local r, c = Board.rc(B, cell)
	if r ~= r1 and not Board.clash(B, r, c) then wr, wc = r, c break end
end
if wr then
	P.r, P.c = wr, wc
	evs = tick(G, { crank = 0, a = true })
	ok(has(evs, "unit_bad") and P.S.reg[k] == "bad", "a second star in a region buzzes and reads bad")
	tick(G, { crank = 0, a = true })
	ok(P.S.reg[k] == "ok", "taking it down makes the region right again")
end

-- hints finish the sky and the ceremony runs through its beats
local hints = 0
while G.state == "play" and hints < 20 do tick(G, { crank = 0, hint = true }); hints = hints + 1 end
ok(G.state == "solved", "hints finish the sky")
ok(G.play.stars == 1, "a hinted sky earns one star")
local lit, stamped = 0, false
for _ = 1, 30 * 6 do
	evs = tick(G)
	if has(evs, "light") then lit = lit + 1 end
	if has(evs, "stamp") then stamped = true end
end
ok(lit == G.play.B.n and stamped, "the ceremony lights every row, then stamps")
tick(G, { crank = 0, a = true })
ok(G.state == "play" and G.play.i == 2, "A after the ceremony opens the next sky")

-- a clean solve earns three stars inside par
local G2 = Game.new({ day = 3 })
Game.start(G2, {}, 1, 3)
local pilot = Pilot.new(20, 0.05)
for _ = 1, 30 * 120 do
	if G2.state ~= "play" then break end
	tick(G2, Pilot.input(pilot, G2, DT))
end
ok(G2.state == "solved" and G2.play.hints == 0 and G2.play.stars == 3, "the pilot charts Dusk 3 with three stars")
ok(G2.save.solved["1:3"] and G2.save.feats.first_light, "the record and First Light are saved")

-- unlocks: three ahead of the number solved
ok(Game.isOpen(G2, 1, 4) and not Game.isOpen(G2, 1, 6), "skies open three past the number solved")

-- the first Dusk sky coaches, ringing the smallest region with the cursor in it
local G3 = Game.new({ day = 5 })
Game.start(G3, {}, 1, 1)
local P3 = G3.play
ok(P3.coach == 1 and P3.coachReg == Game.teachingRegion(P3.B), "Dusk 1 opens on the coach, ringing the smallest region")
ok(P3.B.reg[Board.cell(P3.B, P3.r, P3.c)] == P3.coachReg, "the cursor starts inside the ringed region")
-- charting that region right moves the coach on
local rr
for r = 1, P3.B.n do if P3.B.reg[Board.cell(P3.B, r, P3.B.sol[r])] == P3.coachReg then rr = r end end
Board.setStar(P3.B, rr, P3.B.sol[rr])
Game.recheck(G3, {})
ok(P3.coach == 2, "the ringed region's star moves the coach to plate 2")

-- leave keeps the sky; reopening resumes it
Game.start(G3, {}, 1, 2)
Board.setStar(G3.play.B, 1, G3.play.B.sol[1])
G3.play.B.dot[7] = true
tick(G3, { crank = 0, leave = true })
ok(G3.state == "select" and G3.save.wip["1:2"], "leave snapshots the sky")
Game.start(G3, {}, 1, 2)
ok(G3.play.resumed and G3.play.B.star[1] == G3.play.B.sol[1] and G3.play.B.dot[7], "reopening restores stars and dots")
-- a mangled snapshot never breaks the rules
G3.save.wip["1:2"] = { stars = "1,1,1,1,1", dots = "x,99,3", time = "z" }
Game.start(G3, {}, 1, 2)
local clean = true
for r = 1, G3.play.B.n do
	local c = G3.play.B.star[r]
	if c > 0 and Board.clash(G3.play.B, r, c) then clean = false end
end
ok(clean and G3.play.time == 0, "a snapshot that breaks the rules is cleaned on load")

-- restart asks first
tick(G3, { crank = 0, restart = true })
ok(G3.play.confirm, "restart asks")
tick(G3, { crank = 0, b = true })
ok(not G3.play.confirm, "B keeps the sky")

-- the daily: weekday bands and the streak
ok(Game.weekday(20794) == 0, "2026-12-07 was a Monday")
local per = #Daily // 7
ok(Game.dailyIndex(20794) <= per and Game.dailyIndex(20800) > 6 * per, "Monday draws from the easiest band, Sunday the hardest")
local G4 = Game.new({ day = 100 })
G4.save.daily = { last = 99, streak = 6, best = 0 }
Game.start(G4, {}, "daily", 0)
while G4.state == "play" do tick(G4, { crank = 0, hint = true }) end
ok(G4.save.daily.streak == 7 and G4.save.feats.streak_7, "a daily the day after extends the streak to 7")

-- a daily left open across midnight counts for the day it was drawn for
local G6 = Game.new({ day = 200 })
G6.save.daily = { last = 199, streak = 2, best = 0 }
Game.start(G6, {}, "daily", 0)
local sky200 = G6.play.B.p
Board.setStar(G6.play.B, 1, G6.play.B.sol[1])
Game.setDay(G6, 201)
Game.snapshot(G6)
ok(G6.save.wip["daily:200"] and not G6.save.wip["daily:201"], "the snapshot keeps the day the daily was drawn for")
while G6.state == "play" do tick(G6, { crank = 0, hint = true }) end
ok(G6.save.daily.last == 200 and G6.save.daily.streak == 3, "finishing after midnight credits the old day")
ok(Game.dailyPuzzle(G6) ~= sky200 or #Daily < 2, "the new day draws its own sky")
ok(not G6.save.wip["daily:200"], "finishing the daily drops its slot")

-- a hint taken and its star taken down again still counts when the sky is reopened
local GH = Game.new({ day = 300 })
Game.start(GH, {}, "daily", 0)
tick(GH, { crank = 0, hint = true })
for r = 1, GH.play.B.n do GH.play.B.star[r] = 0 end
for i = 1, GH.play.B.n * GH.play.B.n do GH.play.B.dot[i] = nil end
tick(GH, { crank = 0, leave = true })
ok(GH.save.wip["daily:300"] and GH.save.wip["daily:300"].hints == 1, "an emptied sky keeps its slot while it holds a hint")
Game.start(GH, {}, "daily", 0)
ok(GH.play.hints == 1, "the hint is still counted when the emptied sky is reopened")

-- every unfinished sky keeps its own slot; untouched skies write nothing
local GS = Game.new({ day = 30 })
GS.save.solved["1:1"] = { t = 1, s = 1 }; GS.save.solved["1:2"] = { t = 1, s = 1 }
Game.start(GS, {}, 1, 1)
Board.setStar(GS.play.B, 1, GS.play.B.sol[1])
tick(GS, { crank = 0, leave = true })
Game.start(GS, {}, 1, 2)
tick(GS, { crank = 0, leave = true })
ok(GS.save.wip["1:1"] and not GS.save.wip["1:2"], "leaving an untouched sky writes no slot")
Game.start(GS, {}, 1, 2)
GS.play.B.dot[3] = true
tick(GS, { crank = 0, leave = true })
Game.start(GS, {}, 1, 1)
ok(GS.play.resumed and GS.play.B.star[1] == GS.play.B.sol[1], "starting another sky does not wipe the first one's slot")
ok(Game.inProgress(GS, 1, 1) and Game.inProgress(GS, 1, 2), "two skies in progress, two slots")
tick(GS, { crank = 0, leave = true })
for k = 1, Game.WIP_MAX + 2 do GS.save.wip["5:" .. k] = { stars = "1", dots = "", time = 0, hints = 0, seq = 0 } end
Game.start(GS, {}, 1, 1)
Game.snapshot(GS)
local slots = 0
for _ in pairs(GS.save.wip) do slots = slots + 1 end
ok(slots == Game.WIP_MAX and GS.save.wip["1:1"], "at most WIP_MAX slots, the oldest go first")
while GS.state == "play" do tick(GS, { crank = 0, hint = true }) end
local left = 0
for _ in pairs(GS.save.wip) do left = left + 1 end
ok(not GS.save.wip["1:1"] and left == Game.WIP_MAX - 1, "charting a sky drops only its slot")

-- the select screen never banks crank residue across a focus change or a d-pad move
local GR = Game.new({ day = 5 })
tick(GR, { crank = 0, any = true, a = true })
GR.focus, GR.tab = "tabs", 2
tick(GR, { crank = Const.SELECT_STEP * 1.5 })
ok(GR.selAcc ~= 0, "residue banks on the tabs")
tick(GR, { crank = 0, downP = true })
ok(GR.focus == "lots" and GR.selAcc == 0, "returning focus to the lots spends the residue")
tick(GR, { crank = Const.SELECT_STEP * 0.8 })
tick(GR, { crank = 0, downP = true })
ok(GR.selAcc == 0, "a d-pad move spends the residue")
local lot = GR.lots[1]
tick(GR, { crank = Const.SELECT_STEP * 0.3 })
ok(GR.lots[1] == lot, "a small turn after the move does not jump a lot")

-- randomized input never errors, in every state (SKILL §5)
math.randomseed(7)
local keys = { "upP", "downP", "leftP", "rightP", "a", "b", "up", "down", "left", "right", "any" }
local G5 = Game.new({ day = 5 })
local good = true
for _ = 1, 20000 do
	local inp = { crank = (math.random() - 0.5) * 120 }
	for _, kk in ipairs(keys) do if math.random() < 0.06 then inp[kk] = true end end
	if math.random() < 0.002 then inp.hint = true end
	if math.random() < 0.0005 then inp.restart = true end
	if math.random() < 0.0005 then inp.leave = true end
	local fine, err = pcall(Game.tick, G5, inp, DT)
	if not fine then good = false; print(err); break end
	if G5.state == "play" then
		local Bx = G5.play.B
		for r = 1, Bx.n do
			local c = Bx.star[r]
			if c > 0 and Board.clash(Bx, r, c) then good = false; print("clash", r, c) break end
		end
	end
	if not good then break end
end
ok(good, "20000 random frames: no error, and no two stars ever share a column or touch")

-- the cursor opens on the first unsolved puzzle; only an unaided first solve sets the daily best
do
	local GF = Game.new({ day = 500, save = { solved = { ["1:1"] = { s = 1, t = 9 }, ["1:2"] = { s = 1, t = 9 } } } })
	ok(GF.lots[1] == 3 and GF.lots[2] == 1, "the first unsolved puzzle is preselected")
	local function daily(best, last)
		local GD = Game.new({ day = 500 })
		GD.save.daily.best, GD.save.daily.last = best, last
		Game.start(GD, {}, "daily", 0)
		for _ = 1, 400 do
			if GD.state ~= "play" then break end
			Game.tick(GD, { crank = 0, hint = true }, 1 / 30)
		end
		return GD
	end
	local GD = daily(300, 499)
	ok(GD.state == "solved" and GD.save.daily.best == 300 and not GD.play.newBest, "a hinted daily keeps the old best")
	ok(GD.save.daily.last == 500, "but counts for the streak")
end

print(passes .. " passed, " .. fails .. " failed")
os.exit(fails == 0 and 0 or 1)
