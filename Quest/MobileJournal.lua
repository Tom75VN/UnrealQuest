--[[
UnrealQuest / Quest/MobileJournal.lua

The fullscreen quest journal of the Android client (docs/QUEST-TRACKER.md,
"Mobile quest journal"). Only active when Client.IsMobile() says so, with no
option to turn it off (user request 2026-12-21: useless); on desktop this module
creates nothing and schedules nothing. Its frames are built shortly after login, hidden, so the
first open only shows them.

It stands in for the stock Quest Log there: the mobile tracker's Open
Journal, the map drawer's Quest Journal and the tracker window's Alt-click
open it (MobileJournal:Open), and a stock Quest Log the client shows is hidden
again and replaced by it: at once from its own OnShow (OnNativeLogShown),
within one poll (CLOSED_INTERVAL) otherwise.

  header  emblem, "Quest Log", "N / M Quests", "Dungeon quests"
          (Quest/DungeonWindow.lua, which takes the journal's place), close
  left    All / Zone tabs (no Tracked tab: mobile follows one
          quest, it has no tracked set) and a search field; the quests under their
          quest-log headers (a tap on a header folds it), "[level] title" in
          the level colour, a check mark when complete, the followed quest's target mark
  right   the selected quest: title, Ready to turn in or its level and zone,
          one box per objective, Description, Rewards; Follow Quest, Show on
          Map and "..." (Share, Abandon, which asks for a second tap); never a
          Track Quest button, the mobile journal follows one quest instead

It reads the same models as every other quest surface: QuestState for the
log, Tracker for the tracked set, MainQuest for the followed quest,
TrackerFrame:GetCurrentZoneQuestTest for the Zone tab.

Taps are the Buttons' own clicks (a still tap fires OnClick,
mobile.touch_drag_no_mouse_events). A drag fires nothing: it is read from the
cursor on the shared driver while the journal is open, as the map drawer
does. The quest list uses clipped pixel scrolling with inertia; the quest
page still shows whole blocks from a scroll index.

A tap on a reward row shows that item's GameTooltip (there is no hover on a
touch screen); the next touch anywhere closes it: a tap lands on a
fullscreen catcher shown over the journal while it is open (the "..." menu's
pattern), a drag is read from the cursor (MobileJournal:ShowRewardTooltip).
]]

local UQ = UnrealQuest
local Client = UQ.Client
local MobileJournal = UQ:NewModule("MobileJournal")

local NAME = "UnrealQuestMobileJournal"
local JOB = "mobilejournal.frame"
-- Closed: the stock Quest Log is looked for this often. Open: every tick
-- (touch reading), the layout at most every REFRESH_INTERVAL unless a tap or
-- a model change asks sooner.
local CLOSED_INTERVAL = 0.15
local REFRESH_INTERVAL = 0.25
-- Seconds after activation the closed journal is built, and how long its
-- texture loader stays up after that.
local PREBUILD_JOB = "mobilejournal.prebuild"
local PREBUILD_DELAY = 2
local PREWARM_SECONDS = 2
-- The quest page's description and rewards are read again this often.
local DETAIL_READ_INTERVAL = 2
-- Touch reading, the values unrealMap's MapMobile.lua and the map drawer use.
local TOUCH_GAP = 0.2
-- Finger travel (design units) that scrolls the quest page one block.
local DETAIL_STEP = 64
-- Cursor travel (screen pixels) from where a reward tooltip opened that
-- counts as the next touch and closes it.
local TIP_SLOP = 12
-- How long Abandon waits for its confirming second tap.
local CONFIRM_TIME = 4
-- Items listed per reward group, laid out this many to a row with this
-- design-unit gap between the columns.
local MAX_REWARDS = 6
local REWARD_COLUMNS = 2
local REWARD_COLUMN_GAP = 24
local TABS = { "all", "zone" }
local BLOCK_KINDS = { "title", "status", "objective", "heading", "text", "reward", "money" }

MobileJournal.active = false
MobileJournal.built = false
MobileJournal.buildFailed = false
MobileJournal.shown = false
MobileJournal.tab = "all"
MobileJournal.searching = false
MobileJournal.searchText = ""
MobileJournal.selectedKey = nil
MobileJournal.revealKey = nil
MobileJournal.listScroll = 1
MobileJournal.listMax = 1
MobileJournal.detailScroll = 1
MobileJournal.detailMax = 1
-- Folded quest-log headers, by header text, for the session.
MobileJournal.collapsed = {}
MobileJournal.menuOpen = false
-- The abandon confirmation: until when it holds, and the quest it was asked for.
MobileJournal.confirmUntil = nil
MobileJournal.confirmKey = nil
MobileJournal.dirty = false
MobileJournal.signature = nil
MobileJournal.taps = 0
-- The reward tooltip a tap opened: { owner, key, touch, x, y }, or nil.
MobileJournal.rewardTip = nil
MobileJournal.opens = 0
MobileJournal.takeovers = 0

local function Spec()
    return Client.MOBILE_JOURNAL
end

local function Color(name)
    return Client.MOBILE_JOURNAL.COLOR[name]
end

-- Design units to UIParent units.
local function S(value)
    return value * (MobileJournal.s or 1)
end

local function QuestTitle(quest)
    return UQ.GetQuestDisplayTitle(quest) or quest.title or "?"
end

local function LevelTitle(quest)
    if type(quest.level) == "number" and quest.level > 0 then
        return "[" .. UQ.FormatQuestLevel(quest.level, quest) .. "] " .. QuestTitle(quest)
    end
    return QuestTitle(quest)
end

local function IsFollowed(quest)
    local mainQuest = UQ:GetModule("MainQuest")
    return mainQuest and quest and mainQuest:IsMain(quest.titleKey) or false
end

-- Followed by the player's own choice, not the automatic nearest quest.
local function IsPinned(quest)
    local mainQuest = UQ:GetModule("MainQuest")
    return mainQuest and quest and mainQuest:IsMain(quest.titleKey)
        and not mainQuest:IsAutomatic() or false
end

-- The quest's log row when the model's index still points at it (the index
-- can be one poll stale after an accept or a turn-in), else nil.
local function LiveIndex(quest)
    local index = quest and quest.index
    if type(index) ~= "number" then
        return nil
    end
    local title = Client.GetQuestLogEntry(index)
    if title and UQ.NameKey(title) == quest.titleKey then
        return index
    end
    return nil
end

local function Paint(object, color)
    if object and color then
        Client.SetMapDrawerColor(object, color)
    end
end

local function Show(object, shown)
    if shown then
        Client.ShowObject(object)
    else
        Client.HideObject(object)
    end
end

-- TOPLEFT of `object` at design (x, y) from the screen's top-left; a size
-- given in design units.
local function At(object, x, y, width, height, owner)
    if not object then
        return
    end
    owner = owner or MobileJournal.root
    Client.PlaceMapDrawerObject(object, "TOPLEFT", owner, "TOPLEFT", S(x), -S(y))
    if width or height then
        Client.SetObjectSize(object, width and S(width) or nil, height and S(height) or nil)
    end
end

-- `object`'s `point` on `relative`'s `relativePoint`, design offsets.
local function Pin(object, point, relative, relativePoint, x, y)
    if object and relative then
        Client.PlaceMapDrawerObject(object, point, relative, relativePoint, S(x or 0), S(y or 0))
    end
end

-- `object` over the whole of `target`.
local function Cover(object, target)
    if object and target then
        Client.PlaceMapDrawerObject(object, "TOPLEFT", target, "TOPLEFT", 0, 0)
        Client.PlaceMapDrawerObject(object, "BOTTOMRIGHT", target, "BOTTOMRIGHT", 0, 0, true)
    end
end

local function Label(owner, template)
    return Client.AddMobileJournalLabel(owner, template)
end

-- One line of `text` at `size` within `limit` design units; returns the
-- drawn width in design units.
local function Fit(label, text, size, limit, color)
    if not label then
        return 0
    end
    Client.SizeMobileJournalLabel(label, S(size))
    local width = Client.FitMobileJournalLabel(label, text, S(limit))
    Paint(label, color)
    return width / (MobileJournal.s or 1)
end

-- Wrapped `text` at `size` and `width`; returns its height in design units.
local function Wrap(label, text, size, width, color)
    if not label then
        return 0
    end
    Client.SizeMobileJournalLabel(label, S(size))
    local height = Client.WrapMobileJournalLabel(label, text, S(width))
    Paint(label, color)
    return height / (MobileJournal.s or 1)
end

-- Taps ---------------------------------------------------------------------------

local function OnTap(button)
    MobileJournal:OnTap(button)
end

-- "kind:index" of a reward row's item, nil for none (defined with the tooltip).
local RewardKey

local function Button(name, parent)
    return Client.CreateMapDrawerButton(NAME .. name, parent, nil, OnTap)
end

function MobileJournal:OnTap(button)
    local action = button and button.unrealQuestAction
    if not action or not self.shown then
        return
    end
    local subject = button.unrealQuestSubject
    self.taps = self.taps + 1
    local now = Client.Now() or 0
    -- The tap's landing becomes the current touch first (the driver may not
    -- have read it yet), so a tooltip this tap opens belongs to it.
    self:StepTouch(now)
    if action == "select" or action == "fold" then
        local x, y = Client.GetCursorPixels()
        if not Client.IsCursorOnObject(self.listArea, x, y) then return end
        if (self.listVelocity or 0) ~= 0 or now - (self.listDraggedAt or -10) < 0.25
                or now - (self.listCaughtAt or -10) < 0.25 then
            self.listVelocity, self.touch = 0, nil
            return
        end
    end
    -- Any tap closes an open reward tooltip; a tap on its own row only that.
    local open = self.rewardTip
    if open then
        self:HideRewardTooltip("tap " .. action)
    end
    if action == "tipdismiss" then
        return
    end
    if action == "reward" then
        if not open or open.owner ~= button or open.key ~= RewardKey(subject) then
            self:ShowRewardTooltip(button, subject)
        end
        return
    end
    if action ~= "abandon" then
        self.confirmUntil = nil
    end
    if action == "close" then
        self:Close()
        return
    elseif action == "dungeons" then
        -- The window takes the journal's place; a failed open keeps the journal.
        if UQ:GetModule("DungeonWindow"):Open() then
            self:Close()
        end
        return
    elseif action == "tab" then
        self.tab = subject
        self.listScroll = 1
        self.listVelocity, self.touch = 0, nil
        -- The current tab tapped again changes nothing else: redraw anyway.
        self.signature = nil
    elseif action == "search" then
        self:SetSearching(not self.searching)
    elseif action == "fold" then
        self.collapsed[subject] = not self.collapsed[subject] or nil
    elseif action == "select" then
        if subject and subject.titleKey ~= self.selectedKey then
            self.selectedKey = subject.titleKey
            self.detailScroll = 1
        end
        self.menuOpen = false
    elseif action == "dismiss" then
        self.menuOpen = false
    elseif action == "more" then
        self.menuOpen = not self.menuOpen
    elseif action == "scroll" then
        self:StepScroll(subject)
    else
        self:RunQuestAction(action, self:GetSelectedQuest(), now)
        if not self.shown then
            return
        end
    end
    self.dirty = true
    self:Refresh()
end

-- Reward tooltip -----------------------------------------------------------------

RewardKey = function(block)
    if not block or not block.itemKind or not block.itemIndex then
        return nil
    end
    return block.itemKind .. ":" .. block.itemIndex
end

-- The item's tooltip above its row (ANCHOR_TOPLEFT: the row spans the page,
-- the default ANCHOR_RIGHT would put it off the screen's right edge), with
-- unrealUI's price and comparison when installed, as on the desktop log.
function MobileJournal:ShowRewardTooltip(button, block)
    local key = RewardKey(block)
    local index = LiveIndex(self:GetSelectedQuest())
    if not key or not index then
        return false
    end
    if not Client.ShowQuestLogItemTooltip(button, index, block.itemKind, block.itemIndex, "ANCHOR_TOPLEFT") then
        return false
    end
    Client.ShowUnrealUIRewardCompare(block.itemKind, block.itemIndex, index)
    local x, y = Client.GetCursorPixels()
    self.rewardTip = { owner = button, key = key, touch = self.touch, x = x, y = y }
    if self.tipCatcher then
        Client.ShowObject(self.tipCatcher)
    end
    local shown, owned = Client.ReadGameTooltipState(button)
    UQ:Debug("journal reward tip: open " .. key .. " shown=" .. tostring(shown)
        .. " owned=" .. tostring(owned) .. " catcher=" .. tostring(self.tipCatcher ~= nil))
    return true
