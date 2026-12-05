--[[
UnrealQuest / Quest/MobileTracker.lua

The compact quest tracker of the Android client (docs/QUEST-TRACKER.md,
"Mobile tracker"). Only built when Client.IsMobile() says so; on desktop this
module creates nothing and schedules nothing, and the HUD tracker window
(Quest/TrackerFrame.lua) is untouched.

While it is active it stands in for the HUD window (TrackerFrame asks
IsActive), never for the map copy. It reads the same models: QuestState for
the log, MainQuest for the followed quest, Tracker for the tracked set.

  icon      the addon logo alone: no quest, the login wait for the followed
            quest, or the player shrank the panel (kept across sessions)
  compact   the active quest's title row (logo, title, chevron), then its
            current objective with a right-aligned "+N" for the other
            unfinished ones, or "Ready to turn in"
  expanded  the title row, every objective, then Open Journal: always the
            same layout, the followed quest only (no other quests, no Unpin,
            user request 2026-11-29); it closes itself after AUTO_CLOSE
            seconds without a tap (not while the world map is open). With no
            quest: "No quest tracked" and Open Journal
  combat    one row, the current objective, chosen while the player's combat
            flag is up; entering combat closes the panel, so it comes back
            compact

A changed objective is highlighted for FLASH_TIME seconds; while closed, the
objective row shows that objective (its new count, or its check) first.
An objective that needs a single thing (x/1) drops its counter: the ring and
the check say it. Long objectives wrap instead of being cut.

Taps: the logo shrinks the panel to the icon and the icon opens it again; the
chevron and the quest title fold and unfold; an objective row shows the quest
on the world map (QuestClicks:RevealOnMap, which unrealMap draws when it is
installed). The combat row
ignores taps, so a fight never opens the map.
]]

local UQ = UnrealQuest
local Client = UQ.Client
local MobileTracker = UQ:NewModule("MobileTracker")

local FRAME_NAME = "UnrealQuestMobileTracker"
local JOB = "mobiletracker.frame"
local CHAT_JOB = "mobiletracker.chat"
-- Combat is polled on this job; the quest model and the followed quest wake
-- it early.
local INTERVAL = 0.25
-- After login or a reload the followed quest is not known at once: MainQuest
-- restores a pin over up to ten seconds and automatic following waits for the
-- navigator's first pass. The panel stays an icon that long rather than show
-- a fallback quest and then jump (user report 2026-11-29). Bounded, so a
-- player with no followed quest still gets the fallback.
local FOLLOW_WAIT = 12
-- The open panel covers part of the world: it closes after this long without
-- a tap (user request 2026-11-29).
local AUTO_CLOSE = 8
-- How long a changed objective stays highlighted.
local FLASH_TIME = 3

local COLOR_OBJECTIVE = { 0.92, 0.92, 0.92 }
-- With no bullet, the text colour alone tells a finished objective: a plain
-- green (user request 2026-11-29).
local COLOR_OBJECTIVE_DONE = { 0.2, 1, 0.2 }
local COLOR_TURN_IN = { 1, 0.82, 0 }
local COLOR_EMPTY = { 0.96, 0.92, 0.84 }
-- Cream on the gold button, as the reference mock-up.
local COLOR_ACTION = { 0.96, 0.92, 0.84 }

MobileTracker.active = false
MobileTracker.frame = nil
MobileTracker.expanded = false
MobileTracker.inCombat = false
MobileTracker.signature = nil
MobileTracker.anchorKey = nil
MobileTracker.anchorTarget = nil
MobileTracker.mode = nil
MobileTracker.taps = 0
MobileTracker.followWaitUntil = nil
MobileTracker.lastTouch = nil
MobileTracker.hasQuest = false
-- { key, index, untilTime } of the objective highlighted, and the objective
-- texts of the quest last drawn, to spot a change.
MobileTracker.flash = nil
MobileTracker.snapshotKey = nil
MobileTracker.snapshot = nil

local function Setting(key)
    local config = UQ:GetModule("Config")
    if not config then
        return nil
    end
    return config:Get(key)
end

