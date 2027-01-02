--[[
    Crab Attack 3 — Automated Regression Tests for Boss Attacks (Stage 7)

    Verifies:
      1. Claws NEVER swipe at the same time (even across 60 seconds of active combat)
      2. Bottom Center Shooter fires at its own independent pace (unaffected by disabled parts)
      3. Right Claw laser rotates the claw to aim, anchors beam to palm bore (664, 471),
         locks vector during arming/firing while crab sways, and hits player only when firing
      4. Disabled claws (Battles 1 & 2) lose Laser / Ice Burst, keep simplified Swipe
         with NO claw extension and NO ice spikes; destroyed claws (Battle 3) stop completely
      5. When allowNewAttacks == false (death / game over), active attacks finish cleanly
         and zero new attacks start

    Run from repo root:  lua5.1 tests/test_boss_attacks.lua
]]

package.path = './game/?.lua;./game/lib/?.lua;' .. package.path

Class = require 'lib/class'
require 'src/constants'
require 'src/Util'
require 'src/EnemyProjectile'
require 'src/LaserBeam'
require 'src/BossPart'
require 'src/BossAttacks'
require 'src/Boss'

local function mockImg(w, h)
    return { getWidth = function() return w end, getHeight = function() return h end }
end

gTextures = {
    boss_body = mockImg(773, 602),
    boss_bottom = mockImg(773, 602),
    boss_left_arm = mockImg(773, 602),
    boss_left_hand = mockImg(773, 602),
    boss_right_arm = mockImg(773, 602),
    boss_right_hand = mockImg(773, 602),
    boss_lights = {}
}

gSettings = {
    difficulty = 'Standard',
    getDifficultyConfig = function() return DIFFICULTY_CONFIG['Standard'] end
}

local function makeMockPlayer(x, y)
    return {
        x = x, y = y,
        getHitbox = function(self) return self.x, self.y, PLAYER_HITBOX_RADIUS end
    }
end

local function assertEq(actual, expected, msg)
    if actual ~= expected then
        error(string.format('FAIL [%s]: expected %s, got %s', msg, tostring(expected), tostring(actual)))
    end
end

local function assertNear(actual, expected, tol, msg)
    if math.abs(actual - expected) > tol then
        error(string.format('FAIL [%s]: expected %.4f +/- %.4f, got %.4f', msg, expected, tol, actual))
    end
end

local DT = 1 / 60

-- Test 1: Claws NEVER swipe at the same time across 60 seconds of combat
do
    local boss = Boss(DIFFICULTY_CONFIG['Standard'])
    local player = makeMockPlayer(480, 600)
    local sawRightSwipe, sawLeftSwipe, sawLaser, sawBurst = false, false, false, false

    for _ = 1, 3600 do
        boss:update(DT, true, true, player)
        local rSwipe = boss.attacks:isSwiping(boss.attacks.right)
        local lSwipe = boss.attacks:isSwiping(boss.attacks.left)
        if rSwipe and lSwipe then
            error('FAIL [non-overlap]: both claws swiped simultaneously!')
        end
        if rSwipe then sawRightSwipe = true end
        if lSwipe then sawLeftSwipe = true end
        if boss.attacks.right.state == 'laser_fire' then sawLaser = true end
        if boss.attacks.left.state == 'burst_pop' then sawBurst = true end
    end

    assertEq(sawRightSwipe, true, 'Right Claw performed swipe')
    assertEq(sawLeftSwipe, true, 'Left Claw performed swipe')
    assertEq(sawLaser, true, 'Right Claw fired laser')
    assertEq(sawBurst, true, 'Left Claw performed ice burst')
    print('PASS 1: All 4 claw attacks ran cleanly over 60s with ZERO simultaneous swipes')
end

