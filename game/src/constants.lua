--[[
    Crab Attack 3

    -- constants --

    Global constants for the game. All gameplay bounds and sizes are expressed
    relative to VIRTUAL_WIDTH / VIRTUAL_HEIGHT so framing can be tuned freely.
]]

-- build version shown in F1 debug overlay (bumped on every pushed update)
BUILD_VERSION = '0.7.5'

-- default window size (4:3 classic arcade/CRT landscape; resizable, F11 fullscreen)
WINDOW_WIDTH = 960
WINDOW_HEIGHT = 720

-- virtual 4:3 playfield (push scales cleanly to any monitor with black sidebars on widescreen)
VIRTUAL_WIDTH = 960
VIRTUAL_HEIGHT = 720

-- scrolling space background speed (virtual pixels per second)
BACKGROUND_SCROLL_SPEED = 380

-- player ship tuning
PLAYER_SPEED = 360             -- virtual pixels per second
PLAYER_EDGE_CLIP = 1 / 3       -- fraction of ship allowed to clip past screen edges
PLAYER_IFRAMES = 1.2           -- invincibility seconds after non-fatal hit or shield break
PLAYER_DEAD_DRIFT_SPEED = 115  -- downward drift speed after fatal hit

-- player forgiving cockpit hitbox (in player sprite local coordinates)
PLAYER_HITBOX_OFFSET_X = 26
PLAYER_HITBOX_OFFSET_Y = 28
PLAYER_HITBOX_RADIUS = 19

-- player auto-fire tuning
PLAYER_FIRE_INTERVAL = 0.11    -- seconds between shots
SHOT_SPEED = 900               -- virtual pixels per second upward
SHOT_DAMAGE = 1
MAX_SHOT_LEVEL = 5             -- 1..5 parallel streams
SHOT_STREAM_SPACING = 11       -- horizontal spacing between parallel shot streams

-- pickup tuning
PICKUP_FALL_SPEED = 110        -- virtual pixels per second downward
PICKUP_RADIUS = 18

-- death/pause slowdown & beat-synced resume tuning
DEATH_SLOWDOWN_DURATION = 2.25  -- seconds for smeared music slowdown on death / pause
DEATH_POST_MUSIC_DELAY = 0.5    -- pause after music stops before Game Over pops up
DEATH_MIN_PITCH = 0.15          -- lowest pitch before stopping
CONTINUE_SPINUP_DURATION = 2.0  -- seconds for reverse music spin-up to 100% speed
CONTINUE_GO_IFRAMES = 1.0       -- continuing invincibility after GO! (Continue only, not Pause)
BATTLE_BPM = 200                -- 32 primary beats per 9.60s battle loop (0.30s/beat)
BEAT_DURATION = 60 / BATTLE_BPM -- seconds per primary beat (single source of truth)
RESUME_SYNC_OFFSET = 0.0        -- optional audio-visual sync nudge in seconds (adjustable via [ / ] in F1 debug)

-- boss sizing & sway (resolution-independent ratios based on native 773x602 crab art)
BOSS_NATIVE_WIDTH = 773
BOSS_NATIVE_HEIGHT = 602
BOSS_WIDTH_RATIO = 0.58         -- boss rendered width as fraction of VIRTUAL_WIDTH
BOSS_SIDE_OVERHANG_RATIO = 0.09 -- side overhang as fraction of VIRTUAL_WIDTH (reduced 25% from 0.12)
BOSS_SWAY_SPEED = 115           -- virtual pixels per second
BOSS_HIT_FLASH_DURATION = 0.06  -- Metal Slug 3 translucent orange hit-flash (seconds)
BOSS_FIRE_RATE_SMOOTH = 0.5     -- gentle smoothing speed for fire-rate ramp when parts disable

-- boss attack tuning (Stage 7: Bottom Shooter, Right Claw, Left Claw)
BOSS_BOTTOM_FIRE_INTERVAL = 2.15  -- base seconds between bottom shooter splitting rhombuses (ramps up as parts disable)
BOSS_ORANGE_SHOT_SPEED = 205      -- slow downward speed for the large splitting rhombus (virtual px/s)
BOSS_ORANGE_SPLIT_SPEED = 275     -- horizontal speed of the two split rhombuses sweeping the bottom edge
BOSS_ORANGE_SPLIT_Y_RATIO = 0.91  -- vertical fraction of VIRTUAL_HEIGHT where the rhombus shakes & splits
BOSS_ORANGE_SPLIT_SHAKE_TIME = 0.38 -- shake telegraph duration right before exploding into two horizontal shots
BOSS_ICE_SPIKE_SPEED = 370        -- light-blue ice burst spike speed (virtual px/s)
BOSS_ICE_SWIPE_SPIKE_SPEED = 285  -- slightly slower ice swipe shard speed (virtual px/s)
BOSS_CLAW_BASE_COOLDOWN = 2.35    -- base cooldown between a claw's attacks (scaled by difficulty & disabled-part ramp)
BOSS_SWIPE_BREATHER = 0.40        -- minimum gap after one claw finishes swiping before the other claw can swipe

