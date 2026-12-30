local _, ns = ...

-- A small window for a scan that goes on after the main window is closed:
-- the status, how many are found, and the buttons to go on. It appears when
-- the main window closes mid-scan, hides when that opens again, and keeps
-- the result after the scan until it's closed.

ns.Mini = {}
local Mini = ns.Mini

local WIDTH, HEIGHT = 280, 96

local frame, status, countText, scanButton, stopButton

local function Build()
    frame = CreateFrame("Frame", "HelloWhoMini", UIParent, "BasicFrameTemplateWithInset")
    frame:SetSize(WIDTH, HEIGHT)
    frame:SetMovable(true)
    frame:SetClampedToScreen(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local point, _, relativePoint, x, y = self:GetPoint()
        HelloWhoDB.miniPosition = { point = point, relativePoint = relativePoint, x = x, y = y }
    end)
    frame:Hide()
    Mini:ResetPosition()

    local title = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    title:SetPoint("TOP", 0, -5)
    title:SetText("HelloWho")

    status = ns.Window.Label(frame, "GameFontHighlightSmall", 12, -30, WIDTH - 24)
    status:SetWordWrap(true)
    status:SetHeight(26)
    status:SetJustifyV("TOP")

    local function Button(text, width, onClick)
        local button = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
        button:SetSize(width, 22)
        button:SetText(text)
        button:SetScript("OnClick", onClick)
        return button
    end
    scanButton = Button("Scan", 78, function() ns.Scan:Step(ns.Window:Filter()) end)
    scanButton:SetPoint("BOTTOMLEFT", 10, 10)
    stopButton = Button("Stop", 46, function()
        ns.Scan:Stop()
        frame:Hide()
    end)
    stopButton:SetPoint("LEFT", scanButton, "RIGHT", 4, 0)
    local open = Button("Open", 52, function() ns.Window:Show() end)
    open:SetPoint("BOTTOMRIGHT", -10, 10)
    countText = frame:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    countText:SetPoint("RIGHT", open, "LEFT", -8, 0)

    -- The countdown on the button, five times a second, while shown.
    local since = 0
    frame:SetScript("OnUpdate", function(_, elapsed)
        since = since + elapsed
        if since > 0.2 then
            since = 0
            ns.Window.ShowScanState(scanButton)
        end
    end)
end

function Mini:ResetPosition()
    if not frame then return end
    local p = HelloWhoDB.miniPosition or { point = "TOP", relativePoint = "TOP", x = 0, y = -120 }
    frame:ClearAllPoints()
    frame:SetPoint(p.point, UIParent, p.relativePoint, p.x, p.y)
end

function Mini:IsShown() return frame ~= nil and frame:IsShown() end

function Mini:Show()
    if not frame then Build() end
    frame:Show()
    self:Refresh()
end

function Mini:Hide()
    if frame then frame:Hide() end
end

function Mini:Refresh()
    if not self:IsShown() then return end
    status:SetText(ns.Scan:Status())
    countText:SetText(("%d found"):format(#(ns.Store:Find(ns.Window:Filter()))))
    stopButton:SetShown(ns.Scan:IsActive())
    ns.Window.ShowScanState(scanButton)
end
