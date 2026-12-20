# Crab Attack 3: Development Roadmap

Each stage is small, ends in something playable, gets reviewed by Andrew, and is then saved as a checkpoint (git tag `stage-NN-name`). Nothing from a later stage is built early. Stage order after Stage 7 can change.

| # | Stage | Playable result | Status |
|---|---|---|---|
| 0 | Design sessions (no code) | `docs/DESIGN.md` agreed | ⏳ Next |
| 1 | Repo restructure + archive + docs | Old builds archived; `game/` opens a placeholder title screen | ✅ In review |
| 2 | Skeleton | Title → Play; ship moves (using `dt`); scrolling background; virtual resolution | |
| 3 | Shooting + placeholder boss | Ship fires; rectangle boss takes damage; debug hitbox toggle | |
| 4 | Boss as parts | Boss built from parts, each with HP and Good/Hurt/Dead looks | |
| 5 | First attack + player death | One real attack, player health, Game Over, retry | |
| 6 | Attack timeline system | Attacks driven by data tables/timelines | |
| 7 | Arms stage complete | Full Stage 1 fight with real art | |
| 8 | Seamless music system | Segmented tracks transition with the fight | |
| 9 | Body stage | Turrets + homing missiles | |
| 10 | Core stage + finale | Core lasers, electricity, Final Blow | |
| 11 | Story beats + intro | Cutscene/dialogue states between stages | |
| 12 | Polish + release build | Menus, settings, downloadable build | |

## Ground rules (avoiding bloat)
- Only build what the current stage needs. No "might need later" systems.
- Libraries stay minimal (`class`, `push`). Anything new is discussed first.
- One class per file, Breakout style. Classes own their data, and states pass data through `gStateMachine:change(name, params)` instead of using loose globals.
- Movement and timers always use `dt`. Assets load once (in `love.load`), never every frame.
- Small, readable changes. Delete dead code instead of commenting it out (git keeps history).
- `docs/DESIGN.md` is the source of truth.
