local T = ...
local Helpers = require("helpers")

local function join(character, settingsEdit)
	local world = Helpers.NewGuild()
	local options = {}
	if settingsEdit then
		options.afterFile = function(path, ns)
			if path == "UI/Layout.lua" then
				settingsEdit(ns.LayoutSettings)
			end
		end
	end
	return Helpers.Join(world, character or "Officer Surname", T.root, options), world
end

local function deepEqual(a, b, path)
	if type(a) ~= type(b) then
		return false, path
	end
	if type(a) ~= "table" then
		return a == b, path
	end
	for key, value in pairs(a) do
		local ok, where = deepEqual(value, b[key], path .. "." .. tostring(key))
		if not ok then
			return false, where
		end
	end
	for key in pairs(b) do
		if a[key] == nil then
			return false, path .. "." .. tostring(key)
		end
	end
	return true
end

local function tabKeys(ns)
	local keys = {}
	for _, tab in ipairs(ns.Layout.Tabs()) do
		keys[#keys + 1] = tab.key
	end
	return table.concat(keys, ",")
end

T.test("layout: the shipped settings file equals the built-in defaults", function()
	local client = join()
	local Layout = client.ns.Layout
	T.eq(#Layout.problems, 0, "no invalid settings")
	local fromDefaults = Layout.Resolve(nil)
	local fromFile = Layout.Resolve(client.ns.LayoutSettings)
	local same, where = deepEqual(fromFile, fromDefaults, "settings")
	T.ok(same, "file and defaults differ at " .. tostring(where))
	T.noErrors(client)
end)

T.test("layout: theme values are the black flat palette", function()
	local Theme = join().ns.Theme
	T.eq(Theme.accentHex, "ffc7a347", "accent hex")
	T.eq(Theme.mutedHex, "ff999999", "muted hex")
	T.eq(Theme.textHex, "ffe6e6e6", "text hex")
	T.eq(Theme.warningHex, "ffffb347", "warning hex")
	T.eq(Theme.colors.accent[1], 0.78, "accent red")
	T.eq(Theme.colors.background[4], 0.98, "background alpha")
	T.eq(Theme.status.ok[2], 0.8, "status ok green")
	T.eq(Theme.fonts.large, "GameFontNormalLarge", "large font")
	T.eq(Theme.fonts.small, "GameFontHighlightSmall", "small font")
	T.eq(Theme.spacing.tabHeight, 26, "tab height")
end)

-- Positions the tabs had before the layout became configurable (offsets inside the tab page,
-- or inside the officer area for Recruitment and Administration; nil = to the edge).
local EXPECTED = {
	overview = {
		heights = { stats = 62 },
		start = 44,
		{ "stats", 0, 54, nil, 62 },
		{ "announcements", 0, 126, 417, 150 },
		{ "events", 425, 126, nil, 150 },
		{ "notice", 0, 286, nil, 60 },
	},
	members = {
		heights = { filters = 22, list = 304 },
		start = 44,
		{ "filters", 0, 54, nil, 22 },
		{ "list", 0, 84, 450, 304 },
		{ "details", 458, 84, nil, nil },
	},
	professions = {
		heights = { filters = 24, list = 304 },
		start = 44,
		{ "filters", 0, 54, nil, 24 },
		{ "list", 0, 86, 450, 304 },
		{ "details", 458, 86, nil, nil },
	},
	events = {
		heights = { list = 344 },
		start = 44,
		{ "list", 0, 54, 450, 344 },
		{ "details", 458, 54, nil, nil },
	},
	lfg = {
		heights = { filters = 24, list = 304 },
		start = 44,
		{ "filters", 0, 54, nil, 24 },
		{ "list", 0, 86, 450, 304 },
		{ "details", 458, 86, nil, nil },
	},
	announcements = {
		heights = { list = 304 },
		start = 44,
		{ "list", 0, 54, 450, 304 },
		{ "details", 458, 54, nil, nil },
	},
	recruitment = {
		start = 0,
		{ "session", 0, 0, 410, 164 },
		{ "message", 0, 172, 410, nil },
		{ "settings", 418, 0, nil, 142 },
		{ "templates", 418, 150, nil, nil },
	},
	administration = {
		start = 0,
		{ "sync", 0, 0, 410, 190 },
		{ "officerRank", 0, 198, 410, nil },
		{ "peers", 418, 0, nil, 168 },
		{ "tools", 418, 176, nil, nil },
	},
	settings = {
		start = 44,
		{ "alert", 0, 44, 417, nil },
		{ "minimap", 425, 44, nil, 214 },
	},
}

T.test("layout: default block positions match the original hand-placed layout", function()
	local Layout = join().ns.Layout
	for pageKey, expected in pairs(EXPECTED) do
		local plan = Layout.Plan(Layout.Page(pageKey), expected.heights, expected.start)
		local byKey = {}
		for _, spot in ipairs(plan) do
			byKey[spot.key] = spot
		end
		T.eq(#plan, #expected, pageKey .. " block count")
		for _, row in ipairs(expected) do
			local spot = byKey[row[1]]
			local label = pageKey .. "." .. row[1]
			T.ok(spot, label .. " placed")
			T.eq(spot.x, row[2], label .. " x")
			T.eq(spot.y, row[3], label .. " y")
			T.eq(spot.width, row[4], label .. " width")
			T.eq(spot.height, row[5], label .. " height")
		end
	end
end)

T.test("layout: list heights used above match the real widgets", function()
	local client = join()
	local ns = client.ns
	client:Slash("")
	for _, key in ipairs({ "members", "professions", "events", "lfg", "announcements" }) do
		ns.Navigation.Show(key)
		local page = ns.Navigation.GetPage(key)
		T.eq(page.List:GetHeight(), EXPECTED[key].heights.list, key .. " list height")
		if EXPECTED[key].heights.filters then
			T.eq(page.Filters:GetHeight(), EXPECTED[key].heights.filters, key .. " filters height")
		end
	end
	T.noErrors(client)
end)

T.test("layout: a column alone in its band takes the whole width", function()
	local Layout = join().ns.Layout
	local page = Layout.Resolve({
		pages = { members = { blocks = { { key = "details", visible = false } } } },
	}).pages.members
	local plan = Layout.Plan(page, { filters = 22, list = 304 }, 44)
	T.eq(#plan, 2, "details hidden")
	T.eq(plan[2].key, "list", "list placed")
	T.eq(plan[2].width, nil, "list stretches")
	local overview = Layout.Resolve({
		pages = { overview = { blocks = { { key = "announcements", visible = false } } } },
	}).pages.overview
	for _, spot in ipairs(Layout.Plan(overview, { stats = 62 }, 44)) do
		if spot.key == "events" then
			T.eq(spot.x, 0, "events moves to the left edge")
		end
	end
end)

T.test("layout: invalid values fall back to defaults and are reported once", function()
	local client = join("Officer Surname", function(settings)
		settings.window.width = 50
		settings.colors.accent = { 2, 0, 0 }
		settings.textColors.accent = "zzzzzz"
		settings.fonts.large = "SomeFont"
		settings.spacing.tabHeight = "big"
		settings.tabs[1] = { key = "nope" }
		settings.pages.members.blocks[1].column = "middle"
		settings.header.logoText = "|cffff0000X"
	end)
	local ns = client.ns
	T.eq(ns.Layout.settings.window.width, 900, "width default")
	T.eq(ns.Theme.colors.accent[1], 0.78, "colour default")
	T.eq(ns.Theme.accentHex, "ffc7a347", "hex default")
	T.eq(ns.Theme.fonts.large, "GameFontNormalLarge", "font default")
	T.eq(ns.Theme.spacing.tabHeight, 26, "spacing default")
	T.eq(ns.Layout.settings.header.logoText, "TIA", "escape codes refused")
	T.eq(tabKeys(ns), "members,professions,events,lfg,announcements,layer,recruitment,administration,overview", "unknown tab dropped, missing one appended")
	T.eq(#ns.Layout.problems, 8, "every problem counted")
	T.contains(client:ChatText(), "8 setting(s) were invalid", "reported in chat")
	client:Slash("")
	T.noErrors(client)
end)

T.test("layout: tab order, labels and hiding drive the tab bar", function()
	local client = join("Officer Surname", function(settings)
		settings.tabs = {
			{ key = "events", label = "Eventos", visible = true },
			{ key = "overview", label = "Inicio", visible = true },
			{ key = "professions", label = "Profissoes", visible = false },
		}
	end)
	local ns = client.ns
	T.eq(tabKeys(ns), "events,overview,members,lfg,announcements,layer,recruitment,administration", "order and hiding")
	T.eq(ns.Layout.Tabs()[1].label, "Eventos", "label from the settings")
	client:Slash("")
	T.eq(ns.Navigation.GetSelected(), "events", "first visible tab opens first")
	ns.Navigation.Show("professions")
	T.eq(ns.Navigation.GetSelected(), "events", "a hidden tab cannot be opened")
	ns.Navigation.Show("overview")
	T.eq(ns.Navigation.GetSelected(), "overview", "overview opens")
	T.noErrors(client)
end)

T.test("layout: all tabs hidden keeps one visible", function()
	local client = join("Officer Surname", function(settings)
		for _, tab in ipairs(settings.tabs) do
			tab.visible = false
		end
	end)
	T.eq(#client.ns.Layout.Tabs(), 1, "one tab left")
	T.contains(client:ChatText(), "no visible tab", "reported")
	client:Slash("")
	T.noErrors(client)
end)

T.test("layout: hidden and moved blocks build without errors", function()
	local client = join("Officer Surname", function(settings)
		settings.pages.overview.blocks = {
			{ key = "notice", visible = true, column = "full", gap = 10, height = 60, width = 0 },
			{ key = "events", visible = true, column = "left", gap = 10, height = 150, width = 0 },
			{ key = "announcements", visible = false },
		}
		settings.pages.recruitment.blocks[3].visible = false
		settings.pages.administration.leftWidth = 300
		settings.window.width = 1000
		settings.fontSizes.small = 11
	end)
	local ns = client.ns
	T.eq(#ns.Layout.problems, 0, "valid settings")
	client:Slash("")
	for _, tab in ipairs(ns.Layout.Tabs()) do
		ns.Navigation.Show(tab.key)
		client.world:Advance(2)
	end
	T.noErrors(client)
	local overview = ns.Navigation.GetPage("overview")
	T.falsy(overview.Announcements:IsShown(), "hidden block is hidden")
	T.ok(overview.Events:IsShown(), "other blocks stay")
	T.falsy(ns.Navigation.GetPage("recruitment").Settings:IsShown(), "officer block hidden")
	T.noErrors(client)
end)

T.test("layout: the alert message tokens are validated and keep safe defaults", function()
	local client = join("Officer Surname", function(settings)
		settings.alert.anchor = "MIDDLE"
		settings.alert.strata = "BACKGROUND"
		settings.alert.font = "SomeFont"
		settings.alert.fontSize = 500
		settings.alert.width = "wide"
		settings.alert.textColor = { 2, 0, 0 }
		settings.alert.showBackground = "yes"
		settings.alert.format = "   "
	end)
	local alert = client.ns.Layout.settings.alert
	T.eq(alert.anchor, "CENTER", "anchor default")
	T.eq(alert.strata, "FULLSCREEN_DIALOG", "strata default")
	T.eq(alert.font, "GameFontNormalLarge", "font default")
	T.eq(alert.fontSize, 30, "font size default")
	T.eq(alert.width, 760, "width default")
	T.eq(alert.textColor[1], 1, "colour default")
	T.eq(alert.showBackground, true, "background switch default")
	T.contains(alert.format, "{name}", "format default")
	T.ok(#client.ns.Layout.problems >= 7, "problems reported")
	client:Slash("alert test")
	T.noErrors(client)
end)

T.test("layout: a valid alert style is applied to the message frame", function()
	local client = join("Officer Surname", function(settings)
		settings.alert.anchor = "TOP"
		settings.alert.y = -120
		settings.alert.fontSize = 0
		settings.alert.showBackground = false
		settings.alert.format = "Cuidado: {name} nv {level}"
	end)
	T.eq(#client.ns.Layout.problems, 0, "valid settings")
	client:Slash("alert test")
	T.eq(client.ns.TargetAlertFrame.GetText(), "Cuidado: Jogador Teste nv 60", "custom format")
	T.noErrors(client)
end)

T.test("layout: dropdown tokens are validated and keep safe defaults", function()
	local client = join("Officer Surname", function(settings)
		settings.dropdown.rowHeight = 2
		settings.dropdown.maxRows = 2.5
		settings.dropdown.minWidth = "wide"
		settings.dropdown.strata = "BACKGROUND"
		settings.colors.dropdownList = { 2, 0, 0 }
	end)
	local dropdown = client.ns.Layout.settings.dropdown
	T.eq(dropdown.rowHeight, 22, "row height default")
	T.eq(dropdown.maxRows, 10, "whole numbers only")
	T.eq(dropdown.minWidth, 120, "minimum width default")
	T.eq(dropdown.padding, 3, "untouched value kept")
	T.eq(dropdown.strata, "FULLSCREEN_DIALOG", "strata must be above the window")
	T.eq(client.ns.Theme.colors.dropdownList[1], 0.03, "colour default")
	T.eq(#client.ns.Layout.problems, 5, "every problem counted")
	client:Slash("")
	T.noErrors(client)
end)

T.test("layout: a valid dropdown style changes the list", function()
	local client = join("Officer Surname", function(settings)
		settings.dropdown.maxRows = 4
		settings.dropdown.rowHeight = 30
		settings.dropdown.strata = "TOOLTIP"
	end)
	T.eq(#client.ns.Layout.problems, 0, "valid settings")
	local dropdown = client.ns.Forms.CreateDropdown(client.env.UIParent, {
		values = { { value = 1, label = "a" }, { value = 2, label = "b" }, { value = 3, label = "c" }, { value = 4, label = "d" }, { value = 5, label = "e" }, { value = 6, label = "f" } },
	})
	dropdown:Click()
	local popup = client.ns.Dropdown.GetPopup()
	T.eq(popup:GetHeight(), 4 * 30 + 2 * 3, "four rows of 30 pixels")
	T.ok(popup.Thumb:IsShown(), "six items need scrolling")
	T.noErrors(client)
end)
