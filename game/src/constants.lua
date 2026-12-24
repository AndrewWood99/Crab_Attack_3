--[[
    Crab Attack 3

    -- constants --

    Global constants for the game.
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

-- selectable difficulties in order
DIFFICULTIES = {
    'Free Play',
    'Easy',
    'Standard',
    'Hard',
    'Veteran'
}

DEFAULT_DIFFICULTY_INDEX = 3 -- 'Standard'
