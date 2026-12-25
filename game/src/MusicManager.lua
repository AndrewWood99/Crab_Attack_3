--[[
    Crab Attack 3

    -- MusicManager Class --

    Manages all 8 stages of music from game/music/:
      - Single looping tracks (title, battle2_pt4)
      - Alternating battle loops (pt1 <-> pt2, pt2 <-> pt3)
      - Non-looping cutscene tracks with onFinish callbacks
      - Hidden end-of-track stage transitions (queueTransition)
      - Final-loop trigger (queueFinalLoop for Stage 5 pt4)
      - Smeared pitch slowdown (Death / Pause)
      - Tail reverse spin-up + exact downbeat 3-2-1-GO! resume
]]

MusicManager = Class{}

local TRACK_DEFS = {
    title          = { file = 'music/title.mp3',          mode = 'stream' },
    approaching    = { file = 'music/approaching.mp3',    mode = 'stream' },
    battle1_pt1    = { file = 'music/battle1_pt1.mp3',    mode = 'static' },
    battle1_pt2    = { file = 'music/battle1_pt2.mp3',    mode = 'static' },
    missile_swarm  = { file = 'music/missile_swarm.mp3',  mode = 'stream' },
    battle2_pt0    = { file = 'music/battle2_pt0.mp3',    mode = 'static' },
    battle2_pt2    = { file = 'music/battle2_pt2.mp3',    mode = 'static' },
    battle2_pt3    = { file = 'music/battle2_pt3.mp3',    mode = 'static' },
    battle2_pt4    = { file = 'music/battle2_pt4.mp3',    mode = 'static' },
    recovery_chase = { file = 'music/recovery_chase.mp3', mode = 'stream' },
    battle3_pt1    = { file = 'music/battle3_pt1.mp3',    mode = 'static' },
    battle3_pt2    = { file = 'music/battle3_pt2.mp3',    mode = 'static' },
    final_blow     = { file = 'music/final_blow.mp3',     mode = 'stream' }
}

function MusicManager:init()
    self.sources = {}
    self.durations = {}
    for key, def in pairs(TRACK_DEFS) do
        local src = love.audio.newSource(def.file, def.mode)
        self.sources[key] = src
        local dur = src:getDuration()
        self.durations[key] = (dur and dur > 0) and dur or 9.6
    end

    self.volume = 0.56
    self.beatDuration = 60 / BATTLE_BPM

    -- playback state
    self.currentKey = nil
    self.currentSource = nil
    self.sequence = nil       -- list of track keys
    self.seqIndex = 1
    self.loopSequence = false
    self.onSequenceFinish = nil

    -- queued end-of-track transitions (hidden sync wait)
    self.queuedTransition = nil
    self.finalLoopState = nil -- { phase = 'waiting'|'playing', onStart, onEnd }

    -- slowdown & spin-up state
    self.mode = 'normal'      -- 'normal', 'slowdown', 'spinup', 'countdown'
    self.slowdownTimer = 0
    self.slowdownDuration = DEATH_SLOWDOWN_DURATION
    self.onSlowdownDone = nil

    self.spinupTimer = 0
    self.spinupDuration = CONTINUE_SPINUP_DURATION
    self.countdownLabel = nil
    self.onGoCallback = nil
    self.lastPos = 0
    self.clipWrapped = false
end

function MusicManager:setVolume(vol)
    self.volume = math.max(0, math.min(1, vol))
    if self.currentSource and self.mode == 'normal' then
        self.currentSource:setVolume(self.volume)
    end
end

function MusicManager:stopAll()
    for _, src in pairs(self.sources) do
        src:stop()
        src:setPitch(1.0)
        src:setVolume(self.volume)
    end
    self.currentKey = nil
    self.currentSource = nil
    self.sequence = nil
    self.queuedTransition = nil
    self.finalLoopState = nil
    self.mode = 'normal'
    self.countdownLabel = nil
end

