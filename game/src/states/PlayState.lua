--[[
    Crab Attack 3

    -- PlayState Class --

    Stage 3: scrolling space background, controllable player ship with
    always-on auto-fire, swaying placeholder boss with Metal Slug white
    hit-flash, F1 debug hitbox overlay, and Pause menu (Escape / P).
]]

PlayState = Class{__includes = BaseState}

function PlayState:enter(params)
    self.background = (params and params.background) or Background()
    self.player = Player()
    self.boss = Boss()

    self.shots = {}
    self.fireTimer = 0
    self.sparks = {}

    self.debugMode = false
    self.playerTouchingBoss = false

    self.paused = false
    self.inVolumeMenu = false

    self.pauseMenu = MenuUI({
        {
            kind = 'label',
            label = function()
                return 'Current Difficulty: ' .. gSettings:getDifficulty()
            end
        },
        {
            label = 'Resume',
            onSelect = function()
                self.paused = false
            end
        },
        {
            label = 'Volume / Controls',
            onSelect = function()
                self.inVolumeMenu = true
            end
        },
        {
            label = 'Main Menu',
            onSelect = function()
                gStateMachine:change('title', { background = self.background })
            end
        }
    }, {
        startY = 450,
        spacing = 86,
        itemWidth = 640,
        itemHeight = 64,
        font = gFonts['medium']
    })

    self.volumePanel = VolumeControlsPanel(function()
        self.inVolumeMenu = false
    end)
end

function PlayState:update(dt)
    if love.keyboard.wasPressed('f1') then
        self.debugMode = not self.debugMode
    end

    if self.paused then
        if self.inVolumeMenu then
            self.volumePanel:update(dt)
        else
            if love.keyboard.wasPressed('escape') or love.keyboard.wasPressed('p') then
                self.paused = false
                return
            end
            self.pauseMenu:update(dt)
        end
        return
    end

    if love.keyboard.wasPressed('escape') or love.keyboard.wasPressed('p') then
        self.paused = true
        self.inVolumeMenu = false
        return
    end

    self.background:update(dt)
    self.player:update(dt)
    self.boss:update(dt)

    -- always-on auto-fire straight ahead
    self.fireTimer = self.fireTimer + dt
    while self.fireTimer >= PLAYER_FIRE_INTERVAL do
        self.fireTimer = self.fireTimer - PLAYER_FIRE_INTERVAL
        local mx, my = self.player:getMuzzlePosition()
        table.insert(self.shots, Shot(mx, my, SHOT_DAMAGE))
    end

    -- update player shots and check collisions against boss
    for i = #self.shots, 1, -1 do
        local shot = self.shots[i]
        shot:update(dt)

        if self.boss:collidesShot(shot) then
            self.boss:takeHit(shot.damage)
            table.insert(self.sparks, {
                x = shot.x + shot.width / 2,
                y = shot.y,
                timer = 0.08
            })
            shot.remove = true
        end

        if shot.remove then
            table.remove(self.shots, i)
        end
    end

    -- update brief hit sparks
    for i = #self.sparks, 1, -1 do
        self.sparks[i].timer = self.sparks[i].timer - dt
        if self.sparks[i].timer <= 0 then
            table.remove(self.sparks, i)
        end
    end

    -- track boss contact for debug view (contact damage arrives in Stage 5)
    self.playerTouchingBoss = self.boss:collidesPlayer(self.player)
end

function PlayState:render()
    self.background:render()
    self.boss:render()

    for _, shot in ipairs(self.shots) do
        shot:render()
    end

    -- brief impact sparks
    for _, spark in ipairs(self.sparks) do
        love.graphics.setColor(1, 0.9, 0.4, 1)
        love.graphics.circle('fill', spark.x, spark.y, 7)
        love.graphics.setColor(1, 0.45, 0.15, 1)
        love.graphics.circle('line', spark.x, spark.y, 9)
    end
    love.graphics.setColor(1, 1, 1, 1)

    self.player:render()

    -- F1 debug hitbox & tuning overlay (zero HUD when off)
    if self.debugMode then
        self.boss:renderDebug()
        for _, shot in ipairs(self.shots) do
            shot:renderDebug()
        end
        self.player:renderDebug(self.playerTouchingBoss)

        love.graphics.setColor(0, 0, 0, 0.65)
        love.graphics.rectangle('fill', 12, 12, 360, 148, 8, 8)
        love.graphics.setFont(gFonts['body'])
        love.graphics.setColor(0.35, 1, 0.5, 1)
        love.graphics.print(
            string.format(
                'DEBUG [F1]\nFPS: %d  |  Shots: %d\nBoss Hits: %d\nBoss Contact: %s',
                love.timer.getFPS(),
                #self.shots,
                self.boss.hitsTaken,
                self.playerTouchingBoss and 'YES' or 'no'
            ),
            24, 22
        )
        love.graphics.setColor(1, 1, 1, 1)
    end

    if self.paused then
        -- dim the frozen gameplay underneath
        love.graphics.setColor(0, 0, 0, 0.6)
        love.graphics.rectangle('fill', 0, 0, VIRTUAL_WIDTH, VIRTUAL_HEIGHT)

        if self.inVolumeMenu then
            self.volumePanel:render()
        else
            love.graphics.setFont(gFonts['large'])
            love.graphics.setColor(1, 0.9, 0.4, 1)
            love.graphics.printf('PAUSED', 0, 320, VIRTUAL_WIDTH, 'center')
            self.pauseMenu:render()
        end
        love.graphics.setColor(1, 1, 1, 1)
    end
end