end

-- Whether the next touch has come since the tooltip opened: the cursor left
-- the opening tap's spot (a tap elsewhere or a drag; the cursor follows the
-- finger, mobile.touch_drag_no_mouse_events), or the driver read a new touch.
function MobileJournal:IsRewardTipTouched()
    local open = self.rewardTip
    if not open then
        return false
    end
    if self.touch ~= open.touch then
        return true
    end
    local x, y = Client.GetCursorPixels()
    if not x or not open.x then
        return false
    end
    return math.abs(x - open.x) > TIP_SLOP or math.abs(y - open.y) > TIP_SLOP
end

function MobileJournal:HideRewardTooltip(reason)
    local open = self.rewardTip
    if not open then
        return
    end
    self.rewardTip = nil
    if self.tipCatcher then
        Client.HideObject(self.tipCatcher)
    end
    Client.HideUnrealUIRewardCompare()
    -- No owner check: unrealUI's comparison may re-own GameTooltip, and the
    -- tooltip is ours while rewardTip is set.
    local before, afterHide, final = Client.HideQuestLogItemTooltip()
    self.rewardTipCloses = (self.rewardTipCloses or 0) + 1
    -- Read again a moment later on the driver: whether something re-shows it.
    self.tipCheckAt = (Client.Now() or 0) + 0.3
    UQ:Debug("journal reward tip: close (" .. tostring(reason) .. ") shown before="
        .. tostring(before) .. " afterHide=" .. tostring(afterHide) .. " final=" .. tostring(final))
end

function MobileJournal:RunQuestAction(action, quest, now)
    if not quest then
        return
    end
    if action == "map" then
        local clicks = UQ:GetModule("QuestClicks")
        self:Close()
        if clicks then
            -- The map drawer opens with this quest followed and lit.
            local drawer = UQ:GetModule("MapDrawer")
            if drawer then
                drawer:ExpandOnShow(quest)
            end
            clicks:RevealOnMap(quest)
        end
    elseif action == "follow" then
        -- The automatic nearest quest is pinned; a pinned one goes back to
        -- the automatic choice; any other is followed (QuestClicks:Select,
        -- the desktop click).
        local mainQuest = UQ:GetModule("MainQuest")
        if mainQuest and mainQuest:IsMain(quest.titleKey) and mainQuest:IsAutomatic() then
            mainQuest:Set(quest.titleKey)
        else
            local clicks = UQ:GetModule("QuestClicks")
            if clicks then
                clicks:Select(quest, "mobileJournal")
            end
        end
        self.menuOpen = false
    elseif action == "link" then
        -- The journal covers the chat input, so it closes first.
        self:Close()
        Client.InsertChatText("[" .. (quest.title or QuestTitle(quest)) .. "]")
    elseif action == "share" then
        local index = LiveIndex(quest)
        if index then
            Client.ShareQuestLogEntry(index)
        end
        self.menuOpen = false
    elseif action == "abandon" then
        -- The selection can move on its own between the two taps (the quest
        -- left the log), and the second tap must not abandon another quest.
        if not self:IsConfirmingAbandon(quest, now) then
            self.confirmUntil = now + CONFIRM_TIME
            self.confirmKey = quest.titleKey
            return
        end
        self.confirmUntil = nil
        self.menuOpen = false
        local index = LiveIndex(quest)
        if index and Client.AbandonQuestLogEntry(index) then
            self.selectedKey = nil
            self.detailScroll = 1
            self.detailCache = nil
        end
    end
end

function MobileJournal:IsConfirmingAbandon(quest, now)
    return self.confirmUntil ~= nil and now < self.confirmUntil
        and quest ~= nil and quest.titleKey == self.confirmKey
end

-- Search ---------------------------------------------------------------------------

function MobileJournal:SetSearching(searching)
    self.searching = searching and true or false
    self.searchText = ""
    self.listScroll = 1
    self.listVelocity, self.touch = 0, nil
    if not self.searching and self.searchBox then
        Client.ResetMobileJournalSearch(self.searchBox)
    end
end

-- Building -------------------------------------------------------------------------

-- The Modern WoW MinimalScrollBar: track (BORDER, under the thumb), thumb
-- body (ARTWORK) under its bottom cap (OVERLAY, which fades in over the
-- body), and two stepper Buttons named `area` .. "Up"/"Down" that step the
-- `area` scroll by one.
function MobileJournal:BuildScrollbar(owner, area)
    local art = Client.AddMobileJournalArt
    local bar = {
        trackTop = art(owner, "BORDER", "Scroll_TrackTop"),
        track = art(owner, "BORDER", "Scroll_TrackMiddle"),
        trackBottom = art(owner, "BORDER", "Scroll_TrackBottom"),
        thumbTop = art(owner, "ARTWORK", "Scroll_ThumbTop"),
        thumb = art(owner, "ARTWORK", "Scroll_ThumbMiddle"),
        thumbBottom = art(owner, "OVERLAY", "Scroll_ThumbBottom"),
    }
    local steps = { "Up", "Down" }
    local index = 1
    while steps[index] do
        local step = steps[index]
        local button = Button(area .. "Scroll" .. step, owner)
        if button then
            button.unrealQuestAction = "scroll"
            button.unrealQuestSubject = area .. step
            button.art = art(button, "ARTWORK", "Scroll_" .. step)
            Pin(button.art, "CENTER", button, "CENTER", 0, 0)
        end
        bar[string.lower(step)] = button
        index = index + 1
    end
    return bar
end

-- A stepper tap: the list glides one row, the page moves one block.
function MobileJournal:StepScroll(subject)
    local list = subject == "listUp" or subject == "listDown"
    if list then
        local direction = subject == "listUp" and -1 or 1
        self.touch = nil
        self.listVelocity = direction * ((Spec().ROW_HEIGHT + Spec().ROW_GAP) * 5 + 25)
        return
    end
    local value = self.detailScroll + (subject == "detailUp" and -1 or 1)
    if value >= 1 and value <= (self.detailMax or 1) then
        self.detailScroll = value
    end
end

-- A Button whose face is one journal piece over its whole size.
function MobileJournal:IconButton(name, parent, piece, action)
    local button = Button(name, parent)
    if button then
        button.unrealQuestAction = action
        button.art = Client.AddMobileJournalArt(button, "ARTWORK", piece)
        Cover(button.art, button)
    end
    return button
end

-- A Button on a three-slice face with a centred label.
function MobileJournal:FacedButton(name, parent, family, action)
    local button = Button(name, parent)
    if button then
        button.unrealQuestAction = action
        button.slices = Client.BuildMobileJournalSlices(button, "BORDER", family)
        button.label = Label(button, "GameFontNormal")
    end
    return button
end

