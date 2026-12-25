--[[
    Crab Attack 3

    -- PlayState Class --

    Stage 5: all 5 difficulty rules, player health & shield damage, boss contact
    damage, death drift + smeared music slowdown, live-world Game Over menu,
    Pause slowdown + frozen-world resume, and loop-boundary beat-synced
    reverse-spinup (3, 2, 1, GO!).
]]

PlayState = Class{__includes = BaseState}

function PlayState:enter(params)
    self.background = (params and params.background) or Background()
    self.difficulty = gSettings:getDifficulty()
    self.diffConfig = gSettings:getDifficultyConfig()

    self.player = Player(self.diffConfig)
    self.boss = Boss(self.diffConfig)

    self.extraLives = self.diffConfig.extraLives
    -- 'playing', 'dying', 'game_over', 'continuing', 'resuming_pause'
    self.phase = 'playing'

    self.shots = {}
    self.fireTimer = 0
    self.sparks = {}

    -- pickup & progression tracking
    self.totalPartsDisabled = 0
    self.battle3PartsDestroyed = 0
    self.shieldDropsThisStage = 0
    self.activePickup = nil

    -- audio slowdown / spin-up & loop-synced 3-2-1-GO! state
    self.deathTimer = 0
    self.pauseSlowdownTimer = 0
    self.pauseMusicSlowing = false
    self.resumeTimer = 0
    self.resumeSubphase = nil -- 'spinup', 'countdown'
    self.lastMusicPos = 0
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
                self:beginPauseResume()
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

function PlayState:beginPause()
    self.paused = true
    self.inVolumeMenu = false
    self.pauseSlowdownTimer = 0
    local music = gSounds['battle_music']
    self.pauseMusicSlowing = (music ~= nil and music:isPlaying())
end

function PlayState:updatePauseSlowdown(dt)
    if not self.pauseMusicSlowing then return end

    self.pauseSlowdownTimer = self.pauseSlowdownTimer + dt
    local t = math.min(1, self.pauseSlowdownTimer / DEATH_SLOWDOWN_DURATION)
    local music = gSounds['battle_music']
    if music and music:isPlaying() then
        local pitch = 1.0 + (DEATH_MIN_PITCH - 1.0) * t
        music:setPitch(math.max(DEATH_MIN_PITCH, pitch))
        local volMult = t > 0.75 and (1 - (t - 0.75) / 0.25) or 1.0
        music:setVolume(gSettings:getMusicVolume() * math.max(0, volMult))

        if t >= 1 then
            music:stop()
            music:setPitch(1.0)
            music:setVolume(gSettings:getMusicVolume())
            self.pauseMusicSlowing = false
        end
    else
        self.pauseMusicSlowing = false
    end
end

--[[
    Starts the reverse music spin-up from the tail of the looping battle track
    so 100% speed is reached cleanly just before 3 beats remain, then:
      remaining <= 3*beatDur -> '3'
      remaining <= 2*beatDur -> '2'
      remaining <= 1*beatDur -> '1'
      loop wrap (pos = 0.0)  -> 'GO!'
]]
function PlayState:startLoopSyncedSpinup()
    self.resumeTimer = 0
    self.resumeSubphase = 'spinup'
    self.countdownLabel = nil
    self.goBannerTimer = 0

    local music = gSounds['battle_music']
    if music then
        local dur = music:getDuration() or 9.6
        local beatDur = self.beatDuration
        -- average pitch during linear spin-up from DEATH_MIN_PITCH to 1.0
        local spinupAudioAdvance = CONTINUE_SPINUP_DURATION * ((DEATH_MIN_PITCH + 1.0) / 2)
        -- 0.5-beat cushion before '3' ensures 100% speed is locked before '3' appears,
        -- so '3', '2', '1' each last an exact single beat
        local startPos = (dur - 3.5 * beatDur - spinupAudioAdvance) % dur

        music:stop()
        music:setPitch(DEATH_MIN_PITCH)
        music:setVolume(gSettings:getMusicVolume())
        music:play()
        music:seek(startPos)
        self.lastMusicPos = startPos
        self.resumeWrapped = false
    end