local function SetSetting(key, value)
    local config = UQ:GetModule("Config")
    if config then
        config:Set(key, value)
    end
end

local function Wake()
    local driver = UQ:GetModule("Driver")
    if driver then
        driver:Wake(JOB)
    else
        MobileTracker:Refresh()
    end
end

local function QuestTitle(quest)
    return UQ.GetQuestDisplayTitle(quest) or quest.title or "?"
end

local function QuestKey(quest)
    return quest.titleKey or QuestTitle(quest)
end

local function HasText(objective)
    return type(objective.text) == "string" and objective.text ~= ""
end

-- An objective's text; a single-item counter (": 0/1") is dropped, the
-- text's colour already says open or done.
local function ObjectiveText(objective)
    local text = objective.text
    if objective.need == 1 then
        local stripped = string.gsub(text, "%s*:?%s*%d+%s*/%s*%d+%s*$", "")
        if stripped ~= "" then
            return stripped
        end
    end
    return text
end

-- The first unfinished objective and its index, or nil.
local function CurrentObjective(quest)
    local objectives = quest.objectives or {}
    local index = 1
    while objectives[index] do
        local objective = objectives[index]
        if not objective.finished and HasText(objective) then
            return objective, index
        end
        index = index + 1
    end
    return nil, nil
end

-- Unfinished objectives other than the one at `except`.
local function OtherOpenCount(quest, except)
    local objectives = quest.objectives or {}
    local count = 0
    local index = 1
    while objectives[index] do
        local objective = objectives[index]
        if index ~= except and not objective.finished and HasText(objective) then
            count = count + 1
        end
        index = index + 1
    end
    return count
end

-- The followed quest, else the first tracked unfinished quest, else the first
-- tracked one, else the first quest in the log.
local function PickActive(quests, tracker)
    local mainQuest = UQ:GetModule("MainQuest")
    local followed = mainQuest and mainQuest:GetQuest()
    if followed then
        return followed
    end
    if MobileTracker:IsWaitingForFollowed() then
        return nil
    end
    local firstTracked = nil
    local index = 1
    while quests[index] do
        local quest = quests[index]
        if tracker and tracker:IsTracked(quest) then
            if quest.isComplete ~= 1 then
                return quest
            end
            firstTracked = firstTracked or quest
        end
        index = index + 1
    end
    return firstTracked or quests[1]
end

-- True while the login wait runs and the followed quest is still unknown.
function MobileTracker:IsWaitingForFollowed()
    local untilTime = self.followWaitUntil
    if not untilTime then
        return false
    end
    local now = Client.Now()
    if not now or now >= untilTime or not UQ:IsFeatureEnabled("mainQuestWaypoint") then
        self.followWaitUntil = nil
        return false
    end
    return true
end

function MobileTracker:IsMinimized()
    return Setting("trackerMobileMinimized") == true
end

-- Compares the active quest's objectives with the last ones drawn and starts
-- the highlight of the one that changed. A new quest only takes a snapshot.
function MobileTracker:UpdateFlash(quest, now)
    local key = QuestKey(quest)
    local texts = {}
    local objectives = quest.objectives or {}
    local index = 1
    while objectives[index] do
        local objective = objectives[index]
        texts[index] = tostring(objective.text) .. (objective.finished and "|done" or "")
        index = index + 1
    end
    if self.snapshotKey == key and self.snapshot and now then
        index = 1
        while texts[index] do
            if self.snapshot[index] and self.snapshot[index] ~= texts[index] then
                self.flash = { key = key, index = index, untilTime = now + FLASH_TIME }
            end
            index = index + 1
        end
    end
    self.snapshotKey = key
    self.snapshot = texts
    local flash = self.flash
    if flash and (flash.key ~= key or not now or now >= flash.untilTime
            or not objectives[flash.index]) then
        self.flash = nil
    end
    return self.flash and self.flash.index or nil
end

-- Lines --------------------------------------------------------------------------

-- `card` groups the line with the active quest's other rows (flush, no gap).
-- No highlight is drawn behind them: the panel shows the followed quest, so
-- marking it said nothing (user request 2026-11-29).
local function Add(lines, kind, text, color, quest, action, marker, card)
    local line = {
        kind = kind, text = text, color = color, quest = quest,
        action = action, marker = marker, card = card,
    }
    table.insert(lines, line)
    return line
