--[[
UnrealQuest / Quest/DungeonWindow.lua

The "Dungeon quests" window (docs/DUNGEON-QUESTS.md). Left: every dungeon, or
every raid, as a card with its picture and how many of its quests this character
has done. Right: the selected one's banner, its quests with their status, then
the selected quest: what to do now and where, the earlier quests in order, its
objective and the items it rewards.

Opened by "/uq dungeons", by the button beside Filters in the world map header,
by the one in the Quest Log's header, and by a click on a dungeon or raid marker
of the world map (Map/NpcPins.lua). It is a UIParent child, which the fullscreen
map hides, so opening it closes the map and "Show on map" closes it.

On Android it is opened by the button in the mobile journal's header (or
"/uq dungeons") and draws nothing here: this module keeps the choice and the
words, Quest/MobileDungeons.lua is the page (self.view). The map header, Quest
Log and marker entries are desktop only.

It draws Quest/DungeonQuests.lua in the settings window's housing with
Client.Art. Parent visibility does not reach child frames on this client, so
every frame is in self.widgets and shown or hidden by hand; what a frame draws
itself (textures, texts) follows it.
]]

local UQ = UnrealQuest
local Client = UQ.Client
local Art = Client.Art
local DungeonWindow = UQ:NewModule("DungeonWindow")

-- No hyphens: the client mangles a widget name containing one.
local NAME = "UnrealQuestDungeons"
local WATCH_JOB = "dungeonwindow.refresh"
local WATCH_INTERVAL = 0.25
local HEADER_JOB = "dungeonwindow.header"
local HEADER_INTERVAL = 0.2
local HEADER_GAP = 8
local LOG_JOB = "dungeonwindow.questlog"

local BAR_GAP = 4
local THUMB_WIDTH, THUMB_HEIGHT = 88, 48
local CARD_TEXT = 104
local CARD_GAUGE = 104
local ART_INSET = 4
-- Inside the detail panel.
local PAD = 12
-- The band saying what to do now: its title, then the lines, and the map button.
local DO_TEXT = 20
local DO_MIN = 46
local FACT_GAP = 4
local FACT_LINES = 3
local LINE_HEIGHT, SMALL_LINE = 12, 10
local REWARD_SIZE, REWARD_PITCH = 36, 40
local REWARDS = 6