end

function PlayState:beginPauseResume()
    self.paused = false
    self.inVolumeMenu = false
    self.pauseMusicSlowing = false
    self.phase = 'resuming_pause'
    self:startLoopSyncedSpinup()
end

function PlayState:beginContinue()
    self.extraLives = math.max(0, self.extraLives - 1)
    self.phase = 'continuing'
    self.player:beginContinueRespawn()

    -- fade away any on-screen shield pickup if the player respawns with a shield
    if self.activePickup and self.activePickup.kind == 'shield' and self.player.hasShield then
        self.activePickup:startFadeOut()
    end

    self:startLoopSyncedSpinup()
end

-- Exact Firepower upgrade target level from docs/DESIGN.md:
-- 1 (start), 2 (after 2nd disabled), 3 (after 4th), 4 (after 6th), 5 (after 1st destroyed in Battle 3)
function PlayState:getTargetShotLevel()
    if self.battle3PartsDestroyed >= 1 then
        return 5
    elseif self.totalPartsDisabled >= 6 then
        return 4
    elseif self.totalPartsDisabled >= 4 then
        return 3
    elseif self.totalPartsDisabled >= 2 then
        return 2
    end
    return 1
end

function PlayState:canDropShield()
    if self.player.hasShield then return false end
    local maxDrops = self.diffConfig.maxShieldDropsPerStage or 0
    return self.shieldDropsThisStage < maxDrops
end

function PlayState:onPartDisabled(part)
    self.totalPartsDisabled = self.totalPartsDisabled + 1
    if self.boss.battleStage == 3 then
        self.battle3PartsDestroyed = self.battle3PartsDestroyed + 1
    end

    -- max 1 pickup on screen at a time
    if self.activePickup ~= nil then
        return
    end

    local cx, cy = part:getCenter(self.boss.x, self.boss.y, self.boss.scale)
    local targetShotLevel = self:getTargetShotLevel()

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

    if self.deathTimer >= DEATH_SLOWDOWN_DURATION + DEATH_POST_MUSIC_DELAY then
        self.phase = 'game_over'
        self:rebuildGameOverMenu()
    end
end

-- shared loop-synced spin-up & 3-2-1-GO! for both Continue and Pause Resume
function PlayState:updateResumeSpinup(dt, isContinue)
    if isContinue then
        -- Continue: world keeps moving and blinking ship rises in from bottom center
        self:updateWorld(dt, false)
        self.player:updateTimers(dt)
        self.player:setContinueRiseProgress(self.resumeTimer / CONTINUE_SPINUP_DURATION)
    end
    -- Pause Resume: world stays completely frozen until GO!

    self.resumeTimer = self.resumeTimer + dt
    local music = gSounds['battle_music']

    if self.resumeSubphase == 'spinup' then
        local t = math.min(1, self.resumeTimer / CONTINUE_SPINUP_DURATION)
        if music then
            local pitch = DEATH_MIN_PITCH + (1.0 - DEATH_MIN_PITCH) * t
            music:setPitch(pitch)
            local volMult = math.min(1, t / 0.25)
            music:setVolume(gSettings:getMusicVolume() * volMult)
            self.lastMusicPos = music:tell()
        end
        self.countdownLabel = nil

        if t >= 1 then
            if music then
                music:setPitch(1.0)
                music:setVolume(gSettings:getMusicVolume())
                self.lastMusicPos = music:tell()
            end
            self.resumeSubphase = 'countdown'
            self.countdownLabel = nil -- wait for exact 3-beat mark before showing '3'
        end
        return
    end

    -- At 100% speed on the final 3 beats of the track:
    -- remaining <= 3*beat -> '3', <= 2*beat -> '2', <= 1*beat -> '1', <= 0 (wrap) -> 'GO!'
    if music then
        music:setPitch(1.0)
        music:setVolume(gSettings:getMusicVolume())
        local dur = music:getDuration() or 9.6
        local pos = music:tell()
        if pos < self.lastMusicPos - 1.0 then
            self.resumeWrapped = true
        end
        self.lastMusicPos = pos

        -- signed time remaining until the (optionally nudged) loop downbeat
        local remaining
        if self.resumeWrapped then
            remaining = -pos + RESUME_SYNC_OFFSET
        else
            remaining = (dur - pos) + RESUME_SYNC_OFFSET
        end

        if remaining <= 0 then
            self.countdownLabel = nil
            self.goBannerTimer = self.beatDuration -- disappears 1 beat later
            if isContinue then
                self.player.invulnTimer = CONTINUE_GO_IFRAMES
            end
            self.phase = 'playing'
        elseif remaining <= self.beatDuration then
            self.countdownLabel = '1'
        elseif remaining <= self.beatDuration * 2 then
            self.countdownLabel = '2'
        elseif remaining <= self.beatDuration * 3 then
            self.countdownLabel = '3'
        else
            self.countdownLabel = nil
        end
    else
        -- fallback if audio unavailable
        local elapsed = self.resumeTimer - CONTINUE_SPINUP_DURATION
        local step = math.floor(elapsed / self.beatDuration)
        if step == 0 then
            self.countdownLabel = '3'
        elseif step == 1 then
            self.countdownLabel = '2'
        elseif step == 2 then
            self.countdownLabel = '1'
        else
            self.countdownLabel = nil
            self.goBannerTimer = self.beatDuration
            if isContinue then
                self.player.invulnTimer = CONTINUE_GO_IFRAMES
            end
            self.phase = 'playing'
        end
    end