end

local function AddObjective(lines, quest, objective, flashing, more)
    local text = ObjectiveText(objective)
    -- No bullet before an objective (user request 2026-11-29): a finished
    -- one is told by its green text.
    local line = Add(lines, "objective", text,
        objective.finished and COLOR_OBJECTIVE_DONE or COLOR_OBJECTIVE, quest, "map",
        nil, true)
    line.flash = flashing and true or nil
    if more and more > 0 then
        line.count = UQ.L("MOBILE_TRACKER_MORE", more)
    end
    return line
end

local function AddTurnIn(lines, quest)
    Add(lines, "objective", UQ.L("MOBILE_TRACKER_TURN_IN"), COLOR_TURN_IN, quest, "map",
        nil, true)
end

-- Every objective of `quest`, the one at `flashIndex` highlighted.
local function AddObjectives(lines, quest, flashIndex)
    if quest.isComplete == 1 then
        AddTurnIn(lines, quest)
        return
    end
    local objectives = quest.objectives or {}
    local index = 1
    while objectives[index] do
        local objective = objectives[index]
        if HasText(objective) then
            AddObjective(lines, quest, objective, index == flashIndex)
        end
        index = index + 1
    end
end

local function TitleColor(quest)
    local red, green, blue = Client.GetQuestLevelColor(quest.level)
    return { red or 1, green or 0.82, blue or 0 }
end

-- The title row: the logo shrinks the panel, the chevron folds it, the text
-- does `action` (the map for a quest).
local function AddTitle(lines, text, color, quest, action, expanded)
    local line = Add(lines, "title", text, color, quest, action, expanded and "Up" or "Down", true)
    line.toggle = "toggle"
    line.logo = "minimize"
    return line
end

function MobileTracker:BuildLines()
    local lines = {}
    local state = UQ:GetModule("QuestState")
    local tracker = UQ:GetModule("Tracker")
    local quests = state and state:GetOrderedQuests() or {}
    local active = PickActive(quests, tracker)
    self.hasQuest = active and true or false
    -- Tracked in every mode, so leaving the icon or a fight never flashes
    -- an old change.
    local flashIndex = active and self:UpdateFlash(active, Client.Now()) or nil

    if self:IsMinimized() or (not active and not self.expanded) then
        Add(lines, "icon", nil, nil, nil, "open")
        return lines, "icon"
    end

    if not active then
        AddTitle(lines, UQ.L("MOBILE_TRACKER_NO_QUEST"), COLOR_EMPTY, nil, nil, true)
        Add(lines, "action", UQ.L("MOBILE_TRACKER_JOURNAL"), COLOR_ACTION, nil, "journal")
        return lines, "empty"
    end

    if self.inCombat then
        local objective = CurrentObjective(active)
        local text = objective and ObjectiveText(objective) or QuestTitle(active)
        if active.isComplete == 1 then
            text = UQ.L("MOBILE_TRACKER_TURN_IN")
        end
        Add(lines, "combat", text, COLOR_OBJECTIVE, active)
        return lines, "combat"
    end

    -- The title folds and unfolds like the chevron (user request 2026-11-29).
    local title = AddTitle(lines, QuestTitle(active), TitleColor(active), active, "toggle", self.expanded)
    -- The quest's point as the map draws it, before its name: the map's dot
    -- in the quest's palette colour (user request 2026-11-29).
    local red, green, blue = UQ.GetQuestColor(active)
    title.dot = { red, green, blue }
    if not self.expanded then
        -- The changed objective first, then the next one to do.
        local objectives = active.objectives or {}
        local shown, shownIndex = nil, nil
        if flashIndex and objectives[flashIndex] and HasText(objectives[flashIndex]) then
            shown, shownIndex = objectives[flashIndex], flashIndex
        else
            shown, shownIndex = CurrentObjective(active)
        end
        if shown and (shownIndex == flashIndex or active.isComplete ~= 1) then
            AddObjective(lines, active, shown, shownIndex == flashIndex,
                OtherOpenCount(active, shownIndex))
        elseif active.isComplete == 1 then
            AddTurnIn(lines, active)
        end
        return lines, "compact"
    end

    AddObjectives(lines, active, flashIndex)
    Add(lines, "action", UQ.L("MOBILE_TRACKER_JOURNAL"), COLOR_ACTION, active, "journal")
    return lines, "expanded"
