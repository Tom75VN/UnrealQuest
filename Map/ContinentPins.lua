--[[
UnrealQuest / Map/ContinentPins.lua

What the world map draws while it shows a whole continent (Kalimdor or the
Eastern Kingdoms): every active quest's numbered POI, one per zone the quest
still has objectives in, and a yellow "?" wherever a quest is ready to hand in.
Nothing else -- no dots, areas, givers, grey turn-ins or patrol routes -- so a
continent costs a few dozen pooled frames however many quests are in the log.

This module only builds the scene: which numbers and "?" go where, in
continent UVs. Map/WorldMapPins.lua (RefreshContinent) owns the pools, places
the frames and keeps the hover, click, follow and focus behaviour the zone
view already has, so a number here is the same control as on a zone map.

GEOMETRY. The bundled database stores zone percentages and this client has no
API that places a zone coordinate on its continent (docs/CLIENT-COMPATIBILITY.md,
"continent projection"; GetWorldLocMapPosition projects onto the cosmic layer
only). The rectangles below are the Vanilla 1.12 WorldMapArea rows, the same
values unrealMap's terrain layer already aligns its atlas with: per zone the
west edge, north edge, width and height in world yards. Every width/height pair
matches Database/minimap.lua (GetZoneYards) for the same area id, which is what
ties each row to its area. The continent rows are the WorldMapArea continent
entries (the Eastern Kingdoms size is also Database/minimap.lua row 0). This is
data about the client, not an API result; the owner confirmed the markers on
their zones in game (2026-12-07, compat map.continent_world_quest_pins).

CAPITALS have no rectangle here. They are placed on their continent landmark
instead (Client.GetMapLandmarks, documented, unprobed), resolved to an area by
name like every other zone name, so a capital's markers all sit on its icon.

THE WHOLE WORLD (cosmic layer, continent 0) draws the same scene for every
zone of both continents, placed through the client's GetWorldLocMapPosition
(documented; its axis order is decided by CosmicOrder from its own answers).
Capitals have no landmark there and are left out. Numbers of one quest closer
than SAME_QUEST_MERGE merge, which matters most on that small map.
]]

local UQ = UnrealQuest
local Client = UQ.Client
local ContinentPins = UQ:NewModule("ContinentPins")

-- Quest numbers draw at this scale while the map is not zoomed and at full
-- size once unrealUI or unrealMap zooms it (Client.SetWorldMapPinUnzoomedScale).
-- The "?" keeps its size.
ContinentPins.NUMBER_SCALE = 0.75

-- Client continent ids (GetCurrentMapContinent): 1 Kalimdor, 2 Eastern Kingdoms.
-- { west edge, north edge, width, height } in world yards.
local CONTINENTS = {
    [1] = { 17066.6, 12799.9, 36799.81, 24533.2 },
    [2] = { 16000, 7466.6, 35199.9, 23466.6 },
}

