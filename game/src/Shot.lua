--[[
    Crab Attack 3

    -- Shot Class --

    A player projectile traveling straight upward.
]]

Shot = Class{}

function Shot:init(x, y, damage)
    self.image = gTextures['shot']
    self.width = self.image:getWidth()
    self.height = self.image:getHeight()

    -- spawn centered horizontally on the given muzzle point
    self.x = x - self.width / 2
    self.y = y - self.height / 2
    self.damage = damage or SHOT_DAMAGE
    self.remove = false
end

function Shot:update(dt)
    self.y = self.y - SHOT_SPEED * dt
    if self.y + self.height < 0 then
        self.remove = true
    end
end

function Shot:render()
    love.graphics.setColor(1, 1, 1, 1)
    love.graphics.draw(self.image, math.floor(self.x), math.floor(self.y))
end

function Shot:renderDebug()
    love.graphics.setColor(0.2, 0.9, 1, 0.85)
    love.graphics.rectangle('line', self.x, self.y, self.width, self.height)
    love.graphics.setColor(1, 1, 1, 1)
end