end

function PlayState:update(dt)
    if love.keyboard.wasPressed('f1') then
        self.debugMode = not self.debugMode
    end

    if self.phase == 'game_over' then
        self:updateWorld(dt, false)
        self.player:updateDeadDrift(dt)
        self.gameOverMenu:update(dt)
        return
    end

    if self.paused then
        -- world stays frozen while paused, but music finishes its smeared slowdown
        self:updatePauseSlowdown(dt)
        if self.inVolumeMenu then
            self.volumePanel:update(dt)
        else
            if love.keyboard.wasPressed('escape') or love.keyboard.wasPressed('p') then
                self:beginPauseResume()
                return
            end
            self.pauseMenu:update(dt)
        end
        return
    end

    if self.phase == 'playing' and (love.keyboard.wasPressed('escape') or love.keyboard.wasPressed('p')) then
        self:beginPause()
        return
    end

    if self.phase == 'dying' then
        self:updateDying(dt)
        return
    elseif self.phase == 'continuing' then
        self:updateResumeSpinup(dt, true)
        return
    elseif self.phase == 'resuming_pause' then
        self:updateResumeSpinup(dt, false)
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
        elseif love.keyboard.wasPressed('[') then
            RESUME_SYNC_OFFSET = RESUME_SYNC_OFFSET - 0.05
        elseif love.keyboard.wasPressed(']') then
            RESUME_SYNC_OFFSET = RESUME_SYNC_OFFSET + 0.05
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

    -- Beat-synced countdown (3, 2, 1) or GO! banner (for both Continue and Pause Resume)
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
        love.graphics.rectangle('fill', 12, 12, 395, 240, 8, 8)
        love.graphics.setFont(gFonts['body'])
        love.graphics.setColor(0.35, 1, 0.5, 1)
        love.graphics.print(
            string.format(
                'DEBUG [F1]  |  FPS: %d  |  %s\n' ..
                'Battle: %d (1/2/3)  |  Parts: %d/%d (tot %d)\n' ..
                'HP: %d/%d  |  Lives: %d  |  Shield: %s (B)\n' ..
                'Shot Lvl: %d/%d (target)  |  Rate: %.2fx\n' ..
                'Sync Offset: %+.2fs (keys [ / ])\n' ..
                'Press H to test hit/death  |  Phase: %s',
                love.timer.getFPS(),
                self.difficulty,
                self.boss.battleStage,
                disabled, total, self.totalPartsDisabled,
                self.player.hp, self.player.maxHp,
                self.extraLives,
                self.player.hasShield and 'ON' or 'off',
                self.player.shotLevel,
                self:getTargetShotLevel(),
                self.boss.fireRateMultiplier,
                RESUME_SYNC_OFFSET,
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
