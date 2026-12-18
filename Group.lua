local _, ns = ...

-- The group being put together: what it needs, who's in it, who could join,
-- and who has been asked. What's needed and who has been asked are saved, the
-- latter for 12 hours.

ns.Group = {}
local Group = ns.Group
local Filter = ns.Filter

Group.ROLES = { "tank", "healer", "damage" }
Group.REMEMBER = 12 * 60 * 60
Group.DEFAULT_MESSAGE = "Hi! Want to {role} {group}?"

-- The roles each class can have, the one to guess first.
local CAN_BE = {
    WARRIOR = { "tank", "damage" }, PALADIN = { "healer", "damage" },
    DRUID = { "healer", "tank", "damage" }, PRIEST = { "healer", "damage" },
    SHAMAN = { "healer", "damage" }, HUNTER = { "damage" }, ROGUE = { "damage" },
    MAGE = { "damage" }, WARLOCK = { "damage" },
}

-- Who to look for per role. Typing a class in the search box overrides it.
local LOOK_FOR = {
    tank = { "WARRIOR", "DRUID" },
    healer = { "PRIEST", "DRUID", "PALADIN", "SHAMAN" },
    damage = { "WARRIOR", "HUNTER", "ROGUE", "MAGE", "WARLOCK" },
}

local VERBS = { tank = "tank", healer = "heal", damage = "join" }

-- Level ranges are a starting point; they can be changed in the window.
local function Dungeon(name, low, high) return { name = name, low = low, high = high, tank = 1, healer = 1, damage = 3 } end
local function Raid(name, tank, healer, damage)
    return { name = name, low = 60, high = 60, tank = tank, healer = healer, damage = damage, raid = true }
end
Group.PRESETS = {
    Dungeon("Ragefire Chasm", 13, 18), Dungeon("Wailing Caverns", 17, 24), Dungeon("The Deadmines", 17, 26),
    Dungeon("Shadowfang Keep", 22, 30), Dungeon("The Stockade", 24, 32), Dungeon("Blackfathom Deeps", 24, 32),
    Dungeon("Gnomeregan", 29, 38), Dungeon("Razorfen Kraul", 29, 38), Dungeon("Scarlet Monastery", 30, 45),
    Dungeon("Razorfen Downs", 37, 46), Dungeon("Uldaman", 41, 51), Dungeon("Zul'Farrak", 44, 54),
    Dungeon("Maraudon", 46, 55), Dungeon("Sunken Temple", 50, 60), Dungeon("Blackrock Depths", 52, 60),
    Dungeon("Lower Blackrock Spire", 55, 60), Dungeon("Dire Maul", 55, 60),
    Dungeon("Scholomance", 58, 60), Dungeon("Stratholme", 58, 60),
    { name = "Upper Blackrock Spire", low = 55, high = 60, tank = 2, healer = 2, damage = 6, raid = true },
    Raid("Zul'Gurub", 2, 5, 13), Raid("Ruins of Ahn'Qiraj", 2, 5, 13),
    Raid("Onyxia's Lair", 2, 10, 28), Raid("Molten Core", 4, 10, 26), Raid("Blackwing Lair", 4, 10, 26),
    Raid("Temple of Ahn'Qiraj", 4, 10, 26), Raid("Naxxramas", 4, 10, 26),
}

-- Instances and battlegrounds by map ID. Someone in one is probably busy.
local INSTANCES = {
    [389] = "Ragefire Chasm", [43] = "Wailing Caverns", [36] = "The Deadmines", [33] = "Shadowfang Keep",
    [34] = "The Stockade", [48] = "Blackfathom Deeps", [90] = "Gnomeregan", [47] = "Razorfen Kraul",
    [189] = "Scarlet Monastery", [129] = "Razorfen Downs", [70] = "Uldaman", [209] = "Zul'Farrak",
    [349] = "Maraudon", [109] = "The Temple of Atal'Hakkar", [230] = "Blackrock Depths",
    [229] = "Blackrock Spire", [429] = "Dire Maul", [289] = "Scholomance", [329] = "Stratholme",
    [309] = "Zul'Gurub", [509] = "Ruins of Ahn'Qiraj", [249] = "Onyxia's Lair", [409] = "Molten Core",
    [469] = "Blackwing Lair", [531] = "Ahn'Qiraj", [533] = "Naxxramas",
    [489] = "Warsong Gulch", [529] = "Arathi Basin", [30] = "Alterac Valley",
}
local instanceNames

function Group.IsInstance(zone)
    if not instanceNames then
        instanceNames = {}
        for id, name in pairs(INSTANCES) do
            instanceNames[name] = true
            local localized = GetRealZoneText(id)
            if localized and localized ~= "" then instanceNames[localized] = true end
        end
    end
    return instanceNames[zone] == true
end

--------------------------------------------------------------------------
-- Settings
--------------------------------------------------------------------------

local selectedRole = "tank"
local db

