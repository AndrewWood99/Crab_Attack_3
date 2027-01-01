--[[
    Crab Attack 3

    -- MusicManager Class --

    Manages all 8 stages of music from game/music/:
      - Single looping tracks (title, battle2_pt4)
      - Alternating battle loops (pt1 <-> pt2, pt2 <-> pt3)
      - Non-looping cutscene tracks with onFinish callbacks
      - Hidden end-of-track stage transitions (queueTransition)
      - Final-loop trigger (queueFinalLoop for Stage 5 pt4)
      - Smeared pitch slowdown (Death / Pause) -> holds in 'stopped' mode
      - Tail reverse spin-up + exact downbeat 3-2-1-GO! resume (and cutscene resume)
]]

MusicManager = Class{}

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
    self.pendingDownbeat = nil -- { targetTime, callback } for battle-start Beat-2 alignment

    -- slowdown & spin-up state
    -- 'normal', 'slowdown', 'stopped', 'spinup', 'countdown'
    self.mode = 'stopped'
    self.currentPitch = 1.0
    self.slowdownStartPitch = 1.0
    self.slowdownTimer = 0
    self.slowdownDuration = DEATH_SLOWDOWN_DURATION
    self.onSlowdownDone = nil

    self.spinupTimer = 0
    self.spinupDuration = CONTINUE_SPINUP_DURATION
    self.spinupStartPitch = DEATH_MIN_PITCH
    self.spinupTargetPos = nil -- nil = loop tail boundary; number = cutscene resume position
    self.countdownLabel = nil
    self.onGoCallback = nil
    self.lastPos = 0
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
    self.pendingDownbeat = nil
    self.mode = 'stopped'
    self.currentPitch = 1.0
    self.countdownLabel = nil
    self.onGoCallback = nil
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
    self.lastPos = 0
    if gLogger then
        gLogger:log('MUSIC', string.format('startClip %s (loop=%s)', tostring(key), tostring(looping == true)))
    end
end

function MusicManager:playLoop(key)
    self.sequence = { key }
    self.seqIndex = 1
    self.loopSequence = true
    self.onSequenceFinish = nil
    self.queuedTransition = nil
    self.finalLoopState = nil
    self.pendingDownbeat = nil
    self.mode = 'normal'
    self.countdownLabel = nil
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
    self.pendingDownbeat = nil
    self.mode = 'normal'
    self.countdownLabel = nil
    self:startClip(key, false)
end

-- Starts an alternating battle sequence. If onDownbeat is provided, fires it on the
-- exact musical downbeat of keys[1] (e.g. Beat 2 cymbal crash = 0.30s for Battles 1-3).
function MusicManager:playAlternating(keys, onDownbeat)
    self.sequence = keys
    self.seqIndex = 1
    self.loopSequence = true
    self.onSequenceFinish = nil
    self.queuedTransition = nil
    self.finalLoopState = nil
    self.pendingDownbeat = nil
    self.mode = 'normal'
    self.countdownLabel = nil
    self:startClip(keys[1], false)

    if onDownbeat then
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

-- Smeared slowdown from current pitch down to DEATH_MIN_PITCH, then holds in 'stopped'
-- (never auto-resumes or fires end-of-track transitions while stopped!)
function MusicManager:startSlowdown(duration, onComplete)
    self.countdownLabel = nil
    self.onGoCallback = nil
    self.pendingDownbeat = nil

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
    return (beat - 1) * self.beatDuration
end

-- Spins up from the tail of the current looping clip so 100% speed hits just before
-- 3 beats remain before the next clip's musical downbeat ('3' -> '2' -> '1'),
-- and fires onGo right on that downbeat (e.g., Beat 2 cymbal crash for Battle 1).
-- If called immediately while still slowing down, resumes smoothly from currentPitch.
function MusicManager:startTailSpinup(duration, onGo)
    if not self.currentKey or not self.currentSource then
        if onGo then onGo() end
        return
    end

    local fromPitch = (self.mode == 'slowdown' and self.currentSource:isPlaying())
        and self.currentPitch or DEATH_MIN_PITCH
    local pitchSpan = math.max(0.15, (1.0 - fromPitch) / (1.0 - DEATH_MIN_PITCH))

    self.mode = 'spinup'
    self.spinupTimer = 0
    self.spinupStartPitch = fromPitch
    self.spinupDuration = (duration or CONTINUE_SPINUP_DURATION) * pitchSpan
    self.spinupShowCountdown = true
    self.spinupTargetPos = nil
    self.spinupNextDownbeatOffset = self:getDownbeatOffset(self:getNextClipKey())
    self.spinupAdvancedToNext = false
    self.countdownLabel = nil
    self.onGoCallback = onGo

    local src = self.currentSource
    local dur = self:getDuration()
    local beatDur = self.beatDuration
    -- exact audio advance during linear ramp from fromPitch -> 1.0
    local spinupAudioAdvance = self.spinupDuration * ((fromPitch + 1.0) / 2)
    -- total distance to next downbeat = (dur - startPos) + downbeatOffset
    local totalLeadIn = 3.5 * beatDur + spinupAudioAdvance
    local startPos = (dur + self.spinupNextDownbeatOffset - totalLeadIn) % dur

    src:setLooping(false)
    src:stop()
    self.currentPitch = fromPitch
    src:setPitch(fromPitch)
    src:setVolume(self.volume)
    src:play()
    src:seek(startPos)
    self.lastPos = startPos
