local _, ns = ...

-- People worth remembering, saved for good: those the player whispered,
-- invited or grouped with, and those they wrote something down about. Nobody
-- is saved just for turning up in a scan.
--
-- HelloWhoDB.known["Name-Realm"] = {
--   level, class, race, guild, zone, lastSeen     what was last seen of them
--   faction                                       "Alliance" or "Horde"
--   note, role, avoid, professions = { [name] = true }, main = key   by hand
--   grouped, lastGrouped, lastWhispered, lastReplied, lastInvited    history
-- }

ns.Known = {}
local Known = ns.Known

Known.PROFESSIONS = {
    "Alchemy", "Blacksmithing", "Enchanting", "Engineering", "Leatherworking", "Tailoring",
    "Cooking", "Herbalism", "Mining", "Skinning", "First Aid", "Fishing", "Lockpicking",
}

-- Being in the same group again counts as another time after this long.
local NEW_GROUP_AFTER = 3 * 60 * 60

local db

ns:On("ADDON_LOADED", function(name)
    if name ~= ns.ADDON_NAME then return end
    HelloWhoDB.known = HelloWhoDB.known or {}
    db = HelloWhoDB.known
end)

--------------------------------------------------------------------------
-- Names
--------------------------------------------------------------------------

local function OwnRealm()
    return GetNormalizedRealmName() or (GetRealmName():gsub("[%s%-]", ""))
end

-- The game leaves the realm off for people on the player's own.
function Known.Key(name)
    return name:find("-", 1, true) and name or name .. "-" .. OwnRealm()
end

function Known.Name(key)
    local name, realm = key:match("^([^%-]+)%-(%S+)$")
    return realm == OwnRealm() and name or key
end

-- A name as typed: "thrum" becomes "Thrum". Nil when it can't be a name.
function Known.CleanName(text)
    text = text:match("^%s*(%S+)%s*$")
    if not text or text:find("[%d%p]", 1) and not text:find("^[^%d%p]+%-%S+$") then return nil end
    local name, realm = text:match("^([^%-]+)(.*)$")
    return name:sub(1, 1):upper() .. name:sub(2):lower() .. realm
end

--------------------------------------------------------------------------
-- Records
--------------------------------------------------------------------------

function Known:Get(name) return db[self.Key(name)] end

local function CopySeen(record, person)
    for _, field in ipairs({ "level", "class", "race", "guild", "zone" }) do
        if person[field] ~= nil then record[field] = person[field] end
    end
    record.lastSeen = time()
    -- Who lists, whispers and groups are all limited to one's own faction.
    record.faction = UnitFactionGroup("player")
end

-- Nil when it can't be told: saved by 0.3.0 and never seen.
local function FactionOf(record)
    return record.faction or record.race and ns.Filter.FactionOfRace(record.race)
end

-- Class and race never change, so a different one means that somebody else
-- has the name now. What was written down stays, under the old name.
local function SetAside(key, record)
    local oldKey = key .. " (old " .. date("%Y-%m-%d", record.lastSeen or time()) .. ")"
    db[oldKey], db[key] = record, nil
    for _, other in pairs(db) do
        if other.main == key then other.main = oldKey end
    end
end

-- Someone was seen; only matters when they're known.
function Known:Seen(person)
    local key = self.Key(person.name)
    local record = db[key]
    if not record then return end
    if (record.class and person.class and record.class ~= person.class)
            or (record.race and person.race and record.race ~= person.race) then
        SetAside(key, record)
        return
    end
    CopySeen(record, person)
    if person.guild == nil and person.zone then record.guild = nil end  -- left their guild
end

-- The record to write to, made if there isn't one yet.
function Known:Edit(name)
    local key = self.Key(name)
    if not db[key] then
        db[key] = { faction = UnitFactionGroup("player") }
        local person = ns.Store:Get(name)
        if person then CopySeen(db[key], person) end
    end
    return db[key]
end

function Known:Forget(name)
    self:Unlink(name)
    db[self.Key(name)] = nil
end

--------------------------------------------------------------------------
-- Alts: linked characters share the same main, the main itself included
--------------------------------------------------------------------------

