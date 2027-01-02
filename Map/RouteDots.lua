--[[
UnrealQuest / Map/RouteDots.lua

The dots of the route to the followed quest (Map/QuestRoute.lua), on the world map and
on the minimap. Ported from unrealMap's MapRouteDots.lua (same author), so that a route
looks the same whichever addon draws it: on the world map the dots land one after
another from the player on, white and large, and cool down to their colour, a light
running ahead of them. Once all are there, lights go on running to the destination.

Dots keep their place on the ground: each leg counts them back from its end, so that
the ones behind the player go and the others stay. Their distance is a power of two in
yards; the one between two others fades in as one zooms in.

One region a dot, at most `limit`, used again. A route at rest writes only its lights.
]]

local UQ = UnrealQuest
local Client = UQ.Client
local RouteDots = UQ:NewModule("RouteDots")

local DOT, GLOW = Client.ROUTE_DOT_TEXTURE, Client.ROUTE_GLOW_TEXTURE
-- The side of a dot's picture on screen, and the least distance between two, of that side.
local SIDE, LEAST = 12, 0.58
-- Open ground without a known path, and the legs after the next stop.
local WEAK, WEAK_SIZE, LATER_SIZE = 0.75, 0.72, 0.85
-- Seconds: from one dot to the next, a dot's own arrival, and its cooling
-- down from white. SPREAD: the most a whole route takes.
local EACH, ARRIVE, COOL, SPREAD = 0.04, 0.26, 0.70, 2.4
local DROP = 0.9
local STRONG = 0.96
-- The running lights: how many, their distance and speed (screen units), seconds between two
-- steps, and each one's head and tail (side, alpha).
local LIGHTS, LIGHT_STEP, LIGHT_SPEED, LIGHT_SECONDS = 10, 90, 48, 0.03
local TAIL, TAIL_GAP = { { 22, 1 }, { 15, 0.6 }, { 10, 0.35 } }, 6

local floor, ceil, max, min, sqrt = math.floor, math.ceil, math.max, math.min, math.sqrt
local getn = table.getn

function RouteDots.New(limit)
    return { limit = limit, n = 0, count = 0, last = 0, lit = 0, slots = {}, lights = {},
        -- The pieces of the way in view: start, direction, distance from the player at both
        -- ends, colour, and whether it is open ground.
        x = {}, y = {}, dx = {}, dy = {}, from = {}, to = {}, color = {}, weak = {},
        -- The dots: place, distance from the player, colour, size and alpha at rest.
        px = {}, py = {}, at = {}, tint = {}, size = {}, alpha = {} }
end

-- x, y, width, height: the window in screen units; disc: the radius of a round one, its middle
-- at 0, 0. centred: 0, 0 is the middle of `parent`, not its top left. yard: screen units in a yard.
function RouteDots.Begin(pool, parent, scale, x, y, width, height, disc, yard, centred)
    pool.anchor = centred and "CENTER" or "TOPLEFT"
    pool.parent, pool.scale, pool.disc, pool.yard = parent, scale, disc, yard
    pool.left, pool.top, pool.right, pool.bottom = x, y, x + width, y + height
    pool.n, pool.count, pool.total, pool.first, pool.start, pool.lead = 0, 0, 0, 1, 0, nil
    local step = 16
    if yard > 0 then
        while step * yard < SIDE * LEAST do step = step * 2 end
        while step * yard >= 2 * SIDE * LEAST do step = step / 2 end
    end
    pool.step = step * yard
end

function RouteDots.Piece(pool, x, y, bx, by, color, weak)
    local dx, dy = bx - x, by - y
    local length = sqrt(dx * dx + dy * dy)
    if length <= 0 then return end
    local from = pool.total
    pool.total = from + length
    if pool.disc then
        if max(x, bx) < -pool.disc or min(x, bx) > pool.disc or max(y, by) < -pool.disc or min(y, by) > pool.disc then return end
    elseif max(x, bx) < pool.left or min(x, bx) > pool.right or max(y, by) < pool.top or min(y, by) > pool.bottom then
        return
    end
    local i = pool.n + 1
    pool.n = i
    pool.x[i], pool.y[i], pool.dx[i], pool.dy[i] = x, y, dx / length, dy / length
    pool.from[i], pool.to[i], pool.color[i], pool.weak[i] = from, pool.total, color, weak
end

local function Smooth(t)
    t = max(0, min(1, t))
    return t * t * (3 - 2 * t)
end

local function Inside(pool, x, y, half)
    if pool.disc then return x * x + y * y < (pool.disc - half) * (pool.disc - half) end
    return x - half >= pool.left and x + half <= pool.right and y - half >= pool.top and y + half <= pool.bottom
end

-- Ends the leg of the pieces since the last one, and sets its dots. `active`: the way to the
-- next stop, which the lights follow.
function RouteDots.Leg(pool, active)
    local step, final, i = pool.step, pool.total, nil
    if active then pool.lead = pool.n end
    -- Every second dot is there at each zoom.
    local between = Smooth((step / SIDE / LEAST - 1) / 0.25)
    for i = pool.first, pool.n do
        local from, weak = pool.from[i], pool.weak[i]
        local size = SIDE * (weak and WEAK_SIZE or active and 1 or LATER_SIZE)
        local high, low = ceil((final - from) / step) - 1, max(1, ceil((final - pool.to[i]) / step))
        while high >= low and pool.count < pool.limit do
            local at = final - high * step
            local alpha = STRONG * (weak and WEAK or 1) * (floor(high / 2) * 2 == high and 1 or between)
            local x, y = pool.x[i] + (at - from) * pool.dx[i], pool.y[i] + (at - from) * pool.dy[i]
            if alpha > 0.02 and Inside(pool, x, y, size / 2) then
                local k = pool.count + 1
                pool.count = k
                pool.px[k], pool.py[k], pool.at[k], pool.tint[k], pool.size[k], pool.alpha[k] =
                    x, y, at, pool.color[i], size, alpha
            end
            high = high - 1
        end
    end
    pool.first = pool.n + 1
