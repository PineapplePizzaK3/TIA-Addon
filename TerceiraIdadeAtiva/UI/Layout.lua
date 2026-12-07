local _, ns = ...

-- UI settings: theme tokens, window size, tab order and visibility, and the blocks of each
-- tab. Edit this file (or export it from the "TIA Guild Hub UI Editor" canvas) and /reload.
-- Every value is checked by UI/LayoutEngine.lua: a missing or invalid value falls back to the
-- built-in default and is reported once in chat at login.
--
-- Colours are { red, green, blue, alpha } from 0 to 1. textColors are "rrggbb" hex strings
-- used inside chat-style colour codes. Fonts must be one of GameFontNormalLarge,
-- GameFontNormal, GameFontHighlight, GameFontHighlightSmall; fontSizes 0 keeps the font's
-- own size. Block columns: "full" (whole width), "left" or "right". Block height: a number,
-- "fill" (down to the bottom of the tab) or "auto" (the block's own height). Block width: a
-- number, or 0 for automatic (the left column width, or up to the right edge).
ns.LayoutSettings = {
	version = 1,
	window = {
		width = 900,
		height = 660,
		showFooter = true,
	},
	-- Squared flat look. style.borderSize: thickness in pixels (1 to 4) of every border; all
	-- frames use the same square corners and a flat backdrop. The black palette lives in `colors`:
	-- backgrounds (background, panel, panelInset, dropdownList), borders (panelBorder), the single
	-- accent used for headings, hover, selection and focus (accent, accentDim), text levels, and
	-- the idle, hover and selected states of buttons and tabs.
	style = {
		borderSize = 1,
	},
	colors = {
		background = { 0.02, 0.02, 0.02, 0.98 },
		panel = { 0.045, 0.045, 0.045, 0.98 },
		panelInset = { 0.01, 0.01, 0.01, 1 },
		panelBorder = { 0.2, 0.2, 0.2, 1 },
		accent = { 0.78, 0.64, 0.28, 1 },
		accentDim = { 0.4, 0.33, 0.15, 1 },
		text = { 0.9, 0.9, 0.9, 1 },
		textMuted = { 0.6, 0.6, 0.6, 1 },
		textDisabled = { 0.38, 0.38, 0.38, 1 },
		tabIdle = { 0.07, 0.07, 0.07, 1 },
		tabHover = { 0.13, 0.13, 0.13, 1 },
		tabSelected = { 0.11, 0.095, 0.05, 1 },
		rowStripe = { 1, 1, 1, 0.03 },
		rowHover = { 0.78, 0.64, 0.28, 0.12 },
		warning = { 1, 0.7, 0.28, 1 },
		dropdownList = { 0.03, 0.03, 0.03, 0.99 },
	},
	status = {
		ok = { 0.35, 0.8, 0.4, 1 },
		warning = { 1, 0.7, 0.28, 1 },
		error = { 0.9, 0.3, 0.28, 1 },
		inactive = { 0.5, 0.5, 0.5, 1 },
		loading = { 0.95, 0.8, 0.35, 1 },
		locked = { 0.4, 0.33, 0.15, 1 },
		empty = { 0.38, 0.38, 0.38, 1 },
	},
	textColors = {
		accent = "c7a347",
		muted = "999999",
		text = "e6e6e6",
		warning = "ffb347",
	},
	fonts = {
		large = "GameFontNormalLarge",
		normal = "GameFontNormal",
		body = "GameFontHighlight",
		small = "GameFontHighlightSmall",
	},
	fontSizes = {
		large = 0,
		normal = 0,
		body = 0,
		small = 0,
	},
	spacing = {
		windowPadding = 18,
		headerHeight = 70,
		logoSize = 60,
		headerGap = 8,
		tabHeight = 26,
		tabGap = 4,
		tabMinWidth = 76,
		tabPadding = 20,
		contentGap = 8,
		contentBottom = 44,
		pageInset = 14,
		headingHeight = 44,
		footerX = 20,
		footerY = 18,
		headerButtonSize = 22,
		headerButtonGap = 4,
		windowButtonInset = 6,
	},
	-- Header: logoText is the placeholder crest. settingsIcon is the texture of the Settings
	-- button in the window header, next to the close button (a gear; the client's own
	-- Interface\WorldMap\GEAR_64GREY). If the client cannot load it, the button falls back to an
	-- atlas and then to a drawn gear (see README).
	header = {
		logoText = "TIA",
		settingsIcon = "Interface\\WorldMap\\GEAR_64GREY",
	},
	-- Dropdown buttons (UI/Dropdown.lua): the list that opens under a button. rowHeight and
	-- padding are pixels, maxRows is how many rows show before the list scrolls, minWidth is the
	-- narrowest the list gets, strata must be above the main window: DIALOG, FULLSCREEN,
	-- FULLSCREEN_DIALOG or TOOLTIP. The list background is colors.dropdownList.
	dropdown = {
		rowHeight = 22,
		maxRows = 10,
		minWidth = 120,
		padding = 3,
		strata = "FULLSCREEN_DIALOG",
	},
	-- Enemy target alert message (Services/TargetAlert.lua, UI/TargetAlertFrame.lua).
	-- anchor: screen point of UIParent the message is attached to (TOPLEFT, TOP, TOPRIGHT, LEFT,
	-- CENTER, RIGHT, BOTTOMLEFT, BOTTOM, BOTTOMRIGHT); x and y move it from there. strata: TOOLTIP,
	-- FULLSCREEN_DIALOG, FULLSCREEN, DIALOG, HIGH or MEDIUM. font: one of the font objects above;
	-- fontSize 0 keeps the font's own size. format: the text, {name} and {level} are replaced
	-- (level shows ?? when the game does not tell). fadeIn / fadeOut are in seconds; how long the
	-- message stays is a setting in the Settings tab.
	alert = {
		anchor = "CENTER",
		x = 0,
		y = 200,
		width = 760,
		height = 70,
		strata = "FULLSCREEN_DIALOG",
		font = "GameFontNormalLarge",
		fontSize = 30,
		textColor = { 1, 0.3, 0.25, 1 },
		showBackground = true,
		background = { 0.12, 0.02, 0.02, 0.85 },
		border = { 0.9, 0.3, 0.28, 1 },
		fadeIn = 0.15,
		fadeOut = 0.8,
		format = "ALERTA: {name} (Nv {level}) est\195\161 te targetando!",
	},
	-- Minimap button (UI/MinimapButton.lua). size: outer diameter in pixels; iconSize: icon diameter
	-- (must fit inside size minus the border on both sides); borderWidth: ring thickness.
	-- defaultAngle: where the button sits until the player drags it (degrees; 0 = right of the
	-- minimap, 90 = above it, 225 = bottom left). radiusOffset: pixels from the minimap edge to the
	-- button centre; fallbackRadius: distance used when the game does not report the minimap size.
	-- icon: texture path (keep it equal to `## IconTexture` in the .toc, which cannot read this
	-- file); iconTrim: share of the icon cropped from each edge to hide its built-in border.
	-- strata and frameLevel decide what the button is drawn above. iconColor tints the icon
	-- (black by default) and iconDesaturate removes its own colours first; the button is square,
	-- and backgroundColor / borderColor are light so a black icon stays visible. The addon list
	-- entry uses the .toc icon, which cannot be tinted. Colours as above.
	minimap = {
		size = 32,
		iconSize = 22,
		borderWidth = 1,
		defaultAngle = 225,
		radiusOffset = 5,
		fallbackRadius = 105,
		strata = "MEDIUM",
		frameLevel = 8,
		icon = "Interface\\Icons\\ACHIEVEMENT_GUILDPERK_MOBILEBANKING",
		iconTrim = 0.08,
		iconColor = { 0, 0, 0, 1 },
		iconDesaturate = true,
		borderColor = { 0.3, 0.3, 0.3, 1 },
		backgroundColor = { 0.85, 0.85, 0.85, 1 },
		highlightColor = { 1, 1, 1, 0.35 },
	},
	tabs = {
		{ key = "overview", label = "Overview", visible = true },
		{ key = "members", label = "Members", visible = true },
		{ key = "professions", label = "Professions", visible = true },
		{ key = "events", label = "Events", visible = true },
		{ key = "lfg", label = "LFG", visible = true },
		{ key = "announcements", label = "Announcements", visible = true },
		{ key = "layer", label = "Layer", visible = true },
		{ key = "recruitment", label = "Recruitment", visible = true },
		{ key = "administration", label = "Administration", visible = true },
	},
	pages = {
		overview = {
			leftWidth = 417,
			columnGap = 8,
			blocks = {
				{ key = "stats", visible = true, column = "full", gap = 10, height = "auto", width = 0 },
				{ key = "announcements", visible = true, column = "left", gap = 10, height = 150, width = 0 },
				{ key = "events", visible = true, column = "right", gap = 10, height = 150, width = 0 },
				{ key = "notice", visible = true, column = "full", gap = 10, height = 60, width = 0 },
			},
		},
		members = {
			leftWidth = 450,
			columnGap = 8,
			blocks = {
				{ key = "filters", visible = true, column = "full", gap = 10, height = "auto", width = 0 },
				{ key = "list", visible = true, column = "left", gap = 8, height = "auto", width = 0 },
				{ key = "details", visible = true, column = "right", gap = 8, height = "fill", width = 0 },
			},
		},
		professions = {
			leftWidth = 450,
			columnGap = 8,
			blocks = {
				{ key = "filters", visible = true, column = "full", gap = 10, height = "auto", width = 0 },
				{ key = "list", visible = true, column = "left", gap = 8, height = "auto", width = 0 },
				{ key = "details", visible = true, column = "right", gap = 8, height = "fill", width = 0 },
			},
		},
		events = {
			leftWidth = 450,
			columnGap = 8,
			blocks = {
				{ key = "list", visible = true, column = "left", gap = 10, height = "auto", width = 0 },
				{ key = "details", visible = true, column = "right", gap = 10, height = "fill", width = 0 },
			},
		},
		lfg = {
			leftWidth = 450,
			columnGap = 8,
			blocks = {
				{ key = "filters", visible = true, column = "full", gap = 10, height = "auto", width = 0 },
				{ key = "list", visible = true, column = "left", gap = 8, height = "auto", width = 0 },
				{ key = "details", visible = true, column = "right", gap = 8, height = "fill", width = 0 },
			},
		},
		announcements = {
			leftWidth = 450,
			columnGap = 8,
			blocks = {
				{ key = "list", visible = true, column = "left", gap = 10, height = "auto", width = 0 },
				{ key = "details", visible = true, column = "right", gap = 10, height = "fill", width = 0 },
			},
		},
		layer = {
			leftWidth = 400,
			columnGap = 8,
			blocks = {
				{ key = "status", visible = true, column = "left", gap = 0, height = 176, width = 0 },
				{ key = "options", visible = true, column = "left", gap = 8, height = "fill", width = 0 },
				{ key = "members", visible = true, column = "right", gap = 0, height = "fill", width = 0 },
			},
		},
		recruitment = {
			leftWidth = 410,
			columnGap = 8,
			blocks = {
				{ key = "session", visible = true, column = "left", gap = 0, height = 164, width = 0 },
				{ key = "message", visible = true, column = "left", gap = 8, height = "fill", width = 0 },
				{ key = "settings", visible = true, column = "right", gap = 0, height = 142, width = 0 },
				{ key = "templates", visible = true, column = "right", gap = 8, height = "fill", width = 0 },
			},
		},
		administration = {
			leftWidth = 410,
			columnGap = 8,
			blocks = {
				{ key = "sync", visible = true, column = "left", gap = 0, height = 190, width = 0 },
				{ key = "officerRank", visible = true, column = "left", gap = 8, height = "fill", width = 0 },
				{ key = "peers", visible = true, column = "right", gap = 0, height = 168, width = 0 },
				{ key = "tools", visible = true, column = "right", gap = 8, height = "fill", width = 0 },
			},
		},
		settings = {
			leftWidth = 417,
			columnGap = 8,
			blocks = {
				{ key = "alert", visible = true, column = "left", gap = 0, height = "fill", width = 0 },
				{ key = "minimap", visible = true, column = "right", gap = 0, height = 214, width = 0 },
			},
		},
	},
}
