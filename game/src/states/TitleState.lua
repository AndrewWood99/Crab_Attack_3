--[[
    Crab Attack 3

    -- TitleState Class --

    Main title screen with scrolling space background, logo, title music,
    and keyboard/mouse menu navigation.
]]

TitleState = Class{__includes = BaseState}

function TitleState:enter(params)
    self.background = (params and params.background) or Background()

    if gSounds['title_music'] and not gSounds['title_music']:isPlaying() then
        gSettings:applyAudio()
        gSounds['title_music']:play()
    end

    self.menu = MenuUI({
        {
            label = 'Start',
            onSelect = function()
                if gSounds['title_music'] then
                    gSounds['title_music']:stop()
                end
                gStateMachine:change('play', { background = self.background })
            end
        },
        {
            kind = 'toggle',
            label = 'Difficulty:',
            options = DIFFICULTIES,
            value = function()
                return gSettings:getDifficulty()
            end,
            dotCount = #DIFFICULTIES,
            dotLevel = function()
                return gSettings.difficultyIndex
            end,
            onSelect = function()
                gSettings:nextDifficulty()
            end
        },
        {
            label = 'Volume / Controls',
            onSelect = function()
                gStateMachine:change('volume', { background = self.background })
            end
        },
        {
            label = 'Details',
            onSelect = function()
                gStateMachine:change('details', { background = self.background })
            end
        },
        {
            label = 'About',
            onSelect = function()
                gStateMachine:change('about', { background = self.background })
            end
        },
        {
            label = 'Quit',
            onSelect = function()
                love.event.quit()
            end
        }
    }, {
        startY = 235,
        spacing = 68,
        itemWidth = 520,
        itemHeight = 56,
        font = gFonts['medium']
    })
end

function TitleState:update(dt)
    self.background:update(dt)
    self.menu:update(dt)
end

function TitleState:render()
    self.background:render()

    -- draw Logo scaled to fit comfortably inside the virtual width
    local logo = gTextures['logo']
    local logoScale = math.min(0.82, (VIRTUAL_WIDTH - 120) / logo:getWidth())
    local logoW = logo:getWidth() * logoScale
    love.graphics.setColor(1, 1, 1, 1)
    love.graphics.draw(logo, (VIRTUAL_WIDTH - logoW) / 2, 72, 0, logoScale, logoScale)

    self.menu:render()

    love.graphics.setFont(gFonts['small'])
    love.graphics.setColor(0.75, 0.8, 0.9, 0.9)
    love.graphics.printf('Press F11 for Fullscreen', 0, VIRTUAL_HEIGHT - 44, VIRTUAL_WIDTH, 'center')
    love.graphics.setColor(1, 1, 1, 1)
end