-- [areaId] = { continent, west edge, north edge, width, height }.
local ZONES = {
    [36] = { 2, 783.33, 1500, 2800, 1866.67 },          -- Alterac Mountains
    [45] = { 2, -866.67, -133.33, 3600, 2400 },         -- Arathi Highlands
    [331] = { 1, 1700, 4672.92, 5766.67, 3843.75 },     -- Ashenvale
    [16] = { 1, -3277.08, 5341.67, 5070.83, 3381.25 },  -- Azshara
    [3] = { 2, -2079.17, -5889.58, 2487.5, 1658.33 },   -- Badlands
    [17] = { 1, 2622.92, 1612.5, 10133.33, 6756.25 },   -- The Barrens
    [4] = { 2, -1241.67, -10566.67, 3350, 2233.33 },    -- Blasted Lands
    [46] = { 2, -266.67, -7031.25, 2929.17, 1952.08 },  -- Burning Steppes
    [148] = { 1, 2941.67, 8333.33, 6550, 4366.67 },     -- Darkshore
    [41] = { 2, -833.33, -9866.67, 2500, 1666.67 },     -- Deadwind Pass
    [405] = { 1, 4233.33, 452.08, 4495.83, 2997.92 },   -- Desolace
    [1] = { 2, 1802.08, -3877.08, 4925, 3283.33 },      -- Dun Morogh
    [14] = { 1, -1962.5, 1808.33, 5287.5, 3525 },       -- Durotar
    [10] = { 2, 833.33, -9716.67, 2700, 1800 },         -- Duskwood
    [15] = { 1, -975, -2033.33, 5250, 3500 },           -- Dustwallow Marsh
    [139] = { 2, -2185.42, 3800, 3870.83, 2581.25 },    -- Eastern Plaguelands
    [12] = { 2, 1535.42, -7939.58, 3470.83, 2314.58 },  -- Elwynn Forest
    [361] = { 1, 1641.67, 7133.33, 5750, 3833.33 },     -- Felwood
    [357] = { 1, 5441.67, -2366.67, 6950, 4633.33 },    -- Feralas
    [267] = { 2, 1066.67, 400, 3200, 2133.33 },         -- Hillsbrad Foothills
    [47] = { 2, -1575, 1466.67, 3850, 2566.67 },        -- The Hinterlands
    [38] = { 2, -1993.75, -4487.5, 2758.33, 1839.58 },  -- Loch Modan
    [493] = { 1, -1381.25, 8491.67, 2308.33, 1539.58 }, -- Moonglade
    [215] = { 1, 2047.92, -272.92, 5137.5, 3425 },      -- Mulgore
    [44] = { 2, -1570.83, -8575, 2170.83, 1447.92 },    -- Redridge Mountains
    [51] = { 2, -322.92, -6100, 2231.25, 1487.5 },      -- Searing Gorge
    [1377] = { 1, 2537.5, -5958.33, 3483.33, 2322.92 }, -- Silithus
    [130] = { 2, 3450, 1666.67, 4200, 2800 },           -- Silverpine Forest
    [406] = { 1, 3245.83, 2916.67, 4883.33, 3256.25 },  -- Stonetalon Mountains
    [33] = { 2, 2220.83, -11168.75, 6381.25, 4254.17 }, -- Stranglethorn Vale
    [8] = { 2, -2222.92, -9620.83, 2293.75, 1529.17 },  -- Swamp of Sorrows
    [440] = { 1, -218.75, -5875, 6900, 4600 },          -- Tanaris
    [141] = { 1, 3814.58, 11831.25, 5091.67, 3393.75 }, -- Teldrassil
    [400] = { 1, -433.33, -3966.67, 4400, 2933.33 },    -- Thousand Needles
    [85] = { 2, 3033.33, 3837.5, 4518.75, 3012.5 },     -- Tirisfal Glades
    [490] = { 1, 533.33, -5966.67, 3700, 2466.67 },     -- Un'Goro Crater
    [28] = { 2, 416.67, 3366.67, 4300, 2866.67 },       -- Western Plaguelands
    [40] = { 2, 3016.67, -9400, 3500, 2333.33 },        -- Westfall
    [11] = { 2, -389.58, -2147.92, 4135.42, 2756.25 },  -- Wetlands
    [618] = { 1, -316.67, 8533.33, 7100, 4733.33 },     -- Winterspring
}

-- Caps per continent pass: a full quest log spread over many zones stays well
-- under them; they only bound a pathological log.
local MAX_NUMBERS = 60
local MAX_TURNINS = 40

-- Two numbers of one quest closer than this (map UV) read as one: objectives
-- either side of a zone border, or neighbouring zones on the small cosmic map.
local SAME_QUEST_MERGE = 0.015

local function NearSameQuest(numbers, quest, u, v)
    local index = 1
    local total = table.getn(numbers)
    while index <= total do
        local entry = numbers[index]
        if entry.quest == quest and math.abs(entry.x - u) < SAME_QUEST_MERGE
            and math.abs(entry.y - v) < SAME_QUEST_MERGE then
            return true
        end
        index = index + 1
    end
    return false
