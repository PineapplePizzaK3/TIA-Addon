local _, ns = ...

-- Reads UI/Layout.lua (ns.LayoutSettings) and merges it over the built-in defaults below.
-- Anything missing or invalid keeps its default, so a broken settings file can never break
-- the window; the problems are listed once in chat at login. The defaults are identical to
-- the shipped Layout.lua (a test checks this), so the shipped file changes nothing.
local Config = ns.Config

local Layout = {}
ns.Layout = Layout

local FONT_OBJECTS = { "GameFontNormalLarge", "GameFontNormal", "GameFontHighlight", "GameFontHighlightSmall" }
local COLUMNS = { "full", "left", "right" }
local ANCHORS = { "TOPLEFT", "TOP", "TOPRIGHT", "LEFT", "CENTER", "RIGHT", "BOTTOMLEFT", "BOTTOM", "BOTTOMRIGHT" }
local STRATA = { "MEDIUM", "HIGH", "DIALOG", "FULLSCREEN", "FULLSCREEN_DIALOG", "TOOLTIP" }
-- The main window is HIGH, so a dropdown list must sit above it.
local DROPDOWN_STRATA = { "DIALOG", "FULLSCREEN", "FULLSCREEN_DIALOG", "TOOLTIP" }
-- Height used for a "fill" block that cannot reach the bottom (something is placed below it).
local FILL_FALLBACK_HEIGHT = 120

local function rgba(r, g, b, a)
	return { r, g, b, a }
end

local function panels(leftWidth, blocks)
	return { leftWidth = leftWidth, columnGap = 8, blocks = blocks }
end

local function block(key, column, gap, height, width)
	return { key = key, visible = true, column = column, gap = gap, height = height, width = width }
end

