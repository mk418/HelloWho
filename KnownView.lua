local _, ns = ...

-- The Known view, and the panel next to the window where what's known about
-- someone can be read and changed.

ns.KnownView = {}
local View = ns.KnownView
local Known = ns.Known

local ROWS, ROW_HEIGHT = 18, 17
local COLUMNS = {
    { key = "name", title = "Name", x = 14, width = 130 },
    { key = "level", title = "Level", x = 146, width = 36 },
    { key = "class", title = "Class", x = 184, width = 62 },
    { key = "professions", title = "Professions", x = 248, width = 144 },
    { key = "note", title = "Note", x = 394, width = 162 },
    { key = "seen", title = "Seen", x = 558, width = 84 },
}

local view, scroll, empty
local rows, people = {}, {}
local sortKey = "seen"

local function Seen(person)
    if person.online then return person.online == person.name and "online" or "on " .. person.online end
    if person.lastSeen == 0 then return "" end
    local days = math.floor((time() - person.lastSeen) / 86400)
    return days < 1 and "today" or days .. "d ago"
end

local SORTS = {
    name = function(a, b) return a.name < b.name end,
    level = function(a, b) return (a.level or 0) > (b.level or 0) end,
    class = function(a, b) return (a.class or "~") < (b.class or "~") end,
    professions = function(a, b) return a.professions ~= "" and (b.professions == "" or a.professions < b.professions) end,
    note = function(a, b) return a.note ~= "" and (b.note == "" or a.note < b.note) end,
    seen = function(a, b)
        if (a.online ~= nil) ~= (b.online ~= nil) then return a.online ~= nil end
        return a.lastSeen > b.lastSeen
    end,
}

local function Sort()
    local before = SORTS[sortKey]
    table.sort(people, function(a, b)
        if before(a, b) then return true end
        if before(b, a) then return false end
        return a.name < b.name
    end)
end