end

local Draw = Client.DrawRouteMark

local function Trim(slots, used, last)
    local i
    for i = used + 1, last do Client.ClearRouteMark(slots[i]) end
end

-- How a dot looks `age` seconds after the brush reached it: size, heat (1 white) and alpha.
local function Look(age)
    if age >= COOL then return 1, 0, 1 end
    local left = 1 - max(0, min(1, age / ARRIVE))
    return 1 + DROP * left * left * left, 1 - Smooth(age / COOL), 1 - left * left
end

-- Every dot, or while the route paints itself only those that still change.
local function Dots(pool, now, whole)
    local age = pool.since and not pool.done and now - pool.since
    local gone, busy, i = pool.seen and now - pool.seen or 0, false, nil
    for i = 1, pool.count do
        local size, heat, strong, since = 1, 0, 1, COOL
        if age then
            since = age - (pool.at[i] / pool.yard - pool.origin) / pool.speed
            if since < COOL then busy = true end
            if since > 0 then size, heat, strong = Look(since) else strong = 0 end
        end
        if whole or since - gone < COOL then
            local tint = pool.tint[i]
            Draw(pool, pool.slots, i, DOT, "ARTWORK", pool.px[i], pool.py[i], pool.size[i] * size,
                      tint[1] + (1 - tint[1]) * heat, tint[2] + (1 - tint[2]) * heat, tint[3] + (1 - tint[3]) * heat,
                      pool.alpha[i] * strong)
        end
    end
    pool.seen = now
    if whole then
        Trim(pool.slots, pool.count, pool.last)
        pool.last = pool.count
    end
    if age and not busy then pool.done = true end
end

local function Light(pool, used, at, piece, side, alpha)
    local x, y = pool.x[piece] + (at - pool.from[piece]) * pool.dx[piece], pool.y[piece] + (at - pool.from[piece]) * pool.dy[piece]
    if not Inside(pool, x, y, side / 2) then return used end
    local tint = pool.color[piece].light
    Draw(pool, pool.lights, used + 1, GLOW, "OVERLAY", x, y, side, tint[1], tint[2], tint[3], alpha)
    return used + 1
end

-- The light at the tip of the brush, then those that run along the way.
local function Lights(pool, now)
    local used, n, i = 0, pool.lead or 0, nil
    -- All of them at once: none is made while the map moves.
    if n > 0 and not pool.lights[1] then
        for i = 1, (LIGHTS + 1) * getn(TAIL) do
            pool.lights[i] = Client.CreateRouteMark(pool.parent, "OVERLAY")
        end
    end
    if pool.since and not pool.done then
        local at = (pool.origin + (now - pool.since) * pool.speed) * pool.yard
        for i = 1, pool.n do
            if at >= pool.from[i] and at <= pool.to[i] then
                used = Light(pool, used, at, i, 4 * SIDE, STRONG * min(1, (now - pool.since) / EACH / 2))
                break
            end
        end
    elseif pool.done and n > 0 then
        local first, final, step = pool.from[1], pool.to[n], LIGHT_STEP
        while (final - first) / step > LIGHTS do step = step * 2 end
        local phase = now * LIGHT_SPEED
        phase = phase - floor(phase / step) * step
        local at, piece = phase + ceil((first - phase) / step) * step, 1
        while at <= final do
            while pool.to[piece] < at do piece = piece + 1 end
            local j = piece
            for i = 1, getn(TAIL) do
                local d = at - (i - 1) * TAIL_GAP
                while j > 1 and pool.from[j] > d do j = j - 1 end
                -- Nothing where the way is out of view.
                if d >= pool.from[j] and d <= pool.to[j] then used = Light(pool, used, d, j, TAIL[i][1], TAIL[i][2]) end
            end
            at = at + step
        end
    end
    Trim(pool.lights, used, pool.lit)
    pool.lit, pool.lightAt = used, now
end

-- Shows what was handed over. now: the route paints itself when it first comes into view, once
-- it is `complete`; without it the dots are just there (the minimap).
function RouteDots.End(pool, now, complete)
    if now and not pool.since then
        if pool.count > 0 and complete then
            local i
            local first, final = pool.at[1], pool.at[1]
            for i = 2, pool.count do first, final = min(first, pool.at[i]), max(final, pool.at[i]) end
            pool.since, pool.seen, pool.done = now, now, nil
            pool.origin = first / pool.yard
            pool.speed = max(pool.step / EACH, (final - first) / SPREAD) / pool.yard
        else
            pool.count, pool.lead = 0, nil
        end
    end
    Dots(pool, now or 0, true)
    if now then Lights(pool, now) end
end

-- A frame of an open map on which nothing moved.
function RouteDots.Play(pool, now)
    if not pool.since or pool.count == 0 and pool.n == 0 then return end
    if not pool.done then
        Dots(pool, now, false)
    elseif now >= pool.lightAt and now < pool.lightAt + LIGHT_SECONDS then
        return
    end
    Lights(pool, now)
end

-- The route paints itself again the next time it is shown.
function RouteDots.Restart(pool)
    pool.since, pool.done = nil, nil
end

function RouteDots.Clear(pool)
    pool.n, pool.count, pool.lead = 0, 0, nil
    Trim(pool.slots, 0, pool.last)
    Trim(pool.lights, 0, pool.lit)
    pool.last, pool.lit = 0, 0
end
