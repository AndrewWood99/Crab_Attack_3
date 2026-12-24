--[[
    Crab Attack 3

    -- constants --

    Global constants for the game. All gameplay bounds and sizes are expressed
    relative to VIRTUAL_WIDTH / VIRTUAL_HEIGHT so framing can be tuned freely.
]]

-- default window size (4:3 classic arcade/CRT landscape; resizable, F11 fullscreen)
WINDOW_WIDTH = 960
WINDOW_HEIGHT = 720

-- virtual 4:3 playfield (push scales cleanly to any monitor with black sidebars on widescreen)
VIRTUAL_WIDTH = 960
VIRTUAL_HEIGHT = 720

-- scrolling space background speed (virtual pixels per second)
BACKGROUND_SCROLL_SPEED = 380

-- player ship tuning
PLAYER_SPEED = 360          -- virtual pixels per second
PLAYER_EDGE_CLIP = 1 / 3    -- fraction of ship allowed to clip past screen edges

-- player forgiving cockpit hitbox (in player sprite local coordinates)
PLAYER_HITBOX_OFFSET_X = 26
PLAYER_HITBOX_OFFSET_Y = 28
PLAYER_HITBOX_RADIUS = 19

-- player auto-fire tuning
PLAYER_FIRE_INTERVAL = 0.11 -- seconds between shots
SHOT_SPEED = 900            -- virtual pixels per second upward
SHOT_DAMAGE = 1
MAX_SHOT_LEVEL = 5          -- 1..5 parallel streams
SHOT_STREAM_SPACING = 11    -- horizontal spacing between parallel shot streams

-- pickup tuning
PICKUP_FALL_SPEED = 110     -- virtual pixels per second downward
PICKUP_RADIUS = 18

-- boss sizing & sway (resolution-independent ratios based on native 773x602 crab art)
BOSS_NATIVE_WIDTH = 773
BOSS_NATIVE_HEIGHT = 602
BOSS_WIDTH_RATIO = 0.58         -- boss rendered width as fraction of VIRTUAL_WIDTH
BOSS_SIDE_OVERHANG_RATIO = 0.12 -- side overhang as fraction of VIRTUAL_WIDTH
BOSS_SWAY_SPEED = 115           -- virtual pixels per second
BOSS_HIT_FLASH_DURATION = 0.06  -- Metal Slug 3 translucent orange hit-flash (seconds)
BOSS_FIRE_RATE_SMOOTH = 1.5     -- smoothing speed for fire-rate ramp when parts disable

-- base part HP (scaled by difficulty in later stages)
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
