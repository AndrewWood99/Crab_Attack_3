--[[
    Crab Attack 3 — Automated Regression Tests for MusicManager & Boss Timing

    Verifies:
      1.  Slowdown holds 'stopped' & never fires queued transitions while stopped/dead
      2.  Battle 1 tail spin-up steps 3 -> 2 -> 1 and fires GO! on Beat 2 (0.30s)
      3.  Immediate unpause mid-slowdown still lands GO! on Beat 2 (0.30s)
      4.  Battle 2 & Battle 3 tail spin-ups land GO! on Beat 2 (0.30s)
      5.  Pause with queued Battle 2 pt4 transition still fires GO! cleanly (no freeze)
      6.  Battle 1, Battle 2 (after pt0), and Battle 3 start gameplay on Beat 2 (not Beat 1)
      7.  Boss stays centered with zero sway on Beat 1, then sways immediately on Beat 2
      8.  Final Blow pause/resume returns to paused timestamp w/ 3-2-1-GO! (no early menu boot)
      9.  Pure cutscene pause/resume skips 3-2-1-GO! & resumes at exact paused moment
      10. Slowdown near a 9.6s clip boundary rolls seamlessly into next clip (no cutout)
      11. Pause w/ queued playAlternating transition fires GO! + onDownbeat once on Beat 2
      12. Death + Continue in non-looping playable stage (Missile Swarm) resumes at deathTrackPos

    Run from repo root:  lua5.1 tests/test_music_sync.lua
]]

package.path = './game/?.lua;./game/lib/?.lua;' .. package.path

-- Deterministic mock LOVE audio Source so we can simulate 60 FPS accurately
local activeMocks = {}

local function makeMockSource(dur)
    local src = {
        _dur = dur,
        _pos = 0,
        _playing = false,
        _looping = false,
        _pitch = 1.0,
        _volume = 1.0
    }
    function src:getDuration() return self._dur end
    function src:tell() return self._pos end
    function src:isPlaying() return self._playing end
    function src:isLooping() return self._looping end
    function src:setLooping(b) self._looping = b end
    function src:setPitch(p) self._pitch = p end
    function src:setVolume(v) self._volume = v end
    function src:stop() self._playing = false; self._pos = 0 end
    function src:play() self._playing = true end
    function src:seek(t) self._pos = t end
    function src:_advance(dt)
        if not self._playing then return end
        self._pos = self._pos + dt * self._pitch
        if self._pos >= self._dur then
            if self._looping then
                self._pos = self._pos % self._dur
            else
                self._pos = self._dur
                self._playing = false
            end
        end
    end
    table.insert(activeMocks, src)
    return src
end

love = {
    audio = {
        newSource = function(file, mode)
            return makeMockSource(9.60)
        end
    }
}

Class = require 'lib/class'
require 'src/constants'
require 'src/MusicManager'

local function step(mm, dt)
    for _, s in ipairs(activeMocks) do
        s:_advance(dt)
    end
    mm:update(dt)
end

local function assertNear(actual, expected, tol, msg)
    if math.abs(actual - expected) > tol then
        error(string.format('FAIL [%s]: expected %.4f +/- %.4f, got %.4f', msg, expected, tol, actual))
    end
end

local function assertEq(actual, expected, msg)
    if actual ~= expected then
        error(string.format('FAIL [%s]: expected %s, got %s', msg, tostring(expected), tostring(actual)))
    end
end

local DT = 1 / 60

-- Test 1: Slowdown stays silent and never triggers queued transitions
do
    activeMocks = {}
    local mm = MusicManager()
    mm:playAlternating({ 'battle1_pt1', 'battle1_pt2' })
    local transitioned = false
    mm:queueTransition(function() transitioned = true end)
    mm:startSlowdown(DEATH_SLOWDOWN_DURATION)

    for _ = 1, 300 do -- 5 full seconds
        step(mm, DT)
    end
    assertEq(mm.mode, 'stopped', 'slowdown ends in stopped mode')
    assertEq(mm.currentSource:isPlaying(), false, 'audio stays stopped')
    assertEq(transitioned, false, 'queued transition must NOT fire while stopped/dead')
    print('PASS 1: slowdown holds stopped & blocks queued transitions')
