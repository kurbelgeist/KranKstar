-- model/board.lua: the rules of one sky. Plain Lua, no playdate.
--
-- Cells are row-major, 1-based: cell = (r - 1) * n + c. Every row holds at
-- most one star, so the player's stars are B.star[r] = column, or 0 for none.
-- Regions are 1..n (B.reg[cell]). A dot (B.dot[cell]) is the player's own
-- "no star here" mark; the crank dial skips dotted cells.

Board = {}

function Board.new(p)
	local n = p.n
	local B = { n = n, p = p, reg = {}, sol = {}, star = {}, dot = {}, order = {}, regCells = {} }
	for k = 1, n do B.regCells[k] = {} end
	for i = 1, n * n do
		local k = tonumber(p.reg:sub(i, i))
		B.reg[i] = k
		B.dot[i] = false
		local cells = B.regCells[k]
		cells[#cells + 1] = i
	end
	for r = 1, n do
		B.sol[r] = tonumber(p.sol:sub(r, r))
		B.star[r] = 0
	end
	for k = 1, #p.order do B.order[k] = tonumber(p.order:sub(k, k)) end
	B.tint = Board.colour(B)
	return B
end

-- a tint per region so that touching regions never share one: the night-atlas
-- art fills each region as a solid mass. Four tints always suffice (the map is
-- planar); a small backtracking search finds them, most-connected first.
function Board.colour(B)
	local n = B.n
	local adj = {}
	for k = 1, n do adj[k] = {} end
	for i = 1, n * n do
		local r, c = Board.rc(B, i)
		local k = B.reg[i]
		if c < n and B.reg[i + 1] ~= k then adj[k][B.reg[i + 1]] = true; adj[B.reg[i + 1]][k] = true end
		if r < n and B.reg[i + n] ~= k then adj[k][B.reg[i + n]] = true; adj[B.reg[i + n]][k] = true end
	end
	local deg, order = {}, {}
	for k = 1, n do
		deg[k] = 0
		for _ in pairs(adj[k]) do deg[k] = deg[k] + 1 end
		order[k] = k
	end
	table.sort(order, function(a, b) if deg[a] ~= deg[b] then return deg[a] > deg[b] end return a < b end)
	local col = {}
	local function go(j)
		if j > n then return true end
		local k = order[j]
		for t = 1, 4 do
			local free = true
			for h in pairs(adj[k]) do if col[h] == t then free = false break end end
			if free then
				col[k] = t
				if go(j + 1) then return true end
				col[k] = nil
			end
		end
		return false
	end
	go(1)
	return col
end

function Board.rc(B, cell) return (cell - 1) // B.n + 1, (cell - 1) % B.n + 1 end
function Board.cell(B, r, c) return (r - 1) * B.n + c end
function Board.isStar(B, cell)
	local r, c = Board.rc(B, cell)
	return B.star[r] == c
end

-- would a star at (r, c) clash with a star in another row? (same column, or
-- touching, corners included). Regions are not checked: they are the puzzle.
function Board.clash(B, r, c)
	local n = B.n
	for rr = 1, n do
		local sc = B.star[rr]
		if rr ~= r and sc > 0 then
			if sc == c then return true end
			if (rr == r - 1 or rr == r + 1) and math.abs(sc - c) <= 1 then return true end
		end
	end
	return false
end

-- the star cells that make (r, c) clash
function Board.clashers(B, r, c)
	local out = {}
	for rr = 1, B.n do
		local sc = B.star[rr]
		if rr ~= r and sc > 0 and (sc == c or ((rr == r - 1 or rr == r + 1) and math.abs(sc - c) <= 1)) then
			out[#out + 1] = Board.cell(B, rr, sc)
		end
	end
	return out
end

-- the columns the crank dial offers in row r: no clash, no dot
function Board.legal(B, r)
	local out = {}
	for c = 1, B.n do
		if not Board.clash(B, r, c) and not B.dot[Board.cell(B, r, c)] then out[#out + 1] = c end
	end
	return out
end

-- the dial: none (0) at the left end, then every legal column left to right.
-- Returns the next position in direction dir, or nil at an end.
function Board.step(B, r, dir)
	local cur = B.star[r]
	local legal = Board.legal(B, r)
	if dir > 0 then
		for _, c in ipairs(legal) do if c > cur then return c end end
		return nil
	end
	if cur == 0 then return nil end
	for k = #legal, 1, -1 do if legal[k] < cur then return legal[k] end end
	return 0
end

-- stars that made the dial skip the columns strictly between lo and hi
function Board.blockers(B, r, lo, hi)
	local seen, out = {}, {}
	for c = lo + 1, hi - 1 do
		for _, cell in ipairs(Board.clashers(B, r, c)) do
			if not seen[cell] then seen[cell] = true; out[#out + 1] = cell end
		end
	end
	return out
end

function Board.setStar(B, r, c)
	B.star[r] = c
	if c > 0 then B.dot[Board.cell(B, r, c)] = false end
end

function Board.toggleDot(B, cell)
	if Board.isStar(B, cell) then return nil end
	B.dot[cell] = not B.dot[cell]
	return B.dot[cell]
end

-- can this cell still take a star? (no star in its row or column, none next to it)
function Board.free(B, cell)
	local r, c = Board.rc(B, cell)
	if B.star[r] > 0 then return false end
	return not Board.clash(B, r, c)
end

-- a cell some placed star rules out, for drawing (regions excluded: they are the puzzle)
function Board.ruledOut(B, cell)
	local r, c = Board.rc(B, cell)
	if B.star[r] == c then return false end
	if B.star[r] > 0 then return true end
	return Board.clash(B, r, c)
end

-- the cells of a unit: kind "row", "col" or "reg"
function Board.unitCells(B, kind, k)
	local n = B.n
	if kind == "reg" then return B.regCells[k] end
	local out = {}
	for i = 1, n do out[i] = (kind == "row") and Board.cell(B, k, i) or Board.cell(B, i, k) end
	return out
end

-- "ok" (one star), "bad" (two or more), "open" (none yet, room left) or
-- "dead" (none yet and no cell left that could take one)
function Board.unitState(B, kind, k)
	local stars, room = 0, false
	for _, cell in ipairs(Board.unitCells(B, kind, k)) do
		if Board.isStar(B, cell) then stars = stars + 1
		elseif not room and Board.free(B, cell) then room = true end
	end
	if stars > 1 then return "bad" end
	if stars == 1 then return "ok" end
	return room and "open" or "dead"
end

function Board.wrong(state) return state == "bad" or state == "dead" end

function Board.states(B)
	local S = { row = {}, col = {}, reg = {} }
	for k = 1, B.n do
		S.row[k] = Board.unitState(B, "row", k)
		S.col[k] = Board.unitState(B, "col", k)
		S.reg[k] = Board.unitState(B, "reg", k)
	end
	return S
end

function Board.placed(B)
	local k = 0
	for r = 1, B.n do if B.star[r] > 0 then k = k + 1 end end
	return k
end

-- solved = a star in every row, one per column and region, none touching.
-- Checked by the rules; it agrees with the stored answer (proved unique).
function Board.solved(B)
	local n = B.n
	local cols, regs = {}, {}
	for r = 1, n do
		local c = B.star[r]
		if c == 0 or cols[c] then return false end
		cols[c] = true
		local k = B.reg[Board.cell(B, r, c)]
		if regs[k] then return false end
		regs[k] = true
		if r > 1 and math.abs(B.star[r - 1] - c) <= 1 then return false end
	end
	return true
end

-- the next row in the proof's order whose star is not yet right
function Board.hintRow(B)
	for _, r in ipairs(B.order) do
		if B.star[r] ~= B.sol[r] then return r end
	end
	return nil
end

-- place the hinted star; wrong stars in its way (same column or region, or
-- touching) are taken down first: the proof says they were wrong anyway
function Board.applyHint(B, r)
	local c = B.sol[r]
	local k = B.reg[Board.cell(B, r, c)]
	local cleared = {}
	for rr = 1, B.n do
		local sc = B.star[rr]
		if rr ~= r and sc > 0 and sc ~= B.sol[rr] then
			local touch = (rr == r - 1 or rr == r + 1) and math.abs(sc - c) <= 1
			if sc == c or touch or B.reg[Board.cell(B, rr, sc)] == k then
				B.star[rr] = 0
				cleared[#cleared + 1] = rr
			end
		end
	end
	Board.setStar(B, r, c)
	return cleared
end

function Board.reset(B)
	for r = 1, B.n do B.star[r] = 0 end
	for i = 1, B.n * B.n do B.dot[i] = false end
end
