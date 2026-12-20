# Crab Attack 3: Design Document

> **Source of truth for the game.** Andrew owns this document. Features get discussed and written here *before* they get coded. Sections marked *TBD* are filled in during the Stage 0 design sessions.

## Pitch
A 2D top-down spaceship vs. giant crab boss game. The player maneuvers a small ship, dodges the boss's attacks, and chips away at the boss's individual components. Each component has its own health, and damaging it changes or disables its attacks. Inspired by Crab Attack 2 (Scratch).

## Starting point: notes from the V4 attempt
*(Carried over from `archive/V1-V4/V4/main.lua`. To be revisited, not final.)*

**Stage 1: Arms**
- Right arm: energy charges at the arm hole → sustained laser fires down the right side of the screen → sweeps to the middle
- Left arm: arm tenses → blue crystals build around it → arm swings and releases crystals in a sweep
- Bottom: red charge-up → fires a semicircular wave of spreading projectiles

**Stage 2: Body**
- Left/right surface lights: shoot aimed projectiles, alternating sides. When one is destroyed, the other fires 3-round bursts faster
- Left/right missile bays: missiles launch above the screen, fall slowly, track the player, and must be shot down. Bays alternate. When one is destroyed, the other keeps the barrage rate the same

**Stage 3: Core**
- Core laser: charge → shadow line straight down → wide sustained laser for 1–2 s
- Damaged core laser: thinner main laser plus two extra thinner lasers at random angles
- Core / severed-arm electricity: random erratic bolts (a nod to Crab Attack 1). Indestructible until the core dies

**Ideas list:** remaining component carries into the next stage · power-up on stage completion · stage-completion animation · player can take multiple hits · "music ship" that fires to the beat of a chosen song

## Sections to design (Stage 0)
- [ ] Core feel and controls (TBD)
- [ ] Player ship: look, movement, weapons, abilities (TBD)
- [ ] Boss anatomy: parts, health, damage states (TBD)
- [ ] Stage-by-stage attacks and interactions (TBD)
- [ ] Player health, power-ups, scoring (TBD)
- [ ] Game flow and screens: title, menus, game over, victory (TBD)
- [ ] Story beats and intro (TBD)
- [ ] Music: seamless transition design (TBD)
- [ ] Art pipeline: resolution, sprite sizes, hitbox authoring (TBD)
- [ ] Scope: must-have vs. someday (TBD)
