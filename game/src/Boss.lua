--[[
    Crab Attack 3

    -- Boss Class --

    The multi-part mechanical crab boss built from BossPart components.
    Handles dt-based hover animation, consistent side-to-side sway with
    tunable edge overhang, battle-stage shot-blocking vs. pass-through rules,
    and smooth fire-rate ramping as parts are disabled.
]]

Boss = Class{}

-- V4 hover & subtle sway patterns (20-step cycle, advanced via dt)
local BODY_HOVER =   { 1, 1, 0, 0, 0, 0, 1, 1, 2, 2, 3, 3, 3, 3, 3, 3, 2, 2, 1, 1 }
local BOTTOM_HOVER = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 1, 1, 1, 1, 0, 0 }
local ARM_ROTATE =   { 0, 0, 1, 1, 2, 2, 3, 3, 3, 3, 3, 3, 2, 2, 1, 1, 0, 0, 0, 0 }
local HAND_X =       { 0, 0, 5, 5, 8, 8, 12, 12, 12, 12, 11, 11, 8, 8, 5, 5, 2, 2, 1, 1 }
local HAND_Y =       { 0, 0, -3, -3, -7, -7, -11, -11, -12, -12, -11, -11, -8, -8, -6, -6, -3, -3, 0, 0 }
local HAND_ROTATE =  { 0, 0, 1, 1, 0, 0, 0, 0, -2, -2, -2, -2, -3, -3, -3, -3, -2, -2, 0, 0 }

function Boss:init(diffConfig)
    self.diffConfig = diffConfig or gSettings:getDifficultyConfig()
    self.hpMult = self.diffConfig.crabHpMult or 1.0

    self.scale = (VIRTUAL_WIDTH * BOSS_WIDTH_RATIO) / BOSS_NATIVE_WIDTH
    self.width = BOSS_NATIVE_WIDTH * self.scale
    self.height = BOSS_NATIVE_HEIGHT * self.scale
    self.overhang = VIRTUAL_WIDTH * BOSS_SIDE_OVERHANG_RATIO

    self.x = (VIRTUAL_WIDTH - self.width) / 2
    self.y = math.floor(VIRTUAL_HEIGHT * 0.01)
    self.direction = 1

    self.hoverTimer = 0
    self.hoverIndex = 1

    -- smooth dynamic fire-rate multiplier (ramps up as parts are disabled)
    self.fireRateMultiplier = 1.0
    self.targetFireRateMultiplier = 1.0

    self:buildParts()
    self.attacks = BossAttacks(self)
    self:setBattleStage(1)
end

