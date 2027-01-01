# Crab Attack 3: Development Roadmap

Each stage is small, ends in something playable, gets reviewed by Andrew, and is then saved as a checkpoint (git tag `stage-NN-name`). Nothing from a later stage is built early. Stage order after Stage 7 can adjust if priorities change.

| # | Stage | Playable result | Status |
|---|---|---|---|
| 0 | **Design sessions (no code)** | `docs/DESIGN.md` & `docs/ROADMAP.md` agreed | ✅ Done (`stage-00-design`) |
| 1 | **Repo restructure + archive + docs** | Old builds archived; `game/` opens placeholder title screen | ✅ Done (`stage-01-restructure`) |
| 2 | **3:4 Portrait Skeleton & Menus** | `960×1280` 3:4 portrait w/ black sidebars; scrolling space background; Arrow/WASD ship movement (`dt`); Title screen (`Start`, `Difficulty`, `Volume/Controls`, `Details`, `About`, `Quit`) w/ keyboard + mouse; Pause menu | ✅ Done (`stage-02-skeleton-menus`) |
| 3 | **Auto-Fire, Placeholder Boss & Hitboxes** | Always-on auto-fire; swaying placeholder crab; circular cockpit hitbox + `F1` debug overlay; Metal Slug hit-flash | ✅ Done (`stage-03-shooting-boss-hitboxes`) |
| 4 | **Boss Parts, Shot Rules & Pickups** | Multi-part crab w/ pass-through vs. blocking rules, disabled gray-filter state, smooth fire-rate ramp, and the 2/4/6/8/10 Firepower (1→5) + Shield drop system | ✅ Done (`stage-04-boss-parts-pickups`) |
| 5 | **Difficulties, Health, Death & Continue** | All 5 difficulties (Free Play → Veteran), Easy hull-damage thirds filter, Blue/Purple shield outline, boss contact damage, death drift + music slowdown + Game Over menu, and beat-synced Continue respawn (`3, 2, 1, GO!`) | ✅ Done (`stage-05-health-death-continue`) |
| 6 | **Music Manager & Synced Stage Engine** | All 8 stages' music clips, `MusicManager` (alternating loops, hidden end-of-track transitions, final-loop trigger), `Timeline` + `DialogueBox`, and `F1` choreography cue-tapper | ✅ Done (`stage-06-music-timeline-engine`) |
| 7 | **Stage 3: First Crab Battle** | Full playable Stage 3 with real crab art + placeholder attack visuals (Right Claw swipe & aimed blue laser, Left Claw ice swipe & burst, Bottom shooter, disabled-arm swipes) | 🔄 In progress |
| 8 | **Stage 4 (Missile Swarm) & Stage 5 (Second Battle)** | Stage 4 hybrid cutscene + anime missile rain; Stage 5 (`pt0` → `pt2/pt3` → `pt4`, 5 parts, upper missile silos, 3/5 core charge, 4/5 final-loop screen-clear) | |
| 9 | **Stage 7 (Third Battle) & Stage 8 (Final Blow)** | Stage 7 upgraded secondary weapon, parts breaking off, exposed core interrupt mechanic; Stage 8 playable finale + explosion + ending still frame & fade | |
| 10 | **Story Cutscenes (Stages 2 & 6)** | Stage 2 (*Approaching the Crab*: NPCs, backstory, crab descent, `3, 2, 1`) and Stage 6 (*Recovery and Chase*: disabled drift, NPC part-merge upgrade, planet shrink/glimmer, city atmosphere background, catch-up dialogue) | |
| 11 | **Polish, SFX & Release Build** | Sound effects, final art swaps, tuning pass across all 5 difficulties, and downloadable release build | |

## Ground rules (avoiding bloat)
- Only build what the current stage needs. No "might need later" systems.
- Libraries stay minimal (`class`, `push`). Anything new is discussed first.
- One class per file, Breakout style. Classes own their data, and states pass data through `gStateMachine:change(name, params)` instead of using loose globals.
- Movement and timers always use `dt`. Assets load once (in `love.load`), never every frame.
- **Resolution-independent mechanics:** Never hardcode pixel coordinates or assume a fixed resolution/aspect ratio for gameplay mechanics (spawns, bounds, swipes, sway ranges). Express them relative to `VIRTUAL_WIDTH`, `VIRTUAL_HEIGHT`, and scale constants so we can freely adjust framing later.
- Small, readable changes. Delete dead code instead of commenting it out (git keeps history).
- `docs/DESIGN.md` is the source of truth.
