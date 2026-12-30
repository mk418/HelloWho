-- Offline harness: runs the real addon files against a simulated who server
-- with the cap and cooldown measured on 1.15.9.
-- Usage, from the addon root:  lua Tests/test_scan.lua
local failures, checks = 0, 0
local function expect(label, actual, wanted)
    checks = checks + 1
    if actual ~= wanted then
        failures = failures + 1
        print(("FAIL  %s: got %s, wanted %s"):format(label, tostring(actual), tostring(wanted)))
    end
end
unpack = unpack or table.unpack

--------------------------------------------------------------------------
-- Widgets: remember text, shown state, events and scripts; ignore the rest
--------------------------------------------------------------------------
local methods = {}
local function Widget(parent)
    return setmetatable({ events = {}, scripts = {}, shown = true, text = "", parent = parent }, { __index = function(_, k)
        if methods[k] then return methods[k] end
        if k:match("^%u") and k ~= "Instructions" then return function() end end
    end })
end
function methods:RegisterEvent(e) self.events[e] = true end
function methods:UnregisterEvent(e) self.events[e] = nil end
function methods:IsEventRegistered(e) return self.events[e] or false end
function methods:SetScript(e, f) self.scripts[e] = f end
methods.HookScript = methods.SetScript
function methods:IsShown() return self.shown end
methods.IsVisible = methods.IsShown
function methods:Show()
    if self.shown then return end
    self.shown = true
    if self.scripts.OnShow then self.scripts.OnShow(self) end
end
function methods:Hide()
    if not self.shown then return end
    self.shown = false
    if self.scripts.OnHide then self.scripts.OnHide(self) end
end
function methods:SetShown(v) assert(type(v) == "boolean"); self.shown = v end
function methods:SetText(t)
    self.text = tostring(t)
    if self.scripts.OnTextChanged then self.scripts.OnTextChanged(self) end
end
function methods:GetText() return self.text end
function methods:CreateFontString() return Widget(self) end
function methods:GetPoint() return "CENTER", nil, "CENTER", 1, 2 end

