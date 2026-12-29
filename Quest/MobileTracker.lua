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

With "Compact quest tracker" off (trackerMobileCompact) the same panel lists
the zone's quests as the desktop window filters and orders them
(TrackerFrame:GetListedQuests): the followed quest's title, then its
objectives and every other quest, each a name and its objectives (the name
alone when the window would fold it, TrackerFrame:ListsObjectives), in a clip
LIST_VIEW tall that follows the finger and glides after a flick
(MobileTracker:StepScroll), then Open Journal. The list is open by default and
does not close by itself; the chevron folds it to the compact rows for the
session. A tap on another quest's name follows it.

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
-- The quest list's touch: a cursor move after TOUCH_GAP still is a new touch.
-- A drag past DRAG_SLOP is no tap and no hold-to-move; lifted faster than
-- FLING_MIN units per second it glides, losing speed by GLIDE_DECAY.
local DRAG_SLOP = 6
local FLING_MIN = 250
local FLING_MAX = 3000
local GLIDE_DECAY = 5
local GLIDE_STOP = 15
local FLING_LIFT = 0.08
-- A click this soon after a drag, or after a touch that stopped a glide, is
-- not a tap on a row.
local TAP_AFTER_SCROLL = 0.25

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
MobileTracker.drawn = nil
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
-- The quest list: folded by the chevron (session), its scroll offset and
-- glide, the touch under way, the list rows laid out (for their mouse).
MobileTracker.listFolded = false
MobileTracker.listScroll = 0
MobileTracker.listMax = 0
MobileTracker.listView = 0
MobileTracker.listVelocity = 0
MobileTracker.listRows = {}
MobileTracker.listKey = nil
MobileTracker.touch = nil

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
    -- Set while a reload loads, when the clock reads 0 (knowledge
    -- api.gettime_zero_at_entering_world): the wait starts now.
    if now and untilTime <= FOLLOW_WAIT then
        untilTime = now + FOLLOW_WAIT
        self.followWaitUntil = untilTime
    end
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
    -- Two snapshots used in turn: the last one is compared against below.
    local texts = self.spareSnapshot or {}
    local index = table.getn(texts)
    while index > 0 do
        texts[index] = nil
        index = index - 1
    end
    local objectives = quest.objectives or {}
    index = 1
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
    self.spareSnapshot = self.snapshot
    self.snapshot = texts
    local flash = self.flash
    if flash and (flash.key ~= key or not now or now >= flash.untilTime
            or not objectives[flash.index]) then
        self.flash = nil
    end
    return self.flash and self.flash.index or nil
end

-- Lines --------------------------------------------------------------------------

-- Two line lists used in turn, their line tables included: a refresh builds one
-- four times a second and nearly always finds nothing to redraw. The list last
-- drawn is what Refresh compares with, so a build only writes the other one.
-- Read a line, never keep it.
local lineLists = { {}, {} }
local linePools = { [lineLists[1]] = {}, [lineLists[2]] = {} }

local function NewLines()
    local lines = lineLists[1]
    if lines == MobileTracker.drawnLines then
        lines = lineLists[2]
    end
    local index = table.getn(lines)
    while index > 0 do
        lines[index] = nil
        index = index - 1
    end
    return lines
end

-- One shared table per colour, so lines compare their colours by table. Few
-- enough to search: the level colours and the quest palette.
local sharedColors = {}

local function SharedColor(red, green, blue)
    local index = 1
    local total = table.getn(sharedColors)
    while index <= total do
        local color = sharedColors[index]
        if color[1] == red and color[2] == green and color[3] == blue then
            return color
        end
        index = index + 1
    end
    local color = { red, green, blue }
    table.insert(sharedColors, color)
    return color
end

-- `card` groups the line with the active quest's other rows (flush, no gap).
-- No highlight is drawn behind them: the panel shows the followed quest, so
-- marking it said nothing (user request 2026-11-29).
local function Add(lines, kind, text, color, quest, action, marker, card)
    local slot = table.getn(lines) + 1
    local pool = linePools[lines]
    local line = pool[slot]
    if line then
        for field in pairs(line) do
            line[field] = nil
        end
    else
        line = {}
        pool[slot] = line
    end
    line.kind, line.text, line.color, line.quest = kind, text, color, quest
    line.action, line.marker, line.card = action, marker, card
    lines[slot] = line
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
    return SharedColor(red or 1, green or 0.82, blue or 0)
