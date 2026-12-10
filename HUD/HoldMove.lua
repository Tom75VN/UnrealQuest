--[[
UnrealQuest / HUD/HoldMove.lua

Moving the two arrows by touch (user request 2026-12-10): the mobile client
without unrealUI, with the same "Hold to move" option the quest tracker has
(trackerMobileHoldMove, off by default). Hold an arrow, drag it, tap to finish;
its top-left corner is saved as shares of the screen.

A hold is read from the arrow's handle Button: a held still touch delivers
OnMouseDown and OnMouseUp together and never an OnClick, while a tap delivers
OnClick in the same frame (emulator 2026-12-01, unrealUI mobile/quickmove.lua;
.claude-shared/mobile-client.md "Touch input"). So only a touch that lands on
the arrow itself counts: never a camera drag, nor a touch on a window above it.
The handle exists on mobile only while the option is on, and takes no touch
otherwise. The drag follows the cursor, as Quest/MobileTracker.lua's does.
]]

local UQ = UnrealQuest
local Client = UQ.Client
local HoldMove = UQ:NewModule("HoldMove")

local JOB = "hud.holdmove"
-- MobileTracker.lua's values for the drag itself.
local IDLE_CANCEL = 5
local TOUCH_GAP = 0.2
local MAX_JUMP = 120
local TAP_GRACE = 0.35
local PULSE_PERIOD = 1.6
local PULSE_LOW = 0.6

local KEYS = { "navigatorMobileX", "navigatorMobileY",
    "mobNavigatorMobileX", "mobNavigatorMobileY" }

HoldMove.targets = {}
HoldMove.move = nil
HoldMove.moves = 0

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

-- With unrealUI its edit mode owns the anchors, as for the tracker.
function HoldMove:IsAvailable()
    return Client.IsMobile() and not Client.HasUnrealUIMobileMovers()
end

function HoldMove:IsEnabled()
    return self:IsAvailable() and Setting("trackerMobileHoldMove") == true
end

-- `owner` is the arrow's module: `frame`, `shown`, and `dragging`, which stops
-- its 20Hz placement while the finger has the frame.
function HoldMove:Register(owner, xKey, yKey, moverName)
    table.insert(self.targets, { owner = owner, xKey = xKey, yKey = yKey,
        moverName = moverName })
end

-- Where the player left an arrow, as TOPLEFT-from-BOTTOMLEFT offsets in the
-- frame's own units at `scale`, or nil for its default place.
function HoldMove:SavedPlace(frame, scale, xKey, yKey)
    if not frame or not self:IsAvailable() then
        return nil
    end
    local x, y = Setting(xKey), Setting(yKey)
    if type(x) ~= "number" or type(y) ~= "number" then
        return nil
    end
    Client.SetNavigatorScale(frame, scale)
    local width, height = Client.GetMobileTrackerScreen(frame)
    if not width then
        return nil
    end
    return x * width, y * height
end

function HoldMove:CanMove(target)
    local owner = target.owner
    return self:IsEnabled() and owner.frame ~= nil and owner.shown == true
        and Client.IsWorldMapOpen() ~= true
end

-- The handle follows the option; its scripts are what tell a hold from a tap.
function HoldMove:Sync(target)
    local frame = target.owner.frame
    local enabled = self:IsEnabled()
    if not frame or target.handleOn == enabled then
        return
    end
    target.handleOn = enabled
    target.holdAt = nil
    Client.SetNavigatorHold(frame, enabled, function()
        target.holdAt = Client.Now()
    end, function()
        target.holdAt = nil
    end)
end

-- Every driver tick: the drag under way, else a hold that no click followed.
function HoldMove:Watch()
    local now = Client.Now()
    if not now then
        return
    end
    if self.move then
        self:Step(now)
        return
    end
    local index = 1
    while self.targets[index] do
        local target = self.targets[index]
        self:Sync(target)
        if target.holdAt and now > target.holdAt then
            target.holdAt = nil
            if self:CanMove(target) then
                self:Begin(target, now)
            end
        end
        index = index + 1
    end
end

