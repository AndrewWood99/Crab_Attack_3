--[[
    Crab Attack 3

    -- PlayState Class --

    Stage 6: powered by MusicManager (all 8 stages, alternating loops, hidden
    end-of-track transitions, Pause/Death slowdown & loop-synced 3-2-1-GO!),
    Timeline (music-locked cutscene cues), DialogueBox, and F1 Cue-Tapper.
]]

PlayState = Class{__includes = BaseState}

function PlayState:enter(params)
    self.background = (params and params.background) or Background()
    self.difficulty = gSettings:getDifficulty()
    self.diffConfig = gSettings:getDifficultyConfig()

    self.player = Player(self.diffConfig)
    self.boss = Boss(self.diffConfig)
    self.dialogue = DialogueBox()
    self.timeline = nil

    self.extraLives = self.diffConfig.extraLives
    -- 'playing', 'cutscene', 'dying', 'game_over', 'continuing', 'resuming_pause'
    self.phase = 'playing'

    self.shots = {}
    self.fireTimer = 0
    self.sparks = {}

    -- pickup & progression tracking
    self.totalPartsDisabled = 0
    self.battle3PartsDestroyed = 0
    self.shieldDropsThisStage = 0
    self.activePickup = nil

    -- Battle 2 sub-phase flags (3/5 -> pt4, 4/5 -> 1 final loop of pt4)
    self.battle2Pt4Armed = false
    self.battle2FinalLoopArmed = false

    -- death & resume timers
    self.deathTimer = 0
    self.resumeTimer = 0
    self.beatDuration = 60 / BATTLE_BPM
    self.goBannerTimer = 0

    -- F1 debug + choreography cue-tapper
    self.debugMode = false
    self.playerTouchingBoss = false
    self.tappedCues = {}

    self.paused = false
    self.inVolumeMenu = false

    self:buildMenus()
    self:startBattleStage(1)
end

function PlayState:exit()
    gMusic:stopAll()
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

-- Single source of truth for starting any battle on its exact musical downbeat:
-- keeps boss centered & holds ALL gameplay mechanics until MusicManager fires onDownbeat (Beat 2).
function PlayState:beginBattleOnDownbeat(tracks)
    self.phase = 'battle_intro_beat'
    gMusic:playAlternating(tracks, function()
        if self.phase == 'battle_intro_beat' then
            self.phase = 'playing'
            if gLogger then
                gLogger:log('STAGE', string.format('battle gameplay started on downbeat (%s @ %.3fs)', tracks[1], gMusic:getTime()))
            end
        end
    end)
end

function PlayState:startBattleStage(battleNum)
    self.boss:setBattleStage(battleNum)
    self.boss:centerImmediately()
    self.shieldDropsThisStage = 0
    self.battle2Pt4Armed = false
    self.battle2FinalLoopArmed = false
    self.dialogue:clear()
    self.timeline = nil

    if gLogger then
        gLogger:log('STAGE', 'startBattleStage ' .. tostring(battleNum))
    end

    if battleNum == 1 then
        -- Stage 3: First Crab Battle (pt1 <-> pt2 alternating loop; gameplay starts on Beat 2)
        self:beginBattleOnDownbeat({ 'battle1_pt1', 'battle1_pt2' })
    elseif battleNum == 2 then
        -- Stage 5: Second Crab Battle (pt0 brief cutscene -> pt2 <-> pt3 on Beat 2 -> pt4)
        self.phase = 'cutscene'
        self.timeline = Timeline({
            { beat = 2,  speaker = 'Crab',   text = 'Still flying? Let\'s see how you handle my full arsenal!', duration = 3.6 },
            { beat = 16, speaker = 'Player', text = 'Bring it on!', duration = 2.8 }
        })
        gMusic:playOnce('battle2_pt0', function()
            self.timeline = nil
            self.dialogue:clear()
            self:beginBattleOnDownbeat({ 'battle2_pt2', 'battle2_pt3' })
        end)
    elseif battleNum == 3 then
        -- Stage 7: Third Crab Battle (pt1 <-> pt2 alternating loop; gameplay starts on Beat 2)
        self:beginBattleOnDownbeat({ 'battle3_pt1', 'battle3_pt2' })
    end
end

