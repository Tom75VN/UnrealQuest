--[[
UnrealQuest / Core/UpdateNotice.lua

Tells the player, in chat and in a window, that a guild or group member runs a
newer UnrealQuest. Everything is done by the code the Unreal addons share
(libs/UnrealSettings/Update.lua, its own texts included); this module says who
we are and keeps the version already shown (`updateNoticed`, account-wide), so
each one is announced once.
]]

local UQ = UnrealQuest
local UpdateNotice = UQ:NewModule("UpdateNotice")

local NOTICED_KEY = "updateNoticed"

function UpdateNotice:OnEnable()
    local shared = UnrealSettings
    if type(shared) ~= "table" or type(shared.WatchUpdates) ~= "function" then
        return
    end
    local config = UQ:GetModule("Config")
    if not config then
        return
    end
    shared.WatchUpdates("unrealquest", {
        prefix = "UQSTV1",
        version = function() return UQ.version end,
        language = UQ.GetLanguage,
        noticed = function() return config:Get(NOTICED_KEY) end,
        remember = function(version) config:Set(NOTICED_KEY, version) end,
    })
end
