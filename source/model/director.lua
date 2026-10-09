-- The director: what enters the sky next, and how hard it tries. Plain Lua.
--
-- Arcade follows the sourced flow: single fighters and formations until the
-- gauge reaches 56 kills, then the flagship; parachutists one to five per
-- stage; missiles from 1970; a mid bomber in 1940. Past the fifth era the
-- loop count raises every dial, capped (SKILL 7). A sortie can override the
-- dials with its own script (see build_sorties.py).

Director = {}
Director.__index = Director

local DT <const> = 1 / Const.FPS

--- opts = { loop, goal, script = { fighters, formations, missiles, paras, boss, cap } }
--- A rescue sortie drops parachutists on a timer (two in the air at most)
--- instead of at gauge thresholds: the goal must never wait on the gauge.
function Director.new(air, rng, opts)
    opts = opts or {}
    local self = setmetatable({}, Director)
    self.air, self.rng = air, rng
    self.loop = opts.loop or 0
    self.script = opts.script or {}
    local era = air.era
    local s = self.script
    self.cap = (s.cap or Const.MAX_FIGHTERS) + math.min(self.loop, Const.LOOP_CAP)
    self.fighterT = 1.0
    self.formationT = Const.FORMATION_EVERY * 0.6
    self.missileT = Const.MISSILE_EVERY
    self.midT = Const.MIDBOMBER_EVERY * 0.5
    self.useFighters = s.fighters ~= false
    self.useFormations = s.formations ~= false
    self.useMissiles = (s.missiles == nil) and (era.missiles == true) or s.missiles == true
    self.useMid = (s.midBomber == nil) and (era.midBomber == true) or s.midBomber == true
    -- parachutists: 1..5 per stage [P-MAN], dropped at evenly spaced kill counts
    local pmin, pmax = Const.PARA_PER_STAGE[1], Const.PARA_PER_STAGE[2]
    self.paraCount = s.paras or rng:next(pmin, pmax)
    self.paraAt = {}
    for k = 1, self.paraCount do
        self.paraAt[k] = math.floor(Const.KILLS_PER_STAGE * k / (self.paraCount + 1))
    end
    self.parasDropped = 0
    self.bossOn = s.boss ~= false
    if opts.goal == "rescue" then
        self.paraEvery = 7.0
        self.paraT = 2.0
        self.paraCount = 0
    end
    return self
end

--- One frame. kills = the stage's gauge count; bossUp = the flagship is out.
function Director:step(kills, bossUp)
    local air = self.air
    local cap = bossUp and math.max(2, self.cap - 3) or self.cap
    if self.useFighters then
        self.fighterT = self.fighterT - DT
        if self.fighterT <= 0 and air:countFighters() < cap then
            self.fighterT = Const.SPAWN_EVERY * (0.7 + 0.6 * self.rng:next()) / (1 + 0.1 * math.min(self.loop, Const.LOOP_CAP))
            -- mostly from ahead and the flanks, sometimes from behind (a tail-chaser)
            local ang = (self.rng:next() < 0.8) and (self.rng:next() - 0.5) * 200 or 180 + (self.rng:next() - 0.5) * 60
            air:spawnFighter(ang)
        end
    end
    if self.useFormations and not bossUp then
        self.formationT = self.formationT - DT
        if self.formationT <= 0 then
            self.formationT = Const.FORMATION_EVERY * (0.8 + 0.4 * self.rng:next())
            air:spawnFormation((self.rng:next() - 0.5) * 120)
        end
    end
    if self.useMissiles then
        self.missileT = self.missileT - DT
        if self.missileT <= 0 then
            self.missileT = Const.MISSILE_EVERY * (0.8 + 0.4 * self.rng:next()) / (1 + 0.12 * math.min(self.loop, Const.LOOP_CAP))
            air:spawnMissile(self.rng:next(0, 359))
        end
    end
    if self.useMid and not bossUp then
        self.midT = self.midT - DT
        if self.midT <= 0 then
            self.midT = Const.MIDBOMBER_EVERY * (0.8 + 0.4 * self.rng:next())
            air:spawnMidBomber((self.rng:next() - 0.5) * 160)
        end
    end
    if self.paraEvery then
        self.paraT = self.paraT - DT
        if self.paraT <= 0 and #air.paras < 2 then
            self.paraT = self.paraEvery
            air:spawnPara()
        end
    end
    while self.parasDropped < self.paraCount and kills >= self.paraAt[self.parasDropped + 1] do
        self.parasDropped = self.parasDropped + 1
        air:spawnPara()
    end
end

--- The tuning multipliers for a difficulty and a loop count (overtime, capped).
function Director.tune(diff, loop)
    local k = math.min(loop or 0, Const.LOOP_CAP)
    return { speed = diff.speed * (1 + Const.LOOP_SPEED * k), fire = diff.fire * (1 + Const.LOOP_FIRE * k) }
end
