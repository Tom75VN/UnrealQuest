--[[
UnrealQuest / Quest/MobileDungeons.lua

The "Dungeon quests" page of the Android client (docs/DUNGEON-QUESTS.md, "Android
page"): the whole screen, in the mobile quest journal's art, text sizes and design
units (Client.MOBILE_JOURNAL, Client.GetMobileJournalScale).

Quest/DungeonWindow.lua opens it in place of its own window and keeps the choice
(tab, instance, quest), the model and the words; this file only draws them.

  header  emblem, title, "Quest Log" (back to the journal), close
  left    Dungeons / Raids, then one card per instance over its picture
  middle  the instance's banner, then its quests
  right   the chosen quest: what to do now, the steps or the turn-in, the goal,
          the rewards by name; "Show on Map" always in reach under it

The three columns are clipped lists that follow the finger by its exact distance
and glide on after a flick, read from the cursor as the journal does
(mobile.touch_drag_no_mouse_events). Moving one only moves its body and its thumb:
rows are drawn ahead, one a frame, while nothing moves, and nothing is read or
measured again before the finger is done. A reward's tooltip opens on a tap and closes
on the next touch.
]]

local UQ = UnrealQuest
local Client = UQ.Client
local MobileDungeons = UQ:NewModule("MobileDungeons")

-- No hyphens: the client mangles a widget name containing one.
local NAME = "UnrealQuestMobileDungeons"
local JOB = "mobiledungeons.frame"
local REFRESH_INTERVAL = 0.25

-- Design units (a 941 high screen), beside the journal's own.
local LEFT_SHARE, LEFT_MIN, LEFT_MAX = 0.28, 420, 520
local MIDDLE_SHARE = 0.35
-- Inside a panel: a list's left edge, and the room its scroll bar takes.
local LIST_LEFT, LIST_RIGHT = 18, 35
local LIST_BOTTOM = 14
local TAB_HEIGHT, TAB_GAP, TAB_SHARE = 64, 10, 0.57
local CARD_HEIGHT, CARD_GAP, CARD_TEXT, CARD_INSET = 104, 10, 22, 8
-- A name too long for its row takes the smaller size before it is cut.
local NAME_SIZE, NAME_SMALL, DETAIL_SIZE = 30, 26, 24
local GAUGE_TOP, GAUGE_HEIGHT = 79, 15
local BANNER_HEIGHT, BANNER_TITLE = 118, 38
local ROW_HEIGHT, ROW_GAP, ROW_ICON, ROW_TEXT = 84, 8, 36, 66
local PAGE_LEFT, PAGE_TOP = 26, 22
local TITLE_SIZE, STATUS_SIZE, HEADING_SIZE, BODY_SIZE = 44, 28, 32, 30
local BOX_PAD, BOX_TITLE = 22, 28
local REWARD_HEIGHT, REWARD_GAP, REWARD_ICON, REWARD_TEXT = 76, 8, 56, 82
local BUTTON_HEIGHT, BUTTON_INSET = 90, 20
local SECTION_GAP = 24

-- Touch, the journal's values: a cursor move after this pause, or longer than
-- this, is another finger going down.
local TOUCH_GAP, TOUCH_JUMP = 0.2, 200
local LIFT_GAP = 0.08
local DRAG_SLOP, DRAG_HOLD = 6, 0.25
local FLING_MIN, FLING_MAX, GLIDE_STOP, FRICTION = 450, 6000, 25, 5
local TIP_SLOP = 12
-- A wrapped label's height may only settle a frame after its text is set.
local SETTLE_PASSES = 2

local ART_SELECTED, ART_REST, ART_EMPTY = { 0.95, 0.95, 0.95 }, { 0.62, 0.62, 0.62 },
    { 0.22, 0.22, 0.22 }

MobileDungeons.built = false
MobileDungeons.buildFailed = false
MobileDungeons.shown = false
MobileDungeons.taps = 0
-- The touch followed: { list, at, velocity, travel }.
MobileDungeons.touch = nil
-- The reward tooltip a tap opened: { button, itemId, known, x, y }.
MobileDungeons.tip = nil

local function Spec()
    return Client.MOBILE_JOURNAL
end

local function Color(name)
    return Client.MOBILE_JOURNAL.COLOR[name]
end

local function Window()
    return UQ:GetModule("DungeonWindow")
end

local function Database()
    return UQ:GetModule("Database")
end

-- Design units to UIParent units.
local function S(value)
    return value * (MobileDungeons.s or 1)
end

local function Paint(object, color)
    if object and color then
        Client.SetMapDrawerColor(object, color)
    end
end

local function Show(object, shown)
    if not object then
        return
    elseif shown then
        Client.ShowObject(object)
    else
        Client.HideObject(object)
    end
end

-- `object`'s top left at x, y (down) of `owner`, the screen unless given.
local function At(object, x, y, width, height, owner)
    if not object then
        return
    end
    Client.PlaceMapDrawerObject(object, "TOPLEFT", owner or MobileDungeons.root, "TOPLEFT",
        S(x), -S(y))
    if width or height then
        Client.SetObjectSize(object, width and S(width) or nil, height and S(height) or nil)
    end
end

local function Pin(object, point, relative, relativePoint, x, y)
    if object and relative then
        Client.PlaceMapDrawerObject(object, point, relative, relativePoint, S(x), S(y))
    end
end

local function Cover(object, target)
    if object and target then
        Client.PlaceMapDrawerObject(object, "TOPLEFT", target, "TOPLEFT", 0, 0)
        Client.PlaceMapDrawerObject(object, "BOTTOMRIGHT", target, "BOTTOMRIGHT", 0, 0, true)
    end
end

local function Label(owner, template)
    return Client.AddMobileJournalLabel(owner, template)
end

-- One line of `text`; returns its drawn width.
local function Fit(label, text, size, limit, color)
    if not label then
        return 0
    end
    Client.SizeMobileJournalLabel(label, S(size))
    local width = Client.FitMobileJournalLabel(label, text, S(limit))
    Paint(label, color)
    return width / (MobileDungeons.s or 1)
end

-- A row's name: Client.FitMobileJournalLabel cuts past 94% of the limit.
local function FitName(label, text, limit, color)
    local width = Fit(label, text, NAME_SIZE, limit * 2)
    return Fit(label, text, width > limit * 0.94 and NAME_SMALL or NAME_SIZE, limit, color)
end

-- Wrapped `text`; returns its height.
local function Wrap(label, text, size, width, color)
    if not label then
        return 0
    end
    Client.SizeMobileJournalLabel(label, S(size))
    local height = Client.WrapMobileJournalLabel(label, text, S(width))
    Paint(label, color)
    return math.max(size, height / (MobileDungeons.s or 1))
end

local function Button(name, parent, action)
    local button = Client.CreateMapDrawerButton(NAME .. name, parent, nil, function(tapped)
        MobileDungeons:OnTap(tapped)
    end)
    if button then
        button.unrealQuestAction = action
    end
    return button
end

local function FacedButton(name, parent, family, action)
    local button = Button(name, parent, action)
    if button then
        button.slices = Client.BuildMobileJournalSlices(button, "BORDER", family)
        button.label = Label(button, "GameFontNormal")
    end
    return button
end

local function PlaceFaced(button, x, y, width, height)
    if button then
        At(button, x, y, width, height)
        Client.PlaceMobileJournalSlices(button.slices, button, S(height))
        Pin(button.label, "CENTER", button, "CENTER", 0, 2)
    end
end

-- Building ------------------------------------------------------------------

-- A clipped column that follows the finger: { clip, child, body, scroll, max,
-- velocity }. The clip's own offset stays 0 and `body` moves
-- (Client.CreateMobileJournalList). `pitch`: rows of one height, a frame each from
-- `Make(index)`, drawn by `Draw(row, item)` when `State(item)`, all it shows in one
-- string, changed; without `pitch` the caller fills the body.
function MobileDungeons:BuildColumn(name, panel, pitch, Make, Draw, State)
    local clip, child, body = Client.CreateMobileJournalList(NAME .. name, panel)
    if not clip then
        return nil
    end
    local art = Client.AddMobileJournalArt
    local column = { clip = clip, child = child, body = body, pitch = pitch, Make = Make,
        Draw = Draw, State = State, rows = {}, made = 0, items = {}, pass = 0, nextRow = 1,
        scroll = 0, max = 0, content = 0, velocity = 0 }
    column.bar = {
        art(panel, "BORDER", "Scroll_TrackTop"),
        art(panel, "BORDER", "Scroll_TrackMiddle"),
        art(panel, "BORDER", "Scroll_TrackBottom"),
        art(panel, "ARTWORK", "Scroll_ThumbTop"),
        art(panel, "ARTWORK", "Scroll_ThumbMiddle"),
        art(panel, "OVERLAY", "Scroll_ThumbBottom"),
    }
    table.insert(self.columns, column)
    return column
end

-- `fill`: the tile behind, List_Tile unless given.
function MobileDungeons:Panel(name, fill)
    local panel = Client.CreateMobileJournalPanel(NAME .. name, self.root, 1)
    return panel, panel and Client.BuildMobileJournalFrame(panel, "BORDER", fill or "List_Tile")
end

function MobileDungeons:BuildCard(slot)
    local row = Button("Card" .. tostring(slot), self.cards.body, "instance")
    if row then
        -- Four layers: the face, the picture, the gauge's track, its fill.
        row.slices = Client.BuildMobileJournalSlices(row, "BACKGROUND", "Row_Normal")
        row.art = Client.AddMobileJournalArt(row, "BORDER", nil)
        row.gauge = Client.Art.Gauge(row, 0, 0, S(100), S(GAUGE_HEIGHT), "ARTWORK", "OVERLAY")
        row.name = Label(row, "GameFontNormal")
        row.under = Label(row, "GameFontHighlight")
        row.count = Label(row, "GameFontHighlight")
    end
    return row
end

function MobileDungeons:BuildQuest(slot)
    local row = Button("Row" .. tostring(slot), self.quests.body, "quest")
    if row then
        row.slices = Client.BuildMobileJournalSlices(row, "BORDER", "Row_Normal")
        row.icon = Client.AddMobileJournalArt(row, "ARTWORK", nil)
        row.name = Label(row, "GameFontNormal")
        row.under = Label(row, "GameFontHighlight")
        row.level = Label(row, "GameFontHighlight")
    end
    return row
end

function MobileDungeons:Build()
    local root = Client.CreateMobileJournal(NAME)
    if not root then
        return false
    end
    self.root = root
    self.columns = {}
    local art = Client.AddMobileJournalArt
    self.fill = art(root, "BACKGROUND", "List_Tile")
    Cover(self.fill, root)
    self.outer = Client.BuildMobileJournalFrame(root, "BORDER")
    self.header = art(root, "ARTWORK", "Header_Background")
    self.emblem = art(root, "OVERLAY", "Header_Emblem")
    self.title = Label(root, "GameFontNormalLarge")
    self.close = Button("Close", root, "close")
    if self.close then
        Cover(art(self.close, "ARTWORK", "Close"), self.close)
    end
    self.journal = FacedButton("Journal", root, "Button_Dark", "journal")

    self.left, self.leftFrame = self:Panel("Left")
    -- The tile the picture's fade ends in.
    self.middle, self.middleFrame = self:Panel("Middle", "Content_Tile")
    self.right, self.rightFrame = self:Panel("Right")
    if not self.left or not self.middle or not self.right then
        return false
    end
    self.tabs = {
        [0] = FacedButton("TabDungeons", self.left, "Tab_Normal", "tab"),
        [1] = FacedButton("TabRaids", self.left, "Tab_Normal", "tab"),
    }
    self.cards = self:BuildColumn("Cards", self.left, CARD_HEIGHT + CARD_GAP, self.BuildCard,
        self.DrawCard, self.CardState)

    self.art = art(self.middle, "ARTWORK", nil)
    self.artFade = art(self.middle, "OVERLAY", "Art_Fade")
    -- A level up, so the fade never dims the words.
    self.banner = Client.CreateMobileJournalPanel(NAME .. "Banner", self.middle, 1)
    self.place = Label(self.banner, "GameFontNormalLarge")
    self.where = Label(self.banner, "GameFontHighlight")
    self.quests = self:BuildColumn("Quests", self.middle, ROW_HEIGHT + ROW_GAP, self.BuildQuest,
        self.DrawQuest, self.QuestState)
    self.empty = Label(self.middle, "GameFontHighlight")

    self.page = self:BuildColumn("Page", self.right)
    if not self.cards or not self.quests or not self.page then
        return false
    end
    local body = self.page.body
    self.questTitle = Label(body, "GameFontNormalLarge")
    self.statusIcon = art(body, "ARTWORK", nil)
    self.status = Label(body, "GameFontHighlight")
    self.box = Client.CreateMobileJournalPanel(NAME .. "Now", body, 1)
    self.boxSlices = Client.BuildMobileJournalSlices(self.box, "BORDER", "Objective")
    self.boxTitle = Label(self.box, "GameFontNormal")
    self.boxText = Label(self.box, "GameFontHighlight")
    self.headings, self.texts, self.rewards = {}, {}, {}
    self.map = FacedButton("Map", self.right, "Button_Gold", "map")
    if self.map then
        Client.ClearMobileJournalLabelShadow(self.map.label)
    end

    -- Over everything while a reward's tooltip is open: the next tap anywhere
    -- lands here and only closes it.
    self.catcher = Button("Catcher", root, "untip")
    if self.catcher then
        Client.RaiseMobileJournalObject(self.catcher, root, 50)
        Cover(self.catcher, root)
        Client.HideObject(self.catcher)
    end
    return true
end

function MobileDungeons:EnsureBuilt()
    if self.built then
        return true
    end
    if self.buildFailed or not self:Build() then
        self.buildFailed = true
        return false
    end
    self.built = true
    return true
end

-- Layout --------------------------------------------------------------------

-- A column's clip at x, y of the screen; its bar ends the panel at `right`.
function MobileDungeons:PlaceColumn(column, x, y, width, bottom, right)
    local spec = Spec()
    column.x, column.y, column.width, column.view = x, y, width, bottom - y
    column.barX = right - spec.SCROLL_RIGHT - spec.SCROLL_WIDTH
    At(column.clip, x, y, width, column.view)
    Client.SetObjectSize(column.child, S(width), S(column.view))
    Client.SetObjectSize(column.body, S(width), S(column.view))
    Client.UpdateScrollChildRect(column.clip)
end

-- Everything that only moves with the screen's shape.
function MobileDungeons:Layout()
    local spec = Spec()
    local W, H = self.W, self.H
    local unit = S(spec.FRAME_UNIT)
    Client.LayMobileJournalFrame(self.outer, self.root, unit)
    At(self.header, 0, 0, W, spec.HEADER_HEIGHT)
    local emblem = spec.PIECES.Header_Emblem
    At(self.emblem, spec.EMBLEM_X, spec.EMBLEM_Y, emblem[1], emblem[2])
    Pin(self.title, "LEFT", self.root, "TOPLEFT", spec.TITLE_X, -spec.HEADER_HEIGHT / 2)
    local closeX = W - spec.CLOSE_RIGHT - spec.CLOSE_WIDTH
    At(self.close, closeX, spec.CLOSE_TOP, spec.CLOSE_WIDTH, spec.CLOSE_HEIGHT)
    PlaceFaced(self.journal, closeX - spec.COUNT_GAP - spec.DUNGEON_WIDTH,
        (spec.HEADER_HEIGHT - spec.DUNGEON_HEIGHT) / 2, spec.DUNGEON_WIDTH, spec.DUNGEON_HEIGHT)

    local top = spec.PANEL_TOP
    local bottom = H - spec.PANEL_BOTTOM
    local room = W - 2 * spec.MARGIN - 2 * spec.GUTTER
    local leftWidth = math.floor(math.max(LEFT_MIN, math.min(LEFT_MAX, room * LEFT_SHARE)))
    local middleWidth = math.floor(room * MIDDLE_SHARE)
    local rightWidth = room - leftWidth - middleWidth
    local leftX = spec.MARGIN
    local middleX = leftX + leftWidth + spec.GUTTER
    local rightX = middleX + middleWidth + spec.GUTTER
    local function Panel(panel, frame, x, width)
        At(panel, x, top, width, bottom - top)
        Client.LayMobileJournalFrame(frame, panel, unit)
    end
    Panel(self.left, self.leftFrame, leftX, leftWidth)
    Panel(self.middle, self.middleFrame, middleX, middleWidth)
    Panel(self.right, self.rightFrame, rightX, rightWidth)

    -- The wider word takes the wider tab.
    local tabsWidth = leftWidth - 2 * LIST_LEFT - TAB_GAP
    local tabTop = top + LIST_LEFT
    self.tabWidth = { [0] = math.floor(tabsWidth * TAB_SHARE) }
    self.tabWidth[1] = tabsWidth - self.tabWidth[0]
    PlaceFaced(self.tabs[0], leftX + LIST_LEFT, tabTop, self.tabWidth[0], TAB_HEIGHT)
    PlaceFaced(self.tabs[1], leftX + LIST_LEFT + self.tabWidth[0] + TAB_GAP, tabTop,
        self.tabWidth[1], TAB_HEIGHT)
    self:PlaceColumn(self.cards, leftX + LIST_LEFT, tabTop + TAB_HEIGHT + 14,
        leftWidth - LIST_LEFT - LIST_RIGHT, bottom - LIST_BOTTOM, leftX + leftWidth)

    -- The picture runs up to the frame's gold line, as on the journal's page.
    local inset = spec.ZONE_ART_INSET
    self.artWidth, self.artHeight = middleWidth - 2 * inset, BANNER_HEIGHT
    At(self.art, middleX + inset, top + inset, self.artWidth, self.artHeight)
    At(self.artFade, middleX + inset, top + inset + BANNER_HEIGHT - spec.ZONE_ART_FADE,
        self.artWidth, spec.ZONE_ART_FADE)
    At(self.banner, middleX, top, middleWidth, BANNER_HEIGHT)
    self.bannerRoom = middleWidth - 2 * PAGE_LEFT
    Pin(self.place, "LEFT", self.banner, "TOPLEFT", PAGE_LEFT, -42)
    Pin(self.where, "LEFT", self.banner, "TOPLEFT", PAGE_LEFT, -86)
    self:PlaceColumn(self.quests, middleX + LIST_LEFT, top + inset + BANNER_HEIGHT + 8,
        middleWidth - LIST_LEFT - LIST_RIGHT, bottom - LIST_BOTTOM, middleX + middleWidth)
    Pin(self.empty, "TOP", self.quests.clip, "TOP", 0, -40)

    local buttonTop = bottom - BUTTON_INSET - BUTTON_HEIGHT
    self.mapWidth = rightWidth - 2 * BUTTON_INSET
    PlaceFaced(self.map, rightX + BUTTON_INSET, buttonTop, self.mapWidth, BUTTON_HEIGHT)
    self:PlaceColumn(self.page, rightX + PAGE_LEFT, top + PAGE_TOP,
        rightWidth - PAGE_LEFT - LIST_RIGHT - 8, buttonTop - 12, rightX + rightWidth)
end

-- True when the screen's scale changed and everything was laid again.
function MobileDungeons:UpdateScale()
    local s, W, H = Client.GetMobileJournalScale()
    if not s then
        s, W, H = self.s or 1, self.W or 1672, self.H or Spec().DESIGN_HEIGHT
    end
    if self.s and math.abs(s - self.s) < 0.0001 and math.abs(W - self.W) < 0.5 then
        return false
    end
    self.s, self.W, self.H = s, W, H
    self:Layout()
    return true
end

-- Columns -------------------------------------------------------------------

-- Sizes the bar for the content, hidden when all fits. The thumb's body runs under
-- its bottom cap, which fades in over it; both hang from its top, the one piece
-- MoveBar moves.
function MobileDungeons:LayBar(column)
    local spec = Spec()
    local bar = column.bar
    local index = 1
    while index <= 6 do
        Show(bar[index], column.max > 0)
        index = index + 1
    end
    if column.max <= 0 then
        return
    end
    local x, y, width, height = column.barX, column.y, spec.SCROLL_WIDTH, column.view
    local cap = spec.SCROLL_CAP
    At(bar[1], x, y, width, cap)
    At(bar[2], x, y + cap, width, height - 2 * cap)
    At(bar[3], x, y + height - cap, width, cap)
    local length = math.max(spec.SCROLL_THUMB_MIN, height * column.view / column.content)
    local bottomCap = spec.SCROLL_THUMB_BOTTOM
    column.thumbRoom = height - length
    Client.SetObjectSize(bar[4], S(width), S(spec.SCROLL_THUMB_TOP))
    At(bar[5], 0, spec.SCROLL_THUMB_TOP, width,
        length - spec.SCROLL_THUMB_TOP - bottomCap + spec.SCROLL_THUMB_FADE, bar[4])
    At(bar[6], 0, length - bottomCap, width, bottomCap, bar[4])
end

function MobileDungeons:MoveBar(column)
    if column.max > 0 then
        At(column.bar[4], column.barX, column.y + column.thumbRoom * column.scroll / column.max)
    end
end

local function SetVisible(row, visible)
    if row.visible ~= visible then
        row.visible = visible
        Show(row, visible)
    end
end

-- Row `index`, made, placed and drawn if what it shows changed. Drawn while shown:
-- the caller hides it again when it is out of view.
function MobileDungeons:PrepareRow(column, index)
    local row = column.rows[index]
    if not row then
        row = column.Make(self, index)
        if not row then
            return nil
        end
        column.rows[index] = row
        column.made = math.max(column.made, index)
    end
    if row.pass ~= column.pass then
        row.pass = column.pass
        local item = column.items[index]
        row.unrealQuestSubject = item
        local state = self.face .. column.State(self, item)
        if row.state ~= state then
            row.state = state
            SetVisible(row, true)
            At(row, 0, (index - 1) * column.pitch, column.width, column.pitch - column.gap,
                column.body)
            column.Draw(self, row, item)
        end
    end
    return row
end

-- Shows the rows in view and the next one on each side. Costs nothing until a row
-- crosses an edge; `all`: the items changed.
function MobileDungeons:ShowRows(column, all)
    local pitch, scroll = column.pitch, column.scroll
    local total = table.getn(column.items)
    local first = math.max(1, math.floor(scroll / pitch))
    local last = math.min(total, math.floor((scroll + column.view) / pitch) + 2)
    -- The clip does not stop taps: a row mostly out of view takes none.
    local from = math.ceil(scroll / pitch + 0.5)
    local to = math.floor((scroll + column.view) / pitch + 0.5)
    if not all and first == column.first and last == column.last and from == column.from
        and to == column.to then
        return
    end
    column.first, column.last, column.from, column.to = first, last, from, to
    local index = 1
    while index <= math.max(last, column.made) do
        local visible = index >= first and index <= last
        local row = column.rows[index]
        if visible then
            row = self:PrepareRow(column, index)
        end
        if row then
            SetVisible(row, visible)
            local mouse = visible and index >= from and index <= to
            if row.mouse ~= mouse then
                row.mouse = mouse
                Client.SetMobileJournalRowMouse(row, mouse)
            end
        end
        index = index + 1
    end
end

-- Draws one row not yet in view, and loads its picture, so that scrolling to it
-- does neither. False when all are ready.
function MobileDungeons:PrepareNext()
    if self.loader then
        Client.HideObject(self.loader)
        self.loader = nil
    end
    local columnIndex = 1
    while self.columns[columnIndex] do
        local column = self.columns[columnIndex]
        local index = column.nextRow
        if column.pitch and index <= table.getn(column.items) then
            column.nextRow = index + 1
            local row = self:PrepareRow(column, index)
            if row then
                SetVisible(row, index >= column.first and index <= column.last)
                local slug = not row.visible and row.slug
                self.warmed = self.warmed or {}
                if slug and not self.warmed[slug] then
                    self.warmed[slug] = true
                    self.loader = Client.PrewarmTextures({ Spec().ZONE_ART .. slug })
                end
            end
            return true
        end
        columnIndex = columnIndex + 1
    end
    return false
end

-- Moves a column, kept inside its content. Whether it moved. `all`: what it holds
-- changed too.
function MobileDungeons:Scroll(column, value, all)
    value = math.max(0, math.min(column.max, value))
    local moved = math.abs(value - column.scroll) >= 0.01
    if not all and not moved then
        return false
    end
    column.scroll = value
    Pin(column.body, "TOPLEFT", column.child, "TOPLEFT", 0, value)
    if column.pitch then
        self:ShowRows(column, all)
    end
    self:MoveBar(column)
    return moved
end

function MobileDungeons:SetContent(column, content)
    column.content = content
    column.max = math.max(0, content - column.view)
    self:LayBar(column)
    self:Scroll(column, column.scroll, true)
end

function MobileDungeons:SetItems(column, items, gap)
    column.items, column.gap = items, gap
    column.pass, column.nextRow = column.pass + 1, 1
    self:SetContent(column, math.max(0, table.getn(items) * column.pitch - gap))
end

-- Drawing -------------------------------------------------------------------

local function Face(row, selected, height)
    Client.SetMobileJournalSlicesFamily(row.slices, selected and "Row_Selected" or "Row_Normal")
    Client.PlaceMobileJournalSlices(row.slices, row, S(math.min(height, Spec().ROW_HEIGHT)))
end

-- Everything DrawCard shows; the screen and the language are in self.face.
function MobileDungeons:CardState(entry)
    return entry.mapId .. ":" .. entry.done .. ":" .. entry.total .. ":"
        .. tostring(entry.mapId == Window().mapId)
end

function MobileDungeons:DrawCard(row, entry)
    local width = self.cards.width
    local mine = entry.total > 0
    local selected = entry.mapId == Window().mapId
    local complete = mine and entry.done == entry.total
    Face(row, selected, CARD_HEIGHT)
    local resolver = UQ:GetModule("JournalArtResolver")
    At(row.art, CARD_INSET, CARD_INSET, width - 2 * CARD_INSET, CARD_HEIGHT - 2 * CARD_INSET, row)
    row.slug = resolver and resolver:InstanceArt(entry.mapId)
    Client.SetMobileJournalZoneArt(row.art, row.slug,
        width - 2 * CARD_INSET, CARD_HEIGHT - 2 * CARD_INSET)
    Paint(row.art, selected and ART_SELECTED or mine and ART_REST or ART_EMPTY)

    local room = width - 2 * CARD_TEXT
    Pin(row.name, "LEFT", row, "TOPLEFT", CARD_TEXT, -30)
    FitName(row.name, entry.name, room,
        selected and Color("tabSelected") or mine and Color("cream") or Color("muted"))
    local taken = Fit(row.count, mine and tostring(entry.done) .. " / " .. tostring(entry.total)
        or "", DETAIL_SIZE, room / 2, complete and Color("done") or Color("cream"))
    Pin(row.count, "RIGHT", row, "TOPRIGHT", -CARD_TEXT, -63)
    Pin(row.under, "LEFT", row, "TOPLEFT", CARD_TEXT, -63)
    Fit(row.under, mine and Window().LevelText(entry) or UQ.L("DUNGEON_EMPTY_SHORT"), DETAIL_SIZE,
        mine and room - taken - 12 or room, mine and Color("tab") or Color("muted"))

    Client.Art.PlaceGauge(row.gauge, S(CARD_TEXT), S(GAUGE_TOP), S(room), S(GAUGE_HEIGHT))
    Client.Art.SetGauge(row.gauge, mine and entry.done / entry.total or nil,
        complete and "green" or "orange")
end

-- A status icon centred on x, y (down) of `owner`, `height` high.
local function StatusIcon(texture, owner, status, x, y, height)
    local window = Window()
    local icon = window.STATUS_ICONS[status] or window.LOCK_ICON
    local width = height * icon[3] / icon[4]
    Client.Art.SetIcon(texture, owner, icon[1], icon[2], S(x), S(y), S(width), S(height))
end

-- Everything DrawQuest shows.
function MobileDungeons:QuestState(quest)
    return quest.questId .. ":" .. quest.status.status .. ":" .. quest.level .. ":" .. quest.title
        .. ":" .. Window().RowWord(quest) .. ":" .. tostring(quest.questId == Window().questId)
        .. ":" .. tostring(Client.GetPlayerLevel())
end

function MobileDungeons:DrawQuest(row, quest)
    local window = Window()
    local kind = quest.status.status
    local selected = quest.questId == window.questId
    local over = kind == "done" or kind == "closed"
    Face(row, selected, ROW_HEIGHT)
    StatusIcon(row.icon, row, kind, ROW_TEXT / 2 + 2, ROW_HEIGHT / 2, ROW_ICON)
    local room = self.quests.width - ROW_TEXT - 18
    Pin(row.name, "LEFT", row, "TOPLEFT", ROW_TEXT, -28)
    FitName(row.name, quest.title, room,
        selected and Color("tabSelected") or over and Color("muted") or Color("cream"))
    local red, green, blue = Client.GetQuestLevelColor(quest.level)
    local taken = Fit(row.level, UQ.FormatQuestLevel(quest.level, quest.questId), DETAIL_SIZE, 90,
        over and Color("muted") or { red, green, blue })
    Pin(row.level, "RIGHT", row, "TOPRIGHT", -18, -59)
    Pin(row.under, "LEFT", row, "TOPLEFT", ROW_TEXT, -59)
    Fit(row.under, window.RowWord(quest), DETAIL_SIZE, room - taken - 12,
        window.STATUS_COLORS[kind])
end

function MobileDungeons:DrawHeader(entry)
    local window = Window()
    local spec = Spec()
    local state = self.face .. window.instanceType .. ":" .. tostring(entry and entry.mapId)
    if self.headerState == state then
        return
    end
    self.headerState = state
    Fit(self.title, UQ.L("DUNGEON_TITLE"), spec.TITLE_SIZE, 640, Color("cream"))
    if self.journal then
        Fit(self.journal.label, UQ.L("MOBILE_JOURNAL_TITLE"), spec.DUNGEON_SIZE,
            spec.DUNGEON_WIDTH - 40, Color("cream"))
    end
    local index = 0
    while index <= 1 do
        local tab = self.tabs[index]
        if tab then
            local selected = window.instanceType == index
            tab.unrealQuestSubject = index
            Client.SetMobileJournalSlicesFamily(tab.slices,
                selected and "Tab_Selected" or "Tab_Normal")
            Fit(tab.label, UQ.L(index == 0 and "DUNGEON_TAB_DUNGEONS" or "DUNGEON_TAB_RAIDS"),
                spec.TAB_SIZE, self.tabWidth[index] - 20,
                selected and Color("tabSelected") or Color("tab"))
        end
        index = index + 1
    end
    local resolver = UQ:GetModule("JournalArtResolver")
    Client.SetMobileJournalZoneArt(self.art, entry and resolver
        and resolver:InstanceArt(entry.mapId), self.artWidth, self.artHeight)
    Fit(self.place, entry and entry.name or "", BANNER_TITLE, self.bannerRoom, Color("heading"))
    Fit(self.where, window.WhereText(entry), spec.INFO_SIZE, self.bannerRoom, Color("cream"))
end

-- One label of a pool, made on first use.
local function Pooled(pool, index, Make)
    if not pool[index] then
        pool[index] = Make(index)
    end
    return pool[index]
end

function MobileDungeons:BuildReward(index)
    local row = Button("Reward" .. tostring(index), self.page.body, "reward")
    if row then
        row.slices = Client.BuildMobileJournalSlices(row, "BORDER", "Row_Normal")
        row.icon = Client.AddMobileJournalArt(row, "ARTWORK", nil)
        row.name = Label(row, "GameFontHighlight")
    end
    return row
end

-- An item's name in the addon's language, else the client's.
local function ItemName(itemId)
    local database = Database()
    return database:GetItemNameForLanguage(itemId, UQ.GetLanguage())
        or Client.GetItemDisplayInfo(itemId) or database:GetItemName(itemId)
end

function MobileDungeons:DrawReward(index, reward, top)
    local row = Pooled(self.rewards, index, function(slot) return self:BuildReward(slot) end)
    if not row then
        return
    end
    local width = self.page.width
    row.unrealQuestSubject = reward
    row.top = top
    At(row, 0, top, width, REWARD_HEIGHT, self.page.body)
    Client.PlaceMobileJournalSlices(row.slices, row, S(Spec().ROW_HEIGHT))
    Client.SetMobileJournalIcon(row.icon, reward.icon or Client.ITEM_FALLBACK_ICON)
    Pin(row.icon, "LEFT", row, "LEFT", 12, 0)
    Client.SetObjectSize(row.icon, S(REWARD_ICON), S(REWARD_ICON))
    local name = ItemName(reward.itemId)
    if not name then
        -- Asked once: the answer comes later, if at all.
        self.asked = self.asked or {}
        if not self.asked[reward.itemId] then
            self.asked[reward.itemId] = true
            Client.RequestItemCache(reward.itemId)
        end
        name = UQ.L("DUNGEON_REWARD_LOADING")
        table.insert(self.waiting, reward.itemId)
    end
    if reward.count > 1 then
        name = name .. "  x" .. tostring(reward.count)
    end
    local red, green, blue = Client.GetItemQualityRGB(reward.quality)
    Fit(row.name, name, Spec().REWARD_SIZE, width - REWARD_TEXT - 16, { red, green, blue })
    Pin(row.name, "LEFT", row, "LEFT", REWARD_TEXT, 0)
    Client.ShowObject(row)
end

-- The chosen quest, from top to bottom of the page.
function MobileDungeons:DrawPage(quest)
    local window = Window()
    local page = self.page
    local body, width = page.body, page.width
    local detail = window:Describe(quest)
    local headings, texts, rewards = 0, 0, 0
    self.waiting, self.wrapped = {}, {}
    -- Wrap, keeping the height read to check it once settled.
    local function Paragraph(label, text, size, room, color)
        local height = Wrap(label, text, size, room, color)
        table.insert(self.wrapped, { label = label,
            height = Client.GetObjectHeight(label) })
        return height
    end

    Show(self.questTitle, quest ~= nil)
    Show(self.statusIcon, quest ~= nil)
    Show(self.status, quest ~= nil)
    Show(self.box, quest ~= nil)
    Show(self.map, window.target ~= nil)
    local top = 0
    if quest then
        At(self.questTitle, 0, top, nil, nil, body)
        top = top + Paragraph(self.questTitle, quest.title, TITLE_SIZE, width, Color("heading")) + 10
        local kind = quest.status.status
        StatusIcon(self.statusIcon, body, kind, 16, top + 20, 34)
        Pin(self.status, "LEFT", body, "TOPLEFT", 42, -(top + 20))
        Fit(self.status, detail.word, STATUS_SIZE, width - 42, window.STATUS_COLORS[kind])
        top = top + 40 + 14

        Fit(self.boxTitle, UQ.L("DUNGEON_LABEL_NOW"), BOX_TITLE, width - 2 * BOX_PAD,
            Color("heading"))
        At(self.boxTitle, BOX_PAD, 16, nil, nil, self.box)
        At(self.boxText, BOX_PAD, 16 + BOX_TITLE + 12, nil, nil, self.box)
        local height = 16 + BOX_TITLE + 12
            + Paragraph(self.boxText, detail.sentence, BODY_SIZE, width - 2 * BOX_PAD,
                Color("cream"))
            + 20
        At(self.box, 0, top, width, height, body)
        Client.PlaceMobileJournalSlices(self.boxSlices, self.box, S(Spec().OBJECTIVE_HEIGHT))
        top = top + height
        if self.map then
            Fit(self.map.label, UQ.L("DUNGEON_SHOW_ON_MAP"), Spec().TRACK_SIZE,
                self.mapWidth - 60, Color("dark"))
        end
    end

    local function Heading(text)
        headings = headings + 1
        local heading = Pooled(self.headings, headings, function()
            return { label = Label(body, "GameFontNormal"),
                rule = Client.AddMobileJournalArt(body, "ARTWORK", "Description_Divider") }
        end)
        top = top + SECTION_GAP
        local taken = Fit(heading.label, text, HEADING_SIZE, width * 0.8, Color("heading"))
        local middle = top + HEADING_SIZE / 2
        local from = taken + Spec().HEADING_DIVIDER_GAP
        local thick = Spec().HEADING_DIVIDER_HEIGHT
        Pin(heading.label, "LEFT", body, "TOPLEFT", 0, -middle)
        At(heading.rule, from, middle - thick / 2, width - from, thick, body)
        Show(heading.label, true)
        Show(heading.rule, true)
        top = top + HEADING_SIZE + 10
    end
    local function Text(text, color)
        texts = texts + 1
        local label = Pooled(self.texts, texts, function()
            return Label(body, "GameFontHighlight")
        end)
        At(label, 0, top, nil, nil, body)
        top = top + Paragraph(label, text, BODY_SIZE, width, color or Color("cream")) + 6
        Show(label, true)
    end
    local index = 1
    while detail.facts[index] do
        local fact = detail.facts[index]
        if fact.label ~= "" then
            Heading(fact.label)
        end
        Text(fact.value, fact.color)
        index = index + 1
    end
    if detail.objective ~= "" then
        Heading(UQ.L("DUNGEON_LABEL_GOAL"))
        Text(detail.objective)
    end
    local list = quest and Database():GetDungeonQuestRewards(quest.questId) or {}
    index = 1
    while list[index] do
        local reward = list[index]
        if index == 1 or reward.choice ~= list[index - 1].choice then
            Heading(UQ.L(reward.choice and "DUNGEON_LABEL_CHOICE" or "DUNGEON_LABEL_REWARDS"))
        end
        rewards = rewards + 1
        self:DrawReward(rewards, reward, top)
        top = top + REWARD_HEIGHT + REWARD_GAP
        index = index + 1
    end

    -- What an earlier quest used and this one does not.
    index = headings + 1
    while self.headings[index] do
        Show(self.headings[index].label, false)
        Show(self.headings[index].rule, false)
        index = index + 1
    end
    index = texts + 1
    while self.texts[index] do
        Show(self.texts[index], false)
        index = index + 1
    end
    index = rewards + 1
    while self.rewards[index] do
        Show(self.rewards[index], false)
        index = index + 1
    end
    self.rewardCount = rewards
    self:SetContent(page, top)
end

-- `fresh`: read the model again whatever is known.
function MobileDungeons:Refresh(fresh)
    if not self.shown then
        return
    end
    local window = Window()
    self.refreshedAt = Client.Now() or 0
    self:HideTip()
    self:UpdateScale()
    self.face = self.s .. ":" .. self.W .. ":" .. UQ.GetLanguage() .. ":"
    local entry, position, quest = window:Load(not fresh)
    -- Another choice starts its column from the top.
    if self.drawnType ~= window.instanceType then
        self.cards.scroll, self.cards.velocity = 0, 0
    end
    if self.drawnMap ~= window.mapId then
        self.quests.scroll, self.quests.velocity = 0, 0
    end
    if self.drawnQuest ~= window.questId then
        self.page.scroll, self.page.velocity = 0, 0
    end
    self.drawnType, self.drawnMap, self.drawnQuest = window.instanceType, window.mapId,
        window.questId
    if window.reveal and position then
        local cards = self.cards
        local top = (position - 1) * cards.pitch
        if top < cards.scroll or top + CARD_HEIGHT > cards.scroll + cards.view then
            cards.scroll = top - (cards.view - CARD_HEIGHT) / 2
        end
    end
    window.reveal = false

    self:DrawHeader(entry)
    self:SetItems(self.cards, window.instances, CARD_GAP)
    self:SetItems(self.quests, window.quests, ROW_GAP)
    Show(self.empty, quest == nil)
    if not quest then
        Wrap(self.empty, UQ.L("DUNGEON_EMPTY"), BODY_SIZE, self.quests.width - 40, Color("muted"))
    end
    self.quest = quest
    self:DrawPage(quest)
    self.settle = SETTLE_PASSES
end

-- Taps ----------------------------------------------------------------------

function MobileDungeons:HideTip()
    if self.tip then
        self.tip = nil
        Client.HideQuestLogItemTooltip()
        Show(self.catcher, false)
    end
end

function MobileDungeons:ShowTip(button, reward)
    local x, y = Client.GetCursorPixels()
    -- Above its row: the row reaches the screen's right end.
    local known = Client.ShowRewardItemTooltip(button, reward.itemId, "ANCHOR_TOPLEFT",
        UQ.L("DUNGEON_REWARD_LOADING"))
    self.tip = { button = button, itemId = reward.itemId, known = known, x = x, y = y,
        at = Client.Now() or 0 }
    if not known then
        Client.RequestItemCache(reward.itemId)
    end
    Show(self.catcher, true)
end

-- The column a tapped row belongs to, by its action.
function MobileDungeons:TapColumn(action)
    return action == "instance" and self.cards or action == "quest" and self.quests
        or action == "reward" and self.page or nil
end

function MobileDungeons:OnTap(button)
    local action, subject = button.unrealQuestAction, button.unrealQuestSubject
    if not self.shown then
        return
    end
    self.taps = self.taps + 1
    local now = Client.Now() or 0
    -- The tap's landing becomes the current touch before a tooltip it opens.
    self:StepTouch(now)
    if self.tip then
        self:HideTip()
        return
    end
    local column = self:TapColumn(action)
    if column then
        -- Not under the clip's edge, nor the end of a drag or of a glide.
        local x, y = Client.GetCursorPixels()
        if not Client.IsCursorOnObject(column.clip, x, y) then
            return
        end
        if column.velocity ~= 0 or now - (self.draggedAt or -10) < DRAG_HOLD
            or now - (self.caughtAt or -10) < DRAG_HOLD then
            column.velocity, self.touch = 0, nil
            return
        end
    end
    local window = Window()
    if action == "close" then
        window:Close()
    elseif action == "journal" then
        -- The journal takes this page's place; a failed open keeps the page.
        if UQ:GetModule("MobileJournal"):Open() then
            window:Close()
        end
    elseif action == "tab" then
        window:SelectType(subject)
    elseif action == "instance" then
        window:SelectInstance(subject.mapId)
    elseif action == "quest" then
        window:SelectQuest(subject.questId)
    elseif action == "map" then
        window:ShowOnMap()
    elseif action == "reward" then
        self:ShowTip(button, subject)
    end
end

-- Whether a column follows a finger or glides: nothing costly runs meanwhile.
function MobileDungeons:IsMoving()
    if self.touch and self.touch.column and self.touch.travel > 0 then
        return true
    end
    local index = 1
    while self.columns[index] do
        if self.columns[index].velocity ~= 0 then
            return true
        end
        index = index + 1
    end
    return false
end

-- A finger landed at x, y: on a column that can move, which it catches if it
-- glides.
function MobileDungeons:Land(x, y, now)
    self.touch = { at = now, velocity = 0, travel = 0 }
    -- Screen pixels per design unit.
    self.px = S(1) * (Client.GetObjectEffectiveScale(self.root) or 1)
    local index = 1
    while self.columns[index] do
        local column = self.columns[index]
        if column.max > 0 and Client.IsCursorOnObject(column.clip, x, y) then
            self.touch.column = column
        end
        if column.velocity ~= 0 then
            column.velocity, self.caughtAt = 0, now
        end
        index = index + 1
    end
end

-- A moving touch sends no event: the column it landed on follows the cursor, whose
-- y grows upward, and glides on once the finger left.
function MobileDungeons:StepTouch(now)
    local x, y = Client.GetCursorPixels()
    if not x then
        return
    end
    local last = self.steppedAt or now
    self.steppedAt = now
    local touch = self.touch
    if x ~= self.cursorX or y ~= self.cursorY then
        local gap = now - (self.movedAt or -10)
        local delta = touch and self.px > 0 and (y - self.cursorY) / self.px or 0
        self.cursorX, self.cursorY, self.movedAt = x, y, now
        if not touch or gap > TOUCH_GAP or math.abs(delta) > TOUCH_JUMP then
            self:Land(x, y, now)
        elseif touch.column then
            touch.travel = touch.travel + math.abs(delta)
            touch.velocity = touch.velocity * 0.35
                + delta / math.max(now - touch.at, 0.008) * 0.65
            touch.at = now
            if not self:Scroll(touch.column, touch.column.scroll + delta) then
                touch.velocity = 0
            end
            if touch.travel > DRAG_SLOP then
                self.draggedAt = now
            end
        end
    elseif touch and now - (self.movedAt or 0) > LIFT_GAP then
        self.touch = nil
        if touch.column and math.abs(touch.velocity) >= FLING_MIN
            and now - touch.at < 2 * LIFT_GAP then
            touch.column.velocity = math.max(-FLING_MAX, math.min(FLING_MAX, touch.velocity))
        end
    end
    local elapsed = math.min(math.max(0, now - last), 0.05)
    local index = 1
    while self.columns[index] do
        local column = self.columns[index]
        if column.velocity ~= 0 and elapsed > 0 then
            local moved = self:Scroll(column, column.scroll + column.velocity * elapsed)
            column.velocity = column.velocity * math.exp(-FRICTION * elapsed)
            if not moved or math.abs(column.velocity) < GLIDE_STOP then
                column.velocity = 0
            end
        end
        index = index + 1
    end
end

-- Opening and closing -------------------------------------------------------

-- Whether a paragraph's height changed since it was laid out.
function MobileDungeons:HasSettled()
    local index = 1
    while self.wrapped[index] do
        local entry = self.wrapped[index]
        if Client.GetObjectHeight(entry.label) ~= entry.height then
            return false
        end
        index = index + 1
    end
    return true
end

-- Whether the client now knows a reward the page could not name.
function MobileDungeons:HasNewName()
    local index = 1
    while self.waiting[index] do
        if Client.GetItemDisplayInfo(self.waiting[index]) then
            return true
        end
        index = index + 1
    end
    return false
end

function MobileDungeons:Tick()
    if not self.shown then
        return
    end
    local now = Client.Now() or 0
    self:StepTouch(now)
    local tip = self.tip
    if tip then
        local x, y = Client.GetCursorPixels()
        if x and tip.x and (math.abs(x - tip.x) > TIP_SLOP or math.abs(y - tip.y) > TIP_SLOP) then
            self:HideTip()
        elseif not tip.known and now - tip.at >= REFRESH_INTERVAL then
            tip.at = now
            if Client.GetItemDisplayInfo(tip.itemId) then
                tip.known = Client.ShowRewardItemTooltip(tip.button, tip.itemId,
                    "ANCHOR_TOPLEFT", UQ.L("DUNGEON_REWARD_LOADING"))
            end
        end
    end
    if self.settle and self.settle > 0 then
        self.settle = self.settle - 1
        if not self:HasSettled() then
            self:DrawPage(self.quest)
        end
    end
    if self:IsMoving() then
        return
    end
    if now - (self.refreshedAt or 0) >= REFRESH_INTERVAL then
        self.refreshedAt = now
        -- An open tooltip outlives a quest update, not a turned screen.
        if self:UpdateScale() or Window().dirty and not self.tip then
            self:Refresh()
            return
        elseif not self.tip and self:HasNewName() then
            self:DrawPage(self.quest)
            return
        end
    end
    self:PrepareNext()
end

-- Called by DungeonWindow:Open, the choice made.
function MobileDungeons:Show()
    self.shown = true
    self.touch, self.cursorX, self.cursorY, self.steppedAt = nil, nil, nil, nil
    self.draggedAt, self.caughtAt = nil, nil
    Client.ShowObject(self.root)
    Client.RaiseMobileJournal(self.root)
    self:Refresh(true)
    local driver = UQ:GetModule("Driver")
    if driver then
        driver:Schedule(JOB, 0, function()
            MobileDungeons:Tick()
        end)
    end
end

-- Called by DungeonWindow:Close.
function MobileDungeons:Hide()
    self:HideTip()
    self.shown = false
    local index = 1
    while self.columns[index] do
        self.columns[index].velocity = 0
        index = index + 1
    end
    local driver = UQ:GetModule("Driver")
    if driver then
        driver:Unschedule(JOB)
    end
    Client.HideObject(self.root)
end

function MobileDungeons:OnInit()
    UQ:DeclareCapability("mobileDungeonsRewardTooltip", "unverified",
        "a reward row tap shows GameTooltip:SetHyperlink (documented) at ANCHOR_TOPLEFT, the next touch hides it; not probed on Android")
end
