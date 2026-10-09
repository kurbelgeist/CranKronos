-- ===== POSER: walks every screen a review needs. Appended to a copy of
-- main.lua by make_poser.sh; never part of the real build.
--
-- Poses are reached HONESTLY: the shipped pilot flies the real game,
-- fast-forwarded (no drawing) to the moment wanted, and then the pose runs
-- LIVE for POSE_S seconds so shoot_poses.py can take strips of real motion.
-- Sync (SKILL 11, the KranKletter lesson): a 5-bit barcode of the pose index
-- is drawn top-left for the first BARCODE_S of each pose ONLY; the shooter
-- reads it, then shoots after it has gone, so no clock is shared and no
-- debug pixel reaches a review frame. `make_poser.sh debug` adds the FPS
-- readout and a label for bug hunts.

local POSE_S <const> = 10
local BARCODE_S <const> = 2.0                  -- one poll + capture takes ~0.95 s on this Mac
local DEBUG <const> = false
local poseIndex, poseStart = 0, 0
local bot = Pilot.new("expert", Rng.new(11))
local driver = nil

local function now() return pd.getCurrentTimeMilliseconds() / 1000 end
local function poseElapsed() return now() - poseStart end

local function ff(frames, stop)
    for _ = 1, frames do
        local ev = game:tick(bot:input(game))
        for _, e in ipairs(ev) do if e.kind == "boss_down" then wreck = { x = e.x, y = e.y, h = 270 } end end
        if stop and stop() then return end
    end
end

local function fresh(mode, idx)
    store = Progress.normalise({})
    game = Game.new(5, store)
    game.today = 9000
    if mode then game:start(mode, 2, idx) end
    fx = Fx.new()
    driver = function() return bot:input(game) end
end

--- Fly era k for a while: the real director, the real bot.
local function inEra(k, frames)
    fresh("arcade")
    ff(60, function() return game.state == Game.PLAY end)
    game.eraIndex = k
    game:_loadEra()
    game.stageKills = 20 + k * 4
    ff(frames or 240)
    game.air.plane.invuln = 0
end

local poses = {
    { "title", function() fresh(); driver = nil end },
    { "menu", function() fresh(); game.state = Game.MENU; driver = nil end },
    { "card", function() fresh("arcade"); game.eraIndex = 3; game:_loadEra(); driver = nil end },
    { "play-1910", function() inEra(1) end },
    { "play-1940", function() inEra(2) end },
    { "play-1970", function() inEra(3) end },
    { "boss-1940", function()
        inEra(2, 120)
        game.stageKills = Const.KILLS_PER_STAGE
        ff(30, function() return game.air.boss ~= nil end)
        if game.air.boss then
            local b = game.air.boss
            b.x, b.y = game.air.plane.x + (b.h == 90 and -120 or 120), game.air.plane.y - 30
            b.hits = 3
        end
        -- hold the heading, never fire: the flagship must survive the pose
        driver = function() return { crank = 0, docked = false } end
    end },
    { "warp", function()
        inEra(2, 60)
        local b = { x = game.air.plane.x - 90, y = game.air.plane.y - 20, h = 270 }
        wreck = b
        game.pendingWarp = true
        game:_startWarp()
        driver = function() return { crank = 0 } end
    end },
    { "play-1982", function() inEra(4) end },
    { "play-2001", function() inEra(5) end },
    { "death", function() inEra(3, 120); game:_air("death", { by = "missile" }); driver = function() return { crank = 0 } end end },
    { "done", function()
        fresh("sortie", 1)
        ff(60, function() return game.state == Game.PLAY end)
        for _ = 1, Sorties.list[1].n do game:_air("kill", { what = "fighter", pts = 100, x = 0, y = 0 }) end
        game:tick({ crank = 0 })
        driver = function() return { crank = 0 } end
    end },
    { "results", function()
        inEra(4, 300)
        game.score = math.max(game.score, 142300)
        game.run.paras, game.run.bosses, game.loop = 4, 3, 0
        game:_gameOver()
        driver = function() return { crank = 0 } end
    end },
    { "initials", function()
        fresh("arcade")
        game.score = 142300
        game.qualifies = true
        game.initials, game.letter = { 11, 1, 9 }, 3
        game.state = Game.INITIALS
        driver = function() return { crank = 0 } end
    end },
    { "select", function()
        fresh(); game.state = Game.SELECT; game.selIndex = 5
        store.medals[1], store.medals[2], store.medals[3], store.medals[4] = "gold", "gold", "silver", "bronze"
        driver = nil
    end },
    { "feats", function()
        fresh(); game.state = Game.FEATS; game.featSel = 4
        for _, id in ipairs({ "first_blood", "formation", "flagship", "warp", "clean_era", "k100", "daily" }) do
            store.feats[id] = true
        end
        game.feats = Feats.new(store.feats)
        driver = nil
    end },
}

local function drawBarcode()
    if poseElapsed() > BARCODE_S then return end
    gfx.setColor(gfx.kColorWhite)
    gfx.fillRect(0, 0, 48, 8)
    gfx.setColor(gfx.kColorBlack)
    for k = 0, 4 do
        if (poseIndex >> k) & 1 == 1 then gfx.fillRect(2 + k * 9, 0, 8, 8) end
    end
end

function pd.update()
    local t = now()
    local slot = math.floor(t / POSE_S)
    local want = slot % #poses + 1
    if want ~= poseIndex then
        poseIndex = want
        poseStart = t
        poses[poseIndex][2]()
    end
    frame = frame + 1
    Hud.textItems = 0
    if game.state == Game.TITLE then demo:tick(demoBot:input(demo)) end
    local input = driver and driver() or { crank = 0 }
    if fx.hold > 0 then fx.hold = fx.hold - 1 else handle(game:tick(input), game) end
    -- ceremonies replay inside the window: hold the warp and the results on a loop
    local name = poses[poseIndex][1]
    if name == "warp" and game.state ~= Game.WARP then poses[poseIndex][2]() end
    if name == "results" and game.state ~= Game.OVER then poses[poseIndex][2]() end
    if name == "death" and game.state ~= Game.DEATH then poses[poseIndex][2]() end
    if name == "done" and game.state ~= Game.DONE then poses[poseIndex][2]() end
    if name == "card" and game.state ~= Game.CARD then poses[poseIndex][2]() end
    if name == "boss-1940" and not game.air.boss then poses[poseIndex][2]() end
    -- the camera holds the flagship in frame for the pose (a framing choice;
    -- the crossing itself is tested in test_game)
    if name == "boss-1940" and game.air.boss then
        local b, p = game.air.boss, game.air.plane
        b.x, b.y = p.x - 110 + math.sin(poseElapsed()) * 20, p.y - 34
    end
    if name == "warp" and game.stateT > Const.WARP_S - 0.1 then game.stateT = 0 end
    fx:update()
    drawFrame()
    drawBarcode()
    if DEBUG then
        pd.drawFPS(360, 30)
        gfx.setColor(gfx.kColorWhite); gfx.fillRect(50, 0, 90, 12); gfx.setColor(gfx.kColorBlack)
        gfx.drawText(poseIndex .. " " .. name, 52, 0)
    end
end
