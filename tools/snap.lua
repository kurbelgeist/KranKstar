-- tools/snap.lua: headless screenshots. Runs main.lua's real update loop with
-- the playdate global stubbed, records every draw call of chosen frames, and
-- writes them as op lists that tools/snap_render.py rasterises with the game's
-- own fonts. For when the simulator cannot be captured (a locked screen).
--   lua tools/snap.lua <outdir> && python3 tools/snap_render.py <outdir>
local OUT = arg[1] or "snaps"
os.execute("mkdir -p " .. OUT)
local held, crank, ms, taps, prevHeld = {}, 0, 0, {}, {}
local ops = {}
local function q(v)
	if type(v) == "string" then return string.format("%q", v) end
	if type(v) == "table" then local t = {} for i, x in ipairs(v) do t[i] = tostring(x) end return "[" .. table.concat(t, ",") .. "]" end
	return tostring(v)
end
local function rec(name)
	return function(...)
		local a = { ... }
		local p = {}
		for i = 1, select("#", ...) do p[i] = q(a[i]) end
		ops[#ops + 1] = '["' .. name .. '"' .. (#p > 0 and "," or "") .. table.concat(p, ",") .. "]"
	end
end
local img = setmetatable({ getSize = function() return 100, 26 end }, { __index = function() return function() end end })
local function newFont(path)
	local widths, tracking = {}, 0
	for line in io.lines("source/" .. path .. ".fnt") do
		local tr = line:match("^tracking=(%-?%d+)")
		if tr then tracking = tonumber(tr) end
		local ch, w = line:match("^(%S+)\t(%d+)$")
		if ch then if ch == "space" then ch = " " end widths[ch] = tonumber(w) end
	end
	local h = tonumber(path:match("table%-%d+%-(%d+)")) or 14
	for fn in io.popen("ls source/fonts"):lines() do
		local base = path:match("fonts/(.*)$")
		if fn:sub(1, #base + 7) == base .. "-table-" then h = tonumber(fn:match("%-(%d+)%.png$")) end
	end
	local F = {}
	function F:getTextWidth(s)
		local w = 0
		for ch in s:gmatch(utf8.charpattern) do w = w + (widths[ch] or 6) + tracking end
		return math.max(0, w - tracking)
	end
	function F:getHeight() return h end
	function F:drawText(s, x, y) ops[#ops + 1] = '["text",' .. q(path) .. "," .. q(s) .. "," .. x .. "," .. y .. "]" end
	return F
end
local gfx = setmetatable({
	kColorBlack = 0, kColorWhite = 1, kColorClear = 2, kDrawModeFillWhite = "fillWhite", kDrawModeCopy = "copy", kDrawModeFillBlack = "fillBlack",
	image = { new = function(path)
		if type(path) ~= "string" then return img end
		return { getSize = function() return 400, 240 end,
			draw = function(_, x, y) ops[#ops + 1] = '["image",' .. q(path) .. "," .. x .. "," .. y .. "]" end }
	end, kDitherTypeBayer2x2 = 1 },
	font = { new = newFont },
	clear = function(c) ops = {}; ops[1] = '["clear",' .. c .. "]" end,
}, { __index = function(_, k) return rec(k) end })
local function soundObj() return setmetatable({}, { __index = function() return function() end end }) end
local menu = {}
playdate = {
	graphics = gfx,
	sound = { kWaveSquare = 1, kWaveTriangle = 2, kWaveNoise = 3, kWaveSine = 4,
		synth = { new = soundObj }, instrument = { new = soundObj }, track = { new = soundObj },
		sequence = { new = soundObj }, getCurrentTime = function() return ms / 1000 end },
	display = { setRefreshRate = function() end, setOffset = function() end },
	datastore = { read = function() return nil end, write = function() end },
	getSystemMenu = function()
		return {
			addOptionsMenuItem = function(_, title, _, _, cb) menu[title] = cb; return title end,
			addCheckmarkMenuItem = function(_, title, _, cb) menu[title] = cb; return title end,
			addMenuItem = function(_, title, cb) menu[title] = cb; return title end,
			removeMenuItem = function(_, it) menu[it] = nil end,
		}
	end,
	getTime = function() return { year = 2026, month = 12, day = 12, weekday = 6, hour = 10, minute = 0, second = 0, millisecond = 0 } end,
	kButtonUp = "up", kButtonDown = "down", kButtonLeft = "left", kButtonRight = "right", kButtonA = "a", kButtonB = "b",
	buttonIsPressed = function(b) return held[b] == true end,
	buttonJustPressed = function(b) return taps[b] == true end,
	getCrankPosition = function() return crank end,
	isCrankDocked = function() return false end,
	getCurrentTimeMilliseconds = function() return ms end,
}
function import(name) if not name:find("CoreLibs") then dofile("source/" .. name .. ".lua") end end
dofile("source/main.lua")
local function frames(n, step)
	for _ = 1, n do
		crank = (crank + (step or 0)) % 360
		ms = ms + 33
		playdate.update()
		taps = {}
	end
end
local function shot(name)
	local f = io.open(OUT .. "/" .. name .. ".json", "w")
	f:write("[" .. table.concat(ops, ",\n") .. "]")
	f:close()
end
local function press(k) taps[k] = true; frames(1) end

-- the poses
frames(30 * 3); shot("01_title_a")
frames(30 * 5); shot("02_title_b")
press("a"); frames(20); shot("03_select_dusk")
-- seed some progress so the lots read like real play
for i = 1, 24 do game.save.solved["1:" .. i] = { t = 40 + i, s = 1 + (i % 3) } end
for i = 1, 9 do game.save.solved["3:" .. i] = { t = 100 + i * 7, s = 1 + (i % 3) } end
game.tab = 4; game.lots[3] = 10; frames(5); shot("04_select_night")
game.tab = 1; game.focus = "tabs"; frames(5); shot("05_select_daily")
game.tab = 7; game.focus = "lots"; game.featCursor = 2; frames(5); shot("06_feats")
-- Dusk 1 with the coach
Game.start(game, {}, 1, 1); frames(15); shot("07_play_coach")
-- Night 10, half charted, mid-turn
Game.start(game, {}, 3, 10)
do
	local P = game.play
	local B = P.B
	for k = 1, 3 do local r = B.order[k]; Board.setStar(B, r, B.sol[r]) end
	B.dot[Board.cell(B, 1, 1)] = true
	P.S = Board.states(B)
	P.r = B.order[4]; P.c = 1
	game.play.coach = nil
end
frames(10); frames(1, 25); shot("08_play_night")
-- a wrong region
do
	local P = game.play
	local B = P.B
	local k = B.reg[Board.cell(B, P.r, B.sol[P.r])]
	for _, cell in ipairs(B.regCells[k]) do
		local r, c = Board.rc(B, cell)
		if B.star[r] == 0 and r ~= P.r and not Board.clash(B, r, c) then Board.setStar(B, r, c) break end
	end
	for _, cell in ipairs(B.regCells[k]) do
		local r, c = Board.rc(B, cell)
		if B.star[r] == 0 and not Board.clash(B, r, c) then Board.setStar(B, r, c) break end
	end
	P.S = Board.states(B)
	P.acc = 0
end
frames(8); shot("09_play_wrong")
-- Deep Sky 1 and Midnight 1, a few stars
for _, d in ipairs({ 4, 5 }) do
	Game.start(game, {}, d, 1)
	local B = game.play.B
	for k = 1, 4 do local r = B.order[k]; Board.setStar(B, r, B.sol[r]) end
	game.play.S = Board.states(B)
	frames(6); shot(string.format("1%d_play_d%d", d - 4, d))
end
-- the ceremony
Game.start(game, {}, 2, 4); frames(1)
local pl = Pilot.new(8, 0.25, 2.5)
while game.state == "play" do Game.tick(game, Pilot.input(pl, game, 1 / 30), 1 / 30) end
frames(30); shot("12_solved_a")
frames(60); shot("13_solved_b")
frames(60); shot("14_solved_c")
print("snaps -> " .. OUT)