end

-- Taps ---------------------------------------------------------------------------

local function OnRowTap(row)
    local action = row and row.unrealQuestAction
    local quest = row and row.unrealQuestSubject
    if not action then
        return
    end
    MobileTracker.taps = MobileTracker.taps + 1
    MobileTracker.lastTouch = Client.Now()
    if action == "toggle" then
        MobileTracker.expanded = not MobileTracker.expanded
    elseif action == "open" then
        -- Out of the icon: back to the closed panel, or, with no quest, the
        -- open one that offers the journal. Ends the login wait too.
        if MobileTracker:IsMinimized() then
            SetSetting("trackerMobileMinimized", false)
        elseif MobileTracker:IsWaitingForFollowed() then
            MobileTracker.followWaitUntil = nil
        elseif not MobileTracker.hasQuest then
            MobileTracker.expanded = true
        end
    elseif action == "minimize" then
        SetSetting("trackerMobileMinimized", true)
        MobileTracker.expanded = false
    elseif action == "map" then
        local clicks = UQ:GetModule("QuestClicks")
        if clicks and quest then
            local drawer = UQ:GetModule("MapDrawer")
            if drawer then
                drawer:ExpandOnShow()
            end
            clicks:RevealOnMap(quest)
        end
    elseif action == "journal" then
        -- The fullscreen journal (Quest/MobileJournal.lua), else the stock
        -- Quest Log.
        local journal = UQ:GetModule("MobileJournal")
        if journal and journal:Open(quest, "mobileTracker") then
            MobileTracker.expanded = false
        else
            if quest then
                Client.SelectQuestLogEntry(quest.index)
            end
            Client.OpenQuestLog()
        end
    end
    MobileTracker.signature = nil
    MobileTracker:Refresh()
end

-- Drawing ------------------------------------------------------------------------

-- Re-anchored only when the portrait frame shown changes (or goes); the
-- anchor itself follows that frame wherever it is moved.
function MobileTracker:Place()
    local portrait, name = Client.GetPlayerPortraitFrame()
    local target = portrait or false
    if target ~= self.anchorTarget then
        if Client.AnchorMobileTracker(self.frame, portrait) then
            self.anchorTarget = target
            self.anchorKey = name or "fallback"
        end
    end
end

local ROW_KINDS = { "icon", "title", "objective", "combat", "action" }