end

-- Test 2: Battle 1 full tail spin-up lands GO! right on Beat 2 (0.30s) of battle1_pt2
do
    activeMocks = {}
    local mm = MusicManager()
    mm:playAlternating({ 'battle1_pt1', 'battle1_pt2' })
    mm:startSlowdown(0.1)
    for _ = 1, 20 do step(mm, DT) end

    local goFired, goTrack, goPos = false, nil, nil
    local seen = {}
    mm:startTailSpinup(CONTINUE_SPINUP_DURATION, function()
        goFired = true
        goTrack = mm:getCurrentTrack()
        goPos = mm:getTime()
    end)

    for _ = 1, 300 do
        step(mm, DT)
        local lbl = mm:getCountdownLabel()
        if lbl and seen[#seen] ~= lbl then
            table.insert(seen, lbl)
        end
        if goFired then break end
    end

    assertEq(goFired, true, 'GO! fired')
    assertEq(table.concat(seen, '-'), '3-2-1', 'countdown sequence 3-2-1')
    assertEq(goTrack, 'battle1_pt2', 'advanced seamlessly to battle1_pt2 before GO!')
    assertNear(goPos, 0.30, 0.025, 'GO! lands on Beat 2 cymbal crash (0.30s)')
    print(string.format('PASS 2: Battle 1 spin-up -> 3-2-1 -> GO! on %s @ %.3fs (Beat 2)', goTrack, goPos))
end

-- Test 3: Immediate unpause mid-slowdown STILL lands GO! on Beat 2 (0.30s) of battle1_pt2
do
    activeMocks = {}
    local mm = MusicManager()
    mm:playAlternating({ 'battle1_pt1', 'battle1_pt2' })
    mm:startSlowdown(DEATH_SLOWDOWN_DURATION)
    -- pause for only 0.4s (mid-slowdown!), then immediately unpause
    for _ = 1, 24 do step(mm, DT) end

    local goFired, goTrack, goPos = false, nil, nil
    local seen = {}
    mm:startTailSpinup(CONTINUE_SPINUP_DURATION, function()
        goFired = true
        goTrack = mm:getCurrentTrack()
        goPos = mm:getTime()
    end)

    for _ = 1, 300 do
        step(mm, DT)
        local lbl = mm:getCountdownLabel()
        if lbl and seen[#seen] ~= lbl then
            table.insert(seen, lbl)
        end
        if goFired then break end
    end

    assertEq(goFired, true, 'immediate unpause GO! fired')
    assertEq(table.concat(seen, '-'), '3-2-1', 'immediate unpause countdown sequence 3-2-1')
    assertEq(goTrack, 'battle1_pt2', 'immediate unpause advanced to battle1_pt2')
    assertNear(goPos, 0.30, 0.025, 'immediate unpause GO! lands on Beat 2 (0.30s)')
    print(string.format('PASS 3: Immediate unpause -> 3-2-1 -> GO! on %s @ %.3fs (Beat 2)', goTrack, goPos))
end

-- Test 4: Battle 2 & Battle 3 tracks also land GO! right on Beat 2 cymbal crash (0.30s)
for _, case in ipairs({
    { name = 'Battle 2', seq = { 'battle2_pt2', 'battle2_pt3' }, expectTrack = 'battle2_pt3' },
    { name = 'Battle 3', seq = { 'battle3_pt1', 'battle3_pt2' }, expectTrack = 'battle3_pt2' }
}) do
    activeMocks = {}
    local mm = MusicManager()
    mm:playAlternating(case.seq)
    mm:startSlowdown(0.1)
    for _ = 1, 20 do step(mm, DT) end

    local goFired, goTrack, goPos = false, nil, nil
    mm:startTailSpinup(CONTINUE_SPINUP_DURATION, function()
        goFired = true
        goTrack = mm:getCurrentTrack()
        goPos = mm:getTime()
    end)

    for _ = 1, 300 do
        step(mm, DT)
        if goFired then break end
    end

    assertEq(goFired, true, case.name .. ' GO! fired')
    assertEq(goTrack, case.expectTrack, case.name .. ' advanced to ' .. case.expectTrack)
    assertNear(goPos, 0.30, 0.025, case.name .. ' GO! lands on Beat 2 (0.30s)')
    print(string.format('PASS 4 (%s): spin-up -> GO! on %s @ %.3fs (Beat 2)', case.name, goTrack, goPos))
end

-- Test 5: Regression for Battle 2 freeze — pausing while a queued transition (e.g. to battle2_pt4)
-- is armed must STILL fire GO! cleanly on Beat 2 of battle2_pt4 (never leave PlayState frozen!)
do
    activeMocks = {}
    local mm = MusicManager()
    mm:playAlternating({ 'battle2_pt2', 'battle2_pt3' })
    local pt4Started = false
    mm:queueTransition(function()
        pt4Started = true
        mm:playLoop('battle2_pt4')
    end)

    -- Pause (slowdown) while transition is queued, then resume
    mm:startSlowdown(0.1)
    for _ = 1, 20 do step(mm, DT) end
    assertEq(pt4Started, false, 'queued pt4 transition must not fire while paused/stopped')

    local goFired, goTrack, goPos = false, nil, nil
    mm:startTailSpinup(CONTINUE_SPINUP_DURATION, function()
        goFired = true
        goTrack = mm:getCurrentTrack()
        goPos = mm:getTime()
    end)

    for _ = 1, 300 do
        step(mm, DT)
        if goFired then break end
    end

    assertEq(pt4Started, true, 'queued pt4 transition fired on clip boundary')
    assertEq(goFired, true, 'GO! still fired after queued transition (no freeze!)')
    assertEq(goTrack, 'battle2_pt4', 'GO! fired on battle2_pt4')
    assertEq(mm.mode, 'normal', 'MusicManager returned to normal mode')
    assertNear(goPos, 0.30, 0.025, 'GO! lands on Beat 2 (0.30s) of battle2_pt4')
    print(string.format('PASS 5: Pause w/ queued pt4 transition -> GO! on %s @ %.3fs (no freeze!)', goTrack, goPos))
end

-- Test 6: Battle 1, Battle 2 (after pt0 cutscene), and Battle 3 all fire onDownbeat
-- on exact Beat 2 (0.30s), NOT on Beat 1 (0.00s..0.28s)
for _, case in ipairs({
    { name = 'Battle 1', seq = { 'battle1_pt1', 'battle1_pt2' } },
    { name = 'Battle 2', seq = { 'battle2_pt2', 'battle2_pt3' }, introClip = 'battle2_pt0' },
    { name = 'Battle 3', seq = { 'battle3_pt1', 'battle3_pt2' } }
}) do
    activeMocks = {}
    local mm = MusicManager()
    local started, startTrack, startPos = false, nil, nil
    local firedDuringBeat1 = false

    local function startBattle()
        mm:playAlternating(case.seq, function()
            started = true
            startTrack = mm:getCurrentTrack()
            startPos = mm:getTime()
        end)
    end

    if case.introClip then
        mm:playOnce(case.introClip, startBattle)
        -- run through the 9.6s intro cutscene track until battle2_pt2 starts
        for _ = 1, 600 do
            step(mm, DT)
            if mm:getCurrentTrack() == case.seq[1] then break end
        end
        assertEq(mm:getCurrentTrack(), case.seq[1], case.name .. ' transitioned from intro clip')
    else
        startBattle()
    end

    -- Step through Beat 1 (first 0.25s = 15 frames): onDownbeat MUST NOT have fired yet
    for _ = 1, 15 do
        step(mm, DT)
        if started then firedDuringBeat1 = true end
    end
    assertEq(firedDuringBeat1, false, case.name .. ' must NOT start gameplay during Beat 1')

    -- Continue stepping until Beat 2 (0.30s)
    for _ = 1, 30 do
        step(mm, DT)
        if started then break end
    end

    assertEq(started, true, case.name .. ' fired onDownbeat')
    assertEq(startTrack, case.seq[1], case.name .. ' started on ' .. case.seq[1])
    assertNear(startPos, 0.30, 0.025, case.name .. ' gameplay starts on Beat 2 (0.30s)')
    print(string.format('PASS 6 (%s): battle start held through Beat 1, fires on %s @ %.3fs (Beat 2)',
        case.name, startTrack, startPos))
end

-- Test 7: Boss stays centered and does NOT sway horizontally during Beat 1 / cutscenes,
-- then immediately starts swaying once Beat 2 enables gameplay (allowSway = true)
do
    -- Lightweight Boss stub with mock graphics so we can test Boss:update(dt, allowSway) headlessly
    local function mockImg(w, h)
        return { getWidth = function() return w end, getHeight = function() return h end }
    end
    gTextures = {
        bossBody = mockImg(800, 600),
        bossRightClaw = mockImg(200, 200),
        bossLeftClaw = mockImg(200, 200),
        bossBottom = mockImg(100, 100),
        bossCore = mockImg(100, 100)
    }
    gSettings = {
        difficulty = 'Standard',
        getDifficultyConfig = function() return { bossHpScale = 1.0, attackRateScale = 1.0 } end
    }
    require 'src/Util'
    require 'src/EnemyProjectile'
    require 'src/LaserBeam'
    require 'src/BossPart'
    require 'src/BossAttacks'
    require 'src/Boss'

    activeMocks = {}
    local mm = MusicManager()
    local boss = Boss()
    boss:setBattleStage(2)
    boss:centerImmediately()
    local centerX = boss:getCenterX()

    local gameplayActive = false
    mm:playAlternating({ 'battle2_pt2', 'battle2_pt3' }, function()
        gameplayActive = true
    end)

    -- Simulate Beat 1 (15 frames = 0.25s): boss must NOT move horizontally at all
    for _ = 1, 15 do
        step(mm, DT)
        boss:update(DT, gameplayActive)
        assertNear(boss.x, centerX, 0.0001, 'boss must stay centered during Beat 1')
    end
    assertEq(gameplayActive, false, 'gameplay still held before Beat 2')

    -- Cross Beat 2 (0.30s) and run 10 more frames: boss must now be swaying
    for _ = 1, 20 do
        step(mm, DT)
        boss:update(DT, gameplayActive)
    end
    assertEq(gameplayActive, true, 'gameplay activated on Beat 2')
    if math.abs(boss.x - centerX) < 1.0 then
        error('FAIL [boss sway]: expected boss to sway after Beat 2, but boss.x stayed at ' .. tostring(boss.x))
    end
    print(string.format('PASS 7: Boss stayed centered (x=%.1f) on Beat 1, swayed to x=%.1f after Beat 2',
        centerX, boss.x))
end

-- Test 8: Pausing & resuming during Final Blow (non-looping playable stage) resumes music
-- at the paused timestamp with 3-2-1-GO! and does NOT jump to the end / kick to main menu
do
    activeMocks = {}
    local mm = MusicManager()
    local finishedToMenu = false
    mm:playOnce('final_blow', function() finishedToMenu = true end)
    assertEq(mm:isLoopingTrack(), false, 'final_blow is non-looping')

    -- Play 4.5s into final_blow, then pause
    for _ = 1, 270 do step(mm, DT) end
    local pausedAt = mm:getTime()
    assertNear(pausedAt, 4.50, 0.05, 'played to ~4.5s in final_blow')

    mm:startSlowdown(0.1)
    for _ = 1, 20 do step(mm, DT) end
    assertEq(finishedToMenu, false, 'pausing final_blow must not trigger finish')

    local resumed, resumedAt = false, nil
    local seen = {}
    mm:startPositionResume(pausedAt, CONTINUE_SPINUP_DURATION, function()
        resumed = true
        resumedAt = mm:getTime()
    end, true)

    for _ = 1, 300 do
        step(mm, DT)
        local lbl = mm:getCountdownLabel()
        if lbl and seen[#seen] ~= lbl then table.insert(seen, lbl) end
        if resumed then break end
    end

    assertEq(resumed, true, 'final_blow resumed on GO!')
    assertEq(finishedToMenu, false, 'resuming final_blow must NOT boot to main menu!')
    assertEq(mm.currentSource:isPlaying(), true, 'final_blow audio is actively playing after resume')
    assertEq(table.concat(seen, '-'), '3-2-1', 'final_blow shows 3-2-1 countdown')
    assertNear(resumedAt, pausedAt, 0.05, 'final_blow resumes right at pausedAt')
    print(string.format('PASS 8: Final Blow pause @ %.2fs -> 3-2-1 -> GO! @ %.2fs (no early menu boot!)',
        pausedAt, resumedAt))
end

-- Test 9: Pausing & resuming during a pure cutscene (e.g. battle2_pt0) has NO 3-2-1-GO!
-- and resumes right at the exact paused moment in the music
do
    activeMocks = {}
    local mm = MusicManager()
    mm:playOnce('battle2_pt0', function() end)

    -- Play 4.2s into battle2_pt0, then pause
    for _ = 1, 252 do step(mm, DT) end
    local pausedAt = mm:getTime()

    mm:startSlowdown(0.1)
    for _ = 1, 20 do step(mm, DT) end

    local resumed, resumedAt = false, nil
    local sawAnyCountdown = false
    mm:startPositionResume(pausedAt, CONTINUE_SPINUP_DURATION, function()
        resumed = true
        resumedAt = mm:getTime()
    end, false)

    for _ = 1, 300 do
        step(mm, DT)
        if mm:getCountdownLabel() ~= nil then sawAnyCountdown = true end
        if resumed then break end
    end

    assertEq(resumed, true, 'cutscene resumed')
    assertEq(sawAnyCountdown, false, 'cutscene resume must NOT show 3-2-1 countdown')
    assertEq(mm.mode, 'normal', 'MusicManager returned directly to normal mode')
    assertNear(resumedAt, pausedAt, 0.05, 'cutscene resumed right at exact paused moment')
    print(string.format('PASS 9: Cutscene pause @ %.2fs -> smooth spinup (no 3-2-1) -> resumed @ %.2fs',
        pausedAt, resumedAt))
end

-- Test 10: Dying or pausing right near the end of a 9.6s battle clip (e.g. 9.50s)
-- seamlessly rolls into the next clip during slowdown (never cuts out abruptly!)
-- and does NOT fire any queued stage transition until resumed.
do
    activeMocks = {}
    local mm = MusicManager()
    mm:playAlternating({ 'battle2_pt2', 'battle2_pt3' })
    local pt4Fired = false
    mm:queueTransition(function()
        pt4Fired = true
        mm:playLoop('battle2_pt4')
    end)

    -- Advance right up to 9.50s (only 0.10s left in battle2_pt2!)
    for _ = 1, 570 do step(mm, DT) end
    assertNear(mm:getTime(), 9.50, 0.05, 'near end of battle2_pt2')

    mm:startSlowdown(DEATH_SLOWDOWN_DURATION)

    -- Check every frame during the slowdown (before the final frame): audio MUST stay playing!
    local totalFrames = math.floor(DEATH_SLOWDOWN_DURATION / DT)
    local cutOutEarly = false
    for f = 1, totalFrames - 2 do
        step(mm, DT)
        if not mm.currentSource:isPlaying() then
            cutOutEarly = true
            break
        end
    end
    assertEq(cutOutEarly, false, 'slowdown must NOT cut out early across a clip boundary')
    assertEq(mm:getCurrentTrack(), 'battle2_pt3', 'slowdown rolled seamlessly into battle2_pt3')
    assertEq(pt4Fired, false, 'queued transition must NOT fire during slowdown')

    -- Finish the slowdown
    for _ = 1, 10 do step(mm, DT) end
    assertEq(mm.mode, 'stopped', 'slowdown ended cleanly in stopped mode')
    assertEq(pt4Fired, false, 'queued transition still held while stopped')
    print('PASS 10: Slowdown at 9.50s rolled seamlessly across clip boundary without cutting out')
end

-- Test 11: Pausing while a queued transition calls playAlternating(tracks, onDownbeat)
-- fires GO! and onDownbeat ONCE on Beat 2 (no clobbered countdown, no double-fire)
do
    activeMocks = {}
    local mm = MusicManager()
    mm:playAlternating({ 'battle2_pt2', 'battle2_pt3' })
    local downbeatCount, goCount = 0, 0
    local goPos = nil

    mm:queueTransition(function()
        mm:playAlternating({ 'battle3_pt1', 'battle3_pt2' }, function()
            downbeatCount = downbeatCount + 1
        end)
    end)

    mm:startSlowdown(0.1)
    for _ = 1, 20 do step(mm, DT) end

    mm:startTailSpinup(CONTINUE_SPINUP_DURATION, function()
        goCount = goCount + 1
        goPos = mm:getTime()
    end)

    for _ = 1, 300 do
        step(mm, DT)
        if goCount > 0 then break end
    end
    -- run 30 extra frames to ensure onDownbeat never double-fires afterward
    for _ = 1, 30 do step(mm, DT) end

    assertEq(goCount, 1, 'GO! fired exactly once')
    assertEq(downbeatCount, 1, 'deferred onDownbeat fired exactly once')
    assertEq(mm:getCurrentTrack(), 'battle3_pt1', 'transitioned cleanly to battle3_pt1')
    assertNear(goPos, 0.30, 0.025, 'GO! + onDownbeat landed together on Beat 2 (0.30s)')
    print(string.format('PASS 11: Queued playAlternating during pause resume -> GO! + onDownbeat once @ %.3fs', goPos))
end

-- Test 12: Death + Continue during non-looping playable stage (e.g. Missile Swarm)
-- resumes right at the saved deathTrackPos (not 0.00s after slowdown stop!) with 3-2-1-GO!
do
    activeMocks = {}
    local mm = MusicManager()
    mm:playOnce('missile_swarm', function() end)

    for _ = 1, 330 do step(mm, DT) end -- 5.50s in
    local deathTrackPos = mm:getTime()
    assertNear(deathTrackPos, 5.50, 0.05, 'died at ~5.50s of missile_swarm')

    mm:startSlowdown(0.2)
    for _ = 1, 30 do step(mm, DT) end
    assertEq(mm.mode, 'stopped', 'stopped after death slowdown')
    assertEq(mm:getTime(), 0, 'source tell() resets to 0 when stopped (why deathTrackPos matters)')

    local continued, continuedAt = false, nil
    mm:startPositionResume(deathTrackPos, CONTINUE_SPINUP_DURATION, function()
        continued = true
        continuedAt = mm:getTime()
    end, true)

    for _ = 1, 300 do
        step(mm, DT)
        if continued then break end
    end

    assertEq(continued, true, 'missile_swarm continued on GO!')
    assertNear(continuedAt, deathTrackPos, 0.05, 'resumed at exact deathTrackPos, not 0:00')
    print(string.format('PASS 12: Non-looping death @ %.2fs -> Continue GO! @ %.2fs (no reset to 0:00)',
        deathTrackPos, continuedAt))
end

print('ALL 12 MUSIC SYNC REGRESSION TESTS PASSED!')
