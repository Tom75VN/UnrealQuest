--[[
UnrealQuest / Map/QuestRoute.lua

The route on the ground to the followed quest, as a line of dots on the world map and
on the minimap (user request, 2027-01-02): along the roads and trails of
Data/RoadGraph.lua, drawn by Map/RouteDots.lua. Ported from unrealMap's MapNavigation.lua
(same author), which guides to what the player searches there.

WHERE IT LEADS. To the point the navigator arrow aims at (Navigator:GetFollowTarget),
another zone of the continent included. Unlike the arrow it does not change point at
every step: it keeps its destination until another one is clearly nearer (SWITCH), and
ends ARRIVAL yards before it. In the middle of a quest's creatures there is no route:
it comes back once the nearest one is LEAVE yards away.

NEVER TWICE. unrealMap's own route comes first: while it has one on a map, this one is
not drawn there (Client.GetUnrealMapRoute).

WHAT IT DOES NOT DO. Boats, flights and instances: no route then. A rotating minimap has
none, like every layer here (docs/MINIMAP-PINS.md).

Small faint dots cross open ground without a known path. docs/QUEST-ROUTE.md.
]]

local UQ = UnrealQuest
local Client = UQ.Client
local QuestRoute = UQ:NewModule("QuestRoute")

local PLAN_JOB, PLAN_INTERVAL = "route.plan", 0.25
local ROADS_JOB, ROADS_PER_TICK = "route.roads", 60
-- Not held while the world map moves (Driver:Schedule).
local MINIMAP_JOB, MINIMAP_INTERVAL = "map.minimaproute", 0.1
local WORLD_JOB = "map.route"
-- The zone on the open map is read again this often; its moves, every frame.
local VIEW_SECONDS = 0.1

local ARRIVAL, LEAVE, SWITCH = 40, 80, 0.7
-- The roads are searched again this far off the path, or after this many yards without one.
local STRAY, REPLAN = 90, 100
-- The last position read still counts this long with the map closed.
local KNOWN_SECONDS = 120
local CLAMP_MARGIN = 2

-- unrealMap's colours; `light` is what runs along the route.
local BLUE = { 0.16, 0.7, 1, light = { 0.78, 0.97, 1 } }
local AMBER = { 1, 0.72, 0.08, light = { 1, 0.97, 0.72 } }
local SWIM = { 1, 1, 1, light = { 1, 1, 1 } }

local sqrt, min, max, abs = math.sqrt, math.min, math.max, math.abs
local size = table.getn

QuestRoute.state = "off"
-- { at, areaId, continent, north, west }: the last position read.
QuestRoute.player = nil
-- { continent, north, west, key, quest, complete, builds }
QuestRoute.goal = nil
-- Raised by all that changes the drawing but the player's position.
QuestRoute.revision = 0
-- Dots on the world map (WorldMapPins:FinishMarkersAfterMove reads it).
QuestRoute.worldVisible = 0

local function Distance(n, w, x, y)
    return sqrt((n - x) ^ 2 + (w - y) ^ 2)
end

local function Roads()
    return UQ:GetModule("RoadGraph")
end

-- RoadGraph counts the Eastern Kingdoms as 0, the client as 2.
local function RoadContinent(continent)
    return continent == 1 and 1 or 0
end

-- The way -------------------------------------------------------------------------

function QuestRoute:ResetPath()
    self.path, self.planNorth, self.planWest, self.index, self.progress = nil, nil, nil, nil, nil
    self.known = false
    self.revision = self.revision + 1
end

function QuestRoute:SetState(state)
    if self.state ~= state then
        self.state = state
        local config = UQ:GetModule("Config")
        if config then
            config:SetSectionEntry("routeDiagnostics", "state", state)
        end
    end
end

function QuestRoute:LeaveGoal()
    if self.goal then
        self.goal = nil
        self:ResetPath()
    end
end

