local T = ...
local Helpers = require("helpers")

-- Containment, truncation, header buttons, the Settings page toggle and the flat style tokens.
-- The fake client records only the last SetPoint, so containment is proved on the pure layout
-- maths (Layout.Plan, PageBounds, MaxControlWidth, FitTabWidths, HeaderButtons, Dropdown.Fit)
-- plus the widget flags the addon sets; how Forever draws text and clips children is on the
-- in-game checklist (README section 15).

local function join(options, character, settingsEdit)
	local world = Helpers.NewGuild()
	options = options or {}
	if settingsEdit then
		options.afterFile = function(path, ns)
			if path == "UI/Layout.lua" then
				settingsEdit(ns.LayoutSettings)
			end
		end
	end
	return Helpers.Join(world, character or "Officer Surname", T.root, options), world
end

local function readFile(path)
	local handle = assert(io.open(path, "rb"))
	local text = handle:read("*a")
	handle:close()
	return text
end

local function measure(text)
	return 6 * #text
end

local function validUtf8(text)
	local index = 1
	while index <= #text do
		local byte = text:byte(index)
		local length = byte < 0x80 and 1 or (byte >= 0xF0 and 4 or (byte >= 0xE0 and 3 or (byte >= 0xC2 and 2 or 0)))
		if length == 0 or index + length - 1 > #text then
			return false
		end
		for offset = 1, length - 1 do
			local continuation = text:byte(index + offset)
			if continuation < 0x80 or continuation > 0xBF then
				return false
			end
		end
		index = index + length
	end
	return true
end

-- Every placed block (x, width or the rest of the page, y, height) lies inside the page area.
local function assertInside(Layout, settings, label)
	local bounds = Layout.PageBounds(settings)
	for key, page in pairs(settings.pages) do
		local heights = {}
		for _, block in ipairs(page.blocks) do
			heights[block.key] = type(block.height) == "number" and block.height > 0 and block.height or 100
		end
		for _, spot in ipairs(Layout.Plan(page, heights, settings.spacing.headingHeight, bounds)) do
			local where = ("%s: %s/%s"):format(label, key, spot.key)
			T.ok(spot.x >= 0, where .. " starts inside the left edge")
			local right = spot.x + (spot.width or (bounds.width - spot.x))
			T.ok(right <= bounds.width + 0.001, where .. " ends inside the right edge (" .. right .. " > " .. bounds.width .. ")")
			T.ok(spot.y >= 0, where .. " starts below the top")
			if spot.height then
				T.ok(spot.y + spot.height <= bounds.height + 0.001, where .. " ends above the bottom (" .. (spot.y + spot.height) .. " > " .. bounds.height .. ")")
			end
		end
	end
end

T.test("bounds: every block of every default page stays inside the page", function()
	local client = join()
	assertInside(client.ns.Layout, client.ns.Layout.settings, "default")
end)

T.test("bounds: extreme layout settings still keep every block inside the page", function()
	local client = join({}, "Officer Surname", function(settings)
		settings.window.width = 640
		settings.window.height = 480
		for _, page in pairs(settings.pages) do
			page.leftWidth = 5000
			for _, block in ipairs(page.blocks) do
				block.width = 5000
				block.height = 4000
			end
		end
	end)
	local Layout = client.ns.Layout
	assertInside(Layout, Layout.settings, "extreme")
	client:Slash("")
	for _, tab in ipairs(Layout.Tabs()) do
		client.ns.Navigation.Show(tab.key)
		client.world:Advance(2)
	end
	T.noErrors(client)

	local narrow = join({}, "Officer Surname", function(settings)
		settings.window.width = 640
		settings.pages.overview.leftWidth = 1
	end)
	assertInside(narrow.ns.Layout, narrow.ns.Layout.settings, "narrow")
end)

