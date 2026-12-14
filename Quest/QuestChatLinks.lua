--[[
UnrealQuest / Quest/QuestChatLinks.lua

Clickable quest links in chat. The client has no quest hyperlink, so what is
sent is the plain text "[Quest title]" (Shift-click on desktop, "Link the
Quest" in the mobile journal). On the reading side, a bracketed text naming a
quest of the log or of the bundled data is drawn as a link; clicking it shows
the quest in the client's link tooltip. Only readers with this addon see a
link, everyone else reads the title.
]]

local UQ = UnrealQuest
local Client = UQ.Client
local QuestChatLinks = UQ:NewModule("QuestChatLinks")

local LINK_TYPE = "uqquest"

-- The quest a bracketed title names: its ID (0 for a quest of the log the data
-- does not know), the number of quests sharing the title, and the log quest.
function QuestChatLinks:FindQuest(title)
    local key = UQ.NameKey(title)
    if not key then
        return nil
    end
    local state = UQ:GetModule("QuestState")
    local logQuest = state and state:GetQuest(key)
    local database = UQ:GetModule("Database")
    local ids = database and database:FindQuestIdsByTitleKey(key)
    local count = ids and table.getn(ids) or 0
    if logQuest and logQuest.questId then
        return logQuest.questId, count, logQuest
    end
    if count > 0 then
        local match = UQ:GetModule("QuestMatch")
        local own = match and match:DropOtherFaction(ids) or ids
        return own[1], table.getn(own), logQuest
    end
    if logQuest then
        return 0, 0, logQuest
    end
    return nil
end

local function LinkBrackets(segment)
    -- The whole match is returned when there is no quest, never nil.
    local result = string.gsub(segment, "(%[([^%[%]|]+)%])", function(whole, title)
        local questId = QuestChatLinks:FindQuest(title)
        if not questId then
            return whole
        end
        return "|cffffff00|H" .. LINK_TYPE .. ":" .. questId .. "|h" .. whole .. "|h|r"
    end)
    return result
end

-- The line with its quest titles linked. Existing links (players, items) are
-- copied untouched.
function QuestChatLinks:Transform(text)
    if not string.find(text, "[", 1, true) then
        return text
    end
    local parts = {}
    local position = 1
    while true do
        local first, last = string.find(text, "|H.-|h.-|h", position)
        if not first then
            break
        end
        table.insert(parts, LinkBrackets(string.sub(text, position, first - 1)))
        table.insert(parts, string.sub(text, first, last))
        position = last + 1
    end
    table.insert(parts, LinkBrackets(string.sub(text, position)))
    return table.concat(parts)
end

local function Add(lines, text, r, g, b, wrap)
    table.insert(lines, { text = text, r = r, g = g, b = b, wrap = wrap })
end

function QuestChatLinks:TooltipLines(title)
    local questId, count, logQuest = self:FindQuest(title)
    if not questId then
        return nil
    end
    local database = UQ:GetModule("Database")
    local known = database and questId > 0
    local shown = title
    if logQuest then
        shown = UQ.GetQuestDisplayTitle(logQuest) or title
    elseif known then
        shown = database:GetQuestDisplayTitle(questId, title) or title
    end
    local lines = {}
    Add(lines, shown, 1, 0.82, 0, true)

    local record = known and database:GetQuest(questId)
    if record and record.lvl then
        Add(lines, UQ.L("QUESTLOG_LEVEL", tostring(record.lvl)), 1, 1, 1)
    end
    if record and record.min then
        Add(lines, UQ.L("NPC_INSTANCE_ENTRY", tostring(record.min)), 0.7, 0.7, 0.7)
    end
    if not logQuest and count > 1 then
        Add(lines, UQ.L("QUEST_LINK_SHARED_NAME"), 0.7, 0.7, 0.7, true)
    end
    if known then
        local summary = database:GetQuestDisplayText(questId, "O")
            or database:GetQuestFormattedText(questId, "O")
        if summary then
            Add(lines, summary, 1, 1, 1, true)
        end
    end
    if logQuest then
        Add(lines, UQ.L("QUEST_LINK_ON_LOG"), 0.4, 0.8, 1)
        local objectives = logQuest.objectives or {}
        local index = 1
        while index <= table.getn(objectives) do
            local objective = objectives[index]
            if objective.text then
                if objective.finished then
                    Add(lines, objective.text, 0.3, 1, 0.3, true)
                else
                    Add(lines, objective.text, 0.8, 0.8, 0.8, true)
                end
            end
            index = index + 1
        end
        if logQuest.isComplete == 1 then
            Add(lines, UQ.L("QUEST_LINK_COMPLETE"), 0.3, 1, 0.3)
        end
    end
    return lines
end

-- A click on a quest link. Shift-click with the chat input open links it on.
function QuestChatLinks:OnLinkClick(payload, text)
    local _, _, title = string.find(tostring(text or ""), "%[(.-)%]")
    if not title then
        return
    end
    if Client.IsShiftKeyDown() and Client.IsChatInputOpen() then
        Client.InsertChatText("[" .. title .. "]")
        return
    end
    local lines = self:TooltipLines(title)
    if lines then
        Client.ShowChatLinkTooltip(lines)
    end
end

function QuestChatLinks:OnInit()
    UQ:DeclareCapability("questChatLinks", "unverified",
        "[Quest title] is drawn as a link by wrapping the chat frames' AddMessage, and a click is taken from "
        .. "SetItemRef into ItemRefTooltip; needs an in-game click on desktop and Android")
end

function QuestChatLinks:OnEnable()
    local handled = Client.InstallChatLinkHandler(LINK_TYPE, function(payload, text)
        QuestChatLinks:OnLinkClick(payload, text)
    end)
    -- No link is drawn that a click could not answer: the client's own
    -- handler does not know this link type.
    if handled then
        Client.InstallChatTransform(function(text)
            return QuestChatLinks:Transform(text)
        end)
    end
end