function HoldMove:Begin(target, now)
    local owner = target.owner
    local frame = owner.frame
    local x, y = Client.GetMobileTrackerCorner(frame)
    if not x then
        return false
    end
    if not target.mover then
        target.mover = Client.CreateMobileTrackerMover(target.moverName, frame,
            function() HoldMove:OnMoverTap() end)
        if not target.mover then
            return false
        end
    end
    local cursorX, cursorY = Client.GetCursorInObjectUnits(frame)
    self.move = {
        target = target, x = x, y = y, startedAt = now,
        cursorX = cursorX, cursorY = cursorY, cursorAt = now,
        fromX = cursorX, fromY = cursorY, baseX = x, baseY = y,
    }
    self.moves = self.moves + 1
    owner.dragging = true
    Client.PlaceMobileTrackerAt(frame, x, y)
    Client.ShowMobileTrackerMover(target.mover, UQ.L("HOLD_MOVE_ARROW_HINT"))
    return true
end

function HoldMove:Step(now)
    local move = self.move
    local owner = move.target.owner
    local frame = owner.frame
    -- The arrow lost its target, or no finger ever dragged it.
    if not owner.shown or Client.IsObjectVisible(frame) ~= true
        or (not move.movedAt and now - move.cursorAt >= IDLE_CANCEL) then
        self:Finish()
        return
    end
    local wave = 0.5 + 0.5 * math.sin(now * 6.2832 / PULSE_PERIOD)
    Client.SetMobileTrackerMoverPulse(move.target.mover,
        PULSE_LOW + (1 - PULSE_LOW) * wave)
    local x, y = Client.GetCursorInObjectUnits(frame)
    if not x or (x == move.cursorX and y == move.cursorY) then
        return
    end
    local dx = x - (move.cursorX or x)
    local dy = y - (move.cursorY or y)
    local fresh = now - move.cursorAt >= TOUCH_GAP or dx * dx + dy * dy > MAX_JUMP * MAX_JUMP
    move.cursorX, move.cursorY, move.cursorAt = x, y, now
    if fresh or not move.fromX then
        move.fromX, move.fromY, move.baseX, move.baseY = x, y, move.x, move.y
        return
    end
    local newX = move.baseX + x - move.fromX
    local newY = move.baseY + y - move.fromY
    local width, height = Client.GetMobileTrackerScreen(frame)
    local _, _, frameWidth, frameHeight = Client.GetMobileTrackerCorner(frame)
    if width and frameWidth then
        newX = math.max(0, math.min(width - frameWidth, newX))
        newY = math.max(frameHeight, math.min(height, newY))
    end
    move.x, move.y = newX, newY
    move.movedAt = now
    Client.PlaceMobileTrackerAt(frame, newX, newY)
end

function HoldMove:OnMoverTap()
    local move = self.move
    if not move then
        return
    end
    local now = Client.Now() or 0
    -- The release of the drag itself is not the finishing tap.
    if now - move.startedAt < TAP_GRACE
        or (move.movedAt and now - move.movedAt < TAP_GRACE) then
        return
    end
    self:Finish()
end

function HoldMove:Finish()
    local move = self.move
    if not move then
        return
    end
    self.move = nil
    local target = move.target
    local owner = target.owner
    Client.HideObject(target.mover)
    owner.dragging = false
    local config = Config()
    if move.movedAt and config then
        local width, height = Client.GetMobileTrackerScreen(owner.frame)
        if width then
            config:Set(target.xKey, move.x / width)
            config:Set(target.yKey, move.y / height)
        end
    end
end

-- Both arrows back to their default places (/uq tracker mobilereset).
function HoldMove:ResetPositions()
    if self.move then
        self.move.movedAt = nil
        self:Finish()
    end
    local config = Config()
    if not config then
        return
    end
    local index = 1
    while KEYS[index] do
        config:Set(KEYS[index], false)
        index = index + 1
    end
end

function HoldMove:OnEnable()
    local driver = UQ:GetModule("Driver")
    if not driver or not Client.IsMobile() then
        return
    end
    UQ:DeclareCapability("arrowHoldMove", "unverified",
        "moving the arrows by a held touch without unrealUI; the hold signal is the one "
        .. "unrealUI's HUD buttons use, not run on the arrows on Android")
    driver:Schedule(JOB, 0, function() HoldMove:Watch() end)
end