-- Where everything goes, in the content box under the header: tabs and 9 cards on
-- the left; on the right the banner (the art's own 4:1), 6 quests of 32, then the
-- selected quest.
local function Measure()
    local l = {}
    l.width, l.height = 920, 620
    l.edge, l.top = 20, 12
    l.listWidth, l.tabWidth, l.tabHeight = 268, 130, 30
    l.listTop, l.listRows, l.cardHeight, l.cardPitch = 50, 9, 58, 62
    l.questX, l.questWidth, l.bannerHeight = 320, 580, 145
    l.questRows, l.rowHeight = 6, 32
    l.questTop = l.top + l.bannerHeight + 8
    l.detailX, l.detailWidth = l.questX, l.questWidth
    l.detailTop = l.questTop + l.questRows * l.rowHeight + 8
    l.detailHeight = l.listTop + l.listRows * l.cardPitch - 4 - l.detailTop
    l.doTop, l.doLines, l.rule = 44, 3, 38
    l.factTop, l.factLabel, l.factValue = 102, 16, 136
    l.factWidth = l.detailWidth - l.factValue - 16
    l.rewardX, l.rewardGap = l.factValue, 8
    l.mapWidth, l.mapHeight = 150, 30
    l.listHeight = l.listRows * l.cardPitch - 4
    l.rewardTop = l.detailHeight - PAD - REWARD_SIZE
    return l
end

local GOLD = { 0.95, 0.73, 0.18 }
local WHITE = { 1, 1, 1 }
local SOFT = { 0.72, 0.72, 0.72 }
local DIM = { 0.50, 0.50, 0.50 }
local GREEN = { 0.25, 0.90, 0.35 }
local AMBER = { 0.96, 0.68, 0.04 }

-- Fill and line of a card, a row or a panel. The line is a tint: steel like the
-- window's own border at rest, old gold around what is read, gold when chosen.
local BRONZE = { 0.66, 0.53, 0.32 }
local LOOK = {
    normal = { { 0.09, 0.12, 0.15, 0.92 }, { 0.40, 0.46, 0.52 } },
    hover = { { 0.14, 0.18, 0.22, 0.95 }, BRONZE },
    selected = { { 0.27, 0.20, 0.07, 0.95 }, { 1.00, 0.76, 0.24 } },
    row = {},
    panel = { { 0.06, 0.08, 0.10, 0.92 }, BRONZE },
    banner = { { 0.04, 0.05, 0.06, 1 }, BRONZE },
}
local DO_FILL = { 0.27, 0.20, 0.07, 0.80 }
-- The bands of the quest list.
local STRIPES = { [0] = { 0.06, 0.08, 0.10, 0.92 }, { 0.09, 0.12, 0.15, 0.92 } }
local CARD_LINE, ROW_LINE = 0.8, 0.7

-- Status -> its colour in the list. The word and the icon carry the meaning.
local STATUS_COLORS = {
    ready = GREEN,
    active = AMBER,
    available = WHITE,
    item = WHITE,
    steps = SOFT,
    locked = SOFT,
    level = { 0.95, 0.45, 0.35 },
    skill = SOFT,
    closed = DIM,
    done = DIM,
}

-- Status -> its icon: path, cell, and width and height in a row. A lock where
-- none is named.
local MARK = { Client.AVAILABLE_QUEST_TEXTURE, nil, 13, 22 }
local LOCK = { Art.LOCK_TEXTURE, Art.LOCK, 15, 18 }
local STATUS_ICONS = {
    ready = { Client.COMPLETE_QUEST_TEXTURE, nil, 13, 22 },
    active = { Client.ACTIVE_QUEST_TEXTURE, nil, 13, 22 },
    available = MARK,
    item = MARK,
    done = { Art.TICK_TEXTURE, Art.TICK, 18, 17 },
}

DungeonWindow.window = nil
DungeonWindow.buildFailed = false
DungeonWindow.shown = false
DungeonWindow.dirty = false
DungeonWindow.instanceType = 0
DungeonWindow.mapId = nil
DungeonWindow.questId = nil
DungeonWindow.instanceOffset = 0
DungeonWindow.questOffset = 0
DungeonWindow.opens = 0
DungeonWindow.headerButton = nil
DungeonWindow.logButton = nil
DungeonWindow.layout = Measure()
-- Android: Quest/MobileDungeons.lua while it stands in for the window.
DungeonWindow.view = nil

local function Database()
    return UQ:GetModule("Database")
end

local function Model()
    return UQ:GetModule("DungeonQuests")
end

local function Config()
    return UQ:GetModule("Config")
end

local function SetShown(region, shown)
    if not region then
        return
    end
    if region.uuiParts then
        local index = 1
        while index <= table.getn(region.uuiParts) do
            SetShown(region.uuiParts[index], shown)
            index = index + 1
        end
    elseif shown then
        Client.ShowObject(region)
    else
        Client.HideObject(region)
    end
end

-- Texts ---------------------------------------------------------------------

local function StatusWord(status)
    local kind = status.status
    if kind == "ready" then
        return UQ.L("DUNGEON_STATUS_READY")
    elseif kind == "active" then
        return UQ.L("DUNGEON_STATUS_ACTIVE")
    elseif kind == "available" then
        return UQ.L("DUNGEON_STATUS_AVAILABLE")
    elseif kind == "item" then
        return UQ.L("DUNGEON_STATUS_ITEM")
    elseif kind == "steps" then
        return UQ.LN("DUNGEON_STEPS", status.steps)
    elseif kind == "locked" then
        return UQ.L("DUNGEON_STATUS_LOCKED")
    elseif kind == "level" then
        return UQ.L("DUNGEON_STATUS_LEVEL", tostring(status.level))
    elseif kind == "skill" then
        return UQ.L("DUNGEON_STATUS_SKILL")
    elseif kind == "done" then
        return UQ.L("DUNGEON_STATUS_DONE")
    end
    return UQ.L("DUNGEON_STATUS_CLOSED")
end

local function PlaceText(place)
    local database = Database()
    if place.areaId then
        local zone = database:GetZoneName(place.areaId)
        if zone then
            return UQ.L("DUNGEON_PLACE", place.name, zone,
                tostring(math.floor(place.x + 0.5)), tostring(math.floor(place.y + 0.5)))
        end
    elseif place.mapId then
        return place.name .. ", " .. database:GetInstanceName(place.mapId)
    end
    return place.name
end

local function LevelText(entry)
    if entry.low and entry.high then
        return UQ.L("NPC_INSTANCE_LEVELS", tostring(entry.low), tostring(entry.high))
    elseif entry.minimum then
        return UQ.L("NPC_INSTANCE_ENTRY", tostring(entry.minimum))
    end
    return ""
end

-- The zone of a dungeon's door, and its levels.
local function WhereText(entry)
    local where = entry and LevelText(entry) or ""
    local areaId = entry and Database():GetInstanceEntrance(entry.mapId)
    local zone = areaId and Database():GetZoneName(areaId)
    return zone and zone .. "  -  " .. where or where
end

local function QuestTitle(questId, quest)
    return UQ.GetQuestDisplayTitle(quest or questId) or tostring(questId)
end

-- The zone or instance of a place, without who is there; nil when unknown.
local function ZoneText(place)
    if place and place.areaId then
        return Database():GetZoneName(place.areaId)
    end
    return place and place.mapId and Database():GetInstanceName(place.mapId) or nil
end

-- A quest's status at the end of its row: where to take it, or what comes first.
local function RowWord(quest)
    local status = quest.status
    if status.status == "available" then
        local zone = ZoneText(Model():GetPlace(quest.questId, "start"))
        if zone then
            return UQ.L("DUNGEON_STATUS_TAKE", zone)
        end
    elseif status.status == "steps" then
        return UQ.L("DUNGEON_STATUS_FIRST", QuestTitle(status.nextId, status.quest))
    end
    return StatusWord(status)
end

-- What to do now, in a sentence (DungeonQuests:GetAction).
local function ActionText(action, title)
    local kind, first, place = action.kind, action.first, action.place
    local where = place and (place.name and PlaceText(place) or ZoneText(place))
    if where and kind == "work" then
        return first and UQ.L("DUNGEON_DO_WORK_FIRST", title, where)
            or UQ.L("DUNGEON_DO_WORK", where)
    elseif where and kind == "hand" then
        return first and UQ.L("DUNGEON_DO_HAND_FIRST", title, where)
            or UQ.L("DUNGEON_DO_HAND", where)
    elseif where and kind == "take" then
        return first and UQ.L("DUNGEON_DO_TAKE_FIRST", title, where)
            or UQ.L("DUNGEON_DO_TAKE", where)
    elseif where and kind == "item" then
        return first and UQ.L("DUNGEON_DO_ITEM_FIRST", title, where)
            or UQ.L("DUNGEON_DO_ITEM", where)
    elseif where and kind == "level" then
        return first and UQ.L("DUNGEON_DO_LEVEL_FIRST", tostring(action.level), title, where)
            or UQ.L("DUNGEON_DO_LEVEL", tostring(action.level), where)
    elseif first then
        return UQ.L("DUNGEON_DO_FIRST", title)
    elseif kind == "locked" then
        return UQ.L("DUNGEON_DO_LOCKED")
    elseif kind == "skill" then
        return UQ.L("DUNGEON_DO_SKILL")
    elseif kind == "closed" then
        return UQ.L("DUNGEON_DO_CLOSED")
    elseif kind == "done" then
        return UQ.L("DUNGEON_DO_DONE")
    elseif kind == "work" then
        return UQ.L("DUNGEON_DO_WORK_ANYWHERE")
    end
    return UQ.L("DUNGEON_DO_UNKNOWN")
end

-- Building ------------------------------------------------------------------

function DungeonWindow:Add(region)
    if region then
        table.insert(self.widgets, region)
    end
    return region
end

-- A clickable card, row or tab on `pane`: { button, box }, whose look follows
-- the cursor and PaintRow. `look`: at rest.
function DungeonWindow:BuildRow(pane, name, left, top, width, height, scale, look, onClick)
    local button = Art.Frame("Button", name, pane, left, top, width, height)
    if not button then
        return nil
    end
    local row = { button = button, look = look }
    row.box = Art.Panel(button, 0, 0, width, height, scale, LOOK[look][1], LOOK[look][2])
    Client.SetObjectScript(button, "OnClick", onClick)
    Client.SetObjectScript(button, "OnEnter", function()
        if row.look ~= "selected" then
            Art.PaintPanel(row.box, LOOK.hover[1], LOOK.hover[2])
        end
    end)
    Client.SetObjectScript(button, "OnLeave", function()
        Art.PaintPanel(row.box, LOOK[row.look][1], LOOK[row.look][2])
    end)
    return self:Add(button) and row
end

local function PaintRow(row, look)
    if row.look ~= look then
        row.look = look
        Art.PaintPanel(row.box, LOOK[look][1], LOOK[look][2])
    end
end

-- One dungeon: its picture, name, levels, and a gauge of the quests done.
function DungeonWindow:BuildCard(pane, index)
    local l = self.layout
    local row = self:BuildRow(pane, NAME .. "Instance" .. tostring(index),
        0, (index - 1) * l.cardPitch, l.listWidth, l.cardHeight, CARD_LINE, "normal", function()
            local entry = DungeonWindow.instances
                and DungeonWindow.instances[DungeonWindow.instanceOffset + index]
            if entry then
                DungeonWindow:SelectInstance(entry.mapId)
            end
        end)
    if not row then
        return nil
    end
    local button = row.button
    row.thumb = Art.Texture(button, "ARTWORK", 5, 5, THUMB_WIDTH, THUMB_HEIGHT)
    row.name = Art.Label(button, "GameFontHighlight", CARD_TEXT, 8, WHITE)
    row.levels = Art.Label(button, "GameFontHighlightSmall", CARD_TEXT, 24, SOFT)
    row.empty = Art.Label(button, "GameFontHighlightSmall", CARD_TEXT, 40, DIM)
    row.count = Art.Label(button, "GameFontHighlightSmall", l.listWidth - 10, 40, SOFT, "TOPRIGHT")
    row.gauge = Art.Gauge(button, CARD_TEXT, 39, CARD_GAUGE, 12, "BORDER", "ARTWORK")
    return row
end

-- One quest: status icon, level, title, status in words.
function DungeonWindow:BuildQuest(pane, index)
    local l = self.layout
    local top = (index - 1) * l.rowHeight
    local row = self:BuildRow(pane, NAME .. "Quest" .. tostring(index),
        0, top, l.questWidth, l.rowHeight, ROW_LINE, "row", function()
            local quest = DungeonWindow.quests
                and DungeonWindow.quests[DungeonWindow.questOffset + index]
            if quest then
                DungeonWindow:SelectQuest(quest.questId)
            end
        end)
    if not row then
        return nil
    end
    local button = row.button
    local middle = (l.rowHeight - LINE_HEIGHT) / 2
    row.stripe = Art.Solid(pane, "BACKGROUND", 0, top, l.questWidth,
        l.rowHeight, STRIPES[index - math.floor(index / 2) * 2])
    row.icon = Art.Texture(button, "ARTWORK", 12, 5, 13, 22)
    row.level = Art.Label(button, "GameFontHighlight", 44, middle, SOFT)
    row.title = Art.Label(button, "GameFontHighlight", 80, middle, WHITE)
    row.status = Art.Label(button, "GameFontHighlight", l.questWidth - 14, middle, WHITE,
        "TOPRIGHT")
    return row
end

-- One reward icon in the detail panel, its item's tooltip on hover.
function DungeonWindow:BuildReward(pane, index)
    local button = Art.Frame("Button", NAME .. "Reward" .. tostring(index), pane,
        self.layout.rewardX, self.layout.rewardTop, REWARD_SIZE, REWARD_SIZE, 2)
    if not button then
        return nil
    end
    local slot = { button = self:Add(button) }
    slot.box = Art.Box(button, 0, 0, REWARD_SIZE, REWARD_SIZE, { 0, 0, 0, 1 }, SOFT)
    slot.icon = Art.Texture(button, "ARTWORK", 2, 2, REWARD_SIZE - 4, REWARD_SIZE - 4)
    slot.count = Art.Label(button, "NumberFontNormal", REWARD_SIZE - 3, REWARD_SIZE - 3, WHITE,
        "BOTTOMRIGHT")
    Client.SetObjectScript(button, "OnEnter", function()
        if slot.itemId then
            Client.ShowItemTooltip(button, slot.itemId,
                { { text = UQ.L("DUNGEON_REWARD_LOADING") } })
        end
    end)
    Client.SetObjectScript(button, "OnLeave", function()
        Client.HideItemCompare()
        Client.HideMapTooltip(button)
    end)
    return slot
end

function DungeonWindow:Pane(name, x, y, width, height)
    return self:Add(Art.Frame("Frame", NAME .. name, self.content, x, y, width, height))
end

function DungeonWindow:BuildList()
    local content = self.content
    local l = self.layout
    self.tabs = {}
    local function Tab(instanceType, name, key, icon)
        local tab = self:BuildRow(content, NAME .. name,
            l.edge + instanceType * (l.tabWidth + 8),
            l.top, l.tabWidth, l.tabHeight, ROW_LINE, "normal", function()
                DungeonWindow:SelectType(instanceType)
            end)
        if tab then
            local texture = Art.Texture(tab.button, "ARTWORK", 0, 0, 22, 22)
            Art.SetIcon(texture, tab.button,
                "Interface\\AddOns\\unrealQuest\\media\\Textures\\Icons\\" .. icon, nil, 19,
                l.tabHeight / 2, 22, 22)
            tab.label = Art.Label(tab.button, "GameFontHighlight", 36, l.tabHeight / 2, WHITE,
                "LEFT")
            Art.Fit(tab.label, UQ.L(key), l.tabWidth - 36 - 8)
        end
        self.tabs[instanceType] = tab
    end
    Tab(0, "TabDungeons", "DUNGEON_TAB_DUNGEONS", "dungeon-entrance")
    Tab(1, "TabRaids", "DUNGEON_TAB_RAIDS", "raid-entrance")

    local pane = self:Pane("List", l.edge, l.listTop, l.listWidth, l.listHeight)
    self:Add(Art.Wheel(pane, function(step)
        DungeonWindow:ScrollInstances(step)
    end))
    self.instanceRows = {}
    local index = 1
    while index <= l.listRows do
        self.instanceRows[index] = self:BuildCard(pane, index)
        index = index + 1
    end
    self.instanceBar = self:Add(Art.ScrollBar(content, NAME .. "ListBar",
        l.edge + l.listWidth + BAR_GAP, l.listTop, l.listHeight, function(offset)
            DungeonWindow.instanceOffset = offset
            DungeonWindow:DrawInstances()
        end))
end

function DungeonWindow:BuildBanner()
    local l = self.layout
    local width, height = l.questWidth, l.bannerHeight
    local banner = self:Pane("Banner", l.questX, l.top, width, height)
    Art.Panel(banner, 0, 0, width, height, 1, LOOK.banner[1], LOOK.banner[2], "ARTWORK")
    -- Under the line, whose cut corners hide its own.
    self.art = Art.Texture(banner, "BORDER", ART_INSET, ART_INSET, width - 2 * ART_INSET,
        height - 2 * ART_INSET)
    local x = 18
    self.title = Art.Label(banner, "GameFontNormalLarge", x, 18, GOLD)
    self.where = Art.Label(banner, "GameFontHighlight", x, 44, WHITE)
    self.doneLabel = Art.Label(banner, "GameFontHighlight", x, 86, SOFT)
    -- A frame of its own, over the art: four layers do not hold both.
    local gauge = math.min(230, width - 2 * x)
    local box = self:Add(Art.Frame("Frame", NAME .. "Done", banner, x, 106, gauge, 18))
    self.gauge = Art.Gauge(box, 0, 0, gauge, 18, "BACKGROUND", "BORDER",
        Art.Label(box, "GameFontHighlight", gauge / 2, 9, WHITE, "CENTER"))
end

function DungeonWindow:BuildDetail()
    local l = self.layout
    local width = l.detailWidth
    local pane = self:Pane("Detail", l.detailX, l.detailTop, width, l.detailHeight)
    self.detail = pane
    Art.Panel(pane, 0, 0, width, l.detailHeight, 1, LOOK.panel[1], LOOK.panel[2])
    self.detailIcon = Art.Texture(pane, "ARTWORK", 14, 8, 14, 24)
    self.detailTitle = Art.Label(pane, "GameFontNormalLarge", 44, 12, GOLD)
    self.detailStatus = Art.Label(pane, "GameFontHighlight", width - 16, 14, WHITE, "TOPRIGHT")
    Art.Solid(pane, "BORDER", PAD, l.rule, width - 2 * PAD, 1,
        { 0.45, 0.36, 0.16, 1 })
    self.doBand = Art.Solid(pane, "BORDER", PAD, l.doTop, width - 2 * PAD, DO_MIN, DO_FILL)
    self.doLabel = Art.Label(pane, "GameFontHighlight", DO_TEXT, l.doTop + 6, GOLD)
    self.doText = Art.Label(pane, "GameFontHighlight", DO_TEXT, l.doTop + 22, WHITE)
    self.facts = {}
    local index = 1
    while index <= FACT_LINES + 1 do
        self.facts[index] = {
            label = Art.Label(pane, "GameFontHighlight", l.factLabel, l.factTop, SOFT),
            value = Art.Label(pane, "GameFontHighlight", l.factValue, l.factTop, WHITE),
        }
        index = index + 1
    end
    -- The few objectives too long for the panel, in the small font.
    self.goalSmall = Art.Label(pane, "GameFontHighlightSmall", l.factValue, l.factTop, WHITE)
    -- In place of the quests and the panel where there is none.
    self.empty = Art.Label(self.content, "GameFontHighlight",
        (l.questX + l.width - l.edge) / 2,
        (l.questTop + l.detailTop + l.detailHeight) / 2, SOFT, "CENTER")
    local captionTop = l.rewardTop + 12
    self.rewardLabel = Art.Label(pane, "GameFontHighlight", l.factLabel, captionTop, SOFT)
    self.choiceLabel = Art.Label(pane, "GameFontHighlight", l.factValue, captionTop, SOFT)
    self.rewards = {}
    index = 1
    while index <= REWARDS do
        self.rewards[index] = self:BuildReward(pane, index)
        index = index + 1
    end
    self.mapButton = self:Add(Client.CreateRedButton(pane, NAME .. "Map",
        UQ.L("DUNGEON_SHOW_ON_MAP"), l.mapWidth, function()
            DungeonWindow:ShowOnMap()
        end, l.mapHeight))
    if self.mapButton then
        Client.RaiseMobileJournalObject(self.mapButton, pane, 2)
    end
end

function DungeonWindow:Build()
    if self.window or self.buildFailed then
        return self.window ~= nil
    end
    local header = Client.GetSettingsMetrics()
    local l = self.layout
    local window = Client.CreateSettingsWindow(NAME, l.width, l.height + header, 0)
    local content = window and Client.CreateSettingsContent(window, NAME .. "Content", 0, 0)
    if not content then
        self.buildFailed = true
        return false
    end
    self.window = window
    self.content = content
    self.widgets = {}
    self:Add(content)
    Client.SetSettingsTitle(window, UQ.L("DUNGEON_TITLE"))

    local closeSize = 24
    local handle = self:Add(Client.CreateSettingsHandle(window, NAME .. "Handle", 40))
    if handle then
        Client.SetObjectScript(handle, "OnDragStart", function()
            Client.StartFrameDrag(window)
        end)
        Client.SetObjectScript(handle, "OnDragStop", function()
            Client.StopFrameDrag(window)
            DungeonWindow:CapturePosition()
        end)
    end
    local close = self:Add(Client.CreateCornerCloseButton(window, NAME .. "Close", closeSize,
        function()
            DungeonWindow:Close()
        end))
    if close then
        Client.AnchorObject(close, "CENTER", window, "TOPRIGHT", -closeSize / 2 - 10, -header / 2)
    end

    self:BuildList()
    self:BuildBanner()
    local pane = self:Pane("Quests", l.questX, l.questTop, l.questWidth,
        l.questRows * l.rowHeight)
    self:Add(Art.Wheel(pane, function(step)
        DungeonWindow:ScrollQuests(step)
    end))
    self.questRows = {}
    local index = 1
    while index <= l.questRows do
        self.questRows[index] = self:BuildQuest(pane, index)
        index = index + 1
    end
    self.questBar = self:Add(Art.ScrollBar(pane, NAME .. "QuestBar", l.questWidth - Art.BAR.width,
        0, l.questRows * l.rowHeight, function(offset)
            DungeonWindow.questOffset = offset
            DungeonWindow:DrawQuests()
        end))
    self:BuildDetail()
    self:ApplyPosition()
    return true
end

-- Position: the settings window's rule, UIParent-relative numbers only.
function DungeonWindow:ApplyPosition()
    local config = Config()
    local point = config:Get("dungeonPoint")
    local applied, x, y, moved = Client.SetFrameAnchor(self.window, point, "UIParent",
        config:Get("dungeonRelativePoint"), config:Get("dungeonX"), config:Get("dungeonY"))
    if applied and moved then
        config:Set("dungeonX", x)
        config:Set("dungeonY", y)
    end
end

function DungeonWindow:CapturePosition()
    local point, _, relativePoint, x, y = Client.GetFrameAnchor(self.window)
    if type(point) ~= "string" or type(x) ~= "number" or type(y) ~= "number" then
        return
    end
    local config = Config()
    config:Set("dungeonPoint", point)
    config:Set("dungeonRelativePoint", type(relativePoint) == "string" and relativePoint or point)
    config:Set("dungeonX", x)
    config:Set("dungeonY", y)
    self:ApplyPosition()
end

-- Choosing ------------------------------------------------------------------

function DungeonWindow:SelectType(instanceType)
    if self.instanceType ~= instanceType then
        self.instanceType = instanceType
        self.mapId, self.questId = nil, nil
        self.instanceOffset, self.questOffset, self.reveal = 0, 0, true
    end
    self:Refresh()
end

function DungeonWindow:SelectInstance(mapId)
    if self.mapId ~= mapId then
        self.mapId, self.questId, self.questOffset = mapId, nil, 0
    end
    self:Refresh()
end

function DungeonWindow:SelectQuest(questId)
    self.questId = questId
    self:Refresh()
end

-- Moves a list by whole lines, kept inside it.
local function Clamp(offset, shown, total)
    return math.max(0, math.min(offset, total - shown))
end

function DungeonWindow:ScrollInstances(step)
    local offset = Clamp(self.instanceOffset + step, self.layout.listRows,
        table.getn(self.instances or {}))
    if offset ~= self.instanceOffset then
        self.instanceOffset = offset
        self:DrawInstances()
    end
end

function DungeonWindow:ScrollQuests(step)
    local offset = Clamp(self.questOffset + step, self.layout.questRows,
        table.getn(self.quests or {}))
    if offset ~= self.questOffset then
        self.questOffset = offset
        self:DrawQuests()
    end
end

-- The dungeon or raid the player is standing in, or nil.
local function CurrentInstance()
    local mapContext = UQ:GetModule("MapContext")
    if not mapContext then
        return nil
    end
    local _, areaId, how = mapContext:GetStandingZone()
    return how == "instance" and mapContext:GetInstanceMapForArea(areaId) or nil
end

-- The first entry whose recommended levels include the character's, else the
-- last one it is not too low for.
local function EntryForLevel(entries)
    local level = Client.GetPlayerLevel() or 1
    local choice = entries[1]
    local index = 1
    while index <= table.getn(entries) do
        local entry = entries[index]
        if entry.low and entry.high and level >= entry.low and level <= entry.high then
            return entry
        end
        if (entry.low or entry.minimum or 0) <= level then
            choice = entry
        end
        index = index + 1
    end
    return choice
end

-- Drawing -------------------------------------------------------------------

function DungeonWindow:DrawCard(row, entry)
    local room = self.layout.listWidth - CARD_TEXT - 8
    local mine = entry.total > 0
    local selected = entry.mapId == self.mapId
    local complete = mine and entry.done == entry.total
    PaintRow(row, selected and "selected" or "normal")
    local art = UQ:GetModule("JournalArtResolver")
    Client.SetMobileJournalZoneArt(row.thumb, art and art:InstanceArt(entry.mapId), THUMB_WIDTH,
        THUMB_HEIGHT)
    Art.Tint(row.thumb, mine and WHITE or { 0.35, 0.35, 0.35 })
    Art.Fit(row.name, entry.name, room)
    Art.Color(row.name, selected and GOLD or mine and WHITE or DIM)
    Art.Fit(row.levels, LevelText(entry), room)
    Art.Fit(row.empty, mine and "" or UQ.L("DUNGEON_EMPTY_SHORT"), room)
    Client.SetSettingsBodyText(row.count,
        mine and tostring(entry.done) .. "/" .. tostring(entry.total) or "")
    Art.Color(row.count, complete and GREEN or SOFT)
    Art.SetGauge(row.gauge, mine and entry.done / entry.total or nil,
        complete and "green" or "orange")
end

function DungeonWindow:DrawInstances()
    local entries = self.instances
    local total = table.getn(entries)
    local shown = self.layout.listRows
    self.instanceOffset = Clamp(self.instanceOffset, shown, total)
    local index = 1
    while index <= shown do
        local row, entry = self.instanceRows[index], entries[self.instanceOffset + index]
        SetShown(row and row.button, entry ~= nil)
        if row and entry then
            self:DrawCard(row, entry)
        end
        index = index + 1
    end
    Art.SetScrollBar(self.instanceBar, self.instanceOffset, shown, total)
    index = 0
    while index <= 1 do
        local tab = self.tabs[index]
        if tab then
            PaintRow(tab, self.instanceType == index and "selected" or "normal")
            Art.Color(tab.label, self.instanceType == index and GOLD or WHITE)
        end
        index = index + 1
    end
end

function DungeonWindow:DrawBanner(entry, done, total)
    local art = UQ:GetModule("JournalArtResolver")
    local l = self.layout
    Client.SetMobileJournalZoneArt(self.art, entry and art and art:InstanceArt(entry.mapId),
        l.questWidth - 2 * ART_INSET, l.bannerHeight - 2 * ART_INSET)
    -- The picture's subject is in its right half.
    local room = l.questWidth / 2 + 30
    Art.Fit(self.title, entry and entry.name or "", room)
    Art.Fit(self.where, WhereText(entry), room)
    Client.SetSettingsBodyText(self.doneLabel, total > 0 and UQ.L("DUNGEON_QUESTS_DONE") or "")
    Art.SetGauge(self.gauge, total > 0 and done / total or nil,
        done == total and "green" or "orange", tostring(done) .. " / " .. tostring(total))
end

-- Draws a status icon centred on x, y; `scale` over its size in a row.
local function DrawStatusIcon(texture, owner, status, x, y, scale)
    local icon = STATUS_ICONS[status] or LOCK
    Art.SetIcon(texture, owner, icon[1], icon[2], x, y, icon[3] * scale, icon[4] * scale)
end

function DungeonWindow:DrawQuests()
    local quests = self.quests
    local total = table.getn(quests)
    local l = self.layout
    local shown, height = l.questRows, l.rowHeight
    self.questOffset = Clamp(self.questOffset, shown, total)
    -- The scroll bar takes the end of the rows.
    local right = l.questWidth - (total > shown and Art.BAR.width + 4 or 0)
    local index = 1
    while index <= shown do
        local row, quest = self.questRows[index], quests[self.questOffset + index]
        SetShown(row and row.button, quest ~= nil)
        SetShown(row and row.stripe, quest ~= nil)
        if row and quest then
            local kind = quest.status.status
            local selected = quest.questId == self.questId
            if row.right ~= right then
                row.right = right
                Client.SetObjectSize(row.button, right, height)
                Client.AnchorObject(row.status, "TOPRIGHT", row.button, "TOPLEFT", right - 14,
                    -(height - LINE_HEIGHT) / 2)
                Client.SetObjectSize(row.stripe, right, height)
                Art.PlacePanel(row.box, 0, 0, right, height)
            end
            -- The band would show behind the cut corners.
            SetShown(row.stripe, not selected)
            PaintRow(row, selected and "selected" or "row")
            DrawStatusIcon(row.icon, row.button, kind, 22, height / 2, 1)
            Client.SetSettingsBodyText(row.level, UQ.FormatQuestLevel(quest.level, quest.questId))
            local taken = Art.Fit(row.status, RowWord(quest), l.questWidth / 2)
            Art.Color(row.status, STATUS_COLORS[kind])
            Art.Fit(row.title, quest.title, right - 80 - taken - 30)
            Art.Color(row.title, selected and GOLD
                or (kind == "done" or kind == "closed") and DIM or WHITE)
        end
        index = index + 1
    end
    Art.SetScrollBar(self.questBar, self.questOffset, shown, total)
end

-- Writes one line of the detail at `top`, in `color` or white; returns where the
-- next one goes.
local function PlaceFact(self, index, label, value, top, most, color)
    local fact = self.facts[index]
    local l = self.layout
    Client.AnchorObject(fact.label, "TOPLEFT", self.detail, "TOPLEFT", l.factLabel, -top)
    Client.AnchorObject(fact.value, "TOPLEFT", self.detail, "TOPLEFT", l.factValue, -top)
    if value == "" then
        Client.SetSettingsBodyText(fact.label, "")
        Art.Wrap(fact.value, "", l.factWidth, 1)
        return top
    end
    Art.Fit(fact.label, label, l.factValue - l.factLabel - 8)
    Art.Color(fact.value, color or WHITE)
    local lines, short = Art.Wrap(fact.value, value, l.factWidth, math.max(0, most))
    return top + lines * LINE_HEIGHT + FACT_GAP, short
end

function DungeonWindow:DrawRewards(row)
    local l = self.layout
    local rewards = row and Database():GetDungeonQuestRewards(row.questId) or {}
    local total = table.getn(rewards)
    Art.Fit(self.rewardLabel, total == 0 and "" or UQ.L(rewards[1].choice
        and "DUNGEON_LABEL_CHOICE" or "DUNGEON_LABEL_REWARDS"), l.factValue - l.factLabel - 8)
    local x = l.rewardX
    local given = false
    Client.SetSettingsBodyText(self.choiceLabel, "")
    local index = 1
    while index <= REWARDS do
        local slot, reward = self.rewards[index], rewards[index]
        SetShown(slot and slot.button, reward ~= nil)
        if slot and reward then
            if reward.choice and given then
                -- Both kinds: the words part what is given from the choice.
                Client.AnchorObject(self.choiceLabel, "TOPLEFT", self.detail, "TOPLEFT", x + 4,
                    -(l.rewardTop + 12))
                x = x + 16 + Art.Fit(self.choiceLabel, UQ.L("DUNGEON_LABEL_CHOICE"), 100)
            end
            given = not reward.choice
            slot.itemId = reward.itemId
            Client.AnchorObject(slot.button, "TOPLEFT", self.detail, "TOPLEFT", x, -l.rewardTop)
            local red, green, blue = Client.GetItemQualityRGB(reward.quality)
            Art.PaintBox(slot.box, { 0, 0, 0, 1 }, { red, green, blue })
            Art.SetIcon(slot.icon, slot.button, reward.icon or Client.ITEM_FALLBACK_ICON, Art.ICON,
                REWARD_SIZE / 2, REWARD_SIZE / 2, REWARD_SIZE - 4, REWARD_SIZE - 4)
            Client.SetSettingsBodyText(slot.count,
                reward.count > 1 and tostring(reward.count) or "")
            if not Client.GetItemDisplayInfo(reward.itemId) then
                -- Asked once per item: the tooltip needs the client to know it.
                self.asked = self.asked or {}
                if not self.asked[reward.itemId] then
                    self.asked[reward.itemId] = true
                    Client.RequestItemCache(reward.itemId)
                end
            end
            x = x + REWARD_PITCH
        end
        index = index + 1
    end
    return total > 0
end

-- The band: what to do now, with the button that shows where. Returns its height.
function DungeonWindow:DrawAction(sentence)
    local target = self.target
    local l = self.layout
    -- The map button is beside the text.
    local room = l.detailWidth - PAD - DO_TEXT - 8 - (target and l.mapWidth + 8 or 0)
    Client.SetSettingsBodyText(self.doLabel, sentence ~= "" and UQ.L("DUNGEON_LABEL_NOW") or "")
    local lines = Art.Wrap(self.doText, sentence, room, l.doLines)
    local height = math.max(DO_MIN, 22 + lines * LINE_HEIGHT + 6)
    Client.SetObjectSize(self.doBand, l.detailWidth - 2 * PAD, height)
    SetShown(self.mapButton, target ~= nil)
    if self.mapButton then
        Client.AnchorObject(self.mapButton, "TOPRIGHT", self.detail, "TOPRIGHT", -PAD - 8,
            -(l.doTop + (height - l.mapHeight) / 2))
    end
    return height
end

-- The earlier quests, numbered in the order to do them, the chosen one last. The
-- band already says where the first one is. `most` lines at most, all without.
local function OrderFacts(status, facts, most)
    local order = status.order
    local total = table.getn(order)
    local shown = (not most or total <= most) and total or most - 1
    local index = 1
    while index <= shown do
        table.insert(facts, { label = index == 1 and UQ.L("DUNGEON_LABEL_ORDER") or "",
            value = tostring(index) .. ". "
                .. QuestTitle(order[index], index == 1 and status.quest or nil),
            color = index == 1 and GOLD or SOFT, most = 1 })
        index = index + 1
    end
    if shown < total then
        table.insert(facts, { label = "", value = UQ.LN("DUNGEON_MORE_STEPS", total - shown),
            color = SOFT, most = 1 })
    end
end

-- The selected quest in words: { word, sentence, facts, objective }, all empty
-- without one, with self.target and self.action for the map button. `most`:
-- OrderFacts.
function DungeonWindow:Describe(row, most)
    local detail = { word = "", sentence = "", facts = {}, objective = "" }
    self.target, self.action = nil, nil
    if not row then
        return detail
    end
    local function Fact(label, value)
        if value then
            table.insert(detail.facts, { label = label, value = value, most = 2 })
        end
    end
    local status = row.status
    local model = Model()
    detail.word = status.status == "available" and UQ.L("DUNGEON_STATUS_NOT_TAKEN")
        or StatusWord(status)
    self.target, self.action = self:MapTarget(row)
    detail.sentence = ActionText(self.action, QuestTitle(self.action.questId, status.quest))
    if status.status == "steps" then
        OrderFacts(status, detail.facts, most)
    else
        -- The band already says where to take it or hand it in.
        local start = not self.action.place and model:GetPlace(row.questId, "start")
        local finish = self.action.kind ~= "hand" and model:GetPlace(row.questId, "end")
        start = start and PlaceText(start) or nil
        finish = finish and PlaceText(finish) or nil
        if start and start == finish then
            Fact(UQ.L("DUNGEON_LABEL_START_AND_END"), start)
        else
            Fact(UQ.L("DUNGEON_LABEL_START"), start)
            Fact(UQ.L("DUNGEON_LABEL_END"), finish)
        end
    end
    local own = status.status ~= "steps" and status.quest or row.questId
    detail.objective = Database():GetQuestDisplayText(own, "O")
        or Database():GetQuestFormattedText(row.questId, "O") or ""
    return detail
end

function DungeonWindow:DrawDetail(row)
    local detail = self:Describe(row, FACT_LINES)
    local facts, objective = detail.facts, detail.objective
    if row then
        DrawStatusIcon(self.detailIcon, self.detail, row.status.status, 24, 20, 1.1)
        Art.Color(self.detailStatus, STATUS_COLORS[row.status.status])
    end
    SetShown(self.detail, row ~= nil)
    Client.SetSettingsBodyText(self.empty, row and "" or UQ.L("DUNGEON_EMPTY"))
    local l = self.layout
    local width = l.detailWidth
    local taken = Art.Fit(self.detailStatus, detail.word, width / 2)
    Art.Fit(self.detailTitle, row and row.title or "", width - 44 - taken - 32)

    local rewards = self:DrawRewards(row)
    local top = l.doTop + self:DrawAction(detail.sentence) + 8
    local bottom = rewards and l.rewardTop - l.rewardGap or l.detailHeight - PAD
    if self:DrawFacts(facts, objective, top, bottom) and row.status.order then
        -- A long goal: the order on one line leaves it the room.
        local line, index = "", 1
        while index <= table.getn(facts) do
            line = line .. (index > 1 and "  " or "") .. facts[index].value
            index = index + 1
        end
        self:DrawFacts({ { label = facts[1].label, value = line, color = GOLD, most = 1 } },
            objective, top, bottom)
    end
end

-- The facts, then the goal, between `top` and `bottom` of the detail. Whether the
-- goal is cut.
function DungeonWindow:DrawFacts(facts, objective, top, bottom)
    local index = 1
    while index <= FACT_LINES do
        local fact = facts[index] or { label = "", value = "" }
        top = PlaceFact(self, index, fact.label, fact.value, top, fact.most, fact.color)
        index = index + 1
    end
    local goal = UQ.L("DUNGEON_LABEL_GOAL")
    local l = self.layout
    local _, short = PlaceFact(self, FACT_LINES + 1, goal, objective, top,
        math.floor((bottom - top) / LINE_HEIGHT))
    if short then
        Art.Wrap(self.facts[FACT_LINES + 1].value, "", l.factWidth, 1)
        Client.AnchorObject(self.goalSmall, "TOPLEFT", self.detail, "TOPLEFT", l.factValue,
            -top)
    end
    local _, cut = Art.Wrap(self.goalSmall, short and objective or "", l.factWidth,
        math.max(0, math.floor((bottom - top) / SMALL_LINE)))
    return cut
end

-- Reads the model for the current choice, completing it where it is missing.
-- Returns the chosen instance, its place in self.instances, the chosen quest and
-- how many quests are done. `reuse`: what was read for the same choice still
-- holds unless the log or the character's level changed (every dungeon's quests
-- are walked otherwise).
function DungeonWindow:Load(reuse)
    local level = Client.GetPlayerLevel()
    reuse = reuse and not self.dirty and self.loadedLevel == level
    self.dirty, self.loadedLevel = false, level
    local snapshot = nil
    local entries = self.instances
    if not reuse or self.loadedType ~= self.instanceType then
        snapshot = Model():Snapshot()
        entries = Model():GetInstances(self.instanceType, snapshot)
        self.instances, self.loadedType = entries, self.instanceType
    end
    if not self.mapId and entries[1] then
        self.mapId = EntryForLevel(entries).mapId
    end
    local entry, position = nil, nil
    local index = 1
    while index <= table.getn(entries) do
        if entries[index].mapId == self.mapId then
            entry, position = entries[index], index
        end
        index = index + 1
    end
    local quests, done = self.quests, self.loadedDone
    if not entry then
        quests, done = {}, 0
    elseif not reuse or self.loadedMap ~= entry.mapId then
        quests, done = Model():GetQuests(entry.mapId, snapshot or Model():Snapshot())
    end
    self.quests, self.loadedDone, self.loadedMap = quests, done, entry and entry.mapId
    local selected = nil
    index = 1
    while index <= table.getn(quests) do
        if quests[index].questId == self.questId then
            selected = quests[index]
        end
        index = index + 1
    end
    selected = selected or quests[1]
    self.questId = selected and selected.questId or nil
    return entry, position, selected, done
