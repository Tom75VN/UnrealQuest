--[[
UnrealQuest / Core/Settings.lua

The options page, and which window draws it.

Two hosts, ONE builder. If unrealUI is installed, UnrealQuest registers its page
with unrealUI's settings window and the player finds it in the same place as
every other unrealUI option. If it is not, UnrealQuest builds its own window and
hands the SAME builder its own content frame. There is no second layout to keep
in step, and neither addon depends on the other:

  * unrealUI contains no reference to UnrealQuest of any kind. Its settings API
    is push-only -- U.RegisterSettingsTab stores an id, a label and a build
    function and calls it later -- so integrating costs unrealUI nothing and
    needs no change there.
  * UnrealQuest declares no dependency on unrealUI, calls into it only through
    functions it has checked for by type, and falls back to its own window at
    every step where the integration could fail.

Detection is a POLL, not a load-order assumption or an event:
  * unrealQuest.toc declares no dependency, and the client's TOC dependency
    fields have no record in the compatibility database at all -- so nothing
    establishes that unrealUI's files run before this one.
  * IsAddOnLoaded is DOCUMENTED_NOT_RUNTIME_VERIFIED here, and in any case it
    answers "the files were loaded", not "the settings API exists". The page is
    registered against the API it actually needs, found by type check.
  * ADDON_LOADED has no probed record on this client either, so no event may be
    the mechanism (Core/Driver.lua's rule).

Without unrealUI the page registers the same way with the settings window every
Unreal addon carries a copy of (libs/UnrealSettings), which lists them all: the
copy of unrealUI's on desktop, of its touch one on mobile, where the rows are
Core/SettingsTouch.lua's. The tabbed window built below only stands in when
that window is missing or refuses the page.

The host is decided ONCE, within a bounded window after the player is in the
world, and never changes afterwards. A host that could flip mid-session would
mean a page whose regions are parented to a window that is no longer the one on
screen.
]]

local UQ = UnrealQuest
local Client = UQ.Client
local Settings = UQ:NewModule("Settings")

-- The id unrealUI files the page under. Checked against unrealUI's own ids
-- ("general", "unitframes", "petbar", "actionbars.*") so registration cannot
-- collide with a page it already owns.
local TAB_ID = "unrealquest"
local TAB_LABEL = "UnrealQuest"
local SETTINGS_LOGO_TEXTURE =
    "Interface\\AddOns\\unrealQuest\\media\\Textures\\Settings\\uQ_logo"
-- The standalone header's logo: 26, up from 20 with the taller header
-- (user request, 2026-11-30).
local SETTINGS_LOGO_SIZE = 26
-- The submenu's four pages, one per section of the page. Under a settings group
-- TAB_ID names the group, and these name the rows inside it.
local GENERAL_PAGE_ID = TAB_ID .. ".general"
local DIALOGUE_PAGE_ID = TAB_ID .. ".dialogue"
local MOBS_PAGE_ID = TAB_ID .. ".mobs"
local IMPORT_PAGE_ID = TAB_ID .. ".import"
Settings.pageIds = { general = GENERAL_PAGE_ID, dialogue = DIALOGUE_PAGE_ID,
    mobs = MOBS_PAGE_ID, import = IMPORT_PAGE_ID }

-- The page's own first line: "Unreal Quest" in the addon's two-tone wordmark,
-- with the running version after it. The split is the one the TOC Title already
-- uses -- "Unreal" white, "Quest" in the shared accent -- so the options page
-- names the addon the way the addon list does. unrealUI's menu row stays the
-- plain TAB_LABEL because that host draws it in a sidebar of its own rows; the
-- standalone window has no such row and titles its header with this wordmark
-- instead (see BuildWindow).
--
-- Inline colour escapes rather than SetTextColor, because one region has to
-- carry three colours where a heading region has one. Every span is closed, so
-- nothing runs on into the heading's own accent colour -- including the
-- version, kept grey so it reads as a subscript of the name rather than part
-- of it.
--
-- Built on call, not at file scope: a file-scope copy would freeze a version
-- read before Core/Namespace.lua had necessarily run. UQ.version is the single
-- place the number is written down in Lua.
local function PageTitle()
    return "|cffffffffUnreal |cff" .. UQ.colors.accentHex .. "Quest|r"
        .. " |cff888888v" .. tostring(UQ.version) .. "|r"
end

-- No hyphens, ever: the client mangles a widget name containing one.
local WINDOW_NAME = "UnrealQuestSettings"
local HANDLE_NAME = "UnrealQuestSettingsHandle"
local CONTENT_NAME = "UnrealQuestSettingsContent"
local CLOSE_NAME = "UnrealQuestSettingsClose"
local CORNER_CLOSE_NAME = "UnrealQuestSettingsHeaderClose"
local CLOSE_BUTTON_WIDTH = 100
local MINIMAP_BUTTON_NAME = "UnrealQuestMinimapButton"

-- Sized so the content box the page is handed matches the one unrealUI's panel
-- hands it. Both come out of Client.GetSettingsMetrics rather than being
-- written down twice.
local CONTENT_WIDTH = 496
local CONTENT_HEIGHT = 428
-- Text stops short of the content edge so future copy and localization cannot
-- escape the panel, the same margin unrealUI keeps on its own settings text.
local TEXT_WIDTH = CONTENT_WIDTH - 12

local HOST_POLL_INTERVAL = 0.5
-- How long to keep looking for unrealUI before committing to our own window.
-- Generous on purpose: this is a once-per-session decision and the job costs
-- one global read every half second until it is made.
local HOST_POLL_SECONDS = 15
-- The same, when the client reports unrealUI absent or off.
local HOST_ABSENT_SECONDS = 3

Settings.host = nil           -- nil while undecided, then "unrealui" or "standalone"
Settings.hostWaited = 0
-- Without unrealUI, the window the Unreal addons share (Settings:StartSharedHost).
Settings.shared = nil
Settings.window = nil
Settings.handle = nil
Settings.content = nil
Settings.close = nil
-- The standalone host's built page: { widgets = { ... }, refresh = fn }.
-- unrealUI owns the lifecycle of its own copy and this stays nil there.
Settings.page = nil
Settings.opens = 0
Settings.dragFailures = 0
Settings.liveSliders = {}
Settings.activePageTab = "general"
Settings.mobSearchQuery = ""
Settings.mobZoneQuery = ""
Settings.mobSearchPage = 1
-- The settings button beside the minimap, and what it ended up anchored to.
-- Built straight away while the host poll runs so a standalone install never
-- makes the player wait through the full late-unrealUI grace period. If
-- unrealUI is found, its own button takes over and this one hides.
Settings.minimapButton = nil
Settings.minimapAnchor = nil

local function Config()
    return UQ:GetModule("Config")
end

local function Setting(key)
    local config = Config()
    if not config then
        return nil
    end
    return config:Get(key)
end

local function Store(key, value)
    local config = Config()
    if config then
        config:Set(key, value)
    end
end

-- unrealUI's namespace, but only if it carries the one function this needs.
-- Deliberately NOT IsAddOnLoaded: a loaded addon whose settings module failed
-- would pass that test and then refuse the page.
local function UnrealUI()
    local host = Client.GetNamedObject("UnrealUI")
    if not host or type(host.RegisterSettingsTab) ~= "function" then
        return nil
    end
    return host
end

-- One of unrealUI's shared settings components (U.CreateCheckbox,
-- U.CreateRadioGroup, U.CreateSlider), or nil. When unrealUI hosts the page,
-- its Game Settings window restyles exactly these components, so using them is
-- what makes this page's controls match every other settings page there.
--
-- The window the Unreal addons share without unrealUI has the same names.
local function HostComponent(name)
    local host = Settings.shared or UnrealUI()
    if host and type(host[name]) == "function" then
        return host[name]
    end
    return nil
end

-- Page layout ---------------------------------------------------------------
--
-- ADDING A CHECKBOX OR RADIO IS TWO LINES, AND NEITHER IS ABOUT THE HOST:
--
--   1. its default in Core/Config.lua
--   2. one `page.Checkbox(...)` call in BuildPage below
--
-- A continuous value uses page.Slider and supplies its live apply callback.
-- There is no offset to recompute, no widget name
-- to invent, no refresh function to extend, and nothing to add for the second
-- window -- unrealUI and the standalone window both call this same builder, so
-- an option added here appears in whichever one is hosting the page, this
-- session and every session after.
--
-- The cursor is what buys that. Each Add* call places its region at the running
-- Y, advances it by what the region actually occupies, files the region in the
-- page's widget list (so both hosts show and hide it), and -- for a bound
-- control -- files a sync closure the page's refresh runs on every open (so the
-- control always opens on the stored value, never on a build-time snapshot).

local HEADING_ADVANCE = 22
local BODY_LINE_HEIGHT = 13
local CHECKBOX_ADVANCE = 18
-- A checkbox's label starts this far right of the control's own left edge:
-- the 14px box plus the 6px gap Client.CreateSettingsCheckbox anchors it at.
-- Only the three rank switches need the number -- they are the one row that
-- packs three controls into the width of one, so their labels are measured
-- rather than given the rest of the row.
local CHECKBOX_LABEL_GAP = 20
-- The three rank switches of the rare alert, sharing the page's right-hand
-- column (250..TEXT_WIDTH). 78px each leaves 58px of label, which fits the
-- longest of the four translations ("Elitnye") without wrapping into the row
-- below.
local RANK_COLUMN = 78
local RANK_LABEL_WIDTH = RANK_COLUMN - CHECKBOX_LABEL_GAP
-- Where the right-hand control of a PAIRED checkbox row starts. One number for
-- every such row on the page, because a second column that begins at a
-- different X on one row reads as a mistake rather than as a column.
local PAIR_COLUMN_RIGHT = 300
local SLIDER_ADVANCE = 58
local RULE_ADVANCE = 16
local BUTTON_WIDTH = 150
local BUTTON_HEIGHT = 20
local ROW_GAP = 8
local NOTE_INDENT = 20
-- Width of each option of a radio laid out on one line (page.Radio's
-- inlineWidth): the check, the label gap and a one-word label.
local RADIO_INLINE_WIDTH = 120
local DROPDOWN_WIDTH = 200
local DROPDOWN_HEIGHT = 22
-- Clear space above the first control of a tab that has no heading of its own.
local TAB_TOP_GAP = 10
local INTERNAL_TAB_HEIGHT = 20
-- Tab height, its 2px gap, and a 5px margin under the strip so the first
-- control of either tab does not sit against the row of tabs.
local INTERNAL_TAB_ADVANCE = 27
-- Four tabs and their 6px gaps share the text width.
local INTERNAL_TAB_WIDTH = math.floor((TEXT_WIDTH - 6 * 3) / 4)
-- A five-tab strip's per-label padding, in characters (see BuildPage).
local TAB_LABEL_PAD = 6
local MOB_MIN_ROWS_PER_PAGE = 9
-- Rows held back from the height-derived count: the measured host height
-- overstates the drawable area, and without them the pager falls below the
-- visible panel and the page needs scrolling.
local MOB_RESERVED_ROWS = 2
-- Rows added on top of that count and of the minimum (user request,
-- 2026-11-27): three made unrealUI's page scroll, two fit without a bar.
local MOB_EXTRA_ROWS = 2
local MOB_ROW_HEIGHT = 20
-- Table rows touch, as Forever's own lists do; the stripe separates them.
local MOB_ROW_ADVANCE = MOB_ROW_HEIGHT
-- Space between the last table row and the result counter under it.
local MOB_TABLE_GAP = 4
-- The search row, the tracked band and the result table share one width:
-- the page's own width less the usual 12px right inset (MobListWidth), so the
-- listing fits whichever host draws it (user request, 2026-11-27). This is
-- the narrowest it gets, and the width when the page cannot be measured.
local MOB_LIST_WIDTH = 418
-- The search field's 22px row plus a 6px gap before the tracked band.
local MOB_SEARCH_FIELD_HEIGHT = 22
local MOB_SEARCH_ADVANCE = 28
-- The search row: creature name, a 10px gap, then the zone field at the right
-- end. The listing's zone column starts under the zone field.
local MOB_FIELD_GAP = 10
local MOB_ZONE_FIELD_WIDTH = 160
-- Completions shown under the zone field at most.
local MOB_ZONE_SUGGESTIONS = 6
-- The search field's caret blink, a driver job only while typing.
local SEARCH_POLL_INTERVAL = 0.2
local SEARCH_POLL_JOB = "settings.searchPoll"
local SEARCH_HELD_SECTION = "searchHeldKeys"
-- The tracked-creature band between the search field and the results: one
-- accent line naming the creature, and the square that stops tracking it, on
-- an outlined panel tinted with the same accent at a tenth of its opacity.
-- Its height is reserved whether or not a creature is tracked, so taking one
-- does not shove the whole result list down a row under the cursor.
local MOB_CLEAR_SIZE = 18
-- Clear space above and below the panel, separating it from the search field
-- and from the first result row.
local MOB_TRACKED_GAP = 5
-- Inside the panel, so its outline does not run against the text or the cross.
local MOB_TRACKED_INSET = 3
-- Left margin for the line inside the panel: the inset plus enough that the
-- glyphs do not sit on the edge.
local MOB_TRACKED_TEXT_INDENT = 6
local MOB_TRACKED_HEIGHT = MOB_CLEAR_SIZE + MOB_TRACKED_INSET * 2
local MOB_TRACKED_ADVANCE = MOB_TRACKED_HEIGHT + MOB_TRACKED_GAP * 2
-- The accent line is drawn from a smaller font than the 18px cross beside it,
-- so its top anchor is nudged down by half the difference to read as centred
-- against it.
local MOB_TRACKED_TEXT_DROP = 3
-- A tenth of the accent, which is a wash rather than a fill: the band has to
-- read as one region behind the line without competing with the accent text
-- drawn on it.
local MOB_TRACKED_FILL_ALPHA = 0.10
local MOB_TRACKED_BORDER_ALPHA = 1.00
-- Not a localized string: a cross is a symbol, and this one is drawn as text
-- because the addon ships no cross artwork and this client renders a tinted
-- label on the same styled button every other action here uses.
local MOB_CLEAR_MARK = "X"
local MOB_CLEAR_RED = 0.95
local MOB_CLEAR_GREEN = 0.30
local MOB_CLEAR_BLUE = 0.30
local MOB_PAGING_ADVANCE = 26
-- The pager's own row inside that advance.
local MOB_PAGER_HEIGHT = 22
-- The one reserved body line the result/page counter takes above the paging
-- row, matching what page.Body advances for `reservedLines = 1`.
local MOB_STATUS_ADVANCE = BODY_LINE_HEIGHT + 4
local MOB_BOTTOM_MARGIN = 4

