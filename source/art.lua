-- art.lua: drawing the world in the night-atlas look Kai picked (2026-12-12,
-- mockup B): the sky as solid tinted region masses split by black gutters,
-- haloed white stars, the panel moon that waxes as the sky fills, the
-- constellation and the small icons. Board geometry lives in Art.layout and
-- nowhere else.

local pd <const> = playdate
local gfx <const> = pd.graphics

Art = {}

local W <const>, B <const> = gfx.kColorWhite, gfx.kColorBlack
local GREY <const> = { 0xAA, 0x55, 0xAA, 0x55, 0xAA, 0x55, 0xAA, 0x55 }
local DARK <const> = { 0x88, 0x00, 0x22, 0x00, 0x88, 0x00, 0x22, 0x00 }
local HATCH <const> = { 0x88, 0x44, 0x22, 0x11, 0x88, 0x44, 0x22, 0x11 }
local HATCH2 <const> = { 0x11, 0x22, 0x44, 0x88, 0x11, 0x22, 0x44, 0x88 }
Art.GREY, Art.DARK = GREY, DARK

Art.fonts = {}
function Art.init()
	Art.fonts.big = gfx.font.new("fonts/Roobert-24-Medium")
	Art.fonts.mid = gfx.font.new("fonts/Roobert-20-Medium")
	Art.fonts.bold = gfx.font.new("fonts/Roobert-11-Bold")
	Art.fonts.small = gfx.font.new("fonts/Roobert-10-Bold")
	Art.fonts.tiny = gfx.font.new("fonts/Nontendo-Bold")
	Art.titleImg = gfx.image.new("images/title")
end

-- white text, left/center/right aligned
function Art.text(s, x, y, font, align, black)
	font = font or Art.fonts.bold
	gfx.setImageDrawMode(black and gfx.kDrawModeFillBlack or gfx.kDrawModeFillWhite)
	local w = font:getTextWidth(s)
	if align == "center" then x = x - w // 2 elseif align == "right" then x = x - w end
	font:drawText(s, x, y)
	gfx.setImageDrawMode(gfx.kDrawModeCopy)
	return w
end

