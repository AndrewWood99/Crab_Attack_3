--[[
    Crab Attack 3

    Author: Andrew Wood
    andrew99wood@gmail.com

    A 2D top-down spaceship vs. giant crab boss game. The player dodges the
    boss's attacks while chipping away at its individual components.

    Code structure follows the GD50 (Harvard CS50 Intro to Game Development)
    Breakout project: main.lua only wires up LOVE's callbacks and hands
    everything else off to the state machine. See docs/DESIGN.md for the game
    design and docs/ROADMAP.md for the development stages.
]]

require 'src/Dependencies'

--[[
    Called just once at the beginning of the game; used to set up
    global resources and the state machine.
]]
function love.load()
    -- nearest-neighbor filtering keeps pixel art crisp
    love.graphics.setDefaultFilter('nearest', 'nearest')

    math.randomseed(os.time())

    love.window.setTitle('Crab Attack 3')

    -- initialize our virtual resolution, which will be rendered within our
    -- actual window no matter its dimensions
    push:setupScreen(VIRTUAL_WIDTH, VIRTUAL_HEIGHT, WINDOW_WIDTH, WINDOW_HEIGHT, {
        vsync = true,
        fullscreen = false,
        resizable = true
    })

    -- global asset tables; filled in as stages add assets
    gFonts = {
        ['large'] = love.graphics.newFont(48),
        ['small'] = love.graphics.newFont(16)
    }
    gTextures = {}
    gSounds = {}

    -- the state machine drives every screen in the game
    gStateMachine = StateMachine {
        ['title'] = function() return TitleState() end
    }
    gStateMachine:change('title')

    -- table of keys pressed this frame (see love.keyboard.wasPressed)
    love.keyboard.keysPressed = {}
end

--[[
    Called whenever the window is resized; push rescales the virtual screen.
]]
function love.resize(w, h)
    push:resize(w, h)
end

function love.keypressed(key)
    love.keyboard.keysPressed[key] = true
end

--[[
    Lets states check for a single key press this frame, since LOVE's
    love.keypressed callback can't be checked from outside main.lua.
]]
function love.keyboard.wasPressed(key)
    return love.keyboard.keysPressed[key] == true
end

function love.update(dt)
    gStateMachine:update(dt)

    -- reset the keys pressed this frame
    love.keyboard.keysPressed = {}
end

function love.draw()
    push:start()
    gStateMachine:render()
    push:finish()
end
