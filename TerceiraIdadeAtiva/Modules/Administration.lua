local _, ns = ...

-- Administration tab (officers): sync status and control, how officer data is trusted,
-- local data tools and diagnostics. Hiding this tab from members is UI access only;
-- what members can actually change is enforced in Database/Collections.lua.
local Theme = ns.Theme
local Components = ns.Components
local Forms = ns.Forms
local Util = ns.Util
local colors = Theme.colors

local Tab = {}
ns.AdministrationTab = Tab

local STATE_TEXT = {
	idle = "|cff55cc66Ready|r",
	queued = "|cffffb347Sending...|r",
	restricted = "|cffffb347Paused: the game blocks addon messages right now (combat or instance)|r",
	off = "|cffff5555Switched off on this computer|r",
	noguild = "Not in a guild",
}

local MODE_TEXT = {
	cutoff = "Rank limit set by the guild master (most reliable)",
	flags = "Read from the game's rank permissions (unverified)",
	default = "Assumed: the top two ranks are officers (please confirm)",
}

local function keyValues(panel, keys, anchor, labelWidth)
	panel.Rows = {}
	local previous = anchor
	for _, key in ipairs(keys) do
		local row = Components.CreateKeyValue(panel, key, labelWidth or 130)
		row:SetPoint("TOPLEFT", previous, "BOTTOMLEFT", 0, previous == anchor and -8 or -2)
		row:SetPoint("RIGHT", panel, "RIGHT", -12, 0)
		panel.Rows[key] = row
		previous = row
	end
	return previous
end

-- Sync ----------------------------------------------------------------------------------------------

local function createSync(page, parent)
	local panel = Components.CreatePanel(parent, "Synchronisation")
	panel:SetPoint("TOPLEFT", 0, 0)
	panel:SetSize(410, 190)

	keyValues(panel, { "Status", "Members online with the addon", "Last data received", "Waiting to send", "Messages" }, panel.Divider, 190)

	panel.SyncNow = Components.CreateButton(panel, "Sync now", {
		width = 100,
		tooltip = "Sync now",
		tooltipLines = "Asks online members to compare data with you. Offline members cannot answer.",
	})
	panel.SyncNow:SetPoint("BOTTOMLEFT", 12, 34)
	panel.SyncNow.onClick = function()
		local ok, reason = ns.Sync.SyncNow()
		panel.Feedback:Set(ok and "ok" or "error", ok and "Sync request sent." or reason)
		Tab.Refresh(page)
	end
	panel.Toggle = Components.CreateButton(panel, "Turn off", { width = 100 })
	panel.Toggle:SetPoint("LEFT", panel.SyncNow, "RIGHT", 6, 0)
	panel.Toggle.onClick = function()
		ns.db.settings.syncEnabled = not ns.Sync.IsEnabled()
		panel.Feedback:Set("ok", ns.Sync.IsEnabled() and "Sync is on." or "Sync is off: nothing is sent or accepted.")
		if ns.Sync.IsEnabled() then
			ns.Sync.SendHello()
		end
		Tab.Refresh(page)
	end
	panel.Feedback = Forms.CreateFeedback(panel)
	panel.Feedback:SetPoint("BOTTOMLEFT", 12, 12)
	panel.Feedback:SetPoint("RIGHT", panel, "RIGHT", -12, 0)
	return panel
end

local function refreshSync(panel)
	local status = ns.Sync.GetStatus()
	local rows = panel.Rows
	rows.Status:SetValue(STATE_TEXT[status.state] or status.state)
	rows["Members online with the addon"]:SetValue(tostring(status.peers))
	rows["Last data received"]:SetValue(status.lastSyncAt > 0 and Util.FormatRelative(status.lastSyncAt - Util.Now()) or "never")
	rows["Waiting to send"]:SetValue(tostring(status.queued))
	local stats = status.stats
	rows.Messages:SetValue(("%d sent, %d received, %d applied, %d rejected"):format(stats.sent, stats.received, stats.applied, stats.rejected))
	panel.Toggle:SetLabel(ns.Sync.IsEnabled() and "Turn off" or "Turn on")
	panel.SyncNow:SetDisabledState(status.state == "off" or status.state == "noguild", "Sync is off or you are not in a guild.")
end

-- Officer rank --------------------------------------------------------------------------------------

