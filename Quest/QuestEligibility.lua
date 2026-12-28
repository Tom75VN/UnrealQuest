--[[
UnrealQuest / Quest/QuestEligibility.lua

Can this character actually be offered this quest?

The bundled world data lists every quest a giver can hand out to anyone, not
what the character in front of the screen may take. Without this filter a
world-map "still to take" marker is wrong in a very visible way: the classic
example is CLUCK! (quest 3861), started by the Chicken critter, which has 108
spawn points across 9 zones -- so every chicken in the world became a quest
marker, including for Horde characters, even though the quest's race mask is
Alliance-only.

The record fields this reads, and how many quests carry each:

  race   626 quests   bitmask, bit 2^(raceId-1)
  class  825 quests   bitmask, bit 2^(classId-1)
  min   4416 quests   minimum character level
  event  342 quests   seasonal world event id
  pre   2399 quests   alternative prerequisite quest(s)
  skill  144 quests   required profession/secondary skill line id
  close  283 quests   exclusive group, the quest itself included

`withdrawnBy`, `withdrawnByDone`, `withdrawnWithItem`, `needsTaken`,
`needsUnfinished` and `needsAll` come from the fix tables in Data/Database.lua.

The race and class bits are derived from the numeric ids the client returns,
which is measured behaviour here (UnitRace/UnitClass both return a third
numeric value). Matching localized race names would break on any non-enUS
client and is not done.

`pre` follows pfQuest's offerability rule: when a quest records prerequisites,
at least one of those quest IDs must be in the completion history. This is an
OR, not an AND -- the data uses several IDs for alternative race, class or
branch paths. A predecessor still active always withholds the follow-up.

The history is necessarily local: this client exposes no completed-quest API,
so Quest/QuestHistory.lua knows only what UnrealQuest watched, what the player
marked, or what was imported from pfQuest. On a fresh install, later chain
steps therefore stay hidden until that history is learned. This matches
pfQuest and avoids presenting every same-title chain step at once, such as all
four "A New Plague" quests on Apothecary Johaan.

There is no `bit` library in the compatibility database, so mask tests are
plain arithmetic in the conservative Lua subset.
]]

local UQ = UnrealQuest
local Client = UQ.Client
local QuestEligibility = UQ:NewModule("QuestEligibility")

QuestEligibility.raceBit = nil
QuestEligibility.classBit = nil
QuestEligibility.level = nil
QuestEligibility.greenRange = nil
QuestEligibility.faction = nil
QuestEligibility.resolved = false

local function Database()
    return UQ:GetModule("Database")
end

-- True when `mask` has `bit` set. Both are non-negative integers and bit is a
-- power of two. math.floor is the only primitive used, so this stays valid on
-- both the client and the offline test runtime.
local function HasBit(mask, bit)
    if type(mask) ~= "number" or type(bit) ~= "number" or bit < 1 then
        return false
    end
    return math.floor(mask / bit) - math.floor(mask / (bit * 2)) * 2 == 1
end

-- Repeatable battleground turn-ins grouped by level bracket: the server never
-- records them as completed, so a done sibling does not close them.
local REPEATABLE_GROUP = {
    [7886] = true, [7887] = true, [7888] = true, [7921] = true,
    [7922] = true, [7923] = true, [7924] = true, [7925] = true,
    [8081] = true, [8157] = true, [8158] = true, [8159] = true,
    [8124] = true, [8163] = true, [8164] = true, [8165] = true,
}

-- True when a quest in `ids` other than questId is done, or in the log when
-- activeQuestIds is given.
local function AnyTaken(ids, questId, activeQuestIds, questHistory)
    if type(ids) ~= "table" then
        return false
    end
    local index = 1
    local total = table.getn(ids)
    while index <= total do
        local id = ids[index]
        if id ~= questId and ((type(activeQuestIds) == "table" and activeQuestIds[id])
            or (questHistory and questHistory:IsDone(id))) then
            return true
        end
        index = index + 1
    end
    return false
end

-- True when every quest of at least one list is done.
local function AnyListDone(lists, questHistory)
    local listIndex = 1
    local listTotal = table.getn(lists)
    while listIndex <= listTotal do
        local ids = lists[listIndex]
        local index = 1
        local total = table.getn(ids)
        while index <= total and questHistory and questHistory:IsDone(ids[index]) do
            index = index + 1
        end
        if index > total then
            return true
        end
        listIndex = listIndex + 1
    end
    return false