T.test("bounds: no control is wider than the narrowest panel and edit boxes are clamped", function()
	local client = join()
	local ns = client.ns
	local Layout, Theme = ns.Layout, ns.Theme
	local bounds = Layout.PageBounds()
	T.ok(Theme.maxControlWidth <= bounds.width - 2 * Layout.PANEL_PADDING, "never wider than the page")
	T.ok(Theme.maxControlWidth >= 40, "never silly small")
	local narrowestPanel = bounds.width
	for _, page in pairs(Layout.settings.pages) do
		for _, spot in ipairs(Layout.Plan(page, nil, Theme.spacing.headingHeight, bounds)) do
			narrowestPanel = math.min(narrowestPanel, spot.width or (bounds.width - spot.x))
		end
	end
	T.ok(Theme.maxControlWidth <= narrowestPanel - 2 * Layout.PANEL_PADDING, "fits the narrowest panel with padding")
	T.eq(Theme.ClampWidth(5000), Theme.maxControlWidth, "ClampWidth")
	T.eq(Theme.ClampWidth(10), 10, "ClampWidth keeps small widths")

	local button = ns.Components.CreateButton(client.env.UIParent, "Wide", { width = 5000 })
	T.eq(button:GetWidth(), Theme.maxControlWidth, "wide button clamped")
	local field = ns.Forms.CreateEditBox(client.env.UIParent, { width = 5000 })
	T.ok(field:GetWidth() <= Theme.maxControlWidth, "wide edit box clamped")
	T.noErrors(client)
end)

