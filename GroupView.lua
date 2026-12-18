local _, ns = ...

-- The Group view: what the group has and needs on the left, who could join
-- on the right.

ns.GroupView = {}
local View = ns.GroupView
local Group = ns.Group

local ROW_HEIGHT = 17
local MEMBER_ROWS, CANDIDATE_ROWS = 9, 16
local TITLES = { tank = "Tanks", healer = "Healers", damage = "Damage" }
local ROLE_NAMES = { tank = "Tank", healer = "Healer", damage = "Damage" }
local COLUMNS = {
    { key = "name", x = 270, width = 104 }, { key = "level", x = 376, width = 24 },
    { key = "class", x = 402, width = 58 }, { key = "zone", x = 462, width = 108 },
    { key = "status", x = 572, width = 70 },
}

local view, presetButton, levels, message, missing, heading, empty
local memberScroll, candidateScroll
local roleLines, memberRows, candidateRows = {}, {}, {}
local members, candidates = {}, {}

local function Tooltip(owner, title, text)
    owner:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOPLEFT")
        GameTooltip:AddLine(title, 1, 1, 1)
        GameTooltip:AddLine(text, 0.8, 0.8, 0.8, true)
        GameTooltip:Show()
    end)
    owner:SetScript("OnLeave", GameTooltip_Hide)
end

local function SmallButton(text, width, x, y, onClick)
    local button = CreateFrame("Button", nil, view, "UIPanelButtonTemplate")
    button:SetPoint("TOPLEFT", x, y)
    button:SetSize(width, 20)
    button:SetText(text)
    button:SetScript("OnClick", onClick)
    return button
end

local function Input(name, width, x, y, onDone)
    local box = CreateFrame("EditBox", name, view, "InputBoxTemplate")
    box:SetPoint("TOPLEFT", x, y)
    box:SetSize(width, 20)
    box:SetAutoFocus(false)
    box:SetScript("OnEnterPressed", box.ClearFocus)
    box:SetScript("OnEscapePressed", box.ClearFocus)
    box:SetScript("OnEditFocusLost", function(self)
        onDone(self:GetText())
        ns.Window:Refresh()
    end)
    return box
end

local function PresetMenu(owner)
    MenuUtil.CreateContextMenu(owner, function(_, root)
        local dungeons, raids = root:CreateButton("Dungeons"), root:CreateButton("Raids")
        for _, preset in ipairs(Group.PRESETS) do
            local text = preset.raid and ("%s (%d)"):format(preset.name, preset.tank + preset.healer + preset.damage)
                or ("%s (%d-%d)"):format(preset.name, preset.low, preset.high)
            local menu = preset.raid and raids or dungeons
            menu:CreateButton(text, function() Group:UsePreset(preset) end)
        end
    end)
end

local function CandidateMenu(row)
    local name = row.person.name
    MenuUtil.CreateContextMenu(row, function(_, root)
        root:CreateTitle(name)
        root:CreateButton("Ask (whisper)", function() Group:Ask(name) end)
        root:CreateButton("Invite", function() ns.API.Invite(name) end)
        root:CreateButton("Mark as declined", function() Group:SetStatus(name, "declined") end)
        if Group:Status(name) then
            root:CreateButton("Forget that I asked", function() Group:SetStatus(name, nil) end)
        end
        root:CreateButton("Notes and details", function() ns.KnownView:OpenDetails(name) end)
    end)
end

