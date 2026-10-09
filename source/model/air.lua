-- The airspace: the plane, every other thing in the sky, and what hits what.
-- Plain Lua (house rule): no `playdate`. World coordinates throughout; the
-- plane flies through them and ui/view.lua alone turns them into pixels.
--
-- Headings are degrees, 0 = up the screen, clockwise. A thing at heading h
-- moving at v px/s has velocity (sin h * v, -cos h * v).

Air = {}
Air.__index = Air

local DT <const> = 1 / Const.FPS
local rad, sin, cos, atan, sqrt = math.rad, math.sin, math.cos, math.atan, math.sqrt

function Air.wrap(a)
    a = a % 360
    if a < 0 then a = a + 360 end
    return a
end

--- Signed shortest turn from heading a to heading b, in (-180, 180].
function Air.delta(a, b)
    local d = (b - a) % 360
    if d > 180 then d = d - 360 end
    return d
end

--- Heading from (x0, y0) toward (x1, y1).
function Air.bearing(x0, y0, x1, y1)
    return Air.wrap(math.deg(atan(x1 - x0, -(y1 - y0))))
end

local function dist2(a, b) local dx, dy = a.x - b.x, a.y - b.y; return dx * dx + dy * dy end
Air.dist2 = dist2

local function steer(obj, want, rate)
    local d = Air.delta(obj.h, want)
    local step = rate * DT
    if d > step then d = step elseif d < -step then d = -step end
    obj.h = Air.wrap(obj.h + d)
end

local function move(obj)
    obj.x = obj.x + sin(rad(obj.h)) * obj.v * DT
    obj.y = obj.y - cos(rad(obj.h)) * obj.v * DT
end

-- ------------------------------------------------------------ construction

--- tune = { speed, fire } multipliers from the difficulty and the loop.
function Air.new(eraIndex, rng, tune)
    local self = setmetatable({}, Air)
    self.era = Const.ERAS[eraIndex]
    self.rng = rng
    self.tune = tune or { speed = 1, fire = 1 }
    self.plane = { x = 0, y = 0, h = 0, want = 0, v = Const.SPEED, cool = 0, invuln = 0 }
    self.shots = {}         -- the player's
    self.foes = {}          -- fighters, mid bombers
    self.hostile = {}       -- enemy bullets, bombs, missiles, boomerangs
    self.paras = {}
    self.boss = nil
    self.formations = {}    -- id -> { alive, total, broken }
    self.nextFormation = 1
    return self
end

-- ------------------------------------------------------------ spawning (the director calls these)

--- A point on the spawn ring, `ang` degrees from the plane's heading
--- (0 = dead ahead, so things come at you rather than chase you).
function Air:ringPoint(ang, r)
    local p = self.plane
    local h = rad(Air.wrap(p.h + ang))
    r = r or Const.SPAWN_R
    return p.x + sin(h) * r, p.y - cos(h) * r
end