function Boss:buildParts()
    local function scaledHp(base)
        return math.max(1, math.floor(base * self.hpMult + 0.5))
    end
    -- Hitboxes authored in native 773x602 sprite space (scaled by self.scale automatically)
    self.parts = {
        right_arm = BossPart({
            id = 'right_arm',
            name = 'Right Arm',
            image = gTextures['boss_right_arm'],
            pivotX = 606,
            pivotY = 191,
            targetable = false,
            blocksShots = false, -- connecting arms: shots ALWAYS pass over
            shapes = {
                { kind = 'circle', x = 620, y = 225, r = 34 },
                { kind = 'circle', x = 675, y = 285, r = 34 }
            }
        }),
        left_arm = BossPart({
            id = 'left_arm',
            name = 'Left Arm',
            image = gTextures['boss_left_arm'],
            pivotX = 158,
            pivotY = 191,
            targetable = false,
            blocksShots = false, -- connecting arms: shots ALWAYS pass over
            shapes = {
                { kind = 'circle', x = 135, y = 225, r = 34 },
                { kind = 'circle', x = 85, y = 280, r = 34 }
            }
        }),
        right_claw = BossPart({
            id = 'right_claw',
            name = 'Right Claw',
            image = gTextures['boss_right_hand'],
            pivotX = 761,
            pivotY = 320,
            maxHp = scaledHp(BOSS_PART_HP.right_claw),
            shapes = {
                { kind = 'circle', x = 700, y = 355, r = 60 },
                { kind = 'circle', x = 695, y = 415, r = 60 },
                { kind = 'circle', x = 648, y = 450, r = 52 },
                { kind = 'circle', x = 705, y = 472, r = 56 },
                { kind = 'circle', x = 615, y = 472, r = 42 },
                { kind = 'circle', x = 715, y = 515, r = 40 }
            }
        }),
        left_claw = BossPart({
            id = 'left_claw',
            name = 'Left Claw',
            image = gTextures['boss_left_hand'],
            pivotX = 59,
            pivotY = 320,
            maxHp = scaledHp(BOSS_PART_HP.left_claw),
            shapes = {
                { kind = 'circle', x = 70, y = 350, r = 50 },
                { kind = 'circle', x = 72, y = 412, r = 58 },
                { kind = 'circle', x = 104, y = 468, r = 70 },
                { kind = 'circle', x = 128, y = 518, r = 46 },
                { kind = 'circle', x = 154, y = 565, r = 28 }
            }
        }),
        bottom = BossPart({
            id = 'bottom',
            name = 'Bottom Shooter',
            image = gTextures['boss_bottom'],
            pivotX = 0,
            pivotY = 0,
            maxHp = scaledHp(BOSS_PART_HP.bottom),
            shapes = {
                { kind = 'rect', x = 272, y = 355, w = 216, h = 88 },
                { kind = 'circle', x = 282, y = 410, r = 30 },
                { kind = 'circle', x = 478, y = 410, r = 30 }
            }
        }),
        body = BossPart({
            id = 'body',
            name = 'Main Body',
            image = gTextures['boss_body'],
            pivotX = 0,
            pivotY = 0,
            targetable = false,
            shapes = {
                { kind = 'circle', x = 382, y = 148, r = 210 },
                { kind = 'circle', x = 248, y = 138, r = 126 },
                { kind = 'circle', x = 515, y = 132, r = 126 }
            }
        }),
        core = BossPart({
            id = 'core',
            name = 'Central Power Source',
            image = nil, -- drawn as part of Body.png; overlay handles flash
            pivotX = 0,
            pivotY = 0,
            targetable = false,
            blocksShots = true, -- ALWAYS stops player shots
            shapes = {
                { kind = 'circle', x = 380, y = 262, r = 52 }
            }
        }),
        left_silo = BossPart({
            id = 'left_silo',
            name = 'Left Missile Silo',
            image = nil,
            pivotX = 0,
            pivotY = 0,
            maxHp = scaledHp(BOSS_PART_HP.left_silo),
            shapes = {
                { kind = 'rect', x = 138, y = 24, w = 148, h = 68 }
            }
        }),
        right_silo = BossPart({
            id = 'right_silo',
            name = 'Right Missile Silo',
            image = nil,
            pivotX = 0,
            pivotY = 0,
            maxHp = scaledHp(BOSS_PART_HP.right_silo),
            shapes = {
                { kind = 'rect', x = 492, y = 24, w = 148, h = 68 }
            }
        })
    }

    -- draw order (back to front)
    self.drawOrder = {
        'right_arm', 'left_arm',
        'right_claw', 'left_claw',
        'bottom', 'body'
    }

    -- shot-check order (front-most / lowest parts checked first so active claws/bottom
    -- block shots ahead of core/body/silos; connecting arms are intentionally omitted)
    self.shotCheckOrder = {
        'left_claw', 'right_claw', 'bottom',
        'core', 'body',
        'left_silo', 'right_silo'
    }
end

function Boss:setBattleStage(battleNum)
    self.battleStage = battleNum
    self.pendingFinalPart = nil
    self.secretDamageLock = false
    local breaksOff = (battleNum == 3)

    local function resetTargetPart(part, active)
        part.hp = part.maxHp
        part.state = active and 'active' or 'disabled'
        part.targetable = active
        part.blocksShots = active
        part.breaksOffOnDisable = breaksOff
        part.hitFlashTimer = 0
    end

    -- Battle 1 (Stage 3): 3 active parts; Body blocks shots; Silos inactive
    -- Battle 2 (Stage 5): 5 active parts; Body lets shots pass over to hit Silos
    -- Battle 3 (Stage 7): 5 active parts; Body lets shots pass over; parts break off
    resetTargetPart(self.parts.left_claw, true)
    resetTargetPart(self.parts.right_claw, true)
    resetTargetPart(self.parts.bottom, true)
    resetTargetPart(self.parts.left_silo, battleNum >= 2)
    resetTargetPart(self.parts.right_silo, battleNum >= 2)

    -- Body blocks shots in Battle 1, lets shots pass over in Battle 2 & 3
    self.parts.body.state = 'active'
    self.parts.body.targetable = false
    self.parts.body.blocksShots = (battleNum == 1)

    -- Core ALWAYS blocks shots (only targetable while charging in Stage 7)
    self.parts.core.state = 'active'
    self.parts.core.targetable = false
    self.parts.core.blocksShots = true

    self.fireRateMultiplier = 1.0
    self.targetFireRateMultiplier = 1.0
    self:recomputeFireRateTarget()
    if self.attacks then
        self.attacks:reset()
    end
