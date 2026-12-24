--[[
    Crab Attack 3

    -- VolumeControlsState Class --

    Title screen submenu wrapping VolumeControlsPanel.
]]

VolumeControlsState = Class{__includes = BaseState}

function VolumeControlsState:enter(params)
    self.background = (params and params.background) or Background()
    self.panel = VolumeControlsPanel(function()
        gStateMachine:change('title', { background = self.background })
    end)
end

function VolumeControlsState:update(dt)
    self.background:update(dt)
    self.panel:update(dt)
end

function VolumeControlsState:render()
    self.background:render()
    self.panel:render()
end
