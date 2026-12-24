--[[
    Crab Attack 3

    -- AboutState Class --

    Creator note, AI-assisted development note, and personal-project disclaimer.
    Vertical positions are computed dynamically from wrapped text height so
    sections can never overlap.
]]

AboutState = Class{__includes = BaseState}

local function drawWrapped(font, text, x, y, limit, align)
    love.graphics.setFont(font)
    love.graphics.printf(text, x, y, limit, align or 'left')
    local _, lines = font:getWrap(text, limit)
    return y + #lines * font:getHeight() * font:getLineHeight()
end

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
        startY = VIRTUAL_HEIGHT - 108,
        spacing = 60,
        itemWidth = 280,
        itemHeight = 50,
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

    local padX = 56
    local panelY = 42
    local panelH = VIRTUAL_HEIGHT - 84
    love.graphics.setColor(0.04, 0.06, 0.11, 0.9)
    love.graphics.rectangle('fill', padX, panelY, VIRTUAL_WIDTH - padX * 2, panelH, 14, 14)
    love.graphics.setColor(0.45, 0.55, 0.72, 0.9)
    love.graphics.setLineWidth(2)
    love.graphics.rectangle('line', padX, panelY, VIRTUAL_WIDTH - padX * 2, panelH, 14, 14)
    love.graphics.setLineWidth(1)

    local textX = padX + 34
    local textW = VIRTUAL_WIDTH - textX * 2
    local y = panelY + 26

    love.graphics.setColor(1, 0.9, 0.4, 1)
    y = drawWrapped(gFonts['large'], 'ABOUT', 0, y, VIRTUAL_WIDTH, 'center') + 26

    love.graphics.setColor(0.55, 0.85, 1, 1)
    y = drawWrapped(gFonts['medium'], 'CREATOR NOTE', textX, y, textW, 'left') + 10

    love.graphics.setColor(0.92, 0.95, 1, 1)
    y = drawWrapped(gFonts['body'],
        '[Andrew: add your personal bio and note about building Crab Attack 3 ' ..
        'with AI assistance here in src/states/AboutState.lua!]\n\n' ..
        'Created by Andrew Wood as a follow-on to Crab Attack 2, built in ' ..
        'LOVE2D (Lua) with AI-assisted development.',
        textX, y, textW, 'left'
    ) + 28

    love.graphics.setColor(0.55, 0.85, 1, 1)
    y = drawWrapped(gFonts['medium'], 'DISCLAIMER', textX, y, textW, 'left') + 14

    love.graphics.setColor(0.92, 0.95, 1, 1)
    drawWrapped(gFonts['body'],
        'Crab Attack 3 is a personal, non-commercial hobby project and is not ' ..
        'intended for sale or public distribution.\n\n' ..
        'Some sprites, fonts, or audio assets used during development belong ' ..
        'to their respective original creators and are included solely for ' ..
        'personal enjoyment and learning.',
        textX, y, textW, 'left'
    )

    self.menu:render()
end
