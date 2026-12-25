-- Every draw path plus main.lua's real update loop, with `playdate` stubbed
-- and `import` mapped to dofile (SKILL.md 5). pdc compiles Lua without
-- resolving globals: a typo'd module or a nil field in a rarely-hit screen
-- builds fine and only explodes on device. This finds those.
--
-- Guards: imagetable frames in range (the real counts, from make_art.py);
-- no primitive wholly off-screen; the world drawn before the HUD in flight;
-- the text-item budget per state (SKILL 9c); HUD fonts >= 10 px; a music
-- loop in every state; the results in >= 3 beats over >= 1.5 s (SKILL 9a);
-- the attract demo moving; and thousands of frames of random input.
--   cd CranKronos/CranKronos && lua tests/test_render.lua

package.path = "source/?.lua;" .. package.path

local recorded = {}
local function rec(name) return function(...) recorded[#recorded + 1] = { name = name, args = { ... } } end end

-- fonts: real widths and heights from the shipped .fnt files
local fontObj = {}
fontObj.__index = fontObj
function fontObj:getTextWidth(s)
    s = tostring(s)
    local w = 0
    for i = 1, #s do w = w + (self.glyph[s:sub(i, i)] or self.cw) + self.tracking end
    return math.max(0, w - self.tracking)
end
function fontObj:getHeight() return self.h end
local function loadFont(path)
    local f = setmetatable({ glyph = {}, tracking = 0, cw = 8, h = 12, path = path }, fontObj)
    for line in io.lines("source/" .. path .. ".fnt") do
        local tr = line:match("^tracking=(%-?%d+)")
        if tr then f.tracking = tonumber(tr) end
        local ch, w = line:match("^(%S+)\t+(%d+)%s*$")
        if ch and w then
            if ch == "space" then ch = " " end
            f.glyph[ch] = tonumber(w)
        end
    end
    local p = io.popen('ls "source/' .. path .. '"-table-*.png 2>/dev/null')
    local tbl = p:read("*l")
    p:close()
    if tbl then
        local cw, h = tbl:match("%-table%-(%d+)%-(%d+)%.png$")
        f.cw, f.h = tonumber(cw), tonumber(h)
    end
    return f
end

local COUNTS = dofile("tests/image_counts.lua")
local imageObj = {}
imageObj.__index = imageObj
function imageObj:draw(x, y) recorded[#recorded + 1] = { name = "image", args = { x, y, self.w, self.h, self.tag } } end
function imageObj:drawScaled(x, y, s) recorded[#recorded + 1] = { name = "image", args = { x, y, self.w * s, self.h * s, self.tag } } end
function imageObj:getSize() return self.w, self.h end
local tableObj = {}
tableObj.__index = tableObj
function tableObj:getImage(i)
    assert(type(i) == "number" and i >= 1 and i <= self.n and i == math.floor(i),
        "imagetable " .. self.tag .. " index " .. tostring(i) .. " out of 1.." .. self.n)
    return setmetatable({ w = self.w, h = self.h, tag = self.tag }, imageObj)
end

local gfx = {
    kColorBlack = "black", kColorWhite = "white", kColorClear = "clear",
    kDrawModeFillWhite = "fillwhite", kDrawModeCopy = "copy", kLineCapStyleRound = "round",
    image = { new = function(path)
        local fh = io.open("source/" .. path .. ".png")
        assert(fh, "missing image " .. path)
        fh:close()
        return setmetatable({ w = 380, h = 58, tag = path }, imageObj)
    end },
    imagetable = { new = function(path)
        local tag = path:match("images/(.+)")
        local s = COUNTS[tag]
        assert(s, "unknown imagetable " .. path)
        return setmetatable({ w = s[1], h = s[2], n = s[3], tag = tag }, tableObj)
    end },
    font = { new = function(path) return loadFont(path) end },
    setColor = rec("setColor"), setPattern = rec("setPattern"), setLineWidth = rec("setLineWidth"),
    setLineCapStyle = rec("setLineCapStyle"), setImageDrawMode = rec("setImageDrawMode"),
    setDrawOffset = rec("setDrawOffset"), setClipRect = rec("setClipRect"), clearClipRect = rec("clearClipRect"),
    fillRect = rec("fillRect"), drawRect = rec("drawRect"), drawLine = rec("drawLine"), drawPixel = rec("drawPixel"),
    fillTriangle = rec("fillTriangle"), fillCircleAtPoint = rec("fillCircleAtPoint"),
    drawCircleAtPoint = rec("drawCircleAtPoint"), fillRoundRect = rec("fillRoundRect"), drawRoundRect = rec("drawRoundRect"),
}
gfx.setFont = function(f) _G.__font = f end
gfx.drawTextAligned = function(s, x, y, align)
    local f = _G.__font
    local w = f:getTextWidth(s)
    local x0 = align == 1 and x - w // 2 or (align == 2 and x - w or x)
    recorded[#recorded + 1] = { name = "text", args = { x0, y, w, f.h, tostring(s), f.path } }
end
kTextAlignment = { left = 0, center = 1, right = 2 }

local buttons, crankPos, docked = {}, 0, false
local nullObj = setmetatable({}, { __index = function() return function() return nullObj end end })
local playing = {}
local seqObj = {}
seqObj.__index = seqObj
function seqObj:addTrack() end
function seqObj:setTempo() end
function seqObj:setLoops() end
function seqObj:play() playing[self] = true end
function seqObj:stop() playing[self] = nil end
local saved, inverted = nil, false
local nowDate = { year = 2026, month = 10, day = 9, hour = 12, minute = 0, second = 0 }
local menuItems = {}   -- system-menu title -> { value, callback }
local sysMenu = { addCheckmarkMenuItem = function(_, title, value, fn)
    menuItems[title] = { value = value, fn = fn }
    return nullObj
end }
sysMenu.addMenuItem = function(_, title, fn) menuItems[title] = { fn = fn }; return nullObj end

playdate = {
    graphics = gfx,
    kButtonUp = "up", kButtonDown = "down", kButtonLeft = "left", kButtonRight = "right", kButtonA = "a", kButtonB = "b",
    buttonIsPressed = function(b) return buttons[b] ~= nil end,
    buttonJustPressed = function(b) return buttons[b] == "just" end,
    getCrankPosition = function() return crankPos end,
    isCrankDocked = function() return docked end,
    getSecondsSinceEpoch = function() return 424242 end,
    getTime = function() return nowDate end,
    getSystemMenu = function() return sysMenu end,
    display = { setRefreshRate = function() end, setInverted = function(v) inverted = v end },
    datastore = { read = function() return nil end, write = function(t) saved = t end },
    sound = {
        kWaveSquare = 1, kWaveTriangle = 2, kWaveNoise = 3, kWaveSawtooth = 4, kWaveSine = 5,
        synth = { new = function() return nullObj end },
        instrument = { new = function() return nullObj end },
        track = { new = function() return nullObj end },
        sequence = { new = function() return setmetatable({}, seqObj) end },
        getCurrentTime = function() return 1.234 end,
    },
}

function import(path)
    if path:sub(1, 9) == "CoreLibs/" then return end
    dofile("source/" .. path .. ".lua")
end

local checks, fails = 0, 0
local failMsgs = {}
local function check(cond, msg)
    checks = checks + 1
    if not cond then
        fails = fails + 1
        if not failMsgs[msg] then failMsgs[msg] = true; print("FAIL: " .. msg) end
    end
end

dofile("source/main.lua")
check(type(playdate.update) == "function", "main.lua installed playdate.update")

-- wrap the layer entry points to record draw order
local origView, origHud = View.draw, Hud.draw
View.draw = function(...) recorded[#recorded + 1] = { name = "VIEW" }; return origView(...) end
Hud.draw = function(...) recorded[#recorded + 1] = { name = "HUD" }; return origHud(...) end

local W, H = Const.SCREEN_W, Const.SCREEN_H
local BUDGET = { title = 3, card = 3, play = 4, death = 4, warp = 3, done = 5, over = 7, initials = 5,
                 menu = 8, select = 8, feats = 6 }

local function offscreen(c)
    local a = c.args
    local n = c.name
    if n == "fillRect" or n == "drawRect" or n == "fillRoundRect" or n == "drawRoundRect" then
        local x, y, w, h = a[1], a[2], a[3], a[4]
        if w <= 0 or h <= 0 then return true end
        return x + w < 0 or x > W or y + h < 0 or y > H
    elseif n == "image" then
        return a[1] + a[3] < 0 or a[1] > W or a[2] + a[4] < 0 or a[2] > H
    elseif n == "fillCircleAtPoint" or n == "drawCircleAtPoint" then
        return a[1] + a[3] < 0 or a[1] - a[3] > W or a[2] + a[3] < 0 or a[2] - a[3] > H
    end
    return false
end

--- One frame through main's real update; returns what was drawn.
local function frameWith(inp)
    recorded = {}
    buttons = inp or {}
    playdate.update()
    return recorded
end

local seenStates, musicIn = {}, {}
local function audit(label)
    local st = game.state
    seenStates[st] = true
    local drawn = recorded
    local views, huds = {}, {}
    for i, c in ipairs(drawn) do
        if offscreen(c) then check(false, label .. ": wholly off-screen " .. c.name .. " in " .. st) end
        if c.name == "VIEW" then views[#views + 1] = i end
        if c.name == "HUD" then huds[#huds + 1] = i end
        if c.name == "text" then
            local f = c.args[6] or ""
            check(c.args[4] >= 10, "text >= 10 px (" .. f .. ")")
            check(c.args[1] >= -2 and c.args[1] + c.args[3] <= W + 2, label .. ": text inside the screen in " .. st ..
                " ('" .. c.args[5] .. "')")
        end
    end
    if st == Game.PLAY then
        check(#views == 1 and #huds == 1 and views[1] < huds[1], "flight: the world first, the HUD last")
    end
    local cap = BUDGET[st]
    if cap then check(Hud.textItems <= cap, string.format("%s: %d text items > %d (%s)", label, Hud.textItems, cap, st)) end
    local any = next(playing) ~= nil
    musicIn[st] = musicIn[st] or any
end

-- ------------------------------------------------------------ the attract title moves
do
    local before = { demo = nil }
    frameWith({})
    audit("title")
    local x0 = game.state == Game.TITLE and recorded or nil
    local imgs0 = 0
    for _ = 1, 60 do frameWith({}) end
    local sig1 = {}
    for _, c in ipairs(recorded) do if c.name == "image" then sig1[#sig1 + 1] = math.floor(c.args[1]) .. ":" .. math.floor(c.args[2]) end end
    for _ = 1, 15 do frameWith({}) end
    local sig2 = {}
    for _, c in ipairs(recorded) do if c.name == "image" then sig2[#sig2 + 1] = math.floor(c.args[1]) .. ":" .. math.floor(c.args[2]) end end
    check(table.concat(sig1, ",") ~= table.concat(sig2, ","), "the attract title plays the real game (it moves)")
end

-- ------------------------------------------------------------ walk every screen through the real loop
local function press(k) frameWith({ [k] = "just" }); audit("press " .. k) end
press("a")
check(game.state == Game.MENU, "A opens the menu")
for _ = 1, 4 do press("down") end
press("down"); press("down"); press("down")             -- to Feats
press("a")
check(game.state == Game.FEATS, "the feats grid opens")
for _ = 1, 16 do press("right") end
press("b")
press("up"); press("up")
press("a")
check(game.state == Game.SELECT, "the sortie list opens")
press("b")
press("up")
press("a")
check(game.state == Game.CARD, "arcade starts at the card")
for _ = 1, 70 do frameWith({}); audit("card") end
check(game.state == Game.PLAY, "the card gives way to flight")

-- flight with a bot at the controls, then force each era and the ceremonies
local bot = Pilot.new("expert", Rng.new(5))
local function botFrames(n)
    for _ = 1, n do
        local inp = bot:input(game)
        crankPos = (crankPos + (inp.crank or 0)) % 360
        frameWith({ a = inp.aHeld and "held" or nil })
        audit("flight")
    end
end
for era = 1, 5 do
    game.eraIndex = era
    game:_loadEra()
    botFrames(150)
    -- the flagship: fill the gauge
    game.stageKills = Const.KILLS_PER_STAGE
    botFrames(10)
    check(game.air.boss ~= nil or game.state ~= Game.PLAY, "era " .. era .. ": the flagship appears")
    if game.air.boss and game.state == Game.PLAY then
        local b = game.air.boss
        b.x, b.y = game.air.plane.x + 60, game.air.plane.y
        botFrames(30)
        for _ = 1, 60 do
            if not game.air.boss then break end
            game.air.shots[1] = { x = game.air.boss.x, y = game.air.boss.y, h = 0, v = 0, life = 1 }
            frameWith({}); audit("boss")
        end
    end
    for _ = 1, 120 do frameWith({}); audit("warp") end
end
check(seenStates[Game.WARP], "the warp was drawn")
check(game.loop >= 1, "five warps loop back to 1910")

-- death, game over, results beats, initials
game.lives = 1
game:_air("death", { by = "bullet" })
local beats, beatT = {}, {}
for i = 1, 200 do
    frameWith({})
    audit("over")
    if game.state == Game.OVER and game.beat and not beats[game.beat] then beats[game.beat] = true; beatT[#beatT + 1] = game.stateT end
end
check(#beatT >= 3 and beatT[#beatT] - beatT[1] >= 1.5 - 1e-9, "the results play >= 3 beats over >= 1.5 s")
press("a")
if game.state == Game.INITIALS then
    for _ = 1, 3 do
        crankPos = (crankPos + 45) % 360
        frameWith({}); audit("initials")
        press("a")
    end
end
check(game.state == Game.TITLE, "initials return to the title")
check(saved ~= nil, "the board was saved")

-- a sortie through to its end, and the sortie-clear screen
game:start("sortie", 2, 1)
for _ = 1, 70 do frameWith({}); audit("card") end
for _ = 1, Sorties.list[1].n do game:_air("kill", { what = "fighter", pts = 100, x = 0, y = 0 }) end
for _ = 1, 80 do frameWith({}); audit("done") end
check(seenStates[Game.DONE], "the sortie-clear screen was drawn")
for _ = 1, 100 do frameWith({}); audit("over") end

-- a death in flight is drawn
game:start("arcade", 2)
for _ = 1, 70 do frameWith({}) end
game:_air("death", { by = "ram" })
for _ = 1, 50 do frameWith({}); audit("death") end
check(seenStates[Game.DEATH], "the death was drawn")

-- music in every state
for _, st in ipairs({ Game.TITLE, Game.MENU, Game.CARD, Game.PLAY, Game.WARP, Game.OVER }) do
    check(musicIn[st] == true, "a music loop plays in " .. st)
end

-- ------------------------------------------------------------ random input soak (SKILL 5: randomise)
math.randomseed(7)
local keys = { "up", "down", "left", "right", "a", "b" }
local soakErr = nil
local ok, err = pcall(function()
    for i = 1, 6000 do
        local b = {}
        for _, k in ipairs(keys) do
            local r = math.random()
            if r < 0.06 then b[k] = "just" elseif r < 0.25 then b[k] = "held" end
        end
        crankPos = (crankPos + math.random(-40, 40)) % 360
        docked = math.random() < 0.05
        frameWith(b)
        audit("soak")
    end
end)
check(ok, "6000 random frames run clean: " .. tostring(err))

-- ------------------------------------------------------------ launcher art (SDK: card 350x155, icon 32x32, launchImage 400x240)
local function pngSize(path)
    local fh = io.open(path, "rb")
    if not fh then return nil end
    local hdr = fh:read(24)
    fh:close()
    local function u32(i) local a, b, c, d = hdr:byte(i, i + 3); return ((a * 256 + b) * 256 + c) * 256 + d end
    return u32(17), u32(21)
end
local imagePath
for line in io.lines("source/pdxinfo") do imagePath = imagePath or line:match("^imagePath=(.+)$") end
check(imagePath == "images/launcher", "pdxinfo imagePath is images/launcher")
for name, wh in pairs({ card = { 350, 155 }, icon = { 32, 32 }, launchImage = { 400, 240 } }) do
    local w, h = pngSize("source/" .. (imagePath or "") .. "/" .. name .. ".png")
    check(w == wh[1] and h == wh[2], "launcher " .. name .. ".png is " .. wh[1] .. "x" .. wh[2])
end

-- ------------------------------------------- v0.2.0: date refresh, shake option
do
    local d9 = Rng.dayNumber(2026, 10, 9)
    nowDate = { year = 2026, month = 10, day = 10, hour = 0, minute = 1, second = 0 }
    check(type(playdate.gameWillResume) == "function", "main.lua installs gameWillResume")
    if playdate.gameWillResume then playdate.gameWillResume() end
    check(game.today == d9 + 1, "waking past midnight moves the daily to the new date")
    nowDate = { year = 2026, month = 10, day = 11, hour = 0, minute = 1, second = 0 }
    game.state = Game.MENU
    frameWith({})
    check(game.today == d9 + 2, "the menu reads the current date")

    -- the system menu stays within its 3 items; shake is a live checkmark
    local n = 0
    for _ in pairs(menuItems) do n = n + 1 end
    check(n <= 3, "system menu has at most 3 items")
    check(menuItems.shake ~= nil, "shake is a system-menu checkmark")
    if menuItems.shake then
        game.state = Game.MENU
        menuItems.shake.fn(false)
        check(store.options.shake == false, "unticking shake saves the option")
        fx.shake = 5
        frameWith({})
        local moved = false
        for _, c in ipairs(recorded) do
            if c.name == "setDrawOffset" and (c.args[1] ~= 0 or c.args[2] ~= 0) then moved = true end
        end
        check(not moved, "shake off: the screen never shakes")
        menuItems.shake.fn(true)
        fx.shake = 5
        frameWith({})
        moved = false
        for _, c in ipairs(recorded) do
            if c.name == "setDrawOffset" and (c.args[1] ~= 0 or c.args[2] ~= 0) then moved = true end
        end
        check(moved, "shake on: the screen shakes")
    end
end

do -- "title" in the system menu ends an arcade run, so its score reaches the board
    game:start("arcade", 2)
    game:_to(Game.PLAY)
    game.score = 987650
    local runs = store.totals.runs
    menuItems.title.fn()
    check(game.state == Game.OVER and store.totals.runs == runs + 1, "leaving an arcade run counts it")
    check(game.qualifies == true, "and offers its score a place on the board")
    for _ = 1, 30 do frameWith({}) end
end

do -- review 2026-12-24: leaving mid-run writes the run as pending; game over clears it
    check(type(playdate.gameWillPause) == "function" and type(playdate.gameWillTerminate) == "function"
        and type(playdate.deviceWillSleep) == "function", "main.lua installs pause, terminate and sleep")
    game:start("arcade", 2)
    game:_to(Game.PLAY)
    game.score = 4321
    for _, name in ipairs({ "gameWillPause", "deviceWillSleep", "gameWillTerminate" }) do
        saved = nil
        playdate[name]()
        check(saved ~= nil and saved.pending ~= nil and saved.pending.score == 4321
            and saved.pending.key == "arcade.pilot", name .. " writes the run in the air")
    end
    check(game.state == Game.PLAY and game.score == 4321, "leaving does not end or change the run")
    local runs = store.totals.runs
    menuItems.title.fn()
    for _ = 1, 3 do frameWith({}) end
    check(saved.pending == nil and store.totals.runs == runs + 1, "its own game over clears the pending run")
    saved = nil
    playdate.gameWillTerminate()
    check(saved ~= nil and saved.pending == nil, "quitting from the results leaves nothing pending")
end

print(string.format("test_render: %d checks, %d failed", checks, fails))
os.exit(fails == 0 and 0 or 1)
