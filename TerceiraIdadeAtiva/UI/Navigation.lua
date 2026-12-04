local _, ns = ...

-- Tab bar plus a content host. Each tab maps to one module registered with
-- Navigation.RegisterModule(key, { Create = function(page), Refresh = function(page) }).
-- Pages are built lazily on first view. A module that errors is replaced by an error
-- state and is not refreshed again, so one broken tab cannot flood chat or break others.
local Theme = ns.Theme
local Components = ns.Components

local Navigation = {}
ns.Navigation = Navigation

local modules = {}
local tabButtons = {}
local pages = {}
local host
local selectedKey
local lastTabKey
local settingsButton

local SETTINGS_KEY = ns.Config.SETTINGS_PAGE.key

-- Every page that can be shown: the visible tabs, then the Settings page (which has no tab; it is
-- opened by the gear button in the window header).
local function allPages()
	local list = {}
	for _, info in ipairs(ns.Layout.Tabs()) do
		list[#list + 1] = info
	end
	list[#list + 1] = ns.Config.SETTINGS_PAGE
	return list
end

local function findTab(key)
	for _, info in ipairs(allPages()) do
		if info.key == key then
			return info
		end
	end
	return nil
end

-- The header's Settings button; it is drawn as selected while the Settings page is open.
function Navigation.SetSettingsButton(button)
	settingsButton = button
end

function Navigation.RegisterModule(key, definition)
	modules[key] = definition
end

-- Built page for a tab key, or nil before it was first opened (used by tests).
function Navigation.GetPage(key)
	return pages[key]
end

-- The button of a tab (used by tests and diagnostics).
function Navigation.GetTabButton(key)
	return tabButtons[key]
end

function Navigation.GetSelected()
	return selectedKey
end

local function failPage(page, title, text)
	page.failed = true
	if not page.ErrorState then
		page.ErrorState = Components.CreateStateMessage(page, { opaque = true })
		page.ErrorState:SetPoint("TOPLEFT", 0, 0)
		page.ErrorState:SetPoint("BOTTOMRIGHT", 0, 0)
	end
	page.ErrorState:SetState("error", title, text)
	page.ErrorState:Show()
end

local function ensurePage(info)
	local page = pages[info.key]
	if page then
		return page
	end

	page = CreateFrame("Frame", nil, host)
	Theme.ClipChildren(page)
	local inset = Theme.spacing.pageInset
	page:SetPoint("TOPLEFT", host, "TOPLEFT", inset, -inset)
	page:SetPoint("BOTTOMRIGHT", host, "BOTTOMRIGHT", -inset, inset)
	page:Hide()
	pages[info.key] = page

	local module = modules[info.key]
	if not (module and module.Create) then
		failPage(page, info.label .. " is unavailable", "This module did not load. Please report this with /tia version.")
	elseif not ns.SafeCall("creating the " .. info.label .. " tab", module.Create, page) then
		failPage(page, info.label .. " failed to load", "An error was reported in chat. The other tabs still work.")
	end
	return page
end

local function refreshPage(info)
	local page = pages[info.key]
	local module = modules[info.key]
	if not page or page.failed or not (module and module.Refresh) then
		return
	end
	if not ns.SafeCall("refreshing the " .. info.label .. " tab", module.Refresh, page) then
		failPage(page, info.label .. " stopped working", "An error was reported in chat. Type /reload to try again.")
	end
end

local function refreshTabLocks()
	local isOfficer = ns.Permissions.IsOfficer()
	for _, info in ipairs(ns.Layout.Tabs()) do
		local button = tabButtons[info.key]
		if button then
			local locked = info.officerOnly and not isOfficer
			button:SetLocked(locked)
			button.tooltipWarning = locked and "Officers only. You can open it to see why." or nil
		end
	end
end

function Navigation.Show(key)
	local info = findTab(key)
	if not info or not host then
		return
	end
	selectedKey = key
	if key ~= SETTINGS_KEY then
		lastTabKey = key
	end
	for _, pageInfo in ipairs(allPages()) do
		local page = pages[pageInfo.key]
		if pageInfo.key ~= key and page then
			page:Hide()
		end
		if tabButtons[pageInfo.key] then
			tabButtons[pageInfo.key]:SetSelected(pageInfo.key == key)
		end
	end
	if settingsButton then
		settingsButton:SetSelected(key == SETTINGS_KEY)
	end
	local page = ensurePage(info)
	page:Show()
	refreshTabLocks()
	refreshPage(info)
end

-- The gear button in the header: opens the Settings page, or, when it is already open, returns to
-- the tab that was open before (the first tab if none was).
function Navigation.ToggleSettings()
	if selectedKey == SETTINGS_KEY then
		local back = lastTabKey and findTab(lastTabKey) and lastTabKey or ns.Layout.Tabs()[1].key
		Navigation.Show(back)
	else
		Navigation.Show(SETTINGS_KEY)
	end
end

function Navigation.IsSettingsOpen()
	return selectedKey == SETTINGS_KEY
end

-- Re-reads game data for the visible tab and the officer locks on the tab bar.
function Navigation.Refresh()
	if not selectedKey then
		return
	end
	refreshTabLocks()
	local info = findTab(selectedKey)
	if info then
		refreshPage(info)
	end
end

-- Once per second while the window is open: lets a tab update clocks and countdowns.
function Navigation.Tick()
	local module = selectedKey and modules[selectedKey]
	local page = selectedKey and pages[selectedKey]
	if module and module.Tick and page and not page.failed then
		if not ns.SafeCall("ticking the " .. selectedKey .. " tab", module.Tick, page) then
			failPage(page, "This tab stopped working", "An error was reported in chat. Type /reload to try again.")
		end
	end
end

function Navigation.CreateTabBar(parent, anchor)
	tabButtons = {}
	local bar = CreateFrame("Frame", nil, parent)
	local spacing = Theme.spacing
	bar:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -spacing.headerGap)
	bar:SetPoint("TOPRIGHT", anchor, "BOTTOMRIGHT", 0, -spacing.headerGap)
	bar:SetHeight(spacing.tabHeight)

	local previous
	local created = {}
	for _, info in ipairs(ns.Layout.Tabs()) do
		local button = Components.CreateTabButton(bar, info.label)
		created[#created + 1] = button
		if previous then
			button:SetPoint("LEFT", previous, "RIGHT", spacing.tabGap, 0)
		else
			button:SetPoint("LEFT", 0, 0)
		end
		local lines = { info.description }
		if info.officerOnly then
			lines[#lines + 1] = "Officer controls; members see a read-only message."
		end
		Components.SetTooltip(button, info.label, lines)
		local key = info.key
		button:SetScript("OnClick", function()
			Navigation.Show(key)
		end)
		tabButtons[key] = button
		previous = button
	end

	-- Labels that would push the row past the window are shrunk and cut with "...".
	local widths = {}
	for index, button in ipairs(created) do
		widths[index] = button.naturalWidth
	end
	local fitted = ns.Layout.FitTabWidths(widths, ns.Layout.TabBarWidth(), spacing.tabGap)
	for index, button in ipairs(created) do
		if fitted[index] < widths[index] then
			button:SetFittedWidth(fitted[index])
		end
	end
	return bar
end

function Navigation.CreateContent(parent, anchor)
	pages = {}
	selectedKey = nil
	local spacing = Theme.spacing
	host = Theme.CreatePanel(parent)
	host:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -spacing.contentGap)
	host:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", -spacing.windowPadding, spacing.contentBottom)
	return host
end
