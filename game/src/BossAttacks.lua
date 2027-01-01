--[[
    Crab Attack 3

    -- BossAttacks Class --

    Owns the crab boss's attack state machines, projectiles, and laser beam.
    Runs after Boss's default idle hover each frame, overriding the local
    offset/rotation of whichever part is actively attacking and smoothly
    blending back to idle once the attack finishes.

    Design rules enforced (docs/DESIGN.md):
      - Claws NEVER swipe at the same time (mutual exclusion + breather gap).
      - Bottom center shooter fires at its own independent pace (difficulty-scaled
        only; unaffected by other attacks or disabled parts).
      - Orange rhombuses & ice spikes are dodge-only (player shots pass over).
      - Right claw rotates to aim its laser; the beam originates at the palm bore
        (664, 471) and is locked to the claw's rotation vector as the crab sways.
      - Disabled claws (Battles 1 & 2) lose laser / ice burst, but still swipe
        without claw extension or ice spikes. Destroyed claws (Battle 3) stop.
      - When allowNewAttacks == false (dying / game_over / continuing), active
        attacks finish cleanly without initiating any new attacks.
]]

BossAttacks = Class{}

local function smoothstep(t)
    local c = clamp(t, 0, 1)
    return c * c * (3 - 2 * c)
end

function BossAttacks:init(boss)
    self.boss = boss
    self.attackRateMult = (boss.diffConfig and boss.diffConfig.crabAttackRateMult) or 1.0
    self.laser = LaserBeam()
    self.projectiles = {}
    self.burstRings = {} -- brief icy burst flash rings
    self:reset()
end

function BossAttacks:reset()
    self.laser:clear()
    self.projectiles = {}
    self.burstRings = {}

    -- Independent Bottom Center Shooter timer & subtle recoil
    self.bottomTimer = 1.0 / self.attackRateMult
    self.bottomRecoil = 0

    -- Shared swipe breather so claws never overlap swipes
    self.swipeBreatherTimer = 0

    -- Right claw attack state ('idle', 'swipe_*', 'laser_*')
    self.right = {
        state = 'idle',
        timer = 0,
        cooldown = 1.6 / self.attackRateMult,
        lastKind = 'swipe', -- start with laser or swipe cleanly
        withExtension = false,
        offX = 0,
        offY = 0,
        rot = 0,
        startOffX = 0,
        startOffY = 0,
        startRot = 0,
        extensionAmt = 0
    }

    -- Left claw attack state ('idle', 'swipe_*', 'burst_*')
    self.left = {
        state = 'idle',
        timer = 0,
        cooldown = 2.6 / self.attackRateMult,
        lastKind = 'burst',
        withIce = false,
        offX = 0,
        offY = 0,
        rot = 0,
        startOffX = 0,
        startOffY = 0,
        startRot = 0,
        iceGrowth = 0,
        swipeSpikesFired = 0,
        burstCount = 9
    }
end

-- =========================================================================
-- State Helpers
-- =========================================================================

function BossAttacks:isSwiping(clawState)
    return clawState.state == 'swipe_windup'
        or clawState.state == 'swipe_strike'
        or clawState.state == 'swipe_hold'
        or clawState.state == 'swipe_recover'
end

function BossAttacks:canStartSwipe(otherClaw)
    return (not self:isSwiping(otherClaw)) and (self.swipeBreatherTimer <= 0)
end

function BossAttacks:getClawCooldown()
    local rate = math.max(0.25, self.attackRateMult * (self.boss.fireRateMultiplier or 1.0))
    return BOSS_CLAW_BASE_COOLDOWN / rate
end

function BossAttacks:getBurstSpikeCount()
    if self.attackRateMult <= 0.8 then
        return 7  -- Free Play / Easy
    elseif self.attackRateMult <= 1.1 then
        return 9  -- Standard
    else
        return 11 -- Hard / Veteran
    end
end

function BossAttacks:getPlayerTarget(player)
    if player then
        local px, py = player:getHitbox()
        return px, py
    end
    return VIRTUAL_WIDTH / 2, VIRTUAL_HEIGHT * 0.82
end

