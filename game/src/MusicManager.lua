--[[
    Crab Attack 3

    -- MusicManager Class --

    Single timing authority for all 8 game stages of music in game/music/:
      - Single looping tracks (title, battle2_pt4)
      - Alternating battle loops (pt1 <-> pt2, pt2 <-> pt3) with Beat-2 downbeat callbacks
      - Non-looping cutscene & playable one-shot tracks with onFinish callbacks
      - Hidden end-of-track stage transitions (queueTransition)
      - Battle 2 final-loop trigger (queueFinalLoop for battle2_pt4)
      - Smeared pitch slowdown (Death / Pause) -> holds silent in 'stopped' mode
      - Beat-synced resume:
          * 'loop_downbeat'      : tail spin-up -> 3-2-1-GO! on next clip's downbeat (Battles 1-3)
          * 'position_countdown' : in-place spin-up -> 3-2-1-GO! at saved timestamp (Final Blow, Missile Swarm)
          * 'position_direct'    : smooth spin-up straight into saved timestamp, NO 3-2-1-GO! (pure cutscenes)
]]

MusicManager = Class{}

-- Every active track with its LOVE audio mode and primary musical downbeat (1-indexed).
-- Short 9.60s battle loops use 'static' for zero streaming lookahead and exact Beat-2 (0.30s) hits.
local TRACK_DEFS = {
    title          = { file = 'music/title.mp3',          mode = 'stream', downbeatBeat = 1 },
    approaching    = { file = 'music/approaching.mp3',    mode = 'stream', downbeatBeat = 1 },
    battle1_pt1    = { file = 'music/battle1_pt1.mp3',    mode = 'static', downbeatBeat = 2 },
    battle1_pt2    = { file = 'music/battle1_pt2.mp3',    mode = 'static', downbeatBeat = 2 },
    missile_swarm  = { file = 'music/missile_swarm.mp3',  mode = 'stream', downbeatBeat = 1 },
    battle2_pt0    = { file = 'music/battle2_pt0.mp3',    mode = 'static', downbeatBeat = 1 },
    battle2_pt2    = { file = 'music/battle2_pt2.mp3',    mode = 'static', downbeatBeat = 2 },
    battle2_pt3    = { file = 'music/battle2_pt3.mp3',    mode = 'static', downbeatBeat = 2 },
    battle2_pt4    = { file = 'music/battle2_pt4.mp3',    mode = 'static', downbeatBeat = 2 },
    recovery_chase = { file = 'music/recovery_chase.mp3', mode = 'stream', downbeatBeat = 1 },
    battle3_pt1    = { file = 'music/battle3_pt1.mp3',    mode = 'static', downbeatBeat = 2 },
    battle3_pt2    = { file = 'music/battle3_pt2.mp3',    mode = 'static', downbeatBeat = 2 },
    final_blow     = { file = 'music/final_blow.mp3',     mode = 'stream', downbeatBeat = 1 }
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

    -- Sequence state (which clip / loop / queued end-of-track transition is active)
    self.currentKey = nil
    self.currentSource = nil
    self.sequence = nil
    self.seqIndex = 1
    self.loopSequence = false
    self.onSequenceFinish = nil
    self.queuedTransition = nil
    self.finalLoopState = nil -- { phase = 'waiting'|'playing', onStart, onEnd }
    self.pendingDownbeat = nil -- { targetTime, callback } for battle-start Beat-2 alignment

    -- Transport state ('stopped', 'normal', 'slowdown', 'spinup', 'countdown')
    self.mode = 'stopped'
    self.currentPitch = 1.0

    -- Slowdown state
    self.slowdownStartPitch = 1.0
    self.slowdownTimer = 0
    self.slowdownDuration = DEATH_SLOWDOWN_DURATION
    self.onSlowdownDone = nil

    -- Spin-up & countdown resume state
    self.resumeMode = nil -- 'loop_downbeat' | 'position_countdown' | 'position_direct'
    self.spinupTimer = 0
    self.spinupDuration = CONTINUE_SPINUP_DURATION
    self.spinupStartPitch = DEATH_MIN_PITCH
    self.resumeTargetPos = nil
    self.resumeNextDownbeatOffset = 0
    self.resumeAdvancedToNext = false
    self.inCountdownAdvance = false
    self.deferredDownbeatCallback = nil
    self.countdownLabel = nil
    self.onResumeCallback = nil
end

-- =========================================================================
-- Volume & Basic Transport Queries
-- =========================================================================

function MusicManager:setVolume(vol)
    self.volume = math.max(0, math.min(1, vol))
    if self.currentSource and self.mode == 'normal' then
        self.currentSource:setVolume(self.volume)
    end
end

function MusicManager:isLoopingTrack()
    return self.loopSequence == true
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
    return math.floor(self:getTime() / BEAT_DURATION) + 1
end

function MusicManager:getCountdownLabel()
    return self.countdownLabel
end

function MusicManager:getNextClipKey()
    if not self.sequence or #self.sequence == 0 then
        return self.currentKey
    end
    if self.seqIndex < #self.sequence then
        return self.sequence[self.seqIndex + 1]
    elseif self.loopSequence then
        return self.sequence[1]
    end
    return self.currentKey
end

function MusicManager:getDownbeatOffset(key)
    local def = key and TRACK_DEFS[key]
    local beat = (def and def.downbeatBeat) or 1
    return (beat - 1) * BEAT_DURATION
end

-- =========================================================================
-- Sequence Playback API
-- =========================================================================

function MusicManager:stopAll()
    for _, src in pairs(self.sources) do
        src:stop()
        src:setPitch(1.0)
        src:setVolume(self.volume)
    end
    self.currentKey = nil
    self.currentSource = nil
    self.sequence = nil
    self.seqIndex = 1
    self.loopSequence = false
    self.onSequenceFinish = nil
    self.queuedTransition = nil
    self.finalLoopState = nil
    self.pendingDownbeat = nil
    self.mode = 'stopped'
    self.currentPitch = 1.0
    self.resumeMode = nil
    self.countdownLabel = nil
    self.onResumeCallback = nil
    self.deferredDownbeatCallback = nil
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
    self.currentPitch = 1.0
    src:setLooping(looping == true)
    src:setPitch(1.0)
    src:setVolume(self.volume)
    src:stop()
    src:play()

    if gLogger then
        gLogger:log('MUSIC', string.format('startClip %s (loop=%s)', tostring(key), tostring(looping == true)))
    end
end

-- Shared sequence setup. When called from inside a countdown's clip-boundary advance,
-- updates the sequence cleanly WITHOUT clobbering the active countdown transport.
function MusicManager:configureSequence(keys, loopSequence, onFinish, nativeLoop)
    self.sequence = keys
    self.seqIndex = 1
    self.loopSequence = loopSequence
    self.onSequenceFinish = onFinish
    self.queuedTransition = nil
    self.finalLoopState = nil
    self.pendingDownbeat = nil

    if not self.inCountdownAdvance then
        self.mode = 'normal'
        self.resumeMode = nil
        self.countdownLabel = nil
        self.onResumeCallback = nil
        self.deferredDownbeatCallback = nil
    end

    self:startClip(keys[1], nativeLoop == true)
end

function MusicManager:playLoop(key)
    self:configureSequence({ key }, true, nil, key == 'title')
end

function MusicManager:playOnce(key, onFinish)
    self:configureSequence({ key }, false, onFinish, false)
end

-- Starts an alternating battle sequence. If onDownbeat is provided, fires it on the
-- exact musical downbeat of keys[1] (e.g. Beat 2 cymbal crash = 0.30s for Battles 1-3).
function MusicManager:playAlternating(keys, onDownbeat)
    self:configureSequence(keys, true, nil, false)

    if onDownbeat then
        if self.inCountdownAdvance then
            -- Countdown itself is already waiting for the next clip's downbeat;
            -- defer onDownbeat so it fires once right alongside GO! without double-firing.
            self.deferredDownbeatCallback = onDownbeat
            return
        end

        local off = self:getDownbeatOffset(keys[1])
        if off <= 0.005 then
            onDownbeat()
        else
            self.pendingDownbeat = {
                targetTime = off,
                callback = onDownbeat
            }
        end
    end
end

-- Arms a callback to fire at the exact end of the current clip (hidden sync wait)
function MusicManager:queueTransition(callback)
    self.queuedTransition = callback
end

function MusicManager:hasQueuedTransition()
    return self.queuedTransition ~= nil or self.finalLoopState ~= nil
end

-- Game Stage 5 (Battle 2 pt4) rule: finish current clip, play ONE final loop
-- (calling onStartFinal), then call onEndFinal when that final loop finishes.
function MusicManager:queueFinalLoop(onStartFinal, onEndFinal)
    self.queuedTransition = nil
    self.finalLoopState = {
        phase = 'waiting',
        onStart = onStartFinal,
        onEnd = onEndFinal
    }
end

-- =========================================================================
-- Slowdown & Beat-Synced Resume API
-- =========================================================================

-- Smeared pitch slowdown down to DEATH_MIN_PITCH, then holds silent in 'stopped' mode
-- (never auto-resumes or fires queued stage transitions while stopped).
function MusicManager:startSlowdown(duration, onComplete)
    self.countdownLabel = nil
    self.onResumeCallback = nil
    self.deferredDownbeatCallback = nil
    self.pendingDownbeat = nil
    self.resumeMode = nil

    if not self.currentSource or not self.currentSource:isPlaying() then
        self.mode = 'stopped'
        self.currentPitch = 1.0
        if onComplete then onComplete() end
        return
    end

    self.mode = 'slowdown'
    self.slowdownStartPitch = self.currentPitch or 1.0
    self.slowdownTimer = 0
    -- scale duration proportionally if re-pausing mid-spinup
    local pitchSpan = math.max(0.05, (self.slowdownStartPitch - DEATH_MIN_PITCH) / (1.0 - DEATH_MIN_PITCH))
    self.slowdownDuration = (duration or DEATH_SLOWDOWN_DURATION) * pitchSpan
    self.onSlowdownDone = onComplete
end

-- Computes starting pitch & scaled spin-up duration (supports instant unpause mid-slowdown)
function MusicManager:computeSpinupTiming(duration)
    local fromPitch = (self.mode == 'slowdown' and self.currentSource and self.currentSource:isPlaying())
        and self.currentPitch or DEATH_MIN_PITCH
    local pitchSpan = math.max(0.15, (1.0 - fromPitch) / (1.0 - DEATH_MIN_PITCH))
    local scaledDuration = (duration or CONTINUE_SPINUP_DURATION) * pitchSpan
    return fromPitch, scaledDuration
end

-- Shared audio launcher for all spin-up resume modes
function MusicManager:beginSpinupSource(startPos, fromPitch, duration, onResume)
    self.mode = 'spinup'
    self.spinupTimer = 0
    self.spinupStartPitch = fromPitch
    self.spinupDuration = duration
    self.countdownLabel = nil
    self.onResumeCallback = onResume
    self.deferredDownbeatCallback = nil

    local src = self.currentSource
    src:setLooping(false)
    src:stop()
    self.currentPitch = fromPitch
    src:setPitch(fromPitch)
    src:setVolume(self.volume)
    src:play()
    src:seek(startPos)
end

-- Looping battle resume: spins up from the tail of the current clip so 100% speed hits
-- just before 3 beats remain before the next clip's downbeat ('3' -> '2' -> '1' -> GO!).
function MusicManager:startTailSpinup(duration, onGo)
    if not self.currentKey or not self.currentSource then
        if onGo then onGo() end
        return
    end

    local fromPitch, spinupDur = self:computeSpinupTiming(duration)
    local dur = self:getDuration()
    local nextDownbeatOff = self:getDownbeatOffset(self:getNextClipKey())

    -- exact audio advance during linear ramp from fromPitch -> 1.0
    local spinupAudioAdvance = spinupDur * ((fromPitch + 1.0) / 2)
    -- 3.5-beat lead-in guarantees full 3-2-1 visibility before the downbeat
    local totalLeadIn = 3.5 * BEAT_DURATION + spinupAudioAdvance
    local startPos = (dur + nextDownbeatOff - totalLeadIn) % dur

    self.resumeMode = 'loop_downbeat'
    self.resumeTargetPos = nil
    self.resumeNextDownbeatOffset = nextDownbeatOff
    self.resumeAdvancedToNext = false

    self:beginSpinupSource(startPos, fromPitch, spinupDur, onGo)
end

-- Non-looping track resume at an exact `savedPos`:
--   showCountdown = false -> 'position_direct'    (pure cutscenes: smooth spin-up straight into savedPos, NO 3-2-1-GO!)
--   showCountdown = true  -> 'position_countdown' (playable one-shots like Final Blow / Missile Swarm: spin-up + 3-2-1-GO!)
function MusicManager:startPositionResume(savedPos, duration, onResume, showCountdown)
    if not self.currentKey or not self.currentSource then
        if onResume then onResume() end
        return
    end

    local fromPitch, spinupDur = self:computeSpinupTiming(duration)
    local dur = self:getDuration()
    local targetPos = math.max(0, math.min(savedPos or 0, math.max(0, dur - 0.15)))
    local avgPitch = (fromPitch + 1.0) / 2
    local spinupAudioAdvance = spinupDur * avgPitch
    local countdownAudio = showCountdown and (3.0 * BEAT_DURATION) or 0

    local startPos = targetPos - countdownAudio - spinupAudioAdvance
    if startPos < 0 then
        startPos = 0
        if not showCountdown then
            -- Pure cutscene paused very early: shorten spin-up so 100% speed hits right at targetPos
            spinupDur = math.max(0.05, targetPos / avgPitch)
        else
            -- Playable one-shot paused very early: run spin-up + 3-2-1 from 0 without overshooting end
            targetPos = math.min(math.max(0, dur - 0.15), spinupAudioAdvance + countdownAudio)
        end
    end

    self.resumeMode = showCountdown and 'position_countdown' or 'position_direct'
    self.resumeTargetPos = targetPos
    self.resumeNextDownbeatOffset = 0
    self.resumeAdvancedToNext = false

    self:beginSpinupSource(startPos, fromPitch, spinupDur, onResume)
end

-- =========================================================================
-- Internal Clip Advancement & Per-Mode Updates
-- =========================================================================

function MusicManager:advanceNextClip()
    -- 1. Queued end-of-track stage transition takes highest priority
    if self.queuedTransition then
        local cb = self.queuedTransition
        self.queuedTransition = nil
        cb()
        return
    end

    -- 2. Battle 2 (Game Stage 5) pt4 final-loop state machine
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
        self.mode = 'stopped'
        local cb = self.onSequenceFinish
        self.onSequenceFinish = nil
        if cb then cb() end
    end
end

-- Continues slowdown seamlessly into the next looping clip if a short 9.6s clip ends mid-slowdown
function MusicManager:rollClipDuringSlowdown(targetVol)
    local nextKey = self:getNextClipKey()
    local nextSrc = nextKey and self.sources[nextKey]
    if not nextSrc then return end

    if self.sequence and #self.sequence > 0 then
        self.seqIndex = (self.seqIndex < #self.sequence) and (self.seqIndex + 1) or 1
    end
    self.currentKey = nextKey
    self.currentSource = nextSrc
    self.currentSource:stop()
    self.currentSource:setLooping(false)
    self.currentSource:setPitch(self.currentPitch)
    self.currentSource:setVolume(targetVol)
    self.currentSource:play()

    if gLogger then
        gLogger:log('MUSIC', 'slowdown rolled seamlessly into ' .. tostring(nextKey))
    end
end

function MusicManager:finishResume()
    self.countdownLabel = nil
    self.mode = 'normal'
    self.resumeMode = nil
    self.resumeTargetPos = nil
    self.resumeNextDownbeatOffset = 0
    self.resumeAdvancedToNext = false

    local cb = self.onResumeCallback
    local deferred = self.deferredDownbeatCallback
    self.onResumeCallback = nil
    self.deferredDownbeatCallback = nil

    if cb then cb() end
    if deferred then deferred() end
end

function MusicManager:updateSlowdown(dt)
    self.slowdownTimer = self.slowdownTimer + dt
    local t = math.min(1, self.slowdownTimer / math.max(0.01, self.slowdownDuration))
    local pitch = self.slowdownStartPitch + (DEATH_MIN_PITCH - self.slowdownStartPitch) * t
    self.currentPitch = math.max(DEATH_MIN_PITCH, pitch)
    local volMult = t > 0.75 and (1 - (t - 0.75) / 0.25) or 1.0
    local targetVol = self.volume * math.max(0, volMult)

    if t < 1 and not self.currentSource:isPlaying() and self.loopSequence then
        self:rollClipDuringSlowdown(targetVol)
    end

    if self.currentSource:isPlaying() then
        self.currentSource:setPitch(self.currentPitch)
        self.currentSource:setVolume(targetVol)
    end

    if t >= 1 then
        self.currentSource:stop()
        self.currentPitch = 1.0
        self.currentSource:setPitch(1.0)
        self.currentSource:setVolume(self.volume)
        self.mode = 'stopped'
        local cb = self.onSlowdownDone
        self.onSlowdownDone = nil
        if cb then cb() end
    end
end

function MusicManager:updateSpinup(dt)
    self.spinupTimer = self.spinupTimer + dt
    local t = math.min(1, self.spinupTimer / math.max(0.01, self.spinupDuration))
    self.currentPitch = self.spinupStartPitch + (1.0 - self.spinupStartPitch) * t
    self.currentSource:setPitch(self.currentPitch)
    local volMult = (self.spinupStartPitch > DEATH_MIN_PITCH + 0.05) and 1.0 or math.min(1, t / 0.25)
    self.currentSource:setVolume(self.volume * volMult)

    if t >= 1 then
        self.currentPitch = 1.0
        self.currentSource:setPitch(1.0)
        self.currentSource:setVolume(self.volume)

        if self.resumeMode == 'position_direct' then
            self:finishResume()
        else
            self.mode = 'countdown'
            self.countdownLabel = nil
        end
    end
end

function MusicManager:updateCountdown()
    self.currentPitch = 1.0
    self.currentSource:setPitch(1.0)
    self.currentSource:setVolume(self.volume)

    local dur = self:getDuration()
    local pos = self.currentSource:tell() or 0
    local remaining
    local done = false

    if self.resumeMode == 'loop_downbeat' then
        local downbeatOff = self.resumeNextDownbeatOffset or 0
        if not self.resumeAdvancedToNext then
            if not self.currentSource:isPlaying() then
                -- Tail clip finished: advance cleanly without clobbering active countdown transport
                self.resumeAdvancedToNext = true
                self.inCountdownAdvance = true
                self:advanceNextClip()
                self.inCountdownAdvance = false

                local nextDownbeatOff = self:getDownbeatOffset(self.currentKey)
                self.resumeNextDownbeatOffset = nextDownbeatOff
                if gLogger then
                    gLogger:log('MUSIC', string.format(
                        'countdown advanced -> %s (downbeatOff=%.2fs)',
                        tostring(self.currentKey), nextDownbeatOff
                    ))
                end

                if nextDownbeatOff <= 0.005 then
                    done = true
                    remaining = 0
                else
                    local nextPos = self.currentSource and (self.currentSource:tell() or 0) or 0
                    remaining = math.max(0.001, (nextDownbeatOff - nextPos) + RESUME_SYNC_OFFSET)
                end
            else
                remaining = math.max(0.001, (dur - pos) + downbeatOff + RESUME_SYNC_OFFSET)
            end
        else
            -- Playing Beat 1 pickup of the next clip: fire GO! right on Beat 2
            remaining = (downbeatOff - pos) + RESUME_SYNC_OFFSET
            if remaining <= 0 or not self.currentSource:isPlaying() then
                done = true
                remaining = 0
            end
        end
    else
        -- 'position_countdown': count 3-2-1 up to exact saved timestamp
        local target = self.resumeTargetPos or 0
        done = (not self.currentSource:isPlaying()) or (pos >= target - 0.005)
        remaining = done and 0 or math.max(0.001, (target - pos) + RESUME_SYNC_OFFSET)
    end

    if done or (self.resumeMode ~= 'loop_downbeat' and remaining <= 0) then
        self:finishResume()
    elseif remaining <= BEAT_DURATION then
        self.countdownLabel = '1'
    elseif remaining <= BEAT_DURATION * 2 then
        self.countdownLabel = '2'
    elseif remaining <= BEAT_DURATION * 3 then
        self.countdownLabel = '3'
    else
        self.countdownLabel = nil
    end
end

function MusicManager:updateNormal()
    if self.pendingDownbeat then
        local pos = self.currentSource:tell() or 0
        local srcEnded = (not self.currentSource:isPlaying())
        if srcEnded or pos >= self.pendingDownbeat.targetTime then
            local cb = self.pendingDownbeat.callback
            self.pendingDownbeat = nil
            if gLogger then
                gLogger:log('MUSIC', string.format('downbeat reached on %s @ %.3fs', tostring(self.currentKey), pos))
            end
            if cb then cb() end
        end
    end

    if not self.currentSource:isLooping() and not self.currentSource:isPlaying() then
        self:advanceNextClip()
    end
end

function MusicManager:update(dt)
    if not self.currentSource or self.mode == 'stopped' then
        return
    end

    if self.mode == 'slowdown' then
        self:updateSlowdown(dt)
    elseif self.mode == 'spinup' then
        self:updateSpinup(dt)
    elseif self.mode == 'countdown' then
        self:updateCountdown()
    elseif self.mode == 'normal' then
        self:updateNormal()
    end
end
