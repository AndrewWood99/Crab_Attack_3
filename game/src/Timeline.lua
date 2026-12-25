--[[
    Crab Attack 3

    -- Timeline Class --

    Data-driven Show-Coordinator cue runner. Fires timed cues locked to
    elapsed music track time (or beat numbers at BATTLE_BPM), so cutscenes
    and dialogue never drift from the music.
]]

Timeline = Class{}

function Timeline:init(cues)
    self.cues = {}
    local beatDur = 60 / BATTLE_BPM
    for _, cue in ipairs(cues or {}) do
        local copy = {}
        for k, v in pairs(cue) do
            copy[k] = v
        end
        if copy.time == nil and copy.beat ~= nil then
            copy.time = (copy.beat - 1) * beatDur
        end
        copy.time = copy.time or 0
        copy.fired = false
        table.insert(self.cues, copy)
    end
    table.sort(self.cues, function(a, b) return a.time < b.time end)
end

function Timeline:reset()
    for _, cue in ipairs(self.cues) do
        cue.fired = false
    end
end

function Timeline:update(trackTime, handler)
    for _, cue in ipairs(self.cues) do
        if not cue.fired and trackTime >= cue.time then
            cue.fired = true
            if cue.fn then
                cue.fn()
            elseif handler then
                handler(cue)
            end
        end
    end
end