function MobileJournal:Build()
    local root = Client.CreateMobileJournal(NAME)
    if not root then
        return false
    end
    self.root = root
    local art = Client.AddMobileJournalArt

    self.fill = art(root, "BACKGROUND", "List_Tile")
    Cover(self.fill, root)
    self.outer = Client.BuildMobileJournalFrame(root, "BORDER")
    self.header = art(root, "ARTWORK", "Header_Background")
    self.emblem = art(root, "OVERLAY", "Header_Emblem")
    self.title = Label(root, "GameFontNormalLarge")
    self.count = Label(root, "GameFontHighlight")
    self.close = self:IconButton("Close", root, "Close", "close")
    local database = UQ:GetModule("Database")
    if UQ:GetModule("DungeonWindow") and database and database.available then
        self.dungeons = self:FacedButton("Dungeons", root, "Button_Dark", "dungeons")
    end

    local left = Client.CreateMobileJournalPanel(NAME .. "List", root, 1)
    local right = Client.CreateMobileJournalPanel(NAME .. "Quest", root, 1)
    if not left or not right then
        return false
    end
    self.left, self.right = left, right
    self.leftFrame = Client.BuildMobileJournalFrame(left, "BORDER", "List_Tile")
    self.tabs = {}
    local index = 1
    while TABS[index] do
        local key = TABS[index]
        local tab = self:FacedButton("Tab" .. key, left, "Tab_Normal", "tab")
        if tab then
            tab.unrealQuestSubject = key
            self.tabs[key] = tab
        end
        index = index + 1
    end
    self.searchButton = self:IconButton("Search", left, "Search", "search")
    self.searchHolder = Client.CreateMobileJournalPanel(NAME .. "SearchField", left, 1)
    if self.searchHolder then
        self.searchSlices = Client.BuildMobileJournalSlices(self.searchHolder, "BORDER", "Field")
        self.searchGlass = art(self.searchHolder, "ARTWORK", "Field_Glass")
        self.searchHint = Label(self.searchHolder, "GameFontHighlight")
        self.searchBox = Client.CreateMobileJournalSearchBox(self.searchHolder, NAME .. "SearchBox")
    end
    self.listArea, self.listChild, self.listBody = Client.CreateMobileJournalList(NAME .. "ListArea", left)
    if not self.listArea then return false end
    self.listBar = self:BuildScrollbar(left, "list")
    self.rows = { section = {}, quest = {} }
    self.emptyList = Label(left, "GameFontHighlight")

    self.rightFrame = Client.BuildMobileJournalFrame(right, "BORDER", "List_Tile")
    local content = Client.CreateMobileJournalPanel(NAME .. "Page", right, 1)
    if not content then
        return false
    end
    self.content = content
    self.contentFrame = Client.BuildMobileJournalFrame(content, "BORDER", "Content_Tile")
    self.zoneArt = art(content, "ARTWORK", nil)
    Client.SetMobileJournalZoneArt(self.zoneArt, nil)
    self.zoneArtFade = art(content, "OVERLAY", "Art_Fade")
    Client.HideObject(self.zoneArtFade)
    -- The page's own text sits a level above it, so the fade never dims it.
    self.pageText = Client.CreateMobileJournalPanel(NAME .. "PageText", content, 1)
    Cover(self.pageText, content)
    self.detailArea = Client.CreateMobileJournalPanel(NAME .. "PageArea", content, 0)
    -- The page's scrollbar sits a level above the page, as the blocks do, so
    -- the zone art (the page's own ARTWORK) runs under it.
    self.detailBarPanel = Client.CreateMobileJournalPanel(NAME .. "PageBar", content, 1)
    Cover(self.detailBarPanel, content)
    self.detailBar = self:BuildScrollbar(self.detailBarPanel or content, "detail")
    self.blocks = {}
    self.emptyDetail = Label(content, "GameFontHighlight")

    self.track = self:FacedButton("Follow", right, "Button_Gold", "follow")
    if self.track then
        Client.ClearMobileJournalLabelShadow(self.track.label)
    end
    self.map = self:FacedButton("Map", right, "Button_Dark", "map")
    self.more = self:IconButton("More", right, "More", "more")

    -- The "..." menu, over everything, and a catcher under it that closes
    -- it on a tap anywhere else.
    self.catcher = Client.CreateMapDrawerButton(NAME .. "MenuCatcher", root, nil, OnTap)
    -- Over everything while a reward tooltip is open: the next tap anywhere
    -- lands here and only closes the tooltip.
    self.tipCatcher = Client.CreateMapDrawerButton(NAME .. "TipCatcher", root, nil, OnTap)
    if self.tipCatcher then
        self.tipCatcher.unrealQuestAction = "tipdismiss"
        Client.RaiseMobileJournalObject(self.tipCatcher, root, 50)
        Cover(self.tipCatcher, root)
        Client.HideObject(self.tipCatcher)
    end
    self.menu = Client.CreateMobileJournalPanel(NAME .. "Menu", root, 40)
    if self.catcher then
        self.catcher.unrealQuestAction = "dismiss"
        Client.RaiseMobileJournalObject(self.catcher, root, 30)
        Cover(self.catcher, root)
        Client.HideObject(self.catcher)
    end
    if self.menu then
        self.menuFrame = Client.BuildMobileJournalFrame(self.menu, "BORDER", "Content_Tile")
        self.menuPointer = art(self.menu, "ARTWORK", "Menu_Pointer")
        Client.HideObject(self.menu)
    end
    self.menuItems = {}
    return true
end

-- Static layout: everything that only moves with the screen's scale.
function MobileJournal:Layout()
    local spec = Spec()
    local W, H = self.W, self.H
    local unit = S(spec.FRAME_UNIT)
    local root = self.root
    Client.LayMobileJournalFrame(self.outer, root, unit)
    At(self.header, 0, 0, W, spec.HEADER_HEIGHT)
    local emblem = spec.PIECES.Header_Emblem
    At(self.emblem, spec.EMBLEM_X, spec.EMBLEM_Y, emblem[1], emblem[2])
    Pin(self.title, "LEFT", root, "TOPLEFT", spec.TITLE_X, -spec.HEADER_HEIGHT / 2)
    local closeX = W - spec.CLOSE_RIGHT - spec.CLOSE_WIDTH
    At(self.close, closeX, spec.CLOSE_TOP, spec.CLOSE_WIDTH, spec.CLOSE_HEIGHT)
    local countRight = closeX - spec.COUNT_GAP
    if self.dungeons then
        local x = countRight - spec.DUNGEON_WIDTH
        At(self.dungeons, x, (spec.HEADER_HEIGHT - spec.DUNGEON_HEIGHT) / 2,
            spec.DUNGEON_WIDTH, spec.DUNGEON_HEIGHT)
        Client.PlaceMobileJournalSlices(self.dungeons.slices, self.dungeons, S(spec.DUNGEON_HEIGHT))
        Pin(self.dungeons.label, "CENTER", self.dungeons, "CENTER", 0, 2)
        countRight = x - spec.COUNT_GAP
    end
    Pin(self.count, "RIGHT", root, "TOPLEFT", countRight, -spec.HEADER_HEIGHT / 2)

    local panelHeight = H - spec.PANEL_TOP - spec.PANEL_BOTTOM
    At(self.left, spec.MARGIN, spec.PANEL_TOP, spec.LEFT_WIDTH, panelHeight)
    Client.LayMobileJournalFrame(self.leftFrame, self.left, unit)

    -- Three equal tabs, then the search button at the panel's right.
    local tabsLeft = spec.MARGIN + spec.TAB_LEFT
    local searchX = spec.MARGIN + spec.LEFT_WIDTH - spec.SEARCH_RIGHT - spec.SEARCH_WIDTH
    local tabsWidth = searchX - spec.TAB_GAP - tabsLeft
    local tabCount = table.getn(TABS)
    local tabWidth = (tabsWidth - spec.TAB_GAP * (tabCount - 1)) / tabCount
    self.tabWidth = tabWidth
    local index = 1
    while TABS[index] do
        local tab = self.tabs[TABS[index]]
        if tab then
            At(tab, tabsLeft + (index - 1) * (tabWidth + spec.TAB_GAP), spec.TAB_TOP, tabWidth, spec.TAB_HEIGHT)
            Client.PlaceMobileJournalSlices(tab.slices, tab, S(spec.TAB_HEIGHT))
            Pin(tab.label, "CENTER", tab, "CENTER", 0, 2)
        end
        index = index + 1
    end
    At(self.searchButton, searchX, spec.TAB_TOP - 1, spec.SEARCH_WIDTH, spec.SEARCH_HEIGHT)
    if self.searchHolder then
        -- SearchBoxTemplate's bed, centred in the tab band, its magnifier
        -- inside at the left.
        At(self.searchHolder, tabsLeft, spec.TAB_TOP + (spec.TAB_HEIGHT - spec.FIELD_HEIGHT) / 2,
            tabsWidth, spec.FIELD_HEIGHT)
        Client.PlaceMobileJournalSlices(self.searchSlices, self.searchHolder, S(spec.FIELD_HEIGHT))
        Pin(self.searchGlass, "LEFT", self.searchHolder, "LEFT", spec.FIELD_GLASS_X, 0)
        Client.SetObjectSize(self.searchGlass, S(spec.FIELD_GLASS), S(spec.FIELD_GLASS))
        Pin(self.searchHint, "LEFT", self.searchHolder, "LEFT", spec.FIELD_TEXT_X + 2, 0)
        if self.searchBox then
            -- An EditBox draws its text at the TOP of its own height, so the
            -- box starts where a centred text line does, and runs to the
            -- bed's bottom so a tap under the line still lands on it.
            local lineTop = (spec.FIELD_HEIGHT - spec.SEARCH_TEXT_SIZE) / 2
            Pin(self.searchBox, "BOTTOMLEFT", self.searchHolder, "BOTTOMLEFT", spec.FIELD_TEXT_X, 0)
            Client.SetObjectSize(self.searchBox, S(tabsWidth - spec.FIELD_TEXT_X - 24),
                S(spec.FIELD_HEIGHT - lineTop))
            Client.SizeMobileJournalSearchBox(self.searchBox, S(spec.SEARCH_TEXT_SIZE))
        end
    end
    local listX = spec.MARGIN + spec.LIST_LEFT
    self.listWidth = spec.LEFT_WIDTH - spec.LIST_LEFT - spec.LIST_RIGHT
    At(self.listArea, listX, spec.LIST_TOP, self.listWidth, spec.LIST_BOTTOM - spec.LIST_TOP)
    Client.SetObjectSize(self.listChild, S(self.listWidth), S(spec.LIST_BOTTOM - spec.LIST_TOP))
    Client.SetObjectSize(self.listBody, S(self.listWidth), S(spec.LIST_BOTTOM - spec.LIST_TOP))
    Client.UpdateScrollChildRect(self.listArea)
    Pin(self.emptyList, "TOP", self.listArea, "TOP", 0, -40)

    local rightX = spec.MARGIN + spec.LEFT_WIDTH + spec.GUTTER
    local rightWidth = W - rightX - spec.MARGIN
    self.rightX = rightX
    At(self.right, rightX, spec.PANEL_TOP, rightWidth, panelHeight)
    Client.LayMobileJournalFrame(self.rightFrame, self.right, unit)
    At(self.content, rightX + spec.CONTENT_INSET, spec.PANEL_TOP + spec.CONTENT_INSET,
        rightWidth - spec.CONTENT_INSET * 2, H - spec.PANEL_TOP - spec.CONTENT_INSET - spec.CONTENT_BOTTOM)
    Client.LayMobileJournalFrame(self.contentFrame, self.content, unit)
    -- The zone art strip across the page top; its height follows the page
    -- (DrawDetail: down to the first box under the title).
    self.zoneArtX = rightX + spec.CONTENT_INSET + spec.ZONE_ART_INSET
    self.zoneArtTop = spec.PANEL_TOP + spec.CONTENT_INSET + spec.ZONE_ART_INSET
    self.zoneArtWidth = W - spec.MARGIN - spec.CONTENT_INSET - spec.ZONE_ART_RIGHT - self.zoneArtX
    self.pageLeft = rightX + spec.CONTENT_X
    self.pageWidth = W - spec.MARGIN - spec.CONTENT_RIGHT - self.pageLeft
    At(self.detailArea, self.pageLeft, spec.DETAIL_TOP, self.pageWidth, spec.DETAIL_BOTTOM - spec.DETAIL_TOP)
    Pin(self.emptyDetail, "CENTER", self.detailArea, "CENTER", 0, 0)

    -- Follow Quest, Show on Map, then the round "..." at the right.
    local moreX = W - spec.MARGIN - spec.MORE_RIGHT - spec.MORE_SIZE
    local buttonsLeft = rightX + spec.BUTTON_LEFT
    local room = moreX - spec.BUTTON_GAP - buttonsLeft - spec.BUTTON_GAP
    local trackWidth = math.floor(room * spec.TRACK_SHARE)
    self.trackWidth, self.mapWidth, self.moreX = trackWidth, room - trackWidth, moreX
    At(self.track, buttonsLeft, spec.BUTTON_TOP, trackWidth, spec.BUTTON_HEIGHT)
    At(self.map, buttonsLeft + trackWidth + spec.BUTTON_GAP, spec.BUTTON_TOP, room - trackWidth, spec.BUTTON_HEIGHT)
    At(self.more, moreX, spec.BUTTON_TOP, spec.MORE_SIZE, spec.MORE_SIZE)
    local buttons = { self.track, self.map }
    index = 1
    while index <= 2 do
        local button = buttons[index]
        if button then
            Client.PlaceMobileJournalSlices(button.slices, button, S(spec.BUTTON_HEIGHT))
            Pin(button.label, "CENTER", button, "CENTER", 0, 2)
        end
        index = index + 1
    end
end

-- Re-lays the static frame when the screen's scale changed (or at the first
-- open); true when it did.
function MobileJournal:UpdateScale()
    local s, W, H = Client.GetMobileJournalScale()
    if not s then
        s, W, H = self.s or 1, self.W or 1672, self.H or Spec().DESIGN_HEIGHT
    end
    if self.s and math.abs(s - self.s) < 0.0001 and math.abs(W - self.W) < 0.5 then
        return false
    end
    self.s, self.W, self.H = s, W, H
    self:Layout()
    self.signature = nil
    return true
end

-- Model ----------------------------------------------------------------------------

local function Lower(text)
    return string.lower(type(text) == "string" and text or "")
end

-- The section a quest is listed under: its quest-log header.
local function SectionKey(quest)
    return type(quest.zone) == "string" and quest.zone or ""
end

-- The list: one section per quest-log header, in the log's order, each with its
-- quests (complete ones first, otherwise in the log's order) unless folded (a
-- search unfolds everything). Also returns the quests that passed the tab and
-- the search, in list order, and the log's quest count.
function MobileJournal:BuildEntries()
    local state = UQ:GetModule("QuestState")
    local quests = state and state:GetOrderedQuests() or {}
    local test = nil
    if self.tab == "zone" then
        local trackerFrame = UQ:GetModule("TrackerFrame")
        if trackerFrame and trackerFrame.GetCurrentZoneQuestTest then
            test = trackerFrame:GetCurrentZoneQuestTest()
        end
    end
    local needle = self.searching and Lower(UQ.Trim(self.searchText) or "") or ""
    local sections, order, shown = {}, {}, {}
    local index = 1
    while quests[index] do
        local quest = quests[index]
        local keep = true
        if test then
            keep = test(quest) and true or false
        end
        if keep and needle ~= "" then
            keep = string.find(Lower(QuestTitle(quest)), needle, 1, true) ~= nil
                or string.find(Lower(quest.zone), needle, 1, true) ~= nil
        end
        if keep then
            local zone = SectionKey(quest)
            local section = sections[zone]
            if not section then
                section = { zone = zone, quests = {}, done = 0 }
                sections[zone] = section
                table.insert(order, section)
            end
            if quest.isComplete == 1 then
                section.done = section.done + 1
                table.insert(section.quests, section.done, quest)
            else
                table.insert(section.quests, quest)
            end
        end
        index = index + 1
    end
    local entries = {}
    index = 1
    while order[index] do
        local section = order[index]
        local count = table.getn(section.quests)
        if count > 0 then
            local folded = self.collapsed[section.zone] and needle == "" or false
            table.insert(entries, {
                kind = "section", zone = section.zone, count = count, folded = folded,
            })
            local questIndex = 1
            while section.quests[questIndex] do
                local quest = section.quests[questIndex]
                if not folded then
                    table.insert(entries, { kind = "quest", quest = quest })
                end
                table.insert(shown, quest)
                questIndex = questIndex + 1
            end
        end
        index = index + 1
    end
    return entries, shown, table.getn(quests)
end

local function Contains(list, quest)
    local index = 1
    while list[index] do
        if list[index] == quest then
            return true
        end
        index = index + 1
    end
    return false
end

