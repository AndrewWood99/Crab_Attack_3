--[[
    Crab Attack 3

    -- Player Class --

    The player's spaceship. Pure, crisp 8-directional movement using Arrow keys
    or WASD, normalized on diagonals, with slight edge-clipping allowed.
]]

Player = Class{}

function Player:init()
    self.image = gTextures['player']
    self.width = self.image:getWidth()
    self.height = self.image:getHeight()

    -- start near bottom center of the playfield (resolution-independent)
    self.x = (VIRTUAL_WIDTH - self.width) / 2
    self.y = VIRTUAL_HEIGHT * 0.82 - self.height / 2
end

function Player:update(dt)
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

function Player:render()
    love.graphics.setColor(1, 1, 1, 1)
    love.graphics.draw(self.image, math.floor(self.x), math.floor(self.y))
end
