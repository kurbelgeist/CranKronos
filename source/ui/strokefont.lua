-- A stroke alphabet, drawn with lines: the logo, the big score and the
-- initials are vector lettering, as the original's were. Plain Lua data plus
-- one draw function that takes a line callback, so tests can count strokes.
--
-- Glyphs live in a 4-wide, 6-tall cell (x 0..4, y 0..6, y down); each is a
-- list of polylines.

StrokeFont = {}

local G = {
    A = { { 0,6, 0,2, 2,0, 4,2, 4,6 }, { 0,4, 4,4 } },
    B = { { 0,6, 0,0, 3,0, 4,1, 4,2, 3,3, 0,3 }, { 3,3, 4,4, 4,5, 3,6, 0,6 } },
    C = { { 4,1, 3,0, 1,0, 0,1, 0,5, 1,6, 3,6, 4,5 } },
    D = { { 0,6, 0,0, 3,0, 4,1, 4,5, 3,6, 0,6 } },
    E = { { 4,0, 0,0, 0,6, 4,6 }, { 0,3, 3,3 } },
    F = { { 4,0, 0,0, 0,6 }, { 0,3, 3,3 } },
    G = { { 4,1, 3,0, 1,0, 0,1, 0,5, 1,6, 3,6, 4,5, 4,3, 2,3 } },
    H = { { 0,0, 0,6 }, { 4,0, 4,6 }, { 0,3, 4,3 } },
    I = { { 1,0, 3,0 }, { 2,0, 2,6 }, { 1,6, 3,6 } },
    J = { { 4,0, 4,5, 3,6, 1,6, 0,5 } },
    K = { { 0,0, 0,6 }, { 4,0, 0,3, 4,6 } },
    L = { { 0,0, 0,6, 4,6 } },
    M = { { 0,6, 0,0, 2,3, 4,0, 4,6 } },
    N = { { 0,6, 0,0, 4,6, 4,0 } },
    O = { { 1,0, 3,0, 4,1, 4,5, 3,6, 1,6, 0,5, 0,1, 1,0 } },
    P = { { 0,6, 0,0, 3,0, 4,1, 4,2, 3,3, 0,3 } },
    Q = { { 1,0, 3,0, 4,1, 4,5, 3,6, 1,6, 0,5, 0,1, 1,0 }, { 2,4, 4,6 } },
    R = { { 0,6, 0,0, 3,0, 4,1, 4,2, 3,3, 0,3 }, { 2,3, 4,6 } },
    S = { { 4,1, 3,0, 1,0, 0,1, 0,2, 1,3, 3,3, 4,4, 4,5, 3,6, 1,6, 0,5 } },
    T = { { 0,0, 4,0 }, { 2,0, 2,6 } },
    U = { { 0,0, 0,5, 1,6, 3,6, 4,5, 4,0 } },
    V = { { 0,0, 2,6, 4,0 } },
    W = { { 0,0, 0,6, 2,3, 4,6, 4,0 } },
    X = { { 0,0, 4,6 }, { 4,0, 0,6 } },
    Y = { { 0,0, 2,3, 4,0 }, { 2,3, 2,6 } },
    Z = { { 0,0, 4,0, 0,6, 4,6 } },
    ["0"] = { { 1,0, 3,0, 4,1, 4,5, 3,6, 1,6, 0,5, 0,1, 1,0 }, { 0,5, 4,1 } },
    ["1"] = { { 1,1, 2,0, 2,6 }, { 1,6, 3,6 } },
    ["2"] = { { 0,1, 1,0, 3,0, 4,1, 4,2, 0,6, 4,6 } },
    ["3"] = { { 0,0, 4,0, 2,2, 4,4, 4,5, 3,6, 1,6, 0,5 } },
    ["4"] = { { 3,6, 3,0, 0,4, 4,4 } },
    ["5"] = { { 4,0, 0,0, 0,3, 3,3, 4,4, 4,5, 3,6, 1,6, 0,5 } },
    ["6"] = { { 3,0, 1,1, 0,3, 0,5, 1,6, 3,6, 4,5, 4,4, 3,3, 0,3 } },
    ["7"] = { { 0,0, 4,0, 1,6 } },
    ["8"] = { { 1,3, 0,2, 0,1, 1,0, 3,0, 4,1, 4,2, 3,3, 1,3, 0,4, 0,5, 1,6, 3,6, 4,5, 4,4, 3,3 } },
    ["9"] = { { 4,3, 1,3, 0,2, 0,1, 1,0, 3,0, 4,1, 4,3, 4,5, 3,6, 1,6 } },
    [","] = { { 2,5, 2,6, 1,7 } },
    ["."] = { { 2,5, 2,6 } },
    ["'"] = { { 2,0, 2,2 } },
    ["-"] = { { 1,3, 3,3 } },
    [":"] = { { 2,1, 2,2 }, { 2,4, 2,5 } },
    ["/"] = { { 4,0, 0,6 } },
    ["!"] = { { 2,0, 2,4 }, { 2,6, 2,6 } },
    ["?"] = { { 0,1, 1,0, 3,0, 4,1, 4,2, 2,3, 2,4 }, { 2,6, 2,6 } },
    [" "] = {},
}
StrokeFont.GLYPHS = G

-- advance per glyph in cells (5 = 4 wide + 1 gap)
StrokeFont.ADVANCE = 5
StrokeFont.HEIGHT = 6

function StrokeFont.width(s, scale)
    return #s * StrokeFont.ADVANCE * scale - scale
end

-- draw(text, x, y, scale, line) -- line(x0, y0, x1, y1) is called per stroke.
-- Returns the number of strokes.
function StrokeFont.draw(s, x, y, scale, line)
    local n = 0
    local cx = x
    for ch in s:gmatch(".") do
        local g = G[ch:upper()] or G["?"]
        for _, poly in ipairs(g) do
            for i = 1, #poly - 2, 2 do
                line(cx + poly[i] * scale, y + poly[i + 1] * scale,
                     cx + poly[i + 2] * scale, y + poly[i + 3] * scale)
                n = n + 1
            end
            if #poly == 2 then line(cx + poly[1] * scale, y + poly[2] * scale,
                                    cx + poly[1] * scale, y + poly[2] * scale); n = n + 1 end
        end
        cx = cx + StrokeFont.ADVANCE * scale
    end
    return n
end

-- centred
function StrokeFont.drawCentered(s, cx, y, scale, line)
    return StrokeFont.draw(s, cx - StrokeFont.width(s, scale) / 2, y, scale, line)
end