end

-- Resumes a paused non-looping track right at `savedPos`.
-- showCountdown = false (pure cutscenes): smooth spin-up straight into savedPos, NO 3-2-1-GO!.
-- showCountdown = true  (playable one-shots like Final Blow / Missile Swarm): spin-up + 3-2-1-GO!
-- landing on savedPos without ever jumping to the end of the track.
function MusicManager:startCutsceneResume(savedPos, duration, onResume, showCountdown)
    if not self.currentKey or not self.currentSource then
        if onResume then onResume() end
        return
    end

    local fromPitch = (self.mode == 'slowdown' and self.currentSource:isPlaying())
        and self.currentPitch or DEATH_MIN_PITCH
    local pitchSpan = math.max(0.15, (1.0 - fromPitch) / (1.0 - DEATH_MIN_PITCH))

    local dur = self:getDuration()
    local targetPos = math.max(0, math.min(savedPos or 0, math.max(0, dur - 0.15)))

    self.mode = 'spinup'
    self.spinupTimer = 0
    self.spinupStartPitch = fromPitch
    self.spinupDuration = (duration or CONTINUE_SPINUP_DURATION) * pitchSpan
    self.spinupShowCountdown = (showCountdown == true)
    self.spinupTargetPos = targetPos
    self.countdownLabel = nil
    self.onGoCallback = onResume

    local src = self.currentSource
    local beatDur = self.beatDuration
    local avgPitch = (fromPitch + 1.0) / 2
    local spinupAudioAdvance = self.spinupDuration * avgPitch
    local countdownAudio = self.spinupShowCountdown and (3.0 * beatDur) or 0

    local startPos = targetPos - countdownAudio - spinupAudioAdvance
    if startPos < 0 then
        startPos = 0
        if not self.spinupShowCountdown then
            -- Pure cutscene paused very early: shorten spinup so 100% speed hits right at targetPos
            self.spinupDuration = math.max(0.05, targetPos / avgPitch)
        else
            -- Playable one-shot paused very early: run spinup + 3-2-1 from 0 without overshooting end
            self.spinupTargetPos = math.min(math.max(0, dur - 0.15), spinupAudioAdvance + countdownAudio)
        end
    end

    src:setLooping(false)
    src:stop()
    self.currentPitch = fromPitch
    src:setPitch(fromPitch)
    src:setVolume(self.volume)
    src:play()
    src:seek(startPos)
    self.lastPos = startPos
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
        self.mode = 'stopped'
        local cb = self.onSequenceFinish
        self.onSequenceFinish = nil
        if cb then cb() end
    end
end