function BossAttacks:spawnProjectile(x, y, angle, speed, kind)
    local vx = math.cos(angle) * speed
    local vy = math.sin(angle) * speed
    table.insert(self.projectiles, EnemyProjectile(x, y, vx, vy, kind))
end

-- =========================================================================
-- Bottom Center Shooter (Independent Pace)
-- =========================================================================

function BossAttacks:updateBottomShooter(dt, allowNewAttacks, player)
    local bottom = self.boss.parts.bottom
    if not bottom then return end

    if self.bottomRecoil > 0 then
        self.bottomRecoil = math.max(0, self.bottomRecoil - dt * 5.0)
        bottom.offsetY = bottom.offsetY - self.bottomRecoil * 12
    end

    if bottom.state ~= 'active' or not allowNewAttacks then
        return
    end

    self.bottomTimer = self.bottomTimer - dt
    if self.bottomTimer <= 0 then
        -- Pace depends ONLY on difficulty (never speeds up when other parts are disabled)
        self.bottomTimer = BOSS_BOTTOM_FIRE_INTERVAL / self.attackRateMult
        local mx, my = bottom:localToWorld(BOTTOM_MUZZLE_X, BOTTOM_MUZZLE_Y, self.boss.x, self.boss.y, self.boss.scale)
        local px, py = self:getPlayerTarget(player)
        local angle = math.atan2(py - my, px - mx)
        self:spawnProjectile(mx, my, angle, BOSS_ORANGE_SHOT_SPEED, 'orange_rhombus')
        self.bottomRecoil = 1.0
    end
end

-- =========================================================================
-- Right Claw: Swipe (with extension when active) & Palm-Aimed Blue Laser
-- =========================================================================

function BossAttacks:getRightClawBoreWorld()
    local claw = self.boss.parts.right_claw
    return claw:localToWorld(RIGHT_CLAW_BORE_X, RIGHT_CLAW_BORE_Y, self.boss.x, self.boss.y, self.boss.scale)
end

function BossAttacks:startRightSwipe(withExtension)
    local r = self.right
    r.state = 'swipe_windup'
    r.timer = 0
    r.lastKind = 'swipe'
    r.withExtension = withExtension
    r.extensionAmt = 0
end

function BossAttacks:startRightLaser()
    local r = self.right
    r.state = 'laser_aim'
    r.timer = 0
    r.lastKind = 'laser'
    r.withExtension = false
    r.extensionAmt = 0
    self.laser:setState('aiming')
end

function BossAttacks:applyRightPose()
    local r = self.right
    local claw = self.boss.parts.right_claw
    local arm = self.boss.parts.right_arm
    if r.state == 'idle' then return end

    -- Override idle hover on right claw & drive connecting upper arm naturally
    claw.offsetX = r.offX
    claw.offsetY = r.offY
    claw.rotation = r.rot

    if arm then
        arm.offsetX = r.offX * 0.35
        arm.offsetY = r.offY * 0.38
        arm.rotation = clamp(r.rot * 0.45 - r.offY * 0.0008, -0.55, 0.55)
    end
end

