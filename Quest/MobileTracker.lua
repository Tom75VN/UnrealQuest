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

Moving (user request 2026-12-07), as unrealUI moves its HUD icons: holding the
panel still for HOLD seconds lights it with unrealUI's controller glow and
puts up a fullscreen mover; a drag moves the panel, a tap ends and saves its
top-left corner as shares of the screen (trackerMobileX/Y, false = under the
portrait). Touches are read from the cursor on the shared driver (MOVE_JOB):
a moving touch fires no frame script, and a held one gets no click.

With unrealUI on the mobile client the panel is one of its edit-mode anchors
("Quest Tracker", MOVER_ID, user request 2026-12-07) with its Scale (%)
setting: unrealUI keeps the position and the scale, and a hold-move or
/uq tracker mobilereset saves into its store instead of trackerMobileX/Y.
The stored point is kept TOPLEFT so the panel grows downward.
The hold-move exists only WITHOUT unrealUI (user request 2026-12-09: its edit
mode has the anchor), and is OFF unless the player ticks "Hold tracker to move
it" (trackerMobileHoldMove; it moved by accident; since 2026-12-10 "Hold to
move tracker and arrows", HUD/HoldMove.lua doing the arrows). Its edit mode
still moves the panel.
]]

local UQ = UnrealQuest
local Client = UQ.Client
local MobileTracker = UQ:NewModule("MobileTracker")

local FRAME_NAME = "UnrealQuestMobileTracker"
local JOB = "mobiletracker.frame"
local CHAT_JOB = "mobiletracker.chat"
local MOVE_JOB = "mobiletracker.move"
local MOVER_NAME = "UnrealQuestMobileTrackerMover"
-- unrealUI's SavedVariables key for the panel's anchor: never rename.
local MOVER_ID = "unrealQuest.mobileTracker"
-- Moving the panel: unrealUI quickmove.lua's values. A press starts when the
-- cursor lands on the panel after TOUCH_GAP still (a camera drag slides onto
-- it, and the cursor rests where a finger lifts: neither is a press), is
-- dropped when the cursor leaves it by HOLD_SLOP or a tap's click arrives, and
-- starts a move after HOLD. While moving, a cursor step after TOUCH_GAP still
-- or longer than MAX_JUMP is a new touch; a tap within TAP_GRACE of the start
-- or of a drag step is the drag's own release.
--
-- Accidental moves (user report 2026-12-09): a tap that slid a little fires no
-- click, so its press was never cleared and, with the finger already up, ran
-- into a move. Three guards, none needing a finger-up signal (there is none:
-- IsMouseButtonDown has no record on this client):
--   * HOLD is long enough that a tap, a pause of a camera drag or a resting
--     thumb does not reach it, and HOLD_SLOP is tight so a sliding finger
--     drops the press;
--   * a tap's click blocks a new press for PRESS_COOLDOWN, so a double tap or
--     a quick second tap never counts as a hold;
--   * a move that sees no cursor step for IDLE_CANCEL seconds is abandoned
--     unsaved: a deliberate hold is followed by a drag at once, a ghost one is
--     not, and its fullscreen mover would otherwise block the game.
local HOLD = 1.0
local HOLD_SLOP = 8
local PRESS_COOLDOWN = 1.0
local IDLE_CANCEL = 5
local TOUCH_GAP = 0.2
local MAX_JUMP = 120
local TAP_GRACE = 0.35
-- The glow's pulse (unrealUI padglow.lua): vertex alpha between PULSE_LOW
-- and 1 over PULSE_PERIOD seconds.
local PULSE_PERIOD = 1.6
local PULSE_LOW = 0.6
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
-- Moving: the time a press on the panel started, the move under way (a
-- table, MobileTracker:BeginMove) and the fullscreen mover.
MobileTracker.press = nil
MobileTracker.pressBlockedUntil = 0
MobileTracker.move = nil
MobileTracker.mover = nil
-- Registered as an unrealUI edit-mode anchor (tried once).
MobileTracker.hostMover = false
MobileTracker.hostMoverTried = false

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
    if MobileTracker.move then
        -- The release of the hold that started the move.
        MobileTracker.move.held = nil
        return
    end
    -- A tap's click: the press was no hold.
    MobileTracker.press = nil
    MobileTracker.pressBlockedUntil = (Client.Now() or 0) + PRESS_COOLDOWN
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
                drawer:ExpandOnShow(quest)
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
            Client.OpenQuestLogEntry(quest and quest.index)
        end
    end
    MobileTracker.signature = nil
    MobileTracker:Refresh()
