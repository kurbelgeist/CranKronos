-- Effects: bursts, popups, shake, hit-stop, flash. One owner per event:
-- main.lua's handle() calls exactly one of these per event, and Const.TIERS
-- drives shake, hold and notes together (SKILL 8).

local gfx <const> = playdate.graphics

Fx = {}
Fx.__index = Fx

function Fx.new()
    return setmetatable({ bursts = {}, popup = nil, shake = 0, hold = 0, flash = 0 }, Fx)
end

--- A burst at a WORLD point (kept in world space so it scrolls with the sky).
function Fx:burst(x, y, size)
    self.bursts[#self.bursts + 1] = { x = x, y = y, t = 0, size = size or 1 }
end

--- One popup at a time (the text budget): the newest replaces the last.
function Fx:pop(text, x, y)
    self.popup = { text = text, x = x, y = y, t = 0 }
end

function Fx:tier(name)
    local t = Const.TIERS[name]
    if not t then return end
    self.shake = math.max(self.shake, t.shake)
    self.hold = math.max(self.hold, t.hold)
end

function Fx:update()
    for i = #self.bursts, 1, -1 do
        local b = self.bursts[i]
        b.t = b.t + 1
        if b.t > 12 then table.remove(self.bursts, i) end
    end
    if self.popup then
        self.popup.t = self.popup.t + 1
        if self.popup.t > 24 then self.popup = nil end
    end
    if self.shake > 0 then self.shake = self.shake - 0.5 end
    if self.flash > 0 then self.flash = self.flash - 1 end
end

function Fx:offset(frame)
    if self.shake <= 0 then return 0, 0 end
    local s = math.ceil(self.shake)
    return ((frame * 7) % (2 * s + 1)) - s, ((frame * 13) % (2 * s + 1)) - s
end

function Fx:draw(plane)
    for _, b in ipairs(self.bursts) do
        local sx, sy = View.toScreen(plane, b.x, b.y)
        if View.onScreen(sx, sy, 35) then
            local idx = math.min(6, 1 + b.t // 2 + (b.size > 1 and 2 or 0))
            Art.centred(Art.burst:getImage(idx), sx, sy)
        end
    end
    local p = self.popup
    if p then
        local sx, sy = View.toScreen(plane, p.x, p.y)
        sy = sy - 16 - p.t
        gfx.setFont(Art.small)
        local w = Art.small:getTextWidth(p.text) + 8
        sx = math.max(w // 2 + 2, math.min(Const.SCREEN_W - w // 2 - 2, sx))
        sy = math.max(36, math.min(Const.SCREEN_H - 40, sy))
        gfx.setColor(gfx.kColorBlack)
        gfx.fillRect(sx - w // 2, sy - 1, w, 15)
        Hud.text(Art.small, p.text, sx, sy, true, kTextAlignment.center)
    end
end