-- Average glyph width for the small font, used ONLY when the client will not
-- report a laid-out FontString's height. Deliberately narrow, so the estimate
-- errs towards more lines and controls crowd rather than overlap.
local ESTIMATED_GLYPH_WIDTH = 5.6

-- Mobile layout -------------------------------------------------------------
--
-- On the mobile client the standalone window fills the screen and the page is
-- laid out at a larger scale: every metric above, and every literal offset in
-- the section builders (through SX / SY), is multiplied once before the page
-- is built. The mobile font draws about 1.5x the desktop line height (19
-- against 13 units, user screenshot 2026-11-29); LAYOUT_Y goes past that, up
-- to MOBILE_LAYOUT_SCALE, for roomier rows (user request, 2026-11-29: bigger
-- on mobile), held to what the screen's height allows. The touch controls
-- grow MOBILE_CONTROL_BOOST more than the rows. LAYOUT_X spreads the same
-- columns over the screen's width. Both stay 1 on desktop and under unrealUI,
-- whose window hands the page its own fixed box.
local MOBILE_LAYOUT_SCALE = 2
local MOBILE_CONTROL_BOOST = 1.1
-- Text and rows reach 2x only if the tallest section fits the screen at 2x
-- (user request, 2026-11-29: twice as big). The mobile page splits General's
-- world map half into a tab of its own (SPLIT_WORLD_MAP), which leaves this
-- as the tallest section in desktop units, and the factor is the screen's
-- height over it.
local MOBILE_DESIGN_HEIGHT = 340
local SPLIT_WORLD_MAP = false
-- Without unrealUI the addon's language is chosen on General.
local function LanguageInPage()
    return Settings.host == "standalone" and not UQ.IsLanguageFollowingUnrealUI()
end
-- The full-screen window has no footer (its corner X closes it): only this
-- margin under the page.
local FULL_SCREEN_FOOTER = 12
-- Left and right of the page on the full-screen window (user request,
-- 2026-11-29: padding on the sides), in place of the desktop 12.
local FULL_SCREEN_PADDING = 40
-- The mobile tab strip, in desktop units before the factor, and its floors
-- in screen units: tab height, and label height (desktop GameFontNormal is 12).
local MOBILE_TAB_HEIGHT = 28
local MOBILE_TAB_MIN_HEIGHT = 48
local MOBILE_TAB_TEXT = 13
local MOBILE_TAB_MIN_TEXT = 22
local LAYOUT_X, LAYOUT_Y = 1, 1

-- Horizontal and vertical page offsets at the current layout scale. Floored,
-- so a scaled page never ends up taller than its scaled box.
local function SX(value)
    return math.floor(value * LAYOUT_X)
end

local function SY(value)
    return math.floor(value * LAYOUT_Y)
end

-- Once per session, from the full-screen window's content box. Returns the
-- vertical factor the widgets are scaled by.
local function ApplyMobileLayout(contentWidth, contentHeight)
    if LAYOUT_X ~= 1 or LAYOUT_Y ~= 1 then
        return LAYOUT_Y
    end
    local textWidth = contentWidth - (CONTENT_WIDTH - TEXT_WIDTH)
    local factorX = textWidth / TEXT_WIDTH
    local factorY = contentHeight / MOBILE_DESIGN_HEIGHT
    if factorY > MOBILE_LAYOUT_SCALE then
        factorY = MOBILE_LAYOUT_SCALE
    end
    if factorX < 1 or factorY < 1 then
        return 1
    end
    LAYOUT_X, LAYOUT_Y = factorX, factorY
    CONTENT_WIDTH, CONTENT_HEIGHT, TEXT_WIDTH = contentWidth, contentHeight, textWidth
    SPLIT_WORLD_MAP = true
    -- Text grows with the rows: 2x the desktop template at the full factor.
    Client.SetSettingsTextScale(factorY)

    local controlScale = factorY * MOBILE_CONTROL_BOOST
    Client.ScaleSettingsWidgets(controlScale)
    local checkbox = Client.GetSettingsCheckboxSize()
    if type(checkbox) ~= "number" then
        checkbox = SY(14)
    end

    HEADING_ADVANCE = SY(HEADING_ADVANCE)
    BODY_LINE_HEIGHT = SY(BODY_LINE_HEIGHT)
    CHECKBOX_ADVANCE = SY(CHECKBOX_ADVANCE)
    CHECKBOX_LABEL_GAP = checkbox + 6
    RANK_COLUMN = SX(RANK_COLUMN)
    RANK_LABEL_WIDTH = RANK_COLUMN - CHECKBOX_LABEL_GAP
    PAIR_COLUMN_RIGHT = SX(PAIR_COLUMN_RIGHT)
    SLIDER_ADVANCE = SY(SLIDER_ADVANCE)
    RULE_ADVANCE = SY(RULE_ADVANCE)
    BUTTON_WIDTH = SX(BUTTON_WIDTH)
    BUTTON_HEIGHT = SY(BUTTON_HEIGHT)
    ROW_GAP = SY(ROW_GAP)
    NOTE_INDENT = SY(NOTE_INDENT)
    RADIO_INLINE_WIDTH = SX(RADIO_INLINE_WIDTH)
    DROPDOWN_WIDTH = SX(DROPDOWN_WIDTH)
    DROPDOWN_HEIGHT = math.floor(DROPDOWN_HEIGHT * controlScale + 0.5)
    TAB_TOP_GAP = SY(TAB_TOP_GAP)
    -- Taller tabs with bigger labels than the 2x rows (user request,
    -- 2026-11-29), never below a finger's size on a small screen, where the
    -- factor is smaller.
    INTERNAL_TAB_HEIGHT = math.max(SY(MOBILE_TAB_HEIGHT), MOBILE_TAB_MIN_HEIGHT)
    INTERNAL_TAB_ADVANCE = INTERNAL_TAB_HEIGHT + SY(INTERNAL_TAB_ADVANCE - 20)
    -- Five tabs here: World map has its own.
    INTERNAL_TAB_WIDTH = math.floor((TEXT_WIDTH - 6 * 4) / 5)
    -- The full-screen box is measured exactly, unlike unrealUI's taller canvas
    -- the reserved and extra rows correct for: the creature list fills it,
    -- however few rows that leaves.
    MOB_MIN_ROWS_PER_PAGE = 4
    MOB_RESERVED_ROWS = 0
    MOB_EXTRA_ROWS = 0
    MOB_ROW_HEIGHT = SY(MOB_ROW_HEIGHT)
    MOB_ROW_ADVANCE = MOB_ROW_HEIGHT
    MOB_TABLE_GAP = SY(MOB_TABLE_GAP)
    MOB_LIST_WIDTH = SX(MOB_LIST_WIDTH)
    -- The search field's own height, which Client.ScaleSettingsWidgets rounds.
    MOB_SEARCH_FIELD_HEIGHT = math.floor(MOB_SEARCH_FIELD_HEIGHT * controlScale + 0.5)
    MOB_SEARCH_ADVANCE = SY(MOB_SEARCH_ADVANCE)
    MOB_FIELD_GAP = SX(MOB_FIELD_GAP)
    MOB_ZONE_FIELD_WIDTH = SX(MOB_ZONE_FIELD_WIDTH)
    MOB_CLEAR_SIZE = SY(MOB_CLEAR_SIZE)
    MOB_TRACKED_GAP = SY(MOB_TRACKED_GAP)
    MOB_TRACKED_INSET = SY(MOB_TRACKED_INSET)
    MOB_TRACKED_TEXT_INDENT = SY(MOB_TRACKED_TEXT_INDENT)
    MOB_TRACKED_HEIGHT = MOB_CLEAR_SIZE + MOB_TRACKED_INSET * 2
    MOB_TRACKED_ADVANCE = MOB_TRACKED_HEIGHT + MOB_TRACKED_GAP * 2
    MOB_TRACKED_TEXT_DROP = SY(MOB_TRACKED_TEXT_DROP)
    MOB_PAGING_ADVANCE = SY(MOB_PAGING_ADVANCE)
    MOB_PAGER_HEIGHT = SY(MOB_PAGER_HEIGHT)
    MOB_STATUS_ADVANCE = BODY_LINE_HEIGHT + 4
    MOB_BOTTOM_MARGIN = SY(MOB_BOTTOM_MARGIN)
    ESTIMATED_GLYPH_WIDTH = ESTIMATED_GLYPH_WIDTH * factorY
    return factorY
end

local function TextHeight(region, text, width)
    local measured = Client.GetObjectHeight(region)
    if type(measured) == "number" and measured > 0 then
        return measured
    end
    local perLine = math.floor(width / ESTIMATED_GLYPH_WIDTH)
    if perLine < 1 then
        perLine = 1
    end
    local lines = math.ceil(string.len(text or "") / perLine)
    if lines < 1 then
        lines = 1
    end
    return lines * BODY_LINE_HEIGHT
end

-- Widget names are derived from the setting key so a new option cannot collide
-- with an existing one or pick up a hyphen (which this client mangles). Only
-- the first byte is folded, by hand in the ASCII range: string.upper is
-- locale-dependent here and corrupts multi-byte text, and while a config key is
-- always ASCII, the addon does not keep two rules for the same job.
local function WidgetName(key)
    local first = string.byte(key, 1)
    if first and first >= 97 and first <= 122 then
        return "UnrealQuestSettings" .. string.char(first - 32) .. string.sub(key, 2)
    end
    return "UnrealQuestSettings" .. key
end

-- Shows one page region and every separately-owned part it carries. This is
-- needed both by the standalone host and by the page's internal General/Mob
-- Tracking tabs: parent visibility does not reliably reach children here.
local function SetRegionShown(region, shown)
    if not region then
        return
    end
    -- unrealUI's composite controls may own their visibility (a styled slider
    -- keeps its min/max labels hidden, for one); honour that first.
    if type(region.uuiSetShown) == "function" then
        region.uuiSetShown(shown)
        return
    end
    if region.uuiParts then
        local index = 1
        local total = table.getn(region.uuiParts)
        while index <= total do
            SetRegionShown(region.uuiParts[index], shown)
            index = index + 1
        end
        return
    end
    if shown then
        Client.ShowObject(region)
    else
        Client.HideObject(region)
    end
    if region.label then
        if shown then
            Client.ShowObject(region.label)
        else
            Client.HideObject(region.label)
        end
    end
end