-- claw swipe phase timings (wind-up -> telegraph pause -> slower readable sweep -> hold -> recover)
BOSS_SWIPE_WINDUP_TIME = 0.52     -- pulling arm back into coiled position
BOSS_SWIPE_TELEGRAPH_TIME = 0.48  -- clear wind-up pause so the player has time to react
BOSS_SWIPE_STRIKE_TIME = 0.72     -- slower, weighty sweep across that half of the playfield
BOSS_SWIPE_HOLD_TIME = 0.14       -- brief hold at end of arc
BOSS_SWIPE_RECOVER_TIME = 0.58    -- smooth return to default idle hover

-- Connecting arm geometry in native 773x602 sprite space (for collinear telescopic extension)
RIGHT_ARM_BASE_ANGLE = math.atan2(320 - 191, 708 - 606)
RIGHT_ARM_NATURAL_LEN = 160
RIGHT_CLAW_WRIST_X = 701
RIGHT_CLAW_WRIST_Y = 326

LEFT_ARM_BASE_ANGLE = math.atan2(302 - 191, 50 - 158)
LEFT_ARM_NATURAL_LEN = 152
LEFT_CLAW_WRIST_X = 63
LEFT_CLAW_WRIST_Y = 328

-- Right claw palm cannon geometry in native 773x602 sprite coordinates
RIGHT_CLAW_BORE_X = 664
RIGHT_CLAW_BORE_Y = 471
-- Natural downward barrel angle of RightHand.png at rotation = 0 (wrist ~718,320 -> bore 664,471)
RIGHT_CLAW_BASE_ANGLE = math.atan2(471 - 320, 664 - 718)
BOSS_LASER_AIM_TIME = 0.95        -- tracking with thin transparent aiming line
BOSS_LASER_ARM_TIME = 0.55        -- angle locked + arming telegraph (dodge window)
BOSS_LASER_FIRE_TIME = 0.95       -- instant sustained solid blue beam
BOSS_LASER_HALF_WIDTH = 11        -- forgiving collision half-width for the blue beam (visual is wider)

-- Bottom shooter muzzle in native 773x602 sprite coordinates
BOTTOM_MUZZLE_X = 380
BOTTOM_MUZZLE_Y = 448

-- base part HP (scaled by difficulty)
BOSS_PART_HP = {
    left_claw = 24,
    right_claw = 24,
    bottom = 20,
    left_silo = 18,
    right_silo = 18
}

-- selectable difficulties in order
DIFFICULTIES = {
    'Free Play',
    'Easy',
    'Standard',
    'Hard',
    'Veteran'
}

DEFAULT_DIFFICULTY_INDEX = 3 -- 'Standard'

-- per-difficulty rules table (matches docs/DESIGN.md)
DIFFICULTY_CONFIG = {
    ['Free Play'] = {
        extraLives = 0,
        maxHp = 1,
        invincible = true,
        startsWithShield = true,
        continueWithShield = true,
        permanentShield = true,
        maxShieldDropsPerStage = 0,
        crabHpMult = 1.0,
        crabAttackRateMult = 0.75
    },
    ['Easy'] = {
        extraLives = 3,
        maxHp = 3,
        invincible = false,
        startsWithShield = true,
        continueWithShield = true,
        permanentShield = false,
        maxShieldDropsPerStage = 999,
        crabHpMult = 2.0,
        crabAttackRateMult = 0.75
    },
    ['Standard'] = {
        extraLives = 2,
        maxHp = 1,
        invincible = false,
        startsWithShield = true,
        continueWithShield = true,
        permanentShield = false,
        maxShieldDropsPerStage = 999,
        crabHpMult = 2.0,
        crabAttackRateMult = 1.0
    },
    ['Hard'] = {
        extraLives = 1,
        maxHp = 1,
        invincible = false,
        startsWithShield = false,
        continueWithShield = false,
        permanentShield = false,
        maxShieldDropsPerStage = 1,
        crabHpMult = 2.7,
        crabAttackRateMult = 1.3
    },
    ['Veteran'] = {
        extraLives = 0,
        maxHp = 1,
        invincible = false,
        startsWithShield = false,
        continueWithShield = false,
        permanentShield = false,
        maxShieldDropsPerStage = 0,
        crabHpMult = 2.7,
        crabAttackRateMult = 1.75
    }
}
