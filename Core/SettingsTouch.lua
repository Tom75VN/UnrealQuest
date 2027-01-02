--[[
UnrealQuest / Core/SettingsTouch.lua

The options as rows of the touch settings window: the mobile client without
unrealUI, where the Unreal addons share the window of libs/UnrealSettings (its
Touch.lua lists the kinds of rows). Every row reads and writes what
Core/Settings.lua's pages do. The keyboard control of the dialogue is left out.

With unrealUI its own touch window lists these options (unrealUI
mobile/settingsaddons.lua): a new option needs its row in both.
]]

local UQ = UnrealQuest
local Client = UQ.Client
local Settings = UQ:GetModule("Settings")

local MOB_ROWS = 8
local ZONE_SUGGESTIONS = 6
local LANGUAGE_COLUMNS = 3
local THEME_COLUMNS = 3
local ZONE_COLUMNS = 3

local mobs = { name = "", zone = "", page = 1 }

local function Get(key)
    return UQ:GetModule("Config"):Get(key)
end

local function Set(key, value)
    UQ:GetModule("Config"):Set(key, value)
end

local function Section(items, text)
    table.insert(items, { kind = "section", text = text })
end

local function Toggle(items, key, label, note)
    local row = {
        kind = "toggle", key = "unrealquest." .. key,
        title = UQ.L(label), desc = note and UQ.L(note) or nil,
        get = function() return Get(key) and true or false end,
        set = function(value) Set(key, value and true or false) end,
    }
    table.insert(items, row)
    return row
end

-- `module`:`method`(value) applies it live, as the desktop slider does.
local function Stepper(items, key, label, minimum, maximum, step, module, method)
    table.insert(items, {
        kind = "stepper", key = "unrealquest." .. key, title = UQ.L(label),
        min = minimum, max = maximum, step = step,
        get = function() return Get(key) end,
        set = function(value)
            Set(key, value)
            local target = module and UQ:GetModule(module)
            if target then
                target[method](target, value)
            end
        end,
    })
end

local function TrackerItems(items)
    Section(items, UQ.L("SETTINGS_TOUCH_TRACKER"))
    table.insert(items, {
        kind = "toggle", key = "unrealquest.trackerMobileCompact",
        title = UQ.L("SETTINGS_TRACKER_MOBILE_COMPACT"), desc = UQ.L("SETTINGS_TOUCH_COMPACT_NOTE"),
        get = function() return Get("trackerMobileCompact") ~= false end,
        set = function(value)
            UQ:GetModule("MobileTracker"):SetEnabled(value and true or false)
        end,
    })
    if not Client.HasUnrealUIMobileMovers() then
        Toggle(items, "trackerMobileHoldMove", "SETTINGS_TRACKER_HOLD_MOVE")
    end
    Toggle(items, "trackerCurrentZoneOnly", "SETTINGS_TRACKER_CURRENT_ZONE")
    Toggle(items, "trackerNearestFirst", "SETTINGS_TRACKER_NEAREST_FIRST")
    Toggle(items, "trackerHideUnstartedQuests", "SETTINGS_TRACKER_HIDE_UNSTARTED")
    Toggle(items, "trackerProgressBar", "SETTINGS_TRACKER_PROGRESS_BAR")
    Stepper(items, "trackerMobileOpacity", "SETTINGS_TRACKER_OPACITY", 0, 100, 5,
        "MobileTracker", "ApplyBackgroundOpacity")
end

local function LanguageItem(items)
    if UQ.IsLanguageFollowingUnrealUI() then
        return
    end
    local options, languages = {}, UQ.GetLanguages()
    local index = 1
    while index <= table.getn(languages) do
        local entry = languages[index]
        options[index] = { value = entry.code, text = entry.short .. "  " .. entry.label,
            icon = UQ.FlagTexture(entry.code) }
        index = index + 1
    end
    table.insert(items, {
        kind = "choice", style = "segments", columns = LANGUAGE_COLUMNS,
        key = "unrealquest.language", reload = true,
        title = UQ.L("SETTINGS_LANGUAGE"), options = options,
        get = function() return UQ.GetLanguage() end,
        set = function(code) UQ.SetLanguage(code) end,
    })