local function DrawRows()
    FauxScrollFrame_Update(scroll, #people, ROWS, ROW_HEIGHT)
    local offset = FauxScrollFrame_GetOffset(scroll) or 0
    for i, row in ipairs(rows) do
        local person = people[i + offset]
        row.person = person
        row:SetShown(person ~= nil)
        if person then
            row.name:SetText(person.name .. Known:Mark(person.name))
            row.name:SetTextColor(ns.Window.ClassColour(person.class))
            row.level:SetText(person.level or "")
            row.class:SetText(person.class and ns.Filter.ClassName(person.class) or "")
            row.professions:SetText(person.professions)
            row.note:SetText(person.note)
            row.seen:SetText(Seen(person))
            if person.online then row.seen:SetTextColor(0.4, 1, 0.4) else row.seen:SetTextColor(0.7, 0.7, 0.7) end
        end
    end
end

function View:Build(frame, top)
    view = CreateFrame("Frame", nil, frame)
    view:SetAllPoints()
    for _, column in ipairs(COLUMNS) do
        local header = CreateFrame("Button", nil, view)
        header:SetPoint("TOPLEFT", column.x, top)
        header:SetSize(column.width, 16)
        ns.Window.Label(header, "GameFontNormalSmall", 0, -2, column.width):SetText(column.title)
        header:SetScript("OnClick", function()
            sortKey = column.key
            Sort()
            DrawRows()
        end)
    end
    scroll = CreateFrame("ScrollFrame", "HelloWhoKnownScroll", view, "FauxScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 12, top - 18)
    scroll:SetPoint("BOTTOMRIGHT", -34, 10)
    scroll:SetScript("OnVerticalScroll", function(bar, offset)
        FauxScrollFrame_OnVerticalScroll(bar, offset, ROW_HEIGHT, DrawRows)
    end)
    for i = 1, ROWS do
        local row = CreateFrame("Button", nil, view)
        row:SetPoint("TOPLEFT", 0, top - 18 - (i - 1) * ROW_HEIGHT)
        row:SetSize(640, ROW_HEIGHT)
        row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
        row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        row:SetScript("OnClick", function(self, click)
            if click == "RightButton" then
                ns.Window.PersonMenu(self, self.person)
            else
                View:OpenDetails(self.person.name)
            end
        end)
        ns.Window.PersonTooltip(row)
        for _, column in ipairs(COLUMNS) do
            row[column.key] = ns.Window.Label(row, "GameFontHighlightSmall", column.x, -3, column.width)
        end
        rows[i] = row
    end
    empty = ns.Window.Label(view, "GameFontDisableSmall", 16, top - 22, 620)
    return view
end

-- Returns how many are shown and how many are known.
function View:Draw(filter)
    local total
    people, total = Known:Find(filter)
    for _, person in ipairs(people) do
        person.professions = Known:Professions(person.record)
        person.note = person.record.note or ""
    end
    empty:SetText(total == 0
        and "Nobody yet. People you whisper, invite or group with show up here, and anyone you add details to."
        or "")
    Sort()
    DrawRows()
    return #people, total
end

--------------------------------------------------------------------------
-- Details
--------------------------------------------------------------------------

local details, who, history, avoid, roleButton, note, alts, altBox, unlink, forget
local professionBoxes = {}
local shownName
local ROLE_NAMES = { tank = "Tank", healer = "Healer", damage = "Damage" }

local function RefreshDetails()
    if not shownName then return end
    local record = Known:Get(shownName) or {}
    local person = ns.Store:Get(shownName) or record
    local class = person.class or record.class
    details.title:SetText(shownName)
    details.title:SetTextColor(ns.Window.ClassColour(class))
    local facts = {}
    if person.level then facts[#facts + 1] = "Level " .. person.level end
    if person.race then facts[#facts + 1] = person.race end
    if class then facts[#facts + 1] = ns.Filter.ClassName(class) end
    who:SetText(table.concat(facts, " ") .. (person.guild and "\n" .. person.guild or ""))
    history:SetText(Known:History(record))
    avoid:SetChecked(record.avoid == true)
    roleButton:SetText("Role: " .. (ROLE_NAMES[record.role] or "not set"))
    if not note:HasFocus() then note:SetText(record.note or "") end
    for profession, box in pairs(professionBoxes) do
        box:SetChecked(record.professions ~= nil and record.professions[profession] == true)
    end
    local names = Known:AltNames(shownName)
    alts:SetText(names ~= "" and names or "None that you know of")
    unlink:SetShown(names ~= "")
    forget:SetText("Forget")
    forget:SetShown(Known:Get(shownName) ~= nil)
end

local function Changed()
    RefreshDetails()
    ns.Window:Refresh()
end

local function Check(text, x, y, onClick)
    local box = CreateFrame("CheckButton", nil, details, "UICheckButtonTemplate")
    box:SetSize(20, 20)
    box:SetPoint("TOPLEFT", x, y)
    ns.Window.Label(box, "GameFontHighlightSmall", 22, -5):SetText(text)
    box:SetScript("OnClick", function(self)
        onClick(self:GetChecked() and true or nil)
        Changed()
    end)
    return box
end

local function Box(name, y, onDone)
    local box = CreateFrame("EditBox", name, details, "InputBoxTemplate")
    box:SetPoint("TOPLEFT", 20, y)
    box:SetSize(214, 20)
    box:SetAutoFocus(false)
    box:SetMaxLetters(200)
    box:SetScript("OnEnterPressed", box.ClearFocus)
    box:SetScript("OnEscapePressed", box.ClearFocus)
    box:SetScript("OnEditFocusLost", function(self)
        onDone(self:GetText():match("^%s*(.-)%s*$"))
        Changed()
    end)
    return box
end

local function DetailsButton(text, width, x, y, onClick)
    local button = CreateFrame("Button", nil, details, "UIPanelButtonTemplate")
    button:SetSize(width, 20)
    button:SetPoint("TOPLEFT", x, y)
    button:SetText(text)
    button:SetScript("OnClick", onClick)
    return button
end

local function BuildDetails(frame)
    local Label = ns.Window.Label
    details = CreateFrame("Frame", "HelloWhoDetails", frame, "BasicFrameTemplateWithInset")
    details:SetSize(250, 432)
    details:SetPoint("TOPLEFT", frame, "TOPRIGHT", 2, 0)
    details:EnableMouse(true)
    details.title = details:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    details.title:SetPoint("TOP", 0, -5)

    who = Label(details, "GameFontHighlightSmall", 16, -32, 220)
    who:SetWordWrap(true)
    history = Label(details, "GameFontDisableSmall", 16, -60, 220)
    history:SetWordWrap(true)

    avoid = Check("I don't want to interact with them", 12, -88, function(on) Known:Edit(shownName).avoid = on end)
    roleButton = DetailsButton("", 130, 14, -112, function()
        ns.Group:NextRole(shownName)
        Changed()
    end)

    Label(details, "GameFontNormalSmall", 16, -140):SetText("Note")
    note = Box("HelloWhoNote", -152, function(text)
        local record = Known:Get(shownName)
        if text == "" and not (record and record.note) then return end
        Known:Edit(shownName).note = text ~= "" and text or nil
    end)

    Label(details, "GameFontNormalSmall", 16, -180):SetText("Professions")
    for i, profession in ipairs(Known.PROFESSIONS) do
        local column, line = (i - 1) % 2, math.floor((i - 1) / 2)
        professionBoxes[profession] = Check(profession, 12 + column * 114, -192 - line * 19, function(on)
            local record = Known:Edit(shownName)
            record.professions = record.professions or {}
            record.professions[profession] = on
        end)
    end

    Label(details, "GameFontNormalSmall", 16, -332):SetText("Other characters (type a name to add one)")
    alts = Label(details, "GameFontHighlightSmall", 16, -346, 220)
    altBox = Box("HelloWhoAlt", -360, function(text)
        altBox:SetText("")
        local name = Known.CleanName(text)
        if name and Known.Key(name) ~= Known.Key(shownName) then Known:Link(shownName, name) end
    end)
    unlink = DetailsButton("Unlink", 80, 14, -396, function()
        Known:Unlink(shownName)
        Changed()
    end)
    -- Asks once more, because notes can't be brought back.
    forget = DetailsButton("Forget", 110, 126, -396, function(self)
        if self:GetText() == "Forget" then
            self:SetText("Click to confirm")
            return
        end
        note:ClearFocus()
        altBox:ClearFocus()
        Known:Forget(shownName)
        details:Hide()
        ns.Window:Refresh()
    end)
end

function View:OpenDetails(name)
    ns.Window:Show()
    if not details then BuildDetails(HelloWhoWindow) end
    -- Finish what was being typed while it still belongs to the last person.
    note:ClearFocus()
    altBox:ClearFocus()
    shownName = name
    details:Show()
    RefreshDetails()
end