end

-- Drawing ------------------------------------------------------------------------

-- Where the player moved it, else under the portrait. Re-anchored only when
-- that place, or the portrait frame shown, changes; the anchor itself follows
-- the portrait wherever it is moved. Left alone while being moved.
function MobileTracker:Place()
    if self.move then
        return
    end
    if self.hostMover then
        self:KeepHostPointTopLeft()
        return
    end
    local x, y = Setting("trackerMobileX"), Setting("trackerMobileY")
    if type(x) == "number" and type(y) == "number" then
        local width, height = Client.GetMobileTrackerScreen(self.frame)
        if width then
            x, y = x * width, y * height
            local target = "moved:" .. math.floor(x + 0.5) .. ":" .. math.floor(y + 0.5)
            if target ~= self.anchorTarget and Client.PlaceMobileTrackerAt(self.frame, x, y) then
                self.anchorTarget = target
                self.anchorKey = "moved"
            end
            return
        end
    end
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

-- The background opacity of the panel and of the map drawer, from the settings
-- page or unrealUI's anchor panel.
function MobileTracker:ApplyBackgroundOpacity(percent)
    percent = percent or Setting("trackerMobileOpacity") or 100
    if self.frame then
        Client.SetMobileTrackerSlicesOpacity(self.frame.unrealQuestSlices, percent)
    end
    local drawer = UQ:GetModule("MapDrawer")
    if drawer then
        drawer:ApplyBackgroundOpacity(percent)
    end
end

-- unrealUI's edit mode ----------------------------------------------------------

-- Tried once the panel is placed, from Refresh: unrealUI loads after this
-- addon and registers nothing before its profile exists. Where the panel
-- stands now is the anchor's default, so it opens where it was.
function MobileTracker:RegisterHostMover()
    -- After the login wait: the portrait it stands under is laid out by then.
    if self.hostMoverTried or self:IsWaitingForFollowed() or not Client.HasUnrealUIMobileMovers() then
        return self.hostMover
    end
    local frame = self.frame
    local x, y = Client.GetMobileTrackerCorner(frame)
    local _, height = Client.GetMobileTrackerScreen(frame)
    if not x or not height then
        return false
    end
    self.hostMoverTried = true
    self.hostMover = Client.RegisterUnrealUIMobileMover(MOVER_ID, frame,
        UQ.L("MOVER_LABEL_MOBILE_TRACKER"),
        { point = "TOPLEFT", relativePoint = "TOPLEFT", x = x, y = y - height },
        function()
            return MobileTracker:IsActive() and Setting("trackerEnabled") and true or false
        end,
        function()
            MobileTracker.signature = nil
        end)
    if self.hostMover then
        Client.RegisterUnrealUIMobileSliderPanel(MOVER_ID, {
            name = "UnrealQuestMobileTrackerOpacity",
            title = function() return UQ.L("MOVER_LABEL_MOBILE_TRACKER") end,
            label = function() return UQ.L("SETTINGS_TRACKER_OPACITY") end,
            get = function() return Setting("trackerMobileOpacity") or 100 end,
            set = function(value)
                SetSetting("trackerMobileOpacity", value)
                MobileTracker:ApplyBackgroundOpacity(value)
            end,
        })
    end
    self.anchorTarget = nil
    self.anchorKey = self.hostMover and "unrealUI" or self.anchorKey
    return self.hostMover
end

-- Saves the panel's top-left corner (its own units) as unrealUI's position.
function MobileTracker:SaveHostCorner(x, y)
    local _, height = Client.GetMobileTrackerScreen(self.frame)
    if not x or not height then
        return false
    end
    return Client.SaveUnrealUIMobileMoverPosition(MOVER_ID, self.frame, "TOPLEFT", "TOPLEFT",
        x, y - height)
end

