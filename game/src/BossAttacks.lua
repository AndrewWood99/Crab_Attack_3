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
      - Right claw opens its 3 mechanical claw prongs during active swipes AND
        during laser aim/arm/fire (ready for RightHandOpen.png asset swap).
      - Connecting arm stays anchored at the shoulder and rotates collinearly to
        aim straight at the claw wrist; telescopic extension continues straight
        out the end of the arm sprite with zero extra joint bend.
      - Disabled claws (Battles 1 & 2) lose laser / ice burst, but still swipe
        without claw open/extension or ice spikes. Destroyed claws (Battle 3) stop.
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
    self.burstRings = {}
    self.explosions = {}
    self:reset()
end

function BossAttacks:reset()
    self.laser:clear()
    self.projectiles = {}
    self.burstRings = {}
    self.explosions = {}

    if self.boss.parts and self.boss.parts.right_claw then
        self.boss.parts.right_claw:setOpen(false)
    end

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
        lastKind = 'swipe',
        withOpenClaw = false,
        offX = 0,
        offY = 0,
        rot = 0,
        startOffX = 0,
        startOffY = 0,
        startRot = 0,
        openAmt = 0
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
        burstCount = 9,
        attachedSpikes = {}
    }
end

-- =========================================================================
-- State & Geometry Helpers
-- =========================================================================

function BossAttacks:isSwiping(clawState)
    return clawState.state == 'swipe_windup'
        or clawState.state == 'swipe_telegraph'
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

-- Returns true if the player is on the given side ('left' or 'right') of the crab's
-- horizontal center (with a small center overlap so dead-center positioning can be swiped).
function BossAttacks:isPlayerOnSide(side, player)
    local px = self:getPlayerTarget(player)
    local bossCenterX = self.boss.x + self.boss.width * 0.5
    local centerOverlap = 32
    if side == 'right' then
        return px >= bossCenterX - centerOverlap
    else
        return px <= bossCenterX + centerOverlap
    end
end

function BossAttacks:spawnProjectile(x, y, angle, speed, kind)
    local vx = math.cos(angle) * speed
    local vy = math.sin(angle) * speed
    table.insert(self.projectiles, EnemyProjectile(x, y, vx, vy, kind))
end

-- Anchors the connecting arm at the crab's shoulder and rotates the existing arm sprite
-- straight toward the claw's wrist socket so any telescopic extension is 100% collinear.
function BossAttacks:aimArmAtClaw(arm, claw, armBaseAngle, wristLocalX, wristLocalY)
    if not arm or not claw then return end
    -- Shoulder stays anchored to body hover (never drifts off the shoulder!)
    arm.offsetX = 0
    local sx, sy = arm:localToWorld(arm.pivotX, arm.pivotY, self.boss.x, self.boss.y, self.boss.scale)
    local wx, wy = claw:localToWorld(wristLocalX, wristLocalY, self.boss.x, self.boss.y, self.boss.scale)
    local aimAngle = math.atan2(wy - sy, wx - sx)
    arm.rotation = aimAngle - armBaseAngle
end

-- =========================================================================
-- Bottom Center Shooter (Straight-Down Floor-Sweep Splitter; Ramps w/ Parts)
-- =========================================================================

function BossAttacks:updateBottomShooter(dt, allowNewAttacks)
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
        -- Participates in smooth fire-rate ramp as other parts are disabled
        local rate = math.max(0.25, self.attackRateMult * (self.boss.fireRateMultiplier or 1.0))
        self.bottomTimer = BOSS_BOTTOM_FIRE_INTERVAL / rate
        local mx, my = bottom:localToWorld(BOTTOM_MUZZLE_X, BOTTOM_MUZZLE_Y, self.boss.x, self.boss.y, self.boss.scale)
        -- Fires slightly larger slow rhombus straight down to flush bottom-edge campers
        self:spawnProjectile(mx, my, math.pi / 2, BOSS_ORANGE_SHOT_SPEED, 'orange_splitter')
        self.bottomRecoil = 1.0
    end