function Air:spawnFighter(ang, opts)
    local f = self.era.fighter
    local x, y = self:ringPoint(ang)
    local foe = {
        kind = "fighter", x = x, y = y, v = f.speed * self.tune.speed, turn = f.turn,
        h = Air.bearing(x, y, self.plane.x, self.plane.y), hp = 1,
        cool = f.fire / self.tune.fire * (0.6 + 0.8 * self.rng:next()),
        jink = 0, bombed = false,
        -- fighters swoop past rather than ram: each aims a little to one side
        side = (self.rng:next() < 0.5 and -1 or 1) * (22 + 14 * self.rng:next()),
    }
    if opts then for k, v in pairs(opts) do foe[k] = v end end
    self.foes[#self.foes + 1] = foe
    return foe
end

--- A V of FORMATION_N flying straight across your path. Shoot all of them
--- for the formation bonus [P-MAN].
function Air:spawnFormation(ang)
    local id = self.nextFormation
    self.nextFormation = id + 1
    local x, y = self:ringPoint(ang, Const.SPAWN_R + 30)
    -- cross the plane's path: aim at a point beside it, not at it
    local side = self.rng:next() < 0.5 and -1 or 1
    local h = Air.wrap(Air.bearing(x, y, self.plane.x, self.plane.y) + side * 18)
    local n = Const.FORMATION_N
    self.formations[id] = { alive = n, total = n, broken = false }
    for i = 1, n do
        local rank = (i - 1) // 2 + (i > 1 and 1 or 0)              -- 0, 1, 1, 2, 2
        local lr = (i == 1) and 0 or (i % 2 == 0 and -1 or 1)
        local back, wide = rank * 20, rank * 20 * lr
        local fx = x - sin(rad(h)) * back + cos(rad(h)) * wide
        local fy = y + cos(rad(h)) * back + sin(rad(h)) * wide
        self.foes[#self.foes + 1] = {
            kind = "fighter", x = fx, y = fy, v = self.era.fighter.speed * self.tune.speed * 1.1, turn = 0,
            h = h, hp = 1, cool = 99, formation = id, jink = 0,
        }
    end
    return id
end

function Air:spawnMidBomber(ang)
    local x, y = self:ringPoint(ang, Const.SPAWN_R + 20)
    self.foes[#self.foes + 1] = {
        kind = "midbomber", x = x, y = y, v = 34 * self.tune.speed, turn = 0,
        h = Air.wrap(Air.bearing(x, y, self.plane.x, self.plane.y) + 25), hp = Const.MIDBOMBER_HITS,
        cool = 1.5, jink = 0,
    }
end

function Air:spawnMissile(ang)
    local x, y = self:ringPoint(ang)
    self.launched = (self.launched or 0) + 1
    self.hostile[#self.hostile + 1] = {
        kind = "missile", x = x, y = y, v = Const.MISSILE_SPEED * self.tune.speed,
        h = Air.bearing(x, y, self.plane.x, self.plane.y), life = Const.MISSILE_LIFE, shootable = true,
    }
end

function Air:spawnPara()
    local ang = (self.rng:next() - 0.5) * 140
    local x, y = self:ringPoint(ang, Const.SPAWN_R - 30)
    self.paras[#self.paras + 1] = { x = x, y = y, h = self.rng:next(0, 359), v = Const.PARA_SPEED }
end

--- The flagship crosses horizontally across the view [S-AH][S-RM], from
--- the side the plane is not flying toward, at a height near the plane's.
function Air:spawnBoss()
    local p = self.plane
    local fromLeft = sin(rad(p.h)) > 0 and true or (sin(rad(p.h)) == 0 and self.rng:next() < 0.5)
    local dir = fromLeft and 90 or 270
    local x = p.x + (fromLeft and -1 or 1) * (Const.SPAWN_R + 60)
    local y = p.y + (self.rng:next() - 0.5) * 90
    self.boss = { kind = "boss", x = x, y = y, h = dir, v = Const.BOSS_SPEED, hits = 0, cool = 2.0, passes = 1 }
    return self.boss
end

-- ------------------------------------------------------------ the plane

--- Turn toward the wanted heading at the capped rate, fly, cool the gun.
function Air:flyPlane(want)
    local p = self.plane
    p.want = Air.wrap(want)
    steer(p, p.want, Const.TURN_RATE)
    move(p)
    p.cool = math.max(0, p.cool - DT)
    p.invuln = math.max(0, p.invuln - DT)
end

--- Fire along the nose if the gun is cool and a shot is free. Returns the shot.
function Air:fire()
    local p = self.plane
    if p.cool > 0 or #self.shots >= Const.SHOT_MAX then return nil end
    p.cool = Const.SHOT_EVERY
    local s = { x = p.x + sin(rad(p.h)) * 18, y = p.y - cos(rad(p.h)) * 18, h = p.h,
                v = Const.SHOT_SPEED + p.v, life = Const.SHOT_LIFE }
    self.shots[#self.shots + 1] = s
    return s
end

-- ------------------------------------------------------------ the world's step

local function enemyShot(self, from, h, kind)
    local s = { kind = kind or "bullet", x = from.x, y = from.y, h = h, v = Const.BULLET_SPEED * self.tune.speed,
                life = Const.BULLET_LIFE, shootable = false }
    if kind == "bomb" then s.v, s.life, s.shootable = Const.BOMB_SPEED, Const.BOMB_LIFE, true end
    if kind == "boomerang" then s.v, s.life, s.spin, s.shootable = 90, 3.2, 70, true end
    self.hostile[#self.hostile + 1] = s
    return s
end

--- Advance everything one frame. `emit(kind, data)` reports what happened;
--- the controller turns those into score, the gauge and feedback.
function Air:step(emit)
    local p = self.plane
    local era = self.era
    -- player shots
    for i = #self.shots, 1, -1 do
        local s = self.shots[i]
        s.px, s.py = s.x, s.y                -- the swept test reads the whole path
        move(s)
        s.life = s.life - DT
        if s.life <= 0 then table.remove(self.shots, i) end
    end
    -- fighters and mid bombers
    for i = #self.foes, 1, -1 do
        local f = self.foes[i]
        local toPlane = Air.bearing(f.x, f.y, p.x, p.y)
        local d2 = dist2(f, p)
        if f.kind == "fighter" and f.turn > 0 then
            -- close in from range; inside 150 px aim beside the plane; inside
            -- 60 px hold the line and pass (a swoop, not a ram)
            if d2 > 60 * 60 then
                steer(f, Air.wrap(toPlane + (d2 < 150 * 150 and f.side or 0)), f.turn)
            end
        elseif f.kind == "fighter" and era.jinks and not f.formation then
            -- 2001: UFOs hold a line, then snap to a new angle of attack [P-MAN]
            f.jink = f.jink - DT
            if f.jink <= 0 then
                f.jink = 0.8 + self.rng:next() * 1.2
                f.h = Air.wrap(toPlane + (self.rng:next() - 0.5) * 120)
            end
        end
        move(f)
        d2 = dist2(f, p)
        f.cool = f.cool - DT
        if f.cool <= 0 and d2 < Const.FIRE_RANGE * Const.FIRE_RANGE then
            local cad = (f.kind == "midbomber" and 2.2 or era.fighter.fire)
            f.cool = cad / self.tune.fire * (0.7 + 0.6 * self.rng:next())
            local kind = (era.boomerang and self.rng:next() < 0.35) and "boomerang" or "bullet"
            emit("enemy_fire", { x = f.x, y = f.y })
            enemyShot(self, f, toPlane, kind)
        end
        -- 1910: grenades when close [P-MAN]
        if era.bombs and f.kind == "fighter" and not f.bombed and d2 < Const.BOMB_RANGE * Const.BOMB_RANGE then
            f.bombed = true
            enemyShot(self, f, f.h, "bomb")
        end
        if d2 > Const.DESPAWN_R * Const.DESPAWN_R then
            if f.formation and self.formations[f.formation] then self.formations[f.formation].broken = true end
            table.remove(self.foes, i)
        end
    end
    -- hostile projectiles
    for i = #self.hostile, 1, -1 do
        local s = self.hostile[i]
        if s.kind == "missile" then steer(s, Air.bearing(s.x, s.y, p.x, p.y), Const.MISSILE_TURN) end
        if s.spin then s.h = Air.wrap(s.h + s.spin * DT) end
        move(s)
        s.life = s.life - DT
        if s.life <= 0 or dist2(s, p) > Const.DESPAWN_R * Const.DESPAWN_R then table.remove(self.hostile, i) end
    end
    -- parachutists drift
    for i = #self.paras, 1, -1 do
        local q = self.paras[i]
        move(q)
        if dist2(q, p) > Const.DESPAWN_R * Const.DESPAWN_R then
            table.remove(self.paras, i)
            emit("para_lost", {})
        end
    end
    -- the flagship crosses, turns back for another pass if it leaves
    local b = self.boss
    if b then
        move(b)
        b.cool = b.cool - DT
        local dx = b.x - p.x
        if b.cool <= 0 and math.abs(dx) < 220 then
            b.cool = Const.BOSS_FIRE / self.tune.fire
            enemyShot(self, b, Air.bearing(b.x, b.y, p.x, p.y), "bullet")
            emit("enemy_fire", { x = b.x, y = b.y, boss = true })
        end
        if (b.h == 90 and dx > Const.SPAWN_R + 80) or (b.h == 270 and dx < -(Const.SPAWN_R + 80)) then
            b.h = (b.h == 90) and 270 or 90
            b.y = p.y + (self.rng:next() - 0.5) * 90
            b.passes = b.passes + 1
            emit("boss_pass", { passes = b.passes })
        end
    end
    self:_collide(emit)
end

-- ------------------------------------------------------------ collisions

--- Squared distance from point t to the shot's path this frame (prev -> now).
--- A shot travels ~14 px a frame, more than a missile's radius: testing only
--- the end point lets it tunnel straight through (the probe found this).
local function sweep2(s, t)
    local ax, ay = s.px or s.x, s.py or s.y
    local dx, dy = s.x - ax, s.y - ay
    local L = dx * dx + dy * dy
    local u = 0
    if L > 0 then u = math.max(0, math.min(1, ((t.x - ax) * dx + (t.y - ay) * dy) / L)) end
    local qx, qy = ax + u * dx - t.x, ay + u * dy - t.y
    return qx * qx + qy * qy
end
Air.sweep2 = sweep2

function Air:_collide(emit)
    local p = self.plane
    local rf2 = (Const.R_FIGHTER + 3) ^ 2
    -- player shots against foes, the flagship, and shootable projectiles
    for i = #self.shots, 1, -1 do
        local s = self.shots[i]
        local hit = false
        for j = #self.foes, 1, -1 do
            local f = self.foes[j]
            local r2 = f.kind == "midbomber" and (Const.R_FIGHTER * 2) ^ 2 or rf2
            if sweep2(s, f) < r2 then
                hit = true
                f.hp = f.hp - 1
                if f.hp <= 0 then
                    table.remove(self.foes, j)
                    self:_killed(f, emit)
                else
                    emit("foe_hit", { x = f.x, y = f.y, hp = f.hp })
                end
                break
            end
        end
        if not hit and self.boss and sweep2(s, self.boss) < Const.R_BOSS ^ 2 then
            hit = true
            self.boss.hits = self.boss.hits + 1
            emit("boss_hit", { hits = self.boss.hits, x = s.x, y = s.y })
            if self.boss.hits >= Const.BOSS_HITS then
                local b = self.boss
                self.boss = nil
                emit("boss_down", { x = b.x, y = b.y })
            end
        end
        if not hit then
            for j = #self.hostile, 1, -1 do
                local h = self.hostile[j]
                if h.shootable and sweep2(s, h) < 10 * 10 then
                    hit = true
                    table.remove(self.hostile, j)
                    emit("shot_down", { what = h.kind, x = h.x, y = h.y, pts = Const.PTS.shot })
                    break
                end
            end
        end
        if hit then table.remove(self.shots, i) end
    end
    -- parachutists: fly into them
    for i = #self.paras, 1, -1 do
        if dist2(self.paras[i], p) < (Const.R_PARA + Const.R_PLAYER) ^ 2 then
            local q = table.remove(self.paras, i)
            emit("para", { x = q.x, y = q.y })
        end
    end
    if p.invuln > 0 or self.dead then return end
    -- the plane against hostiles and foes (ramming a fighter counts as a kill [S-AH])
    local rp = Const.R_PLAYER
    for j = #self.hostile, 1, -1 do
        local h = self.hostile[j]
        local r = (h.kind == "missile" or h.kind == "boomerang") and 6 or 4
        if dist2(h, p) < (rp + r) ^ 2 then
            table.remove(self.hostile, j)
            self.dead = true
            emit("death", { by = h.kind })
            return
        end
    end
    for j = #self.foes, 1, -1 do
        local f = self.foes[j]
        local r = f.kind == "midbomber" and 2 * Const.R_FIGHTER or Const.R_FIGHTER
        if dist2(f, p) < (rp + r) ^ 2 then
            table.remove(self.foes, j)
            self:_killed(f, emit, true)
            self.dead = true
            emit("death", { by = "ram" })
            return
        end
    end
    -- ramming the flagship clears the stage, and costs the plane [S-AH]
    if self.boss and dist2(self.boss, p) < (Const.R_BOSS + rp) ^ 2 then
        local b = self.boss
        self.boss = nil
        emit("boss_down", { x = b.x, y = b.y, rammed = true })
        self.dead = true
        emit("death", { by = "boss" })
    end
end

function Air:_killed(f, emit, rammed)
    if f.kind == "midbomber" then
        emit("kill", { what = "midbomber", x = f.x, y = f.y, pts = Const.PTS.midbomber, rammed = rammed })
        return
    end
    emit("kill", { what = "fighter", x = f.x, y = f.y, pts = Const.PTS.fighter, rammed = rammed,
                   formation = f.formation })
    local id = f.formation
    if id and self.formations[id] then
        local fm = self.formations[id]
        fm.alive = fm.alive - 1
        if fm.alive == 0 and not fm.broken then
            emit("formation", { x = f.x, y = f.y, pts = Const.PTS.formation })
        end
    end
end

--- After a death: clear the sky near the plane so the next one gets a breath.
function Air:clearNear(r)
    local p = self.plane
    local r2 = r * r
    for i = #self.foes, 1, -1 do
        local f = self.foes[i]
        if dist2(f, p) < r2 then
            if f.formation and self.formations[f.formation] then self.formations[f.formation].broken = true end
            table.remove(self.foes, i)
        end
    end
    for i = #self.hostile, 1, -1 do
        -- every homing missile goes, wherever it is: it would come straight back
        if self.hostile[i].kind == "missile" or dist2(self.hostile[i], p) < r2 then table.remove(self.hostile, i) end
    end
end

function Air:countFighters()
    local n = 0
    for _, f in ipairs(self.foes) do if f.kind == "fighter" and not f.formation then n = n + 1 end end
    return n
end