end

-- withdrawnWithItem = { questId, itemId }: over once that quest is done and
-- the item is in the bags. The server also counts the bank, which is not
-- readable away from a banker, so an item not found leaves the quest shown.
local function HasWithdrawingItem(pair, questHistory)
    if type(pair) ~= "table" or not questHistory or not questHistory:IsDone(pair[1]) then
        return false
    end
    local bagItems = UQ:GetModule("BagItems")
    return bagItems ~= nil and bagItems:Carries(pair[2]) == true
end

local function BitForId(id)
    if type(id) ~= "number" or id < 1 or id > 31 then
        return nil
    end
    local bit = 1
    local index = 1
    while index < id do
        bit = bit * 2
        index = index + 1
    end
    return bit
end

-- Refreshed explicitly rather than per quest: the map layer checks dozens of
-- givers per pass, and Core/Driver.lua records per-tick bursts of guarded
-- client calls as a measured stuttering hazard on this client.
function QuestEligibility:RefreshPlayer()
    local raceId = Client.GetPlayerRaceId()
    local classId = Client.GetPlayerClassId()
    self.raceId = raceId
    self.raceBit = BitForId(raceId)
    self.classBit = BitForId(classId)
    self.level = Client.GetPlayerLevel()
    self.greenRange = Client.GetQuestGreenRange() or 5
    self.faction = Client.GetPlayerFaction()
    self:RefreshSkills()
    self.resolved = (self.raceBit ~= nil or self.classBit ~= nil or self.level ~= nil)
    return self.resolved
end

-- The skill walk is one guarded call per Skills-pane row, so it is throttled
-- rather than repeated on every map pass; a newly learned profession shows
-- its quests within SKILL_REFRESH_SECONDS.
local SKILL_REFRESH_SECONDS = 10

function QuestEligibility:RefreshSkills()
    local now = Client.Now()
    if now and self.skillsReadAt and now - self.skillsReadAt < SKILL_REFRESH_SECONDS then
        return
    end
    self.skillsReadAt = now
    local names, complete = Client.GetPlayerSkillLines()
    self.skillNames = names
    self.skillsComplete = (names ~= nil and complete) and true or false
    local count = 0
    if names then
        for _ in pairs(names) do
            count = count + 1
        end
    end
    self.skillCount = count
end

-- Changes whenever the profession filter could give a different answer: the
-- option, whether the Skills pane was read in full, and how many skills it
-- listed (learning or dropping a profession changes the count). The map
-- layers fold it into the key they rebuild on.
function QuestEligibility:ProfessionSignature()
    return tostring(self:HideUnlearnedProfessionQuests())
        .. ":" .. tostring(self.skillsComplete)
        .. ":" .. tostring(self.skillCount)
end

function QuestEligibility:HideUnlearnedProfessionQuests()
    local config = UQ:GetModule("Config")
    if not config then
        return true
    end
    return config:Get("hideUnlearnedProfessionQuests") and true or false
end

-- False only when the Skills pane was read in full and none of the names the
-- quest's required skill goes by is on it. A collapsed header, an unreadable
-- list or a skill id with no known name all leave the quest shown: a missing
-- input must over-show, never blank a giver the player can actually use.
function QuestEligibility:HasRequiredSkill(record)
    if type(record) ~= "table" or type(record.skill) ~= "number" then
        return true
    end
    if not self.skillNames then
        return true
    end
    local database = Database()
    local names = database and database:GetSkillNames(record.skill) or {}
    local total = table.getn(names)
    if total == 0 then
        return true
    end
    local index = 1
    while index <= total do
        if self.skillNames[names[index]] then
            return true
        end
        index = index + 1
    end
    return not self.skillsComplete
end

-- A quest can omit its race mask even though its starting NPC belongs to one
-- faction. pfQuest applies this second gate after QuestFilter; without it the
-- Horde-only givers in Splintertree Post appear to Alliance characters because
-- quests such as Stonetalon Standstill carry no race field at all.
--
-- Missing data remains permissive. The entity faction is bundled world data,
-- while UnitFactionGroup is documented but not runtime-probed on this client;
-- either being unavailable must over-show instead of blanking valid givers.
function QuestEligibility:MatchesGiverFaction(giver)
    if type(giver) ~= "table" then
        return true
    end
    local giverFaction = giver.faction
    if type(giverFaction) ~= "string" or giverFaction == "" or giverFaction == "AH" then
        return true
    end

    local playerToken = nil
    if self.faction == "Alliance" then
        playerToken = "A"
    elseif self.faction == "Horde" then
        playerToken = "H"
    end
    if not playerToken then
        return true
    end
    return string.find(giverFaction, playerToken, 1, true) ~= nil
