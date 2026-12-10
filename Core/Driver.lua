--[[
UnrealQuest / Core/Driver.lua

One shared OnUpdate driver for the whole addon.

Client constraints this is built around:
  * OnUpdate handlers receive no arguments here. The frame delta is only in the
    legacy arg1 global, which every event dispatch overwrites, so a handler
    that reads arg1 stalls as soon as a non-numeric event argument lands there.
    Elapsed time is therefore derived from successive GetTime readings.
  * SetScript(type, nil) does not remove a script on this client; the slot stays
    and HasScript keeps returning true. The driver never relies on clearing a
    script and gates work behind its own enabled flag instead.
  * Newly created child frames do not reliably receive OnUpdate ticks, so there
    is exactly one driver frame, created at load, and every periodic job runs
    on it. It is parented to WorldFrame rather than UIParent so that hiding the
    game UI -- which the fullscreen map does -- cannot stop the addon's
    periodic work; see OnInit.
  * A per-tick burst of pcalls and freshly allocated closures has been reported
    as visible stuttering on this client. Jobs are stored in a flat array and
    invoked through a named function, so a tick allocates nothing.
]]

local UQ = UnrealQuest
local Client = UQ.Client
local Driver = UQ:NewModule("Driver")

-- A reload restarts the clock, which can hand us a negative delta; a hitch or a
-- loading screen can hand us a very large one. Both are clamped so no job sees
-- a nonsense elapsed value.
local MAX_DELTA = 1.0

Driver.jobs = {}
Driver.jobsByName = {}
Driver.enabled = false
Driver.frame = nil

-- Startup stagger -------------------------------------------------------------
--
-- Every module schedules its jobs while the addon loads, so without this they
-- all fall due in the same frame and the first tick of the session runs the
-- whole addon at once -- measured at 3.68s on a driver whose worst frame after
-- that was 0.31s. The jobs named in that frame were the first fires of
-- database.index, database.giverindex, quest.scan, bag.scan, tracker.restore
-- and twenty-seven others. Each newly registered job is therefore held a few
-- more ticks than the one before it, so first fires spread out instead of
-- landing together.
--
-- The delay is counted in TICKS, not seconds, and that is the load-bearing
-- part. A loading screen ends with one enormous frame delta, which MAX_DELTA
-- clamps to a full second; a stagger expressed in seconds would be swallowed
-- whole by that single clamped tick and every job would come due together
-- anyway -- which is exactly the frame this exists to protect.
--
-- Nothing depends on the stagger for correctness. It moves a job's FIRST run
-- and nothing else: the interval after that is untouched, Wake still overrides
-- it, and the accumulator keeps filling while a job is held, so a held job
-- runs on the tick it is released rather than waiting out a fresh interval on
-- top of the delay.
local STARTUP_STAGGER_TICKS = 1

local lastClock = nil

-- Stall census ---------------------------------------------------------------
--
-- GetTime does not advance inside a frame on this client and debugprofilestop
-- always returns 1, so no job can time itself. The one thing that IS observable
-- is the interval between two ticks, which contains everything the previous
-- frame did. So each raw (unclamped) interval is charged to the set of jobs
-- that ran in the tick before it, and the worst few are kept with the job list
-- and a timestamp. A stall the addon caused names the jobs that were running;
-- a loading screen or a client-side stall names a tick that ran nothing
-- expensive, which is what distinguishes the two.
local WORST_TICKS_KEPT = 5
Driver.worstGaps = {}
Driver.tickCount = 0
Driver.firstTickAt = nil
local ranLastTick = {}
local ranLastTickJobs = {}
local ranLastTickCount = 0

-- A slow frame, for attribution. Deliberately well under the 100ms the bucket
-- averages use: a stutter reported as "two or three times a second" is not made
-- of hundred-millisecond frames, and a threshold that only catches the worst
-- ones cannot see the beat.
local SLOW_FRAME = 0.05
-- How many jobs the ranking writes out. The saved store has a per-section
-- entry cap, and nothing below the top few carries any signal anyway.
local RANKED_JOBS = 8
local ATTRIBUTION_WRITE_INTERVAL = 5
local attribution = {
    frames = 0,
    slowFrames = 0,
    slowGapSum = 0,
    slowGaps = 0,
    lastSlowAt = nil,
    writtenAt = nil,
}

