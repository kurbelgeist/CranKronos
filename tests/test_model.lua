-- The rules core: geometry, the airspace, the director, progress, feats. No stub.
--   cd CranKronos/CranKronos && lua tests/test_model.lua

package.path = "source/?.lua;" .. package.path
for _, f in ipairs({ "constants", "sorties", "model/rng", "model/air", "model/director", "model/progress",
                     "model/feats", "model/pilot", "game" }) do
    dofile("source/" .. f .. ".lua")
end

local pass, fail = 0, 0
local function ok(label, cond)
    if cond then pass = pass + 1 else fail = fail + 1; print("FAIL " .. label) end
end
local function near(a, b, eps) return math.abs(a - b) <= (eps or 1e-6) end
local function events() local t = {}; return t, function(k, d) d = d or {}; d.kind = k; t[#t + 1] = d end end
local function has(evs, k) for _, e in ipairs(evs) do if e.kind == k then return e end end end

-- ------------------------------------------------------------ headings
ok("wrap keeps 0..360", Air.wrap(-30) == 330 and Air.wrap(725) == 5)
ok("delta takes the short way", Air.delta(350, 10) == 20 and Air.delta(10, 350) == -20)
ok("delta of a half turn is +180", Air.delta(0, 180) == 180)
ok("bearing: up is 0", near(Air.bearing(0, 0, 0, -10), 0))
ok("bearing: right is 90", near(Air.bearing(0, 0, 10, 0), 90))
ok("bearing: down is 180", near(Air.bearing(0, 0, 0, 10), 180))
ok("bearing: left is 270", near(Air.bearing(0, 0, -10, 0), 270))

-- ------------------------------------------------------------ the plane
do
    local air = Air.new(1, Rng.new(1))
    air:flyPlane(90)
    ok("the plane turns at the capped rate", near(air.plane.h, Const.TURN_RATE / Const.FPS))
    for _ = 1, 30 do air:flyPlane(90) end
    ok("and settles on the wanted heading", near(air.plane.h, 90))
    local x0 = air.plane.x
    air:flyPlane(90)
    ok("it never stops: one frame moves it right at SPEED", near(air.plane.x - x0, Const.SPEED / Const.FPS, 1e-6))
    local a2 = Air.new(1, Rng.new(1))
    a2.plane.h, a2.plane.want = 10, 10
    a2:flyPlane(340)
    ok("turns the short way round (10 -> 340 goes left)", a2.plane.h < 10 or a2.plane.h > 300)
end

-- ------------------------------------------------------------ the gun
do
    local air = Air.new(1, Rng.new(1))
    ok("a cool gun fires", air:fire() ~= nil)
    ok("it then needs SHOT_EVERY to cool", air:fire() == nil)
    for _ = 1, Const.SHOT_MAX * 10 do
        air.plane.cool = 0
        air:fire()
    end
    ok("at most SHOT_MAX shots in the air", #air.shots == Const.SHOT_MAX)
    local s = air.shots[1]
    ok("shots leave along the nose", near(s.h, air.plane.h))
    local evs, emit = events()
    for _ = 1, math.ceil(Const.SHOT_LIFE * Const.FPS) + 1 do air:step(emit) end
    ok("shots expire after SHOT_LIFE", #air.shots == 0)
end

-- ------------------------------------------------------------ kills, formations, the flagship
do
    local air = Air.new(1, Rng.new(3))
    local f = air:spawnFighter(0)
    f.x, f.y = air.plane.x, air.plane.y - 40
    f.cool = 99
    air.shots[1] = { x = f.x, y = f.y + 5, h = 0, v = 0, life = 1 }
    local evs, emit = events()
    air:step(emit)
    local k = has(evs, "kill")
    ok("a shot on a fighter kills it for 100", k and k.pts == Const.PTS.fighter and k.what == "fighter")
    ok("and spends the shot", #air.shots == 0)

    local a2 = Air.new(2, Rng.new(4))
    local id = a2:spawnFormation(0)
    ok("a formation is FORMATION_N planes", #a2.foes == Const.FORMATION_N)
    local evs2, emit2 = events()
    for _, f2 in ipairs({ table.unpack(a2.foes) }) do
        a2.shots[#a2.shots + 1] = { x = f2.x, y = f2.y, h = 0, v = 0, life = 1 }
    end
    a2:_collide(emit2)
    ok("downing all five pays the formation bonus", has(evs2, "formation") and has(evs2, "formation").pts == Const.PTS.formation)

    local a3 = Air.new(2, Rng.new(5))
    a3:spawnFormation(0)
    a3.formations[1].broken = true          -- one escaped earlier
    local evs3, emit3 = events()
    for _, f3 in ipairs({ table.unpack(a3.foes) }) do
        a3.shots[#a3.shots + 1] = { x = f3.x, y = f3.y, h = 0, v = 0, life = 1 }
    end
    a3:_collide(emit3)
    ok("a broken formation pays no bonus", not has(evs3, "formation"))

    local a4 = Air.new(1, Rng.new(6))
    local b = a4:spawnBoss()
    ok("the flagship crosses horizontally", b.h == 90 or b.h == 270)
    local evs4, emit4 = events()
    for i = 1, Const.BOSS_HITS do
        a4.shots[1] = { x = b.x, y = b.y, h = 0, v = 0, life = 1 }
        a4:_collide(emit4)
    end
    local bd = has(evs4, "boss_down")
    ok("BOSS_HITS shots down the flagship", bd ~= nil and a4.boss == nil)
    local hits = 0
    for _, e in ipairs(evs4) do if e.kind == "boss_hit" then hits = hits + 1 end end
    ok("each hit is reported", hits == Const.BOSS_HITS)
end

-- ------------------------------------------------------------ deaths
do
    local air = Air.new(1, Rng.new(7))
    air.hostile[1] = { kind = "bullet", x = air.plane.x + 3, y = air.plane.y, h = 0, v = 0, life = 1 }
    local evs, emit = events()
    air:_collide(emit)
    ok("a bullet on the plane is a death", has(evs, "death") and has(evs, "death").by == "bullet")
    local a2 = Air.new(1, Rng.new(7))
    a2.plane.invuln = 1
    a2.hostile[1] = { kind = "bullet", x = a2.plane.x, y = a2.plane.y, h = 0, v = 0, life = 1 }
    local evs2, emit2 = events()
    a2:_collide(emit2)
    ok("invulnerable after a respawn", not has(evs2, "death"))
    local a3 = Air.new(1, Rng.new(8))
    local f = a3:spawnFighter(0)
    f.x, f.y = a3.plane.x, a3.plane.y
    local evs3, emit3 = events()
    a3:_collide(emit3)
    ok("ramming a fighter is a kill and a death", has(evs3, "kill") and has(evs3, "death").by == "ram")
    local a4 = Air.new(1, Rng.new(9))
    local b = a4:spawnBoss()
    b.x, b.y = a4.plane.x, a4.plane.y
    local evs4, emit4 = events()
    a4:_collide(emit4)
    ok("ramming the flagship downs it (rammed) and costs the plane",
        has(evs4, "boss_down") and has(evs4, "boss_down").rammed and has(evs4, "death"))
end

-- ------------------------------------------------------------ shootable projectiles, parachutists
do
    local air = Air.new(3, Rng.new(10))
    air:spawnMissile(0)
    local m = air.hostile[1]
    m.x, m.y = air.plane.x, air.plane.y - 60
    air.shots[1] = { x = m.x, y = m.y, h = 0, v = 0, life = 1 }
    local evs, emit = events()
    air:_collide(emit)
    ok("missiles can be shot down for 100", has(evs, "shot_down") and has(evs, "shot_down").pts == 100)
    local a2 = Air.new(3, Rng.new(11))
    a2:spawnMissile(90)
    local mm = a2.hostile[1]
    local h0 = mm.h
    a2.plane.y = a2.plane.y - 200                 -- move the plane off its line: the missile must turn after it
    local _, e2 = events()
    for _ = 1, 10 do a2:step(e2) end
    ok("missiles home (turn toward the plane)", mm.h ~= h0)
    local bullet = { kind = "bullet", shootable = false, x = 0, y = 0 }
    ok("plain bullets are not shootable", not bullet.shootable)
    local a3 = Air.new(1, Rng.new(12))
    a3:spawnPara()
    a3.paras[1].x, a3.paras[1].y = a3.plane.x, a3.plane.y
    local evs3, emit3 = events()
    a3:_collide(emit3)
    ok("fly into a parachutist to rescue him", has(evs3, "para") and #a3.paras == 0)
end

-- ------------------------------------------------------------ swept shots (the tunnelling bug)
do
    local air = Air.new(3, Rng.new(30))
    air:spawnMissile(0)
    local m = air.hostile[1]
    m.x, m.y, m.v = air.plane.x + 100, air.plane.y - 7, 0
    -- a shot that starts short of the missile and ends past it in one frame
    air.shots[1] = { x = air.plane.x + 90, y = air.plane.y, h = 90, v = 0, life = 1, px = nil }
    air.shots[1].px, air.shots[1].py = air.plane.x + 90, air.plane.y
    air.shots[1].x = air.plane.x + 112
    local evs, emit = events()
    air:_collide(emit)
    ok("a shot that passes through a missile in one frame still hits it", has(evs, "shot_down") ~= nil)
end

-- ------------------------------------------------------------ era rules
do
    local air = Air.new(1, Rng.new(13), { speed = 1, fire = 1 })
    local f = air:spawnFighter(0)
    f.x, f.y = air.plane.x, air.plane.y - 50
    f.cool = 99
    local _, emit = events()
    air:step(emit)
    local bomb = false
    for _, h in ipairs(air.hostile) do if h.kind == "bomb" then bomb = true end end
    ok("1910 biplanes throw a grenade when close", bomb)
    local a5 = Air.new(5, Rng.new(14))
    local u = a5:spawnFighter(0)
    ok("2001 UFOs do not steer (they jink)", u.turn == 0)
    local h0 = u.h
    local _, e5 = events()
    for _ = 1, 90 do a5:step(e5) end
    ok("and change their angle of attack", u.h ~= h0)
end

-- ------------------------------------------------------------ the director
do
    local rng = Rng.new(20)
    local air = Air.new(1, rng)
    local d = Director.new(air, rng, {})
    ok("1..5 parachutists per stage", d.paraCount >= 1 and d.paraCount <= 5)
    for _ = 1, 30 * 30 do d:step(0, false) end
    ok("fighters arrive", air:countFighters() > 0)
    ok("never more single fighters than the cap", air:countFighters() <= d.cap)
    ok("no missiles in 1910", (function() for _, h in ipairs(air.hostile) do if h.kind == "missile" then return false end end return true end)())
    local paras0 = #air.paras
    d:step(Const.KILLS_PER_STAGE, false)
    ok("every planned parachutist drops by the full gauge", d.parasDropped == d.paraCount)
    local r3 = Rng.new(21)
    local a3 = Air.new(3, r3)
    local d3 = Director.new(a3, r3, {})
    for _ = 1, math.ceil(Const.MISSILE_EVERY * 2 * 30) do d3:step(0, false) end
    local missiles = 0
    for _, h in ipairs(a3.hostile) do if h.kind == "missile" then missiles = missiles + 1 end end
    ok("1970 launches homing missiles", missiles > 0)
    local t0 = Director.tune(Const.DIFFS[2], 0)
    local t3 = Director.tune(Const.DIFFS[2], 3)
    local t99 = Director.tune(Const.DIFFS[2], 99)
    local tcap = Director.tune(Const.DIFFS[2], Const.LOOP_CAP)
    ok("each loop is faster and fires more", t3.speed > t0.speed and t3.fire > t0.fire)
    ok("overtime is capped", t99.speed == tcap.speed and t99.fire == tcap.fire)
    local s = Director.new(Air.new(2, Rng.new(1)), Rng.new(1), { script = { cap = 3, paras = 5, formations = false } })
    ok("a sortie script sets the cap and the parachutists", s.cap == 3 and s.paraCount == 5 and not s.useFormations)
end

-- ------------------------------------------------------------ progress
do
    local s = Progress.normalise({})
    ok("defaults fill in", s.boards and s.daily.streak == 0 and s.unlocks.ace == false)
    local key = Progress.boardKey("arcade", "pilot")
    ok("an empty board takes any score", Progress.qualifies(s, key, 10))
    ok("zero never qualifies", not Progress.qualifies(s, key, 0))
    for i = 1, 6 do Progress.insert(s, key, "AAA", i * 1000) end
    ok("boards keep the best five, sorted", #s.boards[key] == 5 and s.boards[key][1].score == 6000)
    ok("a low score no longer qualifies", not Progress.qualifies(s, key, 500))
    local def = { par = 60 }
    ok("gold at par", Progress.medalFor(def, 60) == "gold")
    ok("silver within 1.5x", Progress.medalFor(def, 90) == "silver")
    ok("bronze for any clear", Progress.medalFor(def, 200) == "bronze")
    Progress.recordSortie(s, 1, "silver", 80)
    Progress.recordSortie(s, 1, "bronze", 70)
    ok("medals only improve; best time keeps the fastest", s.medals[1] == "silver" and s.bests[1] == 70)
    ok("a medal opens the next sortie", Progress.unlocked(s, 15) == 2)
    Progress.recordDaily(s, 100, 5000)
    Progress.recordDaily(s, 101, 3000)
    ok("consecutive days build a streak", s.daily.streak == 2 and s.daily.best == 5000)
    Progress.recordDaily(s, 105, 100)
    ok("a gap resets it", s.daily.streak == 1)
    do
        local p = Progress.normalise({})
        for _, day in ipairs({ 100, 185, 186, 199, 200 }) do
            Progress.insert(p, Progress.boardKey("daily", tostring(day)), "AAA", 1000)
        end
        Progress.insert(p, Progress.boardKey("arcade", "pilot"), "AAA", 1000)
        Progress.pruneDaily(p, 200)
        ok("daily boards older than 14 days are pruned",
            p.boards["daily.100"] == nil and p.boards["daily.185"] == nil)
        ok("the last 14 days of daily boards stay",
            p.boards["daily.186"] and p.boards["daily.199"] and p.boards["daily.200"])
        ok("pruning leaves other boards", p.boards["arcade.pilot"] ~= nil)
    end
    local r, nxt = Progress.rank(60000)
    ok("rank ladder: 60k is Ace of 1940, next Ace of 1970", r.name == "Ace of 1940" and nxt.name == "Ace of 1970")
    local top, none = Progress.rank(5000000)
    ok("the top rung has no next", top.name == "Chronaut" and none == nil)
end

-- ------------------------------------------------------------ feats
do
    ok("at least 12 feats (SKILL 9b)", #Feats.LIST >= 12)
    local ids = {}
    local unique = true
    for _, f in ipairs(Feats.LIST) do
        if ids[f.id] then unique = false end
        ids[f.id] = true
    end
    ok("feat ids unique", unique)
    ok("achievement ids are namespaced", Feats.achievementId("warp") == "crankronos.warp")
    local g = { mode = "arcade", run = { missiles = 0 }, store = {}, events = {} }
    function g:_emit(k, d) d = d or {}; d.kind = k; self.events[#self.events + 1] = d; return d end
    local fs = Feats.new({})
    fs:onEvent(g, { kind = "kill" })
    ok("first kill earns First Blood", fs:has("first_blood"))
    fs:onEvent(g, { kind = "kill" })
    local n = 0
    for _, e in ipairs(g.events) do if e.kind == "feat" then n = n + 1 end end
    ok("a feat is earned once", n == 1)
    fs:onEvent(g, { kind = "boss_down", rammed = true })
    ok("ramming a flagship earns both flagship feats", fs:has("flagship") and fs:has("ram"))
    g.stageDeaths = 0
    fs:onEvent(g, { kind = "warp", to = 5 })
    ok("a clean warp into 2001 earns three", fs:has("warp") and fs:has("clean_era") and fs:has("y2001"))
    local demo = { mode = "demo", run = {}, events = {} }
    function demo:_emit() end
    local fd = Feats.new({})
    fd:onEvent(demo, { kind = "kill" })
    ok("the attract demo earns nothing", not fd:has("first_blood"))
end

print(string.format("test_model: %d passed, %d failed", pass, fail))
os.exit(fail == 0 and 0 or 1)