-- No route: nothing is kept of it, the decoded roads included.
function QuestRoute:Stop(state)
    self:SetState(state)
    self.resting = nil
    self:LeaveGoal()
    if self.roadsWanted then
        self.roadsWanted = nil
        local driver = UQ:GetModule("Driver")
        if driver then driver:Unschedule(ROADS_JOB) end
        Roads():Drop()
    end
end

-- false inside an instance, where the last position says nothing.
function QuestRoute:ReadPlayer(now)
    local context, pins = UQ:GetModule("MapContext"), UQ:GetModule("ContinentPins")
    if not context or not pins or Client.IsInInstance() then
        self.player = nil
        return false
    end
    local areaId, report = context:GetCurrentZoneView(true)
    if not areaId or type(report.playerX) ~= "number" or type(report.playerY) ~= "number" then
        return true
    end
    local continent, north, west = pins:ToWorldYards(areaId, report.playerX * 100,
        report.playerY * 100)
    if not continent then
        self.player = nil
        return false
    end
    local player = self.player
    if not player then
        player = {}
        self.player = player
    end
    player.at, player.areaId, player.report = now, areaId, report
    player.continent, player.north, player.west = continent, north, west
    return true
end

function QuestRoute:Known(now)
    local player = self.player
    return player and (Client.IsWorldMapOpen() or now - player.at <= KNOWN_SECONDS
        and now >= player.at) and true or false
end

-- Chooses where to go. nil leaves things as they are: the target is being looked for.
local WAITING = { searchingOtherZones = true, playerNotOnView = true }

function QuestRoute:ChooseGoal(player)
    local navigator, pins = UQ:GetModule("Navigator"), UQ:GetModule("ContinentPins")
    local target, why = navigator:GetFollowTarget()
    if not target then
        -- The map shows another zone: no target there, and none is needed, as long as the
        -- quest is the one followed.
        local goal, main = self.goal, UQ:GetModule("MainQuest")
        if goal and (WAITING[why] or player.at ~= Client.Now())
            and (main:IsAutomatic() or main:Get() == goal.quest) then
            return true
        end
        return false, "noTarget"
    end
    local continent, north, west = pins:ToWorldYards(target.markArea, target.markX, target.markY)
    if not continent or continent ~= player.continent then
        return false, "otherContinent"
    end
    local key = tostring(target.targetTitleKey) .. ":" .. tostring(target.targetKind)
    local near = Distance(player.north, player.west, north, west)
    local goal = self.goal
    if goal and goal.key == key then
        local left = Distance(player.north, player.west, goal.north, goal.west)
        if left <= ARRIVAL then
            self.resting = key
        elseif goal.builds == navigator.sceneBuilds and near >= left * SWITCH then
            return true
        end
    end
    if near <= ARRIVAL then
        self.resting = key
    elseif self.resting and (self.resting ~= key or near > LEAVE) then
        self.resting = nil
    end
    if self.resting then
        return false, "there"
    end
    if goal and goal.key == key and Distance(goal.north, goal.west, north, west) < 1 then
        goal.builds = navigator.sceneBuilds
        return true
    end
    -- Another quest: its route paints itself on the open map.
    if not goal or goal.key ~= key then
        self.repaint = true
    end
    self.goal = { continent = continent, north = north, west = west, key = key,
        quest = target.targetTitleKey, complete = target.complete, builds = navigator.sceneBuilds }
    self:ResetPath()
    return true
end

