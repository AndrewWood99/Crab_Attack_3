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

    -- initialize our 3:4 portrait virtual resolution (960x1280)
    push:setupScreen(VIRTUAL_WIDTH, VIRTUAL_HEIGHT, WINDOW_WIDTH, WINDOW_HEIGHT, {
        vsync = true,
        fullscreen = false,
        resizable = true
    })

    -- global asset tables (loaded once)
    gFonts = {
        ['small'] = love.graphics.newFont('fonts/font.ttf', 18),
        ['body'] = love.graphics.newFont(19),
        ['medium'] = love.graphics.newFont('fonts/font.ttf', 24),
        ['large'] = love.graphics.newFont('fonts/font.ttf', 38)
    }

    gTextures = {
        ['background'] = love.graphics.newImage('graphics/background.png'),
        ['player'] = love.graphics.newImage('graphics/player.png'),
        ['shot'] = love.graphics.newImage('graphics/shot.png'),
        ['logo'] = love.graphics.newImage('graphics/logo.png'),
        ['boss_body'] = love.graphics.newImage('graphics/boss/Body.png'),
        ['boss_bottom'] = love.graphics.newImage('graphics/boss/Bottom.png'),
        ['boss_left_arm'] = love.graphics.newImage('graphics/boss/LeftArm.png'),
        ['boss_left_hand'] = love.graphics.newImage('graphics/boss/LeftHand.png'),
        ['boss_right_arm'] = love.graphics.newImage('graphics/boss/RightArm.png'),
        ['boss_right_hand'] = love.graphics.newImage('graphics/boss/RightHand.png'),
        ['boss_lights'] = {}
    }

    for i = 1, 20 do
        gTextures['boss_lights'][i] = love.graphics.newImage('graphics/boss/lights/' .. i .. '.png')
    end

    -- tiny Metal Slug 3 translucent orange hit-flash shader (blends opaque pixels toward orange)
    local ok, shader = pcall(love.graphics.newShader, [[
        vec4 effect(vec4 color, Image tex, vec2 uv, vec2 screen_coords) {
            vec4 px = Texel(tex, uv) * color;
            vec3 orange = vec3(1.0, 0.5, 0.08);
            return vec4(mix(px.rgb, orange, 0.55), px.a);
        }
    ]])
    gFlashShader = ok and shader or nil

    -- tiny player hull-damage shader: applies a gray damaged filter to the top
    -- `damageFraction` (0, 1/3, 2/3, 1.0) of the player ship's opaque pixels
    local okDmg, dmgShader = pcall(love.graphics.newShader, [[
        extern number damageFraction;
        vec4 effect(vec4 color, Image tex, vec2 uv, vec2 screen_coords) {
            vec4 px = Texel(tex, uv) * color;
            if (uv.y <= damageFraction) {
                number lum = dot(px.rgb, vec3(0.299, 0.587, 0.114));
                vec3 gray = vec3(lum * 0.52);
                return vec4(mix(px.rgb, gray, 0.78), px.a);
            }
            return px;
        }
    ]])
    gDamageShader = okDmg and dmgShader or nil

    gSounds = {
        ['title_music'] = love.audio.newSource('music/title.mp3', 'stream'),
        -- 'static' decodes short battle loops into RAM so music:tell() has zero
        -- streaming buffer lookahead and 3-2-1-GO! lands on the exact downbeat
        ['battle_music'] = love.audio.newSource('music/battle_test.mp3', 'static')
    }
    gSounds['title_music']:setLooping(true)
    gSounds['battle_music']:setLooping(true)

    -- player settings (difficulty + audio volumes)
    gSettings = Settings()
    gSettings:applyAudio()

    -- the state machine drives every screen in the game
    gStateMachine = StateMachine {
        ['title'] = function() return TitleState() end,
        ['volume'] = function() return VolumeControlsState() end,
        ['details'] = function() return DetailsState() end,
        ['about'] = function() return AboutState() end,
        ['play'] = function() return PlayState() end
    }
    gStateMachine:change('title')

    -- tables of keys and mouse buttons pressed this frame
    love.keyboard.keysPressed = {}
    love.mouse.buttonsPressed = {}
end

--[[
    Called whenever the window is resized; push rescales the virtual screen.
]]
function love.resize(w, h)
    push:resize(w, h)
end

function love.keypressed(key)
    love.keyboard.keysPressed[key] = true

    if key == 'f11' then
        push:switchFullscreen()
    end
end

function love.mousepressed(x, y, button)
    love.mouse.buttonsPressed[button] = true
end

--[[
    Lets states check for a single key or mouse button press this frame.
]]
function love.keyboard.wasPressed(key)
    return love.keyboard.keysPressed[key] == true
end

function love.mouse.wasPressed(button)
    return love.mouse.buttonsPressed[button] == true
end

function love.update(dt)
    gStateMachine:update(dt)

    -- reset per-frame input tables
    love.keyboard.keysPressed = {}
    love.mouse.buttonsPressed = {}
end

function love.draw()
    push:start()
    gStateMachine:render()
    push:finish()
end
