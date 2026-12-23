-- Music: a loop for every state (SKILL.md 8), on playdate.sound.sequence.
-- Patterns are plain tables of {step, midi, length} in 16ths. Each era plays
-- the flight loop in its own key (Const.ERA_KEY), so the warp is heard as a
-- key change; the flagship drops the loop to bass and drums; sfx land on the
-- same 16th grid in the same key (Music.when, Music.degree).

local snd <const> = playdate.sound

Music = {}

local STEPS_PER_S <const> = Const.BPM / 60 * 4          -- 16ths per second

-- A minor (MIDI): A2 45, C3 48, D3 50, E3 52, G3 55, A3 57, C4 60, D4 62, E4 64, G4 67, A4 69, C5 72
local PATTERNS = {
    title = {
        len = 64,
        bass = { {1, 45, 6}, {7, 45, 2}, {9, 48, 8}, {17, 43, 6}, {23, 43, 2}, {25, 47, 8},
                 {33, 45, 6}, {39, 45, 2}, {41, 50, 8}, {49, 52, 8}, {57, 40, 8} },
        lead = { {1, 69, 3}, {4, 72, 1}, {5, 76, 4}, {9, 74, 4}, {13, 72, 4}, {17, 71, 3}, {20, 72, 1}, {21, 74, 8},
                 {33, 69, 3}, {36, 72, 1}, {37, 76, 4}, {41, 79, 4}, {45, 76, 4}, {49, 74, 6}, {55, 72, 2}, {57, 71, 8} },
        kick = { 1, 9, 17, 25, 33, 41, 49, 57 }, snare = { 9, 25, 41, 57 }, hat = {},
    },
    flight = {
        len = 32,
        bass = { {1, 45, 2}, {3, 45, 1}, {4, 57, 1}, {5, 45, 2}, {7, 55, 1}, {8, 45, 1}, {9, 48, 2}, {11, 48, 1},
                 {12, 60, 1}, {13, 48, 2}, {15, 50, 2}, {17, 43, 2}, {19, 43, 1}, {20, 55, 1}, {21, 43, 2}, {23, 47, 2},
                 {25, 40, 2}, {27, 40, 1}, {28, 52, 1}, {29, 44, 2}, {31, 47, 2} },
        lead = { {1, 76, 2}, {3, 74, 1}, {4, 72, 1}, {5, 74, 4}, {13, 72, 2}, {15, 71, 2}, {17, 72, 6}, {25, 71, 2},
                 {27, 68, 2}, {29, 69, 4} },
        kick = { 1, 7, 9, 17, 23, 25 }, snare = { 5, 13, 21, 29 }, hat = { 3, 7, 11, 15, 19, 23, 27, 31 },
    },
    flagship = {
        len = 16,
        bass = { {1, 45, 1}, {2, 45, 1}, {3, 45, 1}, {4, 57, 1}, {5, 45, 1}, {6, 45, 1}, {7, 46, 1}, {8, 58, 1},
                 {9, 45, 1}, {10, 45, 1}, {11, 45, 1}, {12, 57, 1}, {13, 46, 1}, {14, 46, 1}, {15, 47, 1}, {16, 59, 1} },
        lead = {},
        kick = { 1, 5, 9, 13 }, snare = { 5, 13 }, hat = { 1, 3, 5, 7, 9, 11, 13, 15 },
    },
    results = {
        len = 32,
        bass = { {1, 45, 8}, {9, 53, 8}, {17, 48, 8}, {25, 52, 8} },
        lead = { {1, 69, 2}, {3, 72, 2}, {5, 76, 4}, {9, 77, 2}, {11, 76, 2}, {13, 72, 4}, {17, 72, 2}, {19, 76, 2},
                 {21, 79, 4}, {25, 76, 8} },
        kick = { 1, 17 }, snare = {}, hat = { 5, 13, 21, 29 },
    },
}

local seqs, current = {}, nil
Music.key = 0

local function instrument(wave, a, d, s, r, v)
    local syn = snd.synth.new(wave)
    syn:setADSR(a, d, s, r)
    syn:setVolume(v or 1)
    local inst = snd.instrument.new()
    inst:addVoice(syn)
    return inst
end

local function track(inst, notes, shift)
    local t = snd.track.new()
    t:setInstrument(inst)
    for _, n in ipairs(notes) do t:addNote(n[1], n[2] + (shift or 0), n[3], 1) end
    return t
end

local function drums(inst, steps, midi)
    local t = snd.track.new()
    t:setInstrument(inst)
    for _, s in ipairs(steps) do t:addNote(s, midi, 1, 1) end
    return t
end

local function build(p, shift, I)
    local s = snd.sequence.new()
    s:addTrack(track(I.bass, p.bass, shift))
    if #p.lead > 0 then s:addTrack(track(I.lead, p.lead, shift)) end
    if #p.kick > 0 then s:addTrack(drums(I.kick, p.kick, 36)) end
    if #p.snare > 0 then s:addTrack(drums(I.snare, p.snare, 60)) end
    if #p.hat > 0 then s:addTrack(drums(I.hat, p.hat, 90)) end
    s:setTempo(STEPS_PER_S)
    s:setLoops(1, p.len, 0)
    return s
end

function Music.init()
    local I = {
        bass  = instrument(snd.kWaveSquare, 0.005, 0.1, 0.5, 0.05, 0.5),
        lead  = instrument(snd.kWaveTriangle, 0.01, 0.18, 0.45, 0.1, 0.45),
        kick  = instrument(snd.kWaveSine, 0.001, 0.11, 0, 0.02, 0.9),
        snare = instrument(snd.kWaveNoise, 0.001, 0.07, 0, 0.03, 0.45),
        hat   = instrument(snd.kWaveNoise, 0.001, 0.018, 0, 0.01, 0.2),
    }
    seqs.title = build(PATTERNS.title, 0, I)
    seqs.results = build(PATTERNS.results, 0, I)
    for era, shift in ipairs(Const.ERA_KEY) do
        seqs["flight" .. era] = build(PATTERNS.flight, shift, I)
        seqs["flagship" .. era] = build(PATTERNS.flagship, shift, I)
    end
end

--- Switch loops; a name already playing keeps playing (a phase change never
--- cuts to silence). `era` sets the key the sfx play in.
function Music.play(name, era)
    if era then Music.key = Const.ERA_KEY[era] or 0 end
    if name == current or not seqs[name] then return end
    if current and seqs[current] then seqs[current]:stop() end
    current = name
    if Music.enabled ~= false then seqs[name]:play() end
end

function Music.stop()
    if current and seqs[current] then seqs[current]:stop() end
    current = nil
end

function Music.current() return current end

function Music.setEnabled(on)
    Music.enabled = on
    local s = current and seqs[current]
    if s then if on then s:play() else s:stop() end end
end

--- The next 16th boundary: sfx scheduled there land on the beat.
function Music.when()
    local t = snd.getCurrentTime()
    local step = 1 / STEPS_PER_S
    return t + (step - (t % step)) % step
end

--- MIDI note of scale degree k (1-based, wraps up an octave), in the era's key.
function Music.degree(k)
    local n = #Const.SCALE
    local o = (k - 1) // n
    return Const.SCALE[(k - 1) % n + 1] + 12 * o + Music.key
end

Music.PATTERNS = PATTERNS