function BossAttacks:updateRightClaw(dt, allowNewAttacks, player)
    local claw = self.boss.parts.right_claw
    local r = self.right

    -- Destroyed in Battle 3: cancel immediately
    if not claw or claw.state == 'destroyed' then
        r.state = 'idle'
        r.offX, r.offY, r.rot, r.extensionAmt = 0, 0, 0, 0
        self.laser:clear()
        return
    end

    -- Disabled mid-laser: cancel powerful laser cleanly and recover to idle
    if claw.state ~= 'active' and (r.state == 'laser_aim' or r.state == 'laser_arm' or r.state == 'laser_fire') then
        self.laser:clear()
        r.state = 'laser_recover'
        r.timer = 0
        r.startOffX, r.startOffY, r.startRot = r.offX, r.offY, r.rot
    end

    if r.state == 'idle' then
        r.extensionAmt = 0
        if not allowNewAttacks then return end

        r.cooldown = r.cooldown - dt
        if r.cooldown <= 0 then
            local canSwipe = self:canStartSwipe(self.left)
            if claw.state == 'active' then
                -- Alternate laser and swipe when possible; pick laser if left claw is currently swiping
                if r.lastKind == 'swipe' or not canSwipe then
                    self:startRightLaser()
                else
                    self:startRightSwipe(true)
                end
            elseif canSwipe then
                -- Disabled claw (Battles 1 & 2): simplified swipe only, no claw extension
                self:startRightSwipe(false)
            else
                -- Wait briefly for left claw to finish swiping
                r.cooldown = 0.2
            end
        end
        return
    end

    r.timer = r.timer + dt

    if r.state == 'swipe_windup' then
        local dur = 0.58
        local t = smoothstep(r.timer / dur)
        r.offX = lerp(0, 105, t)
        r.offY = lerp(0, -120, t)
        r.rot = lerp(0, -0.52, t)
        r.extensionAmt = (r.withExtension and claw.state == 'active') and t or 0
        if r.timer >= dur then
            r.state = 'swipe_strike'
            r.timer = 0
        end
    elseif r.state == 'swipe_strike' then
        local dur = 0.40
        local rawT = clamp(r.timer / dur, 0, 1)
        -- Fast sweeping arc down the right side and inward across right half of playfield
        local t = 1 - (1 - rawT) * (1 - rawT)
        if t < 0.5 then
            local k = t / 0.5
            r.offX = lerp(105, 70, k)
            r.offY = lerp(-120, 315, k)
            r.rot = lerp(-0.52, 0.10, k)
        else
            local k = (t - 0.5) / 0.5
            r.offX = lerp(70, -245, k)
            r.offY = lerp(315, 290, k)
            r.rot = lerp(0.10, 0.70, k)
        end
        r.extensionAmt = (r.withExtension and claw.state == 'active') and 1 or 0
        if r.timer >= dur then
            r.state = 'swipe_hold'
            r.timer = 0
        end
    elseif r.state == 'swipe_hold' then
        local dur = 0.12
        r.extensionAmt = (r.withExtension and claw.state == 'active') and 1 or 0
        if r.timer >= dur then
            r.state = 'swipe_recover'
            r.timer = 0
            r.startOffX, r.startOffY, r.startRot = r.offX, r.offY, r.rot
        end
    elseif r.state == 'swipe_recover' then
        local dur = 0.55
        local t = smoothstep(r.timer / dur)
        r.offX = lerp(r.startOffX, 0, t)
        r.offY = lerp(r.startOffY, 0, t)
        r.rot = lerp(r.startRot, 0, t)
        r.extensionAmt = (r.withExtension and claw.state == 'active') and (1 - t) or 0
        if r.timer >= dur then
            r.state = 'idle'
            r.offX, r.offY, r.rot, r.extensionAmt = 0, 0, 0, 0
            r.cooldown = self:getClawCooldown()
            self.swipeBreatherTimer = BOSS_SWIPE_BREATHER
        end
    elseif r.state == 'laser_aim' then
        local t = smoothstep(r.timer / 0.25)
        r.offX = lerp(0, 14, t)
        r.offY = lerp(0, -28, t)
        -- Apply current pose first so bore position reflects claw's current rotation
        self:applyRightPose()

        local bx, by = self:getRightClawBoreWorld()
        local px, py = self:getPlayerTarget(player)
        local desiredAngle = clamp(math.atan2(py - by, px - bx), 0.24 * math.pi, 0.84 * math.pi)
        local desiredRot = desiredAngle - RIGHT_CLAW_BASE_ANGLE
        local maxStep = 4.2 * dt
        r.rot = r.rot + clamp(desiredRot - r.rot, -maxStep, maxStep)

        self:applyRightPose()
        bx, by = self:getRightClawBoreWorld()
        -- Beam vector is strictly locked to the right claw's angle
        local beamAngle = RIGHT_CLAW_BASE_ANGLE + claw.rotation
        self.laser:updateAnchor(bx, by, beamAngle, dt)

        if r.timer >= BOSS_LASER_AIM_TIME then
            r.state = 'laser_arm'
            r.timer = 0
            self.laser:setState('arming')
        end
        return
    elseif r.state == 'laser_arm' then
        -- Claw angle LOCKED; keep beam anchored to palm bore as crab sways
        self:applyRightPose()
        local bx, by = self:getRightClawBoreWorld()
        local beamAngle = RIGHT_CLAW_BASE_ANGLE + claw.rotation
        local armProgress = clamp(r.timer / BOSS_LASER_ARM_TIME, 0, 1)
        self.laser:updateAnchor(bx, by, beamAngle, dt, armProgress)

        if r.timer >= BOSS_LASER_ARM_TIME then
            r.state = 'laser_fire'
            r.timer = 0
            self.laser:setState('firing')
        end
        return
    elseif r.state == 'laser_fire' then
        -- Subtle recoil tremor while sustaining the solid blue beam along the locked claw vector
        local jitter = math.sin(r.timer * 70) * 3.5
        local beamAngle = RIGHT_CLAW_BASE_ANGLE + r.rot
        local savedX, savedY = r.offX, r.offY
        r.offX = savedX - math.cos(beamAngle) * (8 + jitter)
        r.offY = savedY - math.sin(beamAngle) * (8 + jitter)
        self:applyRightPose()
        r.offX, r.offY = savedX, savedY

        local bx, by = self:getRightClawBoreWorld()
        self.laser:updateAnchor(bx, by, RIGHT_CLAW_BASE_ANGLE + claw.rotation, dt)

        if r.timer >= BOSS_LASER_FIRE_TIME then
            self.laser:clear()
            r.state = 'laser_recover'
            r.timer = 0
            r.startOffX, r.startOffY, r.startRot = r.offX, r.offY, r.rot
        end
        return
    elseif r.state == 'laser_recover' then
        local dur = 0.45
        local t = smoothstep(r.timer / dur)
        r.offX = lerp(r.startOffX, 0, t)
        r.offY = lerp(r.startOffY, 0, t)
        r.rot = lerp(r.startRot, 0, t)
        if r.timer >= dur then
            r.state = 'idle'
            r.offX, r.offY, r.rot = 0, 0, 0
            r.cooldown = self:getClawCooldown()
        end
    end

    self:applyRightPose()
