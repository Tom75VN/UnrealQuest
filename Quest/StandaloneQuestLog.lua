--[[
UnrealQuest / Quest/StandaloneQuestLog.lua

Two-page Dragonflight Quest Log for a session with no unrealUI.

The stock quest list is expanded down the left page and the stock detail pane is
moved onto the right one, inside imported Dragonflight page art
(media/Textures/QuestLog/Desktop/, geometry in Compatibility/ClientAPI.lua). The client still
owns selection, scrolling, quest actions and detail population, while
UnrealQuest's existing level, translation, tracking, reward and action-button
modules continue to decorate those same native widgets.

It is deliberately the same interface unrealUI draws for its Modern WoW Quest
Log, from the same artwork and the same measurements, so the window looks the
same whether or not that addon is installed. It replaces the Extended QuestLog
3.6.1 parchment layout this module carried until 0.3.6; that art is no longer
shipped.

The row count is not a fixed number: the rows are spaced by the live row height
and only as many are installed as end inside the list page. That count is also
what QUESTS_DISPLAYED is set to, so everything past it is what the client's own
FauxScrollFrame scrolls -- exactly as the native log behaves.

STANDALONE ONLY, DESKTOP ONLY.

The Android client ships its own touch Quest Log layout; on it this module
applies nothing (see Resolve).

unrealUI owns the Quest Log under every one of its themes: its Modern theme
draws its own two-pane window, its Modern WoW theme and its Classic WoW theme
both draw this same Dragonflight design from one shared module of their own
(unrealUI/modules/questlogdesign.lua), and Classic falls back to a parchment
two-page log when that module is switched off. So this module applies nothing at
all whenever unrealUI is installed -- not merely when a particular theme is
active. Two addons re-anchoring the same native widgets is the failure mode
being avoided here, and unrealUI wins by design.

"Installed" means the UnrealUI global exists, which is also what
Client.GetUnrealUIQuestLogMode reads for the diagnostic note below. Resolution
is delayed until that global appears, or until the same fifteen-second
late-load grace period used by Core/Settings.lua expires, because addon load
order does not guarantee unrealUI has run when this module is enabled.
]]

local UQ = UnrealQuest
local Client = UQ.Client
local StandaloneQuestLog = UQ:NewModule("StandaloneQuestLog")

local HOST_POLL_INTERVAL = 0.5
local HOST_POLL_SECONDS = 15
local REWARD_LAYOUT_INTERVAL = 0.2

-- Same pixel of slack the flag row gives the pane before it hides
-- (Quest/QuestLogButtons.lua): the art does not travel with the scrolled text.
local ART_SCROLL_TOLERANCE = 1

StandaloneQuestLog.mode = nil
StandaloneQuestLog.waited = 0
StandaloneQuestLog.applied = false
StandaloneQuestLog.rewardJobStarted = false

-- The model entry of the quest selected in the native log: by quest-log index,
-- and by title when the index is stale or names another copy of the quest. The
-- title is read back either way, so a row that moved between two scans never
-- lends its art to another quest.
function StandaloneQuestLog:GetSelectedQuest()
    local selection = Client.GetQuestLogSelection()
    local state = selection and UQ:GetModule("QuestState")
    if not state then
        return nil
    end
    local title, _, _, isHeader = Client.GetQuestLogEntry(selection)
    local titleKey = title and not isHeader and UQ.NameKey(title)
    if not titleKey then
        return nil
    end
    local quests = state:GetOrderedQuests()
    local index = 1
    while quests[index] do
        if quests[index].index == selection and quests[index].titleKey == titleKey then
            return quests[index]
        end
        index = index + 1
    end
    return state:GetQuest(titleKey)
end

-- The selected quest's category art on the details page, only while that page
-- shows its heading. Resolver and client both skip an unchanged answer.
function StandaloneQuestLog:RefreshCategoryArt()
    local resolver = UQ:GetModule("JournalArtResolver")
    local quest = self:GetSelectedQuest()
    local offset = Client.GetQuestLogDetailScrollOffset()
    local slug = nil
    if resolver and quest and not (offset and offset > ART_SCROLL_TOLERANCE) then
        slug = resolver:Resolve(quest)
    end
    return Client.SetStandaloneQuestLogCategoryArt(slug)
end

function StandaloneQuestLog:StartRewardLayoutJob()
    if self.rewardJobStarted or not self.applied then
        return
    end
    local driver = UQ:GetModule("Driver")
    if not driver then
        return
    end
    self.rewardJobStarted = true
    driver:Schedule("questlog.standalone.rewards", REWARD_LAYOUT_INTERVAL,
        function()
            -- Reasserts the window art and the page layout after a native show
            -- recreates the client's own artwork. It watches for the
            -- hidden-to-shown transition itself, so it is asked on every tick
            -- and does work on almost none of them.
            Client.RefreshStandaloneQuestLogArt()
            if Client.IsStandaloneQuestLogShown() then
                Client.RefreshStandaloneQuestLogRewards()
                Client.RefreshStandaloneQuestLogFoldFaces()
                StandaloneQuestLog:RefreshCategoryArt()
            end
        end)
end

