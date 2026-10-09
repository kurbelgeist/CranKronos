-- The stall probe (SKILL 5): three autopilot skills x seeds of Arcade, through
-- the real Game:tick, capped at MAX_MIN simulated minutes each.
-- Asserts: every run ends (the best bot dies: overtime keeps climbing), skill
-- orders the mean scores, the score never freezes for 60 s while alive, and
-- the expert reaches the first warp in most seeds.
--   cd CranKronos/CranKronos && lua probe_stall.lua [seeds] [max_minutes]

package.path = "source/?.lua;" .. package.path
for _, f in ipairs({ "constants", "sorties", "model/rng", "model/air", "model/director", "model/progress",
                     "model/feats", "model/pilot", "game" }) do
    dofile("source/" .. f .. ".lua")
end

local SEEDS = tonumber(arg[1]) or 5
local MAX_MIN = tonumber(arg[2]) or 30
local fails = 0
local function check(label, cond)
    if not cond then fails = fails + 1; print("FAIL " .. label) end
end

local means = {}
for _, skill in ipairs({ "novice", "pro", "expert" }) do
    local total, warps, ended = 0, 0, 0
    for seed = 1, SEEDS do
        local g = Game.new(seed, {})
        g:start("arcade", 2)
        local bot = Pilot.new(skill, Rng.new(seed * 17))
        local frames, lastScore, lastChange = 0, -1, 0
        local stalled = false
        local maxF = MAX_MIN * 60 * Const.FPS
        while frames < maxF and g.state ~= Game.OVER do
            g:tick(bot:input(g))
            frames = frames + 1
            if g.score ~= lastScore then lastScore, lastChange = g.score, frames end
            if g.state == Game.PLAY and frames - lastChange > 60 * Const.FPS then stalled = true end
        end
        local mins = frames / Const.FPS / 60
        if g.state == Game.OVER then ended = ended + 1 end
        if g.run.warps > 0 then warps = warps + 1 end
        total = total + g.score
        check(skill .. " seed " .. seed .. " never stalls", not stalled)
        print(string.format("%-6s seed %d  score %7d  eras %d (loop %d)  kills %4d  paras %2d  formations %2d  deaths %d  %.1f min%s",
            skill, seed, g.score, g.run.warps, g.loop, g.run.kills, g.run.paras, g.run.formations, g.run.deaths, mins,
            g.state == Game.OVER and "" or "  (CAPPED)"))
    end
    means[skill] = total / SEEDS
    check(skill .. ": every run ends", ended == SEEDS)
    if skill == "expert" then check("expert warps in most seeds", warps * 2 > SEEDS) end
end
print(string.format("means: novice %.0f  pro %.0f  expert %.0f", means.novice, means.pro, means.expert))
check("skill orders the scores", means.novice < means.pro and means.pro < means.expert)
print(fails == 0 and "PROBE PASS" or ("PROBE FAIL (" .. fails .. ")"))
os.exit(fails == 0 and 0 or 1)
