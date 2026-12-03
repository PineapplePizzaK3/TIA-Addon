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

local function createLines(panel)
	local lines = {}
	for index = 1, PANEL_LINES do
		local line = Theme.CreateText(panel, "GameFontHighlightSmall", Theme.colors.text)
		line:SetPoint("TOPLEFT", panel.Divider, "BOTTOMLEFT", 0, -6 - (index - 1) * 18)
		line:SetPoint("RIGHT", panel, "RIGHT", -12, 0)
		line:SetJustifyH("LEFT")
		lines[index] = line
	end
	return lines
end

local function createListPanel(page, title, anchor, relativeTo)
	local panel = Components.CreatePanel(page, title)
	panel:SetSize(417, 150)
	if relativeTo then
		panel:SetPoint("LEFT", relativeTo, "RIGHT", CARD_GAP, 0)
	else
		panel:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -10)
	end
	panel.Lines = createLines(panel)
	panel.State = Components.CreateStateMessage(panel, { compact = true })
	panel.State:SetPoint("TOPLEFT", panel.Divider, "BOTTOMLEFT", 0, -4)
	panel.State:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -8, 8)
	return panel
end

function Dashboard.Create(page)
	local heading = Components.CreateModuleHeading(page, "Overview", "Your guild at a glance. Counts come from the game; announcements and events are shared by members.")

	page.Cards = {}
	local previous
	for _, key in ipairs({ "guild", "members", "online", "rank" }) do
		local labels = { guild = "Guild", members = "Members", online = "Online now", rank = "Your rank" }
		local card = Components.CreateStatCard(page, labels[key], CARD_WIDTH)
		if previous then
			card:SetPoint("LEFT", previous, "RIGHT", CARD_GAP, 0)
		else
			card:SetPoint("TOPLEFT", heading.Divider, "BOTTOMLEFT", 0, -10)
		end
		page.Cards[key] = card
		previous = card
	end

	page.Announcements = createListPanel(page, "Latest announcements", page.Cards.guild)
	page.Events = createListPanel(page, "Upcoming events", page.Cards.guild, page.Announcements)

	local links = Components.CreatePanel(page, "Quick links")
	links:SetPoint("TOPLEFT", page.Announcements, "BOTTOMLEFT", 0, -10)
	links:SetPoint("RIGHT", page, "RIGHT", 0, 0)
	links:SetHeight(96)
	local previousButton
	for _, info in ipairs(ns.Config.TABS) do
		if info.key ~= "overview" then
			local key = info.key
			local button = Components.CreateButton(links, info.label, {
				width = 114,
				tooltip = info.label,
				tooltipLines = info.description,
				onClick = function()
					ns.Navigation.Show(key)
				end,
			})
			if previousButton then
				button:SetPoint("LEFT", previousButton, "RIGHT", 6, 0)
			else
				button:SetPoint("TOPLEFT", links.Divider, "BOTTOMLEFT", 0, -8)
			end
			previousButton = button
		end
	end
	page.Notice = Theme.CreateText(links, "GameFontHighlightSmall", Theme.colors.warning)
	page.Notice:SetPoint("BOTTOMLEFT", 12, 8)
	page.Notice:SetPoint("RIGHT", links, "RIGHT", -12, 0)
	page.Notice:SetJustifyH("LEFT")
	page.Links = links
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
			line:SetText(("%s%s%s  %s"):format(status, Theme.Gold(Util.FormatDateTime(item.startsAt)), "  " .. item.title, Theme.Muted(capacity .. " signed up")))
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
	page.Notice:SetText(trustNotice())
end

ns.Navigation.RegisterModule("overview", Dashboard)
