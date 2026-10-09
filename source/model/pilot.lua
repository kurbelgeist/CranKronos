-- The autopilot: drives the attract title and the probes. Plain Lua. It only
-- reads what a player can see (the airspace near the plane) and answers with
-- the same input table the device builds, so it plays the real Game:tick.
--
-- Skills differ in reaction (how often it re-picks), aim noise, how fast it
-- can turn the crank, and whether it dodges.

Pilot = {}
Pilot.__index = Pilot

Pilot.SKILLS = {
    novice = { every = 14, noise = 22, crank = 12, dodge = 0,  paras = false },
    pro    = { every = 8,  noise = 9,  crank = 20, dodge = 50, paras = true },
    expert = { every = 4,  noise = 3,  crank = 30, dodge = 80, paras = true },
}

function Pilot.new(skill, rng)
    local self = setmetatable({}, Pilot)
    self.skill = Pilot.SKILLS[skill or "pro"]
    self.name = skill or "pro"
    self.rng = rng or Rng.new(99)
    self.frame = 0
    self.aim = 0
    self.fireOk = false
    return self
end

local function lead(p, t)
    -- time for a shot to arrive, then where the target will be
    local d = math.sqrt((t.x - p.x) ^ 2 + (t.y - p.y) ^ 2)
    local tt = d / (Const.SHOT_SPEED + Const.SPEED)
    local vx = math.sin(math.rad(t.h or 0)) * (t.v or 0)
    local vy = -math.cos(math.rad(t.h or 0)) * (t.v or 0)
    return t.x + vx * tt, t.y + vy * tt, d
end

function Pilot:_decide(air)
    local p = air.plane
    local sk = self.skill
    -- 1. dodge: the nearest hostile that is closing inside the dodge radius
    if sk.dodge > 0 then
        local worst, wd = nil, sk.dodge * sk.dodge
        for _, h in ipairs(air.hostile) do
            local d2 = Air.dist2(h, p)
            if d2 < wd then
                local toMe = Air.bearing(h.x, h.y, p.x, p.y)
                if math.abs(Air.delta(h.h, toMe)) < 40 then worst, wd = h, d2 end
            end
        end
        if worst and worst.shootable and sk.dodge >= 80 then
            -- the arcade counter: turn into a missile and shoot it
            local tx, ty = lead(p, worst)
            self.aim = Air.bearing(p.x, p.y, tx, ty)
            self.fireOk = true
            return
        end
        if worst then
            -- turn across its path, away from its side
            local side = Air.delta(worst.h, Air.bearing(worst.x, worst.y, p.x, p.y)) >= 0 and 1 or -1
            self.aim = Air.wrap(worst.h + side * 90)
            self.fireOk = worst.shootable == true
            return
        end
    end
    -- 2. a parachutist close by (the pro and the expert go for the ladder)
    local target, best = nil, 1e12
    if sk.paras then
        for _, q in ipairs(air.paras) do
            local d2 = Air.dist2(q, p)
            if d2 < 160 * 160 and d2 < best then target, best = q, d2 end
        end
        if target then
            self.aim = Air.bearing(p.x, p.y, target.x, target.y)
            self.fireOk = false
            return
        end
    end
    -- 3. the flagship, else the nearest foe, else a shootable missile
    if air.boss then target = air.boss end
    if not target then
        for _, f in ipairs(air.foes) do
            local d2 = Air.dist2(f, p)
            if d2 < best then target, best = f, d2 end
        end
    end
    if not target then
        for _, h in ipairs(air.hostile) do
            if h.shootable then
                local d2 = Air.dist2(h, p)
                if d2 < best then target, best = h, d2 end
            end
        end
    end
    if target then
        local tx, ty, d = lead(p, target)
        self.aim = Air.wrap(Air.bearing(p.x, p.y, tx, ty) + (self.rng:next() - 0.5) * 2 * sk.noise)
        self.fireOk = d < 260
    else
        self.fireOk = false
    end
end

--- The input for this frame.
function Pilot:input(game)
    local inp = { crank = 0, docked = false }
    if game.state ~= Game.PLAY and game.state ~= Game.CARD then return inp end
    local air = game.air
    self.frame = self.frame + 1
    if self.frame % self.skill.every == 0 then self:_decide(air) end
    local d = Air.delta(air.plane.want, self.aim)
    local c = self.skill.crank
    inp.crank = math.max(-c, math.min(c, d))
    local off = math.abs(Air.delta(air.plane.h, self.aim))
    inp.aHeld = self.fireOk and off < 14
    return inp
end
