local _, ns = ...

ns.Config = {
	ADDON_TITLE = "Terceira Idade Ativa",
	DISPLAY_NAME = "Terceira Idade Ativa \226\128\148 Guild Hub",
	GUILD_NAME = "Terceira Idade Ativa",
	CHAT_PREFIX = "|cffd4af37TIA|r",

	-- Interface number this build was written against (WoW Forever 1.60.1).
	EXPECTED_INTERFACE = 16001,

	-- Bump when the SavedVariables layout changes and add a step in Database/Migrations.lua.
	SCHEMA_VERSION = 2,

	-- Addon-message prefix (max 16 characters). Only the /tia ping diagnostic uses it so far.
	COMM_PREFIX = "TIAGH",
	COMM_PROTOCOL_VERSION = 1,
	PING_COOLDOWN_SECONDS = 10,

	MAIN_WINDOW_NAME = "TerceiraIdadeAtivaMainWindow",
	WINDOW_WIDTH = 900,
	WINDOW_HEIGHT = 660,

	-- Tab order is the navigation order. `phase` is the roadmap phase that fills the tab in.
	-- `officerOnly` tabs show a locked message to members; it controls UI access only.
	TABS = {
		{
			key = "overview",
			label = "Overview",
			phase = 2,
			description = "Guild summary, latest announcements, upcoming events and quick links.",
		},
		{
			key = "members",
			label = "Members",
			phase = 3,
			description = "Guild roster from the game, plus member-entered extras.",
		},
		{
			key = "professions",
			label = "Professions",
			phase = 3,
			description = "Who can craft what, entered by members and moderated by officers.",
		},
		{
			key = "events",
			label = "Events",
			phase = 5,
			description = "Guild events with sign-ups.",
		},
		{
			key = "announcements",
			label = "Announcements",
			phase = 5,
			description = "News from the guild officers.",
		},
		{
			key = "recruitment",
			label = "Recruitment",
			phase = 6,
			officerOnly = true,
			description = "Recruitment message templates and posting helper.",
		},
		{
			key = "administration",
			label = "Administration",
			phase = 7,
			officerOnly = true,
			description = "Control centre for officers.",
		},
	},

	PROFESSIONS = {
		"Alchemy",
		"Blacksmithing",
		"Enchanting",
		"Engineering",
		"Herbalism",
		"Leatherworking",
		"Mining",
		"Skinning",
		"Tailoring",
	},
}
