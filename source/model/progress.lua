-- Everything the game remembers between runs, as one plain table, and the
-- pure operations on it (boards, medals, streaks, unlocks). Progress.load and
-- Progress.save are the only functions that touch `playdate`, and only
-- main.lua calls them, so the tests use everything else with no stub.

Progress = {}

local FILE <const> = "crankronos"

function Progress.default()
    return {
        boards = {},          -- "arcade.pilot" -> { {name, score}, ... } best five
        feats = {},           -- id -> true
        medals = {},          -- sortie index -> "bronze" | "silver" | "gold"
        bests = {},           -- sortie index -> best clear time (s)
        daily = { last = -1, streak = 0, best = 0, day = -1, score = 0 },
        totals = { runs = 0, kills = 0, eras = 0, best = 0, paras = 0 },
        unlocks = { ace = false },
        options = { music = true, shake = true },
    }
end

function Progress.normalise(s)
    local d = Progress.default()
    for k, v in pairs(d) do
        if s[k] == nil then s[k] = v end
        if type(v) == "table" and k ~= "boards" and k ~= "feats" and k ~= "medals" and k ~= "bests" then
            for k2, v2 in pairs(v) do
                if s[k][k2] == nil then s[k][k2] = v2 end
            end
        end
    end
    return s
end

function Progress.boardKey(mode, diffId)
    return mode .. "." .. diffId
end

function Progress.board(s, key)
    s.boards[key] = s.boards[key] or {}
    return s.boards[key]
end

function Progress.qualifies(s, key, score)
    if score <= 0 then return false end
    local b = Progress.board(s, key)
    return #b < Const.TABLE_SIZE or score > b[#b].score
end

function Progress.insert(s, key, name, score)
    local b = Progress.board(s, key)
    b[#b + 1] = { name = name, score = score }
    table.sort(b, function(x, y) return x.score > y.score end)
    while #b > Const.TABLE_SIZE do table.remove(b) end
end

--- A sortie medal from the clear time against par: gold at par, silver at
--- 1.5x par, bronze for any clear.
function Progress.medalFor(def, secs)
    if secs <= def.par + 0.1 then return "gold" end
    if secs <= def.par * 1.5 then return "silver" end
    return "bronze"
end

local GRADE = { bronze = 1, silver = 2, gold = 3 }

function Progress.recordSortie(s, index, medal, secs)
    local cur = s.medals[index]
    if not cur or GRADE[medal] > GRADE[cur] then s.medals[index] = medal end
    if not s.bests[index] or secs < s.bests[index] then s.bests[index] = secs end
end

--- Sorties open: every medalled one plus the next.
function Progress.unlocked(s, total)
    local n = 1
    for i = 1, total do
        if s.medals[i] then n = math.max(n, i + 1) end
    end
    return math.min(n, total)
end

function Progress.medalCount(s, which)
    local n = 0
    for _, m in pairs(s.medals) do
        if which == nil or m == which then n = n + 1 end
    end
    return n
end

--- Daily boards are keyed "daily.<day>" and would pile up forever; keep
--- only the last 14 days (today and the 14 before it).
Progress.DAILY_KEEP = 14
function Progress.pruneDaily(s, today)
    for key in pairs(s.boards) do
        local day = tonumber(key:match("^daily%.(%-?%d+)$"))
        if day and day < today - Progress.DAILY_KEEP then s.boards[key] = nil end
    end
end

--- Daily: the streak counts consecutive days with a cleared sortie.
function Progress.recordDaily(s, day, score)
    local d = s.daily
    if d.day == day then
        d.score = math.max(d.score, score)
    else
        d.streak = (d.last == day - 1) and d.streak + 1 or 1
        d.last, d.day, d.score = day, day, score
    end
    d.best = math.max(d.best, score)
end

function Progress.recordRun(s, run, score)
    local t = s.totals
    t.runs = t.runs + 1
    t.kills = t.kills + (run.kills or 0)
    t.eras = t.eras + (run.warps or 0)
    t.paras = t.paras + (run.paras or 0)
    t.best = math.max(t.best, score)
end

--- A run that was left in the air (the game was closed mid-flight): count
--- it now, and put its score on its board under the default initials.
function Progress.mergePending(s)
    local p = s.pending
    s.pending = nil
    if type(p) ~= "table" then return false end
    local score = p.score or 0
    Progress.recordRun(s, p.run or {}, score)
    if p.key and Progress.qualifies(s, p.key, score) then
        Progress.insert(s, p.key, "AAA", score)
    end
    return true
end

--- The rank for a score, and the next rung (nil at the top).
function Progress.rank(score)
    local cur, nxt = Const.RANKS[1], nil
    for i, r in ipairs(Const.RANKS) do
        if score >= r.score then cur, nxt = r, Const.RANKS[i + 1] end
    end
    return cur, nxt
end

-- ------------------------------------------------------------ device only

function Progress.load()
    local d = playdate.datastore.read(FILE)
    local p = Progress.default()
    if type(d) == "table" then
        for k, v in pairs(d) do p[k] = v end
    end
    return Progress.normalise(p)
end

function Progress.save(p)
    playdate.datastore.write(p, FILE)
end