-- Keys of the other characters of the same player.
function Known:Alts(name)
    local key = self.Key(name)
    local main = db[key] and db[key].main
    local alts = {}
    if not main then return alts end
    for other, record in pairs(db) do
        if other ~= key and record.main == main then alts[#alts + 1] = other end
    end
    table.sort(alts)
    return alts
end

function Known:Link(name, altName)
    local record, alt = self:Edit(name), self:Edit(altName)
    local main, altMain = record.main or self.Key(name), alt.main
    if main == altMain then return end
    record.main, alt.main = main, main
    if not altMain then return end
    for _, other in pairs(db) do
        if other.main == altMain then other.main = main end
    end
end

-- Take one character out; the others stay linked to each other.
function Known:Unlink(name)
    local alts = self:Alts(name)
    local record = self:Get(name)
    if record then record.main = nil end
    for _, alt in ipairs(alts) do db[alt].main = #alts > 1 and alts[1] or nil end
end

-- Avoiding someone covers all their characters.
function Known:IsAvoided(name)
    local record = self:Get(name)
    if not record then return false end
    if record.avoid then return true end
    for _, alt in ipairs(self:Alts(name)) do
        if db[alt].avoid then return true end
    end
    return false
end

--------------------------------------------------------------------------
-- Text
--------------------------------------------------------------------------

function Known:Professions(record)
    local list = {}
    for _, profession in ipairs(self.PROFESSIONS) do
        if record.professions and record.professions[profession] then list[#list + 1] = profession end
    end
    return table.concat(list, ", ")
end

function Known:AltNames(name)
    local names = {}
    for i, key in ipairs(self:Alts(name)) do names[i] = self.Name(key) end
    return table.concat(names, ", ")
end

-- Does a search word appear in what was written down about someone?
function Known:Mentions(name, word)
    local record = self:Get(name)
    if not record then return false end
    local text = table.concat({ record.note or "", self:Professions(record), self:AltNames(name) }, "\n")
    return text:lower():find(word, 1, true) ~= nil
end

-- An icon for behind the name: a cross to avoid, a note if there's more to
-- know than that you met.
function Known:Mark(name)
    local record = self:Get(name)
    if not record then return "" end
    if self:IsAvoided(name) then return " |TInterface\\RaidFrame\\ReadyCheck-NotReady:11|t" end
    if record.note or self:Professions(record) ~= "" then return " |TInterface\\Icons\\INV_Misc_Note_01:11|t" end
    return ""
end

function Known:AddToTooltip(name)
    local record = self:Get(name)
    if not record then return end
    if self:IsAvoided(name) then GameTooltip:AddLine("You don't want to interact with them", 1, 0.3, 0.3) end
    if record.note then GameTooltip:AddLine(record.note, 1, 0.82, 0, true) end
    local professions, alts = self:Professions(record), self:AltNames(name)
    if professions ~= "" then GameTooltip:AddLine(professions, 0.6, 0.8, 1, true) end
    if alts ~= "" then GameTooltip:AddLine("Also plays " .. alts, 0.8, 0.8, 0.8, true) end
    if record.grouped then GameTooltip:AddLine(self:History(record), 0.8, 0.8, 0.8) end
end

function Known:History(record)
    local lines = {}
    if record.grouped then
        lines[1] = ("Grouped %d time%s, last on %s"):format(record.grouped, record.grouped == 1 and "" or "s",
            date("%Y-%m-%d", record.lastGrouped))
    end
    local contact = math.max(record.lastWhispered or 0, record.lastInvited or 0, record.lastReplied or 0)
    if contact > 0 then lines[#lines + 1] = "Last contact on " .. date("%Y-%m-%d", contact) end
    return table.concat(lines, "\n")
end

--------------------------------------------------------------------------
-- The list
--------------------------------------------------------------------------

-- Everyone known of the player's faction, on their realm and those connected
-- to it, as people the filter can read. "online" is the name of the character last seen.
function Known:Find(filter)
    local realms = { [OwnRealm()] = true }
    for _, realm in ipairs(GetAutoCompleteRealms and GetAutoCompleteRealms() or {}) do realms[realm] = true end

    local online = ns.Store:OnlineNames()
    local ownFaction = UnitFactionGroup("player")
    local found, total = {}, 0
    for key, record in pairs(db) do
        local realm = key:match("%-(%S+)")
        if realms[realm] and (FactionOf(record) or ownFaction) == ownFaction then
            total = total + 1
            local name = self.Name(key)
            local person = {
                name = name, level = record.level, class = record.class, race = record.race,
                guild = record.guild, zone = record.zone, record = record, lastSeen = record.lastSeen or 0,
            }
            if ns.Filter.Matches(filter, person) then
                if online[name] then person.online = name end
                for _, alt in ipairs(not person.online and self:Alts(name) or {}) do
                    if online[self.Name(alt)] then person.online = self.Name(alt) end
                end
                found[#found + 1] = person
            end
        end
    end
    return found, total
end

--------------------------------------------------------------------------
-- What the player does with people
--------------------------------------------------------------------------

function Known:Invited(name) self:Edit(name).lastInvited = time() end

function Known:Grouped(member)
    self:Seen(member)
    local record = self:Edit(member.name)
    CopySeen(record, member)
    if not record.lastGrouped or time() - record.lastGrouped > NEW_GROUP_AFTER then
        record.grouped = (record.grouped or 0) + 1
    end
    record.lastGrouped = time()
end

ns:On("CHAT_MSG_WHISPER_INFORM", function(_, to)
    Known:Edit(Ambiguate(to, "none")).lastWhispered = time()
end)

-- A whisper from a stranger isn't a reason to remember them.
ns:On("CHAT_MSG_WHISPER", function(_, from)
    local record = Known:Get(Ambiguate(from, "none"))
    if record then record.lastReplied = time() end
end)
