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

function clamp(v, lo, hi)
    return math.max(lo, math.min(hi, v))
end

function lerp(a, b, t)
    return a + (b - a) * t
end

-- Exact circle-vs-line-segment intersection (used for Right Claw laser beam collision)
function circleSegmentCollide(cx, cy, cr, x1, y1, x2, y2)
    local vx = x2 - x1
    local vy = y2 - y1
    local lenSq = vx * vx + vy * vy
    local t = 0
    if lenSq > 0.0001 then
        t = clamp(((cx - x1) * vx + (cy - y1) * vy) / lenSq, 0, 1)
    end
    local closestX = x1 + t * vx
    local closestY = y1 + t * vy
    local dx = cx - closestX
    local dy = cy - closestY
    return (dx * dx + dy * dy) < (cr * cr)
end
