--[[
    Crab Attack 3

    -- BossPart Class --

    One component of the crab boss (claw, bottom shooter, missile silo, body,
    core, or connecting arm). Stores its hitboxes in native 773x602 sprite-local
    coordinates and transforms them cleanly using boss position, scale, hover
    offset, and rotation.
]]

BossPart = Class{}

function BossPart:init(def)
    self.id = def.id
    self.name = def.name or def.id
    self.image = def.image -- nil for sub-regions of Body (silos, core)
    self.openImage = def.openImage -- optional alternate sprite when part is open (e.g. RightHandOpen.png)
    self.pivotX = def.pivotX or 0
    self.pivotY = def.pivotY or 0
    self.shapes = def.shapes or {}
    self.openShapes = def.openShapes -- optional expanded hitboxes when openImage is active
    self.isOpen = false

    self.maxHp = def.maxHp or 0
    self.hp = self.maxHp
    self.state = def.state or 'active' -- 'active', 'disabled', 'destroyed'

    self.targetable = def.targetable or false
    self.blocksShots = def.blocksShots or false
    self.contactDamage = def.contactDamage ~= false
    self.breaksOffOnDisable = def.breaksOffOnDisable or false

    -- per-frame local transform offsets (in native 773x602 sprite pixels)
    self.offsetX = 0
    self.offsetY = 0
    self.rotation = 0

    self.hitFlashTimer = 0
end

function BossPart:setOpen(open)
    self.isOpen = (open == true)
end

function BossPart:getActiveShapes()
    if self.isOpen and self.openShapes then
        return self.openShapes
    end
    return self.shapes
end

function BossPart:getActiveImage()
    if self.isOpen and self.openImage then
        return self.openImage
    end
    return self.image
end

function BossPart:update(dt)
    if self.hitFlashTimer > 0 then
        self.hitFlashTimer = math.max(0, self.hitFlashTimer - dt)
    end
end

function BossPart:localToWorld(lx, ly, bossX, bossY, scale)
    local rx = lx - self.pivotX
    local ry = ly - self.pivotY
    local cosR = math.cos(self.rotation)
    local sinR = math.sin(self.rotation)
    local rotX = rx * cosR - ry * sinR
    local rotY = rx * sinR + ry * cosR

    local wx = bossX + (self.pivotX + self.offsetX + rotX) * scale
    local wy = bossY + (self.pivotY + self.offsetY + rotY) * scale
    return wx, wy
end

function BossPart:collidesShot(shot, bossX, bossY, scale)
    if self.state == 'destroyed' then return false end

    for _, s in ipairs(self:getActiveShapes()) do
        if s.kind == 'circle' then
            local wx, wy = self:localToWorld(s.x, s.y, bossX, bossY, scale)
            if circleRectCollide(wx, wy, s.r * scale, shot.x, shot.y, shot.width, shot.height) then
                return true
            end
        elseif s.kind == 'rect' then
            local wx, wy = self:localToWorld(s.x, s.y, bossX, bossY, scale)
            if rectRectCollide(shot.x, shot.y, shot.width, shot.height, wx, wy, s.w * scale, s.h * scale) then
                return true
            end
        end
    end
    return false
end

function BossPart:collidesCircle(cx, cy, cr, bossX, bossY, scale)
    if self.state == 'destroyed' or not self.contactDamage then return false end

    for _, s in ipairs(self:getActiveShapes()) do
        if s.kind == 'circle' then
            local wx, wy = self:localToWorld(s.x, s.y, bossX, bossY, scale)
            if circlesCollide(cx, cy, cr, wx, wy, s.r * scale) then
                return true
            end
        elseif s.kind == 'rect' then
            local wx, wy = self:localToWorld(s.x, s.y, bossX, bossY, scale)
            if circleRectCollide(cx, cy, cr, wx, wy, s.w * scale, s.h * scale) then
                return true
            end
        end
    end
    return false
end

function BossPart:takeHit(damage)
    if not self.targetable or self.state ~= 'active' then
        return false
    end

    self.hp = self.hp - (damage or 1)
    self.hitFlashTimer = BOSS_HIT_FLASH_DURATION

    if self.hp <= 0 then
        self.hp = 0
        self.state = self.breaksOffOnDisable and 'destroyed' or 'disabled'
        return true -- just disabled/destroyed!
    end
    return false
end

