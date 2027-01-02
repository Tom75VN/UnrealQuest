--[[
UnrealQuest / Map/MapGuide.lua

The one place "Show on map" sends the player to (Quest/DungeonWindow.lua): opens
the world map on its zone, zooms in on it with unrealMap (seamless map or not)
and marks it with an icon in a gold ring, over two lines saying which quest and
what to do there.

The mark stays, map closed or not, until that is done (the quest is taken,
finished or handed in), until the player clicks it, or until another one takes
its place. It draws even with the quest markers filtered out: it was asked for.
]]

local UQ = UnrealQuest
local Client = UQ.Client
local Art = Client.Art
local MapGuide = UQ:NewModule("MapGuide")

local DRAW_JOB = "map.guide"
local DRAW_INTERVAL = 0.25
local FOCUS_JOB = "map.guidefocus"
local FOCUS_INTERVAL = 0.05
-- The client lays the map out on its first frame and unrealMap lifts its canvas
-- on the next: zooming before that would measure the wrong place.
local FOCUS_DELAY = 0.1
-- After that long the map is taken as it is.
local FOCUS_LIMIT = 2
-- About this much ground is shown across the map, within these zooms.
local FOCUS_YARDS, ZOOM_MIN, ZOOM_MAX = 2200, 2, 4
local FLASH_SECONDS = 5.4

local RING_SIZE = 46
-- Above every other marker, under unrealMap's own buttons (+25).
local RING_LEVEL, ICON_LEVEL = 9, 12
local LINE_ONE, LINE_TWO, TEXT_PAD = 6, 21, 6
local TEXT_HEIGHT = 38
local GOLD = { 1, 0.82, 0.25 }
local WHITE = { 1, 1, 1 }
local PLATE = { 0.03, 0.04, 0.05, 0.88 }

local ICONS = "Interface\\AddOns\\unrealQuest\\media\\Textures\\Icons\\"
-- `icon` of a target -> texture, width, height.
local LOOKS = {
    take = { Client.AVAILABLE_QUEST_TEXTURE, 16, 27 },
    hand = { Client.COMPLETE_QUEST_TEXTURE, 16, 27 },
    work = { Client.MINIMAP_OBJECTIVE_TEXTURE, 16, 16 },
    dungeon = { ICONS .. "dungeon-entrance", 28, 28 },
    raid = { ICONS .. "raid-entrance", 28, 28 },
}