function PlayState:beginPause()
    -- remember whether we paused from gameplay or a cutscene (keep previous phase if re-pausing mid-resume)
    if self.phase ~= 'resuming_pause' then
        self.prePausePhase = (self.phase == 'battle_intro_beat') and 'playing' or self.phase
        self.pausedTrackPos = gMusic:getTime()
    end
    self.paused = true
    self.inVolumeMenu = false
    self.goBannerTimer = 0 -- clear any lingering GO! banner immediately
    if gLogger then
        gLogger:log('PAUSE', string.format(
            'beginPause (from=%s, track=%s, pos=%.2fs, queued=%s)',
            tostring(self.prePausePhase), gMusic:getCurrentTrack(),
            self.pausedTrackPos or 0, tostring(gMusic:hasQueuedTransition())
        ))
    end
    gMusic:startSlowdown(DEATH_SLOWDOWN_DURATION)
end

function PlayState:beginPauseResume()
    self.paused = false
    self.inVolumeMenu = false
    self.goBannerTimer = 0
    self.phase = 'resuming_pause'
    self.resumeTimer = 0

    local resumePhase = self.prePausePhase or 'playing'
    if gLogger then
        gLogger:log('PAUSE', 'beginPauseResume -> ' .. tostring(resumePhase))
    end
    if resumePhase == 'cutscene' then
        -- Pure cutscenes: smoothly spin up right into the exact paused moment with NO 3-2-1-GO!
        gMusic:startCutsceneResume(self.pausedTrackPos or 0, CONTINUE_SPINUP_DURATION, function()
            self.phase = 'cutscene'
            if gLogger then gLogger:log('PAUSE', 'resumed cutscene at exact paused moment') end
        end, false)
    elseif gMusic:isLoopingTrack() then
        -- Looping battle tracks: tail spin-up -> 3-2-1-GO! on Beat 2 downbeat
        gMusic:startTailSpinup(CONTINUE_SPINUP_DURATION, function()
            self.goBannerTimer = self.beatDuration
            self.phase = 'playing'
            if gLogger then gLogger:log('PAUSE', 'resumed playing on GO!') end
        end)
    else
        -- Playable non-looping stages (e.g. Final Blow, Missile Swarm):
        -- resume at exact paused position with 3-2-1-GO! (never jump to the end of the track)
        gMusic:startCutsceneResume(self.pausedTrackPos or 0, CONTINUE_SPINUP_DURATION, function()
            self.goBannerTimer = self.beatDuration
            self.phase = 'playing'
            if gLogger then gLogger:log('PAUSE', 'resumed non-looping playable stage on GO!') end
        end, true)
    end
end

function PlayState:beginContinue()
    self.extraLives = math.max(0, self.extraLives - 1)
    self.phase = 'continuing'
    self.resumeTimer = 0
    self.goBannerTimer = 0
    self.player:beginContinueRespawn()

    -- fade away any on-screen shield pickup if the player respawns with a shield
    if self.activePickup and self.activePickup.kind == 'shield' and self.player.hasShield then
        self.activePickup:startFadeOut()
    end

    local onGo = function()
        self.goBannerTimer = self.beatDuration
        self.player.invulnTimer = CONTINUE_GO_IFRAMES
        self.phase = 'playing'
    end

    if gMusic:isLoopingTrack() then
        gMusic:startTailSpinup(CONTINUE_SPINUP_DURATION, onGo)
    else
        gMusic:startCutsceneResume(gMusic:getTime(), CONTINUE_SPINUP_DURATION, onGo, true)
    end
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

    -- Spawn pickup if none is currently on screen
    if self.activePickup == nil then
        local cx, cy = part:getCenter(self.boss.x, self.boss.y, self.boss.scale)
        local targetShotLevel = self:getTargetShotLevel()

        if self.player.shotLevel < targetShotLevel then
            self.activePickup = Pickup(cx, cy, 'firepower')
        elseif self:canDropShield() then
            self.activePickup = Pickup(cx, cy, 'shield')
            self.shieldDropsThisStage = self.shieldDropsThisStage + 1
        end
    end

    -- Battle 2 music escalation thresholds:
    -- 3/5 -> secretly lock remaining parts from taking damage until pt4 starts!
    -- 4/5 (once on pt4) -> 1 final loop of pt4 with Crab's climax dialogue
    if self.boss.battleStage == 2 then
        local disabled = self.boss:getDisabledCount()
        if disabled >= 3 and not self.battle2Pt4Armed then
            self.battle2Pt4Armed = true
            self.boss.secretDamageLock = true
            gMusic:queueTransition(function()
                self.boss.secretDamageLock = false
                gMusic:playLoop('battle2_pt4')
            end)
        elseif disabled >= 4 and gMusic:getCurrentTrack() == 'battle2_pt4' and not self.battle2FinalLoopArmed then
            self:armBattle2FinalLoop()
        end
    end