local function DescribeLastTick()
    if ranLastTickCount == 0 then
        return "(none)"
    end
    local description = nil
    local index = 1
    while index <= ranLastTickCount do
        if description then
            description = description .. "," .. ranLastTick[index]
        else
            description = ranLastTick[index]
        end
        index = index + 1
    end
    return description
end

local function RecordGap(gap, now)
    local worst = Driver.worstGaps
    local total = table.getn(worst)
    if total >= WORST_TICKS_KEPT and gap <= worst[total].gap then
        return
    end
    local entry = { gap = gap, at = now, jobs = DescribeLastTick() }
    local position = total + 1
    while position > 1 and worst[position - 1].gap < gap do
        worst[position] = worst[position - 1]
        position = position - 1
    end
    worst[position] = entry
    while table.getn(worst) > WORST_TICKS_KEPT do
        table.remove(worst)
    end
    local config = UQ:GetModule("Config")
    if not config then
        return
    end
    local index = 1
    total = table.getn(worst)
    while index <= total do
        config:SetSectionEntry("driverStalls", "gap" .. tostring(index),
            string.format("%.2fs at %.1f: %s",
                worst[index].gap, worst[index].at, worst[index].jobs))
        index = index + 1
    end
end

-- The top-five list above cannot see a SUSTAINED cost: a map that renders at
-- ten frames a second is 0.1s per frame, every frame, and never enters a list
-- whose floor is the session's startup burst. So frame time is also averaged,
-- in two buckets -- map open and map closed -- because the question the census
-- exists to answer is what the drawn scene costs while it is on screen. The
-- bucket is chosen by whether the game UI is hidden, which is what the
-- fullscreen map does on this client (see the parent choice in OnInit).
local census = {
    mapOpenFrames = 0, mapOpenSum = 0, mapOpenSlow = 0, mapOpenWorst = 0,
    mapShutFrames = 0, mapShutSum = 0, mapShutSlow = 0, mapShutWorst = 0,
    -- A subset of map-open frames: markers hidden for a moving map (mobile
    -- drags), so a drag's own frame rate reads apart from the restore after
    -- it. One field read a frame, no client call.
    movingFrames = 0, movingSum = 0, movingSlow = 0, movingWorst = 0,
}
local CENSUS_SLOW_FRAME = 0.1
local censusWriteAt = nil
-- Which bucket frames are currently landing in, resampled a few times a second
-- rather than every frame. This file's own header is the reason: a per-tick
-- burst of pcalls has been reported as visible stuttering on this client, and
-- a census that cost a guarded client call every frame would be paying exactly
-- the price it exists to detect. Opening or closing the map is mis-bucketed
-- for at most a quarter second either way, which is noise against samples of
-- thousands of frames.
local CENSUS_RESAMPLE = 0.25
local censusHidden = nil
local censusSampledAt = nil

local function RecordFrame(delta, now)
    if not censusSampledAt or now - censusSampledAt >= CENSUS_RESAMPLE then
        censusSampledAt = now
        -- Not IsGameUIHidden: the mobile map and unrealUI's minimized map
        -- keep UIParent shown, so every map-open frame landed in "closed"
        -- (MuMu, 2026-12-02).
        censusHidden = Client.IsWorldMapOpen()
    end
    local hidden = censusHidden
    if hidden then
        census.mapOpenFrames = census.mapOpenFrames + 1
        census.mapOpenSum = census.mapOpenSum + delta
        if delta >= CENSUS_SLOW_FRAME then
            census.mapOpenSlow = census.mapOpenSlow + 1
        end
        if delta > census.mapOpenWorst then
            census.mapOpenWorst = delta
        end
        if Client.worldMapMarkersHidden then
            census.movingFrames = census.movingFrames + 1
            census.movingSum = census.movingSum + delta
            if delta >= CENSUS_SLOW_FRAME then
                census.movingSlow = census.movingSlow + 1
            end
            if delta > census.movingWorst then
                census.movingWorst = delta
            end
        end
    elseif hidden == false then
        census.mapShutFrames = census.mapShutFrames + 1
        census.mapShutSum = census.mapShutSum + delta
        if delta >= CENSUS_SLOW_FRAME then
            census.mapShutSlow = census.mapShutSlow + 1
        end
        if delta > census.mapShutWorst then
            census.mapShutWorst = delta
        end
    end
    -- Once a second, not once a frame: this writes into the saved store.
    if censusWriteAt and now - censusWriteAt < 1 then
        return
    end
    censusWriteAt = now
    local config = UQ:GetModule("Config")
    if not config then
        return
    end
    if census.mapOpenFrames > 0 then
        config:SetSectionEntry("driverStalls", "framesMapOpen",
            string.format("%d frames, mean %.0fms (%.0f fps), worst %.0fms, %d over 100ms",
                census.mapOpenFrames, census.mapOpenSum / census.mapOpenFrames * 1000,
                census.mapOpenFrames / census.mapOpenSum,
                census.mapOpenWorst * 1000, census.mapOpenSlow))
    end
    if census.mapShutFrames > 0 then
        config:SetSectionEntry("driverStalls", "framesMapShut",
            string.format("%d frames, mean %.0fms (%.0f fps), worst %.0fms, %d over 100ms",
                census.mapShutFrames, census.mapShutSum / census.mapShutFrames * 1000,
                census.mapShutFrames / census.mapShutSum,
                census.mapShutWorst * 1000, census.mapShutSlow))
    end
