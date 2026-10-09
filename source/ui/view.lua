-- The view: the ONE place world coordinates become pixels (house rule).
-- The plane sits at (Const.CX, Const.CY); everything else is drawn at its
-- offset from the plane. Draw order (SKILL 9: world first, HUD last):
-- sky, far and mid clouds (or 2001's debris), parachutists,
-- foes, the flagship, shots, the dial and the plane, near clouds, effects,
-- edge arrows. The HUD is drawn after all of it by ui/hud.lua.

local gfx <const> = playdate.graphics

View = {}

local W <const>, H <const> = Const.SCREEN_W, Const.SCREEN_H
local CX <const>, CY <const> = Const.CX, Const.CY
local DIAL_R <const> = 30

-- sky patterns (1 = white): white, light dots, dusk, black (stars are drawn)
View.SKY = {
    w = nil,
    l = { 0x7F, 0xFF, 0xF7, 0xFF, 0x7F, 0xFF, 0xF7, 0xFF },
    d = { 0x00, 0x00, 0x88, 0x00, 0x00, 0x00, 0x88, 0x00 },
}
View.ERA_TONE = { "w", "l", "d", "k", "s" }               -- the era skies Kai picked (palette A)

function View.dark(tone) return tone == "d" or tone == "k" or tone == "s" end

function View.fillSky(tone, x, y, w, h)
    if tone == "w" then
        gfx.setColor(gfx.kColorWhite)
        gfx.fillRect(x, y, w, h)
    elseif tone == "k" or tone == "s" then
        gfx.setColor(gfx.kColorBlack)
        gfx.fillRect(x, y, w, h)
    else
        gfx.setPattern(View.SKY[tone])
        gfx.fillRect(x, y, w, h)
    end
    gfx.setColor(gfx.kColorBlack)
end

--- True when a thing of half-size m centred at (sx, sy) touches the screen.
local function onScreen(sx, sy, m)
    m = m or 30
    return sx + m > 0 and sx - m < W and sy + m > 0 and sy - m < H
end
View.onScreen = onScreen

local function hash(a, b, c)
    local h = (a * 73856093) ~ (b * 19349663) ~ ((c or 0) * 83492791)
    return h & 0x7FFFFFFF
end

--- A generated cloud layer with a coverage guarantee: the sky is cut into
--- cells and every cell holds exactly one cloud (near: one in three), so
--- there is never a dead patch (the loop-0 empty-share lesson). `k` is the
--- parallax factor: far clouds slide slower than the plane, near ones faster.
local LAYERS = {
    far  = { k = 0.35, cw = 54,  ch = 46,  every = 1 },
    mid  = { k = 0.7,  cw = 96,  ch = 70,  every = 1 },
    near = { k = 1.4,  cw = 230, ch = 190, every = 3 },
}

function View.cloudLayer(name, px, py, dark, seed)
    local L = LAYERS[name]
    local tbl = Art.cloud[dark and "night" or "day"][name]
    local n = Art.CLOUD_N[name]
    local ox, oy = px * L.k, py * L.k
    local c0, c1 = math.floor((ox - W / 2 - 100) / L.cw), math.floor((ox + W / 2 + 100) / L.cw)
    local r0, r1 = math.floor((oy - H / 2 - 80) / L.ch), math.floor((oy + H / 2 + 80) / L.ch)
    for r = r0, r1 do
        for c = c0, c1 do
            local hv = hash(c, r, seed)
            if hv % L.every == 0 then
                local jx = (hv >> 4) % (L.cw // 2) - L.cw // 4
                local jy = (hv >> 10) % (L.ch // 2) - L.ch // 4
                local sx = CX + (c * L.cw + L.cw // 2 + jx) - ox
                local sy = CY + (r * L.ch + L.ch // 2 + jy) - oy
                local img = tbl:getImage((hv >> 16) % n + 1)
                local iw, ih = img:getSize()
                if sx + iw / 2 > 0 and sx - iw / 2 < W and sy + ih / 2 > 0 and sy - ih / 2 < H then
                    Art.centred(img, sx, sy)
                end
            end
        end
    end
end

--- 2001: debris on two parallax layers and a slow star field.
function View.space(px, py, seed)
    gfx.setColor(gfx.kColorWhite)
    local k, cell = 0.15, 40
    local ox, oy = px * k, py * k
    for r = math.floor((oy - H) / cell), math.floor((oy + H) / cell) do
        for c = math.floor((ox - W) / cell), math.floor((ox + W) / cell) do
            local hv = hash(c, r, 77)
            local sx = CX + c * cell + hv % cell - ox
            local sy = CY + r * cell + (hv >> 8) % cell - oy
            if sx >= 0 and sx < W and sy >= 0 and sy < H then gfx.drawPixel(sx, sy) end
        end
    end
    gfx.setColor(gfx.kColorBlack)
    for _, L in ipairs({ { k = 0.5, cell = 70, big = false }, { k = 0.9, cell = 130, big = true } }) do
        local ox2, oy2 = px * L.k, py * L.k
        for r = math.floor((oy2 - H / 2 - 40) / L.cell), math.floor((oy2 + H / 2 + 40) / L.cell) do
            for c = math.floor((ox2 - W / 2 - 40) / L.cell), math.floor((ox2 + W / 2 + 40) / L.cell) do
                local hv = hash(c, r, seed + (L.big and 5 or 9))
                local sx = CX + c * L.cell + hv % L.cell - ox2
                local sy = CY + r * L.cell + (hv >> 8) % L.cell - oy2
                local idx = L.big and (3 + (hv >> 16) % 3) or (1 + (hv >> 16) % 3)
                if onScreen(sx, sy, 25) then
                    Art.centred(Art.rock:getImage(idx), sx, sy)
                end
            end
        end
    end
end

function View.toScreen(plane, x, y)
    return CX + (x - plane.x), CY + (y - plane.y)
end


--- The heading dial: 24 ticks round the plane, and the wedge where the crank points.
function View.dial(tone, want, x, y, r)
    x, y, r = x or CX, y or CY, r or DIAL_R
    local ink = View.dark(tone) and gfx.kColorWhite or gfx.kColorBlack
    gfx.setColor(ink)
    for k = 0, 23 do
        local a = math.rad(k * 15)
        local L = (k % 6 == 0) and 5 or 2
        gfx.setLineWidth((k % 6 == 0) and 2 or 1)
        gfx.drawLine(x + math.sin(a) * r, y - math.cos(a) * r, x + math.sin(a) * (r + L), y - math.cos(a) * (r + L))
    end
    gfx.setLineWidth(1)
    local a = math.rad(want)
    local tx, ty = x + math.sin(a) * (r - 3), y - math.cos(a) * (r - 3)
    local lx, ly = x + math.sin(a - 0.22) * (r + 11), y - math.cos(a - 0.22) * (r + 11)
    local rx, ry = x + math.sin(a + 0.22) * (r + 11), y - math.cos(a + 0.22) * (r + 11)
    gfx.fillTriangle(tx, ty, lx, ly, rx, ry)
    gfx.setColor(gfx.kColorBlack)
end

--- The whole field for a game in PLAY-like states. `opts.ship` overrides
--- the ship's era (the warp rebuild); `opts.noPlane` hides it (the death).
function View.draw(game, frame, opts)
    opts = opts or {}
    local air = game.air
    local p = air.plane
    local eraI = game.eraIndex
    local tone = View.ERA_TONE[eraI]
    local dark = View.dark(tone)
    View.fillSky(opts.tone or tone, 0, 0, W, H)
    local seed = eraI * 13 + (game.loop or 0)
    if eraI == 5 then
        View.cloudLayer("far", p.x, p.y, true, seed + 7)      -- faint dust lanes
        View.cloudLayer("mid", p.x, p.y, true, seed + 8)      -- grey nebulae
        View.space(p.x, p.y, seed)
    else
        View.cloudLayer("far", p.x, p.y, dark, seed)
        View.cloudLayer("mid", p.x, p.y, dark, seed + 1)
    end
    -- (no calm disc: Kai, 2026-10-09 -- a cut-out round the plane read as a
    -- hole in the clouds; the halo, the stroke and the dial carry the focus)
    -- actors
    for _, q in ipairs(air.paras) do
        local sx, sy = View.toScreen(p, q.x, q.y)
        if onScreen(sx, sy, 15) then Art.centred(Art.para:getImage((frame // 6) % 4 + 1), sx, sy) end
    end
    for _, f in ipairs(air.foes) do
        local sx, sy = View.toScreen(p, f.x, f.y)
        if onScreen(sx, sy, f.kind == "midbomber" and 35 or 19) then
            if f.kind == "midbomber" then
                Art.centred(Art.midbomber:getImage(Art.rot(f.h) + 1), sx, sy)
            else
                Art.centred(Art.foeImage(eraI, f.h, frame // 2), sx, sy)
            end
        end
    end
    if air.boss then
        local b = air.boss
        local sx, sy = View.toScreen(p, b.x, b.y)
        if onScreen(sx, sy, 87) then
            Art.centred(Art.bossImage(eraI, b.h, b.hits // 2), sx, sy)
        end
    end
    for _, h in ipairs(air.hostile) do
        local sx, sy = View.toScreen(p, h.x, h.y)
        if onScreen(sx, sy, 7) then
            if h.kind == "missile" then
                -- the smoke trail: puffs behind it
                local a = math.rad(h.h)
                gfx.setColor(dark and gfx.kColorWhite or gfx.kColorBlack)
                for k = 1, 4 do
                    local px, py = sx - math.sin(a) * (8 + k * 6), sy + math.cos(a) * (8 + k * 6)
                    local r = 3 - k * 0.5
                    if onScreen(px, py, r) then gfx.drawCircleAtPoint(px, py, r) end
                end
                gfx.setColor(gfx.kColorBlack)
                Art.centred(Art.missile:getImage(Art.rot(h.h) + 1), sx, sy)
            elseif h.kind == "bomb" then
                Art.centred(Art.shots:getImage(3), sx, sy)
            elseif h.kind == "boomerang" then
                Art.centred(Art.shots:getImage(4 + (frame // 3) % 4), sx, sy)
            else
                Art.centred(Art.shots:getImage(2), sx, sy)
            end
        end
    end
    for _, s in ipairs(air.shots) do
        local sx, sy = View.toScreen(p, s.x, s.y)
        if onScreen(sx, sy, 7) then Art.centred(Art.shots:getImage(1), sx, sy) end
    end
    -- the plane and its dial, over every cloud (near banks never cover it)
    if eraI ~= 5 then View.cloudLayer("near", p.x, p.y, dark, seed + 2) end
    if not opts.noPlane then
        View.dial(tone, p.want)
        local blink = p.invuln > 0 and (frame // 3) % 2 == 0
        if not blink then Art.centred(Art.shipImage(opts.ship or eraI, p.h), CX, CY) end
    end
    if not opts.noArrows and game.variant ~= "ace" then View.arrows(game, frame) end
end

--- Chevrons on the screen edge for off-screen threats: the three nearest
--- fighters, every missile (notched), the flagship (double, flashing).
function View.arrows(game, frame)
    local air = game.air
    local p = air.plane
    local list = {}
    for _, f in ipairs(air.foes) do
        local sx, sy = View.toScreen(p, f.x, f.y)
        if not onScreen(sx, sy, -4) then list[#list + 1] = { d = Air.dist2(f, p), x = sx, y = sy, k = "foe" } end
    end
    table.sort(list, function(a, b) return a.d < b.d end)
    while #list > 3 do table.remove(list) end
    for _, h in ipairs(air.hostile) do
        if h.kind == "missile" then
            local sx, sy = View.toScreen(p, h.x, h.y)
            if not onScreen(sx, sy, -4) then list[#list + 1] = { x = sx, y = sy, k = "missile" } end
        end
    end
    if air.boss then
        local sx, sy = View.toScreen(p, air.boss.x, air.boss.y)
        if not onScreen(sx, sy, -40) then list[#list + 1] = { x = sx, y = sy, k = "boss" } end
    end
    for _, a in ipairs(list) do View.arrow(a.x, a.y, a.k, frame) end
end

function View.arrow(tx, ty, kind, frame)
    if kind == "boss" and (frame // 4) % 2 == 1 then return end
    local ang = math.atan(ty - CY, tx - CX)
    local m = 12
    local ca, sa = math.cos(ang), math.sin(ang)
    local kx = (W / 2 - m) / math.max(1e-6, math.abs(ca))
    local ky = (H / 2 - m - 14) / math.max(1e-6, math.abs(sa))
    local k = math.min(kx, ky)
    local ex, ey = W / 2 + ca * k, H / 2 - 4 + sa * k
    local size = ({ foe = 10, missile = 11, boss = 16 })[kind]
    local tx2, ty2 = ex + ca * size, ey + sa * size
    local lx, ly = ex + math.cos(ang + 2.4) * size, ey + math.sin(ang + 2.4) * size
    local rx, ry = ex + math.cos(ang - 2.4) * size, ey + math.sin(ang - 2.4) * size
    gfx.setColor(gfx.kColorWhite)
    gfx.setLineWidth(3)
    gfx.drawLine(tx2, ty2, lx, ly); gfx.drawLine(tx2, ty2, rx, ry)
    gfx.setLineWidth(1)
    gfx.setColor(gfx.kColorBlack)
    gfx.fillTriangle(tx2, ty2, lx, ly, ex, ey)
    gfx.fillTriangle(tx2, ty2, rx, ry, ex, ey)
    if kind == "missile" then
        gfx.setColor(gfx.kColorWhite)
        gfx.fillCircleAtPoint(ex + ca * 3, ey + sa * 3, 2)
        gfx.setColor(gfx.kColorBlack)
    end
end