end

function PlayState:armBattle2FinalLoop()
    self.battle2FinalLoopArmed = true
    gMusic:queueFinalLoop(
        function()
            self.dialogue:show('Crab', 'That\'s it! I\'m putting an end to this!!!', 5.0)
        end,
        function()
            -- Stage 6 cutscene arrives in Stage 10; for now seamlessly advance to Battle 3
            self:startBattleStage(3)
        end
    )
end

function PlayState:onHiddenStageThreshold()
    if gMusic:hasQueuedTransition() then return end

    if self.boss.battleStage == 1 then
        -- Wait invisibly until current pt1/pt2 finishes, then complete final part & move to Battle 2
        gMusic:queueTransition(function()
            local finalPart = self.boss:finishPendingFinalPart()
            if finalPart then
                self:onPartDisabled(finalPart)
            end
            self:startBattleStage(2)
        end)
    elseif self.boss.battleStage == 3 then
        -- Wait invisibly until current pt1/pt2 finishes, then break final part & play Final Blow
        gMusic:queueTransition(function()
            local finalPart = self.boss:finishPendingFinalPart()
            if finalPart then
                self:onPartDisabled(finalPart)
            end
            self.dialogue:show('Crab', 'Nooo! This can\'t be!!!', 4.5)
            gMusic:playOnce('final_blow', function()
                gStateMachine:change('title', { background = self.background })
            end)
        end)
    end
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
    if gLogger then
        gLogger:log('DEATH', string.format(
            'player died (track=%s, pos=%.2fs, queued=%s)',
            gMusic:getCurrentTrack(), gMusic:getTime(), tostring(gMusic:hasQueuedTransition())
        ))
    end
    gMusic:startSlowdown(DEATH_SLOWDOWN_DURATION)
end

-- keeps the world alive (background, boss sway, in-flight shots, sparks, pickups)
-- across playing, dying, game_over, and continuing phases
function PlayState:updateWorld(dt, allowPickupCollect)
    self.background:update(dt)
    self.boss:update(dt)
    self.dialogue:update(dt)

    -- update in-flight player shots (still resolve impacts if already fired)
    for i = #self.shots, 1, -1 do
        local shot = self.shots[i]
        shot:update(dt)

        local hit, damaged, justDisabledPart, stageEndReady = self.boss:handleShot(shot)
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
            if stageEndReady and self.phase == 'playing' and not self.player.dead then
                self:onHiddenStageThreshold()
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
    if self.deathTimer >= DEATH_SLOWDOWN_DURATION + DEATH_POST_MUSIC_DELAY then
        self.phase = 'game_over'
        self:rebuildGameOverMenu()
    end
end

