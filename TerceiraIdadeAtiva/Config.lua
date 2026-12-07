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

	-- Enemy target alert (Services/TargetAlert.lua). Limits apply to the saved settings.
	ALERT = {
		COOLDOWN_LIMITS = { 1, 60 },
		DURATION_LIMITS = { 1, 15 },
		POLL_SECONDS = 0.5,
		-- At most one alert sound per second, however many enemies start targeting you.
		SOUND_GAP_SECONDS = 1,
		FRAME_NAME = "TerceiraIdadeAtivaAlertFrame",
	},

	-- Minimap button (Services/MinimapIcon.lua, UI/MinimapButton.lua). Size, colours and default
	-- position are tokens in UI/Layout.lua.
	MINIMAP = {
		BUTTON_NAME = "TerceiraIdadeAtivaMinimapButton",
		-- Tab opened by right-clicking the button or the compartment entry.
		RIGHT_CLICK_TAB = "settings",
	},

	-- Every tab the addon has. Order, labels and visibility on screen come from UI/Layout.lua.
	-- `officerOnly` tabs show a locked message to members; it controls UI access only.
	TABS = {
		{
			key = "overview",
			label = "Overview",
			phase = 2,
			description = "Guild summary, latest announcements and upcoming events.",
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
			key = "lfg",
			label = "LFG",
			description = "Looking for group: guild members' group posts, interest and invites.",
		},
		{
			key = "announcements",
			label = "Announcements",
			phase = 5,
			description = "News from the guild officers.",
		},
		{
			key = "layer",
			label = "Layer",
			description = "Your layer read from creature GUIDs, other members' layers and an invite request.",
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

	-- Settings is not a tab: it is a page opened by the gear button in the window header (and by
	-- /tia settings, the minimap right-click and the addon compartment). Its blocks are the
	-- `pages.settings` tokens in UI/Layout.lua.
	SETTINGS_PAGE = {
		key = "settings",
		label = "Settings",
		description = "Personal settings for this computer: the enemy target alert and the minimap button.",
	},

	-- Header Settings button icon candidates after the Layout.lua header.settingsIcon file
	-- texture: an atlas used by Blizzard_LFGVanilla_ParentFrame.xml on the Forever branch.
	SETTINGS_ICON_ATLAS = "OptionsIcon-Brown",

	-- LFG posts (Services/LFG.lua). RECORD_VERSION is the format of the synced post and interest
	-- records: a client rejects records with a higher version (and says so) instead of guessing.
	LFG = {
		RECORD_VERSION = 1,
		DEFAULT_DURATION_MINUTES = 30,
		DURATIONS = { 15, 30, 45, 60, 90, 120, 180, 240 },
		MAX_DURATION_MINUTES = 240,
		LEVEL_CAP = 60,
		MAX_SLOTS = 39,
		NOTE_LENGTH = 80,
		-- Open posts one character may have at a time (also enforced for received posts).
		MAX_OPEN_PER_OWNER = 3,
		CREATE_COOLDOWN_SECONDS = 20,
		INTEREST_COOLDOWN_SECONDS = 3,
		PRUNE_SECONDS = 60,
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