-- The quest on the right page: the player's choice while the list shows it,
-- else the followed quest, else the first one listed.
function MobileJournal:ResolveSelection(shown)
    local state = UQ:GetModule("QuestState")
    local quest = self.selectedKey and state and state:GetQuest(self.selectedKey)
    if not quest or not Contains(shown, quest) then
        quest = nil
        local mainQuest = UQ:GetModule("MainQuest")
        local followed = mainQuest and mainQuest:GetQuest()
        if followed and Contains(shown, followed) then
            quest = followed
        else
            quest = shown[1]
        end
        local key = quest and quest.titleKey or nil
        if key ~= self.selectedKey then
            self.selectedKey = key
            self.detailScroll = 1
        end
    end
    return quest
end

function MobileJournal:GetSelectedQuest()
    local state = UQ:GetModule("QuestState")
    return self.selectedKey and state and state:GetQuest(self.selectedKey) or nil
end

-- Brings a quest asked for by Open into the list: back to All without a
-- search when the current view hides it, its header unfolded, and the list
-- scrolled so its row (and its header when possible) shows.
function MobileJournal:RevealPending(shown)
    local state = UQ:GetModule("QuestState")
    local quest = self.revealKey and state and state:GetQuest(self.revealKey)
    self.revealKey = nil
    if not quest then
        return nil
    end
    if not Contains(shown, quest) then
        self.tab = "all"
        if self.searching then
            self:SetSearching(false)
        end
    end
    self.collapsed[SectionKey(quest)] = nil
    local entries, revealed, total = self:BuildEntries()
    self.selectedKey = quest.titleKey
    local index = 1
    while entries[index] do
        if entries[index].quest == quest then
            local top, before, n = Spec().ROW_SELECTED_GROW, 0, 1
            while n < index do
                before = top
                top = top + self:EntryHeight(entries[n]) + Spec().ROW_GAP
                n = n + 1
            end
            local bottom = top + self:EntryHeight(entries[index]) + Spec().ROW_SELECTED_GROW
            if top < self.listScroll - 1 or bottom > self.listScroll - 1 + Spec().LIST_BOTTOM - Spec().LIST_TOP then
                self.listScroll = 1 + before
                self.listVelocity = 0
            end
            break
        end
        index = index + 1
    end
    return entries, revealed, total
end

-- The page's description and rewards, read on its own row's selection, again
-- after DETAIL_READ_INTERVAL. A stale row index keeps the last read.
function MobileJournal:ReadDetail(quest, now)
    local cache = self.detailCache
    if cache and cache.key == quest.titleKey and cache.complete == quest.isComplete
            and now - cache.at < DETAIL_READ_INTERVAL then
        return cache
    end
    local index = LiveIndex(quest)
    if not index then
        if cache and cache.key == quest.titleKey then
            return cache
        end
        cache = { key = quest.titleKey, at = now, rewards = { money = 0, rewards = {}, choices = {} } }
        self.detailCache = cache
        return cache
    end
    local description, summary = Client.GetQuestLogTexts(index)
    cache = {
        key = quest.titleKey,
        complete = quest.isComplete,
        at = now,
        description = description,
        summary = summary,
        rewards = Client.GetQuestLogRewardList(index),
    }
    self.detailCache = cache
    return cache
end

-- Paragraphs of a quest text: "$B" codes and line breaks split it, blank
-- lines dropped.
local function Paragraphs(text, into)
    if type(text) ~= "string" then
        return
    end
    text = string.gsub(text, "%$[Bb]", "\n")
    text = string.gsub(text, "\r", "")
    local start = 1
    local length = string.len(text)
    while start <= length do
        local stop = string.find(text, "\n", start, true)
        local piece = string.sub(text, start, (stop or length + 1) - 1)
        piece = UQ.Trim(piece)
        if piece and piece ~= "" then
            table.insert(into, piece)
        end
        if not stop then
            break
        end
        start = stop + 1
    end
end

local function AddBlock(blocks, kind, block)
    block.kind = kind
    table.insert(blocks, block)
    return block
end

-- The right page as a stack of blocks, each with the gap above it.
function MobileJournal:BuildBlocks(quest, detail)
    local spec = Spec()
    local blocks = {}
    AddBlock(blocks, "title", { text = QuestTitle(quest), gap = 0 })

    local parts = {}
    if type(quest.level) == "number" and quest.level > 0 then
        table.insert(parts, UQ.L("MOBILE_JOURNAL_LEVEL",
            UQ.FormatQuestLevel(quest.level, quest)))
    end
    if type(quest.zone) == "string" and quest.zone ~= "" then
        table.insert(parts, quest.zone)
    end
    local info = table.concat(parts, "  -  ")
    local status = { gap = 12, complete = quest.isComplete == 1, info = info }
    if quest.isComplete == -1 then
        status.info = UQ.L("MOBILE_JOURNAL_FAILED") .. (info ~= "" and "  -  " .. info or "")
        status.failed = true
    end
    if status.complete or status.info ~= "" then
        AddBlock(blocks, "status", status)
    end

    local objectives = quest.objectives or {}
    local any = false
    local index = 1
    while objectives[index] do
        local objective = objectives[index]
        if type(objective.text) == "string" and objective.text ~= "" then
            AddBlock(blocks, "objective", {
                text = objective.text,
                done = objective.finished and true or false,
                gap = any and 10 or 22,
            })
            any = true
        end
        index = index + 1
    end
    -- Without counted objectives the summary sentence is the one box.
    local summaryUsed = false
    if not any and detail and detail.summary then
        AddBlock(blocks, "objective", { text = detail.summary, done = quest.isComplete == 1, gap = 22 })
        summaryUsed = true
    end

    local paragraphs = {}
    Paragraphs(detail and detail.description, paragraphs)
    if not summaryUsed then
        Paragraphs(detail and detail.summary, paragraphs)
    end
    if table.getn(paragraphs) > 0 then
        AddBlock(blocks, "heading", { text = UQ.L("MOBILE_JOURNAL_DESCRIPTION"), gap = 22 })
        index = 1
        while paragraphs[index] do
            AddBlock(blocks, "text", { text = paragraphs[index], gap = index == 1 and 8 or spec.PARAGRAPH_GAP })
            index = index + 1
        end
    end

    local rewards = detail and detail.rewards
    local choices = rewards and rewards.choices or {}
    local items = rewards and rewards.rewards or {}
    local money = rewards and rewards.money or 0
    -- Experience and reputation come from the bundled data (QuestLogRewards);
    -- the client reports neither. Nothing for an unmatched quest.
    local rewardRows = UQ:GetModule("QuestLogRewards")
    local standing = rewardRows and rewardRows:GetLinesForQuest(quest.questId) or nil
    if table.getn(choices) > 0 or table.getn(items) > 0 or money > 0 or standing then
        AddBlock(blocks, "heading", { text = UQ.L("MOBILE_JOURNAL_REWARDS"), gap = 26 })
        -- Experience and reputation right under the heading, two to a row
        -- like the items (text only: no icon, no tooltip).
        local entry = 1
        local standingRow = nil
        while standing and standing[entry] do
            if not standingRow or table.getn(standingRow.items) == REWARD_COLUMNS then
                standingRow = { items = {}, gap = entry == 1 and 8 or 2, standing = true }
                AddBlock(blocks, "reward", standingRow)
            end
            table.insert(standingRow.items, {
                name = standing[entry].text, standing = true,
                rgb = { standing[entry].r, standing[entry].g, standing[entry].b },
            })
            entry = entry + 1
        end
        -- GearAdvisor's arrow and coin on the choices, its arrow on the
        -- guaranteed gear (MobileJournal:Refresh).
        local marks = detail and detail.marks
        -- Two items to a row, left to right (user request).
        local function Group(list, caption, guaranteed)
            AddBlock(blocks, "text", { text = caption, gap = 8, size = spec.INFO_SIZE, color = "muted" })
            local item = 1
            local row = nil
            while list[item] and item <= MAX_REWARDS do
                local entry = list[item]
                if not row or table.getn(row.items) == REWARD_COLUMNS then
                    row = { items = {}, gap = item == 1 and 8 or 4 }
                    AddBlock(blocks, "reward", row)
                end
                table.insert(row.items, {
                    name = entry.name, texture = entry.texture, count = entry.count,
                    quality = entry.quality, itemKind = entry.kind, itemIndex = entry.index,
                    advisor = marks and (guaranteed
                        and marks.guaranteed and marks.guaranteed[entry.index]
                        or not guaranteed and marks[entry.index]) or nil,
                })
                item = item + 1
            end
        end
        if table.getn(choices) > 0 then
            Group(choices, UQ.L("MOBILE_JOURNAL_CHOOSE"), false)
        end
        if table.getn(items) > 0 then
            Group(items, UQ.L("MOBILE_JOURNAL_RECEIVE"), true)
        elseif money > 0 and table.getn(choices) == 0 then
            AddBlock(blocks, "text", { text = UQ.L("MOBILE_JOURNAL_RECEIVE"), gap = 8, size = spec.INFO_SIZE, color = "muted" })
        end
        if money > 0 then
            AddBlock(blocks, "money", { copper = money, gap = 8 })
        end
    end
    return blocks
end

-- Drawing: list ---------------------------------------------------------------------

function MobileJournal:EntryHeight(entry)
    local spec = Spec()
    return entry.kind == "section" and spec.SECTION_HEIGHT or spec.ROW_HEIGHT
end

-- listScroll is one plus a continuous offset in design units.
function MobileJournal:MaxListScroll(entries)
    local spec, height = Spec(), 0
    local index = 1
    while entries[index] do
        height = height + self:EntryHeight(entries[index]) + spec.ROW_GAP
        index = index + 1
    end
    self.listContent = math.max(0, height - spec.ROW_GAP) + spec.ROW_SELECTED_GROW * 2
    return math.max(1, 1 + self.listContent - (spec.LIST_BOTTOM - spec.LIST_TOP))
end

function MobileJournal:MoveList(value)
    value = math.max(1, math.min(self.listMax or 1, value))
    if math.abs(value - self.listScroll) < 0.01 then return false end
    self.listScroll = value
    if self.listEntries then
        self:DrawList(self.listEntries, self.listSelected, self.listTotal, true)
    end
    return true
end

function MobileJournal:GetRow(kind, index)
    local pool = self.rows[kind]
    if pool[index] then
        return pool[index]
    end
    local row = Button("Row" .. kind .. index, self.listBody)
    if not row then
        return nil
    end
    if kind == "section" then
        row.slices = Client.BuildMobileJournalSlices(row, "BORDER", "Section")
        row.icon = Client.AddMobileJournalArt(row, "ARTWORK", "Fold_Minus")
        row.label = Label(row, "GameFontNormal")
        row.unrealQuestAction = "fold"
    else
        row.slices = Client.BuildMobileJournalSlices(row, "BORDER", "Row_Normal")
        row.label = Label(row, "GameFontNormal")
        row.follow = Client.AddMobileJournalArt(row, "ARTWORK", "Objective_Target")
        row.check = Client.AddMobileJournalArt(row, "ARTWORK", "Status_Green_Check")
        row.failed = Label(row, "GameFontHighlight")
        row.unrealQuestAction = "select"
    end
    pool[index] = row
    return row
end

function MobileJournal:DrawSection(row, entry, top)
    local spec = Spec()
    local width = self.listWidth
    At(row, 0, top, width, spec.SECTION_HEIGHT, self.listBody)
    Client.PlaceMobileJournalSlices(row.slices, row, S(spec.SECTION_HEIGHT))
    Pin(row.icon, "LEFT", row, "LEFT", spec.SECTION_ICON_X, 0)
    Client.SetObjectSize(row.icon, S(spec.SECTION_ICON), S(spec.SECTION_ICON))
    Client.SetMobileJournalArt(row.icon, entry.folded and "Fold_Plus" or "Fold_Minus")
    local text
    if entry.zone ~= "" then
        text = string.upper(entry.zone)
    else
        text = UQ.L("MOBILE_JOURNAL_OTHER")
    end
    if entry.folded then
        text = text .. "  (" .. entry.count .. ")"
    end
    Fit(row.label, text, spec.SECTION_SIZE, width - spec.SECTION_TEXT_X - 16, Color("section"))
    Pin(row.label, "LEFT", row, "LEFT", spec.SECTION_TEXT_X, 0)
    row.unrealQuestSubject = entry.zone
    Client.ShowObject(row)
