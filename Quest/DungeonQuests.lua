--[[
UnrealQuest / Quest/DungeonQuests.lua

Which quests belong to each dungeon and raid, and where this character stands
on each of them. The model behind Quest/DungeonWindow.lua; it draws nothing.

The lists come from Database/dungeon_quests.lua (generated, see
docs/DUNGEON-QUESTS.md). A quest another race, class or faction gets is left
out, and so is a seasonal quest while the event setting hides those.

Statuses, in the order the window lists them:

  ready      in the quest log, every objective done
  active     in the quest log
  available  its giver offers it now
  item       it starts from an item to find (whether it is carried is not checked)
  steps      earlier quests come first (`steps` counts the ones left)
  locked     it waits on another quest the data cannot place in a chain
  level      the character's level is too low
  skill      it needs a profession this character has not learned
  closed     another quest of its group was taken instead
  done       completed, as far as Quest/QuestHistory.lua knows

"done" is only what this addon watched, was told or imported: the client has no
completed-quest API.
]]

local UQ = UnrealQuest
local DungeonQuests = UQ:NewModule("DungeonQuests")

local STATUS_ORDER = {
    ready = 1, active = 2, available = 3, item = 4, steps = 5, locked = 6,
    level = 7, skill = 8, closed = 9, done = 10,
}
-- A chain longer than this is cut: it also bounds a loop in the data.
local MAX_CHAIN = 30
-- An item more creatures or objects than that give has no place to go to.
local MAX_ITEM_SOURCES = 3

local function Database()
    return UQ:GetModule("Database")
end

local function Eligibility()
    return UQ:GetModule("QuestEligibility")
end

-- Whether this character can ever be offered the quest.
local function IsForCharacter(record, eligibility)
    if not eligibility then
        return true
    end
    if record.event ~= nil and not eligibility:ShowEventQuests() then
        return false
    end
    return eligibility:MatchesRaceClass(record) and eligibility:MatchesQuestFaction(record)
end

-- One reading of the log and the history, shared by every quest of a refresh.
function DungeonQuests:Snapshot()
    local snapshot = { live = {}, active = {}, history = UQ:GetModule("QuestHistory"),
        eligibility = Eligibility() }
    if snapshot.eligibility then
        snapshot.eligibility:RefreshPlayer()
    end
    local state = UQ:GetModule("QuestState")
    local quests = state and state:GetOrderedQuests() or {}
    local index = 1
    while index <= table.getn(quests) do
        local quest = quests[index]
        if type(quest.questId) == "number" then
            snapshot.live[quest.questId] = quest
        end
        index = index + 1
    end
    -- Ambiguous log rows count as active too, as on the map.
    local pins = UQ:GetModule("WorldMapPins")
    if pins and type(pins.BuildActiveQuestIds) == "function" then
        snapshot.active = pins:BuildActiveQuestIds(quests)
    end
    return snapshot
end

local function IsDone(snapshot, questId)
    return snapshot.history ~= nil and snapshot.history:IsDone(questId) and true or false
end

-- The predecessor this character would take: `pre` lists alternatives, and one
-- of them can belong to the other faction. nil when none is left to do.
local function MissingPredecessor(database, snapshot, record)
    if type(record.pre) ~= "table" then
        return nil
    end
    local missing = nil
    local index = 1
    while index <= table.getn(record.pre) do
        local questId = record.pre[index]
        if IsDone(snapshot, questId) then
            return nil
        end
        local previous = database:GetQuest(questId)
        if not missing and previous and IsForCharacter(previous, snapshot.eligibility) then
            missing = questId
        end
        index = index + 1
    end
    return missing
end

-- `needsAll` is a list of sets, one of which must be complete: the first quest
-- left of the first set. nil when a set is complete or none is recorded.
local function MissingFromSets(database, snapshot, record)
    if type(record.needsAll) ~= "table" then
        return nil
    end
    local missing = nil
    local setIndex = 1
    while setIndex <= table.getn(record.needsAll) do
        local ids, left = record.needsAll[setIndex], nil
        local index = 1
        while index <= table.getn(ids) and not left do
            if not IsDone(snapshot, ids[index]) then
                left = ids[index]
            end
            index = index + 1
        end
        if not left then
            return nil
        end
        local previous = database:GetQuest(left)
        if not missing and previous and IsForCharacter(previous, snapshot.eligibility) then
            missing = left
        end
        setIndex = setIndex + 1
    end
    return missing
end

-- The quest to do now to reach `questId`, how many are left before it, and all
-- of them in the order to do them, `questId` last. Stops on a quest already in
-- the log: that is the step under way.
function DungeonQuests:GetNextStep(questId, snapshot)
    local database = Database()
    local current, steps, seen, order = questId, 0, {}, { questId }
    while steps < MAX_CHAIN do
        seen[current] = true
        local record = database:GetQuest(current)
        local previous = record and not snapshot.active[current]
            and (MissingPredecessor(database, snapshot, record)
                or MissingFromSets(database, snapshot, record))
        if not previous or seen[previous] then
            break
        end
        current = previous
        steps = steps + 1
        table.insert(order, 1, current)
    end
    return current, steps, order
