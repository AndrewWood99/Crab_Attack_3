--[[
    Crab Attack 3

    -- DebugOverlay Class --

    Development-only F1 overlay: hitbox visualization, live music & stage
    telemetry, choreography Cue-Tapper (C), and playtest shortcuts (1/2/3/B/H/T).
    Kept separate from PlayState so gameplay code stays clean and HUD-free.
]]

DebugOverlay = Class{}

function DebugOverlay:init()
    self.enabled = false
    self.tappedCues = {}
end

-- Runs every frame regardless of phase (F1 toggle + C cue-tapper)
function DebugOverlay:handleGlobalInput()
    if love.keyboard.wasPressed('f1') then
        self.enabled = not self.enabled
    end

    if self.enabled and love.keyboard.wasPressed('c') then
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
        if gLogger then
            gLogger:log('CUE', entry)
        else
            print('[CUE] ' .. entry)
        end
    end
end

-- Runs during active 'playing' phase; returns true if a shortcut interrupted this frame
function DebugOverlay:handlePlayInput(playState)
    if not self.enabled then return false end

    if love.keyboard.wasPressed('1') then
        playState:startBattleStage(1)
        return true
    elseif love.keyboard.wasPressed('2') then
        playState:startBattleStage(2)
        return true
    elseif love.keyboard.wasPressed('3') then
        playState:startBattleStage(3)
        return true
    elseif love.keyboard.wasPressed('b') then
        if not playState.player.permanentShield then
            playState.player.hasShield = not playState.player.hasShield
        end
    elseif love.keyboard.wasPressed('h') then
        playState:handlePlayerHit()
        if playState.phase ~= 'playing' then return true end
    elseif love.keyboard.wasPressed('t') then
        playState.dialogue:show('Crab', 'Test dialogue synced to the Show-Coordinator Timeline!', 3.0)
    elseif love.keyboard.wasPressed('[') then
        RESUME_SYNC_OFFSET = RESUME_SYNC_OFFSET - 0.05
    elseif love.keyboard.wasPressed(']') then
        RESUME_SYNC_OFFSET = RESUME_SYNC_OFFSET + 0.05
    end

    return false
end

function DebugOverlay:render(playState)
    if not self.enabled then return end

    playState.boss:renderDebug()
    for _, shot in ipairs(playState.shots) do
        shot:renderDebug()
    end
    playState.player:renderDebug(playState.playerTouchingBoss)

    local disabled, total = playState.boss:getDisabledCount()
    local atk = playState.boss.attacks
    local rState = atk and atk.right.state or 'none'
    local lState = atk and atk.left.state or 'none'
    local projCount = atk and #atk.projectiles or 0
    local boxH = 290 + (#self.tappedCues > 0 and (18 + #self.tappedCues * 20) or 0)
    love.graphics.setColor(0, 0, 0, 0.74)
    love.graphics.rectangle('fill', 12, 12, 500, boxH, 8, 8)
    love.graphics.setFont(gFonts['body'])
    love.graphics.setColor(0.35, 1, 0.5, 1)

    local cueLines = ''
    if #self.tappedCues > 0 then
        cueLines = '\n--- Tapped Cues ---\n' .. table.concat(self.tappedCues, '\n')
    end

    local fireInfo = (playState.difficulty == 'Free Play')
        and ('  |  Fire [Space]: ' .. (playState.autoFireEnabled and 'ON' or 'off'))
        or ''

    love.graphics.print(
        string.format(
            'DEBUG [F1]  |  v%s  |  FPS: %d  |  %s\n' ..
            'Track: %s (%.2fs / Beat %d)\n' ..
            'Battle: %d (1/2/3)  |  Parts: %d/%d (tot %d)\n' ..
            'HP: %d/%d  |  Lives: %d  |  Shield: %s (B)\n' ..
            'Shot Lvl: %d/%d%s  |  Rate: %.2fx  |  Queued: %s\n' ..
            'Attacks: R=%s  L=%s  Proj=%d\n' ..
            'Keys: H=hit  T=dialogue  C=tap cue  [/]=sync (%+.2f)\n' ..
            'Phase: %s%s',
            BUILD_VERSION,
            love.timer.getFPS(),
            playState.difficulty,
            gMusic:getCurrentTrack(),
            gMusic:getTime(),
            gMusic:getBeat(),
            playState.boss.battleStage,
            disabled, total, playState.totalPartsDisabled,
            playState.player.hp, playState.player.maxHp,
            playState.extraLives,
            playState.player.hasShield and 'ON' or 'off',
            playState.player.shotLevel,
            playState:getTargetShotLevel(),
            fireInfo,
            playState.boss.fireRateMultiplier,
            gMusic:hasQueuedTransition() and 'YES' or 'no',
            rState, lState, projCount,
            RESUME_SYNC_OFFSET,
            playState.phase,
            cueLines
        ),
        22, 20
    )
    love.graphics.setColor(1, 1, 1, 1)
end