ns:On("ADDON_LOADED", function(name)
    if name ~= ns.ADDON_NAME then return end
    HelloWhoDB.group = HelloWhoDB.group or {}
    db = HelloWhoDB.group
    db.messages = db.messages or {}
    db.asked = db.asked or {}
    db.roles = nil  -- 0.2.0 kept these for 12 hours; now they're in Known
    db.ownRoles = db.ownRoles or {}
    local oldest = time() - Group.REMEMBER
    for person, entry in pairs(db.asked) do
        if entry.at < oldest then db.asked[person] = nil end
    end
end)

-- With nothing chosen yet: five people around the player's own level.
function Group:Settings()
    if not db.need then
        local level = UnitLevel("player")
        db.name = "our group"
        db.low, db.high = math.max(1, level - 3), math.min(Filter.MAX_LEVEL, level + 3)
        db.need = { tank = 1, healer = 1, damage = 3 }
    end
    return db
end

-- A scan for this group no longer fits once the group changes.
local function Changed()
    if ns.Scan:IsForGroup() then ns.Scan:Stop() end
    ns.Window:Refresh()
end

function Group:UsePreset(preset)
    self:Settings()
    db.name, db.low, db.high, db.raid = preset.name, preset.low, preset.high, preset.raid
    db.need = { tank = preset.tank, healer = preset.healer, damage = preset.damage }
    Changed()
end

function Group:SetLevels(text)
    local filter = Filter.Parse(text)
    if filter.low and (filter.low ~= db.low or filter.high ~= db.high) then
        db.low, db.high = filter.low, filter.high
        Changed()
    end
end

function Group:ChangeNeed(role, by)
    local need = self:Settings().need
    need[role] = math.min(40, math.max(0, need[role] + by))
    ns.Window:Refresh()
end

function Group:Role() return selectedRole end

function Group:SelectRole(role)
    if role == selectedRole then return end
    selectedRole = role
    Changed()
end

function Group:Message() return db.messages[self:Settings().name] or self.DEFAULT_MESSAGE end

function Group:SetMessage(text)
    text = text:match("^%s*(.-)%s*$")
    db.messages[self:Settings().name] = text ~= "" and text ~= self.DEFAULT_MESSAGE and text or nil
end

function Group:FilledMessage()
    local values = { role = VERBS[selectedRole], group = self:Settings().name }
    return (self:Message():gsub("{(%a+)}", values))
end

--------------------------------------------------------------------------
-- Members
--------------------------------------------------------------------------

local function Member(unit)
    local name, realm = UnitName(unit)
    local _, class = UnitClass(unit)
    if not name or not class or name == UNKNOWNOBJECT then return end
    if realm and realm ~= "" then name = name .. "-" .. realm end
    return { name = name, class = class, race = (UnitRace(unit)), level = UnitLevel(unit) }
end

-- The player's own roles are kept apart, so that they aren't in their own
-- list of known people.
local function SavedRole(name)
    if name == UnitName("player") then return db.ownRoles[name] end
    local record = ns.Known:Get(name)
    return record and record.role
end

