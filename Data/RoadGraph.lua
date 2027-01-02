--[[
UnrealQuest / Data/RoadGraph.lua

The way on foot, over the roads of Database/roads.lua and the trails between them.
Ported from unrealMap's MapRoads.lua (same author), which explains the data in its
ROAD_NETWORK.md. No client API here.

One continent is decoded at a time, when a route needs it, and dropped with the
route (about 6 MB decoded). Decoding runs in slices (Step), one a frame: in one go
it took 230 ms offline for Kalimdor.

Every road has two courses: the one on the real ground, which all distances and
places here are about, and the painted one up to 130 yards beside it, which the
painted map shows. A point of a path is { north, west, yards from the start,
painted north, painted west, water = swum }, all in world yards.
]]

local UQ = UnrealQuest
local RoadGraph = UQ:NewModule("RoadGraph")

local size, sqrt, floor, min, max = table.getn, math.sqrt, math.floor, math.min, math.max
-- Edges are found by the squares of CELL yards they pass.
local CELL = 250
local graph

local function Data()
    local database = UQ:GetModule("Database")
    return database and database:GetRoadData()
end

local function Square(n, w)
    return floor(n / CELL) * 1000 + floor(w / CELL)
end

-- An edge: a, b its nodes, cost in yards of road, kind, and its points as
-- n1, w1, n2, w2... `painted`: the same points on the painted map, only those that
-- lie elsewhere there. A trail costs more than its length, so that a road is taken
-- unless it is a real detour.
local function AddEdge(g, kind, a, b, cost, n, w, steps, head, tail)
    local digit, base, half = g.digit, g.base, g.half
    local function Number(s, at)
        return digit[string.byte(s, at)] * base + digit[string.byte(s, at + 1)] - half
    end
    a, b, n, w = tonumber(a), tonumber(b), tonumber(n), tonumber(w)
    local edge = { a = a, b = b, cost = tonumber(cost), swim = kind == "s",
        isle = kind == "i", n, w }
    local length, at = 0, 3
    local i, j
    for i = 1, string.len(steps), 4 do
        local x, y = Number(steps, i), Number(steps, i + 2)
        -- Every square the step touches.
        local d = sqrt(x * x + y * y)
        local parts = floor(d / (CELL / 2)) + 1
        for j = 0, parts do
            local key = Square(n + x * j / parts, w + y * j / parts)
            local list = g.squares[key]
            if not list then
                list = {}
                g.squares[key] = list
            end
            if list[size(list)] ~= edge then table.insert(list, edge) end
        end
        n, w, length = n + x, w + y, length + d
        edge[at], edge[at + 1], at = n, w, at + 2
    end
    edge.length = length
    if head ~= "" then
        local painted, count = {}, string.len(tail)
        if head ~= "!" then
            for i = 1, string.len(head), 4 do
                local p = (i + 1) / 2
                painted[p], painted[p + 1] = edge[p] + Number(head, i), edge[p + 1] + Number(head, i + 2)
            end
        end
        for i = 1, count, 4 do
            local p = at - (count + 1 - i) / 2
            painted[p], painted[p + 1] = edge[p] + Number(tail, i), edge[p + 1] + Number(tail, i + 2)
        end
        edge.painted = painted
    end
    g.links[a], g.links[b] = g.links[a] or {}, g.links[b] or {}
    table.insert(g.links[a], edge)
    if b ~= a then table.insert(g.links[b], edge) end
end

-- Whether the roads of `continent` (0 Eastern Kingdoms, 1 Kalimdor) can be used. The
-- first call starts to decode them: Step does the work. nil without data.
function RoadGraph:Prepare(continent)
    if graph and graph.continent == continent then return graph.ready end
    local data = Data()
    local text = data and data.roads[continent]
    if not text then return nil end
    local digit, base, i = {}, string.len(data.digits), nil
    for i = 1, base do digit[string.byte(data.digits, i)] = i - 1 end
    graph = { continent = continent, ready = false, links = {}, squares = {},
        digit = digit, base = base, half = floor(base * base / 2),
        rows = string.gfind(text, "(%l)(%d+) (%d+) (%d+) (%-?%d+) (%-?%d+) (%S+) ?(%S*) ?(%S*)") }
    return false
