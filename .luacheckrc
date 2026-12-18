-- luacheck configuration for HelloWho (World of Warcraft Classic Era addon).
-- WoW runs on Lua 5.1. From the addon root, run:  luacheck .
std = "lua51"
max_line_length = false
unused_args = false
ignore = { "432/self" }  -- inner callbacks take their own `self`
exclude_files = { "Tests/" }
globals = { "HelloWhoDB", "SlashCmdList", "SLASH_HELLOWHO1", "SLASH_HELLOWHO2", "_G" }
read_globals = {
    "CreateFrame", "UIParent", "UISpecialFrames", "DEFAULT_CHAT_FRAME", "MenuUtil",
    "GameTooltip", "GameTooltip_Hide",
    "FauxScrollFrame_Update", "FauxScrollFrame_GetOffset", "FauxScrollFrame_OnVerticalScroll",
    "FriendsFrame", "WhoFrame", "C_FriendList", "C_Timer", "GetTime",
    "C_PartyInfo", "InviteUnit", "ChatFrameUtil", "ChatFrame_SendTell", "ChatFrame_OpenChat",
    "C_CreatureInfo", "LOCALIZED_CLASS_NAMES_MALE", "RAID_CLASS_COLORS",
    "UnitFactionGroup", "Ambiguate", "UnitName", "UnitClass", "UnitLevel",
    "GetNumGroupMembers", "IsInRaid", "GetRealZoneText", "time",
    "UnitRace", "IsInInstance", "date", "UNKNOWNOBJECT", "HelloWhoWindow",
    "GetNormalizedRealmName", "GetRealmName", "GetAutoCompleteRealms",
    "ERR_INVITE_PLAYER_S", "ERR_DECLINE_GROUP_S", "ERR_ALREADY_IN_GROUP_S",
}