end

function DungeonWindow:Refresh()
    if not self.shown then
        return
    end
    if self.view then
        self.view:Refresh()
        return
    end
    local entry, position, selected, done = self:Load()
    local rows = self.layout.listRows
    if self.reveal and position and (position <= self.instanceOffset
        or position > self.instanceOffset + rows) then
        self.instanceOffset = position - math.ceil(rows / 2)
    end
    self.reveal = false
    self:DrawInstances()
    self:DrawBanner(entry, done, table.getn(self.quests))
    self:DrawQuests()
    self:DrawDetail(selected)
end

-- The map -------------------------------------------------------------------

-- What the map button shows for a quest (a MapGuide target, with the chat line for
-- a zone the client has no map of), then its DungeonQuests:GetAction. No target
-- when the data has no place to show: the button hides.
function DungeonWindow:MapTarget(row)
    if not row then
        return nil
    end
    local action = Model():GetAction(row.questId, row.status, self.mapId)
    local place, kind = action.place, action.kind
    if not place then
        return nil, action
    end
    local target = { questId = action.questId, kind = kind, icon = kind,
        title = QuestTitle(action.questId, row.status.quest) }
    if place.areaId then
        target.areaId, target.x, target.y = place.areaId, place.x, place.y
        if kind == "work" then
            target.text = UQ.L("GUIDE_WORK")
        else
            target.text = kind == "hand" and UQ.L("GUIDE_HAND", place.name)
                or kind == "item" and UQ.L("GUIDE_ITEM", place.name)
                or UQ.L("GUIDE_TAKE", place.name)
        end
        target.chat = target.title .. " - " .. (place.name and PlaceText(place)
            or ZoneText(place) or "")
        return target, action
    end
    -- Inside an instance: its door is the place to go.
    local database = Database()
    if place.mapId then
        target.areaId, target.x, target.y = database:GetInstanceEntrance(place.mapId)
    end
    if not target.areaId then
        return nil, action
    end
    local name = database:GetInstanceName(place.mapId)
    target.icon = database:GetInstanceType(place.mapId) == 1 and "raid" or "dungeon"
    target.text = UQ.L("GUIDE_ENTER", name)
    target.chat = target.title .. " - " .. PlaceText({ name = name, areaId = target.areaId,
        x = target.x, y = target.y })
    return target, action
