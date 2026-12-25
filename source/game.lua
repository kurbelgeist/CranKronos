-- The controller. Deliberately free of the `playdate` global (house rule):
-- `Game:tick(input)` takes a plain input table and returns a list of events,
-- so the whole rules engine runs under stock `lua` with no stub.
--
-- input  = { crank = <degrees this frame>, docked = <bool>,
--            up/down/left/right = <held>, upEdge/downEdge/leftEdge/rightEdge = <pressed>,
--            a/b = <pressed>, aHeld/bHeld = <held> }
-- events = { {kind = "kill", what = "fighter", pts = 100, ...}, ... }
--
-- Flow: TITLE -> MENU -> (SELECT for sorties | FEATS) -> CARD -> PLAY.
-- PLAY: kill 56 and the gauge fills, the flagship crosses; down it and WARP
-- to the next era (2001 loops to 1910, harder). A death goes DEATH -> PLAY
-- (or OVER). OVER plays the results beats, then INITIALS if the score
-- qualifies. A sortie ends at its goal (DONE) or its clock / last plane (OVER).

Game = {}
Game.__index = Game

Game.TITLE, Game.MENU, Game.SELECT, Game.FEATS = "title", "menu", "select", "feats"
Game.CARD, Game.PLAY, Game.DEATH, Game.WARP = "card", "play", "death", "warp"
Game.DONE, Game.OVER, Game.INITIALS = "done", "over", "initials"

Game.ALPHABET = "ABCDEFGHIJKLMNOPQRSTUVWXYZ. "
Game.MENU_ITEMS = { "arcade", "sorties", "daily", "feats" }
Game.RESULTS_S = 2.6                       -- the four results beats (SKILL 9a: >= 3 beats, >= 1.5 s)
Game.DONE_S = 2.0

local DT <const> = 1 / Const.FPS

function Game.new(seed, store)
    local self = setmetatable({}, Game)
    self.seed = seed or 1
    self.rng = Rng.new(self.seed)
    self.store = Progress.normalise(store or {})
    self.feats = Feats.new(self.store.feats)
    self.state = Game.TITLE
    self.menuSel, self.diffSel, self.selIndex = 1, 2, 1
    self.menuAcc = 0
    self.events = {}
    self.t, self.stateT = 0, 0
    self.today = 0
    return self
end

