# Crab_Attack_3
Follow-on project inspired by Crab Attack 2, a 2D top-down spaceship vs. giant crab boss game built in [LÖVE](https://love2d.org) (Lua).

This is the latest attempt at making the game, built in small stages with a playable checkpoint at the end of each one. Earlier attempts are kept in [`archive/`](archive/) for reference.

![Crab_Attack_3_Demo](https://github.com/user-attachments/assets/277248d3-b5da-4758-851a-9355be6cf215)
*(Demo of an earlier attempt, V4.)*

## To play
1. Download and install LÖVE 11.5 from https://love2d.org/
2. Download this repository (green **Code** button → **Download ZIP**, or clone it with GitHub Desktop)
3. Drag the **`game`** folder onto the LÖVE application or shortcut

## Repository layout
| Folder | What it is |
|---|---|
| [`game/`](game/) | The current game. This is the only folder the game runs from. |
| [`docs/`](docs/) | [Design doc](docs/DESIGN.md), [roadmap](docs/ROADMAP.md), and the [Git/GitHub guide](docs/GIT_GUIDE.md) |
| [`archive/`](archive/) | Previous attempts, kept for reference only (see [archive/README.md](archive/README.md)) |

## Code structure
The code follows the structure of the Breakout project from Harvard's **CS50 Introduction to Game Development (GD50)** by Colton Ogden ([lecture notes](https://cs50.harvard.edu/games/2018/notes/2/), [original source](https://github.com/games50/breakout)): a small `main.lua`, libraries in `lib/`, one class per file in `src/`, and one file per game screen in `src/states/`.

## Checkpoints
Each completed development stage is saved as a tagged checkpoint. See the repo's **Releases** / **Tags** page.