end

-- Sub-attribution inside one job.
--
-- Naming the job is not always the answer: map.worldpins does several quite
-- different things behind one schedule, and "this job is in every stall" cannot
-- say which of them. A job may therefore label what it just did, and the census
-- counts slow frames per label as well as per job.
--
-- Why the job cannot measure this itself: an interval job's accumulator absorbs
-- its own cost -- fire at t, take 60ms, and the next fire is still 250ms after
-- the last, so a pass timed against its own schedule sees nothing. Only the
-- driver, which ticks every frame, can see the frame the pass ran in. The label
-- survives until the job runs again, which is exactly what the backwards
-- charging needs: the frame being charged is the one the labelled pass ran in.
function Driver:Label(name, label)
    local job = self.jobsByName[name]
    if job then
        job.label = label
    end
end

local function ChargeLabel(job, slow)
    local label = job.label
    if not label then
        return
    end
    if not job.labelRuns then
        job.labelRuns = {}
        job.labelSlow = {}
    end
    job.labelRuns[label] = (job.labelRuns[label] or 0) + 1
    if slow then
        job.labelSlow[label] = (job.labelSlow[label] or 0) + 1
    end
end

-- One job's label breakdown, worst share of slow frames first: "rebuild 31/33,
-- reapply 1/44". Only labels that actually ran appear.
local function DescribeLabels(job)
    if not job or not job.labelRuns then
        return nil
    end
    local ranked = {}
    local label, runs
    for label, runs in pairs(job.labelRuns) do
        local slow = (job.labelSlow and job.labelSlow[label]) or 0
        local entry = { label = label, runs = runs, share = slow / runs, slow = slow }
        local position = table.getn(ranked) + 1
        while position > 1 and ranked[position - 1].share < entry.share do
            ranked[position] = ranked[position - 1]
            position = position - 1
        end
        ranked[position] = entry
    end
    local description = nil
    local index = 1
    local total = table.getn(ranked)
    if total > 4 then
        total = 4
    end
    while index <= total do
        local entry = ranked[index]
        local text = string.format("%s %d/%d", entry.label, entry.slow, entry.runs)
        if description then
            description = description .. ", " .. text
        else
            description = text
        end
        index = index + 1
    end
    return description
end