function MusicManager:startClip(key, looping)
    if self.currentSource then
        self.currentSource:stop()
        self.currentSource:setPitch(1.0)
    end

    local src = self.sources[key]
    if not src then return end

    self.currentKey = key
    self.currentSource = src
    src:setLooping(looping == true)
    src:setPitch(1.0)
    src:setVolume(self.volume)
    src:stop()
    src:play()
    self.lastPos = 0
    self.clipWrapped = false
end

function MusicManager:playLoop(key)
    self.sequence = { key }
    self.seqIndex = 1
    self.loopSequence = true
    self.onSequenceFinish = nil
    self.queuedTransition = nil
    self.finalLoopState = nil
    self.mode = 'normal'
    self.countdownLabel = nil
    -- do not use native looping when we may queue end-of-track transitions;
    -- only 'title' uses native looping directly
    local nativeLoop = (key == 'title')
    self:startClip(key, nativeLoop)
end

function MusicManager:playOnce(key, onFinish)
    self.sequence = { key }
    self.seqIndex = 1
    self.loopSequence = false
    self.onSequenceFinish = onFinish
    self.queuedTransition = nil
    self.finalLoopState = nil
    self.mode = 'normal'
    self.countdownLabel = nil
    self:startClip(key, false)
end

function MusicManager:playAlternating(keys)
    self.sequence = keys
    self.seqIndex = 1
    self.loopSequence = true
    self.onSequenceFinish = nil
    self.queuedTransition = nil
    self.finalLoopState = nil
    self.mode = 'normal'
    self.countdownLabel = nil
    self:startClip(keys[1], false)
end

-- Arms a callback to fire at the exact end of the current clip (hidden sync wait)
function MusicManager:queueTransition(callback)
    self.queuedTransition = callback
end

function MusicManager:hasQueuedTransition()
    return self.queuedTransition ~= nil or self.finalLoopState ~= nil
end

-- Stage 5 pt4 rule: finish current clip, play ONE final loop (calling onStartFinal),
-- then call onEndFinal when that final loop finishes
function MusicManager:queueFinalLoop(onStartFinal, onEndFinal)
    self.queuedTransition = nil
    self.finalLoopState = {
        phase = 'waiting',
        onStart = onStartFinal,
        onEnd = onEndFinal
    }
end

function MusicManager:startSlowdown(duration, onComplete)
    self.mode = 'slowdown'
    self.slowdownTimer = 0
    self.slowdownDuration = duration or DEATH_SLOWDOWN_DURATION
    self.onSlowdownDone = onComplete
end

-- Spins up from the tail of the current clip so 100% speed hits just before 3 beats
-- remain ('3' -> '2' -> '1'), and fires onGo right on the next clip's downbeat!
function MusicManager:startTailSpinup(duration, onGo)
    if not self.currentKey then
        if onGo then onGo() end
        return
    end

    self.mode = 'spinup'
    self.spinupTimer = 0
    self.spinupDuration = duration or CONTINUE_SPINUP_DURATION
    self.countdownLabel = nil
    self.onGoCallback = onGo

    local src = self.currentSource
    local dur = self:getDuration()
    local beatDur = self.beatDuration
    local spinupAudioAdvance = self.spinupDuration * ((DEATH_MIN_PITCH + 1.0) / 2)
    local startPos = (dur - 3.5 * beatDur - spinupAudioAdvance) % dur

    src:setLooping(false)
    src:stop()
    src:setPitch(DEATH_MIN_PITCH)
    src:setVolume(self.volume)
    src:play()
    src:seek(startPos)
    self.lastPos = startPos
    self.clipWrapped = false
end

function MusicManager:getCurrentTrack()
    return self.currentKey or 'none'
end

function MusicManager:getDuration()
    if not self.currentKey then return 0 end
    local srcDur = self.currentSource and self.currentSource:getDuration() or 0
    if srcDur and srcDur > 0 then return srcDur end
    return self.durations[self.currentKey] or 9.6
end

function MusicManager:getTime()
    if not self.currentSource then return 0 end
    return self.currentSource:tell() or 0
end

function MusicManager:getBeat()
    return math.floor(self:getTime() / self.beatDuration) + 1
end

function MusicManager:getCountdownLabel()
    return self.countdownLabel
end

