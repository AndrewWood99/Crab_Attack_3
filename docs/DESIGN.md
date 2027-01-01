# Crab Attack 3: Design Document

> **Source of truth for the game.** Andrew owns this document. Features get discussed and written here *before* they get coded.
> *(Personal project — not for distribution; no asset licensing restrictions.)*

## Pitch
A 2D top-down spaceship vs. giant crab boss game built in LÖVE (Lua). Inspired by *Crab Attack 2* (Scratch) and mechanically akin to the *Metal Slug 3* space level (with significant departures). The player maneuvers a small ship, dodges escalating boss attacks, and dismantles the crab component by component across a continuous, music-synchronized 8-stage story arc.

---

## 1. Core Feel, Framing & Controls
- **Aspect ratio & virtual resolution:** Classic **4:3** arcade/CRT landscape (`960×720` virtual resolution; `push` scales cleanly to any monitor with crisp black sidebars on widescreen and native fit on an upright 4:3 CRT).
  - **Sizing & room to play:** Tight, action-packed framing so the crab commands the top ~half of the screen and a claw swipe forces the player to clear that whole side of the playfield. All gameplay bounds, spawns, and sway ranges are expressed relative to `VIRTUAL_WIDTH` / `VIRTUAL_HEIGHT` so resolution can still be tuned freely.
- **Screen-edge clipping:**
  - **Player ship:** May clip up to ~**1/3** of its width/height off any screen edge (tunable constant) so the player has extra dodging room near walls without losing sight of the ship.
  - **Boss crab:** May overhang the left/right screen edges by a tunable amount (`BOSS_SIDE_OVERHANG`) during its side-to-side sway to give it wider travel while keeping all targetable parts visible and damageable.
- **Controls:**
  - **Gameplay:** Arrow keys **and** WASD. Pure movement only — crisp, instant response (no inertia/drift, normalized diagonal speed). No dash, dodge, or focus/slow button for now (easy to add later if playtesting calls for it).
  - **Menus:** Arrow keys / WASD + Enter, **and** mouse click/hover.
- **Diegetic / Zero-HUD philosophy:** No health bars (player or boss), no score table, no timer.
  - Player HP (on Easy, 3 HP) is shown by applying the gray damaged filter progressively to **1/3, 2/3, and the whole ship** as HP drops.
  - Active shield is shown as a **blue outline** around the player ship (or a **thicker purple outline** in Free Play).
  - Boss damage is shown via Metal Slug hit-flash and damaged/disabled component visuals.

---

## 2. Player Ship, Weapons, Pickups & Difficulty

### Weapons & Firepower Progression
- **Always-on auto-fire** straight ahead. Zero separate weapon buttons — all upgrades fire automatically nonstop. No temporary weapon upgrades.
- **Main shot stream (Levels 1 → 5):** Starts as a single stream (`1`). Each **Firepower Pickup** permanently adds `+1` stream (double, triple, quadruple, quintuple), capped at `5`.
- **Stage 6 NPC-merge upgrade:** Adds an independent, fixed secondary weapon (higher damage, lower fire rate, potentially curving around the main shots) alongside the main stream, plus increased ship speed. Does **not** scale with the 1–5 stream pickups.
- **Hitbox:** Forgiving circular hitbox centered on the cockpit, stored as tunable constants so size can be adjusted by feel during playtesting (with a debug hitbox toggle key).
- **Boss contact:** No invisible ceiling — flying into the crab deals contact damage to the player.

### Component-Disabled Pickup Drop Rules
Pickups spawn from the **component that was just disabled** and drift slowly downward.
- **Max 1 pickup on screen at a time** (even if another component is disabled while a pickup is still falling).
- **Firepower Pickup schedule:**
  - Single shot (`1`): starting default
  - Double shot (`2`): unlocks after **2nd** total part disabled
  - Triple shot (`3`): unlocks after **4th** total part disabled
  - Quad shot (`4`): unlocks after **6th** total part disabled
  - Quintuple shot (`5`): unlocks after the **1st** part in **Battle Stage 3 (Stage 7)** is destroyed
  - Whenever a component is disabled and `playerShotLevel < targetLevel` (and no pickup is on screen), drop a Firepower Pickup — automatically catching up on subsequent disabled parts if the player misses a drop.
