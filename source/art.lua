-- Art: every image comes from make_art.py export (never hand-edit
-- source/images/). Imagetables are baked at 32 headings; Art.rot picks the
-- frame for a heading. Fonts are the SDK's, shipped in fonts/.

local gfx <const> = playdate.graphics

Art = {}

local ROT <const> = 32
Art.ROT = ROT

local function t(name) return assert(gfx.imagetable.new("images/" .. name), "missing images/" .. name) end

function Art.load()
    Art.ship = t("ship")
    Art.foe = t("foe")
    Art.boss = t("boss")
    Art.midbomber = t("midbomber")
    Art.missile = t("missile")
    Art.para = t("para")
    Art.burst = t("burst")
    Art.shots = t("shots")
    Art.rock = t("rock")
    Art.cloud = {
        day = { far = t("cloud-day-far"), mid = t("cloud-day-mid"), near = t("cloud-day-near") },
        night = { far = t("cloud-night-far"), mid = t("cloud-night-mid"), near = t("cloud-night-near") },
    }
    Art.icon = t("icon")
    Art.badge = t("badge")
    Art.feat = t("feat")
    Art.wordmark = assert(gfx.image.new("images/wordmark"), "missing wordmark")
    -- Roobert, the Playdate's own UI face: Kai found Pixieval and the 13 px
    -- Nontendo hard to read at 1x (2026-10-09)
    Art.small = gfx.font.new("fonts/Roobert-10-Bold")                      -- captions, popups
    Art.med = gfx.font.new("fonts/Roobert-11-Bold")                        -- plates, menus
    Art.big = gfx.font.new("fonts/Nontendo-Bold-2x")                       -- 26 px
    Art.CLOUD_N = { far = 8, mid = 8, near = 6 }
end

--- Frame (1-based, within a group of ROT) for a heading in degrees.
function Art.rot(h)
    return math.floor(((h % 360) / (360 / ROT)) + 0.5) % ROT
end

--- Draw an image centred at (x, y).
function Art.centred(img, x, y)
    local w, h = img:getSize()
    img:draw(math.floor(x - w / 2), math.floor(y - h / 2))
end

function Art.shipImage(era, h)
    return Art.ship:getImage((era - 1) * ROT + Art.rot(h) + 1)
end

function Art.foeImage(era, h, frame)
    return Art.foe:getImage(((era - 1) * ROT + Art.rot(h)) * 2 + (frame or 0) % 2 + 1)
end

--- Flagship image: heading 90 (rightward) or 270, damage 0..3.
function Art.bossImage(era, h, dmg)
    return Art.boss:getImage((era - 1) * 8 + (h == 90 and 0 or 4) + math.min(3, dmg) + 1)
end
