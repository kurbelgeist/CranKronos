# Reference rules: 1982 time-travel dogfight arcade game (homage source)

Research date 2026-10-09. The original is called "TP" below so the name stays out of the code
(see Banned words). Tags: [P-MAN] Centuri service manual 901-2160 (game-description
pages); [P-KIT] Konami conversion-kit instruction manual (DIP sheet only); [M] MAME
`timeplt.cpp`; [S-WP] Wikipedia; [S-HG] Hardcore Gaming 101; [S-AH] arcade-history.com;
[S-RM] Stefan Wessels' 2024 open-source remake (StewBC/Time-Pilot), a careful
re-implementation and not ROM-derived, so it is the weakest source. **GAP** means the
sources are silent or disagree.

Unreachable: StrategyWiki (Cloudflare 403 on every URL), the retrogames.com tips page
(connection refused), the retrogamerdaz guide (DNS failure), and the extralives blog
(connection dropped). A search snippet quoted retrogames values; those are listed as a
conflict below. No original flyer text was found on archive.org, so there is no [P-FLY].

## 1. Hardware and controls
- One 8-way joystick and one button ("Fire"). Cocktail cabinets have a second set. [P-MAN][M]
- Vertical monitor (ROT90), 224x256. [M][S-RM]
- **Joystick semantics:** the stick sets the *desired* heading. The plane turns toward it
  "smoothly" and fairly slowly, through the short way round, and does not snap. It fires
  only along its nose. [S-HG] The remake works the same way: each tick it steps the angle
  ±1 toward the stick direction, taking the shorter arc. [S-RM]
- **Heading count: GAP.** The common "16 directions" figure is not stated by any source
  I could reach. The remake uses 32 internal angle steps with 16 sprite frames
  (`& 31`, frame = heading>>1). The Arcade Archives store copy says "360°". Best guess:
  16 visible headings, finer internal steps.
- **Fire behaviour: GAP.** The manual only says you "shoot ... using Fire button". In the
  remake one press fires a 3-shot burst (one bullet every 8 frames over a 24-frame
  timer), and holding the button does not auto-repeat. [S-RM] The arcade has no
  documented on-screen shot limit. [M] has an "Infinite Shots" cheat DIP, but only on
  another game in the same driver file, so it does not apply here.

## 2. Camera, scrolling, clouds
- The player's plane is always at screen centre. The world, meaning sky, clouds, enemies
  and shots, scrolls opposite to the heading, and the plane never stops moving.
  [S-WP][S-AH][P-MAN]
- Airspace is unbounded in every direction. [S-WP]
- **Clouds are drawn both behind and in front of the sprites.** MAME draws the tilemap
  in two passes, category 0, then sprites, then category 1 (attr bit 0x10). Some cloud
  tiles therefore cover planes and bullets. The cloud *sprites* are multiplexed: the CPU
  reads the scanline and draws each one twice, 128 px apart. [M]
- **Three cloud depths** in the remake: one layer below the enemies, one between, and
  one above the player (LAYER_CLOUDS0/1/2). [S-RM] The arcade's exact layer count is a
  **GAP**, but [M] does confirm the over/under split.
- The 2001 stage uses a dark sky with asteroids or debris in place of clouds
  ("ASTROS" layers in [S-RM]; dark sky per [S-HG]).

## 3. Eras (stage loop)
Manual round text [P-MAN], verbatim where quoted:

| # | Year | Enemy fighters | Extra threat | Mothership (manual wording) | Common name (secondary) |
|---|------|---------------|--------------|-----------------------------|-------------------------|
| 1 | A.D. 1910 | biplanes, "coming from random directions" | shoot, and throw "hand grenades when close to you" (bombs) | "a giant airballoon shooting at you" | blimp / zeppelin (GAP) |
| 2 | A.D. 1940 | monoplane fighters | "middle size bombers ... aiming constantly at your plane", 4 hits, 1,500 pts | "large bomber" | B-25 (GAP, unverified) |
| 3 | A.D. 1970 | helicopters | "using homing missiles" | "large one" (large helicopter) | CH-47-like twin-rotor (GAP) |
| 4 | A.D. 1982 | jet fighters, faster, "random direction attacks" | "shooting and launching homing missiles" | "modern large jet bomber" | B-52 (giantbomb) |
| 5 | A.D. 2001 | "Great number of U.F.O.'s ... changing their angles of attack" | "two types of 'Alien Weapons'" | "a superfortress U.F.O." that "can not be so easily destroyed" | mothership |

- Era 4 year: the manual and [S-AH] say **1982**. [S-HG] says 1984, and [S-WP] says
  "1982/1983", which suggests later revisions changed the label. **GAP.** Use 1982.
- Era 1 has bombs and no missiles. Era 2 has no missiles; [S-AH] says it is the best
  stage for parachute farming for that reason. Eras 3 and 4 have homing missiles.
  [P-MAN][S-AH] Matching the remake: bombs only in 1910, the mid-bomber only in 1940,
  homing rockets in 1970/1982, and "space bullets" plus a spinning boomerang in 2001
  (the boomerang is the second alien weapon). [S-RM]
- **Loop:** "Round 6 is identical with Round 1, but the number of planes attacking you,
  the speed and number of shots and grenades are gradually increased." Rounds 7, 8 and
  on keep getting harder. [P-MAN] The game ends when no planes remain.
- The GBA port adds a hidden 1,000,000 BC era with pterodactyls. It is not in the arcade
  game, so do not copy it. [S-WP][S-HG]

## 4. Stage flow
- "Advance to next stage by destroying **56 enemies** and **7 hits** on 'Mother Ship'."
  [P-MAN]
- **Progress gauge:** at the bottom right the arcade shows **7 plane icons, each worth 8
  kills** (7x8 = 56). [S-RM README][S-WP "bar at the bottom right"]
- When the gauge fills, the mothership appears. It crosses the screen horizontally (the
  remake moves it as a "horizontal flyer"). Tip: "wait for Mother Ships to pass, then
  fire at them from behind". [S-AH]
- Boss hit count: 7 per the manual. The remake uses `LEVELBOSS_HEALTH 8`. Treat 7 as
  canonical. The boss "shooting at you" is stated for 1910 only; what the other bosses
  fire is a **GAP**. The manual never says bosses drop bombs.
- **Ramming the mothership** counts as beating it and advances the stage (the player
  dies too). Ramming any enemy counts as a kill. [S-AH tips]
- **Time warp:** after the boss, the stage clears and the game warps to the next era.
  Wording is "warping to the next period" [S-HG], and the remake has a LAYER_WARP effect
  [S-RM]. The visual and audio details are a **GAP**. See sound below.
- **Parachutists:** "one to five parachutes will appear" per stage. You "dock with them"
  by flying into them. [P-MAN]
- **Formations:** enemies arrive in waves. Wiping out a whole wave scores 2,000. [P-MAN
  scoring art][S-AH][S-RM] Wave size is a **GAP**: the manual art shows a small V of
  about 5 planes, and squadrons of 5 are commonly cited but unconfirmed.

## 5. Scoring
| Target | Points | Source |
|--------|--------|--------|
| Each fighter (biplane / monoplane / helicopter / jet / UFO) | 100 | [P-MAN][S-AH] |
| Bomb / homing missile shot down | 100 | [S-AH] (manual silent) |
| Complete formation destroyed | 2,000 | [P-MAN][S-AH] |
| Middle-size bomber (1940 only, 4 hits) | 1,500 | [P-MAN][S-AH] |
| Parachutist | 1st 1,000, 2nd 2,000 ... rising by 1,000, capped at 5,000 | [P-MAN "1st 1,000 PTS. 2nd 2,000 PTS....ETC."][S-AH][S-RM] |
| Mothership | 3,000 | [P-MAN][S-AH] |

