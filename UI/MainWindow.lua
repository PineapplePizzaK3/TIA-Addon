local _, ns = ...

local Config = ns.Config
local Theme = ns.Theme

local MainWindow = {}
ns.MainWindow = MainWindow

local ROSTER_REQUEST_COOLDOWN = 15

local frame
local tabButtons = {}
local selectedTab
local lastRosterRequest

local function playerFullName()
	if NameUtil and NameUtil.GetUnmodifiedUnitFullName then
		local ok, name = pcall(NameUtil.GetUnmodifiedUnitFullName, "player")
		if ok and name then
			return name
		end
	end
	local name, surname = UnitNameUnmodified("player")
	if surname and surname ~= "" and not ns.IsSecret(surname) then
		return ns.SafeText(name) .. " " .. surname
	end
	return ns.SafeText(name, "Unknown")
end

local function requestRoster()
	if not (IsInGuild and IsInGuild()) or not (C_GuildInfo and C_GuildInfo.GuildRoster) then
		return
	end
	local now = GetTime()
	if lastRosterRequest and now - lastRosterRequest < ROSTER_REQUEST_COOLDOWN then
		return
	end
	lastRosterRequest = now
	C_GuildInfo.GuildRoster()
end

function MainWindow.RefreshHeader()
	if not frame then
		return
	end
	local header = frame.Header

	local _, classFile = UnitClass("player")
	local level = UnitLevel("player")
	local hex = Theme.ClassColorHex(classFile)
	local name = playerFullName()
	if hex then
		name = "|c" .. hex .. name .. "|r"
	end
	local className = UnitClass("player")
	header.Character:SetText(("%s  |c%sLevel %s %s|r"):format(name, Theme.mutedHex, ns.SafeText(level), ns.SafeText(className, "")))

	if IsInGuild and IsInGuild() then
		local guildName, rankName = GetGuildInfo("player")
		if guildName then
			local total, online = GetNumGuildMembers()
			local counts = ""
			if type(total) == "number" and total > 0 and not ns.IsSecret(total) then
				counts = ("  |c%s%d members, %s online|r"):format(Theme.mutedHex, total, ns.SafeText(online, "?"))
			end
			header.Guild:SetText(("|c%s<%s>|r  %s%s"):format(Theme.goldHex, ns.SafeText(guildName), ns.SafeText(rankName, ""), counts))
		else
			header.Guild:SetText(("|c%sGuild data loading...|r"):format(Theme.mutedHex))
		end
	else
		header.Guild:SetText(("|c%sNot in a guild. Guild features need you to be in %s.|r"):format(Theme.mutedHex, Config.GUILD_NAME))
	end
end

local function showTab(key)
	selectedTab = key
	local tab
	for _, info in ipairs(Config.TABS) do
		if info.key == key then
			tab = info
		end
	end
	for tabKey, button in pairs(tabButtons) do
		button:SetSelected(tabKey == key)
	end
	if not tab then
		return
	end
	local content = frame.Content
	content.Title:SetText(tab.label)
	content.Body:SetText(("This section is a placeholder. It is planned for Phase %d and has no functionality yet."):format(tab.phase))
end

local function createHeader(parent)
	local header = CreateFrame("Frame", nil, parent)
	header:SetPoint("TOPLEFT", 18, -18)
	header:SetPoint("TOPRIGHT", -18, -18)
	header:SetHeight(70)

	local logo = Theme.CreatePanel(header)
	logo:SetSize(60, 60)
	logo:SetPoint("LEFT", 0, 0)
	logo:SetBackdropBorderColor(unpack(Theme.colors.gold))
	local logoText = Theme.CreateText(logo, "GameFontNormalLarge", Theme.colors.gold)
	logoText:SetPoint("CENTER")
	logoText:SetText("TIA")
	header.Logo = logo

	header.Title = Theme.CreateText(header, "GameFontNormalLarge", Theme.colors.gold)
	header.Title:SetPoint("TOPLEFT", logo, "TOPRIGHT", 12, -2)
	header.Title:SetText(Config.DISPLAY_NAME)

	header.Guild = Theme.CreateText(header, "GameFontHighlight", Theme.colors.text)
	header.Guild:SetPoint("TOPLEFT", header.Title, "BOTTOMLEFT", 0, -6)

	header.Character = Theme.CreateText(header, "GameFontHighlight", Theme.colors.text)
	header.Character:SetPoint("TOPLEFT", header.Guild, "BOTTOMLEFT", 0, -4)

	header.Sync = Theme.CreateText(header, "GameFontHighlightSmall", Theme.colors.textMuted)
	header.Sync:SetPoint("TOPRIGHT", -30, -4)
	header.Sync:SetJustifyH("RIGHT")
	header.Sync:SetText("Sync: not available yet (planned for Phase 4)")

	local divider = Theme.CreateDivider(parent)
	divider:SetPoint("TOPLEFT", header, "BOTTOMLEFT", 0, -6)
	divider:SetPoint("TOPRIGHT", header, "BOTTOMRIGHT", 0, -6)
	header.Divider = divider

	return header
