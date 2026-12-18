local _, ns = ...

-- What to look for. The same filter searches the people already seen and
-- becomes a who query, so one search box serves both.
--
--   low, high            level range
--   class                class token, such as "MAGE"
--   classes              any of these class tokens, when class isn't set
--   race                 race ID
--   name, guild, zone    part of that field, lower case
--   words                each has to appear in the name, guild or zone, or in
--                        what the player wrote down about them

ns.Filter = {}
local Filter = ns.Filter

Filter.MAX_LEVEL = 60

-- Race IDs per class and faction, Era's combinations only.
local COMBINATIONS = {
    Alliance = {
        WARRIOR = { 1, 3, 4, 7 }, PALADIN = { 1, 3 }, HUNTER = { 3, 4 },
        ROGUE = { 1, 3, 4, 7 }, PRIEST = { 1, 3, 4 }, MAGE = { 1, 7 },
        WARLOCK = { 1, 7 }, DRUID = { 4 },
    },
    Horde = {
        WARRIOR = { 2, 5, 6, 8 }, HUNTER = { 2, 6, 8 }, ROGUE = { 2, 5, 8 },
        PRIEST = { 5, 8 }, SHAMAN = { 2, 6, 8 }, MAGE = { 5, 8 },
        WARLOCK = { 2, 5 }, DRUID = { 6 },
    },
}
Filter.CLASSES = { "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "DRUID" }
local RACES = { "Human", "Orc", "Dwarf", "Night Elf", "Undead", "Tauren", "Gnome", "Troll" }

function Filter.ClassName(class)
    return LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[class] or class
end

function Filter.RaceName(race)
    local info = C_CreatureInfo and C_CreatureInfo.GetRaceInfo and C_CreatureInfo.GetRaceInfo(race)
    return info and info.raceName or RACES[race]
end

function Filter.FactionOfRace(raceName)
    for race = 1, #RACES do
        if Filter.RaceName(race) == raceName then
            return (race == 1 or race == 3 or race == 4 or race == 7) and "Alliance" or "Horde"
        end
    end
end

-- The races that can be this class in the player's faction, nil if none can.
function Filter.RacesFor(class)
    local faction = COMBINATIONS[UnitFactionGroup("player")] or COMBINATIONS.Alliance
    return faction[class]
end

local function FindClass(word)
    for _, class in ipairs(Filter.CLASSES) do
        local name = Filter.ClassName(class):lower()
        if word == name or word == name .. "s" then return class end
    end
end

local function FindRace(word)
    for race = 1, #RACES do
        if word == Filter.RaceName(race):lower() then return race end
    end
end

-- Understands what /who does (n- g- z- r- c- and levels), plus plain class
-- and race names, "55+", and any other words.
function Filter.Parse(text)
    local filter = { words = {} }
    local rest = " " .. (text or ""):lower() .. " "

    local function Field(key, value)
        value = value:match("^%s*(.-)%s*$")
        if value == "" then return " " end
        if key == "n" then filter.name = value
        elseif key == "g" then filter.guild = value
        elseif key == "z" then filter.zone = value
        elseif key == "c" and FindClass(value) then filter.class = FindClass(value)
        elseif key == "r" and FindRace(value) then filter.race = FindRace(value)
        else table.insert(filter.words, value) end
        return " "
    end
    rest = rest:gsub('%f[%S]([ngzrc])%-"([^"]*)"?', Field)
    rest = rest:gsub('%f[%S]([ngzrc])%-([^%s"]+)', Field)
    rest = rest:gsub('"', " ")

    -- Race names first, as they can be two words.
    for race = 1, #RACES do
        local from, to = rest:find(" " .. Filter.RaceName(race):lower() .. " ", 1, true)
        if from and not filter.race then
            filter.race = race
            rest = rest:sub(1, from) .. rest:sub(to)
        end
    end

    for word in rest:gmatch("%S+") do
        local low, high = word:match("^(%d+)%-(%d+)$")
        local least = word:match("^(%d+)%+$")
        local exact = word:match("^%d+$")
        if low then
            low, high = tonumber(low), tonumber(high)
            filter.low, filter.high = math.min(low, high), math.max(low, high)
        elseif least then
            filter.low, filter.high = tonumber(least), Filter.MAX_LEVEL
        elseif exact then
            filter.low, filter.high = tonumber(exact), tonumber(exact)
        elseif FindClass(word) and not filter.class then
            filter.class = FindClass(word)
        else
            table.insert(filter.words, word)
        end
    end
    return filter
end

local function Contains(text, part)
    return text ~= nil and text:lower():find(part, 1, true) ~= nil
end

-- The parts of a filter the server always applies exactly.
function Filter.FitsLevelClassRace(filter, person)
    if filter.low and (not person.level or person.level < filter.low or person.level > filter.high) then return false end
    if filter.class then
        if person.class ~= filter.class then return false end
    elseif filter.classes then
        local fits = false
        for _, class in ipairs(filter.classes) do fits = fits or person.class == class end
        if not fits then return false end
    end
    if filter.race and person.race ~= Filter.RaceName(filter.race) then return false end
    return true
end

function Filter.Matches(filter, person)
    if not Filter.FitsLevelClassRace(filter, person) then return false end
    if filter.name and not Contains(person.name, filter.name) then return false end
    if filter.guild and not Contains(person.guild, filter.guild) then return false end
    if filter.zone and not Contains(person.zone, filter.zone) then return false end
    for _, word in ipairs(filter.words) do
        if not (Contains(person.name, word) or Contains(person.guild, word)
                or Contains(person.zone, word) or ns.Known:Mentions(person.name, word)) then
            return false
        end
    end
    return true
end

-- The who query for a filter. Of the loose words only the longest is sent;
-- the list applies the others to what comes back.
function Filter.ToQuery(filter)
    local parts = {}
    local function Add(format, ...) parts[#parts + 1] = format:format(...) end
    local longest
    for _, word in ipairs(filter.words) do
        if not longest or #word > #longest then longest = word end
    end
    if longest then Add("%s", longest) end
    if filter.name then Add('n-"%s"', filter.name) end
    if filter.guild then Add('g-"%s"', filter.guild) end
    if filter.zone then Add('z-"%s"', filter.zone) end
    if filter.race then Add('r-"%s"', Filter.RaceName(filter.race)) end
    if filter.class then Add('c-"%s"', Filter.ClassName(filter.class)) end
    if filter.low or #parts == 0 then
        Add("%d-%d", filter.low or 1, filter.high or Filter.MAX_LEVEL)
    end
    return table.concat(parts, " ")
end

-- For the status line.
function Filter.Describe(filter)
    local parts = {}
    if filter.low then
        parts[1] = filter.low == filter.high and ("level " .. filter.low)
            or ("level %d-%d"):format(filter.low, filter.high)
    end
    if filter.race then parts[#parts + 1] = Filter.RaceName(filter.race) end
    if filter.class then
        parts[#parts + 1] = Filter.ClassName(filter.class)
    elseif filter.classes then
        local names = {}
        for i, class in ipairs(filter.classes) do names[i] = Filter.ClassName(class) end
        parts[#parts + 1] = table.concat(names, "/")
    end
    for _, key in ipairs({ "name", "guild", "zone" }) do
        if filter[key] then parts[#parts + 1] = key .. " " .. filter[key] end
    end
    for _, word in ipairs(filter.words) do parts[#parts + 1] = word end
    return #parts > 0 and table.concat(parts, ", ") or "everyone"
end
