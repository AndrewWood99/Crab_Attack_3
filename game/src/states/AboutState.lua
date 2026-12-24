--[[
    Crab Attack 3

    -- AboutState Class --

    Creator note, AI-assisted development note, and personal-project disclaimer.
]]

AboutState = Class{__includes = BaseState}

function AboutState:enter(params)
    self.background = (params and params.background) or Background()
    self.menu = MenuUI({
        {
            label = 'Back',
            onSelect = function()
                gStateMachine:change('title', { background = self.background })
            end
        }
    }, {
        startY = 1040,
        spacing = 70,
        itemWidth = 340,
        itemHeight = 58,
        font = gFonts['medium']
    })
end

function AboutState:update(dt)
    self.background:update(dt)
    if love.keyboard.wasPressed('escape') then
        gStateMachine:change('title', { background = self.background })
        return
    end
    self.menu:update(dt)
end

function AboutState:render()
    self.background:render()

    love.graphics.setColor(0.04, 0.06, 0.11, 0.9)
    love.graphics.rectangle('fill', 70, 120, VIRTUAL_WIDTH - 140, 1020, 14, 14)
    love.graphics.setColor(0.45, 0.55, 0.72, 0.9)
    love.graphics.setLineWidth(2)
    love.graphics.rectangle('line', 70, 120, VIRTUAL_WIDTH - 140, 1020, 14, 14)
    love.graphics.setLineWidth(1)

    love.graphics.setFont(gFonts['large'])
    love.graphics.setColor(1, 0.9, 0.4, 1)
    love.graphics.printf('ABOUT', 0, 165, VIRTUAL_WIDTH, 'center')

    love.graphics.setFont(gFonts['medium'])
    love.graphics.setColor(0.55, 0.85, 1, 1)
    love.graphics.printf('CREATOR NOTE', 110, 260, VIRTUAL_WIDTH - 220, 'left')

    love.graphics.setFont(gFonts['small'])
    love.graphics.setColor(0.92, 0.95, 1, 1)
    love.graphics.printf(
        '[Andrew: add your personal bio and note about building Crab Attack 3 ' ..
        'with AI assistance here in src/states/AboutState.lua!]\n\n' ..
        'Created by Andrew Wood as a follow-on to Crab Attack 2, built in ' ..
        'LOVE2D (Lua) with AI-assisted development.',
        110, 310, VIRTUAL_WIDTH - 220, 'left'
    )

    love.graphics.setFont(gFonts['medium'])
    love.graphics.setColor(0.55, 0.85, 1, 1)
    love.graphics.printf('DISCLAIMER', 110, 620, VIRTUAL_WIDTH - 220, 'left')

    love.graphics.setFont(gFonts['small'])
    love.graphics.setColor(0.92, 0.95, 1, 1)
    love.graphics.printf(
        'Crab Attack 3 is a personal, non-commercial hobby project and is not ' ..
        'intended for sale or public distribution.\n\n' ..
        'Some sprites, fonts, or audio assets used during development belong ' ..
        'to their respective original creators and are included solely for ' ..
        'personal enjoyment and learning.',
        110, 670, VIRTUAL_WIDTH - 220, 'left'
    )

    self.menu:render()
end
