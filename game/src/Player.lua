--[[
    Crab Attack 3

    -- Player Class --

    The player's spaceship. Pure, crisp 8-directional movement using Arrow keys
    or WASD, normalized on diagonals, slight edge-clipping, 1..5 parallel
    auto-fire shot streams, difficulty-driven HP/shield rules, progressive
    gray hull-damage visuals (Easy 3 HP), and dead-drift / Continue rise states.
]]

Player = Class{}

function Player:init(diffConfig)
    self.image = gTextures['player']
    self.width = self.image:getWidth()
    self.height = self.image:getHeight()

    self.diffConfig = diffConfig or gSettings:getDifficultyConfig()

    -- start near bottom center of the playfield (resolution-independent)
    self.startX = (VIRTUAL_WIDTH - self.width) / 2
    self.startY = VIRTUAL_HEIGHT * 0.82 - self.height / 2
    self.x = self.startX
    self.y = self.startY

    -- weapon stream multiplier (1..5)
    self.shotLevel = 1

    -- health, shield, and invincibility state
    self.maxHp = self.diffConfig.maxHp
    self.hp = self.maxHp
    self.invincible = self.diffConfig.invincible
    self.permanentShield = self.diffConfig.permanentShield
    self.hasShield = self.diffConfig.startsWithShield

    self.invulnTimer = 0
    self.shieldBlinkTimer = 0
    self.blinkClock = 0
    self.dead = false
end

function Player:upgradeFirepower()
    if self.shotLevel < MAX_SHOT_LEVEL then
        self.shotLevel = self.shotLevel + 1
    end
end

function Player:grantShield()
    self.hasShield = true
end

--[[
    Applies a hit to the player ship.
    Returns one of: 'ignored', 'shield_blink', 'shield_broken', 'damaged', 'killed'
]]
function Player:takeHit()
    if self.dead or self.invulnTimer > 0 then
        return 'ignored'
    end

    if self.invincible or self.permanentShield then
        -- Free Play: permanent purple shield blinks on hit, never dies
        self.shieldBlinkTimer = 0.5
        self.invulnTimer = 0.5
        return 'shield_blink'
    end

    if self.hasShield then
        self.hasShield = false
        self.invulnTimer = PLAYER_IFRAMES
        return 'shield_broken'
    end

    self.hp = self.hp - 1
    if self.hp <= 0 then
        self.hp = 0
        self.dead = true
        self.invulnTimer = 0
        return 'killed'
    else
        self.invulnTimer = PLAYER_IFRAMES
        return 'damaged'
    end
end

-- prepares the ship to rise in from below bottom center during Continue respawn
function Player:beginContinueRespawn()
    self.dead = false
    self.hp = self.maxHp
    self.hasShield = self.diffConfig.continueWithShield or self.permanentShield
    self.x = self.startX
    self.y = VIRTUAL_HEIGHT + 40
    self.invulnTimer = 99 -- stays blinking throughout rise & countdown until GO! sets 1.0s
    self.shieldBlinkTimer = 0
end

function Player:setContinueRiseProgress(t)
    local clamped = math.max(0, math.min(1, t))
    -- smooth ease-out curve rising from below screen into startY
    local eased = 1 - (1 - clamped) * (1 - clamped)
    local fromY = VIRTUAL_HEIGHT + 40
    self.x = self.startX
    self.y = fromY + (self.startY - fromY) * eased
end

function Player:updateDeadDrift(dt)
    self.y = self.y + PLAYER_DEAD_DRIFT_SPEED * dt
end

function Player:isOffBottom()
    return self.y > VIRTUAL_HEIGHT + 20
end

function Player:updateTimers(dt)
    self.blinkClock = self.blinkClock + dt
    if self.invulnTimer > 0 then
        self.invulnTimer = math.max(0, self.invulnTimer - dt)
    end
    if self.shieldBlinkTimer > 0 then
        self.shieldBlinkTimer = math.max(0, self.shieldBlinkTimer - dt)
    end
end

function Player:update(dt)
    self:updateTimers(dt)

    if self.dead then
        self:updateDeadDrift(dt)
        return
    end

    local dx = 0
    local dy = 0

    if love.keyboard.isDown('left', 'a') then
        dx = dx - 1
    end
    if love.keyboard.isDown('right', 'd') then
        dx = dx + 1
    end
    if love.keyboard.isDown('up', 'w') then
        dy = dy - 1
    end
    if love.keyboard.isDown('down', 's') then
        dy = dy + 1
    end

    -- normalize diagonal movement so diagonals aren't faster than cardinal movement
    if dx ~= 0 and dy ~= 0 then
        local inv = 1 / math.sqrt(2)
        dx = dx * inv
        dy = dy * inv
    end

    self.x = self.x + dx * PLAYER_SPEED * dt
    self.y = self.y + dy * PLAYER_SPEED * dt

    -- allow ~1/3 of the ship to clip past each screen edge for extra dodging room
    local clipX = self.width * PLAYER_EDGE_CLIP
    local clipY = self.height * PLAYER_EDGE_CLIP
    self.x = math.max(-clipX, math.min(VIRTUAL_WIDTH - self.width + clipX, self.x))
    self.y = math.max(-clipY, math.min(VIRTUAL_HEIGHT - self.height + clipY, self.y))
