-- CranKronos constants: an homage to a 1982 time-travelling dogfight arcade game.
--
-- Plain Lua on purpose: never touches the `playdate` global, so the headless
-- tests can `dofile` it directly.
--
-- Tags: ARCADE = sourced (research/rules.md; [P-MAN] Centuri service manual,
-- [P-KIT] Konami kit manual, [M] MAME); SEC = secondary source only;
-- TUNING = ours (a gap in the sources, or a 400x240 / crank adaptation).
-- build_sorties.py copies the values its checks depend on, and
-- test_build_sorties.py runs this file to prove the copies agree.

Const = {}

Const.SCREEN_W = 400
Const.SCREEN_H = 240
Const.FPS      = 30
Const.CX, Const.CY = 200, 124             -- the plane, always (ui/view.lua is the only projection)

-- ------------------------------------------------------------ the plane
-- ARCADE: the plane sits at the centre, never stops, turns gradually toward
-- the stick's direction the short way round, and fires along its nose
-- [S-HG][S-RM]. The crank is that desired heading at full resolution.
Const.SPEED        = 84                   -- TUNING: px/s through the world
Const.TURN_RATE    = 300                  -- TUNING: deg/s the plane can bank toward the crank's heading
Const.DPAD_TURN    = 200                  -- TUNING: deg/s while left/right is held (crank docked)
Const.DPAD_LEAD    = 40                   -- TUNING: how far the wanted heading may run ahead of the nose
Const.SHOT_SPEED   = 330                  -- TUNING: px/s on top of the plane's own speed
Const.SHOT_LIFE    = 0.62                 -- TUNING: s (range ~250 px, past the screen's short edge)
Const.SHOT_EVERY   = 0.13                 -- TUNING: s between autofire shots (GAP: fire rate unsourced)
Const.SHOT_MAX     = 6                    -- TUNING: player shots in the air (GAP)
Const.R_PLAYER     = 8                    -- TUNING: collision radius, px: the 40 px sprite's core (a kind hitbox)
Const.INVULN_S     = 2.0                  -- TUNING: after a respawn
Const.DEATH_S      = 1.6                  -- TUNING: the spin-out before the next plane

-- ------------------------------------------------------------ the eras
-- ARCADE [P-MAN]: 1910 biplanes that throw grenades when close and an airship
-- that shoots; 1940 monoplanes and a 4-hit mid bomber (1,500); 1970
-- helicopters with homing missiles; 1982 jets, faster, with missiles; 2001
-- UFOs that change their angle of attack, with two alien weapons.
-- `kind` names art; `fighter` is the per-era fighter tuning (TUNING: speeds,
-- turn rates and fire cadence are unsourced).
Const.ERAS = {
    { year = 1910, enemy = "biplane", boss = "blimp",     ship = "racer",
      fighter = { speed = 62, turn = 70, fire = 3.4 }, bombs = true },
    { year = 1940, enemy = "mono",    boss = "bomber",    ship = "earlyjet",
      fighter = { speed = 74, turn = 85, fire = 3.0 }, midBomber = true },
    { year = 1970, enemy = "heli",    boss = "twinrotor", ship = "swept",
      fighter = { speed = 66, turn = 110, fire = 3.0 }, missiles = true },
    { year = 1982, enemy = "jet",     boss = "bigjet",    ship = "wing",
      fighter = { speed = 104, turn = 80, fire = 2.6 }, missiles = true },
    { year = 2001, enemy = "ufo",     boss = "mother",    ship = "ring",
      fighter = { speed = 88, turn = 0, fire = 2.4 }, jinks = true, boomerang = true },
}

Const.KILLS_PER_STAGE = 56                -- ARCADE: "destroying 56 enemies" [P-MAN]
Const.GAUGE_ICONS     = 7                 -- ARCADE: 7 plane icons x 8 kills [S-WP][S-RM]
Const.BOSS_HITS       = 7                 -- ARCADE: "7 hits on the Mother Ship" [P-MAN]
Const.BOSS_SPEED      = 46                -- TUNING: px/s, a slow crossing [S-AH: "wait for them to pass"]
Const.BOSS_FIRE       = 1.6               -- TUNING: s between flagship shots (GAP for 1940+)
Const.R_FIGHTER       = 9                 -- TUNING: for collisions; shots use R_FIGHTER + 3
Const.R_BOSS          = 34                -- TUNING: the 1.7x flagship's hull
Const.R_PARA          = 14                -- TUNING: "dock with them" [P-MAN]
Const.WARP_S          = 3.0               -- TUNING: the warp ceremony

-- ------------------------------------------------------------ the field
-- TUNING: the landscape screen is wider than the cabinet's, so spawns sit on
-- a ring just past the screen's corners and the density is raised (rules §10).
Const.SPAWN_R        = 250                -- px from the plane: just off the corners
Const.DESPAWN_R      = 520                -- px: a straggler this far out is gone
Const.MAX_FIGHTERS   = 7                  -- base cap on screen (+1 per loop, capped)
Const.SPAWN_EVERY    = 1.15               -- s between single fighters
Const.FORMATION_N    = 5                  -- GAP: "a small V of about 5" [P-MAN art]
Const.FORMATION_EVERY = 9.0               -- s between formations
Const.MISSILE_EVERY  = 5.4                -- s between homing missiles (1970, 1982)
Const.MISSILE_SPEED  = 100                -- px/s: faster than you, so you turn into it and shoot
Const.MISSILE_TURN   = 78                 -- deg/s: a hard bank shakes it off
Const.MISSILE_LIFE   = 7.0                -- s
Const.BULLET_SPEED   = 128                -- px/s, enemy shots
Const.BULLET_LIFE    = 2.6
Const.BOMB_SPEED     = 28                 -- px/s, 1910 grenades: slower than you, so you can fly clear
Const.BOMB_LIFE      = 2.2
Const.BOMB_RANGE     = 80                 -- px: biplanes throw grenades when this close [P-MAN]
Const.FIRE_RANGE     = 230                -- px: fighters only shoot when roughly on screen
Const.PARA_PER_STAGE = { 1, 5 }           -- ARCADE: "one to five parachutes" [P-MAN]
Const.PARA_SPEED     = 12                 -- px/s drift
Const.MIDBOMBER_EVERY = 16                -- s (1940)
Const.MIDBOMBER_HITS = 4                  -- ARCADE [P-MAN]

-- ------------------------------------------------------------ scoring
Const.PTS = {
    fighter   = 100,                      -- ARCADE [P-MAN]
    shot      = 100,                      -- ARCADE: bombs and missiles [S-AH]
    formation = 2000,                     -- ARCADE: a whole formation [P-MAN]
    midbomber = 1500,                     -- ARCADE [P-MAN]
    boss      = 3000,                     -- ARCADE [P-MAN]
}
Const.PARA_PTS = { 1000, 2000, 3000, 4000, 5000 }  -- ARCADE: 1st 1,000, 2nd 2,000 ... cap 5,000 [P-MAN]

-- ARCADE: 3 planes; extends at 10,000, then every 50,000 [P-KIT][P-MAN].
-- Fixed thresholds (SKILL 7), generated far enough out that nobody runs out.
Const.EXTENDS = { 10000 }
for i = 1, 40 do Const.EXTENDS[#Const.EXTENDS + 1] = 10000 + 50000 * i end

-- ------------------------------------------------------------ the loop (overtime, SKILL 7)
-- ARCADE: round 6 is round 1 with more planes, more speed, more shots [P-MAN].
-- Every dial keeps climbing per loop, capped so the physics stays sane.
Const.LOOP_SPEED = 0.08                   -- +8% fighter and missile speed per loop
Const.LOOP_FIRE  = 0.14                   -- +14% fire cadence per loop
Const.LOOP_CAP   = 6                      -- loops past this add nothing more

-- ------------------------------------------------------------ difficulty
Const.DIFFS = {
    { id = "cadet", name = "Cadet", lives = 5, speed = 0.85, fire = 0.7, board = true },
    { id = "pilot", name = "Pilot", lives = 3, speed = 1.0,  fire = 1.0, board = true },   -- the cabinet
    { id = "ace",   name = "Ace",   lives = 3, speed = 1.15, fire = 1.3, board = true },
    { id = "zen",   name = "Zen",   lives = 0, speed = 0.85, fire = 0.6, board = false },  -- no deaths, no board
}

-- ------------------------------------------------------------ juice (SKILL 8: one tier table)
-- shake px, hit-stop frames and the note count rise together, keyed by event
-- rarity: the thing that happens hundreds of times a run is the quietest.
Const.TIERS = {
    fire      = { shake = 0, hold = 0, notes = 0 },
    kill      = { shake = 1, hold = 0, notes = 1 },
    shot      = { shake = 0, hold = 0, notes = 1 },
    para      = { shake = 0, hold = 0, notes = 2 },
    formation = { shake = 2, hold = 2, notes = 3 },
    midbomber = { shake = 3, hold = 2, notes = 3 },
    boss_hit  = { shake = 2, hold = 1, notes = 1 },
    death     = { shake = 5, hold = 4, notes = 3 },
    boss_down = { shake = 6, hold = 6, notes = 4 },
    warp      = { shake = 4, hold = 0, notes = 5 },
}

-- ------------------------------------------------------------ ranks (a ladder with the next rung shown)
Const.RANKS = {
    { score = 0,       name = "Cadet of 1910" },
    { score = 20000,   name = "Flyer of 1910" },
    { score = 50000,   name = "Ace of 1940" },
    { score = 100000,  name = "Ace of 1970" },
    { score = 180000,  name = "Ace of 1982" },
    { score = 300000,  name = "Ace of 2001" },
    { score = 500000,  name = "Time Ace" },
    { score = 1000000, name = "Chronaut" },
}

-- ------------------------------------------------------------ meta
Const.CARD_S     = 1.8                    -- the era card
Const.TABLE_SIZE = 5
Const.MENU_DEG   = 40                     -- crank degrees per menu step
Const.LETTER_DEG = 15                     -- crank degrees per initials letter

-- ------------------------------------------------------------ music (SKILL 8)
-- One loop per state; each era plays in its own key (the warp changes key),
-- and the sfx land on the loop's 16th grid in that key.
Const.BPM = 132
Const.SCALE = { 57, 59, 60, 62, 64, 65, 67, 69 }      -- A natural minor, MIDI
Const.ERA_KEY = { 0, 3, 5, 7, 10 }                     -- semitones up per era: A, C, D, E, G minor