-- { areaId, x, y (percentages of that zone's map), questId, kind, icon, title,
-- text }; x and y nil when only the zone is known.
MapGuide.target = nil
MapGuide.worldVisible = 0

function MapGuide:Build()
    if self.icon then
        return true
    end
    local ring = Client.CreateWorldMapPin("GuideRing", 1, 1, 1)
    local icon = ring and Client.CreateWorldMapPin("Guide", 1, 1, 1)
    if not icon then
        return false
    end
    Client.SetWorldMapPinTexture(ring, Client.FOLLOWED_QUEST_CIRCLE_TEXTURE)
    Client.SetWorldMapPinFullOpacity(ring)
    Client.SetWorldMapPinMouseEnabled(ring, false)
    Client.SetWorldMapPinSize(ring, RING_SIZE, RING_SIZE)
    Client.RaiseWorldMapPin(ring, RING_LEVEL)
    Client.RaiseWorldMapPin(icon, ICON_LEVEL)
    -- Drawn by the icon's own frame, so they show and move with it.
    icon.unrealQuestPlate = Art.Solid(icon, "BACKGROUND", 0, 0, 1, TEXT_HEIGHT, PLATE)
    icon.unrealQuestTitle = Art.Label(icon, "GameFontNormal", 0, 0, GOLD, "TOP")
    icon.unrealQuestText = Art.Label(icon, "GameFontHighlight", 0, 0, WHITE, "TOP")
    Client.SetWorldMapPinHandlers(icon,
        function()
            Client.ShowMapTooltip(icon, MapGuide:TooltipLines())
        end,
        function()
            Client.HideMapTooltip(icon)
        end,
        function()
            Client.HideMapTooltip(icon)
            MapGuide:Clear()
        end)
    self.ring, self.icon = ring, icon
    return true
end

function MapGuide:TooltipLines()
    local target = self.target
    if not target then
        return {}
    end
    return {
        { text = target.title, r = GOLD[1], g = GOLD[2], b = GOLD[3] },
        { text = target.text, r = 1, g = 1, b = 1 },
        { text = UQ.L("GUIDE_REMOVE_HINT"), r = 0.6, g = 0.6, b = 0.6 },
    }
end

-- Writes the target's icon and texts; once per target.
function MapGuide:Dress()
    local target, icon = self.target, self.icon
    if self.dressed == target then
        return
    end
    self.dressed = target
    local look = LOOKS[target.icon] or LOOKS.take
    Client.SetWorldMapPinTexture(icon, look[1])
    if target.icon == "work" then
        Client.SetWorldMapPinColor(icon, GOLD[1], GOLD[2], GOLD[3])
    end
    Client.SetWorldMapPinSize(icon, look[2], look[3])
    -- Under the ring, whatever the icon's height.
    local under = -(RING_SIZE - look[3]) / 2 - 2
    local width = math.max(Art.Fit(icon.unrealQuestTitle, target.title, 300),
        Art.Fit(icon.unrealQuestText, target.text, 300))
    Client.SetObjectSize(icon.unrealQuestPlate, width + 2 * TEXT_PAD, TEXT_HEIGHT)
    Client.AnchorObject(icon.unrealQuestPlate, "TOP", icon, "BOTTOM", 0, under)
    Client.AnchorObject(icon.unrealQuestTitle, "TOP", icon, "BOTTOM", 0, under - LINE_ONE)
    Client.AnchorObject(icon.unrealQuestText, "TOP", icon, "BOTTOM", 0, under - LINE_TWO)
end

function MapGuide:HideMark()
    if self.worldVisible > 0 then
        Client.HideObject(self.ring)
        Client.HideObject(self.icon)
        self.worldVisible = 0
    end
end

-- Where the target is on the map now open, in canvas fractions; nil when its zone
-- is not on it.
function MapGuide:Point()
    local target, context = self.target, UQ:GetModule("MapContext")
    local areaId = context and context:GetViewedZone(true)
    if not target or not target.x or not areaId then
        return nil
    end
    local zones = UQ:GetModule("ContinentPins")
    local scene = zones and zones:SeamlessScene()
    if scene then
        local x, y = zones:ScenePoint(scene, target.areaId, target.x, target.y)
        return x, y
    end
    if areaId ~= target.areaId then
        return nil
    end
    return target.x / 100, target.y / 100
end

function MapGuide:DrawWorldMap()
    local x, y = self:Point()
    if not x or not self:Build() then
        self:HideMark()
        return
    end
    self:Dress()
    if not self.ring.unrealQuestFlashActive then
        Client.SetWorldMapPinAlpha(self.ring, 1)
        Client.SetWorldMapPinSize(self.ring, RING_SIZE, RING_SIZE)
    end
    Client.PositionWorldMapPin(self.ring, x, y)
    Client.PositionWorldMapPin(self.icon, x, y)
    self.worldVisible = 1
end

-- Nothing is placed while the markers are hidden for a moving map:
-- WorldMapPins:PrepareLayer and FinishMarkersAfterMove draw it again after.
function MapGuide:Refresh()
    if not self.target then
        self:HideMark()
        return
    end
    if Client.worldMapMarkersHidden then
        return
    end
    local pins = UQ:GetModule("WorldMapPins")
    local context = UQ:GetModule("MapContext")
    if Client.IsWorldMapOpen() == false then
        self.drawKey = nil
        return
    end
    local key = tostring(context and context:GetViewedZone(true))
        .. ":" .. (pins and pins:WorldLayerDrawKey() or "")
    if self.lastWorldDrawAt and key == self.drawKey and self.dressed == self.target then
        return
    end
    self.drawKey = key
    self.lastWorldDrawAt = Client.Now()
    self:DrawWorldMap()
end

-- The ring pulses with the quest's own markers (WorldMapPins:FlashQuest).
function MapGuide:AppendFlashTargets(targets, questId)
    if self.target and self.target.questId == questId and self.worldVisible > 0
        and Client.IsObjectShown(self.ring) then
        table.insert(targets, self.ring)
    end
end

-- Going there ---------------------------------------------------------------

local function OpenZone(areaId)
    local context = UQ:GetModule("MapContext")
    if not context then
        return false
    end
    local area, how = context:ShowAreas({ areaId })
    if how == "switched" then
        context:ParkView(area)
    end
    return area ~= nil
end

function MapGuide:Zoom()
    local x, y = self:Point()
    if not x then
        return false
    end
    local yards = UQ:GetModule("Database"):GetZoneYards(self.target.areaId)
    local across = type(yards) == "table" and yards[1] or 0
    return Client.ZoomWorldMapTo(x, y,
        math.max(ZOOM_MIN, math.min(ZOOM_MAX, across / FOCUS_YARDS)))
end

-- Zooms once the map is laid out, then pulses the mark once the markers are back.
function MapGuide:StepFocus()
    local focus, now = self.focus, Client.Now()
    local elapsed = focus and now and now - focus.at or FOCUS_LIMIT
    local late = elapsed < 0 or elapsed >= FOCUS_LIMIT
    if focus and not late then
        if elapsed < FOCUS_DELAY or Client.IsWorldMapOpen() == false then
            return
        end
        if not focus.zoomed then
            -- Something else may have chosen the zone meanwhile.
            focus.zoomed = not OpenZone(self.target.areaId) or not self.target.x
                or not Client.GetWorldMapFitHost() or self:Zoom()
            return
        end
        if Client.worldMapMarkersHidden then
            return
        end
    end
    self.focus = nil
    UQ:GetModule("Driver"):Unschedule(FOCUS_JOB)
    if focus and self.target then
        self.lastWorldDrawAt = nil
        self:Refresh()
        local pins = UQ:GetModule("WorldMapPins")
        if pins then
            pins:FlashQuest(self.target.questId)
        end
    end
end

-- Opens the map on `target` and marks it. False when the client has no map for its
-- zone; the mark then waits for the player to open one that holds it.
function MapGuide:Show(target)
    self.target = target
    self.lastWorldDrawAt = nil
    Client.OpenWorldMap()
    Client.HoldWorldMapView()
    local opened = OpenZone(target.areaId)
    local pins = UQ:GetModule("WorldMapPins")
    if pins then
        pins.dirty = true
        pins:Refresh()
    end
    self:Refresh()
    local driver = UQ:GetModule("Driver")
    if driver then
        driver:Schedule(DRAW_JOB, DRAW_INTERVAL, function()
            MapGuide:Refresh()
        end)
        if opened then
            self.focus = { at = Client.Now() }
            driver:Schedule(FOCUS_JOB, FOCUS_INTERVAL, function()
                MapGuide:StepFocus()
            end)
        end
    end
    return opened
end

function MapGuide:Clear()
    self.target, self.focus, self.dressed = nil, nil, nil
    self:HideMark()
    local driver = UQ:GetModule("Driver")
    if driver then
        driver:Unschedule(DRAW_JOB)
        driver:Unschedule(FOCUS_JOB)
    end
end

-- Drops the mark once what it asks for is done.
function MapGuide:Check()
    local target, model = self.target, UQ:GetModule("DungeonQuests")
    if not target or not model then
        return
    end
    local snapshot = model:Snapshot()
    local held = snapshot.active[target.questId]
    local done
    if target.kind == "work" then
        done = held ~= true
    elseif target.kind == "hand" then
        done = held ~= "complete"
    else
        done = held or snapshot.history and snapshot.history:IsDone(target.questId)
    end
    if done then
        self:Clear()
    end
end

function MapGuide:OnInit()
    UQ:DeclareCapability("worldMapGuide", "unverified",
        "the mark reuses the world-map pin surfaces; unrealMap's ZoomFitCanvas right after the map "
        .. "opens on desktop has not been confirmed in game")
end

function MapGuide:OnEnable()
    local state = UQ:GetModule("QuestState")
    if state then
        state:AddListener(function()
            MapGuide:Check()
        end)
    end
end