end

-- { status, steps, nextId, level, quest } for one quest. With earlier quests
-- left: `order` lists them all, `next` is the first one's own status. `alone`
-- does not look for earlier quests, so a loop in the data ends here.
function DungeonQuests:GetStatus(questId, snapshot, alone)
    local record = Database():GetQuest(questId)
    local active = snapshot.active[questId]
    if active then
        return { status = active == "complete" and "ready" or "active",
            quest = snapshot.live[questId], nextId = questId, steps = 0 }
    end
    if IsDone(snapshot, questId) then
        return { status = "done", steps = 0 }
    end
    local nextId, steps, order = self:GetNextStep(questId, snapshot)
    local result = { status = "available", nextId = nextId, steps = steps }
    if alone then
        result.nextId, result.steps = questId, 0
    elseif steps > 0 then
        result.status = "steps"
        result.quest = snapshot.live[nextId]
        result.order = order
        result.next = self:GetStatus(nextId, snapshot, true)
        return result
    end
    local eligibility = snapshot.eligibility
    if not eligibility then
        return result
    end
    local offered, reason = eligibility:IsOfferable(questId, snapshot.active, snapshot.history)
    if offered then
        local start = record["start"]
        if type(start) == "table" and start.I and not start.U and not start.O then
            result.status = "item"
        end
        return result
    end
    if reason == "level" then
        result.status = "level"
        result.level = record.min
    elseif reason == "profession" then
        result.status = "skill"
    elseif reason == "prerequisite" or reason == "activePrerequisite" then
        result.status = "locked"
        result.nextId = nil
    else
        result.status = "closed"
    end
    return result
end

-- The quests of one instance for this character, best to act on first:
-- { questId, level, title, status = GetStatus() }, plus how many are done.
function DungeonQuests:GetQuests(mapId, snapshot)
    snapshot = snapshot or self:Snapshot()
    local database = Database()
    local ids = database and database:GetDungeonQuestIds(mapId) or {}
    local rows, done = {}, 0
    local index = 1
    while index <= table.getn(ids) do
        local questId = ids[index]
        local record = database:GetQuest(questId)
        if record and (snapshot.active[questId]
            or IsForCharacter(record, snapshot.eligibility)) then
            local status = self:GetStatus(questId, snapshot)
            if status.status == "done" then
                done = done + 1
            end
            table.insert(rows, {
                questId = questId,
                level = type(record.lvl) == "number" and record.lvl or 0,
                title = UQ.GetQuestDisplayTitle(snapshot.live[questId] or questId)
                    or tostring(questId),
                status = status,
            })
        end
        index = index + 1
    end
    table.sort(rows, function(a, b)
        local first, second = STATUS_ORDER[a.status.status], STATUS_ORDER[b.status.status]
        if first ~= second then
            return first < second
        end
        if a.level ~= b.level then
            return a.level < b.level
        end
        return a.questId < b.questId
    end)
    return rows, done
end

-- Every instance of one type (0 dungeon, 1 raid), lowest level first, with how
-- many of its quests this character has done: { mapId, name, done, total, ... }.
function DungeonQuests:GetInstances(instanceType, snapshot)
    snapshot = snapshot or self:Snapshot()
    local database = Database()
    local list = database and database:GetInstanceList(instanceType) or {}
    local rows = {}
    local index = 1
    while index <= table.getn(list) do
        local entry = list[index]
        local ids = database:GetDungeonQuestIds(entry.mapId)
        local done, total = 0, 0
        local idIndex = 1
        while idIndex <= table.getn(ids) do
            local questId = ids[idIndex]
            local record = database:GetQuest(questId)
            if record and (snapshot.active[questId]
                or IsForCharacter(record, snapshot.eligibility)) then
                total = total + 1
                if not snapshot.active[questId] and IsDone(snapshot, questId) then
                    done = done + 1
                end
            end
            idIndex = idIndex + 1
        end
        table.insert(rows, { mapId = entry.mapId, name = entry.name, low = entry.low,
            high = entry.high, minimum = entry.minimum, done = done, total = total })
        index = index + 1
    end
    return rows
end

-- What drops or holds an item, the likeliest of them: { name, unitId, objectId },
-- and how many there are. nil when none is recorded.
function DungeonQuests:GetItemSource(itemId)
    local database = Database()
    local item = database:GetItem(itemId)
    local best, count, rate = nil, 0, nil
    local function Take(list, key, nameOf)
        local id, chance
        for id, chance in pairs(type(list) == "table" and list or {}) do
            local name = nameOf(database, id)
            if type(name) == "string" and name ~= "" then
                count = count + 1
                chance = type(chance) == "number" and chance or 0
                -- The lower ID among equals: pairs has no order.
                if not best or chance > rate or chance == rate and id < best[key] then
                    best, rate = { name = name, [key] = id }, chance
                end
            end
        end
    end
    Take(item and item.U, "unitId", database.GetUnitName)
    if not best then
        Take(item and item.O, "objectId", database.GetObjectName)
    end
    return best, count