end

local function GeneralItems()
    local items = {}
    TrackerItems(items)

    Section(items, UQ.L("SETTINGS_TOUCH_RARE"))
    Toggle(items, "rareAlertRares", "SETTINGS_RARE_ALERT_RARES")
    Toggle(items, "rareAlertElites", "SETTINGS_RARE_ALERT_ELITES")
    Toggle(items, "rareAlertBosses", "SETTINGS_RARE_ALERT_BOSSES")
    Stepper(items, "rareAlertRange", "SETTINGS_RARE_ALERT_RANGE", 20, 500, 10)

    Section(items, UQ.L("SETTINGS_HEADING_WORLD_MAP"))
    local areas = Toggle(items, "mapObjectiveAreas", "SETTINGS_MAP_STYLE_AREAS",
        "SETTINGS_TOUCH_AREAS_NOTE")
    Toggle(items, "mapObjectiveDots", "SETTINGS_MAP_STYLE_DOTS", "SETTINGS_TOUCH_DOTS_NOTE")
    Toggle(items, "mapShowAllAreas", "SETTINGS_MAP_SHOW_ALL_AREAS").needs = areas
    Toggle(items, "mapClusterTooltips", "SETTINGS_MAP_CLUSTER", "SETTINGS_MAP_CLUSTER_NOTE")
    Toggle(items, "mapHideMarkersOnMove", "SETTINGS_MAP_HIDE_ON_MOVE")
    Toggle(items, "showLowLevelQuests", "SETTINGS_LOW_LEVEL_QUESTS")
    Toggle(items, "hideUnlearnedProfessionQuests", "SETTINGS_HIDE_PROFESSION_QUESTS")
    Stepper(items, "mapObjectiveDotScale", "SETTINGS_MAP_DOT_SIZE", 50, 150, 5,
        "WorldMapPins", "ApplyObjectiveDotSize")

    Section(items, UQ.L("SETTINGS_TOUCH_MINIMAP"))
    Toggle(items, "minimapPinsClampEdge", "SETTINGS_MINIMAP_CLAMP", "SETTINGS_MINIMAP_CLAMP_NOTE")
    Toggle(items, "minimapPinsBelowArrow", "SETTINGS_MINIMAP_ARROW_TOP")
    Toggle(items, "questRoute", "SETTINGS_QUEST_ROUTE")
    Toggle(items, "minimapFollowArrow", "SETTINGS_MINIMAP_FOLLOW_ARROW")
    Stepper(items, "minimapObjectiveDotScale", "SETTINGS_MINIMAP_DOT_SIZE", 50, 150, 5,
        "MinimapPins", "ApplyObjectiveDotSize")

    Section(items, UQ.L("SETTINGS_TOUCH_MARKERS"))
    Toggle(items, "navigatorEnabled", "SETTINGS_NAVIGATOR")
    Toggle(items, "mobNavigatorEnabled", "SETTINGS_MOB_NAVIGATOR")
    Toggle(items, "nameplateQuestIcon", "SETTINGS_NAMEPLATE_QUEST_ICON")
    Toggle(items, "targetQuestIcon", "SETTINGS_TARGET_QUEST_ICON")

    Section(items, UQ.L("SETTINGS_TOUCH_QUESTS"))
    Toggle(items, "translateQuestTitles", "SETTINGS_TRANSLATE_QUEST_TITLES")
    Toggle(items, "tooltipRespawnTimers", "SETTINGS_TOOLTIP_RESPAWN")
    Toggle(items, "questLogRewards", "SETTINGS_QUESTLOG_REWARDS")
    Toggle(items, "questRewardItemColors", "SETTINGS_REWARD_QUALITY_COLORS")
    Toggle(items, "questRewardGearAdvisor", "SETTINGS_REWARD_GEAR_ADVISOR")
    Toggle(items, "announceObjectivesParty", "SETTINGS_ANNOUNCE_PARTY")
    Toggle(items, "announceCompletedQuestsOnly", "SETTINGS_ANNOUNCE_COMPLETE_ONLY")

    LanguageItem(items)
    return items
end

