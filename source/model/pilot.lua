-- model/pilot.lua: a bot that plays a sky through the real input path.
-- Plain Lua. It walks the cursor to the next row in proof order and cranks
-- that row's star along to its column, a detent at a time, like a person.
-- Used by the probe (every shipped sky solvable through Game.tick) and by
-- the poser builds that record play videos.

Pilot = {}

-- speed: degrees of crank per frame; pause: seconds between cursor moves;
-- think: seconds spent looking before each new star (a person deducing)
function Pilot.new(speed, pause, think)
	return { speed = speed or 15, pause = pause or 0.1, think = think or 0, wait = 0, frames = 0 }
end

function Pilot.input(P, G, dt)
	local inp = { crank = 0 }
	P.frames = P.frames + 1
	if G.state ~= "play" then return inp end
	local S = G.play
	local B = S.B
	local r = Board.hintRow(B)
	if not r then return inp end
	P.wait = P.wait - dt
	if r ~= P.row then P.row = r; P.wait = math.max(P.wait, P.think) end
	if S.r ~= r then
		if P.wait > 0 then return inp end
		P.wait = P.pause
		if S.r < r then inp.downP = true else inp.upP = true end
		return inp
	end
	local want = B.sol[r]
	local cur = B.star[r]
	if cur == want then return inp end
	-- the wanted column is closed by a wrong star elsewhere: a person would
	-- rethink; the pilot asks the proof
	if Board.clash(B, r, want) or B.dot[Board.cell(B, r, want)] then
		inp.hint = true
		return inp
	end
	inp.crank = (cur < want) and P.speed or -P.speed
	return inp
end