- Conflict: the unreachable retrogames page is quoted as giving "300 for era-5 missile"
  and a "4,000 parachute cap". **GAP.** Use 100 and 5,000.
- Whether the parachute ladder resets per stage or on death: **GAP**.

## 6. Lives and extends (DIP switches)
| Setting | Values (default *) | Source |
|---------|--------------------|--------|
| Planes | 3*, 4, 5, 255 | [P-KIT][M] |
| Bonus | A*: 10,000 then every 50,000; B: 20,000 then every 60,000 | [P-KIT][P-MAN][M] |
| Difficulty | 8 levels, 1 (easy) to 8 (difficult); default 4 | [P-KIT][M] |
| Attract music | on* / off | [P-KIT][M "Demo Sounds"] |
- The manual's extend list reads "10,000 points, 60,000 points and each additional
  50,000" (setting A). [P-MAN]
- [S-WP] says extends stop at 960,000, after which the game is "survival of the
  fittest". Unverified elsewhere.
- Konami's DIP sheet says the factory difficulty "should remain as it is". [P-KIT]

## 7. Enemy behaviour (what's documented)
- Fighters enter from screen edges in waves or loose streams, "random directions". They
  fire aimed bullets. 1910 biplanes also drop grenades or bombs when close. [P-MAN]
- Era 4 jets are faster. Era 5 UFOs "change their angles of attack". [P-MAN]
- **Homing missiles** (1970/1982): they steer toward the player. In the remake each one
  re-aims every 16 frames at a slower speed than bullets, and only a capped number can
  be tracked at once. Counters: "keep firing at homing missiles, or move so they leave
  the screen". [S-AH][S-RM] Every projectile can be shot, 100 pts. [S-AH]
- "Moving diagonally makes you harder to hit". "Spin 180 degrees quickly to shoot
  enemies behind you". [S-AH]
- Enemy bullet counts and fire rates per difficulty: **GAP** (ROM-only).

## 8. HUD and attract
- Vertical screen: score / hi-score at the top, and the progress-plane gauge plus
  reserve planes at the bottom. The era year is announced at stage start ("A.D. 1910"
  style; [S-RM] has a stage-announce timer). The remake moved stats sideways for
  horizontal screens. The original also shows a loop-count indicator. [S-RM README]
  Exact layout: **GAP** (no screenshot was checked).
- Attract mode has demo play with switchable music (DIP). [P-KIT]
- **Sound:** composer Masahiro Inoue. [S-WP] Hardware is the same sound board as Pooyan
  (AY-3-8910 PSG). [M] Remake cue list: bomb, rocket launch, rocket fly loop, explosions,
  and warp. [S-RM] The specific warp jingle and start-of-stage tune are a **GAP**; do
  not transcribe the melodies anyway.

## 9. Credits, ports, rights (for the ban list and positioning)
- Designed by Yoshiki Okamoto (his first game). [S-WP][S-AH] Japan release Nov 1982,
  worldwide Jan 1983. US distribution by Centuri; Atari licensed the PAL release (a
  separate MAME set exists); Karateco in France. [S-WP][M]
- Ports: Atari 2600 and ColecoVision (Coleco, 1983); MSX (Konami, 1983). Later
  compilations: Konami Arcade Classics (PS1 1999), Konami Collector's Series: Arcade
  Advanced (GBA 2002), i-mode (2004), Oretachi Geasen Zoku (PS2 2005), Xbox Live Arcade
  (2006), Konami Classics Series: Arcade Hits (DS). [S-WP][S-AH]
- Sequels and relatives: *Time Pilot '84* (arcade 1984), *Time Pilot '95* (bonus game
  in Ganbare Goemon Kirakira Douchuu), *Time Ace* (DS 2007). Clones: Space Pilot,
  Vector Pilot. [S-WP][S-HG]