end

function Boss:resetAttacks()
    if self.attacks then
        self.attacks:reset()
    end
end

function Boss:getStagePartIds()
    if self.battleStage == 1 then
        return { 'left_claw', 'right_claw', 'bottom' }
    else
        return { 'left_claw', 'right_claw', 'bottom', 'left_silo', 'right_silo' }
    end
end

function Boss:getDisabledCount()
    local ids = self:getStagePartIds()
    local disabled = 0
    for _, id in ipairs(ids) do
        if self.parts[id].state ~= 'active' then
            disabled = disabled + 1
        end
    end
    return disabled, #ids
end

function Boss:recomputeFireRateTarget()
    local disabled, total = self:getDisabledCount()
    local ratio = total > 0 and (disabled / total) or 0
    self.targetFireRateMultiplier = 1.0 + ratio * 0.65
end

function Boss:getCenterX()
    return (VIRTUAL_WIDTH - self.width) / 2
end

function Boss:centerImmediately()
    self.x = self:getCenterX()
end

function Boss:update(dt, allowSway, allowNewAttacks, player)
    if allowSway ~= false then
        -- consistent slow side-to-side sway with tunable edge overhang (active battle only)
        self.x = self.x + self.direction * BOSS_SWAY_SPEED * dt
        local minX = -self.overhang
        local maxX = VIRTUAL_WIDTH - self.width + self.overhang

        if self.x <= minX then
            self.x = minX
            self.direction = 1
        elseif self.x >= maxX then
            self.x = maxX
            self.direction = -1
        end
    end

    -- Default idle hover animation (25 Hz step, dt-driven).
    -- Active attacks in BossAttacks override individual part offsets/rotations below,
    -- and smoothly resume default idle once each attack finishes.
    self.hoverTimer = self.hoverTimer + dt
    while self.hoverTimer >= 0.04 do
        self.hoverTimer = self.hoverTimer - 0.04
        self.hoverIndex = (self.hoverIndex % 20) + 1
    end

    local h = self.hoverIndex
    local bodyOffY = -2 * BODY_HOVER[h]
    local bottomOffY = -3 * BOTTOM_HOVER[h]

    self.parts.body.offsetX = 0
    self.parts.body.offsetY = bodyOffY
    self.parts.core.offsetX = 0
    self.parts.core.offsetY = bodyOffY
    self.parts.left_silo.offsetX = 0
    self.parts.left_silo.offsetY = bodyOffY
    self.parts.right_silo.offsetX = 0
    self.parts.right_silo.offsetY = bodyOffY
    self.parts.bottom.offsetX = 0
    self.parts.bottom.offsetY = bottomOffY

    self.parts.right_arm.offsetX = 0
    self.parts.right_arm.offsetY = bodyOffY
    self.parts.right_arm.rotation = ARM_ROTATE[h] * -0.03

    self.parts.left_arm.offsetX = 0
    self.parts.left_arm.offsetY = bodyOffY
    self.parts.left_arm.rotation = ARM_ROTATE[h] * 0.03

    self.parts.right_claw.offsetX = HAND_X[h]
    self.parts.right_claw.offsetY = HAND_Y[h]
    self.parts.right_claw.rotation = HAND_ROTATE[h] * 0.025

    self.parts.left_claw.offsetX = -HAND_X[h]
    self.parts.left_claw.offsetY = HAND_Y[h]
    self.parts.left_claw.rotation = HAND_ROTATE[h] * -0.025

    -- Run attack state machines (overrides attacking limb poses & updates projectiles/laser)
    if self.attacks then
        self.attacks:update(dt, allowNewAttacks == true, player)
    end

    -- smoothly ramp fire rate multiplier toward target
    local diff = self.targetFireRateMultiplier - self.fireRateMultiplier
    self.fireRateMultiplier = self.fireRateMultiplier + diff * math.min(1, BOSS_FIRE_RATE_SMOOTH * dt)

    for _, part in pairs(self.parts) do
        part:update(dt)
    end
end

function Boss:getActiveStagePartCount()
    local ids = self:getStagePartIds()
    local active = 0
    for _, id in ipairs(ids) do
        if self.parts[id].state == 'active' then
            active = active + 1
        end
    end
    return active
end

