local _, ns = ...

-- Gets past the 50-person limit: a query that comes back full is split into
-- narrower ones, until each fits. Every step needs its own press.

ns.Scan = {}
local Scan = ns.Scan
local Filter = ns.Filter

local queue          -- filters still to send; nil when no scan is running
local base, done, dropped, gaps, lastSummary

-- Nearly every name has one of these in it. The few that don't are not
-- worth warning about.
local NAME_LETTERS = { "a", "e", "i", "o", "u", "y" }
local ALPHABET = "abcdefghijklmnopqrstuvwxyz"

local function With(filter, changes)
    local copy = {}
    for key, value in pairs(filter) do copy[key] = value end
    for key, value in pairs(changes) do copy[key] = value end
    return copy
end

-- The narrower filters that together cover this one, or nil when it can't be
-- narrowed. The second value is false when they may not cover all of it.
function Scan.Split(filter)
    local parts = {}
    if not filter.class then
        for _, class in ipairs(Filter.CLASSES) do
            local fits = false
            for _, race in ipairs(Filter.RacesFor(class) or {}) do
                if not filter.race or filter.race == race then fits = true end
            end
            if fits then parts[#parts + 1] = With(filter, { class = class }) end
        end
        if #parts > 0 then return parts, true end
    end

    local low, high = filter.low or 1, filter.high or Filter.MAX_LEVEL
    if low < high then
        -- Level 60 holds far more people than any other, so it goes alone.
        local middle = high == Filter.MAX_LEVEL and high - 1 or math.floor((low + high) / 2)
        return {
            With(filter, { low = middle + 1, high = high }),
            With(filter, { low = low, high = middle }),
        }, true
    end

    local races = not filter.race and Filter.RacesFor(filter.class)
    if races and #races > 1 then
        for _, race in ipairs(races) do parts[#parts + 1] = With(filter, { race = race }) end
        return parts, true
    end

    if not filter.name then
        for _, letter in ipairs(NAME_LETTERS) do parts[#parts + 1] = With(filter, { name = letter }) end
        return parts, true
    end

    -- A name with this letter is at least two long, so the letter has a
    -- neighbour: every such name holds the letter and then another, or
    -- another and then the letter.
    if #filter.name == 1 then
        local seen = {}
        for i = 1, #ALPHABET do
            local other = ALPHABET:sub(i, i)
            for _, pair in ipairs({ filter.name .. other, other .. filter.name }) do
                if not seen[pair] then
                    seen[pair] = true
                    parts[#parts + 1] = With(filter, { name = pair })
                end
            end
        end
        return parts, true
    end

    -- Zones can't be listed in full, so use the ones where we've seen anyone.
    if not filter.zone then
        local zones = ns.Store.CountBy((ns.Store:Find({ words = {} })), function(p) return p.zone end)
        for _, zone in ipairs(zones) do
            parts[#parts + 1] = With(filter, { zone = zone.key:lower() })
        end
        if #parts > 0 then return parts, false end
    end
    return nil, false
end

function Scan:IsActive() return queue ~= nil end
function Scan:IsForGroup() return queue ~= nil and base.group == true end

function Scan:Stop()
    queue, lastSummary = nil, nil
    ns.Window:Refresh()
end

-- A full answer that the next queries may not cover. Noted once per group,
-- without the zone the scan added, as zones are themselves the fallback.
local function NoteGap(filter)
    local group = With(filter, { zone = base.zone })
    if not base.zone then group.zone = nil end
    local text = Filter.Describe(group)
    for _, known in ipairs(gaps) do
        if known == text then return end
    end
    gaps[#gaps + 1] = text
end

local function Finish()
    queue = nil
    local found = ns.Store:Find(base)
    lastSummary = ("Scan done: %d found (%s)."):format(#found, Filter.Describe(base))
    if #gaps > 0 then
        lastSummary = lastSummary .. (" Some may be missing from %s%s."):format(gaps[1],
            #gaps > 1 and (" and %d more group%s (see chat)"):format(#gaps - 1, #gaps > 2 and "s" or "") or "")
    end
    if #gaps > 1 or not (ns.Window:IsShown() or ns.Mini:IsShown()) then
        ns:Print(lastSummary)
        if #gaps > 1 then
            for _, text in ipairs(gaps) do ns:Print("  Still 50 or more: " .. text) end
        end
    end
end

local function OnAnswer(filter, scanQueue, infos)
    if infos then
        local people = {}
        for i, info in ipairs(infos) do people[i] = ns.Store.ToPerson(info) end
        ns.Store:Add(people)
        local full = #people >= ns.Query.LIMIT
        if not full then ns.Store:RemoveMissing(filter, people) end

        -- Stopped or restarted in the meantime: keep the people, not the plan.
        if queue == scanQueue then
            dropped = false
            done = done + 1
            table.remove(queue, 1)
            if full then
                local parts, covers = Scan.Split(filter)
                if not covers then NoteGap(filter) end
                for i, part in ipairs(parts or {}) do table.insert(queue, i, part) end
            end
            if #queue == 0 then Finish() end
        end
    elseif queue == scanQueue then
        dropped = true
    end
    ns.Window:Refresh()
end

-- A query can ask for one class at most, so several need one each.
local function FirstQueries(filter)
    if filter.class or not filter.classes then return { filter } end
    local list = {}
    for i, class in ipairs(filter.classes) do list[i] = With(filter, { class = class }) end
    return list
end

-- One press: start a scan for this filter, or send the next query of the
-- one running. Does nothing while the server isn't ready.
function Scan:Step(filter)
    if ns.Query:IsPending() or ns.Query:ReadyIn() > 0 then return end
    if not queue then
        base = filter
        queue, done, dropped, gaps = FirstQueries(base), 0, false, {}
    end
    local current, scanQueue = queue[1], queue
    ns.Query:Send(Filter.ToQuery(current), function(info)
        return Filter.FitsLevelClassRace(current, ns.Store.ToPerson(info))
    end, function(infos) OnAnswer(current, scanQueue, infos) end)
    ns.Window:Refresh()
end

function Scan:Status()
    if not queue then
        return lastSummary or "Press Scan to see who's online. Type something first to scan for just that."
    end
    local text = ("Query %d of %d: %s"):format(done + 1, done + #queue, Filter.Describe(queue[1]))
    if dropped then text = text .. " - no answer, press again" end
    return text
end
