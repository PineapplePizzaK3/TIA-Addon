local _, ns = ...

local Config = ns.Config
local Theme = ns.Theme
local Components = ns.Components

local MainWindow = {}
ns.MainWindow = MainWindow

local REFRESH_DELAY = 0.2

local frame
local refreshQueued = false

function MainWindow.RefreshHeader()
	if frame then
		ns.Header.Refresh(frame.Header)
	end
end

-- Refreshes the header and the visible tab.
function MainWindow.Refresh()
	if not (frame and frame:IsShown()) then
		return
	end
	ns.SafeCall("window refresh", ns.Header.Refresh, frame.Header)
	ns.Navigation.Refresh()
end

local function createFooter(parent)
	local spacing = Theme.spacing
	local footer = Theme.CreateText(parent, Theme.fonts.small, Theme.colors.textMuted)
	footer:SetPoint("BOTTOMLEFT", spacing.footerX, spacing.footerY)
	footer:SetPoint("BOTTOMRIGHT", -spacing.footerX, spacing.footerY)
	footer:SetJustifyH("LEFT")
	footer:SetText(("v%s  |  schema %s  |  Data is stored only on this computer. Members who are offline cannot receive updates."):format(
		ns.version,
		ns.SafeText(ns.db and ns.db.schemaVersion)
	))
	return footer
end

-- Close button in the corner and, left of it, the Settings gear. Both are flat square buttons of
-- the same size (spacing.headerButtonSize); their positions come from Layout.HeaderButtons, which
-- also tells the header how much room to leave.
local function createWindowButtons(parent)
	local geometry = ns.Layout.HeaderButtons()

	local close = Components.CreateIconButton(parent, {
		size = geometry.size,
		label = "X",
		tooltip = "Close",
		onClick = function()
			MainWindow.Hide()
		end,
	})
	close:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -geometry.close.right, -geometry.top)
	parent.Close = close

	local gear = Components.CreateIconButton(parent, {
		size = geometry.size,
		tooltip = "Configura\195\167\195\181es",
		tooltipLines = Config.SETTINGS_PAGE.description,
		onClick = function()
			ns.Navigation.ToggleSettings()
		end,
	})
	gear:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -geometry.settings.right, -geometry.top)
	Components.ApplyIcon(gear, ns.Layout.settings.header.settingsIcon, Config.SETTINGS_ICON_ATLAS)
	parent.SettingsButton = gear
	ns.Navigation.SetSettingsButton(gear)
end

local function create()
	frame = CreateFrame("Frame", Config.MAIN_WINDOW_NAME, UIParent, "BackdropTemplate")
	local window = ns.Layout.settings.window
	frame:SetSize(window.width, window.height)
	frame:SetFrameStrata("HIGH")
	frame:SetToplevel(true)
	frame:SetClampedToScreen(true)
	frame:Hide()
	Theme.ApplyBackdrop(frame, "window", Theme.colors.background)

	local point, relativePoint, x, y = ns.Storage.GetWindowPosition()
	frame:SetPoint(point, UIParent, relativePoint, x, y)

	frame:SetMovable(true)
	frame:EnableMouse(true)
	frame:RegisterForDrag("LeftButton")
	frame:SetScript("OnDragStart", function(self)
		self:StartMoving()
	end)
	frame:SetScript("OnDragStop", function(self)
		self:StopMovingOrSizing()
		local p, _, rp, px, py = self:GetPoint(1)
		ns.Storage.SetWindowPosition(p, rp, px, py)
	end)

	createWindowButtons(frame)

	frame.Header = ns.Header.Create(frame)
	frame.TabBar = ns.Navigation.CreateTabBar(frame, frame.Header.Divider)
	frame.Content = ns.Navigation.CreateContent(frame, frame.TabBar)
	frame.Footer = createFooter(frame)
	if not window.showFooter then
		frame.Footer:Hide()
	end

	frame:SetScript("OnShow", function()
		ns.Roster.Request()
		MainWindow.Refresh()
	end)

	-- Escape closes the window: Blizzard's CloseSpecialWindows hides every frame named here.
	if type(UISpecialFrames) == "table" then
		table.insert(UISpecialFrames, Config.MAIN_WINDOW_NAME)
	else
		ns.Debug("UISpecialFrames not available; Escape will not close the window.")
	end

	ns.Navigation.Show(ns.Layout.Tabs()[1].key)
end

-- The window frame (nil before it was first opened); the dropdown list uses it as its bounds.
function MainWindow.GetFrame()
	return frame
end

function MainWindow.Show()
	if not ns.state.loaded then
		ns.Warn("Still loading; try again in a moment.")
		return
	end
	if not frame then
		if not ns.SafeCall("creating the main window", create) then
			if frame then
				frame:Hide()
			end
			frame = nil
			return
		end
	end
	frame:Show()
end

-- Opens the window on a tab (used by the minimap button). An unknown or hidden tab key leaves
-- the current tab as it is.
function MainWindow.OpenTab(key)
	MainWindow.Show()
	if frame and frame:IsShown() then
		ns.Navigation.Show(key)
	end
end

function MainWindow.Hide()
	if frame then
		frame:Hide()
	end
end

function MainWindow.Toggle()
	if frame and frame:IsShown() then
		MainWindow.Hide()
	else
		MainWindow.Show()
	end
end

function MainWindow.ResetPosition()
	ns.Storage.ResetWindowPosition()
	if frame then
		frame:ClearAllPoints()
		frame:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
	end
end

-- Roster and guild events can arrive in bursts; refresh once shortly after the last one.
local function queueRefresh()
	if refreshQueued or not (frame and frame:IsShown()) then
		return
	end
	refreshQueued = true
	C_Timer.After(REFRESH_DELAY, function()
		refreshQueued = false
		MainWindow.Refresh()
	end)
end

ns.On("GUILD_ROSTER_UPDATE", queueRefresh)
ns.On("PLAYER_GUILD_UPDATE", queueRefresh)
ns.Collections.Subscribe(queueRefresh)
ns.Recruitment.Subscribe(queueRefresh)
ns.Roster.Subscribe(queueRefresh)

-- Clocks and countdowns: cheap, once per second, only while the window is open.
local function startTicker()
	C_Timer.NewTicker(1, function()
		if frame and frame:IsShown() then
			ns.SafeCall("window tick", function()
				ns.Header.RefreshSync(frame.Header)
				ns.Navigation.Tick()
			end)
		end
	end)
end
ns.On("PLAYER_LOGIN", startTicker)
