local _, ns = ...

-- Everyone seen this session. Nothing is saved to disk.

ns.Store = {}
local Store = ns.Store

Store.MAX_AGE = 60 * 60

local people = {}

function Store.ToPerson(info)
    -- "Guild-Realm". Guild names can't contain a hyphen, so the first one
    -- starts the realm.
    local fullGuild = info.fullGuildName or ""
    local guild = fullGuild:match("^[^%-]*")
    return {
        key = info.fullName,
        name = Ambiguate(info.fullName, "none"),
        level = info.level,
        race = info.raceStr,
        class = info.filename,
        guild = guild ~= "" and guild or nil,
        fullGuild = fullGuild,
        zone = info.area or "",
    }
end

function Store:Add(list)
    local now = GetTime()
    for _, person in ipairs(list) do
        person.seenAt = now
        people[person.key] = person
        ns.Known:Seen(person)
    end
end

local function IsRecent(person) return person.seenAt >= GetTime() - Store.MAX_AGE end

-- Someone seen recently, by name.
function Store:Get(name)
    for _, person in pairs(people) do
        if person.name == name and IsRecent(person) then return person end
    end
end

function Store:OnlineNames()
    local names = {}
    for _, person in pairs(people) do
        if IsRecent(person) then names[person.name] = true end
    end
    return names
end

-- A complete answer also tells who is gone: anyone we had who fits the
-- filter but isn't in the answer. Only sound for filters on level, class and
-- race, since people change zones.
function Store:RemoveMissing(filter, list)
    if filter.name or filter.guild or filter.zone or #filter.words > 0 then return end
    local present = {}
    for _, person in ipairs(list) do present[person.key] = true end
    for key, person in pairs(people) do
        if not present[key] and ns.Filter.Matches(filter, person) then people[key] = nil end
    end
end

-- Everyone seen recently who fits the filter, and how many there are in all.
function Store:Find(filter)
    local found, total = {}, 0
    for key, person in pairs(people) do
        if not IsRecent(person) then
            people[key] = nil
        else
            total = total + 1
            if ns.Filter.Matches(filter, person) then found[#found + 1] = person end
        end
    end
    return found, total
end

-- Totals per value of keyOf(person), largest first.
function Store.CountBy(list, keyOf)
    local counts, sorted = {}, {}
    for _, person in ipairs(list) do
        local key = keyOf(person)
        if key and key ~= "" then counts[key] = (counts[key] or 0) + 1 end
    end
    for key, count in pairs(counts) do sorted[#sorted + 1] = { key = key, count = count } end
    table.sort(sorted, function(a, b)
        if a.count ~= b.count then return a.count > b.count end
        return tostring(a.key) < tostring(b.key)
    end)
    return sorted
end