end

function MobileJournal:DrawQuestRow(row, entry, top, selected)
    local spec = Spec()
    local quest = entry.quest
    local width = self.listWidth
    local grow = selected and spec.ROW_SELECTED_GROW or 0
    local height = spec.ROW_HEIGHT + grow * 2
    At(row, 0, top - grow, width, height, self.listBody)
    Client.SetMobileJournalSlicesFamily(row.slices, selected and "Row_Selected" or "Row_Normal")
    Client.PlaceMobileJournalSlices(row.slices, row, S(height))

    -- A complete quest is ticked in the gutter left of its name.
    if quest.isComplete == 1 then
        local glyph = spec.PIECES.Status_Green_Check
        Pin(row.check, "CENTER", row, "LEFT", spec.ROW_TEXT_X / 2 + 2, 0)
        Client.SetObjectSize(row.check, S(spec.ROW_CHECK * glyph[1] / glyph[2]), S(spec.ROW_CHECK))
        Client.ShowObject(row.check)
    else
        Client.HideObject(row.check)
    end
    -- From the right: the Failed word, then the followed mark.
    local right = 16
    if quest.isComplete == -1 then
        local textWidth = Fit(row.failed, UQ.L("MOBILE_JOURNAL_FAILED"), spec.FAILED_SIZE, 220,
            Color("failed"))
        Pin(row.failed, "RIGHT", row, "RIGHT", -spec.FAILED_RIGHT, 0)
        Client.ShowObject(row.failed)
        right = spec.FAILED_RIGHT + textWidth + spec.FOLLOW_GAP
    else
        Client.HideObject(row.failed)
    end
    if IsFollowed(quest) then
        Pin(row.follow, "RIGHT", row, "RIGHT", -right, 0)
        Client.SetObjectSize(row.follow, S(spec.FOLLOW_ICON), S(spec.FOLLOW_ICON))
        Client.ShowObject(row.follow)
        right = right + spec.FOLLOW_ICON + spec.FOLLOW_GAP
    else
        Client.HideObject(row.follow)
    end
    local red, green, blue = Client.GetQuestLevelColor(quest.level)
    Fit(row.label, LevelTitle(quest), spec.ROW_SIZE, width - spec.ROW_TEXT_X - right, { red, green, blue })
    Pin(row.label, "LEFT", row, "LEFT", spec.ROW_TEXT_X, 0)
    row.unrealQuestSubject = quest
    Client.ShowObject(row)
end

-- `shownCount` of `total` entries shown from scroll index `scroll` (of
-- `max`), in the bar `x`..+SCROLL_WIDTH, `top`..`bottom`: the steppers at the
-- ends (dimmed when they cannot move), the track between them always, the
-- thumb only when the list overflows.
function MobileJournal:DrawScrollbar(bar, x, top, bottom, scroll, max, shownCount, total)
    local spec = Spec()
    local width = spec.SCROLL_WIDTH
    local centre = x + width / 2
    local hit = spec.SCROLL_ARROW_HIT
    local arrowHeight = spec.SCROLL_ARROW_HEIGHT
    local arrows = { { bar.up, top, scroll > 1 }, { bar.down, bottom - arrowHeight, scroll < max } }
    local index = 1
    while arrows[index] do
        local button = arrows[index][1]
        if button then
            At(button, centre - hit / 2, arrows[index][2] + arrowHeight / 2 - hit / 2, hit, hit)
            Client.SetObjectSize(button.art, S(spec.SCROLL_ARROW_WIDTH), S(arrowHeight))
            Paint(button.art, { 1, 1, 1, arrows[index][3] and 1 or spec.SCROLL_ARROW_DIM })
            Client.ShowObject(button)
        end
        index = index + 1
    end
    local trackTop = top + arrowHeight + spec.SCROLL_ARROW_GAP
    local trackBottom = bottom - arrowHeight - spec.SCROLL_ARROW_GAP
    local trackLength = trackBottom - trackTop
    local cap = spec.SCROLL_CAP
    At(bar.trackTop, x, trackTop, width, cap)
    At(bar.track, x, trackTop + cap, width, trackLength - cap * 2)
    At(bar.trackBottom, x, trackBottom - cap, width, cap)
    local thumbParts = { bar.thumbTop, bar.thumb, bar.thumbBottom }
    if max <= 1 or total <= 0 then
        index = 1
        while index <= 3 do
            Client.HideObject(thumbParts[index])
            index = index + 1
        end
        return
    end
    local length = trackLength * shownCount / total
    if length < spec.SCROLL_THUMB_MIN then
        length = spec.SCROLL_THUMB_MIN
    end
    if length > trackLength then
        length = trackLength
    end
    local thumbTop = trackTop + (trackLength - length) * (scroll - 1) / (max - 1)
    local bottomCap = spec.SCROLL_THUMB_BOTTOM
    At(bar.thumbTop, x, thumbTop, width, spec.SCROLL_THUMB_TOP)
    -- The body runs under the bottom cap's faded rows.
    At(bar.thumb, x, thumbTop + spec.SCROLL_THUMB_TOP, width,
        length - spec.SCROLL_THUMB_TOP - bottomCap + spec.SCROLL_THUMB_FADE)
    At(bar.thumbBottom, x, thumbTop + length - bottomCap, width, bottomCap)
    index = 1
    while index <= 3 do
        Client.ShowObject(thumbParts[index])
        index = index + 1
    end
end

function MobileJournal:DrawList(entries, selected, total, moving)
    self.listEntries, self.listSelected, self.listTotal = entries, selected, total
    local spec = Spec()
    self.listMax = self:MaxListScroll(entries)
    if self.listScroll > self.listMax then
        self.listScroll = self.listMax
    end
    if self.listScroll < 1 then
        self.listScroll = 1
    end
    local used = { section = 0, quest = 0 }
    local top = spec.ROW_SELECTED_GROW
    local index = 1
    local offset = self.listScroll - 1
    local view = spec.LIST_BOTTOM - spec.LIST_TOP
    Pin(self.listBody, "TOPLEFT", self.listChild, "TOPLEFT", 0, offset)
    local shownCount = 0
    while entries[index] do
        local entry = entries[index]
        local height = self:EntryHeight(entry)
        if top - spec.ROW_SELECTED_GROW >= offset + view then break end
        if top + height + spec.ROW_SELECTED_GROW > offset then
            used[entry.kind] = used[entry.kind] + 1
            local row = self:GetRow(entry.kind, used[entry.kind])
            if row then
                if not moving or row.unrealQuestEntry ~= entry then
                    if entry.kind == "section" then
                        self:DrawSection(row, entry, top)
                    else
                        self:DrawQuestRow(row, entry, top, entry.quest == selected)
                    end
                    row.unrealQuestEntry = entry
                end
                Client.ShowObject(row)
                -- The clip does not stop taps: a row mostly out of view must
                -- not take one from the tabs above or the space below.
                local centre = top + height / 2
                Client.SetMobileJournalRowMouse(row, centre >= offset and centre <= offset + view)
            end
            shownCount = shownCount + 1
        end
        top = top + height + spec.ROW_GAP
        index = index + 1
    end
    self.listShown = shownCount
    local kinds = { "section", "quest" }
    local kindIndex = 1
    while kinds[kindIndex] do
        local pool = self.rows[kinds[kindIndex]]
        local rowIndex = used[kinds[kindIndex]] + 1
        while pool[rowIndex] do
            Client.HideObject(pool[rowIndex])
            rowIndex = rowIndex + 1
        end
        kindIndex = kindIndex + 1
    end
    if table.getn(entries) == 0 then
        local text = total == 0 and UQ.L("MOBILE_JOURNAL_EMPTY_LOG") or UQ.L("MOBILE_JOURNAL_EMPTY")
        Wrap(self.emptyList, text, spec.EMPTY_SIZE, self.listWidth - 40, Color("muted"))
        Client.ShowObject(self.emptyList)
    else
        Client.HideObject(self.emptyList)
    end
    self:DrawScrollbar(self.listBar, spec.MARGIN + spec.LEFT_WIDTH - spec.SCROLL_RIGHT - spec.SCROLL_WIDTH,
        spec.LIST_SCROLL_TOP, spec.LIST_SCROLL_BOTTOM, self.listScroll, self.listMax,
        view, self.listContent)
end

-- Drawing: header and tabs ------------------------------------------------------------

function MobileJournal:DrawHeader(total)
    local spec = Spec()
    Fit(self.title, UQ.L("MOBILE_JOURNAL_TITLE"), spec.TITLE_SIZE, 640, Color("cream"))
    local capacity = Client.GetQuestLogCapacity()
    local text = capacity and UQ.L("MOBILE_JOURNAL_COUNT", total, capacity)
        or UQ.L("MOBILE_JOURNAL_COUNT_ONLY", total)
    Fit(self.count, text, spec.COUNT_SIZE, 520, Color("cream"))
    if self.dungeons then
        Fit(self.dungeons.label, UQ.L("DUNGEON_TITLE"), spec.DUNGEON_SIZE,
            spec.DUNGEON_WIDTH - 40, Color("cream"))
    end
end

local function TabLabel(key)
    if key == "zone" then
        return UQ.L("MOBILE_JOURNAL_TAB_ZONE")
    end
    return UQ.L("MOBILE_JOURNAL_TAB_ALL")
end

function MobileJournal:DrawTabs()
    local spec = Spec()
    local index = 1
    while TABS[index] do
        local key = TABS[index]
        local tab = self.tabs[key]
        if tab then
            if self.searching then
                Client.HideObject(tab)
            else
                local selected = self.tab == key
                Client.SetMobileJournalSlicesFamily(tab.slices, selected and "Tab_Selected" or "Tab_Normal")
                Fit(tab.label, TabLabel(key), spec.TAB_SIZE, self.tabWidth - 24,
                    selected and Color("tabSelected") or Color("tab"))
                Client.ShowObject(tab)
            end
        end
        index = index + 1
    end
    if self.searchHolder then
        if self.searching then
            Fit(self.searchHint, UQ.L("MOBILE_JOURNAL_SEARCH_HINT"), spec.SEARCH_TEXT_SIZE, 400, Color("muted"))
            Show(self.searchHint, self.searchText == "")
            Client.ShowObject(self.searchHolder)
        else
            Client.HideObject(self.searchHolder)
        end
    end
    if self.searchButton then
        Paint(self.searchButton.art, self.searching and Color("tabSelected") or { 1, 1, 1 })
    end
end

-- Drawing: quest page ----------------------------------------------------------------

