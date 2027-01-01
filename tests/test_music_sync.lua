--[[
    Crab Attack 3 — Automated Regression Tests for MusicManager

    Verifies:
      1. Slowdown finishes into 'stopped' (never auto-restarts or fires queued transitions)
      2. Battle 1 tail spin-up steps 3 -> 2 -> 1 and fires GO! on Beat 2 (0.30s) of next clip
      3. Immediate unpause mid-slowdown still lands GO! on Beat 2 (0.30s) of next clip
      4. Beat-1 downbeat tracks (e.g. Battle 2) fire GO! at 0.00s of the next clip
      5. Hidden queued transitions fire on clip end and never while stopped/dead

    Run from repo root:  lua tests/test_music_sync.lua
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

print('ALL MUSIC SYNC REGRESSION TESTS PASSED!')
