--[[
UnrealQuest / Map/MapFilterMenu.lua

The desktop world map's Filters dropdown: a button in the map header, right of
Zoom Out, that opens the tracker spyglass's menu under it as a two-column
checkbox grid (as the stock mobile map's Filters list), "Quest markers" first.
The desktop counterpart of unrealMap's mobile Layers
menu (Quest/MapDrawer.lua), with the same rows: quest markers, then every
Map/NpcPins.lua category (services, dungeons, nodes, Rare/Elite/Boss).

Desktop only: on the Android client the map drawer owns the map's filters.
Other addons add switches through MapFilterMenu:AddLayer, listed under their
own title (the same spec as unrealMap's mobile Layers menu).
The button and the open menu follow the map on the shared driver (the map has
no reliable hide event here, Client.IsWorldMapOpen), so the menu closes with
the map.
]]

local UQ = UnrealQuest
local Client = UQ.Client
local MapFilterMenu = UQ:NewModule("MapFilterMenu")

local JOB = "map.filtermenu"
local TICK_INTERVAL = 0.2
local BUTTON_NAME = "UnrealQuestWorldMapFilterButton"

local CATEGORY_ICON = "Interface\\AddOns\\unrealQuest\\media\\Textures\\Settings\\uQ_logo"

MapFilterMenu.button = nil
MapFilterMenu.buildFailed = false
MapFilterMenu.layers = {}

local function Pins()
    return UQ:GetModule("WorldMapPins")
end

local function NpcPins()
    return UQ:GetModule("NpcPins")
end

-- True once the header button exists: the "Quest markers" switch is then
-- reachable on this map, so Map/WorldMapPins.lua honours it.
function MapFilterMenu:IsActive()
    return self.button ~= nil
end

-- Adds another addon's switch to this menu: spec.label() -> its text,
-- spec.get() -> shown, spec.set(shown), optionally spec.icon (texture path),
-- spec.category (the addon's name, text or function) and spec.categoryIcon.
-- Specs of one category are listed together under its title. False until the
-- header button stands (never on mobile, where unrealMap's Layers menu takes
-- the same spec).
function MapFilterMenu:AddLayer(spec)
    if not self.button or type(spec) ~= "table" or type(spec.label) ~= "function"
        or type(spec.get) ~= "function" or type(spec.set) ~= "function" then
        return false
    end
    table.insert(self.layers, spec)
    return true
end

local function CategoryName(spec)
    local name = spec.category
    if type(name) == "function" then
        local ok, value = pcall(name)
        name = ok and value or nil
    end
    if type(name) == "string" and name ~= "" then
        return name
    end
    return nil
end

-- Entries of the added switches, grouped by category under a title each.
function MapFilterMenu:AddLayerEntries(entries)
    local names, groups, loose = {}, {}, {}
    local index = 1
    while index <= table.getn(self.layers) do
        local spec = self.layers[index]
        local name = CategoryName(spec)
        local group = loose
        if name then
            if not groups[name] then
                groups[name] = { icon = spec.categoryIcon, specs = {} }
                table.insert(names, name)
            end
            group = groups[name].specs
        end
        table.insert(group, spec)
        index = index + 1
    end
    local function Add(specs)
        local i = 1
        while i <= table.getn(specs) do
            local spec = specs[i]
            local okLabel, label = pcall(spec.label)
            local okGet, shown = pcall(spec.get)
            table.insert(entries, {
                key = "layer",
                label = okLabel and label or "?",
                checked = okGet and shown and true or false,
                iconPath = type(spec.icon) == "string" and spec.icon or nil,
                layer = spec,
            })
            i = i + 1
        end
    end
    Add(loose)
    index = 1
    while index <= table.getn(names) do
        local group = groups[names[index]]
        table.insert(entries, {
            header = true,
            label = names[index],
            iconPath = type(group.icon) == "string" and group.icon or nil,
        })
        Add(group.specs)
        index = index + 1
    end
end

-- Quest markers first, then the finder's categories; with other addons'
-- switches added, each category stands under its title.
function MapFilterMenu:GetEntries()
    local pins = Pins()
    local entries = {
        {
            key = "questMarkers",
            label = UQ.L("MAP_LAYER_QUEST_MARKERS"),
            checked = pins and pins:QuestMarkersShown() and true or false,
            iconPath = Client.AVAILABLE_QUEST_TEXTURE,
        },
    }
    local npcPins = NpcPins()
    if npcPins and npcPins.GetMenuEntries then
        local categories = npcPins:GetMenuEntries()
        local index = 1
        while index <= table.getn(categories) do
            table.insert(entries, categories[index])
            index = index + 1
        end
    end
    if table.getn(self.layers) > 0 then
        table.insert(entries, 1, {
            header = true,
            label = UQ.L("MAP_LAYER_CATEGORY"),
            iconPath = CATEGORY_ICON,
        })
        self:AddLayerEntries(entries)
    end
    return entries
end

function MapFilterMenu:Apply(entry)
    if not entry or entry.header then
        return
    end
    if entry.layer then
        pcall(entry.layer.set, entry.checked and true or false)
        return
    end
    if entry.key == "questMarkers" then
        local pins = Pins()
        if pins and pins.SetQuestMarkersShown then
            pins:SetQuestMarkersShown(entry.checked and true or false)
        end
        return
    end
    local npcPins = NpcPins()
    if npcPins and npcPins.ApplyMenuEntry then
        npcPins:ApplyMenuEntry(entry)
    end
end

function MapFilterMenu:Toggle()
    local button = self.button
    if not button then
        return
    end
    if Client.IsNpcFilterMenuShown(button) then
        Client.HideNpcFilterMenu()
        return
    end
    Client.ShowNpcFilterMenu(button, self:GetEntries(), function(entry)
        MapFilterMenu:Apply(entry)
    end, "below")
end

function MapFilterMenu:Build()
    if self.button or self.buildFailed then
        return self.button ~= nil
    end
    local button = Client.CreateWorldMapHeaderButton(BUTTON_NAME, UQ.L("MAP_DRAWER_FILTERS"))
    if not button then
        self.buildFailed = true
        UQ:DeclareCapability("worldMapFilterMenu", "missing",
            "WorldMapFrame, WorldMapZoomOutButton or UIPanelButtonTemplate not available")
        return false
    end
    Client.SetObjectScript(button, "OnClick", function()
        MapFilterMenu:Toggle()
    end)
    Client.HideObject(button)
    self.button = button
    return true
end

function MapFilterMenu:Tick()
    if not self:Build() then
        return
    end
    local shown = Client.SyncWorldMapHeaderButton(self.button)
    if not shown and Client.IsNpcFilterMenuShown(self.button) then
        Client.HideNpcFilterMenu()
    end
end

function MapFilterMenu:OnInit()
    UQ:DeclareCapability("worldMapFilterMenu", "unverified",
        "Filters button right of WorldMapZoomOutButton (desktop scan 110x22, FULLSCREEN); "
        .. "menu over the map at TOOLTIP strata is documented, not measured")
end

function MapFilterMenu:OnEnable()
    if Client.IsMobile() then
        return
    end
    local driver = UQ:GetModule("Driver")
    if driver then
        driver:Schedule(JOB, TICK_INTERVAL, function()
            MapFilterMenu:Tick()
        end)
    end
end
