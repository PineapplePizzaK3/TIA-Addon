local _, ns = ...

-- Overview tab. Guild name, ranks and counts come from the game API (GuildInfo).
-- Announcements and events have no storage yet, so they show honest empty states.
local Components = ns.Components

local Dashboard = {}
ns.Dashboard = Dashboard

local CARD_WIDTH = 202
local CARD_GAP = 8

function Dashboard.Create(page)
	local heading = Components.CreateModuleHeading(page, "Overview", "Your guild at a glance. Counts come from the game; the rest fills in over the next phases.")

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

	local announcements = Components.CreatePanel(page, "Latest announcements")
	announcements:SetPoint("TOPLEFT", page.Cards.guild, "BOTTOMLEFT", 0, -10)
	announcements:SetSize(414, 160)
	announcements.State = Components.CreateStateMessage(announcements, { compact = true })
	announcements.State:SetPoint("TOPLEFT", announcements.Divider, "BOTTOMLEFT", 0, -4)
	announcements.State:SetPoint("BOTTOMRIGHT", announcements, "BOTTOMRIGHT", -8, 8)
	announcements.State:SetState("empty", "No announcements yet", "Officer announcements will appear here once the Announcements tab is built (Phase 5).")
	page.Announcements = announcements

	local events = Components.CreatePanel(page, "Upcoming events")
	events:SetPoint("LEFT", announcements, "RIGHT", CARD_GAP, 0)
	events:SetSize(414, 160)
	events.State = Components.CreateStateMessage(events, { compact = true })
	events.State:SetPoint("TOPLEFT", events.Divider, "BOTTOMLEFT", 0, -4)
	events.State:SetPoint("BOTTOMRIGHT", events, "BOTTOMRIGHT", -8, 8)
	events.State:SetState("empty", "No events scheduled", "Guild events with sign-ups will appear here once the Events tab is built (Phase 5).")
	page.Events = events

	local links = Components.CreatePanel(page, "Quick links")
	links:SetPoint("TOPLEFT", announcements, "BOTTOMLEFT", 0, -10)
	links:SetPoint("RIGHT", page, "RIGHT", 0, 0)
	links:SetHeight(86)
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
				button:SetPoint("TOPLEFT", links.Divider, "BOTTOMLEFT", 0, -10)
			end
			previousButton = button
		end
	end
	page.Links = links
end

function Dashboard.Refresh(page)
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

ns.Navigation.RegisterModule("overview", Dashboard)