end

function DungeonWindow:ShowOnMap()
    local target, guide = self.target, UQ:GetModule("MapGuide")
    if not target or not guide then
        return false
    end
    self:Close()
    if not guide:Show(target) then
        UQ:Print(target.chat)
    end
    return true
end

-- Opening and closing -------------------------------------------------------

-- `mapId`, optional: the dungeon or raid to open on.
function DungeonWindow:Open(mapId)
    if not Database() or not Database().available then
        return false
    end
    local view = Client.IsMobile() and UQ:GetModule("MobileDungeons") or nil
    if view and not view:EnsureBuilt() or not view and not self:Build() then
        return false
    end
    self.view = view
    if Client.IsWorldMapOpen() then
        Client.CloseWorldMap()
    end
    mapId = mapId or (not self.mapId and CurrentInstance()) or nil
    if mapId and table.getn(Database():GetDungeonQuestIds(mapId)) > 0 then
        self.instanceType = Database():GetInstanceType(mapId)
        if self.mapId ~= mapId then
            self.mapId, self.questId, self.questOffset = mapId, nil, 0
        end
    end
    self.reveal = true
    self.shown = true
    self.opens = self.opens + 1
    if view then
        view:Show()
        return true
    end
    Client.ShowObject(self.window)
    local index = 1
    while index <= table.getn(self.widgets) do
        SetShown(self.widgets[index], true)
        index = index + 1
    end
    self:Refresh()
    local driver = UQ:GetModule("Driver")
    if driver then
        driver:Schedule(WATCH_JOB, WATCH_INTERVAL, function()
            if DungeonWindow.dirty then
                DungeonWindow:Refresh()
            end
        end)
    end
    return true
