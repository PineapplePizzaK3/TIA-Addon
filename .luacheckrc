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
}

-- Game globals this addon reads. Only names listed in the README compatibility report
-- (or standard widget API) belong here; luacheck will flag any other global.
read_globals = {
	"C_AddOns",
	"C_ChatInfo",
	"C_GuildInfo",
	"C_RestrictedActions",
	"C_Timer",
	"CreateFrame",
	"DEFAULT_CHAT_FRAME",
	"Enum",
	"GameTooltip",
	"GetBuildInfo",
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
	"IsGuildLeader",
	"IsInGuild",
	"NameUtil",
	"RAID_CLASS_COLORS",
	"UIParent",
	"UISpecialFrames",
	"UnitClass",
	"UnitLevel",
	"UnitNameUnmodified",
	"WOW_PROJECT_CAMELOT",
	"WOW_PROJECT_ID",
	"date",
	"geterrorhandler",
	"issecretvalue",
	"strtrim",
	"time",
}