function MusicManager:update(dt)
    if not self.currentSource or self.mode == 'stopped' then
        return
    end

    if self.mode == 'slowdown' then
        self.slowdownTimer = self.slowdownTimer + dt
        local t = math.min(1, self.slowdownTimer / math.max(0.01, self.slowdownDuration))
        local pitch = self.slowdownStartPitch + (DEATH_MIN_PITCH - self.slowdownStartPitch) * t
        self.currentPitch = math.max(DEATH_MIN_PITCH, pitch)
        local volMult = t > 0.75 and (1 - (t - 0.75) / 0.25) or 1.0
        local targetVol = self.volume * math.max(0, volMult)

        -- If a short battle clip reaches its end mid-slowdown, seamlessly roll into the next
        -- clip at the current slowing pitch so the slowdown never cuts out abruptly
        -- (without firing queued stage transitions while dying/paused!).
        if t < 1 and not self.currentSource:isPlaying() and self.loopSequence then
            local nextKey = self:getNextClipKey()
            local nextSrc = nextKey and self.sources[nextKey]
            if nextSrc then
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
            -- stay silent in 'stopped' mode until explicitly resumed!
            self.mode = 'stopped'
            local cb = self.onSlowdownDone
            self.onSlowdownDone = nil
            if cb then cb() end
        end
        return
    end

    if self.mode == 'spinup' then
        self.spinupTimer = self.spinupTimer + dt
        local t = math.min(1, self.spinupTimer / math.max(0.01, self.spinupDuration))
        self.currentPitch = self.spinupStartPitch + (1.0 - self.spinupStartPitch) * t
        self.currentSource:setPitch(self.currentPitch)
        local volMult = (self.spinupStartPitch > DEATH_MIN_PITCH + 0.05) and 1.0 or math.min(1, t / 0.25)
        self.currentSource:setVolume(self.volume * volMult)
        self.lastPos = self.currentSource:tell() or self.lastPos

        if t >= 1 then
            self.currentPitch = 1.0
            self.currentSource:setPitch(1.0)
            self.currentSource:setVolume(self.volume)
            if self.spinupShowCountdown == false then
                -- Pure cutscene resume: no 3-2-1-GO!, resume immediately at exact paused moment
                self.mode = 'normal'
                self.countdownLabel = nil
                self.spinupTargetPos = nil
                self.spinupShowCountdown = true
                local cb = self.onGoCallback
                self.onGoCallback = nil
                if cb then cb() end
            else
                self.mode = 'countdown'
                self.countdownLabel = nil
            end
        end
        return
    end

    if self.mode == 'countdown' then
        self.currentPitch = 1.0
        self.currentSource:setPitch(1.0)
        self.currentSource:setVolume(self.volume)
        local dur = self:getDuration()
        local pos = self.currentSource:tell() or 0
        local isLoopResume = (self.spinupTargetPos == nil)

        local remaining
        local done = false

        if isLoopResume then
            local downbeatOff = self.spinupNextDownbeatOffset or 0
            if not self.spinupAdvancedToNext then
                if not self.currentSource:isPlaying() then
                    -- tail clip finished; start next clip immediately on Beat 1.
                    -- Save countdown state in case a queued transition calls playLoop/playAlternating
                    -- (which would otherwise overwrite self.mode to 'normal' and drop onGoCallback!).
                    local savedOnGo = self.onGoCallback
                    local savedTargetPos = self.spinupTargetPos
                    self.spinupAdvancedToNext = true
                    self:advanceNextClip()
                    local nextDownbeatOff = self:getDownbeatOffset(self.currentKey)
                    if gLogger then
                        gLogger:log('MUSIC', string.format(
                            'countdown advanced -> %s (downbeatOff=%.2fs)',
                            tostring(self.currentKey), nextDownbeatOff
                        ))
                    end
                    if nextDownbeatOff <= 0.005 then
                        self.onGoCallback = savedOnGo
                        self.spinupTargetPos = savedTargetPos
                        done = true
                        remaining = 0
                    else
                        -- keep countdown active through Beat 1 pickup until Beat 2 cymbal crash
                        self.mode = 'countdown'
                        self.onGoCallback = savedOnGo
                        self.spinupTargetPos = savedTargetPos
                        self.spinupNextDownbeatOffset = nextDownbeatOff
                        self.spinupAdvancedToNext = true
                        local nextPos = self.currentSource and (self.currentSource:tell() or 0) or 0
                        remaining = math.max(0.001, (nextDownbeatOff - nextPos) + RESUME_SYNC_OFFSET)
                    end
                else
                    remaining = math.max(0.001, (dur - pos) + downbeatOff + RESUME_SYNC_OFFSET)
                end
            else
                -- already playing Beat 1 pickup of the next clip; wait for Beat 2 cymbal crash!
                remaining = (downbeatOff - pos) + RESUME_SYNC_OFFSET
                if remaining <= 0 or not self.currentSource:isPlaying() then
                    done = true
                    remaining = 0
                end
            end
        else
            local target = self.spinupTargetPos
            done = (not self.currentSource:isPlaying()) or (pos >= target - 0.005)
            remaining = done and 0 or math.max(0.001, (target - pos) + RESUME_SYNC_OFFSET)
        end

        if done or (not isLoopResume and remaining <= 0) then
            self.countdownLabel = nil
            self.mode = 'normal'
            self.spinupTargetPos = nil
            self.spinupNextDownbeatOffset = 0
            self.spinupAdvancedToNext = false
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

    -- Normal mode: fire any pending battle-start downbeat callback at exact targetTime,
    -- and advance cleanly the moment the current clip finishes playing
    if self.mode == 'normal' then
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
end
