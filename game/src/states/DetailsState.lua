--[[
    Crab Attack 3

    -- DetailsState Class --

    Describes difficulty levels, how to play, and the order for damaging the crab.
]]

DetailsState = Class{__includes = BaseState}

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
        startY = 1090,
        spacing = 70,
        itemWidth = 340,
        itemHeight = 58,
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

    love.graphics.setColor(0.04, 0.06, 0.11, 0.9)
    love.graphics.rectangle('fill', 48, 60, VIRTUAL_WIDTH - 96, 1150, 14, 14)
    love.graphics.setColor(0.45, 0.55, 0.72, 0.9)
    love.graphics.setLineWidth(2)
    love.graphics.rectangle('line', 48, 60, VIRTUAL_WIDTH - 96, 1150, 14, 14)
    love.graphics.setLineWidth(1)

    love.graphics.setFont(gFonts['large'])
    love.graphics.setColor(1, 0.9, 0.4, 1)
    love.graphics.printf('DETAILS', 0, 90, VIRTUAL_WIDTH, 'center')

    -- How to Play & Damage Order
    love.graphics.setFont(gFonts['medium'])
    love.graphics.setColor(0.55, 0.85, 1, 1)
    love.graphics.printf('HOW TO PLAY', 82, 170, VIRTUAL_WIDTH - 164, 'left')

    love.graphics.setFont(gFonts['body'])
    love.graphics.setColor(0.92, 0.95, 1, 1)
    love.graphics.printf(
        'Your ship fires nonstop automatically. Dodge the Crab\'s attacks and ' ..
        'dismantle its components across three battle stages:\n' ..
        '• Battle 1: Disable both Claws and the Bottom Shooter.\n' ..
        '• Battle 2: Claws, Bottom Shooter, plus both Upper Missile Silos.\n' ..
        '• Battle 3: Destroy all 5 components. Once the Bottom Shooter falls off, ' ..
        'shoot the Central Power Source whenever it charges!',
        82, 218, VIRTUAL_WIDTH - 164, 'left'
    )

    -- Difficulty Settings
    love.graphics.setFont(gFonts['medium'])
    love.graphics.setColor(0.55, 0.85, 1, 1)
    love.graphics.printf('DIFFICULTIES', 82, 475, VIRTUAL_WIDTH - 164, 'left')

    love.graphics.setFont(gFonts['body'])
    love.graphics.setColor(0.92, 0.95, 1, 1)
    love.graphics.printf(
        'Free Play: Invincible permanent purple shield. Reduced crab attacks.\n\n' ..
        'Easy: 3 extra lives, 3 ship HP (shown on hull), starts with shield, ' ..
        'normal shield drops, reduced crab attacks.\n\n' ..
        'Standard: 2 extra lives, 1 ship HP, starts with shield, normal shield ' ..
        'drops, normal crab HP and attacks.\n\n' ..
        'Hard: 1 extra life, 1 ship HP, no starting shield, max 1 shield drop ' ..
        'per battle stage, higher crab HP and attack rate.\n\n' ..
        'Veteran: 0 extra lives, 1 ship HP, no shields, higher crab HP, ' ..
        'drastically increased crab attack rate.',
        82, 523, VIRTUAL_WIDTH - 164, 'left'
    )

    self.menu:render()
end