local THEMES = {
    { "minimal", "SETTINGS_DIALOGUE_THEME_MINIMAL" },
    { "parchment", "SETTINGS_DIALOGUE_THEME_PARCHMENT" },
    { "alliance", "SETTINGS_DIALOGUE_THEME_ALLIANCE" },
    { "horde", "SETTINGS_DIALOGUE_THEME_HORDE" },
    { "alliance-light", "SETTINGS_DIALOGUE_THEME_ALLIANCE_LIGHT" },
    { "horde-light", "SETTINGS_DIALOGUE_THEME_HORDE_LIGHT" },
}

local function DialogueItems()
    local items, options = {}, {}
    Toggle(items, "immersiveDialogue", "SETTINGS_IMMERSIVE_DIALOGUE")
    Toggle(items, "immersiveDialogueAllNpcs", "SETTINGS_IMMERSIVE_DIALOGUE_ALL_NPCS")
    Toggle(items, "dialogueHideInterface", "SETTINGS_DIALOGUE_HIDE_INTERFACE")
    Toggle(items, "dialogueAutoQuest", "SETTINGS_DIALOGUE_AUTO_QUEST",
        "SETTINGS_DIALOGUE_AUTO_QUEST_NOTE")
    local index = 1
    while index <= table.getn(THEMES) do
        options[index] = { value = THEMES[index][1], text = UQ.L(THEMES[index][2]) }
        index = index + 1
    end
    table.insert(items, {
        kind = "choice", style = "segments", columns = THEME_COLUMNS,
        key = "unrealquest.dialogueTheme",
        title = UQ.L("SETTINGS_DIALOGUE_THEME"), options = options,
        get = function() return Get("dialogueTheme") end,
        set = function(value) Set("dialogueTheme", value) end,
    })
    return items
end

-- Mob tracking: search and tracking act at once, nothing is staged ----------

local function MobName(record)
    if type(record.level) == "string" and record.level ~= "" then
        return record.name .. " " .. UQ.L("NPC_DETAIL_LEVEL", record.level)
    end
    return record.name
end

-- The zone filtered by, else the player's, else the one with the most spawns.
local function MobZone(database, unitId, filter, playerArea)
    local zones = database:GetUnitZones(unitId)
    local total = table.getn(zones)
    if total == 0 then
        return nil
    end
    local index = 1
    while filter and index <= total do
        if filter[zones[index].areaId] then
            return zones[index].name
        end
        index = index + 1
    end
    index = 1
    while index <= total do
        if zones[index].areaId == playerArea then
            return zones[index].name
        end
        index = index + 1
    end
    return zones[1].name
end

-- Searched again only when a field changed: the rows are rebuilt on every tap.
local function Matches(database)
    if mobs.matches == nil or mobs.foundName ~= mobs.name or mobs.foundZone ~= mobs.zone then
        mobs.matches = database:SearchMobsByName(mobs.name, mobs.zone) or {}
        mobs.foundName, mobs.foundZone = mobs.name, mobs.zone
    end
    return mobs.matches
end

local function MobInput(items, field, label)
    table.insert(items, {
        kind = "input", key = "unrealquest.mobs." .. field,
        title = UQ.L(label), hint = UQ.L("SETTINGS_TOUCH_TYPE_HINT"),
        get = function() return mobs[field] end,
        set = function(text)
            mobs[field], mobs.page = text, 1
        end,
    })
end

local function ZoneSuggestions(items, database)
    if mobs.zone == "" then
        return
    end
    local entries = database:SuggestMobZones(mobs.zone, ZONE_SUGGESTIONS) or {}
    local count = table.getn(entries)
    -- A name already typed in full needs no completing.
    if count == 0 or count == 1 and string.lower(entries[1]) == string.lower(mobs.zone) then
        return
    end
    local options = {}
    local index = 1
    while index <= count do
        local zone = entries[index]
        options[index] = { value = zone, text = zone, run = function()
            mobs.zone, mobs.page = zone, 1
        end }
        index = index + 1
    end
    table.insert(items, {
        kind = "choice", style = "segments", columns = ZONE_COLUMNS,
        title = UQ.L("SETTINGS_TOUCH_ZONES"), options = options,
        get = function() return mobs.zone end,
    })