-- Which job is in the stutter.
--
-- A job that runs every frame appears in every slow frame too, which says
-- nothing -- the sibling addon's own stutter hunt called that definitional
-- noise and it is the trap this has to avoid. So a job is scored by ENRICHMENT:
-- the share of slow frames it ran in, divided by its share of all frames. A job
-- that runs in 5% of frames but 90% of the slow ones scores 18 and is the
-- suspect; a job that runs in every frame scores 1 whatever the stutter is
-- doing, and ranks last.
--
-- Charged backwards, like every other reading here: the jobs credited with a
-- frame are the ones that ran in the tick BEFORE the delta that measured it.
local function RecordAttribution(delta, now)
    attribution.frames = attribution.frames + 1
    local slow = delta >= SLOW_FRAME
    if slow then
        attribution.slowFrames = attribution.slowFrames + 1
        if attribution.lastSlowAt then
            attribution.slowGapSum = attribution.slowGapSum + (now - attribution.lastSlowAt)
            attribution.slowGaps = attribution.slowGaps + 1
        end
        attribution.lastSlowAt = now
    end
    local index = 1
    while index <= ranLastTickCount do
        local job = ranLastTickJobs[index]
        if job then
            job.runs = (job.runs or 0) + 1
            if slow then
                job.slowRuns = (job.slowRuns or 0) + 1
            end
            if job.label then
                ChargeLabel(job, slow)
            end
        end
        index = index + 1
    end
    if attribution.writtenAt
        and now - attribution.writtenAt < ATTRIBUTION_WRITE_INTERVAL then
        return
    end
    attribution.writtenAt = now
    local config = UQ:GetModule("Config")
    if not config or attribution.slowFrames < 10 then
        return
    end
    -- Insertion sort into a short ranked list: the job table is small, this
    -- runs once every few seconds, and it allocates one table per report.
    local ranked = {}
    index = 1
    local total = table.getn(Driver.jobs)
    while index <= total do
        local job = Driver.jobs[index]
        local runs = job.runs or 0
        if runs > 0 then
            local slowShare = (job.slowRuns or 0) / attribution.slowFrames
            local runShare = runs / attribution.frames
            local entry = {
                name = job.name,
                slowRuns = job.slowRuns or 0,
                runs = runs,
                score = slowShare / runShare,
            }
            local position = table.getn(ranked) + 1
            while position > 1 and ranked[position - 1].score < entry.score do
                ranked[position] = ranked[position - 1]
                position = position - 1
            end
            ranked[position] = entry
            while table.getn(ranked) > RANKED_JOBS do
                table.remove(ranked)
            end
        end
        index = index + 1
    end
    config:SetSectionEntry("driverStalls", "slowFrames", string.format(
        "%d of %d frames over %.0fms, one every %.2fs",
        attribution.slowFrames, attribution.frames, SLOW_FRAME * 1000,
        attribution.slowGaps > 0 and attribution.slowGapSum / attribution.slowGaps or 0))
    index = 1
    total = table.getn(ranked)
    while index <= total do
        local entry = ranked[index]
        config:SetSectionEntry("driverStalls", "job" .. tostring(index), string.format(
            "%.1fx %s (%d of %d slow, ran %d of %d)",
            entry.score, entry.name, entry.slowRuns, attribution.slowFrames,
            entry.runs, attribution.frames))
        local labels = DescribeLabels(Driver.jobsByName[entry.name])
        if labels then
            config:SetSectionEntry("driverStalls",
                "job" .. tostring(index) .. "parts", labels)
        end
        index = index + 1
    end
end