function MusicManager:advanceNextClip()
    -- 1. Check queued end-of-track stage transition first
    if self.queuedTransition then
        local cb = self.queuedTransition
        self.queuedTransition = nil
        cb()
        return
    end

    -- 2. Check Stage 5 final-loop state machine
    if self.finalLoopState then
        if self.finalLoopState.phase == 'waiting' then
            self.finalLoopState.phase = 'playing'
            self:startClip(self.currentKey, false)
            if self.finalLoopState.onStart then
                self.finalLoopState.onStart()
            end
            return
        else
            local cb = self.finalLoopState.onEnd
            self.finalLoopState = nil
            if cb then cb() end
            return
        end
    end

    -- 3. Normal sequence advance
    if not self.sequence or #self.sequence == 0 then return end

    if self.seqIndex < #self.sequence then
        self.seqIndex = self.seqIndex + 1
        self:startClip(self.sequence[self.seqIndex], false)
    elseif self.loopSequence then
        self.seqIndex = 1
        self:startClip(self.sequence[1], false)
    else
        local cb = self.onSequenceFinish
        self.onSequenceFinish = nil
        if cb then cb() end
    end
end

function MusicManager:update(dt)
    if not self.currentSource then return end

    if self.mode == 'slowdown' then
        self.slowdownTimer = self.slowdownTimer + dt
        local t = math.min(1, self.slowdownTimer / self.slowdownDuration)
        if self.currentSource:isPlaying() then
            local pitch = 1.0 + (DEATH_MIN_PITCH - 1.0) * t
            self.currentSource:setPitch(math.max(DEATH_MIN_PITCH, pitch))
            local volMult = t > 0.75 and (1 - (t - 0.75) / 0.25) or 1.0
            self.currentSource:setVolume(self.volume * math.max(0, volMult))
        end
        if t >= 1 then
            self.currentSource:stop()
            self.currentSource:setPitch(1.0)
            self.currentSource:setVolume(self.volume)
            self.mode = 'normal'
            local cb = self.onSlowdownDone
            self.onSlowdownDone = nil
            if cb then cb() end
        end
        return
    end

    if self.mode == 'spinup' then
        self.spinupTimer = self.spinupTimer + dt
        local t = math.min(1, self.spinupTimer / self.spinupDuration)
        local pitch = DEATH_MIN_PITCH + (1.0 - DEATH_MIN_PITCH) * t
        self.currentSource:setPitch(pitch)
        local volMult = math.min(1, t / 0.25)
        self.currentSource:setVolume(self.volume * volMult)
        self.lastPos = self.currentSource:tell() or self.lastPos

        if t >= 1 then
            self.currentSource:setPitch(1.0)
            self.currentSource:setVolume(self.volume)
            self.mode = 'countdown'
            self.countdownLabel = nil
        end
        return
    end

    if self.mode == 'countdown' then
        self.currentSource:setPitch(1.0)
        self.currentSource:setVolume(self.volume)
        local dur = self:getDuration()
        local pos = self.currentSource:tell() or 0
        local ended = (not self.currentSource:isPlaying()) or (pos >= dur - 0.015)

        local remaining = ended and 0 or ((dur - pos) + RESUME_SYNC_OFFSET)

        if remaining <= 0 then
            self.countdownLabel = nil
            self.mode = 'normal'
            -- seamlessly start next clip in sequence on the exact downbeat
            self:advanceNextClip()
            local cb = self.onGoCallback
            self.onGoCallback = nil
            if cb then cb() end
        elseif remaining <= self.beatDuration then
            self.countdownLabel = '1'
        elseif remaining <= self.beatDuration * 2 then
            self.countdownLabel = '2'
        elseif remaining <= self.beatDuration * 3 then
            self.countdownLabel = '3'
        else
            self.countdownLabel = nil
        end
        return
    end

    -- Normal mode: check for seamless clip end (for non-natively-looped sequences/one-shots)
    if not self.currentSource:isLooping() then
        local dur = self:getDuration()
        local pos = self.currentSource:tell() or 0
        if (not self.currentSource:isPlaying()) or (dur > 0 and pos >= dur - 0.012) then
            self:advanceNextClip()
        end
    end
end