end

function Player:getHitbox()
    return self.x + PLAYER_HITBOX_OFFSET_X,
           self.y + PLAYER_HITBOX_OFFSET_Y,
           PLAYER_HITBOX_RADIUS
end

function Player:createShots()
    local shots = {}
    local centerX = self.x + self.width / 2
    local baseY = self.y
    local count = self.shotLevel

    for i = 1, count do
        local offsetIndex = i - (count + 1) / 2
        local sx = centerX + offsetIndex * SHOT_STREAM_SPACING
        -- slight chevron stagger so multi-streams look sleek
        local sy = baseY + math.abs(offsetIndex) * 5
        table.insert(shots, Shot(sx, sy, SHOT_DAMAGE))
    end
    return shots
end

function Player:getDamageFraction()
    if self.dead or self.hp <= 0 then
        return 1.0
    end
    if self.maxHp > 1 then
        -- Easy mode (3 HP): 0 at 3 HP, 1/3 at 2 HP, 2/3 at 1 HP
        return (self.maxHp - self.hp) / self.maxHp
    end
    return 0.0
end

function Player:render(forceVisible)
    local dx = math.floor(self.x)
    local dy = math.floor(self.y)

    -- blink ship during invincibility (always show ship if forceVisible, e.g. while paused/resuming)
    local shipHiddenForBlink = (not forceVisible) and (not self.dead) and (self.invulnTimer > 0)
        and (not self.permanentShield) and (math.floor(self.blinkClock * 16) % 2 == 0)

    if not shipHiddenForBlink then
        local dmgFrac = self:getDamageFraction()
        if dmgFrac > 0 and gDamageShader then
            gDamageShader:send('damageFraction', dmgFrac)
            love.graphics.setShader(gDamageShader)
            love.graphics.setColor(1, 1, 1, 1)
            love.graphics.draw(self.image, dx, dy)
            love.graphics.setShader()
        elseif dmgFrac > 0 then
            -- fallback if shader unavailable
            love.graphics.setColor(0.55, 0.55, 0.58, 1)
            love.graphics.draw(self.image, dx, dy)
        else
            love.graphics.setColor(1, 1, 1, 1)
            love.graphics.draw(self.image, dx, dy)
        end
    end

    -- visible shield outline around the player ship (hidden when dead)
    if self.hasShield and not self.dead then
        local shieldHiddenForBlink = (not forceVisible) and (self.shieldBlinkTimer > 0)
            and (math.floor(self.blinkClock * 20) % 2 == 0)
        if not shieldHiddenForBlink then
            local cx = dx + self.width / 2
            local cy = dy + self.height / 2
            local rx = self.width / 2 + 6
            local ry = self.height / 2 + 6

            if self.permanentShield then
                -- thicker purple shield outline in Free Play
                love.graphics.setColor(0.72, 0.25, 1, 0.95)
                love.graphics.setLineWidth(5)
                love.graphics.ellipse('line', cx, cy, rx + 2, ry + 2)
            else
                -- blue shield outline in Easy / Standard / Hard
                love.graphics.setColor(0.25, 0.72, 1, 0.92)
                love.graphics.setLineWidth(3)
                love.graphics.ellipse('line', cx, cy, rx, ry)
            end
            love.graphics.setLineWidth(1)
        end
    end

    love.graphics.setColor(1, 1, 1, 1)
end

function Player:renderDebug(isColliding)
    if self.dead then return end
    local cx, cy, r = self:getHitbox()
    if isColliding then
        love.graphics.setColor(1, 0.2, 0.2, 0.45)
    else
        love.graphics.setColor(0.2, 1, 0.35, 0.35)
    end
    love.graphics.circle('fill', cx, cy, r)

    if isColliding then
        love.graphics.setColor(1, 0.2, 0.2, 1)
    else
        love.graphics.setColor(0.2, 1, 0.35, 1)
    end
    love.graphics.setLineWidth(2)
    love.graphics.circle('line', cx, cy, r)
    love.graphics.setLineWidth(1)
    love.graphics.setColor(1, 1, 1, 1)
end
