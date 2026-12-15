--[[
UnrealQuest / World/QuestObjectDetect.lua

Tells the map layers which object the client is offering to interact with
right now, so a quest object's dot on the minimap can say "this one is in
front of you".

What it reads: the nearest interactable object's name, through
Client.GetNearestInteractObject (GetInteractObjectName and friends, documented
and not yet probed -- capability `interactObject`). The name is folded with
UQ.NameKey so it compares with the bundled object names the same way every
other name match here does. The GUID is kept as an opaque string, only to see
the candidate change; the interact kind is kept for /uq diagnostics.

What it does not do: locate anything. The API gives no position and no
distance, and the object is only offered inside interact range, so the answer
is "an object with this name is within reach", nothing more. Which dot that
means is MinimapPins' decision, from the known spawns near the player.

No event is relied on: one poll on the shared driver. With the API missing the
poll disables itself after the first look.
]]

local UQ = UnrealQuest
local Client = UQ.Client
local QuestObjectDetect = UQ:NewModule("QuestObjectDetect")

local POLL_INTERVAL = 0.25

QuestObjectDetect.nameKey = nil
QuestObjectDetect.name = nil
QuestObjectDetect.kind = nil
QuestObjectDetect.guid = nil
QuestObjectDetect.since = nil
QuestObjectDetect.reads = 0
QuestObjectDetect.hits = 0

-- Folded name of the object on offer, or nil.
function QuestObjectDetect:GetKey()
    return self.nameKey
end

function QuestObjectDetect:Poll()
    if not Client.HasInteractObjectApi() then
        if not self.declared then
            self.declared = true
            UQ:DeclareCapability("interactObject", "missing",
                "GetInteractObjectName is not defined on this client;"
                .. " no quest object can be told apart in the world")
        end
        self.nameKey = nil
        return
    end
    if not self.declared then
        self.declared = true
        UQ:DeclareCapability("interactObject", "detected",
            "GetInteractObjectName/Type/Guid exist (documented, never probed): the name of the"
            .. " nearest interactable in range, no position and no distance. A match against a"
            .. " quest object only borders its minimap dot")
    end
    self.reads = self.reads + 1
    local name, kind, guid = Client.GetNearestInteractObject()
    if not name then
        self.nameKey, self.name, self.kind, self.guid, self.since = nil, nil, nil, nil, nil
        return
    end
    local key = UQ.NameKey(name)
    if key ~= self.nameKey or guid ~= self.guid then
        self.since = Client.Now()
        self.hits = self.hits + 1
    end
    self.nameKey, self.name, self.kind, self.guid = key, name, kind, guid
end

function QuestObjectDetect:GetStatus()
    return {
        name = self.name,
        kind = self.kind,
        guid = self.guid,
        reads = self.reads,
        changes = self.hits,
    }
end

function QuestObjectDetect:OnEnable()
    local driver = UQ:GetModule("Driver")
    if driver then
        driver:Schedule("world.questobject", POLL_INTERVAL, function()
            QuestObjectDetect:Poll()
        end)
    end
end
