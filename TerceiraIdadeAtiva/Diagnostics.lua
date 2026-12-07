local _, ns = ...

local Config = ns.Config

-- In-game checks for the APIs Phase 1 research could only verify from source dumps.
-- Results go to chat and to TerceiraIdadeAtivaDB.diagnostics.lastRun (written on /reload).
local Diagnostics = {}
ns.Diagnostics = Diagnostics

local lastPingAt
local pendingPingId

-- Calls a global or namespaced function by path if it exists. Returns a printable
-- summary of its results, or "missing" / "error: ...".
local function probe(path, ...)
	local fn = _G
	for part in path:gmatch("[^%.]+") do
		fn = type(fn) == "table" and fn[part] or nil
	end
	if type(fn) ~= "function" then
		return "missing"
	end
	local results = { pcall(fn, ...) }
	if not results[1] then
		return "error: " .. ns.SafeText(results[2])
	end
	if #results == 1 then
		return "(no value)"
	end
	local parts = {}
	for i = 2, #results do
		local value = results[i]
		if type(value) == "table" and not ns.IsSecret(value) then
			local count = 0
			for _ in pairs(value) do
				count = count + 1
			end
			parts[#parts + 1] = ("table[%d]"):format(count)
		else
			parts[#parts + 1] = ns.SafeText(value, "nil")
		end
	end
	return table.concat(parts, ", ")
end

local function channelSummary()
	if type(GetChannelList) ~= "function" then
		return "GetChannelList missing"
	end
	local ok, list = pcall(function()
		return { GetChannelList() }
	end)
	if not ok then
		return "error: " .. ns.SafeText(list)
	end
	-- GetChannelList returns id, name, disabled triples.
	local parts = {}
	for i = 1, #list, 3 do
		parts[#parts + 1] = ("%s. %s%s"):format(ns.SafeText(list[i]), ns.SafeText(list[i + 1]), list[i + 2] and " (disabled)" or "")
	end
	return #parts > 0 and table.concat(parts, ", ") or "none joined"
end

local function settingsIconSummary()
	local frame = ns.MainWindow and ns.MainWindow.GetFrame and ns.MainWindow.GetFrame()
	local gear = frame and frame.SettingsButton
	if not gear then
		return "window not built yet (open it, then run again)"
	end
	return ("%s (%s)"):format(ns.SafeText(gear.iconSource, "none"), ns.SafeText(ns.Layout.settings.header.settingsIcon))
end

local function professionApiSummary()
	local function present(ok)
		return ok and "present" or "missing"
	end
	return ("GetProfessions %s, GetProfessionInfo %s, C_SkillInfo %s"):format(
		present(type(GetProfessions) == "function"),
		present(type(GetProfessionInfo) == "function"),
		present(type(C_SkillInfo) == "table" and type(C_SkillInfo.GetSkillLineInfo) == "function")
	)
end

local function lfgApiSummary()
	local function present(ok)
		return ok and "present" or "missing"
	end
	local util = type(ChatFrameUtil) == "table" and ChatFrameUtil or {}
	return ("C_PartyInfo.InviteUnit %s, C_PartyInfo.CanInvite %s, ChatFrameUtil.SendTellWithMessage %s, ChatFrame_OpenChat %s"):format(
		present(type(C_PartyInfo) == "table" and type(C_PartyInfo.InviteUnit) == "function"),
		present(type(C_PartyInfo) == "table" and type(C_PartyInfo.CanInvite) == "function"),
		present(type(util.SendTellWithMessage) == "function"),
		present(type(ChatFrame_OpenChat) == "function")
	)
end

local function professionDetectionSummary()
	local state, reason, source = ns.Professions.DetectionState()
	if state == "ok" then
		return "ok via " .. ns.SafeText(source)
	end
	return state .. (reason and (": " .. ns.SafeText(reason)) or "")
end

function Diagnostics.Run()
	local version, build, _, interface = GetBuildInfo()
	local chatRestriction = "missing"
	if C_RestrictedActions and C_RestrictedActions.IsAddOnRestrictionActive and Enum and Enum.AddOnRestrictionType then
		chatRestriction = probe("C_RestrictedActions.IsAddOnRestrictionActive", Enum.AddOnRestrictionType.Chat)
	end

	local checks = {
		{ "Client", ("%s build %s, interface %s, %s"):format(ns.SafeText(version), ns.SafeText(build), ns.SafeText(interface), _VERSION or "?") },
		{ "Forever project", tostring(WOW_PROJECT_CAMELOT ~= nil and WOW_PROJECT_ID == WOW_PROJECT_CAMELOT) },
		{ "Saved data", ("schema %s, healthy %s"):format(ns.SafeText(ns.db and ns.db.schemaVersion), tostring(ns.state.dbHealthy)) },
		{ "IsInGuild", probe("IsInGuild") },
		{ "GetGuildInfo", probe("GetGuildInfo", "player") },
		{ "GetNumGuildMembers", probe("GetNumGuildMembers") },
		{ "GuildControlGetNumRanks", probe("GuildControlGetNumRanks") },
		{ "IsGuildLeader", probe("IsGuildLeader") },
		{ "C_GuildInfo.IsGuildOfficer", probe("C_GuildInfo.IsGuildOfficer") },
		{ "C_GuildInfo.CanEditOfficerNote", probe("C_GuildInfo.CanEditOfficerNote") },
		{ "C_GuildInfo.CanViewOfficerNote", probe("C_GuildInfo.CanViewOfficerNote") },
		{ "C_GuildInfo.CanSpeakInGuildChat", probe("C_GuildInfo.CanSpeakInGuildChat") },
		{ "CanGuildInvite", probe("CanGuildInvite") },
		{ "Addon prefix registered", probe("C_ChatInfo.IsAddonMessagePrefixRegistered", Config.COMM_PREFIX) },
		{ "Outgoing addon msgs restricted", probe("C_ChatInfo.AreOutgoingAddonChatMessagesRestricted") },
		{ "In chat messaging lockdown", probe("C_ChatInfo.InChatMessagingLockdown") },
		{ "Chat restriction active", chatRestriction },
		{ "Target alert", ns.TargetAlert.StatusLine() },
		{ "Minimap button", ns.MinimapIcon.StatusLine() },
		{ "Settings button icon", settingsIconSummary() },
		{ "Profession APIs", professionApiSummary() },
		{ "Profession detection", professionDetectionSummary() },
		{ "LFG invite and whisper APIs", lfgApiSummary() },
		{ "Minimap frame", ("%s, GetCursorPosition %s"):format(type(Minimap) == "table" and "present" or "missing", type(GetCursorPosition) == "function" and "present" or "missing") },
		{ "C_PvP.GetZonePVPInfo", probe("C_PvP.GetZonePVPInfo") },
		{ "UnitIsPVPSanctuary", probe("UnitIsPVPSanctuary", "player") },
		{ "In combat", tostring(InCombatLockdown() and true or false) },
		{ "Channels", channelSummary() },
	}

	ns.Print("Diagnostics (copy these lines when reporting a problem):")
	local saved = {}
	for _, check in ipairs(checks) do
		ns.Print("  %s: %s", check[1], check[2])
		saved[#saved + 1] = check[1] .. ": " .. check[2]
	end
	if ns.db and ns.db.diagnostics then
		ns.db.diagnostics.lastRun = { at = time(), lines = saved }
		ns.Print("Saved to SavedVariables after your next /reload or logout.")
	end
end

local RESULT_NAMES = {}
if Enum and Enum.SendAddonMessageResult then
	for name, value in pairs(Enum.SendAddonMessageResult) do
		RESULT_NAMES[value] = name
	end
end

-- Sends one addon message to GUILD and reports the result. The server echoes guild
-- addon messages back to the sender, so receiving our own ping proves the round trip.
function Diagnostics.Ping()
	if not (IsInGuild and IsInGuild()) then
		ns.Warn("Ping needs you to be in a guild.")
		return
	end
	if not (C_ChatInfo and C_ChatInfo.SendAddonMessage) then
		ns.Error("C_ChatInfo.SendAddonMessage is missing on this client.")
		return
	end
	local now = GetTime()
	if lastPingAt and now - lastPingAt < Config.PING_COOLDOWN_SECONDS then
		ns.Warn("Please wait %d seconds between pings.", math.ceil(Config.PING_COOLDOWN_SECONDS - (now - lastPingAt)))
		return
	end
	lastPingAt = now

	pendingPingId = tostring(math.random(100000, 999999))
	local message = ("%d:PING:%s"):format(Config.COMM_PROTOCOL_VERSION, pendingPingId)
	local ok, result = pcall(C_ChatInfo.SendAddonMessage, Config.COMM_PREFIX, message, "GUILD")
	if not ok then
		ns.Error("SendAddonMessage raised an error: %s", ns.SafeText(result))
		return
	end
	local name = RESULT_NAMES[result] or ns.SafeText(result, "nil")
	if result == 0 or name == "Success" then
		ns.Print("Ping sent to guild (result: %s). Waiting for the echo...", name)
		C_Timer.After(5, function()
			if pendingPingId then
				ns.Warn("No echo after 5 seconds. Addon messages to GUILD may be blocked; please report this.")
				pendingPingId = nil
			end
		end)
	else
		ns.Warn("Ping not sent (result: %s).", name)
		pendingPingId = nil
	end
end

ns.On("CHAT_MSG_ADDON", function(_, prefix, text, channel, sender)
	if prefix ~= Config.COMM_PREFIX then
		return
	end
	-- Untrusted input: only accept the short diagnostic format and ignore everything else.
	if type(text) ~= "string" or ns.IsSecret(text) or #text > 255 then
		return
	end
	local version, kind, id = text:match("^(%d+):(%u+):(%d+)$")
	if text:sub(1, 3) == "S1|" then
		return
	end
	if not version or kind ~= "PING" then
		ns.Debug("Ignored addon message on %s from %s.", ns.SafeText(channel), ns.SafeText(sender))
		return
	end
	if pendingPingId and id == pendingPingId then
		pendingPingId = nil
		ns.Print("Echo received via %s (sender shown as \"%s\"). Guild addon messages work.", ns.SafeText(channel), ns.SafeText(sender))
	else
		ns.Debug("Ping %s from %s via %s (protocol %s).", id, ns.SafeText(sender), ns.SafeText(channel), version)
	end
end)
