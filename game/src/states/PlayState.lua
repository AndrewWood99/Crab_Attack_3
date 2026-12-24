--[[
    Crab Attack 3

    -- PlayState Class --

    Stage 5: all 5 difficulty rules, player health & shield damage, boss contact
    damage, death drift + smeared music slowdown, live-world Game Over menu with
    lives counter (Continue? X2 / Retry / Main Menu), and beat-synced reverse-spinup
    Continue respawn (4 full-speed beats -> 3, 2, 1, GO!).
]]

PlayState = Class{__includes = BaseState}

function PlayState:enter(params)
    self.background = (params and params.background) or Background()
    self.difficulty = gSettings:getDifficulty()
    self.diffConfig = gSettings:getDifficultyConfig()

    self.player = Player(self.diffConfig)
    self.boss = Boss(self.diffConfig)

    self.extraLives = self.diffConfig.extraLives
    self.phase = 'playing' -- 'playing', 'dying', 'game_over', 'continuing'

    self.shots = {}
    self.fireTimer = 0
    self.sparks = {}

    -- pickup & progression tracking (stage-independent total disabled count)
    self.totalPartsDisabled = 0
    self.shieldDropsThisStage = 0
    self.activePickup = nil

    -- death & Continue state
    self.deathTimer = 0
    self.deathMusicPos = 0
    self.continueTimer = 0
    self.continueSubphase = nil -- 'spinup', 'pre_beats', 'countdown'
    self.lastMusicBeat = nil
    self.fullSpeedBeatsCounted = 0
    self.countdownBeatsCounted = 0
    self.beatDuration = 60 / BATTLE_BPM
    self.countdownLabel = nil
    self.goBannerTimer = 0

    self.debugMode = false
    self.playerTouchingBoss = false

    self.paused = false
    self.inVolumeMenu = false

    self:buildMenus()
    self:startBattleMusic()
end

function PlayState:exit()
    if gSounds['battle_music'] then
        gSounds['battle_music']:stop()
        gSounds['battle_music']:setPitch(1.0)
        gSettings:applyAudio()
    end
end

function PlayState:startBattleMusic()
    local music = gSounds['battle_music']
    if music then
        music:stop()
        music:setPitch(1.0)
        music:setVolume(gSettings:getMusicVolume())
        music:play()
    end
end

function PlayState:buildMenus()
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
                self:setPaused(false)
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

    self:rebuildGameOverMenu()
end

function PlayState:rebuildGameOverMenu()
    self.gameOverMenu = MenuUI({
        {
            label = function()
                return 'Continue?  X' .. self.extraLives
            end,
            disabled = (self.extraLives <= 0),
            onSelect = function()
                if self.extraLives > 0 then
                    self:beginContinue()
                end
            end
        },
        {
            label = 'Retry',
            onSelect = function()
                -- fresh run from start of game (Stage 2 once cutscenes arrive in Stage 10)
                gStateMachine:change('play', { background = self.background })
            end
        },
        {
            label = 'Main Menu',
            onSelect = function()
                gStateMachine:change('title', { background = self.background })
            end
        }
    }, {
        startY = 300,
        spacing = 72,
        itemWidth = 460,
        itemHeight = 56,
        font = gFonts['medium']
    })
end

function PlayState:setPaused(paused)
    self.paused = paused
    self.inVolumeMenu = false
    local music = gSounds['battle_music']
    if music then
        if paused then
            music:pause()
        elseif self.phase == 'playing' or self.phase == 'dying' or self.phase == 'continuing' then
            music:play()
        end
    end
end

function PlayState:canDropShield()
    if self.player.hasShield then return false end
    local maxDrops = self.diffConfig.maxShieldDropsPerStage or 0
    return self.shieldDropsThisStage < maxDrops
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

function PlayState:handlePlayerHit()
    local result = self.player:takeHit()
    if result == 'killed' then
        self:beginDeathSequence()
    end
end

function PlayState:beginDeathSequence()
    self.phase = 'dying'
    self.deathTimer = 0
    self.goBannerTimer = 0
    local music = gSounds['battle_music']
    self.deathMusicPos = music and music:tell() or 0
