--[[
    Crab Attack 3

    -- DetailsState Class --

    Describes difficulty levels, how to play, and the order for damaging the crab.
    Vertical positions are computed dynamically from wrapped text height so
    sections can never overlap even if font sizes or wording change.
]]

DetailsState = Class{__includes = BaseState}

local function drawWrapped(font, text, x, y, limit, align)
    love.graphics.setFont(font)
    love.graphics.printf(text, x, y, limit, align or 'left')
    local _, lines = font:getWrap(text, limit)
    return y + #lines * font:getHeight() * font:getLineHeight()
end

function DetailsState:enter(params)
    self.background = (params and params.background) or Background()
    self.menu = MenuUI({
        {
            label = 'Back',
            onSelect = function()
                gStateMachine:change('title', { background = self.background })
            end
        }
    }, {
        startY = VIRTUAL_HEIGHT - 84,
        spacing = 60,
        itemWidth = 280,
        itemHeight = 48,
        font = gFonts['medium']
    })
end

function DetailsState:update(dt)
    self.background:update(dt)
    if love.keyboard.wasPressed('escape') then
        gStateMachine:change('title', { background = self.background })
        return
    end
    self.menu:update(dt)
end

function DetailsState:render()
    self.background:render()

    local padX = 36
    local panelY = 24
    local panelH = VIRTUAL_HEIGHT - 48
    love.graphics.setColor(0.04, 0.06, 0.11, 0.9)
    love.graphics.rectangle('fill', padX, panelY, VIRTUAL_WIDTH - padX * 2, panelH, 14, 14)
    love.graphics.setColor(0.45, 0.55, 0.72, 0.9)
    love.graphics.setLineWidth(2)
    love.graphics.rectangle('line', padX, panelY, VIRTUAL_WIDTH - padX * 2, panelH, 14, 14)
    love.graphics.setLineWidth(1)

    local textX = padX + 28
    local textW = VIRTUAL_WIDTH - textX * 2
    local y = panelY + 18

    love.graphics.setColor(1, 0.9, 0.4, 1)
    y = drawWrapped(gFonts['large'], 'DETAILS', 0, y, VIRTUAL_WIDTH, 'center') + 14

    -- How to Play & Damage Order
    love.graphics.setColor(0.55, 0.85, 1, 1)
    y = drawWrapped(gFonts['medium'], 'HOW TO PLAY', textX, y, textW, 'left') + 6

    love.graphics.setColor(0.92, 0.95, 1, 1)
    y = drawWrapped(gFonts['body'],
        'Your ship fires nonstop automatically. Dodge the Crab\'s attacks and ' ..
        'dismantle its components across three battle stages:\n' ..
        '• Battle 1: Disable both Claws and the Bottom Shooter.\n' ..
        '• Battle 2: Claws, Bottom Shooter, plus both Upper Missile Silos.\n' ..
        '• Battle 3: Destroy all 5 components. Once the Bottom Shooter falls off, ' ..
        'shoot the Central Power Source whenever it charges!',
        textX, y, textW, 'left'
    ) + 16

    -- Difficulty Settings
    love.graphics.setColor(0.55, 0.85, 1, 1)
    y = drawWrapped(gFonts['medium'], 'DIFFICULTIES', textX, y, textW, 'left') + 6

    love.graphics.setColor(0.92, 0.95, 1, 1)
    local difficulties = {
        'Free Play: Invincible permanent purple shield. Reduced crab attacks.',
        'Easy: 3 extra lives, 3 ship HP (shown on hull), starts with shield, normal shield drops, reduced crab attacks.',
        'Standard: 2 extra lives, 1 ship HP, starts with shield, normal shield drops, normal crab HP and attacks.',
        'Hard: 1 extra life, 1 ship HP, no starting shield, max 1 shield drop per battle stage, higher crab HP and attack rate.',
        'Veteran: 0 extra lives, 1 ship HP, no shields, higher crab HP, drastically increased crab attack rate.'
    }
    for _, desc in ipairs(difficulties) do
        y = drawWrapped(gFonts['body'], desc, textX, y, textW, 'left') + 8
    end

    self.menu:render()
end