Layout.DEFAULTS = {
	version = 1,
	window = { width = 900, height = 660, showFooter = true },
	colors = {
		background = rgba(0.06, 0.05, 0.04, 0.96),
		panel = rgba(0.11, 0.09, 0.07, 0.95),
		panelInset = rgba(0.08, 0.065, 0.05, 0.95),
		panelBorder = rgba(0.45, 0.36, 0.2, 1),
		gold = rgba(0.83, 0.69, 0.22, 1),
		goldDim = rgba(0.55, 0.45, 0.18, 1),
		text = rgba(0.92, 0.88, 0.78, 1),
		textMuted = rgba(0.62, 0.58, 0.5, 1),
		textDisabled = rgba(0.45, 0.42, 0.36, 1),
		tabIdle = rgba(0.13, 0.1, 0.08, 1),
		tabHover = rgba(0.2, 0.16, 0.1, 1),
		tabSelected = rgba(0.3, 0.22, 0.1, 1),
		rowStripe = rgba(1, 1, 1, 0.04),
		rowHover = rgba(0.83, 0.69, 0.22, 0.14),
		warning = rgba(1, 0.7, 0.28, 1),
		dropdownList = rgba(0.07, 0.058, 0.045, 0.98),
	},
	status = {
		ok = rgba(0.35, 0.8, 0.4, 1),
		warning = rgba(1, 0.7, 0.28, 1),
		error = rgba(0.9, 0.3, 0.28, 1),
		inactive = rgba(0.5, 0.48, 0.44, 1),
		loading = rgba(0.95, 0.8, 0.35, 1),
		locked = rgba(0.55, 0.45, 0.18, 1),
		empty = rgba(0.45, 0.42, 0.36, 1),
	},
	textColors = { gold = "d4af37", muted = "9e9480", text = "ebe0c7", warning = "ffb347" },
	fonts = {
		large = "GameFontNormalLarge",
		normal = "GameFontNormal",
		body = "GameFontHighlight",
		small = "GameFontHighlightSmall",
	},
	fontSizes = { large = 0, normal = 0, body = 0, small = 0 },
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
	},
	header = { logoText = "TIA" },
	dropdown = { rowHeight = 22, maxRows = 10, minWidth = 120, padding = 3, strata = "FULLSCREEN_DIALOG" },
	alert = {
		anchor = "CENTER",
		x = 0,
		y = 200,
		width = 760,
		height = 70,
		strata = "FULLSCREEN_DIALOG",
		font = "GameFontNormalLarge",
		fontSize = 30,
		textColor = rgba(1, 0.3, 0.25, 1),
		showBackground = true,
		background = rgba(0.12, 0.02, 0.02, 0.85),
		border = rgba(0.9, 0.3, 0.28, 1),
		fadeIn = 0.15,
		fadeOut = 0.8,
		format = "ALERTA: {name} (Nv {level}) est\195\161 te targetando!",
	},
	minimap = {
		size = 32,
		iconSize = 22,
		borderWidth = 2,
		defaultAngle = 225,
		radiusOffset = 5,
		fallbackRadius = 105,
		strata = "MEDIUM",
		frameLevel = 8,
		icon = "Interface\\Icons\\ACHIEVEMENT_GUILDPERK_MOBILEBANKING",
		iconTrim = 0.08,
		borderColor = rgba(0.55, 0.45, 0.18, 1),
		backgroundColor = rgba(0.06, 0.05, 0.04, 1),
		highlightColor = rgba(1, 1, 1, 0.25),
	},
	tabs = {
		{ key = "overview", label = "Overview", visible = true },
		{ key = "members", label = "Members", visible = true },
		{ key = "professions", label = "Professions", visible = true },
		{ key = "events", label = "Events", visible = true },
		{ key = "announcements", label = "Announcements", visible = true },
		{ key = "recruitment", label = "Recruitment", visible = true },
		{ key = "administration", label = "Administration", visible = true },
		{ key = "settings", label = "Settings", visible = true },
	},
	pages = {
		overview = panels(417, {
			block("stats", "full", 10),
			block("announcements", "left", 10, 150),
			block("events", "right", 10, 150, 417),
			block("links", "full", 10, 96),
		}),
		members = panels(450, {
			block("filters", "full", 10),
			block("list", "left", 8),
			block("details", "right", 8, "fill"),
		}),
		professions = panels(450, {
			block("filters", "full", 10),
			block("list", "left", 8),
			block("details", "right", 8, "fill"),
		}),
		events = panels(450, {
			block("list", "left", 10),
			block("details", "right", 10, "fill"),
		}),
		announcements = panels(450, {
			block("list", "left", 10),
			block("details", "right", 10, "fill"),
		}),
		recruitment = panels(410, {
			block("session", "left", 0, 164),
			block("message", "left", 8, "fill"),
			block("settings", "right", 0, 142),
			block("templates", "right", 8, "fill"),
		}),
		administration = panels(410, {
			block("sync", "left", 0, 190),
			block("officerRank", "left", 8, "fill"),
			block("peers", "right", 0, 168),
			block("tools", "right", 8, "fill"),
		}),
		settings = panels(417, {
			block("alert", "left", 0, "fill"),
			block("minimap", "right", 0, 214),
		}),
	},
}

-- Allowed ranges for numbers: { min, max }.
local SPACING_LIMITS = {
	windowPadding = { 4, 60 },
	headerHeight = { 40, 140 },
	logoSize = { 0, 120 },
	headerGap = { 0, 40 },
	tabHeight = { 18, 48 },
	tabGap = { 0, 30 },
	tabMinWidth = { 40, 200 },
	tabPadding = { 0, 80 },
	contentGap = { 0, 40 },
	contentBottom = { 20, 120 },
	pageInset = { 0, 40 },
	headingHeight = { 30, 90 },
	footerX = { 0, 80 },
	footerY = { 0, 80 },
}
local ALERT_LIMITS = {
	x = { -2000, 2000 },
	y = { -1200, 1200 },
	width = { 100, 1600 },
	height = { 20, 300 },
	fontSize = { 6, 72 },
	fadeIn = { 0, 5 },
	fadeOut = { 0, 5 },
}
local MINIMAP_LIMITS = {
	size = { 16, 64 },
	borderWidth = { 0, 8 },
	defaultAngle = { 0, 360 },
	radiusOffset = { -30, 60 },
	fallbackRadius = { 40, 250 },
	frameLevel = { 1, 50 },
	iconTrim = { 0, 0.3 },
}
local DROPDOWN_LIMITS = {
	rowHeight = { 16, 40 },
	maxRows = { 3, 20 },
	minWidth = { 60, 400 },
	padding = { 0, 10 },
}
local WINDOW_LIMITS = { width = { 700, 1600 }, height = { 500, 1100 } }