function Art.clock(secs)
	secs = math.floor(secs)
	return string.format("%d:%02d", secs // 60, secs % 60)
end

-- ------------------------------------------------------------------ layout

function Art.layout(n, cs, left, top, width, height)
	cs = cs or Const.CELL[n]
	local size = n * cs
	local x0 = (left or 0) + ((width or 236) - size) // 2
	local y0 = (top or 0) + ((height or 240) - size) // 2
	return { n = n, cs = cs, x0 = x0, y0 = y0, size = size }
end

function Art.cellXY(L, r, c) return L.x0 + (c - 1) * L.cs, L.y0 + (r - 1) * L.cs end

-- ------------------------------------------------------------------ shapes

local function starPts(x, y, r, inner)
	local pts = {}
	for k = 0, 9 do
		local ang = -math.pi / 2 + k * math.pi / 5
		local rr = (k % 2 == 0) and r or r * (inner or 0.45)
		pts[#pts + 1] = math.floor(x + math.cos(ang) * rr + 0.5)
		pts[#pts + 1] = math.floor(y + math.sin(ang) * rr + 0.5)
	end
	return pts
end
Art.starPts = starPts

function Art.star(x, y, r, white)
	gfx.setColor(white and W or B)
	gfx.fillPolygon(table.unpack(starPts(x, y, r)))
	gfx.setColor(W)
end

function Art.starSlot(x, y, r, filled)
	if filled then Art.star(x, y, r, true)
	else
		gfx.setColor(W)
		gfx.drawPolygon(table.unpack(starPts(x, y, r)))
	end
end

-- a placed star (the night-atlas look): a black halo cut into the region's
-- tint, eight short rays, a fat white star; the rays turn slowly
function Art.bigStar(x, y, r, t, phase)
	local h = r + 4
	gfx.setColor(B)
	gfx.fillCircleAtPoint(x, y, h)
	gfx.setColor(W)
	local a0 = ((t or 0) * 0.6 + (phase or 0)) % (math.pi / 4)
	for k = 0, 7 do
		local a = a0 + k * math.pi / 4
		local ca, sa = math.cos(a), math.sin(a)
		gfx.drawLine(math.floor(x + ca * (r - 1) + 0.5), math.floor(y + sa * (r - 1) + 0.5),
			math.floor(x + ca * h + 0.5), math.floor(y + sa * h + 0.5))
	end
	gfx.fillPolygon(table.unpack(starPts(x, y, r, 0.42)))
end

function Art.cross(x, y, s, color)
	gfx.setColor(color or W)
	gfx.setLineWidth(2)
	gfx.drawLine(x - s, y - s, x + s, y + s)
	gfx.drawLine(x + s, y - s, x - s, y + s)
	gfx.setLineWidth(1)
	gfx.setColor(W)
end

-- ------------------------------------------------------------------ the regions

-- four tints, chosen so touching regions never share one (Board.colour): a
-- mid grey, a dark sky, a pale wash and a near-black. 1 bits are white.
local TINT <const> = {
	{ 0xAA, 0x55, 0xAA, 0x55, 0xAA, 0x55, 0xAA, 0x55 },
	{ 0x88, 0x00, 0x22, 0x00, 0x88, 0x00, 0x22, 0x00 },
	{ 0xEE, 0xBB, 0xEE, 0xBB, 0xEE, 0xBB, 0xEE, 0xBB },
	{ 0x80, 0x00, 0x08, 0x00, 0x80, 0x00, 0x08, 0x00 },
}
Art.TINT = TINT
local DARKTINT <const> = { false, true, false, true }

-- the inner rect of a cell: a 3 px black gutter runs along region borders
-- (2 px on the cell's left/top side, 1 px on its right/bottom)
local function inner(Bd, L, i)
	local n, cs = Bd.n, L.cs
	local r, c = Board.rc(Bd, i)
	local x, y = Art.cellXY(L, r, c)
	local k = Bd.reg[i]
	local g = cs >= 20 and 1 or 0
	local l = (c == 1 or Bd.reg[i - 1] ~= k) and 1 + g or 0
	local t = (r == 1 or Bd.reg[i - n] ~= k) and 1 + g or 0
	local rr = (c == n or Bd.reg[i + 1] ~= k) and 1 or 0
	local b = (r == n or Bd.reg[i + n] ~= k) and 1 or 0
	return x + l, y + t, cs - l - rr, cs - t - b, l > 0, t > 0, rr > 0, b > 0
end

-- every region as a solid tinted mass. faint: the ceremony's fade, every
-- region in the darkest tint so the stars and lines carry the picture
function Art.regions(Bd, L, faint)
	gfx.setColor(B)
	gfx.fillRect(L.x0 - 2, L.y0 - 2, L.size + 3, L.size + 3)
	for i = 1, Bd.n * Bd.n do
		local x, y, w, h = inner(Bd, L, i)
		gfx.setPattern(faint and TINT[4] or TINT[Bd.tint[Bd.reg[i]]])
		gfx.fillRect(x, y, w, h)
	end
	gfx.setColor(W)
end
Art.walls = Art.regions

-- a white outline around one region, drawn on the inside of its gutter
function Art.outlineRegion(Bd, L, k, width)
	gfx.setColor(W)
	local w = width or 1
	for _, i in ipairs(Bd.regCells[k]) do
		local x, y, cw, ch, lb, tb, rb, bb = inner(Bd, L, i)
		if lb then gfx.fillRect(x, y, w, ch) end
		if tb then gfx.fillRect(x, y, cw, w) end
		if rb then gfx.fillRect(x + cw - w, y, w, ch) end
		if bb then gfx.fillRect(x, y + ch - w, cw, w) end
	end
end

-- ------------------------------------------------------------------ the board

local HATCH <const> = { 0x88, 0x44, 0x22, 0x11, 0x88, 0x44, 0x22, 0x11 }
local HATCH2 <const> = { 0x11, 0x22, 0x44, 0x88, 0x11, 0x22, 0x44, 0x88 }

-- the cells a wrong unit covers (for the hatch), keyed by cell
local function wrongCells(Bd, S)
	local out = {}
	for _, kind in ipairs({ "reg", "row", "col" }) do
		for k = 1, Bd.n do
			if Board.wrong(S[kind][k]) then
				for _, cell in ipairs(Board.unitCells(Bd, kind, k)) do out[cell] = true end
			end
		end
	end
	return out
end
Art.wrongCells = wrongCells

function Art.board(P, t, frac)
	local Bd = P.B
	local n = Bd.n
	local L = Art.layout(n)
	local cs = L.cs
	local curReg = Bd.reg[Board.cell(Bd, P.r, P.c)]

	Art.regions(Bd, L)
	-- wrong units: a moving hatch over the tint
	local bad = P.rest and {} or wrongCells(Bd, P.S)      -- no verdict while the star still moves
	local hatch = ((t * 3) % 2 < 1) and HATCH or HATCH2
	for i in pairs(bad) do
		local x, y, w, h = inner(Bd, L, i)
		gfx.setPattern(hatch)
		gfx.fillRect(x, y, w, h)
	end
	gfx.setColor(W)
	-- the cursor's region, outlined so its shape reads at a glance
	Art.outlineRegion(Bd, L, curReg, 1)
	-- the coach rings its region with a thick pulsing outline
	if P.coach == 1 and P.coachReg and (t * 2) % 2 < 1.4 then Art.outlineRegion(Bd, L, P.coachReg, 3) end

	-- marks: stars, the player's dots, and a small mark where a star is ruled out
	local sr = math.floor(cs * 0.33)
	for i = 1, n * n do
		local r, c = Board.rc(Bd, i)
		local x, y = Art.cellXY(L, r, c)
		local cx, cy = x + cs // 2, y + cs // 2
		if Bd.star[r] == c then
			if P.flash[i] and (t * 8) % 2 < 1 then
				gfx.setColor(W)
				gfx.fillCircleAtPoint(cx, cy, sr + 4)
				Art.star(cx, cy, sr, false)
			else
				Art.bigStar(cx, cy, sr, t, i)
			end
		elseif Bd.dot[i] then
			gfx.setColor(B)
			gfx.fillCircleAtPoint(cx, cy, math.max(4, cs // 7))
			gfx.setColor(W)
			gfx.fillCircleAtPoint(cx, cy, math.max(2, cs // 7 - 2))
		elseif Board.ruledOut(Bd, i) then
			if DARKTINT[Bd.tint[Bd.reg[i]]] then
				gfx.setColor(W)
				gfx.fillRect(cx - 1, cy - 1, 2, 2)
			else
				gfx.setColor(B)
				gfx.fillCircleAtPoint(cx, cy, 2)
			end
		end
	end
	gfx.setColor(W)

	-- the crank mid-turn: the star's next column shows as a growing outline
	if math.abs(frac) > 0.05 then
		local dir = frac > 0 and 1 or -1
		local nc = Board.step(Bd, P.r, dir)
		if nc and nc > 0 then
			local x, y = Art.cellXY(L, P.r, nc)
			local g = math.floor(sr * math.min(1, math.abs(frac)) + 0.5)
			if g >= 2 then
				gfx.setColor(B)
				gfx.fillCircleAtPoint(x + cs // 2, y + cs // 2, g + 2)
				gfx.setColor(W)
				gfx.drawPolygon(table.unpack(starPts(x + cs // 2, y + cs // 2, g, 0.42)))
			end
		end
	end

	-- stars that made the dial skip or refuse blink a ring
	if (t * 10) % 2 < 1.2 then
		gfx.setColor(W)
		gfx.setLineWidth(2)
		for i in pairs(P.block) do
			local r, c = Board.rc(Bd, i)
			local x, y = Art.cellXY(L, r, c)
			gfx.drawCircleAtPoint(x + cs // 2, y + cs // 2, cs // 2 - 1)
		end
		gfx.setLineWidth(1)
	end

	-- the crank's row: small arrows just outside both ends
	local ry = L.y0 + (P.r - 1) * cs + cs // 2
	local ax0, ax1 = L.x0 - 3, L.x0 + L.size + 2
	gfx.setColor(W)
	if ax0 >= 4 then
		gfx.fillTriangle(ax0, ry, ax0 - 4, ry - 4, ax0 - 4, ry + 4)
		gfx.fillTriangle(ax1, ry, ax1 + 4, ry - 4, ax1 + 4, ry + 4)
	end

	-- the cursor: a thick white frame with a black inner line, breathing
	local x, y = Art.cellXY(L, P.r, P.c)
	local p = math.floor((math.sin(t * 6) + 1) * 0.75)
	gfx.setColor(W)
	gfx.setLineWidth(3)
	gfx.drawRect(x - 1 - p, y - 1 - p, cs + 2 + 2 * p, cs + 2 + 2 * p)
	gfx.setLineWidth(1)
	gfx.setColor(B)
	gfx.drawRect(x + 1 - p, y + 1 - p, cs - 2 + 2 * p, cs - 2 + 2 * p)
	gfx.setColor(W)
	return L
end

-- ------------------------------------------------------------------ the moon

-- the panel's moon: it waxes as the sky fills, from a thin crescent to full.
-- craters first, then the shadow is cut in from the left
function Art.moon(x, y, r, frac)
	gfx.setColor(W)
	gfx.fillCircleAtPoint(x, y, r)
	gfx.setPattern(TINT[1])
	for _, c in ipairs({ { -0.35, -0.3, 0.16 }, { -0.55, 0.25, 0.1 }, { 0.05, 0.45, 0.09 }, { 0.3, -0.05, 0.12 }, { 0.45, 0.4, 0.07 } }) do
		gfx.fillCircleAtPoint(math.floor(x + c[1] * r), math.floor(y + c[2] * r), math.max(2, math.floor(c[3] * r)))
	end
	gfx.setColor(B)
	if frac < 1 then
		local off = math.floor(2 * r * math.max(0.08, frac) + 0.5)
		gfx.setClipRect(x - r - 1, y - r - 1, 2 * r + 3, 2 * r + 3)
		gfx.fillCircleAtPoint(x - off, y, r + 1)
		gfx.clearClipRect()
	end
	gfx.setColor(W)
end

function Art.panel(P, t)
	local Bd = P.B
	local x = Const.PANEL_X
	local placed = Board.placed(Bd)
	Art.moon(x + 78, 78, 54, placed / Bd.n)
end

-- ------------------------------------------------------------------ sky and icons

local SKY = {}
for i = 1, 50 do SKY[i] = { (i * 97) % 400, (i * 53) % 240, i % 3 } end
function Art.sky(t, count, maxY)
	gfx.setColor(W)
	for i = 1, count or 50 do
		local s = SKY[i]
		if s[2] <= (maxY or 240) and (s[3] > 0 or (t * 2 + i) % 5 > 1) then
			gfx.fillRect(s[1], s[2], 1, 1)
			if s[3] == 2 and (t + i) % 4 < 0.4 then
				gfx.fillRect(s[1] - 1, s[2], 3, 1); gfx.fillRect(s[1], s[2] - 1, 1, 3)
			end
		end
	end
end

-- tab icons: a calendar, the five districts as the sky darkens, a medal
function Art.tabIcon(kind, x, y, on)
	gfx.setColor(W)
	if kind == "daily" then
		if on then gfx.fillRect(x - 9, y - 7, 18, 17) else gfx.drawRect(x - 9, y - 7, 18, 17) end
		gfx.setColor(on and B or W)
		gfx.fillRect(x - 9, y - 7, 18, 4)
		gfx.fillRect(x - 3, y + 1, 6, 5)
		gfx.setColor(W)
		gfx.fillRect(x - 6, y - 10, 2, 4); gfx.fillRect(x + 4, y - 10, 2, 4)
	elseif kind == "feats" then
		if on then gfx.fillCircleAtPoint(x, y + 1, 9) else gfx.drawCircleAtPoint(x, y + 1, 9) end
		Art.star(x, y + 1, 5, not on)
	else
		-- districts: a sun setting (Dusk), a crescent, a half moon, a full
		-- moon, and a spiral galaxy for the Deep Sky
		local d = kind
		if on then
			gfx.fillCircleAtPoint(x, y + 1, 12)
			gfx.setColor(B)
		end
		if d == 1 then
			gfx.fillCircleAtPoint(x, y + 5, 7)
			gfx.setColor(on and W or B)
			gfx.fillRect(x - 12, y + 5, 24, 8)
			gfx.setColor(on and B or W)
			gfx.fillRect(x - 10, y + 5, 20, 2)
		elseif d == 2 then
			gfx.fillCircleAtPoint(x, y + 1, 7)
			gfx.setColor(on and W or B)
			gfx.fillCircleAtPoint(x + 4, y - 1, 7)
		elseif d == 3 then
			gfx.fillCircleAtPoint(x, y + 1, 7)
			gfx.setColor(on and W or B)
			gfx.fillRect(x, y - 7, 8, 16)
			gfx.setColor(on and B or W)
			gfx.drawCircleAtPoint(x, y + 1, 7)
		elseif d == 4 then
			gfx.fillCircleAtPoint(x, y + 1, 7)
		elseif d == 5 then
			for k = 0, 11 do
				local a = k * 0.7
				local rr = 1 + k * 0.7
				gfx.fillRect(math.floor(x + math.cos(a) * rr) - 1, math.floor(y + 1 + math.sin(a) * rr * 0.7) - 1, 2, 2)
				gfx.fillRect(math.floor(x - math.cos(a) * rr) - 1, math.floor(y + 1 - math.sin(a) * rr * 0.7) - 1, 2, 2)
			end
		end
		gfx.setColor(W)
	end
end

-- a sky drawn small: its walls, and (when given) its stars
function Art.miniSky(p, x0, y0, cs, stars)
	local Bd = Board.new(p)
	if stars then for r = 1, Bd.n do Bd.star[r] = Bd.sol[r] end end
	local L = { n = Bd.n, cs = cs, x0 = x0, y0 = y0, size = Bd.n * cs }
	Art.regions(Bd, L)
	if stars then
		for r = 1, Bd.n do
			local x, y = Art.cellXY(L, r, Bd.sol[r])
			Art.star(x + cs // 2, y + cs // 2, math.max(3, cs // 3), true)
		end
	end
	return L
end

-- the constellation: stars joined row by row, up to `upto` segments drawn (fractional)
function Art.constellation(Bd, L, upto)
	gfx.setColor(W)
	local n = Bd.n
	local pts = {}
	for r = 1, n do
		local c = Bd.star[r] > 0 and Bd.star[r] or Bd.sol[r]
		local x, y = Art.cellXY(L, r, c)
		pts[r] = { x + L.cs // 2, y + L.cs // 2 }
	end
	gfx.setLineWidth(2)
	for k = 1, n - 1 do
		local f = math.max(0, math.min(1, upto - (k - 1)))
		if f > 0 then
			local a, b = pts[k], pts[k + 1]
			gfx.drawLine(a[1], a[2], math.floor(a[1] + (b[1] - a[1]) * f), math.floor(a[2] + (b[2] - a[2]) * f))
		end
	end
	gfx.setLineWidth(1)
	return pts
end

-- every sky gets a constellation name, the same one every time
local ADJ <const> = { "Little", "Great", "Northern", "Sleeping", "Silver", "Hidden", "Lesser",
	"Wandering", "Patient", "Southern", "Quiet", "Crooked", "Lonely", "Distant", "Golden" }
local NOUN <const> = { "Crane", "Kettle", "Lantern", "Fox", "Teapot", "Owl", "Anchor", "Harp",
	"Ladder", "Whale", "Kite", "Bicycle", "Heron", "Compass", "Bell", "Lighthouse", "Hare", "Key" }
function Art.constellationName(p, salt)
	local h = (p.grade * 31 + #p.reg * 7 + (salt or 0) * 13 + tonumber(p.sol:sub(1, 1)) * 17)
	for k = 1, #p.reg, 7 do h = (h * 33 + p.reg:byte(k)) % 1000003 end
	return "The " .. ADJ[h % #ADJ + 1] .. " " .. NOUN[(h // #ADJ) % #NOUN + 1]
end