end

function DungeonWindow:Close()
    if not self.shown then
        return false
    end
    self.shown = false
    if self.view then
        self.view:Hide()
        return true
    end
    local driver = UQ:GetModule("Driver")
    if driver then
        driver:Unschedule(WATCH_JOB)
    end
    local index = 1
    while index <= table.getn(self.widgets) do
        SetShown(self.widgets[index], false)
        index = index + 1
    end
    Client.HideObject(self.window)
    return true
end

function DungeonWindow:Toggle()
    if self.shown then
        return self:Close()
    end
    return self:Open()
end

-- The map header button, right of Filters (Map/MapFilterMenu.lua).
function DungeonWindow:TickHeader()
    if not self.headerButton then
        local menu = UQ:GetModule("MapFilterMenu")
        local filters = menu and menu.button
        if not filters then
            return
        end
        local button = Client.CreateWorldMapHeaderButton(NAME .. "MapButton",
            UQ.L("DUNGEON_TITLE"))
        if not button then
            UQ:GetModule("Driver"):Unschedule(HEADER_JOB)
            return
        end
        Client.AnchorObject(button, "LEFT", filters, "RIGHT", HEADER_GAP, 0)
        Client.SetObjectScript(button, "OnClick", function()
            DungeonWindow:Open()
        end)
        self.headerButton = button
    end
    Client.SyncWorldMapHeaderButton(self.headerButton)
