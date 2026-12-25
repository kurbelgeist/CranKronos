-- The real controller, driven through Game:tick. No stub.
--   cd CranKronos/CranKronos && lua tests/test_game.lua

package.path = "source/?.lua;" .. package.path
for _, f in ipairs({ "constants", "sorties", "model/rng", "model/air", "model/director", "model/progress",
                     "model/feats", "model/pilot", "game" }) do
    dofile("source/" .. f .. ".lua")
end

local pass, fail = 0, 0
local function ok(label, cond)
    if cond then pass = pass + 1 else fail = fail + 1; print("FAIL " .. label) end
end

local function idle() return { crank = 0 } end
local function press(k) local t = idle(); t[k] = true; return t end
local function run(g, n, inp)
    local evs = {}
    for _ = 1, n do
        for _, e in ipairs(g:tick(type(inp) == "function" and inp() or (inp or idle()))) do evs[#evs + 1] = e end
    end
    return evs
end
local function has(evs, kind)
    for _, e in ipairs(evs) do if e.kind == kind then return e end end
end
local function count(evs, kind)
    local n = 0
    for _, e in ipairs(evs) do if e.kind == kind then n = n + 1 end end
    return n
end
local function untilState(g, st, limit, inp)
    local evs = {}
    for _ = 1, limit or 3000 do
        for _, e in ipairs(g:tick(type(inp) == "function" and inp() or (inp or idle()))) do evs[#evs + 1] = e end
        if g.state == st then return true, evs end
    end
    return false, evs
end
--- A started arcade run, past the era card, with a quiet sky.
local function playing(seed, diff)
    local g = Game.new(seed or 1, {})
    g:start("arcade", diff or 2)
    untilState(g, Game.PLAY, 200)
    g.director.useFighters, g.director.useFormations, g.director.useMissiles = false, false, false
    g.director.useMid = false
    return g
end
--- Kill n fighters the way the game does: through the airspace's emit path.
local function kill(g, n)
    for _ = 1, n do
        g:_air("kill", { what = "fighter", pts = Const.PTS.fighter, x = 0, y = 0 })
    end
end

-- ------------------------------------------------------------ menus
do
    local g = Game.new(1, {})
    ok("title first", g.state == Game.TITLE)
    g:tick(press("a"))
    ok("A opens the menu", g.state == Game.MENU)
    g:tick(press("downEdge"))
    ok("down moves the menu", g.menuSel == 2)
    g:tick({ crank = -Const.MENU_DEG })
    ok("the crank moves the menu too", g.menuSel == 1)
    g:tick(press("rightEdge"))
    ok("left/right picks the difficulty", g.diffSel == 3)
    g:tick(press("rightEdge"))
    g:tick(press("rightEdge"))
    ok("the Ace variant is hidden until unlocked", g.diffSel == #Const.DIFFS)
    g:tick(press("leftEdge")); g:tick(press("leftEdge"))
    g:tick(press("a"))
    ok("A on Arcade starts a run at the era card", g.state == Game.CARD and g.mode == "arcade" and g.diff.id == "pilot")
    local g2 = Game.new(2, {})
    g2:tick(press("a")); g2:tick(press("downEdge")); g2:tick(press("a"))
    ok("Sorties opens the list", g2.state == Game.SELECT)
    g2:tick({ crank = Const.MENU_DEG })
    ok("the list will not scroll past the first locked sortie", g2.selIndex == 1)
    g2:tick(press("a"))
    ok("A flies sortie 1 in its era", g2.state == Game.CARD and g2.mode == "sortie" and g2.def == Sorties.list[1])
    local g3 = Game.new(3, { unlocks = { ace = true } })
    g3:tick(press("a"))
    for _ = 1, 5 do g3:tick(press("rightEdge")) end
    ok("unlocked, the Ace variant sits past the difficulties", g3.diffSel == #Const.DIFFS + 1)
    g3:tick(press("a"))
    ok("and flies one life", g3.variant == "ace" and g3.lives == 1)
    local g4 = Game.new(4, {})
    g4:tick(press("a"))
    for _ = 1, 3 do g4:tick(press("downEdge")) end
    g4:tick(press("a"))
    ok("Feats opens the grid", g4.state == Game.FEATS)
    g4:tick(press("b"))
    ok("B goes back", g4.state == Game.MENU)
end

-- ------------------------------------------------------------ the era card and the controls
do
    local g = Game.new(5, {})
    g:start("arcade", 2)
    ok("a run starts on the 1910 card", g.state == Game.CARD and g:era().year == 1910)
    local ok2, evs = untilState(g, Game.PLAY, math.ceil(Const.CARD_S * Const.FPS) + 5)
    ok("the card gives way to play", ok2 and has(evs, "era") and has(evs, "era").year == 1910)
    local want0 = g.air.plane.want
    g:tick({ crank = 30 })
    ok("the crank adds to the wanted heading", math.abs(Air.delta(want0 + 30, g.air.plane.want)) < 1e-6)
    for _ = 1, 30 do g:tick({ crank = 0, docked = true }) end      -- let the plane settle
    local h0 = g.air.plane.h
    for _ = 1, 15 do g:tick({ crank = 0, docked = true, right = true }) end
    local turned = Air.delta(h0, g.air.plane.h)
    ok("docked, holding right turns the plane clockwise, gradually", turned > 60 and turned < 120)
    local h1 = g.air.plane.h
    for _ = 1, 5 do g:tick({ crank = 0, docked = true, left = true }) end
    ok("one short tap of left never swings the plane round", math.abs(Air.delta(h1, g.air.plane.h)) < 45)
    for _ = 1, 10 do g:tick({ crank = 0, docked = true }) end
    local h2 = g.air.plane.h
    g:tick({ crank = 0, docked = true })
    ok("released, the plane holds its heading", math.abs(Air.delta(h2, g.air.plane.h)) < 1e-6)
    local nShots = #g.air.shots
    g.air.plane.cool = 0
    g:tick({ crank = 0, docked = false, up = true })
    ok("undocked, the d-pad fires (the left thumb's trigger)", #g.air.shots == nShots + 1)
    g.air.plane.cool = 0
    local n2 = #g.air.shots
    g:tick({ crank = 5, docked = false, aHeld = true })
    ok("crank and fire live in the same frame", #g.air.shots == n2 + 1)
    g.air.plane.cool = 0
    local n3 = #g.air.shots
    g:tick({ crank = 0, docked = true, up = true })
    ok("docked, the d-pad steers but does not fire", #g.air.shots == n3)
end

-- ------------------------------------------------------------ the gauge, the flagship, the warp
do
    local g = playing(6)
    kill(g, 8)
    ok("eight kills light the first gauge icon", g.stageKills == 8 and math.abs(g:gauge() - 8 / 56) < 1e-9)
    kill(g, Const.KILLS_PER_STAGE - 8)
    local evs = run(g, 1)
    ok("56 kills call the flagship", has(evs, "boss_spawn") and g.air.boss ~= nil)
    kill(g, 10)
    ok("the gauge stays full", g.stageKills == Const.KILLS_PER_STAGE)
    local evs2 = run(g, 2)
    ok("the flagship is called once", count(evs2, "boss_spawn") == 0)
    local b = g.air.boss
    local score0 = g.score
    for _ = 1, Const.BOSS_HITS do
        g.air.shots[1] = { x = b.x, y = b.y, h = 0, v = 0, life = 1 }
        g.air:_collide(function(k, d) g:_air(k, d) end)
    end
    ok("seven hits down it for 3,000 and start the warp", g.state == Game.WARP and g.score - score0 == Const.PTS.boss)
    ok("the warp goes to 1940", g.warpTo == 2)
    local ok2, evs3 = untilState(g, Game.PLAY, math.ceil(Const.WARP_S * Const.FPS) + 2)
    ok("after WARP_S the next era plays", ok2 and g.eraIndex == 2 and has(evs3, "era").year == 1940)
    ok("a fresh gauge", g.stageKills == 0)
    ok("the heading carries through the warp", g.air.plane.h == g.air.plane.want)
end

do -- 2001 warps back to 1910, one loop harder, and unlocks the Ace variant
    local store = {}
    local g = Game.new(7, store)
    g:start("arcade", 2)
    untilState(g, Game.PLAY, 200)
    g.eraIndex = 5
    g:_loadEra()
    g:_startWarp()
    ok("2001's warp heads for 1910", g.warpTo == 1)
    untilState(g, Game.PLAY, 200)
    ok("and the loop count rises", g.loop == 1 and g.eraIndex == 1)
    ok("the second loop is harder", g.air.tune.speed > Director.tune(g.diff, 0).speed)
    local g2 = Game.new(8, store)
    g2:start("arcade", 2)
    untilState(g2, Game.PLAY, 200)
    g2.eraIndex = 4
    g2:_loadEra()
    g2:_startWarp()
    untilState(g2, Game.PLAY, 200)
    ok("reaching 2001 unlocks the Ace variant", store.unlocks.ace == true)
end

do -- ramming the flagship: the stage clears, the plane is lost, the warp follows the respawn
    local g = playing(9)
    g.stageKills = Const.KILLS_PER_STAGE
    run(g, 1)
    local b = g.air.boss
    b.x, b.y = g.air.plane.x, g.air.plane.y
    local evs = run(g, 1)
    ok("a ram downs the flagship (rammed) and kills the plane", has(evs, "boss_down") and has(evs, "boss_down").rammed
        and g.state == Game.DEATH)
    ok("the rammed flagship still pays", g.run.bosses == 1)
    local ok2 = untilState(g, Game.WARP, 200)
    ok("after the death, the warp", ok2 and g.lives == 2)
end

-- ------------------------------------------------------------ deaths, lives, extends, zen
do
    local g = playing(10)
    ok("the cabinet's three planes", g.lives == 3)
    g:_air("death", { by = "bullet" })
    ok("a death goes to DEATH", g.state == Game.DEATH)
    local ok2, evs = untilState(g, Game.PLAY, 200)
    ok("then a respawn with a plane fewer", ok2 and g.lives == 2 and has(evs, "respawn"))
    ok("invulnerable on respawn", g.air.plane.invuln > 0)
    g:_addScore(9999)
    ok("no extend before 10,000", g.lives == 2)
    g:_addScore(1)
    ok("an extra plane at 10,000", g.lives == 3)
    g:_addScore(49999)
    ok("none before 60,000", g.lives == 3)
    g:_addScore(1)
    ok("the next at 60,000 (then every 50,000)", g.lives == 4)
    g:_addScore(200000)
    ok("a big jump pays each threshold once", g.lives == 8)
    local z = playing(11, 4)
    ok("zen", z.zen)
    for _ = 1, 10 do
        z:_air("death", { by = "bullet" })
        untilState(z, Game.PLAY, 200)
    end
    ok("zen never runs out of planes", z.state == Game.PLAY)
end

do -- game over, results beats, initials, the board
    local store = {}
    local g = Game.new(12, store)
    g:start("arcade", 2)
    untilState(g, Game.PLAY, 200)
    g.score = 12345
    g.lives = 1
    g:_air("death", { by = "bullet" })
    local ok2, evs = untilState(g, Game.OVER, 200)
    ok("the last plane ends the run", ok2 and has(evs, "gameover") and has(evs, "gameover").qualifies)
    local evs2 = run(g, math.ceil(Game.RESULTS_S * Const.FPS) + 2)
    ok("the results play four beats (SKILL 9a)", count(evs2, "beat") >= 3 and g.beat == 4)
    g:tick(press("a"))
    ok("A on the results opens initials", g.state == Game.INITIALS)
    g:tick({ crank = Const.LETTER_DEG * 10 })
    ok("the crank turns the letter", g.initials[1] == 11)
    g:tick(press("a")); g:tick(press("downEdge")); g:tick(press("a")); g:tick(press("a"))
    ok("three letters and the board takes the score",
        g.state == Game.TITLE and store.boards["arcade.pilot"][1].score == 12345
        and store.boards["arcade.pilot"][1].name == "KBA")
    ok("the run is totalled", store.totals.runs == 1)
    local z = Game.new(13, {})
    z:start("arcade", 4)
    untilState(z, Game.PLAY, 200)
    z.score = 99999
    z:_gameOver()
    ok("zen has no board", z.qualifies == false)
end

-- ------------------------------------------------------------ sorties and the daily
do
    local store = {}
    local g = Game.new(14, store)
    g:start("sortie", 2, 1)
    untilState(g, Game.PLAY, 200)
    ok("a sortie flies its era, lives and clock", g.eraIndex == Sorties.list[1].era and g.lives == Sorties.list[1].lives)
    local n = Sorties.list[1].n
    kill(g, n - 1)
    run(g, 1)
    ok("not done one kill short", g.state == Game.PLAY)
    kill(g, 1)
    local evs = run(g, 1)
    ok("the kills goal clears the sortie", has(evs, "sortie_done") and g.state == Game.DONE)
    ok("a fast clear is gold", g.medal == "gold" and store.medals[1] == "gold")
    ok("gold earns Gold Wings", store.feats.gold == true)
    untilState(g, Game.OVER, 200)
    ok("then the results", g.state == Game.OVER)

    local g2 = Game.new(15, {})
    g2:start("sortie", 2, 1)
    untilState(g2, Game.PLAY, 200)
    g2.director.useFighters, g2.director.useFormations = false, false
    local ok2, evs2 = untilState(g2, Game.OVER, (Sorties.list[1].time + 2) * Const.FPS)
    ok("the clock runs out: the sortie is lost", ok2 and has(evs2, "clock_out") and not g2.won)

    local def3 = Sorties.list[3]
    ok("sortie 3 is a flagship sortie", def3.goal == "flagship")
    local g3 = Game.new(16, {})
    g3:start("sortie", 2, 3)
    untilState(g3, Game.PLAY, 200)
    ok("a flagship sortie starts with the gauge part-full", g3.stageKills == Const.KILLS_PER_STAGE - def3.n)
    kill(g3, def3.n)
    run(g3, 1)
    local b = g3.air.boss
    ok("n kills call the flagship", b ~= nil)
    for _ = 1, Const.BOSS_HITS do
        g3.air.shots[1] = { x = b.x, y = b.y, h = 0, v = 0, life = 1 }
        g3.air:_collide(function(k, d) g3:_air(k, d) end)
    end
    run(g3, 1)
    ok("downing it clears the sortie (no warp)", g3.state == Game.DONE and g3.won)

    local surv
    for i, d in ipairs(Sorties.list) do if d.goal == "survive" then surv = i; break end end
    local g4 = Game.new(17, {})
    g4:start("sortie", 2, surv)
    untilState(g4, Game.PLAY, 200)
    for _, k in ipairs({ "useFighters", "useFormations", "useMissiles", "useMid" }) do g4.director[k] = false end
    local ok4 = untilState(g4, Game.DONE, (Sorties.list[surv].n + 2) * Const.FPS)
    ok("a survive sortie clears on the clock", ok4 and g4.won)
    ok("survive sorties never call a flagship", g4.director.bossOn == false)
end

do -- the daily: the date picks the sortie and seeds the run
    if #Sorties.daily > 0 then
        local a, b = Game.new(1, {}), Game.new(99, {})
        a.today, b.today = 4242, 4242
        a:start("daily", 1, nil, 4242)
        b:start("daily", 3, nil, 4242)
        ok("the same day flies the same sortie for everyone", a.def == b.def)
        ok("at the cabinet difficulty", a.diff.id == "pilot" and b.diff.id == "pilot")
        local c = Game.new(1, {})
        c:start("daily", 2, nil, 4243)
        ok("the next day differs", c.def ~= a.def or #Sorties.daily == 1)
        -- the clock passes midnight mid-run: the run still scores on its own day
        local s = {}
        local m = Game.new(1, s)
        m.today = 4242
        m:start("daily", 2, nil, m.today)
        m.today = 4243
        m:_finishSortie()
        ok("a daily across midnight records the day it was flown", m.store.daily.day == 4242)
        ok("and posts to that day's board", m:_boardKey() == "daily.4242")
    else
        ok("daily pool not built yet (M4)", true)
    end
end

-- ------------------------------------------------- leaving before the initials
do
    local g = Game.new(5, {})
    g:start("arcade", 2)
    g.score = 5000
    g:_gameOver()
    ok("a score waits for its initials", g.qualifies)
    local key = g:_boardKey()
    g:keep(); g:keep()
    ok("leaving puts it on the board, once", #Progress.board(g.store, key) == 1
        and Progress.board(g.store, key)[1].score == 5000)
end

-- ------------------------------------------------------------ the attract demo
do
    local g = Game.new(18, {})
    g:start("demo", 2)
    local bot = Pilot.new("pro", Rng.new(1))
    local ended = false
    for _ = 1, 30 * 60 * 10 do
        g:tick(bot:input(g))
        if g.state == Game.OVER then ended = true end
    end
    ok("the demo never reaches the results (it restarts)", not ended)
    ok("the demo earns no feats", next(g.store.feats) == nil)
end

do -- ramming the last target with the last plane meets the goal
    local g = Game.new(1, {})
    g:start("sortie", 2, 1)
    g:_to(Game.PLAY)
    g.lives, g.run.kills = 1, g.def.n - 1
    local p = g.air.plane
    p.invuln = 0
    g.air.foes = { { kind = "fighter", x = p.x, y = p.y, h = 0, vx = 0, vy = 0, speed = 0, v = 0, hp = 1,
        t = 0, turn = 0, fireT = 99, cool = 99, bombed = true } }
    for _ = 1, 200 do
        g:tick(idle())
        if g.state == Game.OVER or g.state == Game.DONE then break end
    end
    ok("the crash that meets the goal clears the sortie", g.state == Game.DONE and g.won)
end

-- ------------------------------------------------------------ review 2026-12-24
--- Down the flagship with shots, through Game:tick only.
local function downBoss(g)
    for _ = 1, 400 do
        local b = g.air.boss
        if not b or g.state ~= Game.PLAY then break end
        g.air.plane.invuln = 99
        g.air.shots = { { x = b.x, y = b.y, px = b.x, py = b.y, h = 0, v = 0, life = 1 } }
        g:tick(idle())
    end
end

do -- the warp reaches the feats through the real tick
    local store = {}
    local g = Game.new(21, store)
    g:start("arcade", 2)
    untilState(g, Game.PLAY, 200)
    g.director.useFighters, g.director.useFormations, g.director.useMissiles = false, false, false
    g.director.useMid = false
    g.stageKills = Const.KILLS_PER_STAGE
    local evs = run(g, 1)
    ok("the flagship is up", g.air.boss ~= nil and has(evs, "boss_spawn"))
    local feats = {}
    local b = g.air.boss
    for _ = 1, 400 do
        if g.state ~= Game.PLAY or not g.air.boss then break end
        b = g.air.boss
        g.air.plane.invuln = 99
        g.air.shots = { { x = b.x, y = b.y, px = b.x, py = b.y, h = 0, v = 0, life = 1 } }
        for _, e in ipairs(g:tick(idle())) do
            if e.kind == "feat" then feats[e.id] = true end
        end
    end
    ok("shots through the tick start the warp", g.state == Game.WARP and g.run.warps == 1)
    ok("the warp unlocks Time Slip", g.feats:has("warp") and store.feats.warp == true and feats.warp)
    ok("a clean era unlocks Untouched", g.feats:has("clean_era") and feats.clean_era)
    ok("1940 is not 2001 and not a full circle", not g.feats:has("y2001") and not g.feats:has("loop"))

    -- on to 1982, then down its flagship: 2001
    untilState(g, Game.PLAY, 200)
    g.eraIndex = 4
    g:_loadEra()
    g.director.useFighters, g.director.useFormations, g.director.useMissiles = false, false, false
    g.director.useMid = false
    g.stageKills = Const.KILLS_PER_STAGE
    run(g, 1)
    downBoss(g)
    ok("the warp into 2001 unlocks 2001", g.state == Game.WARP and g.warpTo == 5 and g.feats:has("y2001"))
    untilState(g, Game.PLAY, 200)
    g.director.useFighters, g.director.useFormations, g.director.useMissiles = false, false, false
    g.director.useMid = false
    g.stageKills = Const.KILLS_PER_STAGE
    run(g, 1)
    downBoss(g)
    ok("the warp back to 1910 unlocks Full Circle", g.state == Game.WARP and g.warpTo == 1 and g.feats:has("loop"))
end

do -- an era with a loss is not Untouched; the rammed flagship still earns Time Slip
    local g = playing(22)
    g.stageKills = Const.KILLS_PER_STAGE
    run(g, 1)
    local b = g.air.boss
    b.x, b.y = g.air.plane.x, g.air.plane.y
    run(g, 1)
    untilState(g, Game.WARP, 200)
    ok("a warp after a ram earns Time Slip, not Untouched", g.feats:has("warp") and not g.feats:has("clean_era"))
end

do -- the demo's warp earns nothing
    local g = Game.new(23, {})
    g:start("demo", 2)
    untilState(g, Game.PLAY, 200)
    g:_startWarp()
    ok("the demo's warp earns no feat", next(g.store.feats) == nil)
end

do -- the results start at their first beat every time
    local g = playing(24)
    g:_gameOver()
    local evs = run(g, math.ceil(Game.RESULTS_S * Const.FPS) + 2)
    ok("first results: four beats", count(evs, "beat") == 4 and g.beat == 4)
    g:start("arcade", 2)
    untilState(g, Game.PLAY, 200)
    g:_gameOver()
    ok("the beat is reset at game over", g.beat == nil)
    local evs2 = run(g, 1)
    ok("second results start at beat 1", has(evs2, "beat") and has(evs2, "beat").n == 1)
    local evs3 = run(g, math.ceil(Game.RESULTS_S * Const.FPS) + 2)
    ok("and play all four", count(evs2, "beat") + count(evs3, "beat") == 4)
end

do -- a run left in the air is kept as pending and counted on the next launch
    local store = {}
    local g = playing(25)
    store = g.store
    ok("no pending on the title", Game.new(1, {}):pending() == nil)
    g.score, g.run.kills, g.run.warps = 4200, 12, 1
    local p = g:pending()
    ok("a run in flight is pending with its score and board", p and p.score == 4200 and p.key == "arcade.pilot"
        and p.run.kills == 12)
    store.pending = p
    ok("the merge counts it", Progress.mergePending(store) == true)
    ok("the run totals are kept", store.totals.runs == 1 and store.totals.kills == 12 and store.totals.eras == 1
        and store.totals.best == 4200)
    local board = store.boards["arcade.pilot"]
    ok("and the score is on the board", board and #board == 1 and board[1].score == 4200 and board[1].name == "AAA")
    ok("pending is cleared, and merged once", store.pending == nil and Progress.mergePending(store) == false
        and store.totals.runs == 1)
    g:_gameOver()
    ok("after its own game over the run is not pending", g:pending() == nil)
    ok("and game over still offers the board", g.qualifies == true)
    local z = Game.new(26, {})
    z:start("arcade", 4)
    untilState(z, Game.PLAY, 200)
    z.score = 900
    ok("zen has no board, but is pending for the totals", z.zen and z:pending() and z:pending().key == nil)
    z.store.pending = z:pending()
    Progress.mergePending(z.store)
    ok("zen merges totals without a board", z.store.totals.runs == 1 and next(z.store.boards) == nil)
    local d = Game.new(27, {})
    d:start("demo", 2)
    untilState(d, Game.PLAY, 200)
    ok("the demo is never pending", d:pending() == nil)
end

print(string.format("test_game: %d passed, %d failed", pass, fail))
os.exit(fail == 0 and 0 or 1)
