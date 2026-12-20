--[[
    Crab Attack 3

    -- TitleState Class --

    Placeholder title screen for the Stage 1 skeleton. It only proves the
    state machine is wired up; the real title screen is designed later.
]]

TitleState = Class{__includes = BaseState}

function TitleState:update(dt)
    if love.keyboard.wasPressed('escape') then
        love.event.quit()
    end
end

function TitleState:render()
    love.graphics.setFont(gFonts['large'])
    love.graphics.printf('CRAB ATTACK 3', 0, VIRTUAL_HEIGHT / 2 - 60, VIRTUAL_WIDTH, 'center')

    love.graphics.setFont(gFonts['small'])
    love.graphics.printf('Stage 1 skeleton - press Escape to quit', 0, VIRTUAL_HEIGHT / 2 + 20, VIRTUAL_WIDTH, 'center')
end