end

-- The title row: the logo shrinks the panel, the chevron folds it, the text
-- does `action` (the map for a quest).
local function AddTitle(lines, text, color, quest, action, expanded)
    local line = Add(lines, "title", text, color, quest, action, expanded and "Up" or "Down", true)
    line.toggle = "toggle"
    line.logo = "minimize"
    return line
end

function MobileTracker:IsListMode()
    return Setting("trackerMobileCompact") == false
end

-- A closed quest's one row: the changed objective first, then the next one to
-- do, or "Ready to turn in".
local function AddCurrent(lines, quest, flashIndex)
    local objectives = quest.objectives or {}
    local shown, shownIndex = nil, nil
    if flashIndex and objectives[flashIndex] and HasText(objectives[flashIndex]) then
        shown, shownIndex = objectives[flashIndex], flashIndex
    else
        shown, shownIndex = CurrentObjective(quest)
    end
    if shown and (shownIndex == flashIndex or quest.isComplete ~= 1) then
        AddObjective(lines, quest, shown, shownIndex == flashIndex,
            OtherOpenCount(quest, shownIndex))
    elseif quest.isComplete == 1 then
        AddTurnIn(lines, quest)
    end
end

-- The open list: the followed quest's objectives, then every other quest the
-- tracker window would list, all of them lines of the scrolled part.
local function AddList(lines, active, flashIndex)
    local first = table.getn(lines) + 1
    AddObjectives(lines, active, flashIndex)
    local trackerFrame = UQ:GetModule("TrackerFrame")
    local quests = trackerFrame and trackerFrame.GetListedQuests and trackerFrame:GetListedQuests() or {}
    local activeKey = QuestKey(active)
    local index = 1
    while quests[index] do
        local quest = quests[index]
        if QuestKey(quest) ~= activeKey then
            local line = Add(lines, "quest", QuestTitle(quest), TitleColor(quest), quest, "follow",
                nil, true)
            line.dot = SharedColor(UQ.GetQuestColor(quest))
            line.gap = true
            if trackerFrame:ListsObjectives(quest) then
                AddObjectives(lines, quest, nil)
            end
        end
        index = index + 1
    end
    index = first
    while lines[index] do
        lines[index].scroll = true
        index = index + 1
    end
end

function MobileTracker:BuildLines()
    local lines = NewLines()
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

    local listMode = self:IsListMode()
    local open = self.expanded
    if listMode then
        open = not self.listFolded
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
    local title = AddTitle(lines, QuestTitle(active), TitleColor(active), active, "toggle", open)
    -- The quest's point as the map draws it, before its name: the map's dot
    -- in the quest's palette colour (user request 2026-11-29).
    title.dot = SharedColor(UQ.GetQuestColor(active))
    if not open then
        AddCurrent(lines, active, flashIndex)
        return lines, "compact"
    end

    if listMode then
        -- Back at the top for another followed quest.
        if self.listKey ~= QuestKey(active) then
            self.listKey = QuestKey(active)
            self.listScroll, self.listVelocity = 0, 0
        end
        AddList(lines, active, flashIndex)
    else
        AddObjectives(lines, active, flashIndex)
    end
    Add(lines, "action", UQ.L("MOBILE_TRACKER_JOURNAL"), COLOR_ACTION, active, "journal")
    return lines, listMode and "list" or "expanded"
end

-- The quest list's scroll --------------------------------------------------------

-- A row scrolled mostly out of the clip takes no mouse.
function MobileTracker:UpdateListMouse()
    local top, bottom = self.listScroll, self.listScroll + self.listView
    local index = 1
    while self.listRows[index] do
        local entry = self.listRows[index]
        local seen = math.min(bottom, entry.top + entry.height) - math.max(top, entry.top)
        Client.SetMobileJournalRowMouse(entry.row, seen >= entry.height / 2)
        index = index + 1
    end
