--[[
    Crab Attack 3

    -- Util --

    Small shared geometry and collision helpers.
]]

function circlesCollide(ax, ay, ar, bx, by, br)
    local dx = bx - ax
    local dy = by - ay
    local r = ar + br
    return (dx * dx + dy * dy) < (r * r)
end

function circleRectCollide(cx, cy, cr, rx, ry, rw, rh)
    local closestX = math.max(rx, math.min(cx, rx + rw))
    local closestY = math.max(ry, math.min(cy, ry + rh))
    local dx = cx - closestX
    local dy = cy - closestY
    return (dx * dx + dy * dy) < (cr * cr)
end

function rectRectCollide(ax, ay, aw, ah, bx, by, bw, bh)
    return ax < bx + bw and ax + aw > bx and ay < by + bh and ay + ah > by
end