end

-- Decodes `count` more roads; true once all are there.
function RoadGraph:Step(count)
    if not graph then return true end
    local i
    for i = 1, graph.ready and 0 or count do
        local kind, a, b, cost, n, w, steps, head, tail = graph.rows()
        if not kind then
            graph.ready, graph.rows, graph.digit = true, nil, nil
            break
        end
        AddEdge(graph, kind, a, b, cost, n, w, steps, head, tail)
    end
    return graph.ready
end

function RoadGraph:Drop()
    graph = nil
end

-- An odd number of outline sides to the west puts the point inside.
local function Inside(s, n, w)
    local an, aw, inside, j = s[size(s) - 1], s[size(s)], false, nil
    for j = 1, size(s), 2 do
        local bn, bw = s[j], s[j + 1]
        if (an > n) ~= (bn > n) and w < aw + (bw - aw) * (n - an) / (bn - an) then
            inside = not inside
        end
        an, aw = bn, bw
    end
    return inside
end

-- The nearest spot of the network: squares around the point, wider until nothing
-- nearer can come. Water counts only for who is in it, and Fenris Isle only for who
-- is on it.
local function Snap(g, n, w, radius)
    local island = g.continent == 0 and Inside(Data().island, n, w)
    local best, edge, north, west, along = radius * radius, nil, nil, nil, nil
    local row, column = floor(n / CELL), floor(w / CELL)
    local seen, ring, y, x, i, j = {}, nil, nil, nil, nil, nil
    for ring = 0, floor(radius / CELL) + 1 do
        if ring > 1 and best <= ((ring - 1) * CELL) ^ 2 then break end
        for y = -ring, ring do
            for x = -ring, ring, (y == -ring or y == ring) and 1 or max(1, 2 * ring) do
                local list = g.squares[(row + y) * 1000 + column + x]
                for i = 1, list and size(list) or 0 do
                    local e = list[i]
                    if not seen[e] and e.isle == island then
                        seen[e] = true
                        local reach, passed = e.swim and min(best, 2500) or best, 0
                        local an, aw = e[1], e[2]
                        for j = 3, size(e), 2 do
                            local bn, bw = e[j], e[j + 1]
                            local dn, dw = bn - an, bw - aw
                            local d = dn * dn + dw * dw
                            if d > 0 then
                                local t = min(1, max(0, ((n - an) * dn + (w - aw) * dw) / d))
                                local u, v = an + dn * t, aw + dw * t
                                local off = (n - u) ^ 2 + (w - v) ^ 2
                                d = sqrt(d)
                                if off < reach then
                                    best, reach, edge, north, west, along = off, off, e, u, v, passed + d * t
                                end
                                passed = passed + d
                            end
                            an, aw = bn, bw
                        end
                    end
                end
            end
        end
    end
    if edge then
        return { edge = edge, n = north, w = west, at = along, cost = edge.cost * along / edge.length }
    end
end

local function Append(path, n, w, water, pn, pw)
    local last = path[size(path)]
    local d = last and sqrt((n - last[1]) ^ 2 + (w - last[2]) ^ 2) or 0
    if last and d < 0.01 then
        last.water = last.water or water
        return
    end
    path.length = path.length + d
    table.insert(path, { n, w, path.length, pn or n, pw or w, water = water })
end

-- The spot a share of the way from one point of an edge to the next, on both maps.
local function Between(e, i, t)
    local p = e.painted
    local n, w, x, y = e[i], e[i + 1], e[i + 2], e[i + 3]
    local north, west = n + (x - n) * t, w + (y - w) * t
    if not p then return { north, west } end
    n, w, x, y = p[i] or n, p[i + 1] or w, p[i + 2] or x, p[i + 3] or y
    return { north, west, n + (x - n) * t, w + (y - w) * t }
end

