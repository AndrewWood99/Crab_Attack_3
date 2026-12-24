--[[
    Crab Attack 3

    -- MenuUI --

    Small reusable menu helper supporting Arrow keys / WASD + Enter AND
    mouse hover / click / slider dragging in virtual coordinates.
]]

MenuUI = Class{}

function MenuUI:init(items, config)
    self.items = items or {}
    self.startY = (config and config.startY) or 520
    self.spacing = (config and config.spacing) or 76
    self.itemWidth = (config and config.itemWidth) or 560
    self.itemHeight = (config and config.itemHeight) or 56
    self.font = (config and config.font) or gFonts['medium']
    self.selected = self:findNextSelectable(0, 1)
    self.draggingIndex = nil
    self.lastMouseX, self.lastMouseY = push:toGame(love.mouse.getPosition())
end

function MenuUI:isSelectable(index)
    local item = self.items[index]
    return item and not item.disabled and item.kind ~= 'label'
end

function MenuUI:findNextSelectable(fromIndex, dir)
    local n = #self.items
    if n == 0 then return nil end
    for step = 1, n do
        local idx = ((fromIndex - 1 + dir * step) % n) + 1
        if self:isSelectable(idx) then
            return idx
        end
    end
    return nil
end

function MenuUI:getItemRect(index)
    local x = (VIRTUAL_WIDTH - self.itemWidth) / 2
    local y = self.startY + (index - 1) * self.spacing
    return x, y, self.itemWidth, self.itemHeight
end

function MenuUI:getSliderTrack(index)
    local x, y, w, h = self:getItemRect(index)
    local trackW = 240
    local trackX = x + w - trackW - 24
    local trackY = y + h / 2 - 5
    return trackX, trackY, trackW, 10
end

function MenuUI:update(dt)
    if #self.items == 0 then return end

    -- keyboard vertical navigation
    if love.keyboard.wasPressed('up') or love.keyboard.wasPressed('w') then
        self.selected = self:findNextSelectable(self.selected or 1, -1)
    elseif love.keyboard.wasPressed('down') or love.keyboard.wasPressed('s') then
        self.selected = self:findNextSelectable(self.selected or 1, 1)
    end

    local current = self.selected and self.items[self.selected]

    -- keyboard slider adjustment
    if current and current.kind == 'slider' then
        local step = 0.05
        if love.keyboard.wasPressed('left') or love.keyboard.wasPressed('a') then
            current.set(math.max(0, math.min(1, current.get() - step)))
        elseif love.keyboard.wasPressed('right') or love.keyboard.wasPressed('d') then
            current.set(math.max(0, math.min(1, current.get() + step)))
        end
    end

    -- keyboard activation
    if current and (love.keyboard.wasPressed('return') or love.keyboard.wasPressed('kpenter')) then
        if current.onSelect then
            current.onSelect()
        end
        return
    end

    -- mouse hover, click, and slider drag (mapped through push to virtual coords)
    local mx, my = push:toGame(love.mouse.getPosition())
    local mousePressed = love.mouse.wasPressed(1)
    local mouseDown = love.mouse.isDown(1)

    if not mouseDown then
        self.draggingIndex = nil
    end

    if mx and my then
        local mouseMoved = (mx ~= self.lastMouseX or my ~= self.lastMouseY)
        self.lastMouseX, self.lastMouseY = mx, my

        if self.draggingIndex then
            local item = self.items[self.draggingIndex]
            local tx, _, tw = self:getSliderTrack(self.draggingIndex)
            local v = math.max(0, math.min(1, (mx - tx) / tw))
            item.set(v)
            return
        end

        if mouseMoved or mousePressed then
            for i, item in ipairs(self.items) do
                if self:isSelectable(i) then
                    local x, y, w, h = self:getItemRect(i)
                    if mx >= x and mx <= x + w and my >= y and my <= y + h then
                        self.selected = i
                        if mousePressed then
                            if item.kind == 'slider' then
                                local tx, _, tw = self:getSliderTrack(i)
                                local v = math.max(0, math.min(1, (mx - tx) / tw))
                                item.set(v)
                                self.draggingIndex = i
                            elseif item.onSelect then
                                item.onSelect()
                            end
                        end
                        break
                    end
                end
            end
        end
    end
end

