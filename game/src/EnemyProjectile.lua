--[[
    Crab Attack 3

    -- EnemyProjectile Class --

    Dodge-only enemy projectiles (per docs/DESIGN.md: only missiles are shootable):
      - 'orange_rhombus' : Bottom center shooter's slow stout orange rhombus
      - 'ice_spike'      : Left claw's thin, long light-blue crystal rhombus
]]

EnemyProjectile = Class{}

local PROJECTILE_SPECS = {
    orange_splitter = {
        halfLen = 22,
        halfWid = 16,
        hitRadius = 13,
        fill = { 1.0, 0.48, 0.08, 0.98 },
        core = { 1.0, 0.88, 0.38, 0.98 },
        outline = { 0.95, 0.18, 0.05, 1.0 }
    },
    orange_rhombus = {
        halfLen = 15,
        halfWid = 11,
        hitRadius = 9,
        fill = { 1.0, 0.52, 0.10, 0.96 },
        core = { 1.0, 0.85, 0.35, 0.95 },
        outline = { 1.0, 0.24, 0.06, 1.0 }
    },
    ice_spike = {
        halfLen = 24,
        halfWid = 6.5,
        hitRadius = 6,
        fill = { 0.58, 0.88, 1.0, 0.95 },
        core = { 0.90, 0.98, 1.0, 0.95 },
        outline = { 0.20, 0.62, 0.96, 1.0 }
    }
}

function EnemyProjectile:init(x, y, vx, vy, kind)
    self.x = x
    self.y = y
    self.vx = vx
    self.vy = vy
    self.kind = kind or 'orange_rhombus'
    self.spec = PROJECTILE_SPECS[self.kind] or PROJECTILE_SPECS.orange_rhombus
    self.angle = math.atan2(vy, vx)
    self.radius = self.spec.hitRadius
    self.state = 'moving' -- 'moving' | 'shaking' (for orange_splitter)
    self.shakeTimer = 0
    self.splitY = VIRTUAL_HEIGHT * BOSS_ORANGE_SPLIT_Y_RATIO
    self.readyToSplit = false
    self.remove = false
end

function EnemyProjectile:update(dt)
    if self.kind == 'orange_splitter' then
        if self.state == 'moving' then
            self.x = self.x + self.vx * dt
            self.y = self.y + self.vy * dt
            if self.y >= self.splitY then
                self.y = self.splitY
                self.state = 'shaking'
                self.shakeTimer = 0
            end
        elseif self.state == 'shaking' then
            self.shakeTimer = self.shakeTimer + dt
            if self.shakeTimer >= BOSS_ORANGE_SPLIT_SHAKE_TIME then
                self.readyToSplit = true
                self.remove = true
            end
        end
        return
    end

    self.x = self.x + self.vx * dt
    self.y = self.y + self.vy * dt

    local margin = 60
    if self.x < -margin or self.x > VIRTUAL_WIDTH + margin
        or self.y < -margin or self.y > VIRTUAL_HEIGHT + margin then
        self.remove = true
    end
end

function EnemyProjectile:collidesPlayer(player)
    local px, py, pr = player:getHitbox()
    if self.kind == 'ice_spike' then
        -- Capsule-like segment check along the long axis of the ice spike
        local segHalf = self.spec.halfLen * 0.55
        local dx = math.cos(self.angle) * segHalf
        local dy = math.sin(self.angle) * segHalf
        return circleSegmentCollide(px, py, pr + self.radius * 0.65,
            self.x - dx, self.y - dy, self.x + dx, self.y + dy)
    end
    return circlesCollide(px, py, pr, self.x, self.y, self.radius)
end

function EnemyProjectile:render()
    local s = self.spec
    local drawX, drawY = self.x, self.y
    local scalePulse = 1.0

    if self.kind == 'orange_splitter' and self.state == 'shaking' then
        local t = clamp(self.shakeTimer / BOSS_ORANGE_SPLIT_SHAKE_TIME, 0, 1)
        local amp = 3 + t * 5
        drawX = drawX + math.sin(self.shakeTimer * 85) * amp
        drawY = drawY + math.cos(self.shakeTimer * 68) * (amp * 0.7)
        scalePulse = 1.0 + t * 0.22
    end

    love.graphics.push()
    love.graphics.translate(drawX, drawY)
    love.graphics.rotate(self.angle)
    love.graphics.scale(scalePulse, scalePulse)

    -- Outer rhombus (oriented along +X = direction of travel)
    local verts = {
         s.halfLen,  0,
         0,          s.halfWid,
        -s.halfLen,  0,
         0,         -s.halfWid
    }
    love.graphics.setColor(s.fill)
    love.graphics.polygon('fill', verts)

    -- Bright inner core rhombus (brightens right before splitting)
    local inner = {
         s.halfLen * 0.52,  0,
         0,                 s.halfWid * 0.52,
        -s.halfLen * 0.52,  0,
         0,                -s.halfWid * 0.52
    }
    if self.kind == 'orange_splitter' and self.state == 'shaking' then
        love.graphics.setColor(1.0, 0.96, 0.72, 1.0)
    else
        love.graphics.setColor(s.core)
    end
    love.graphics.polygon('fill', inner)

    -- Crisp outline
    love.graphics.setColor(s.outline)
    love.graphics.setLineWidth(2)
    love.graphics.polygon('line', verts)
    love.graphics.setLineWidth(1)

    love.graphics.pop()
    love.graphics.setColor(1, 1, 1, 1)
end

function EnemyProjectile:renderDebug()
    love.graphics.setColor(1, 0.35, 0.85, 0.85)
    love.graphics.circle('line', self.x, self.y, self.radius)
    love.graphics.setColor(1, 1, 1, 1)
end
