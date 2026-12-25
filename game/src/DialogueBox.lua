--[[
    Crab Attack 3

    -- DialogueBox Class --

    Auto-timed arcade dialogue box driven by the music Timeline.
    No button-press to advance and no skip button (per docs/DESIGN.md).
]]

DialogueBox = Class{}

local SPEAKER_COLORS = {
    ['Player'] = { 0.35, 0.85, 1.0, 1.0 },
    ['Crab']   = { 1.0,  0.42, 0.25, 1.0 },
    ['NPC']    = { 1.0,  0.88, 0.35, 1.0 }
}

function DialogueBox:init()
    self.active = false
    self.speaker = ''
    self.text = ''
    self.timer = 0
end

function DialogueBox:show(speaker, text, duration)
    self.active = true
    self.speaker = speaker or ''
    self.text = text or ''
    self.timer = duration or 3.0
end

function DialogueBox:clear()
    self.active = false
    self.timer = 0
end

function DialogueBox:update(dt)
    if not self.active then return end
    self.timer = self.timer - dt
    if self.timer <= 0 then
        self.active = false
    end
end

function DialogueBox:render()
    if not self.active then return end

    local boxW = VIRTUAL_WIDTH - 120
    local boxH = 112
    local boxX = (VIRTUAL_WIDTH - boxW) / 2
    local boxY = VIRTUAL_HEIGHT - boxH - 22

    love.graphics.setColor(0.04, 0.06, 0.12, 0.88)
    love.graphics.rectangle('fill', boxX, boxY, boxW, boxH, 10, 10)

    local accent = SPEAKER_COLORS[self.speaker] or { 0.8, 0.85, 0.95, 1 }
    love.graphics.setColor(accent)
    love.graphics.setLineWidth(2.5)
    love.graphics.rectangle('line', boxX, boxY, boxW, boxH, 10, 10)
    love.graphics.setLineWidth(1)

    love.graphics.setFont(gFonts['small'])
    love.graphics.setColor(accent)
    love.graphics.print(string.upper(self.speaker), boxX + 20, boxY + 12)

    love.graphics.setFont(gFonts['body'])
    love.graphics.setColor(0.96, 0.97, 1, 1)
    love.graphics.printf(self.text, boxX + 20, boxY + 42, boxW - 40, 'left')
    love.graphics.setColor(1, 1, 1, 1)
end
