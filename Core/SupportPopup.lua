--[[
UnrealQuest / Core/SupportPopup.lua

A one-time reminder, a few seconds after entering the world when it is
UnrealQuest's turn (one Unreal addon a login, libs/UnrealSettings/Like.lua), asking the player
to like the addon in the launcher. Two answers: "I already liked it" stops it
for good (`supportPopupDismissed`, account-wide); "OK, I will add a like" opens
its page and closes it until the next login. Built by Client.CreateSupportPopup.

"/uq like" shows it at any time. A dismissed popup schedules no job and creates no frame.
]]

local UQ = UnrealQuest
local Client = UQ.Client
local SupportPopup = UQ:NewModule("SupportPopup")

-- The popup shows at the second fire: the other Unreal addons have joined the turns then.
local STEP_DELAY = 3
local JOB = "support.popup"
-- An addon cannot like by itself: the player presses the heart there.
local PAGE = "https://emberveil.org/wiki/addons/unrealquest"
local DISMISSED_KEY = "supportPopupDismissed"
local TURN_KEY, TURN_AT_KEY = "supportPopupTurn", "supportPopupAt"
local TURN_ID = "unrealquest"

SupportPopup.frame = nil
SupportPopup.shown = false

local function Config()
    return UQ:GetModule("Config")
end

function SupportPopup:IsDismissed()
    local config = Config()
    return config and config:Get(DISMISSED_KEY) == true
end

local function SetDismissed()
    local config = Config()
    if config then
        config:Set(DISMISSED_KEY, true)
    end
end

function SupportPopup:Show()
    if not self.frame then
        self.frame = Client.CreateSupportPopup("UnrealQuestSupportPopup", {
            title = UQ.L("SUPPORT_POPUP_TITLE"),
            question = UQ.L("SUPPORT_POPUP_QUESTION"),
            message = UQ.L("SUPPORT_POPUP_MESSAGE"),
            thanks = UQ.L("SUPPORT_POPUP_THANKS"),
            leftText = UQ.L("SUPPORT_POPUP_ALREADY_LIKED"),
            rightText = UQ.L("SUPPORT_POPUP_WILL_LIKE"),
            onLeft = SetDismissed,
            onRight = function() Client.OpenWebPage(PAGE) end,
        })
    end
    self.shown = Client.ShowSupportPopup(self.frame)
    return self.shown
end

local function JoinTurn(asks)
    local shared, config = UnrealSettings, Config()
    if config and type(shared) == "table" and shared.JoinLikeTurn then
        shared.JoinLikeTurn(TURN_ID, config:Get(TURN_KEY), config:Get(TURN_AT_KEY), asks)
    end
end

-- Whether the popup shows at this login, which is then saved.
local function TakeTurn()
    local shared, config = UnrealSettings, Config()
    if not config or type(shared) ~= "table" or not shared.IsLikeTurn then
        return true
    end
    if not shared.IsLikeTurn(TURN_ID) then
        return false
    end
    local turn, at = shared.TakeLikeTurn()
    config:Set(TURN_KEY, turn)
    config:Set(TURN_AT_KEY, at)
    return true
end

function SupportPopup:OnEnable()
    local dismissed = self:IsDismissed()
    -- Dismissed too: its last showing still counts for the others.
    JoinTurn(not dismissed)
    if dismissed then
        return
    end
    local driver = UQ:GetModule("Driver")
    if not driver then
        return
    end
    local fires = 0
    driver:Schedule(JOB, STEP_DELAY, function()
        fires = fires + 1
        if fires < 2 then
            return
        end
        local d = UQ:GetModule("Driver")
        if d then
            d:Unschedule(JOB)
        end
        if not SupportPopup:IsDismissed() and TakeTurn() then
            SupportPopup:Show()
        end
    end)
end
