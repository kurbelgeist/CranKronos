-- CranKronos: an homage to a 1982 time-travelling dogfight arcade game.
-- main.lua is the ONLY file that touches the `playdate` global for input,
-- timing and persistence (house rule); game.lua and model/* are plain Lua.
-- handle() is the one owner of every event's feedback (sound, shake, popups).

import "CoreLibs/graphics"

import "constants"
import "sorties"
import "model/rng"
import "model/air"
import "model/director"
import "model/progress"
import "model/feats"
import "model/pilot"
import "game"
import "art"
import "music"
import "sfx"
import "ui/strokefont"
import "ui/view"
import "ui/hud"
import "ui/fx"
import "ui/screens"

local pd <const> = playdate
local gfx <const> = pd.graphics

pd.display.setRefreshRate(Const.FPS)
Art.load()
Music.init()
Sfx.init()

local function today()
    local t = pd.getTime()
    return Rng.dayNumber(t.year, t.month, t.day)
end

store = Progress.load()
Progress.mergePending(store)                               -- a run the last session left in the air
Progress.pruneDaily(store, today())
game = Game.new(pd.getSecondsSinceEpoch(), store)
fx = Fx.new()
frame = 0
demo = Game.new(7, {})                                     -- the attract title plays the real game
demo:start("demo", 2)
demoBot = Pilot.new("pro", Rng.new(3))
local lastCrank = pd.getCrankPosition()
local dirty = false
wreck = nil                                                -- the downed flagship, for the warp's break-up

game.today = today()

local menu = pd.getSystemMenu()
menu:addCheckmarkMenuItem("music", store.options.music, function(on)
    store.options.music = on
    Music.setEnabled(on)
    dirty = true
end)
Music.setEnabled(store.options.music)
menu:addCheckmarkMenuItem("shake", store.options.shake, function(on)
    store.options.shake = on
    dirty = true
end)

-- The way out of a run: zen has no end of its own.
menu:addMenuItem("title", function()
    local s = game.state
    if game.mode == "arcade" and (s == Game.PLAY or s == Game.DEATH or s == Game.WARP) then
        -- end the run properly, so its score still reaches the board
        game.events = {}
        game:_gameOver()
        handle(game.events, game)
        dirty = true
        return
    end
    game:keep()
    game:_to(Game.TITLE)
    handle({ { kind = "state", state = Game.TITLE } }, game)
    dirty = true
end)

--- Resync on resume: the crank reference, and the date, so a
--- console that slept past midnight offers the new day's daily.
function pd.gameWillResume()
    lastCrank = pd.getCrankPosition()
    game.today = today()
end
pd.deviceDidUnlock = pd.gameWillResume   -- unlocking does not go through resume

-- An unlock earned in the air, or a board score still waiting for its
-- initials, is not lost by leaving.
-- A run still in the air is written as `pending`, and counted on the
-- next launch if it never reaches its own game over.
local function save()
    store.pending = game:pending()
    Progress.save(store)
end
function pd.gameWillTerminate() game:keep(); save() end
function pd.deviceWillSleep() save() end
function pd.gameWillPause() save() end

--- The input table the model reads. The crank is accumulated from absolute
--- positions with manual wraparound (never getCrankChange: the dial must not
--- drift across docking). Crank and d-pad are both live every frame.
local function readInput()
    local pos = pd.getCrankPosition()
    local d = pos - lastCrank
    if d > 180 then d = d - 360 elseif d < -180 then d = d + 360 end
    lastCrank = pos
    local docked = pd.isCrankDocked()
    if docked then d = 0 end
    return {
        crank = d, docked = docked,
        up = pd.buttonIsPressed(pd.kButtonUp), down = pd.buttonIsPressed(pd.kButtonDown),
        left = pd.buttonIsPressed(pd.kButtonLeft), right = pd.buttonIsPressed(pd.kButtonRight),
        upEdge = pd.buttonJustPressed(pd.kButtonUp), downEdge = pd.buttonJustPressed(pd.kButtonDown),
        leftEdge = pd.buttonJustPressed(pd.kButtonLeft), rightEdge = pd.buttonJustPressed(pd.kButtonRight),
        a = pd.buttonJustPressed(pd.kButtonA), b = pd.buttonJustPressed(pd.kButtonB),
        aHeld = pd.buttonIsPressed(pd.kButtonA), bHeld = pd.buttonIsPressed(pd.kButtonB),
    }
end

--- One owner per event: sound, the tier's shake and hold, and the popup.
function handle(evs, g)
    for _, e in ipairs(evs) do
        local k = e.kind
        if k == "fire" then Sfx.fire()
        elseif k == "enemy_fire" then Sfx.enemyFire()
        elseif k == "kill" then
            Sfx.kill(); fx:tier(e.what == "midbomber" and "midbomber" or "kill")
            fx:burst(e.x, e.y, e.what == "midbomber" and 2 or 1)
            if e.what == "midbomber" then fx:pop("+" .. Hud.commas(e.pts), e.x, e.y) end
        elseif k == "foe_hit" then Sfx.foeHit()
        elseif k == "shot_down" then Sfx.shotDown(); fx:tier("shot"); fx:burst(e.x, e.y, 1)
        elseif k == "formation" then Sfx.formation(); fx:tier("formation"); fx:pop("SQUADRON +2,000", e.x, e.y)
        elseif k == "para" then Sfx.para(e.n); fx:tier("para"); fx:pop("+" .. Hud.commas(e.pts), e.x, e.y)
        elseif k == "gauge" then Sfx.gauge(e.icons)
        elseif k == "missile_launch" then Sfx.missile()
        elseif k == "boss_spawn" then Sfx.bossSpawn(); Music.play("flagship" .. g.eraIndex, g.eraIndex)
        elseif k == "boss_hit" then Sfx.bossHit(e.hits); fx:tier("boss_hit"); fx:burst(e.x, e.y, 1)
        elseif k == "boss_down" then
            Sfx.bossDown(); fx:tier("boss_down"); fx:pop("+3,000", e.x, e.y)
            fx.flash = 2
            wreck = { x = e.x, y = e.y, h = (g.air.boss and g.air.boss.h) or (e.h or 270) }
        elseif k == "warp" then Sfx.warp(); fx:tier("warp")
        elseif k == "era" then Music.play("flight" .. e.era, e.era)
        elseif k == "death" then Sfx.death(); fx:tier("death"); fx:burst(g.air.plane.x, g.air.plane.y, 2)
        elseif k == "extend" then Sfx.extend(); fx:pop("1UP", g.air.plane.x, g.air.plane.y - 30)
        elseif k == "feat" then Sfx.feat(); dirty = true
        elseif k == "select_move" or k == "letter" then Sfx.move()
        elseif k == "letter_set" then Sfx.select()
        elseif k == "beat" then if e.n == 4 then Sfx.stamp() else Sfx.beat(e.n) end
        elseif k == "clock_out" then Sfx.clockOut()
        elseif k == "sortie_done" then Sfx.done(); dirty = true
        elseif k == "gameover" or k == "initials_done" then dirty = true
        elseif k == "state" then
            local st = e.state
            if st == Game.TITLE or st == Game.MENU or st == Game.SELECT or st == Game.FEATS then Music.play("title")
            elseif st == Game.OVER or st == Game.INITIALS then Music.play("results")
            elseif st == Game.CARD then Music.play("flight" .. g.eraIndex, g.eraIndex) end
        end
    end
end

function drawFrame()
    local st = game.state
    local ox, oy = 0, 0
    if store.options.shake then ox, oy = fx:offset(frame) end
    gfx.setDrawOffset(ox, oy)
    if st == Game.TITLE then
        Screens.title(demo, frame)
    elseif st == Game.MENU then Screens.menu(game, frame)
    elseif st == Game.SELECT then Screens.select(game, frame)
    elseif st == Game.FEATS then Screens.feats(game, frame)
    elseif st == Game.CARD then Screens.card(game, frame)
    elseif st == Game.PLAY then
        View.draw(game, frame)
        fx:draw(game.air.plane)
        Hud.draw(game, frame)
    elseif st == Game.DEATH then
        Screens.death(game, frame)
        fx:draw(game.air.plane)
    elseif st == Game.WARP then Screens.warp(game, frame, wreck)
    elseif st == Game.DONE then Screens.done(game, frame)
    elseif st == Game.OVER then Screens.results(game, frame)
    elseif st == Game.INITIALS then Screens.initials(game, frame)
    end
    gfx.setDrawOffset(0, 0)
    pd.display.setInverted(fx.flash > 0)
end

local held = { crank = 0, a = false, b = false }

function pd.update()
    frame = frame + 1
    Hud.textItems = 0
    local input = readInput()
    if game.state == Game.TITLE or game.state == Game.MENU then
        game.today = today()                               -- the menu and the daily start read today
    end
    if game.state == Game.TITLE then
        handle({}, demo)
        demo:tick(demoBot:input(demo))
    end
    if fx.hold > 0 then
        fx.hold = fx.hold - 1
        -- a turn or a press made during the freeze still counts after it
        held.crank = held.crank + input.crank
        held.a, held.b = held.a or input.a, held.b or input.b
    else
        input.crank = input.crank + held.crank
        input.a, input.b = input.a or held.a, input.b or held.b
        held.crank, held.a, held.b = 0, false, false
        handle(game:tick(input), game)
    end
    fx:update()
    drawFrame()
    if dirty then
        save()
        dirty = false
    end
end

handle({ { kind = "state", state = Game.TITLE } }, game)