function PlayState:update(dt)
    if love.keyboard.wasPressed('f1') then
        self.debugMode = not self.debugMode
    end

    -- F1 choreography cue-tapper works in any phase so Andrew can tap beats anytime
    if self.debugMode and love.keyboard.wasPressed('c') then
        local entry = string.format(
            '%s | %.2fs | beat %d',
            gMusic:getCurrentTrack(),
            gMusic:getTime(),
            gMusic:getBeat()
        )
        table.insert(self.tappedCues, entry)
        if #self.tappedCues > 5 then
            table.remove(self.tappedCues, 1)
        end
        print('[CUE] ' .. entry)
    end

    if self.phase == 'game_over' then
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
                self:beginPauseResume()
                return
            end
            self.pauseMenu:update(dt)
        end
        return
    end

    if (self.phase == 'playing' or self.phase == 'cutscene' or self.phase == 'resuming_pause' or self.phase == 'battle_intro_beat')
        and (love.keyboard.wasPressed('escape') or love.keyboard.wasPressed('p')) then
        self:beginPause()
        return
    end

    if self.phase == 'battle_intro_beat' then
        -- Hold ALL battle mechanics (no boss sway, no attacks, no shooting, no player movement)
        -- until MusicManager fires the exact Beat-2 downbeat callback!
        self.background:update(dt)
        self.boss:update(dt, false)
        return
    elseif self.phase == 'dying' then
        self:updateDying(dt)
        return
    elseif self.phase == 'continuing' then
        self.resumeTimer = self.resumeTimer + dt
        self:updateWorld(dt, false)
        self.player:updateTimers(dt)
        self.player:setContinueRiseProgress(self.resumeTimer / CONTINUE_SPINUP_DURATION)
        return
    elseif self.phase == 'resuming_pause' then
        -- world stays completely frozen until MusicManager fires GO!
        return
    elseif self.phase == 'cutscene' then
        if self.goBannerTimer > 0 then
            self.goBannerTimer = math.max(0, self.goBannerTimer - dt)
        end
        self.background:update(dt)
        self.boss:update(dt, false)
        self.dialogue:update(dt)
        if self.timeline then
            self.timeline:update(gMusic:getTime(), function(cue)
                if cue.text then
                    self.dialogue:show(cue.speaker, cue.text, cue.duration)
                end
            end)
        end
        return
    end

    -- F1 debug shortcuts for testing Battle 1/2/3, shield, hits, dialogue, and sync
    if self.debugMode then
        if love.keyboard.wasPressed('1') then
            self:startBattleStage(1)
            return
        elseif love.keyboard.wasPressed('2') then
            self:startBattleStage(2)
            return
        elseif love.keyboard.wasPressed('3') then
            self:startBattleStage(3)
            return
        elseif love.keyboard.wasPressed('b') then
            if not self.player.permanentShield then
                self.player.hasShield = not self.player.hasShield
            end
        elseif love.keyboard.wasPressed('h') then
            self:handlePlayerHit()
            if self.phase ~= 'playing' then return end
        elseif love.keyboard.wasPressed('t') then
            self.dialogue:show('Crab', 'Test dialogue synced to the Show-Coordinator Timeline!', 3.0)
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

    local forceShipVisible = self.paused or (self.phase == 'resuming_pause')
    self.player:render(forceShipVisible)
    self.dialogue:render()

    -- Beat-synced countdown (3, 2, 1) or GO! banner
    local bannerText = gMusic:getCountdownLabel() or (self.goBannerTimer > 0 and 'GO!' or nil)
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

    -- F1 debug hitbox, live music clock & cue-tapper overlay (zero HUD when off)
    if self.debugMode then
        self.boss:renderDebug()
        for _, shot in ipairs(self.shots) do
            shot:renderDebug()
        end
        self.player:renderDebug(self.playerTouchingBoss)

        local disabled, total = self.boss:getDisabledCount()
        local boxH = 265 + (#self.tappedCues > 0 and (18 + #self.tappedCues * 20) or 0)
        love.graphics.setColor(0, 0, 0, 0.74)
        love.graphics.rectangle('fill', 12, 12, 480, boxH, 8, 8)
        love.graphics.setFont(gFonts['body'])
        love.graphics.setColor(0.35, 1, 0.5, 1)

        local cueLines = ''
        if #self.tappedCues > 0 then
            cueLines = '\n--- Tapped Cues ---\n' .. table.concat(self.tappedCues, '\n')
        end

        love.graphics.print(
            string.format(
                'DEBUG [F1]  |  v%s  |  FPS: %d  |  %s\n' ..
                'Track: %s (%.2fs / Beat %d)\n' ..
                'Battle: %d (1/2/3)  |  Parts: %d/%d (tot %d)\n' ..
                'HP: %d/%d  |  Lives: %d  |  Shield: %s (B)\n' ..
                'Shot Lvl: %d/%d  |  Rate: %.2fx  |  Queued: %s\n' ..
                'Keys: H=hit  T=dialogue  C=tap cue  [/]=sync (%+.2f)\n' ..
                'Phase: %s%s',
                BUILD_VERSION,
                love.timer.getFPS(),
                self.difficulty,
                gMusic:getCurrentTrack(),
                gMusic:getTime(),
                gMusic:getBeat(),
                self.boss.battleStage,
                disabled, total, self.totalPartsDisabled,
                self.player.hp, self.player.maxHp,
                self.extraLives,
                self.player.hasShield and 'ON' or 'off',
                self.player.shotLevel,
                self:getTargetShotLevel(),
                self.boss.fireRateMultiplier,
                gMusic:hasQueuedTransition() and 'YES' or 'no',
                RESUME_SYNC_OFFSET,
                self.phase,
                cueLines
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
