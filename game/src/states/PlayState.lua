--[[
    Crab Attack 3

    -- PlayState Class --

    Stage 4: multi-part crab boss with Battle 1/2/3 shot-blocking & pass-through
    rules, disabled gray filter / break-off states, smooth fire-rate ramp,
    and component-disabled Firepower (1..5) & Shield pickup drops.
]]

PlayState = Class{__includes = BaseState}

function PlayState:enter(params)
    self.background = (params and params.background) or Background()
    self.difficulty = gSettings:getDifficulty()
    self.player = Player(self.difficulty)
    self.boss = Boss()

    self.shots = {}
    self.fireTimer = 0
    self.sparks = {}

    -- pickup & progression tracking (stage-independent total disabled count)
    self.totalPartsDisabled = 0
    self.shieldDropsThisStage = 0
    self.activePickup = nil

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
        startY = 260,
        spacing = 68,
        itemWidth = 540,
        itemHeight = 54,
        font = gFonts['medium']
    })

    self.volumePanel = VolumeControlsPanel(function()
        self.inVolumeMenu = false
    end)
end

function PlayState:canDropShield()
    if self.player.hasShield then return false end
    if self.difficulty == 'Veteran' or self.difficulty == 'Free Play' then
        return false
    end
    if self.difficulty == 'Hard' and self.shieldDropsThisStage >= 1 then
        return false
    end
    return true
end

function PlayState:onPartDisabled(part)
    self.totalPartsDisabled = self.totalPartsDisabled + 1

    -- max 1 pickup on screen at a time
    if self.activePickup ~= nil then
        return
    end

    local cx, cy = part:getCenter(self.boss.x, self.boss.y, self.boss.scale)
    local targetShotLevel = math.min(MAX_SHOT_LEVEL, 1 + math.floor(self.totalPartsDisabled / 2))

    if self.player.shotLevel < targetShotLevel then
        self.activePickup = Pickup(cx, cy, 'firepower')
    elseif self:canDropShield() then
        self.activePickup = Pickup(cx, cy, 'shield')
        self.shieldDropsThisStage = self.shieldDropsThisStage + 1
    end
end

function PlayState:switchBattleStage(battleNum)
    self.boss:setBattleStage(battleNum)
    self.shieldDropsThisStage = 0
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

    -- F1 debug shortcuts for testing Battle 1/2/3 rules and shield drops
    if self.debugMode then
        if love.keyboard.wasPressed('1') then
            self:switchBattleStage(1)
        elseif love.keyboard.wasPressed('2') then
            self:switchBattleStage(2)
        elseif love.keyboard.wasPressed('3') then
            self:switchBattleStage(3)
        elseif love.keyboard.wasPressed('b') then
            -- break/restore shield for testing shield drops
            if not self.player.isFreePlay then
                self.player.hasShield = not self.player.hasShield
            end
        end
    end

    self.background:update(dt)
    self.player:update(dt)
    self.boss:update(dt)

    -- always-on auto-fire straight ahead (1..5 streams)
    self.fireTimer = self.fireTimer + dt
    while self.fireTimer >= PLAYER_FIRE_INTERVAL do
        self.fireTimer = self.fireTimer - PLAYER_FIRE_INTERVAL
        local newShots = self.player:createShots()
        for _, s in ipairs(newShots) do
            table.insert(self.shots, s)
        end
    end

    -- update player shots and check collisions against boss parts
    for i = #self.shots, 1, -1 do
        local shot = self.shots[i]
        shot:update(dt)

        local hit, damaged, justDisabledPart = self.boss:handleShot(shot)
        if hit then
            table.insert(self.sparks, {
                x = shot.x + shot.width / 2,
                y = shot.y,
                timer = 0.08,
                glancing = not damaged
            })
            shot.remove = true

            if justDisabledPart then
                self:onPartDisabled(justDisabledPart)
            end
        end

        if shot.remove then
            table.remove(self.shots, i)
        end
    end

    -- update active pickup (max 1 on screen at a time)
    if self.activePickup then
        self.activePickup:update(dt)
        if self.activePickup:collidesPlayer(self.player) then
            if self.activePickup.kind == 'firepower' then
                self.player:upgradeFirepower()
            else
                self.player:grantShield()
            end
            self.activePickup = nil
        elseif self.activePickup.remove then
            self.activePickup = nil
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

    if self.activePickup then
        self.activePickup:render()
    end

    -- brief impact sparks (orange on damage, muted gray-blue on glancing non-damageable hit)
    for _, spark in ipairs(self.sparks) do
        if spark.glancing then
            love.graphics.setColor(0.7, 0.78, 0.88, 0.8)
            love.graphics.circle('fill', spark.x, spark.y, 4)
        else
            love.graphics.setColor(1, 0.88, 0.35, 1)
            love.graphics.circle('fill', spark.x, spark.y, 6)
            love.graphics.setColor(1, 0.45, 0.12, 1)
            love.graphics.circle('line', spark.x, spark.y, 8)
        end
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

        local disabled, total = self.boss:getDisabledCount()
        love.graphics.setColor(0, 0, 0, 0.72)
        love.graphics.rectangle('fill', 12, 12, 345, 195, 8, 8)
        love.graphics.setFont(gFonts['body'])
        love.graphics.setColor(0.35, 1, 0.5, 1)
        love.graphics.print(
            string.format(
                'DEBUG [F1]  |  FPS: %d\n' ..
                'Battle: %d (keys 1/2/3)\n' ..
                'Parts Disabled: %d/%d (total %d)\n' ..
                'Fire Rate Mult: %.2fx\n' ..
                'Shot Level: %d/5  |  Shield: %s (B)\n' ..
                'Boss Contact: %s',
                love.timer.getFPS(),
                self.boss.battleStage,
                disabled, total, self.totalPartsDisabled,
                self.boss.fireRateMultiplier,
                self.player.shotLevel,
                self.player.hasShield and 'ON' or 'off',
                self.playerTouchingBoss and 'YES' or 'no'
            ),
            22, 20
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
            love.graphics.printf('PAUSED', 0, 175, VIRTUAL_WIDTH, 'center')
            self.pauseMenu:render()
        end
        love.graphics.setColor(1, 1, 1, 1)
    end
end
