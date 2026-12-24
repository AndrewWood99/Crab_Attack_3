--[[
    Crab Attack 3

    -- VolumeControlsPanel --

    Reusable Volume & Controls panel used by both the Title screen submenu
    and the in-game Pause menu.
]]

VolumeControlsPanel = Class{}

function VolumeControlsPanel:init(onBack)
    self.onBack = onBack
    self.menu = MenuUI({
        {
            kind = 'slider',
            label = 'Master',
            get = function() return gSettings.masterVolume end,
            set = function(v)
                gSettings.masterVolume = v
                gSettings:applyAudio()
            end
        },
        {
            kind = 'slider',
            label = 'Music',
            get = function() return gSettings.musicVolume end,
            set = function(v)
                gSettings.musicVolume = v
                gSettings:applyAudio()
            end
        },
        {
            kind = 'slider',
            label = 'Effects',
            get = function() return gSettings.sfxVolume end,
            set = function(v)
                gSettings.sfxVolume = v
                gSettings:applyAudio()
            end
        },
        {
            label = 'Back',
            onSelect = function()
                if self.onBack then self.onBack() end
            end
        }
    }, {
        startY = 300,
        spacing = 82,
        itemWidth = 640,
        itemHeight = 60,
        font = gFonts['medium']
    })
end

function VolumeControlsPanel:update(dt)
    if love.keyboard.wasPressed('escape') then
        if self.onBack then self.onBack() end
        return
    end
    self.menu:update(dt)
end

function VolumeControlsPanel:render()
    -- dark panel backing
    love.graphics.setColor(0.04, 0.06, 0.11, 0.88)
    love.graphics.rectangle('fill', 80, 140, VIRTUAL_WIDTH - 160, 960, 14, 14)
    love.graphics.setColor(0.45, 0.55, 0.72, 0.9)
    love.graphics.setLineWidth(2)
    love.graphics.rectangle('line', 80, 140, VIRTUAL_WIDTH - 160, 960, 14, 14)
    love.graphics.setLineWidth(1)

    -- title
    love.graphics.setFont(gFonts['large'])
    love.graphics.setColor(1, 0.9, 0.4, 1)
    love.graphics.printf('VOLUME / CONTROLS', 0, 185, VIRTUAL_WIDTH, 'center')

    -- sliders + back button
    self.menu:render()

    -- controls section below sliders
    love.graphics.setFont(gFonts['medium'])
    love.graphics.setColor(1, 0.9, 0.4, 1)
    love.graphics.printf('CONTROLS', 0, 680, VIRTUAL_WIDTH, 'center')

    love.graphics.setFont(gFonts['small'])
    love.graphics.setColor(0.92, 0.95, 1, 1)
    love.graphics.printf(
        'Move Ship: Arrow Keys or WASD\n\n' ..
        'Menus: Arrow Keys / WASD + Enter, or Mouse\n\n' ..
        'Pause: Escape or P\n\n' ..
        'Toggle Fullscreen: F11',
        120, 745, VIRTUAL_WIDTH - 240, 'center'
    )

    love.graphics.setColor(1, 1, 1, 1)
end