- **Shield Pickup:** When a component is disabled AND a Firepower Pickup is **not** dropped AND no pickup is on screen AND the player does **not** currently have a shield AND the difficulty allows shields, drop a Shield Pickup.
  - Shield absorbs 1 hit and breaks (with brief invincibility frames so a single attack doesn't double-hit).
  - **Stage 6 NPC-merge bonus:** If the player lacks a shield and difficulty is **Easy, Standard, or Hard**, the NPC also grants a shield.

### Difficulty Levels
| Difficulty | Extra Lives (Continues) | Player HP | Starts w/ Shield | Continue Respawn w/ Shield | Shield Drops | Crab HP | Crab Attack Rate |
|---|---|---|---|---|---|---|---|
| **Free Play** | N/A (cannot die) | Invincible | Permanent (thick purple, blinks on hit) | N/A | N/A | Normal | Reduced (like Easy) |
| **Easy** | 3 | 3 HP (1/3, 2/3, full gray hull damage) | Yes | Yes | Normal | Normal | Reduced |
| **Standard** | 2 | 1 HP | Yes | Yes | Normal | Normal | Normal |
| **Hard** | 1 | 1 HP | No | No | Max 1 per battle stage (as needed) | Increased | Increased |
| **Veteran** | 0 | 1 HP | No | N/A | Never | Increased (like Hard) | Drastically increased |

*(Brief invincibility frames after taking a non-fatal hit on Easy or breaking a shield.)*

---

## 3. Boss Anatomy, Damage & Shot-Collision Rules
- **Movement:** Consistent slow side-to-side sway across all battle stages. During cutscenes, the crab centers itself in its movement pattern and holds position.
- **Hit feedback (Metal Slug 3 style):** No health bars. When a damageable part is hit, it briefly flashes with a **translucent orange filter** overlay.
- **Non-damageable hits:** No visible shield. Shots hitting an un-damageable part simply disappear (or play a subtle glancing/spark effect) with no hit-flash or damage. Future-stage parts cannot be damaged early.
- **Part destruction & persistence across stages:**
  - In **Stages 3 & 5**, disabled parts become visibly damaged (placeholder: transparent gray filter) and stop taking damage, but **stay attached**. In subsequent stages they re-energize and fight again (placeholder: return to normal color; final art: visibly damaged variants, progressively more damaged each time).
  - In **Stage 7**, disabling a part causes it to **break off / fall off**.
- **Dynamic fire-rate scaling:** When a crab part is disabled, the remaining active parts smoothly ramp up their fire rate (no abrupt jump) to maintain pressure. In Stage 5, disabling a side arm also increases the fire rate of that side's missile silo.
- **Shot-blocking vs. pass-through rules:**
  | Part | Shots pass over or stop? | Damageable when? |
  |---|---|---|
  | **Connecting arms** (linking claws to body) | Always **pass over** | Never |
  | **Left & Right Claws** | **Stop** while active; **pass over** once disabled | Stages 3, 5, 7 |
  | **Bottom center shooter** | **Stop** while active; **pass over** once disabled/blown off | Stages 3, 5, 7 |
  | **Main body** | **Blocks** shots in Stage 3; shots **pass over** in Stages 5 & 7 (so player can hit upper missile silos) | Never |
  | **Left & Right Missile Silos** (upper shoulders) | **Stop** while active | Stages 5, 7 |
  | **Central orange-yellow power source** | **Always stops** shots | Only when charging in Stage 7 (to interrupt the screen-clear; not counted in the 5 parts, cannot be permanently disabled) and visually during Stage 8 |

---

## 4. Music-Driven Stage Architecture
All music clips in `archive/Crab Attack Music/` were sliced from `Space-Battle.mp3` so they flow seamlessly into one another without crossfades. **Each game stage is defined by its music track(s).**

- **Looping:** Battle stages loop their assigned clips indefinitely until the player reaches the stage's damage threshold.
- **Seamless stage transitions (hidden wait):** When the player hits the damage threshold to end a battle stage, **the stage does not cut immediately**. Instead, the player keeps fighting and visibly hitting the crab until the current music clip reaches its end — hiding the sync wait so the stage transition lands cleanly on the start of the next track.
- **Cutscene pacing & choreography strategy:** Dialogue auto-advances on the music timeline. No "Skip Cutscene" option.
  - **Beat grid:** Measure exact clip durations and BPM/beat grids from the audio files so the engine tracks both elapsed seconds and beat number.
  - **Timeline tables (Show-Coordinator style):** Each cutscene is a readable Lua table of timed cues (`{ time / beat, action, ... }`) — easy to tweak by editing a single number.
  - **In-game cue-timing helper (`F1` debug mode):** Displays live track time and beat number, and lets Andrew tap a key while listening to log exact timestamps for dialogue lines, entrances, and explosions so timing matches his exact musical intent.
- **Technical note (audio format):** MP3 encoding adds small silent padding at clip edges that can cause micro-gaps on stitch. When copying active clips into `game/music/`, convert/trim them to gapless `.ogg` (or `.wav`) and verify sample-accurate chaining in LÖVE.

---

## 5. The 8-Stage Game Script

| Stage | Music Track(s) | Mode | Summary |
|---|---|---|---|
| **1. Title** | `Title.mp3` (Track 1, loop) | Menu | Title screen before the game starts. |
| **2. Approaching the Crab** | `Approaching The Crab.mp3` (Track 2, once) | Cutscene | No shooting. Player flies with NPC ships; text dialogue gives backstory; NPC ships depart. Crab descends into play area; dialogue exchange between crab and player; ends with a `3, 2, 1` countdown. |
| **3. First Crab Battle** | `First Crab Battle pt1.mp3` ↔ `pt2.mp3` (Track 3, alternating loop) | Battle | Gameplay starts immediately (control, auto-fire, crab movement). **3 active/damageable parts:** Left Claw, Right Claw, Bottom Shooter. Stage ends (at end of current track) when all **3/3** parts are disabled. |
| **4. Missile Swarm Chase** | `Missile Swarm Chase.mp3` (Track 4, once) | Cutscene → Playable | Big explosion/damage on crab → player stops shooting & moves to bottom center → dialogue (*"Had Enough?"* / *"Never!"*) → crab fires a volley of missiles up off-screen → crab retreats up off-screen → anime-style missiles rain down with varied movement paths while player regains control & shooting to shoot/dodge them until track ends. |
| **5. Second Crab Battle** | `Second Crab Battle pt0` (once) → `pt2` ↔ `pt3` (alternating) → `pt4` (loop + 1 final loop) | Cutscene → Battle | `pt0`: cutscene re-engagement + brief dialogue (no control). `pt2`/`pt3`: battle with **5 active/damageable parts** (both claws, bottom shooter, left & right upper missile silos). At **3/5** parts disabled (on track end): switch to `pt4` loop and central orange-yellow weapon begins energizing. At **4/5** parts disabled (on track end): play **one final loop** of `pt4`; during this loop the crab delivers dialogue (*"That's it! I'm putting an end to this!!!"*) while the player keeps fighting, and at the end of the track the weapon fires across the whole screen and disables the player. |
| **6. Recovery and Chase** | `Recovery and Chase.mp3` (Track 6, once) | Cutscene | Player ship is disabled; crab brags and flies away. NPC ship pulls alongside (*"Don't give up, we need you! Here, take my parts!"*); NPC parts detach and merge into player ship (repair + shield if Easy/Standard/Hard + engine speed upgrade + firepower upgrade). Player blasts forward → distant planet view: tiny crab shrinks into planet with a blue glimmer, then player follows and glimmers in → background cuts to scrolling planet/city atmosphere → player catches up to crab, dialogue exchange (*"You?! How?!"* / *"You'll never win!"*) ending on track end. |
| **7. Third Crab Battle** | `Third Crab Battle pt1.mp3` ↔ `pt2.mp3` (Track 7, alternating loop) | Battle | Control & firing resume immediately, now with **upgraded firepower**. All **5 parts** active & damageable again, and **fall off** when disabled. Once the **bottom shooter** is blown off, the central power source periodically charges the screen-clearing attack; player must shoot the exposed power source enough to interrupt it (or die). Power source cannot be permanently disabled and is not counted in the 5 parts. When the 5th part hits 100% damage, battle continues until current track ends, then the part breaks off and Stage 8 starts immediately. |
| **8. Final Blow** | `Final Blow.mp3` (Track 8, once) | Playable Cutscene | Player keeps full control & firing, laying into the crab. Crab weapons stop firing; dialogue shouts of defeat (*"Nooo!, this can't be!!!"*). Central power source charges unstably (visually takes damage, no real HP needed). At the musical climax near the end of the track, the crab explodes → cuts to a stylized still frame from the ground looking out over the distant city (exploded crab + player ship in the sky, mom and kid watching from a hill in the foreground) → holds until track ends → fades to black. *(Credits / post-game TBD.)* |

### Attack Details (by Boss Part)
- **General attack rules:**
  - The crab's idle hover motion is default and is overridden per-part by active attack animations, resuming smoothly once each attack ends.
  - **Claws never swipe at the same time** (always preserves a clear dodge lane).
  - **Orange rhombuses and ice spikes are dodge-only** (player shots pass over them); **only missiles** (Stage 4 chase + Battles 2 & 3) are shootable.
- **Bottom Center Shooter:** Fires a slightly larger slow orange rhombus straight down; when it reaches just above the bottom of the screen, it shakes briefly, pops with an orange/red explosion visual, and splits into two stout orange rhombuses traveling in opposite horizontal directions along the bottom edge (flushing bottom-edge campers up into the claw attack zone). Participates in the smooth fire-rate ramp as other parts are disabled. When disabled: stops shooting.
- **Right Claw:**
  1. *Swipe:* Claws open/extend, arm pulls back, then swipes across most of the right side of the playable area.
  2. *Aimed Laser (powerful attack):* The right claw itself rotates to aim; a thin transparent aiming beam emanates from the gaping hole in the palm along the claw's vector → claw angle locks + brief arming telegraph (dodge window) → instant sustained solid blue beam anchored to the claw's palm as the crab continues swaying.
  - *When disabled (Stages 3 & 5):* Loses laser; can still swipe (without claw extension).
- **Left Claw:**
  1. *Ice Swipe:* Arm pulls back as icy crystal spikes jut out, then swipes across most of the left side of the playable area, flinging ice spikes off.
  2. *Ice Burst (powerful attack):* Arm shakes and grows ice spikes → icy explosion pops them off, spreading across the playable area.
  - *When disabled (Stages 3 & 5):* Loses ice burst; can still swipe (without ice spikes).
- **Upper Missile Silos (Left & Right, Stages 5 & 7):** Periodically launch missiles up off the top of the screen; matching missiles then rain down from the top (like Stage 4, shootable/dodgeable). Disabling a side's arm increases that side's missile silo fire rate.
- **Central Power Source (Stage 7):** Once bottom shooter is blown off, periodically charges a screen-clearing attack; player must deal enough damage during charge to cancel it, or be killed.

---

## 6. Menus, Pause, Game Over & Continue Flow

### Title Screen
- `Start`
- `Difficulty: <Name>` (selecting cycles to the next difficulty)
- `Volume/Controls` → submenu with Master, Music, and Effects volume sliders + Controls display (Arrow keys & WASD) + `Back`
- `Details` → submenu describing difficulty settings, how to play, and the order for damaging the crab + `Back`
- `About` → submenu with Andrew's bio / AI-assisted dev note + personal-project / non-distribution asset disclaimer + `Back`
- `Quit`

### Pause Screen
- `Current Difficulty: <Name>` (read-only readout)
- `Volume/Controls` (submenu; `Back` returns to Pause)
- `Main Menu`
- Pausing freezes the world and performs the same smeared music slowdown to a stop. Resuming (Escape/P or `Resume`) runs the same reverse music spin-up and beat-synced **`3, 2, 1, GO!`** (landing `GO!` on the loop downbeat for looping battle tracks), with the world staying frozen until `GO!` and **no** temporary invincibility.

### Game Over Sequence
1. On fatal hit, player ship switches to `"dead"` costume and slowly drifts down off the bottom of the screen.
2. Background, crab sway, dead ship drift, in-flight shots/sparks, and pickups keep moving (crab finishes in-flight attacks without starting new ones).
3. Music performs a **smeared pitch/speed slowdown** to an unsatisfying stop, followed by a brief `0.5s` pause.
4. A semi-transparent gray overlay appears with Game Over text and options:
   - `Continue? X2` (resumes from the **current state** of the game; decrements lives `X2 → X1 → X0`; grayed out at `X0`)
   - `Retry` (restarts a fresh run from **Stage 2: Approaching the Crab**)
   - `Main Menu`

### Beat-Synced Continue Respawn
1. Selecting `Continue?` fades out any on-screen Shield pickup if the player respawns with a shield.
2. On looping battle tracks, the music spins up in reverse using the tail of the track so it hits **100% speed 3 beats before the loop boundary**, counts **`3` → `2` → `1`** on those final 3 beats, and lands **`GO!`** on the exact downbeat when the track loops/restarts.
3. During spin-up and countdown, the player ship rises in from the bottom center blinking to show invincibility while the crab keeps swaying.
4. On **`GO!`**, gameplay resumes immediately (crab resumes firing from wherever it is) with **1 second** of continuing blinking invincibility, and `GO!` disappears 1 beat later.
5. On **Easy** and **Standard**, the player respawns with a shield.

---

## 7. Art & Placeholder Pipeline
Reuse existing sprites and music from `archive/` (copied into `game/` as needed, never referenced directly from `archive/`). During gameplay development, use clean, readable placeholders for missing assets, then swap in final art later:

| Asset | Source / Placeholder Specification |
|---|---|
| **Boss parts (active)** | Reuse `Body.png`, `LeftArm.png`, `LeftHand.png`, `RightArm.png`, `RightHand.png`, `Bottom.png`, light frames `1–20.png` from `archive/V1-V4/V4/` |
| **Boss parts (disabled)** | Transparent gray filter over the part sprite; returns to normal when re-energized in the next stage |
| **Player ship & shots** | Reuse `Player.png` (V4) and `shot.png` (Reborn) |
| **Player HP (Easy)** | Apply gray damaged filter to **1/3**, **2/3**, and the **whole ship** as HP drops |
| **Player shield** | **Blue outline** around the player ship sprite; **thicker purple outline** in Free Play |
| **NPC ship** | Copy of player ship sprite with a bold `"NPC"` label across it |
| **Bottom shooter shots** | Stout **orange rhombuses** |
| **Right claw laser** | Thin transparent aiming line → **solid blue beam** |
| **Left claw ice spikes** | Thin, long **light-blue rhombuses** |
| **Missiles** | Long **red isosceles triangles** |
| **Explosions** | Brief solid **orange circles with red outlines** |
| **Space background** | Reuse `Background.png` (V4) |
| **Planet/city background (Stages 6–8)** | Rough procedural/placeholder mix of gray, brown, blue, and green representing a planetary surface |
| **Hitboxes** | Authored in each part's local coordinate space (no magic `SCALE_FIX` multipliers), verifiable via a debug overlay key (`F1`). **To-do:** create separated upper missile silo sprites and refine exact silo hitbox alignment once separated assets exist. |