end

local function createTabBar(parent, anchor)
	local bar = CreateFrame("Frame", nil, parent)
	bar:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -8)
	bar:SetPoint("TOPRIGHT", anchor, "BOTTOMRIGHT", 0, -8)
	bar:SetHeight(26)

	local previous
	for _, info in ipairs(Config.TABS) do
		local button = Theme.CreateTabButton(bar, info.label)
		if previous then
			button:SetPoint("LEFT", previous, "RIGHT", 4, 0)
		else
			button:SetPoint("LEFT", 0, 0)
		end
		button.tooltip = ("%s (planned for Phase %d)"):format(info.label, info.phase)
		local key = info.key
		button:SetScript("OnClick", function()
			showTab(key)
		end)
		tabButtons[key] = button
		previous = button
	end
	return bar
end

local function createContent(parent, anchor)
	local content = Theme.CreatePanel(parent)
	content:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -8)
	content:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", -18, 44)

	content.Title = Theme.CreateText(content, "GameFontNormalLarge", Theme.colors.gold)
	content.Title:SetPoint("TOPLEFT", 16, -16)

	content.Body = Theme.CreateText(content, "GameFontHighlight", Theme.colors.text)
	content.Body:SetPoint("TOPLEFT", content.Title, "BOTTOMLEFT", 0, -10)
	content.Body:SetPoint("RIGHT", content, "RIGHT", -16, 0)
	content.Body:SetJustifyH("LEFT")
	content.Body:SetJustifyV("TOP")

	return content
end

local function createFooter(parent)
	local footer = Theme.CreateText(parent, "GameFontHighlightSmall", Theme.colors.textMuted)
	footer:SetPoint("BOTTOMLEFT", 20, 18)
	footer:SetPoint("BOTTOMRIGHT", -20, 18)
	footer:SetJustifyH("LEFT")
	footer:SetText(("v%s  |  schema %s  |  Data is stored only on this computer. Members who are offline cannot receive updates."):format(
		ns.version,
		ns.SafeText(ns.db and ns.db.schemaVersion)
	))
	return footer
end

local function create()
	frame = CreateFrame("Frame", Config.MAIN_WINDOW_NAME, UIParent, "BackdropTemplate")
	frame:SetSize(Config.WINDOW_WIDTH, Config.WINDOW_HEIGHT)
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

	local close = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
	close:SetPoint("TOPRIGHT", -6, -6)
	close:SetScript("OnClick", function()
		MainWindow.Hide()
	end)

	frame.Header = createHeader(frame)
	frame.TabBar = createTabBar(frame, frame.Header.Divider)
	frame.Content = createContent(frame, frame.TabBar)
	frame.Footer = createFooter(frame)

	frame:SetScript("OnShow", function()
		ns.SafeCall("window refresh", MainWindow.RefreshHeader)
		requestRoster()
	end)

	-- Escape closes the window: Blizzard's CloseSpecialWindows hides every frame named here.
	if type(UISpecialFrames) == "table" then
		table.insert(UISpecialFrames, Config.MAIN_WINDOW_NAME)
	else
		ns.Debug("UISpecialFrames not available; Escape will not close the window.")
	end

	showTab(selectedTab or Config.TABS[1].key)
end

function MainWindow.Show()
	if not ns.state.loaded then
		ns.Warn("Still loading; try again in a moment.")
		return
	end
	if not frame then
		if not ns.SafeCall("creating the main window", create) then
			frame = nil
			return
		end
	end
	frame:Show()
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

local function refreshIfShown()
	if frame and frame:IsShown() then
		MainWindow.RefreshHeader()
	end
end

ns.On("GUILD_ROSTER_UPDATE", refreshIfShown)
ns.On("PLAYER_GUILD_UPDATE", refreshIfShown)
