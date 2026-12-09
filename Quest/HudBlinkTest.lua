--[[
UnrealQuest / Quest/HudBlinkTest.lua

A player-run recording for the HUD that keeps blinking after a quest turn-in
(user report 2026-12-09: movement stick, an action bar and a HUD shortcut,
until the game menu was opened). `/uq hudtest [seconds]` records, then the
player types /reload and sends SavedVariables/unrealQuest.lua (section
hudBlinkTest) together with unrealUI.lua, whose own half
(UnrealUIDiagDB.hudBlink) this command starts too.

Every driver tick, only what changed is written, one timestamped line each:
  D  the dialogue's state and both stock NPC roots
     (Client.DescribeQuestDialogueRoots: S shown, U suppressed, C concealed,
     P parked, then the root's show generation)
  H  the HUD frames the dialogue holds hidden (Client.SetGameInterfaceHidden)
  V  watched frames whose state changed (Client.HudTestFrameState)
  N  notes: dialogue events and actions, our own hide/show/rehide of a HUD
     frame, and every Lua Show/Hide call on an instrumented frame with its
     caller (Client.InstrumentHudTestFrame)
`summary` counts the state changes per frame. Nothing here changes behaviour
except the instrument, which is removed when the recording stops.
]]

local UQ = UnrealQuest
local Client = UQ.Client
local HudBlinkTest = UQ:NewModule("HudBlinkTest")

local SECTION = "hudBlinkTest"
local JOB = "diag.hudtest"
local DEFAULT_SECONDS = 120
local MAX_LINES = 1500

-- Stock HUD, the mobile client's own controls, unrealUI's mobile HUD and the
-- windows that can hide or cover it.
local WATCH = {
    "UIParent", "MainMenuBar", "ActionButton1", "BonusActionBarFrame",
    "BonusActionButton1", "MultiBarBottomLeft", "MultiBarBottomRight",
    "MultiBarRight", "MultiBarLeft", "ShapeshiftBarFrame", "PetActionBarFrame",
    "MinimapCluster", "PlayerFrame", "TargetFrame", "ChatFrame1",
    "LeftThumbstick", "RightThumbstick", "JumpButton", "NearestTargetButton",
    "UnrealUIMobileMoveStick", "UnrealUIMobileHudArc", "UnrealUIMobileSpellsAnchor",
    "UnrealUIMobileSpellBar1Anchor", "UnrealUIMobileExtraAnchor1",
    "UnrealUIMobileQuickMenuAnchor", "UnrealUIMobileMinimapToggle",
    "UnrealUIMobileMinimapAnchor", "UnrealUIActionBar1", "UnrealUIMicroBarAnchor",
    "UnrealUIMobileQuest", "UnrealUIMobileGossip",
    "QuestFrame", "GossipFrame", "GameMenuFrame", "WorldMapFrame",
}

-- The frames whose Lua Show/Hide callers are logged.
local INSTRUMENT = {
    "MainMenuBar", "ActionButton1", "MultiBarBottomLeft", "LeftThumbstick",
    "UnrealUIMobileMoveStick", "UnrealUIMobileHudArc", "UnrealUIActionBar1",
    "UnrealUIMicroBarAnchor", "UnrealUIMobileQuickMenuAnchor",
}

local OPTIONS = {
    "immersiveDialogue", "dialogueHideInterface", "dialogueAutoQuest",
    "immersiveDialogueAllNpcs", "dialogueKeyboard", "dialogueTheme",
}

HudBlinkTest.active = false

local function Config()
    return UQ:GetModule("Config")
end

local function Flag(value)
    return value and "1" or "0"
end

function HudBlinkTest:Write(text)
    self.lineCount = self.lineCount + 1
    if self.lineCount > MAX_LINES then
        self.dropped = self.dropped + 1
        return
    end
    local now = Client.Now() or self.startedAt
    local line = string.format("%.3f %s", now - self.startedAt, text)
    line = string.gsub(line, "\\", "/")
    local config = Config()
    if config then
        config:SetSectionEntry(SECTION, string.format("l%04d", self.lineCount), line)
    end
end

function HudBlinkTest:DialogueState()
    local dialogue = UQ:GetModule("Dialogue")
    local text = "-"
    if dialogue then
        text = "mode=" .. tostring(dialogue.mode)
            .. " card=" .. Flag(dialogue.frame and Client.IsObjectShown(dialogue.frame))
            .. " closed=" .. Flag(dialogue.closed)
            .. " pending=" .. tostring(dialogue.closePending)
            .. " hint=" .. tostring(dialogue.modeHint)
            .. " row=" .. Flag(dialogue.rowPending)
            .. " native=" .. tostring(dialogue.lastNativeKind)
            .. " focus=" .. Flag(dialogue.focusName)
    end
    return text .. " | " .. Client.DescribeQuestDialogueRoots()
end

function HudBlinkTest:Sample()
    local now = Client.Now() or 0
    if now >= self.untilAt then
        self:Stop("time")
        return
    end
    local state = self:DialogueState()
    if state ~= self.lastState then
        self.lastState = state
        self:Write("D " .. state)
    end
    local hidden = Client.DescribeGameInterfaceHidden
        and Client.DescribeGameInterfaceHidden() or "?"
    if hidden ~= self.lastHidden then
        self.lastHidden = hidden
        self:Write("H " .. (hidden == "" and "none" or hidden))
    end
    local changed = nil
    local index = 1
    while index <= table.getn(WATCH) do
        local name = WATCH[index]
        local code = Client.HudTestFrameState(name)
        local last = self.frameStates[name]
        if code ~= last then
            self.frameStates[name] = code
            if last then
                self.flips[name] = (self.flips[name] or 0) + 1
            end
            changed = (changed and (changed .. " ") or "") .. name .. "=" .. code
        end
        index = index + 1
    end
    if changed then self:Write("V " .. changed) end
end

function HudBlinkTest:Start(seconds)
    if self.active then self:Stop("restart") end
    local config = Config()
    local driver = UQ:GetModule("Driver")
    if not config or not driver then
        UQ:Print(UQ.L("CMD_MODULE_MISSING_REQUIRED"))
        return
    end
    seconds = tonumber(seconds) or DEFAULT_SECONDS
    if seconds < 10 then seconds = 10 elseif seconds > 600 then seconds = 600 end
    config:ClearSection(SECTION)
    self.startedAt = Client.Now() or 0
    self.untilAt = self.startedAt + seconds
    self.lineCount = 0
    self.dropped = 0
    self.frameStates = {}
    self.flips = {}
    self.calls = {}
    self.notes = {}
    self.lastState = nil
    self.lastHidden = nil
    self.active = true

    local options = {}
    local index = 1
    while index <= table.getn(OPTIONS) do
        table.insert(options, OPTIONS[index] .. "=" .. tostring(config:Get(OPTIONS[index])))
        index = index + 1
    end
    local instrumented = {}
    index = 1
    while index <= table.getn(INSTRUMENT) do
        local name = INSTRUMENT[index]
        if Client.InstrumentHudTestFrame(name, function(frameName, method, caller)
            HudBlinkTest:OnCall(frameName, method, caller)
        end) then
            table.insert(instrumented, name)
        end
        index = index + 1
    end
    local uui = Client.StartUnrealUIHudTest(seconds)
    config:SetSectionEntry(SECTION, "meta", "version=" .. tostring(UQ.version)
        .. " mobile=" .. Flag(Client.IsMobile())
        .. " uuiRecorder=" .. Flag(uui)
        .. " seconds=" .. tostring(seconds) .. " " .. table.concat(options, " "))
    config:SetSectionEntry(SECTION, "instrumented", table.concat(instrumented, ","))
    config:SetSectionEntry(SECTION, "parents", "ActionButton1=" .. Client.DescribeHudTestParents("ActionButton1")
        .. " | LeftThumbstick=" .. Client.DescribeHudTestParents("LeftThumbstick")
        .. " | MainMenuBar=" .. Client.DescribeHudTestParents("MainMenuBar"))

    UQ.hudTestNote = function(text) HudBlinkTest:OnNote(tostring(text)) end
    driver:Schedule(JOB, 0, function() HudBlinkTest:Sample() end)
    self:Sample()
    UQ:Print(UQ.L("CMD_HUDTEST_STARTED", tostring(seconds)))
end

-- An instrumented Show/Hide. Counted per caller for the summary; written as
-- a line only while it changes something or the caller is new, so a frame
-- re-shown every frame by its owner does not flood the recording.
function HudBlinkTest:OnCall(name, method, caller)
    if not self.active then return end
    local key = name .. "." .. method .. "<" .. tostring(caller)
    local count = (self.calls[key] or 0) + 1
    self.calls[key] = count
    if count <= 3 or count == 10 or count == 100 or count == 1000 then
        self:Write("N call " .. key .. " #" .. tostring(count))
    end
end

-- A note repeated every frame (a rehide fighting an owner) is written the
-- first three times and then at 10, 100 and 1000; `notes` has the totals.
function HudBlinkTest:OnNote(text)
    if not self.active then return end
    local count = (self.notes[text] or 0) + 1
    self.notes[text] = count
    if count <= 3 or count == 10 or count == 100 or count == 1000 then
        self:Write("N " .. text .. (count > 1 and (" #" .. tostring(count)) or ""))
    end
end

local function Joined(counts)
    local parts = {}
    for key, count in pairs(counts) do
        table.insert(parts, key .. "=" .. tostring(count))
    end
    table.sort(parts)
    return table.concat(parts, " ")
end

function HudBlinkTest:Stop(reason)
    if not self.active then return end
    self.active = false
    UQ.hudTestNote = nil
    local driver = UQ:GetModule("Driver")
    if driver then driver:Unschedule(JOB) end
    local index = 1
    while index <= table.getn(INSTRUMENT) do
        Client.RestoreHudTestFrame(INSTRUMENT[index])
        index = index + 1
    end
    if reason ~= "time" then Client.StopUnrealUIHudTest() end
    local config = Config()
    if config then
        config:SetSectionEntry(SECTION, "summary", "reason=" .. tostring(reason)
            .. " lines=" .. tostring(self.lineCount) .. " dropped=" .. tostring(self.dropped)
            .. " seconds=" .. string.format("%.1f", (Client.Now() or self.startedAt) - self.startedAt)
            .. " flips: " .. Joined(self.flips))
        config:SetSectionEntry(SECTION, "calls", Joined(self.calls))
        config:SetSectionEntry(SECTION, "notes", Joined(self.notes))
    end
    UQ:Print(UQ.L("CMD_HUDTEST_STOPPED", tostring(self.lineCount)))
    UQ:Print(UQ.L("CMD_HUDTEST_SEND"))
end

-- /uq hudtest [seconds|stop]
function HudBlinkTest:Command(argument)
    local verb = string.lower(UQ.Trim(argument or "") or "")
    if verb == "stop" then
        if self.active then
            self:Stop("command")
        else
            UQ:Print(UQ.L("CMD_HUDTEST_IDLE"))
        end
        return
    end
    self:Start(tonumber(verb))
end