end

-- =========================================================================
-- Left Claw: Ice Swipe (flinging spikes when active) & Shaking Ice Burst
-- =========================================================================

function BossAttacks:startLeftSwipe(withIce)
    local l = self.left
    l.state = 'swipe_windup'
    l.timer = 0
    l.lastKind = 'swipe'
    l.withIce = withIce
    l.iceGrowth = 0
    l.swipeSpikesFired = 0
end

function BossAttacks:startLeftBurst()
    local l = self.left
    l.state = 'burst_charge'
    l.timer = 0
    l.lastKind = 'burst'
    l.withIce = true
    l.iceGrowth = 0
    l.burstCount = self:getBurstSpikeCount()
end

function BossAttacks:applyLeftPose(jitterX, jitterY)
    local l = self.left
    local claw = self.boss.parts.left_claw
    local arm = self.boss.parts.left_arm
    if l.state == 'idle' then return end

    claw.offsetX = l.offX + (jitterX or 0)
    claw.offsetY = l.offY + (jitterY or 0)
    claw.rotation = l.rot

    if arm then
        arm.offsetX = l.offX * 0.35 + (jitterX or 0) * 0.5
        arm.offsetY = l.offY * 0.38 + (jitterY or 0) * 0.5
        arm.rotation = clamp(l.rot * 0.45 + l.offY * 0.0008, -0.55, 0.55)
    end
end

function BossAttacks:spawnLeftSwipeSpikes(waveIndex)
    local claw = self.boss.parts.left_claw
    local cx, cy = claw:getCenter(self.boss.x, self.boss.y, self.boss.scale)
    -- Fling 2 light-blue ice spikes outward/downward along the sweep arc
    local baseAngle = 0.28 * math.pi + (waveIndex - 1) * 0.16 * math.pi
    self:spawnProjectile(cx, cy, baseAngle - 0.14, BOSS_ICE_SPIKE_SPEED, 'ice_spike')
    self:spawnProjectile(cx, cy, baseAngle + 0.14, BOSS_ICE_SPIKE_SPEED * 0.92, 'ice_spike')
end

