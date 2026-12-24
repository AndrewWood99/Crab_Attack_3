--[[
    Crab Attack 3

    -- Pickup Class --

    Firepower upgrade ('firepower') or Shield ('shield') pickup that spawns
    from a newly disabled crab component and drifts slowly downward.
]]

Pickup = Class{}

function Pickup:init(x, y, kind)
    self.x = x
    self.y = y
    self.kind = kind -- 'firepower' or 'shield'
    self.radius = PICKUP_RADIUS
    self.timer = 0
    self.fading = false
    self.alpha = 1.0
    self.remove = false
end

function Pickup:startFadeOut()
    self.fading = true
end

function Pickup:update(dt)
    self.timer = self.timer + dt
    self.y = self.y + PICKUP_FALL_SPEED * dt

    if self.fading then
        self.alpha = math.max(0, self.alpha - dt / 0.45)
        if self.alpha <= 0 then
            self.remove = true
        end
    end

    if self.y - self.radius > VIRTUAL_HEIGHT then
        self.remove = true
    end
end

function Pickup:collidesPlayer(player)
    if self.fading then return false end
    -- generous collision against the player's ship hull so pickups feel good to grab
    return circleRectCollide(self.x, self.y, self.radius + 4, player.x, player.y, player.width, player.height)
end

function Pickup:render()
    local pulse = 1 + 0.08 * math.sin(self.timer * 8)
    local r = self.radius * pulse
    local a = self.alpha

    if self.kind == 'firepower' then
        love.graphics.setColor(1, 0.62, 0.12, 0.92 * a)
        love.graphics.circle('fill', self.x, self.y, r)
        love.graphics.setColor(1, 0.95, 0.55, a)
        love.graphics.setLineWidth(3)
        love.graphics.circle('line', self.x, self.y, r)
        love.graphics.setLineWidth(1)

        love.graphics.setFont(gFonts['small'])
        love.graphics.setColor(0.12, 0.06, 0, a)
        love.graphics.printf('P+', self.x - 24, self.y - gFonts['small']:getHeight() / 2, 48, 'center')
    else
        love.graphics.setColor(0.18, 0.62, 1, 0.92 * a)
        love.graphics.circle('fill', self.x, self.y, r)
        love.graphics.setColor(0.78, 0.95, 1, a)
        love.graphics.setLineWidth(3)
        love.graphics.circle('line', self.x, self.y, r)
        love.graphics.setLineWidth(1)

        love.graphics.setFont(gFonts['small'])
        love.graphics.setColor(0.02, 0.08, 0.18, a)
        love.graphics.printf('S', self.x - 24, self.y - gFonts['small']:getHeight() / 2, 48, 'center')
    end

    love.graphics.setColor(1, 1, 1, 1)
end
