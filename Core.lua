local ADDON_NAME, ns = ...
ns.ADDON_NAME = ADDON_NAME
ns.VERSION = "0.4.0"

_G.BINDING_HEADER_HELLOWHO = "HelloWho"
_G.BINDING_NAME_HELLOWHO_SCAN = "Scan (next query)"

function ns:Print(text)
    DEFAULT_CHAT_FRAME:AddMessage("|cff80c0ffHelloWho|r " .. tostring(text))
end

-- Version-sensitive calls, resolved once.
ns.API = {}
ns.API.Invite = (C_PartyInfo and C_PartyInfo.InviteUnit) or InviteUnit
ns.API.Whisper = (ChatFrameUtil and ChatFrameUtil.SendTell) or ChatFrame_SendTell
    or function(name) ChatFrame_OpenChat("/w " .. name .. " ") end
ns.API.OpenChat = (ChatFrameUtil and ChatFrameUtil.OpenChat) or ChatFrame_OpenChat

ns.eventFrame = CreateFrame("Frame")
ns.eventHandlers = {}

ns.eventFrame:SetScript("OnEvent", function(_, event, ...)
    for _, handler in ipairs(ns.eventHandlers[event] or {}) do handler(...) end
end)

function ns:On(event, fn)
    if not ns.eventHandlers[event] then
        ns.eventHandlers[event] = {}
        ns.eventFrame:RegisterEvent(event)
    end
    table.insert(ns.eventHandlers[event], fn)
end

ns:On("ADDON_LOADED", function(name)
    if name ~= ADDON_NAME then return end
    HelloWhoDB = HelloWhoDB or {}
    HelloWhoDB.probe = nil  -- left behind by the 0.0.1 test version
end)

-- The key binding calls this straight from the key press, because the client
-- only accepts a who query from a real click or key press. With neither
-- window shown it opens the main one; otherwise it scans in the one shown.
function _G.HelloWho_Scan()
    if not ns.Window:IsShown() and not ns.Mini:IsShown() then ns.Window:Show() end
    ns.Scan:Step(ns.Window:Filter())
end

SLASH_HELLOWHO1 = "/hwho"
SLASH_HELLOWHO2 = "/hellowho"
SlashCmdList["HELLOWHO"] = function(msg)
    msg = (msg or ""):match("^%s*(.-)%s*$")
    if msg == "" then
        ns.Window:Toggle()
    elseif msg:lower() == "reset" then
        HelloWhoDB.position, HelloWhoDB.miniPosition = nil, nil
        ns.Window:ResetPosition()
        ns.Mini:ResetPosition()
    elseif msg:lower():match("^note%s") then
        local name = ns.Known.CleanName(msg:sub(6))
        if name then ns.KnownView:OpenDetails(name) else ns:Print("use /hwho note <name>") end
    else
        ns.Window:Show()
        ns.Window:Search(msg)
    end
end