end

-- =========================================================================
-- Right Claw: Swipe (with open claw when active) & Palm-Aimed Blue Laser
-- =========================================================================

function BossAttacks:getRightClawBoreWorld()
    local claw = self.boss.parts.right_claw
    return claw:localToWorld(RIGHT_CLAW_BORE_X, RIGHT_CLAW_BORE_Y, self.boss.x, self.boss.y, self.boss.scale)
end

function BossAttacks:startRightSwipe(withOpenClaw)
    local r = self.right
    r.state = 'swipe_windup'
    r.timer = 0
    r.lastKind = 'swipe'
    r.withOpenClaw = withOpenClaw
    r.openAmt = 0
end

function BossAttacks:startRightLaser()
    local r = self.right
    r.state = 'laser_aim'
    r.timer = 0
    r.lastKind = 'laser'
    r.withOpenClaw = true
    r.openAmt = 1
    self.laser:setState('aiming')
end

function BossAttacks:applyRightPose()
    local r = self.right
    local claw = self.boss.parts.right_claw
    local arm = self.boss.parts.right_arm
    if r.state == 'idle' then
        claw:setOpen(false)
        return
    end

    claw.offsetX = r.offX
    claw.offsetY = r.offY
    claw.rotation = r.rot
    claw:setOpen(r.openAmt > 0.25 and claw.state == 'active')

    self:aimArmAtClaw(arm, claw, RIGHT_ARM_BASE_ANGLE, RIGHT_CLAW_WRIST_X, RIGHT_CLAW_WRIST_Y)
end

