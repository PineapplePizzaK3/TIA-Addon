local _, ns = ...

-- Overview tab. Guild name, ranks and counts come from the game API (GuildInfo); the latest
-- announcements and upcoming events are guild data shared between members (see README).
local Theme = ns.Theme
local Components = ns.Components
local Util = ns.Util

local Dashboard = {}
ns.Dashboard = Dashboard

local CARD_WIDTH = 202
local CARD_GAP = 8
local PANEL_LINES = 5

local PRIORITY_COLORS = { Urgent = "ffff5555", Important = "ffffb347", Normal = Theme.textHex }

-- One line of a panel: single line, cut with "...", and the full text in a tooltip. `line:SetText`
-- takes the same arguments as a font string.
local function createLine(panel, index)
	local line = CreateFrame("Button", nil, panel)
	line:SetHeight(16)
	line:SetPoint("TOPLEFT", panel.Divider, "BOTTOMLEFT", 0, -6 - (index - 1) * 18)
	line:SetPoint("RIGHT", panel, "RIGHT", -12, 0)
	line.Text = Theme.SingleLine(Theme.CreateText(line, Theme.fonts.small, Theme.colors.text))
	line.Text:SetPoint("LEFT", 0, 0)
	line.Text:SetPoint("RIGHT", 0, 0)
	line.Text:SetJustifyH("LEFT")
	line:SetScript("OnEnter", function(self)
		Components.ShowTooltip(self, "ANCHOR_CURSOR")
	end)
	line:SetScript("OnLeave", Components.HideTooltip)
	function line:SetText(text)
		self.Text:SetText(text)
		if text and text ~= "" then
			Components.SetTooltip(self, text)
		else
			self.tooltipTitle = nil
		end
	end
	return line
end

local function createLines(panel)
	local lines = {}
	for index = 1, PANEL_LINES do
		lines[index] = createLine(panel, index)
	end
	return lines
end

local function createListPanel(page, title)
	local panel = Components.CreatePanel(page, title)
	panel.Lines = createLines(panel)
	panel.State = Components.CreateStateMessage(panel, { compact = true })
	panel.State:SetPoint("TOPLEFT", panel.Divider, "BOTTOMLEFT", 0, -4)
	panel.State:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -8, 8)
	return panel
end

function Dashboard.Create(page)
	Components.CreateModuleHeading(page, "Overview", "Your guild at a glance. Counts come from the game; announcements and events are shared by members.")

	page.Stats = CreateFrame("Frame", nil, page)
	page.Stats:SetHeight(62)
	page.Cards = {}
	local previous
	for _, key in ipairs({ "guild", "members", "online", "rank" }) do
		local labels = { guild = "Guild", members = "Members", online = "Online now", rank = "Your rank" }
		local card = Components.CreateStatCard(page.Stats, labels[key], CARD_WIDTH)
		if previous then
			card:SetPoint("LEFT", previous, "RIGHT", CARD_GAP, 0)
		else
			card:SetPoint("TOPLEFT", page.Stats, "TOPLEFT", 0, 0)
		end
		page.Cards[key] = card
		previous = card
	end

	page.Announcements = createListPanel(page, "Latest announcements")
	page.Events = createListPanel(page, "Upcoming events")

	-- Trust and sync warnings (see trustNotice). Empty when there is nothing to warn about.
	local notice = Components.CreatePanel(page, "Notices")
	page.Notice = Theme.LimitLines(Theme.CreateText(notice, Theme.fonts.small, Theme.colors.warning), 2)
	page.Notice:SetPoint("TOPLEFT", notice.Divider, "BOTTOMLEFT", 0, -6)
	page.Notice:SetPoint("RIGHT", notice, "RIGHT", -12, 0)
	page.Notice:SetJustifyH("LEFT")
	page.Notice:SetJustifyV("TOP")
	page.NoticePanel = notice

	ns.Layout.Arrange(page, "overview", {
		stats = page.Stats,
		announcements = page.Announcements,
		events = page.Events,
		notice = notice,
	}, Theme.spacing.headingHeight)
end

local function refreshCards(page)
	local guild = ns.GuildInfo.Get()
	local cards = page.Cards

	if not guild.inGuild then
		cards.guild:SetValue("Not in a guild", "muted")
		cards.members:SetValue("-", "muted")
		cards.online:SetValue("-", "muted")
		cards.rank:SetValue("-", "muted")
		return
	end

	if guild.loading then
		cards.guild:SetValue("Loading...", "muted")
		cards.rank:SetValue("Loading...", "muted")
	else
		cards.guild:SetValue(guild.name)
		cards.rank:SetValue(guild.rankName or "?")
	end

	if guild.total then
		cards.members:SetValue(tostring(guild.total))
		cards.online:SetValue(guild.online and tostring(guild.online) or "?")
	else
		cards.members:SetValue("Loading...", "muted")
		cards.online:SetValue("Loading...", "muted")
	end
end

local function refreshAnnouncements(panel)
	local list = ns.Announcements.List()
	for index, line in ipairs(panel.Lines) do
		local item = list[index]
		if item then
			local color = PRIORITY_COLORS[item.priority] or Theme.textHex
			line:SetText(("|c%s[%s]|r %s  %s"):format(color, item.priority, item.title, Theme.Muted(Util.FormatDate(item.createdAt) .. ", " .. item.author)))
		else
			line:SetText("")
		end
	end
	if #list == 0 then
		panel.State:SetState("empty", "No announcements", "Nothing posted yet, or no officer announcement has reached this computer. Offline officers cannot send updates.")
		panel.State:Show()
	else
		panel.State:Hide()
	end
end

local function refreshEvents(panel)
	local list = ns.Events.List()
	for index, line in ipairs(panel.Lines) do
		local item = list[index]
		if item then
			local counts = ns.Events.Counts(item.id)
			local capacity = item.maxParticipants > 0 and ("%d/%d"):format(counts.total, item.maxParticipants) or tostring(counts.total)
			local status = item.status == "cancelled" and "|cffff5555CANCELLED|r " or ""
			line:SetText(("%s%s%s  %s"):format(status, Theme.Accent(Util.FormatDateTime(item.startsAt)), "  " .. item.title, Theme.Muted(capacity .. " signed up")))
		else
			line:SetText("")
		end
	end
	if #list == 0 then
		panel.State:SetState("empty", "No upcoming events", "Officers can create events in the Events tab.")
		panel.State:Show()
	else
		panel.State:Hide()
	end
end

local function trustNotice()
	local guild = ns.GuildInfo.Get()
	if not guild.inGuild then
		return ""
	end
	if not ns.Sync.IsEnabled() then
		return "Sync is switched off on this computer: you will not receive or send guild data."
	end
	if ns.Permissions.SelfConsistency() == "mismatch" then
		return "Other members may ignore your officer changes: ask the guild master to set the officer rank (Administration)."
	end
	if ns.Permissions.TrustMode() == "default" then
		return "Officer data is accepted from the top two guild ranks. The guild master can confirm the officer rank in Administration."
	end
	return ""
end

function Dashboard.Refresh(page)
	refreshCards(page)
	refreshAnnouncements(page.Announcements)
	refreshEvents(page.Events)
	local notice = trustNotice()
	page.Notice:SetText(notice)
	if notice == "" then
		page.Notice:SetText(Theme.Muted("Nothing to report."))
		Theme.SetTextColor(page.Notice, Theme.colors.textMuted)
	else
		Theme.SetTextColor(page.Notice, Theme.colors.warning)
	end
end

ns.Navigation.RegisterModule("overview", Dashboard)