local function rankValues()
	local values = {}
	for _, rank in ipairs(ns.Permissions.RankList()) do
		values[#values + 1] = { value = rank.index, label = rank.name .. " and above" }
	end
	if #values == 0 then
		values[1] = { value = 0, label = "(ranks unavailable)" }
	end
	return values
end

local function createOfficerRank(page, parent, anchor)
	local panel = Components.CreatePanel(parent, "Who counts as officer")
	panel:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -8)
	panel:SetPoint("BOTTOMRIGHT", parent, "BOTTOMLEFT", 410, 0)

	panel.Info = Theme.CreateText(panel, "GameFontHighlightSmall", colors.textMuted)
	panel.Info:SetPoint("TOPLEFT", panel.Divider, "BOTTOMLEFT", 0, -6)
	panel.Info:SetPoint("RIGHT", panel, "RIGHT", -12, 0)
	panel.Info:SetJustifyH("LEFT")
	panel.Info:SetJustifyV("TOP")
	panel.Info:SetHeight(48)
	panel.Info:SetText("Other members' computers accept officer data (announcements, events, templates) only from ranks they believe are officers. Addon messages cannot prove who sent them, so this decision uses the guild roster. The guild master sets the limit here.")

	local last = keyValues(panel, { "Trust mode", "Your account" }, panel.Info, 90)
	panel.Rows["Trust mode"]:SetHeight(18)

	panel.Rank = Forms.CreateCycle(panel, { width = 200, prefix = "Officers: ", values = rankValues() })
	panel.Rank:SetPoint("TOPLEFT", last, "BOTTOMLEFT", 0, -8)
	panel.Apply = Components.CreateButton(panel, "Apply", { width = 70 })
	panel.Apply:SetPoint("LEFT", panel.Rank, "RIGHT", 6, 0)
	panel.Apply.onClick = function()
		local _, reason = ns.GuildSettings.SetOfficerCutoff(panel.Rank:GetValue())
		panel.Feedback:Set(reason and "error" or "ok", reason or "Saved and shared with online members.")
		Tab.Refresh(page)
	end
	panel.Clear = Components.CreateButton(panel, "Clear", { width = 60 })
	panel.Clear:SetPoint("LEFT", panel.Apply, "RIGHT", 4, 0)
	panel.Clear.onClick = function()
		local _, reason = ns.GuildSettings.ClearOfficerCutoff()
		panel.Feedback:Set(reason and "error" or "ok", reason or "Limit removed.")
		Tab.Refresh(page)
	end
	panel.Feedback = Forms.CreateFeedback(panel)
	panel.Feedback:SetPoint("TOPLEFT", panel.Rank, "BOTTOMLEFT", 0, -6)
	panel.Feedback:SetPoint("RIGHT", panel, "RIGHT", -12, 0)
	return panel
end

local function refreshOfficerRank(panel)
	local mode = ns.Permissions.TrustMode()
	panel.Rows["Trust mode"]:SetValue(MODE_TEXT[mode])
	local consistency = ns.Permissions.SelfConsistency()
	local text = "Other members will accept your officer changes."
	if consistency == "mismatch" then
		text = "|cffff5555Other members may REJECT your changes: set the officer rank.|r"
	elseif consistency == "unknown" then
		text = "Not in the roster yet."
	end
	panel.Rows["Your account"]:SetValue(text)
	panel.Rank:SetValues(rankValues(), true)
	local cutoff = ns.Permissions.GetOfficerCutoff()
	if cutoff then
		panel.Rank:SetValue(cutoff)
	end
	local isLeader = ns.Permissions.IsLeader()
	local reason = "Only the guild master can change this."
	panel.Apply:SetDisabledState(not isLeader, reason)
	panel.Clear:SetDisabledState(not isLeader or not cutoff, isLeader and "No limit is set." or reason)
end

-- Peers ------------------------------------------------------------------------------------------------

local function createPeers(page, parent)
	local panel = Components.CreatePanel(parent, "Members seen online with the addon")
	panel:SetPoint("TOPLEFT", parent, "TOPLEFT", 418, 0)
	panel:SetPoint("RIGHT", parent, "RIGHT", 0, 0)
	panel:SetHeight(168)
	panel.List = Forms.CreateList(panel, {
		{ label = "Member", width = 200 },
		{ label = "Last heard" },
	}, { rowHeight = 18, visibleRows = 4 })
	panel.List:SetPoint("TOPLEFT", panel.Divider, "BOTTOMLEFT", 0, -4)
	panel.List:SetPoint("RIGHT", panel, "RIGHT", -12, 0)
	panel.List:SetEmptyState("empty", "Nobody heard yet", "Members appear once their addon talks to yours.")
	return panel
end