function BossAttacks:updateRightClaw(dt, allowNewAttacks, player)
    local claw = self.boss.parts.right_claw
    local r = self.right

    -- Destroyed in Battle 3: cancel immediately
    if not claw or claw.state == 'destroyed' then
        r.state = 'idle'
        r.offX, r.offY, r.rot, r.openAmt = 0, 0, 0, 0
        if claw then claw:setOpen(false) end
        self.laser:clear()
        return
    end

    -- Disabled mid-laser: cancel powerful laser cleanly and recover to idle
    if claw.state ~= 'active' and (r.state == 'laser_aim' or r.state == 'laser_arm' or r.state == 'laser_fire') then
        self.laser:clear()
        r.state = 'laser_recover'
        r.timer = 0
        r.openAmt = 0
        r.startOffX, r.startOffY, r.startRot = r.offX, r.offY, r.rot
    end

    if r.state == 'idle' then
        r.openAmt = 0
        claw:setOpen(false)
        if not allowNewAttacks then return end

        r.cooldown = r.cooldown - dt
        if r.cooldown <= 0 then
            local canSwipe = self:canStartSwipe(self.left) and self:isPlayerOnSide('right', player)
            if claw.state == 'active' then
                -- Swipe only when the player is actually on the right side (never swipe at nothing);
                -- otherwise fire the palm-aimed laser to threaten across the arena!
                if canSwipe and r.lastKind ~= 'swipe' then
                    self:startRightSwipe(true)
                elseif canSwipe and math.random() < 0.45 then
                    self:startRightSwipe(true)
                else
                    self:startRightLaser()
                end
            elseif canSwipe then
                -- Disabled claw (Battles 1 & 2): simplified swipe only when player is on right side
                self:startRightSwipe(false)
            else
                r.cooldown = 0.25
            end
        end
        return
    end

    r.timer = r.timer + dt

    if r.state == 'swipe_windup' then
        local dur = BOSS_SWIPE_WINDUP_TIME
        local t = smoothstep(r.timer / dur)
        r.offX = lerp(0, 105, t)
        r.offY = lerp(0, -120, t)
        r.rot = lerp(0, -0.52, t)
        r.openAmt = (r.withOpenClaw and claw.state == 'active') and t or 0
        if r.timer >= dur then
            r.state = 'swipe_telegraph'
            r.timer = 0
        end
    elseif r.state == 'swipe_telegraph' then
        -- Clear wind-up pause holding coiled pose so player has time to react
        local dur = BOSS_SWIPE_TELEGRAPH_TIME
        local tension = math.sin(r.timer * 34) * 3.0
        r.offX = 105 + tension
        r.offY = -120 - math.abs(tension) * 0.5
        r.rot = -0.52
        r.openAmt = (r.withOpenClaw and claw.state == 'active') and 1 or 0
        if r.timer >= dur then
            r.state = 'swipe_strike'
            r.timer = 0
        end
    elseif r.state == 'swipe_strike' then
        local dur = BOSS_SWIPE_STRIKE_TIME
        local t = smoothstep(r.timer / dur)
        -- Slower, weighty sweeping arc across the right half of the playfield
        if t < 0.5 then
            local k = t / 0.5
            r.offX = lerp(105, 70, k)
            r.offY = lerp(-120, 315, k)
            r.rot = lerp(-0.52, 0.10, k)
        else
            local k = (t - 0.5) / 0.5
            r.offX = lerp(70, -235, k)
            r.offY = lerp(315, 335, k)
            r.rot = lerp(0.10, 0.70, k)
        end
        r.openAmt = (r.withOpenClaw and claw.state == 'active') and 1 or 0
        if r.timer >= dur then
            r.state = 'swipe_hold'
            r.timer = 0
        end
    elseif r.state == 'swipe_hold' then
        local dur = BOSS_SWIPE_HOLD_TIME
        r.openAmt = (r.withOpenClaw and claw.state == 'active') and 1 or 0
        if r.timer >= dur then
            r.state = 'swipe_recover'
            r.timer = 0
            r.startOffX, r.startOffY, r.startRot = r.offX, r.offY, r.rot
        end
    elseif r.state == 'swipe_recover' then
        local dur = BOSS_SWIPE_RECOVER_TIME
        local t = smoothstep(r.timer / dur)
        r.offX = lerp(r.startOffX, 0, t)
        r.offY = lerp(r.startOffY, 0, t)
        r.rot = lerp(r.startRot, 0, t)
        r.openAmt = (r.withOpenClaw and claw.state == 'active') and (1 - t) or 0
        if r.timer >= dur then
            r.state = 'idle'
            r.offX, r.offY, r.rot, r.openAmt = 0, 0, 0, 0
            r.cooldown = self:getClawCooldown()
            self.swipeBreatherTimer = BOSS_SWIPE_BREATHER
        end
    elseif r.state == 'laser_aim' then
        local t = smoothstep(r.timer / 0.25)
        r.offX = lerp(0, 14, t)
        r.offY = lerp(0, -28, t)
        r.openAmt = t -- claw opens up as it aims/charges the palm laser
        self:applyRightPose()

        local bx, by = self:getRightClawBoreWorld()
        local px, py = self:getPlayerTarget(player)
        local desiredAngle = clamp(math.atan2(py - by, px - bx), 0.24 * math.pi, 0.84 * math.pi)
        local desiredRot = desiredAngle - RIGHT_CLAW_BASE_ANGLE
        local maxStep = 4.2 * dt
        r.rot = r.rot + clamp(desiredRot - r.rot, -maxStep, maxStep)

        self:applyRightPose()
        bx, by = self:getRightClawBoreWorld()
        local beamAngle = RIGHT_CLAW_BASE_ANGLE + claw.rotation
        self.laser:updateAnchor(bx, by, beamAngle, dt)

        if r.timer >= BOSS_LASER_AIM_TIME then
            r.state = 'laser_arm'
            r.timer = 0
            self.laser:setState('arming')
        end
        return
    elseif r.state == 'laser_arm' then
        -- Claw stays open with angle LOCKED; beam stays anchored to palm bore as crab sways
        r.openAmt = 1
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
        -- Claw stays open with subtle recoil tremor while firing solid blue beam
        r.openAmt = 1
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
        r.openAmt = 1 - t
        if r.timer >= dur then
            r.state = 'idle'
            r.offX, r.offY, r.rot, r.openAmt = 0, 0, 0, 0
            r.cooldown = self:getClawCooldown()
        end
    end

    self:applyRightPose()
