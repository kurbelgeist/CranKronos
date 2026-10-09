-- Feats: fourteen persisted things worth doing (SKILL.md 9b: >= 12), each
-- mapped to an id in the Playdate Achievements standard ("crankronos.<id>").
-- A feat unlocks once and forever. The feats screen is an icon grid with one
-- caption line (SKILL 9c), so `icon` names the art and `desc` is that line.

Feats = {}
Feats.__index = Feats

Feats.LIST = {
    { id = "first_blood", icon = "biplane",   name = "First Blood",    desc = "Shoot down a fighter" },
    { id = "formation",   icon = "mono",      name = "Clean Sweep",    desc = "Down a whole formation" },
    { id = "ladder",      icon = "para",      name = "Full Ladder",    desc = "Five parachutists in one era" },
    { id = "flagship",    icon = "blimp",     name = "Flagship Down",  desc = "Down a flagship" },
    { id = "ram",         icon = "bomber",    name = "Kamikaze",       desc = "Ram a flagship" },
    { id = "warp",        icon = "heli",      name = "Time Slip",      desc = "Warp to the next era" },
    { id = "y2001",       icon = "ufo",       name = "2001",           desc = "Reach the last era" },
    { id = "loop",        icon = "mother",    name = "Full Circle",    desc = "Warp back to 1910" },
    { id = "missiles",    icon = "missile",   name = "Flak",           desc = "Shoot down 10 missiles in a run" },
    { id = "clean_era",   icon = "player",    name = "Untouched",      desc = "Clear an era without a loss" },
    { id = "k100",        icon = "jet",       name = "Hundred Grand",  desc = "Score 100,000" },
    { id = "k500",        icon = "bigjet",    name = "Time Ace",       desc = "Score 500,000" },
    { id = "gold",        icon = "twinrotor", name = "Gold Wings",     desc = "A sortie gold medal" },
    { id = "daily",       icon = "burst",     name = "Morning Flight", desc = "Clear a daily sortie" },
}

function Feats.achievementId(id)
    return "crankronos." .. id
end

function Feats.new(unlocked)
    return setmetatable({ unlocked = unlocked or {}, fresh = {} }, Feats)
end

function Feats:has(id) return self.unlocked[id] == true end

function Feats:count()
    local n = 0
    for _, f in ipairs(Feats.LIST) do if self.unlocked[f.id] then n = n + 1 end end
    return n
end

function Feats:_earn(game, id, cond)
    if cond and not self.unlocked[id] and game.mode ~= "demo" then
        self.unlocked[id] = true
        self.fresh[#self.fresh + 1] = id
        game:_emit("feat", { id = id })
    end
end

--- Per-event feats, called by the controller with each event it handles.
function Feats:onEvent(game, e)
    local k = e.kind
    if k == "kill" then
        self:_earn(game, "first_blood", true)
    elseif k == "formation" then
        self:_earn(game, "formation", true)
    elseif k == "para" then
        self:_earn(game, "ladder", (game.stageParas or 0) >= 5)
    elseif k == "boss_down" then
        self:_earn(game, "flagship", true)
        self:_earn(game, "ram", e.rammed == true)
    elseif k == "shot_down" then
        self:_earn(game, "missiles", e.what == "missile" and (game.run.missiles or 0) >= 10)
    elseif k == "warp" then
        self:_earn(game, "warp", true)
        self:_earn(game, "clean_era", (game.stageDeaths or 0) == 0)
        self:_earn(game, "y2001", e.to == 5)
        self:_earn(game, "loop", e.to == 1)
    end
end

function Feats:check(game, when)
    if game.mode == nil or game.mode == "demo" then return end
    if when == "tick" then
        self:_earn(game, "k100", (game.score or 0) >= 100000)
        self:_earn(game, "k500", (game.score or 0) >= 500000)
    elseif when == "medal" then
        self:_earn(game, "gold", game.medal == "gold")
    elseif when == "over" then
        self:_earn(game, "daily", game.mode == "daily" and game.won == true)
    end
end
