local _, ns = ...

-- Window header: logo placeholder, title, guild line, current character, sync and access status.
local Config = ns.Config
local Theme = ns.Theme
local Components = ns.Components

local Header = {}
ns.Header = Header

local colors = Theme.colors

function Header.Create(parent)
	local spacing = Theme.spacing
	local header = CreateFrame("Frame", nil, parent)
	header:SetPoint("TOPLEFT", spacing.windowPadding, -spacing.windowPadding)
	header:SetPoint("TOPRIGHT", -spacing.windowPadding, -spacing.windowPadding)
	header:SetHeight(spacing.headerHeight)

	-- Placeholder until the guild has a real logo texture to ship.
	local logo = Theme.CreatePanel(header)
	logo:SetSize(spacing.logoSize, spacing.logoSize)
	logo:SetPoint("LEFT", 0, 0)
	logo:SetBackdropBorderColor(unpack(colors.accent))
	local logoText = Theme.CreateText(logo, Theme.fonts.large, colors.accent)
	logoText:SetPoint("CENTER")
	logoText:SetText(ns.Layout.settings.header.logoText)
	Components.SetTooltip(logo, "Guild logo", "Placeholder. A guild crest can replace this later.")
	logo:EnableMouse(true)
	logo:SetScript("OnEnter", function(self)
		Components.ShowTooltip(self)
	end)
	logo:SetScript("OnLeave", Components.HideTooltip)
	header.Logo = logo

	local buttons = ns.Layout.HeaderButtons()
	local textWidth = buttons.textWidth

	header.Title = Theme.SingleLine(Theme.CreateText(header, Theme.fonts.large, colors.accent))
	header.Title:SetPoint("TOPLEFT", logo, "TOPRIGHT", 12, -2)
	header.Title:SetWidth(textWidth)
	header.Title:SetJustifyH("LEFT")
	header.Title:SetText(Config.DISPLAY_NAME)

	header.Guild = Theme.SingleLine(Theme.CreateText(header, Theme.fonts.body, colors.text))
	header.Guild:SetPoint("TOPLEFT", header.Title, "BOTTOMLEFT", 0, -6)
	header.Guild:SetWidth(textWidth)
	header.Guild:SetJustifyH("LEFT")

	header.Character = Theme.SingleLine(Theme.CreateText(header, Theme.fonts.body, colors.text))
	header.Character:SetPoint("TOPLEFT", header.Guild, "BOTTOMLEFT", 0, -4)
	header.Character:SetWidth(textWidth)
	header.Character:SetJustifyH("LEFT")

	header.Sync = Components.CreateStatusIndicator(header, "inactive", "Sync: starting")
	header.Sync.maxWidth = ns.Layout.HEADER_STATUS_WIDTH
	header.Sync:SetPoint("TOPRIGHT", -buttons.statusInset, -4)
	header.Sync:EnableMouse(true)
	Components.SetTooltip(header.Sync, "Sync", "Guild data sharing between members who are online.")
	header.Sync:SetScript("OnEnter", function(self)
		Components.ShowTooltip(self)
	end)
	header.Sync:SetScript("OnLeave", Components.HideTooltip)

	header.Access = Components.CreateStatusIndicator(header, "inactive", "")
	header.Access.maxWidth = ns.Layout.HEADER_STATUS_WIDTH
	header.Access:SetPoint("TOPRIGHT", header.Sync, "BOTTOMRIGHT", 0, -6)
	header.Access:EnableMouse(true)
	header.Access:SetScript("OnEnter", function(self)
		Components.ShowTooltip(self)
	end)
	header.Access:SetScript("OnLeave", Components.HideTooltip)

	header.Divider = Theme.CreateDivider(parent)
	header.Divider:SetPoint("TOPLEFT", header, "BOTTOMLEFT", 0, -6)
	header.Divider:SetPoint("TOPRIGHT", header, "BOTTOMRIGHT", 0, -6)

	return header
end

local SYNC_LOOK = {
	idle = { "ok", "Sync: ready", "Shares guild data with members who are online and have the addon." },
	queued = { "warning", "Sync: sending", "Messages are waiting to be sent." },
	restricted = { "warning", "Sync: paused", "InChatMessagingLockdown is active. Sync resumes when the game allows addon messages again. (The AreOutgoing…Restricted flag alone does not pause sync.)" },
	off = { "inactive", "Sync: off", "Sync is switched off on this computer. An officer can turn it on in Administration." },
	noguild = { "inactive", "Sync: no guild", "Join the guild to share data." },
}

function Header.RefreshSync(header)
	local status = ns.Sync.GetStatus()
	local look = SYNC_LOOK[status.state] or SYNC_LOOK.off
	header.Sync:SetStatus(look[1], look[2])
	local lines = { look[3] }
	if status.lastSyncAt > 0 then
		lines[#lines + 1] = "Last data received " .. ns.Util.FormatRelative(status.lastSyncAt - ns.Util.Now()) .. "."
	else
		lines[#lines + 1] = "No data received from other members yet."
	end
	lines[#lines + 1] = "Offline members cannot receive updates; they catch up when they next log in."
	Components.SetTooltip(header.Sync, "Sync", lines)
end

function Header.Refresh(header)
	Header.RefreshSync(header)
	local _, classFile = UnitClass("player")
	local className = UnitClass("player")
	local level = UnitLevel("player")
	local name = Theme.ClassColored(ns.Roster.PlayerName(), classFile)

	local guild = ns.GuildInfo.Get()
	local rank = guild.rankName and ("  " .. Theme.Accent(guild.rankName)) or ""
	header.Character:SetText(("%s%s  %s"):format(name, rank, Theme.Muted(("Level %s %s"):format(ns.SafeText(level), ns.SafeText(className, "")))))

	if not guild.inGuild then
		header.Guild:SetText(Theme.Muted(("Not in a guild. Guild features need you to be in %s."):format(Config.GUILD_NAME)))
	elseif guild.loading then
		header.Guild:SetText(Theme.Muted("Guild data loading..."))
	else
		local counts = ""
		if guild.total then
			counts = Theme.Muted(("  %d members, %s online"):format(guild.total, ns.SafeText(guild.online, "?")))
		end
		header.Guild:SetText(("%s%s"):format(Theme.Accent("<" .. guild.name .. ">"), counts))
	end

	local label, kind = ns.Permissions.Label()
	header.Access:SetStatus(kind, label)
	local state, source = ns.Permissions.GetState()
	if state == "officer" then
		Components.SetTooltip(header.Access, "Officer view", {
			"Detected through the game's own permission check: " .. tostring(source) .. ".",
			"This only decides which controls you see on this computer.",
		})
	elseif state == "member" then
		Components.SetTooltip(header.Access, "Member view", "Officer controls are hidden because the game reports no officer permission.")
	elseif state == "unknown" then
		Components.SetTooltip(header.Access, "Permissions unverified", "The permission checks gave no answer. Type /tia diag and report it.")
	else
		Components.SetTooltip(header.Access, "Not in a guild", "Join the guild to use guild features.")
	end
end