end

-- =========================================================================
-- Left Claw: Ice Swipe (flinging spikes when active) & Shaking Ice Burst
-- =========================================================================

local function randRange(lo, hi)
    return lo + math.random() * (hi - lo)
end

-- Generates organic, non-uniform ice crystal descriptors anchored on the Left Claw.
-- Both rendering and projectile launch read this exact same list so crystals break off
-- from the exact spot where they grew on the claw (never a sterile geometric fan/circle).
function BossAttacks:generateLeftIceSpikes(kind)
    local spikes = {}
    if kind == 'swipe' then
        local count = 5
        -- Wide organic spread across the leading/sweeping edge of the Left Claw,
        -- aligned so at deceleration (claw.rotation ~ -0.35) crystals face straight along swingAngle!
        local halfSpread = 0.52
        for i = 0, count - 1 do
            local frac = (count > 1) and (i / (count - 1)) or 0.5
            local spreadOffset = lerp(-halfSpread, halfSpread, frac) + randRange(-0.09, 0.09)
            table.insert(spikes, {
                spreadOffset = spreadOffset,
                localAngle = 0.36 + spreadOffset,
                baseDist = randRange(24, 42),
                sideOffset = randRange(-10, 10),
                speedMult = randRange(0.84, 1.12)
            })
        end
    else
        local count = self.left.burstCount or 9
        local startAngle = 0.08 * math.pi
        local endAngle = 0.92 * math.pi
        for i = 0, count - 1 do
            local frac = (count > 1) and (i / (count - 1)) or 0.5
            local angle = lerp(startAngle, endAngle, frac) + randRange(-0.09, 0.09)
            table.insert(spikes, {
                spreadOffset = 0,
                localAngle = angle,
                baseDist = randRange(20, 44),
                sideOffset = randRange(-12, 12),
                speedMult = randRange(0.82, 1.12)
            })
        end
    end
    return spikes
end

function BossAttacks:getAttachedIceWorldPose(spike, claw, growth)
    local scale = self.boss.scale
    local cx, cy = claw:getCenter(self.boss.x, self.boss.y, scale)
    local worldAngle = spike.localAngle + claw.rotation
    local dist = spike.baseDist * scale
    local halfLen = 22 * growth
    local perpX = -math.sin(worldAngle) * (spike.sideOffset * scale)
    local perpY =  math.cos(worldAngle) * (spike.sideOffset * scale)
    local wx = cx + math.cos(worldAngle) * (dist + halfLen) + perpX
    local wy = cy + math.sin(worldAngle) * (dist + halfLen) + perpY
    return wx, wy, worldAngle
end

function BossAttacks:startLeftSwipe(withIce)
    local l = self.left
    l.state = 'swipe_windup'
    l.timer = 0
    l.lastKind = 'swipe'
    l.withIce = withIce
    l.iceGrowth = 0
    l.swipeSpikesFired = 0
    l.attachedSpikes = withIce and self:generateLeftIceSpikes('swipe') or {}
end

function BossAttacks:startLeftBurst()
    local l = self.left
    l.state = 'burst_charge'
    l.timer = 0
    l.lastKind = 'burst'
    l.withIce = true
    l.iceGrowth = 0
    l.burstCount = self:getBurstSpikeCount()
    l.attachedSpikes = self:generateLeftIceSpikes('burst')
end

function BossAttacks:applyLeftPose(jitterX, jitterY)
    local l = self.left
    local claw = self.boss.parts.left_claw
    local arm = self.boss.parts.left_arm
    if l.state == 'idle' then return end

    claw.offsetX = l.offX + (jitterX or 0)
    claw.offsetY = l.offY + (jitterY or 0)
    claw.rotation = l.rot

    self:aimArmAtClaw(arm, claw, LEFT_ARM_BASE_ANGLE, LEFT_CLAW_WRIST_X, LEFT_CLAW_WRIST_Y)
