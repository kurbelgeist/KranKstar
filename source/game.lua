-- game.lua: the controller. Plain Lua: Game.tick(G, input, dt) -> events.
--
-- States: title (attract: the pilot charts a real sky), select (tabs: Daily,
-- five districts, Feats), play, solved (the constellation ceremony).
-- input = { crank = degrees this frame, up/down/left/right = held,
--           upP/downP/leftP/rightP/a/b/any = pressed this frame,
--           hint/restart/leave = system-menu requests }
-- main.lua owns sound and motion: every event here has exactly one owner there.

Game = {}

local TABS <const> = { "daily", 1, 2, 3, 4, 5, "feats" }
Game.TABS = TABS
local DISTRICT_IDS <const> = { "dusk", "evening", "night", "midnight", "deep" }

local function ev(evs, kind, t)
	t = t or {}
	t.kind = kind
	evs[#evs + 1] = t
	return t
end

local function key(d, i) return d .. ":" .. i end

function Game.new(opts)
	opts = opts or {}
	local save = opts.save or {}
	save.solved = save.solved or {}
	save.daily = save.daily or { last = -1, streak = 0, best = 0 }
	save.feats = save.feats or {}
	save.slides = save.slides or 0
	save.wip = save.wip or {}
	local G = {
		state = "title", t = 0, save = save, day = opts.day or 0,
		preset = Const.PRESETS[opts.preset] and opts.preset or Const.PRESET_DEFAULT,
		tab = 2, focus = "lots", lots = { 1, 1, 1, 1, 1 }, featCursor = 1, selAcc = 0,
		demoIdx = 0, rep = {},
	}
	for d, D in ipairs(Districts) do
		for i = 1, #D.puzzles do if not save.solved[key(d, i)] then G.lots[d] = i break end end
	end
	Game.newDemo(G)
	return G
end

function Game.setPreset(G, name) if Const.PRESETS[name] then G.preset = name end end
function Game.setDay(G, day) G.day = day end

-- ---------------------------------------------------------------- progress

function Game.record(G, d, i) return G.save.solved[key(d, i)] end

function Game.solvedIn(G, d)
	local k = 0
	for i = 1, #Districts[d].puzzles do if G.save.solved[key(d, i)] then k = k + 1 end end
	return k
end

function Game.isOpen(G, d, i) return i <= Game.solvedIn(G, d) + Const.UNLOCK_AHEAD end

function Game.totalSolved(G)
	local k = 0
	for _ in pairs(G.save.solved) do k = k + 1 end
	return k
end

-- the daily pool is sorted by grade; the weekday picks a band (Monday easiest,
-- Sunday hardest) and the week number walks through it. 1970-01-01 was a Thursday.
function Game.weekday(day) return (day + 3) % 7 end -- 0 = Monday
function Game.dailyIndex(day)
	local per = #Daily // 7
	return Game.weekday(day) * per + (day // 7) % per + 1
end
function Game.dailyPuzzle(G) return Daily[Game.dailyIndex(G.day)] end

-- progress toward a feat, for the Feats tab: current, goal (nil if all-or-nothing)
function Game.featProgress(G, id)
	local s = G.save
	for d, name in ipairs(DISTRICT_IDS) do
		if id == name then return Game.solvedIn(G, d), #Districts[d].puzzles end
	end
	if id == "slides" then return math.min(1000, s.slides), 1000 end
	if id == "astronomer" then return math.min(100, Game.totalSolved(G)), 100 end
	if id == "streak_7" then
		-- (a lapsed streak is no streak)
		local live = (s.daily.last == G.day or s.daily.last == G.day - 1) and (s.daily.streak or 0) or 0
		return math.min(7, live), 7
	end
	if id == "stars_10" then
		local k = 0
		for _, r in pairs(s.solved) do if r.s >= 3 then k = k + 1 end end
		return math.min(10, k), 10
	end
	return nil
end

-- every unfinished sky keeps its own slot in the save (save.wip, keyed by
-- sky), so a quit, a sleep, a flat battery or a peek at another lot never
-- costs a long Deep Sky. At most Game.WIP_MAX slots; the oldest goes first.
-- An untouched sky writes nothing.
Game.WIP_MAX = 24

local function wipKey(d, i, day)
	if d == "daily" then return "daily:" .. tostring(day) end
	return tostring(d) .. ":" .. tostring(i)
end
Game.wipKey = wipKey

function Game.snapshot(G)
	local P = G.play
	if G.state ~= "play" or not P then return end
	local B = P.B
	local stars, dots = {}, {}
	local touched = false
	for r = 1, B.n do stars[r] = B.star[r]; if B.star[r] > 0 then touched = true end end
	for i = 1, B.n * B.n do if B.dot[i] then dots[#dots + 1] = i end end
	local wip = G.save.wip
	local k = wipKey(P.d, P.i, P.day or G.day)
	-- (a sky emptied again after a hint keeps its slot: the hint still counts)
	if not touched and #dots == 0 and (P.hints or 0) == 0 then wip[k] = nil return end
	G.save.wipSeq = (G.save.wipSeq or 0) + 1
	wip[k] = { stars = table.concat(stars, ","), dots = table.concat(dots, ","), time = P.time,
		hints = P.hints, seq = G.save.wipSeq }
	-- keep the newest slots only
	local keys = {}
	for kk in pairs(wip) do keys[#keys + 1] = kk end
	if #keys > Game.WIP_MAX then
		table.sort(keys, function(a, b) return (wip[a].seq or 0) < (wip[b].seq or 0) end)
		for j = 1, #keys - Game.WIP_MAX do wip[keys[j]] = nil end
	end
end

local function restore(G, P)
	local c = G.save.wip[wipKey(P.d, P.i, P.day or G.day)]
	if not c then return false end
	local B = P.B
	local r = 0
	for v in string.gmatch(c.stars or "", "[^,]+") do
		r = r + 1
		local x = tonumber(v)
		if r <= B.n and x and x >= 0 and x <= B.n and x == math.floor(x) then B.star[r] = x end
	end
	-- a save that breaks the column or touching rule is not ours: drop its stars
	for rr = 1, B.n do
		if B.star[rr] > 0 and Board.clash(B, rr, B.star[rr]) then B.star[rr] = 0 end
	end
	for v in string.gmatch(c.dots or "", "[^,]+") do
		local i = tonumber(v)
		if i and i >= 1 and i <= B.n * B.n and i == math.floor(i) and not Board.isStar(B, i) then B.dot[i] = true end
	end
	P.time = tonumber(c.time) or 0
	P.hints = tonumber(c.hints) or 0
	return true
end

function Game.inProgress(G, d, i)
	return G.save.wip[wipKey(d, i, G.day)] ~= nil
end
function Game.dailyDone(G) return G.save.daily.last == G.day end

-- ---------------------------------------------------------------- demo

-- the attract title charts real skies, star by star, in proof order
function Game.newDemo(G)
	G.demoIdx = G.demoIdx % 12 + 1
	local d = 2 + (G.demoIdx % 3)                 -- Evening, Night, Midnight skies
	local p = Districts[d].puzzles[(G.demoIdx * 7) % #Districts[d].puzzles + 1]
	G.demo = { B = Board.new(p), k = 0, t = 0, glow = {}, hold = 0 }
end

local function tickDemo(G, dt)
	local D = G.demo
	D.t = D.t + dt
	for r, v in pairs(D.glow) do D.glow[r] = math.min(1, v + dt * 2.5) end
	if D.k < #D.B.order then
		if D.t > 0.55 then
			D.t = 0
			D.k = D.k + 1
			local r = D.B.order[D.k]
			D.B.star[r] = D.B.sol[r]
			D.glow[r] = 0
			D.last = r
		end
	else
		D.hold = D.hold + dt
		if D.hold > 4 then Game.newDemo(G) end
	end
end

-- ---------------------------------------------------------------- play

-- the region the first coach plate rings: the smallest one (its star has the
-- fewest places to go; on the first skies it is often one or two cells)
function Game.teachingRegion(B)
	local best, size = nil, 99
	for k = 1, B.n do
		local s = #B.regCells[k]
		if s < size then best, size = k, s end
	end
	return best
end

function Game.start(G, evs, d, i)
	local p
	if d == "daily" then p = Game.dailyPuzzle(G) else p = Districts[d].puzzles[i] end
	local B = Board.new(p)
	local c = (B.n + 1) // 2
	G.play = {
		B = B, d = d, i = i, r = c, c = c, acc = 0, day = (d == "daily") and G.day or nil,
		time = 0, hints = 0, flash = {}, block = {}, slides = 0,
	}
	local P = G.play
	P.resumed = restore(G, P)
	-- the first Dusk skies teach: three short coach plates, and on the first
	-- sky the smallest region is ringed with the crane cursor in it
	if d == 1 and i <= 2 then
		if not P.resumed then P.coach, P.coachT = (i == 1) and 1 or 2, 0 end
		if i == 1 then
			local k = Game.teachingRegion(B)
			if k and Board.unitState(B, "reg", k) ~= "ok" then
				P.coach, P.coachT, P.coachReg = 1, 0, k
				if not P.resumed then P.r, P.c = Board.rc(B, B.regCells[k][1]) end
			end
		end
	end
	P.S = Board.states(B)
	G.state, G.t = "play", 0
	ev(evs, "state", { state = "play" })
	ev(evs, "start", { n = B.n })
end

local function dirs(G, inp, dt)
	-- pressed edges plus held auto-repeat, one move per frame at most
	local out = {}
	for _, d in ipairs({ "up", "down", "left", "right" }) do
		if inp[d .. "P"] then
			out[d] = true
			G.rep[d] = -Const.REPEAT_DELAY
		elseif inp[d] then
			G.rep[d] = (G.rep[d] or 0) + dt
			if G.rep[d] >= Const.REPEAT_EVERY then
				G.rep[d] = 0
				out[d] = true
			end
		else
			G.rep[d] = nil
		end
	end
	return out
end

-- re-read every unit after a change; a region that gets its star chimes, a
-- unit that turns wrong buzzes once
local function checkUnits(G, evs)
	local P = G.play
	local B = P.B
	local S = Board.states(B)
	for _, kind in ipairs({ "reg", "row", "col" }) do
		for k = 1, B.n do
			local st, prev = S[kind][k], P.S[kind][k]
			if st ~= prev then
				if kind == "reg" and st == "ok" then
					ev(evs, "region_ok", { k = k, tier = 2 })
					if P.coach == 1 and k == P.coachReg then P.coach, P.coachT = 2, 0
					elseif P.coach == 2 and P.coachT > 1 then P.coach, P.coachT = 3, 0 end
				elseif Board.wrong(st) and not Board.wrong(prev) then
					ev(evs, "unit_bad", { what = kind, k = k })
				end
			end
		end
	end
	P.S = S
end

-- re-read the units after a change made outside the dial (tests)
function Game.recheck(G, evs) checkUnits(G, evs) end

local function award(G, evs, id)
	if G.save.feats[id] then return end
	G.save.feats[id] = true
	for _, f in ipairs(Const.FEATS) do
		if f.id == id then ev(evs, "feat", { id = id, name = f.name }) end
	end
end

local function finish(G, evs)
	local P = G.play
	local stars = 1
	if P.hints == 0 then
		stars = 2
		if P.time <= P.B.p.par then stars = 3 end
	end
	P.stars = stars
	P.coach = nil
	local s = G.save
	s.wip[wipKey(P.d, P.i, P.day or G.day)] = nil
	local secs = math.floor(P.time + 0.5)
	P.secs = secs
	if P.d == "daily" then
		-- the day the sky was drawn for, not today: a daily left open across
		-- midnight counts for the day it belongs to
		local D, day = s.daily, P.day or G.day
		-- only the first, unaided solve of a day can set the best
		local first = D.last ~= day
		if D.last < day or D.last > day + 1 then
			D.streak = (D.last == day - 1) and D.streak + 1 or 1
			D.last = day
		end
		P.newBest = first and P.hints == 0 and (D.best == 0 or secs < D.best)
		if P.newBest then D.best = secs end
		award(G, evs, "daily")
		if D.streak >= 7 then award(G, evs, "streak_7") end
	else
		local k = key(P.d, P.i)
		local old = s.solved[k]
		P.newBest = not old or secs < old.t
		s.solved[k] = { t = old and math.min(old.t, secs) or secs, s = math.max(old and old.s or 0, stars) }
		if Game.solvedIn(G, P.d) == #Districts[P.d].puzzles then award(G, evs, DISTRICT_IDS[P.d]) end
		if P.d == 5 then
			award(G, evs, "first_deep")
			if P.hints == 0 then award(G, evs, "no_hint_deep") end
		end
		if P.d == 3 and secs <= 90 and P.hints == 0 then award(G, evs, "fast_night") end
		local three = 0
		for _, r in pairs(s.solved) do if r.s >= 3 then three = three + 1 end end
		if three >= 10 then award(G, evs, "stars_10") end
		if Game.totalSolved(G) >= 100 then award(G, evs, "astronomer") end
	end
	award(G, evs, "first_light")
	G.state, G.t = "solved", 0
	ev(evs, "solved", { tier = 3, stars = stars, n = P.B.n })
	ev(evs, "state", { state = "solved" })
	ev(evs, "save")
end

local function afterChange(G, evs)
	G.play.rest = 0
	if Board.solved(G.play.B) then finish(G, evs) end
end

local function blink(P, cells) for _, o in ipairs(cells) do P.block[o] = 0.7 end end

local function tickPlay(G, inp, dt, evs)
	local P = G.play
	local B = P.B
	for _, t in ipairs({ P.flash, P.block }) do
		for k, v in pairs(t) do
			t[k] = v - dt
			if t[k] <= 0 then t[k] = nil end
		end
	end

	if inp.leave then
		Game.snapshot(G)
		G.state, G.focus, G.t, G.selAcc = "select", "lots", 0, 0
		ev(evs, "state", { state = "select" })
		ev(evs, "save")
		return
	end
	if inp.restart then
		P.confirm = true
		ev(evs, "ask")
		return
	end
	if P.confirm then
		-- restart waits for a yes: A wipes the sky, B keeps it
		if inp.a then
			Board.reset(B)
			P.S = Board.states(B)
			P.time, P.acc, P.confirm, P.rest = 0, 0, nil, nil
			ev(evs, "restart")
		elseif inp.b then
			P.confirm = nil
			ev(evs, "keep")
		end
		return
	end
	P.time = P.time + dt
	if P.rest and math.abs(inp.crank or 0) < 1 then
		P.rest = P.rest + dt
		if P.rest >= 0.6 then P.rest = nil; checkUnits(G, evs) end
	end
	if P.coach then
		P.coachT = P.coachT + dt
		if P.coach == 1 and not P.coachReg and Board.placed(B) >= 2 then P.coach, P.coachT = 2, 0 end
		if P.coach == 3 and P.coachT > 9 then P.coach = nil end
	end
	if inp.hint then
		local r = Board.hintRow(B)
		if r then
			local cleared = Board.applyHint(B, r)
			P.hints = P.hints + 1
			P.flash[Board.cell(B, r, B.sol[r])] = 1.2
			P.r, P.c = r, B.sol[r]
			P.acc = 0
			ev(evs, "hint", { r = r, cleared = #cleared })
			afterChange(G, evs)
			if G.state ~= "play" then return end
		end
	end

	-- the d-pad moves the cursor; moving spends any half-turned residue (SKILL §10)
	local mv = dirs(G, inp, dt)
	local n = B.n
	local moved = false
	if mv.up and P.r > 1 then P.r, moved = P.r - 1, true end
	if mv.down and P.r < n then P.r, moved = P.r + 1, true end
	if mv.left and P.c > 1 then P.c, moved = P.c - 1, true end
	if mv.right and P.c < n then P.c, moved = P.c + 1, true end
	if moved then
		P.acc = 0
		ev(evs, "move", { r = P.r, c = P.c })
	elseif mv.up or mv.down or mv.left or mv.right then
		ev(evs, "edge")
	end

	local r = P.r
	local cell = Board.cell(B, r, P.c)

	-- B: a dot, the player's "no star here"; the dial skips dotted cells
	if inp.b then
		local on = Board.toggleDot(B, cell)
		if on == nil then ev(evs, "refuse", { cell = cell }) else ev(evs, "dot", { on = on }) end
	end

	-- the crank slides this row's star along the row, one legal column per
	-- detent; it skips columns another star already holds or touches, and
	-- dotted cells. Turning back past the first column takes the star down.
	local step = Const.PRESETS[G.preset]
	P.acc = P.acc + (inp.crank or 0)
	while P.acc >= step or P.acc <= -step do
		local dir = P.acc > 0 and 1 or -1
		P.acc = P.acc - dir * step
		local old = B.star[r]
		local c = Board.step(B, r, dir)
		if c then
			Board.setStar(B, r, c)
			if c > 0 then P.c = c end
			local lo, hi = math.min(old, c), math.max(old, c)
			if lo == 0 then lo = 0 end
			blink(P, Board.blockers(B, r, lo, hi))
			P.slides = P.slides + 1
			G.save.slides = G.save.slides + 1
			if G.save.slides >= 1000 then award(G, evs, "slides") end
			ev(evs, "slide", { r = r, c = c, dir = dir, n = n, tier = 1 })
			afterChange(G, evs)
			if G.state ~= "play" then return end
		else
			P.acc = 0
			-- a refusal explains itself: the stars that close the rest of the row blink
			if dir > 0 then blink(P, Board.blockers(B, r, old, n + 1)) end
			ev(evs, "refuse", { r = r })
			break
		end
	end

	-- A (for docked play): a star here, or take it down
	if inp.a then
		if B.star[r] == P.c then
			Board.setStar(B, r, 0)
			ev(evs, "slide", { r = r, c = 0, dir = -1, n = n, tier = 1 })
			afterChange(G, evs)
		elseif Board.clash(B, r, P.c) then
			blink(P, Board.clashers(B, r, P.c))
			ev(evs, "refuse", { r = r })
		else
			Board.setStar(B, r, P.c)
			ev(evs, "slide", { r = r, c = P.c, dir = 1, n = n, tier = 1 })
			afterChange(G, evs)
		end
	end
end

-- the fraction of a detent the crank has travelled, for the sliding animation
function Game.dialFraction(G)
	local P = G.play
	if not P then return 0 end
	return P.acc / Const.PRESETS[G.preset]
end

-- ---------------------------------------------------------------- select

local function tickSelect(G, inp, dt, evs)
	local mv = dirs(G, inp, dt)
	local tab = TABS[G.tab]
	-- a d-pad move spends any half-turned crank (bug class "half-turn banked")
	if mv.up or mv.down or mv.left or mv.right then G.selAcc = 0 end
	if G.focus == "tabs" then
		G.selAcc = G.selAcc + (inp.crank or 0)
		local turn = 0
		if mv.left or G.selAcc <= -Const.SELECT_STEP * 2 then turn = -1 end
		if mv.right or G.selAcc >= Const.SELECT_STEP * 2 then turn = 1 end
		if turn ~= 0 then
			G.selAcc = 0
			local t = G.tab + turn
			if t >= 1 and t <= #TABS then G.tab = t; ev(evs, "tab", { tab = t }) else ev(evs, "edge") end
		end
		if inp.a or mv.down then
			if TABS[G.tab] == "daily" and inp.a then
				Game.start(G, evs, "daily", 0)
			else
				G.focus, G.selAcc = "lots", 0
				ev(evs, "focus")
			end
		elseif inp.b then
			G.state = "title"
			ev(evs, "state", { state = "title" })
		end
		return
	end
	if inp.b or (mv.up and (tab == "daily" or (type(tab) == "number" and G.lots[tab] <= 6) or (tab == "feats" and G.featCursor <= 5))) then
		G.focus = "tabs"
		G.selAcc = 0
		ev(evs, "focus")
		return
	end
	if tab == "daily" then
		if inp.a then Game.start(G, evs, "daily", 0) end
		return
	end
	if tab == "feats" then
		local n = #Const.FEATS
		local f = G.featCursor
		G.selAcc = G.selAcc + (inp.crank or 0)
		if mv.right or G.selAcc >= Const.SELECT_STEP then f = f + 1; G.selAcc = 0 end
		if mv.left or G.selAcc <= -Const.SELECT_STEP then f = f - 1; G.selAcc = 0 end
		if mv.down then f = f + 5 end
		if mv.up then f = f - 5 end
		f = math.max(1, math.min(n, f))
		if f ~= G.featCursor then G.featCursor = f; ev(evs, "lot") end
		return
	end
	local d = tab
	local count = #Districts[d].puzzles
	local i = G.lots[d]
	G.selAcc = G.selAcc + (inp.crank or 0)
	if mv.right or G.selAcc >= Const.SELECT_STEP then i = i + 1; G.selAcc = 0 end
	if mv.left or G.selAcc <= -Const.SELECT_STEP then i = i - 1; G.selAcc = 0 end
	if mv.down then i = i + 6 end
	if mv.up then i = i - 6 end
	i = math.max(1, math.min(count, i))
	if i ~= G.lots[d] then G.lots[d] = i; ev(evs, "lot") end
	if inp.a then
		if Game.isOpen(G, d, i) then Game.start(G, evs, d, i) else ev(evs, "locked") end
	end
end

-- ---------------------------------------------------------------- solved

function Game.ceremonyEnd(G)
	return G.play.B.n * Const.BEAT_STAR + Const.BEAT_LINES + Const.BEAT_STAMP
end

local function tickSolved(G, inp, dt, evs)
	local endT = Game.ceremonyEnd(G)
	local n = G.play.B.n
	local before = G.t - dt
	-- beats: the stars light row by row, the lines draw, the stamp lands
	local lit = math.min(n, math.floor(G.t / Const.BEAT_STAR))
	local was = math.min(n, math.max(0, math.floor(before / Const.BEAT_STAR)))
	if lit > was then ev(evs, "light", { r = lit, n = n }) end
	local lines = n * Const.BEAT_STAR + Const.BEAT_LINES * 0.3
	if before < lines and G.t >= lines then ev(evs, "lines") end
	local stamp = n * Const.BEAT_STAR + Const.BEAT_LINES
	if before < stamp and G.t >= stamp then ev(evs, "stamp", { stars = G.play.stars }) end
	if inp.a or inp.b then
		if G.t < endT then
			if G.t > Const.CEREMONY_MIN or inp.b then G.t = endT end
			return
		end
		local P = G.play
		if inp.a and P.d ~= "daily" and P.i < #Districts[P.d].puzzles then
			G.lots[P.d] = P.i + 1
			Game.start(G, evs, P.d, P.i + 1)
		else
			G.state, G.focus, G.selAcc = "select", "lots", 0
			if P.d ~= "daily" then G.lots[P.d] = math.min(#Districts[P.d].puzzles, P.i + 1) end
			ev(evs, "state", { state = "select" })
		end
	end
end

-- ---------------------------------------------------------------- tick

function Game.tick(G, inp, dt)
	local evs = {}
	G.t = G.t + dt
	if G.state == "title" then
		tickDemo(G, dt)
		if inp.any or math.abs(inp.crank or 0) > 20 then
			G.state, G.t, G.focus, G.selAcc = "select", 0, "lots", 0
			local w = -Const.REPEAT_DELAY
			G.rep = { up = w, down = w, left = w, right = w } -- the start press is not a move
			ev(evs, "state", { state = "select" })
		end
	elseif G.state == "select" then
		tickSelect(G, inp, dt, evs)
	elseif G.state == "play" then
		tickPlay(G, inp, dt, evs)
	elseif G.state == "solved" then
		tickSolved(G, inp, dt, evs)
	end
	return evs
end