function MobileTracker:Redraw(lines, width)
    local frame = self.frame
    local spec = Client.MOBILE_TRACKER
    local trackerFrame = UQ:GetModule("TrackerFrame")
    local fitQuest = trackerFrame and trackerFrame.FitQuest
    local fitObjective = trackerFrame and trackerFrame.FitObjective
    local rowWidth = width - spec.PADDING * 2
    local used = {}
    local top = spec.PADDING
    local index = 1
    while lines[index] do
        local line = lines[index]
        local kind = line.kind
        local pool = (used[kind] or 0) + 1
        used[kind] = pool
        local row = Client.GetMobileTrackerRow(frame, kind, pool, OnRowTap)
        if row then
            row.unrealQuestSubject = line.quest
            row.unrealQuestAction = line.action
            if row.unrealQuestToggle then
                row.unrealQuestToggle.unrealQuestAction = line.toggle
                row.unrealQuestToggle.unrealQuestSubject = line.quest
            end
            if row.unrealQuestLogo then
                row.unrealQuestLogo.unrealQuestAction = line.logo
            end
            local labelWidth = math.floor(Client.GetMobileTrackerLabelWidth(kind, rowWidth)
                * (kind == "title" and spec.TITLE_FIT_SHARE or spec.FIT_SHARE))
            local text = line.text
            -- Objective rows keep their whole text and wrap; the others fit
            -- one line.
            if kind == "combat" then
                text = fitObjective and fitObjective(text, labelWidth, 7, row) or text
            elseif kind == "title" then
                text = fitQuest and fitQuest(text, labelWidth, 7.5, row) or text
            end
            local left, placeWidth = spec.PADDING, rowWidth
            local decorated = false
            if kind == "action" then
                -- The only button, Open Journal, sits centred between its
                -- ornaments.
                top = top + spec.GAP
                placeWidth = math.floor(rowWidth * spec.BUTTON_SHARE)
                left = spec.PADDING + math.floor((rowWidth - placeWidth) / 2)
                decorated = true
            end
            local color = line.color or COLOR_OBJECTIVE
            local height = Client.PlaceMobileTrackerRow(row, frame, left, top, placeWidth, text,
                color[1], color[2], color[3], line.marker, decorated, line.flash, line.dot,
                line.count)
            top = top + height + (line.card and 0 or spec.GAP)
            if line.card and not (lines[index + 1] and lines[index + 1].card) then
                top = top + spec.GAP
            end
        end
        index = index + 1
    end
    local kindIndex = 1
    while ROW_KINDS[kindIndex] do
        Client.HideMobileTrackerRows(frame, ROW_KINDS[kindIndex], (used[ROW_KINDS[kindIndex]] or 0) + 1)
        kindIndex = kindIndex + 1
    end
    Client.SetObjectSize(frame, width, top - spec.GAP + spec.PADDING)
end

function MobileTracker:IsActive()
    return self.active and Setting("trackerMobileCompact") ~= false
end

-- Closes the open panel after AUTO_CLOSE seconds without a tap. The clock
-- restarts while the world map is open, so it never closes behind the map.
function MobileTracker:CheckAutoClose(now)
    if not self.expanded or not now then
        return
    end
    if not self.lastTouch or Client.IsWorldMapOpen() == true then
        self.lastTouch = now
    elseif now - self.lastTouch >= AUTO_CLOSE then
        self.expanded = false
    end
end

function MobileTracker:Refresh()
    local frame = self.frame
    if not frame then
        return
    end
    local trackerFrame = UQ:GetModule("TrackerFrame")
    -- The open chat input takes the screen: the panel steps aside until it
    -- closes (user request 2026-12-01). Watched every tick by CHAT_JOB.
    local chatOpen = Client.IsChatInputOpen() == true
    self.chatOpen = chatOpen
    if not self:IsActive() or not Setting("trackerEnabled") or chatOpen
            or (trackerFrame and trackerFrame.suppressed) then
        Client.HideObject(frame)
        self.signature = nil
        return
    end

    local inCombat = Client.IsUnitInCombat("player") == true
    if inCombat and not self.inCombat then
        -- Combat closes the panel; it comes back closed when the fight ends.
        self.expanded = false
    end
    self.inCombat = inCombat
    self:CheckAutoClose(Client.Now())
    self:Place()
    local lines, mode = self:BuildLines()
    local spec = Client.MOBILE_TRACKER
    local width = Client.GetMobileTrackerWidth()
    if mode == "icon" then
        width = spec.HEIGHT.icon + spec.PADDING * 2
    end

    local parts = { mode, tostring(width) }
    local index = 1
    while lines[index] do
        local line = lines[index]
        table.insert(parts, line.kind .. ":" .. tostring(line.text) .. ":"
            .. tostring(line.action) .. ":" .. tostring(line.marker) .. ":"
            .. tostring(line.flash) .. ":" .. tostring(line.count)
            .. (line.dot and (":" .. line.dot[1] .. "," .. line.dot[2] .. "," .. line.dot[3]) or ""))
        index = index + 1
    end
    local signature = table.concat(parts, "|")
    -- A wrapped label's height may only settle a frame after its text is
    -- set (GetStringWidth does, widgets.fontstring_stringwidth_clamped_by_setwidth):
    -- every change is laid out once more on the next pass.
    local settle = self.settlePending and signature == self.signature
    self.settlePending = signature ~= self.signature
    if signature ~= self.signature or settle then
        self.signature = signature
        -- The panel is always opaque: the desktop opacity option left it
        -- see-through over the world (user report 2026-11-29).
        self:Redraw(lines, width)
        if type(frame.SetAlpha) == "function" then
            local dimmed = self.inCombat and (mode == "combat" or mode == "icon")
            pcall(frame.SetAlpha, frame, dimmed and spec.COMBAT_ALPHA or 1)
        end
    end
    self.mode = mode
    Client.ShowObject(frame)