-- A pooled page widget of `kind`: { anchor, parts... } on the content panel.
function MobileJournal:GetBlock(kind, index)
    local pool = self.blocks[kind]
    if not pool then
        pool = {}
        self.blocks[kind] = pool
    end
    if pool[index] then
        return pool[index]
    end
    local content = self.content
    local page = self.pageText or content
    local art = Client.AddMobileJournalArt
    local name = NAME .. "Block" .. kind .. index
    local widget = { kind = kind }
    if kind == "title" or kind == "text" then
        widget.label = Label(page, kind == "title" and "GameFontNormalLarge" or "GameFontHighlight")
        widget.parts = { widget.label }
    elseif kind == "heading" then
        widget.label = Label(page, "GameFontNormal")
        widget.divider = art(page, "ARTWORK", "Description_Divider")
        widget.parts = { widget.label, widget.divider }
    elseif kind == "status" then
        widget.pill = Client.CreateMobileJournalPanel(name .. "Pill", content, 1)
        if widget.pill then
            widget.slices = Client.BuildMobileJournalSlices(widget.pill, "BORDER", "Status_Green")
            widget.check = art(widget.pill, "ARTWORK", "Status_Green_Check")
            widget.label = Label(widget.pill, "GameFontHighlight")
        end
        widget.info = Label(page, "GameFontHighlight")
        widget.parts = { widget.pill, widget.info }
    else
        widget.holder = Client.CreateMobileJournalPanel(name, content, 1)
        if widget.holder then
            if kind == "objective" then
                widget.slices = Client.BuildMobileJournalSlices(widget.holder, "BORDER", "Objective")
                widget.icon = art(widget.holder, "ARTWORK", "Objective_Target")
                widget.label = Label(widget.holder, "GameFontHighlight")
            elseif kind == "reward" then
                -- One cell per column; a whole cell is the tap target of
                -- its item's tooltip.
                widget.cells = {}
                local column = 1
                while column <= REWARD_COLUMNS do
                    local cell = { holder = Client.CreateMobileJournalPanel(
                        name .. "Cell" .. column, widget.holder, 1) }
                    if cell.holder then
                        cell.icon = art(cell.holder, "ARTWORK", "Content_Tile")
                        cell.gear = Client.CreateIconGearMark(cell.holder, cell.icon)
                        cell.label = Label(cell.holder, "GameFontHighlight")
                        cell.tap = Button("Block" .. kind .. index .. "Tap" .. column, cell.holder)
                        if cell.tap then
                            cell.tap.unrealQuestAction = "reward"
                            Cover(cell.tap, cell.holder)
                        end
                    end
                    widget.cells[column] = cell
                    column = column + 1
                end
            else
                widget.coins = {}
                local coin = 1
                while coin <= 3 do
                    widget.coins[coin] = {
                        label = Label(widget.holder, "GameFontHighlight"),
                        icon = art(widget.holder, "ARTWORK", "Content_Tile"),
                    }
                    coin = coin + 1
                end
            end
        end
        widget.parts = { widget.holder }
    end
    pool[index] = widget
    return widget
end

local function ShowParts(widget, shown)
    local parts = widget.parts or {}
    local index = 1
    while index <= 2 do
        if parts[index] then
            Show(parts[index], shown)
        end
        index = index + 1
    end
end

-- Sets the block's content; returns its height in design units.
function MobileJournal:FillBlock(widget, block, width)
    local spec = Spec()
    local kind = block.kind
    if kind == "title" then
        local height = Wrap(widget.label, block.text, spec.DETAIL_TITLE_SIZE, width, Color("cream"))
        return height > spec.DETAIL_TITLE_SIZE and height or spec.DETAIL_TITLE_SIZE
    elseif kind == "text" then
        local size = block.size or spec.BODY_SIZE
        local height = Wrap(widget.label, block.text, size, width, Color(block.color or "cream"))
        return height > size and height or size
    elseif kind == "heading" then
        block.textWidth = Fit(widget.label, block.text, spec.HEADING_SIZE, width * 0.7, Color("heading"))
        return spec.HEADING_SIZE + 8
    elseif kind == "status" then
        block.pillWidth = 0
        if block.complete and widget.pill then
            local textWidth = Fit(widget.label, UQ.L("MOBILE_JOURNAL_READY"), spec.PILL_SIZE, 520, Color("cream"))
            block.pillWidth = spec.PILL_TEXT_X + textWidth + spec.PILL_PAD
        end
        local infoRoom = width - (block.pillWidth > 0 and block.pillWidth + spec.INFO_GAP or 0)
        Fit(widget.info, block.info, spec.INFO_SIZE, infoRoom,
            block.failed and Color("failed") or Color("muted"))
        return spec.PILL_HEIGHT
    elseif kind == "objective" then
        local textWidth = width - spec.OBJECTIVE_TEXT_X - spec.OBJECTIVE_PAD
        local height = Wrap(widget.label, block.text, spec.OBJECTIVE_SIZE, textWidth,
            block.done and Color("done") or Color("cream"))
        height = height + 30
        return height > spec.OBJECTIVE_HEIGHT and height or spec.OBJECTIVE_HEIGHT
    elseif kind == "reward" then
        block.columnWidth = (width - (REWARD_COLUMNS - 1) * REWARD_COLUMN_GAP) / REWARD_COLUMNS
        local column = 1
        while widget.cells and widget.cells[column] do
            local cell = widget.cells[column]
            local item = block.items[column]
            if item and cell.holder then
                if item.standing then
                    Fit(cell.label, item.name, spec.REWARD_SIZE, block.columnWidth, item.rgb)
                else
                    local text = item.name
                    if type(item.count) == "number" and item.count > 1 then
                        text = text .. "  x" .. item.count
                    end
                    local red, green, blue = Client.GetItemQualityRGB(item.quality)
                    Fit(cell.label, text, spec.REWARD_SIZE, block.columnWidth - spec.REWARD_TEXT_X,
                        { red, green, blue })
                    Client.SetMobileJournalIcon(cell.icon, item.texture)
                end
            end
            if cell.tap then
                cell.tap.unrealQuestSubject = item
            end
            column = column + 1
        end
        return block.standing and spec.REWARD_SIZE + 10 or spec.REWARD_ROW
    elseif kind == "money" then
        local parts = Client.GetMobileJournalCoins(block.copper)
        local x = 0
        local index = 1
        while widget.coins and widget.coins[index] do
            local coin = widget.coins[index]
            local part = parts[index]
            if part then
                local textWidth = Fit(coin.label, tostring(part.amount), spec.REWARD_SIZE, 200, Color("cream"))
                Pin(coin.label, "LEFT", widget.holder, "LEFT", x, 0)
                x = x + textWidth + 4
                Client.SetMobileJournalIcon(coin.icon, part.texture, true)
                Pin(coin.icon, "LEFT", widget.holder, "LEFT", x, 0)
                Client.SetObjectSize(coin.icon, S(spec.REWARD_SIZE), S(spec.REWARD_SIZE))
                Client.ShowObject(coin.label)
                x = x + spec.REWARD_SIZE + 16
            else
                Client.HideObject(coin.label)
                Client.HideObject(coin.icon)
            end
            index = index + 1
        end
        return spec.REWARD_ROW - 10
    end
    return 0
end

function MobileJournal:PlaceBlock(widget, block, left, top, height, width)
    local spec = Spec()
    local kind = block.kind
    if kind == "title" or kind == "text" then
        At(widget.label, left, top)
    elseif kind == "heading" then
        Pin(widget.label, "LEFT", self.root, "TOPLEFT", left, -(top + height / 2))
        local dividerX = left + block.textWidth + spec.HEADING_DIVIDER_GAP
        At(widget.divider, dividerX, top + (height - spec.HEADING_DIVIDER_HEIGHT) / 2,
            left + width - dividerX, spec.HEADING_DIVIDER_HEIGHT)
    elseif kind == "status" then
        if block.pillWidth > 0 then
            At(widget.pill, left, top, block.pillWidth, spec.PILL_HEIGHT)
            Client.PlaceMobileJournalSlices(widget.slices, widget.pill, S(spec.PILL_HEIGHT))
            Pin(widget.check, "LEFT", widget.pill, "LEFT", spec.PILL_CHECK_X, 0)
            local glyph = spec.PIECES.Status_Green_Check
            Client.SetObjectSize(widget.check, S(spec.PILL_CHECK * glyph[1] / glyph[2]), S(spec.PILL_CHECK))
            Pin(widget.label, "LEFT", widget.pill, "LEFT", spec.PILL_TEXT_X, 1)
        end
        local infoX = left + (block.pillWidth > 0 and block.pillWidth + spec.INFO_GAP or 0)
        Pin(widget.info, "LEFT", self.root, "TOPLEFT", infoX, -(top + spec.PILL_HEIGHT / 2))
        ShowParts(widget, true)
        Show(widget.pill, block.pillWidth > 0)
        Show(widget.info, block.info ~= "")
        return
    elseif kind == "objective" then
        At(widget.holder, left, top, width, height)
        Client.PlaceMobileJournalSlices(widget.slices, widget.holder, S(spec.OBJECTIVE_HEIGHT))
        local glyph = spec.PIECES.Objective_Target
        Pin(widget.icon, "CENTER", widget.holder, "LEFT", spec.OBJECTIVE_ICON_X + spec.OBJECTIVE_ICON / 2, 0)
        Client.SetObjectSize(widget.icon, S(spec.OBJECTIVE_ICON * glyph[1] / glyph[2]), S(spec.OBJECTIVE_ICON))
        Pin(widget.label, "LEFT", widget.holder, "LEFT", spec.OBJECTIVE_TEXT_X, 0)
    elseif kind == "reward" then
        At(widget.holder, left, top, width, height)
        local column = 1
        while widget.cells and widget.cells[column] do
            local cell = widget.cells[column]
            local item = block.items[column]
            if cell.holder then
                Pin(cell.holder, "TOPLEFT", widget.holder, "TOPLEFT",
                    (column - 1) * (block.columnWidth + REWARD_COLUMN_GAP), 0)
                Client.SetObjectSize(cell.holder, S(block.columnWidth), S(height))
                local plain = item and item.standing
                Show(cell.icon, not plain)
                Pin(cell.icon, "LEFT", cell.holder, "LEFT", 0, 0)
                Client.SetObjectSize(cell.icon, S(spec.REWARD_ICON), S(spec.REWARD_ICON))
                Client.SetIconGearMark(cell.gear, S(spec.REWARD_ICON), not plain and item and item.advisor or nil)
                Pin(cell.label, "LEFT", cell.holder, "LEFT", plain and 0 or spec.REWARD_TEXT_X, 0)
                Show(cell.holder, item ~= nil)
            end
            column = column + 1
        end
    elseif kind == "money" then
        At(widget.holder, left, top, width, height)
    end
    ShowParts(widget, true)
end

-- The header art for a quest page. The choice itself is shared with the desktop
-- Quest Log (Data/JournalArtResolver.lua).
function MobileJournal:ZoneArtFor(quest)
    local resolver = UQ:GetModule("JournalArtResolver")
    return resolver and resolver:Resolve(quest) or nil
end

-- The last block index that still fills the page. A last block taller than the
-- page is still one to scroll to.
local function MaxDetailScroll(blocks, room)
    local used = 0
    local index = table.getn(blocks)
    while index >= 1 do
        local block = blocks[index]
        local height = block.height + (used > 0 and (blocks[index + 1].gap or 0) or 0)
        if used + height > room then
            break
        end
        used = used + height
        index = index - 1
    end
    return math.max(1, math.min(index + 1, table.getn(blocks)))
end

function MobileJournal:DrawDetail(quest, detail)
    local spec = Spec()
    local used = {}
    local blocks = quest and self:BuildBlocks(quest, detail) or {}
    local left, width = self.pageLeft, self.pageWidth
    local index = 1
    while blocks[index] do
        local block = blocks[index]
        used[block.kind] = (used[block.kind] or 0) + 1
        block.widget = self:GetBlock(block.kind, used[block.kind])
        block.height = block.widget and self:FillBlock(block.widget, block, width) or 0
        index = index + 1
    end
    -- Retire the pooled widgets this page does not use.
    local kindIndex = 1
    while BLOCK_KINDS[kindIndex] do
        local kind = BLOCK_KINDS[kindIndex]
        local pool = self.blocks[kind] or {}
        local poolIndex = (used[kind] or 0) + 1
        while pool[poolIndex] do
            ShowParts(pool[poolIndex], false)
            poolIndex = poolIndex + 1
        end
        kindIndex = kindIndex + 1
    end

    local room = spec.DETAIL_BOTTOM - spec.DETAIL_TOP
    self.detailMax = MaxDetailScroll(blocks, room)
    if self.detailScroll > self.detailMax then
        self.detailScroll = self.detailMax
    end
    if self.detailScroll < 1 then
        self.detailScroll = 1
    end
    local top = spec.DETAIL_TOP
    local shownCount = 0
    local full = false
    local artBottom = nil
    index = 1
    while blocks[index] do
        local block = blocks[index]
        local widget = block.widget
        if widget then
            local gap = index == self.detailScroll and 0 or (block.gap or 0)
            if index < self.detailScroll or full
                    or (index > self.detailScroll and top + gap + block.height > spec.DETAIL_BOTTOM) then
                full = full or index >= self.detailScroll
                ShowParts(widget, false)
            else
                top = top + gap
                if not artBottom and block.kind ~= "title" and block.kind ~= "status" then
                    artBottom = top - spec.ZONE_ART_GAP
                end
                self:PlaceBlock(widget, block, left, top, block.height, width)
                top = top + block.height
                shownCount = shownCount + 1
            end
        end
        index = index + 1
    end
    -- The art ends just above the first box under the title and level line
    -- (or under the last block when there is none), cropped to that box.
    local artHeight = (artBottom or top) - self.zoneArtTop
    local artSlug = self.detailScroll == 1 and artHeight > 0 and self:ZoneArtFor(quest) or nil
    if artSlug then
        At(self.zoneArt, self.zoneArtX, self.zoneArtTop, self.zoneArtWidth, artHeight)
        local fade = spec.ZONE_ART_FADE < artHeight and spec.ZONE_ART_FADE or artHeight
        At(self.zoneArtFade, self.zoneArtX, self.zoneArtTop + artHeight - fade, self.zoneArtWidth, fade)
        Client.ShowObject(self.zoneArtFade)
    else
        Client.HideObject(self.zoneArtFade)
    end
    Client.SetMobileJournalZoneArt(self.zoneArt, artSlug, self.zoneArtWidth, artHeight)
    if quest then
        Client.HideObject(self.emptyDetail)
    else
        Fit(self.emptyDetail, UQ.L("MOBILE_JOURNAL_NO_SELECTION"), spec.EMPTY_SIZE, width, Color("muted"))
        Client.ShowObject(self.emptyDetail)
    end
    self:DrawScrollbar(self.detailBar, self.W - spec.MARGIN - spec.DETAIL_SCROLL_RIGHT - spec.SCROLL_WIDTH,
        spec.DETAIL_SCROLL_TOP, spec.DETAIL_SCROLL_BOTTOM, self.detailScroll, self.detailMax,
        shownCount, table.getn(blocks))
    self:DrawButtons(quest)
