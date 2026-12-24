--[[
    Crab Attack 3

    -- PlayState Class --

    Stage 2 skeleton: scrolling space background, controllable player ship
    (Arrow keys / WASD), and an in-game Pause overlay (Escape / P) with
    Difficulty readout, Volume/Controls submenu, and Main Menu.
]]

PlayState = Class{__includes = BaseState}

function PlayState:enter(params)
    self.background = (params and params.background) or Background()
    self.player = Player()

    self.paused = false
    self.inVolumeMenu = false

    self.pauseMenu = MenuUI({
        {
            kind = 'label',
            label = function()
                return 'Current Difficulty: ' .. gSettings:getDifficulty()
            end
        },
        {
            label = 'Resume',
            onSelect = function()
                self.paused = false
            end
        },
        {
            label = 'Volume / Controls',
            onSelect = function()
                self.inVolumeMenu = true
            end
        },
        {
            label = 'Main Menu',
            onSelect = function()
                gStateMachine:change('title', { background = self.background })
            end
        }
    }, {
        startY = 450,
        spacing = 86,
        itemWidth = 640,
        itemHeight = 64,
        font = gFonts['medium']
    })

    self.volumePanel = VolumeControlsPanel(function()
        self.inVolumeMenu = false
    end)
end

function PlayState:update(dt)
    if self.paused then
        if self.inVolumeMenu then
            self.volumePanel:update(dt)
        else
            if love.keyboard.wasPressed('escape') or love.keyboard.wasPressed('p') then
                self.paused = false
                return
            end
            self.pauseMenu:update(dt)
        end
        return
    end

    if love.keyboard.wasPressed('escape') or love.keyboard.wasPressed('p') then
        self.paused = true
        self.inVolumeMenu = false
        return
    end

    self.background:update(dt)
    self.player:update(dt)
end

function PlayState:render()
    self.background:render()
    self.player:render()

    if self.paused then
        -- dim the frozen gameplay underneath
        love.graphics.setColor(0, 0, 0, 0.6)
        love.graphics.rectangle('fill', 0, 0, VIRTUAL_WIDTH, VIRTUAL_HEIGHT)

        if self.inVolumeMenu then
            self.volumePanel:render()
        else
            love.graphics.setFont(gFonts['large'])
            love.graphics.setColor(1, 0.9, 0.4, 1)
            love.graphics.printf('PAUSED', 0, 320, VIRTUAL_WIDTH, 'center')
            self.pauseMenu:render()
        end
        love.graphics.setColor(1, 1, 1, 1)
    end
end
