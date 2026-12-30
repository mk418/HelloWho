local _, ns = ...

ns.Window = {}
local Window = ns.Window

local ROWS, ROW_HEIGHT = 18, 17
local WIDTH, HEIGHT = 680, 432
local TOP = -92  -- where the headers sit, below the search box and status

local COLUMNS = {
    { key = "name", title = "Name", x = 14, width = 110 },
    { key = "level", title = "Level", x = 126, width = 42 },
    { key = "class", title = "Class", x = 170, width = 66 },
    { key = "race", title = "Race", x = 238, width = 68 },
    { key = "zone", title = "Zone", x = 308, width = 136 },
    { key = "guild", title = "Guild", x = 446, width = 144 },
    { key = "seenAt", title = "Seen", x = 592, width = 44 },
}

local frame, search, status, countText, scanButton, stopButton
local scroll
local views, viewButtons = {}, {}
local rows, groups = {}, {}
local found, total = {}, 0
local sortKey, sortDescending = "level", true
local currentView = "people"

local function Label(parent, font, x, y, width)
    local text = parent:CreateFontString(nil, "ARTWORK", font)
    text:SetPoint("TOPLEFT", x, y)
    if width then text:SetWidth(width) end
    text:SetJustifyH("LEFT")
    text:SetWordWrap(false)
    return text
end

local function ClassColour(class)
    local c = RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
    if c then return c.r, c.g, c.b end
    return 1, 1, 1
end

Window.Label, Window.ClassColour = Label, ClassColour

local function SortFound()
    table.sort(found, function(a, b)
        local x, y = a[sortKey] or "", b[sortKey] or ""
        if x == y then return a.name < b.name end
        -- People without a guild go last either way round.
        if x == "" or y == "" then return y == "" end
        if sortDescending then return x > y end
        return x < y
    end)
end

local function Ago(seenAt)
    local minutes = math.floor((GetTime() - seenAt) / 60)
    return minutes < 1 and "now" or minutes .. "m"
end

--------------------------------------------------------------------------
-- List
--------------------------------------------------------------------------

local function ShowMenu(row, person)
    MenuUtil.CreateContextMenu(row, function(_, root)
        root:CreateTitle(person.name)
        root:CreateButton("Whisper", function() ns.API.Whisper(person.name) end)
        root:CreateButton("Invite", function() ns.API.Invite(person.name) end)
        if person.guild then
            root:CreateButton("Show guild", function() Window:Search(('g-"%s"'):format(person.guild)) end)
        end
        if person.zone and person.zone ~= "" then
            root:CreateButton("Show zone", function() Window:Search(('z-"%s"'):format(person.zone)) end)
        end
        root:CreateButton("Notes and details", function() ns.KnownView:OpenDetails(person.name) end)
    end)
end
Window.PersonMenu = ShowMenu

-- For rows with a person: the guild with its realm, which the lists leave
-- out, and what's known about them.
function Window.PersonTooltip(row)
    row:SetScript("OnEnter", function(self)
        local person = self.person
        local guild = person.fullGuild or person.guild
        GameTooltip:SetOwner(self, "ANCHOR_CURSOR")
        GameTooltip:AddLine(person.name, ClassColour(person.class))
        if guild and guild ~= "" then GameTooltip:AddLine(guild, 1, 1, 1) end
        ns.Known:AddToTooltip(person.name)
        GameTooltip:Show()
    end)
    row:SetScript("OnLeave", GameTooltip_Hide)
end