function BossAttacks:spawnLeftIceBurst()
    local claw = self.boss.parts.left_claw
    local cx, cy = claw:getCenter(self.boss.x, self.boss.y, self.boss.scale)
    local count = self.left.burstCount or 9
    local startAngle = 0.08 * math.pi
    local endAngle = 0.92 * math.pi

    for i = 0, count - 1 do
        local frac = (count > 1) and (i / (count - 1)) or 0.5
        local angle = lerp(startAngle, endAngle, frac)
        self:spawnProjectile(cx, cy, angle, BOSS_ICE_SPIKE_SPEED * 0.92, 'ice_spike')
    end

    table.insert(self.burstRings, { x = cx, y = cy, radius = 16, alpha = 0.95 })
end

function BossAttacks:updateLeftClaw(dt, allowNewAttacks)
    local claw = self.boss.parts.left_claw
    local l = self.left

    if not claw or claw.state == 'destroyed' then
        l.state = 'idle'
        l.offX, l.offY, l.rot, l.iceGrowth = 0, 0, 0, 0
        return
    end

    -- Disabled mid-burst: cancel powerful ice burst cleanly and recover to idle
    if claw.state ~= 'active' and (l.state == 'burst_charge' or l.state == 'burst_pop') then
        l.state = 'burst_recover'
        l.timer = 0
        l.iceGrowth = 0
        l.startOffX, l.startOffY, l.startRot = l.offX, l.offY, l.rot
    end

    if l.state == 'idle' then
        l.iceGrowth = 0
        if not allowNewAttacks then return end

        l.cooldown = l.cooldown - dt
        if l.cooldown <= 0 then
            local canSwipe = self:canStartSwipe(self.right)
            if claw.state == 'active' then
                if l.lastKind == 'swipe' or not canSwipe then
                    self:startLeftBurst()
                else
                    self:startLeftSwipe(true)
                end
            elseif canSwipe then
                -- Disabled claw (Battles 1 & 2): simplified swipe only, no ice spikes
                self:startLeftSwipe(false)
            else
                l.cooldown = 0.2
            end
        end
        return
    end

    l.timer = l.timer + dt
    local jitterX, jitterY = 0, 0

    if l.state == 'swipe_windup' then
        local dur = 0.60
        local t = smoothstep(l.timer / dur)
        l.offX = lerp(0, -105, t)
        l.offY = lerp(0, -120, t)
        l.rot = lerp(0, 0.52, t)
        l.iceGrowth = (l.withIce and claw.state == 'active') and t or 0
        if l.timer >= dur then
            l.state = 'swipe_strike'
            l.timer = 0
            l.swipeSpikesFired = 0
        end
    elseif l.state == 'swipe_strike' then
        local dur = 0.40
        local rawT = clamp(l.timer / dur, 0, 1)
        local t = 1 - (1 - rawT) * (1 - rawT)
        if t < 0.5 then
            local k = t / 0.5
            l.offX = lerp(-105, -70, k)
            l.offY = lerp(-120, 315, k)
            l.rot = lerp(0.52, -0.10, k)
        else
            local k = (t - 0.5) / 0.5
            l.offX = lerp(-70, 245, k)
            l.offY = lerp(315, 290, k)
            l.rot = lerp(-0.10, -0.70, k)
        end

        self:applyLeftPose(0, 0)

        -- Fling ice spikes off at 3 points along the sweep (active claw only)
        if l.withIce and claw.state == 'active' then
            l.iceGrowth = math.max(0, 1 - rawT)
            local thresholds = { 0.22, 0.52, 0.80 }
            while l.swipeSpikesFired < #thresholds and rawT >= thresholds[l.swipeSpikesFired + 1] do
                l.swipeSpikesFired = l.swipeSpikesFired + 1
                self:spawnLeftSwipeSpikes(l.swipeSpikesFired)
            end
        else
            l.iceGrowth = 0
        end

        if l.timer >= dur then
            l.state = 'swipe_hold'
            l.timer = 0
            l.iceGrowth = 0
        end
        return
    elseif l.state == 'swipe_hold' then
        local dur = 0.12
        l.iceGrowth = 0
        if l.timer >= dur then
            l.state = 'swipe_recover'
            l.timer = 0
            l.startOffX, l.startOffY, l.startRot = l.offX, l.offY, l.rot
        end
    elseif l.state == 'swipe_recover' then
        local dur = 0.55
        local t = smoothstep(l.timer / dur)
        l.offX = lerp(l.startOffX, 0, t)
        l.offY = lerp(l.startOffY, 0, t)
        l.rot = lerp(l.startRot, 0, t)
        if l.timer >= dur then
            l.state = 'idle'
            l.offX, l.offY, l.rot, l.iceGrowth = 0, 0, 0, 0
            l.cooldown = self:getClawCooldown()
            self.swipeBreatherTimer = BOSS_SWIPE_BREATHER
        end
    elseif l.state == 'burst_charge' then
        local dur = 0.85
        local t = clamp(l.timer / dur, 0, 1)
        l.offX = lerp(0, -18, smoothstep(t * 2))
        l.offY = lerp(0, -26, smoothstep(t * 2))
        l.rot = lerp(0, -0.14, smoothstep(t * 2))
        l.iceGrowth = t
        -- Escalating arm shake as ice crystals grow
        local amp = 4 + t * 14
        jitterX = math.sin(l.timer * 62) * amp
        jitterY = math.cos(l.timer * 49) * (amp * 0.65)
        if l.timer >= dur then
            self:applyLeftPose(0, 0)
            self:spawnLeftIceBurst()
            l.state = 'burst_pop'
            l.timer = 0
            l.iceGrowth = 0
        end
    elseif l.state == 'burst_pop' then
        local dur = 0.22
        if l.timer >= dur then
            l.state = 'burst_recover'
            l.timer = 0
            l.startOffX, l.startOffY, l.startRot = l.offX, l.offY, l.rot
        end
    elseif l.state == 'burst_recover' then
        local dur = 0.45
        local t = smoothstep(l.timer / dur)
        l.offX = lerp(l.startOffX, 0, t)
        l.offY = lerp(l.startOffY, 0, t)
        l.rot = lerp(l.startRot, 0, t)
        if l.timer >= dur then
            l.state = 'idle'
            l.offX, l.offY, l.rot, l.iceGrowth = 0, 0, 0, 0
            l.cooldown = self:getClawCooldown()
        end
    end

    self:applyLeftPose(jitterX, jitterY)
