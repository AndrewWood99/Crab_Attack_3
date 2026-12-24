--[[
    Crab Attack 3

    -- Boss Class (Stage 3 Placeholder) --

    A swaying placeholder crab boss used to tune playfield proportions,
    shot collision, Metal Slug white hit-flash, and debug hitboxes before
    breaking the boss into individual destructible components in Stage 4.
]]

Boss = Class{}

function Boss:init()
    self.width = math.floor(VIRTUAL_WIDTH * BOSS_WIDTH_RATIO)
    self.height = math.floor(VIRTUAL_HEIGHT * BOSS_HEIGHT_RATIO)
    self.overhang = math.floor(VIRTUAL_WIDTH * BOSS_SIDE_OVERHANG_RATIO)

    self.x = (VIRTUAL_WIDTH - self.width) / 2
    self.y = math.floor(VIRTUAL_HEIGHT * 0.02)
    self.direction = 1

    self.hitFlashTimer = 0
    self.hitsTaken = 0
end

function Boss:update(dt)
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

    if self.hitFlashTimer > 0 then
        self.hitFlashTimer = math.max(0, self.hitFlashTimer - dt)
    end
end

function Boss:collidesShot(shot)
    return rectRectCollide(shot.x, shot.y, shot.width, shot.height, self.x, self.y, self.width, self.height)
end

function Boss:collidesPlayer(player)
    local px, py, pr = player:getHitbox()
    return circleRectCollide(px, py, pr, self.x, self.y, self.width, self.height)
end

function Boss:takeHit(damage)
    self.hitsTaken = self.hitsTaken + (damage or 1)
    self.hitFlashTimer = BOSS_HIT_FLASH_DURATION
end

function Boss:render()
    local rx = math.floor(self.x)
    local ry = math.floor(self.y)

    -- placeholder crab body block
    if self.hitFlashTimer > 0 then
        -- Metal Slug white hit-flash
        love.graphics.setColor(1, 1, 1, 1)
    else
        love.graphics.setColor(0.24, 0.28, 0.36, 1)
    end
    love.graphics.rectangle('fill', rx, ry, self.width, self.height, 16, 16)

    -- armor border & label
    if self.hitFlashTimer > 0 then
        love.graphics.setColor(1, 1, 1, 1)
    else
        love.graphics.setColor(0.55, 0.65, 0.78, 1)
    end
    love.graphics.setLineWidth(4)
    love.graphics.rectangle('line', rx, ry, self.width, self.height, 16, 16)
    love.graphics.setLineWidth(1)

    if self.hitFlashTimer <= 0 then
        love.graphics.setFont(gFonts['medium'])
        love.graphics.setColor(0.82, 0.88, 0.96, 0.9)
        love.graphics.printf(
            'CRAB BOSS\n(STAGE 3 PLACEHOLDER)',
            rx, ry + self.height / 2 - 42, self.width, 'center'
        )
    end

    love.graphics.setColor(1, 1, 1, 1)
end

function Boss:renderDebug()
    love.graphics.setColor(1, 0.25, 0.25, 0.95)
    love.graphics.setLineWidth(2)
    love.graphics.rectangle('line', self.x, self.y, self.width, self.height)
    local cx = self.x + self.width / 2
    local cy = self.y + self.height / 2
    love.graphics.line(cx - 12, cy, cx + 12, cy)
    love.graphics.line(cx, cy - 12, cx, cy + 12)
    love.graphics.setLineWidth(1)
    love.graphics.setColor(1, 1, 1, 1)
end