local problems = {}

local function problem(path)
	problems[#problems + 1] = path
end

local function oneOf(list, value)
	for _, item in ipairs(list) do
		if item == value then
			return true
		end
	end
	return false
end

local function number(value, limits, path, fallback)
	if value == nil then
		return fallback
	end
	if type(value) ~= "number" or value ~= value or value < limits[1] or value > limits[2] then
		problem(path)
		return fallback
	end
	return value
end

local function color(value, path, fallback)
	if value == nil then
		return fallback
	end
	if type(value) ~= "table" or (#value ~= 3 and #value ~= 4) then
		problem(path)
		return fallback
	end
	local out = {}
	for index = 1, 4 do
		local channel = value[index]
		if index == 4 and channel == nil then
			channel = 1
		end
		if type(channel) ~= "number" or channel < 0 or channel > 1 then
			problem(path)
			return fallback
		end
		out[index] = channel
	end
	return out
end

local function hex(value, path, fallback)
	if value == nil then
		return fallback
	end
	if type(value) ~= "string" or not value:match("^%x%x%x%x%x%x$") then
		problem(path)
		return fallback
	end
	return value:lower()
end

local function text(value, path, fallback, maxLength)
	if value == nil then
		return fallback
	end
	if type(value) ~= "string" or #value > maxLength or value:find("|", 1, true) then
		problem(path)
		return fallback
	end
	return value
end

local function boolean(value, path, fallback)
	if value == nil then
		return fallback
	end
	if type(value) ~= "boolean" then
		problem(path)
		return fallback
	end
	return value
end

local function section(settings, name)
	local value = settings[name]
	if value == nil then
		return {}
	end
	if type(value) ~= "table" then
		problem(name)
		return {}
	end
	return value
end

local function mergeColors(defaults, given, name)
	local out = {}
	for key, fallback in pairs(defaults) do
		out[key] = color(given[key], name .. "." .. key, fallback)
	end
	return out
end

local function mergeTabs(given)
	local known, out, seen = {}, {}, {}
	for _, info in ipairs(Layout.DEFAULTS.tabs) do
		known[info.key] = info
	end
	if type(given) == "table" then
		for index, info in ipairs(given) do
			local path = "tabs[" .. index .. "]"
			if type(info) ~= "table" or not known[info.key] or seen[info.key] then
				problem(path)
			else
				seen[info.key] = true
				out[#out + 1] = {
					key = info.key,
					label = text(info.label, path .. ".label", known[info.key].label, 24),
					visible = boolean(info.visible, path .. ".visible", true),
				}
			end
		end
	elseif given ~= nil then
		problem("tabs")
	end
	for _, info in ipairs(Layout.DEFAULTS.tabs) do
		if not seen[info.key] then
			out[#out + 1] = { key = info.key, label = info.label, visible = true }
		end
	end
	local anyVisible = false
	for _, info in ipairs(out) do
		anyVisible = anyVisible or info.visible
	end
	if not anyVisible then
		problem("tabs (no visible tab)")
		out[1].visible = true
	end
	return out
end

-- height: a number, "fill" or "auto" (the block's own height); width: a number or 0 (automatic).
-- A field left out keeps the default.
local function mergeBlock(defaultBlock, given, path)
	local height = given.height
	if height == nil then
		height = defaultBlock.height
	elseif height == "auto" then
		height = nil
	elseif height ~= "fill" then
		height = number(height, { 10, 1000 }, path .. ".height", defaultBlock.height)
	end
	local width = given.width
	if width == nil then
		width = defaultBlock.width
	elseif width == 0 then
		width = nil
	else
		width = number(width, { 40, 1500 }, path .. ".width", defaultBlock.width)
	end
	local column = given.column
	if column ~= nil and not oneOf(COLUMNS, column) then
		problem(path .. ".column")
		column = nil
	end
	return {
		key = defaultBlock.key,
		visible = boolean(given.visible, path .. ".visible", true),
		column = column or defaultBlock.column,
		gap = number(given.gap, { 0, 80 }, path .. ".gap", defaultBlock.gap),
		height = height,
		width = width,
	}
end

local function mergePage(key, defaults, given)
	local path = "pages." .. key
	if given == nil then
		given = {}
	elseif type(given) ~= "table" then
		problem(path)
		given = {}
	end
	local page = {
		leftWidth = number(given.leftWidth, { 100, 1200 }, path .. ".leftWidth", defaults.leftWidth),
		columnGap = number(given.columnGap, { 0, 60 }, path .. ".columnGap", defaults.columnGap),
		blocks = {},
	}
	local known, seen = {}, {}
	for _, info in ipairs(defaults.blocks) do
		known[info.key] = info
	end
	if type(given.blocks) == "table" then
		for index, info in ipairs(given.blocks) do
			local blockPath = path .. ".blocks[" .. index .. "]"
			if type(info) ~= "table" or not known[info.key] or seen[info.key] then
				problem(blockPath)
			else
				seen[info.key] = true
				page.blocks[#page.blocks + 1] = mergeBlock(known[info.key], info, blockPath)
			end
		end
	elseif given.blocks ~= nil then
		problem(path .. ".blocks")
	end
	for _, info in ipairs(defaults.blocks) do
		if not seen[info.key] then
			page.blocks[#page.blocks + 1] = mergeBlock(info, info, path)
		end
	end
	return page
end

local function choice(list, value, path, fallback)
	if value == nil then
		return fallback
	end
	if not oneOf(list, value) then
		problem(path)
		return fallback
	end
	return value
end

local function mergeAlert(defaults, given)
	local out = {}
	out.anchor = choice(ANCHORS, given.anchor, "alert.anchor", defaults.anchor)
	out.strata = choice(STRATA, given.strata, "alert.strata", defaults.strata)
	out.font = choice(FONT_OBJECTS, given.font, "alert.font", defaults.font)
	for _, key in ipairs({ "x", "y", "width", "height", "fadeIn", "fadeOut" }) do
		out[key] = number(given[key], ALERT_LIMITS[key], "alert." .. key, defaults[key])
	end
	if given.fontSize == 0 then
		out.fontSize = 0
	else
		out.fontSize = number(given.fontSize, ALERT_LIMITS.fontSize, "alert.fontSize", defaults.fontSize)
	end
	out.textColor = color(given.textColor, "alert.textColor", defaults.textColor)
	out.background = color(given.background, "alert.background", defaults.background)
	out.border = color(given.border, "alert.border", defaults.border)
	out.showBackground = boolean(given.showBackground, "alert.showBackground", defaults.showBackground)
	out.format = text(given.format, "alert.format", defaults.format, 120)
	if not out.format:match("%S") then
		problem("alert.format")
		out.format = defaults.format
	end
	return out
end

-- Minimap button (UI/MinimapButton.lua). Sizes are in pixels; angles in degrees (0 = right of the
-- minimap, 90 = above it). `iconSize` must fit inside `size` minus the border on both sides.
local function mergeMinimap(defaults, given)
	local out = {}
	for key, limits in pairs(MINIMAP_LIMITS) do
		out[key] = number(given[key], limits, "minimap." .. key, defaults[key])
	end
	out.strata = choice(STRATA, given.strata, "minimap.strata", defaults.strata)
	out.icon = text(given.icon, "minimap.icon", defaults.icon, 200)
	if not out.icon:match("%S") then
		problem("minimap.icon")
		out.icon = defaults.icon
	end
	local room = out.size - 2 * out.borderWidth
	out.iconSize = number(given.iconSize, { 8, 60 }, "minimap.iconSize", defaults.iconSize)
	if out.iconSize > room then
		if given.iconSize ~= nil then
			problem("minimap.iconSize")
		end
		out.iconSize = math.max(8, room)
	end
	for _, key in ipairs({ "borderColor", "backgroundColor", "highlightColor" }) do
		out[key] = color(given[key], "minimap." .. key, defaults[key])
	end
	return out
end

local function mergeDropdown(defaults, given)
	local out = {}
	for key, limits in pairs(DROPDOWN_LIMITS) do
		out[key] = number(given[key], limits, "dropdown." .. key, defaults[key])
		if type(out[key]) == "number" and out[key] % 1 ~= 0 then
			problem("dropdown." .. key)
			out[key] = defaults[key]
		end
	end
	out.strata = choice(DROPDOWN_STRATA, given.strata, "dropdown.strata", defaults.strata)
	return out
end

-- Builds the effective settings from a settings table (normally ns.LayoutSettings).
-- Returns the settings and the list of invalid paths.
function Layout.Resolve(settings)
	problems = {}
	local defaults = Layout.DEFAULTS
	if type(settings) ~= "table" then
		if settings ~= nil then
			problem("LayoutSettings")
		end
		settings = {}
	end
	local out = {}

	local window = section(settings, "window")
	out.window = {
		width = number(window.width, WINDOW_LIMITS.width, "window.width", defaults.window.width),
		height = number(window.height, WINDOW_LIMITS.height, "window.height", defaults.window.height),
		showFooter = boolean(window.showFooter, "window.showFooter", defaults.window.showFooter),
	}
	out.colors = mergeColors(defaults.colors, section(settings, "colors"), "colors")
	out.status = mergeColors(defaults.status, section(settings, "status"), "status")

	out.textColors = {}
	local textColors = section(settings, "textColors")
	for key, fallback in pairs(defaults.textColors) do
		out.textColors[key] = hex(textColors[key], "textColors." .. key, fallback)
	end

	out.fonts, out.fontSizes = {}, {}
	local fonts, sizes = section(settings, "fonts"), section(settings, "fontSizes")
	for key, fallback in pairs(defaults.fonts) do
		local font = fonts[key]
		if font ~= nil and not oneOf(FONT_OBJECTS, font) then
			problem("fonts." .. key)
			font = nil
		end
		out.fonts[key] = font or fallback
		local size = sizes[key]
		if size ~= 0 then
			size = number(size, { 6, 32 }, "fontSizes." .. key, 0)
		end
		out.fontSizes[key] = size or 0
	end

	out.spacing = {}
	local spacing = section(settings, "spacing")
	for key, fallback in pairs(defaults.spacing) do
		out.spacing[key] = number(spacing[key], SPACING_LIMITS[key], "spacing." .. key, fallback)
	end

	local header = section(settings, "header")
	out.header = { logoText = text(header.logoText, "header.logoText", defaults.header.logoText, 6) }

	out.dropdown = mergeDropdown(defaults.dropdown, section(settings, "dropdown"))

	out.alert = mergeAlert(defaults.alert, section(settings, "alert"))
	out.minimap = mergeMinimap(defaults.minimap, section(settings, "minimap"))

	out.tabs = mergeTabs(settings.tabs)

	out.pages = {}
	local pages = section(settings, "pages")
	for key, page in pairs(defaults.pages) do
		out.pages[key] = mergePage(key, page, pages[key])
	end
	return out, problems
end

Layout.settings, Layout.problems = Layout.Resolve(ns.LayoutSettings)

-- Tabs to show, in order: the Config.TABS entry (description, officerOnly) with the label
-- from the settings. Hidden tabs are left out.
function Layout.Tabs()
	local info = {}
	for _, tab in ipairs(Config.TABS) do
		info[tab.key] = tab
	end
	local out = {}
	for _, tab in ipairs(Layout.settings.tabs) do
		local base = info[tab.key]
		if base and tab.visible then
			out[#out + 1] = {
				key = tab.key,
				label = tab.label,
				description = base.description,
				officerOnly = base.officerOnly,
				phase = base.phase,
			}
		end
	end
	return out
end

function Layout.Page(key)
	return Layout.settings.pages[key]
end

-- Pure placement plan for a tab's blocks. Coordinates are offsets from the container's top
-- left; width nil means "to the right edge", height nil means "to the bottom edge".
-- `heights` gives the own height of blocks that have no height setting.
-- Rules: "full" blocks span the width. Consecutive left/right blocks form a band: each column
-- stacks downwards from the band's top; a column alone in its band takes the whole width.
-- "fill" reaches the bottom only for the last block of a column in the last band.
function Layout.Plan(page, heights, startY)
	local rows, current = {}, nil
	for _, info in ipairs(page.blocks) do
		if info.visible then
			if info.column == "full" then
				current = nil
				rows[#rows + 1] = { full = info }
			else
				if not current then
					current = { left = {}, right = {}, gap = info.gap }
					rows[#rows + 1] = current
				end
				table.insert(current[info.column], info)
			end
		end
	end

	local function ownHeight(info)
		local value = heights and heights[info.key]
		return (type(value) == "number" and value > 0) and value or FILL_FALLBACK_HEIGHT
	end

	local plan = {}
	local y = startY or 0
	for rowIndex, row in ipairs(rows) do
		local last = rowIndex == #rows
		if row.full then
			local info = row.full
			y = y + info.gap
			local height = info.height
			if height == "fill" then
				height = not last and FILL_FALLBACK_HEIGHT or nil
			elseif height == nil then
				height = ownHeight(info)
			end
			plan[#plan + 1] = { key = info.key, x = 0, y = y, width = info.width, height = height }
			y = y + (height or 0)
		else
			local top = y + row.gap
			local bottom = top
			local hasLeft, hasRight = #row.left > 0, #row.right > 0
			for _, side in ipairs({ "left", "right" }) do
				local stack = row[side]
				local x = (side == "right" and hasLeft) and (page.leftWidth + page.columnGap) or 0
				local cursor = top
				for index, info in ipairs(stack) do
					if index > 1 then
						cursor = cursor + info.gap
					end
					local width = info.width
					if side == "left" and width == nil and hasRight then
						width = page.leftWidth
					end
					local height = info.height
					if height == "fill" then
						height = not (last and index == #stack) and FILL_FALLBACK_HEIGHT or nil
					elseif height == nil then
						height = ownHeight(info)
					end
					plan[#plan + 1] = { key = info.key, x = x, y = cursor, width = width, height = height }
					cursor = cursor + (height or 0)
				end
				bottom = math.max(bottom, cursor)
			end
			y = bottom
		end
	end
	return plan
end

-- Places the frames of a tab's blocks (frames[key]) inside `container`, starting `startY`
-- below its top. Blocks switched off in the settings are hidden.
function Layout.Arrange(container, pageKey, frames, startY)
	local page = Layout.Page(pageKey)
	if not page then
		return
	end
	local heights = {}
	for _, info in ipairs(page.blocks) do
		local frame = frames[info.key]
		if frame then
			heights[info.key] = frame:GetHeight()
			if not info.visible then
				frame:Hide()
			end
		end
	end
	for _, spot in ipairs(Layout.Plan(page, heights, startY)) do
		local frame = frames[spot.key]
		if frame then
			frame:ClearAllPoints()
			frame:SetPoint("TOPLEFT", container, "TOPLEFT", spot.x, -spot.y)
			if spot.height == nil then
				if spot.width then
					frame:SetPoint("BOTTOMRIGHT", container, "BOTTOMLEFT", spot.x + spot.width, 0)
				else
					frame:SetPoint("BOTTOMRIGHT", container, "BOTTOMRIGHT", 0, 0)
				end
			else
				frame:SetHeight(spot.height)
				if spot.width then
					frame:SetWidth(spot.width)
				else
					frame:SetPoint("TOPRIGHT", container, "TOPRIGHT", 0, -spot.y)
				end
			end
		end
	end
end

ns.On("PLAYER_LOGIN", function()
	if #Layout.problems > 0 then
		local shown = {}
		for index = 1, math.min(#Layout.problems, 6) do
			shown[index] = Layout.problems[index]
		end
		ns.Warn(
			"UI/Layout.lua: %d setting(s) were invalid and use the default instead: %s%s",
			#Layout.problems,
			table.concat(shown, ", "),
			#Layout.problems > 6 and ", ..." or ""
		)
	end
end)