-- Test 2: Bottom Shooter fires slightly larger orange_splitter straight down, shakes near bottom,
-- explodes & splits into two opposite horizontal orange_rhombus shots, AND speeds up as parts break
do
    local function countSplitters(disableClaws)
        local boss = Boss(DIFFICULTY_CONFIG['Standard'])
        if disableClaws then
            boss.parts.left_claw.state = 'disabled'
            boss.parts.right_claw.state = 'disabled'
            boss:recomputeFireRateTarget()
            boss.fireRateMultiplier = boss.targetFireRateMultiplier -- fully ramped
        end
        local player = makeMockPlayer(480, 600)
        local spawnedSplitters = 0
        local sawShaking, sawSplitLeft, sawSplitRight, sawExplosion = false, false, false, false
        local seen = {}
        for _ = 1, 900 do -- 15 seconds
            boss:update(DT, true, true, player)
            if #boss.attacks.explosions > 0 then sawExplosion = true end
            for _, p in ipairs(boss.attacks.projectiles) do
                if p.kind == 'orange_splitter' then
                    if not seen[p] then
                        seen[p] = true
                        spawnedSplitters = spawnedSplitters + 1
                        assertNear(p.vx, 0, 0.01, 'orange_splitter travels straight down (vx == 0)')
                        if p.vy <= 0 then error('FAIL [splitter]: expected vy > 0') end
                    end
                    if p.state == 'shaking' then sawShaking = true end
                elseif p.kind == 'orange_rhombus' then
                    assertNear(p.vy, 0, 0.01, 'split rhombus travels horizontally (vy == 0)')
                    if p.vx < -50 then sawSplitLeft = true end
                    if p.vx > 50 then sawSplitRight = true end
                end
            end
        end
        assertEq(sawShaking, true, 'orange_splitter shook near bottom edge')
        assertEq(sawExplosion, true, 'orange_splitter spawned explosion visual')
        assertEq(sawSplitLeft and sawSplitRight, true, 'orange_splitter split into left & right horizontal rhombuses')
        return spawnedSplitters
    end

    local normalCount = countSplitters(false)
    local rampedCount = countSplitters(true)
    if rampedCount <= normalCount then
        error(string.format('FAIL [bottom ramp]: expected ramped (%d) > normal (%d)', rampedCount, normalCount))
    end
    -- Verify 75% player speed and that even full bottom-edge clipping cannot sneak under the floor sweep
    assertNear(BOSS_ORANGE_SHOT_SPEED, PLAYER_SPEED * 0.75, 0.01, 'splitter moves at 75% of player speed')
    assertNear(BOSS_ORANGE_SPLIT_SPEED, PLAYER_SPEED * 0.75, 0.01, 'floor sweep moves at 75% of player speed')
    local maxBottomPlayerY = (VIRTUAL_HEIGHT - 64 + 64 * PLAYER_EDGE_CLIP) + PLAYER_HITBOX_OFFSET_Y
    local bottomCamper = makeMockPlayer(480, maxBottomPlayerY)
    local sweepShot = EnemyProjectile(480, VIRTUAL_HEIGHT * BOSS_ORANGE_SPLIT_Y_RATIO, BOSS_ORANGE_SPLIT_SPEED, 0, 'orange_rhombus')
    assertEq(sweepShot:collidesPlayer(bottomCamper), true, 'player at absolute bottom clip MUST be hit by floor sweep')
    print(string.format('PASS 2: Bottom shooter splitters ramp up (%d -> %d in 15s), move at 75%% player speed, & catch bottom campers',
        normalCount, rampedCount))
end