end

-- Turns the panel on or off from /uq tracker mobile; the HUD window takes
-- over again while it is off.
function MobileTracker:SetEnabled(enabled)
    SetSetting("trackerMobileCompact", enabled and true or false)
    self.signature = nil
    self:Refresh()
    local trackerFrame = UQ:GetModule("TrackerFrame")
    if trackerFrame then
        trackerFrame.dirty = true
        trackerFrame:Refresh()
    end
end

-- Builds the panel and starts its job. Called by OnEnable on the mobile client
-- only; kept separate so the offline test can switch a mocked client over.
function MobileTracker:Activate()
    if self.active then
        return true
    end
    local frame = self.frame or Client.CreateMobileTracker(FRAME_NAME)
    if not frame then
        UQ:Warn(UQ.L("MOBILE_TRACKER_WARN_NO_FRAME"))
        return false
    end
    self.frame = frame
    self.active = true
    self.anchorTarget = nil
    self.anchorKey = nil
    local now = Client.Now()
    self.followWaitUntil = now and now + FOLLOW_WAIT or nil
    UQ:DeclareCapability("mobileTrackerCombatState", "documented",
        "UnitAffectingCombat('player') polled every 0.25s; no Android runtime record")
    UQ:DeclareCapability("mobileTrackerPortraitAnchor", "unverified",
        "anchored under UnrealUIUnitPlayer or PlayerFrame when shown; neither has an Android layout record")
    UQ:DeclareCapability("mobileChatInputState", "unverified",
        "panel hides while ChatFrameEditBox is visible; no Android record that the client's chat opens through it")
    UQ:DeclareCapability("mobileTrackerObjectiveWrap", "documented",
        "objective labels wrap at spaces and size their row from Region:GetHeight; no Android runtime record")

    local driver = UQ:GetModule("Driver")
    if driver then
        driver:Schedule(JOB, INTERVAL, function() MobileTracker:Refresh() end)
        -- The chat input is read every tick, so the panel goes on the frame
        -- the chat opens rather than up to INTERVAL later (user report
        -- 2026-12-01: too slow). One global read and IsVisible per tick;
        -- the full refresh runs only when the state flips.
        driver:Schedule(CHAT_JOB, 0, function()
            local open = Client.IsChatInputOpen() == true
            if open ~= MobileTracker.chatOpen then
                MobileTracker.chatOpen = open
                MobileTracker:Refresh()
            end
        end)
    end
    if not self.listening then
        self.listening = true
        local state = UQ:GetModule("QuestState")
        if state then
            state:AddListener(function()
                if MobileTracker.active then
                    Wake()
                end
            end)
        end
        local mainQuest = UQ:GetModule("MainQuest")
        if mainQuest then
            mainQuest:AddListener(function()
                if MobileTracker.active then
                    Wake()
                end
            end)
        end
    end
    local trackerFrame = UQ:GetModule("TrackerFrame")
    if trackerFrame then
        trackerFrame.dirty = true
        trackerFrame:Refresh()
    end
    self:Refresh()
    return true
end

function MobileTracker:GetReport()
    return {
        active = self.active and true or false,
        enabled = self:IsActive() and true or false,
        mode = self.mode,
        expanded = self.expanded and true or false,
        minimized = self:IsMinimized(),
        combat = self.inCombat and true or false,
        anchor = self.anchorKey,
        taps = self.taps,
        flashing = self.flash and self.flash.index or nil,
        waitingForFollowed = self:IsWaitingForFollowed(),
    }
end

function MobileTracker:OnEnable()
    if Client.IsMobile() then
        self:Activate()
    end
end