end

-- =========================================================================
-- Frame Update, Collisions & Rendering
-- =========================================================================

function BossAttacks:update(dt, allowNewAttacks, player)
    if self.swipeBreatherTimer > 0 then
        self.swipeBreatherTimer = math.max(0, self.swipeBreatherTimer - dt)
    end

    self:updateBottomShooter(dt, allowNewAttacks, player)
    self:updateRightClaw(dt, allowNewAttacks, player)
    self:updateLeftClaw(dt, allowNewAttacks)

    -- Update in-flight dodge-only projectiles
    for i = #self.projectiles, 1, -1 do
        local p = self.projectiles[i]
        p:update(dt)
        if p.remove then
            table.remove(self.projectiles, i)
        end
    end

    -- Update icy burst flash rings
    for i = #self.burstRings, 1, -1 do
        local ring = self.burstRings[i]
        ring.radius = ring.radius + 260 * dt
        ring.alpha = ring.alpha - dt * 3.6
        if ring.alpha <= 0 then
            table.remove(self.burstRings, i)
        end
    end
end

-- Returns true if any active attack hazard (projectile, firing laser, or right-claw extension) hits player
function BossAttacks:collidesPlayer(player)
    if self.laser:collidesPlayer(player) then
        return true
    end

    for _, p in ipairs(self.projectiles) do
        if p:collidesPlayer(player) then
            return true
        end
    end

    -- Active Right Claw swipe extension jaws hitbox (only during active strike/hold)
    if self.right.extensionAmt > 0.5 and (self.right.state == 'swipe_strike' or self.right.state == 'swipe_hold') then
        local claw = self.boss.parts.right_claw
        local px, py, pr = player:getHitbox()
        local ex, ey = claw:localToWorld(645, 560, self.boss.x, self.boss.y, self.boss.scale)
        if circlesCollide(px, py, pr, ex, ey, 46 * self.boss.scale) then
            return true
        end
    end

    return false
