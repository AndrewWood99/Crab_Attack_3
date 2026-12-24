--[[
    Crab Attack 3

    -- Player Class --

    The player's spaceship. Pure, crisp 8-directional movement using Arrow keys
    or WASD, normalized on diagonals, slight edge-clipping, 1..5 parallel
    auto-fire shot streams, and blue/purple shield outline rendering.
]]

Player = Class{}

function Player:init(difficulty)
    self.image = gTextures['player']
    self.width = self.image:getWidth()
    self.height = self.image:getHeight()

    -- start near bottom center of the playfield (resolution-independent)
    self.x = (VIRTUAL_WIDTH - self.width) / 2
    self.y = VIRTUAL_HEIGHT * 0.82 - self.height / 2

    -- weapon stream multiplier (1..5)
    self.shotLevel = 1

    -- shield state based on difficulty
    self.difficulty = difficulty or gSettings:getDifficulty()
    self.isFreePlay = (self.difficulty == 'Free Play')
    self.hasShield = (self.difficulty == 'Free Play' or self.difficulty == 'Easy' or self.difficulty == 'Standard')
end

function Player:upgradeFirepower()
    if self.shotLevel < MAX_SHOT_LEVEL then
        self.shotLevel = self.shotLevel + 1
    end
end

function Player:grantShield()
    self.hasShield = true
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

function Player:render()
    local dx = math.floor(self.x)
    local dy = math.floor(self.y)

    -- draw ship sprite
    love.graphics.setColor(1, 1, 1, 1)
    love.graphics.draw(self.image, dx, dy)

    -- visible shield outline around the player ship
    if self.hasShield then
        local cx = dx + self.width / 2
        local cy = dy + self.height / 2
        local rx = self.width / 2 + 6
        local ry = self.height / 2 + 6

        if self.isFreePlay then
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
        love.graphics.setColor(1, 1, 1, 1)
    end
end

function Player:renderDebug(isColliding)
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
