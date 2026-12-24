--[[
    Crab Attack 3

    -- constants --

    Global constants for the game. All gameplay bounds and sizes are expressed
    relative to VIRTUAL_WIDTH / VIRTUAL_HEIGHT so framing can be tuned freely.
]]

-- default window size (3:4 portrait; resizable, press F11 for fullscreen)
WINDOW_WIDTH = 540
WINDOW_HEIGHT = 720

-- virtual 3:4 portrait playfield (push scales this cleanly to any monitor,
-- adding black sidebars on widescreen displays)
VIRTUAL_WIDTH = 960
VIRTUAL_HEIGHT = 1280

-- scrolling space background speed (virtual pixels per second)
BACKGROUND_SCROLL_SPEED = 450

-- player ship tuning
PLAYER_SPEED = 420          -- virtual pixels per second
PLAYER_EDGE_CLIP = 1 / 3    -- fraction of ship allowed to clip past screen edges

-- player forgiving cockpit hitbox (in player sprite local coordinates)
PLAYER_HITBOX_OFFSET_X = 26
PLAYER_HITBOX_OFFSET_Y = 28
PLAYER_HITBOX_RADIUS = 12

-- player auto-fire tuning
PLAYER_FIRE_INTERVAL = 0.11 -- seconds between shots
SHOT_SPEED = 1100           -- virtual pixels per second upward
SHOT_DAMAGE = 1

-- boss sizing & sway (resolution-independent ratios)
BOSS_WIDTH_RATIO = 0.62         -- placeholder width as fraction of VIRTUAL_WIDTH
BOSS_HEIGHT_RATIO = 0.34        -- placeholder height as fraction of VIRTUAL_HEIGHT
BOSS_SIDE_OVERHANG_RATIO = 0.10 -- side overhang as fraction of VIRTUAL_WIDTH
BOSS_SWAY_SPEED = 130           -- virtual pixels per second
BOSS_HIT_FLASH_DURATION = 0.06  -- Metal Slug white hit-flash duration (seconds)

-- selectable difficulties in order
DIFFICULTIES = {
    'Free Play',
    'Easy',
    'Standard',
    'Hard',
    'Veteran'
}

DEFAULT_DIFFICULTY_INDEX = 3 -- 'Standard'