end

function MobileJournal:DrawButtons(quest)
    local spec = Spec()
    local buttons = { self.track, self.map, self.more }
    local index = 1
    while index <= 3 do
        Show(buttons[index], quest ~= nil)
        index = index + 1
    end
    if not quest then
        return
    end
    -- The gold button follows the quest (mobile has no tracked set to edit);
    -- hidden when the follow waypoint is off.
    local canFollow = UQ:IsFeatureEnabled("mainQuestWaypoint")
    Show(self.track, canFollow)
    if self.track and canFollow then
        Fit(self.track.label, IsPinned(quest) and UQ.L("MOBILE_JOURNAL_UNFOLLOW") or UQ.L("MOBILE_JOURNAL_FOLLOW"),
            spec.TRACK_SIZE, self.trackWidth - 60, Color("dark"))
    end
    if self.map then
        Fit(self.map.label, UQ.L("MOBILE_JOURNAL_SHOW_MAP"), spec.MAP_SIZE, self.mapWidth - 60, Color("cream"))
    end
end

-- Drawing: "..." menu ------------------------------------------------------------------

function MobileJournal:MenuItems(quest, now)
    local items = {}
    local index = LiveIndex(quest)
    if Client.HasChatInput() then
        table.insert(items, { action = "link", text = UQ.L("MOBILE_JOURNAL_LINK_CHAT") })
    end
    if index and Client.GetPartyMemberCount() > 0 and Client.IsQuestLogEntryPushable(index) then
        table.insert(items, { action = "share", text = UQ.L("MOBILE_JOURNAL_SHARE") })
    end
    if index then
        local confirming = self:IsConfirmingAbandon(quest, now)
        table.insert(items, { action = "abandon",
            text = confirming and UQ.L("MOBILE_JOURNAL_ABANDON_CONFIRM") or UQ.L("MOBILE_JOURNAL_ABANDON"),
            color = "danger" })
    end
    return items
end

-- One "..." menu row: an icon, a left-aligned label and the rule above it.
function MobileJournal:MenuRow(index)
    local item = Button("MenuItem" .. index, self.menu)
    if item then
        item.icon = Client.AddMobileJournalArt(item, "ARTWORK", "Menu_Share")
        item.label = Label(item, "GameFontNormal")
        item.rule = Client.AddMobileJournalRule(item, Color("rule"))
    end
    return item
end

function MobileJournal:DrawMenu(quest, now)
    local spec = Spec()
    local items = (self.menuOpen and quest) and self:MenuItems(quest, now) or {}
    local count = table.getn(items)
    if count == 0 or not self.menu then
        self.menuOpen = false
        if self.more and self.more.art then
            Client.SetMobileJournalArt(self.more.art, "More")
        end
        Client.HideObject(self.menuPointer)
        Client.HideObject(self.menu)
        Client.HideObject(self.catcher)
        return
    end
    -- The rows first: the longest text sets the menu's width.
    local textRoom = spec.MENU_MAX_WIDTH - spec.MENU_PAD * 2 - spec.MENU_TEXT_X - spec.MENU_TEXT_PAD
    local widest = 0
    local index = 1
    while index <= count do
        local item = self.menuItems[index]
        if not item then
            item = self:MenuRow(index)
            self.menuItems[index] = item
        end
        if item then
            local entry = items[index]
            item.unrealQuestAction = entry.action
            local textWidth = Fit(item.label, entry.text, spec.MENU_SIZE, textRoom,
                Color(entry.color or "cream"))
            if textWidth > widest then
                widest = textWidth
            end
        end
        index = index + 1
    end
    local width = widest + spec.MENU_PAD * 2 + spec.MENU_TEXT_X + spec.MENU_TEXT_PAD
    if width < spec.MENU_WIDTH then
        width = spec.MENU_WIDTH
    end
    local height = spec.MENU_PAD * 2 + count * spec.MENU_ITEM + (count - 1) * spec.MENU_GAP
    local x = self.moreX + spec.MORE_SIZE - width
    local y = spec.BUTTON_TOP - spec.MENU_LIFT - height
    if self.more and self.more.art then
        Client.SetMobileJournalArt(self.more.art, "More_Active")
    end
    At(self.menu, x, y, width, height)
    Client.LayMobileJournalFrame(self.menuFrame, self.menu, S(spec.FRAME_UNIT))
    if self.menuPointer then
        Client.SetObjectSize(self.menuPointer, S(spec.MENU_POINTER), S(spec.MENU_POINTER))
        Pin(self.menuPointer, "TOPLEFT", self.menu, "BOTTOMLEFT",
            width - spec.MORE_SIZE / 2 - spec.MENU_POINTER / 2, spec.MENU_POINTER_OVERLAP)
        Client.ShowObject(self.menuPointer)
    end
    index = 1
    while index <= count do
        local item = self.menuItems[index]
        if item then
            local rowWidth = width - spec.MENU_PAD * 2
            At(item, x + spec.MENU_PAD, y + spec.MENU_PAD + (index - 1) * (spec.MENU_ITEM + spec.MENU_GAP),
                rowWidth, spec.MENU_ITEM)
            Client.SetMobileJournalArt(item.icon,
                items[index].action == "abandon" and "Menu_Abandon" or "Menu_Share")
            Client.SetObjectSize(item.icon, S(spec.MENU_ICON), S(spec.MENU_ICON))
            Pin(item.icon, "LEFT", item, "LEFT", spec.MENU_ICON_LEFT, 0)
            Pin(item.label, "LEFT", item, "LEFT", spec.MENU_TEXT_X, 0)
            if item.rule then
                Pin(item.rule, "CENTER", item, "TOP", 0, spec.MENU_GAP / 2)
                Client.SetObjectSize(item.rule, S(rowWidth - spec.MENU_RULE_INSET * 2),
                    S(spec.MENU_RULE_HEIGHT))
                Show(item.rule, index > 1)
            end
            Client.ShowObject(item)
        end
        index = index + 1
    end
    while self.menuItems[index] do
        Client.HideObject(self.menuItems[index])
        index = index + 1
    end
    Client.ShowObject(self.catcher)
    Client.ShowObject(self.menu)
end

-- Refresh --------------------------------------------------------------------------

-- Everything the drawing depends on, so an unchanged journal is not laid out
-- again.
function MobileJournal:Signature(entries, quest, detail, total, now)
    local parts = {
        self.tab, tostring(self.searching), self.searchText, self.detailScroll,
        tostring(self.menuOpen), tostring(self:IsConfirmingAbandon(quest, now)),
        tostring(self.s), tostring(self.W), total, tostring(Client.GetPartyMemberCount()),
        tostring(Client.GetPlayerLevel()),
    }
    local index = 1
    while entries[index] do
        local entry = entries[index]
        if entry.kind == "section" then
            table.insert(parts, "s:" .. entry.zone .. ":" .. tostring(entry.folded) .. ":" .. entry.count)
        else
            local row = entry.quest
            table.insert(parts, "q:" .. tostring(row.titleKey) .. ":" .. LevelTitle(row) .. ":"
                .. tostring(row.isComplete) .. ":" .. tostring(IsFollowed(row)))
        end
        index = index + 1
    end
    if quest then
        table.insert(parts, "sel:" .. tostring(quest.titleKey) .. ":" .. tostring(IsPinned(quest))
            .. ":" .. tostring(UQ:IsFeatureEnabled("mainQuestWaypoint")))
        local objectives = quest.objectives or {}
        index = 1
        while objectives[index] do
            table.insert(parts, tostring(objectives[index].text) .. tostring(objectives[index].finished))
            index = index + 1
        end
        if detail then
            table.insert(parts, tostring(detail.description) .. "|" .. tostring(detail.summary))
            local rewards = detail.rewards or {}
            table.insert(parts, tostring(rewards.money) .. ":" .. table.getn(rewards.rewards or {})
                .. ":" .. table.getn(rewards.choices or {}))
            local marks = detail.marks
            local function AddMarks(list, set)
                local item = 1
                while list[item] do
                    local mark = set and set[list[item].index]
                    table.insert(parts, mark and (tostring(mark.arrow) .. (mark.coin and "$" or "")) or "-")
                    item = item + 1
                end
            end
            AddMarks(rewards.choices or {}, marks)
            AddMarks(rewards.rewards or {}, marks and marks.guaranteed)
            local rewardRows = UQ:GetModule("QuestLogRewards")
            local standing = rewardRows and rewardRows:GetLinesForQuest(quest.questId)
            local row = 1
            while standing and standing[row] do
                table.insert(parts, standing[row].text)
                row = row + 1
            end
        end
    end
    return table.concat(parts, "\031")
end

function MobileJournal:Refresh()
    if not self.shown or not self.root then
        return
    end
    local now = Client.Now() or 0
    self.refreshedAt = now
    self.dirty = false
    self:UpdateScale()
    local entries, shown, total = self:BuildEntries()
    if self.revealKey then
        local revealedEntries, revealedShown, revealedTotal = self:RevealPending(shown)
        if revealedEntries then
            entries, shown, total = revealedEntries, revealedShown, revealedTotal
        end
    end
    local quest = self:ResolveSelection(shown)
    local detail = quest and self:ReadDetail(quest, now) or nil
    if detail then
        -- GearAdvisor caches and throttles its own reads, so asking on every
        -- pass is cheap and picks up a late item cache or a gear change.
        local gear = UQ:GetModule("GearAdvisor")
        local index = LiveIndex(quest)
        detail.marks = index and gear and gear.GetQuestLogMarks
            and gear:GetQuestLogMarks(index) or nil
    end
    local signature = self:Signature(entries, quest, detail, total, now)
    -- A wrapped label's height may only settle a frame after its text is
    -- set (widgets.fontstring_stringwidth_clamped_by_setwidth): every change
    -- is laid out once more on the next pass, as the mobile tracker does.
    local settle = self.settlePending and signature == self.signature
    self.settlePending = signature ~= self.signature
    if signature == self.signature and not settle then
        return
    end
    self.signature = signature
    self:DrawHeader(total)
    self:DrawTabs()
    self:DrawList(entries, quest, total)
    self:DrawDetail(quest, detail)
    self:DrawMenu(quest, now)
end

-- Touch ----------------------------------------------------------------------------

