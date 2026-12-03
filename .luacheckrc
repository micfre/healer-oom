-- Luacheck configuration for the addon code in dist/HealerOOM. The addon
-- runs inside the game client, and the client provides the services below
-- as global variables. A global that this list does not name is an
-- accident: luacheck reports it and the build fails. When new addon code
-- uses a further game service, add its name to the list on purpose.
std = "lua51"

globals = {
    -- The addon namespace and its account-wide saved table.
    "HealerOOM",
    "HealerOOMDB",
    -- The slash-command registration of the client: one key, OOM, with
    -- the two names /oom and /healeroom. The Commands register both under
    -- the one handler.
    "SlashCmdList",
    "SLASH_OOM1",
    "SLASH_OOM2",
    -- Game services that the addon reads.
    "CreateFrame",
    "C_Timer",
    "GetTime",
    "UnitGroupRolesAssigned",
    "IsInGroup",
    "IsInRaid",
    "GetNumGroupMembers",
    "IsInInstance",
    "C_PvP",
    "GetChannelName",
    "UnitIsDeadOrGhost",
    "C_ChatInfo",
    "C_RestrictedActions",
    "Enum",
    "UnitPower",
    "UnitPowerMax",
    "UnitPowerPercent",
    "C_CurveUtil",
    "UIParent",
    "issecretvalue",
    "InCombatLockdown",
    "GetGameMessageInfo",
    "ERR_OUT_OF_MANA",
    "LE_GAME_ERR_OUT_OF_MANA",
    "UnitCastingInfo",
    "UnitIsPlayer",
    "UnitName",
    -- The options page: the settings API, the parent of its canvas, the
    -- fonts of its rows, and the version of the manifest.
    "Settings",
    "GameFontNormal",
    "GameFontHighlight",
    "GetAddOnMetadata",
    -- The chat frame that shows the printed lines of the commands.
    "DEFAULT_CHAT_FRAME",
}
