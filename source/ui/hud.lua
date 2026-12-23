-- The HUD: two plates (score, year) and one bottom strip (reserve ships,
-- the seven-icon gauge). Four text items at most in play (SKILL 9c): the
-- score, the year, a popup, a sortie clock. Everything else is an icon.
-- Drawn last and opaque (the cropped-bomber lesson).

local gfx <const> = playdate.graphics

Hud = {}

local W <const>, H <const> = Const.SCREEN_W, Const.SCREEN_H
Hud.STRIP = 21
Hud.textItems = 0                       -- counted per frame by test_render (SKILL 9c)

--- Stroke lettering (ui/strokefont.lua) in a colour and a pen width.
function Hud.stroke(s, x, y, scale, width, color, anchor)
    s = tostring(s)
    if anchor == "c" then x = x - StrokeFont.width(s, scale) / 2
    elseif anchor == "r" then x = x - StrokeFont.width(s, scale) end
    gfx.setColor(color)
    gfx.setLineWidth(width)
    gfx.setLineCapStyle(gfx.kLineCapStyleRound)
    StrokeFont.draw(s, x, y, scale, gfx.drawLine)
    gfx.setLineWidth(1)
    gfx.setColor(gfx.kColorBlack)
    Hud.textItems = Hud.textItems + 1
end

--- Rimmed stroke lettering: a hard shadow and a black rim under white strokes.
function Hud.strokeRimmed(s, x, y, scale, width, anchor)
    local n = Hud.textItems
    Hud.stroke(s, x + 3, y + 3, scale, width + 4, gfx.kColorBlack, anchor)
    Hud.stroke(s, x, y, scale, width + 4, gfx.kColorBlack, anchor)
    Hud.stroke(s, x, y, scale, width, gfx.kColorWhite, anchor)
    Hud.textItems = n + 1
end

--- Bitmap text, counted as one item.
function Hud.text(font, s, x, y, white, align)
    gfx.setFont(font)
    gfx.setImageDrawMode(white and gfx.kDrawModeFillWhite or gfx.kDrawModeCopy)
    gfx.drawTextAligned(tostring(s), x, y, align or kTextAlignment.left)
    gfx.setImageDrawMode(gfx.kDrawModeCopy)
    Hud.textItems = Hud.textItems + 1
end

function Hud.plate(x, y, w, h)
    gfx.setColor(gfx.kColorBlack)
    gfx.fillRoundRect(x, y, w, h, 5)
    gfx.setColor(gfx.kColorWhite)
    gfx.setLineWidth(2)
    gfx.drawRoundRect(x, y, w, h, 5)
    gfx.setLineWidth(1)
    gfx.setColor(gfx.kColorBlack)
end

local function commas(n)
    local s = tostring(math.floor(n))
    local out = s:reverse():gsub("(%d%d%d)", "%1,"):reverse()
    if out:sub(1, 1) == "," then out = out:sub(2) end
    return out
end
Hud.commas = commas

function Hud.draw(game, frame, stripOnly)
    local era = game.eraIndex
    if not stripOnly then Hud.plates(game) end
    Hud.strip(game, frame)
end

function Hud.plates(game)
    local era = game.eraIndex
    -- score plate, top left; year plate, top right
    local sc = commas(game.score)
    local sw = StrokeFont.width(sc, 3)
    Hud.plate(-6, -6, sw + 22, 34)
    Hud.stroke(sc, 8, 6, 3, 2, gfx.kColorWhite)
    local yr = tostring(Const.ERAS[era].year)
    local yw = StrokeFont.width(yr, 3)
    Hud.plate(W - yw - 17, -6, yw + 23, 34)
    Hud.stroke(yr, W - 9, 6, 3, 2, gfx.kColorWhite, "r")
    -- a sortie's clock, under the year (the fourth item)
    if game.def and game.def.time > 0 and game.state == Game.PLAY then
        local left = math.max(0, math.ceil(game.def.time - game.run.secs))
        Hud.plate(W - 52, 30, 46, 20)
        Hud.text(Art.small, string.format("%d:%02d", left // 60, left % 60), W - 29, 33, true, kTextAlignment.center)
    end
end

function Hud.strip(game, frame)
    local era = game.eraIndex
    gfx.setColor(gfx.kColorBlack)
    gfx.fillRect(0, H - Hud.STRIP, W, Hud.STRIP)
    gfx.setColor(gfx.kColorWhite)
    gfx.drawLine(0, H - Hud.STRIP - 1, W - 1, H - Hud.STRIP - 1)
    gfx.setColor(gfx.kColorBlack)
    local lives = game.zen and 0 or math.min(game.lives - (game.state == Game.DEATH and 1 or 0), 6)
    for i = 1, lives do
        Art.centred(Art.icon:getImage(era), 14 + (i - 1) * 20, H - 10)
    end
    local icons = Const.GAUGE_ICONS
    local per = Const.KILLS_PER_STAGE // icons
    local lit = math.floor((game.stageKills or 0) / per)
    local full = game.bossCalled
    local x0 = W // 2 - icons * 10
    for i = 1, icons do
        local on = i <= lit and not (full and (frame // 4) % 2 == 1)
        Art.centred(Art.icon:getImage((on and 5 or 10) + era), x0 + (i - 1) * 20 + 10, H - 10)
    end
    if full and game.air.boss then
        Art.centred(Art.icon:getImage(15 + era), x0 + icons * 20 + 14, H - 10)
    end
end