end

-- Draws placeholder claw attachments (right claw extension, left claw growing ice spikes),
-- icy burst rings, laser beam, and enemy projectiles.
function BossAttacks:render()
    local scale = self.boss.scale

    -- 1. Right claw energy extension jaws (active swipe only)
    if self.right.extensionAmt > 0.05 then
        local claw = self.boss.parts.right_claw
        local amt = self.right.extensionAmt
        local bx, by = claw:localToWorld(660, 500, self.boss.x, self.boss.y, scale)
        local angle = RIGHT_CLAW_BASE_ANGLE + claw.rotation
        love.graphics.push()
        love.graphics.translate(bx, by)
        love.graphics.rotate(angle)
        local len = 64 * scale * amt
        local spread = 24 * scale * amt
        love.graphics.setColor(0.35, 0.82, 1.0, 0.85 * amt)
        -- Two glowing energy pincer blades jutting forward from the open claw
        love.graphics.polygon('fill',
            0, -spread * 0.45,
            len, -spread,
            len * 0.68, -spread * 0.15
        )
        love.graphics.polygon('fill',
            0, spread * 0.45,
            len, spread,
            len * 0.68, spread * 0.15
        )
        love.graphics.setColor(0.88, 0.98, 1.0, 0.95 * amt)
        love.graphics.setLineWidth(2)
        love.graphics.polygon('line', 0, -spread * 0.45, len, -spread, len * 0.68, -spread * 0.15)
        love.graphics.polygon('line', 0, spread * 0.45, len, spread, len * 0.68, spread * 0.15)
        love.graphics.setLineWidth(1)
        love.graphics.pop()
    end

    -- 2. Left claw growing ice crystal spikes (active ice swipe windup & ice burst charge)
    if self.left.iceGrowth > 0.05 then
        local claw = self.boss.parts.left_claw
        local g = self.left.iceGrowth
        local cx, cy = claw:getCenter(self.boss.x, self.boss.y, scale)
        local count = (self.left.state == 'burst_charge') and (self.left.burstCount or 9) or 5
        local startA = (self.left.state == 'burst_charge') and (0.08 * math.pi) or (0.35 * math.pi)
        local endA = (self.left.state == 'burst_charge') and (0.92 * math.pi) or (1.10 * math.pi)

        for i = 0, count - 1 do
            local frac = (count > 1) and (i / (count - 1)) or 0.5
            local a = lerp(startA, endA, frac) + claw.rotation
            local baseDist = 32 * scale
            local sx = cx + math.cos(a) * baseDist
            local sy = cy + math.sin(a) * baseDist
            local halfLen = 22 * g
            local halfWid = 6 * g

            love.graphics.push()
            love.graphics.translate(sx + math.cos(a) * halfLen, sy + math.sin(a) * halfLen)
            love.graphics.rotate(a)
            local verts = { halfLen, 0, 0, halfWid, -halfLen, 0, 0, -halfWid }
            love.graphics.setColor(0.58, 0.88, 1.0, 0.92)
            love.graphics.polygon('fill', verts)
            love.graphics.setColor(0.92, 0.99, 1.0, 1.0)
            love.graphics.setLineWidth(1.5)
            love.graphics.polygon('line', verts)
            love.graphics.setLineWidth(1)
            love.graphics.pop()
        end
    end

    -- 3. Ice burst pop shockwave rings
    for _, ring in ipairs(self.burstRings) do
        love.graphics.setColor(0.65, 0.92, 1.0, ring.alpha)
        love.graphics.setLineWidth(4)
        love.graphics.circle('line', ring.x, ring.y, ring.radius)
        love.graphics.setLineWidth(1)
    end

    -- 4. Right claw laser beam (aiming / arming / firing)
    self.laser:render()

    -- 5. Enemy projectiles (orange rhombuses & ice spikes)
    for _, p in ipairs(self.projectiles) do
        p:render()
    end

    love.graphics.setColor(1, 1, 1, 1)
end

function BossAttacks:renderDebug()
    self.laser:renderDebug()
    for _, p in ipairs(self.projectiles) do
        p:renderDebug()
    end
end
