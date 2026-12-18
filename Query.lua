local _, ns = ...

-- Sends one who query at a time and hands back its result. Send must be
-- called directly from a click or key press; nothing here sends on its own.
--
-- Measured on 1.15.9: the server answers within about 0.3 seconds, lists at
-- most 50 people, and drops queries sent less than 5 seconds after the last
-- one it answered. It doesn't say so when it drops one, but nobody found does
-- get an (empty) answer, so silence always means dropped.

ns.Query = {}
local Query = ns.Query

Query.LIMIT = 50
Query.COOLDOWN = 5.2
Query.TIMEOUT = 3

local pending, answeredSentAt
local mutedFriendsFrame = false

-- Results have to go through the who list to be readable, and Blizzard's
-- Social window opens itself when that list updates. Mute it for our queries
-- only, and not while the player has it open.
local function TakeOver()
    local f = FriendsFrame
    if f and not f:IsShown() and f:IsEventRegistered("WHO_LIST_UPDATE") then
        f:UnregisterEvent("WHO_LIST_UPDATE")
        mutedFriendsFrame = true
    end
    C_FriendList.SetWhoToUi(true)
end

local function HandBack()
    if mutedFriendsFrame then
        FriendsFrame:RegisterEvent("WHO_LIST_UPDATE")
        mutedFriendsFrame = false
    end
    C_FriendList.SetWhoToUi(WhoFrame ~= nil and WhoFrame:IsVisible() or false)
end

function Query:IsPending() return pending ~= nil end

-- Seconds until the server will accept another query.
function Query:ReadyIn()
    if not answeredSentAt then return 0 end
    return math.max(0, answeredSentAt + self.COOLDOWN - GetTime())
end

-- belongs(info) tells whether a person could be in this query's answer.
-- callback receives the list of people, or nil when the query was dropped.
function Query:Send(text, belongs, callback)
    if pending or self:ReadyIn() > 0 then return false end
    local query = { sentAt = GetTime(), belongs = belongs, callback = callback }
    pending = query
    TakeOver()
    C_FriendList.SendWho(text)
    C_Timer.After(self.TIMEOUT, function()
        if pending ~= query then return end
        pending = nil
        HandBack()
        callback(nil)
    end)
    return true
end

ns:On("WHO_LIST_UPDATE", function()
    local query = pending
    if not query then return end
    local people = {}
    for i = 1, (C_FriendList.GetNumWhoResults()) do
        local info = C_FriendList.GetWhoInfo(i)
        if info then
            -- Someone who doesn't fit: this is the answer to another query,
            -- such as the player's own /who. Keep waiting for ours.
            if not query.belongs(info) then return end
            people[#people + 1] = info
        end
    end
    pending = nil
    answeredSentAt = query.sentAt
    -- Give the muted window its event back on the next frame: registering it
    -- now could still deliver this very update to it.
    C_Timer.After(0, function()
        if not pending then HandBack() end
    end)
    query.callback(people)
end)