end

-- Breaks all attached swipe ice spikes off the Left Claw at once right as the swipe begins to
-- decelerate at the end of its extension, launching each shard from its exact crystal position
-- along the swing's widened inertia fan.
function BossAttacks:spawnLeftSwipeInertiaSpikes(swingAngle)
    local claw = self.boss.parts.left_claw
    local cx, cy = claw:getCenter(self.boss.x, self.boss.y, self.boss.scale)
    local spikes = self.left.attachedSpikes or {}

    for _, spike in ipairs(spikes) do
        local wx, wy = self:getAttachedIceWorldPose(spike, claw, 1.0)
        local launchAngle = swingAngle + spike.spreadOffset
        self:spawnProjectile(wx, wy, launchAngle, BOSS_ICE_SWIPE_SPIKE_SPEED * spike.speedMult, 'ice_spike')
    end

    table.insert(self.burstRings, { x = cx, y = cy, radius = 14, alpha = 0.65 })
end

function BossAttacks:spawnLeftIceBurst()
    local claw = self.boss.parts.left_claw
    local cx, cy = claw:getCenter(self.boss.x, self.boss.y, self.boss.scale)
    local spikes = self.left.attachedSpikes or {}

    for _, spike in ipairs(spikes) do
        local wx, wy, worldAngle = self:getAttachedIceWorldPose(spike, claw, 1.0)
        self:spawnProjectile(wx, wy, worldAngle, BOSS_ICE_SPIKE_SPEED * 0.92 * spike.speedMult, 'ice_spike')
    end

    table.insert(self.burstRings, { x = cx, y = cy, radius = 16, alpha = 0.95 })
end