-- Called on the exact end-of-track downbeat to finish breaking/disabling a held final part
function Boss:finishPendingFinalPart()
    if self.pendingFinalPart then
        local part = self.pendingFinalPart
        self.pendingFinalPart = nil
        part.hp = 0
        part.state = part.breaksOffOnDisable and 'destroyed' or 'disabled'
        part.blocksShots = false
        self:recomputeFireRateTarget()
        return part
    end
    return nil
end

--[[
    Checks a player shot against boss parts in front-to-back order.
    Returns:
      hit (bool): whether the shot stopped on a part
      damaged (bool): whether the part actually took damage (vs glancing)
      justDisabledPart (BossPart|nil): the part if this shot disabled/destroyed it
      stageEndReady (bool): true if the hidden end-of-track threshold was just met
]]
function Boss:handleShot(shot)
    for _, id in ipairs(self.shotCheckOrder) do
        local part = self.parts[id]
        local stopsShot = part.blocksShots and (part.state == 'active')
        if stopsShot and part:collidesShot(shot, self.x, self.y, self.scale) then
            if part.targetable then
                -- Battle 2 secret lock: after 3rd part is disabled, remaining parts
                -- secretly stop taking damage (still flash!) until pt4 begins playing
                if self.secretDamageLock then
                    part.hitFlashTimer = BOSS_HIT_FLASH_DURATION
                    return true, true, nil, false
                end

                -- Battle 2 5th-part protection: the last remaining part can NEVER be
                -- disabled so the screen-clear attack visibly interrupts the battle
                if self.battleStage == 2 and self:getActiveStagePartCount() == 1 then
                    part.hp = math.max(1, part.hp - (shot.damage or 1))
                    part.hitFlashTimer = BOSS_HIT_FLASH_DURATION
                    return true, true, nil, false
                end

                -- Hidden sync wait (Battles 1 & 3): when the LAST active part would hit 0 HP,
                -- hold it at 1 HP so the player keeps visibly hitting/flashing it until the
                -- current music clip ends, then break it cleanly on the downbeat!
                local isLastStagePart = (self.battleStage == 1 or self.battleStage == 3)
                    and (self:getActiveStagePartCount() == 1)
                if isLastStagePart and (part.hp - (shot.damage or 1) <= 0) then
                    part.hp = 1
                    part.hitFlashTimer = BOSS_HIT_FLASH_DURATION
                    local firstTrigger = (self.pendingFinalPart == nil)
                    self.pendingFinalPart = part
                    return true, true, nil, firstTrigger
                end

                local justDisabled = part:takeHit(shot.damage)
                if justDisabled then
                    part.blocksShots = false
                    self:recomputeFireRateTarget()
                    return true, true, part, false
                end
                return true, true, nil, false
            else
                -- blocked without taking damage (e.g. Body in Battle 1, or Core)
                return true, false, nil, false
            end
        end
    end
    return false, false, nil, false
end

function Boss:collidesPlayer(player)
    local px, py, pr = player:getHitbox()
    for _, part in pairs(self.parts) do
        if part:collidesCircle(px, py, pr, self.x, self.y, self.scale) then
            return true
        end
    end
    if self.attacks and self.attacks:collidesPlayer(player) then
        return true
    end
    return false
end

-- LeftArmExtend.png geometry (506x585, 693px long: wrist at bottom-left, shoulder at top-right)
local ARM_EXT_WRIST_X = 19
local ARM_EXT_WRIST_Y = 562
local ARM_EXT_DX = 489 - 19
local ARM_EXT_DY = 53 - 562
local ARM_EXT_MAX_LEN = math.sqrt(ARM_EXT_DX * ARM_EXT_DX + ARM_EXT_DY * ARM_EXT_DY)
local ARM_EXT_UX = ARM_EXT_DX / ARM_EXT_MAX_LEN
local ARM_EXT_UY = ARM_EXT_DY / ARM_EXT_MAX_LEN
local ARM_EXT_VX = -ARM_EXT_UY
local ARM_EXT_VY =  ARM_EXT_UX
local ARM_EXT_LEFT_BACK_ANGLE = math.atan2(ARM_EXT_DY, ARM_EXT_DX)      -- wrist -> shoulder (~ -45.9 deg)
local ARM_EXT_RIGHT_BACK_ANGLE = math.atan2(ARM_EXT_DY, -ARM_EXT_DX)    -- mirrored wrist -> shoulder (~ -134.1 deg)