-- An edit-mode drop stores the point the client collapsed the drag onto,
-- which may be CENTER or a bottom one: the panel would then grow upward or
-- both ways as it opens. Converted back from where it stands, outside edit
-- mode.
function MobileTracker:KeepHostPointTopLeft()
    if Client.IsUnrealUIMobileEditMode() then
        return
    end
    local position = Client.GetUnrealUIMobileMoverPosition(MOVER_ID)
    if not position or (position.point == "TOPLEFT" and position.relativePoint == "TOPLEFT") then
        return
    end
    self:SaveHostCorner(Client.GetMobileTrackerCorner(self.frame))
end

-- Moving -------------------------------------------------------------------------

-- Only when the player turned hold-to-move on (trackerMobileHoldMove), not in
-- a fight, nor under the map, the journal or the chat, nor while
-- unrealUI's HUD lock is on.
function MobileTracker:CanMove()
    -- With unrealUI the panel has an edit-mode anchor, so no hold-move at all.
    if Client.HasUnrealUIMobileMovers() or Setting("trackerMobileHoldMove") ~= true then
        return false
    end
    if not self.frame or self.inCombat or self.mode == "combat" or self.chatOpen
            or Client.IsObjectVisible(self.frame) ~= true
            or Client.IsUnrealUIMobileHudLocked() then
        return false
    end
    if Client.IsWorldMapOpen() == true or Client.IsUnrealUIMobileEditMode() then
        return false
    end
    local journal = UQ:GetModule("MobileJournal")
    return not (journal and journal.shown)
end

-- Every driver tick: the move under way, else a press on the panel.
function MobileTracker:WatchMove()
    local now = Client.Now()
    local frame = self.frame
    if not now or not frame then
        return
    end
    if self.move then
        self:StepMove(now)
        return
    end
    local x, y = Client.GetCursorInObjectUnits(frame)
    if x and (x ~= self.cursorX or y ~= self.cursorY) then
        local fresh = not self.cursorAt or now - self.cursorAt >= TOUCH_GAP
        self.cursorX, self.cursorY, self.cursorAt = x, y, now
        if self.press then
            if not Client.IsCursorNearMobileTracker(frame, HOLD_SLOP) then
                self.press = nil
            end
        elseif fresh and now >= self.pressBlockedUntil
                and Client.IsCursorNearMobileTracker(frame, 0) and self:CanMove() then
            self.press = now
        end
    end
    if not self.press then
        return
    end
    if not self:CanMove() then
        self.press = nil
    elseif now - self.press >= HOLD then
        self.press = nil
        self:BeginMove(now)
    end
end

function MobileTracker:BeginMove(now)
    local frame = self.frame
    local x, y = Client.GetMobileTrackerCorner(frame)
    if not x then
        return false
    end
    if not self.mover then
        self.mover = Client.CreateMobileTrackerMover(MOVER_NAME, frame,
            function() MobileTracker:OnMoverTap() end)
        if not self.mover then
            return false
        end
    end
    local cursorX, cursorY = Client.GetCursorInObjectUnits(frame)
    -- `held`: the hold's own release has not arrived yet, so the mover's next
    -- click is that release, not a tap (unrealUI quickmove.lua mv.held).
    self.move = {
        x = x, y = y, startedAt = now, held = true,
        cursorX = cursorX, cursorY = cursorY, cursorAt = now,
        fromX = cursorX, fromY = cursorY, baseX = x, baseY = y,
    }
    Client.PlaceMobileTrackerAt(frame, x, y)
    self.anchorTarget = nil
    self.lastTouch = now
    Client.ShowMobileTrackerMover(self.mover, UQ.L("MOBILE_TRACKER_MOVE_HINT"))
    return true
end