-- Finger travel of DETAIL_STEP scrolls the quest page one block; the cursor's
-- y grows upward, so a finger moving up brings later blocks in.
function MobileJournal:DragScroll(touch, delta)
    local scale = Client.GetObjectEffectiveScale(self.root) or 1
    local step = S(DETAIL_STEP) * scale
    if step <= 0 then
        return
    end
    local max = self.detailMax or 1
    touch.accumulated = touch.accumulated + delta
    local moved = false
    while touch.accumulated >= step do
        touch.accumulated = touch.accumulated - step
        if self.detailScroll < max then
            self.detailScroll = self.detailScroll + 1
            moved = true
        end
    end
    while touch.accumulated <= -step do
        touch.accumulated = touch.accumulated + step
        if self.detailScroll > 1 then
            self.detailScroll = self.detailScroll - 1
            moved = true
        end
    end
    if moved then
        self.dirty = true
    end
end

-- A cursor move after TOUCH_GAP still starts a touch where it landed; later
-- moves of that touch scroll the area it landed on.
function MobileJournal:StepTouch(now)
    local x, y = Client.GetCursorPixels()
    if not x then return end
    local last = self.scrollTick or now
    self.scrollTick = now
    local px = S(1) * (Client.GetObjectEffectiveScale(self.root) or 1)
    if px <= 0 then return end
    local moved = self.cursorX == nil or math.abs(x - self.cursorX) > 1 or math.abs(y - self.cursorY) > 1
    if self.menuOpen then self.touch, self.listVelocity = nil, 0 end
    if moved then
        local first = self.cursorX == nil
        local gap = now - (self.movedAt or -10)
        local delta = self.cursorY and (y - self.cursorY) / px or 0
        self.cursorX, self.cursorY, self.movedAt = x, y, now
        if first or gap > TOUCH_GAP or math.abs(delta) > 200 or not self.touch then
            local area
            if not self.menuOpen then
                if Client.IsCursorOnObject(self.listArea, x, y) then area = "list"
                elseif Client.IsCursorOnObject(self.detailArea, x, y) then area = "detail" end
            end
            self.touch = { lastY = y, area = area, accumulated = 0, at = now, velocity = 0, travel = 0 }
            if area == "list" and (self.listVelocity or 0) ~= 0 then
                self.listVelocity, self.listCaughtAt = 0, now
            end
        elseif self.touch.area == "list" then
            local touch = self.touch
            touch.travel = touch.travel + math.abs(delta)
            touch.velocity = touch.velocity * 0.35 + delta / math.max(now - touch.at, 0.008) * 0.65
            touch.at = now
            if not self:MoveList(self.listScroll + delta) then touch.velocity = 0 end
            if touch.travel > 6 then self.listDraggedAt = now end
        elseif self.touch.area == "detail" then
            self:DragScroll(self.touch, y - self.touch.lastY)
            self.touch.lastY = y
        end
    elseif self.touch and self.touch.area == "list" and now - (self.movedAt or 0) > 0.08 then
        local touch = self.touch
        self.touch = nil
        if math.abs(touch.velocity) >= 450 and now - touch.at < 0.16 then
            self.listVelocity = math.max(-6000, math.min(6000, touch.velocity))
        end
    end
    local velocity = self.listVelocity or 0
    if velocity ~= 0 and not (self.touch and self.touch.area == "list") then
        local dt = math.min(math.max(0, now - last), 0.05)
        if dt > 0 then
            local changed = self:MoveList(self.listScroll + velocity * dt)
            self.listVelocity = velocity * math.exp(-5 * dt)
            if not changed or math.abs(self.listVelocity) < 25 then self.listVelocity = 0 end
        end
    end
end

-- Open and close -------------------------------------------------------------------

function MobileJournal:IsEnabled()
    return self.active and true or false
end

function MobileJournal:EnsureBuilt()
    if self.built then
        return true
    end
    if self.buildFailed then
        return false
    end
    if not self:Build() then
        self.buildFailed = true
        UQ:Warn(UQ.L("MOBILE_JOURNAL_WARN_NO_FRAME"))
        return false
    end
    self.built = true
    self:UpdateScale()
    return true
end

local function Schedule(interval)
    local driver = UQ:GetModule("Driver")
    if driver then
        driver:Schedule(JOB, interval, function() MobileJournal:Tick() end)
    end
end

-- Opens the journal on `quest` (or where it was). False when the journal is
-- off or cannot be built: the caller then opens the stock Quest Log.
function MobileJournal:Open(quest, origin)
    if not self:IsEnabled() or not self:EnsureBuilt() then
        return false
    end
    if quest and quest.titleKey then
        if quest.titleKey ~= self.selectedKey then
            self.detailScroll = 1
        end
        self.selectedKey = quest.titleKey
        self.revealKey = quest.titleKey
    end
    self.opens = self.opens + 1
    self.lastOrigin = origin
    if not self.shown then
        self.shown = true
        self.menuOpen = false
        self.confirmUntil = nil
        self.cursorX, self.cursorY, self.touch = nil, nil, nil
        self.listVelocity, self.scrollTick = 0, nil
        self.detailCache = nil
        Client.ShowObject(self.root)
        Client.RaiseMobileJournal(self.root)
        Schedule(0)
    end
    self.signature = nil
    self:Refresh()
    return true
end

function MobileJournal:Close()
    if not self.shown then
        return
    end
    self:HideRewardTooltip("journal closed")
    self.shown = false
    self.menuOpen = false
    self.confirmUntil = nil
    self.touch, self.listVelocity, self.scrollTick = nil, 0, nil
    if self.searching then
        self:SetSearching(false)
    end
    Client.HideObject(self.root)
    Schedule(CLOSED_INTERVAL)
end

function MobileJournal:Toggle(quest, origin)
    if self.shown then
        self:Close()
        return true
    end
    return self:Open(quest, origin)
end

-- Builds the closed journal once, then drops its texture loader.
function MobileJournal:Prebuild()
    local driver = UQ:GetModule("Driver")
    if not driver then
        return
    end
    driver:Unschedule(PREBUILD_JOB)
    if self.prewarmed or not self:IsEnabled() or not self:EnsureBuilt() then
        return
    end
    self.prewarmed = true
    local mainQuest = UQ:GetModule("MainQuest")
    local quest = mainQuest and mainQuest:GetQuest()
    local loader = Client.PrewarmTextures(Client.GetMobileJournalTextures(
        quest and self:ZoneArtFor(quest)))
    if loader then
        driver:Schedule(PREBUILD_JOB, PREWARM_SECONDS, function()
            Client.HideObject(loader)
            driver:Unschedule(PREBUILD_JOB)
        end)
    end
end

-- Inside the stock window's own OnShow: the journal is up before that window's
-- first frame, and the next Tick hides it outside the client's show.
function MobileJournal:OnNativeLogShown()
    if not self:IsEnabled() or not self:EnsureBuilt() then
        Client.SetNativeQuestLogConcealed(false)
        return
    end
    Client.SetNativeQuestLogConcealed(true)
    local selection = Client.GetQuestLogSelection()
    self.takeoverOpened = self:Open(selection and self:QuestAtIndex(selection) or nil, "native")
end

-- The quest at a stock Quest Log row, from the model.
function MobileJournal:QuestAtIndex(index)
    local state = UQ:GetModule("QuestState")
    local quests = state and state:GetOrderedQuests() or {}
    local position = 1
    while quests[position] do
        if quests[position].index == index then
            return quests[position]
        end
        position = position + 1
    end
    return nil
end

function MobileJournal:Tick()
    if not self:IsEnabled() then
        Client.SetNativeQuestLogConcealed(false)
        if self.shown then
            self:Close()
        end
        return
    end
    -- The stock Quest Log, however the client opened it, gives way to the
    -- journal, on the quest it had selected.
    if Client.IsNativeQuestLogShown() and self:EnsureBuilt() then
        local selection = Client.GetQuestLogSelection()
        Client.HideNativeQuestLog()
        self.takeovers = self.takeovers + 1
        if not self.takeoverOpened then
            self:Open(selection and self:QuestAtIndex(selection) or nil, "native")
        end
    end
    self.takeoverOpened = nil
    Client.SetNativeQuestLogConcealed(false)
    if not self.shown then
        return
    end
    local now = Client.Now() or 0
    self:StepTouch(now)
    -- A new touch anywhere (a tap off the buttons or a drag) closes the
    -- reward tooltip; taps on buttons close it in OnTap.
    if self:IsRewardTipTouched() then
        self:HideRewardTooltip("touch")
    end
    if self.tipCheckAt and now >= self.tipCheckAt then
        self.tipCheckAt = nil
        UQ:Debug("journal reward tip: 0.3s after close shown=" .. tostring(Client.ReadGameTooltipState()))
    end
    if self.searching and self.searchBox then
        local text = Client.GetMobileJournalSearchText(self.searchBox)
        if text ~= self.searchText then
            self.searchText = text
            self.listScroll = 1
            self.listVelocity, self.touch = 0, nil
            self.dirty = true
        end
    end
    if self.confirmUntil and now >= self.confirmUntil then
        self.confirmUntil = nil
        self.dirty = true
    end
    if self.dirty or now - (self.refreshedAt or 0) >= REFRESH_INTERVAL then
        self:Refresh()
    end
end

function MobileJournal:Activate()
    if self.active then
        return true
    end
    self.active = true
    UQ:DeclareCapability("mobileJournalTouch", "unverified",
        "taps are Button clicks, list and page drags read from GetCursorPosition on the driver; no Android record of this journal")
    UQ:DeclareCapability("mobileJournalNativeTakeover", "unverified",
        "a shown QuestLogFrame is hidden with HideUIPanel and replaced by the journal; not probed on Android")
    UQ:DeclareCapability("mobileJournalSearch", "unverified",
        "scriptless EditBox (widgets.editbox_minimal_search.v1) polled for its text; Android on-screen keyboard not probed")
    UQ:DeclareCapability("mobileJournalRewardTooltip", "unverified",
        "a reward row tap shows GameTooltip:SetQuestLogItem (documented) at ANCHOR_TOPLEFT, the next touch hides it; not probed on Android")
    UQ:DeclareCapability("mobileJournalChatLink", "unverified",
        "ChatFrameEditBox Show/Insert/SetFocus (client API reference) with the plain [title]; not probed on Android")
    UQ:DeclareCapability("mobileJournalQuestActions", "documented",
        "SetAbandonQuest/AbandonQuest, QuestLogPushQuest, GetQuestLogPushable, GetQuestLogQuestText, GetQuestLogRewardInfo/ChoiceInfo; client API reference, not probed")
    UQ:DeclareCapability("mobileJournalShowTakeover", "unverified",
        "opened from the stock Quest Log's OnShow with that window at alpha 0 until the next tick hides it; not probed on Android")
    Schedule(CLOSED_INTERVAL)
    Client.AddQuestLogShowHandler("mobileJournal", function()
        MobileJournal:OnNativeLogShown()
    end)
    local driver = UQ:GetModule("Driver")
    if driver then
        driver:Schedule(PREBUILD_JOB, PREBUILD_DELAY, function() MobileJournal:Prebuild() end)
    end
    if not self.listening then
        self.listening = true
        local function Changed()
            if MobileJournal.shown then
                MobileJournal.dirty = true
            end
        end
        local state = UQ:GetModule("QuestState")
        if state then
            state:AddListener(Changed)
        end
        local mainQuest = UQ:GetModule("MainQuest")
        if mainQuest then
            mainQuest:AddListener(Changed)
        end
    end
    return true
end

function MobileJournal:GetReport()
    return {
        active = self.active and true or false,
        enabled = self:IsEnabled() and true or false,
        built = self.built and true or false,
        shown = self.shown and true or false,
        tab = self.tab,
        searching = self.searching and true or false,
        selected = self.selectedKey,
        listScroll = self.listScroll,
        detailScroll = self.detailScroll,
        opens = self.opens,
        takeovers = self.takeovers,
        taps = self.taps,
        rewardTip = self.rewardTip and self.rewardTip.key or nil,
        rewardTipCloses = self.rewardTipCloses or 0,
        lastOrigin = self.lastOrigin,
    }
end

function MobileJournal:OnEnable()
    if Client.IsMobile() then
        self:Activate()
    end
end
