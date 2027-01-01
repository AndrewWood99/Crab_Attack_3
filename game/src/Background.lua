--[[
    Crab Attack 3

    -- Background Class --

    Scrolls the space background seamlessly downward across the virtual playfield.
]]

Background = Class{}

function Background:init()
    self.image = gTextures['background']
    self.width = self.image:getWidth()
    self.height = self.image:getHeight()

    -- background.png is two stacked copies of a 1078px-tall tile (height = 2156)
    self.loopHeight = self.height / 2
    self.offsetX = math.floor((VIRTUAL_WIDTH - self.width) / 2)
    self.scroll = 0
end

function Background:update(dt)
    self.scroll = (self.scroll + BACKGROUND_SCROLL_SPEED * dt) % self.loopHeight
end

function Background:render()
    love.graphics.setColor(1, 1, 1, 1)
    local y = self.scroll - self.loopHeight
    love.graphics.draw(self.image, self.offsetX, y)
    -- draw a second copy below so the full 1280px height is always covered
    if y + self.height < VIRTUAL_HEIGHT then
        love.graphics.draw(self.image, self.offsetX, y + self.loopHeight)
    end
end