end

-- False when the list cannot move that way.
function MobileTracker:ScrollList(value)
    value = math.max(0, math.min(self.listMax or 0, value))
    if math.abs(value - self.listScroll) < 0.01 then
        return false
    end
    self.listScroll = value
    Client.ScrollMobileTrackerList(self.frame.unrealQuestList, value)
    self:UpdateListMouse()
    return true
end

-- Every driver tick while the list is open: a cursor move after TOUCH_GAP
-- still is a touch where it landed (a moving touch fires no frame script,
-- mobile.touch_drag_no_mouse_events); one that landed on the list drags it by
-- its own distance, and a quick lift lets it glide.
function MobileTracker:StepScroll()
    if self.mode ~= "list" or self.move or not self.frame or not self.frame.unrealQuestList then
        self.touch, self.listVelocity, self.scrollTick, self.scrollX = nil, 0, nil, nil
        return
    end
    local now = Client.Now()
    local x, y = Client.GetCursorInObjectUnits(self.frame)
    if not now or not x then
        return
    end
    local last = self.scrollTick or now
    self.scrollTick = now
    local touch = self.touch
    if not self.scrollX or math.abs(x - self.scrollX) > 0.5 or math.abs(y - self.scrollY) > 0.5 then
        local delta = self.scrollY and (y - self.scrollY) or 0
        local fresh = not self.scrollX or now - (self.scrollMovedAt or -10) >= TOUCH_GAP
            or math.abs(delta) > MAX_JUMP or not touch
        self.scrollX, self.scrollY, self.scrollMovedAt = x, y, now
        if fresh then
            local inside = Client.IsCursorNearMobileTracker(self.frame.unrealQuestList.clip, 0)
            self.touch = { inside = inside, at = now, velocity = 0, travel = 0 }
            if inside and self.listVelocity ~= 0 then
                self.listVelocity, self.caughtAt = 0, now
            end
        elseif touch.inside then
            touch.travel = touch.travel + math.abs(delta)
            touch.velocity = touch.velocity * 0.35 + delta / math.max(now - touch.at, 0.008) * 0.65
            touch.at = now
            if not self:ScrollList(self.listScroll + delta) then
                touch.velocity = 0
            end
            if touch.travel > DRAG_SLOP then
                self.draggedAt, self.lastTouch, self.press = now, now, nil
                self.pressBlockedUntil = now + PRESS_COOLDOWN
            end
        end
    elseif touch and touch.inside and now - (self.scrollMovedAt or 0) > FLING_LIFT then
        self.touch = nil
        if math.abs(touch.velocity) >= FLING_MIN then
            self.listVelocity = math.max(-FLING_MAX, math.min(FLING_MAX, touch.velocity))
        end
    end
    local velocity = self.listVelocity
    if velocity ~= 0 and not (self.touch and self.touch.inside) then
        local dt = math.min(math.max(0, now - last), 0.05)
        if dt > 0 then
            local moved = self:ScrollList(self.listScroll + velocity * dt)
            self.listVelocity = velocity * math.exp(-GLIDE_DECAY * dt)
            if not moved or math.abs(self.listVelocity) < GLIDE_STOP then
                self.listVelocity = 0
            end
        end
    end
end

-- A click on a list row that is the end of a drag, the touch that stopped a
-- glide, or on the part of a row outside the clip.
function MobileTracker:IsStrayListTap()
    local now = Client.Now() or 0
    if now - (self.draggedAt or -10) < TAP_AFTER_SCROLL or now - (self.caughtAt or -10) < TAP_AFTER_SCROLL then
        return true
    end
    local list = self.frame and self.frame.unrealQuestList
    return list and Client.IsCursorOutsideMobileTracker(list.clip) or false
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
    if not action or (row.unrealQuestInList and MobileTracker:IsStrayListTap()) then
        return
    end
    MobileTracker.taps = MobileTracker.taps + 1
    MobileTracker.lastTouch = Client.Now()
    if action == "toggle" then
        if MobileTracker:IsListMode() and MobileTracker.hasQuest then
            MobileTracker.listFolded = not MobileTracker.listFolded
        else
            MobileTracker.expanded = not MobileTracker.expanded
        end
    elseif action == "follow" then
        local clicks = UQ:GetModule("QuestClicks")
        if clicks and quest then
            clicks:Select(quest, "mobileTracker")
        end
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
    MobileTracker.drawn = nil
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