function BossPart:getCenter(bossX, bossY, scale)
    local shapes = self:getActiveShapes()
    if #shapes == 0 then
        return bossX + (BOSS_NATIVE_WIDTH * scale) / 2, bossY + (BOSS_NATIVE_HEIGHT * scale) / 2
    end
    local sumX, sumY = 0, 0
    for _, s in ipairs(shapes) do
        local lx = s.kind == 'rect' and (s.x + s.w / 2) or s.x
        local ly = s.kind == 'rect' and (s.y + s.h / 2) or s.y
        local wx, wy = self:localToWorld(lx, ly, bossX, bossY, scale)
        sumX = sumX + wx
        sumY = sumY + wy
    end
    return sumX / #shapes, sumY / #shapes
end

function BossPart:render(bossX, bossY, scale)
    local img = self:getActiveImage()
    if self.state == 'destroyed' or not img then
        return
    end

    local drawX = bossX + (self.pivotX + self.offsetX) * scale
    local drawY = bossY + (self.pivotY + self.offsetY) * scale

    if self.hitFlashTimer > 0 and gFlashShader then
        love.graphics.setShader(gFlashShader)
        love.graphics.setColor(1, 1, 1, 1)
        love.graphics.draw(img, drawX, drawY, self.rotation, scale, scale, self.pivotX, self.pivotY)
        love.graphics.setShader()
    elseif self.hitFlashTimer > 0 then
        love.graphics.setColor(1, 0.58, 0.18, 1)
        love.graphics.draw(img, drawX, drawY, self.rotation, scale, scale, self.pivotX, self.pivotY)
    elseif self.state == 'disabled' then
        -- transparent gray damaged filter when disabled
        love.graphics.setColor(0.46, 0.48, 0.52, 0.85)
        love.graphics.draw(img, drawX, drawY, self.rotation, scale, scale, self.pivotX, self.pivotY)
    else
        love.graphics.setColor(1, 1, 1, 1)
        love.graphics.draw(img, drawX, drawY, self.rotation, scale, scale, self.pivotX, self.pivotY)
    end

    love.graphics.setColor(1, 1, 1, 1)
end

-- overlay flash / gray tint for sub-regions drawn on top of Body.png (silos, core)
function BossPart:renderRegionOverlay(bossX, bossY, scale)
    if self.image or self.state == 'destroyed' then
        return
    end

    local color
    if self.hitFlashTimer > 0 then
        color = { 1, 0.5, 0.08, 0.55 }
    elseif self.state == 'disabled' then
        color = { 0.35, 0.37, 0.42, 0.65 }
    else
        return
    end

    love.graphics.setColor(color)
    for _, s in ipairs(self.shapes) do
        if s.kind == 'circle' then
            local wx, wy = self:localToWorld(s.x, s.y, bossX, bossY, scale)
            love.graphics.circle('fill', wx, wy, s.r * scale)
        elseif s.kind == 'rect' then
            local wx, wy = self:localToWorld(s.x, s.y, bossX, bossY, scale)
            love.graphics.rectangle('fill', wx, wy, s.w * scale, s.h * scale, 8, 8)
        end
    end
    love.graphics.setColor(1, 1, 1, 1)
end

function BossPart:renderDebug(bossX, bossY, scale)
    if self.state == 'destroyed' then return end

    if self.targetable and self.state == 'active' then
        love.graphics.setColor(1, 0.25, 0.25, 0.9) -- red: active targetable
    elseif self.blocksShots and self.state == 'active' then
        love.graphics.setColor(1, 0.85, 0.2, 0.75) -- yellow: blocks shots, non-damageable
    else
        love.graphics.setColor(0.55, 0.6, 0.7, 0.4) -- gray: pass-through / disabled
    end

    love.graphics.setLineWidth(2)
    for _, s in ipairs(self:getActiveShapes()) do
        if s.kind == 'circle' then
            local wx, wy = self:localToWorld(s.x, s.y, bossX, bossY, scale)
            love.graphics.circle('line', wx, wy, s.r * scale)
        elseif s.kind == 'rect' then
            local wx, wy = self:localToWorld(s.x, s.y, bossX, bossY, scale)
            love.graphics.rectangle('line', wx, wy, s.w * scale, s.h * scale)
        end
    end
    love.graphics.setLineWidth(1)
    love.graphics.setColor(1, 1, 1, 1)
end