function MobileTracker:StepMove(now)
    local move, frame = self.move, self.frame
    if self.inCombat or Client.IsObjectVisible(frame) ~= true then
        self:FinishMove()
        return
    end
    -- Never dragged: no finger on the screen, so abandon (nothing to save).
    if not move.movedAt and now - move.cursorAt >= IDLE_CANCEL then
        self:FinishMove()
        return
    end
    local wave = 0.5 + 0.5 * math.sin(now * 6.2832 / PULSE_PERIOD)
    Client.SetMobileTrackerMoverPulse(self.mover, PULSE_LOW + (1 - PULSE_LOW) * wave)
    -- The open panel does not close under the finger.
    self.lastTouch = now
    local x, y = Client.GetCursorInObjectUnits(frame)
    if not x or (x == move.cursorX and y == move.cursorY) then
        return
    end
    local dx = x - (move.cursorX or x)
    local dy = y - (move.cursorY or y)
    local fresh = now - move.cursorAt >= TOUCH_GAP or dx * dx + dy * dy > MAX_JUMP * MAX_JUMP
    move.cursorX, move.cursorY, move.cursorAt = x, y, now
    if fresh or not move.fromX then
        move.fromX, move.fromY, move.baseX, move.baseY = x, y, move.x, move.y
        return
    end
    local newX = move.baseX + x - move.fromX
    local newY = move.baseY + y - move.fromY
    local width, height = Client.GetMobileTrackerScreen(frame)
    local _, _, panelWidth, panelHeight = Client.GetMobileTrackerCorner(frame)
    if width and panelWidth then
        newX = math.max(0, math.min(width - panelWidth, newX))
        newY = math.max(panelHeight, math.min(height, newY))
    end
    move.x, move.y = newX, newY
    move.movedAt = now
    move.held = nil
    Client.PlaceMobileTrackerAt(frame, newX, newY)
end

function MobileTracker:OnMoverTap()
    local move = self.move
    if not move then
        Client.HideObject(self.mover)
        return
    end
    if move.held then
        move.held = nil
        return
    end
    local now = Client.Now() or 0
    if now - move.startedAt < TAP_GRACE or (move.movedAt and now - move.movedAt < TAP_GRACE) then
        return
    end
    self:FinishMove()
end

-- Saves the place when the panel moved: in unrealUI's store when it is one of
-- its anchors, else as shares of the screen.
function MobileTracker:FinishMove()
    local move = self.move
    self.move = nil
    Client.HideObject(self.mover)
    if move and move.movedAt and self.hostMover then
        self:SaveHostCorner(move.x, move.y)
    elseif move and move.movedAt then
        local width, height = Client.GetMobileTrackerScreen(self.frame)
        if width then
            SetSetting("trackerMobileX", move.x / width)
            SetSetting("trackerMobileY", move.y / height)
        end
    end
    self.anchorTarget = nil
    self.lastTouch = Client.Now()
    self:Refresh()
end

-- Back under the portrait (/uq tracker mobilereset).
function MobileTracker:ResetPosition()
    if self.move then
        self.move.movedAt = nil
        self:FinishMove()
    end
    SetSetting("trackerMobileX", false)
    SetSetting("trackerMobileY", false)
    self.anchorTarget = nil
    if self.hostMover and self.frame then
        local portrait = Client.GetPlayerPortraitFrame()
        Client.AnchorMobileTracker(self.frame, portrait)
        self:SaveHostCorner(Client.GetMobileTrackerCorner(self.frame))
    end
    self:Refresh()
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
    if UQ.traceNote then UQ.traceNote("mobileTracker") end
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
    self:RegisterHostMover()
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
        local heavyDriver = UQ:GetModule("Driver")
        if heavyDriver and heavyDriver.MarkHeavy then heavyDriver:MarkHeavy() end
        self:Redraw(lines, width)
        if type(frame.SetAlpha) == "function" then
            local dimmed = self.inCombat and (mode == "combat" or mode == "icon")
            pcall(frame.SetAlpha, frame, dimmed and spec.COMBAT_ALPHA or 1)
        end
        -- After SetAlpha, which this client copies to child regions. Its own
        -- setting, opaque by default: the desktop value left the panel
        -- see-through over the world (user report 2026-11-29).
        Client.SetMobileTrackerSlicesOpacity(frame.unrealQuestSlices,
            Setting("trackerMobileOpacity") or 100)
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
    UQ:DeclareCapability("mobileTrackerHoldMove", "unverified",
        "hold read from the cursor and a FULLSCREEN mover Button, as unrealUI quickmove.lua; not run on this panel on Android")
    UQ:DeclareCapability("mobileTrackerUnrealUIAnchor", "unverified",
        "registered with the mobile unrealUI's U.RegisterMover (scalable); not run in its edit mode on Android")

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
        driver:Schedule(MOVE_JOB, 0, function() MobileTracker:WatchMove() end)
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
        moved = type(Setting("trackerMobileX")) == "number",
        moving = self.move and true or false,
        unrealUIAnchor = self.hostMover and true or false,
    }
end

function MobileTracker:OnEnable()
    if Client.IsMobile() then
        self:Activate()
    end
end