end

local function Database()
    return UQ:GetModule("Database")
end

local function MapContext()
    return UQ:GetModule("MapContext")
end

local function QuestTarget()
    return UQ:GetModule("QuestTarget")
end

-- The capitals' own 1.12 WorldMapArea rows, same layout as ZONES. Kept apart
-- so continent views still use their landmarks; only ToZonePercent reads these.
-- Each width and height matches Database/minimap.lua.
local CITIES = {
    [1497] = { 2, 873.19, 1877.95, 959.38, 640.11 },    -- Undercity
    [1519] = { 2, 1380.97, -8278.85, 1344.27, 896.36 }, -- Stormwind City
    [1537] = { 2, -713.59, -4569.24, 790.63, 527.61 },  -- Ironforge
    [1637] = { 1, -3680.60, 2273.88, 1402.61, 935.42 }, -- Orgrimmar
    [1638] = { 1, 516.67, -850, 1043.75, 695.83 },      -- Thunder Bluff
    [1657] = { 1, 2938.36, 10238.32, 1058.33, 705.71 }, -- Darnassus
}

-- Zone percentage to world yards: world X runs north (+) to south (-), world
-- Y west (+) to east (-).
local function ToWorld(zone, x, y)
    return zone[3] - y / 100 * zone[5], zone[2] - x / 100 * zone[4]
end

-- A point of one zone map, written as percentages of another's (outside 0..100
-- when it lies beyond that map), for measuring across a zone border. nil
-- between continents or without a rectangle for either area.
function ContinentPins:ToZonePercent(fromArea, x, y, toArea)
    local from = ZONES[fromArea] or CITIES[fromArea]
    local to = ZONES[toArea] or CITIES[toArea]
    if not from or not to or from[1] ~= to[1]
        or type(x) ~= "number" or type(y) ~= "number" then
        return nil
    end
    local worldX, worldY = ToWorld(from, x, y)
    return (to[2] - worldY) / to[4] * 100, (to[3] - worldX) / to[5] * 100
end

-- The other areas with a rectangle on `areaId`'s continent, in a stable order;
-- nil when `areaId` has none.
function ContinentPins:GetSameContinentAreas(areaId)
    local own = ZONES[areaId] or CITIES[areaId]
    if not own then
        return nil
    end
    local areaIds = {}
    local function Add(rows)
        local other, row
        for other, row in pairs(rows) do
            if other ~= areaId and row[1] == own[1] then
                table.insert(areaIds, other)
            end
        end
    end
    Add(ZONES)
    Add(CITIES)
    table.sort(areaIds)
    return areaIds
end

-- Zone percentage (0..100) to map UV (0..1) on `continent` (1 or 2, or 0 for
-- the cosmic map), or nil when the area has no rectangle there or the point
-- falls off the canvas.
function ContinentPins:Project(areaId, continent, x, y)
    local zone = ZONES[areaId]
    if not zone or type(x) ~= "number" or type(y) ~= "number" then
        return nil
    end
    if continent == 0 then
        return self:ProjectCosmic(zone, x, y)
    end
    local frame = CONTINENTS[continent]
    if not frame or zone[1] ~= continent then
        return nil
    end
    local worldX, worldY = ToWorld(zone, x, y)
    local u = (frame[1] - worldY) / frame[3]
    local v = (frame[2] - worldX) / frame[4]
    if u <= 0 or u >= 1 or v <= 0 or v >= 1 then
        return nil
    end
    return u, v
end

-- The cosmic map goes through the client's GetWorldLocMapPosition, whose map
-- ids are the world map ids (0 Eastern Kingdoms, 1 Kalimdor) and whose axis
-- order is undocumented. The order is accepted only if the answers draw both
-- continents north-up, Kalimdor west of the Eastern Kingdoms, inside the
-- canvas: Teldrassil above Tanaris and Tirisfal above Stranglethorn, each
-- pair further apart vertically than horizontally. A transposed or broken
-- answer fails that and the cosmic map draws nothing.
local COSMIC_MAP_ID = { [1] = 1, [2] = 0 }

