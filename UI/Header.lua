local _, ns = ...

-- Window header: logo placeholder, title, guild line, current character, sync and access status.
local Config = ns.Config
local Theme = ns.Theme
local Components = ns.Components

local Header = {}
ns.Header = Header

local colors = Theme.colors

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

function Header.Create(parent)
	local header = CreateFrame("Frame", nil, parent)
	header:SetPoint("TOPLEFT", 18, -18)
	header:SetPoint("TOPRIGHT", -18, -18)
	header:SetHeight(70)

	-- Placeholder until the guild has a real logo texture to ship.
	local logo = Theme.CreatePanel(header)
	logo:SetSize(60, 60)
	logo:SetPoint("LEFT", 0, 0)
	logo:SetBackdropBorderColor(unpack(colors.gold))
	local logoText = Theme.CreateText(logo, "GameFontNormalLarge", colors.gold)
	logoText:SetPoint("CENTER")
	logoText:SetText("TIA")
	Components.SetTooltip(logo, "Guild logo", "Placeholder. A guild crest can replace this later.")
	logo:EnableMouse(true)
	logo:SetScript("OnEnter", function(self)
		Components.ShowTooltip(self)
	end)
	logo:SetScript("OnLeave", Components.HideTooltip)
	header.Logo = logo

	header.Title = Theme.CreateText(header, "GameFontNormalLarge", colors.gold)
	header.Title:SetPoint("TOPLEFT", logo, "TOPRIGHT", 12, -2)
	header.Title:SetText(Config.DISPLAY_NAME)

	header.Guild = Theme.CreateText(header, "GameFontHighlight", colors.text)
	header.Guild:SetPoint("TOPLEFT", header.Title, "BOTTOMLEFT", 0, -6)

	header.Character = Theme.CreateText(header, "GameFontHighlight", colors.text)
	header.Character:SetPoint("TOPLEFT", header.Guild, "BOTTOMLEFT", 0, -4)

	header.Sync = Components.CreateStatusIndicator(header, "inactive", "Sync: not available yet")
	header.Sync:SetPoint("TOPRIGHT", -30, -4)
	header.Sync:EnableMouse(true)
	Components.SetTooltip(header.Sync, "Sync", {
		"Guild data sharing between members is planned for Phase 4.",
		"Until then every install only shows what the game reports about the guild.",
	})
	header.Sync:SetScript("OnEnter", function(self)
		Components.ShowTooltip(self)
	end)
	header.Sync:SetScript("OnLeave", Components.HideTooltip)

	header.Access = Components.CreateStatusIndicator(header, "inactive", "")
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

function Header.Refresh(header)
	local _, classFile = UnitClass("player")
	local className = UnitClass("player")
	local level = UnitLevel("player")
	local name = Theme.ClassColored(playerFullName(), classFile)

	local guild = ns.GuildInfo.Get()
	local rank = guild.rankName and ("  " .. Theme.Gold(guild.rankName)) or ""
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
		header.Guild:SetText(("%s%s"):format(Theme.Gold("<" .. guild.name .. ">"), counts))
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