-- Finds the path, or goes along it from where the player is now. Yards on the ground.
function QuestRoute:Advance(player, again)
    local goal = self.goal
    local n, w = player.north, player.west
    local direct = Distance(n, w, goal.north, goal.west)
    if not self.planNorth or not self.path and Distance(n, w, self.planNorth, self.planWest) > REPLAN then
        local roads, continent = Roads(), RoadContinent(goal.continent)
        self.roadsWanted = true
        local ready = roads:Prepare(continent)
        if ready == false then
            -- Nothing before the way is known: a straight line would only mislead.
            local driver = UQ:GetModule("Driver")
            driver:Schedule(ROADS_JOB, 0, function()
                if roads:Step(ROADS_PER_TICK) then
                    driver:Unschedule(ROADS_JOB)
                    driver:Wake(PLAN_JOB)
                end
            end)
            self:SetState("readingRoads")
            return
        end
        local driver = UQ:GetModule("Driver")
        if driver and driver.MarkHeavy then driver:MarkHeavy() end
        self.path = ready and roads:Walk(continent, n, w, goal.north, goal.west) or nil
        self.planNorth, self.planWest, self.index, self.progress = n, w, 1, 0
        self.known = true
        self.revision = self.revision + 1
    end
    self:SetState(self.path and "path" or "openGround")
    local path = self.path
    if not path then return end
    local first = path[1]
    if self.index == 1 and Distance(n, w, first[1], first[2]) > ARRIVAL then
        -- On the way to the road.
        if Distance(n, w, self.planNorth, self.planWest) > REPLAN and not again then
            self.planNorth = nil
            self:Advance(player, true)
        end
        return
    end
    local nearest, at, progress, j
    for j = max(self.index, 2), size(path) do
        local a, b = path[j - 1], path[j]
        local x, y = b[1] - a[1], b[2] - a[2]
        local t = max(0, min(1, ((n - a[1]) * x + (w - a[2]) * y) / (x * x + y * y)))
        local d = Distance(n, w, a[1] + x * t, a[2] + y * t)
        if not nearest or d < nearest then
            nearest, at, progress = d, j, a[3] + (b[3] - a[3]) * t
        end
        if b[3] > self.progress + 300 then break end
    end
    if nearest > STRAY then
        if not again then
            self.planNorth = nil
            self:Advance(player, true)
        end
    elseif path.length - progress < ARRIVAL / 2 then
        -- Off the road for the last steps.
        self.path, self.planNorth, self.planWest = nil, n, w
        self.revision = self.revision + 1
    else
        self.index, self.progress = at, progress
    end
end

function QuestRoute:Plan()
    local config = UQ:GetModule("Config")
    if config and config:Get("questRoute") == false then
        self:Stop("disabled")
    elseif Client.GetUnrealMapRoute() then
        self:Stop("unrealMap")
    else
        local now = Client.Now()
        if not now then return end
        if not self:ReadPlayer(now) then
            self:Stop("noPosition")
        elseif self:Known(now) then
            local going, why = self:ChooseGoal(self.player)
            if going then
                self:Advance(self.player)
            elseif why == "there" then
                self:SetState(why)
                self:LeaveGoal()
            else
                self:Stop(why)
            end
        else
            self:Stop("noPosition")
        end
    end
    -- The map's frames are followed only while there is something to draw on it.
    local driver = UQ:GetModule("Driver")
    local open = self.known and Client.IsWorldMapOpen() and true or false
    if driver and open ~= (self.following or false) then
        self.following = open
        if open then
            driver:Schedule(WORLD_JOB, 0, function() QuestRoute:FollowWorldMap() end)
        else
            driver:Unschedule(WORLD_JOB)
            self:ClearWorldMap()
        end
    end
end

-- Hands the way from the player on to the dots. project(north, west) gives screen
-- units; `ground`, 0 to 1, goes from the painted roads to the real ones.
function QuestRoute:Trace(pool, project, ground)
    local dots, player, goal, path = UQ:GetModule("RouteDots"), self.player, self.goal, self.path
    local color = goal.complete and AMBER or BLUE
    local px, py = project(player.north, player.west)
    local tx, ty = project(goal.north, goal.west)
    if path then
        local first, last, i = max(1, self.index), size(path), nil
        for i = first, last do
            local q = path[i]
            local bx, by = project(q[4] + (q[1] - q[4]) * ground, q[5] + (q[2] - q[5]) * ground)
            if i == last or (px - bx) ^ 2 + (py - by) ^ 2 >= 16 then
                local swim = i > 1 and path[i - 1].water and q.water
                dots.Piece(pool, px, py, bx, by, swim and SWIM or color, i == 1)
                px, py = bx, by
            end
        end
    end
    dots.Piece(pool, px, py, tx, ty, color, true)
    dots.Leg(pool, true)