-- Test 3: Right Claw rotates to aim; beam stays anchored to palm bore & locked angle as crab sways
do
    local boss = Boss(DIFFICULTY_CONFIG['Standard'])
    local player = makeMockPlayer(240, 620) -- bottom-left so claw must rotate noticeably
    boss.attacks:startRightLaser()

    -- Aim phase
    for _ = 1, math.floor(BOSS_LASER_AIM_TIME / DT) - 2 do
        boss:update(DT, true, true, player)
        assertEq(boss.attacks.laser:collidesPlayer(player), false, 'aiming line must not damage player')
    end

    -- Enter arming phase -> angle locks
    for _ = 1, 10 do boss:update(DT, true, true, player) end
    assertEq(boss.attacks.right.state, 'laser_arm', 'entered laser_arm')
    local lockedAngle = boss.attacks.laser.angle
    local lockedClawRot = boss.parts.right_claw.rotation
    assertNear(lockedAngle, RIGHT_CLAW_BASE_ANGLE + lockedClawRot, 0.001, 'beam vector locked to claw rotation')

    -- Move player far away during arming & verify angle stays locked while crab sways
    local bossXBefore = boss.x
    player.x = 850
    for _ = 1, math.floor(BOSS_LASER_ARM_TIME / DT) + 5 do
        boss:update(DT, true, true, player)
    end
    assertEq(boss.attacks.right.state, 'laser_fire', 'entered laser_fire')
    assertNear(boss.attacks.laser.angle, lockedAngle, 0.001, 'beam angle stayed locked during arming & firing')
    if math.abs(boss.x - bossXBefore) < 5 then
        error('FAIL [laser sway]: expected crab to keep swaying while firing laser')
    end
    local boreX, boreY = boss.attacks:getRightClawBoreWorld()
    assertNear(boss.attacks.laser.x, boreX, 0.01, 'beam origin anchored to palm bore X')
    assertNear(boss.attacks.laser.y, boreY, 0.01, 'beam origin anchored to palm bore Y')

    -- Place player directly on beam line during firing -> must collide!
    local hitPlayer = makeMockPlayer(
        boss.attacks.laser.x + math.cos(lockedAngle) * 200,
        boss.attacks.laser.y + math.sin(lockedAngle) * 200
    )
    assertEq(boss.attacks.laser:collidesPlayer(hitPlayer), true, 'firing blue beam damages player on beam line')
    print(string.format('PASS 3: Right claw laser anchored to palm bore (%.1f, %.1f), locked angle %.2f rad while swaying',
        boreX, boreY, lockedAngle))
end

-- Test 4: Disabled claws lose laser/ice burst & extensions/ice spikes, keep simplified swipe;
-- destroyed claws (Battle 3) never attack
do
    local boss = Boss(DIFFICULTY_CONFIG['Standard'])
    boss.parts.right_claw.state = 'disabled'
    boss.parts.left_claw.state = 'disabled'
    boss.parts.bottom.state = 'disabled'
    local player = makeMockPlayer(480, 600)

    local sawRSwipe, sawLSwipe = false, false
    for _ = 1, 1800 do -- 30s
        boss:update(DT, true, true, player)
        if boss.attacks.right.state == 'laser_aim' or boss.attacks.right.state == 'laser_fire' then
            error('FAIL [disabled right]: disabled right claw must NOT use laser!')
        end
        if boss.attacks.left.state == 'burst_charge' or boss.attacks.left.state == 'burst_pop' then
            error('FAIL [disabled left]: disabled left claw must NOT use ice burst!')
        end
        if boss.attacks.right.openAmt > 0.01 or boss.parts.right_claw.isOpen then
            error('FAIL [disabled right]: disabled right claw swipe must stay closed (no open claw)!')
        end
        if boss.attacks.left.iceGrowth > 0.01 or #boss.attacks.projectiles > 0 then
            error('FAIL [disabled left]: disabled claws & bottom must NOT spawn ice spikes or shots!')
        end
        if boss.attacks:isSwiping(boss.attacks.right) then sawRSwipe = true end
        if boss.attacks:isSwiping(boss.attacks.left) then sawLSwipe = true end
    end
    assertEq(sawRSwipe, true, 'disabled right claw still performs simplified swipe')
    assertEq(sawLSwipe, true, 'disabled left claw still performs simplified swipe')

    -- Battle 3 destroyed claws must not attack at all
    boss:setBattleStage(3)
    boss.parts.right_claw.state = 'destroyed'
    boss.parts.left_claw.state = 'destroyed'
    boss.parts.bottom.state = 'destroyed'
    for _ = 1, 600 do
        boss:update(DT, true, true, player)
        assertEq(boss.attacks.right.state, 'idle', 'destroyed right claw stays idle')
        assertEq(boss.attacks.left.state, 'idle', 'destroyed left claw stays idle')
    end
    print('PASS 4: Disabled claws keep simplified swipe only (no laser/burst/spikes/open claw); destroyed claws stay idle')
