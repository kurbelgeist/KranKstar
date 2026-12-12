-- test_model.lua: the rules core, no stub.  lua tests/test_model.lua
dofile("tests/load.lua")
local passes, fails = 0, 0
local function ok(c, m) if c then passes = passes + 1 else fails = fails + 1; print("FAIL: " .. m) end end

-- the shipped content
local sizes = { 5, 6, 7, 8, 9 }
for d, D in ipairs(Districts) do
	ok(D.n == sizes[d], D.name .. " holds " .. sizes[d] .. "x" .. sizes[d] .. " skies")
	ok(#D.puzzles >= 24, D.name .. " has at least 24 skies")
	local up = true
	for i = 2, #D.puzzles do if D.puzzles[i].grade < D.puzzles[i - 1].grade then up = false end end
	ok(up, D.name .. " grades never go down")
end
ok(#Daily >= 7 * 10, "the daily pool fills seven weekday bands")

-- every stored answer obeys the rules the Lua checks (cross-check with starsolve.py)
local allGood, allOrder = true, true
local function each(f)
	for _, D in ipairs(Districts) do for _, p in ipairs(D.puzzles) do f(p) end end
	for _, p in ipairs(Daily) do f(p) end
end
each(function(p)
	local B = Board.new(p)
	for r = 1, B.n do B.star[r] = B.sol[r] end
	if not Board.solved(B) then allGood = false end
	local seen = {}
	for _, r in ipairs(B.order) do seen[r] = true end
	for r = 1, B.n do if not seen[r] then allOrder = false end end
	if #B.order ~= B.n then allOrder = false end
end)
ok(allGood, "every stored answer is solved by the Lua rules")
ok(allOrder, "every proof order names each row once")
local tinted = true
each(function(p)
	local B = Board.new(p)
	for i = 1, B.n * B.n do
		local r, c = Board.rc(B, i)
		local t = B.tint[B.reg[i]]
		if not t or t < 1 or t > 4 then tinted = false end
		if c < B.n and B.reg[i + 1] ~= B.reg[i] and B.tint[B.reg[i + 1]] == t then tinted = false end
		if r < B.n and B.reg[i + B.n] ~= B.reg[i] and B.tint[B.reg[i + B.n]] == t then tinted = false end
	end
end)
ok(tinted, "every sky takes four tints with no two touching regions alike")

-- the dial
local p = Districts[2].puzzles[1]
local B = Board.new(p)
local n = B.n
ok(Board.step(B, 1, -1) == nil, "the dial refuses below an empty row")
ok(Board.step(B, 1, 1) == 1, "the first detent puts the star in column 1")
Board.setStar(B, 1, 3)
ok(Board.clash(B, 2, 2) and Board.clash(B, 2, 3) and Board.clash(B, 2, 4), "a star closes the three cells below it")
ok(Board.clash(B, 5, 3) and not Board.clash(B, 5, 2), "a star closes its column, not its neighbours far away")
local legal2 = Board.legal(B, 2)
for _, c in ipairs(legal2) do ok(math.abs(c - 3) > 1, "row 2 never offers a touching column (" .. c .. ")") end
B.star[2] = 0
ok(Board.step(B, 2, 1) == 1, "row 2's dial starts at column 1")
Board.setStar(B, 2, 1)
ok(Board.step(B, 2, 1) == 5, "row 2's dial skips the touching columns 2..4 and lands on 5")
ok(#Board.blockers(B, 2, 1, 5) == 1, "the skip is blamed on the one star above")
ok(Board.step(B, 2, -1) == 0, "turning back from the first column takes the star down")
-- dots are skipped
B.dot[Board.cell(B, 2, 5)] = true
ok(Board.step(B, 2, 1) == (n >= 6 and 6 or nil), "a dotted cell is skipped too")
ok(Board.toggleDot(B, Board.cell(B, 1, 3)) == nil, "a star cell cannot take a dot")

-- unit states
local U = Board.new(p)
ok(Board.unitState(U, "reg", 1) == "open", "an empty region is open")
for r = 1, n do U.star[r] = U.sol[r] end
local allOk = true
for k = 1, n do
	if Board.unitState(U, "reg", k) ~= "ok" or Board.unitState(U, "row", k) ~= "ok" or Board.unitState(U, "col", k) ~= "ok" then allOk = false end
end
ok(allOk, "a solved sky reads ok everywhere")
-- two stars in one region: bad
local T = Board.new(p)
local k1 = T.reg[1]
local second
for _, cell in ipairs(T.regCells[k1]) do
	local r, c = Board.rc(T, cell)
	if r ~= 1 and math.abs(r - 1) > 1 and c ~= 1 then second = cell break end
end
if second then
	T.star[1] = 1
	local r2, c2 = Board.rc(T, second)
	T.star[r2] = c2
	ok(Board.unitState(T, "reg", k1) == "bad", "two stars in one region read bad")
end
-- a dead region: every cell closed by stars around it
local D1 = Board.new(Districts[1].puzzles[1])
local small = Game.teachingRegion(D1)
for _, cell in ipairs(D1.regCells[small]) do
	local r, c = Board.rc(D1, cell)
	-- close the cell with a star in the same column, two rows away if possible
	for rr = 1, D1.n do
		if math.abs(rr - r) >= 2 and D1.star[rr] == 0 and not Board.clash(D1, rr, c) and D1.reg[Board.cell(D1, rr, c)] ~= small then
			D1.star[rr] = c
			break
		end
	end
end
local st = Board.unitState(D1, "reg", small)
ok(st == "dead" or st == "open", "closing the cells of a region reads dead when no room is left (" .. st .. ")")
local any = false
for _, cell in ipairs(D1.regCells[small]) do if Board.free(D1, cell) then any = true end end
ok((st == "dead") == (not any), "dead means exactly: no free cell in the region")
ok(Board.wrong("dead") and Board.wrong("bad") and not Board.wrong("open") and not Board.wrong("ok"), "wrong covers bad and dead")

-- no unit ever reads wrong while building any shipped answer in proof order
local alarms = 0
each(function(pp)
	local W = Board.new(pp)
	for _, r in ipairs(W.order) do
		W.star[r] = W.sol[r]
		local S = Board.states(W)
		for _, kind in ipairs({ "row", "col", "reg" }) do
			for k = 1, W.n do if Board.wrong(S[kind][k]) then alarms = alarms + 1 end end
		end
	end
end)
ok(alarms == 0, "no unit reads wrong on the way to any shipped answer (" .. alarms .. ")")

-- hints walk the proof and take down wrong stars in the way
local H = Board.new(Districts[3].puzzles[5])
-- a wrong star in the hint row's column
local r1 = H.order[1]
local wrongRow = (r1 + 3 - 1) % H.n + 1
H.star[wrongRow] = H.sol[r1]
local cleared = Board.applyHint(H, r1)
ok(H.star[r1] == H.sol[r1] and H.star[wrongRow] == 0 and #cleared == 1, "a hint takes down the wrong star holding its column")
local steps = 0
while Board.hintRow(H) and steps < 20 do Board.applyHint(H, Board.hintRow(H)); steps = steps + 1 end
ok(Board.solved(H), "hints alone finish a sky")

print(passes .. " passed, " .. fails .. " failed")
os.exit(fails == 0 and 0 or 1)