end

-- The minimap ---------------------------------------------------------------------

function QuestRoute:ClearMinimap()
    if self.minimapShown then
        UQ:GetModule("RouteDots").Clear(self.minimapDots)
        self.minimapShown = nil
    end
end

function QuestRoute:DrawMinimap()
    local now = Client.Now()
    if not self.known or not now or Client.GetUnrealMapRoute() or Client.IsMinimapRotating()
        or not self:ReadPlayer(now) or not self:Known(now) then
        self:ClearMinimap()
        return
    end
    local player, pins = self.player, UQ:GetModule("MinimapPins")
    -- With the map closed a position that cannot be read says nothing of where one is.
    if player.at ~= now and not Client.IsWorldMapOpen() then
        self:ClearMinimap()
        return
    end
    local width, height, zoom = Client.GetMinimapGeometry()
    local span = width and pins:GetSpanForZoom(zoom, player.areaId)
    if not span or UQ:GetModule("MapContext"):WithholdsMinimapIndoors(player.report,
        UQ:GetModule("Config")) then
        self:ClearMinimap()
        return
    end
    local shape = Client.GetMinimapShape()
    local last = self.lastMinimap
    if self.minimapShown and last.north == player.north and last.west == player.west
        and last.width == width and last.height == height and last.span == span
        and last.shape == shape and last.revision == self.revision then
        return
    end
    self.minimapLayer = Client.LayMinimapRouteLayer(self.minimapLayer)
    if not self.minimapLayer then return end
    last.north, last.west, last.width, last.height = player.north, player.west, width, height
    last.span, last.shape, last.revision = span, shape, self.revision
    local dots, scale = UQ:GetModule("RouteDots"), width / span
    local round = shape ~= "square"
    local halfWidth, halfHeight = width / 2 - CLAMP_MARGIN, height / 2 - CLAMP_MARGIN
    dots.Begin(self.minimapDots, self.minimapLayer, 1, -halfWidth, -halfHeight, 2 * halfWidth,
        2 * halfHeight, round and min(halfWidth, halfHeight) or nil, scale, true)
    self:Trace(self.minimapDots, function(n, w)
        return (player.west - w) * scale, (player.north - n) * scale
    end, 1)
    dots.End(self.minimapDots)
    self.minimapShown = true
end

-- The world map -------------------------------------------------------------------

function QuestRoute:ClearWorldMap()
    local dots = UQ:GetModule("RouteDots")
    dots.Clear(self.worldDots)
    self.worldVisible = 0
    -- The next opening paints it again.
    dots.Restart(self.worldDots)
    self.lastWorld.revision = nil
end