end

-- "A", "H" or nil when unknown. The race id comes first because it is measured
-- on this client; UnitFactionGroup is only documented.
local FACTION_BY_RACE = { "A", "H", "A", "A", "H", "H", "A", "H" }

function QuestEligibility:PlayerFactionToken()
    if not self.resolved then
        self:RefreshPlayer()
    end
    local token = FACTION_BY_RACE[self.raceId or 0]
    if token then
        return token
    end
    if self.faction == "Alliance" then
        return "A"
    elseif self.faction == "Horde" then
        return "H"
    end
    return nil
end

-- False only when the bundled data says this unit/object serves the other
-- faction. A missing record or token allows it.
local function EntityAllows(sourceType, sourceId, token)
    local database = Database()
    local entity
    if database and sourceType == "U" then
        entity = database:GetUnit(sourceId)
    elseif database then
        entity = database:GetObject(sourceId)
    end
    local faction = entity and entity.fac
    if type(faction) ~= "string" or faction == "" then
        return true
    end
    return string.find(faction, token, 1, true) ~= nil
end

-- True when every NPC and object in a start/end relation belongs to the other
-- faction. An item or any other source is unknown, so it keeps the relation.
local function RelationExcluded(relation, token)
    if type(relation) ~= "table" or relation.I then
        return false
    end
    local excluded = false
    local sourceType, sources
    for sourceType, sources in pairs(relation) do
        if sourceType ~= "U" and sourceType ~= "O" then
            return false
        end
        local _, sourceId
        for _, sourceId in pairs(sources) do
            if EntityAllows(sourceType, sourceId, token) then
                return false
            end
            excluded = true
        end
    end
    return excluded
end

-- False when the quest's givers or turn-in targets are all hostile to this
-- character. Several quests carry no race mask at all, so this is the only
-- thing that tells such a faction pair apart.
function QuestEligibility:MatchesQuestFaction(record)
    local token = self:PlayerFactionToken()
    if not token or type(record) ~= "table" then
        return true
    end
    return not (RelationExcluded(record["start"], token)
        or RelationExcluded(record["end"], token))
end

-- A turn-in relation without the other faction's targets, so one quest handed
-- in on both sides shows only the usable one. The relation is returned as is
-- when nothing would be left: over-showing beats a missing turn-in.
local filteredFinishers = {}

function QuestEligibility:FilterFinishers(relation)
    local token = self:PlayerFactionToken()
    if not token or type(relation) ~= "table" then
        return relation
    end
    local byToken = filteredFinishers[token]
    if not byToken then
        byToken = {}
        filteredFinishers[token] = byToken
    end
    if byToken[relation] then
        return byToken[relation]
    end

    local result = {}
    local dropped, kept = false, false
    local sourceType, sources
    for sourceType, sources in pairs(relation) do
        if sourceType == "U" or sourceType == "O" then
            local list = {}
            local _, sourceId
            for _, sourceId in pairs(sources) do
                if EntityAllows(sourceType, sourceId, token) then
                    table.insert(list, sourceId)
                    kept = true
                else
                    dropped = true
                end
            end
            result[sourceType] = list
        else
            result[sourceType] = sources
            kept = true
        end
    end
    if not dropped or not kept then
        result = relation
    end
    byToken[relation] = result
    return result
end

-- Race/class exclusion only, without the level/event checks IsOfferable also
-- applies. Data/QuestMatch.lua uses this to split same-title quest records
-- (the Alliance/Horde or class-specific variant of one quest line): a quest
-- already sitting in the log was, by definition, offerable when accepted, so
-- any candidate record whose race or class mask excludes this character
-- cannot be the one actually in the log.
function QuestEligibility:MatchesRaceClass(record)
    if type(record) ~= "table" then
        return true
    end
    if type(record.race) == "number" and record.race > 0 and self.raceBit then
        if not HasBit(record.race, self.raceBit) then
            return false
        end
    end
    if type(record.class) == "number" and record.class > 0 and self.classBit then
        if not HasBit(record.class, self.classBit) then
            return false
        end
    end
    return true
end