-- Frame trace -----------------------------------------------------------------
--
-- The census above averages; a transition (a dialogue opening, a page, a
-- quest accepted) is a handful of frames, and a 1 s FPS counter reads one
-- 200 ms frame as "20 fps". Driver:Trace(label, seconds) records every frame
-- delta for that long, each with the notes (UQ.traceNote) and the interval
-- jobs charged to it, and saves the line under frameTrace (last 8 kept).
-- UQ.traceNote exists only while a trace runs, so a call site costs one
-- field read otherwise. Charged like the census: notes taken since the last
-- tick (the previous tick's jobs, then events and input) go to the delta read
-- at this tick's start, which is the frame they ran in.
local trace = nil
local traceNotes = nil

-- Lua work per addon, for an armed trace (Driver:Trace(label, seconds, true)):
-- a count hook every HOOK_EVERY VM instructions charges the running chunk's
-- addon (the debug library and its count hook are exposed on this client:
-- lua.debug_library_count_hook_and_getinfo). Instructions, not time; it shows
-- whose Lua ran in a slow frame, and nothing when the frame was not Lua.
local HOOK_EVERY = 1000
local hookCounts = {}
local hookAddonOf = {}

local function TraceHook()
    local info = debug.getinfo(2, "S")
    local source = info and info.source or "?"
    local addon = hookAddonOf[source]
    if not addon then
        local _, _, name = string.find(source, "[Aa]dd[Oo]ns[\\/]([^\\/]+)")
        addon = name or "client"
        local _, _, file = string.find(source, "([^\\/]+)%.lua")
        if name and file then addon = name .. ":" .. file end
        hookAddonOf[source] = addon
    end
    if info and info.linedefined and addon ~= "client" then
        addon = addon .. "@" .. tostring(info.linedefined)
    end
    hookCounts[addon] = (hookCounts[addon] or 0) + 1
end

local function HookSummary()
    local text = nil
    local name, count
    for name, count in pairs(hookCounts) do
        text = (text and (text .. ",") or "") .. name .. "=" .. tostring(count)
        hookCounts[name] = nil
    end
    return text
end

local function TraceNote(text)
    if traceNotes then
        traceNotes = traceNotes .. "," .. tostring(text)
    else
        traceNotes = tostring(text)
    end
end

function Driver:Trace(label, seconds, hooked)
    local now = Client.Now() or 0
    hooked = hooked or self.traceHookAll
    if hooked and type(debug) == "table" and type(debug.sethook) == "function" then
        if trace then trace.hooked = true end
        pcall(debug.sethook, TraceHook, "", HOOK_EVERY)
    end
    if trace then
        trace.label = trace.label .. "|" .. tostring(label)
        if now + seconds > trace.untilAt then trace.untilAt = now + seconds end
        TraceNote(">" .. tostring(label))
        return
    end
    trace = { label = tostring(label), untilAt = now + seconds, parts = {},
        count = 0, worst = 0, sum = 0, hooked = hooked }
    traceNotes = ">" .. tostring(label)
    UQ.traceNote = TraceNote
end

local function RecordTrace(delta, now)
    local entry = tostring(math.floor(delta * 1000 + 0.5))
    local index = 1
    while index <= ranLastTickCount do
        local job = ranLastTickJobs[index]
        if job and job.interval > 0 then
            entry = entry .. "/" .. job.name
        end
        index = index + 1
    end
    -- A heap that shrank since the last frame was collected in this one.
    local heapKB = Client.GetLuaMemoryKB and Client.GetLuaMemoryKB()
    if heapKB and trace.heapKB and heapKB < trace.heapKB then
        TraceNote("gc" .. tostring(math.floor(trace.heapKB - heapKB))
            .. "of" .. tostring(math.floor(trace.heapKB)))
    end
    trace.heapKB = heapKB
    if traceNotes then
        entry = entry .. "[" .. traceNotes .. "]"
        traceNotes = nil
    end
    if trace.hooked then
        local work = HookSummary()
        if work then entry = entry .. "{" .. work .. "}" end
    end
    trace.count = trace.count + 1
    trace.parts[trace.count] = entry
    trace.sum = trace.sum + delta
    if delta > trace.worst then trace.worst = delta end
    if now < trace.untilAt or trace.count >= 400 then
        if trace.count < 400 then return end
    end
    local config = UQ:GetModule("Config")
    if config then
        Driver.traceSerial = (Driver.traceSerial or 0) + 1
        config:SetSectionEntry("frameTrace", "t" .. tostring(Driver.traceSerial - math.floor((Driver.traceSerial - 1) / 8) * 8),
            string.format("#%d %s: %d frames, mean %.0fms, worst %.0fms :: %s",
                Driver.traceSerial, trace.label, trace.count,
                trace.sum / trace.count * 1000, trace.worst * 1000,
                table.concat(trace.parts, " ")))
    end
    if trace.hooked then
        pcall(debug.sethook)
        HookSummary()
    end
    trace = nil
    traceNotes = nil
    UQ.traceNote = nil
end

local function RunJob(job, elapsed)
    job.callback(elapsed)
end

-- Spreading -------------------------------------------------------------------
--
-- A long frame (an NPC window opening, a quest accepted, a loading hitch)
-- fills every job's accumulator at once, so the next tick ran every interval
-- job the addon owns: measured on MuMu, 26-33 jobs in the tick after a 190 ms
-- gossip-open frame made it a second 115-190 ms frame, and on accept the
-- navigator scene, tracker, mobile tracker and minimap rebuilt in one 78 ms
-- frame (frameTrace, 2026-12-08). After a frame SPREAD_RATIO times the running
-- average, interval jobs run at most SPREAD_BUDGET per tick for SPREAD_TICKS
-- ticks, resuming where the last tick stopped; one that did a heavy rebuild
-- (Driver:MarkHeavy) ends its tick's interval jobs at any time. A job woken
-- with `now` and every-tick (interval 0) jobs are never held. Past the window
-- everything due runs again, so a slow device can never starve a job.
local SPREAD_RATIO = 2.5
local SPREAD_MIN = 0.04
local SPREAD_BUDGET = 3
local SPREAD_TICKS = 15
Driver.frameAverage = nil
Driver.spreadUntil = nil
Driver.resumeIndex = 1
Driver.heavyThisTick = nil
-- Off only in the offline smoke test, whose fake clock jumps by whole seconds.
Driver.spreadEnabled = true

-- Called by a rebuild that costs a frame (tracker redraw, scene and pin
-- rebuilds, quest log changes): the other interval jobs due this tick wait
-- for the next one. Only this tick: a rebuild that makes a slow frame starts
-- the spreading window through the frame time itself.
function Driver:MarkHeavy()
    self.heavyThisTick = true
    if UQ.traceNote then UQ.traceNote("heavy") end
end

local function OnUpdate()
    if not Driver.enabled then
        return
    end

    local now = Client.Now()
    if not now then
        return
    end

    if not lastClock then
        lastClock = now
        return
    end

    local delta = now - lastClock
    lastClock = now
    -- Charged before the clamp below: the whole point of this reading is the
    -- outliers MAX_DELTA exists to hide from jobs.
    Driver.tickCount = Driver.tickCount + 1
    if not Driver.firstTickAt then
        Driver.firstTickAt = now
    elseif delta > 0 then
        RecordGap(delta, now)
        RecordFrame(delta, now)
        RecordAttribution(delta, now)
        if trace then RecordTrace(delta, now) end
    end
    ranLastTickCount = 0
    if delta < 0 then
        delta = 0
    elseif delta > MAX_DELTA then
        delta = MAX_DELTA
    end

    local tick = Driver.tickCount
    local average = Driver.frameAverage
    if average and delta >= SPREAD_MIN and delta >= average * SPREAD_RATIO then
        Driver.spreadUntil = tick + SPREAD_TICKS
    end
    -- The running average leaves the outliers it is compared against out.
    if not average then
        Driver.frameAverage = delta
    elseif delta < average * SPREAD_RATIO then
        Driver.frameAverage = average + (delta - average) * 0.05
    end
    local spreading = Driver.spreadEnabled and Driver.spreadUntil
        and tick <= Driver.spreadUntil
    local budget = spreading and SPREAD_BUDGET or nil
    local start = spreading and Driver.resumeIndex or 1
    local resumeAt = nil
    Driver.heavyThisTick = nil

    -- This loop visits every job on every frame, so it was measured as the
    -- addon's largest single Lua cost at idle (MuMu, /uq perf arm, 2026-12-10:
    -- a quarter of UnrealQuest's instructions). A job that is not due yet --
    -- nearly every job on nearly every frame -- now stops right after its
    -- accumulator; the hold and budget tests below only ever applied to a due
    -- job, so skipping them for one that is not changes nothing. Fields a job
    -- can change while the loop runs (heavyThisTick, moveHold) are still read
    -- per job, as before.
    local jobs = Driver.jobs
    local total = table.getn(jobs)
    if start > total then start = 1 end
    local index = start - 1
    local step = 0
    while step < total do
        index = index + 1
        if index > total then index = 1 end
        step = step + 1
        local job = jobs[index]
        if job.active and not job.paused
            and not (job.moveHeld and Driver.moveHold) then
            local accumulated = job.accumulated + delta
            job.accumulated = accumulated
            local interval = job.interval
            if accumulated >= interval then
                local held = (job.readyTick and tick < job.readyTick)
                    or (job.wakeTick and tick < job.wakeTick)
                if not held and interval > 0
                    and not job.urgent and Driver.spreadEnabled
                    and (Driver.heavyThisTick or (budget and budget <= 0)) then
                    -- Due, but this tick's share is spent: first in line next tick.
                    held = true
                    if not resumeAt then resumeAt = index end
                end
                if not held then
                    if budget and interval > 0 and not job.urgent then
                        budget = budget - 1
                    end
                    job.readyTick = nil
                    job.wakeTick = nil
                    job.urgent = nil
                    job.accumulated = 0
                    ranLastTickCount = ranLastTickCount + 1
                    ranLastTick[ranLastTickCount] = job.name
                    ranLastTickJobs[ranLastTickCount] = job
                    local ok, err = pcall(RunJob, job, accumulated)
                    if not ok then
                        job.failures = job.failures + 1
                        UQ:Debug("job " .. job.name .. " failed: " .. tostring(err))
                        if job.failures >= 5 then
                            job.active = false
                            UQ:Warn(UQ.L("DRIVER_JOB_DISABLED", job.name))
                        end
                    end
                end
            end
        end
    end
    Driver.resumeIndex = resumeAt or 1

    -- How many jobs made their FIRST run in the driver's first tick. This is
    -- the number the startup stagger exists to hold down -- unstaggered it is
    -- every job the addon owns, in one frame -- so it is kept as the direct
    -- observable rather than inferred from the holds, which are cleared as
    -- soon as they are spent.
    if Driver.tickCount == 1 then
        Driver.firstTickJobs = ranLastTickCount
        local config = UQ:GetModule("Config")
        if config then
            config:SetSectionEntry("driverStalls", "firstTickJobs", ranLastTickCount)
        end
    end
end

function Driver:OnInit()
    -- Parented to WorldFrame, not UIParent, and that choice is load-bearing.
    --
    -- A frame receives no OnUpdate while it or any ancestor is hidden. UIParent
    -- is part of the game UI and gets hidden -- the fullscreen map presentation
    -- being the case that bit us: the whole addon's periodic work stopped for
    -- as long as the map was open, so marking a quest giver done left its "!"
    -- on screen until the map was closed (which resumed the driver) and
    -- reopened. WorldFrame is the 3D viewport and is never hidden by the UI.
    --
    -- This is exactly how the installed pfQuest drives its own map layer
    -- (pfMap = CreateFrame("Frame", "pfQuestMap", WorldFrame)), whose markers
    -- do update live on this client. That is prior art on the same client
    -- rather than a probe, so UIParent is kept as a fallback: a driver on the
    -- wrong parent still ticks whenever the UI is up, which is strictly better
    -- than no driver at all.
    local ok, frame = pcall(CreateFrame, "Frame", "UnrealQuestDriver", WorldFrame)
    if not ok or not frame then
        ok, frame = pcall(CreateFrame, "Frame", "UnrealQuestDriver", UIParent)
    end
    if not ok then
        frame = nil
    end
    if not frame then
        UQ:Warn(UQ.L("DRIVER_NO_FRAME"))
        return
    end
    frame:SetScript("OnUpdate", OnUpdate)
    self.frame = frame
    self.enabled = true
    lastClock = Client.Now()
end

-- Registers a repeating job. interval is in seconds; 0 means every tick.
function Driver:Schedule(name, interval, callback)
    if type(callback) ~= "function" then
        return false
    end
    local job = self.jobsByName[name]
    if not job then
        job = { name = name, failures = 0 }
        self.jobsByName[name] = job
        table.insert(self.jobs, job)
        -- Only a job seen for the first time is held. Re-scheduling an
        -- existing one -- a new callback, or a changed interval -- is a live
        -- module reconfiguring itself, not startup, and must not be delayed.
        -- ...and only while the driver has not ticked yet, which is exactly
        -- the load window every module registers in. A job that appears later
        -- belongs to a module coming up mid-session and is never held: without
        -- this test the counter would keep growing and a job scheduled an hour
        -- in would inherit the whole accumulated delay.
        if self.tickCount == 0 then
            self.scheduledCount = (self.scheduledCount or 0) + 1
            job.readyTick = self.scheduledCount * STARTUP_STAGGER_TICKS
        end
        job.paused = self:IsPausedName(name)
        -- World-map work that waits while markers are hidden for a moving
        -- map (Driver:SetMoveHold). Not the follow that brings them back,
        -- the minimap layers or the loot watch, which serve other surfaces.
        job.moveHeld = string.sub(name, 1, 4) == "map."
            and name ~= "map.zoomfollow"
            and string.sub(name, 1, 11) ~= "map.minimap"
            and string.sub(name, 1, 8) ~= "map.loot"
    end
    job.interval = interval or 0
    job.callback = callback
    job.accumulated = 0
    job.active = true
    job.failures = 0
    return true
end

function Driver:Unschedule(name)
    local job = self.jobsByName[name]
    if job then
        job.active = false
    end
end

-- Makes a scheduled job run on the next tick instead of waiting out its
-- interval. This is how event handlers accelerate polling without any module
-- having to trust that the event exists.
--
-- Jobs woken in the same tick run one per tick, in wake order: accepting or
-- handing in a quest woke the tracker, navigator, quest sync and map layers
-- together and they all ran in one frame (the FPS dip on quest accept /
-- complete, ROADMAP). `now`: run on the next tick whatever else was woken,
-- for a job the player is looking at (the quest dialogue).
function Driver:Wake(name, now)
    local job = self.jobsByName[name]
    if not job or not job.active then
        return
    end
    if now or job.interval <= 0 then
        job.accumulated = job.interval
        job.wakeTick = nil
        job.urgent = job.interval > 0 or nil
        return
    end
    local tick = self.tickCount or 0
    -- Already due on the next tick (woken with `now`, or its interval ran
    -- out), or already queued for a tick ahead: keep its place.
    if job.wakeTick and job.wakeTick > tick then
        return
    end
    if job.accumulated >= job.interval then
        return
    end
    job.accumulated = job.interval
    if self.wakeTick ~= tick then
        self.wakeTick = tick
        self.wakeSpread = 0
    end
    self.wakeSpread = self.wakeSpread + 1
    if self.wakeSpread > 1 then
        job.wakeTick = tick + self.wakeSpread
    end
end

-- Held while WorldMapPins hides every marker for a moving map (mobile): the
-- map layers then have nothing on screen to update, and with every UnrealQuest
-- map job paused a drag ran ~2.5 fps faster on MuMu (2026-12-02). Their
-- intervals resume where they were when it is released (after the staged
-- marker restore, WorldMapPins:FinishMarkersAfterMove), one job per tick, so
-- the jobs that came due during the move never all run in the same frame.
function Driver:SetMoveHold(held)
    if held then
        self.moveHold = true
        return
    end
    if not self.moveHold then
        return
    end
    self.moveHold = nil
    local tick = self.tickCount or 0
    local spread = 0
    local index = 1
    local total = table.getn(self.jobs)
    while index <= total do
        local job = self.jobs[index]
        if job.moveHeld and job.active then
            spread = spread + 1
            if not job.readyTick or job.readyTick < tick + spread then
                job.readyTick = tick + spread
            end
        end
        index = index + 1
    end
end

-- /uq perf ---------------------------------------------------------------------
--
-- No job can time itself on this client (see the stall census above), so a
-- frame-rate cost is found by bisection instead: the player pauses a group of
-- jobs by name prefix and reads the frame rate of a fresh census window.
-- Pauses last for the session only; a reload resumes everything.
Driver.pausedPrefixes = {}

function Driver:IsPausedName(name)
    local prefix
    for prefix in pairs(self.pausedPrefixes) do
        if prefix == "all" or string.sub(name, 1, string.len(prefix)) == prefix then
            return true
        end
    end
    return false
end

-- Pauses (or resumes) every job whose name starts with prefix; "all" matches
-- every job, and resuming "all" clears every pause. Returns how many jobs match.
function Driver:SetPaused(prefix, paused)
    if prefix == "all" and not paused then
        self.pausedPrefixes = {}
    elseif paused then
        self.pausedPrefixes[prefix] = true
    else
        self.pausedPrefixes[prefix] = nil
    end
    local matched = 0
    local index = 1
    local total = table.getn(self.jobs)
    while index <= total do
        local job = self.jobs[index]
        if prefix == "all" or string.sub(job.name, 1, string.len(prefix)) == prefix then
            matched = matched + 1
        end
        job.paused = self:IsPausedName(job.name)
        index = index + 1
    end
    return matched
end

-- The frame-rate window since the last reset, then a fresh one.
function Driver:TakeCensus()
    local taken = {
        shutFrames = census.mapShutFrames, shutSum = census.mapShutSum,
        shutWorst = census.mapShutWorst, shutSlow = census.mapShutSlow,
        openFrames = census.mapOpenFrames, openSum = census.mapOpenSum,
        openWorst = census.mapOpenWorst, openSlow = census.mapOpenSlow,
        movingFrames = census.movingFrames, movingSum = census.movingSum,
        movingWorst = census.movingWorst, movingSlow = census.movingSlow,
    }
    census.movingFrames, census.movingSum = 0, 0
    census.movingSlow, census.movingWorst = 0, 0
    census.mapOpenFrames, census.mapOpenSum = 0, 0
    census.mapOpenSlow, census.mapOpenWorst = 0, 0
    census.mapShutFrames, census.mapShutSum = 0, 0
    census.mapShutSlow, census.mapShutWorst = 0, 0
    return taken
end

function Driver:GetJobReport()
    local report = {}
    local index = 1
    local total = table.getn(self.jobs)
    while index <= total do
        local job = self.jobs[index]
        table.insert(report, {
            name = job.name,
            interval = job.interval,
            active = job.active,
            paused = job.paused,
            failures = job.failures,
        })
        index = index + 1
    end
    return report
end