end

function PlayState:beginContinue()
    self.extraLives = math.max(0, self.extraLives - 1)
    self.phase = 'continuing'
    self.continueTimer = 0
    self.continueSubphase = 'spinup'
    self.lastMusicBeat = nil
    self.fullSpeedBeatsCounted = 0
    self.countdownBeatsCounted = 0
    self.countdownLabel = nil
    self.goBannerTimer = 0

    self.player:beginContinueRespawn()

    -- fade away any on-screen shield pickup if the player respawns with a shield
    if self.activePickup and self.activePickup.kind == 'shield' and self.player.hasShield then
        self.activePickup:startFadeOut()
    end

    -- seek battle music before the nearest beat to deathMusicPos so reverse spin-up
    -- plus 4 full-speed beats + 4-beat countdown (3, 2, 1, GO!) lands on-beat
    local music = gSounds['battle_music']
    if music then
        local dur = music:getDuration()
        local beatDur = self.beatDuration
        local nearestBeat = math.floor(self.deathMusicPos / beatDur + 0.5) * beatDur
        local totalFullSpeedBeats = CONTINUE_PRE_COUNTDOWN_BEATS + 4
        local spinupAudioAdvance = CONTINUE_SPINUP_DURATION * ((DEATH_MIN_PITCH + 1.0) / 2)
        local startPos = nearestBeat - totalFullSpeedBeats * beatDur - spinupAudioAdvance
        if dur and dur > 0 then
            startPos = startPos % dur
        else
            startPos = math.max(0, startPos)
        end

        music:stop()
        music:seek(startPos)
        music:setPitch(DEATH_MIN_PITCH)
        music:setVolume(gSettings:getMusicVolume())
        music:play()
    end
end

-- keeps the world alive (background, boss sway, in-flight shots, sparks, pickups)
-- across playing, dying, game_over, and continuing phases
function PlayState:updateWorld(dt, allowPickupCollect)
    self.background:update(dt)
    self.boss:update(dt)

    -- update in-flight player shots (still resolve impacts if already fired)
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

    -- update active pickup (drifts down even during dying / game over / continue)
    if self.activePickup then
        self.activePickup:update(dt)
        if allowPickupCollect and self.activePickup:collidesPlayer(self.player) then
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

    -- update brief hit sparks / explosions so they never freeze on death
    for i = #self.sparks, 1, -1 do
        self.sparks[i].timer = self.sparks[i].timer - dt
        if self.sparks[i].timer <= 0 then
            table.remove(self.sparks, i)
        end
    end
end

function PlayState:updateDying(dt)
    self:updateWorld(dt, false)
    self.player:updateDeadDrift(dt)

    self.deathTimer = self.deathTimer + dt
    local t = math.min(1, self.deathTimer / DEATH_SLOWDOWN_DURATION)

    local music = gSounds['battle_music']
    if music and music:isPlaying() then
        -- smeared pitch/speed slowdown to an unsatisfying stop
        local pitch = 1.0 + (DEATH_MIN_PITCH - 1.0) * t
        music:setPitch(math.max(DEATH_MIN_PITCH, pitch))
        local volMult = t > 0.75 and (1 - (t - 0.75) / 0.25) or 1.0
        music:setVolume(gSettings:getMusicVolume() * math.max(0, volMult))

        if t >= 1 then
            music:stop()
            music:setPitch(1.0)
            music:setVolume(gSettings:getMusicVolume())
        end
    end

    -- wait an extra DEATH_POST_MUSIC_DELAY (0.5s) after music stops before Game Over pops up
    if self.deathTimer >= DEATH_SLOWDOWN_DURATION + DEATH_POST_MUSIC_DELAY then
        self.phase = 'game_over'
        self:rebuildGameOverMenu()
    end
end