- **Rights:** Konami still holds the trademark and IP; the kit manual says "TIME PILOT™
  and KONAMI® are the trademarks of Konami". Konami licenses Hamster's **Arcade
  Archives** release: Switch/PS4 in **April 2019** per store listings. [S-WP] says 2021,
  which is likely confused with *Time Pilot '84*'s AA release (May 2021). Konami
  actively re-sells the game, so avoid its name, logo, sprites and music.

## 10. Suggested 1-bit / crank divergences
- **Crank = heading.** Map the crank angle directly to the target heading (32 steps
  internally, 16 drawn). Keep the original's limited turn rate, so the crank sets
  intent and the plane eases toward it. The d-pad stays as a fallback. A held button
  fires bursts.
- Landscape 400x240 instead of a vertical screen. Put the HUD in a side or top strip
  and keep the plane centred in the play area. A wider view needs higher spawn density
  to keep the pressure equivalent.
- 1-bit clouds: dithered (50% / 25%) shapes. Use a foreground layer that genuinely
  hides enemies, which the original does too. Make 2001 a black sky with white debris
  to invert the palette.
- Era identity through silhouette, not colour: biplane, monoplane, rotor, swept jet,
  saucer.
- Show the 7-icon x 8-kill gauge exactly as the original does; it is the core loop.
- Parachute ladder 1k to 5k and a 2k wave bonus are worth keeping, with fresh numbers
  if desired. Extends at 10k, then every 50k.
- Rename every era's boss and avoid real aircraft type names (B-25/B-52/CH-47) on screen.
- Warp transition: a 1-bit speed-line tunnel with an original sound cue.

## 11. Banned words (never in game text, page copy, filenames or metadata)
Time Pilot, TimePilot, Time Pilot '84, Time Pilot '95, Time Ace, Konami, Centuri,
Atari (as licensee), Karateco, Hamster, Arcade Archives, Yoshiki Okamoto, Coleco,
"Mother-Ship" (the manual's spelling; prefer an original term), Space Pilot, Vector Pilot.
Avoid the exact "A.D. 1910"-style year card if it would read as a copy; using years
alone is fine.

## Sources
- [P-MAN] Centuri "Time Pilot Service Manual (901-2160)": https://archive.org/details/time_pilot_service_manual_901-2160_ptm
  (text: https://archive.org/download/time_pilot_service_manual_901-2160_ptm/Time_Pilot_Service_Manual_(901-2160)_djvu.txt)
- [P-MAN] Cocktail service manual (same game text): https://archive.org/details/arcademanual_timepilot-cocktail
- [P-KIT] Konami conversion-kit manual: https://archive.org/details/ArcadeGameManualTimepilot and https://archive.org/details/time_pilot_conversion_kit_ptm
- [M] MAME driver: https://github.com/mamedev/mame/blob/master/src/mame/konami/timeplt.cpp ; konamipt.h (8-way, 1 button)
- [S-WP] https://en.wikipedia.org/wiki/Time_Pilot
- [S-HG] http://www.hardcoregaming101.net/time-pilot/
- [S-AH] https://www.arcade-history.com/?n=time-pilot-model-gx393&page=detail&id=2906
- [S-RM] https://github.com/StewBC/Time-Pilot (README + TimePilot-16bit-C/src/{globals.h,ai.c,input.c})
- Store dates: https://www.dekudeals.com/items/arcade-archives-time-pilot ; https://store.playstation.com/en-hk/concept/233471
- Giant Bomb (B-52 era-4 boss): https://giantbomb.com/wiki/Games/Time_Pilot
- Unreachable: https://strategywiki.org/wiki/Time_Pilot (403), http://tips.retrogames.com/gamepage/timepilot.html, https://retrogamerdaz.com/time-pilot-arcade/, https://extralives.wordpress.com/2015/03/03/traveling-through-time-in-the-arcades-time-pilot/