local function NewPage(parent)
    local page = { parent = parent, widgets = {}, syncs = {}, y = 0,
        currentGroup = nil }

    page.Add = function(region)
        if region then
            table.insert(page.widgets, region)
            if page.currentGroup then
                table.insert(page.currentGroup, region)
            end
        end
        return region
    end

    page.Group = function(group)
        page.currentGroup = group
    end

    -- Registers a closure the page runs every time it is opened.
    page.Sync = function(callback)
        if type(callback) == "function" then
            table.insert(page.syncs, callback)
        end
    end

    page.Gap = function(pixels)
        page.y = page.y - (pixels or ROW_GAP)
    end

    -- `marginTop` moves one title down inside its existing reserved band. The
    -- page is already at the fixed height shared by both non-scrolling hosts,
    -- so this creates visual separation without growing the complete page.
    page.Heading = function(text, marginTop, left)
        local inset = type(marginTop) == "number" and marginTop or 0
        if inset < 0 then
            inset = 0
        elseif inset > HEADING_ADVANCE then
            inset = HEADING_ADVANCE
        end
        local region = page.Add(Client.CreateSettingsHeading(page.parent, text,
            type(left) == "number" and left or 0, page.y - inset))
        page.y = page.y - HEADING_ADVANCE
        return region
    end

    -- `reservedLines`, when given, fixes how much vertical space the line
    -- takes instead of measuring the text placed in it. Needed by any line
    -- whose text is rewritten at runtime (Client.SetSettingsBodyText): the
    -- cursor placed everything below it at build time from the height of the
    -- placeholder, so a longer replacement would otherwise run into the next
    -- control. Reserving the worst case up front is what keeps the layout
    -- honest -- the caller is then responsible for keeping its text inside it.
    page.Body = function(text, indent, reservedLines)
        indent = indent or 0
        local width = TEXT_WIDTH - indent
        local region = page.Add(Client.CreateSettingsBody(page.parent, text,
            indent, page.y, width))
        local height
        if type(reservedLines) == "number" and reservedLines > 0 then
            height = reservedLines * BODY_LINE_HEIGHT
        else
            height = TextHeight(region, text, width)
        end
        page.y = page.y - height - 4
        return region
    end

    page.Rule = function()
        local region = page.Add(Client.CreateSettingsRule(page.parent, 0, page.y, TEXT_WIDTH))
        page.y = page.y - RULE_ADVANCE
        return region
    end

    -- One option. `key` is both the stored setting and the source of the widget
    -- name; `note` is the optional grey line under it.
    --
    -- `layout` is the same optional table page.Slider takes, and is there for
    -- the same reason: a control that shares a row with the one before it. The
    -- earlier control passes `advance = 0` so the cursor stays on its line, and
    -- this one is placed at `left` and given the width that is left over. The
    -- fixed 428px content box is what makes it worth having -- a paired option
    -- costs the page nothing vertically. Only pair a NOTELESS checkbox with a
    -- taller control (a slider's 58px band), so no locale's wrapped text can
    -- outgrow the row and run into whatever is drawn below it.
    page.Checkbox = function(key, text, note, layout)
        layout = layout or {}
        local left = type(layout.left) == "number" and layout.left or 0
        local width = type(layout.width) == "number" and layout.width
            or (TEXT_WIDTH - NOTE_INDENT - left)
        local box
        local SyncBox
        local createCheckbox = HostComponent("CreateCheckbox")
        if createCheckbox then
            box = createCheckbox(page.parent, {
                name = WidgetName(key),
                text = text,
                textWidth = width,
                value = Setting(key) and true or false,
                onChange = function(checked)
                    Store(key, checked and true or false)
                    -- Controls that depend on this switch re-read it.
                    page.Refresh()
                end,
            })
            if box then
                box.SetPoint("TOPLEFT", page.parent, "TOPLEFT", left, page.y)
                SyncBox = function()
                    box.SetValue(Setting(key) and true or false)
                end
            end
        end
        if not box then
            box = Client.CreateSettingsCheckbox(page.parent, WidgetName(key), text,
                left, page.y, width,
                function(checked)
                    Store(key, checked)
                    page.Refresh()
                end)
            SyncBox = function()
                Client.SetSettingsCheckbox(box, Setting(key) and true or false)
            end
        end
        page.Add(box)
        if type(layout.advance) == "number" then
            page.y = page.y - layout.advance
            page.Sync(SyncBox)
            return box
        end
        page.y = page.y - CHECKBOX_ADVANCE
        if note then
            page.Body(note, NOTE_INDENT)
        end
        page.y = page.y - ROW_GAP
        page.Sync(SyncBox)
        return box
    end

    -- One setting, several mutually exclusive values, drawn as a titled column
    -- of radio rows. Same contract as page.Checkbox and the same two lines to
    -- add one: a default in Core/Config.lua and one call here.
    --
    -- `options` is an array of { value = ..., label = "...", note = "..." }.
    -- The stored value is compared to `value` by equality, so anything the
    -- config store round-trips (a boolean, a number, a short string) works.
    --
    -- The group is what makes these radios rather than checkboxes: selecting
    -- one clears the others, and only this closure knows who the others are.
    -- Nothing here reads the widgets' own state to decide -- the stored setting
    -- is the single source of truth, on the click and on every page open.
    --
    -- `inlineWidth`, when given, lays the rows side by side, each that wide,
    -- on a single line instead of one line per row. Only for short noteless
    -- labels: a wrapped label or a note would run into its neighbour.
    --
    -- `layout`, optional, is page.Checkbox's: `left` starts the rows at that X
    -- instead of NOTE_INDENT, and a numeric `advance` moves the cursor by
    -- exactly that much instead of the rows plus ROW_GAP -- so an inline
    -- radio can share a row with a checkbox placed before it.
    page.Radio = function(key, title, options, note, inlineWidth, layout)
        if title then
            page.Body(title)
        end
        local total = table.getn(options)
        layout = layout or {}
        local left = type(layout.left) == "number" and layout.left or NOTE_INDENT
        local advance = type(layout.advance) == "number" and layout.advance or nil

        -- unrealUI's shared radio group when it hosts the page. It lays its
        -- rows out itself, so it is used only when no option carries a note
        -- line between rows (true of every radio on the page today).
        local createRadio = HostComponent("CreateRadioGroup")
        local hasNotes = false
        local noteIndex = 1
        while noteIndex <= total do
            if options[noteIndex].note then
                hasNotes = true
            end
            noteIndex = noteIndex + 1
        end
        if createRadio and not hasNotes then
            local items = {}
            local itemIndex = 1
            while itemIndex <= total do
                items[itemIndex] = { value = options[itemIndex].value,
                    text = options[itemIndex].label }
                itemIndex = itemIndex + 1
            end
            local group = createRadio(page.parent, {
                name = WidgetName(key) .. "Option",
                items = items,
                value = Setting(key),
                width = inlineWidth or (TEXT_WIDTH - NOTE_INDENT * 2),
                rowHeight = CHECKBOX_ADVANCE,
                columns = inlineWidth and total or 1,
                columnGap = 0,
                rowGap = 0,
                onChange = function(value)
                    Store(key, value)
                    -- Controls that depend on this choice re-read it.
                    page.Refresh()
                end,
            })
            if group then
                group.SetPoint("TOPLEFT", page.parent, "TOPLEFT", left, page.y)
                page.Add(group)
                if advance then
                    page.y = page.y - advance
                elseif inlineWidth then
                    page.y = page.y - CHECKBOX_ADVANCE
                else
                    page.y = page.y - CHECKBOX_ADVANCE * total
                end
                if note and not advance then
                    page.Body(note, NOTE_INDENT)
                end
                if not advance then page.y = page.y - ROW_GAP end
                page.Sync(function()
                    -- A stored value no option names leaves the group as it is
                    -- rather than writing a choice back for the player.
                    group.SetValue(Setting(key), false)
                end)
                return group
            end
        end

        local buttons = {}

        local function Select(index)
            local optionIndex = 1
            while optionIndex <= total do
                Client.SetSettingsRadio(buttons[optionIndex], optionIndex == index)
                optionIndex = optionIndex + 1
            end
        end

        local index = 1
        while index <= total do
            local option = options[index]
            -- Captured per row: `index` is the loop variable and the closure
            -- below outlives this iteration.
            local rowIndex = index
            local rowValue = option.value
            local rowLeft = left
            local rowWidth = TEXT_WIDTH - NOTE_INDENT * 2
            if inlineWidth then
                rowLeft = left + (index - 1) * inlineWidth
                rowWidth = inlineWidth - CHECKBOX_LABEL_GAP
            end
            local button = Client.CreateSettingsRadio(page.parent,
                WidgetName(key) .. "Option" .. tostring(index),
                option.label, rowLeft, page.y, rowWidth,
                function()
                    Store(key, rowValue)
                    Select(rowIndex)
                    page.Refresh()
                end)
            buttons[index] = button
            page.Add(button)
            if not inlineWidth then
                page.y = page.y - CHECKBOX_ADVANCE
                if option.note then
                    page.Body(option.note, NOTE_INDENT * 2)
                end
            end
            index = index + 1
        end
        if advance then
            page.y = page.y - advance
        else
            if inlineWidth then
                page.y = page.y - CHECKBOX_ADVANCE
            end
            if note then
                page.Body(note, NOTE_INDENT)
            end
            page.y = page.y - ROW_GAP
        end

        page.Sync(function()
            local stored = Setting(key)
            local selected = 0
            local syncIndex = 1
            while syncIndex <= total do
                if options[syncIndex].value == stored then
                    selected = syncIndex
                end
                syncIndex = syncIndex + 1
            end
            -- A stored value no option names -- an older build's setting, or a
            -- hand-edited file -- leaves every row clear rather than picking
            -- one for the player and writing that choice back.
            Select(selected)
        end)
        return buttons
    end

    -- One setting, several mutually exclusive values, as a titled dropdown:
    -- page.Radio's contract (same `options` shape, the stored setting is the
    -- single source of truth) in one row instead of one row per value. Always
    -- Client.CreateSettingsDropdown, under either host: it draws the game
    -- settings window's own dropdown art, which unrealUI's flat
    -- U.CreateDropdown does not, and it can draw an option's `icon` (a
    -- language flag) before its label. It hands back SetPoint / SetValue and a
    -- uuiSetShown, the contract both hosts show and hide it through.
    -- `binding`, optional: { get = fn, set = fn(value) } for a value that is
    -- not a config key (the addon's language).
    page.Dropdown = function(key, title, options, width, binding)
        if title then
            page.Body(title)
        end
        local function Current()
            if binding then
                return binding.get()
            end
            return Setting(key)
        end
        width = width or DROPDOWN_WIDTH
        local items = {}
        local index = 1
        while index <= table.getn(options) do
            items[index] = { value = options[index].value, text = options[index].label,
                icon = options[index].icon }
            index = index + 1
        end
        local function OnChange(value)
            if binding then
                binding.set(value)
            else
                Store(key, value)
            end
            page.Refresh()
        end
        local control = Client.CreateSettingsDropdown(page.parent, WidgetName(key),
            width, items, OnChange)
        if not control then
            return nil
        end
        -- Flush left under its title (user request, 2026-11-30): the bed's
        -- overhang is all soft shadow, so its rim lines up with the text.
        control.SetPoint("TOPLEFT", page.parent, "TOPLEFT", 0, page.y)
        page.Add(control)
        page.y = page.y - DROPDOWN_HEIGHT - ROW_GAP
        page.Sync(function()
            control.SetValue(Current(), false)
        end)
        return control
    end

    -- An action rather than a setting: it runs something once and stores
    -- nothing, so unlike Checkbox/Radio/Slider it registers no sync closure
    -- and has no value to open on. `key` still names the widget so the same
    -- collision-free, hyphen-free naming rule applies.
    --
    -- The handler is handed the button back, so an action that wants to report
    -- what it did can relabel itself without the page having to hold a
    -- reference for it.
    page.Button = function(key, text, onClick, width, layout)
        layout = layout or {}
        local left = type(layout.left) == "number" and layout.left or 0
        local height = type(layout.height) == "number" and layout.height or BUTTON_HEIGHT
        local advance = type(layout.advance) == "number" and layout.advance
            or (height + ROW_GAP)
        -- Declared before the creator call so the click closure can capture it
        -- as an upvalue and hand the button to its own handler.
        local button
        button = Client.CreateSettingsButton(page.parent, WidgetName(key),
            text, left, page.y, width or BUTTON_WIDTH, height,
            function()
                if type(onClick) == "function" then
                    onClick(button)
                end
            end)
        if not button then
            return nil
        end
        page.Add(button)
        page.y = page.y - advance
        return button
    end

    -- The exact scriptless native EditBox contract established by
    -- widgets.editbox_minimal_search.v1. The field itself owns no scripts;
    -- callers submit through a separate Button.
    page.Input = function(key, left, width, advance)
        local control = Client.CreateSettingsEditBox(page.parent, WidgetName(key),
            left or 0, page.y, width, SY(25))
        page.Add(control)
        page.y = page.y - (type(advance) == "number" and advance or SY(29))
        return control
    end

    -- The settings header's search field (user request, 2026-11-27): the
    -- compatibility layer's own on both hosts, a real EditBox so that any
    -- language can be typed. onChange(text) runs on every typed or cleared
    -- change; onTyping(typing), when given, as the field gains and loses focus.
    page.Search = function(key, width, placeholder, onChange, advance, left, onTyping)
        local control = Client.CreateSettingsSearchField(page.parent,
            WidgetName(key), left or 0, page.y, width, placeholder, onChange,
            function(typing)
                Settings:OnSearchTyping(typing)
                if type(onTyping) == "function" then
                    onTyping(typing)
                end
            end)
        page.Add(control)
        page.y = page.y - (type(advance) == "number" and advance or MOB_SEARCH_ADVANCE)
        return control
    end

    -- The real unrealUI component is used when that addon hosts this page.
    -- Standalone uses Client.CreateSettingsSlider, the imported equivalent in
    -- the compatibility layer. Both expose the same current/SetPoint/SetValue
    -- surface, so binding and live application stay host-independent.
    page.Slider = function(key, text, minimum, maximum, step, onLive, layout)
        local createSlider = HostComponent("CreateSlider") or Client.CreateSettingsSlider
        if type(createSlider) ~= "function" then
            return nil
        end

        local liveEntry
        local function Apply(value)
            if type(value) ~= "number" then
                return
            end
            if Setting(key) ~= value then
                Store(key, value)
            end
            if liveEntry then
                liveEntry.last = value
            end
            if type(onLive) == "function" then
                onLive(value)
            end
        end

        layout = layout or {}
        local width = type(layout.width) == "number" and layout.width or SX(260)
        local left = type(layout.left) == "number" and layout.left or 0
        local advance = type(layout.advance) == "number" and layout.advance or SLIDER_ADVANCE
        local slider = createSlider(page.parent, {
            name = WidgetName(key),
            text = text,
            width = width,
            min = minimum,
            max = maximum,
            step = step,
            value = Setting(key),
            onChange = Apply,
        })
        if not slider then
            return nil
        end
        slider.SetPoint("TOPLEFT", page.parent, "TOPLEFT", left, page.y - SY(18))
        page.Add(slider)
        page.y = page.y - advance

        liveEntry = { key = key, control = slider, onLive = onLive,
            last = slider.current, parent = page.parent }
        -- One binding per setting: a rebuilt slider replaces the one an earlier
        -- build of the same setting left behind, so a stale control is never
        -- read back into the store alongside the live one.
        local existing = table.getn(Settings.liveSliders)
        while existing >= 1 do
            if Settings.liveSliders[existing].key == key then
                table.remove(Settings.liveSliders, existing)
            end
            existing = existing - 1
        end
        table.insert(Settings.liveSliders, liveEntry)
        page.Sync(function()
            local value = Setting(key)
            slider.SetValue(value)
            liveEntry.last = slider.current
        end)
        return slider
    end

    -- Greys out a checkbox whose option does not apply right now. Driven from
    -- a page.Sync closure, so it follows the setting it depends on every time
    -- that setting changes (page.Radio refreshes the page) and on every open.
    page.SetCheckboxEnabled = function(box, enabled)
        if not box then
            return
        end
        if box.uuiParts and type(box.SetEnabled) == "function" then
            box.SetEnabled(enabled and true or false)
        else
            Client.SetSettingsCheckboxEnabled(box, enabled)
        end
    end

    page.Refresh = function()
        local index = 1
        local total = table.getn(page.syncs)
        while index <= total do
            page.syncs[index]()
            index = index + 1
        end
    end

    return page
end

-- The page ------------------------------------------------------------------
--
-- The contract is unrealUI's (modules/settings.lua, RegisterSettingsTab):
-- build(parent) returns the array of regions the page owns, and optionally a
-- refresh function that runs every time the page is opened. The standalone
-- window honours the same contract, so this builder never learns which host
-- called it -- it is handed a parent frame and anchors everything to that.
--
-- The page is four sections (General, Quest dialogue, Mob tracking, Import),
-- each built by its own function below. Where they are switched is the host's
-- business: the standalone window has no sidebar, so it gets them under an
-- internal tab strip; unrealUI's sidebar already is a list of pages, so it gets
-- an "UnrealQuest" submenu with one page per section and no strip at all.

-- The height a section may fill. unrealUI can hand a builder a panel much
-- taller than the standalone 428px content box; a host that reports less
-- (or nothing) is held to that box.
local function AvailableHeight(parent)
    -- unrealUI's canvas frame is TALLER than the box the player actually sees,
    -- because that window fits its pages by scale. Sizing to the parent there
    -- is what gave this page a scrollbar, so the host is asked for the height
    -- that fits (user request, 2026-09-23: this page must not scroll).
    local host = Settings.shared or UnrealUI()
    if host and type(host.GetIntegratedSettingsPageHeight) == "function" then
        local ok, visible = pcall(host.GetIntegratedSettingsPageHeight)
        if ok and type(visible) == "number" and visible >= CONTENT_HEIGHT then
            return visible
        end
    end
    local height = Client.GetObjectHeight(parent)
    if type(height) ~= "number" or height < CONTENT_HEIGHT then
        return CONTENT_HEIGHT
    end
    return height
end

-- The width of the creature finder's search row, band and table: the page's
-- own width less the 12px right inset every page text keeps (TEXT_WIDTH's
-- rule), never narrower than MOB_LIST_WIDTH. unrealUI scales a sibling page
-- to fit its box by width, so the page frame's width is the drawn width there
-- too; it is only the HEIGHT that overstates the visible area (AvailableHeight).
local function MobListWidth(parent)
    -- The mobile full-screen page: the scaled list width, centred by the
    -- section (MobListLeft) rather than stretched over the whole screen.
    if LAYOUT_X ~= 1 then
        return math.min(MOB_LIST_WIDTH, CONTENT_WIDTH)
    end
    local width = Client.GetObjectWidth(parent)
    if type(width) ~= "number" then
        return MOB_LIST_WIDTH
    end
    width = math.floor(width) - (CONTENT_WIDTH - TEXT_WIDTH)
    if width < MOB_LIST_WIDTH then
        return MOB_LIST_WIDTH
    end
    return width
end

-- Where the creature finder's block starts: centred in the content box on the
-- mobile full-screen page (user request, 2026-11-29), at the left edge on
-- desktop and under unrealUI.
local function MobListLeft(listWidth)
    if LAYOUT_X == 1 then
        return 0
    end
    local left = math.floor((CONTENT_WIDTH - listWidth) / 2)
    if left < 0 then
        return 0
    end
    return left
end

-- The General section: every stored option.
-- The caller has already put the cursor where the section starts and filed
-- the widget group its regions go into.
local function BuildGeneralSection(page)
    -- The tracker opacity and rare-alert range sliders share one row. The
    -- three alert ranks and the three tracker filters use the two compact rows
    -- beneath, the ranks packed three-across into one column.
    --
    -- The page is within a PIXEL of the fixed 428px content box both hosts
    -- hand it (the smoke test measures it), and neither host scrolls, so a new
    -- heading plus a row of its own would have pushed its own controls off the
    -- bottom -- silently, which is what the height check exists to prevent. A
    -- The sliders need 52px here and the two checkbox rows need 36px. The world
    -- map heading below is enough separation without another 16px rule, keeping
    -- the complete page inside the fixed content box (guarded below and in smoke).
    --
    -- The alert is three switches, one per rank it can raise -- rares, rare
    -- elites, bosses -- and they sit in the right-hand column directly under
    -- the alert distance slider, so the whole alert reads as one block. There
    -- is no master switch above them and no room for one: unticking all three
    -- IS the alert off, which is exactly what "/uq rare off" writes, so the
    -- row can never show a rank as tracked while something else silences it.
    -- Their labels are single words on purpose -- three controls share the
    -- width one normally takes, and a wrapped label here would run into the
    -- row below.
    --
    -- The sound kit remains on "/uq rare" because it has to be AUDITIONED: an
    -- unknown SoundEntries kit name is silent rather than an error here.
    local rowTop = page.y
    -- On mobile the same slider drives the compact panel and the map drawer,
    -- which stand in for the window.
    local mobileTracker = Client.IsMobile()
    page.Slider(mobileTracker and "trackerMobileOpacity" or "trackerBackgroundOpacity",
        UQ.L("SETTINGS_TRACKER_OPACITY"), 0, 100, 1,
        function(value)
            if mobileTracker then
                local mobile = UQ:GetModule("MobileTracker")
                if mobile then
                    mobile:ApplyBackgroundOpacity(value)
                end
                return
            end
            local tracker = UQ:GetModule("TrackerFrame")
            if tracker then
                tracker:ApplyBackgroundOpacity(value)
            end
        end, { width = SX(160), advance = 0 })
    page.y = rowTop
    -- The right-hand column of the three rows below starts here.
    local column = SX(250)
    page.Slider("rareAlertRange", UQ.L("SETTINGS_RARE_ALERT_RANGE"), 20, 500, 1,
        nil, { left = column, width = SX(160), advance = SY(52) })

    page.Checkbox("trackerCurrentZoneOnly", UQ.L("SETTINGS_TRACKER_CURRENT_ZONE"),
        nil, { width = SX(230), advance = 0 })
    page.Checkbox("rareAlertRares", UQ.L("SETTINGS_RARE_ALERT_RARES"),
        nil, { left = column, width = RANK_LABEL_WIDTH, advance = 0 })
    page.Checkbox("rareAlertElites", UQ.L("SETTINGS_RARE_ALERT_ELITES"),
        nil, { left = column + RANK_COLUMN, width = RANK_LABEL_WIDTH, advance = 0 })
    page.Checkbox("rareAlertBosses", UQ.L("SETTINGS_RARE_ALERT_BOSSES"),
        nil, { left = column + RANK_COLUMN * 2,
               width = TEXT_WIDTH - (column + RANK_COLUMN * 2) - CHECKBOX_LABEL_GAP,
               advance = CHECKBOX_ADVANCE })
    local row2Top = page.y
    page.Checkbox("trackerHideUnstartedQuests", UQ.L("SETTINGS_TRACKER_HIDE_UNSTARTED"),
        nil, { width = SX(230), advance = 0 })
    page.y = row2Top
    page.Checkbox("trackerProgressBar", UQ.L("SETTINGS_TRACKER_PROGRESS_BAR"),
        nil, { left = column, width = TEXT_WIDTH - column, advance = CHECKBOX_ADVANCE })
    local row3Top = page.y
    -- Mobile without unrealUI only (its edit mode moves the tracker there), in
    -- the free half of this row: no extra height.
    local holdMove = Client.IsMobile() and not Client.HasUnrealUIMobileMovers()
    local isMobile = Client.IsMobile()
    page.Checkbox("trackerNearestFirst", UQ.L("SETTINGS_TRACKER_NEAREST_FIRST"),
        nil, { width = SX(230), advance = isMobile and 0 or CHECKBOX_ADVANCE })
    if isMobile then
        page.y = row3Top
        page.Checkbox(holdMove and "trackerMobileHoldMove" or "trackerMobileCompact",
            holdMove and UQ.L("SETTINGS_TRACKER_HOLD_MOVE") or UQ.L("SETTINGS_TRACKER_MOBILE_COMPACT"),
            nil, { left = column, width = TEXT_WIDTH - column, advance = CHECKBOX_ADVANCE })
    end
    -- Without unrealUI that half is taken: one more row, on a window whose
    -- world map half has its own tab.
    if holdMove then
        page.Checkbox("trackerMobileCompact", UQ.L("SETTINGS_TRACKER_MOBILE_COMPACT"),
            nil, { width = TEXT_WIDTH - CHECKBOX_LABEL_GAP, advance = CHECKBOX_ADVANCE })
    end

    -- The addon's language (user request, 2026-11-29: a dropdown here instead
    -- of the header flags), only in the standalone window: with unrealUI the
    -- language is set there and UQ.SetLanguage refuses a second writer. Each
    -- entry starts with its ASCII code, so a player who landed in a language
    -- the client font cannot draw still finds the way back. Text already on
    -- screen is not retranslated: the chat line asks for a /reload, printed
    -- in the language just chosen.
    if LanguageInPage() then
        page.Gap(ROW_GAP)
        local options = {}
        local languages = UQ.GetLanguages()
        local index = 1
        while index <= table.getn(languages) do
            local entry = languages[index]
            -- The flag before the text; a language without artwork keeps
            -- the ASCII code alone (UQ.FlagTexture returns nil).
            options[index] = { value = entry.code, label = entry.short .. "  " .. entry.label,
                icon = UQ.FlagTexture(entry.code) }
            index = index + 1
        end
        page.Dropdown("language", UQ.L("SETTINGS_LANGUAGE"), options, nil, {
            get = function()
                return UQ.GetLanguage()
            end,
            set = function(code)
                if not UQ.SetLanguage(code) then
                    return
                end
                UQ:Print(UQ.L("SETTINGS_LANGUAGE_CHANGED", UQ.GetLanguageLabel(code)))
                UQ:Print(UQ.L("SETTINGS_LANGUAGE_RELOAD"))
            end,
        })
    end
