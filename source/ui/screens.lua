-- ui/screens.lua: the screens around the board. Title, the select tabs,
-- the play panel, the constellation ceremony, and the feat toast. Text budget
-- (SKILL §9c): gameplay <= 4, title <= 3, results <= 7, select <= 8.

local pd <const> = playdate
local gfx <const> = pd.graphics

Ui = {}

local W <const>, B <const> = gfx.kColorWhite, gfx.kColorBlack
local NAMES <const> = { "Dusk", "Evening", "Night", "Midnight", "Deep Sky" }
local MONTHS <const> = { "JAN", "FEB", "MAR", "APR", "MAY", "JUN", "JUL", "AUG", "SEP", "OCT", "NOV", "DEC" }
Ui.NAMES = NAMES

local toasts = {}
local shakeT, shakeA = 0, 0

function Ui.init() end

function Ui.toast(text)
	toasts[#toasts + 1] = { text = text, t = 0 }
end

function Ui.shake(a)
	shakeA = math.max(shakeA, a)
	shakeT = 0.25
end

function Ui.effects(dt)
	if shakeT > 0 then
		shakeT = shakeT - dt
		local a = math.max(0, math.floor(shakeA * shakeT / 0.25 + 0.5))
		pd.display.setOffset(math.random(-a, a), math.random(-a, a))
		if shakeT <= 0 then shakeA = 0; pd.display.setOffset(0, 0) end
	end
end

--- top: during the ceremony, where the bottom line says how to go on
function Ui.drawToasts(dt, top)
	local t = toasts[1]
	if not t then return end
	t.t = t.t + dt
	local y = 240 - 30
	if t.t < 0.25 then y = 240 - 30 * t.t / 0.25 end
	if t.t > 2.4 then y = 210 + (t.t - 2.4) * 120 end
	if top then y = 212 - y end
	gfx.setColor(B)
	gfx.fillRoundRect(60, y - 2, 280, 28, 6)
	gfx.setColor(W)
	gfx.setLineWidth(2)
	gfx.drawRoundRect(60, y - 2, 280, 28, 6)
	gfx.setLineWidth(1)
	Art.star(78, y + 12, 7, true)
	Art.text(t.text, 92, y + 4, Art.fonts.bold)
	if t.t > 2.7 then table.remove(toasts, 1) end
end


-- ------------------------------------------------------------------ title

function Ui.title(G)
	local t = G.t
	-- the baked night: a huge moon rising on the right, specks, the title
	Art.titleImg:draw(0, 0)
	-- the attract: the demo sky's stars come out one by one under the title,
	-- each where it sits in its sky, then join into the constellation
	local D = G.demo
	local Bd = D.B
	local n = Bd.n
	local ax, ay, aw, ah = 24, 104, 176, 84
	local pts = {}
	for r = 1, n do
		local c = Bd.star[r]
		if c > 0 then
			pts[r] = { math.floor(ax + (c - 0.5) * aw / n), math.floor(ay + (r - 0.5) * ah / n) }
		end
	end
	if D.k >= n then
		gfx.setColor(W)
		local upto = math.min(n - 1, D.hold * 4)
		for k = 1, n - 1 do
			local f = math.max(0, math.min(1, upto - (k - 1)))
			local p1, p2 = pts[k], pts[k + 1]
			if f > 0 and p1 and p2 then
				gfx.drawLine(p1[1], p1[2], math.floor(p1[1] + (p2[1] - p1[1]) * f), math.floor(p1[2] + (p2[2] - p1[2]) * f))
			end
		end
	end
	for r = 1, n do
		local p = pts[r]
		if p then
			local g = D.glow[r] or 1
			if g < 1 then
				gfx.setColor(W)
				gfx.drawCircleAtPoint(p[1], p[2], math.floor(4 + g * 14))
			end
			Art.star(p[1], p[2], 6 + ((r * 7) % 3), true)
		end
	end
	Art.text("star battle puzzles", 18, 82, Art.fonts.bold)
	if (t * 1.5) % 2 < 1.4 then
		gfx.setColor(B)
		gfx.fillRect(14, 206, 94, 22)
		Art.text("press A", 22, 209, Art.fonts.bold)
	end
end

-- ------------------------------------------------------------------ select

local function tabs(G)
	for k, kind in ipairs(Game.TABS) do
		local x = 28 + (k - 1) * 57
		local on = k == G.tab
		if on then
			gfx.setColor(W)
			if G.focus == "tabs" and (G.t * 3) % 2 < 1.5 then
				gfx.setLineWidth(2)
				gfx.drawRoundRect(x - 24, 1, 48, 33, 6)
				gfx.setLineWidth(1)
			else
				gfx.drawRoundRect(x - 24, 1, 48, 33, 6)
			end
		end
		Art.tabIcon(kind, x, 16, on)
	end
	gfx.setColor(W)
	gfx.drawLine(0, 37, 400, 37)
end

-- the district's own night sky: one star per charted sky, bright by stars earned
local function districtSky(G, d, x, y, w, h)
	local count = #Districts[d].puzzles
	gfx.setColor(W)
	gfx.drawLine(x, y + h, x + w, y + h)
	for i = 1, count do
		local r = Game.record(G, d, i)
		local sx = x + 4 + ((i * 37) % (w - 8))
		local sy = y + 3 + ((i * 23) % (h - 6))
		if r then Art.star(sx, sy, 2 + r.s, true)
		else gfx.fillRect(sx, sy, 1, 1) end
	end
end

local function lotsGrid(G, d)
	local count = #Districts[d].puzzles
	local sel = G.lots[d]
	for i = 1, count do
		local col, row = (i - 1) % 6, (i - 1) // 6
		local x, y = 12 + col * 34, 46 + row * 34
		local r = Game.record(G, d, i)
		gfx.setColor(W)
		local f = Art.fonts.bold
		if r then
			-- charted: a lit lot, its number in black, a pip per star along the top
			gfx.fillRect(x, y, 30, 30)
			Art.text(tostring(i), x + 15, y + 9, f, "center", true)
			gfx.setColor(B)
			for s = 1, r.s do gfx.fillRect(x + 6 + (s - 1) * 7, y + 3, 4, 3) end
			gfx.setColor(W)
		elseif Game.isOpen(G, d, i) then
			gfx.drawRect(x, y, 30, 30)
			gfx.drawRect(x + 1, y + 1, 28, 28)
			Art.text(tostring(i), x + 15, y + 8, f, "center")
		else
			gfx.setPattern(Art.DARK)
			gfx.fillRect(x, y, 30, 30)
			gfx.setColor(W)
		end
		if i == sel and G.focus == "lots" then
			gfx.setLineWidth(3)
			local p = math.floor((math.sin(G.t * 6) + 1))
			gfx.drawRect(x - 3 - p, y - 3 - p, 36 + 2 * p, 36 + 2 * p)
			gfx.setLineWidth(1)
		end
	end
end

local function lotPanel(G, d)
	local i = G.lots[d]
	local x = 226
	Art.text(NAMES[d], x, 44, Art.fonts.mid)
	Art.text(Game.solvedIn(G, d) .. "/" .. #Districts[d].puzzles, 396, 50, Art.fonts.bold, "right")
	local p = Districts[d].puzzles[i]
	Art.text("No. " .. i, x, 76, Art.fonts.big)
	local r = Game.record(G, d, i)
	for s = 1, 3 do Art.starSlot(x + 10 + (s - 1) * 22, 122, 8, r and r.s >= s) end
	if Game.inProgress(G, d, i) then
		Art.text("unfinished", x, 138, Art.fonts.bold)
	elseif r then
		Art.text("best " .. Art.clock(r.t), x, 138, Art.fonts.bold)
	elseif not Game.isOpen(G, d, i) then
		Art.text("locked", x, 138, Art.fonts.bold)
	end
	Art.text("par " .. Art.clock(p.par), x, 156, Art.fonts.bold)
	-- a small preview of the regions, right of the stats
	if Game.isOpen(G, d, i) then
		local cs = math.floor(66 / p.n)
		Art.miniSky(p, 396 - p.n * cs, 80, cs, r ~= nil)
	end
	districtSky(G, d, x, 180, 170, 50)
end

local function dailyPanel(G)
	local p = Game.dailyPuzzle(G)
	local done = Game.dailyDone(G)
	local Dt = G.date
	local label = Dt and (Dt.day .. " " .. MONTHS[Dt.month]) or "TODAY"
	Art.text("Daily sky", 20, 48, Art.fonts.mid)
	Art.text(label, 20, 78, Art.fonts.big)
	local s = G.save.daily
	local streak = (s.last == G.day or s.last == G.day - 1) and s.streak or 0
	Art.text("streak " .. streak, 20, 124, Art.fonts.bold)
	if s.best > 0 then Art.text("best " .. Art.clock(s.best), 20, 144, Art.fonts.bold) end
	if done then
		Art.text("charted today", 20, 200, Art.fonts.bold)
	elseif (G.t * 1.5) % 2 < 1.4 then
		Art.text("A to chart", 20, 200, Art.fonts.bold)
	end
	local cs = math.floor(150 / p.n)
	Art.miniSky(p, 300 - p.n * cs // 2, 136 - p.n * cs // 2, cs, done)
end

local function featsPanel(G)
	local got = 0
	for _, f in ipairs(Const.FEATS) do if G.save.feats[f.id] then got = got + 1 end end
	Art.text("Feats", 20, 44, Art.fonts.mid)
	Art.text(got .. "/" .. #Const.FEATS, 380, 50, Art.fonts.bold, "right")
	for k, f in ipairs(Const.FEATS) do
		local col, row = (k - 1) % 5, (k - 1) // 5
		local x, y = 40 + col * 44, 96 + row * 44
		local on = G.save.feats[f.id]
		gfx.setColor(W)
		if on then
			gfx.fillCircleAtPoint(x, y, 16)
			Art.star(x, y, 9, false)
		else
			gfx.drawCircleAtPoint(x, y, 16)
			Art.starSlot(x, y, 8, false)
		end
		if k == G.featCursor and G.focus == "lots" then
			gfx.setLineWidth(2)
			gfx.drawCircleAtPoint(x, y, 20 + math.floor(math.sin(G.t * 6) + 1))
			gfx.setLineWidth(1)
		end
	end
	local f = Const.FEATS[G.featCursor]
	Art.text(f.name, 246, 96, Art.fonts.bold)
	Art.text(f.how, 246, 116, Art.fonts.small)
	if G.save.feats[f.id] then Art.text("earned", 246, 140, Art.fonts.small)
	else
		local cur, goal = Game.featProgress(G, f.id)
		if cur then
			Art.text(cur .. " / " .. goal, 246, 140, Art.fonts.small)
			gfx.setColor(W)
			gfx.drawRect(246, 158, 120, 8)
			gfx.fillRect(248, 160, math.floor(116 * cur / goal), 4)
		end
	end
end

function Ui.select(G)
	tabs(G)
	local tab = Game.TABS[G.tab]
	if tab == "daily" then dailyPanel(G)
	elseif tab == "feats" then featsPanel(G)
	else
		lotsGrid(G, tab)
		lotPanel(G, tab)
	end
end

-- ------------------------------------------------------------------ play

-- what is wrong, in words: the first wrong unit, regions first
function Ui.problem(Bd, S)
	for k = 1, Bd.n do
		if S.reg[k] == "bad" then return "two stars in a region" end
	end
	for k = 1, Bd.n do
		if S.reg[k] == "dead" then return "no room in a region" end
	end
	for k = 1, Bd.n do
		if S.row[k] == "dead" then return "no room in a row" end
	end
	for k = 1, Bd.n do
		if S.col[k] == "dead" then return "no room in a column" end
		if S.col[k] == "bad" then return "two stars in a column" end
	end
	return nil
end

function Ui.play(G, dt)
	local P = G.play
	local Bd = P.B
	local t = G.t
	local frac = Game.dialFraction(G)
	Art.sky(t, 50)
	Art.board(P, t, frac)

	local x = Const.PANEL_X
	Art.panel(P, t)
	-- under the moon: the stars placed so far, big
	local placed = Board.placed(Bd)
	Art.text(placed .. "/" .. Bd.n, x + 78, 140, Art.fonts.big, "center")
	-- a wrong unit says why, on a white plate
	local msg = not P.rest and Ui.problem(Bd, P.S)
	if msg then
		local f = Art.fonts.small
		local w = f:getTextWidth(msg) + 14
		gfx.setColor(W)
		gfx.fillRoundRect(x + 78 - w // 2, 178, w, f:getHeight() + 6, 4)
		Art.text(msg, x + 78, 181, f, "center", true)
	end
	-- the foot: which sky, and the clock
	local label = P.d == "daily" and "DAILY" or (string.upper(NAMES[P.d]) .. " " .. P.i)
	Art.text(label, x + 6, 216, Art.fonts.small)
	Art.text(Art.clock(P.time), 394, 214, Art.fonts.bold, "right")
	-- the coach on the first skies covers the moon with its plate
	if P.coach then
		local lines = Ui.coachLines(P)
		gfx.setColor(B)
		gfx.fillRoundRect(x + 2, 4, 154, 128, 8)
		gfx.setColor(W)
		gfx.setLineWidth(2)
		gfx.drawRoundRect(x + 2, 4, 154, 128, 8)
		gfx.setLineWidth(1)
		for k, line in ipairs(lines) do Art.text(line, x + 10, 10 + (k - 1) * 19, Art.fonts.small) end
	end
	if P.confirm then
		gfx.setColor(B)
		gfx.fillRoundRect(110, 86, 180, 68, 8)
		gfx.setColor(W)
		gfx.setLineWidth(2)
		gfx.drawRoundRect(110, 86, 180, 68, 8)
		gfx.setLineWidth(1)
		Art.text("Clear the sky?", 200, 96, Art.fonts.bold, "center")
		Art.text("A clear   B keep", 200, 124, Art.fonts.bold, "center")
	end
end

-- coach lines: short enough for the 160 px panel in the small font
Ui.COACH = {
	{ "One star in every", "row, column and", "region (the walls).", "", "Ringed: the smallest", "region. Start there." },
	{ "Stars never touch,", "not even corners.", "Crank: slide the", "row's star along.", "", "Up/down: pick a row." },
	{ "B: dot a cell (no", "star). The crank", "skips dots.", "A: star here / off.", "Menu: hint, leave.", "" },
}

function Ui.coachLines(P)
	local lines = Ui.COACH[P.coach]
	if P.coach == 1 and P.coachReg then
		local size = #P.B.regCells[P.coachReg]
		local out = { lines[1], lines[2], lines[3], "" }
		out[5] = "Ringed: a region"
		out[6] = size == 1 and "of 1 cell. Star it!" or ("of " .. size .. " cells. Start!")
		return out
	end
	return lines
end

-- ------------------------------------------------------------------ solved

function Ui.solved(G)
	local P = G.play
	local Bd = P.B
	local n = Bd.n
	local t = G.t
	local beat = Const.BEAT_STAR
	local L = Art.layout(n)
	Art.sky(t, 50)
	-- the walls fade to grey as the stars take over
	Art.walls(Bd, L, t > n * beat * 0.5)
	-- the stars light row by row with a ring that opens out
	for r = 1, n do
		local at = (r - 1) * beat
		if t >= at then
			local x, y = Art.cellXY(L, r, Bd.star[r])
			local cx, cy = x + L.cs // 2, y + L.cs // 2
			local k = math.min(1, (t - at) / (beat * 2))
			if k < 1 then
				gfx.setColor(W)
				gfx.drawCircleAtPoint(cx, cy, math.floor(L.cs * (0.3 + k * 0.9)))
			end
			Art.bigStar(cx, cy, math.floor(L.cs * 0.36), t, r)
		end
	end
	local linesAt = n * beat
	if t > linesAt then Art.constellation(Bd, L, (t - linesAt) / Const.BEAT_LINES * (n - 1)) end

	-- the stamp: CHARTED, its name, the time and stars
	local st = t - n * beat - Const.BEAT_LINES
	local x = 250
	if st > 0 then
		local drop = math.max(0, 1 - st / 0.2)
		Art.text("CHARTED", x, 30 - math.floor(drop * 20), Art.fonts.mid)
		gfx.setColor(W)
		gfx.fillRect(x, 55, 142, 2)
		Art.text(Art.constellationName(Bd.p, P.i):gsub("^The ", ""), x, 58, Art.fonts.small)
	end
	if st > 0.25 then
		Art.text(Art.clock(P.secs or P.time), x, 80, Art.fonts.big)
		Art.text("par " .. Art.clock(Bd.p.par), x, 116, Art.fonts.bold)
	end
	for s = 1, 3 do
		local at = 0.45 + (s - 1) * 0.18
		local cx = x + 16 + (s - 1) * 38
		if st > at then
			local pop = math.max(0, 1 - (st - at) / 0.15)
			Art.starSlot(cx, 154, 13 + math.floor(pop * 6), s <= P.stars)
		end
	end
	if st > 1 then
		if P.newBest then Art.text("new best", x, 180, Art.fonts.bold) end
		if (t * 1.5) % 2 < 1.4 then
			local more = P.d ~= "daily" and P.i < #Districts[P.d].puzzles
			Art.text(more and "A next sky" or "A done", x, 214, Art.fonts.bold)
		end
	end
end