function QuestEligibility:ShowEventQuests()
    local config = UQ:GetModule("Config")
    if not config then
        return false
    end
    return config:Get("showEventQuests") and true or false
end

-- A low-level quest is exactly one the client difficulty bands paint grey.
-- Quest `lvl` is numeric bundled data; the boundary itself stays in ClientAPI
-- beside GetQuestLevelColor so the tracker and the map cannot disagree.
function QuestEligibility:IsLowLevel(questId)
    local database = Database()
    local record = database and database:GetQuest(questId)
    if type(record) ~= "table" then
        return false
    end
    return Client.IsQuestLevelTrivial(record.lvl, self.level, self.greenRange)
end

-- Returns true plus nil, or false plus the reason it was filtered out. An
-- unknown player attribute never filters: a missing race id must not blank the
-- map, so each test is skipped rather than failed when its input is absent.
function QuestEligibility:IsOfferable(questId, activeQuestIds, questHistory)
    local database = Database()
    if not database then
        return true
    end
    local record = database:GetQuest(questId)
    if type(record) ~= "table" then
        return true
    end

    -- A mask of 0 or 255 means "no restriction" / "every race", so only a mask
    -- that actually excludes this character rejects the quest.
    if type(record.race) == "number" and record.race > 0 and self.raceBit then
        if not HasBit(record.race, self.raceBit) then
            return false, "race"
        end
    end

    if type(record.class) == "number" and record.class > 0 and self.classBit then
        if not HasBit(record.class, self.classBit) then
            return false, "class"
        end
    end

    if type(record.min) == "number" and type(self.level) == "number"
        and record.min > self.level then
        return false, "level"
    end

    -- Seasonal quests are only offered while their world event runs, and this
    -- client exposes no way to ask which events are active, so they are hidden
    -- by default rather than shown year round.
    if record.event ~= nil and not self:ShowEventQuests() then
        return false, "event"
    end

    if record.skill ~= nil and self:HideUnlearnedProfessionQuests()
        and not self:HasRequiredSkill(record) then
        return false, "profession"
    end

    -- Match pfQuest's QuestFilter: prerequisites are alternatives, and one
    -- completed predecessor is enough to unlock the quest. Keep the stronger
    -- live safeguard too -- a predecessor still active is visibly not done.
    if type(record.pre) == "table" then
        local oneComplete = false
        local index = 1
        local total = table.getn(record.pre)
        while index <= total do
            local prerequisiteId = record.pre[index]
            if type(prerequisiteId) == "number" then
                if type(activeQuestIds) == "table" and activeQuestIds[prerequisiteId] then
                    return false, "activePrerequisite"
                end
                if questHistory and questHistory:IsDone(prerequisiteId) then
                    oneComplete = true
                end
            end
            index = index + 1
        end
        if not oneComplete then
            return false, "prerequisite"
        end
    end

    if record.needsAll and not AnyListDone(record.needsAll, questHistory) then
        return false, "prerequisite"
    end
    if record.needsTaken
        and not AnyTaken(record.needsTaken, questId, activeQuestIds, questHistory) then
        return false, "prerequisite"
    end
    if record.needsUnfinished then
        local state = type(activeQuestIds) == "table" and activeQuestIds[record.needsUnfinished]
        if not state or state == "complete" then
            return false, "prerequisite"
        end
    end

    -- The server offers one quest of an exclusive group, never a second.
    if AnyTaken(record.close, questId, activeQuestIds,
        not REPEATABLE_GROUP[questId] and questHistory or nil) then
        return false, "exclusive"
    end
    if AnyTaken(record.withdrawnBy, questId, activeQuestIds, questHistory)
        or AnyTaken(record.withdrawnByDone, questId, nil, questHistory)
        or HasWithdrawingItem(record.withdrawnWithItem, questHistory) then
        return false, "withdrawn"
    end

    return true
end

function QuestEligibility:OnEnable()
    self:RefreshPlayer()
    UQ:DeclareCapability("questEligibility", "verified",
        "race/class masks resolved from the measured numeric ids UnitRace/UnitClass return; "
        .. "prerequisites follow pfQuest's one-completed-predecessor rule using local or imported history")
    UQ:DeclareCapability("professionQuestFilter", "unverified",
        "GetNumSkillLines row count is measured; the GetSkillLineInfo name/header/isExpanded tuple "
        .. "is documented only. Matched by localized name; a collapsed header leaves quests shown")
end