local named, buttons = {}, {}
CreateFrame = function(kind, name, parent)
    local f = Widget(parent)
    if name then named[name] = f; _G[name] = f end
    if kind == "Button" then buttons[#buttons + 1] = f end
    return f
end
UIParent, DEFAULT_CHAT_FRAME, FriendsFrame, WhoFrame = Widget(), Widget(), Widget(), Widget()
local printed = {}
DEFAULT_CHAT_FRAME.AddMessage = function(_, t) printed[#printed + 1] = t end
FriendsFrame.shown, WhoFrame.shown = false, false
FriendsFrame:RegisterEvent("WHO_LIST_UPDATE")
UISpecialFrames, SlashCmdList = {}, {}
GameTooltip, GameTooltip_Hide = Widget(), function() end
FauxScrollFrame_Update = function() end
FauxScrollFrame_GetOffset = function() return 0 end
local faction = "Alliance"
UnitFactionGroup = function() return faction end
Ambiguate = function(n) return (n:gsub("%-.*", "")) end
time = function() return math.floor(GetTime()) end
GetRealZoneText = function() return "" end
ERR_INVITE_PLAYER_S = "You have invited %s to join your group."
ERR_DECLINE_GROUP_S = "%s declines your group invitation."
ERR_ALREADY_IN_GROUP_S = "%s is already in a group."
local units = { player = { "Me", "WARRIOR", 60 } }
local inRaid = false
UnitName = function(u) if units[u] then return units[u][1], units[u][4] end end
UnitClass = function(u) if units[u] then return units[u][2], units[u][2] end end
UnitLevel = function(u) return units[u][3] end
IsInRaid = function() return inRaid end
GetNumGroupMembers = function() local n = 0; for _ in pairs(units) do n = n + 1 end; return n > 1 and n or 0 end
UNKNOWNOBJECT, date = "Unknown", os.date
UnitRace = function(u) return units[u] and (units[u][5] or "Human") end
local instanceType = "none"
IsInInstance = function() return instanceType ~= "none", instanceType end
GetNormalizedRealmName = function() return "MirageRaceway" end
GetAutoCompleteRealms = function() return { "MirageRaceway", "NethergardeKeep" } end
local chatBox
ChatFrame_OpenChat = function(t) chatBox = t end
-- Menus: record the choices so a test can pick one
local menu
local function MenuNode()
    return { CreateTitle = function() end, CreateButton = function(_, label, f) menu[label] = f or true; return MenuNode() end }
end
MenuUtil = { CreateContextMenu = function(owner, build) menu = {}; build(owner, MenuNode()) end }
local whispered
ChatFrame_SendTell = function(n) whispered = n end
LOCALIZED_CLASS_NAMES_MALE = { WARRIOR = "Warrior", PALADIN = "Paladin", HUNTER = "Hunter",
    ROGUE = "Rogue", PRIEST = "Priest", SHAMAN = "Shaman", MAGE = "Mage", WARLOCK = "Warlock", DRUID = "Druid" }

--------------------------------------------------------------------------
-- Clock and server
--------------------------------------------------------------------------
local now, timers = 100, {}
GetTime = function() return now end
C_Timer = { After = function(d, f) timers[#timers + 1] = { at = now + d, f = f } end }
local function Advance(s)
    now = now + s
    local due = timers; timers = {}
    for _, t in ipairs(due) do
        if t.at <= now then t.f() else timers[#timers + 1] = t end
    end
end

local population, results, sent, drops = {}, {}, {}, 0
local lastAnswered, deaf = -100, false
local ns = {}
local function Fire(event, ...) ns.eventFrame.scripts.OnEvent(nil, event, ...) end

local function ServerFind(query)
    local f = {}
    local rest = query:gsub('(%a)%-"([^"]*)"', function(k, v) f[k] = v:lower(); return "" end)
    local low, high = rest:match("(%d+)%-(%d+)")
    local word = rest:gsub("%d+%-%d+", ""):match("%S+")
    local list = {}
    for _, p in ipairs(population) do
        local function has(v, part) return v:lower():find(part, 1, true) end
        if (not low or (p.level >= tonumber(low) and p.level <= tonumber(high)))
                and (not f.c or p.classStr:lower() == f.c) and (not f.r or p.raceStr:lower() == f.r)
                and (not f.z or p.area:lower() == f.z) and (not f.g or has(p.fullGuildName, f.g))
                and (not f.n or has(p.fullName, f.n))
                and (not word or has(p.fullName, word) or has(p.fullGuildName, word) or has(p.area, word)) then
            if #list < 50 then list[#list + 1] = p end
        end
    end
    return list
end
C_FriendList = {
    SetWhoToUi = function() end,
    GetNumWhoResults = function() return #results, #results end,
    GetWhoInfo = function(i) return results[i] end,
    SendWho = function(query)
        sent[#sent + 1] = query
        if deaf or now - lastAnswered < 5 then drops = drops + 1; return end
        lastAnswered = now
        C_Timer.After(0.25, function() results = ServerFind(query); Fire("WHO_LIST_UPDATE") end)
    end,
}

local races = { WARRIOR = { "Human", "Dwarf", "Night Elf", "Gnome" }, PALADIN = { "Human", "Dwarf" },
    HUNTER = { "Dwarf", "Night Elf" }, ROGUE = { "Human", "Dwarf", "Night Elf", "Gnome" },
    PRIEST = { "Human", "Dwarf", "Night Elf" }, MAGE = { "Human", "Gnome" }, WARLOCK = { "Human", "Gnome" },
    DRUID = { "Night Elf" } }
local classes = { "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "MAGE", "WARLOCK", "DRUID" }
local zones = { "Stormwind City", "Ironforge", "Winterspring", "Westfall" }
local guilds = { "", "Elysium-Mirage Raceway", "The Night Watch-Nethergarde Keep" }
local CONSONANTS, VOWELS = "bdfgklmnrstvz", "aeiouy"
local function Populate(n)
    population = {}
    math.randomseed(7)
    for i = 1, n do
        local class = classes[math.random(#classes)]
        local name = ""
        for _ = 1, math.random(2, 3) do
            local c, v = math.random(#CONSONANTS), math.random(#VOWELS)
            name = name .. CONSONANTS:sub(c, c) .. VOWELS:sub(v, v)
        end
        population[i] = { fullName = name:sub(1, 1):upper() .. name:sub(2) .. i, filename = class, classStr = LOCALIZED_CLASS_NAMES_MALE[class],
            raceStr = races[class][math.random(#races[class])],
            level = math.random() < 0.5 and 60 or math.random(59),
            area = zones[math.random(#zones)], fullGuildName = guilds[math.random(#guilds)] }
    end
end

for _, file in ipairs({ "Core", "Query", "Filter", "Store", "Known", "Scan", "Group", "GroupView", "KnownView", "Window", "Mini" }) do
    assert(loadfile(file .. ".lua"))("HelloWho", ns)
end
HelloWhoDB = { probe = {} }
Fire("ADDON_LOADED", "HelloWho")
expect("test data removed", HelloWhoDB.probe, nil)
local function Seen(text) local f, t = ns.Store:Find(ns.Filter.Parse(text or "")); return #f, t end
local function Press() HelloWho_Scan(); Advance(0.3); Advance(0) end
local function RunScan()
    local before = #sent
    repeat Press(); Advance(5) until not ns.Scan:IsActive() or #sent - before > 500
    return #sent - before
end

--------------------------------------------------------------------------
-- Filter
--------------------------------------------------------------------------
local function Q(text) return ns.Filter.ToQuery(ns.Filter.Parse(text)) end
expect("everyone", Q(""), "1-60")
expect("class and levels", Q("priests 55-60"), 'c-"Priest" 55-60')
expect("open range", Q("55+"), "55-60")
expect("single level", Q("60 mage"), 'c-"Mage" 60-60')
expect("two-word race", Q("night elf druid"), 'r-"Night Elf" c-"Druid"')
expect("who syntax", Q('g-"The Night Watch" z-westfall'), 'g-"the night watch" z-"westfall"')
expect("quote still open", Q('z-"storm'), 'z-"storm"')
expect("longest word sent", Q("storm wind mage elysium"), 'elysium c-"Mage"')
expect("hyphen in a name is a word", #ns.Filter.Parse("foo-bar").words, 1)

--------------------------------------------------------------------------
-- Scanning
--------------------------------------------------------------------------
Populate(30)
expect("small server takes one query", RunScan(), 1)
expect("all 30 found", Seen(), 30)
expect("Social window restored", FriendsFrame:IsEventRegistered("WHO_LIST_UPDATE"), true)

Populate(120)
local n120 = RunScan()
expect("all 120 found", Seen(), 120)
Populate(1500)
local n1500 = RunScan()
expect("all 1500 found", Seen(), 1500)
expect("no query sent too soon", drops, 0)
print(("queries needed: %d for 120 people, %d for 1500"):format(n120, n1500))

-- Going offline
population = { population[1], population[2], population[3] }
RunScan()
expect("people who left are removed", Seen(), 3)

-- One crowded class and race: split by name, which also reaches zones where
-- nobody was seen before
Advance(61 * 60)
population = {}
for i = 1, 120 do
    population[i] = { fullName = "Br" .. ("aeiouy"):sub(i % 6 + 1, i % 6 + 1) .. "k" .. i, filename = "WARRIOR",
        classStr = "Warrior", raceStr = "Human", level = 60, area = "Zone" .. i, fullGuildName = "" }
end
SlashCmdList.HELLOWHO("human warrior 60")
expect("crowded group: one query plus one per letter", RunScan(), 7)
expect("crowded group: everyone found", Seen(), 120)
expect("everyone found, so no warning", ns.Scan:Status():find("missing", 1, true), nil)

-- A letter still crowded: split into letter pairs, which reach everyone,
-- also in zones where nobody was seen before
Advance(61 * 60)
population = {}
local consonants = "bcdfghjklmnpqrstvwxz"
for i = 1, 130 do
    local before, after = (i % 20) + 1, (i // 20) % 20 + 1
    population[i] = { fullName = consonants:sub(before, before):upper() .. "a" .. consonants:sub(after, after) .. i,
        filename = "WARRIOR", classStr = "Warrior", raceStr = "Human", level = 60,
        area = i <= 120 and "Ironforge" or "Darkshore", fullGuildName = "" }
end
SlashCmdList.HELLOWHO("human warrior 60")
expect("crowded letter: one query, six letters, 51 pairs", RunScan(), 58)
expect("crowded letter: everyone found", Seen(), 130)
expect("crowded letter: no warning", ns.Scan:Status():find("missing", 1, true), nil)

-- Too crowded even by letter pair and zone: a genuine gap, named once
Advance(61 * 60)
population = {}
for i = 1, 130 do
    population[i] = { fullName = "Bar" .. i, filename = "WARRIOR", classStr = "Warrior", raceStr = "Human",
        level = 60, area = i <= 120 and "Ironforge" or "Darkshore", fullGuildName = "" }
end
local printedBefore = #printed
SlashCmdList.HELLOWHO("human warrior 60")
RunScan()
expect("genuine gap: some not found", Seen() < 130, true)
expect("genuine gap: names the groups", ns.Scan:Status(),
    ("Scan done: %d found (level 60, Human, Warrior). Some may be missing from level 60, Human, Warrior, name ba and 1 more group (see chat).")
        :format((Seen())))
expect("genuine gap: each group listed in chat", #printed, printedBefore + 3)
named.HelloWhoSearchBox:SetText("")

-- Targeted: only asks for what's typed
Populate(400)
Advance(61 * 60)
expect("old sightings expire", Seen(), 0)
SlashCmdList.HELLOWHO("mage 60")
local nMage = RunScan()
local mages = 0
for _, p in ipairs(population) do if p.filename == "MAGE" and p.level == 60 then mages = mages + 1 end end
expect("targeted scan finds all", Seen("mage 60"), mages)
expect("targeted scan is short", nMage, 1)
SlashCmdList.HELLOWHO('z-"Westfall" elysium')
RunScan()
local there = 0
for _, p in ipairs(population) do if p.area == "Westfall" and p.fullGuildName:find("^Elysium") then there = there + 1 end end
expect("zone and word", Seen("westfall elysium"), math.min(there, 50))

-- Dropped query, pressing too early, another query's answer
SlashCmdList.HELLOWHO("druid")
deaf = true
local before = #sent
HelloWho_Scan(); HelloWho_Scan()
expect("second press ignored while waiting", #sent, before + 1)
results = { population[1] }
population[1].filename = "MAGE"
Fire("WHO_LIST_UPDATE")
expect("someone else's answer ignored", ns.Query:IsPending(), true)
Advance(3)
expect("gives up after the timeout", ns.Query:IsPending(), false)
expect("scan waits for a retry", ns.Scan:IsActive(), true)
deaf = false
Press()
expect("retry sends the same query", sent[#sent], sent[#sent - 1])
before = #sent
HelloWho_Scan()
expect("press during cooldown ignored", #sent, before)
ns.Scan:Stop()
expect("stop", ns.Scan:IsActive(), false)

--------------------------------------------------------------------------
-- Small window
--------------------------------------------------------------------------
local function MiniButton(label)
    for _, b in ipairs(buttons) do
        if b.parent == named.HelloWhoMini and b.text == label then return b end
    end
end
Advance(5)
named.HelloWhoWindow:Hide()
expect("closed without a scan: no small window", ns.Mini:IsShown(), false)
Populate(400)
Advance(61 * 60)
SlashCmdList.HELLOWHO("")
named.HelloWhoSearchBox:SetText("")
Press()
expect("scan running", ns.Scan:IsActive(), true)
named.HelloWhoWindow:Hide()
expect("closed mid-scan: small window", ns.Mini:IsShown(), true)
expect("small window shows the status", named.HelloWhoMini ~= nil, true)
Advance(5)
local printedBefore2 = #printed
repeat Press(); Advance(5) until not ns.Scan:IsActive()
expect("key goes on without the main window", named.HelloWhoWindow:IsShown(), false)
expect("small window keeps the result", ns.Mini:IsShown(), true)
expect("result not repeated in chat", #printed, printedBefore2)
expect("everyone found from the small window", Seen(), 400)
Press()
expect("key starts a new scan in the small window", named.HelloWhoWindow:IsShown() or not ns.Scan:IsActive(), false)
MiniButton("Stop").scripts.OnClick(MiniButton("Stop"))
expect("stop closes the small window", ns.Mini:IsShown(), false)
Advance(5); Press()
expect("key opens the main window again", named.HelloWhoWindow:IsShown(), true)
named.HelloWhoWindow:Hide()
expect("small window back", ns.Mini:IsShown(), true)
named.HelloWhoMini:Hide()
Advance(5); Press()
expect("small window closed mid-scan: key opens the main window", named.HelloWhoWindow:IsShown(), true)
expect("and the scan goes on", ns.Scan:IsActive(), true)
named.HelloWhoWindow:Hide()
MiniButton("Open").scripts.OnClick(MiniButton("Open"))
expect("open shows the main window", named.HelloWhoWindow:IsShown(), true)
expect("and hides the small one", ns.Mini:IsShown(), false)
ns.Scan:Stop()

--------------------------------------------------------------------------
-- Window
--------------------------------------------------------------------------
Advance(5); SlashCmdList.HELLOWHO("60"); RunScan()
for _, b in ipairs(buttons) do
    if b.person and b.shown then b.scripts.OnClick(b, "LeftButton"); break end
end
for _, b in ipairs(buttons) do
    if b.person and b.person.guild then
        b.scripts.OnEnter(b)
        expect("guild column has no realm", b.guild.text:find("-", 1, true), nil)
        expect("full guild kept", b.person.fullGuild:find(b.guild.text .. "-", 1, true), 1)
        break
    end
end
expect("click whispers", whispered ~= nil, true)
for _, b in ipairs(buttons) do if b.text == "Overview" then b.scripts.OnClick(b) break end end
for _, b in ipairs(buttons) do
    if b.entry and b.label.text == "Elysium" then
        b.scripts.OnClick(b)
        expect("overview click narrows the search", named.HelloWhoSearchBox.text, '60 g-"Elysium"')
        break
    end
end
--------------------------------------------------------------------------
-- Group
--------------------------------------------------------------------------
local function Click(label)
    for _, b in ipairs(buttons) do if b.text == label then b.scripts.OnClick(b, "LeftButton"); return b end end
    error("no button " .. label)
end
Populate(400)
Advance(61 * 60)
SlashCmdList.HELLOWHO("x"); named.HelloWhoSearchBox:SetText("")
Click("Group")
local settings = ns.Group:Settings()
expect("starts around your level", settings.low .. "-" .. settings.high, "57-60")
Click("Choose a group...")
for label in pairs(menu) do if label:find("^Stratholme") then menu[label]() break end end
expect("preset levels", settings.low .. "-" .. settings.high, "58-60")
expect("preset button", menu["Molten Core (40)"] ~= nil, true)
local members, count = ns.Group:Members()
expect("warrior guessed as tank", members[1].role, "tank")
ns.Group:SelectRole("healer")
before = #sent
local presses = RunScan()
expect("healers: one query per class", presses, 3)
expect("priests first", sent[before + 1], 'c-"Priest" 58-60')
local expected = 0
for _, p in ipairs(population) do
    if p.level >= 58 and (p.filename == "PRIEST" or p.filename == "DRUID" or p.filename == "PALADIN") then expected = expected + 1 end
end
local function Candidates()
    return ns.Group:Candidates((ns.Store:Find(ns.Window:Filter())), (ns.Group:Members()))
end
local list = Candidates()
expect("all healers found", #list, expected)
expect("other views still see everyone", select(2, Seen("")) >= expected, true)

-- Asking
local first = list[1].person.name
ns.Group:Ask(first)
expect("message in the chat box", chatBox, "/w " .. first .. " Hi! Want to heal Stratholme?")
expect("not asked until sent", ns.Group:Status(first), nil)
Fire("CHAT_MSG_WHISPER_INFORM", "hi", first .. "-MirageRaceway")
expect("asked once sent", ns.Group:Status(first), "whispered")
expect("asked go below the rest", Candidates()[1].person.name ~= first, true)
Fire("CHAT_MSG_WHISPER", "sure", first .. "-MirageRaceway")
expect("reply noticed", ns.Group:Status(first), "replied")
expect("who replied comes first", Candidates()[1].person.name, first)
Fire("CHAT_MSG_WHISPER_INFORM", "hi", "Friend")
Fire("CHAT_MSG_WHISPER", "hi", "Friend")
expect("other whispers are ignored", ns.Group:Status("Friend"), nil)
Fire("CHAT_MSG_SYSTEM", "You have invited " .. first .. " to join your group.")
expect("invite noticed", ns.Group:Status(first), "invited")
local second = list[2].person.name
Fire("CHAT_MSG_SYSTEM", second .. " is already in a group.")
expect("already grouped noticed", ns.Group:Status(second), "in a group")
list = Candidates()
expect("unavailable go last", list[#list].person.name, second)

-- Joining
units.party1 = { first, "PRIEST", 60 }
Fire("GROUP_ROSTER_UPDATE")
expect("members aren't candidates", #Candidates(), expected - 1)
members, count = ns.Group:Members()
expect("healer filled", count.healer, 1)
units.party2 = { "Second", "WARRIOR", 60 }
members, count = ns.Group:Members()
expect("second warrior is damage", members[3].role, "damage")
ns.Group:NextRole(members[3].name, members[3].class, members[3].role)
members, count = ns.Group:Members()
expect("role set by hand wins", members[3].role, "tank")
expect("and the guess makes room", members[1].role, "damage")

-- Raid, settings, messages
inRaid = true
units = { raid1 = units.player, raid2 = units.party1 }
ns.Group:UsePreset(ns.Group.PRESETS[#ns.Group.PRESETS])
local lacking = table.concat(ns.Group:MissingClasses((ns.Group:Members())), ",")
expect("missing classes", lacking, "PALADIN,HUNTER,ROGUE,MAGE,WARLOCK,DRUID")
ns.Group:SetMessage("LF {role} {group}")
expect("own message", ns.Group:FilledMessage(), "LF heal Naxxramas")
ns.Group:UsePreset(ns.Group.PRESETS[1])
expect("message is per group", ns.Group:FilledMessage(), "Hi! Want to heal Ragefire Chasm?")
ns.Group:SetLevels("20-25")
expect("own levels", ns.Filter.ToQuery(ns.Scan and ns.Group:Narrow(ns.Filter.Parse("druid"))), 'c-"Druid" 20-25')
Advance(5); HelloWho_Scan(); Advance(0.3); Advance(0)
expect("group scan running", ns.Scan:IsForGroup(), true)
ns.Group:SelectRole("tank")
expect("other role stops it", ns.Scan:IsActive(), false)
expect("tanks are warriors and druids", table.concat(ns.Group:Narrow(ns.Filter.Parse("")).classes, ","), "WARRIOR,DRUID")
for _, p in ipairs(ns.Group.PRESETS) do
    local size = p.tank + p.healer + p.damage
    expect(p.name .. " adds up", size == 5 or size == 10 or size == 20 or size == 40, true)
end
expect("instance zones", ns.Group.IsInstance("Molten Core"), true)
now = now + 12 * 3600 + 1
expect("asked is forgotten after 12 hours", ns.Group:Status(second), nil)

--------------------------------------------------------------------------
-- Known people
--------------------------------------------------------------------------
local Known = ns.Known
local function KnownCount(text) local f, t = Known:Find(ns.Filter.Parse(text or "")); return #f, t end
inRaid = false
units = { player = units.raid1 }
HelloWhoDB.known = {}
Fire("ADDON_LOADED", "HelloWho")
Populate(40)
Advance(61 * 60)
Click("Known")
named.HelloWhoSearchBox:SetText("")
RunScan()
expect("scanning saves nobody", KnownCount(), 0)
Fire("CHAT_MSG_WHISPER", "buy gold", "Spammer-MirageRaceway")
expect("being whispered saves nobody", KnownCount(), 0)

local someone = population[1]
Fire("CHAT_MSG_WHISPER_INFORM", "hi", someone.fullName .. "-MirageRaceway")
expect("whispering someone does", KnownCount(), 1)
expect("with what the scan saw", Known:Get(someone.fullName).level, someone.level)
Fire("CHAT_MSG_WHISPER", "hi", someone.fullName .. "-MirageRaceway")
expect("reply saved", Known:Get(someone.fullName).lastReplied ~= nil, true)

-- Grouping
units.party1 = { "Buddy", "MAGE", 30 }
Fire("GROUP_ROSTER_UPDATE"); Fire("GROUP_ROSTER_UPDATE")
expect("grouping counts once", Known:Get("Buddy").grouped, 1)
expect("you aren't in your own list", Known:Get("Me"), nil)
now = now + 4 * 3600
Fire("GROUP_ROSTER_UPDATE")
expect("another day counts again", Known:Get("Buddy").grouped, 2)
instanceType = "pvp"
units.party2 = { "Stranger", "MAGE", 60 }
Fire("GROUP_ROSTER_UPDATE")
expect("battlegrounds don't count", Known:Get("Stranger"), nil)
instanceType, units.party2, units.party1 = "none", nil, nil
Fire("GROUP_ROSTER_UPDATE")

-- The details panel
SlashCmdList.HELLOWHO("note buddy")
expect("details open by name", named.HelloWhoDetails.title.text, "Buddy")
local function Leave(box, text) box.text = text; box.scripts.OnEditFocusLost(box) end
Leave(named.HelloWhoNote, " Makes bags ")
expect("note saved", Known:Get("Buddy").note, "Makes bags")
Known:Get("Buddy").professions = { Tailoring = true, Enchanting = true }
expect("search finds notes", KnownCount("bags"), 1)
expect("search finds professions and class", KnownCount("enchanting mage"), 1)
expect("class still has to fit", KnownCount("enchanting priest"), 0)
Leave(named.HelloWhoAlt, "buddyalt")
expect("alt linked", Known:AltNames("Buddy"), "Buddyalt")
expect("alt found by name of the other", KnownCount("buddyalt"), 2)
expect("unknown level doesn't match", KnownCount("buddy 1-60"), 1)
SlashCmdList.HELLOWHO("note thrum"); Leave(named.HelloWhoAlt, "Third")
SlashCmdList.HELLOWHO("note buddyalt"); Leave(named.HelloWhoAlt, "third")
expect("linking joins both sets", Known:AltNames("Buddy"), "Buddyalt, Third, Thrum")
Leave(named.HelloWhoAlt, "not a name"); Leave(named.HelloWhoAlt, "123"); Leave(named.HelloWhoAlt, "")
expect("nonsense isn't linked", #Known:Alts("Buddy"), 3)
Known:Unlink(Known.Name(Known:Get("Buddy").main))
local linked = 0
for _, n in ipairs({ "Buddy", "Buddyalt", "Third", "Thrum" }) do linked = linked + #Known:Alts(n) end
expect("unlinking the main keeps the rest together", linked, 6)

-- Avoiding
Known:Link("Buddy", "Third")
Known:Edit("Third").avoid = true
expect("avoid covers alts", Known:IsAvoided("Buddy"), true)
printed = {}
units.party1 = { "Buddy", "MAGE", 30 }
Fire("GROUP_ROSTER_UPDATE"); Fire("GROUP_ROSTER_UPDATE")
expect("warned once", #printed, 1)
expect("warning names them", printed[1]:find("Buddy is in your group", 1, true) ~= nil, true)
units.party1 = nil
Click("Group")
Populate(40)
ns.Group:SetLevels("1-60"); ns.Group:SelectRole("damage"); Advance(5); RunScan()
local avoided = Candidates()[1].person.name
Known:Edit(avoided).avoid = true
list = Candidates()
expect("avoided go last", list[#list].person.name, avoided)
expect("and are marked", list[#list].status, "avoid")
local liked = list[5].person
Known:Edit(liked.name).role = "damage"
expect("people who played this role go first", Candidates()[1].person.name, liked.name)

-- Somebody else with the same name
Known:Edit(liked.name).note = "Great player"
for _, p in ipairs(population) do
    if p.fullName == liked.name then p.raceStr, p.filename, p.classStr = "Night Elf", "DRUID", "Druid" end
end
Advance(5); named.HelloWhoSearchBox:SetText("druid"); RunScan()
expect("new owner of a name starts fresh", Known:Get(liked.name), nil)
named.HelloWhoSearchBox:SetText("")
expect("the old note is kept", KnownCount("great"), 1)

-- Forget needs a second click
SlashCmdList.HELLOWHO("note buddy")
Click("Forget")
expect("first click only asks", Known:Get("Buddy") ~= nil, true)
Click("Click to confirm")
expect("second click forgets", Known:Get("Buddy"), nil)
expect("other characters stay", Known:Get("Buddyalt") ~= nil, true)
HelloWhoDB.known["Far-ElsewhereRealm"] = { level = 60 }
local _, before2 = KnownCount()
HelloWhoDB.known["Far-ElsewhereRealm"] = nil
expect("other realms aren't listed", select(2, KnownCount()), before2)
HelloWhoDB.known["Near-NethergardeKeep"] = { race = "Gnome" }
expect("connected realms are", select(2, KnownCount()), before2 + 1)
HelloWhoDB.known["Grunt-MirageRaceway"] = { race = "Orc" }
expect("the other faction isn't, told by race", select(2, KnownCount()), before2 + 1)
faction = "Horde"
expect("on Horde only the Horde one", select(2, KnownCount()), 1)
Known:Edit("Peon")
expect("added on Horde is Horde", select(2, KnownCount()), 2)
faction = "Alliance"
expect("and stays off the Alliance list", select(2, KnownCount()), before2 + 1)
Click("Known")

named.HelloWhoWindow.scripts.OnUpdate(nil, 31)
named.HelloWhoWindow.scripts.OnDragStop(named.HelloWhoWindow)
expect("position saved", HelloWhoDB.position.x, 1)
SlashCmdList.HELLOWHO("")
expect("toggles closed", ns.Window:IsShown(), false)
SlashCmdList.HELLOWHO("reset")

print(("%d checks, %d failures"):format(checks, failures))
os.exit(failures == 0 and 0 or 1)
