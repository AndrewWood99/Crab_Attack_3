--[[
    Crab Attack 3

    -- Settings --

    Holds player-chosen settings (difficulty and audio volumes) and applies
    volume changes to loaded audio sources.
]]

Settings = Class{}

function Settings:init()
    self.difficultyIndex = DEFAULT_DIFFICULTY_INDEX
    self.masterVolume = 0.8
    self.musicVolume = 0.7
    self.sfxVolume = 0.8
end

function Settings:getDifficulty()
    return DIFFICULTIES[self.difficultyIndex]
end

function Settings:getDifficultyConfig()
    return DIFFICULTY_CONFIG[self:getDifficulty()]
end

function Settings:nextDifficulty()
    self.difficultyIndex = (self.difficultyIndex % #DIFFICULTIES) + 1
end

function Settings:getMusicVolume()
    return self.masterVolume * self.musicVolume
end

function Settings:getSfxVolume()
    return self.masterVolume * self.sfxVolume
end

function Settings:applyAudio()
    if not gSounds then return end
    local musicVol = self:getMusicVolume()
    if gSounds['title_music'] then
        gSounds['title_music']:setVolume(musicVol)
    end
    if gSounds['battle_music'] then
        gSounds['battle_music']:setVolume(musicVol)
    end
end