function QuestRoute:DrawWorldMap()
    if not self.enabled then return end
    local _, theirs = Client.GetUnrealMapRoute()
    local worldMap = UQ:GetModule("WorldMapPins")
    local dots, pool, last = UQ:GetModule("RouteDots"), self.worldDots, self.lastWorld
    local width, height = Client.GetWorldMapCanvasSize()
    local areaId = self.known and not theirs and width and worldMap:QuestMarkersShown()
        and UQ:GetModule("MapContext"):GetViewedZone(true) or nil
    local u0, v0, uYard, vYard
    if areaId then
        u0, v0, uYard, vYard = UQ:GetModule("ContinentPins"):YardsToCanvas(areaId, self.goal.continent)
    end
    local zoom, ground = Client.GetWorldMapZoom(), Client.GetWorldMapGround()
    last.revision, last.index, last.areaId, last.ground = self.revision, self.index, areaId, ground
    last.version, last.moveVersion, last.width, last.height = zoom.version, zoom.moveVersion, width, height
    last.theirs, last.shown = theirs, worldMap:QuestMarkersShown()
    last.north, last.west = self.player and self.player.north, self.player and self.player.west
    if not u0 then
        dots.Clear(pool)
        self.worldVisible = 0
        return
    end
    local layer = Client.LayWorldMapRouteLayer(self.worldLayer)
    if not layer then return end
    self.worldLayer = layer
    if self.repaint then
        self.repaint = nil
        dots.Restart(pool)
    end
    -- Screen units: the canvas is `zoom` times its own size there.
    local wide, high = width * zoom.zoom, height * zoom.zoom
    dots.Begin(pool, layer, zoom.zoom, zoom.l * wide, zoom.t * high, (zoom.r - zoom.l) * wide,
        (zoom.b - zoom.t) * high, nil, uYard * wide)
    self:Trace(pool, function(n, w)
        return (u0 - w * uYard) * wide, (v0 - n * vYard) * high
    end, ground)
    dots.End(pool, Client.Now(), true)
    self.worldVisible = pool.count
end

-- Every frame of an open map with a route: drawn again once what it reads has changed,
-- else only its lights move.
function QuestRoute:FollowWorldMap()
    local now = Client.Now()
    if Client.worldMapMarkersHidden or not now then return end
    if not Client.IsWorldMapOpen() then
        self:Plan()
        return
    end
    local last, zoom = self.lastWorld, Client.GetWorldMapZoom()
    local stale = last.revision ~= self.revision or last.version ~= zoom.version
        or last.moveVersion ~= zoom.moveVersion
    if not stale and not (now >= (last.viewAt or 0) and now < (last.viewAt or 0) + VIEW_SECONDS) then
        last.viewAt = now
        local _, theirs = Client.GetUnrealMapRoute()
        local width, height = Client.GetWorldMapCanvasSize()
        local ground, player = Client.GetWorldMapGround(), self.player
        stale = last.theirs ~= theirs or last.width ~= width or last.height ~= height
            or last.shown ~= UQ:GetModule("WorldMapPins"):QuestMarkersShown()
            or last.areaId ~= UQ:GetModule("MapContext"):GetViewedZone(true)
            or last.ground ~= ground and (ground <= 0 or ground >= 1 or abs(last.ground - ground) >= 0.05)
            -- The player has gone on, at the speed the dots behind go out.
            or not player or not last.north
            or Distance(player.north, player.west, last.north, last.west) > 5
    end
    if stale then
        self:DrawWorldMap()
    else
        UQ:GetModule("RouteDots").Play(self.worldDots, now)
    end
end

-- Lifecycle -----------------------------------------------------------------------

function QuestRoute:GetStatus()
    return { state = self.state, points = self.path and size(self.path) or 0,
        world = self.worldVisible, minimap = self.minimapShown and self.minimapDots.count or 0 }
end

function QuestRoute:OnInit()
    UQ:DeclareCapability("questRoute", "unverified",
        "the dots and their layers reuse unrealMap's route, confirmed in game on the minimap 2027-01-02; "
        .. "this addon's own copy has not been seen in game yet")
end

function QuestRoute:OnEnable()
    local driver, dots = UQ:GetModule("Driver"), UQ:GetModule("RouteDots")
    -- The followed quest and its navigator do not exist without this feature.
    if not driver or not dots or not UQ:IsFeatureEnabled("mainQuestWaypoint") then
        return
    end
    self.minimapDots, self.worldDots = dots.New(64), dots.New(320)
    self.lastMinimap, self.lastWorld = {}, {}
    self.enabled = true
    driver:Schedule(PLAN_JOB, PLAN_INTERVAL, function() QuestRoute:Plan() end)
    driver:Schedule(MINIMAP_JOB, MINIMAP_INTERVAL, function() QuestRoute:DrawMinimap() end)
end