local function DrawList()
    FauxScrollFrame_Update(scroll, #found, ROWS, ROW_HEIGHT)
    local offset = FauxScrollFrame_GetOffset(scroll) or 0
    for i, row in ipairs(rows) do
        local person = found[i + offset]
        row.person = person
        row:SetShown(person ~= nil)
        if person then
            row.name:SetText(person.name .. ns.Known:Mark(person.name))
            row.name:SetTextColor(ClassColour(person.class))
            row.level:SetText(person.level)
            row.class:SetText(ns.Filter.ClassName(person.class))
            row.class:SetTextColor(ClassColour(person.class))
            row.race:SetText(person.race)
            row.zone:SetText(person.zone)
            row.guild:SetText(person.guild or "")
            row.seenAt:SetText(Ago(person.seenAt))
        end
    end
end

local function BuildList()
    local listView = CreateFrame("Frame", nil, frame)
    views.people = listView
    listView:SetAllPoints()

    for _, column in ipairs(COLUMNS) do
        local header = CreateFrame("Button", nil, listView)
        header:SetPoint("TOPLEFT", column.x, TOP)
        header:SetSize(column.width, 16)
        Label(header, "GameFontNormalSmall", 0, -2, column.width):SetText(column.title)
        header:SetScript("OnClick", function()
            if sortKey == column.key then
                sortDescending = not sortDescending
            else
                sortKey = column.key
                sortDescending = column.key == "level" or column.key == "seenAt"
            end
            SortFound()
            DrawList()
        end)
    end

    scroll = CreateFrame("ScrollFrame", "HelloWhoScrollFrame", listView, "FauxScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 12, TOP - 18)
    scroll:SetPoint("BOTTOMRIGHT", -34, 10)
    scroll:SetScript("OnVerticalScroll", function(self, offset)
        FauxScrollFrame_OnVerticalScroll(self, offset, ROW_HEIGHT, DrawList)
    end)

    for i = 1, ROWS do
        local row = CreateFrame("Button", nil, listView)
        row:SetPoint("TOPLEFT", 0, TOP - 18 - (i - 1) * ROW_HEIGHT)
        row:SetSize(WIDTH - 40, ROW_HEIGHT)
        row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
        row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        row:SetScript("OnClick", function(self, click)
            if click == "RightButton" then
                ShowMenu(self, self.person)
            else
                ns.API.Whisper(self.person.name)
            end
        end)
        Window.PersonTooltip(row)
        for _, column in ipairs(COLUMNS) do
            row[column.key] = Label(row, "GameFontHighlightSmall", column.x, -3, column.width)
        end
        rows[i] = row
    end
end

--------------------------------------------------------------------------
-- Overview: totals per class, level, zone and guild for what's found.
-- Clicking one narrows the search to it.
--------------------------------------------------------------------------

local function Bracket(person)
    if person.level >= ns.Filter.MAX_LEVEL then return tostring(ns.Filter.MAX_LEVEL) end
    local low = math.floor(person.level / 10) * 10
    return ("%d-%d"):format(math.max(low, 1), low + 9)
end

local GROUPS = {
    { title = "Classes", x = 14, width = 120, keyOf = function(p) return p.class end,
        label = ns.Filter.ClassName, term = ns.Filter.ClassName, colour = true },
    { title = "Levels", x = 150, width = 90, keyOf = Bracket,
        term = function(key) return key end,
        order = function(a, b) return tonumber(a.key:match("^%d+")) > tonumber(b.key:match("^%d+")) end },
    { title = "Zones", x = 256, width = 190, keyOf = function(p) return p.zone end,
        term = function(key) return ('z-"%s"'):format(key) end },
    { title = "Guilds", x = 462, width = 190, keyOf = function(p) return p.guild end,
        term = function(key) return ('g-"%s"'):format(key) end },
}

local function DrawOverview()
    for i, group in ipairs(GROUPS) do
        local counts = ns.Store.CountBy(found, group.keyOf)
        if group.order then table.sort(counts, group.order) end
        for line, button in ipairs(groups[i]) do
            local entry = counts[line]
            button.entry = entry
            button:SetShown(entry ~= nil)
            if entry then
                button.count:SetText(entry.count)
                button.label:SetText(group.label and group.label(entry.key) or entry.key)
                if group.colour then button.label:SetTextColor(ClassColour(entry.key)) end
            end
        end
    end
end

local function BuildOverview()
    local overview = CreateFrame("Frame", nil, frame)
    views.overview = overview
    overview:SetAllPoints()
    for i, group in ipairs(GROUPS) do
        Label(overview, "GameFontNormalSmall", group.x, TOP - 2, group.width):SetText(group.title)
        groups[i] = {}
        for line = 1, ROWS do
            local button = CreateFrame("Button", nil, overview)
            button:SetPoint("TOPLEFT", group.x, TOP - 18 - (line - 1) * ROW_HEIGHT)
            button:SetSize(group.width, ROW_HEIGHT)
            button:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
            button.count = Label(button, "GameFontHighlightSmall", 0, -3, 28)
            button.label = Label(button, "GameFontHighlightSmall", 30, -3, group.width - 30)
            button:SetScript("OnClick", function(self)
                local current = search:GetText() or ""
                Window:Search((current .. " " .. group.term(self.entry.key)):match("^%s*(.-)%s*$"))
            end)
            groups[i][line] = button
        end
    end
end

--------------------------------------------------------------------------
-- Window
--------------------------------------------------------------------------

-- Also used by the small window's Scan button.
function Window.ShowScanState(button)
    local wait = ns.Query:ReadyIn()
    if ns.Query:IsPending() then
        button:SetText("...")
        button:Disable()
    elseif wait > 0 then
        button:SetText(("Wait %d"):format(math.ceil(wait)))
        button:Disable()
    else
        button:SetText(ns.Scan:IsActive() and "Scan next" or "Scan")
        button:Enable()
    end
end

local function RefreshButton() Window.ShowScanState(scanButton) end

function Window:Refresh()
    ns.Mini:Refresh()
    if not frame or not frame:IsShown() then return end
    found, total = ns.Store:Find(self:Filter())
    status:SetText(ns.Scan:Status())
    countText:SetText(#found == total and ("%d seen"):format(total) or ("%d of %d seen"):format(#found, total))
    stopButton:SetShown(ns.Scan:IsActive())
    for name, view in pairs(views) do
        view:SetShown(name == currentView)
        viewButtons[name]:SetEnabled(name ~= currentView)
    end
    if currentView == "overview" then
        DrawOverview()
    elseif currentView == "group" then
        ns.GroupView:Draw(found)
    elseif currentView == "known" then
        found, total = {}, 0
        local shown, known = ns.KnownView:Draw(self:Filter())
        countText:SetText(shown == known and ("%d known"):format(known) or ("%d of %d known"):format(shown, known))
    else
        SortFound()
        DrawList()
    end
    RefreshButton()
end

local function Button(text, width, onClick)
    local button = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    button:SetSize(width, 22)
    button:SetText(text)
    button:SetScript("OnClick", onClick)
    return button
end

local function Build()
    frame = CreateFrame("Frame", "HelloWhoWindow", UIParent, "BasicFrameTemplateWithInset")
    frame:SetSize(WIDTH, HEIGHT)
    frame:SetMovable(true)
    frame:SetClampedToScreen(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local point, _, relativePoint, x, y = self:GetPoint()
        HelloWhoDB.position = { point = point, relativePoint = relativePoint, x = x, y = y }
    end)
    frame:Hide()
    -- Closed mid-scan: the small window carries on. Not when the whole
    -- interface is hidden (Alt-Z), which hides this window too.
    frame:HookScript("OnShow", function() ns.Mini:Hide() end)
    frame:HookScript("OnHide", function(self)
        if ns.Scan:IsActive() and not self:IsShown() then ns.Mini:Show() end
    end)
    table.insert(UISpecialFrames, "HelloWhoWindow")
    Window:ResetPosition()

    local title = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    title:SetPoint("TOP", 0, -5)
    title:SetText("HelloWho")

    search = CreateFrame("EditBox", "HelloWhoSearchBox", frame, "SearchBoxTemplate")
    search:SetPoint("TOPLEFT", 20, -32)
    search:SetSize(180, 22)
    search:SetAutoFocus(false)
    if search.Instructions then search.Instructions:SetText("Name, zone, 55-60...") end
    search:HookScript("OnTextChanged", function() Window:Refresh() end)

    scanButton = Button("Scan", 78, function() ns.Scan:Step(Window:Filter()) end)
    scanButton:SetPoint("LEFT", search, "RIGHT", 10, 0)
    stopButton = Button("Stop", 46, function() ns.Scan:Stop() end)
    stopButton:SetPoint("LEFT", scanButton, "RIGHT", 4, 0)
    for i, name in ipairs({ "people", "overview", "group", "known" }) do
        local button = Button(name:gsub("^%l", string.upper), 74, function()
            currentView = name
            Window:Refresh()
        end)
        button:SetPoint("TOPRIGHT", -14 - (4 - i) * 76, -32)
        viewButtons[name] = button
    end

    status = Label(frame, "GameFontHighlightSmall", 16, -66, 500)
    countText = frame:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    countText:SetPoint("TOPRIGHT", -18, -66)

    BuildList()
    BuildOverview()
    views.group = ns.GroupView:Build(frame, TOP)
    views.known = ns.KnownView:Build(frame, TOP)

    -- Only runs while the window is open: the countdown on the button five
    -- times a second, and the ages in the list twice a minute.
    local sinceButton, sinceList = 0, 0
    frame:SetScript("OnUpdate", function(_, elapsed)
        sinceButton, sinceList = sinceButton + elapsed, sinceList + elapsed
        if sinceList > 30 then
            sinceList, sinceButton = 0, 0
            Window:Refresh()
        elseif sinceButton > 0.2 then
            sinceButton = 0
            RefreshButton()
        end
    end)
end

function Window:ResetPosition()
    if not frame then return end
    local p = HelloWhoDB.position or { point = "CENTER", relativePoint = "CENTER", x = 0, y = 0 }
    frame:ClearAllPoints()
    frame:SetPoint(p.point, UIParent, p.relativePoint, p.x, p.y)
end

function Window:IsShown() return frame ~= nil and frame:IsShown() end

-- What the window is looking for now, and so what Scan scans for.
function Window:Filter()
    local filter = ns.Filter.Parse(search and search:GetText() or "")
    if currentView == "group" then ns.Group:Narrow(filter) end
    return filter
end

function Window:Show()
    if not frame then Build() end
    frame:Show()
    self:Refresh()
end

function Window:Toggle()
    if self:IsShown() then frame:Hide() else self:Show() end
end

function Window:Search(text)
    currentView = "people"
    search:SetText(text)
    search:SetCursorPosition(0)
    search:ClearFocus()
    self:Refresh()
end