-- Everyone in the group with a role, and how many there are per role. Roles
-- set by hand come first; the others fill what their class does best while
-- that's still needed, and are damage after that.
function Group:Members()
    local members, count = {}, { tank = 0, healer = 0, damage = 0 }
    local size = GetNumGroupMembers()
    if IsInRaid() then
        for i = 1, size do members[#members + 1] = Member("raid" .. i) end
    else
        members[1] = Member("player")
        for i = 1, size - 1 do members[#members + 1] = Member("party" .. i) end
    end

    local need = self:Settings().need
    for _, member in ipairs(members) do
        member.role = SavedRole(member.name)
        if member.role then
            count[member.role] = count[member.role] + 1
        end
    end
    for _, member in ipairs(members) do
        if not member.role then
            local guess = CAN_BE[member.class][1]
            member.role = count[guess] < need[guess] and guess or "damage"
            count[member.role] = count[member.role] + 1
        end
    end
    return members, count
end

-- Steps through the roles someone's class can have. current is the role shown
-- for them now, when that may be a guess.
function Group:NextRole(name, class, current)
    local record = ns.Known:Get(name)
    class = class or record and record.class or (ns.Store:Get(name) or {}).class
    local options = CAN_BE[class] or self.ROLES
    current = current or SavedRole(name)
    local index = 0
    for i, role in ipairs(options) do if role == current then index = i end end
    local role = options[index % #options + 1]
    if name == UnitName("player") then
        db.ownRoles[name] = role
    else
        ns.Known:Edit(name).role = role
    end
    ns.Window:Refresh()
end

-- Classes a raid doesn't have yet; nil for a smaller group.
function Group:MissingClasses(members)
    if not self:Settings().raid then return nil end
    local present, missing = {}, {}
    for _, member in ipairs(members) do present[member.class] = true end
    for _, class in ipairs(Filter.CLASSES) do
        if Filter.RacesFor(class) and not present[class] then missing[#missing + 1] = class end
    end
    return missing
end

--------------------------------------------------------------------------
-- Candidates
--------------------------------------------------------------------------

-- Narrow a search to who could fill the selected role. A class or level in
-- the search itself wins.
function Group:Narrow(filter)
    local settings = self:Settings()
    filter.group = true
    if not filter.low then filter.low, filter.high = settings.low, settings.high end
    if not filter.class then
        filter.classes = {}
        for _, class in ipairs(LOOK_FOR[selectedRole]) do
            if Filter.RacesFor(class) then table.insert(filter.classes, class) end
        end
    end
    return filter
end

local RANK = { replied = 1, whispered = 3, invited = 3, declined = 5, ["in a group"] = 5 }

-- Leaves out who's in the group already. Who replied comes first, then who
-- can still be asked, starting with people who played this role or grouped
-- with the player before. Then who is waiting, busy or not available, and
-- last who the player wants to avoid.
local function Rank(person, status, busy)
    if ns.Known:IsAvoided(person.name) then return 6 end
    if status then return RANK[status] end
    if busy then return 4 end
    local record = ns.Known:Get(person.name)
    if record and record.role then return record.role == selectedRole and 1.5 or 2.5 end
    return record and record.grouped and 1.7 or 2
end

function Group:Candidates(people, members)
    local inGroup, list = {}, {}
    for _, member in ipairs(members) do inGroup[member.name] = true end
    for _, person in ipairs(people) do
        if not inGroup[person.name] then
            local status = self:Status(person.name)
            local busy = Group.IsInstance(person.zone)
            list[#list + 1] = {
                person = person,
                status = ns.Known:IsAvoided(person.name) and "avoid" or status
                    or (busy and "in instance") or (ns.Known:Get(person.name) or {}).role,
                rank = Rank(person, status, busy),
            }
        end
    end
    table.sort(list, function(a, b)
        if a.rank ~= b.rank then return a.rank < b.rank end
        if a.person.level ~= b.person.level then return a.person.level > b.person.level end
        return a.person.name < b.person.name
    end)
    return list
end

--------------------------------------------------------------------------
-- Who has been asked
--------------------------------------------------------------------------

local aboutToWhisper = {}

function Group:Status(name)
    local entry = db.asked[name]
    if entry and entry.at < time() - self.REMEMBER then
        db.asked[name] = nil
        return nil
    end
    return entry and entry.status
end

function Group:SetStatus(name, status)
    db.asked[name] = status and { status = status, at = time() } or nil
    ns.Window:Refresh()
end

function Group:ClearAsked()
    db.asked = {}
    ns.Window:Refresh()
end

-- Puts the message in the chat box. It only counts as asked once it's sent.
function Group:Ask(name)
    aboutToWhisper[name] = true
    ns.API.OpenChat("/w " .. name .. " " .. self:FilledMessage())
end

ns:On("CHAT_MSG_WHISPER_INFORM", function(_, to)
    local name = Ambiguate(to, "none")
    if not aboutToWhisper[name] then return end
    aboutToWhisper[name] = nil
    if Group:Status(name) ~= "replied" then Group:SetStatus(name, "whispered") end
end)

ns:On("CHAT_MSG_WHISPER", function(_, from)
    local name = Ambiguate(from, "none")
    if Group:Status(name) then Group:SetStatus(name, "replied") end
end)

-- The game reports invites as system messages, in the player's language.
local function Pattern(message)
    if not message then return nil end
    return "^" .. message:gsub("[%^%$%(%)%%%.%[%]%*%+%-%?]", "%%%0"):gsub("%%%%s", "(.+)") .. "$"
end
local REPORTS = {
    { pattern = Pattern(ERR_INVITE_PLAYER_S), status = "invited" },
    { pattern = Pattern(ERR_DECLINE_GROUP_S), status = "declined" },
    { pattern = Pattern(ERR_ALREADY_IN_GROUP_S), status = "in a group" },
}

ns:On("CHAT_MSG_SYSTEM", function(text)
    for _, report in ipairs(REPORTS) do
        local name = report.pattern and text:match(report.pattern)
        if name then
            name = Ambiguate(name, "none")
            if report.status == "invited" then ns.Known:Invited(name) end
            Group:SetStatus(name, report.status)
            return
        end
    end
end)

-- Remember who the player groups with, and warn when someone they want to
-- avoid comes in. Battlegrounds are full of strangers, so those don't count.
local together = {}

ns:On("GROUP_ROSTER_UPDATE", function()
    local _, instanceType = IsInInstance()
    local now = {}
    if instanceType ~= "pvp" then
        for _, member in ipairs((Group:Members())) do
            if member.name ~= UnitName("player") then
                now[member.name] = true
                ns.Known:Grouped(member)
                if not together[member.name] and ns.Known:IsAvoided(member.name) then
                    local note = ns.Known:Get(member.name).note
                    ns:Print(("|cffff6060%s is in your group, and you don't want to interact with them.|r %s")
                        :format(member.name, note or ""))
                end
            end
        end
    end
    together = now
    ns.Window:Refresh()
end)