function Game:_emit(kind, data)
    local e = data or {}
    e.kind = kind
    self.events[#self.events + 1] = e
    return e
end

function Game:_to(state)
    self.state, self.stateT = state, 0
    self:_emit("state", { state = state })
end

-- ------------------------------------------------------------ runs

--- mode: "arcade" | "sortie" | "daily" | "demo". index: the sortie.
--- variant: "ace" (one life, no edge arrows; unlocked by reaching 2001).
function Game:start(mode, diffIndex, index, day, variant)
    self.mode = mode
    self.diffIndex = diffIndex or 2
    self.diff = Const.DIFFS[self.diffIndex]
    self.variant = variant
    self.score = 0
    self.lives = self.diff.lives
    if variant == "ace" then self.lives = 1 end
    self.zen = self.diff.id == "zen"
    self.extendIdx = 1
    self.loop = 0
    self.eraIndex = 1
    self.run = { kills = 0, paras = 0, formations = 0, bosses = 0, warps = 0, missiles = 0, deaths = 0,
                 reached = 1, secs = 0 }
    self.won = false
    self.pendingWarp, self.medal = false, nil
    self.def = nil
    if mode == "sortie" or mode == "daily" then
        local pool = mode == "daily" and Sorties.daily or Sorties.list
        if mode == "daily" then
            self.day = day or self.today            -- the run keeps its date past midnight
            index = ((day or 0) % math.max(1, #pool)) + 1
            self.rng = Rng.new(day or self.seed)
            self.diffIndex, self.diff = 2, Const.DIFFS[2]
            self.zen = false
        end
        self.def = pool[index or 1]
        self.sortieIndex = index or 1
        self.eraIndex = self.def.era
        self.lives = self.def.lives
        self.clock = self.def.time
    end
    self:_loadEra()
    self:_to(Game.CARD)
end

function Game:_loadEra()
    local tune = Director.tune(self.diff, self.loop)
    self.air = Air.new(self.eraIndex, self.rng, tune)
    local script = self.def and self.def.script or nil
    if self.def and self.def.goal == "flagship" then
        script = script or {}
    end
    self.director = Director.new(self.air, self.rng, { loop = self.loop, script = script,
                                                       goal = self.def and self.def.goal })
    self.stageKills = 0
    self.stageParas = 0
    self.stageDeaths = 0
    self.stageFormations = 0
    self.bossCalled = false
    if self.def and self.def.goal == "flagship" then
        -- n more kills, then the flagship: the gauge starts part-full
        self.stageKills = Const.KILLS_PER_STAGE - self.def.n
    end
    if self.def and self.def.goal == "survive" then self.director.bossOn = false end
end

function Game:era() return Const.ERAS[self.eraIndex] end

function Game:_addScore(pts)
    if pts <= 0 then return end
    self.score = self.score + pts
    while not self.zen and Const.EXTENDS[self.extendIdx] and self.score >= Const.EXTENDS[self.extendIdx] do
        self.extendIdx = self.extendIdx + 1
        if self.lives > 0 and self.variant ~= "ace" then
            self.lives = self.lives + 1
            self:_emit("extend", { lives = self.lives })
        end
    end
end

-- ------------------------------------------------------------ input helpers

--- The heading the player asks for: the crank adds to it. Docked, left and
--- right TURN the plane while held (relative steering). The cabinet's
--- absolute 8-way stick was tried first and Kai found it unplayable on a
--- d-pad: pressing left while flying right swung the plane a full half turn.
function Game:_want(input)
    local p = self.air.plane
    local want = p.want
    if input.docked then
        local dir = (input.right and 1 or 0) - (input.left and 1 or 0)
        if dir ~= 0 then
            local ahead = Air.delta(p.h, want) + dir * Const.DPAD_TURN / Const.FPS
            ahead = math.max(-Const.DPAD_LEAD, math.min(Const.DPAD_LEAD, ahead))
            want = p.h + ahead
        end
    else
        want = want + (input.crank or 0)
    end
    return want
end

function Game:_firing(input)
    if input.aHeld or input.bHeld or input.a or input.b then return true end
    if not input.docked and (input.up or input.down or input.left or input.right) then return true end
    return false
end

--- Crank steps for menus and letters: every whole `deg` of travel is one
--- step, so a fast spin through the alphabet loses nothing.
function Game:_menuStep(input, deg)
    self.menuAcc = self.menuAcc + (input.crank or 0)
    local steps = self.menuAcc >= 0 and math.floor(self.menuAcc / deg) or -math.floor(-self.menuAcc / deg)
    self.menuAcc = self.menuAcc - steps * deg
    return steps
end

-- ------------------------------------------------------------ the tick

function Game:tick(input)
    self.events = {}
    input = input or {}
    self.t = self.t + DT
    self.stateT = self.stateT + DT
    local st = self.state
    if st == Game.TITLE then self:_title(input)
    elseif st == Game.MENU then self:_menu(input)
    elseif st == Game.SELECT then self:_select(input)
    elseif st == Game.FEATS then self:_featsScreen(input)
    elseif st == Game.CARD then self:_card(input)
    elseif st == Game.PLAY then self:_play(input)
    elseif st == Game.DEATH then self:_death(input)
    elseif st == Game.WARP then self:_warp(input)
    elseif st == Game.DONE then self:_done(input)
    elseif st == Game.OVER then self:_over(input)
    elseif st == Game.INITIALS then self:_initials(input)
    end
    if self.mode and self.mode ~= "demo" and (st == Game.PLAY) then self.feats:check(self, "tick") end
    return self.events
end

function Game:_title(input)
    if input.a or input.b then
        self:_to(Game.MENU)
        self.menuAcc = 0
    end
end

function Game:_menu(input)
    local n = #Game.MENU_ITEMS
    local step = self:_menuStep(input, Const.MENU_DEG)
    if input.downEdge then step = 1 elseif input.upEdge then step = -1 end
    if step ~= 0 then
        self.menuSel = (self.menuSel - 1 + step) % n + 1
        self:_emit("select_move", {})
    end
    if Game.MENU_ITEMS[self.menuSel] == "arcade" then
        local nd = #Const.DIFFS + (self.store.unlocks.ace and 1 or 0)
        if input.rightEdge then self.diffSel = math.min(nd, self.diffSel + 1); self:_emit("select_move", {}) end
        if input.leftEdge then self.diffSel = math.max(1, self.diffSel - 1); self:_emit("select_move", {}) end
    end
    if input.b then self:_to(Game.TITLE) return end
    if input.a then
        local item = Game.MENU_ITEMS[self.menuSel]
        if item == "arcade" then
            if self.diffSel > #Const.DIFFS then
                self:start("arcade", 2, nil, nil, "ace")
            else
                self:start("arcade", self.diffSel)
            end
        elseif item == "sorties" then
            self.selIndex = math.min(self.selIndex, Progress.unlocked(self.store, #Sorties.list))
            self:_to(Game.SELECT)
        elseif item == "daily" then
            if #Sorties.daily > 0 then self:start("daily", 2, nil, self.today) end
        elseif item == "feats" then
            self:_to(Game.FEATS)
            self.featSel = 1
        end
    end
end

function Game:_select(input)
    local open = Progress.unlocked(self.store, #Sorties.list)
    local step = self:_menuStep(input, Const.MENU_DEG)
    if input.downEdge or input.rightEdge then step = 1 elseif input.upEdge or input.leftEdge then step = -1 end
    if step ~= 0 then
        local nxt = math.max(1, math.min(open, self.selIndex + step))
        if nxt ~= self.selIndex then self.selIndex = nxt; self:_emit("select_move", {}) end
    end
    if input.b then self:_to(Game.MENU) return end
    if input.a then self:start("sortie", 2, self.selIndex) end
end

function Game:_featsScreen(input)
    local n = #Feats.LIST
    local step = self:_menuStep(input, Const.MENU_DEG)
    if input.rightEdge or input.downEdge then step = 1 elseif input.leftEdge or input.upEdge then step = -1 end
    if step ~= 0 then self.featSel = (self.featSel - 1 + step) % n + 1 end
    if input.a or input.b then self:_to(Game.MENU) end
end

function Game:_card(input)
    -- the plane is already flying behind the card: the crank works at once
    self.air:flyPlane(self:_want(input))
    if self.stateT >= Const.CARD_S or ((input.a or input.b) and self.stateT > 0.3) then
        self:_to(Game.PLAY)
        self:_emit("era", { era = self.eraIndex, year = self:era().year, loop = self.loop })
    end
end

function Game:_play(input)
    local air = self.air
    air:flyPlane(self:_want(input))
    if self:_firing(input) and air:fire() then self:_emit("fire", {}) end
    self.director:step(self.stageKills, air.boss ~= nil)
    if (air.launched or 0) > 0 then
        air.launched = 0
        self:_emit("missile_launch", {})
    end
    air:step(function(kind, data) self:_air(kind, data) end)
    if self.state ~= Game.PLAY then return end
    self.run.secs = self.run.secs + DT
    -- the gauge: 56 kills call the flagship
    if not self.bossCalled and self.director.bossOn and self.stageKills >= Const.KILLS_PER_STAGE then
        self.bossCalled = true
        air:spawnBoss()
        self:_emit("boss_spawn", { era = self.eraIndex })
    end
    if self.def then self:_sortieCheck() end
end

--- What the airspace reported: score, gauge, feats, state changes.
function Game:_air(kind, data)
    if kind == "death" and self.state == Game.WARP then return end
    local e = self:_emit(kind, data)
    if kind == "kill" then
        self:_addScore(data.pts)
        self.run.kills = self.run.kills + 1
        if data.what == "fighter" then
            self.stageKills = math.min(Const.KILLS_PER_STAGE, self.stageKills + 1)
            if self.stageKills % (Const.KILLS_PER_STAGE // Const.GAUGE_ICONS) == 0 then
                self:_emit("gauge", { icons = self.stageKills // (Const.KILLS_PER_STAGE // Const.GAUGE_ICONS) })
            end
        end
    elseif kind == "formation" then
        self:_addScore(data.pts)
        self.run.formations = self.run.formations + 1
        self.stageFormations = self.stageFormations + 1
    elseif kind == "shot_down" then
        self:_addScore(data.pts)
        if data.what == "missile" then self.run.missiles = self.run.missiles + 1 end
    elseif kind == "para" then
        self.stageParas = self.stageParas + 1
        self.run.paras = self.run.paras + 1
        local pts = Const.PARA_PTS[math.min(self.stageParas, #Const.PARA_PTS)]
        e.pts, e.n = pts, self.stageParas
        self:_addScore(pts)
    elseif kind == "boss_down" then
        self:_addScore(Const.PTS.boss)
        e.pts = Const.PTS.boss
        self.run.bosses = self.run.bosses + 1
        if self.def and self.def.goal == "flagship" then
            self.won = true
        end
        if not (self.def) then
            self.pendingWarp = true
        end
    elseif kind == "death" then
        self.run.deaths = self.run.deaths + 1
        self.stageDeaths = self.stageDeaths + 1
        self.deathBy = data.by
    end
    self.feats:onEvent(self, e)
    if kind == "death" then
        self:_to(Game.DEATH)
    elseif kind == "boss_down" and self.pendingWarp and self.state == Game.PLAY and not data.rammed then
        -- (a rammed flagship warps after the respawn: the death comes next)
        self:_startWarp()
    end
end

function Game:_sortieCheck()
    local d = self.def
    local done = false
    if d.goal == "kills" then done = self.run.kills >= d.n
    elseif d.goal == "rescue" then done = self.run.paras >= d.n
    elseif d.goal == "formations" then done = self.run.formations >= d.n
    elseif d.goal == "flagship" then done = self.won
    elseif d.goal == "survive" then done = self.run.secs >= d.n
    end
    if done then
        self.won = true
        self:_finishSortie()
        return
    end
    if d.time > 0 and self.run.secs >= d.time then
        self:_emit("clock_out", {})
        self:_gameOver()
    end
end

function Game:_finishSortie()
    local secs = self.run.secs
    self.medal = Progress.medalFor(self.def, secs)
    if self.mode == "sortie" then
        Progress.recordSortie(self.store, self.sortieIndex, self.medal, secs)
        self.feats:check(self, "medal")
    else
        Progress.recordDaily(self.store, self.day or self.today, self.score)
    end
    self:_emit("sortie_done", { medal = self.medal, secs = secs })
    self:_to(Game.DONE)
end

function Game:_done(input)
    self.air:flyPlane(self.air.plane.want)
    if self.stateT >= Game.DONE_S then self:_gameOver() end
end

function Game:_startWarp()
    self.pendingWarp = false
    self.warpFrom = self.eraIndex
    local to = self.eraIndex % #Const.ERAS + 1
    self.warpTo = to
    self.run.warps = self.run.warps + 1
    local e = self:_emit("warp", { from = self.eraIndex, to = to, year = Const.ERAS[to].year })
    self.feats:onEvent(self, e)                 -- Time Slip, Untouched, 2001, Full Circle
    self:_to(Game.WARP)
end

function Game:_warp(input)
    if self.stateT >= Const.WARP_S then
        if self.warpTo == 1 then self.loop = self.loop + 1 end
        self.eraIndex = self.warpTo
        self.run.reached = math.max(self.run.reached, self.eraIndex + self.loop * #Const.ERAS)
        if self.eraIndex == #Const.ERAS then self.store.unlocks.ace = true end
        local want = self.air.plane.want
        self:_loadEra()
        self.air.plane.want, self.air.plane.h = want, want
        self:_to(Game.PLAY)
        self:_emit("era", { era = self.eraIndex, year = self:era().year, loop = self.loop })
    end
end

function Game:_death(input)
    if self.stateT < Const.DEATH_S then return end
    if self.def and self.won then self:_finishSortie() return end
    if self.zen then
        self:_respawn()
        return
    end
    -- the crash that costs the last plane may have met the goal
    if self.def and self.lives <= 1 then
        self:_sortieCheck()
        if self.state ~= Game.DEATH then return end
    end
    self.lives = self.lives - 1
    if self.lives <= 0 then
        self:_gameOver()
    else
        self:_respawn()
    end
end

function Game:_respawn()
    local air = self.air
    air.dead = false
    air:clearNear(220)
    air.plane.invuln = Const.INVULN_S
    self:_emit("respawn", { lives = self.lives })
    -- a downed flagship by ram still warps after the respawn
    if self.pendingWarp then
        self:_startWarp()
    else
        self:_to(Game.PLAY)
    end
end

function Game:_gameOver()
    if self.mode == "demo" then
        self:start("demo", 2)
        return
    end
    Progress.recordRun(self.store, self.run, self.score)
    if self.mode == "daily" and self.won then
        -- recorded in _finishSortie
    end
    self.feats:check(self, "over")
    self.beat = nil                             -- the results start at their first beat every time
    local key = self:_boardKey()
    self.qualifies = key and Progress.qualifies(self.store, key, self.score) or false
    self:_emit("gameover", { score = self.score, qualifies = self.qualifies })
    self:_to(Game.OVER)
end

function Game:_boardKey()
    if self.mode == "arcade" then
        if self.variant == "ace" then return Progress.boardKey("arcade", "acevariant") end
        if not self.diff.board then return nil end
        return Progress.boardKey("arcade", self.diff.id)
    elseif self.mode == "daily" then
        return Progress.boardKey("daily", tostring(self.day or self.today))
    end
    return nil
end

function Game:_over(input)
    local beat = math.min(4, 1 + math.floor(self.stateT / (Game.RESULTS_S / 4)))
    if beat ~= self.beat then
        self.beat = beat
        self:_emit("beat", { n = beat })
    end
    if self.stateT < 0.6 then return end
    if input.a or input.b or self.stateT >= Game.RESULTS_S + 6 then
        if self.qualifies then
            self.initials = { 1, 1, 1 }
            self.letter = 1
            self:_to(Game.INITIALS)
            self:_emit("initials_start", {})
        else
            self:_to(Game.TITLE)
        end
    end
end

function Game:_name()
    local name = ""
    for i = 1, 3 do
        local k = self.initials[i]
        name = name .. Game.ALPHABET:sub(k, k)
    end
    return name
end

--- Leaving for good: a score still waiting for its initials goes on the board
--- under whatever letters are showing.
function Game:keep()
    if self.qualifies and (self.state == Game.OVER or self.state == Game.INITIALS) then
        if self.state == Game.OVER then self.initials = { 1, 1, 1 } end
        Progress.insert(self.store, self:_boardKey(), self:_name(), self.score)
        self.qualifies = false
    end
end

--- A run still in the air, as plain data for the save: main.lua writes it
--- when the game is left, and Progress.mergePending counts it on the next
--- launch if the run never reached its own game over.
function Game:pending()
    local st = self.state
    if self.mode == nil or self.mode == "demo" then return nil end
    if not (st == Game.CARD or st == Game.PLAY or st == Game.DEATH or st == Game.WARP or st == Game.DONE) then
        return nil
    end
    return { key = self:_boardKey(), score = self.score, run = self.run }
end

function Game:_initials(input)
    local L = #Game.ALPHABET
    local step = self:_menuStep(input, Const.LETTER_DEG)
    if input.upEdge then step = -1 elseif input.downEdge then step = 1 end
    if step ~= 0 then
        self.initials[self.letter] = (self.initials[self.letter] - 1 + step) % L + 1
        self:_emit("letter", {})
    end
    if input.b and self.letter > 1 then self.letter = self.letter - 1 end
    if input.a or input.rightEdge then
        self:_emit("letter_set", {})
        if self.letter < 3 then
            self.letter = self.letter + 1
        else
            local name = self:_name()
            Progress.insert(self.store, self:_boardKey(), name, self.score)
            self.qualifies = false
            self:_emit("initials_done", { name = name })
            self:_to(Game.TITLE)
        end
    end
end

--- The share of the gauge filled, 0..1 (the HUD's seven icons).
function Game:gauge()
    return math.min(1, (self.stageKills or 0) / Const.KILLS_PER_STAGE)
end