local function CosmicRaw(zone, x, y, swapped)
    local worldX, worldY = ToWorld(zone, x, y)
    if swapped then
        return Client.GetWorldLocMapPosition(COSMIC_MAP_ID[zone[1]], worldY, worldX)
    end
    return Client.GetWorldLocMapPosition(COSMIC_MAP_ID[zone[1]], worldX, worldY)
end

local function NorthUp(northId, southId, swapped)
    local nu, nv = CosmicRaw(ZONES[northId], 50, 50, swapped)
    local su, sv = CosmicRaw(ZONES[southId], 50, 50, swapped)
    if not nu or not su or nu <= 0 or nu >= 1 or nv <= 0 or nv >= 1
        or su <= 0 or su >= 1 or sv <= 0 or sv >= 1 then
        return nil
    end
    if sv - nv <= math.abs(su - nu) then
        return nil
    end
    return nu
end

function ContinentPins:CosmicOrder()
    if self.cosmicOrder ~= nil then
        return self.cosmicOrder
    end
    local tries = { false, true }
    local index = 1
    while index <= 2 do
        local swapped = tries[index]
        local kalimdor = NorthUp(141, 440, swapped)
        local eastern = NorthUp(85, 33, swapped)
        if kalimdor and eastern and kalimdor < eastern then
            self.cosmicOrder = swapped
            UQ:DeclareCapability("cosmicMapPins", "verified",
                "GetWorldLocMapPosition answered north-up with " .. (swapped and "(y, x)" or "(x, y)")
                .. " world arguments; whole-world markers confirmed in game 2026-12-07")
            return swapped
        end
        index = index + 1
    end
    -- Not cached: the map may simply not have been initialized yet.
    return nil
end

function ContinentPins:ProjectCosmic(zone, x, y)
    local swapped = self:CosmicOrder()
    if swapped == nil then
        return nil
    end
    local u, v = CosmicRaw(zone, x, y, swapped)
    if not u or u <= 0 or u >= 1 or v <= 0 or v >= 1 then
        return nil
    end
    return u, v
end

function ContinentPins:HasZone(areaId, continent)
    local zone = ZONES[areaId]
    return zone ~= nil and (continent == 0 or zone[1] == continent)
end

-- The cosmic map's pseudo view: every zone with a rectangle, in a stable order.
function ContinentPins:GetCosmicView()
    if not self.cosmicView then
        local areaIds = {}
        local areaId
        for areaId in pairs(ZONES) do
            table.insert(areaIds, areaId)
        end
        table.sort(areaIds)
        self.cosmicView = { continent = 0, areaIds = areaIds }
    end
    return self.cosmicView
end

-- Area id -> { x, y } continent UV of that area's landmark, for the areas the
-- client lists on this continent that have no rectangle (the capitals). Read
-- once per rebuild; the landmark list is a property of the shown layer.
function ContinentPins:CollectLandmarkAreas(view)
    local found = {}
    local mapContext = MapContext()
    local landmarks = Client.GetMapLandmarks()
    if not mapContext or type(landmarks) ~= "table" then
        return found
    end
    local wanted = {}
    local index = 1
    local total = table.getn(view.areaIds)
    while index <= total do
        local areaId = view.areaIds[index]
        if not self:HasZone(areaId, view.continent) then
            wanted[areaId] = true
        end
        index = index + 1
    end
    index = 1
    total = table.getn(landmarks)
    while index <= total do
        local landmark = landmarks[index]
        local areaId = mapContext:ResolveAreaId(landmark.name)
        if areaId and wanted[areaId] and not found[areaId] then
            found[areaId] = { x = landmark.x, y = landmark.y }
        end
        index = index + 1
    end
    return found