local ROW_KINDS = { "icon", "title", "quest", "objective", "combat", "action" }

local function HideRows(owner, used)
    local index = 1
    while ROW_KINDS[index] do
        Client.HideMobileTrackerRows(owner, ROW_KINDS[index], (used[ROW_KINDS[index]] or 0) + 1)
        index = index + 1
    end
end

-- Draws one line on `owner` (the panel, or the list's body) and returns the row
-- and its height.
local function DrawLine(owner, line, pool, left, top, rowWidth)
    local spec = Client.MOBILE_TRACKER
    local trackerFrame = UQ:GetModule("TrackerFrame")
    local fitQuest = trackerFrame and trackerFrame.FitQuest
    local fitObjective = trackerFrame and trackerFrame.FitObjective
    local kind = line.kind
    local row = Client.GetMobileTrackerRow(owner, kind, pool, OnRowTap)
    if not row then
        return nil, 0
    end
    row.unrealQuestSubject = line.quest
    row.unrealQuestAction = line.action
    row.unrealQuestInList = line.scroll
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
    -- Objective rows keep their whole text and wrap; the others fit one line.
    if kind == "combat" then
        text = fitObjective and fitObjective(text, labelWidth, 7, row) or text
    elseif kind == "title" or kind == "quest" then
        text = fitQuest and fitQuest(text, labelWidth, 7.5, row) or text
    end
    local placeWidth, decorated = rowWidth, false
    if kind == "action" then
        -- The only button, Open Journal, sits centred between its ornaments.
        placeWidth = math.floor(rowWidth * spec.BUTTON_SHARE)
        left = left + math.floor((rowWidth - placeWidth) / 2)
        decorated = true
    end
    local color = line.color or COLOR_OBJECTIVE
    local height = Client.PlaceMobileTrackerRow(row, owner, left, top, placeWidth, text,
        color[1], color[2], color[3], line.marker, decorated, line.flash, line.dot,
        line.count)
    return row, height
end

function MobileTracker:Redraw(lines, width)
    local frame = self.frame
    local spec = Client.MOBILE_TRACKER
    local rowWidth = width - spec.PADDING * 2
    local used, listUsed = {}, {}
    local listRows = {}
    local top = spec.PADDING
    local listTop, content = nil, 0
    local list = frame.unrealQuestList
    local index = 1
    while lines[index] do
        local line = lines[index]
        if line.scroll and not list then
            list = Client.CreateMobileTrackerList(frame)
            frame.unrealQuestList = list
        end
        local scrolled = line.scroll and list
        local counts = scrolled and listUsed or used
        local pool = (counts[line.kind] or 0) + 1
        counts[line.kind] = pool
        if scrolled then
            listTop = listTop or top
            content = content + (line.gap and spec.GAP * 2 or 0)
            local row, height = DrawLine(list.body, line, pool, 0, content, rowWidth)
            if row then
                table.insert(listRows, { row = row, top = content, height = height })
                content = content + height
            end
        else
            -- The first line under the list starts below its view.
            if listTop and top == listTop then
                top = listTop + math.min(content, spec.LIST_VIEW)
            end
            if line.kind == "action" then
                top = top + spec.GAP
            end
            local row, height = DrawLine(frame, line, pool, spec.PADDING, top, rowWidth)
            if row then
                top = top + height + (line.card and 0 or spec.GAP)
                if line.card and not (lines[index + 1] and lines[index + 1].card) then
                    top = top + spec.GAP
                end
            end
        end
        index = index + 1
    end
    HideRows(frame, used)
    if list then
        HideRows(list.body, listUsed)
    end
    self.listRows = listRows
    if listTop then
        self.listView = math.min(content, spec.LIST_VIEW)
        self.listMax = math.max(0, content - self.listView)
        self.listScroll = math.min(self.listScroll, self.listMax)
        Client.PlaceMobileTrackerList(list, frame, spec.PADDING, listTop, rowWidth,
            self.listView, content, self.listScroll)
        self:UpdateListMouse()
    else
        self.listScroll, self.listMax, self.listView, self.listVelocity = 0, 0, 0, 0
        if list then
            Client.HideObject(list.clip)
        end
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
            MobileTracker.drawn = nil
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
-- both ways as it opens. Converted back to TOPLEFT outside edit mode.
--
-- Only `point` is ours. unrealUI re-expresses every stored position against
-- the nearest screen edge or centre through `relativePoint` (its
-- core/screenguard.lua U.PinStoredPosition). Asking for TOPLEFT there too
-- undid that on every pass, saving the place the panel was drawn at: one
-- pulled on screen while open, or read while the screen size changed on the
-- way back from the Android desktop, became the saved one (user report
-- 2026-12-29). So the conversion uses the stored offsets and the panel's
-- size, never its live edges or the screen's size.
function MobileTracker:KeepHostPointTopLeft()
    if Client.IsUnrealUIMobileEditMode() then
        return
    end
    local position = Client.GetUnrealUIMobileMoverPosition(MOVER_ID)
    if not position or position.point == "TOPLEFT" then
        return
    end
    local point, x, y = position.point, tonumber(position.x), tonumber(position.y)
    local width, height = Client.GetObjectWidth(self.frame), Client.GetObjectHeight(self.frame)
    if type(point) ~= "string" or not x or not y or not width or not height then
        return
    end
    if string.find(point, "RIGHT", 1, true) then
        x = x - width
    elseif not string.find(point, "LEFT", 1, true) then
        x = x - width / 2
    end
    if string.find(point, "BOTTOM", 1, true) then
        y = y + height
    elseif not string.find(point, "TOP", 1, true) then
        y = y + height / 2
    end
    Client.SaveUnrealUIMobileMoverPosition(MOVER_ID, self.frame, "TOPLEFT",
        position.relativePoint or point, x, y)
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
    return self.active and true or false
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

-- Whether the lines just built would draw what the panel already shows.
local function SameLines(lines, drawn)
    local total = table.getn(lines)
    if not drawn or table.getn(drawn) ~= total then
        return false
    end
    local index = 1
    while index <= total do
        local line, old = lines[index], drawn[index]
        if line.kind ~= old.kind or line.text ~= old.text or line.action ~= old.action
                or line.marker ~= old.marker or line.flash ~= old.flash
                or line.count ~= old.count or line.color ~= old.color
                or line.dot ~= old.dot then
            return false
        end
        index = index + 1
    end
    return true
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
        self.drawn = nil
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

    local same = self.drawn and self.drawnMode == mode and self.drawnWidth == width
        and SameLines(lines, self.drawnLines)
    -- A wrapped label's height may only settle a frame after its text is
    -- set (GetStringWidth does, widgets.fontstring_stringwidth_clamped_by_setwidth):
    -- every change is laid out once more on the next pass.
    local settle = self.settlePending and same
    self.settlePending = not same
    if not same or settle then
        -- `drawn` cleared from outside forces the next pass to lay out again.
        self.drawn, self.drawnLines = true, lines
        self.drawnMode, self.drawnWidth = mode, width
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

-- "Compact quest tracker", from unrealUI's settings or /uq tracker mobile: on,
-- the followed quest alone; off, the list of the zone's quests, opened.
function MobileTracker:SetEnabled(compact)
    SetSetting("trackerMobileCompact", compact and true or false)
    self.listFolded = false
    self.drawn = nil
    self:Refresh()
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
    UQ:DeclareCapability("mobileTrackerListScroll", "verified",
        "quest list clipped by an addon ScrollFrame and dragged from the cursor; run on the Android client 2026-12-21")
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
        driver:Schedule(MOVE_JOB, 0, function()
            MobileTracker:WatchMove()
            MobileTracker:StepScroll()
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
        list = self:IsListMode(),
        scroll = self.listScroll,
        scrollMax = self.listMax,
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
