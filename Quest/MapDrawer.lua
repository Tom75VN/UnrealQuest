--[[
UnrealQuest / Quest/MapDrawer.lua

The quest drawer of the mobile world map (docs/QUEST-TRACKER.md, "Mobile map
drawer"). Built only on the Android client: on unrealMap's mobile map layout
or unrealUI's port of it when unrealMap is not installed (user request
2026-12-08), else on the stock map (Client.GetMobileMapHost, host.stock; user
request 2026-11-30). On desktop this module creates nothing
and the map copy of the tracker window stays.
While it is active it stands in for that map copy (TrackerFrame:ShowMapCopy).

  collapsed  a "Quests (N)" button under the map header, top left (default
             each time the map opens)
  expanded   the drawer: the quests of the zone the map shows, Quest Journal
             (no zone choice: always the map's zone, user request 2026-11-29);
             the default when the HUD tracker or a "Show on Map" button
             opens the map, that quest followed and lit
             (MapDrawer:ExpandOnShow)
  filters    stock map only: a "Filters" button on the same line, right,
             listing the map filters unrealMap's Layers menu carries there

It reads the same models as every other quest surface: QuestState for the
log (its order also numbers the map markers), MainQuest for the followed
quest, TrackerFrame:GetZoneQuestTest for the map's zone, WorldMapPins for the
markers.

Taps: a quest row follows it (user request 2026-11-29) -- it moves to the
top with its objectives open and the map lights its markers and fades the
rest (WorldMapPins:SetExternalQuestHover, the desktop tracker-row hover); a
tap on it again turns the light off and never unfollows (nothing on the map
does, user request 2026-11-30). A row tap never moves the map nor closes the drawer (it
did from an open row's objectives, user report 2026-11-29). Rows look like
the mobile tracker's quest cards: the map marker number, "[level] title" and a chevron; the followed
quest on the gold-barred highlight, its objectives always open. An open row
lists ring/check objectives.
A marker tap opens a compact card with the marker's tooltip lines and, for a
log quest, Follow and Quest Log; a quest number's tap also follows its quest,
as the desktop click does. A tap on bare map closes the card.

Touch input is read from the cursor on the shared driver, every frame while
the map is open: a moving touch fires no frame script and canvas taps often
fire none at all (mobile.touch_drag_no_mouse_events,
mobile.worldmap_tap_no_mouse_events). A cursor move after TOUCH_GAP still is
a new touch; one still for TAP_SETTLE without leaving TAP_SLOP is a tap; a
touch that lands on the list and moves scrolls it a row at a time. Buttons
also answer their own click; whichever of the two comes second for the same
touch is dropped (MapDrawer:Fire).
]]

local UQ = UnrealQuest
local Client = UQ.Client
local MapDrawer = UQ:NewModule("MapDrawer")

local NAME = "UnrealQuestMapDrawer"
local JOB = "mapdrawer.frame"
-- Map closed: looked at this often; open: every tick.
local IDLE_INTERVAL = 0.25
local OPEN_CHECK_INTERVAL = 0.2
-- Consecutive closed reads before the map is taken as closed (Tick).
local CLOSE_READS = 2
-- A map back this soon after closing restores the drawer (OnMapShown).
local REOPEN_GRACE = 3
-- How long an ExpandOnShow request waits for the map; a map that never showed
-- must not open the drawer on a later, unrelated one.
local EXPAND_REQUEST_LIFE = 3
local REFRESH_INTERVAL = 0.3
-- Touch reading, the values unrealMap's MapMobile.lua uses.
local TOUCH_GAP = 0.2
local TAP_SETTLE = 0.2
local TAP_SLOP = 8
-- A click this soon after the cursor tapped the same button is that tap.
local CLICK_AFTER_TAP = 0.8
-- How long a touch a drawer button answered stays the drawer's: its late
-- release must not reach the map under a card it just closed.
local OWNED_TOUCH_LIFE = 2
-- Objective lines drawn under an open quest (followed or selected).
local MAX_OBJECTIVES = 6
local CARD_LINES = 14

MapDrawer.active = false
MapDrawer.built = false
MapDrawer.open = false
MapDrawer.expanded = false
MapDrawer.scroll = 1
MapDrawer.taps = 0
MapDrawer.selectedKey = nil
MapDrawer.selectedFrom = nil
MapDrawer.cardPin = nil
-- Objective heights as drawn, by text and width (SettleHeights).
MapDrawer.settledHeights = {}
MapDrawer.settledCount = 0
-- The share of its label each title is fitted to, by text and width: the
-- whole label first, lowered only for a title that drew on two lines
-- (SettleHeights). The fixed FIT_SHARE margin left a wide blank before the
-- chevron (user report 2026-11-29).
MapDrawer.titleShares = {}
MapDrawer.titleShareCount = 0

local function Spec()
    return Client.MAP_DRAWER
end

local function Color(name)
    return Client.MAP_DRAWER.COLOR[name]
end

local function Setting(key)
    local config = UQ:GetModule("Config")
    return config and config:Get(key)
end

local function Pins()
    return UQ:GetModule("WorldMapPins")
end

local function Scaled(value)
    return value * (MapDrawer.s or 1)
end

local function QuestTitle(quest)
    return UQ.GetQuestDisplayTitle(quest) or quest.title or "?"
end

local function IsFollowed(quest)
    local mainQuest = UQ:GetModule("MainQuest")
    return mainQuest and quest and mainQuest:IsMain(quest.titleKey) or false
end

-- Taps ---------------------------------------------------------------------------

-- Runs a button's action once per touch. Its own click (on release) and the
-- tap read from the cursor (once the finger rests TAP_SETTLE) can both report
-- one touch: a cursor tap on a touch whose click already ran is dropped, and
-- so is a click within CLICK_AFTER_TAP of the cursor's tap. A second tap on
-- the very pixel of the last starts no new touch (the cursor does not move),
-- so only its click comes, and that is let through.
function MapDrawer:Fire(button, fromCursor)
    if not button or not button.unrealQuestOnTap then
        return
    end
    local now = Client.Now() or 0
    -- A landing the driver has not read yet becomes its touch first.
    if not fromCursor and self.open then
        self:StepTouch(now)
    end
    local touch = self.touch
    if fromCursor then
        if touch and touch.clicked[button] then
            return
        end
        if touch then
            touch.tapped[button] = now
        end
    else
        local tappedAt = touch and touch.tapped[button]
        if tappedAt and now - tappedAt < CLICK_AFTER_TAP then
            return
        end
        if touch then
            touch.clicked[button] = true
            -- Answered: read again once settled, it would land on whatever
            -- the action uncovered (user report 2026-11-30).
            touch.done = true
        end
    end
    local x, y = Client.GetCursorPixels()
    self.owned = x and { x = x, y = y, at = now } or nil
    self.taps = self.taps + 1
    button.unrealQuestOnTap(button)
end

local function OnButtonClick(button)
    MapDrawer:Fire(button, false)
end

local function Button(name, parent, level, onTap)
    local button = Client.CreateMapDrawerButton(name, parent, level, OnButtonClick)
    if button then
        button.unrealQuestOnTap = onTap
    end
    return button
end

-- The skin is the mobile tracker's art (Client.MOBILE_TRACKER files), so the
-- map drawer and the HUD panel look alike.

-- The tracker's nine-slice frame over the whole of `frame`, `edge` design
-- units per corner.
local function Framed(frame, edge)
    frame.unrealQuestSlices = Client.BuildMobileTrackerSlices(frame, "BACKGROUND", Scaled(edge))
    return frame.unrealQuestSlices
end

-- One stretched tracker art piece over the whole of `frame`.
local function Covered(frame, file, coords)
    local texture = Client.CreateMobileTrackerArt(frame, "BACKGROUND", file, coords)
    if texture then
        pcall(texture.SetAllPoints, texture, frame)
    end
    return texture
end

-- One whole-card tracker file over `frame`, cut into nine pieces so a tall
-- open card keeps its rim (and the highlight's gold bar) at drawn size: one
-- stretched texture thickened them (user report 2026-11-29). `look` is a
-- Client.MAP_DRAWER entry { file, width, height, left, right, top, bottom },
-- the edges in file pixels drawn as as many design units. Keyed as the
-- frame's slices (ShowSlices).
local function Sliced(frame, look)
    local art = Client.MOBILE_TRACKER
    local file, width, height = look[1], look[2], look[3]
    local left, right, top, bottom = look[4], look[5], look[6], look[7]
    local boxRight, boxBottom = width, height
    -- Per column / row: source span (px) and drawn inset from each side.
    local columns = {
        { 0, left, 0, nil, left },
        { left, boxRight - right, left, -right, nil },
        { boxRight - right, boxRight, nil, 0, right },
    }
    local rows = {
        { 0, top, 0, nil, top },
        { top, boxBottom - bottom, top, bottom, nil },
        { boxBottom - bottom, boxBottom, nil, 0, bottom },
    }
    local pieces = {}
    local index = 1
    local rowIndex = 1
    while rowIndex <= 3 do
        local row = rows[rowIndex]
        local columnIndex = 1
        while columnIndex <= 3 do
            local column = columns[columnIndex]
            local texture = Client.CreateMobileTrackerArt(frame, "BACKGROUND", file,
                { column[1] / width, column[2] / width, row[1] / height, row[2] / height })
            if texture then
                -- Left edge: from the frame's left (column[3]) or, for the
                -- last column, its drawn width back from the right.
                local x0 = column[3] and Scaled(column[3]) or nil
                local y0 = row[3] and -Scaled(row[3]) or nil
                if x0 and y0 then
                    Client.PlaceMapDrawerObject(texture, "TOPLEFT", frame, "TOPLEFT", x0, y0)
                elseif x0 then
                    Client.PlaceMapDrawerObject(texture, "BOTTOMLEFT", frame, "BOTTOMLEFT", x0, 0)
                elseif y0 then
                    Client.PlaceMapDrawerObject(texture, "TOPRIGHT", frame, "TOPRIGHT", 0, y0)
                else
                    Client.PlaceMapDrawerObject(texture, "BOTTOMRIGHT", frame, "BOTTOMRIGHT", 0, 0)
                end
                local x1 = column[4] and Scaled(column[4]) or nil
                local y1 = row[4] and Scaled(row[4]) or nil
                if x1 and y1 then
                    Client.PlaceMapDrawerObject(texture, "BOTTOMRIGHT", frame, "BOTTOMRIGHT", x1, y1, true)
                elseif x1 then
                    Client.PlaceMapDrawerObject(texture, "TOPRIGHT", frame, "TOPRIGHT", x1, y0, true)
                elseif y1 then
                    Client.PlaceMapDrawerObject(texture, "BOTTOMLEFT", frame, "BOTTOMLEFT", x0, y1, true)
                end
                if column[5] then
                    Client.SetObjectSize(texture, Scaled(column[5]), nil)
                end
                if row[5] then
                    Client.SetObjectSize(texture, nil, Scaled(row[5]))
                end
            end
            pieces[art.SLICES[index]] = texture
            index = index + 1
            columnIndex = columnIndex + 1
        end
        rowIndex = rowIndex + 1
    end
    return pieces
end

-- The Open Journal button face.
local function Faced(frame)
    frame.unrealQuestFace = Covered(frame, "Open_Journal", Client.MOBILE_TRACKER.BUTTON_COORDS)
    return frame.unrealQuestFace
end

-- The tracker's ornaments on either side of `button`, drawn by `owner`.
local function Ornamented(owner, button)
    local spec = Spec()
    local sides = { { "L", "RIGHT", "LEFT", -1 }, { "R", "LEFT", "RIGHT", 1 } }
    local ornaments = {}
    local side = 1
    while sides[side] do
        local entry = sides[side]
        local ornament = Client.CreateMobileTrackerArt(owner, "ARTWORK",
            "Open_Journal_Divider_" .. entry[1], Client.MOBILE_TRACKER.ORNAMENT_COORDS)
        if ornament then
            Client.SetObjectSize(ornament, Scaled(spec.ORNAMENT_WIDTH), Scaled(spec.ORNAMENT_HEIGHT))
            Client.PlaceMapDrawerObject(ornament, entry[2], button, entry[3],
                entry[4] * Scaled(spec.ORNAMENT_GAP), 0)
            table.insert(ornaments, ornament)
        end
        side = side + 1
    end
    return ornaments
end

local function ShowSlices(slices, shown)
    local names = Client.MOBILE_TRACKER.SLICES
    local index = 1
    while slices and names[index] do
        if shown then
            Client.ShowObject(slices[names[index]])
        else
            Client.HideObject(slices[names[index]])
        end
        index = index + 1
    end
end

local function ShowIf(object, shown)
    if shown then
        Client.ShowObject(object)
    else
        Client.HideObject(object)
    end
end

-- Building ----------------------------------------------------------------------

function MapDrawer:BuildToggle(root, level)
    local spec = Spec()
    local toggle = Button(NAME .. "Toggle", root, level + 2, function()
        MapDrawer:SetExpanded(not MapDrawer.expanded)
    end)
    if not toggle then
        return nil
    end
    -- Collapsed it is its own framed button; expanded it is the drawer's
    -- header, underlined by the tracker's title divider.
    Framed(toggle, spec.PANEL_EDGE)
    local divider = Client.CreateMobileTrackerArt(toggle, "ARTWORK", "Title_Divider",
        Client.MOBILE_TRACKER.DIVIDER_COORDS)
    if divider then
        local inset = Scaled(Client.MOBILE_TRACKER.DIVIDER_INSET)
        Client.PlaceMapDrawerObject(divider, "BOTTOMLEFT", toggle, "BOTTOMLEFT", inset, 0)
        Client.PlaceMapDrawerObject(divider, "BOTTOMRIGHT", toggle, "BOTTOMRIGHT", -inset, 0, true)
        Client.SetObjectSize(divider, nil, Scaled(spec.DIVIDER_HEIGHT))
    end
    toggle.unrealQuestDivider = divider
    local iconSize = Scaled(spec.ICON)
    local icon = Client.AddMapDrawerTexture(toggle, "ARTWORK", Client.MOBILE_TRACKER.ICON)
    if icon then
        Client.SetObjectSize(icon, iconSize, iconSize)
        Client.PlaceMapDrawerObject(icon, "LEFT", toggle, "LEFT", Scaled(spec.PAD + 6), 0)
    end
    toggle.unrealQuestLabel = Client.AddMapDrawerText(toggle, "GameFontNormalLarge", "LEFT")
    Client.PlaceMapDrawerObject(toggle.unrealQuestLabel, "LEFT", toggle, "LEFT",
        Scaled(spec.PAD + 6) + iconSize + Scaled(spec.PAD), 0)
    local chevron = Client.CreateMobileTrackerArt(toggle, "OVERLAY", "Arrow_Down")
    if chevron then
        Client.SetObjectSize(chevron, Scaled(spec.CHEVRON), Scaled(spec.CHEVRON))
        Client.PlaceMapDrawerObject(chevron, "RIGHT", toggle, "RIGHT", -Scaled(spec.PAD + 4), 0)
    end
    toggle.unrealQuestChevron = chevron
    return toggle
end

function MapDrawer:Build(host)
    local spec = Spec()
    local root, level = host.root, host.level
    self.host, self.s = host, host.scale
    local panel = Button(NAME, root, level + 1, nil)
    if not panel then
        return false
    end
    Framed(panel, spec.PANEL_EDGE)
    self.panel = panel
    self.toggle = self:BuildToggle(root, level)
    local list = Client.CreateMapDrawerButton(NAME .. "List", panel, level + 1, nil)
    self.list = list
    -- Transparent strings in the rows' own fonts, measuring the height a
    -- title or objective takes before the rows are laid out (TextHeight).
    if list then
        self.measureTitle = Client.AddMapDrawerText(list, "GameFontNormal", "LEFT")
        self.measureLine = Client.AddMapDrawerText(list, "GameFontHighlight", "LEFT")
        Client.PlaceMapDrawerObject(self.measureTitle, "TOPLEFT", list, "TOPLEFT", 0, 0)
        Client.PlaceMapDrawerObject(self.measureLine, "TOPLEFT", list, "TOPLEFT", 0, 0)
    end
    self.empty = Client.AddMapDrawerText(panel, "GameFontHighlight", "CENTER")
    self.scrollTrack = Client.AddMapDrawerTexture(panel, "ARTWORK", nil, Color("barBack"))
    self.scrollThumb = Client.AddMapDrawerTexture(panel, "OVERLAY", nil, Color("scroll"))
    local journal = Button(NAME .. "Journal", panel, level + 2, function()
        MapDrawer:OpenJournal(MapDrawer:GetSelectedQuest())
    end)
    if journal then
        Faced(journal)
        journal.unrealQuestLabel = Client.AddMapDrawerText(journal, "GameFontNormalLarge", "CENTER")
        Client.PlaceMapDrawerObject(journal.unrealQuestLabel, "CENTER", journal, "CENTER", 0, 0)
        Ornamented(panel, journal)
    end
    self.journal = journal
    self.rows = {}
    if not self.toggle or not list then
        return false
    end
    self:BuildFilters()
    Client.AddMobileMapBlocker(panel)
    Client.AddMobileMapBlocker(self.toggle)
    Client.HideObject(panel)
    self:Layout()
    return true
end

-- Sizes and places the drawer's fixed parts for the host's screen.
function MapDrawer:Layout()
    local spec, host = Spec(), self.host
    local width = math.min(math.max(Scaled(spec.WIDTH), Scaled(spec.MIN_WIDTH)),
        host.width * spec.MAX_SHARE)
    -- The stock map's canvas starts and ends inside its frame.
    local left = (host.leftInset or 0) + Scaled(spec.MARGIN)
    local top = host.headerHeight + Scaled(spec.TOP_GAP)
    if host.stock then
        left, top = left + spec.STOCK_X, top + spec.STOCK_Y
    end
    local height = host.height - top - (host.bottomInset or 0) - Scaled(spec.BOTTOM_GAP)
    local pad = Scaled(spec.PAD)
    self.width, self.left, self.top, self.height = width, left, top, height

    Client.PlaceMapDrawerObject(self.panel, "TOPLEFT", host.root, "TOPLEFT", left, -top)
    Client.SetObjectSize(self.panel, width, height)

    local footer = Scaled(spec.FOOTER_HEIGHT)
    if self.journal then
        Client.PlaceMapDrawerObject(self.journal, "BOTTOM", self.panel, "BOTTOM", 0, pad)
        Client.SetObjectSize(self.journal, width * spec.BUTTON_SHARE, footer)
    end
    local listTop = pad + Scaled(spec.TOGGLE_HEIGHT) + Scaled(spec.TAB_GAP)
    self.listHeight = height - listTop - footer - 2 * pad
    self.listWidth = width - 2 * pad
    Client.PlaceMapDrawerObject(self.list, "TOPLEFT", self.panel, "TOPLEFT", pad, -listTop)
    Client.SetObjectSize(self.list, self.listWidth, self.listHeight)
    Client.PlaceMapDrawerObject(self.empty, "TOP", self.list, "TOP", 0, -Scaled(spec.ROW_HEIGHT) / 2)
    Client.SetMapDrawerText(self.empty, nil, Color("muted"), self.listWidth - 2 * pad, true)
    self:PlaceToggle()
    self.filterSignature = nil
    self:LayoutFilters()
end

-- Collapsed: a compact button; expanded: the drawer's full-width header.
function MapDrawer:PlaceToggle()
    local spec = Spec()
    local toggle = self.toggle
    local pad = Scaled(spec.PAD)
    if self.expanded then
        Client.PlaceMapDrawerObject(toggle, "TOPLEFT", self.panel, "TOPLEFT", pad, -pad)
        Client.SetObjectSize(toggle, self.width - 2 * pad, Scaled(spec.TOGGLE_HEIGHT))
    else
        Client.PlaceMapDrawerObject(toggle, "TOPLEFT", self.host.root, "TOPLEFT", self.left, -self.top)
        local labelWidth = Client.GetMapDrawerTextWidth(toggle.unrealQuestLabel)
        local width = Scaled(spec.ICON) + labelWidth
            + Scaled(spec.CHEVRON) + Scaled(spec.PAD) * 4 + Scaled(16)
        Client.SetObjectSize(toggle, math.max(width, Scaled(220)), Scaled(spec.TOGGLE_HEIGHT))
    end
    -- Inside the open drawer the header drops its own frame for the divider.
    ShowSlices(toggle.unrealQuestSlices, not self.expanded)
    ShowIf(toggle.unrealQuestDivider, self.expanded)
    -- The dropdown chevron points up while the drawer is open (a turned
    -- arrow is its own file).
    Client.SetMobileTrackerArtFile(toggle.unrealQuestChevron, self.expanded and "Arrow_Up" or "Arrow_Down")
end

-- On the stock map, a notice under the side panel's + / - recommending
-- unrealMap (user request 2026-11-30). Laid out again while its texts settle
-- (their heights may come a frame late).
function MapDrawer:LayoutNotice()
    if not self.host.stock then
        return
    end
    local anchor, width, offset = Client.GetStockMobileMapPanelSpace()
    if not anchor or Setting("mapNoticeUnrealMapDismissed") then
        Client.HideObject(self.notice)
        return
    end
    local spec = Spec()
    local notice = self.notice
    if not notice then
        notice = Button(NAME .. "Notice", self.host.root, self.host.level + 1, nil)
        if not notice then
            return
        end
        Framed(notice, spec.PANEL_EDGE)
        notice.unrealQuestTitle = Client.AddMapDrawerText(notice, "GameFontNormalLarge", "LEFT")
        notice.unrealQuestText = Client.AddMapDrawerText(notice, "GameFontNormalLarge", "LEFT")
        -- The red close X over the top-right corner: never shown again (user
        -- request 2026-11-30).
        local close = Button(NAME .. "NoticeClose", notice, self.host.level + 3, function()
            MapDrawer:DismissNotice()
        end)
        if close then
            local aspect = Client.AddMapDrawerCloseFace(close) or 1
            Client.SetObjectSize(close, Scaled(spec.CARD_CLOSE), Scaled(spec.CARD_CLOSE) * aspect)
            Client.PlaceMapDrawerObject(close, "CENTER", notice, "TOPRIGHT", 0, 0)
        end
        notice.unrealQuestClose = close
        self.notice = notice
    end
    local pad = Scaled(spec.CARD_PAD)
    local inner = width - 2 * pad
    local title, text = notice.unrealQuestTitle, notice.unrealQuestText
    local titleHeight = math.max(Client.SetMapDrawerText(title, UQ.L("MAP_NOTICE_UNREALMAP_TITLE"),
        Color("warning"), inner - Scaled(spec.CARD_CLOSE) / 2, true),
        Client.GetMapDrawerTextHeight(title))
    local textHeight = math.max(Client.SetMapDrawerText(text, UQ.L("MAP_NOTICE_UNREALMAP_TEXT"),
        Color("text"), inner, true), Client.GetMapDrawerTextHeight(text))
    local gap = Scaled(spec.NOTICE_TEXT_GAP)
    Client.PlaceMapDrawerObject(title, "TOPLEFT", notice, "TOPLEFT", pad, -pad)
    Client.PlaceMapDrawerObject(text, "TOPLEFT", notice, "TOPLEFT", pad, -(pad + titleHeight + gap))
    Client.PlaceMapDrawerObject(notice, "TOPLEFT", anchor, "BOTTOMLEFT", 0,
        -(offset + Scaled(spec.NOTICE_GAP)))
    Client.SetObjectSize(notice, width, 2 * pad + titleHeight + gap + textHeight)
    Client.ShowObject(notice)
end

function MapDrawer:DismissNotice()
    local config = UQ:GetModule("Config")
    if config then
        config:Set("mapNoticeUnrealMapDismissed", true)
    end
    Client.HideObject(self.notice)
end

-- Filters --------------------------------------------------------------------------

-- Without unrealMap there is no Layers button, so on the stock map a Filters
-- button on the Quests button's line, at the map area's right edge, opens the
-- tracker spyglass's map filters (NpcPins:GetMapLayerSpecs) as a touch list
-- under it, in balanced columns when they do not fit (user request
-- 2026-11-30). A row tap switches its filter and keeps the list open; a tap
-- beside it closes it.
function MapDrawer:BuildFilters()
    local host = self.host
    local npcPins = UQ:GetModule("NpcPins")
    if not host.stock or not npcPins or not npcPins.GetMapLayerSpecs then
        return
    end
    local spec = Spec()
    local button = Button(NAME .. "Filters", host.root, host.level + 2, function()
        MapDrawer:SetFiltersOpen(not MapDrawer.filtersOpen)
    end)
    if not button then
        return
    end
    Framed(button, spec.PANEL_EDGE)
    button.unrealQuestLabel = Client.AddMapDrawerText(button, "GameFontNormalLarge", "LEFT")
    Client.PlaceMapDrawerObject(button.unrealQuestLabel, "LEFT", button, "LEFT", Scaled(spec.PAD * 2), 0)
    local chevron = Client.CreateMobileTrackerArt(button, "OVERLAY", "Arrow_Down")
    if chevron then
        Client.SetObjectSize(chevron, Scaled(spec.CHEVRON), Scaled(spec.CHEVRON))
        Client.PlaceMapDrawerObject(chevron, "RIGHT", button, "RIGHT", -Scaled(spec.PAD + 4), 0)
    end
    button.unrealQuestChevron = chevron
    local menu = Button(NAME .. "FilterMenu", host.root, host.level + 3, nil)
    if menu then
        Framed(menu, spec.PANEL_EDGE)
        Client.HideObject(menu)
    end
    self.filters, self.filterMenu = button, menu
    self.filterSpecs = npcPins:GetMapLayerSpecs()
    self.filterRows = {}
end

function MapDrawer:GetFilterRow(index)
    local row = self.filterRows[index]
    if row then
        return row
    end
    local spec = Spec()
    row = Button(NAME .. "Filter" .. index, self.filterMenu, self.host.level + 4, function(button)
        MapDrawer:SwitchFilter(button.unrealQuestFilter)
    end)
    if not row then
        return nil
    end
    row.unrealQuestSlices = Sliced(row, spec.QUEST_FRAME)
    local filter = self.filterSpecs[index]
    local iconSize = Scaled(spec.FILTER_ICON)
    local icon = filter and filter.icon and Client.AddMapDrawerTexture(row, "ARTWORK", filter.icon)
    if icon then
        Client.SetObjectSize(icon, iconSize, iconSize)
        Client.PlaceMapDrawerObject(icon, "LEFT", row, "LEFT", Scaled(spec.PAD), 0)
    end
    row.unrealQuestIcon = icon
    row.unrealQuestLabel = Client.AddMapDrawerText(row, "GameFontNormal", "LEFT")
    Client.PlaceMapDrawerObject(row.unrealQuestLabel, "LEFT", row, "LEFT",
        Scaled(spec.PAD) * 2 + iconSize, 0)
    local check = Client.AddMapDrawerCheckbox(row, Scaled(spec.FILTER_CHECK))
    if check then
        Client.PlaceMapDrawerObject(check, "RIGHT", row, "RIGHT", -Scaled(spec.PAD), 0)
    end
    row.unrealQuestCheck = check
    self.filterRows[index] = row
    return row
end

local function FilterShown(filter)
    local ok, shown = pcall(filter.get)
    return ok and shown and true or false
end

-- Places the Filters button and, while open, its list. The list is laid out
-- again only when a filter, the host or the open state changed.
function MapDrawer:LayoutFilters()
    local button, menu = self.filters, self.filterMenu
    if not button then
        return
    end
    local spec, host = Spec(), self.host
    local pad = Scaled(spec.PAD)
    Client.SetMapDrawerText(button.unrealQuestLabel, UQ.L("MAP_DRAWER_FILTERS"), Color("gold"), nil, false)
    local width = Client.GetMapDrawerTextWidth(button.unrealQuestLabel) + Scaled(spec.CHEVRON) + pad * 5
    Client.PlaceMapDrawerObject(button, "TOPRIGHT", host.root, "TOPRIGHT",
        -((host.controlsInset or 0) + Scaled(spec.MARGIN)), -self.top)
    Client.SetObjectSize(button, math.max(width, Scaled(180)), Scaled(spec.TOGGLE_HEIGHT))
    Client.SetMobileTrackerArtFile(button.unrealQuestChevron, self.filtersOpen and "Arrow_Up" or "Arrow_Down")
    Client.ShowObject(button)
    if not menu then
        return
    end
    if not self.filtersOpen then
        Client.HideObject(menu)
        self.filterSignature = nil
        return
    end
    local filters = self.filterSpecs
    local count = table.getn(filters)
    local flags = {}
    local index = 1
    while index <= count do
        flags[index] = FilterShown(filters[index]) and "1" or "0"
        index = index + 1
    end
    local signature = table.concat(flags)
    if signature == self.filterSignature then
        return
    end
    self.filterSignature = signature
    local rowHeight, gap = Scaled(spec.FILTER_ROW), Scaled(spec.ROW_GAP)
    -- Rows per column: as many as fit from under the button to the canvas's
    -- bottom.
    local room = host.height - self.top - Scaled(spec.TOGGLE_HEIGHT) - Scaled(spec.TAB_GAP)
        - (host.bottomInset or 0) - Scaled(spec.BOTTOM_GAP) - 2 * pad
    local fit = math.max(1, math.floor((room + gap) / (rowHeight + gap)))
    local columns = math.max(1, math.ceil(count / fit))
    local perColumn = math.max(1, math.ceil(count / columns))
    local check = Scaled(spec.FILTER_CHECK)
    local columnWidth = Scaled(spec.FILTER_WIDTH)
    index = 1
    while index <= count do
        local row = self:GetFilterRow(index)
        if row then
            local filter = filters[index]
            local ok, label = pcall(filter.label)
            local shown = flags[index] == "1"
            row.unrealQuestFilter = index
            Client.SetMapDrawerText(row.unrealQuestLabel, ok and tostring(label or "") or "",
                Color(shown and "gold" or "text"), nil, false)
            Client.SetSettingsCheckbox(row.unrealQuestCheck, shown)
            columnWidth = math.max(columnWidth, Client.GetMapDrawerTextWidth(row.unrealQuestLabel)
                + Scaled(spec.FILTER_ICON) + check + pad * 5)
        end
        index = index + 1
    end
    index = 1
    while index <= count do
        local row = self.filterRows[index]
        if row then
            local column = math.floor((index - 1) / perColumn)
            local slot = index - 1 - column * perColumn
            Client.PlaceMapDrawerObject(row, "TOPLEFT", menu, "TOPLEFT",
                pad + column * (columnWidth + gap), -(pad + slot * (rowHeight + gap)))
            Client.SetObjectSize(row, columnWidth, rowHeight)
            Client.ShowObject(row)
        end
        index = index + 1
    end
    Client.PlaceMapDrawerObject(menu, "TOPRIGHT", button, "BOTTOMRIGHT", 0, -Scaled(spec.TAB_GAP))
    Client.SetObjectSize(menu, 2 * pad + columns * columnWidth + (columns - 1) * gap,
        2 * pad + perColumn * rowHeight + (perColumn - 1) * gap)
    Client.ShowObject(menu)
end

function MapDrawer:SetFiltersOpen(open)
    if not self.filters then
        return
    end
    self.filtersOpen = open and true or false
    if self.filtersOpen then
        self:CloseCard()
    end
    self.filterSignature = nil
    self:LayoutFilters()
end

function MapDrawer:SwitchFilter(index)
    local filter = self.filterSpecs and self.filterSpecs[index]
    if not filter then
        return
    end
    pcall(filter.set, not FilterShown(filter))
    self:LayoutFilters()
end

-- Rows ---------------------------------------------------------------------------

local function FadeRow(row, percent)
    Client.SetMobileTrackerSlicesOpacity(row.unrealQuestSlices, percent)
    Client.SetMobileTrackerSlicesOpacity(row.unrealQuestGlow, percent)
end

-- The mobile tracker's background opacity (trackerMobileOpacity) on the
-- drawer: its panel, header button and quest cards.
function MapDrawer:ApplyBackgroundOpacity(percent)
    percent = percent or Setting("trackerMobileOpacity") or 100
    if self.panel then
        Client.SetMobileTrackerSlicesOpacity(self.panel.unrealQuestSlices, percent)
    end
    if self.toggle then
        Client.SetMobileTrackerSlicesOpacity(self.toggle.unrealQuestSlices, percent)
    end
    local index, row
    for index, row in pairs(self.rows or {}) do
        FadeRow(row, percent)
    end
end

function MapDrawer:GetRow(index)
    local row = self.rows[index]
    if row then
        return row
    end
    local spec = Spec()
    local level = self.host.level
    row = Button(NAME .. "Row" .. index, self.list, level + 2, function(button)
        MapDrawer:ToggleSelected(button.unrealQuestSubject)
    end)
    if not row then
        return nil
    end
    -- Laid out as the mobile tracker's quest cards (user request
    -- 2026-11-29): pandaQuest's PQ_Mobile_Quest_Frame card with "[level]
    -- title" and a chevron. The followed quest wears its PQ_Mobile_Highlight
    -- (gold bar on the left) instead, its title gold. An open row (the
    -- followed or the selected one) turns its chevron down over its
    -- objectives.
    row.unrealQuestSlices = Sliced(row, spec.QUEST_FRAME)
    row.unrealQuestGlow = Sliced(row, spec.HIGHLIGHT)
    row.unrealQuestTitle = Client.AddMapDrawerText(row, "GameFontNormal", "LEFT")
    Client.PlaceMapDrawerObject(row.unrealQuestTitle, "LEFT", row, "TOPLEFT",
        Scaled(spec.TITLE_X), -Scaled(spec.ROW_HEIGHT) / 2)
    -- The quest's map marker number before its title, on the title's middle
    -- (the title is fitted to one line): the same badge the map draws, in
    -- place of the coloured map point (user request 2026-12-07).
    local badge = Client.AddMapDrawerQuestNumber(row, Scaled(spec.QUEST_NUMBER))
    if badge then
        Client.PlaceMapDrawerObject(badge.circle, "CENTER", row.unrealQuestTitle, "LEFT",
            Scaled(spec.QUEST_NUMBER_X - spec.TITLE_X), 0)
    end
    row.unrealQuestNumber = badge
    local chevron = Client.CreateMobileTrackerArt(row, "OVERLAY", "Arrow_Right")
    if chevron then
        Client.SetObjectSize(chevron, Scaled(spec.CHEVRON), Scaled(spec.CHEVRON))
        Client.PlaceMapDrawerObject(chevron, "RIGHT", row, "TOPRIGHT", -Scaled(spec.PAD),
            -Scaled(spec.ROW_HEIGHT) / 2)
    end
    row.unrealQuestChevron = chevron
    row.unrealQuestObjectives = {}
    self.rows[index] = row
    return row
end

function MapDrawer:GetObjectiveLine(row, index)
    local line = row.unrealQuestObjectives[index]
    if line then
        return line
    end
    line = {}
    line.text = Client.AddMapDrawerText(row, "GameFontHighlight", "LEFT")
    row.unrealQuestObjectives[index] = line
    return line
end

local function HideObjectiveLines(row, from)
    local index = from
    while row.unrealQuestObjectives[index] do
        local line = row.unrealQuestObjectives[index]
        Client.HideObject(line.text)
        line.measureKey = nil
        index = index + 1
    end
end

-- The lines shown under an open quest: its objectives, or one "Ready to
-- turn in" line, each with the tracker's ring (open) or check (done).
local function ObjectiveEntries(quest)
    local entries = {}
    if quest.isComplete == 1 then
        table.insert(entries, { text = UQ.L("MOBILE_TRACKER_TURN_IN"), done = true })
        return entries
    end
    local objectives = quest.objectives or {}
    local index = 1
    while objectives[index] and table.getn(entries) < MAX_OBJECTIVES do
        local objective = objectives[index]
        if type(objective.text) == "string" and objective.text ~= "" then
            table.insert(entries, { text = objective.text, done = objective.finished and true or false })
        end
        index = index + 1
    end
    return entries
end

-- A string's one-line width is read with its label this wide open:
-- GetStringWidth clamps to SetWidth
-- (widgets.fontstring_stringwidth_clamped_by_setwidth).
local OPEN_WIDTH = 4000

-- The height `value` takes wrapped at `width` in `measurer`'s font: the larger
-- of the client's own reading (Region:GetHeight, as the mobile tracker's
-- rows) and a line count from its one-line width over FIT_SHARE (mobile draws
-- wider than GetStringWidth reports). Returns the height and one line's.
function MapDrawer:TextHeight(measurer, value, width)
    if not measurer or type(value) ~= "string" or width <= 0 then
        return 0, 0
    end
    local hidden = Color("measure")
    local lineHeight = Client.SetMapDrawerText(measurer, "Ag", hidden, OPEN_WIDTH, false)
    Client.SetMapDrawerText(measurer, value, hidden, OPEN_WIDTH, false)
    local oneLine = Client.GetMapDrawerTextWidth(measurer)
    local height = Client.SetMapDrawerText(measurer, value, hidden, width, true)
    local lines = math.ceil(oneLine / Client.MOBILE_TRACKER.FIT_SHARE / width)
    if lines < 1 then
        lines = 1
    end
    return math.ceil(math.max(height, lines * lineHeight)), lineHeight
end

-- The widths a row's title and objective lines are laid out in.
function MapDrawer:RowWidths()
    local spec = Spec()
    local rowWidth = self.listWidth - Scaled(spec.SCROLLBAR) * 2
    local titleWidth = rowWidth - Scaled(spec.TITLE_X) - Scaled(spec.CHEVRON) - Scaled(spec.PAD) * 2
    local lineWidth = rowWidth - Scaled(spec.OBJECTIVE_X) - Scaled(spec.PAD)
    return rowWidth, titleWidth, lineWidth
end

-- Fits each entry's title and measures it and its open objectives, so no
-- slot is shorter than its text: a wrapped objective ran into the next
-- line (user report 2026-11-29). Objectives wrap instead of being cut, as
-- the mobile tracker's.
function MapDrawer:MeasureEntries(entries)
    local spec = Spec()
    local _, titleWidth, lineWidth = self:RowWidths()
    local pad = Scaled(spec.TEXT_PAD)
    local trackerFrame = UQ:GetModule("TrackerFrame")
    local titleProxy = { unrealQuestLabel = self.measureTitle }
    -- Titles are fitted to one line, so their slot is one line tall.
    local titleLine = 0
    if self.measureTitle then
        titleLine = Client.SetMapDrawerText(self.measureTitle, "Ag", Color("measure"), OPEN_WIDTH, false)
    end
    local index = 1
    while entries[index] do
        local entry = entries[index]
        local title = entry.label
        entry.titleKey = tostring(entry.label) .. "|" .. tostring(math.floor(titleWidth))
        local share = self.titleShares[entry.titleKey] or 1
        if trackerFrame and trackerFrame.FitQuest and self.measureTitle then
            title = trackerFrame.FitQuest(title, titleWidth * share, 9, titleProxy)
        end
        entry.title = title
        entry.titleLine = titleLine
        entry.titleHeight = math.max(Scaled(entry.header and spec.HEADER_HEIGHT or spec.ROW_HEIGHT),
            titleLine + pad)
        local objectiveIndex = 1
        while entry.objectives[objectiveIndex] do
            local objective = entry.objectives[objectiveIndex]
            local textHeight, lineHeight = self:TextHeight(self.measureLine, objective.text, lineWidth)
            -- Once drawn, the line's own settled height wins over the
            -- estimate, whose FIT_SHARE margin took a near-full line for two
            -- and left a one-line objective a two-line slot (user report
            -- 2026-11-29). SettleHeights reads it a pass after drawing.
            objective.measureKey = objective.text .. "|" .. tostring(math.floor(lineWidth))
            local settled = self.settledHeights[objective.measureKey]
            if settled then
                textHeight = settled
            end
            objective.textHeight, objective.lineHeight = textHeight, lineHeight
            objective.height = math.max(Scaled(spec.OBJECTIVE_HEIGHT), textHeight + pad)
            objectiveIndex = objectiveIndex + 1
        end
        index = index + 1
    end
end

-- Most heights remembered before the table starts over (texts change as
-- counters move, and every value is cheap to read again).
local MAX_SETTLED = 200

-- Each step a title that drew on two lines is fitted narrower by, and the
-- narrowest share (the old fixed margin's, with room to spare).
local TITLE_SHARE_STEP = 0.04
local TITLE_SHARE_MIN = 0.75

-- A shown row's title that drew taller than one line (mobile draws wider than
-- GetStringWidth reports) is fitted a step narrower next pass. True when a
-- share changed.
function MapDrawer:SettleTitle(row)
    local key = row.unrealQuestTitleKey
    local line = row.unrealQuestTitleLine or 0
    if not key or line <= 0 then
        return false
    end
    local height = Client.GetMapDrawerTextHeight(row.unrealQuestTitle)
    if height <= line * 1.5 then
        return false
    end
    local share = (self.titleShares[key] or 1) - TITLE_SHARE_STEP
    if share < TITLE_SHARE_MIN then
        return false
    end
    if self.titleShareCount >= MAX_SETTLED then
        self.titleShares, self.titleShareCount = {}, 0
    end
    if self.titleShares[key] == nil then
        self.titleShareCount = self.titleShareCount + 1
    end
    self.titleShares[key] = share
    -- Read once per draw: the next layout sets it again.
    row.unrealQuestTitleKey = nil
    return true
end

-- Reads the height each shown objective line actually drew at (the client's
-- Region:GetHeight, which may settle a frame after SetText, as the HUD
-- panel's rows: widgets.fontstring_stringwidth_clamped_by_setwidth) and
-- remembers it for its text and width. True when one changed, so the list
-- is laid out again with it.
function MapDrawer:SettleHeights()
    local changed = false
    local rowIndex = 1
    while self.rows[rowIndex] do
        if self:SettleTitle(self.rows[rowIndex]) then
            changed = true
        end
        local lines = self.rows[rowIndex].unrealQuestObjectives or {}
        local lineIndex = 1
        while lines[lineIndex] do
            local line = lines[lineIndex]
            local key = line.measureKey
            if key then
                local height = Client.GetMapDrawerTextHeight(line.text)
                if height > 0 then
                    height = math.ceil(height)
                    if self.settledHeights[key] ~= height then
                        if self.settledCount >= MAX_SETTLED then
                            self.settledHeights, self.settledCount = {}, 0
                        end
                        if self.settledHeights[key] == nil then
                            self.settledCount = self.settledCount + 1
                        end
                        self.settledHeights[key] = height
                        changed = true
                    end
                end
            end
            lineIndex = lineIndex + 1
        end
        rowIndex = rowIndex + 1
    end
    return changed
end

local function RowHeight(entry)
    local spec = Spec()
    local height = entry.titleHeight or Scaled(spec.ROW_HEIGHT)
    if entry.open then
        local index = 1
        while entry.objectives[index] do
            height = height + (entry.objectives[index].height or Scaled(spec.OBJECTIVE_HEIGHT))
            index = index + 1
        end
        height = height + Scaled(spec.PAD) / 2
    end
    return height
end

-- Fills and places row `index` at `top` (list units, downward).
function MapDrawer:DrawRow(index, entry, top)
    local spec = Spec()
    local row = self:GetRow(index)
    if not row then
        return 0
    end
    local quest = entry.quest
    local open = entry.open
    local followed = entry.followed
    local height = RowHeight(entry)
    local rowWidth, titleWidth, lineWidth = self:RowWidths()
    -- MeasureEntries sized the slots; without it, one line each.
    local titleHeight = entry.titleHeight or Scaled(spec.ROW_HEIGHT)
    row.unrealQuestSubject = quest
    Client.PlaceMapDrawerObject(row, "TOPLEFT", self.list, "TOPLEFT", 0, -top)
    Client.SetObjectSize(row, rowWidth, height)
    if entry.header then
        -- A quest-log header over its quests: no card, no point, no chevron;
        -- a tap does nothing (no subject).
        ShowSlices(row.unrealQuestSlices, false)
        ShowSlices(row.unrealQuestGlow, false)
        Client.HideObject(row.unrealQuestChevron)
        Client.SetMapDrawerQuestNumber(row.unrealQuestNumber, nil)
        Client.PlaceMapDrawerObject(row.unrealQuestTitle, "LEFT", row, "TOPLEFT",
            Scaled(spec.HEADER_X), -titleHeight / 2)
        Client.SetMapDrawerText(row.unrealQuestTitle, entry.title or entry.label, Color("gold"),
            titleWidth, true)
        Client.ShowObject(row.unrealQuestTitle)
        row.unrealQuestTitleKey = entry.titleKey
        row.unrealQuestTitleLine = entry.titleLine
        HideObjectiveLines(row, 1)
        Client.ShowObject(row)
        return height
    end
    ShowSlices(row.unrealQuestSlices, not followed)
    ShowSlices(row.unrealQuestGlow, followed)
    Client.SetMobileTrackerArtFile(row.unrealQuestChevron, open and "Arrow_Down" or "Arrow_Right")
    Client.PlaceMapDrawerObject(row.unrealQuestChevron, "RIGHT", row, "TOPRIGHT", -Scaled(spec.PAD),
        -titleHeight / 2)
    Client.ShowObject(row.unrealQuestChevron)

    Client.PlaceMapDrawerObject(row.unrealQuestTitle, "LEFT", row, "TOPLEFT",
        Scaled(spec.TITLE_X), -titleHeight / 2)
    -- The followed quest's title wears its level-difficulty colour, as the
    -- mobile tracker's title (user request 2026-11-30); gold when the quest
    -- has no level.
    local titleColor = Color(followed and "gold" or "text")
    if followed and quest and type(quest.level) == "number" then
        local red, green, blue = Client.GetQuestLevelColor(quest.level)
        titleColor = { red, green, blue }
    end
    Client.SetMapDrawerText(row.unrealQuestTitle, entry.title or entry.label,
        titleColor, titleWidth, true)
    Client.ShowObject(row.unrealQuestTitle)
    -- Wraps on purpose: a title drawn wider than measured shows as a second
    -- line, which SettleTitle reads to fit it narrower.
    row.unrealQuestTitleKey = entry.titleKey
    row.unrealQuestTitleLine = entry.titleLine
    -- Its map marker number (the quest's place in the whole log), in the
    -- marker's states: active when followed, emerald when complete.
    Client.SetMapDrawerQuestNumber(row.unrealQuestNumber, quest and entry.number or nil,
        followed, quest and quest.isComplete == 1)

    local used = 0
    if open then
        local lineTop = titleHeight
        local lineLeft = Scaled(spec.OBJECTIVE_X)
        local objectiveIndex = 1
        while entry.objectives[objectiveIndex] do
            local objective = entry.objectives[objectiveIndex]
            local line = self:GetObjectiveLine(row, objectiveIndex)
            local slot = objective.height or Scaled(spec.OBJECTIVE_HEIGHT)
            local middle = -(lineTop + slot / 2)
            Client.PlaceMapDrawerObject(line.text, "LEFT", row, "TOPLEFT", lineLeft, middle)
            Client.SetMapDrawerText(line.text, objective.text, Color(objective.done and "done" or "text"),
                lineWidth, true)
            Client.ShowObject(line.text)
            line.measureKey = objective.measureKey
            -- No ring or check before the line: its colour tells done from
            -- open (user request 2026-11-29).
            lineTop = lineTop + slot
            used = objectiveIndex
            objectiveIndex = objectiveIndex + 1
        end
    end
    HideObjectiveLines(row, used + 1)
    Client.ShowObject(row)
    return height
end

-- The list --------------------------------------------------------------------------

-- The quests the drawer lists, with what each row draws. The map numbers a
-- quest by its place in the log, before any filter, so the badge here is the
-- number on its map marker. The followed quest leads; finished quests close.
-- Only the quests of the zone the map shows are listed; without a zone test
-- (no zone read) the whole log is. On a continent view the quests are grouped
-- under their quest-log headers (user request 2026-11-30): one header entry
-- per group, the followed quest's group first, the others in log order, each
-- ordered as the whole list is otherwise. Returns the entries, the zone's
-- name, whether a zone test applied and the number of quests listed.
function MapDrawer:BuildEntries()
    local state = UQ:GetModule("QuestState")
    local quests = state and state:GetOrderedQuests() or {}
    local test, zoneName, grouped = nil, nil, nil
    local trackerFrame = UQ:GetModule("TrackerFrame")
    if trackerFrame and trackerFrame.GetZoneQuestTest then
        test, zoneName, grouped = trackerFrame:GetZoneQuestTest()
    end
    -- A row tap opens its quest's zone only on a continent view.
    self.grouped = grouped and true or false
    if not grouped then
        local entries = self:OrderedEntries(quests, test)
        return entries, zoneName, test ~= nil, table.getn(entries)
    end
    -- One bucket per header, by NameKey; no header is the "Other" bucket.
    local groups, byKey, followedGroup = {}, {}, nil
    local index = 1
    while quests[index] do
        local quest = quests[index]
        if test(quest) then
            local zone = type(quest.zone) == "string" and quest.zone or ""
            local key = zone ~= "" and UQ.NameKey(zone) or ""
            local group = byKey[key]
            if not group then
                group = { zone = zone, quests = {}, numbers = {} }
                byKey[key] = group
                table.insert(groups, group)
            end
            table.insert(group.quests, quest)
            table.insert(group.numbers, index)
            if not followedGroup and IsFollowed(quest) then
                followedGroup = group
            end
        end
        index = index + 1
    end
    local entries, count = {}, 0
    local function AddGroup(group)
        local label = group.zone ~= "" and string.upper(group.zone) or UQ.L("MOBILE_JOURNAL_OTHER")
        table.insert(entries, { header = true, label = label, objectives = {} })
        local rows = self:OrderedEntries(group.quests, nil, group.numbers)
        local rowIndex = 1
        while rows[rowIndex] do
            table.insert(entries, rows[rowIndex])
            count = count + 1
            rowIndex = rowIndex + 1
        end
    end
    if followedGroup then
        AddGroup(followedGroup)
    end
    index = 1
    while groups[index] do
        if groups[index] ~= followedGroup then
            AddGroup(groups[index])
        end
        index = index + 1
    end
    return entries, zoneName, true, count
end

-- `quests` passing `test` (nil: all) as rows: the followed quest leads,
-- finished quests close. `numbers[i]` is quests[i]'s place in the whole log
-- (nil: its index here).
function MapDrawer:OrderedEntries(quests, test, numbers)
    local first, middle, last = {}, {}, {}
    local index = 1
    while quests[index] do
        local quest = quests[index]
        if not test or test(quest) then
            local level = type(quest.level) == "number"
                and UQ.FormatQuestLevel(quest.level, quest) or nil
            local entry = {
                quest = quest,
                number = numbers and numbers[index] or index,
                followed = IsFollowed(quest),
                selected = quest.titleKey == self.selectedKey,
                label = (level and ("[" .. tostring(level) .. "] ") or "") .. QuestTitle(quest),
            }
            -- The followed quest always shows its objectives, as the tracker.
            entry.open = entry.selected or entry.followed
            entry.objectives = entry.open and ObjectiveEntries(quest) or {}
            if entry.followed then
                table.insert(first, entry)
            elseif quest.isComplete == 1 then
                table.insert(last, entry)
            else
                table.insert(middle, entry)
            end
        end
        index = index + 1
    end
    local entries = first
    index = 1
    while middle[index] do
        table.insert(entries, middle[index])
        index = index + 1
    end
    index = 1
    while last[index] do
        table.insert(entries, last[index])
        index = index + 1
    end
    return entries
end

local function Signature(entries, extra)
    local parts = { extra }
    local index = 1
    while entries[index] do
        local entry = entries[index]
        table.insert(parts, tostring(entry.number) .. ":" .. entry.label .. ":"
            .. tostring(entry.followed) .. ":" .. tostring(entry.selected) .. ":"
            .. tostring(entry.quest and entry.quest.isComplete))
        local objectiveIndex = 1
        while entry.objectives[objectiveIndex] do
            local objective = entry.objectives[objectiveIndex]
            table.insert(parts, objective.text .. tostring(objective.done))
            objectiveIndex = objectiveIndex + 1
        end
        index = index + 1
    end
    return table.concat(parts, "|")
end

-- The last first-row index that still fills the list.
function MapDrawer:MaxScroll(entries)
    local total = table.getn(entries)
    local used = 0
    local index = total
    local gap = Scaled(Spec().ROW_GAP)
    while index >= 1 do
        used = used + RowHeight(entries[index]) + gap
        if used > self.listHeight then
            return math.min(index + 1, total)
        end
        index = index - 1
    end
    return 1
end

function MapDrawer:DrawList(entries, filtered)
    local spec = Spec()
    local total = table.getn(entries)
    self:MeasureEntries(entries)
    local maxScroll = self:MaxScroll(entries)
    if self.scroll > maxScroll then
        self.scroll = maxScroll
    end
    if self.scroll < 1 then
        self.scroll = 1
    end
    local gap = Scaled(spec.ROW_GAP)
    local top = 0
    local drawn = 0
    local index = self.scroll
    while entries[index] do
        local height = RowHeight(entries[index])
        if top > 0 and top + height > self.listHeight then
            break
        end
        drawn = drawn + 1
        self:DrawRow(drawn, entries[index], top)
        top = top + height + gap
        index = index + 1
    end
    self.lastVisible = self.scroll + drawn - 1
    local hide = drawn + 1
    while self.rows[hide] do
        Client.HideObject(self.rows[hide])
        self.rows[hide].unrealQuestTitleKey = nil
        hide = hide + 1
    end

    if total == 0 then
        local message = filtered and UQ.L("MAP_DRAWER_EMPTY_ZONE") or UQ.L("MAP_DRAWER_EMPTY")
        Client.SetMapDrawerText(self.empty, message, Color("muted"),
            self.listWidth - Scaled(spec.PAD) * 2, true)
        Client.ShowObject(self.empty)
    else
        Client.HideObject(self.empty)
    end

    -- A thin bar on the right edge says there is more above or below.
    if maxScroll > 1 then
        local track = Scaled(spec.SCROLLBAR)
        Client.PlaceMapDrawerObject(self.scrollTrack, "TOPRIGHT", self.list, "TOPRIGHT", 0, 0)
        Client.SetObjectSize(self.scrollTrack, track, self.listHeight)
        local shown = drawn / total
        local thumb = math.max(self.listHeight * shown, Scaled(30))
        local offset = (self.listHeight - thumb) * (self.scroll - 1) / (maxScroll - 1)
        Client.PlaceMapDrawerObject(self.scrollThumb, "TOPRIGHT", self.list, "TOPRIGHT", 0, -offset)
        Client.SetObjectSize(self.scrollThumb, track, thumb)
        Client.ShowObject(self.scrollTrack)
        Client.ShowObject(self.scrollThumb)
    else
        Client.HideObject(self.scrollTrack)
        Client.HideObject(self.scrollThumb)
    end
    self.maxScroll = maxScroll
end

-- The stock map is laid out by the client, possibly after its first frames:
-- the drawer follows its measured area. The design scale stays the one it was
-- built at.
function MapDrawer:SyncHost()
    if not self.host.stock then
        return
    end
    local host = Client.GetMobileMapHost()
    if not host or not host.stock then
        return
    end
    local function Moved(key)
        return math.abs(host[key] - self.host[key]) > 1
    end
    if Moved("width") or Moved("height") or Moved("headerHeight") or Moved("controlsInset")
        or Moved("leftInset") or Moved("bottomInset") then
        self.host = host
        self.signature = nil
        self:Layout()
        self:PlaceCard()
    end
end

function MapDrawer:Refresh(force)
    if not self.built then
        return
    end
    self:SyncHost()
    self:LayoutNotice()
    self.refreshedAt = Client.Now() or 0
    local entries, zoneName, filtered, count = self:BuildEntries()
    self:SyncSelection(entries)
    -- Another zone on the map starts its list from the top.
    if zoneName ~= self.zoneName then
        self.zoneName = zoneName
        self.scroll = 1
    end
    local signature = Signature(entries, table.concat({ tostring(self.expanded),
        tostring(self.scroll), tostring(zoneName), tostring(Setting("mapQuestMarkers")),
        -- A level up recolours the followed title.
        tostring(Client.GetPlayerLevel()) }, ":"))
    -- A line that drew at another height than its slot lays the list out
    -- again.
    if self.expanded and self:SettleHeights() then
        force = true
    end
    if not force and signature == self.signature then
        return
    end
    self.signature = signature
    self:ApplyBackgroundOpacity()
    -- Header rows are not quests.
    self.count = count

    Client.SetMapDrawerText(self.toggle.unrealQuestLabel, UQ.L("MAP_DRAWER_QUESTS", self.count),
        Color("gold"), nil, false)
    self:PlaceToggle()
    if not self.expanded then
        Client.HideObject(self.panel)
        Client.ShowObject(self.toggle)
        return
    end
    Client.ShowObject(self.panel)
    Client.ShowObject(self.toggle)
    if self.journal then
        Client.SetMapDrawerText(self.journal.unrealQuestLabel, UQ.L("MAP_DRAWER_JOURNAL"),
            Color("action"), nil, false)
    end
    self:DrawList(entries, filtered)
    -- Again: the draw creates the rows it needs.
    self:ApplyBackgroundOpacity()
end

-- Selection -----------------------------------------------------------------------

function MapDrawer:GetSelectedQuest()
    local state = UQ:GetModule("QuestState")
    if not self.selectedKey or not state then
        return nil
    end
    return state:GetQuest(self.selectedKey)
end

-- Lights `quest`'s markers on the map (nil: none). The model rebuilds quest
-- tables, so the light follows the current one.
function MapDrawer:ApplyHighlight(quest)
    self.highlighted = quest
    local pins = Pins()
    if pins and pins.SetExternalQuestHover then
        pins:SetExternalQuestHover(quest)
    end
end

function MapDrawer:Select(quest, from)
    if not quest or not quest.titleKey then
        return
    end
    self.selectedKey, self.selectedFrom = quest.titleKey, from or "drawer"
    self:ApplyHighlight(quest)
    self.signature = nil
end

function MapDrawer:ClearSelection()
    if not self.selectedKey and not self.highlighted then
        return
    end
    self.selectedKey, self.selectedFrom = nil, nil
    self:ApplyHighlight(nil)
    self.signature = nil
end

-- A row tap follows its quest (user request 2026-11-29), as the desktop
-- tracker click, and lights its markers; the followed row leads the list, so
-- the list returns to the top. A tap on the lit row turns the light off and
-- never unfollows, so a stray tap cannot drop the followed quest. On a
-- continent view the tap also opens the zone holding the quest's current work
-- (user request 2026-11-30, QuestClicks:ShowQuestZone); a zone view never
-- moves the map (user report 2026-11-29).
function MapDrawer:ToggleSelected(quest)
    if not quest then
        return
    end
    if quest.titleKey == self.selectedKey then
        self:ClearSelection()
    else
        local clicks = UQ:GetModule("QuestClicks")
        if not IsFollowed(quest) then
            if clicks then
                clicks:Select(quest, "mapDrawer")
            end
            self.scroll = 1
        end
        self:Select(quest, "drawer")
        if self.grouped and clicks and clicks.ShowQuestZone then
            clicks:ShowQuestZone(quest)
        end
    end
    self:Refresh()
end

-- A quest that left the log drops the selection; a rebuilt table keeps it.
function MapDrawer:SyncSelection()
    if not self.selectedKey then
        return
    end
    local quest = self:GetSelectedQuest()
    if not quest then
        self:CloseCard()
        self:ClearSelection()
        return
    end
    if quest ~= self.highlighted then
        self:ApplyHighlight(quest)
    end
end

-- Actions --------------------------------------------------------------------------

function MapDrawer:SetExpanded(expanded, reason)
    if not expanded then
        self:NoteFold(reason or "toggle")
    end
    self.expanded = expanded and true or false
    self.signature = nil
    self:Refresh()
    -- The card's free width changed with the drawer.
    if self.cardShown and self.cardLines then
        self:ShowCard(self.cardLines, self.cardQuest)
    end
end

function MapDrawer:OpenJournal(quest)
    -- The fullscreen journal sits on the game UI the map hides: the map
    -- closes first.
    local journal = UQ:GetModule("MobileJournal")
    if journal and journal:IsEnabled() then
        Client.CloseMobileWorldMap()
        if journal:Open(quest, "mapDrawer") then
            return
        end
    end
    Client.OpenQuestLogEntry(quest and quest.index)
end

-- The card -------------------------------------------------------------------------

function MapDrawer:BuildCard()
    if self.card then
        return self.card
    end
    local spec = Spec()
    local level = self.host.level
    local card = Button(NAME .. "Card", self.host.root, level + 3, nil)
    if not card then
        return nil
    end
    Framed(card, spec.PANEL_EDGE)
    local close = Button(NAME .. "CardClose", card, level + 4, function()
        MapDrawer:CloseCard()
    end)
    if close then
        -- The support atlas's red close X (user request 2026-11-29), at the
        -- cell's own aspect.
        local aspect = Client.AddMapDrawerCloseFace(close) or 1
        Client.SetObjectSize(close, Scaled(spec.CARD_CLOSE), Scaled(spec.CARD_CLOSE) * aspect)
        Client.PlaceMapDrawerObject(close, "TOPRIGHT", card, "TOPRIGHT", -Scaled(spec.PAD) / 2,
            -Scaled(spec.PAD) / 2)
    end
    card.unrealQuestClose = close
    card.unrealQuestTitle = Client.AddMapDrawerText(card, "GameFontNormalLarge", "LEFT")
    card.unrealQuestLines = {}
    card.unrealQuestActions = {}
    local actionIndex = 1
    while actionIndex <= 2 do
        local action = Button(NAME .. "CardAction" .. actionIndex, card, level + 4, function(button)
            MapDrawer:RunCardAction(button.unrealQuestAction)
        end)
        if action then
            Faced(action)
            action.unrealQuestLabel = Client.AddMapDrawerText(action, "GameFontNormal", "CENTER")
            Client.PlaceMapDrawerObject(action.unrealQuestLabel, "CENTER", action, "CENTER", 0, 0)
        end
        card.unrealQuestActions[actionIndex] = action
        actionIndex = actionIndex + 1
    end
    -- Shown beside a lone Open Journal, as on the HUD tracker (user request
    -- 2026-11-30).
    if card.unrealQuestActions[1] then
        card.unrealQuestOrnaments = Ornamented(card, card.unrealQuestActions[1])
    end
    Client.AddMobileMapBlocker(card)
    Client.HideObject(card)
    self.card = card
    return card
end

function MapDrawer:GetCardLine(index)
    local lines = self.card.unrealQuestLines
    if lines[index] then
        return lines[index]
    end
    -- A label/value pair reads "Level: 20": the label is never given a width
    -- (GetStringWidth is clamped by one, widgets.fontstring_stringwidth_
    -- clamped_by_setwidth), so it auto-sizes and the value anchors to its end.
    local line = {
        left = Client.AddMapDrawerText(self.card, "GameFontHighlight", "LEFT"),
        label = Client.AddMapDrawerText(self.card, "GameFontHighlight", "LEFT"),
        right = Client.AddMapDrawerText(self.card, "GameFontHighlight", "LEFT"),
        rule = Client.AddMapDrawerTexture(self.card, "ARTWORK", nil, Color("rowBorder")),
    }
    lines[index] = line
    return line
end

local function LineColor(line, prefix)
    local red = line[prefix .. "R"]
    if prefix == "" then
        red = line.r
    end
    if type(red) ~= "number" then
        return nil
    end
    if prefix == "" then
        return { line.r, line.g, line.b }
    end
    return { line[prefix .. "R"], line[prefix .. "G"], line[prefix .. "B"] }
end

-- The free width for the card: right of the open drawer, left of the
-- host's round controls.
function MapDrawer:CardSpan()
    local spec, host = Spec(), self.host
    local left = (host.leftInset or 0) + Scaled(spec.MARGIN)
    if self.expanded then
        left = self.left + self.width + Scaled(spec.MARGIN)
    end
    local right = host.width - host.controlsInset - Scaled(spec.MARGIN)
    return left, right
end

function MapDrawer:PlaceCard()
    local card = self.card
    if not card or not self.cardShown then
        return
    end
    local spec = Spec()
    local left, right = self:CardSpan()
    local width = math.min(Scaled(spec.CARD_WIDTH), right - left)
    self.cardWidth = width
    Client.PlaceMapDrawerObject(card, "BOTTOM", self.host.root, "BOTTOMLEFT", (left + right) / 2,
        self.host.hintHeight + Scaled(spec.MARGIN))
end

-- Fills the card from tooltip lines (WorldMapPins:BuildCardLines) and the
-- actions a log quest offers.
function MapDrawer:ShowCard(lines, quest)
    local card = self:BuildCard()
    if not card then
        return false
    end
    local spec = Spec()
    self.cardShown = true
    self:PlaceCard()
    local width = self.cardWidth
    local pad = Scaled(spec.CARD_PAD)
    local inner = width - 2 * pad
    local maxHeight = self.host.height * spec.CARD_MAX_SHARE
    local top = pad
    local title = lines[1]
    local titleWidth = inner - Scaled(spec.CARD_CLOSE)
    Client.PlaceMapDrawerObject(card.unrealQuestTitle, "TOPLEFT", card, "TOPLEFT", pad, -top)
    local titleHeight = Client.SetMapDrawerText(card.unrealQuestTitle,
        title and (title.text or title.left) or "", LineColor(title or {}, "") or Color("gold"),
        titleWidth, true)
    top = top + math.max(titleHeight, Scaled(spec.CARD_LINE)) + Scaled(spec.CARD_SEPARATOR) / 2

    local actions = {}
    if quest then
        -- No Unfollow (user request 2026-11-30).
        if not IsFollowed(quest) then
            table.insert(actions, "follow")
        end
        table.insert(actions, "journal")
    end
    local reserve = table.getn(actions) > 0 and (Scaled(spec.CARD_BUTTON) + pad) or 0

    local used = 0
    local index = 2
    while lines[index] and used < CARD_LINES do
        local line = lines[index]
        used = used + 1
        local slot = self:GetCardLine(used)
        local height
        if line.separator then
            Client.HideObject(slot.left)
            Client.HideObject(slot.label)
            Client.HideObject(slot.right)
            Client.PlaceMapDrawerObject(slot.rule, "TOPLEFT", card, "TOPLEFT", pad,
                -(top + Scaled(spec.CARD_SEPARATOR) / 2))
            Client.SetObjectSize(slot.rule, inner, math.max(Scaled(1), 1))
            Client.ShowObject(slot.rule)
            height = Scaled(spec.CARD_SEPARATOR)
        elseif line.left then
            -- The value follows its label (user request 2026-11-29), not the
            -- right edge.
            Client.HideObject(slot.rule)
            Client.HideObject(slot.left)
            Client.PlaceMapDrawerObject(slot.label, "TOPLEFT", card, "TOPLEFT", pad, -top)
            Client.SetMapDrawerText(slot.label, line.left, LineColor(line, "") or Color("muted"),
                nil, false)
            Client.PlaceMapDrawerObject(slot.right, "LEFT", slot.label, "RIGHT", Scaled(6), 0)
            Client.SetMapDrawerText(slot.right, line.right, LineColor(line, "right") or Color("text"),
                nil, false)
            Client.ShowObject(slot.label)
            Client.ShowObject(slot.right)
            height = Scaled(spec.CARD_LINE)
        else
            Client.HideObject(slot.rule)
            Client.HideObject(slot.label)
            Client.HideObject(slot.right)
            Client.PlaceMapDrawerObject(slot.left, "TOPLEFT", card, "TOPLEFT", pad, -top)
            height = Client.SetMapDrawerText(slot.left, line.text, LineColor(line, "") or Color("text"),
                inner, line.wrap and true or false)
            height = math.max(height, Scaled(spec.CARD_LINE) * 0.8) + Scaled(4)
            Client.ShowObject(slot.left)
        end
        if top + height + reserve + pad > maxHeight then
            Client.HideObject(slot.left)
            Client.HideObject(slot.label)
            Client.HideObject(slot.right)
            Client.HideObject(slot.rule)
            used = used - 1
            break
        end
        top = top + height
        index = index + 1
    end
    local hide = used + 1
    while card.unrealQuestLines[hide] do
        local slot = card.unrealQuestLines[hide]
        Client.HideObject(slot.left)
        Client.HideObject(slot.label)
        Client.HideObject(slot.right)
        Client.HideObject(slot.rule)
        hide = hide + 1
    end

    local count = table.getn(actions)
    local gap = Scaled(spec.TAB_GAP)
    local buttonWidth = count > 0 and (inner - gap * (count - 1)) / count or 0
    -- Alone, Open Journal is centred between the tracker's ornaments.
    local lone = count == 1
    local buttonLeft = pad
    if lone then
        buttonWidth = width * spec.BUTTON_SHARE
        buttonLeft = (width - buttonWidth) / 2
    end
    local ornamentIndex = 1
    while card.unrealQuestOrnaments and card.unrealQuestOrnaments[ornamentIndex] do
        ShowIf(card.unrealQuestOrnaments[ornamentIndex], lone)
        ornamentIndex = ornamentIndex + 1
    end
    local actionIndex = 1
    while card.unrealQuestActions[actionIndex] do
        local button = card.unrealQuestActions[actionIndex]
        local action = actions[actionIndex]
        if action then
            button.unrealQuestAction = action
            Client.SetObjectSize(button, buttonWidth, Scaled(spec.CARD_BUTTON))
            Client.PlaceMapDrawerObject(button, "TOPLEFT", card, "TOPLEFT",
                buttonLeft + (actionIndex - 1) * (buttonWidth + gap), -(top + pad / 2))
            local label = UQ.L("MOBILE_TRACKER_JOURNAL")
            if action == "follow" then
                label = UQ.L("MAP_CARD_FOLLOW")
            end
            Client.SetMapDrawerText(button.unrealQuestLabel, label, Color("action"), buttonWidth, false)
            Client.ShowObject(button)
        else
            button.unrealQuestAction = nil
            Client.HideObject(button)
        end
        actionIndex = actionIndex + 1
    end
    if count > 0 then
        top = top + pad / 2 + Scaled(spec.CARD_BUTTON)
    end
    Client.SetObjectSize(card, width, top + pad)
    Client.ShowObject(card)
    return true
end

-- A marker's card: its tooltip lines, and for a quest in the log, the quest
-- selected on the map.
function MapDrawer:OpenCardForPin(pin)
    local pins = Pins()
    if not self.built or not pins or not pin then
        return false
    end
    local lines = pins:BuildCardLines(pin)
    if not lines or not lines[1] then
        return false
    end
    local quest = pins:GetPinQuest(pin)
    -- Kept, not the pin: a scene rebuild hands pooled pins to other markers.
    self.cardPin, self.cardQuest, self.cardLines = pin, quest, lines
    if quest then
        if quest.titleKey ~= self.selectedKey then
            self:Select(quest, "card")
        end
    elseif self.selectedFrom == "card" then
        self:ClearSelection()
    end
    self:ShowCard(lines, quest)
    self:Refresh()
    return true
end

function MapDrawer:CloseCard()
    if not self.cardShown then
        return
    end
    self.cardShown = false
    self.cardPin, self.cardQuest, self.cardLines = nil, nil, nil
    if self.card then
        Client.HideObject(self.card)
    end
    if self.selectedFrom == "card" then
        self:ClearSelection()
    end
    self:Refresh()
end

function MapDrawer:RunCardAction(action)
    local quest = self.cardQuest
    if not quest then
        return
    end
    if action == "follow" then
        local clicks = UQ:GetModule("QuestClicks")
        if clicks then
            clicks:Select(quest, "mapCard")
        end
        -- Re-read the buttons for the new following state.
        if self.cardLines then
            self:ShowCard(self.cardLines, quest)
        end
    elseif action == "journal" then
        self:OpenJournal(quest)
    end
end

-- Touch ----------------------------------------------------------------------------

-- The tap targets under cursor pixels x, y, most specific first.
function MapDrawer:TargetAt(x, y)
    if self.cardShown and Client.IsCursorOnObject(self.card, x, y) then
        local card = self.card
        local targets = { card.unrealQuestClose, card.unrealQuestActions[1], card.unrealQuestActions[2] }
        local index = 1
        while index <= 3 do
            if targets[index] and Client.IsCursorOnObject(targets[index], x, y) then
                return targets[index]
            end
            index = index + 1
        end
        return card
    end
    if Client.IsCursorOnObject(self.toggle, x, y) then
        return self.toggle
    end
    if self.filters and Client.IsCursorOnObject(self.filters, x, y) then
        return self.filters
    end
    if self.filtersOpen and Client.IsCursorOnObject(self.filterMenu, x, y) then
        local filterIndex = 1
        while self.filterRows[filterIndex] do
            if Client.IsCursorOnObject(self.filterRows[filterIndex], x, y) then
                return self.filterRows[filterIndex]
            end
            filterIndex = filterIndex + 1
        end
        return self.filterMenu
    end
    local notice = self.notice
    if notice and Client.IsCursorOnObject(notice.unrealQuestClose, x, y) then
        return notice.unrealQuestClose
    end
    if not self.expanded or not Client.IsCursorOnObject(self.panel, x, y) then
        return nil
    end
    if self.journal and Client.IsCursorOnObject(self.journal, x, y) then
        return self.journal
    end
    local index = 1
    while self.rows[index] do
        local row = self.rows[index]
        if Client.IsCursorOnObject(row, x, y) then
            return row
        end
        index = index + 1
    end
    return self.panel
end

-- True while the cursor still rests where a drawer button was just tapped.
-- Both the button's click and the cursor's tap report one touch, whichever
-- comes first hides the card, and the other reached the marker under it and
-- opened the card again (user report 2026-11-30). A touch elsewhere moves the
-- cursor and is free at once.
function MapDrawer:OwnsTouch(x, y)
    local owned = self.owned
    return owned ~= nil and (Client.Now() or 0) - owned.at < OWNED_TOUCH_LIFE
        and math.abs(x - owned.x) <= TAP_SLOP and math.abs(y - owned.y) <= TAP_SLOP
end

-- A marker's own click: opens its card, unless the touch is the drawer's. The
-- touch is then answered, so its settled read cannot press a button of the
-- card that opened under the finger.
function MapDrawer:TakeMarkerClick(pin)
    if self:CoversCursor() then
        return false
    end
    if self.open then
        self:StepTouch(Client.Now() or 0)
    end
    if self.touch then
        self.touch.done = true
    end
    return self:OpenCardForPin(pin)
end

-- True while the cursor is on the drawer (its toggle, open panel or card), or
-- the touch is one a drawer button answered: a map click there belongs to the
-- drawer, not to the map under it. While the Filters list is open every map
-- click is: the tap beside the list only closes it.
function MapDrawer:CoversCursor()
    if not self.open or not self.built then
        return false
    end
    if self.filtersOpen then
        return true
    end
    local x, y = Client.GetCursorPixels()
    if not x then
        return false
    end
    return self:OwnsTouch(x, y) or self:TargetAt(x, y) ~= nil
end

function MapDrawer:Tap(x, y)
    if Client.IsMobileMapChrome(x, y) then
        return
    end
    local target = self:TargetAt(x, y)
    if target then
        self:Fire(target, true)
        return
    end
    if self.filtersOpen then
        self:SetFiltersOpen(false)
        return
    end
    if not Client.IsMobileMapArea(x, y) then
        return
    end
    local pins = Pins()
    local scale = Client.GetObjectEffectiveScale(self.host.root) or 1
    local radius = Scaled(Spec().TOUCH_RADIUS) * scale
    local pin, kind = nil, nil
    if pins and pins.FindMarkerNear then
        pin, kind = pins:FindMarkerNear(x, y, radius)
    end
    if pin then
        -- A quest number follows its quest, as the desktop click does.
        if kind == "quest" and pins.FollowMarkerQuest then
            pins:FollowMarkerQuest(pin)
        end
        self:OpenCardForPin(pin)
    elseif self.cardShown then
        self:CloseCard()
    end
end

-- One list row of finger travel scrolls one row.
function MapDrawer:DragScroll(delta)
    local scale = Client.GetObjectEffectiveScale(self.list) or 1
    local step = Scaled(Spec().ROW_HEIGHT + Spec().ROW_GAP) * scale
    if step <= 0 then
        return
    end
    self.scrollAccumulated = (self.scrollAccumulated or 0) + delta
    local moved = false
    -- The cursor's y grows upward: a finger moving up brings later rows in.
    while self.scrollAccumulated >= step do
        self.scrollAccumulated = self.scrollAccumulated - step
        if self.scroll < (self.maxScroll or 1) then
            self.scroll = self.scroll + 1
            moved = true
        end
    end
    while self.scrollAccumulated <= -step do
        self.scrollAccumulated = self.scrollAccumulated + step
        if self.scroll > 1 then
            self.scroll = self.scroll - 1
            moved = true
        end
    end
    if moved then
        self:Refresh()
    end
end

function MapDrawer:StepTouch(now)
    local x, y = Client.GetCursorPixels()
    if not x then
        return
    end
    if x ~= self.cursorX or y ~= self.cursorY then
        local first = self.cursorX == nil
        local idle = now - (self.movedAt or 0) > TOUCH_GAP
        self.cursorX, self.cursorY, self.movedAt = x, y, now
        -- The first read after the map opens is where the cursor was.
        if first then
            return
        end
        local touch = self.touch
        if idle then
            self.scrollAccumulated = 0
            self.touch = {
                x = x, y = y, lastY = y, clicked = {}, tapped = {},
                scroll = self.expanded and Client.IsCursorOnObject(self.list, x, y) or false,
            }
        elseif touch then
            if math.abs(x - touch.x) > TAP_SLOP or math.abs(y - touch.y) > TAP_SLOP then
                touch.moved = true
            end
            if touch.scroll then
                self:DragScroll(y - touch.lastY)
            end
            touch.lastY = y
        end
        return
    end
    local touch = self.touch
    if touch and not touch.moved and not touch.done and now - (self.movedAt or 0) >= TAP_SETTLE then
        touch.done = true
        self:Tap(touch.x, touch.y)
    end
end

-- Driver ---------------------------------------------------------------------------

-- Why the drawer last folded, for the report: a fold nobody asked for is
-- otherwise invisible (user report 2026-11-29).
function MapDrawer:NoteFold(reason)
    if not self.expanded then
        return
    end
    self.folds = (self.folds or 0) + 1
    self.lastFold = reason
    UQ:Debug("map drawer folded: " .. tostring(reason))
end

-- A map back within REOPEN_GRACE of closing gets the drawer back as it was:
-- the map can read closed for a moment while it stays on screen (a slow
-- frame, a view change), and folding then shut the drawer under the
-- player's finger (user report 2026-11-29). A real reopen starts folded.
function MapDrawer:OnMapShown()
    self.cursorX, self.cursorY, self.touch, self.owned = nil, nil, nil, nil
    local kept = self.kept
    self.kept = nil
    local now = Client.Now() or 0
    if kept and now - kept.at <= REOPEN_GRACE then
        self.expanded, self.scroll = kept.expanded, kept.scroll
        local state = UQ:GetModule("QuestState")
        local quest = kept.selectedKey and state and state:GetQuest(kept.selectedKey)
        if quest then
            self:Select(quest, "drawer")
        end
    else
        self.expanded = false
        self.scroll = 1
    end
    local asked, askedKey = self.expandAskedAt, self.expandAskedKey
    self.expandAskedAt, self.expandAskedKey = nil, nil
    if asked and now - asked <= EXPAND_REQUEST_LIFE then
        self.expanded = true
        self.scroll = 1
        local state = UQ:GetModule("QuestState")
        local quest = askedKey and state and state:GetQuest(askedKey)
        if quest then
            self:Select(quest, "showOnMap")
        end
    end
    self.signature = nil
    self:Refresh()
end

-- The next map show starts with the drawer open: the map was asked for from
-- the HUD tracker (user request 2026-11-29) or a "Show on Map" button. With
-- `quest`, that quest is followed (never unfollowed: a followed one stays as
-- it is) and its row lit, as a drawer row tap (user request 2026-12-07).
-- A map the drawer still reads as open opens it at once. Desktop: nothing.
function MapDrawer:ExpandOnShow(quest)
    if not self:IsActive() then
        return
    end
    if quest and quest.titleKey and not IsFollowed(quest) then
        local clicks = UQ:GetModule("QuestClicks")
        if clicks then
            clicks:Select(quest, "showOnMap")
        end
    end
    if self.open then
        self.scroll = 1
        if quest and quest.titleKey then
            self:Select(quest, "showOnMap")
        end
        self:SetExpanded(true)
    else
        self.expandAskedAt = Client.Now() or 0
        self.expandAskedKey = quest and quest.titleKey or nil
    end
end

function MapDrawer:OnMapHidden()
    self.touch = nil
    self.kept = {
        at = Client.Now() or 0, expanded = self.expanded, scroll = self.scroll,
        selectedKey = self.selectedKey,
    }
    self:NoteFold("mapHidden")
    self:SetFiltersOpen(false)
    self:CloseCard()
    self:ClearSelection()
    self.expanded = false
end

local CATEGORY_ICON = "Interface\\AddOns\\unrealQuest\\media\\Textures\\Settings\\uQ_logo"

local function LayerCategory()
    return UQ.L("MAP_LAYER_CATEGORY")
end

-- Builds once the host exists (the map's first show builds it) and adds the
-- Layers switch then.
function MapDrawer:TryBuild()
    if self.built or self.buildFailed then
        return self.built
    end
    local host = Client.GetMobileMapHost()
    if not host then
        return false
    end
    if not self:Build(host) then
        self.buildFailed = true
        UQ:Warn(UQ.L("MAP_DRAWER_WARN_NO_FRAME"))
        return false
    end
    self.built = true
    local pins = Pins()
    Client.AddMobileMapLayer({
        label = function() return UQ.L("MAP_LAYER_QUEST_MARKERS") end,
        category = LayerCategory,
        categoryIcon = CATEGORY_ICON,
        get = function() return pins and pins:QuestMarkersShown() or false end,
        set = function(shown)
            if pins then
                pins:SetQuestMarkersShown(shown)
            end
            MapDrawer.signature = nil
        end,
    })
    -- The tracker spyglass's map filters (services, dungeons, nodes, rares),
    -- one row each under the quest markers.
    local npcPins = UQ:GetModule("NpcPins")
    if npcPins and npcPins.GetMapLayerSpecs then
        local specs = npcPins:GetMapLayerSpecs()
        local index = 1
        while index <= table.getn(specs) do
            specs[index].category = LayerCategory
            specs[index].categoryIcon = CATEGORY_ICON
            Client.AddMobileMapLayer(specs[index])
            index = index + 1
        end
    end
    if host.stock then
        UQ:DeclareCapability("mobileMapDrawerStockHost", "unverified",
            "drawer on the stock Android map without unrealMap; area measured from WorldMapScrollFrame or the canvas")
    end
    UQ:DeclareCapability("mobileMapDrawerTouch", "unverified",
        "taps and list drags read from GetCursorPosition on the driver, as unrealMap MapMobile.lua; no Android record of this drawer")
    local trackerFrame = UQ:GetModule("TrackerFrame")
    if trackerFrame then
        Client.HideObject(trackerFrame.mapWindow)
    end
    return true
end

function MapDrawer:Tick()
    local now = Client.Now() or 0
    if not self.open or now - (self.openCheckedAt or 0) >= OPEN_CHECK_INTERVAL then
        self.openCheckedAt = now
        local open = Client.IsMobileMapOpen()
        if open and not self.built then
            self:TryBuild()
        end
        open = open and self.built or false
        -- One closed read while open is not believed: unrealMap calls the map
        -- open while it drew in the last 0.2 s, and the work behind a follow
        -- tap can stall one frame past that, which read as a close and
        -- reopened the map with the drawer folded (user report 2026-11-29).
        -- A real close is seen again OPEN_CHECK_INTERVAL later.
        if self.open and not open then
            self.closedReads = (self.closedReads or 0) + 1
            if self.closedReads < CLOSE_READS then
                open = true
            end
        else
            self.closedReads = 0
        end
        if open ~= self.open then
            self.open = open
            local driver = UQ:GetModule("Driver")
            if driver then
                driver:Schedule(JOB, open and 0 or IDLE_INTERVAL, function() MapDrawer:Tick() end)
            end
            if open then
                self:OnMapShown()
            else
                self:OnMapHidden()
            end
        end
    end
    if not self.open then
        return
    end
    self:StepTouch(now)
    if now - (self.refreshedAt or 0) >= REFRESH_INTERVAL then
        self:Refresh()
    end
end

-- True on the mobile client while a map can host the drawer, built yet or not:
-- the map copy of the tracker steps aside for it.
function MapDrawer:IsActive()
    return self.active and not self.buildFailed and Client.HasMobileMapHost() or false
end

-- Whether the map has the Layers menu that holds the quest markers switch:
-- unrealMap's or unrealUI's port of it, the stock map has none.
function MapDrawer:HasLayers()
    return self:IsActive() and Client.GetMobileMapHostApi() ~= nil
end

function MapDrawer:Activate()
    if self.active then
        return true
    end
    self.active = true
    local driver = UQ:GetModule("Driver")
    if driver then
        driver:Schedule(JOB, IDLE_INTERVAL, function() MapDrawer:Tick() end)
    end
    if not self.listening then
        self.listening = true
        local state = UQ:GetModule("QuestState")
        if state then
            state:AddListener(function()
                MapDrawer.signature = nil
            end)
        end
        local mainQuest = UQ:GetModule("MainQuest")
        if mainQuest then
            mainQuest:AddListener(function()
                MapDrawer.signature = nil
            end)
        end
    end
    return true
end

function MapDrawer:GetReport()
    return {
        active = self:IsActive() and true or false,
        built = self.built and true or false,
        stock = self.host and self.host.stock and true or false,
        open = self.open and true or false,
        expanded = self.expanded and true or false,
        count = self.count or 0,
        scroll = self.scroll,
        selected = self.selectedKey,
        card = self.cardShown and true or false,
        taps = self.taps,
        folds = self.folds or 0,
        lastFold = self.lastFold,
    }
end

function MapDrawer:OnEnable()
    if Client.IsMobile() then
        self:Activate()
    end
end
