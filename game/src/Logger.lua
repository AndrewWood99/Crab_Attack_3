--[[
    Crab Attack 3

    -- Logger --

    Lightweight development event log written to LOVE's save directory
    (crab_attack_3/debug.log) on every run. Helpful for diagnosing state,
    music, or pause/resume bugs.
]]

Logger = Class{}

function Logger:init()
    self.filename = 'debug.log'
    self.startTime = love.timer and love.timer.getTime() or 0
    if love.filesystem and love.filesystem.write then
        love.filesystem.write(self.filename, string.format(
            '=== Crab Attack 3 v%s Debug Log ===\n',
            BUILD_VERSION or '?'
        ))
    end
end

function Logger:log(category, message)
    local elapsed = (love.timer and love.timer.getTime() or 0) - self.startTime
    local line = string.format('[%7.3fs] [%s] %s\n', elapsed, tostring(category), tostring(message))
    if love.filesystem and love.filesystem.append then
        love.filesystem.append(self.filename, line)
    end
    print(line:sub(1, -2))
end

function Logger:getSavePath()
    if love.filesystem and love.filesystem.getSaveDirectory then
        return love.filesystem.getSaveDirectory() .. '/' .. self.filename
    end
    return self.filename
end