function PlayState:updateContinuing(dt)
    self:updateWorld(dt, false)
    self.player:updateTimers(dt)

    self.continueTimer = self.continueTimer + dt
    local music = gSounds['battle_music']

    -- rise ship smoothly from bottom center during spin-up
    self.player:setContinueRiseProgress(self.continueTimer / CONTINUE_SPINUP_DURATION)

    if self.continueSubphase == 'spinup' then
        local t = math.min(1, self.continueTimer / CONTINUE_SPINUP_DURATION)
        if music then
            local pitch = DEATH_MIN_PITCH + (1.0 - DEATH_MIN_PITCH) * t
            music:setPitch(pitch)
            local volMult = math.min(1, t / 0.25)
            music:setVolume(gSettings:getMusicVolume() * volMult)
        end
        self.countdownLabel = nil

        if t >= 1 then
            if music then
                music:setPitch(1.0)
                music:setVolume(gSettings:getMusicVolume())
                self.lastMusicBeat = math.floor(music:tell() / self.beatDuration)
            else
                self.lastMusicBeat = 0
            end
            self.fullSpeedBeatsCounted = 0
            self.countdownBeatsCounted = 0
            self.continueSubphase = 'pre_beats'
        end
        return
    end

    -- At 100% speed: step strictly on actual music beat crossings from music:tell()
    if music then
        music:setPitch(1.0)
        music:setVolume(gSettings:getMusicVolume())
    end

    local currentBeat = music and math.floor(music:tell() / self.beatDuration)
        or math.floor(self.continueTimer / self.beatDuration)

    if currentBeat ~= self.lastMusicBeat then
        self.lastMusicBeat = currentBeat

        if self.continueSubphase == 'pre_beats' then
            self.fullSpeedBeatsCounted = self.fullSpeedBeatsCounted + 1
            -- wait at least 4 full-speed beats before starting the 4-beat 3-2-1-GO!
            if self.fullSpeedBeatsCounted >= CONTINUE_PRE_COUNTDOWN_BEATS then
                self.continueSubphase = 'countdown'
                self.countdownBeatsCounted = 1
                self.countdownLabel = '3'
            end
        elseif self.continueSubphase == 'countdown' then
            self.countdownBeatsCounted = self.countdownBeatsCounted + 1
            if self.countdownBeatsCounted == 2 then
                self.countdownLabel = '2'
            elseif self.countdownBeatsCounted == 3 then
                self.countdownLabel = '1'
            else
                -- 4th beat: GO! Resume gameplay immediately with 1s continuing invincibility
                self.countdownLabel = nil
                self.goBannerTimer = self.beatDuration -- disappears on the 5th beat
                self.player.invulnTimer = CONTINUE_GO_IFRAMES
                self.phase = 'playing'
            end
        end
    end
end

