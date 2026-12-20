# Archive: previous Crab Attack 3 attempts

**Reference only.** Nothing in `game/` loads files from here. When we want an image or audio file from these folders, we **copy** it into `game/` (`graphics/`, `sounds/`, `music/`).

Each old build still runs on its own: drag that build's folder (e.g. `V1-V4/V4` or `Reborn/Crab-Attack9`) onto LÖVE.

| Folder | What it is |
|---|---|
| [`V1-V4/`](V1-V4/) | The main earlier attempt. **V4** is the most complete: a multi-part animated boss (arms, hands, bottom, body, light frames) that flies in and hovers, circle hitboxes on the boss, title screen, music, and a scrolling background. No player shooting or boss attacks yet. The top of `V4/main.lua` has the original design notes for the Arms / Body / Core stages. |
| [`Reborn/`](Reborn/) | A simpler restart (`Crab-Attack0` → `Crab-Attack9`): single boss image, player shots, circular collision, and a hit counter. |
| [`Crab Attack Music/`](Crab%20Attack%20Music/) | The soundtrack: Title, Approaching The Crab, First/Second/Third Crab Battle (also split into `pt` segments for transitions), Missile Swarm Chase, Recovery and Chase, Final Blow, and Space-Battle. |

> Asset note: `Player.png` in the old builds comes from *Metal Slug 3* and `Space-Battle.mp3` from Newgrounds. Both need replacing before any public release.
