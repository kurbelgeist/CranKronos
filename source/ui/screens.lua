-- Every screen that is not plain flight: the attract title, the menu, the
-- era card, the warp ceremony, death, a cleared sortie, the results beats,
-- initials, the sortie list and the feats grid. Text budgets per screen
-- (SKILL 9c): title/card 3, results 7, menu/select 8, feats 6.

local gfx <const> = playdate.graphics

Screens = {}

local W <const>, H <const> = Const.SCREEN_W, Const.SCREEN_H
local CX <const>, CY <const> = Const.CX, Const.CY

local function plateText(s, cx, y, font, inverse)
    font = font or Art.med
    gfx.setFont(font)
    local w = font:getTextWidth(s) + 18
    local h = font:getHeight() + 6
    gfx.setColor(gfx.kColorBlack)
    gfx.fillRect(cx - w // 2 + 3, y + 3, w, h)
    gfx.setColor(inverse and gfx.kColorWhite or gfx.kColorBlack)
    gfx.fillRect(cx - w // 2, y, w, h)
    gfx.setColor(inverse and gfx.kColorBlack or gfx.kColorWhite)
    gfx.setLineWidth(2)
    gfx.drawRect(cx - w // 2, y, w, h)
    gfx.setLineWidth(1)
    gfx.setColor(gfx.kColorBlack)
    Hud.text(font, s, cx, y + 3, not inverse, kTextAlignment.center)
end
Screens.plateText = plateText

--- The menus' ground: the night sky with a few far clouds, no actors.
function Screens.ground(frame)
    View.fillSky("k", 0, 0, W, H)
    View.cloudLayer("far", (frame or 0) * 0.6, 0, true, 3)
end

-- ------------------------------------------------------------ title (over the live attract demo)

function Screens.title(demo, frame)
    if demo and demo.air then
        -- drop the view 36 px so the plane and its dial clear the wordmark band
        gfx.setDrawOffset(0, 36)
        View.draw(demo, frame, { noArrows = true })
        gfx.setDrawOffset(0, 0)
    else
        Screens.ground(frame)
    end
    -- a clear band for the wordmark, then the hook: the five eras, joined by an arrow
    gfx.setColor(gfx.kColorBlack)
    gfx.fillRect(0, 0, W, 96)
    gfx.setColor(gfx.kColorWhite)
    gfx.drawLine(0, 96, W, 96)
    gfx.setColor(gfx.kColorBlack)
    Art.centred(Art.wordmark, W // 2, 34)
    gfx.setColor(gfx.kColorWhite)
    gfx.setLineWidth(2)
    gfx.drawLine(86, 78, 314, 78)
    gfx.setLineWidth(1)
    gfx.fillTriangle(314, 73, 322, 78, 314, 83)
    for i = 1, 5 do Art.centred(Art.icon:getImage(5 + i), 86 + (i - 1) * 54, 78) end
    gfx.setColor(gfx.kColorBlack)
    if (frame // 15) % 2 == 0 then plateText("PRESS A", W // 2, 206) end
end

-- ------------------------------------------------------------ menu

function Screens.menu(game, frame)
    Screens.ground(frame)
    Art.centred(Art.wordmark, W // 2, 30)
    local store = game.store
    local diffName = game.diffSel > #Const.DIFFS and "ACE 1-LIFE" or Const.DIFFS[game.diffSel].name:upper()
    local rows = {
        "ARCADE  < " .. diffName .. " >",
        string.format("SORTIES  %d/%d", Progress.medalCount(store), #Sorties.list),
        "DAILY  streak " .. (store.daily.last >= game.today - 1 and store.daily.streak or 0),
        string.format("FEATS  %d/%d", game.feats:count(), #Feats.LIST),
    }
    for i, s in ipairs(rows) do
        local y = 76 + (i - 1) * 32
        local sel = i == game.menuSel
        if sel then
            gfx.setColor(gfx.kColorWhite)
            gfx.fillRoundRect(70, y - 4, 260, 26, 6)
            gfx.setColor(gfx.kColorBlack)
            -- the selected row's era plane, banking with the crank
            Art.centred(Art.icon:getImage(1 + (frame // 20) % 5), 52, y + 9)
        end
        Hud.text(Art.med, s, W // 2, y, not sel, kTextAlignment.center)
    end
    local best = 0
    for _, b in pairs(store.boards) do if b[1] then best = math.max(best, b[1].score) end end
    if best > 0 then Hud.text(Art.small, "best " .. Hud.commas(best), W // 2, 218, true, kTextAlignment.center) end
end

-- ------------------------------------------------------------ era card (over the live field)

function Screens.card(game, frame)
    View.draw(game, frame)
    local era = Const.ERAS[game.eraIndex]
    local t = math.min(1, game.stateT / 0.35)
    local y = math.floor(-70 + t * 130)
    Hud.strokeRimmed(tostring(era.year), W // 2, y, 10, 6, "c")
    local sub
    if game.def then sub = game.def.name:upper()
    elseif game.loop > 0 then sub = "ERA " .. game.eraIndex .. "  LOOP " .. (game.loop + 1)
    else sub = "ERA " .. game.eraIndex end
    if game.stateT > 0.35 then plateText(sub, W // 2, 140) end
    Hud.draw(game, frame, true)
end

-- ------------------------------------------------------------ the warp (the biggest event, ~3 s)

local BAYER <const> = { { 0, 8, 2, 10 }, { 12, 4, 14, 6 }, { 3, 11, 1, 9 }, { 15, 7, 13, 5 } }

function Screens.warp(game, frame, wreck)
    local t = game.stateT / Const.WARP_S
    local from, to = game.warpFrom or game.eraIndex, game.warpTo or game.eraIndex
    local toneTo = View.ERA_TONE[to]
    View.draw(game, frame, { noPlane = true, noArrows = true })
    -- 1. the flagship breaks into four drifting quarters (first third)
    if wreck and t < 0.36 then
        local img = Art.bossImage(from, wreck.h, 3)
        local w, h = img:getSize()
        local sx, sy = View.toScreen(game.air.plane, wreck.x, wreck.y)
        local off = 6 + t * 150
        for qx = 0, 1 do
            for qy = 0, 1 do
                local dx = (qx - 0.5) * off
                local dy = (qy - 0.5) * off * 0.7
                gfx.setClipRect(sx - w / 2 + qx * w / 2 + dx, sy - h / 2 + qy * h / 2 + dy, w / 2, h / 2)
                img:draw(math.floor(sx - w / 2 + dx), math.floor(sy - h / 2 + dy))
                gfx.clearClipRect()
            end
        end
    end
    -- 2. the next sky dissolves in (Bayer order), 3. speed lines converge
    local lvl = math.max(0, math.min(16, math.floor((t - 0.3) / 0.5 * 16)))
    if lvl > 0 then
        local pat = {}
        for r = 0, 7 do
            local byte = 0
            for c = 0, 7 do
                if BAYER[r % 4 + 1][c % 4 + 1] >= lvl then byte = byte | (1 << (7 - c)) end
            end
            pat[r + 1] = byte
        end
        -- the new sky's ink where the Bayer threshold has passed
        if View.dark(toneTo) then
            gfx.setPattern(pat)
        else
            local inv = {}
            for i = 1, 8 do inv[i] = (~pat[i]) & 0xFF end
            gfx.setPattern(inv)
        end
        gfx.fillRect(0, 0, W, H)
        gfx.setColor(gfx.kColorBlack)
    end
    local ink = View.dark(t > 0.6 and toneTo or View.ERA_TONE[from]) and gfx.kColorWhite or gfx.kColorBlack
    gfx.setColor(ink)
    for k = 0, 63 do
        local ang = (k * 2.399) % (2 * math.pi)
        local r0 = 40 + (k * 37 % 30) + (1 - t) * 120
        local r1 = r0 + 30 + t * 140
        gfx.setLineWidth(k % 3 == 0 and 1 or 2)
        gfx.drawLine(CX + math.cos(ang) * r0, CY + math.sin(ang) * r0 * 0.8, CX + math.cos(ang) * r1, CY + math.sin(ang) * r1 * 0.8)
    end
    gfx.setLineWidth(1)
    gfx.setColor(gfx.kColorBlack)
    -- 4. the ship: the old one eases round to north, then the warp rebuilds it
    local h = game.air.plane.h * math.max(0, 1 - t / 0.9)
    Art.centred(Art.shipImage(t < 0.5 and from or to, h), CX, CY)
    -- 5. the year rolls over: old digits up and out, new in from below
    if t > 0.25 then
        local r = math.max(0, math.min(1, (t - 0.32) / 0.16))
        gfx.setClipRect(0, 16, W, 72)
        Hud.strokeRimmed(tostring(Const.ERAS[from].year), W // 2, math.floor(22 - r * 72), 10, 6, "c")
        Hud.strokeRimmed(tostring(Const.ERAS[to].year), W // 2, math.floor(94 - r * 72), 10, 6, "c")
        gfx.clearClipRect()
    end
end

-- ------------------------------------------------------------ death, cleared sortie

function Screens.death(game, frame)
    View.draw(game, frame, { noPlane = true })
    local t = game.stateT
    -- the spin-out: the ship turns over and over, falling, inside a burst
    Art.centred(Art.burst:getImage(math.min(6, 3 + math.floor(t * 4) % 4)), CX, CY + t * 14)
    Art.centred(Art.shipImage(game.eraIndex, game.air.plane.h + t * 720), CX, CY + t * 14)
    Hud.draw(game, frame)
end

function Screens.done(game, frame)
    View.draw(game, frame, { noArrows = true })
    -- above the plane, never on it: the plate, and the medal stamped beside it
    plateText("SORTIE CLEAR", W // 2 - 20, 44, Art.med, true)
    local medal = game.medal or "bronze"
    Screens.medal(W // 2 + 92, 56, medal, game.stateT)
    Hud.draw(game, frame)
end

--- A medal: a disc, a ring, and one to three notches for its grade; it
--- drops in and stamps.
function Screens.medal(x, y, grade, t)
    local r = 22
    local drop = math.max(0, math.min(1, 1 - (t or 1) / 0.3))
    y = y - drop * math.min(60, y - r - 6)          -- drop in from above, never from off-screen
    gfx.setColor(gfx.kColorBlack)
    gfx.fillCircleAtPoint(x + 3, y + 3, r + 2)
    gfx.setColor(gfx.kColorWhite)
    gfx.fillCircleAtPoint(x, y, r + 2)
    gfx.setColor(gfx.kColorBlack)
    gfx.fillCircleAtPoint(x, y, r)
    gfx.setColor(gfx.kColorWhite)
    gfx.drawCircleAtPoint(x, y, r - 5)
    local n = ({ bronze = 1, silver = 2, gold = 3 })[grade] or 1
    for i = 1, n do gfx.fillRect(x - 3 * n + (i - 1) * 6, y - 3, 4, 6) end
    gfx.setColor(gfx.kColorBlack)
end

-- ------------------------------------------------------------ results: four beats, the layout fixed from beat 1

function Screens.results(game, frame)
    Screens.ground(frame)
    local beat = game.beat or 1
    local t = game.stateT
    local per = Game.RESULTS_S / 4
    -- 1. the era timeline: badges stamped up to where the run reached
    local reachedEra = game.loop > 0 and 5 or game.eraIndex
    gfx.setColor(gfx.kColorWhite)
    gfx.setLineWidth(2)
    gfx.drawLine(60, 36, 340, 36)
    gfx.setLineWidth(1)
    for i = 1, 5 do
        local on = i < reachedEra or (game.loop > 0)
        local shown = on and (t > (i - 1) * per / 5)
        Art.centred(Art.badge:getImage((i - 1) * 2 + (shown and 2 or 1)), 60 + (i - 1) * 70, 36)
    end
    gfx.setColor(gfx.kColorWhite)
    gfx.drawCircleAtPoint(60 + (reachedEra - 1) * 70, 36, 25)
    gfx.setColor(gfx.kColorBlack)
    if reachedEra > 1 then Art.centred(Art.icon:getImage(reachedEra), 60 + (reachedEra - 1) * 70 - 35, 36) end
    -- 2. the score counts up
    local shown = beat >= 2 and math.floor(game.score * math.min(1, (t - per) / (per * 0.9))) or 0
    if beat >= 3 then shown = game.score end
    Hud.strokeRimmed(Hud.commas(shown), W // 2, 72, 6, 4, "c")
    -- 3. chips: boxes always, icons and counts from beat 3
    local chips
    if game.def then
        chips = { { "foe", game.run.kills }, { "para", game.run.paras }, { "clock", math.floor(game.run.secs) } }
    else
        chips = { { "para", game.run.paras }, { "foe", game.run.kills }, { "boss", game.run.bosses } }
    end
    for i, c in ipairs(chips) do
        local x = 92 + (i - 1) * 108
        gfx.setColor(gfx.kColorBlack)
        gfx.fillRoundRect(x - 46, 124, 92, 38, 6)
        gfx.setColor(gfx.kColorWhite)
        gfx.setLineWidth(2)
        gfx.drawRoundRect(x - 46, 124, 92, 38, 6)
        gfx.setLineWidth(1)
        gfx.setColor(gfx.kColorBlack)
        if beat >= 3 then
            if c[1] == "para" then Art.centred(Art.para:getImage(1), x - 24, 143)
            elseif c[1] == "foe" then Art.centred(Art.icon:getImage(5 + reachedEra), x - 24, 143)
            elseif c[1] == "boss" then Art.centred(Art.icon:getImage(15 + reachedEra), x - 24, 143)
            else
                gfx.setColor(gfx.kColorWhite); gfx.drawCircleAtPoint(x - 24, 143, 8)
                gfx.drawLine(x - 24, 143, x - 24, 137); gfx.drawLine(x - 24, 143, x - 19, 143)
                gfx.setColor(gfx.kColorBlack)
            end
            Hud.stroke(tostring(c[2]), x + 20, 136, 3, 2, gfx.kColorWhite, "c")
        end
    end
    -- 4. the rank bar (or the medal), and the hero: the flagship you last downed
    gfx.setColor(gfx.kColorWhite)
    gfx.setLineWidth(2)
    gfx.drawRect(40, 196, 240, 14)
    gfx.setLineWidth(1)
    gfx.setColor(gfx.kColorBlack)
    local rank, nxt = Progress.rank(game.score)
    if game.def then
        Hud.text(Art.med, game.won and ("MEDAL  " .. (game.medal or ""):upper()) or "NOT THIS TIME", 40, 170, true)
    else
        Hud.text(Art.med, rank.name:upper(), 40, 170, true)
    end
    if beat >= 4 then
        local frac = 1
        if nxt then frac = (game.score - rank.score) / (nxt.score - rank.score) end
        local fillW = math.floor(232 * math.max(0, math.min(1, frac)) * math.min(1, (t - 3 * per) / (per * 0.8)))
        if fillW > 0 then
            gfx.setColor(gfx.kColorWhite)
            gfx.fillRect(44, 200, fillW, 6)
            gfx.setColor(gfx.kColorBlack)
        end
        if nxt then Hud.text(Art.small, "next " .. Hud.commas(nxt.score), 280, 214, true, kTextAlignment.right) end
        if game.def and game.won then Screens.medal(330, 200, game.medal, t - 3 * per) end
    end
    if not (game.def and game.won and beat >= 4) and game.run.bosses > 0 then
        local img = Art.bossImage(reachedEra, 270, 2)
        img:drawScaled(300, 168, 0.5)
    end
end

-- ------------------------------------------------------------ initials

function Screens.initials(game, frame)
    Screens.ground(frame)
    plateText(game.mode == "daily" and "NEW BEST  DAILY" or "NEW BEST  ARCADE", W // 2, 14, Art.med, true)
    local A = Game.ALPHABET
    for i = 1, 3 do
        local x = 120 + (i - 1) * 80
        local k = game.initials[i]
        local ch = A:sub(k, k)
        Hud.strokeRimmed(ch == " " and "_" or ch, x, 80, 10, 6, "c")
        if i == game.letter then
            gfx.setColor(gfx.kColorWhite)
            gfx.fillTriangle(x - 10, 66, x + 10, 66, x, 54)
            gfx.fillTriangle(x - 10, 152, x + 10, 152, x, 164)
            if (frame // 8) % 2 == 0 then gfx.fillRect(x - 26, 170, 52, 3) end
            gfx.setColor(gfx.kColorBlack)
        end
    end
    Hud.stroke(Hud.commas(game.score), W // 2, 192, 4, 3, gfx.kColorWhite, "c")
end

-- ------------------------------------------------------------ sortie list

function Screens.select(game, frame)
    Screens.ground(frame)
    plateText("SORTIES", W // 2, 8, Art.med, true)
    local open = Progress.unlocked(game.store, #Sorties.list)
    local selDef = Sorties.list[game.selIndex]
    for era = 1, 5 do
        local x = 48 + (era - 1) * 76
        gfx.setColor(gfx.kColorWhite)
        gfx.setLineWidth(2)
        gfx.drawRoundRect(x - 32, 40, 64, 132, 8)
        gfx.setLineWidth(1)
        Hud.stroke(tostring(Const.ERAS[era].year), x, 48, 2, 2, gfx.kColorWhite, "c")
        Art.centred(Art.icon:getImage(5 + era), x, 80)
        for j = 1, 3 do
            local idx = (era - 1) * 3 + j
            local y = 104 + (j - 1) * 22
            local sel = idx == game.selIndex
            if sel then
                gfx.setColor(gfx.kColorWhite)
                gfx.fillRect(x - 26, y - 9, 52, 18)
            end
            local m = game.store.medals[idx]
            gfx.setColor(sel and gfx.kColorBlack or gfx.kColorWhite)
            if idx > open then
                gfx.fillRect(x - 5, y - 1, 10, 7)
                gfx.drawRect(x - 4, y - 7, 8, 8)
            elseif m then
                gfx.fillCircleAtPoint(x, y, 8)
                gfx.setColor(sel and gfx.kColorWhite or gfx.kColorBlack)
                local n = ({ bronze = 1, silver = 2, gold = 3 })[m]
                for k = 1, n do gfx.fillRect(x - 3 * n + (k - 1) * 6, y - 2, 4, 4) end
            else
                gfx.setLineWidth(2)
                gfx.drawCircleAtPoint(x, y, 7)
                gfx.setLineWidth(1)
            end
            gfx.setColor(gfx.kColorBlack)
        end
    end
    -- the selected sortie: its name, its goal as icons, its par
    gfx.setColor(gfx.kColorWhite)
    gfx.fillRoundRect(20, 182, 360, 52, 8)
    gfx.setColor(gfx.kColorBlack)
    Hud.text(Art.med, selDef.name:upper(), 32, 188, false)
    local goal = selDef.goal == "survive" and (selDef.n .. " s alive")
        or (selDef.goal == "flagship" and (selDef.n .. " kills + flagship") or ("x" .. selDef.n))
    Hud.text(Art.small, string.format("%s   par %d:%02d", goal, selDef.par // 60, selDef.par % 60), 32, 212, false)
    local icon = ({ kills = 5 + selDef.era, rescue = nil, formations = 5 + selDef.era, flagship = 15 + selDef.era,
                    survive = selDef.era })[selDef.goal]
    local n = math.min(5, selDef.goal == "kills" and 5 or ((selDef.goal == "survive" or selDef.goal == "flagship") and 1 or math.max(1, math.min(5, selDef.n))))
    for k = 1, n do
        local x = 240 + (k - 1) * 26
        if selDef.goal == "rescue" then Art.centred(Art.para:getImage(1), x, 208)
        else
            gfx.setColor(gfx.kColorBlack); gfx.fillCircleAtPoint(x, 208, 11)
            Art.centred(Art.icon:getImage(icon), x, 208)
        end
    end
end

-- ------------------------------------------------------------ feats grid

function Screens.feats(game, frame)
    Screens.ground(frame)
    plateText(string.format("FEATS %d/%d", game.feats:count(), #Feats.LIST), W // 2, 8, Art.med, true)
    for i, f in ipairs(Feats.LIST) do
        local x = 56 + ((i - 1) % 7) * 48
        local y = 74 + ((i - 1) // 7) * 60
        local got = game.feats:has(f.id)
        Art.centred(Art.feat:getImage((i - 1) * 2 + (got and 2 or 1)), x, y)
        if i == game.featSel then
            gfx.setColor(gfx.kColorWhite)
            gfx.setLineWidth(2)
            gfx.drawCircleAtPoint(x, y, 23)
            gfx.setLineWidth(1)
            gfx.fillTriangle(x - 6, y + 32, x + 6, y + 32, x, y + 26)
            gfx.setColor(gfx.kColorBlack)
        end
    end
    local f = Feats.LIST[game.featSel or 1]
    gfx.setColor(gfx.kColorWhite)
    gfx.fillRoundRect(20, 196, 360, 32, 8)
    gfx.setColor(gfx.kColorBlack)
    Hud.text(Art.med, f.name .. ":  " .. f.desc, 32, 203, false)
end
