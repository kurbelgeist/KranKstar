#!/bin/sh
# make_poser.sh: an autoplay build for videos and captures. The pilot plays
# real skies through Game.tick at a person's pace; A is pressed for it on the
# title, the select screen and after each ceremony. Own bundleID, so it never
# touches the real save. A few records are seeded so the select screen is not empty.
set -e
cd "$(dirname "$0")"
rm -rf poser_src && cp -R source poser_src
sed -i '' 's/^bundleID=.*/bundleID=de.kaikunze.krankstar.poser/; s/^name=.*/name=KranKstar Poser/' poser_src/pdxinfo
cat > poser_src/autoplay.lua <<'LUA'
local pilot, t, seeded = Pilot.new(5, 0.45), 0, false
function AUTOPLAY(G, inp, dt)
	t = t + dt
	if not seeded then
		seeded = true
		for i = 1, 9 do G.save.solved["3:" .. i] = { t = 100 + i * 7, s = 1 + (i % 3) } end
		for i = 1, 24 do G.save.solved["1:" .. i] = { t = 40 + i, s = 3 } end
		for i = 1, 14 do G.save.solved["2:" .. i] = { t = 60 + i, s = 2 + (i % 2) } end
		G.save.feats.first_light = true; G.save.feats.dusk = true
		G.save.slides = 412; G.save.daily.streak = 3; G.save.daily.last = G.day - 1
	end
	if G.state == "play" then return Pilot.input(pilot, G, dt) end
	local out = { crank = 0 }
	if G.state == "title" and t > 12 then out.a = true; out.any = true; t = 0 end
	if G.state == "select" then
		-- tour the tabs: Daily, Feats, then the Night lots, and start a sky
		if t < 3 then G.tab, G.focus = 1, "tabs"
		elseif t < 6 then G.tab, G.focus, G.featCursor = 7, "lots", 2
		else G.tab, G.focus = 4, "lots"; G.lots[3] = 10 end
		if t > 9 then out.a = true; t = 0 end
	end
	if G.state == "solved" and G.t > Game.ceremonyEnd(G) + 3 then out.a = true; t = 0 end
	return out
end
LUA
sed -i '' 's/^import "ui\/screens"/import "ui\/screens"\nimport "autoplay"/' poser_src/main.lua
pdc poser_src KranKstarPoser.pdx