T.test("bounds: tab widths never exceed the tab bar, however long the labels are", function()
	local Layout = join().ns.Layout
	T.eq(table.concat(Layout.FitTabWidths({ 50, 60, 70 }, 500, 4), ","), "50,60,70", "fits: unchanged")
	local widths = { 120, 120, 120, 120, 120, 120, 120 }
	local fitted = Layout.FitTabWidths(widths, 700, 4)
	local total = 4 * (#fitted - 1)
	for index, width in ipairs(fitted) do
		T.ok(width <= widths[index], "never grows")
		T.ok(width >= 1, "never vanishes")
		total = total + width
	end
	T.ok(total <= 700, "total within the bar (" .. total .. ")")
	local mixed = Layout.FitTabWidths({ 40, 300, 300 }, 400, 4)
	T.eq(mixed[1], 40, "short tab keeps its width")
	T.ok(mixed[2] + mixed[3] + 40 + 8 <= 400, "long tabs share the rest")
	T.eq(#Layout.FitTabWidths({}, 100, 4), 0, "no tabs")

	local client = join({}, "Officer Surname", function(settings)
		for _, tab in ipairs(settings.tabs) do
			tab.label = "A very long tab label"
		end
	end)
	client:Slash("")
	local ns = client.ns
	local total2, count = 0, 0
	for _, tab in ipairs(ns.Layout.Tabs()) do
		local button = ns.Navigation.GetTabButton(tab.key)
		total2 = total2 + button:GetWidth()
		count = count + 1
	end
	total2 = total2 + (count - 1) * ns.Theme.spacing.tabGap
	T.ok(total2 <= ns.Layout.TabBarWidth(), ("built tab row (%d) within the bar (%d)"):format(total2, ns.Layout.TabBarWidth()))
	T.noErrors(client)
end)

T.test("bounds: header buttons do not overlap each other, the status text or the window edge", function()
	local Layout = join().ns.Layout
	local settings = Layout.settings
	local geometry = Layout.HeaderButtons()
	T.eq(geometry.size, settings.spacing.headerButtonSize, "size token")
	T.ok(geometry.close.right >= 0, "close inside the right edge")
	T.ok(geometry.settings.right >= geometry.close.left, "gear starts left of the close button")
	T.ok(geometry.settings.right - geometry.close.left >= settings.spacing.headerButtonGap, "gap between the buttons")
	T.ok(geometry.settings.left < settings.window.width / 2, "inside the window")
	local headerWidth = Layout.TabBarWidth()
	local textRight = settings.spacing.logoSize + 12 + geometry.textWidth
	T.ok(textRight <= headerWidth - geometry.statusInset - Layout.HEADER_STATUS_WIDTH + 0.001, "title text ends before the status area")
	T.ok(headerWidth - geometry.statusInset <= headerWidth - (geometry.settings.left - settings.spacing.windowPadding) + 0.001, "status area ends before the gear")

	local wide = join({}, "Officer Surname", function(s)
		s.spacing.headerButtonSize = 40
		s.spacing.headerButtonGap = 20
		s.window.width = 640
	end).ns.Layout.HeaderButtons()
	T.ok(wide.textWidth >= 100, "title text keeps a minimum width")
end)

T.test("truncate: Theme.Truncate keeps text within the width and never splits a UTF-8 character", function()
	local Theme = join().ns.Theme
	local text, cut = Theme.Truncate("short", 100, measure)
	T.eq(text, "short", "unchanged")
	T.eq(cut, false, "not cut")
	local long = "Terceira Idade Ativa: a very long guild name"
	text, cut = Theme.Truncate(long, 120, measure)
	T.eq(cut, true, "cut")
	T.ok(measure(text) <= 120, "fits")
	T.eq(text:sub(-3), "...", "ellipsis")
	local accents = "A\195\167\195\163o r\195\161pida e organiza\195\167\195\163o"
	for width = 18, 200, 7 do
		local result = Theme.Truncate(accents, width, measure)
		T.ok(validUtf8(result), "valid UTF-8 at width " .. width)
		T.ok(measure(result) <= math.max(width, 18), "fits at width " .. width)
	end
	T.eq(Theme.Truncate("anything", 0, measure), "...", "no room")
	T.eq(Theme.Truncate(nil, 10, measure), nil, "nil passes through")
end)

T.test("truncate: titles and labels are single line and long button text has a full-text tooltip", function()
	local client = join()
	local ns = client.ns
	local Theme, Components = ns.Theme, ns.Components
	local text = Theme.SingleLine(Theme.CreateText(client.env.UIParent, Theme.fonts.body, Theme.colors.text))
	T.eq(text._wordWrap, false, "word wrap off")
	T.eq(text._maxLines, 1, "one line")
	local limited = Theme.LimitLines(Theme.CreateText(client.env.UIParent, Theme.fonts.body, Theme.colors.text), 3)
	T.eq(limited._maxLines, 3, "line limit")

	local long = "An extremely long button label that cannot fit"
	local button = Components.CreateButton(client.env.UIParent, long, { width = 80 })
	T.ok(button.Label:GetText() ~= long, "label cut")
	T.eq(button.Label:GetText():sub(-3), "...", "with an ellipsis")
	T.eq(button.tooltipTitle, long, "tooltip carries the full text")
	local short = Components.CreateButton(client.env.UIParent, "OK", { width = 80 })
	T.eq(short.tooltipTitle, nil, "short label needs no tooltip")

	local own = Components.CreateButton(client.env.UIParent, long, { width = 80, tooltip = "Save", tooltipLines = { "Saves it." } })
	T.eq(own.tooltipTitle, "Save", "own tooltip title kept")
	T.eq(own.tooltipLines[1], "Saves it.", "own tooltip line kept")
	T.eq(own.tooltipLines[#own.tooltipLines], long, "full label added")
	own:SetLabel("OK")
	T.eq(#own.tooltipLines, 1, "full label removed once it fits")
	T.noErrors(client)
end)

T.test("truncate: every page is built with single-line headings and limited multi-line texts", function()
	local client = join()
	client:Slash("")
	for _, tab in ipairs(client.ns.Layout.Tabs()) do
		client.ns.Navigation.Show(tab.key)
		client.world:Advance(2)
	end
	local wrapped, unlimited = 0, 0
	for _, widget in ipairs(client.world.widgets) do
		if widget._client == client and widget._text ~= nil and widget._kind == "FontString" then
			if widget._wordWrap == false or widget._maxLines then
				wrapped = wrapped + 1
			else
				unlimited = unlimited + 1
			end
		end
	end
	T.ok(wrapped > 40, "many texts are single line or limited (" .. wrapped .. ")")
	T.noErrors(client)
end)

T.test("dropdown: Fit keeps the list inside the window", function()
	local Dropdown = join().ns.Dropdown
	local area = { left = 100, right = 1000, top = 700, bottom = 40 }
	local base = { width = 180, rows = 8, rowHeight = 20, padding = 4, minWidth = 100, area = area }

	base.button = { left = 200, right = 360, top = 500, bottom = 478 }
	local fit = Dropdown.Fit(base)
	T.eq(fit.width, 180, "normal width")
	T.eq(fit.alignRight, false, "left aligned")
	T.eq(fit.below, true, "opens below")
	T.eq(fit.rows, 8, "all rows")

	base.button = { left = 900, right = 990, top = 500, bottom = 478 }
	fit = Dropdown.Fit(base)
	T.eq(fit.alignRight, true, "near the right edge: hangs from the right")
	T.ok(990 - fit.width >= area.left, "stays inside on the left")

	base.button = { left = 200, right = 360, top = 120, bottom = 98 }
	fit = Dropdown.Fit(base)
	T.eq(fit.below, false, "near the bottom: opens above")
	T.eq(fit.rows, 8, "enough room above for all rows")

	base.button = { left = 200, right = 360, top = 100, bottom = 78 }
	base.rows = 30
	fit = Dropdown.Fit(base)
	T.ok(fit.rows < 30 and fit.rows >= 1, "rows are limited to the room")

	base.rows, base.width = 8, 5000
	base.button = { left = 200, right = 360, top = 500, bottom = 478 }
	fit = Dropdown.Fit(base)
	T.ok(fit.width <= area.right - area.left, "never wider than the window")
end)

T.test("dropdown: an open list is clamped to the window and long values are cut with a tooltip", function()
	local client = join()
	client:Slash("")
	local ns = client.ns
	local window = ns.MainWindow.GetFrame()
	window._left, window._right, window._top, window._bottom = 100, 1000, 700, 40
	local long = "A value with a very long description that cannot fit in the list"
	local dropdown = ns.Forms.CreateDropdown(client.env.UIParent, {
		width = 150,
		values = { { value = 1, label = long }, { value = 2, label = "Two" } },
	})
	dropdown._left, dropdown._right, dropdown._top, dropdown._bottom = 880, 1030, 500, 478
	dropdown:Click()
	local popup = ns.Dropdown.GetPopup()
	T.ok(popup:GetWidth() <= 900, "list narrower than the window")
	local first = popup.rows[1]
	T.eq(first.Label._wordWrap, false, "long row is a single line")
	T.eq(first.tooltipTitle, long, "row has the full text as tooltip")
	T.eq(popup.rows[2].tooltipTitle, nil, "short row needs none")
	ns.Dropdown.Close()
	T.noErrors(client)
end)

T.test("alert: the message frame never exceeds a small screen and long names shrink the font", function()
	local world = Helpers.NewGuild()
	local client = world:NewClient({ character = "Officer Surname", repoDir = T.root })
	client.env.UIParent._width, client.env.UIParent._height = 500, 300
	client:LoadAddon(T.root)
	client:Login()
	local ns = client.ns
	ns.TargetAlertFrame.Show("short", 4)
	local frame = ns.TargetAlertFrame.GetFrame()
	T.eq(frame:GetWidth(), 460, "screen width minus the margins")
	T.eq(frame.Text._wordWrap, false, "single line")
	T.eq(frame.Text._font[2], 30, "short text keeps the font size")
	ns.TargetAlertFrame.Show(("W"):rep(120), 4)
	T.ok(frame.Text._font[2] < 30 and frame.Text._font[2] >= 12, "long text shrinks the font but stays readable (" .. tostring(frame.Text._font[2]) .. ")")
	T.noErrors(client)
end)

-- Settings gear ---------------------------------------------------------------------------

local GEAR_FILE = "Interface\\WorldMap\\GEAR_64GREY"

local function gearOf(client)
	client:Slash("")
	return client.ns.MainWindow.GetFrame().SettingsButton, client.ns.MainWindow.GetFrame().Close
end

T.test("gear: the header Settings button is a gear icon from a texture file, same size as the close button", function()
	local client = join()
	local gear, close = gearOf(client)
	T.eq(gear.iconSource, "file", "file texture used")
	T.eq(gear.Icon._texture, GEAR_FILE, "path from the layout token")
	T.eq(gear:GetWidth(), close:GetWidth(), "same size as the X")
	T.eq(gear:GetHeight(), close:GetHeight(), "square, same height")
	T.eq(gear.Label, false, "no text on the button")
	T.eq(gear.tooltipTitle, "Configura\195\167\195\181es", "tooltip title")
	local geometry = client.ns.Layout.HeaderButtons()
	T.eq(gear._lastPoint[2], close:GetParent(), "anchored to the window")
	T.eq(gear._lastPoint[4], -geometry.settings.right, "left of the close button")
	T.eq(close._lastPoint[4], -geometry.close.right, "close in the corner")
	T.ok(gear._lastPoint[4] + gear:GetWidth() <= close._lastPoint[4], "gear does not overlap the X")
	T.noErrors(client)
end)

T.test("gear: a missing texture file falls back to the atlas, then to a drawn gear", function()
	local atlas = join({ missingTextures = { [GEAR_FILE] = true }, atlases = { ["OptionsIcon-Brown"] = true } })
	local gear = gearOf(atlas)
	T.eq(gear.iconSource, "atlas", "atlas used")
	T.eq(gear.Icon._atlas, "OptionsIcon-Brown", "atlas name")
	T.noErrors(atlas)

	local drawn = join({ missingTextures = { [GEAR_FILE] = true } })
	gear = gearOf(drawn)
	T.eq(gear.iconSource, "drawn", "no atlas known: drawn gear")
	T.ok(#gear.Icon.parts >= 5, "drawn from texture pieces")
	T.noErrors(drawn)

	local refused = join({ missingTextures = { [GEAR_FILE] = true }, atlases = { ["OptionsIcon-Brown"] = true }, atlasFails = { ["OptionsIcon-Brown"] = true } })
	gear = gearOf(refused)
	T.eq(gear.iconSource, "drawn", "atlas refused: drawn gear")
	T.noErrors(refused)

	local noApi = join({ missingTextures = { [GEAR_FILE] = true }, noAtlasApi = true })
	gear = gearOf(noApi)
	T.eq(gear.iconSource, "drawn", "no atlas API: drawn gear")
	T.noErrors(noApi)
end)

T.test("gear: the layout token can name another icon file", function()
	local client = join({}, "Officer Surname", function(settings)
		settings.header.settingsIcon = "Interface\\Icons\\INV_Misc_Gear_01"
	end)
	local gear = gearOf(client)
	T.eq(gear.Icon._texture, "Interface\\Icons\\INV_Misc_Gear_01", "token used")
	local bad = join({}, "Officer Surname", function(settings)
		settings.header.settingsIcon = "   "
	end)
	T.eq(bad.ns.Layout.settings.header.settingsIcon, GEAR_FILE, "blank token falls back")
	T.ok(#bad.ns.Layout.problems >= 1, "reported")
end)

-- Settings page toggle ----------------------------------------------------------------------

T.test("settings: it is not a tab; the gear opens the page, a second click and any tab go back", function()
	local client = join()
	local ns = client.ns
	local keys = {}
	for _, tab in ipairs(ns.Layout.Tabs()) do
		keys[#keys + 1] = tab.key
		T.ok(tab.key ~= "settings", "no settings tab")
	end
	T.eq(#keys, 8, "eight tabs")
	T.eq(ns.Navigation.GetTabButton("settings"), nil, "no tab button")
	local gear = gearOf(client)

	ns.Navigation.Show("members")
	T.eq(ns.Navigation.IsSettingsOpen(), false, "closed")
	gear:Click()
	T.eq(ns.Navigation.IsSettingsOpen(), true, "opened by the gear")
	T.eq(ns.Navigation.GetSelected(), "settings", "settings page selected")
	T.eq(gear.selected, true, "gear shows the selected state")
	gear:Click()
	T.eq(ns.Navigation.IsSettingsOpen(), false, "closed by a second click")
	T.eq(ns.Navigation.GetSelected(), "members", "back on the previous tab")
	T.eq(gear.selected, false, "gear idle again")

	ns.Navigation.Show("events")
	gear:Click()
	ns.Navigation.GetTabButton("recruitment"):Click()
	T.eq(ns.Navigation.IsSettingsOpen(), false, "another tab leaves Settings")
	T.eq(ns.Navigation.GetSelected(), "recruitment", "the clicked tab is shown")

	gear:Click()
	gear:Click()
	T.eq(ns.Navigation.GetSelected(), "recruitment", "returns to the tab it came from")
	T.noErrors(client)
end)

T.test("settings: /tia settings, the minimap right click and a hand-written legacy tab entry", function()
	local client = join()
	local ns = client.ns
	client:Slash("settings")
	T.eq(ns.Navigation.GetSelected(), "settings", "/tia settings")
	T.eq(ns.Navigation.IsSettingsOpen(), true, "page open")
	T.noErrors(client)

	local legacy = join({}, "Officer Surname", function(settings)
		settings.tabs[#settings.tabs + 1] = { key = "settings", label = "Settings", visible = true }
	end)
	for _, tab in ipairs(legacy.ns.Layout.Tabs()) do
		T.ok(tab.key ~= "settings", "legacy settings tab entry is ignored")
	end
	legacy:Slash("settings")
	T.eq(legacy.ns.Navigation.GetSelected(), "settings", "page still reachable")
	T.noErrors(legacy)
end)

T.test("overview: the Quick links panel is gone and a notices panel took its place", function()
	local client = join()
	client:Slash("")
	client.ns.Navigation.Show("overview")
	client.world:Advance(2)
	local page = client.ns.Navigation.GetPage("overview")
	T.eq(rawget(page, "Links"), nil, "no links panel")
	T.ok(page.NoticePanel, "notices panel")
	for _, widget in ipairs(client.world.widgets) do
		if widget._client == client and type(widget._text) == "string" then
			T.ok(not widget._text:lower():find("quick link", 1, true), "no Quick links text: " .. widget._text)
		end
	end
	for _, block in ipairs(client.ns.Layout.settings.pages.overview.blocks) do
		T.ok(block.key ~= "links", "no links block")
	end
	T.noErrors(client)
end)

-- Flat style --------------------------------------------------------------------------------

T.test("style: borders are 1 pixel by default, the thickness token is validated and every backdrop is flat", function()
	local client = join()
	local Theme = client.ns.Theme
	T.eq(Theme.borderSize, 1, "default 1px")
	for name, backdrop in pairs(Theme.backdrops) do
		T.eq(backdrop.bgFile, Theme.flatTexture, name .. " background is flat")
		T.eq(backdrop.edgeFile, Theme.flatTexture, name .. " edge is flat")
		T.eq(backdrop.edgeSize, 1, name .. " edge size")
		T.eq(backdrop.tile, false, name .. " not tiled")
	end

	for _, bad in ipairs({ 0, 5, 1.5, "thick" }) do
		local other = join({}, "Officer Surname", function(settings)
			settings.style.borderSize = bad
		end)
		T.eq(other.ns.Theme.borderSize, 1, "invalid " .. tostring(bad) .. " falls back")
		T.ok(#other.ns.Layout.problems >= 1, "reported " .. tostring(bad))
	end
	local thick = join({}, "Officer Surname", function(settings)
		settings.style.borderSize = 2
	end)
	T.eq(thick.ns.Theme.borderSize, 2, "valid thickness applied")
	for _, backdrop in pairs(thick.ns.Theme.backdrops) do
		T.eq(backdrop.edgeSize, 2, "edge size follows the token")
	end
	thick:Slash("")
	T.noErrors(thick)
end)

T.test("style: the shipped colours are a black palette with one accent and every state differs", function()
	local colors = join().ns.Theme.colors
	local function luminance(color)
		return 0.2126 * color[1] + 0.7152 * color[2] + 0.0722 * color[3]
	end
	for _, key in ipairs({ "background", "panel", "tabIdle", "tabHover", "tabSelected", "panelInset" }) do
		T.ok(colors[key] and luminance(colors[key]) < 0.2, key .. " is dark")
	end
	T.ok(luminance(colors.text) > 0.7, "text contrasts with the background")
	T.ok(luminance(colors.textMuted) > 0.4, "muted text stays readable")
	T.ok(luminance(colors.textDisabled) < luminance(colors.textMuted), "disabled is dimmer than muted")
	local function same(a, b)
		return a[1] == b[1] and a[2] == b[2] and a[3] == b[3] and a[4] == b[4]
	end
	T.ok(not same(colors.tabIdle, colors.tabHover), "hover differs from idle")
	T.ok(not same(colors.tabIdle, colors.tabSelected), "selected differs from idle")
	T.ok(not same(colors.tabHover, colors.tabSelected), "selected differs from hover")
	T.ok(not same(colors.panelBorder, colors.accent), "the accent stands out from the borders")
end)

T.test("style: no decorative Blizzard textures are referenced outside the layout tokens", function()
	local files = {
		"UI/Theme.lua", "UI/Components.lua", "UI/Forms.lua", "UI/Header.lua", "UI/MainWindow.lua", "UI/Navigation.lua",
		"UI/Dropdown.lua", "UI/MinimapButton.lua", "UI/TargetAlertFrame.lua", "UI/RecruitPrompt.lua",
	}
	local forbidden = { "UI-DialogBox", "UI-Tooltip", "UI-Panel", "UI-Quickslot", "Buttons\\\\UI", "Interface\\\\Buttons", "TempPortrait", "UI-Achievement" }
	for _, file in ipairs(files) do
		local source = readFile(T.root .. "/TerceiraIdadeAtiva/" .. file)
		for _, pattern in ipairs(forbidden) do
			T.ok(not source:find(pattern, 1, true), file .. " references " .. pattern)
		end
	end
	local layout = readFile(T.root .. "/TerceiraIdadeAtiva/UI/Layout.lua")
	T.ok(not layout:find("UI-DialogBox", 1, true), "Layout.lua uses no dialog border")
end)

T.test("minimap: the icon colour and desaturate tokens are validated", function()
	local client = join()
	local minimap = client.ns.Layout.settings.minimap
	T.eq(minimap.iconColor[1] + minimap.iconColor[2] + minimap.iconColor[3], 0, "black by default")
	T.eq(minimap.iconDesaturate, true, "desaturated by default")
	local bad = join({}, "Officer Surname", function(settings)
		settings.minimap.iconColor = { 5, 0, 0, 1 }
		settings.minimap.iconDesaturate = "yes"
	end)
	local fixed = bad.ns.Layout.settings.minimap
	T.eq(fixed.iconColor[1], 0, "invalid colour falls back to black")
	T.eq(fixed.iconDesaturate, true, "invalid flag falls back")
	T.ok(#bad.ns.Layout.problems >= 2, "both reported")
	local custom = join({}, "Officer Surname", function(settings)
		settings.minimap.iconColor = { 1, 1, 1, 1 }
		settings.minimap.iconDesaturate = false
	end)
	custom:Slash("")
	local icon = custom.ns.MinimapButton.GetFrame().Icon
	T.eq(icon._vertex[1], 1, "custom tint applied")
	T.falsy(icon._desaturated, "desaturate off")
	T.noErrors(custom)
end)

T.test("diagnostics: the report names the Settings icon source and the profession APIs", function()
	local client = join({ skills = { { name = "Mining", skillID = 186, rank = 10, maxRank = 75, kind = "primary" } } })
	client:Slash("")
	client:Slash("diag")
	local text = client:ChatText()
	T.contains(text, "Settings button icon", "icon line")
	T.contains(text, "file", "icon source")
	T.contains(text, "Profession APIs", "API line")
	T.contains(text, "GetProfessions present", "API present")
	T.contains(text, "Profession detection", "detection line")
	T.contains(text, "ok via GetProfessions", "detection state")
	T.noErrors(client)
end)