-- The points of an edge between two distances along it, both ends included.
local function Section(path, e, start, finish)
    local lo, hi = min(start, finish), max(start, finish)
    local count, passed, i = size(e), 0, nil
    local cut = {}
    for i = 1, count - 3, 2 do
        local d = sqrt((e[i + 2] - e[i]) ^ 2 + (e[i + 3] - e[i + 1]) ^ 2)
        if passed + d >= lo and passed <= hi and d > 0 then
            local s, t = max(0, (lo - passed) / d), min(1, (hi - passed) / d)
            if not cut[1] then table.insert(cut, Between(e, i, s)) end
            table.insert(cut, Between(e, i, t))
        end
        passed = passed + d
    end
    count = size(cut)
    for i = 1, count do
        local p = cut[start <= finish and i or count + 1 - i]
        Append(path, p[1], p[2], e.swim, p[3], p[4])
    end
end

-- Dijkstra from a point on one edge, over a binary heap, by cost. The search ends
-- once both nodes of `goal` are settled.
local function Spread(g, from, goal)
    local first = from.edge
    local dist, done, previous, via = {}, {}, {}, {}
    local heap, count = {}, 0
    local function Push(node, cost)
        count = count + 1
        local at = count
        while at > 1 do
            local up = floor(at / 2)
            if heap[up][1] <= cost then break end
            heap[at], at = heap[up], up
        end
        heap[at] = { cost, node }
    end
    local function Pop()
        local top, last = heap[1], heap[count]
        heap[count], count = nil, count - 1
        local at = 1
        while count > 0 do
            local child = at * 2
            if child > count then break end
            if child < count and heap[child + 1][1] < heap[child][1] then child = child + 1 end
            if last[1] <= heap[child][1] then break end
            heap[at], at = heap[child], child
        end
        if count > 0 then heap[at] = last end
        return top
    end
    dist[first.a] = from.cost
    Push(first.a, from.cost)
    if first.b ~= first.a then
        dist[first.b] = first.cost - from.cost
        Push(first.b, dist[first.b])
    end
    while count > 0 do
        local top = Pop()
        local node, best = top[2], top[1]
        if not done[node] then
            done[node] = true
            if done[goal.a] and done[goal.b] then break end
            local links, i = g.links[node], nil
            for i = 1, size(links) do
                local e = links[i]
                local other = e.a == node and e.b or e.a
                local cost = best + e.cost
                if not done[other] and (not dist[other] or cost < dist[other]) then
                    dist[other], previous[other], via[other] = cost, node, e
                    Push(other, cost)
                end
            end
        end
    end
    return dist, previous, via
end

-- Two partial edges connect the endpoints to the graph. The approaches stay separate.
local function Road(g, n, w, destN, destW)
    -- One endpoint may be further out on longer trips, never beyond half the trip.
    local radius = max(500, min(1000, sqrt((n - destN) ^ 2 + (w - destW) ^ 2) / 2))
    local from, to = Snap(g, n, w, radius), Snap(g, destN, destW, radius)
    if not from or not to then return end
    if (n - from.n) ^ 2 + (w - from.w) ^ 2 > 500 ^ 2
        and (destN - to.n) ^ 2 + (destW - to.w) ^ 2 > 500 ^ 2 then
        return
    end
    local first, last = from.edge, to.edge
    local path = { length = 0 }
    if first == last then
        Section(path, first, from.at, to.at)
    else
        local dist, previous, via = Spread(g, from, last)
        local i
        if not dist[last.a] or not dist[last.b] then return end
        local finish = dist[last.a] + to.cost <= dist[last.b] + last.cost - to.cost and last.a or last.b
        local node, reverse = finish, {}
        while previous[node] do
            table.insert(reverse, node)
            node = previous[node]
        end
        Section(path, first, from.at, node == first.a and 0 or first.length)
        for i = size(reverse), 1, -1 do
            local e = via[reverse[i]]
            local forward = reverse[i] == e.b
            Section(path, e, forward and 0 or e.length, forward and e.length or 0)
        end
        Section(path, last, finish == last.a and 0 or last.length, to.at)
    end
    if size(path) >= 2 then return path end
end

