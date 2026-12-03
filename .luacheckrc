std = "lua51"
max_line_length = false
-- Widget script handlers have fixed signatures; unused self/arguments are normal.
self = false
unused_args = false

-- Globals this addon writes.
globals = {
	"SLASH_TERCEIRAIDADEATIVA1",
	"SLASH_TERCEIRAIDADEATIVA2",
	"SlashCmdList",
	"TerceiraIdadeAtivaDB",
	"TerceiraIdadeAtiva_OnCompartmentClick",
	"TerceiraIdadeAtiva_OnCompartmentEnter",
	"TerceiraIdadeAtiva_OnCompartmentLeave",
}

-- Game globals this addon reads. Only names listed in the README compatibility report
-- (or standard widget API) belong here; luacheck will flag any other global.
read_globals = {
	"AddonCompartmentFrame",
	"C_AddOns",
	"C_ChatInfo",
	"C_GuildInfo",
	"C_PvP",
	"C_RestrictedActions",
	"C_Timer",
	"CreateFrame",
	"DEFAULT_CHAT_FRAME",
	"Enum",
	"GameTooltip",
	"GetBuildInfo",
	"GetCursorPosition",
	"GetChannelList",
	"GetChannelName",
	"GetGuildRosterInfo",
	"GetServerTime",
	"GuildControlGetNumRanks",
	"GuildControlGetRankName",
	"GetGuildInfo",
	"GetNumGuildMembers",
	"GetTime",
	"InCombatLockdown",
	"Minimap",
	"IsGuildLeader",
	"IsInGuild",
	"NameUtil",
	"PlaySound",
	"RAID_CLASS_COLORS",
	"SOUNDKIT",
	"UIParent",
	"UISpecialFrames",
	"UnitCanAttack",
	"UnitClass",
	"UnitExists",
	"UnitGUID",
	"UnitIsDeadOrGhost",
	"UnitIsEnemy",
	"UnitIsFriend",
	"UnitIsPVPSanctuary",
	"UnitIsPlayer",
	"UnitIsUnit",
	"UnitLevel",
	"UnitName",
	"UnitNameUnmodified",
	"WOW_PROJECT_CAMELOT",
	"WOW_PROJECT_ID",
	"date",
	"geterrorhandler",
	"issecretvalue",
	"strtrim",
	"time",
}