end

-- The world map half of General: a section of its own only on the mobile
-- full-screen window (SPLIT_WORLD_MAP), where its own "World map" tab names
-- it and no heading is drawn; under General otherwise.
local function BuildWorldMapSection(page)
    if SPLIT_WORLD_MAP then
        page.Gap(TAB_TOP_GAP)
    else
        page.Heading(UQ.L("SETTINGS_HEADING_WORLD_MAP"), SY(7))
    end
    local column = SX(250)

    -- Two presentations of one scene, each its own switch: dots, areas, both
    -- or neither. Map/WorldMapPins.lua carries both settings into its view
    -- signature, so ticking one repaints the map on the next refresh with
    -- nothing here to notify.
    --
    -- Areas (the default) on the left, Dots on the right, and "Show all
    -- areas" on its own line beneath them, 6px further down so the two rows
    -- read apart. Areas and "Show all areas" sit on the page's left edge like
    -- every other switch, not indented under the title (user request,
    -- 2026-09-27). No notes: the page is a fixed, non-scrolling 428px box.
    page.Body(UQ.L("SETTINGS_MAP_OBJECTIVE_STYLE"))
    local styleWidth = RADIO_INLINE_WIDTH - CHECKBOX_LABEL_GAP
    page.Checkbox("mapObjectiveAreas", UQ.L("SETTINGS_MAP_STYLE_AREAS"), nil,
        { width = styleWidth, advance = 0 })
    page.Checkbox("mapObjectiveDots", UQ.L("SETTINGS_MAP_STYLE_DOTS"), nil,
        { left = RADIO_INLINE_WIDTH, width = styleWidth,
          advance = CHECKBOX_ADVANCE + SY(6) })
    -- Only means anything with areas drawn, so it is greyed out without them;
    -- page.Checkbox refreshes the page on every click, which re-runs this.
    -- "Hide markers while dragging the map" shares this row's right column,
    -- so the fixed box grows by nothing.
    local showAllAreas = page.Checkbox("mapShowAllAreas",
        UQ.L("SETTINGS_MAP_SHOW_ALL_AREAS"), nil,
        { width = PAIR_COLUMN_RIGHT - CHECKBOX_LABEL_GAP, advance = 0 })
    page.Checkbox("mapHideMarkersOnMove", UQ.L("SETTINGS_MAP_HIDE_ON_MOVE"), nil,
        { left = PAIR_COLUMN_RIGHT, width = TEXT_WIDTH - PAIR_COLUMN_RIGHT,
          advance = CHECKBOX_ADVANCE + ROW_GAP })
    page.Sync(function()
        page.SetCheckboxEnabled(showAllAreas, Setting("mapObjectiveAreas") and true or false)
    end)

    page.Slider("mapObjectiveDotScale", UQ.L("SETTINGS_MAP_DOT_SIZE"), 50, 150, 1,
        function()
            local worldMapPins = UQ:GetModule("WorldMapPins")
            if worldMapPins then
                worldMapPins:ApplyObjectiveDotSize()
            end
        end, { width = SX(160), advance = 0 })

    page.Slider("minimapObjectiveDotScale", UQ.L("SETTINGS_MINIMAP_DOT_SIZE"), 50, 150, 1,
        function()
            local minimapPins = UQ:GetModule("MinimapPins")
            if minimapPins then
                minimapPins:ApplyObjectiveDotSize()
            end
        end, { left = column, width = SX(160) })

    -- Nine noteless switches, paired two to a line down five rows. Every row
    -- is written the same way -- left control with `advance = 0`, right
    -- control with the row's advance -- so the cursor alone decides where each
    -- row sits. No row rewinds page.y: a hand-set cursor is what let two
    -- controls be placed at the same Y and drawn on top of each other.
    --
    -- Both columns are fixed. The left one owns 0..PAIR_COLUMN_RIGHT, which is
    -- what the longest of the four translations needs on one line ("Garder la
    -- fleche du joueur au-dessus des marqueurs"), and the right one starts at
    -- PAIR_COLUMN_RIGHT for every row, so the second column reads as a column.
    -- It is wider than the 250 the rare-alert ranks use above, because that row
    -- packs three controls into one column and this one pairs long labels; the
    -- heading between them separates the two sections.
    --
    -- Notes on this page are kept to one line, and these rows carry none: both
    -- hosts hand the page a fixed 428px box that neither of them scrolls.
    local pairWidth = PAIR_COLUMN_RIGHT - CHECKBOX_LABEL_GAP
    local rightWidth = TEXT_WIDTH - PAIR_COLUMN_RIGHT

    page.Checkbox("mapClusterTooltips", UQ.L("SETTINGS_MAP_CLUSTER"), nil,
        { width = pairWidth, advance = 0 })
    page.Checkbox("navigatorEnabled", UQ.L("SETTINGS_NAVIGATOR"), nil,
        { left = PAIR_COLUMN_RIGHT, width = rightWidth, advance = CHECKBOX_ADVANCE })

    page.Checkbox("translateQuestTitles", UQ.L("SETTINGS_TRANSLATE_QUEST_TITLES"), nil,
        { width = pairWidth, advance = 0 })
    page.Checkbox("showLowLevelQuests", UQ.L("SETTINGS_LOW_LEVEL_QUESTS"), nil,
        { left = PAIR_COLUMN_RIGHT, width = rightWidth, advance = CHECKBOX_ADVANCE })

    page.Checkbox("minimapPinsClampEdge", UQ.L("SETTINGS_MINIMAP_CLAMP"), nil,
        { width = pairWidth, advance = 0 })
    page.Checkbox("announceObjectivesParty", UQ.L("SETTINGS_ANNOUNCE_PARTY"), nil,
        { left = PAIR_COLUMN_RIGHT, width = rightWidth, advance = CHECKBOX_ADVANCE })

    page.Checkbox("minimapPinsBelowArrow", UQ.L("SETTINGS_MINIMAP_ARROW_TOP"), nil,
        { width = pairWidth, advance = 0 })
    page.Checkbox("announceCompletedQuestsOnly", UQ.L("SETTINGS_ANNOUNCE_COMPLETE_ONLY"), nil,
        { left = PAIR_COLUMN_RIGHT, width = rightWidth, advance = CHECKBOX_ADVANCE })

    page.Checkbox("tooltipRespawnTimers", UQ.L("SETTINGS_TOOLTIP_RESPAWN"), nil,
        { width = pairWidth, advance = 0 })
    page.Checkbox("questLogRewards", UQ.L("SETTINGS_QUESTLOG_REWARDS"), nil,
        { left = PAIR_COLUMN_RIGHT, width = rightWidth, advance = CHECKBOX_ADVANCE })

    page.Checkbox("mobNavigatorEnabled", UQ.L("SETTINGS_MOB_NAVIGATOR"), nil,
        { width = pairWidth, advance = 0 })
    page.Checkbox("questRewardItemColors", UQ.L("SETTINGS_REWARD_QUALITY_COLORS"), nil,
        { left = PAIR_COLUMN_RIGHT, width = rightWidth, advance = CHECKBOX_ADVANCE })

    page.Checkbox("hideUnlearnedProfessionQuests", UQ.L("SETTINGS_HIDE_PROFESSION_QUESTS"), nil,
        { width = TEXT_WIDTH, advance = CHECKBOX_ADVANCE })
    page.Checkbox("questRoute", UQ.L("SETTINGS_QUEST_ROUTE"), nil,
        { width = TEXT_WIDTH, advance = CHECKBOX_ADVANCE })
    page.Checkbox("nameplateQuestIcon", UQ.L("SETTINGS_NAMEPLATE_QUEST_ICON"), nil,
        { width = pairWidth, advance = 0 })
    page.Checkbox("minimapFollowArrow", UQ.L("SETTINGS_MINIMAP_FOLLOW_ARROW"), nil,
        { left = PAIR_COLUMN_RIGHT, width = rightWidth, advance = CHECKBOX_ADVANCE })
    page.Checkbox("targetQuestIcon", UQ.L("SETTINGS_TARGET_QUEST_ICON"), nil,
        { width = pairWidth, advance = 0 })
    page.Checkbox("questRewardGearAdvisor", UQ.L("SETTINGS_REWARD_GEAR_ADVISOR"), nil,
        { left = PAIR_COLUMN_RIGHT, width = rightWidth,
          advance = CHECKBOX_ADVANCE + SY(4) })
end

-- The Import section: the server's completed-quest list, copied into the
-- quest history so map markers stop offering quests already turned in. The
-- status line is rewritten on every open, after every press and when the
-- server's answer lands (CompletedQuestImport.onChanged); ONE line is
-- reserved because the cursor cannot re-measure a rewritten line.
local function BuildImportSection(page)
    page.Gap(TAB_TOP_GAP)
    page.Heading(UQ.L("SETTINGS_HEADING_COMPLETED_QUESTS"))
    page.Body(UQ.L("SETTINGS_COMPLETED_DESCRIPTION"))
    local importStatus = page.Body(UQ.L("COMPLETED_SHORT_IDLE"), 0, 1)

    local importButton

    local function RefreshImportStatus()
        local importer = UQ:GetModule("CompletedQuestImport")
        if not importer then
            return
        end
        Client.SetSettingsBodyText(importStatus, importer:DescribeShort())
        Client.SetButtonLabel(importButton, importer:GetButtonLabel())
        Client.SetSettingsButtonEnabled(importButton, importer:IsButtonEnabled())
    end

    importButton = page.Button("completedQuestImport", UQ.L("COMPLETED_BUTTON_IMPORT"), function()
        local importer = UQ:GetModule("CompletedQuestImport")
        if not importer then
            return
        end
        importer:Press()
        RefreshImportStatus()
    end)

    page.Checkbox("completedQuestAutoImport", UQ.L("SETTINGS_COMPLETED_AUTO_IMPORT"))

    local importer = UQ:GetModule("CompletedQuestImport")
    if importer then
        importer.onChanged = RefreshImportStatus
    end
    page.Sync(RefreshImportStatus)
end

-- The Quest dialogue section: every option of the immersive dialogue, on a
-- page of its own so its controls no longer compete with General's fixed box
-- for a line. The theme is a dropdown: the theme choices as radio rows took a
-- line each, and inline columns overran the page width.
local function BuildDialogueSection(page)
    page.Gap(TAB_TOP_GAP)
    page.Checkbox("immersiveDialogue", UQ.L("SETTINGS_IMMERSIVE_DIALOGUE"))
    page.Checkbox("immersiveDialogueAllNpcs", UQ.L("SETTINGS_IMMERSIVE_DIALOGUE_ALL_NPCS"))
    page.Checkbox("dialogueHideInterface", UQ.L("SETTINGS_DIALOGUE_HIDE_INTERFACE"))
    page.Checkbox("dialogueKeyboard", UQ.L("SETTINGS_DIALOGUE_KEYBOARD"),
        UQ.L("SETTINGS_DIALOGUE_KEYBOARD_NOTE"))
    page.Checkbox("dialogueAutoQuest", UQ.L("SETTINGS_DIALOGUE_AUTO_QUEST"),
        UQ.L("SETTINGS_DIALOGUE_AUTO_QUEST_NOTE"))
    page.Dropdown("dialogueTheme", UQ.L("SETTINGS_DIALOGUE_THEME"), {
        { value = "minimal", label = UQ.L("SETTINGS_DIALOGUE_THEME_MINIMAL") },
        { value = "parchment", label = UQ.L("SETTINGS_DIALOGUE_THEME_PARCHMENT") },
        { value = "alliance", label = UQ.L("SETTINGS_DIALOGUE_THEME_ALLIANCE") },
        { value = "horde", label = UQ.L("SETTINGS_DIALOGUE_THEME_HORDE") },
        { value = "alliance-light", label = UQ.L("SETTINGS_DIALOGUE_THEME_ALLIANCE_LIGHT") },
        { value = "horde-light", label = UQ.L("SETTINGS_DIALOGUE_THEME_HORDE_LIGHT") },
    })
end

-- The Mob tracking section: the creature search, the tracked-creature band and
-- the paged results. `MobsShown` answers whether this section is the one on
-- screen, which only the caller knows -- on the tabbed page it is the internal
-- tab, as a page of unrealUI's submenu it always is. Returns the refresh
-- closure and the search field, which the caller's sync needs.
local function BuildMobSection(page, MobsShown)
    local parent = page.parent
    local RefreshMobResults

    -- Mob tracking ----------------------------------------------------------
    -- The settings header's search field, filtering as the player types: the
    -- results follow every typed or cleared letter, so there is no button.
    local listWidth = MobListWidth(parent)
    -- Every part of the block is placed from this edge, so the whole block
    -- moves together when it is centred.
    local listLeft = MobListLeft(listWidth)
    -- Relative to the block, like the row's own zone column.
    local zoneFieldLeft = listWidth - MOB_ZONE_FIELD_WIDTH
    Settings.mobListWidth = listWidth
    Settings.mobListLeft = listLeft

    page.Heading(UQ.L("SETTINGS_MOB_HEADING"), nil, listLeft)
    page.Body(UQ.L("SETTINGS_MOB_DESCRIPTION"), listLeft, 2)

    -- Creature name on the left, zone on the right of the same row (user
    -- request, 2026-11-27); both filter together.
    local searchRowTop = page.y
    local mobSearchInput = page.Search("mobSearchInput", zoneFieldLeft - MOB_FIELD_GAP,
        UQ.L("SETTINGS_MOB_NAME_SEARCH"), function(text)
            Settings.mobSearchQuery = type(text) == "string" and text or ""
            Settings.mobSearchPage = 1
            if type(RefreshMobResults) == "function" then
                RefreshMobResults()
            end
        end, 0, listLeft)
    Settings.mobSearchField = mobSearchInput

    -- The zone field completes from the zones the finder's creatures spawn
    -- in: a drop-down of matches under it while its text is a partial name,
    -- picked by click, or by Enter/Tab on the field's first suggestion.
    local zoneInput, zoneSuggestions
    local function ApplyZone(text, suggest)
        Settings.mobZoneQuery = type(text) == "string" and text or ""
        Settings.mobSearchPage = 1
        local database = UQ:GetModule("Database")
        local entries = nil
        if suggest and database and Settings.mobZoneQuery ~= "" then
            entries = database:SuggestMobZones(Settings.mobZoneQuery, MOB_ZONE_SUGGESTIONS)
            -- A name already typed in full needs no completing.
            if table.getn(entries) == 1
                and string.lower(entries[1]) == string.lower(Settings.mobZoneQuery) then
                entries = nil
            end
        end
        Client.SetSettingsSuggestions(zoneSuggestions, entries)
        if type(RefreshMobResults) == "function" then
            RefreshMobResults()
        end
    end
    local function PickZone(text)
        Client.EndSearchFieldTyping()
        Client.SetSearchFieldText(zoneInput, text)
        ApplyZone(text, false)
    end
    zoneInput = page.Search("mobZoneInput", MOB_ZONE_FIELD_WIDTH,
        UQ.L("SETTINGS_MOB_ZONE_SEARCH"), function(text)
            ApplyZone(text, true)
        end, MOB_SEARCH_ADVANCE, listLeft + zoneFieldLeft, function(typing)
            if not typing then
                Client.SetSettingsSuggestions(zoneSuggestions, nil)
            end
        end)
    Client.SetSearchFieldAccept(zoneInput, function()
        local first = Client.GetSettingsSuggestions(zoneSuggestions)[1]
        if type(first) == "string" then
            Client.SetSearchFieldText(zoneInput, first)
            ApplyZone(first, false)
        end
    end)
    Settings.mobZoneField = zoneInput
    -- Hangs under the zone field; placed without moving the page cursor.
    zoneSuggestions = page.Add(Client.CreateSettingsSuggestionList(parent,
        WidgetName("mobZoneSuggestions"), listLeft + zoneFieldLeft,
        searchRowTop - MOB_SEARCH_FIELD_HEIGHT - 1, MOB_ZONE_FIELD_WIDTH,
        MOB_ZONE_SUGGESTIONS, PickZone))
    Settings.mobZoneSuggestions = zoneSuggestions

    -- The tracked creature, in its own band between the search field and the
    -- results rather than as a row inside them.
    --
    -- Tracking is single-select, so this band is also the whole of the state:
    -- it names what is tracked right now, and its cross is the way to stop.
    -- Neither depends on finding the creature in the list again -- the search
    -- that put it there may be several pages and one typed word away by the
    -- time the player wants it gone -- and taking another creature rewrites
    -- this line, which is what "tracking another one replaces it" looks like
    -- from the player's side.
    --
    -- Placed BEFORE the row count is computed, so its reserved height is one
    -- fewer result row rather than an overflow off the bottom of the host box.
    local trackedRowTop = page.y
    local accent = UQ.colors.accent
    local trackedPanel = page.Add(Client.CreateSettingsPanel(parent,
        listLeft, page.y - MOB_TRACKED_GAP, listWidth, MOB_TRACKED_HEIGHT,
        accent[1], accent[2], accent[3],
        MOB_TRACKED_FILL_ALPHA, MOB_TRACKED_BORDER_ALPHA))
    local trackedContentTop = page.y - MOB_TRACKED_GAP - MOB_TRACKED_INSET
    local trackedLabel = page.Add(Client.CreateSettingsHeading(parent, "",
        listLeft + MOB_TRACKED_TEXT_INDENT, trackedContentTop - MOB_TRACKED_TEXT_DROP))
    page.y = trackedContentTop
    local trackedClear = page.Button("mobTrackedClear", MOB_CLEAR_MARK,
        function()
            local pins = UQ:GetModule("NpcPins")
            local trackedId = pins and pins:GetTrackedMobId()
            if pins and trackedId then
                pins:SetMobTracked(trackedId, false)
                RefreshMobResults()
            end
        end, MOB_CLEAR_SIZE,
        { left = listLeft + listWidth - MOB_TRACKED_INSET - MOB_CLEAR_SIZE,
          height = MOB_CLEAR_SIZE,
          -- Past the cross, past the panel's lower inset, then the gap: the
          -- cursor has to clear the panel itself, not just the control on it.
          advance = MOB_CLEAR_SIZE + MOB_TRACKED_INSET + MOB_TRACKED_GAP })
    Client.SetButtonLabel(trackedClear, MOB_CLEAR_MARK,
        MOB_CLEAR_RED, MOB_CLEAR_GREEN, MOB_CLEAR_BLUE)
    -- The cross is a named widget; the line beside it is a FontString, which
    -- has no name on this client. Published so the offline test can read what
    -- the band actually says.
    Settings.mobTrackedLabel = trackedLabel
    Settings.mobTrackedPanel = trackedPanel

    -- unrealUI can hand this builder a panel much taller than the standalone
    -- 428px content box. Fill whichever host is actually drawing the page,
    -- leaving only the paging row and a small bottom margin unused.
    local availableHeight = AvailableHeight(parent)
    local mobRowsPerPage = math.floor((availableHeight + page.y
        - MOB_TABLE_GAP - MOB_STATUS_ADVANCE - MOB_PAGING_ADVANCE
        - MOB_BOTTOM_MARGIN)
        / MOB_ROW_ADVANCE) - MOB_RESERVED_ROWS
    if mobRowsPerPage < MOB_MIN_ROWS_PER_PAGE then
        mobRowsPerPage = MOB_MIN_ROWS_PER_PAGE
    end
    mobRowsPerPage = mobRowsPerPage + MOB_EXTRA_ROWS
    Settings.mobRowsPerPage = mobRowsPerPage
    Settings.pageAvailableHeight = availableHeight

    -- The results are a plain table (Client.CreateSettingsListRow): touching
    -- rows, every second one striped, no button chrome per line.
    local mobRows = {}
    local rowIndex = 1
    while rowIndex <= mobRowsPerPage do
        local capturedIndex = rowIndex
        local line = Client.CreateSettingsListRow(parent,
            WidgetName("mobResult" .. tostring(rowIndex)), listLeft, page.y,
            listWidth, MOB_ROW_HEIGHT,
            rowIndex - math.floor(rowIndex / 2) * 2 == 0,
            function()
                local row = mobRows[capturedIndex]
                local record = row and row.record
                local pins = UQ:GetModule("NpcPins")
                Client.SetSettingsSuggestions(Settings.mobZoneSuggestions, nil)
                if record and pins then
                    pins:SetMobTracked(record.unitId,
                        not pins:IsMobTracked(record.unitId))
                    RefreshMobResults()
                end
            end)
        -- The zone column starts under the zone field's text.
        Client.SetSettingsListRowColumn(line, zoneFieldLeft + 6, MOB_ZONE_FIELD_WIDTH)
        page.Add(line)
        page.y = page.y - MOB_ROW_ADVANCE
        mobRows[rowIndex] = { button = line, record = nil }
        rowIndex = rowIndex + 1
    end
    page.Gap(MOB_TABLE_GAP)

    -- The result/page counter sits directly above the paging row it describes,
    -- under the results it counts. One reserved line, because its text is
    -- rewritten at runtime and everything below was placed from this height.
    local resultStatus = page.Body(UQ.L("SETTINGS_MOB_READY"), listLeft, 1)

    -- Pagination centred under the table: previous arrow, "page / pages",
    -- next arrow (Client.CreateSettingsPager).
    local pager = page.Add(Client.CreateSettingsPager(parent,
        WidgetName("mobPager"), listLeft, page.y, listWidth, MOB_PAGER_HEIGHT,
        function()
            if Settings.mobSearchPage > 1 then
                Settings.mobSearchPage = Settings.mobSearchPage - 1
                RefreshMobResults()
            end
        end,
        function()
            Settings.mobSearchPage = Settings.mobSearchPage + 1
            RefreshMobResults()
        end))
    page.y = page.y - MOB_PAGING_ADVANCE

    -- A creature's name as both surfaces say it: the name, then its level range
    -- when the data has one. `units[id].lvl` is a STRING here and may be a
    -- range, so it is printed rather than compared (docs/WORLD-DATA-NOTES.md).
    --
    -- NPC_DETAIL_LEVEL already carries its own parentheses in all four
    -- languages, so nothing is added around it here: doing that is what drew
    -- "Bayne ((level 10))".
    local function MobDisplayName(record)
        if type(record.level) == "string" and record.level ~= "" then
            return record.name .. " " .. UQ.L("NPC_DETAIL_LEVEL", record.level)
        end
        return record.name
    end

    -- Where to tell the player the tracked creature is.
    --
    -- The zone they are standing in wins when the creature is recorded there,
    -- because then the answer is "here" and that is the most useful thing the
    -- line can say. Otherwise the zone holding the most of its spawns wins.
    -- Only one zone is named: the band is a summary, and the maps are where
    -- every recorded spawn is already drawn.
    --
    -- `filterAreas` (the zone field's selection, an areaId set) wins over
    -- both: under a zone filter, a row names the zone it was found by.
    local function MobZoneName(database, unitId, filterAreas, playerAreaId)
        local zones = database:GetUnitZones(unitId)
        local total = table.getn(zones)
        if total == 0 then
            return nil
        end
        local index
        if filterAreas then
            index = 1
            while index <= total do
                if filterAreas[zones[index].areaId] then
                    return zones[index].name
                end
                index = index + 1
            end
        end
        if playerAreaId == nil then
            local mapContext = UQ:GetModule("MapContext")
            playerAreaId = mapContext and mapContext:GetCurrentZoneView()
        end
        index = 1
        while index <= total do
            if zones[index].areaId == playerAreaId then
                return zones[index].name
            end
            index = index + 1
        end
        return zones[1].name
    end

    RefreshMobResults = function()
        local database = UQ:GetModule("Database")
        local pins = UQ:GetModule("NpcPins")
        local matches = database and database:SearchMobsByName(
            Settings.mobSearchQuery, Settings.mobZoneQuery) or {}
        local total = table.getn(matches)
        local pages = math.ceil(total / mobRowsPerPage)
        if pages < 1 then pages = 1 end
        if Settings.mobSearchPage < 1 then
            Settings.mobSearchPage = 1
        elseif Settings.mobSearchPage > pages then
            Settings.mobSearchPage = pages
        end

        -- The band above the results. Shown only while something is tracked,
        -- and only on this tab: ApplyInternalTab shows every mob widget as a
        -- block before calling this, so hiding it again here is what keeps an
        -- empty band off the page.
        local trackedId = pins and pins:GetTrackedMobId()
        local trackedRecord = trackedId and database
            and database:GetMobSearchRecord(trackedId)
        if trackedRecord and MobsShown() then
            local zone = MobZoneName(database, trackedId)
            local banner
            if zone then
                banner = UQ.L("SETTINGS_MOB_TRACKED_ROW_ZONE",
                    MobDisplayName(trackedRecord), zone)
            else
                banner = UQ.L("SETTINGS_MOB_TRACKED_ROW",
                    MobDisplayName(trackedRecord))
            end
            Client.SetSettingsBodyText(trackedLabel, banner)
            SetRegionShown(trackedPanel, true)
            SetRegionShown(trackedLabel, true)
            SetRegionShown(trackedClear, true)
        else
            Client.SetSettingsBodyText(trackedLabel, "")
            SetRegionShown(trackedPanel, false)
            SetRegionShown(trackedLabel, false)
            SetRegionShown(trackedClear, false)
        end

        local trackedCount = pins and pins:GetTrackedMobCount() or 0
        Client.SetSettingsBodyText(resultStatus, UQ.L("SETTINGS_MOB_RESULTS",
            tostring(total), tostring(Settings.mobSearchPage), tostring(pages),
            tostring(trackedCount)))

        -- Read once for the page, not once per row.
        local filterAreas = database and database:MatchMobZones(Settings.mobZoneQuery)
        local mapContext = UQ:GetModule("MapContext")
        local playerAreaId = mapContext and mapContext:GetCurrentZoneView() or false
        local first = (Settings.mobSearchPage - 1) * mobRowsPerPage + 1
        local index = 1
        while index <= mobRowsPerPage do
            local row = mobRows[index]
            local record = matches[first + index - 1]
            row.record = record
            if record then
                local tracked = pins and pins:IsMobTracked(record.unitId)
                local action = UQ.L(tracked and "QUESTLOG_BUTTON_UNTRACK"
                    or "QUESTLOG_BUTTON_TRACK")
                Client.SetSettingsListRow(row.button, MobDisplayName(record),
                    action, tracked,
                    MobZoneName(database, record.unitId, filterAreas, playerAreaId))
                if MobsShown() then
                    SetRegionShown(row.button, true)
                end
            else
                Client.SetSettingsListRow(row.button, "", "", false)
                SetRegionShown(row.button, false)
            end
            index = index + 1
        end

        Client.SetSettingsPager(pager, Settings.mobSearchPage, pages)
    end

    return RefreshMobResults, mobSearchInput, zoneInput
end

-- `section` nil builds the whole page, every section under the internal tab
-- strip: the standalone window, and an unrealUI without settings groups.
-- "general", "dialogue", "mobs" or "import" builds that section alone with no strip, for a page of
-- unrealUI's submenu, where the sidebar rows are the tabs.
function Settings:BuildPage(parent, section)
    if not parent then
        return {}, nil
    end
    if section ~= "general" and section ~= "dialogue" and section ~= "mobs"
        and section ~= "import" then
        section = nil
    end

    local page = NewPage(parent)
    -- A whole page replaces the live slider bindings; a section adds to them,
    -- because under the submenu the other section may already be built and
    -- bound, and dropping its sliders would stop them applying live.
    if not section then
        self.liveSliders = {}
    end
    local generalWidgets = {}
    local dialogueWidgets = {}
    local mobWidgets = {}
    local importWidgets = {}
    -- The mobile window's World map tab; empty and tabless otherwise.
    local mapWidgets = {}
    local generalTab, mapTab, dialogueTab, mobTab, importTab
    local RefreshMobResults, mobSearchInput, mobZoneInput

    -- The page draws no wordmark heading of its own: both hosts already title
    -- it with PageTitle -- the standalone window in its header (BuildWindow),
    -- unrealUI's Game Settings window in its page title (user request,
    -- 2026-09-23) -- so a heading here would show the same line twice.
    if self.host == "standalone" and not self.shared then
        -- No heading to sit under here, so the tab strip would otherwise butt
        -- right against the header rule. A little breathing room instead.
        page.Gap(SY(7))
    end

    local function MobsShown()
        if section then
            return section == "mobs"
        end
        return Settings.activePageTab == "mobs"
    end

    local function ShowGroup(widgets, shown)
        local index = 1
        while index <= table.getn(widgets) do
            SetRegionShown(widgets[index], shown)
            index = index + 1
        end
    end

    local function ApplyInternalTab(tab)
        if tab ~= "mobs" and tab ~= "dialogue" and tab ~= "import"
            and not (tab == "map" and mapTab) then
            tab = "general"
        end
        Settings.activePageTab = tab
        ShowGroup(generalWidgets, tab == "general")
        ShowGroup(mapWidgets, tab == "map")
        Client.SetSettingsTabSelected(mapTab, tab == "map")
        ShowGroup(dialogueWidgets, tab == "dialogue")
        ShowGroup(mobWidgets, tab == "mobs")
        ShowGroup(importWidgets, tab == "import")
        Client.SetSettingsTabSelected(generalTab, tab == "general")
        Client.SetSettingsTabSelected(dialogueTab, tab == "dialogue")
        Client.SetSettingsTabSelected(mobTab, tab == "mobs")
        Client.SetSettingsTabSelected(importTab, tab == "import")
        if tab == "mobs" and type(RefreshMobResults) == "function" then
            RefreshMobResults()
        end
    end

    if not section then
        -- Left to right; World map only on the mobile window (SPLIT_WORLD_MAP).
        local specs = {
            { "generalTab", UQ.L("SETTINGS_TAB_GENERAL"), "general" },
        }
        if SPLIT_WORLD_MAP then
            table.insert(specs, { "worldMapTab", UQ.L("SETTINGS_HEADING_WORLD_MAP"), "map" })
        end
        table.insert(specs, { "dialogueTab", UQ.L("SETTINGS_TAB_DIALOGUE"), "dialogue" })
        table.insert(specs, { "mobTrackingTab", UQ.L("SETTINGS_TAB_MOB_TRACKING"), "mobs" })
        table.insert(specs, { "importTab", UQ.L("SETTINGS_TAB_IMPORT"), "import" })
        -- Four tabs share the width equally. Five are sized to their labels
        -- (characters plus TAB_LABEL_PAD each): equal fifths are too narrow
        -- for the French and Russian labels at desktop width.
        local count = table.getn(specs)
        local widths, total, weight = {}, 0, 0
        local index = 1
        while index <= count do
            local _, letters = string.gsub(specs[index][2], "[^\128-\191]", "")
            widths[index] = letters + TAB_LABEL_PAD
            weight = weight + widths[index]
            index = index + 1
        end
        local room = TEXT_WIDTH - 6 * (count - 1)
        index = 1
        while index <= count do
            if count == 5 then
                widths[index] = math.floor(room * widths[index] / weight)
            else
                widths[index] = INTERNAL_TAB_WIDTH
            end
            index = index + 1
        end
        local slot, left = 0, 0
        local function Tab(key, label, tab)
            local width = widths[slot + 1]
            local created = page.Add(Client.CreateSettingsTab(parent,
                WidgetName(key), label, left, page.y,
                width, INTERNAL_TAB_HEIGHT,
                function() ApplyInternalTab(tab) end))
            slot = slot + 1
            left = left + width + 6
            -- Mobile: the label at its own, larger size (the later sweep
            -- leaves an already sized label alone).
            if created and LAYOUT_Y ~= 1 then
                local labels = Client.CollectFontStrings(created, 1)
                local height = math.max(MOBILE_TAB_TEXT * LAYOUT_Y, MOBILE_TAB_MIN_TEXT)
                local index = 1
                while index <= table.getn(labels) do
                    Client.SizeMobileJournalLabel(labels[index], height)
                    index = index + 1
                end
            end
            return created
        end
        local made = {}
        index = 1
        while index <= count do
            made[specs[index][3]] = Tab(specs[index][1], specs[index][2], specs[index][3])
            index = index + 1
        end
        generalTab, mapTab = made.general, made.map
        dialogueTab, mobTab, importTab = made.dialogue, made.mobs, made.import
        page.y = page.y - INTERNAL_TAB_ADVANCE
    end
    local contentTop = page.y

    local generalHeight = 0
    local mapHeight = 0
    if not section or section == "general" then
        page.Group(generalWidgets)
        BuildGeneralSection(page)
        if SPLIT_WORLD_MAP and not section then
            generalHeight = -page.y
            page.Group(mapWidgets)
            page.y = contentTop
            BuildWorldMapSection(page)
            mapHeight = -page.y
        else
            BuildWorldMapSection(page)
            generalHeight = -page.y
        end
    end

    local dialogueHeight = 0
    if not section or section == "dialogue" then
        page.Group(dialogueWidgets)
        page.y = contentTop
        BuildDialogueSection(page)
        dialogueHeight = -page.y
    end

    local mobHeight = 0
    if not section or section == "mobs" then
        page.Group(mobWidgets)
        page.y = contentTop
        RefreshMobResults, mobSearchInput, mobZoneInput = BuildMobSection(page, MobsShown)
        mobHeight = -page.y
    end

    local importHeight = 0
    if not section or section == "import" then
        page.Group(importWidgets)
        page.y = contentTop
        BuildImportSection(page)
        importHeight = -page.y
    end
    page.Group(nil)

    -- Each open also records which section the player is on, so /uq config
    -- returns to it under either host.
    if section == "general" or section == "dialogue" or section == "import" then
        page.Sync(function()
            Settings.activePageTab = section
        end)
    elseif section == "mobs" then
        page.Sync(function()
            Settings.activePageTab = "mobs"
            Client.SetSearchFieldText(mobSearchInput, Settings.mobSearchQuery)
            Client.SetSearchFieldText(mobZoneInput, Settings.mobZoneQuery)
            RefreshMobResults()
        end)
    else
        page.Sync(function()
            Client.SetSearchFieldText(mobSearchInput, Settings.mobSearchQuery)
            Client.SetSearchFieldText(mobZoneInput, Settings.mobZoneQuery)
            ApplyInternalTab(Settings.activePageTab)
        end)
    end

    -- unrealUI and the tabbed window do not scroll this page, so compare its largest section against
    -- the actual host height. The standalone fallback remains 428px; unrealUI
    -- can provide substantially more room and the mob rows consume it.
    local availableHeight = AvailableHeight(parent)
    self.sectionHeights = { general = generalHeight, map = mapHeight,
        dialogue = dialogueHeight, mobs = mobHeight, import = importHeight }
    self.pageHeight = generalHeight
    if mapHeight > self.pageHeight then
        self.pageHeight = mapHeight
    end
    if dialogueHeight > self.pageHeight then
        self.pageHeight = dialogueHeight
    end
    if mobHeight > self.pageHeight then
        self.pageHeight = mobHeight
    end
    if importHeight > self.pageHeight then
        self.pageHeight = importHeight
    end
    -- The shared window scrolls its pages; the two others cannot.
    if self.pageHeight > availableHeight and not self.shared then
        UQ:Warn(UQ.L("SETTINGS_WARN_PAGE_TOO_TALL",
            math.floor(self.pageHeight), math.floor(availableHeight)))
    end

    return page.widgets, page.Refresh
end

-- unrealUI updates its slider's `current` value from its own shared driver;
-- the standalone import exposes RefreshDrag for the same purpose. Comparing
-- that live display value here makes the setting and tracker texture follow
-- the thumb continuously, while the drag is still in progress.
function Settings:RefreshLiveSliders()
    local index = 1
    local total = table.getn(self.liveSliders)
    local checkedParent, parentHidden = false, false
    while index <= total do
        local entry = self.liveSliders[index]
        local control = entry.control
        -- This job runs every frame for the whole session, but a thumb can
        -- only move while its page is on screen. A page whose parent answers
        -- IsVisible false is skipped; a parent that cannot answer keeps the
        -- old always-on behaviour. One check per distinct parent per frame.
        local parent = entry.parent
        if parent ~= checkedParent then
            checkedParent = parent
            parentHidden = parent ~= nil and type(parent.IsVisible) == "function"
                and not Client.IsObjectVisible(parent)
        end
        if parentHidden then
            control = nil
        end
        if control and type(control.RefreshDrag) == "function" then
            control.RefreshDrag()
        end
        local value = control and control.current
        if type(value) == "number" and value ~= entry.last then
            entry.last = value
            Store(entry.key, value)
            if type(entry.onLive) == "function" then
                entry.onLive(value)
            end
        end
        index = index + 1
    end
end

-- Host resolution -----------------------------------------------------------

-- Once. Where unrealUI has settings groups, UnrealQuest is an "UnrealQuest"
-- submenu in its sidebar with one page per section (General, Quest dialogue,
-- Mob tracking, Import) --
-- the sidebar rows replace the internal tab strip. An unrealUI without
-- RegisterSettingsGroup gets the whole tabbed page as a single row instead.
-- The guard means a re-entered resolution cannot file a duplicate id and get
-- itself refused.
--
-- Both pages are placed explicitly `after` the group, so they sit under it
-- whatever unrealUI's default placement for a new entry is.
function Settings:RegisterWithUnrealUI(host)
    if self.registered then
        return true
    end

    if type(host.RegisterSettingsGroup) == "function" then
        -- `after = "profiles"` keeps the group last in the sidebar (unrealUI
        -- slots groups ahead of profiles by default); `defaultPage` opens
        -- General when the group is clicked. An unrealUI that predates the
        -- options table ignores it and keeps its own placement.
        local ok, group = pcall(host.RegisterSettingsGroup, TAB_ID, TAB_LABEL,
            {
                after = "profiles",
                defaultPage = GENERAL_PAGE_ID,
                icon = SETTINGS_LOGO_TEXTURE,
                -- Read by the shared window only: the language it is drawn
                -- in, and the saved table its position is kept in.
                language = UQ.GetChosenLanguage,
                saved = function() return Config().store end,
            })
        if not ok or not group then
            return false
        end
        local okGeneral, general = pcall(host.RegisterSettingsTab, GENERAL_PAGE_ID,
            UQ.L("SETTINGS_TAB_GENERAL"),
            function(content)
                return Settings:BuildPage(content, "general")
            end, { parent = TAB_ID, after = TAB_ID })
        local okDialogue, dialogue = pcall(host.RegisterSettingsTab, DIALOGUE_PAGE_ID,
            UQ.L("SETTINGS_TAB_DIALOGUE"),
            function(content)
                return Settings:BuildPage(content, "dialogue")
            end, { parent = TAB_ID, after = GENERAL_PAGE_ID })
        local okMobs, mobs = pcall(host.RegisterSettingsTab, MOBS_PAGE_ID,
            UQ.L("SETTINGS_TAB_MOB_TRACKING"),
            function(content)
                return Settings:BuildPage(content, "mobs")
            end, { parent = TAB_ID, after = DIALOGUE_PAGE_ID })
        local okImport, importPage = pcall(host.RegisterSettingsTab, IMPORT_PAGE_ID,
            UQ.L("SETTINGS_TAB_IMPORT"),
            function(content)
                return Settings:BuildPage(content, "import")
            end, { parent = TAB_ID, after = MOBS_PAGE_ID })
        if not okGeneral or not general or not okDialogue or not dialogue
            or not okMobs or not mobs or not okImport or not importPage then
            return false
        end
        self.registered = true
        self.hostLayout = "group"
        return true
    end

    local ok, entry = pcall(host.RegisterSettingsTab, TAB_ID, TAB_LABEL,
        function(content)
            return Settings:BuildPage(content)
        end, { icon = SETTINGS_LOGO_TEXTURE })
    if not ok or not entry then
        return false
    end
    self.registered = true
    self.hostLayout = "tab"
    return true
end

-- Decides the host, once. `force` is what ends the search: without it, an absent
-- unrealUI leaves the decision open so the poll can try again.
--
-- unrealUI being PRESENT ends the search either way -- if it is there and still
-- refuses the page, retrying would only repeat its own error output every half
-- second.
function Settings:ResolveHost(force)
    if self.host then
        return self.host
    end

    local host = UnrealUI()
    if host then
        if self:RegisterWithUnrealUI(host) then
            self.host = "unrealui"
            if self.minimapButton then
                Client.HideObject(self.minimapButton)
            end
            UQ:DeclareCapability("unrealUISettingsHost", "detected",
                "unrealUI was found at runtime and accepted UnrealQuest's options page "
                .. (self.hostLayout == "group"
                    and ("as a submenu (U.RegisterSettingsGroup '" .. TAB_ID .. "', pages '"
                        .. GENERAL_PAGE_ID .. "', '" .. DIALOGUE_PAGE_ID .. "' and '"
                        .. MOBS_PAGE_ID .. "')")
                    or ("(U.RegisterSettingsTab, id '" .. TAB_ID .. "')"))
                .. ". The page is drawn inside "
                .. "unrealUI's settings window; /uq config opens it there. Detected by type-checking "
                .. "the function this needs, not by IsAddOnLoaded, which is "
                .. "DOCUMENTED_NOT_RUNTIME_VERIFIED here and would only report that files loaded")
        else
            -- The tabbed window: unrealUI's global is taken, so no shared one.
            self.host = "standalone"
            UQ:DeclareCapability("unrealUISettingsHost", "missing",
                "unrealUI is present but refused the options page -- a page already registered under "
                .. "the id '" .. TAB_ID .. "' is the only documented reason. UnrealQuest's own "
                .. "settings window is used instead")
            UQ:Warn(UQ.L("SETTINGS_WARN_UNREALUI_REFUSED"))
            self:EnsureMinimapButton()
        end
        return self.host
    end

    if force then
        self.host = "standalone"
        self:StartSharedHost()
        UQ:DeclareCapability("unrealUISettingsHost", "missing",
            "unrealUI was not present after " .. tostring(math.floor(self.hostWaited))
            .. "s of polling, so UnrealQuest "
            .. "draws its options in its own window. Polled rather than read once at load: nothing "
            .. "establishes the two addons' load order, the client's TOC dependency fields have no "
            .. "record in the compatibility database, and ADDON_LOADED has no probed record here")
        self:EnsureMinimapButton()
    end
    return self.host
end

-- Seconds the search for unrealUI lasts. Client.IsAddOnInstalled / Enabled are
-- only a hint for how soon to stop looking, never for whether unrealUI is
-- there: that stays the type check above.
function Settings:HostWaitSeconds()
    if Client.IsAddOnInstalled("unrealUI") and Client.IsAddOnEnabled("unrealUI") ~= false then
        return HOST_POLL_SECONDS
    end
    return HOST_ABSENT_SECONDS
end

-- Without unrealUI: this page moves into the one window the Unreal addons
-- share, registered the way it is with unrealUI. That window hands its pages
-- 460 units and clips past 473, so the page text is held to that width there.
local SHARED_TEXT_WIDTH = 460

function Settings:StartSharedHost()
    local host = Client.ResolveSharedSettingsHost()
    if self.shared or not host then
        return self.shared ~= nil
    end
    if not self:RegisterWithUnrealUI(host) then
        return false
    end
    self.shared = host
    self.ownWidths = self.ownWidths or { CONTENT_WIDTH, TEXT_WIDTH }
    CONTENT_WIDTH = SHARED_TEXT_WIDTH + (CONTENT_WIDTH - TEXT_WIDTH)
    TEXT_WIDTH = SHARED_TEXT_WIDTH
    if type(host.RegisterTouchCategory) == "function" then
        host.RegisterTouchCategory(TAB_ID, function()
            return Settings:TouchCategory()
        end)
    end
    return true
end

-- The minimap button --------------------------------------------------------
--
-- Built the moment the host settles on "standalone", and never otherwise. With
-- unrealUI installed its own settings button is already beside the minimap and
-- already opens the window that now holds this page, so a second button there
-- would be two controls for one destination.

function Settings:ApplyMinimapButton()
    local button = self.minimapButton
    if not button then
        return false
    end
    if Setting("minimapButton") == false then
        return Client.HideObject(button)
    end
    return Client.ShowObject(button)
end

function Settings:EnsureMinimapButton()
    if self.minimapButton then
        return self.minimapButton
    end
    local button, anchor = Client.CreateMinimapButton(MINIMAP_BUTTON_NAME,
        SETTINGS_LOGO_TEXTURE)
    if not button then
        UQ:Debug("no settings button could be created beside the minimap")
        return nil
    end
    self.minimapButton = button
    local saved = Setting("minimapButtonAngle")
    if type(saved) == "number" then
        anchor = Client.PlaceMinimapButton(button, saved) or anchor
    end
    self.minimapAnchor = anchor
    UQ:Debug("settings button anchored to " .. tostring(anchor))

    Client.SetObjectScript(button, "OnClick", function()
        -- Ends the drag first: when OnClick comes before OnMouseUp, clearing
        -- minimapDragMoved below would leave the release nothing to save.
        Settings:StopMinimapButtonDrag()
        -- The release that ends a drag is not a click.
        if Settings.minimapDragMoved then
            Settings.minimapDragMoved = false
            return
        end
        Settings:Toggle()
    end)
    Client.SetObjectScript(button, "OnMouseDown", function()
        Settings:StartMinimapButtonDrag()
    end)
    Client.SetObjectScript(button, "OnMouseUp", function()
        Settings:StopMinimapButtonDrag()
    end)
    -- Chained, not replaced: the button was created with its own OnEnter/OnLeave
    -- driving the hover glow, and Client.ChainScript is the layer's
    -- existing way to add a handler without dropping the one already there.
    Client.ChainScript(button, "OnEnter", function()
        Client.ShowGameTooltip(button, {
            { text = TAB_LABEL, r = UQ.colors.accent[1], g = UQ.colors.accent[2],
              b = UQ.colors.accent[3] },
            { text = UQ.L("SETTINGS_MINIMAP_TOOLTIP"), r = 0.7, g = 0.7, b = 0.7 },
            { text = UQ.L("SETTINGS_MINIMAP_DRAG_HINT"), r = 0.7, g = 0.7, b = 0.7 },
        }, "ANCHOR_LEFT")
    end)
    Client.ChainScript(button, "OnLeave", function()
        Client.HideGameTooltip(button)
    end)

    self:ApplyMinimapButton()
    return button
end

-- Dragging it around the rim. Not the client's drag events: the button is a
-- UIParent child, and frames.movable_drag_requires_button_handle only proves
-- OnDragStart for a Button handle parented to what it moves. A press starts a
-- poll on the shared driver that follows the cursor's angle around the map;
-- the release (OnMouseUp, or the best-effort held-button check) saves it.
-- On mobile a press only arrives with its release (mobile.touch_drag_no_mouse_events),
-- so a tap stays a tap and the button cannot be dragged there.
local MINIMAP_DRAG_JOB = "settings.minimapdrag"
-- Cursor travel, in pixels, before a press counts as a drag rather than a click.
local MINIMAP_DRAG_THRESHOLD = 6

function Settings:StartMinimapButtonDrag()
    local driver = UQ:GetModule("Driver")
    local startX, startY = Client.GetCursorPixels()
    if not driver or not startX or not self.minimapButton then
        return
    end
    self.minimapDragMoved = false
    self.minimapDragStartX = startX
    self.minimapDragStartY = startY
    self.minimapDragAngle = nil
    driver:Schedule(MINIMAP_DRAG_JOB, 0, function()
        Settings:TickMinimapButtonDrag()
    end)
end

function Settings:TickMinimapButtonDrag()
    if Client.IsLeftMouseButtonHeld() == false then
        self:StopMinimapButtonDrag()
        return
    end
    local button = self.minimapButton
    if not button then
        return
    end
    if not self.minimapDragMoved then
        local x, y = Client.GetCursorPixels()
        if not x or (math.abs(x - self.minimapDragStartX) < MINIMAP_DRAG_THRESHOLD
                and math.abs(y - self.minimapDragStartY) < MINIMAP_DRAG_THRESHOLD) then
            return
        end
        self.minimapDragMoved = true
        Client.HideGameTooltip(button)
    end
    local angle = Client.GetCursorAngleAroundMinimap()
    if angle then
        self.minimapDragAngle = angle
        Client.PlaceMinimapButton(button, angle)
    end
end

function Settings:StopMinimapButtonDrag()
    local driver = UQ:GetModule("Driver")
    if driver then
        driver:Unschedule(MINIMAP_DRAG_JOB)
    end
    if self.minimapDragMoved and type(self.minimapDragAngle) == "number" then
        -- Whole degrees: the spot does not need more, and the saved file stays short.
        Store("minimapButtonAngle", math.floor(self.minimapDragAngle + 0.5))
    end
    self.minimapDragAngle = nil
end

-- Back to the saved spot, unless the player is dragging the button.
function Settings:RestoreMinimapButton()
    if self.minimapButton and self.minimapDragAngle == nil then
        self.minimapAnchor = Client.PlaceMinimapButton(self.minimapButton,
            Setting("minimapButtonAngle")) or self.minimapAnchor
    end
end

-- The mobile header's close button-------------------------------------------
--
-- A square red close X over the top-right corner (unrealMap's), reaching
-- HEADER_CLOSE_OVERHANG past the window's top and right edges. 0: no such
-- button. The full-screen window has no room past its edges: the X sits
-- FULL_SCREEN_CLOSE_INSET inside them, clear of the 53px header's rule.
local HEADER_CLOSE_SIZE = 0
local HEADER_CLOSE_OVERHANG = 12
local FULL_SCREEN_CLOSE_INSET = -2
-- Extra gap on the right of the full-screen window only: a phone's rounded
-- screen corners clip a button flush with the edge (user report, 2026-12-09).
local FULL_SCREEN_CLOSE_SIDE_INSET = 48
local MOBILE_CLOSE_SIZE = 44
if Client.IsMobile() then
    HEADER_CLOSE_SIZE = MOBILE_CLOSE_SIZE
end

-- The standalone window -----------------------------------------------------

function Settings:ApplyStoredPosition()
    local window = self.window
    if not window then
        return false
    end
    -- The mobile full-screen window always covers the screen; the saved
    -- desktop spot is left as it is.
    if self.fullScreen then
        return Client.SetFrameAnchor(window, "CENTER", "UIParent", "CENTER", 0, 0)
    end
    local point = Setting("settingsPoint")
    local relativePoint = Setting("settingsRelativePoint")
    local x = Setting("settingsX")
    local y = Setting("settingsY")
    if type(point) ~= "string" or type(x) ~= "number" or type(y) ~= "number" then
        return false
    end
    -- Always UIParent-relative, same rule as the tracker: a relative frame is a
    -- live object that cannot be persisted, and anchoring to another addon's
    -- frame would break the moment that addon is not loaded.
    local applied, placedX, placedY, moved = Client.SetFrameAnchor(window, point,
        "UIParent", type(relativePoint) == "string" and relativePoint or point, x, y)
    -- A stored position that left the window off screen was pulled back on;
    -- keep the corrected one so it opens there next time too.
    if applied and moved then
        Store("settingsX", placedX)
        Store("settingsY", placedY)
    end
    return applied
end

function Settings:CapturePosition()
    local window = self.window
    if not window then
        return false
    end
    local point, relativeName, relativePoint, x, y = Client.GetFrameAnchor(window)
    if type(point) ~= "string" or type(x) ~= "number" or type(y) ~= "number" then
        UQ:Warn(UQ.L("SETTINGS_WARN_NO_POSITION"))
        return false
    end
    -- relativeName is read but not stored: whatever the drag left the window
    -- anchored to is normalized back to UIParent on the way in.
    Store("settingsPoint", point)
    Store("settingsRelativePoint", type(relativePoint) == "string" and relativePoint or point)
    Store("settingsX", x)
    Store("settingsY", y)
    -- Re-placed from what was just stored, so a drop past a screen edge snaps
    -- flush with it, as the navigator does (Client.KeepFrameOnScreen).
    self:ApplyStoredPosition()
    return true
end

function Settings:ResetPosition()
    Store("settingsPoint", "CENTER")
    Store("settingsRelativePoint", "CENTER")
    Store("settingsX", 0)
    Store("settingsY", 0)
    self:ApplyStoredPosition()
end

-- The strip that moves the window. Reported when it cannot be built or the
-- drag does not take: a drag that silently does nothing is the exact failure
-- this client already produced once.
function Settings:AddDragHandle(window, rightInset)
    local handle = Client.CreateSettingsHandle(window, HANDLE_NAME, rightInset)
    if not handle then
        UQ:Warn(UQ.L("SETTINGS_WARN_NO_HANDLE"))
        return
    end
    self.handle = handle
    Client.SetObjectScript(handle, "OnDragStart", function()
        if not Client.StartFrameDrag(window) then
            Settings.dragFailures = Settings.dragFailures + 1
            UQ:Warn(UQ.L("SETTINGS_WARN_DRAG_FAILED"))
        end
    end)
    Client.SetObjectScript(handle, "OnDragStop", function()
        Client.StopFrameDrag(window)
        Settings:CapturePosition()
    end)
end

function Settings:BuildWindow()
    if self.window then
        return self.window
    end

    local header, footer, padding = Client.GetSettingsMetrics()
    local width = CONTENT_WIDTH + padding * 2
    local height = CONTENT_HEIGHT + header + footer
    -- Mobile: the window covers the whole screen and the page is laid out at
    -- the mobile scale (ApplyMobileLayout) before it is built into it. A
    -- screen that cannot be measured, or is no bigger than the desktop
    -- window, keeps the desktop window.
    local fullScreen = false
    if Client.IsMobile() then
        local screenWidth, screenHeight = Client.GetUIParentLayoutSize()
        if type(screenWidth) == "number" and type(screenHeight) == "number"
            and screenWidth > width and screenHeight > height then
            width, height = math.floor(screenWidth), math.floor(screenHeight)
            fullScreen = ApplyMobileLayout(width - FULL_SCREEN_PADDING * 2,
                height - header - FULL_SCREEN_FOOTER) > 1
            if fullScreen then
                footer = FULL_SCREEN_FOOTER
                padding = FULL_SCREEN_PADDING
            else
                width = CONTENT_WIDTH + padding * 2
                height = CONTENT_HEIGHT + header + footer
            end
        end
    end
    self.fullScreen = fullScreen
    local window = Client.CreateSettingsWindow(WINDOW_NAME, width, height, footer)
    if not window then
        UQ:Warn(UQ.L("SETTINGS_WARN_NO_WINDOW"))
        return nil
    end
    self.window = window
    -- Standalone only. The wordmark and version, not the plain TAB_LABEL: this
    -- window IS the addon's face when unrealUI is absent, so its header names
    -- the addon the way the addon list and the page's first line do. With
    -- unrealUI hosting, that host owns the menu row and this window is unused.
    Client.SetSettingsTitle(window, PageTitle())
    Client.SetSettingsTitleLogo(window, SETTINGS_LOGO_TEXTURE, SETTINGS_LOGO_SIZE)

    -- The handle stops short of the flag row so the header is draggable
    -- everywhere except where those buttons are. When unrealUI owns the
    -- language there is no row and the handle takes the whole strip.
    --
    -- A full-screen window has nowhere to go and no handle; its corner X sits
    -- inside the frame instead of past its edges, and the flags move over.
    if fullScreen then
        -- The only close control here, so never without it.
        if HEADER_CLOSE_SIZE == 0 then
            HEADER_CLOSE_SIZE = MOBILE_CLOSE_SIZE
        end
        HEADER_CLOSE_OVERHANG = FULL_SCREEN_CLOSE_INSET
        -- The X fills the header's visible band, the housing's inner edge to
        -- the plate (user request, 2026-11-30); its width follows its art.
        local bandTop, bandHeight = Client.GetSettingsHeaderBand()
        local aspect = Client.CORNER_CLOSE_ASPECT
        if type(aspect) == "number" and aspect > 0 and bandHeight > 0 then
            HEADER_CLOSE_SIZE = bandHeight / aspect
            HEADER_CLOSE_OVERHANG = -bandTop
        end
    end
    local handleInset = 0
    if HEADER_CLOSE_SIZE > 0 then
        handleInset = HEADER_CLOSE_SIZE - HEADER_CLOSE_OVERHANG
    end
    if not fullScreen then
        self:AddDragHandle(window, handleInset)
    end

    -- unrealMap's footer: the support popup's red three-slice button, 10px up
    -- so it sits centred in the footer strip. The flat text button stays as
    -- the fallback if the art cannot be built.
    local function CloseWindow()
        Settings:Close()
    end
    -- No footer on the full-screen window: its corner X is the way out.
    local close = not fullScreen and Client.CreateRedButton(window, CLOSE_NAME,
        UQ.L("COMMON_CLOSE"), CLOSE_BUTTON_WIDTH, CloseWindow) or nil
    if close then
        Client.AnchorObject(close, "BOTTOMRIGHT", window, "BOTTOMRIGHT", -padding, 10)
    elseif not fullScreen then
        close = Client.CreateTextButton(window, CLOSE_NAME, 80, 22, UQ.L("COMMON_CLOSE"))
        if close then
            Client.AnchorObject(close, "BOTTOMRIGHT", window, "BOTTOMRIGHT", -padding, padding)
            Client.SetObjectScript(close, "OnClick", CloseWindow)
        end
    end
    self.close = close

    if HEADER_CLOSE_SIZE > 0 then
        local cross = Client.CreateCornerCloseButton(window, CORNER_CLOSE_NAME,
            HEADER_CLOSE_SIZE, CloseWindow)
        if cross then
            Client.AnchorObject(cross, "TOPRIGHT", window, "TOPRIGHT",
                fullScreen and (HEADER_CLOSE_OVERHANG - FULL_SCREEN_CLOSE_SIDE_INSET)
                or HEADER_CLOSE_OVERHANG, HEADER_CLOSE_OVERHANG)
            self.cornerClose = cross
        end
    end

    -- The addon's language is a dropdown on the General tab of this window
    -- (BuildGeneralSection), never under unrealUI, which owns it there. To
    -- make room for it, General's world map half takes a tab of its own here.
    if LanguageInPage() then
        SPLIT_WORLD_MAP = true
    end

    self.content = Client.CreateSettingsContent(window, CONTENT_NAME, footer, padding)

    if fullScreen then
        -- Pinned over the screen; the saved desktop spot is left untouched.
        Client.SetFrameAnchor(window, "CENTER", "UIParent", "CENTER", 0, 0)
    elseif not self:ApplyStoredPosition() then
        self:ResetPosition()
    end
    return window
end

-- Builds the page into the standalone window the first time it is opened.
-- unrealUI builds its own copy lazily too, on first selection of the row.
function Settings:EnsurePage()
    if self.page then
        return self.page
    end
    if not self.content then
        return nil
    end
    local widgets, refresh = self:BuildPage(self.content)
    self.page = { widgets = widgets or {}, refresh = refresh }
    -- Mobile: the labels the widgets draw inside their own buttons, rows and
    -- fields take the page's text size too.
    if self.fullScreen then
        Client.SizeSettingsTextUnder(self.content, 3)
    end
    return self.page
end

local function SetPageShown(page, shown)
    if not page then
        return
    end
    local index = 1
    local total = table.getn(page.widgets)
    while index <= total do
        SetRegionShown(page.widgets[index], shown)
        index = index + 1
    end
end

-- Opening and closing -------------------------------------------------------

-- The submenu's page of the section the player last opened.
function Settings:LastPageId()
    if self.activePageTab == "mobs" then
        return MOBS_PAGE_ID
    elseif self.activePageTab == "dialogue" then
        return DIALOGUE_PAGE_ID
    elseif self.activePageTab == "import" then
        return IMPORT_PAGE_ID
    end
    return GENERAL_PAGE_ID
end

function Settings:Open()
    -- force: the player asked for the window now, so the decision cannot wait
    -- out the rest of the poll.
    local host = self:ResolveHost(true)
    self.opens = self.opens + 1

    if host == "unrealui" then
        local unrealUI = UnrealUI()
        if unrealUI and type(unrealUI.OpenSettingsPage) == "function" then
            -- Under the submenu, back to the section the player last opened.
            local pageId = TAB_ID
            if self.hostLayout == "group" then
                pageId = self:LastPageId()
            end
            local ok, opened = pcall(unrealUI.OpenSettingsPage, pageId)
            if ok and opened then
                return true
            end
        end
        if unrealUI and type(unrealUI.OpenSettings) == "function" then
            -- Opens the panel without being able to select our row. Better than
            -- nothing: the row is in the list the player is now looking at.
            local ok = pcall(unrealUI.OpenSettings, true)
            if ok then
                return true
            end
        end
        UQ:Print(UQ.L("SETTINGS_IN_UNREALUI"))
        return false
    end

    if self.shared then
        local ok, opened = pcall(self.shared.OpenSettingsPage, self:LastPageId())
        if ok and opened then
            return true
        end
        -- It could not open: the tabbed window below still holds every option.
        self.shared, self.window = nil, nil
        CONTENT_WIDTH, TEXT_WIDTH = self.ownWidths[1], self.ownWidths[2]
    end

    if not self:BuildWindow() then
        return false
    end
    local page = self:EnsurePage()
    SetPageShown(page, true)
    if page and type(page.refresh) == "function" then
        page.refresh()
    end
    return Client.ShowObject(self.window)
end

function Settings:Close()
    if self.host == "unrealui" then
        -- unrealUI's panel has no public close, and reaching past its API to
        -- hide its frame would be exactly the coupling this module avoids.
        return false
    end
    if self.shared then
        return pcall(self.shared.CloseSettings)
    end
    if not self.window then
        return false
    end
    SetPageShown(self.page, false)
    return Client.HideObject(self.window)
end

function Settings:Toggle()
    if self.shared then
        local ok, shown = pcall(self.shared.IsShown)
        if ok and shown then
            return self:Close()
        end
        return self:Open()
    end
    if self.window and self.host ~= "unrealui" and Client.IsObjectShown(self.window) then
        return self:Close()
    end
    return self:Open()
end

function Settings:GetReport()
    return {
        host = self.host or "undecided",
        waited = self.hostWaited,
        registered = self.host == "unrealui",
        layout = self.hostLayout,
        window = self.window ~= nil,
        page = self.page ~= nil or self.shared ~= nil,
        opens = self.opens,
        dragFailures = self.dragFailures,
        minimapButton = self.minimapButton ~= nil,
        minimapAnchor = self.minimapAnchor,
        minimapButtonShown = Setting("minimapButton") ~= false,
    }
end

-- Turns the minimap button on or off. `enabled` nil toggles. Does nothing on
-- the unrealUI host, where there is no button of ours to toggle.
function Settings:SetMinimapButtonEnabled(enabled)
    if enabled == nil then
        enabled = Setting("minimapButton") == false
    end
    Store("minimapButton", enabled and true or false)
    self:ApplyMinimapButton()
    return enabled and true or false
end

-- Search field typing --------------------------------------------------------
--
-- Only the compatibility layer's own search field calls this (unrealUI's field
-- runs its own typing mode). While a field is typed in, the bindings taken off
-- the client are persisted so a disconnect mid-typing is repaired at the next
-- login (RestoreSearchKeys).
function Settings:OnSearchTyping(typing)
    local config = Config()
    if config then
        config:ClearSection(SEARCH_HELD_SECTION)
        if typing then
            local key, command
            for key, command in pairs(Client.GetSearchFieldHeldKeys()) do
                config:SetSectionEntry(SEARCH_HELD_SECTION, key, command)
            end
        end
    end
end

-- Puts back keys a previous session left off (disconnect or crash mid-typing).
function Settings:RestoreSearchKeys()
    local config = Config()
    if not config or Client.IsSearchFieldTyping() then
        return
    end
    local held = config:GetSection(SEARCH_HELD_SECTION)
    if type(held) == "table" and next(held) ~= nil then
        Client.ReleaseSearchFieldKeys(held)
        config:ClearSection(SEARCH_HELD_SECTION)
    end
end

-- Lifecycle -----------------------------------------------------------------

function Settings:OnInit()
    UQ:DeclareCapability("unrealUISettingsHost", "unverified",
        "whether unrealUI is installed and will host UnrealQuest's options page. Resolved after the "
        .. "player is in the world, by polling for the UnrealUI global and type-checking its "
        .. "RegisterSettingsTab; this line is what it says before that poll has answered")
    UQ:DeclareCapability("settingsSearchTyping", "documented",
        "the mob search fields are native EditBoxes (scripting one no longer crashes, user report "
        .. "2026-12-10), and the keys that type are unbound with SetBinding while one has focus and "
        .. "restored after (KeyBinding API, DOCUMENTED_NOT_RUNTIME_VERIFIED; no UnrealQuest probe)")
end

function Settings:OnEnable()
    self:RestoreSearchKeys()
    local poll = UQ:GetModule("Driver")
    if poll then
        poll:Schedule(SEARCH_POLL_JOB, SEARCH_POLL_INTERVAL, function()
            Client.PollSearchFields()
        end)
    end
    -- Accelerators only: the caret job's poll also ends typing in combat, and
    -- keys left off by leaving the world are put back at the next login.
    local events = UQ:GetModule("Events")
    if events then
        events:Register("PLAYER_REGEN_DISABLED", function()
            Client.EndSearchFieldTyping()
        end)
        events:Register("PLAYER_LEAVING_WORLD", function()
            Client.EndSearchFieldTyping()
        end)
    end
    local driver = UQ:GetModule("Driver")
    if not driver then
        -- No driver means no poll is possible at all, so decide now rather than
        -- leaving /uq config with no host.
        self:ResolveHost(true)
        return
    end
    -- Do not make a standalone player wait for the poll just because this
    -- module also leaves room for unrealUI to finish loading. A later detected
    -- unrealUI hides this provisional copy before it can share the anchor.
    self:EnsureMinimapButton()
    driver:Schedule("settings.sliders", 0, function()
        Settings:RefreshLiveSliders()
    end)
    driver:Schedule("settings.host", HOST_POLL_INTERVAL, function(elapsed)
        Settings.hostWaited = Settings.hostWaited + (elapsed or HOST_POLL_INTERVAL)
        local host = Settings:ResolveHost(Settings.hostWaited >= Settings:HostWaitSeconds())
        -- The place set while the UI loads does not always hold, so the saved
        -- one is applied again on each of these first ticks.
        if host ~= "unrealui" then
            Settings:RestoreMinimapButton()
        end
        if host then
            local running = UQ:GetModule("Driver")
            if running then
                running:Unschedule("settings.host")
            end
        end
    end)
end
