--[[
UnrealQuest / Data/JournalArtResolver.lua

Which category artwork (Data/JournalZoneArt.lua) a quest is shown with: a zone,
dungeon, raid, class or profession art key, or nil for none. The mobile quest
journal and the standalone desktop Quest Log both ask here, so the two can never
show different art for one quest.
]]

local UQ = UnrealQuest
local Resolver = UQ:NewModule("JournalArtResolver")

-- The zone art (Data/JournalZoneArt.lua) for an area or the zone enclosing it.
-- A dungeon or raid never borrows its outer zone's art: Wailing Caverns sits
-- inside The Barrens in the zone table but is its own quest category, so it
-- shows its own art or none. The second return is true for such an area.
local function AreaZoneArt(index, mapContext, areaId)
    if type(areaId) ~= "number" then return nil end
    if index[areaId] then return index[areaId] end
    if mapContext and mapContext:GetInstanceMapForArea(areaId) then
        return nil, true
    end
    local parentId = mapContext and mapContext:ResolveEnclosingArea(areaId)
    return parentId and index[parentId] or nil
end

-- The instances whose art is listed under an area with another name.
local INSTANCE_ART = {
    [109] = "Dungeons\\sunken-temple", -- The Temple of Atal'Hakkar
    [531] = "Raids\\ahnqiraj", -- Temple of Ahn'Qiraj
}

-- The art key of a dungeon or raid by its map ID, or nil.
function Resolver:InstanceArt(mapId)
    if not self.instanceArt then
        local mapContext = UQ:GetModule("MapContext")
        if not mapContext or type(UQ.journalZoneArt) ~= "table" then
            return nil
        end
        self.instanceArt = INSTANCE_ART
        local areaId, art
        for areaId, art in pairs(UQ.journalZoneArt) do
            local instanceMap = mapContext:GetInstanceMapForArea(areaId)
            if instanceMap then
                self.instanceArt[instanceMap] = art
            end
        end
    end
    return self.instanceArt[mapId]
end

-- Class and profession art (Data/JournalZoneArt.lua) by quest-log header
-- name, every listed locale's name at once: the header is read in whatever
-- language the client runs, never the addon's. Built once.
function Resolver:CategoryArtForHeader(header)
    if type(header) ~= "string" or header == "" then
        return nil
    end
    if not self.categoryArtByName then
        local byName = {}
        local tables = { UQ.journalClassArt, UQ.journalSkillArt }
        local tableIndex = 1
        while tableIndex <= 2 do
            local entries = tables[tableIndex]
            if type(entries) == "table" then
                for _, entry in pairs(entries) do
                    local names = type(entry) == "table" and entry.names
                    local nameIndex = 1
                    while type(names) == "table" and names[nameIndex] do
                        local nameKey = UQ.NameKey(names[nameIndex])
                        if nameKey and not byName[nameKey] then
                            byName[nameKey] = entry.art
                        end
                        nameIndex = nameIndex + 1
                    end
                end
            end
            tableIndex = tableIndex + 1
        end
        self.categoryArtByName = byName
    end
    local nameKey = UQ.NameKey(header)
    return nameKey and self.categoryArtByName[nameKey] or nil
end

-- Class or profession art from the matched quest's own record: the skill it
-- requires, else the one class it is restricted to.
local function QuestCategoryArt(database, questId)
    local skill = database:GetQuestSkill(questId)
    local entry = skill and type(UQ.journalSkillArt) == "table" and UQ.journalSkillArt[skill]
    if not entry then
        local classId = database:GetQuestClassId(questId)
        entry = classId and type(UQ.journalClassArt) == "table" and UQ.journalClassArt[classId]
    end
    return type(entry) == "table" and entry.art or nil
end

-- The header art for a quest page: a class or profession header's art;
-- else the art of the zone the quest-log header names; else, for a matched
-- quest, its required profession's or single class's art, then any zone its
-- objectives (then its turn-in) are recorded in. The match is a hypothesis:
-- an ambiguous or unmatched quest relies on its header alone. Cached per
-- quest and match; nil shows none.
function Resolver:Resolve(quest)
    local index = UQ.journalZoneArt
    if not quest or type(index) ~= "table" then
        return nil
    end
    local key = tostring(quest.titleKey) .. ":" .. tostring(quest.zone) .. ":"
        .. tostring(quest.questId) .. ":" .. tostring(quest.matchConfidence)
    if self.lastKey == key then
        return self.lastSlug
    end
    local mapContext = UQ:GetModule("MapContext")
    local slug = self:CategoryArtForHeader(quest.zone)
    local settled = slug ~= nil
    if not settled and mapContext and type(quest.zone) == "string" and quest.zone ~= "" then
        -- A header naming an area decides alone: its art or none, never a
        -- neighbouring zone's found through the quest's objectives.
        local headerAreaId, how = mapContext:ResolveAreaId(quest.zone)
        if headerAreaId then
            slug = AreaZoneArt(index, mapContext, headerAreaId)
            settled = true
        elseif how == "ambiguous" then
            -- A name several areas carry and no zone map settles: a dungeon
            -- (Razorfen Kraul, Stratholme) or an interior. Its own art only;
            -- the generated index lists every area carrying the name.
            local names = mapContext:BuildZoneNameIndex()
            local bucket = names and names[UQ.NameKey(quest.zone)]
            local candidate = 1
            while bucket and not slug and bucket[candidate] do
                slug = index[bucket[candidate]]
                candidate = candidate + 1
            end
            settled = true
        end
    end
    local database = UQ:GetModule("Database")
    if not settled and type(quest.questId) == "number" and quest.matchConfidence ~= "ambiguous"
            and quest.matchConfidence ~= "unmatched"
            and database and database.available then
        slug = QuestCategoryArt(database, quest.questId)
        -- A quest with work inside a dungeon belongs to the dungeon: it stops
        -- the search rather than falling through to the turn-in's zone.
        local pass = 1
        while not slug and not settled and pass <= 2 do
            local areas = database:GetQuestAreaIds(quest.questId, pass == 2)
            local areaIndex = 1
            while not slug and not settled and areas[areaIndex] do
                slug, settled = AreaZoneArt(index, mapContext, areas[areaIndex])
                areaIndex = areaIndex + 1
            end
            pass = pass + 1
        end
    end
    self.lastKey, self.lastSlug = key, slug
    return slug
end