local function refreshPeers(panel)
	local rows = {}
	local now = Util.Now()
	for _, peer in ipairs(ns.Sync.GetPeers()) do
		rows[#rows + 1] = { key = peer.name, cells = { peer.name, Util.FormatRelative(peer.seenAt - now) } }
	end
	panel.List:SetData(rows)
end

-- Data and tools ------------------------------------------------------------------------------------------

local function createTools(page, parent, anchor)
	local panel = Components.CreatePanel(parent, "Data and tools")
	panel:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -8)
	panel:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", 0, 0)

	panel.Counts = Theme.CreateText(panel, "GameFontHighlightSmall", colors.text)
	panel.Counts:SetPoint("TOPLEFT", panel.Divider, "BOTTOMLEFT", 0, -6)
	panel.Counts:SetPoint("RIGHT", panel, "RIGHT", -12, 0)
	panel.Counts:SetJustifyH("LEFT")
	panel.Counts:SetJustifyV("TOP")
	panel.Counts:SetHeight(30)

	panel.Rejected = Theme.CreateText(panel, "GameFontHighlightSmall", colors.textMuted)
	panel.Rejected:SetPoint("TOPLEFT", panel.Counts, "BOTTOMLEFT", 0, -6)
	panel.Rejected:SetPoint("RIGHT", panel, "RIGHT", -12, 0)
	panel.Rejected:SetJustifyH("LEFT")
	panel.Rejected:SetJustifyV("TOP")
	panel.Rejected:SetHeight(48)

	panel.Diag = Components.CreateButton(panel, "Diagnostics", {
		width = 100,
		tooltip = "Diagnostics",
		tooltipLines = "Prints client and API checks to chat (same as /tia diag).",
	})
	panel.Diag:SetPoint("TOPLEFT", panel.Rejected, "BOTTOMLEFT", 0, -8)
	panel.Diag.onClick = function()
		ns.Diagnostics.Run()
	end
	panel.Ping = Components.CreateButton(panel, "Ping", {
		width = 70,
		tooltip = "Ping",
		tooltipLines = "Sends one test message to the guild (same as /tia ping).",
	})
	panel.Ping:SetPoint("LEFT", panel.Diag, "RIGHT", 6, 0)
	panel.Ping.onClick = function()
		ns.Diagnostics.Ping()
	end
	panel.Debug = Forms.CreateToggle(panel, "Debug messages", {
		onChange = function(checked)
			ns.db.settings.debug = checked
		end,
	})
	panel.Debug:SetPoint("LEFT", panel.Ping, "RIGHT", 12, 0)

	panel.Clear = Forms.CreateConfirmButton(panel, "Clear synced data on this computer", {
		width = 240,
		confirmLabel = "Click again to erase",
		tooltip = "Clear synced data",
		tooltipLines = {
			"Removes announcements, events, sign-ups, professions, member extras and templates from THIS computer only.",
			"Online members will send them again on the next sync.",
		},
		onConfirm = function()
			ns.Collections.ClearAll()
			panel.Feedback:Set("ok", "Local copy cleared. Syncing again...")
			ns.Sync.SendHello()
			Tab.Refresh(page)
		end,
	})
	panel.Clear:SetPoint("TOPLEFT", panel.Diag, "BOTTOMLEFT", 0, -10)
	panel.Feedback = Forms.CreateFeedback(panel)
	panel.Feedback:SetPoint("TOPLEFT", panel.Clear, "BOTTOMLEFT", 0, -6)
	panel.Feedback:SetPoint("RIGHT", panel, "RIGHT", -12, 0)
	return panel
end

local LABELS = {
	announcements = "Announcements",
	events = "Events",
	registrations = "Sign-ups",
	professions = "Professions",
	memberMeta = "Member extras",
	templates = "Templates",
}

local function refreshTools(panel)
	local parts = {}
	for _, name in ipairs({ "announcements", "events", "registrations", "professions", "memberMeta", "templates" }) do
		parts[#parts + 1] = ("%s %d"):format(LABELS[name], #ns.Collections.List(name))
	end
	panel.Counts:SetText("Stored on this computer: " .. table.concat(parts, ", "))
	local rejected = ns.Sync.rejections
	if #rejected == 0 then
		panel.Rejected:SetText("Recent rejected messages: none.")
	else
		local shown = {}
		for index = math.max(1, #rejected - 2), #rejected do
			shown[#shown + 1] = rejected[index]
		end
		panel.Rejected:SetText("Recent rejected messages:\n" .. table.concat(shown, "\n"))
	end
	panel.Debug:SetChecked(ns.IsDebug())
end

-- Module ------------------------------------------------------------------------------------------------------

function Tab.Create(page)
	local heading = Components.CreateModuleHeading(page, "Administration", "Sync, officer trust and tools. Officers only.")
	page.Gate = Components.CreateOfficerGate(page, heading.Divider, "Administration is for guild officers.")
	local officer = page.Gate.Officer
	page.Sync = createSync(page, officer)
	page.Rank = createOfficerRank(page, officer, page.Sync)
	page.Peers = createPeers(page, officer)
	page.Tools = createTools(page, officer, page.Peers)
end

function Tab.Refresh(page)
	if not page.Gate:Update() then
		return
	end
	refreshSync(page.Sync)
	refreshOfficerRank(page.Rank)
	refreshPeers(page.Peers)
	refreshTools(page.Tools)
end

function Tab.Tick(page)
	if page.Gate.state == "officer" then
		refreshSync(page.Sync)
		refreshPeers(page.Peers)
	end
end

ns.Navigation.RegisterModule("administration", Tab)
