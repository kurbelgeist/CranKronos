-- Deterministic PRNG (Park-Miller minimal standard). The whole game draws
-- from one of these, so a seed reproduces a run exactly: the daily sortie,
-- the probes and the tests all depend on it. Never call math.random in the
-- model.

Rng = {}
Rng.__index = Rng

local M <const> = 2147483647
local A <const> = 48271
local Q <const>, R <const> = M // A, M % A

function Rng.new(seed)
    local s = math.floor(seed or 1) % M
    if s <= 0 then s = s + M - 1 end
    return setmetatable({ s = s }, Rng)
end

--- rng:next() -> [0,1); rng:next(n) -> 1..n; rng:next(a, b) -> a..b
function Rng:next(a, b)
    -- Schrage's method: s * A does not fit the device's 32-bit integers, and
    -- the wrapped product gave another run than the one the probes proved.
    local s = A * (self.s % Q) - R * (self.s // Q)
    if s <= 0 then s = s + M end
    self.s = s
    local f = math.min((s - 1) / (M - 1), 0.9999999)   -- a 32-bit float can round up to 1
    if a == nil then return f end
    if b == nil then a, b = 1, a end
    return a + math.floor(f * (b - a + 1))
end

function Rng:pick(t)
    return t[self:next(#t)]
end

--- The daily seed: days since 2000-01-01 from a {year, month, day} table.
function Rng.dayNumber(y, m, d)
    -- days_from_civil (Howard Hinnant), valid for the proleptic Gregorian calendar
    y = m <= 2 and y - 1 or y
    local era = (y >= 0 and y or y - 399) // 400
    local yoe = y - era * 400
    local doy = (153 * (m + (m > 2 and -3 or 9)) + 2) // 5 + d - 1
    local doe = yoe * 365 + yoe // 4 - yoe // 100 + doy
    return era * 146097 + doe - 730425
end
