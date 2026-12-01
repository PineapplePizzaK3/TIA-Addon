local _, ns = ...

ns.Config = {
	ADDON_TITLE = "Terceira Idade Ativa",
	DISPLAY_NAME = "Terceira Idade Ativa \226\128\148 Guild Hub",
	GUILD_NAME = "Terceira Idade Ativa",
	CHAT_PREFIX = "|cffd4af37TIA|r",

	-- Interface number this build was written against (WoW Forever 1.60.1).
	EXPECTED_INTERFACE = 16001,

	-- Bump when the SavedVariables layout changes and add a step in Database/Migrations.lua.
	SCHEMA_VERSION = 1,

	-- Addon-message prefix (max 16 characters). Only the /tia ping diagnostic uses it in Phase 1.
	COMM_PREFIX = "TIAGH",
	COMM_PROTOCOL_VERSION = 1,
	PING_COOLDOWN_SECONDS = 10,

	MAIN_WINDOW_NAME = "TerceiraIdadeAtivaMainWindow",
	WINDOW_WIDTH = 900,
	WINDOW_HEIGHT = 600,

	TABS = {
		{ key = "overview", label = "Overview", phase = 2 },
		{ key = "members", label = "Members", phase = 3 },
		{ key = "professions", label = "Professions", phase = 3 },
		{ key = "events", label = "Events", phase = 5 },
		{ key = "announcements", label = "Announcements", phase = 5 },
		{ key = "recruitment", label = "Recruitment", phase = 6 },
		{ key = "administration", label = "Administration", phase = 7 },
	},
}