end

-- Test 5: When allowNewAttacks == false (death / game over), in-flight attack finishes and no new attacks start
do
    local boss = Boss(DIFFICULTY_CONFIG['Standard'])
    local player = makeMockPlayer(480, 600)
    boss.attacks:startRightSwipe(true)
    boss.attacks.left.cooldown = 0.05
    boss.attacks.bottomTimer = 0.05

    for _ = 1, 300 do -- 5s with allowNewAttacks = false
        boss:update(DT, true, false, player)
        assertEq(boss.attacks.left.state, 'idle', 'left claw must NOT start new attack when allowNewAttacks=false')
        assertEq(#boss.attacks.projectiles, 0, 'bottom shooter must NOT fire when allowNewAttacks=false')
    end
    assertEq(boss.attacks.right.state, 'idle', 'in-flight right swipe finished cleanly back to idle')
    print('PASS 5: In-flight attacks finish cleanly while allowNewAttacks=false starts zero new attacks')
end

-- Test 6: Swipe enters telegraph pause before strike, Right Claw opens on BOTH active swipe & laser,
-- and connecting arm stays anchored at shoulder (offsetX == 0) collinear with claw wrist
do
    local boss = Boss(DIFFICULTY_CONFIG['Standard'])
    local player = makeMockPlayer(480, 600)

    -- 6a. Active Right Swipe: windup -> telegraph -> strike (open) -> recover -> idle (closed)
    boss.attacks:startRightSwipe(true)
    local sawTelegraph, openDuringStrike, armAnchored = false, false, true
    for _ = 1, 200 do
        boss:update(DT, true, false, player)
        if boss.attacks.right.state == 'swipe_telegraph' then
            sawTelegraph = true
            assertEq(boss.parts.right_claw.isOpen, true, 'right claw open during swipe telegraph')
        elseif boss.attacks.right.state == 'swipe_strike' then
            if boss.parts.right_claw.isOpen then openDuringStrike = true end
            if boss.parts.right_arm.offsetX ~= 0 then armAnchored = false end
        end
        if boss.attacks.right.state == 'idle' then break end
    end
    assertEq(sawTelegraph, true, 'swipe passed through wind-up telegraph pause')
    assertEq(openDuringStrike, true, 'right claw was open during active swipe strike')
    assertEq(armAnchored, true, 'right arm remained anchored at shoulder (offsetX == 0)')
    assertEq(boss.parts.right_claw.isOpen, false, 'right claw closed after swipe finished')

    -- 6b. Right Laser: claw opens during aim/arm/fire and closes on idle
    boss.attacks:startRightLaser()
    local openDuringArm, openDuringFire = false, false
    for _ = 1, 220 do
        boss:update(DT, true, false, player)
        if boss.attacks.right.state == 'laser_arm' and boss.parts.right_claw.isOpen then
            openDuringArm = true
        elseif boss.attacks.right.state == 'laser_fire' and boss.parts.right_claw.isOpen then
            openDuringFire = true
        end
        if boss.attacks.right.state == 'idle' then break end
    end
    assertEq(openDuringArm, true, 'right claw open while arming laser')
    assertEq(openDuringFire, true, 'right claw open while firing laser')
    assertEq(boss.parts.right_claw.isOpen, false, 'right claw closed after laser recovered')
    print('PASS 6: Swipe telegraph pause, open right claw (swipe + laser), and shoulder-anchored collinear arm verified')
end

-- Test 7: Intelligent swipe targeting — Right Claw & disabled Left Claw never swipe at empty
-- opposite side; active Left Claw CAN Ice Swipe when player is on the right (flinging shards
-- across the screen) while still NEVER swiping at the same time as Right Claw!
do
    -- 7a. Player parked far LEFT (x = 90): Right Claw must NEVER swipe; Left Claw DOES swipe
    local boss = Boss(DIFFICULTY_CONFIG['Standard'])
    local leftPlayer = makeMockPlayer(90, 600)
    local leftSwiped, rightSwiped = false, false
    for _ = 1, 1200 do -- 20s
        boss:update(DT, false, true, leftPlayer)
        if boss.attacks:isSwiping(boss.attacks.left) then leftSwiped = true end
        if boss.attacks:isSwiping(boss.attacks.right) then rightSwiped = true end
    end
    assertEq(leftSwiped, true, 'Left Claw swiped when player was on left side')
    assertEq(rightSwiped, false, 'Right Claw must NOT swipe when player is far on the left side')

    -- 7b. Player parked far RIGHT (x = 870) with ACTIVE claws: both Right Claw AND active Left Claw
    --     (Ice Swipe) can swipe, and they NEVER overlap!
    boss:resetAttacks()
    local rightPlayer = makeMockPlayer(870, 600)
    leftSwiped, rightSwiped = false, false
    for _ = 1, 1800 do -- 30s
        boss:update(DT, false, true, rightPlayer)
        local lS = boss.attacks:isSwiping(boss.attacks.left)
        local rS = boss.attacks:isSwiping(boss.attacks.right)
        if lS and rS then error('FAIL [7b]: active left & right claws overlapped swipes!') end
        if lS then leftSwiped = true end
        if rS then rightSwiped = true end
    end
    assertEq(rightSwiped, true, 'Right Claw swiped when player was on right side')
    assertEq(leftSwiped, true, 'Active Left Claw CAN Ice Swipe when player is on right side')

    -- 7c. Player parked far RIGHT (x = 870) with DISABLED Left Claw: Left Claw must NOT swipe at empty air
    boss:resetAttacks()
    boss.parts.left_claw.state = 'disabled'
    leftSwiped = false
    for _ = 1, 1200 do
        boss:update(DT, false, true, rightPlayer)
        if boss.attacks:isSwiping(boss.attacks.left) then leftSwiped = true end
    end
    assertEq(leftSwiped, false, 'Disabled Left Claw must NOT swipe when player is far on the right side')
    print('PASS 7: Intelligent swipe targeting verified (active Left Ice Swipe works cross-screen; disabled & Right never swipe empty air)')
end

-- Test 8: Left Claw ice swipe keeps ice spikes attached well into deceleration, then breaks all 5
-- off at once right before farthest extension (rawT >= 0.78) flying forward along swing inertia (vx > 0)
do
    local boss = Boss(DIFFICULTY_CONFIG['Standard'])
    local player = makeMockPlayer(200, 600)
    boss.attacks:startLeftSwipe(true)

    local brokeOffEarly = false
    local brokeOffAtDecel = false
    local spikeCountOnBreak = 0
    local allForward = true

    for _ = 1, 200 do
        boss:update(DT, false, false, player)
        local l = boss.attacks.left
        if l.state == 'swipe_strike' then
            local rawT = l.timer / BOSS_SWIPE_STRIKE_TIME
            if rawT < 0.74 and #boss.attacks.projectiles > 0 then
                brokeOffEarly = true
            end
            if rawT >= 0.78 and not brokeOffAtDecel and #boss.attacks.projectiles > 0 then
                brokeOffAtDecel = true
                spikeCountOnBreak = #boss.attacks.projectiles
                assertEq(l.iceGrowth, 0, 'attached ice crystals disappear on break-off')
                for _, p in ipairs(boss.attacks.projectiles) do
                    if p.vx <= 0 then allForward = false end
                end
            end
        end
        if l.state == 'idle' then break end
    end

    assertEq(brokeOffEarly, false, 'ice spikes stayed attached through acceleration & early deceleration')
    assertEq(brokeOffAtDecel, true, 'ice spikes broke off late in deceleration before farthest extension (rawT >= 0.78)')
    assertEq(spikeCountOnBreak, 5, 'all 5 ice spikes detached together on inertia snap')
    assertEq(allForward, true, 'broken-off ice spikes flew forward (+X) along swing inertia')
    print('PASS 8: Left Claw ice swipe late inertia break-off verified (attached until rawT>=0.78, all 5 fly forward)')
end

print('ALL 8 BOSS ATTACK REGRESSION TESTS PASSED!')
