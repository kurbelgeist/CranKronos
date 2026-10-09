-- The sortie probe (SKILL 5, puzzle-style proof for authored content): every
-- shipped sortie is flown through the REAL Game:tick by the autopilot.
--   lua probe_sorties.lua [list|daily] [seeds]
-- Asserts: the expert clears every sortie in >= 4 of SEEDS seeds; the pro
-- clears the first era's three; prints the expert's median clear time, which
-- set_pars.py turns into pars (par = ceil(PAR_K x median)).

package.path = "source/?.lua;" .. package.path
for _, f in ipairs({ "constants", "sorties", "model/rng", "model/air", "model/director", "model/progress",
                     "model/feats", "model/pilot", "game" }) do
    dofile("source/" .. f .. ".lua")
end

local which = arg[1] or "list"
local SEEDS = tonumber(arg[2]) or 5
local pool = which == "daily" and Sorties.daily or Sorties.list
local mode = which == "daily" and "daily" or "sortie"
local fails = 0
local function check(label, cond)
    if not cond then fails = fails + 1; print("FAIL " .. label) end
end

local function fly(index, skill, seed)
    local g = Game.new(seed, {})
    if mode == "daily" then
        g:start("daily", 2, nil, index - 1)       -- day index-1 lands on pool entry index
    else
        g:start("sortie", 2, index)
    end
    local bot = Pilot.new(skill, Rng.new(seed * 31 + index))
    for _ = 1, (g.def.time > 0 and g.def.time + 10 or 400) * Const.FPS do
        g:tick(bot:input(g))
        if g.state == Game.DONE or g.state == Game.OVER then break end
    end
    return g.won, g.run.secs, g
end

for i, def in ipairs(pool) do
    local clears, times = 0, {}
    for seed = 1, SEEDS do
        local won, secs = fly(i, "expert", seed)
        if won then clears = clears + 1; times[#times + 1] = secs end
    end
    table.sort(times)
    local median = times[(#times + 1) // 2] or 0
    local pro = 0
    if i <= 3 and which == "list" then
        for seed = 1, SEEDS do if fly(i, "pro", seed) then pro = pro + 1 end end
        check(string.format("pro clears %s", def.name), pro >= 3)
    end
    print(string.format("%2d %-18s %-10s n=%-3d time %3d par %3d | expert %d/%d median %5.1f s%s",
        i, def.name, def.goal, def.n, def.time, def.par, clears, SEEDS, median,
        (i <= 3 and which == "list") and string.format("  pro %d/%d", pro, SEEDS) or ""))
    check(def.name .. ": the expert clears it in most seeds", clears >= math.ceil(SEEDS * 0.8))
    io.stderr:write(string.format("MEDIAN\t%s\t%d\t%.1f\n", which, i, median))
    io.stderr:write(string.format("CLEAR\t%s\t%d\t%d\n", which, i, clears >= math.ceil(SEEDS * 0.8) and 1 or 0))
end
print(fails == 0 and "PROBE PASS" or ("PROBE FAIL (" .. fails .. ")"))
os.exit(fails == 0 and 0 or 1)