function PlayState:update(dt)
    if love.keyboard.wasPressed('f1') then
        self.debugMode = not self.debugMode
    end

    if self.phase == 'game_over' then
        -- world stays alive behind the Game Over overlay (background, boss, shots, sparks, pickups, dead ship)
        self:updateWorld(dt, false)
        self.player:updateDeadDrift(dt)
        self.gameOverMenu:update(dt)
        return
    end

    if self.paused then
        if self.inVolumeMenu then
            self.volumePanel:update(dt)
        else
            if love.keyboard.wasPressed('escape') or love.keyboard.wasPressed('p') then
                self:setPaused(false)
                return
            end
            self.pauseMenu:update(dt)
        end
        return
    end

    if love.keyboard.wasPressed('escape') or love.keyboard.wasPressed('p') then
        self:setPaused(true)
        return
    end

    if self.phase == 'dying' then
        self:updateDying(dt)
        return
    elseif self.phase == 'continuing' then
        self:updateContinuing(dt)
        return
    end

    -- F1 debug shortcuts for testing Battle 1/2/3 rules, shield, and hits
    if self.debugMode then
        if love.keyboard.wasPressed('1') then
            self:switchBattleStage(1)
        elseif love.keyboard.wasPressed('2') then
            self:switchBattleStage(2)
        elseif love.keyboard.wasPressed('3') then
            self:switchBattleStage(3)
        elseif love.keyboard.wasPressed('b') then
            if not self.player.permanentShield then
                self.player.hasShield = not self.player.hasShield
            end
        elseif love.keyboard.wasPressed('h') then
            self:handlePlayerHit()
            if self.phase ~= 'playing' then return end
        end
    end

    if self.goBannerTimer > 0 then
        self.goBannerTimer = math.max(0, self.goBannerTimer - dt)
    end

    self.player:update(dt)

    -- always-on auto-fire straight ahead (1..5 streams)
    self.fireTimer = self.fireTimer + dt
    while self.fireTimer >= PLAYER_FIRE_INTERVAL do
        self.fireTimer = self.fireTimer - PLAYER_FIRE_INTERVAL
        local newShots = self.player:createShots()
        for _, s in ipairs(newShots) do
            table.insert(self.shots, s)
        end
    end

    self:updateWorld(dt, true)

    -- boss contact damage (no invisible ceiling)
    self.playerTouchingBoss = self.boss:collidesPlayer(self.player)
    if self.playerTouchingBoss then
        self:handlePlayerHit()
    end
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

    -- Continue beat-synced countdown (3, 2, 1) or GO! banner
    local bannerText = self.countdownLabel or (self.goBannerTimer > 0 and 'GO!' or nil)
    if bannerText then
        love.graphics.setFont(gFonts['large'])
        love.graphics.setColor(0, 0, 0, 0.55)
        love.graphics.printf(bannerText, 3, VIRTUAL_HEIGHT * 0.46 + 3, VIRTUAL_WIDTH, 'center')
        if bannerText == 'GO!' then
            love.graphics.setColor(0.35, 1, 0.5, 1)
        else
            love.graphics.setColor(1, 0.92, 0.35, 1)
        end
        love.graphics.printf(bannerText, 0, VIRTUAL_HEIGHT * 0.46, VIRTUAL_WIDTH, 'center')
        love.graphics.setColor(1, 1, 1, 1)
    end

    -- F1 debug hitbox & tuning overlay (zero HUD when off)
    if self.debugMode then
        self.boss:renderDebug()
        for _, shot in ipairs(self.shots) do
            shot:renderDebug()
        end
        self.player:renderDebug(self.playerTouchingBoss)

        local disabled, total = self.boss:getDisabledCount()
        love.graphics.setColor(0, 0, 0, 0.72)
        love.graphics.rectangle('fill', 12, 12, 370, 215, 8, 8)
        love.graphics.setFont(gFonts['body'])
        love.graphics.setColor(0.35, 1, 0.5, 1)
        love.graphics.print(
            string.format(
                'DEBUG [F1]  |  FPS: %d  |  %s\n' ..
                'Battle: %d (1/2/3)  |  Parts: %d/%d (tot %d)\n' ..
                'HP: %d/%d  |  Lives: %d  |  Shield: %s (B)\n' ..
                'Shot Lvl: %d/5  |  Rate Mult: %.2fx\n' ..
                'Press H to test hit/death  |  Phase: %s',
                love.timer.getFPS(),
                self.difficulty,
                self.boss.battleStage,
                disabled, total, self.totalPartsDisabled,
                self.player.hp, self.player.maxHp,
                self.extraLives,
                self.player.hasShield and 'ON' or 'off',
                self.player.shotLevel,
                self.boss.fireRateMultiplier,
                self.phase
            ),
            22, 20
        )
        love.graphics.setColor(1, 1, 1, 1)
    end

    -- Game Over transparent gray overlay + menu
    if self.phase == 'game_over' then
        love.graphics.setColor(0.22, 0.23, 0.26, 0.68)
        love.graphics.rectangle('fill', 0, 0, VIRTUAL_WIDTH, VIRTUAL_HEIGHT)

        love.graphics.setFont(gFonts['large'])
        love.graphics.setColor(1, 0.35, 0.3, 1)
        love.graphics.printf('GAME OVER', 0, 190, VIRTUAL_WIDTH, 'center')
        self.gameOverMenu:render()
        love.graphics.setColor(1, 1, 1, 1)
    elseif self.paused then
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