end

-- Where one end of a quest is: { name, areaId, x, y, mapId }. `mapId` stands in
-- for a place when the NPC is inside an instance, where the data has no
-- coordinate. For an item, the place is that of what drops it, named after it:
-- "Item (Creature)". `relation` is "start" or "end"; nil when nothing is recorded.
function DungeonQuests:GetPlace(questId, relation)
    local database = Database()
    local record = database and database:GetQuest(questId)
    local sources
    if relation == "end" then
        sources = record and database:GetQuestFinishers(questId)
    else
        sources = record and record["start"]
        local eligibility = Eligibility()
        if sources and eligibility then
            sources = eligibility:FilterFinishers(sources)
        end
    end
    if type(sources) ~= "table" then
        return nil
    end

    -- An NPC of a capital is recorded in the zone around it as well: the
    -- smallest map holding it is the one the player walks on.
    local function FirstPoint(coords)
        local chosen, size = nil, nil
        local index = 1
        while index <= table.getn(coords) do
            local point = coords[index]
            if type(point) == "table" and type(point[3]) == "number" then
                local yards = database:GetZoneYards(point[3])
                local width = type(yards) == "table" and yards[1] or 100000
                if not chosen or width < size then
                    chosen, size = point, width
                end
            end
            index = index + 1
        end
        return chosen
    end

    local best = nil
    local function Consider(name, entity, unitId)
        if type(name) ~= "string" or name == "" then
            return
        end
        local place = { name = name }
        local point = type(entity) == "table" and type(entity.coords) == "table"
            and FirstPoint(entity.coords)
        if point then
            place.x, place.y, place.areaId = point[1], point[2], point[3]
        elseif unitId then
            place.mapId = database:GetUnitInstanceMap(unitId)
        end
        if not best or (place.areaId and not best.areaId) then
            best = place
        end
    end
    local _, id
    for _, id in pairs(sources.U or {}) do
        Consider(database:GetUnitName(id), database:GetUnit(id), id)
    end
    for _, id in pairs(sources.O or {}) do
        Consider(database:GetObjectName(id), database:GetObject(id))
    end
    if best then
        return best
    end
    for _, id in pairs(sources.I or {}) do
        local itemName = database:GetItemName(id)
        local source, count = self:GetItemSource(id)
        if source and count <= MAX_ITEM_SOURCES then
            if source.unitId then
                Consider(source.name, database:GetUnit(source.unitId), source.unitId)
            else
                Consider(source.name, database:GetObject(source.objectId))
            end
            if best and best.name == source.name and itemName and source.name ~= itemName then
                best.name = itemName .. " (" .. source.name .. ")"
            end
        end
        if not best then
            Consider(itemName)
        end
    end
    return best
end

local function IsListed(mapId, questId)
    local ids = Database():GetDungeonQuestIds(mapId)
    local index = 1
    while index <= table.getn(ids) do
        if ids[index] == questId then
            return true
        end
        index = index + 1
    end
    return false
end

-- Where the objective of a quest in the log is: the middle of its main area
-- outside, else the instance. nil when the data does not say.
local function WorkPlace(quest, questId, mapId)
    local target = UQ:GetModule("QuestTarget")
    local areaId = quest and target and target:GetLiveAreaIds(quest, false)[1]
    if areaId then
        local point = target:Resolve(quest, areaId)
        return { areaId = areaId, x = point and point.x, y = point and point.y }
    end
    return IsListed(mapId, questId) and { mapId = mapId } or nil
end

-- What to do now for one quest of instance `mapId`, `status` being its
-- GetStatus: { kind, questId, first, level, place }.
--   take   get the quest from `place`; level: the same once at `level`
--   item   find `place`, the item that starts it
--   work   it is in the log: do its objective at `place`
--   hand   its objective is done: bring it to `place`
--   locked, skill, closed, done   nothing to go to
-- `first`: `questId` is an earlier quest, not the one asked about. `place` is
-- GetPlace's, without a name for `work`; nil when the data has none. Its `mapId`
-- alone means inside that instance.
function DungeonQuests:GetAction(questId, status, mapId)
    local first = status.status == "steps"
    if first then
        questId, status = status.nextId, status.next
    end
    local kind = status.status
    local action = { kind = kind, questId = questId, first = first, level = status.level }
    if kind == "active" then
        action.kind = "work"
        action.place = WorkPlace(status.quest, questId, mapId)
    elseif kind == "ready" then
        action.kind = "hand"
        action.place = self:GetPlace(questId, "end")
    elseif kind == "available" or kind == "level" or kind == "item" then
        if kind == "available" then
            action.kind = "take"
        end
        action.place = self:GetPlace(questId, "start")
        if action.place and not action.place.areaId and not action.place.mapId
            and IsListed(mapId, questId) then
            -- An item or object found inside.
            action.place.mapId = mapId
        end
    end
    return action
end