function BossAttacks:updateLeftClaw(dt, allowNewAttacks, player)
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
            local canSwipe = self:canStartSwipe(self.right) and self:isPlayerOnSide('left', player)
            if claw.state == 'active' then
                -- Swipe only when the player is actually on the left side (never swipe at nothing);
                -- otherwise trigger Ice Burst to cover the playfield!
                if canSwipe and l.lastKind ~= 'swipe' then
                    self:startLeftSwipe(true)
                elseif canSwipe and math.random() < 0.45 then
                    self:startLeftSwipe(true)
                else
                    self:startLeftBurst()
                end
            elseif canSwipe then
                -- Disabled claw (Battles 1 & 2): simplified swipe only when player is on left side
                self:startLeftSwipe(false)
            else
                l.cooldown = 0.25
            end
        end
        return
    end

    l.timer = l.timer + dt
    local jitterX, jitterY = 0, 0

    if l.state == 'swipe_windup' then
        local dur = BOSS_SWIPE_WINDUP_TIME
        local t = smoothstep(l.timer / dur)
        l.offX = lerp(0, -105, t)
        l.offY = lerp(0, -120, t)
        l.rot = lerp(0, 0.52, t)
        l.iceGrowth = (l.withIce and claw.state == 'active') and t or 0
        if l.timer >= dur then
            l.state = 'swipe_telegraph'
            l.timer = 0
        end
    elseif l.state == 'swipe_telegraph' then
        -- Clear wind-up pause holding coiled pose (with ice spikes fully grown when active)
        local dur = BOSS_SWIPE_TELEGRAPH_TIME
        local tension = math.sin(l.timer * 34) * 3.0
        l.offX = -105 + tension
        l.offY = -120 - math.abs(tension) * 0.5
        l.rot = 0.52
        l.iceGrowth = (l.withIce and claw.state == 'active') and 1 or 0
        if l.timer >= dur then
            l.state = 'swipe_strike'
            l.timer = 0
            l.swipeSpikesFired = 0
        end
    elseif l.state == 'swipe_strike' then
        local dur = BOSS_SWIPE_STRIKE_TIME
        local rawT = clamp(l.timer / dur, 0, 1)
        local t = smoothstep(rawT)
        local prevOffX, prevOffY = l.offX, l.offY

        if t < 0.5 then
            local k = t / 0.5
            l.offX = lerp(-105, -70, k)
            l.offY = lerp(-120, 315, k)
            l.rot = lerp(0.52, -0.10, k)
        else
            local k = (t - 0.5) / 0.5
            l.offX = lerp(-70, 235, k)
            l.offY = lerp(315, 335, k)
            l.rot = lerp(-0.10, -0.70, k)
        end

        self:applyLeftPose(0, 0)

        -- Ice stays attached to the claw through acceleration, then breaks off all at once
        -- right as the swipe begins to decelerate near full extension (rawT >= 0.65),
        -- flying forward along the claw's actual swing inertia vector!
        if l.withIce and claw.state == 'active' then
            if l.swipeSpikesFired == 0 then
                l.iceGrowth = 1.0
                if rawT >= 0.65 then
                    l.swipeSpikesFired = 1
                    l.iceGrowth = 0
                    local velX = l.offX - prevOffX
                    local velY = l.offY - prevOffY
                    -- Forward inertia tangent along the swing (slight downward arc into lower playfield)
                    local swingAngle = (math.abs(velX) + math.abs(velY) > 0.01)
                        and math.atan2(velY, velX) or 0.08
                    self:spawnLeftSwipeInertiaSpikes(swingAngle)
                end
            else
                l.iceGrowth = 0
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
        local dur = BOSS_SWIPE_HOLD_TIME
        l.iceGrowth = 0
        if l.timer >= dur then
            l.state = 'swipe_recover'
            l.timer = 0
            l.startOffX, l.startOffY, l.startRot = l.offX, l.offY, l.rot
        end
    elseif l.state == 'swipe_recover' then
        local dur = BOSS_SWIPE_RECOVER_TIME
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

    self:updateBottomShooter(dt, allowNewAttacks)
    self:updateRightClaw(dt, allowNewAttacks, player)
    self:updateLeftClaw(dt, allowNewAttacks, player)

    -- Update in-flight dodge-only projectiles (and handle bottom-shooter split pops)
    local toSpawn = {}
    for i = #self.projectiles, 1, -1 do
        local p = self.projectiles[i]
        p:update(dt)
        if p.readyToSplit then
            -- Pop with orange-circle/red-outline explosion and split horizontally left & right
            table.insert(self.explosions, {
                x = p.x,
                y = p.y,
                timer = 0,
                duration = 0.24,
                maxRadius = 34
            })
            table.insert(toSpawn, { x = p.x - 10, y = p.y, angle = math.pi, speed = BOSS_ORANGE_SPLIT_SPEED, kind = 'orange_rhombus' })
            table.insert(toSpawn, { x = p.x + 10, y = p.y, angle = 0,       speed = BOSS_ORANGE_SPLIT_SPEED, kind = 'orange_rhombus' })
        end
        if p.remove then
            table.remove(self.projectiles, i)
        end
    end
    for _, s in ipairs(toSpawn) do
        self:spawnProjectile(s.x, s.y, s.angle, s.speed, s.kind)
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

    -- Update brief orange-circle / red-outline explosions (docs/DESIGN.md spec)
    for i = #self.explosions, 1, -1 do
        local exp = self.explosions[i]
        exp.timer = exp.timer + dt
        if exp.timer >= exp.duration then
            table.remove(self.explosions, i)
        end
    end
end

-- Returns true if any active attack hazard (projectile, firing laser, or placeholder open-claw hitbox) hits player
function BossAttacks:collidesPlayer(player)
    if self.laser:collidesPlayer(player) then
        return true
    end

    for _, p in ipairs(self.projectiles) do
        if p:collidesPlayer(player) then
            return true
        end
    end

    -- Placeholder expanded hitbox while Right Claw is open during swipe (until RightHandOpen.png + openShapes exist)
    local claw = self.boss.parts.right_claw
    if claw and claw.isOpen and not claw.openShapes
        and (self.right.state == 'swipe_strike' or self.right.state == 'swipe_hold') then
        local px, py, pr = player:getHitbox()
        local ex, ey = claw:localToWorld(648, 540, self.boss.x, self.boss.y, self.boss.scale)
        if circlesCollide(px, py, pr, ex, ey, 44 * self.boss.scale) then
            return true
        end
    end

    return false