end

local function MobItems()
    local items = {}
    local database, pins = UQ:GetModule("Database"), UQ:GetModule("NpcPins")
    local context = UQ:GetModule("MapContext")
    local playerArea = context and context:GetCurrentZoneView() or false

    local trackedId = pins:GetTrackedMobId()
    local tracked = trackedId and database:GetMobSearchRecord(trackedId)
    if tracked then
        local zone = MobZone(database, trackedId, nil, playerArea)
        table.insert(items, {
            kind = "action", danger = true, button = UQ.L("QUESTLOG_BUTTON_UNTRACK"),
            title = zone and UQ.L("SETTINGS_MOB_TRACKED_ROW_ZONE", MobName(tracked), zone)
                or UQ.L("SETTINGS_MOB_TRACKED_ROW", MobName(tracked)),
            run = function() pins:SetMobTracked(trackedId, false) end,
        })
    end

    Section(items, UQ.L("SETTINGS_MOB_HEADING"))
    MobInput(items, "name", "SETTINGS_MOB_NAME_SEARCH")
    MobInput(items, "zone", "SETTINGS_MOB_ZONE_SEARCH")
    ZoneSuggestions(items, database)

    local matches = Matches(database)
    local total = table.getn(matches)
    local pages = math.max(1, math.ceil(total / MOB_ROWS))
    mobs.page = math.max(1, math.min(mobs.page, pages))
    Section(items, UQ.L("SETTINGS_MOB_RESULTS", tostring(total), tostring(mobs.page),
        tostring(pages), tostring(pins:GetTrackedMobCount())))

    local filter = database:MatchMobZones(mobs.zone)
    local index = (mobs.page - 1) * MOB_ROWS + 1
    local last = math.min(total, mobs.page * MOB_ROWS)
    while index <= last do
        local record = matches[index]
        local unitId = record.unitId
        table.insert(items, {
            kind = "action", title = MobName(record),
            desc = MobZone(database, unitId, filter, playerArea),
            button = UQ.L(pins:IsMobTracked(unitId) and "QUESTLOG_BUTTON_UNTRACK"
                or "QUESTLOG_BUTTON_TRACK"),
            run = function() pins:SetMobTracked(unitId, not pins:IsMobTracked(unitId)) end,
        })
        index = index + 1
    end
    if pages > 1 then
        table.insert(items, {
            kind = "pager", immediate = true, min = 1, max = pages, step = 1,
            title = UQ.L("SETTINGS_TOUCH_PAGE", tostring(mobs.page), tostring(pages)),
            get = function() return mobs.page end,
            set = function(value) mobs.page = value end,
        })
    end
    return items
end

local function ImportItems()
    local importer = UQ:GetModule("CompletedQuestImport")
    local items = {}
    Section(items, UQ.L("SETTINGS_HEADING_COMPLETED_QUESTS"))
    table.insert(items, {
        kind = "action", title = UQ.L("COMPLETED_BUTTON_IMPORT"),
        desc = UQ.L("SETTINGS_COMPLETED_DESCRIPTION") .. "\n" .. importer:DescribeShort(),
        button = UQ.L("SETTINGS_TOUCH_IMPORT"),
        enabled = importer:IsButtonEnabled() and true or false,
        run = function() importer:Press() end,
    })
    Toggle(items, "completedQuestAutoImport", "SETTINGS_COMPLETED_AUTO_IMPORT")
    return items
end

-- The page ids are the desktop pages', so whatever opens a page opens its rows.
function Settings:TouchCategory()
    local ids = self.pageIds
    return {
        pages = {
            { id = ids.general, label = UQ.L("SETTINGS_TAB_GENERAL"), Items = GeneralItems },
            { id = ids.dialogue, label = UQ.L("SETTINGS_TAB_DIALOGUE"), Items = DialogueItems },
            -- `live`: nothing staged, so Apply never builds its search.
            { id = ids.mobs, label = UQ.L("SETTINGS_TAB_MOB_TRACKING"), Items = MobItems,
                live = true },
            { id = ids.import, label = UQ.L("SETTINGS_TAB_IMPORT"), Items = ImportItems },
        },
    }
end
