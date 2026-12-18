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
function methods:Show() self.shown = true end
function methods:Hide() self.shown = false end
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
    if name then named[name] = f end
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
UnitFactionGroup = function() return "Alliance" end
Ambiguate = function(n) return (n:gsub("%-.*", "")) end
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
local function Populate(n)
    population = {}
    math.randomseed(7)
    for i = 1, n do
        local class = classes[math.random(#classes)]
        population[i] = { fullName = "Player" .. i, filename = class, classStr = LOCALIZED_CLASS_NAMES_MALE[class],
            raceStr = races[class][math.random(#races[class])],
            level = math.random() < 0.5 and 60 or math.random(59),
            area = zones[math.random(#zones)], fullGuildName = guilds[math.random(#guilds)] }
    end
end

for _, file in ipairs({ "Core", "Query", "Filter", "Store", "Scan", "Window" }) do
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

-- Targeted: only asks for what's typed
Populate(400)
Advance(16 * 60)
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
for _, b in ipairs(buttons) do if b.text == "Show overview" then b.scripts.OnClick(b) break end end
for _, b in ipairs(buttons) do
    if b.entry and b.label.text == "Elysium" then
        b.scripts.OnClick(b)
        expect("overview click narrows the search", named.HelloWhoSearchBox.text, '60 g-"Elysium"')
        break
    end
end
named.HelloWhoWindow.scripts.OnUpdate(nil, 31)
named.HelloWhoWindow.scripts.OnDragStop(named.HelloWhoWindow)
expect("position saved", HelloWhoDB.position.x, 1)
SlashCmdList.HELLOWHO("")
expect("toggles closed", ns.Window:IsShown(), false)
SlashCmdList.HELLOWHO("reset")

print(("%d checks, %d failures"):format(checks, failures))
os.exit(failures == 0 and 0 or 1)