function MenuUI:render()
    love.graphics.setFont(self.font)

    for i, item in ipairs(self.items) do
        local x, y, w, h = self:getItemRect(i)
        local isSelected = (i == self.selected)
        local label = type(item.label) == 'function' and item.label() or item.label

        if item.kind == 'label' then
            love.graphics.setColor(0.75, 0.8, 0.9, 1)
            love.graphics.printf(label, x, y + (h - self.font:getHeight()) / 2, w, 'center')
        else
            -- button background
            if isSelected then
                love.graphics.setColor(0.18, 0.32, 0.52, 0.9)
            else
                love.graphics.setColor(0.08, 0.1, 0.16, 0.8)
            end
            love.graphics.rectangle('fill', x, y, w, h, 8, 8)

            -- button border
            if isSelected then
                love.graphics.setColor(1, 0.85, 0.25, 1)
                love.graphics.setLineWidth(3)
            else
                love.graphics.setColor(0.45, 0.52, 0.65, 0.85)
                love.graphics.setLineWidth(2)
            end
            love.graphics.rectangle('line', x, y, w, h, 8, 8)
            love.graphics.setLineWidth(1)

            -- text / slider
            if item.kind == 'slider' then
                local val = item.get()
                local pct = math.floor(val * 100 + 0.5)
                love.graphics.setColor(1, 1, 1, 1)
                love.graphics.print(label .. ': ' .. pct .. '%', x + 22, y + (h - self.font:getHeight()) / 2)

                local tx, ty, tw, th = self:getSliderTrack(i)
                love.graphics.setColor(0.25, 0.3, 0.4, 1)
                love.graphics.rectangle('fill', tx, ty, tw, th, 4, 4)
                love.graphics.setColor(0.3, 0.75, 1, 1)
                love.graphics.rectangle('fill', tx, ty, tw * val, th, 4, 4)

                -- knob
                love.graphics.setColor(1, 1, 1, 1)
                love.graphics.circle('fill', tx + tw * val, ty + th / 2, 10)
            elseif item.kind == 'toggle' then
                local val = type(item.value) == 'function' and item.value() or item.value
                local textY = y + (h - self.font:getHeight()) / 2

                -- measure fixed label and widest possible option so label never shifts
                local labelW = self.font:getWidth(label)
                local maxValW = self.font:getWidth(val)
                if item.options then
                    for _, opt in ipairs(item.options) do
                        maxValW = math.max(maxValW, self.font:getWidth(opt))
                    end
                end

                local gap = 18
                local dotsAreaW = item.dotCount and 48 or 0
                local contentW = labelW + gap + maxValW
                local startX = x + math.floor(((w - dotsAreaW) - contentW) / 2)
                local valX = startX + labelW + gap

                if isSelected then
                    love.graphics.setColor(1, 0.92, 0.45, 1)
                else
                    love.graphics.setColor(0.95, 0.95, 0.95, 1)
                end
                love.graphics.print(label, startX, textY)
                love.graphics.printf(val, valX, textY, maxValW, 'center')

                -- optional vertical pip dots on the right (bottom = 1, top = dotCount)
                if item.dotCount and item.dotLevel then
                    local count = item.dotCount
                    local level = type(item.dotLevel) == 'function' and item.dotLevel() or item.dotLevel
                    local dotX = x + w - 24
                    local radius = 3.5
                    local dotSpacing = 9
                    local totalSpan = (count - 1) * dotSpacing
                    local bottomY = y + h / 2 + totalSpan / 2

                    for d = 1, count do
                        local dotY = bottomY - (d - 1) * dotSpacing
                        if d <= level then
                            if isSelected then
                                love.graphics.setColor(1, 0.88, 0.3, 1)
                            else
                                love.graphics.setColor(0.95, 0.95, 0.95, 1)
                            end
                            love.graphics.circle('fill', dotX, dotY, radius)
                        else
                            love.graphics.setColor(0.75, 0.82, 0.95, 0.25)
                            love.graphics.circle('fill', dotX, dotY, radius)
                            love.graphics.setColor(0.75, 0.82, 0.95, 0.55)
                            love.graphics.circle('line', dotX, dotY, radius)
                        end
                    end
                end
            else
                if item.disabled then
                    love.graphics.setColor(0.5, 0.5, 0.5, 1)
                elseif isSelected then
                    love.graphics.setColor(1, 0.92, 0.45, 1)
                else
                    love.graphics.setColor(0.95, 0.95, 0.95, 1)
                end
                love.graphics.printf(label, x, y + (h - self.font:getHeight()) / 2, w, 'center')
            end
        end
    end

    love.graphics.setColor(1, 1, 1, 1)
end
