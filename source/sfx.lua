-- Sound effects: percussion over the loop. Every cue is quantised to the
-- next 16th (Music.when) and pitched in the era's key, so a dogfight plays
-- as a drum fill (SKILL.md 8). Mechanically different events sound
-- different: your gun (a dry tick), a kill (a tom on the beat), a missile
-- launch (a klaxon you must hear), a rescue (a rising pair), a formation (an
-- arpeggio), the flagship (a riser, then thuds per hit). A synth is one
-- voice: runs are SCHEDULED with playMIDINote(..., when).

local snd <const> = playdate.sound

Sfx = {}

local V = {}

local function voice(wave, d, s, r, v)
    local syn = snd.synth.new(wave)
    syn:setADSR(0, d or 0.06, s or 0, r or 0.04)
    syn:setVolume(v or 1)
    return syn
end

function Sfx.init()
    V.gun    = voice(snd.kWaveSquare, 0.02, 0, 0.01, 0.18)
    V.tom    = voice(snd.kWaveTriangle, 0.12, 0, 0.05, 0.8)
    V.boom   = voice(snd.kWaveNoise, 0.3, 0, 0.1, 0.5)
    V.crack  = voice(snd.kWaveNoise, 0.05, 0, 0.02, 0.3)
    V.chime  = voice(snd.kWaveTriangle, 0.16, 0.2, 0.1, 0.6)
    V.chime2 = voice(snd.kWaveTriangle, 0.16, 0.2, 0.1, 0.45)
    V.run    = voice(snd.kWaveSquare, 0.09, 0.2, 0.05, 0.4)
    V.klax   = voice(snd.kWaveSawtooth, 0.12, 0.4, 0.05, 0.3)
    V.low    = voice(snd.kWaveSawtooth, 0.35, 0.4, 0.2, 0.5)
    V.tick   = voice(snd.kWaveSquare, 0.015, 0, 0.01, 0.25)
end

local STEP <const> = 60 / Const.BPM / 4

local function note(v, midi, vol, len, when)
    if v then v:playMIDINote(midi, vol or 0.6, len or 0.08, when or Music.when()) end
end

local function run(v, degrees, vol, len)
    local t = Music.when()
    for i, k in ipairs(degrees) do note(v, Music.degree(k), vol, len, t + (i - 1) * STEP) end
end

function Sfx.fire()          note(V.gun, Music.degree(8) + 12, 0.25, 0.02) end
function Sfx.enemyFire()     note(V.crack, 76, 0.18, 0.03) end
function Sfx.kill()          note(V.tom, Music.degree(1), 0.75, 0.1); note(V.crack, 50, 0.25, 0.05) end
function Sfx.shotDown()      note(V.tom, Music.degree(5), 0.55, 0.06) end
function Sfx.foeHit()        note(V.tick, Music.degree(3), 0.35, 0.03) end
function Sfx.para(n)         run(V.chime, { 1 + n, 3 + n }, 0.55, 0.1) end
function Sfx.formation()     run(V.chime, { 1, 3, 5, 8 }, 0.6, 0.1); note(V.chime2, Music.degree(1) - 12, 0.4, 0.4) end
function Sfx.gauge(icons)    note(V.chime2, Music.degree(icons), 0.4, 0.08) end
function Sfx.missile()       local t = Music.when(); note(V.klax, 81, 0.4, 0.1, t); note(V.klax, 76, 0.4, 0.1, t + 2 * STEP) end
function Sfx.bossSpawn()     run(V.run, { 1, 2, 3, 4, 5, 6, 7, 8 }, 0.45, 0.06); note(V.low, Music.degree(1) - 24, 0.5, 0.8) end
function Sfx.bossHit(hits)   note(V.boom, 40, 0.35, 0.08); note(V.tom, Music.degree(8 - hits), 0.6, 0.08) end
function Sfx.bossDown()      run(V.run, { 8, 5, 3, 1 }, 0.5, 0.1); note(V.boom, 36, 0.6, 0.5) end
function Sfx.warp()          run(V.chime, { 1, 3, 5, 8, 10 }, 0.6, 0.12); note(V.low, Music.degree(1) - 12, 0.4, 1.2) end
function Sfx.death()         run(V.low, { 5, 3, 1 }, 0.55, 0.18); note(V.boom, 34, 0.6, 0.4) end
function Sfx.extend()        run(V.chime, { 5, 8, 5, 8 }, 0.55, 0.08) end
function Sfx.feat()          run(V.chime2, { 3, 5, 8 }, 0.5, 0.1) end
function Sfx.beat(n)         note(V.chime, Music.degree(n * 2 - 1), 0.5, 0.1) end
function Sfx.stamp()         note(V.tom, Music.degree(1) - 12, 0.7, 0.12) end
function Sfx.move()          note(V.tick, Music.degree(5), 0.2, 0.015) end
function Sfx.select()        note(V.tick, Music.degree(8), 0.35, 0.02) end
function Sfx.clockOut()      run(V.low, { 3, 2, 1 }, 0.4, 0.15) end
function Sfx.done()          run(V.chime, { 1, 5, 8, 12 }, 0.6, 0.1) end