end

-- Draws placeholder open 3-prong mechanical claw (matte, non-glowing, until RightHandOpen.png is added),
-- left claw growing ice spikes, icy burst rings, explosions, laser beam, and enemy projectiles.
function BossAttacks:render()
    local scale = self.boss.scale

    -- 1. Right claw open 3-prong mechanical placeholder (used during active swipe AND laser
    --    until Andrew swaps in RightHandOpen.png as right_claw.openImage)
    local rClaw = self.boss.parts.right_claw
    if rClaw and rClaw.isOpen and not rClaw.openImage and self.right.openAmt > 0.05 then
        local amt = self.right.openAmt
        local bx, by = self:getRightClawBoreWorld()
        local baseA = RIGHT_CLAW_BASE_ANGLE + rClaw.rotation
        local rimR = 36 * scale
        local prongLen = 54 * scale * amt
        local prongW = 11 * scale

        -- 3 non-glowing matte metallic claw-machine prongs splayed around the palm bore
        for _, offsetA in ipairs({ -0.68, 0.0, 0.68 }) do
            local a = baseA + offsetA * (0.45 + 0.55 * amt)
            local sx = bx + math.cos(a) * rimR
            local sy = by + math.sin(a) * rimR

            love.graphics.push()
            love.graphics.translate(sx, sy)
            love.graphics.rotate(a)
            local verts = {
                0, -prongW,
                prongLen * 0.65, -prongW * 0.85,
                prongLen, 0,
                prongLen * 0.65, prongW * 0.85,
                0, prongW
            }
            love.graphics.setColor(0.32, 0.36, 0.44, 0.96)
            love.graphics.polygon('fill', verts)
            love.graphics.setColor(0.50, 0.56, 0.64, 0.9)
            love.graphics.polygon('fill', 4 * scale, -prongW * 0.4, prongLen * 0.72, 0, 4 * scale, prongW * 0.4)
            love.graphics.setColor(0.14, 0.13, 0.18, 1.0)
            love.graphics.setLineWidth(2)
            love.graphics.polygon('line', verts)
            love.graphics.setLineWidth(1)
            love.graphics.pop()
        end
    end

    -- 2. Left claw growing ice crystal spikes (drawn at the exact organic positions they launch from)
    if self.left.iceGrowth > 0.05 and self.left.attachedSpikes then
        local claw = self.boss.parts.left_claw
        local g = self.left.iceGrowth
        local halfLen = 22 * g
        local halfWid = 6 * g
        local verts = { halfLen, 0, 0, halfWid, -halfLen, 0, 0, -halfWid }

        for _, spike in ipairs(self.left.attachedSpikes) do
            local wx, wy, worldAngle = self:getAttachedIceWorldPose(spike, claw, g)
            love.graphics.push()
            love.graphics.translate(wx, wy)
            love.graphics.rotate(worldAngle)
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

    -- 4. Brief solid orange circles with red outlines (splitter pop explosions)
    for _, exp in ipairs(self.explosions) do
        local t = clamp(exp.timer / exp.duration, 0, 1)
        local r = lerp(12, exp.maxRadius, 1 - (1 - t) * (1 - t))
        local alpha = 1 - t
        love.graphics.setColor(1.0, 0.52, 0.08, 0.92 * alpha)
        love.graphics.circle('fill', exp.x, exp.y, r)
        love.graphics.setColor(1.0, 0.16, 0.06, alpha)
        love.graphics.setLineWidth(3)
        love.graphics.circle('line', exp.x, exp.y, r)
        love.graphics.setLineWidth(1)
    end

    -- 5. Right claw laser beam (aiming / arming / firing)
    self.laser:render()

    -- 6. Enemy projectiles (orange splitters, split rhombuses & ice spikes)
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
