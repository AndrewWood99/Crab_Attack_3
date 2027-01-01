--[[
    Crab Attack 3

    -- LaserBeam Class --

    Right Claw's aimed laser attack. The beam's origin is always anchored to the
    gaping hole in the palm of the Right Claw, and its direction vector is locked
    to the Right Claw's rotation angle (moving with the crab as it sways).

    States:
      'aiming' -> thin transparent blue aiming line (no damage)
      'arming' -> locked angle, pulsing line + tightening palm charge ring (dodge window, no damage)
      'firing' -> instant sustained solid blue beam (deals damage along beam segment)
]]

LaserBeam = Class{}

function LaserBeam:init()
    self.active = false
    self.state = 'idle' -- 'idle', 'aiming', 'arming', 'firing'
    self.x = 0
    self.y = 0
    self.angle = math.pi / 2
    self.length = math.sqrt(VIRTUAL_WIDTH * VIRTUAL_WIDTH + VIRTUAL_HEIGHT * VIRTUAL_HEIGHT) * 1.25
    self.timer = 0
    self.armProgress = 0
end

function LaserBeam:setState(state)
    self.state = state
    self.active = (state ~= 'idle')
    self.timer = 0
    if state ~= 'arming' then
        self.armProgress = 0
    end
end

function LaserBeam:clear()
    self:setState('idle')
end

function LaserBeam:updateAnchor(x, y, angle, dt, armProgress)
    self.x = x
    self.y = y
    self.angle = angle
    self.timer = self.timer + (dt or 0)
    if armProgress ~= nil then
        self.armProgress = clamp(armProgress, 0, 1)
    end
end

function LaserBeam:getEndPoint()
    return self.x + math.cos(self.angle) * self.length,
           self.y + math.sin(self.angle) * self.length
end

function LaserBeam:collidesPlayer(player)
    if not self.active or self.state ~= 'firing' then
        return false
    end
    local px, py, pr = player:getHitbox()
    local ex, ey = self:getEndPoint()
    return circleSegmentCollide(px, py, pr + BOSS_LASER_HALF_WIDTH, self.x, self.y, ex, ey)
end

function LaserBeam:render()
    if not self.active then return end

    local ex, ey = self:getEndPoint()

    if self.state == 'aiming' then
        -- Thin transparent blue aiming line from palm bore
        love.graphics.setColor(0.35, 0.78, 1.0, 0.42)
        love.graphics.setLineWidth(2)
        love.graphics.line(self.x, self.y, ex, ey)
        -- Subtle palm lens glow
        love.graphics.setColor(0.35, 0.80, 1.0, 0.45)
        love.graphics.circle('fill', self.x, self.y, 8)
    elseif self.state == 'arming' then
        -- Locked angle: pulsing sightline + tightening energy ring inside the palm bore
        local pulse = 0.55 + 0.40 * math.abs(math.sin(self.timer * 26))
        love.graphics.setColor(0.45, 0.88, 1.0, pulse)
        love.graphics.setLineWidth(3 + self.armProgress * 3)
        love.graphics.line(self.x, self.y, ex, ey)

        -- Contracting telegraph ring + brightening palm core
        local ringR = lerp(34, 10, self.armProgress)
        love.graphics.setColor(0.55, 0.92, 1.0, 0.85)
        love.graphics.setLineWidth(3)
        love.graphics.circle('line', self.x, self.y, ringR)

        love.graphics.setColor(0.80, 0.96, 1.0, 0.65 + 0.35 * self.armProgress)
        love.graphics.circle('fill', self.x, self.y, 6 + self.armProgress * 10)
    elseif self.state == 'firing' then
        -- Instant sustained solid blue beam (outer glow + vivid solid blue + bright white-blue core)
        local flicker = 1 + 0.06 * math.sin(self.timer * 60)
        local outerW = 34 * flicker
        local midW = 24 * flicker
        local coreW = 10 * flicker

        love.graphics.setColor(0.12, 0.52, 1.0, 0.40)
        love.graphics.setLineWidth(outerW)
        love.graphics.line(self.x, self.y, ex, ey)

        love.graphics.setColor(0.18, 0.68, 1.0, 0.96)
        love.graphics.setLineWidth(midW)
        love.graphics.line(self.x, self.y, ex, ey)

        love.graphics.setColor(0.82, 0.96, 1.0, 0.98)
        love.graphics.setLineWidth(coreW)
        love.graphics.line(self.x, self.y, ex, ey)

        -- Glowing muzzle flare seated in the palm bore
        love.graphics.setColor(0.25, 0.76, 1.0, 0.9)
        love.graphics.circle('fill', self.x, self.y, 20 * flicker)
        love.graphics.setColor(0.90, 0.98, 1.0, 1.0)
        love.graphics.circle('fill', self.x, self.y, 11 * flicker)
    end

    love.graphics.setLineWidth(1)
    love.graphics.setColor(1, 1, 1, 1)
end

function LaserBeam:renderDebug()
    if not self.active then return end
    local ex, ey = self:getEndPoint()
    if self.state == 'firing' then
        love.graphics.setColor(1, 0.2, 0.9, 0.95)
        love.graphics.setLineWidth(BOSS_LASER_HALF_WIDTH * 2)
        love.graphics.line(self.x, self.y, ex, ey)
    else
        love.graphics.setColor(0.3, 1, 1, 0.7)
        love.graphics.setLineWidth(1)
        love.graphics.line(self.x, self.y, ex, ey)
    end
    love.graphics.setLineWidth(1)
    love.graphics.setColor(1, 1, 1, 1)
end