-- Whether a path leads there better than the straight line: one that leaves as much
-- open ground at its ends does not, nor a long way round to a place close by.
local CLOSE = 120
local function Worth(path, n, w, destN, destW)
    local first, last = path[1], path[size(path)]
    local direct = sqrt((n - destN) ^ 2 + (w - destW) ^ 2)
    local open = sqrt((n - first[1]) ^ 2 + (w - first[2]) ^ 2)
        + sqrt((destN - last[1]) ^ 2 + (destW - last[2]) ^ 2)
    return open < direct and (direct > CLOSE or open + path.length <= 3 * direct)
end

local function CityAt(continent, n, w)
    local _, city, i
    for _, city in pairs(Data().capitals) do
        if city.continent == continent then
            for i = 1, size(city.shapes) do
                if Inside(city.shapes[i], n, w) then return city end
            end
        end
    end
end

local function Reverse(list)
    local i, count = nil, size(list)
    for i = 1, floor(count / 2) do list[i], list[count + 1 - i] = list[count + 1 - i], list[i] end
end

-- A point already on a gateway must not be passed and then walked back to: the path
-- starts there, or ends there when the list is turned round.
local function Trim(points, n, w)
    local i, from, north, west, pn, pw
    for i = 2, size(points) do
        local a, b = points[i - 1], points[i]
        local x, y = b[1] - a[1], b[2] - a[2]
        local d = x * x + y * y
        local t = d > 0 and min(1, max(0, ((n - a[1]) * x + (w - a[2]) * y) / d)) or 0
        local u, v = a[1] + x * t, a[2] + y * t
        if t > 0 and (n - u) ^ 2 + (w - v) ^ 2 < 40 ^ 2 then
            from, north, west = i, u, v
            local an, aw = a[4] or a[1], a[5] or a[2]
            pn, pw = an + ((b[4] or b[1]) - an) * t, aw + ((b[5] or b[2]) - aw) * t
        end
    end
    if not from then return end
    for i = 3, from do table.remove(points, 1) end
    points[1] = { north, west, nil, pn, pw, water = points[1].water and points[2].water }
end

-- One way through: out of a city by a gate, by road, then in by a gate.
local function Through(g, n, w, destN, destW, out, into)
    local points, i = {}, nil
    if out then
        for i = size(out) - 1, 1, -2 do table.insert(points, { out[i], out[i + 1] }) end
        n, w = out[1], out[2]
    end
    local endN, endW = destN, destW
    if into then endN, endW = into[1], into[2] end
    local road = Road(g, n, w, endN, endW)
    if road and Worth(road, n, w, endN, endW) then
        for i = 1, size(road) do table.insert(points, road[i]) end
    end
    if into then
        for i = 1, size(into), 2 do table.insert(points, { into[i], into[i + 1] }) end
    end
    return points
end

-- The path between two places of the decoded continent, or nil where a straight line
-- does as well. A walk into or out of a capital goes through the gate that makes it
-- shortest: that is the only way, however long the detour is.
function RoadGraph:Walk(continent, n, w, destN, destW)
    local g = graph
    if not g or not g.ready or g.continent ~= continent then return nil end
    local from, to = CityAt(continent, n, w), CityAt(continent, destN, destW)
    if from == to then
        local road = not from and Road(g, n, w, destN, destW)
        return road and Worth(road, n, w, destN, destW) and road or nil
    end
    local exits, entries = from and from.gates or { false }, to and to.gates or { false }
    local best, cost, i, j, k
    for i = 1, size(exits) do
        for j = 1, size(entries) do
            local points = Through(g, n, w, destN, destW, exits[i], entries[j])
            Trim(points, n, w)
            Reverse(points)
            Trim(points, destN, destW)
            Reverse(points)
            local path = { length = 0 }
            for k = 1, size(points) do
                local p = points[k]
                Append(path, p[1], p[2], p.water, p[4], p[5])
            end
            local count = size(path)
            if count >= 2 then
                local total = sqrt((n - path[1][1]) ^ 2 + (w - path[1][2]) ^ 2) + path.length
                    + sqrt((destN - path[count][1]) ^ 2 + (destW - path[count][2]) ^ 2)
                if not cost or total < cost then best, cost = path, total end
            end
        end
    end
    return best
end