-- Draws Andrew's LeftArmExtend.png (mirrored for Right Arm) locked to the claw's wrist so
-- the entire arm slides smoothly OUT of the crab's body (behind Body.png) as the claw extends,
-- and retracts back INTO the body. A reusable 4-vertex Mesh clips cleanly along the arm's
-- own axis inside the shoulder socket so the tucked tail never pokes out the top of Body.png
-- (and works cleanly on push's Canvas without requiring a stencil buffer).
function Boss:renderExtendingArm(armPart, clawPart, wristLocalX, wristLocalY, mirrored)
    if not armPart or not clawPart or clawPart.state == 'destroyed' then return end

    local extImg = gTextures['boss_arm_extend']
    if not extImg then
        armPart:render(self.x, self.y, self.scale)
        return
    end

    local sx, sy = armPart:localToWorld(armPart.pivotX, armPart.pivotY, self.x, self.y, self.scale)
    local wx, wy = clawPart:localToWorld(wristLocalX, wristLocalY, self.x, self.y, self.scale)
    local dx = sx - wx
    local dy = sy - wy
    local dist = math.sqrt(dx * dx + dy * dy)
    local backAngle = math.atan2(dy, dx)

    local baseBackAngle = mirrored and ARM_EXT_RIGHT_BACK_ANGLE or ARM_EXT_LEFT_BACK_ANGLE
    local rot = backAngle - baseBackAngle
    local scaleX = mirrored and -self.scale or self.scale

    local imgW, imgH = extImg:getWidth(), extImg:getHeight()
    -- Clip smoothly inside the shoulder socket (38 native px behind shoulder pivot, inside Body.png)
    local visLen = clamp(dist / self.scale + 38, 24, ARM_EXT_MAX_LEN)
    local startBack = -18
    local halfW = 46

    local function makeVert(along, across)
        local tx = ARM_EXT_WRIST_X + along * ARM_EXT_UX + across * ARM_EXT_VX
        local ty = ARM_EXT_WRIST_Y + along * ARM_EXT_UY + across * ARM_EXT_VY
        return { tx - ARM_EXT_WRIST_X, ty - ARM_EXT_WRIST_Y, tx / imgW, ty / imgH, 1, 1, 1, 1 }
    end

    local verts = {
        makeVert(startBack, -halfW),
        makeVert(startBack,  halfW),
        makeVert(visLen,     halfW),
        makeVert(visLen,    -halfW)
    }

    if not self.armExtMesh then
        self.armExtMesh = love.graphics.newMesh(verts, 'fan', 'stream')
        self.armExtMesh:setTexture(extImg)
    else
        self.armExtMesh:setVertices(verts)
    end

    love.graphics.setColor(1, 1, 1, 1)
    love.graphics.draw(self.armExtMesh, wx, wy, rot, scaleX, self.scale)
end

function Boss:render()
    for _, id in ipairs(self.drawOrder) do
        local part = self.parts[id]
        if id == 'right_arm' then
            self:renderExtendingArm(part, self.parts.right_claw, RIGHT_CLAW_WRIST_X, RIGHT_CLAW_WRIST_Y, true)
        elseif id == 'left_arm' then
            self:renderExtendingArm(part, self.parts.left_claw, LEFT_CLAW_WRIST_X, LEFT_CLAW_WRIST_Y, false)
        else
            part:render(self.x, self.y, self.scale)
        end

        -- animated lights on the bottom shooter while it is active
        if id == 'bottom' and part.state == 'active' then
            local lightImg = gTextures['boss_lights'][self.hoverIndex]
            if lightImg then
                love.graphics.setColor(1, 1, 1, 1)
                love.graphics.draw(
                    lightImg,
                    self.x + (-56) * self.scale,
                    self.y + (part.offsetY - 15) * self.scale,
                    0, self.scale, self.scale
                )
            end
        end
    end

    -- render overlays for sub-regions of Body (silos & core)
    if self.battleStage >= 2 then
        self.parts.left_silo:renderRegionOverlay(self.x, self.y, self.scale)
        self.parts.right_silo:renderRegionOverlay(self.x, self.y, self.scale)
    end
    self.parts.core:renderRegionOverlay(self.x, self.y, self.scale)

    -- render active claw extensions, ice spikes, laser beam, and enemy projectiles
    if self.attacks then
        self.attacks:render()
    end
end

function Boss:renderDebug()
    for _, part in pairs(self.parts) do
        part:renderDebug(self.x, self.y, self.scale)
    end
    if self.attacks then
        self.attacks:renderDebug()
    end
end
