--[[
UnrealQuest / HUD/QuestTimer.lua

Moving the client's own quest timer panel (user request 2026-12-12): hold its
title, then drag. HUD/HoldMove.lua runs the gesture on both clients; this file
finds the panel, keeps it where the player left it and puts it back on reset.

The panel is the native `QuestTimerFrame`. The addon draws nothing on it and
adds only a clear handle over its title, so the timer rows below keep their own
click. The saved place is written again whenever the client moves the panel
(the mobile FrameXML has a QuestTimerFrame_Place of its own).
]]

local UQ = UnrealQuest
local Client = UQ.Client
local QuestTimer = UQ:NewModule("QuestTimer")

local JOB = "hud.questtimer"
local DRIFT = 0.5

QuestTimer.frame = nil
QuestTimer.shown = false
QuestTimer.dragging = false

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

function QuestTimer:Attach()
    local frame = Client.GetQuestTimerFrame()
    if not frame or not Client.CreateQuestTimerHandle(frame) then
        return nil
    end
    self.frame = frame
    return frame
end

-- The saved place, or the panel's own one after a reset.
function QuestTimer:Place()
    local frame = self.frame
    local x, y = Setting("questTimerX"), Setting("questTimerY")
    local saved = type(x) == "number" and type(y) == "number"
    if not saved and not self.restoreHome then
        return
    end
    local cornerX, cornerY, width, height = Client.GetMobileTrackerCorner(frame)
    local screenWidth, screenHeight = Client.GetMobileTrackerScreen(frame)
    if not cornerX or not screenWidth then
        return
    end
    if saved then
        -- Read before the first move: where a reset returns the panel.
        if not self.homeX then
            self.homeX, self.homeY = cornerX, cornerY
        end
        x = math.max(0, math.min(screenWidth - width, x * screenWidth))
        y = math.max(height, math.min(screenHeight, y * screenHeight))
    else
        self.restoreHome = nil
        x, y = self.homeX, self.homeY
        if not x then
            return
        end
    end
    if math.abs(x - cornerX) > DRIFT or math.abs(y - cornerY) > DRIFT then
        Client.PlaceMobileTrackerAt(frame, x, y)
    end
end

function QuestTimer:Refresh()
    local frame = self.frame or self:Attach()
    if not frame then
        return
    end
    self.shown = Client.IsObjectVisible(frame) == true
    if self.shown and not self.dragging then
        self:Place()
    end
end

function QuestTimer:ResetPosition()
    local config = Config()
    if not config then
        return
    end
    config:Set("questTimerX", false)
    config:Set("questTimerY", false)
    self.restoreHome = self.homeX ~= nil or nil
end

function QuestTimer:OnEnable()
    local driver = UQ:GetModule("Driver")
    local holdMove = UQ:GetModule("HoldMove")
    if not driver or not holdMove then
        return
    end
    UQ:DeclareCapability("questTimerHoldMove", "unverified",
        "holding the native quest timer panel's title to move it; neither the panel's "
        .. "layout nor the held press has been run in game")
    holdMove:Register(self, "questTimerX", "questTimerY", "UnrealQuestQuestTimerMover",
        function() return UQ.L("HOLD_MOVE_TIMER_HINT") end)
    driver:Schedule(JOB, 0, function() QuestTimer:Refresh() end)
end