local function DrawMembers()
    FauxScrollFrame_Update(memberScroll, #members, MEMBER_ROWS, ROW_HEIGHT)
    local offset = FauxScrollFrame_GetOffset(memberScroll) or 0
    for i, row in ipairs(memberRows) do
        local member = members[i + offset]
        row.member = member
        row:SetShown(member ~= nil)
        if member then
            row.name:SetText(member.name .. ns.Known:Mark(member.name))
            row.name:SetTextColor(ns.Window.ClassColour(member.class))
            row.level:SetText(member.level)
            row.role:SetText(ROLE_NAMES[member.role])
        end
    end
end

local function DrawCandidates()
    FauxScrollFrame_Update(candidateScroll, #candidates, CANDIDATE_ROWS, ROW_HEIGHT)
    local offset = FauxScrollFrame_GetOffset(candidateScroll) or 0
    for i, row in ipairs(candidateRows) do
        local candidate = candidates[i + offset]
        row.person = candidate and candidate.person
        row:SetShown(candidate ~= nil)
        if candidate then
            local person = candidate.person
            row.name:SetText(person.name .. ns.Known:Mark(person.name))
            row.name:SetTextColor(ns.Window.ClassColour(person.class))
            row.level:SetText(person.level)
            row.class:SetText(ns.Filter.ClassName(person.class))
            row.zone:SetText(person.zone)
            row.status:SetText(candidate.status or "")
            row:SetAlpha(candidate.rank >= 4 and 0.45 or 1)
        end
    end
end

function View:Build(frame, top)
    local Label = ns.Window.Label
    view = CreateFrame("Frame", nil, frame)
    view:SetAllPoints()

    presetButton = SmallButton("", 160, 14, top, PresetMenu)
    Tooltip(presetButton, "What is the group for?", "Pick a dungeon or raid. It fills in the levels and roles, which you can change.")
    levels = Input("HelloWhoGroupLevels", 48, 186, top, function(text) Group:SetLevels(text) end)
    Tooltip(levels, "Levels", "The levels to look for, such as 55-60.")

    for i, role in ipairs(Group.ROLES) do
        local y = top - 24 - (i - 1) * 21
        local line = CreateFrame("Button", nil, view)
        line:SetPoint("TOPLEFT", 14, y)
        line:SetSize(170, 20)
        line:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
        line:SetScript("OnClick", function() Group:SelectRole(role) end)
        line.title = Label(line, "GameFontNormal", 4, -3, 80)
        line.title:SetText(TITLES[role])
        line.count = Label(line, "GameFontHighlight", 90, -3, 76)
        Tooltip(line, TITLES[role], "Click to see who could do this.")
        SmallButton("-", 22, 188, y, function() Group:ChangeNeed(role, -1) end)
        SmallButton("+", 22, 212, y, function() Group:ChangeNeed(role, 1) end)
        roleLines[role] = line
    end

    local y = top - 92
    Label(view, "GameFontNormalSmall", 18, y, 200):SetText("In your group (click to change role)")
    memberScroll = CreateFrame("ScrollFrame", "HelloWhoMemberScroll", view, "FauxScrollFrameTemplate")
    memberScroll:SetPoint("TOPLEFT", 14, y - 14)
    memberScroll:SetSize(210, MEMBER_ROWS * ROW_HEIGHT)
    memberScroll:SetScript("OnVerticalScroll", function(self, offset)
        FauxScrollFrame_OnVerticalScroll(self, offset, ROW_HEIGHT, DrawMembers)
    end)
    for i = 1, MEMBER_ROWS do
        local row = CreateFrame("Button", nil, view)
        row:SetPoint("TOPLEFT", 14, y - 14 - (i - 1) * ROW_HEIGHT)
        row:SetSize(210, ROW_HEIGHT)
        row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
        row:SetScript("OnClick", function(self) Group:NextRole(self.member.name, self.member.class, self.member.role) end)
        row.name = Label(row, "GameFontHighlightSmall", 4, -3, 112)
        row.level = Label(row, "GameFontHighlightSmall", 120, -3, 24)
        row.role = Label(row, "GameFontHighlightSmall", 148, -3, 60)
        memberRows[i] = row
    end

    missing = Label(view, "GameFontHighlightSmall", 18, y - 20 - MEMBER_ROWS * ROW_HEIGHT, 230)
    missing:SetWordWrap(true)

    heading = Label(view, "GameFontNormalSmall", 270, top - 2, 260)
    local clear = SmallButton("Clear asked", 90, 552, top + 2, function() Group:ClearAsked() end)
    Tooltip(clear, "Clear asked", "Forget who you asked. HelloWho does this by itself after 12 hours.")

    candidateScroll = CreateFrame("ScrollFrame", "HelloWhoCandidateScroll", view, "FauxScrollFrameTemplate")
    candidateScroll:SetPoint("TOPLEFT", 266, top - 20)
    candidateScroll:SetSize(380, CANDIDATE_ROWS * ROW_HEIGHT)
    candidateScroll:SetScript("OnVerticalScroll", function(self, offset)
        FauxScrollFrame_OnVerticalScroll(self, offset, ROW_HEIGHT, DrawCandidates)
    end)
    for i = 1, CANDIDATE_ROWS do
        local row = CreateFrame("Button", nil, view)
        row:SetPoint("TOPLEFT", 266, top - 20 - (i - 1) * ROW_HEIGHT)
        row:SetSize(380, ROW_HEIGHT)
        row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
        row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        row:SetScript("OnClick", function(self, click)
            if click == "RightButton" then
                CandidateMenu(self)
            elseif ns.Known:IsAvoided(self.person.name) then
                ns.KnownView:OpenDetails(self.person.name)
            else
                Group:Ask(self.person.name)
            end
        end)
        ns.Window.PersonTooltip(row)
        for _, column in ipairs(COLUMNS) do
            row[column.key] = Label(row, "GameFontHighlightSmall", column.x - 266, -3, column.width)
        end
        candidateRows[i] = row
    end
    empty = Label(view, "GameFontDisableSmall", 270, top - 24, 360)

    Label(view, "GameFontNormalSmall", 270, top - 304, 60):SetText("Message")
    message = Input("HelloWhoGroupMessage", 310, 332, top - 300, function(text) Group:SetMessage(text) end)
    message:SetMaxLetters(200)
    Tooltip(message, "Message", "Click someone to put this in your chat box. {role} becomes tank, heal or join, {group} the name of the group. Saved per group.")
    return view
end

function View:Draw(found)
    local settings = Group:Settings()
    local count
    members, count = Group:Members()
    candidates = Group:Candidates(found, members)

    presetButton:SetText(settings.name == "our group" and "Choose a group..." or settings.name)
    if not levels:HasFocus() then levels:SetText(("%d-%d"):format(settings.low, settings.high)) end
    if not message:HasFocus() then message:SetText(Group:Message()) end

    for role, line in pairs(roleLines) do
        local short = settings.need[role] - count[role]
        line.count:SetText(("%d of %d"):format(count[role], settings.need[role]))
        if short > 0 then line.count:SetTextColor(1, 0.5, 0.3) else line.count:SetTextColor(0.4, 1, 0.4) end
        if role == Group:Role() then line:LockHighlight() else line:UnlockHighlight() end
    end

    local names = {}
    for i, class in ipairs(Group:MissingClasses(members) or {}) do names[i] = ns.Filter.ClassName(class) end
    missing:SetText(#names > 0 and "No " .. table.concat(names, ", ") .. " yet" or "")

    heading:SetText(("%s who could join: %d"):format(TITLES[Group:Role()], #candidates))
    empty:SetText(#candidates == 0 and "Nobody seen yet. Press Scan to look for them." or "")
    DrawMembers()
    DrawCandidates()
end