end

-- The Quest Log header button. Polled, and run inside the log's own OnShow
-- (Quest/StandaloneQuestLog.lua SHOW_PASSES) so it is there on the first frame.
function DungeonWindow:RefreshLogButton()
    if not self.logButton then
        if Client.IsMobile() or not Client.IsNativeQuestLogShown()
            or not Database() or not Database().available then
            return false
        end
        local button = Client.CreateQuestLogHeaderButton(NAME .. "LogButton",
            UQ.L("DUNGEON_TITLE"))
        if not button then
            return false
        end
        Client.SetObjectScript(button, "OnClick", function()
            DungeonWindow:Toggle()
        end)
        self.logButton = button
    end
    return Client.SyncQuestLogHeaderButton(self.logButton)
end

-- The words and icons the mobile page draws too.
DungeonWindow.LevelText = LevelText
DungeonWindow.WhereText = WhereText
DungeonWindow.RowWord = RowWord
DungeonWindow.STATUS_COLORS = STATUS_COLORS
DungeonWindow.STATUS_ICONS = STATUS_ICONS
DungeonWindow.LOCK_ICON = LOCK

function DungeonWindow:OnInit()
    UQ:DeclareCapability("worldMapClose", "unverified",
        "WorldMapFrameCloseButton exists on desktop (/mapblackout scan); its Click() and HideUIPanel "
        .. "closing the map are used on mobile only so far")
end

function DungeonWindow:OnEnable()
    local state = UQ:GetModule("QuestState")
    if state then
        state:AddListener(function()
            DungeonWindow.dirty = true
        end)
    end
    -- Neither header button on mobile: its journal has one of its own.
    local driver = UQ:GetModule("Driver")
    if driver and not Client.IsMobile() then
        driver:Schedule(HEADER_JOB, HEADER_INTERVAL, function()
            DungeonWindow:TickHeader()
        end)
        driver:Schedule(LOG_JOB, HEADER_INTERVAL, function()
            DungeonWindow:RefreshLogButton()
        end)
    end
end