-- Which unrealUI surface owns the Quest Log. Diagnostic wording only; nothing
-- branches on it, because any unrealUI at all is enough to stand down.
function StandaloneQuestLog:DescribeHost()
    local mode = Client.GetUnrealUIQuestLogMode()
    if mode == "classic" then
        return "its Classic WoW theme's extended two-page Quest Log"
    elseif mode == "modern-wow" then
        return "its Dragonflight two-page Quest Log"
    elseif mode == "modern" then
        return "its Modern two-pane Quest Log"
    end
    return "its own Quest Log"
end

function StandaloneQuestLog:Resolve(force)
    if self.mode then
        return self.mode
    end

    if Client.HasObject("UnrealUI") then
        -- Installed is enough. An older unrealUI without its own Quest Log
        -- design is still treated as owning this frame, so UnrealQuest never
        -- modifies a native widget it may skin later in the same load sequence.
        self.mode = "host"
        UQ:DeclareCapability("standaloneQuestLog", "detected",
            "unrealUI is installed and owns the Quest Log through "
            .. self:DescribeHost()
            .. "; UnrealQuest's own two-page Quest Log is standalone-only and "
            .. "intentionally left the native frame unchanged")
        return self.mode
    end

    -- The Android client draws its own full-screen, touch-sized Quest Log
    -- (framed rows, big footer buttons). The desktop two-page spread re-anchors
    -- the same widgets at 676x440 and the client lays them out again, leaving
    -- page art, the book ring and the close cell scattered over the screen
    -- (mobile.questlog_native_layout, user screenshot 2026-11-28). The native
    -- mobile layout wins, exactly as unrealUI does on desktop.
    if Client.IsMobile() then
        self.mode = "mobile"
        UQ:DeclareCapability("standaloneQuestLog", "detected",
            "mobile client (IsAndroidClient): the client draws its own Quest Log "
            .. "layout, so UnrealQuest's two-page Quest Log is left off and the "
            .. "native frame unchanged")
        return self.mode
    end

    if not force then
        return nil
    end

    local applied = Client.ApplyStandaloneQuestLog()
    if applied == nil then
        -- The native frames are not available yet. Keep polling rather than
        -- making their load timing a correctness dependency.
        return nil
    end

    self.mode = "standalone"
    self.applied = applied and true or false
    if self.applied then
        self:StartRewardLayoutJob()
        UQ:DeclareCapability("questLogFoldGlyphs", "unverified",
            "header rows and the collapse-all control draw the tracker's plus/minus "
            .. "art over their stock glyph, which is hidden through GetNormalTexture "
            .. "(documented, not probed) and SetVertexColor's alpha; needs one in-game "
            .. "look that the stock glyph stays gone after a native refresh")
        UQ:DeclareCapability("questLogCategoryArt", "unverified",
            "the selected quest's category art is an ARTWORK texture on the page "
            .. "chrome, dimmed through SetVertexColor's alpha; needs one in-game look "
            .. "that it draws above the right page, below the native text, and leaves "
            .. "that text readable")
        local rows = Client.GetStandaloneQuestLogRows()
        UQ:DeclareCapability("standaloneQuestLog", "unverified",
            "no unrealUI in this session, so the native Quest Log was rebuilt as the "
            .. "Dragonflight two-page spread: "
            .. tostring(rows or "?")
            .. " stock rows -- as many as the measured row height fits inside the left "
            .. "page, so a longer quest list scrolls on the native FauxScrollFrame "
            .. "instead of running off it -- with the stock detail pane on the right "
            .. "page, both native scroll bars moved into the gutter and the channel the "
            .. "art draws for them, and the three stock quest actions in its drawn "
            .. "button beds. The frame calls, the row-template technique and the texture "
            .. "encoding are all supported here, and the geometry is what unrealUI draws "
            .. "this same art at, but the assembly needs one in-game visual "
            .. "confirmation: that the native parchment is fully gone (the window's "
            .. "BACKGROUND draw layer is disabled), and that the title, the count line, "
            .. "the quest rows and the reward text all still draw above the pages")
    else
        UQ:DeclareCapability("standaloneQuestLog", "missing",
            "the standalone layout was selected, but one of the native Quest Log "
            .. "widgets or imported page textures could not be prepared")
    end
    return self.mode
end

function StandaloneQuestLog:OnInit()
    UQ:DeclareCapability("standaloneQuestLog", "unverified",
        "waiting to determine whether unrealUI is installed and owns the Quest Log")
end

function StandaloneQuestLog:OnEnable()
    if self:Resolve(false) then
        return
    end

    local driver = UQ:GetModule("Driver")
    if not driver then
        self:Resolve(true)
        return
    end

    driver:Schedule("questlog.standalone", HOST_POLL_INTERVAL, function(elapsed)
        StandaloneQuestLog.waited = StandaloneQuestLog.waited
            + (elapsed or HOST_POLL_INTERVAL)
        local mode = StandaloneQuestLog:Resolve(
            StandaloneQuestLog.waited >= HOST_POLL_SECONDS)
        if mode then
            local running = UQ:GetModule("Driver")
            if running then
                running:Unschedule("questlog.standalone")
            end
        end
    end)
end