end

-- The scene for one continent view. Returns two lists:
--   numbers  { quest, number, x, y }   one per (quest, zone) with objectives
--   turnIns  { point, x, y }           ready-to-hand-in points only
-- `wmp` is Map/WorldMapPins.lua, whose exported collectors decide content, so
-- a continent never disagrees with a zone map about which quest goes where.
function ContinentPins:BuildScene(wmp, view, quests, config)
    local numbers, turnIns = {}, {}
    local database = Database()
    local questTarget = QuestTarget()
    if not database or not questTarget or not view then
        return numbers, turnIns
    end
    local continent = view.continent
    -- The cosmic map has no capital landmarks to place by.
    local landmarks = {}
    if continent ~= 0 then
        landmarks = self:CollectLandmarkAreas(view)
    end
    local areaIds = view.areaIds
    local areaTotal = table.getn(areaIds)
    local questTotal = table.getn(quests)

    local questIndex = 1
    while questIndex <= questTotal and table.getn(numbers) < MAX_NUMBERS do
        local quest = quests[questIndex]
        if quest and quest.isComplete ~= 1 then
            local areaIndex = 1
            while areaIndex <= areaTotal and table.getn(numbers) < MAX_NUMBERS do
                local areaId = areaIds[areaIndex]
                local landmark = landmarks[areaId]
                if landmark or self:HasZone(areaId, continent) then
                    local locations, _, usedIds = wmp:CollectQuestLocations(
                        quest, areaId, false, config)
                    if usedIds > 0 and table.getn(locations) > 0 then
                        local u, v
                        if landmark then
                            u, v = landmark.x, landmark.y
                        else
                            local primary = questTarget:SelectPrimary(
                                questTarget:BuildComponents(locations))
                            if primary then
                                u, v = self:Project(areaId, continent, primary.x, primary.y)
                            end
                        end
                        if u and v and not NearSameQuest(numbers, quest, u, v) then
                            table.insert(numbers,
                                { quest = quest, number = questIndex, x = u, y = v })
                        end
                    end
                end
                areaIndex = areaIndex + 1
            end
        end
        questIndex = questIndex + 1
    end

    -- Only quests ready to hand in: the in-progress grey "?" is a zone-map
    -- detail. Collected per area with in-progress forced off.
    local ready = {}
    questIndex = 1
    while questIndex <= questTotal do
        local quest = quests[questIndex]
        if quest and quest.isComplete == 1 then
            table.insert(ready, quest)
        end
        questIndex = questIndex + 1
    end
    if table.getn(ready) == 0 then
        return numbers, turnIns
    end
    local areaIndex = 1
    while areaIndex <= areaTotal and table.getn(turnIns) < MAX_TURNINS do
        local areaId = areaIds[areaIndex]
        local landmark = landmarks[areaId]
        if landmark or self:HasZone(areaId, continent) then
            local points = wmp:CollectReadyTurnIns(database, ready, areaId, config)
            local pointIndex = 1
            local pointTotal = table.getn(points)
            while pointIndex <= pointTotal and table.getn(turnIns) < MAX_TURNINS do
                local point = points[pointIndex]
                local u, v
                if landmark then
                    u, v = landmark.x, landmark.y
                else
                    u, v = self:Project(areaId, continent, point.x, point.y)
                end
                if u and v then
                    table.insert(turnIns, { point = point, x = u, y = v })
                end
                pointIndex = pointIndex + 1
            end
        end
        areaIndex = areaIndex + 1
    end
    return numbers, turnIns
end

function ContinentPins:OnInit()
    UQ:DeclareCapability("continentMapPins", "verified",
        "continent views draw quest numbers and ready turn-ins through bundled Vanilla WorldMapArea zone rectangles (no client projection API); markers confirmed on their zones in game 2026-12-07 (compat map.continent_world_quest_pins); capitals use GetMapLandmarkInfo (documented, not checked)")
end
