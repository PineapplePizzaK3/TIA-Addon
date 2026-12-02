local _, ns = ...

-- Two separate questions, never mixed:
--
-- 1. LOCAL UI ACCESS: "may THIS player see officer controls?" Answered by the game's
--    own permission APIs for the logged-in character (GetState / IsOfficer).
--
-- 2. REMOTE TRUST: "may the SENDER of an addon message write officer data?" Answered
--    only from the local guild roster, the sender's rank and the guild's officer-rank
--    setting (TrustFor). Nothing inside a message is ever believed about its sender.
local Permissions = {}
ns.Permissions = Permissions

-- Which rank flag means "officer" when no officer-rank cutoff is configured.
-- GUILDCONTROL_OPTION12 = Edit Officer Note (README section 3).
local OFFICER_FLAG_INDEX = 12
local DEFAULT_OFFICER_CUTOFF = 1

-- Local UI checks: leader OR officer OR can edit officer notes.
local CHECKS = {
	{ name = "IsGuildLeader", fn = function() return IsGuildLeader and IsGuildLeader() end },
	{ name = "C_GuildInfo.IsGuildOfficer", fn = function() return C_GuildInfo and C_GuildInfo.IsGuildOfficer and C_GuildInfo.IsGuildOfficer() end },
	{ name = "C_GuildInfo.CanEditOfficerNote", fn = function() return C_GuildInfo and C_GuildInfo.CanEditOfficerNote and C_GuildInfo.CanEditOfficerNote() end },
}

-- Returns state, source:
--   "officer"  one of the checks returned true; source = which one
--   "member"   in a guild and at least one check answered false, none true
--   "unknown"  in a guild but no check gave a usable answer (safe fallback: member view)
--   "noguild"  not in a guild
function Permissions.GetState()
	if not (IsInGuild and IsInGuild()) then
		return "noguild"
	end
	local answered = false
	for _, check in ipairs(CHECKS) do
		local ok, result = pcall(check.fn)
		if ok and type(result) == "boolean" and not ns.IsSecret(result) then
			answered = true
			if result then
				return "officer", check.name
			end
		end
	end
	return answered and "member" or "unknown"
end

function Permissions.IsOfficer()
	return (Permissions.GetState()) == "officer"
end

-- Guild master of the logged-in character, from the game.
function Permissions.IsLeader()
	if not (IsInGuild and IsInGuild()) then
		return false
	end
	local ok, result = pcall(function() return IsGuildLeader and IsGuildLeader() end)
	if ok and result == true then
		return true
	end
	local self = ns.Roster and ns.Roster.Self()
	return self ~= nil and self.rankIndex == 0
end

-- Short text for the header badge.
function Permissions.Label()
	local state = Permissions.GetState()
	if state == "officer" then
		return "Officer view", "ok"
	elseif state == "member" then
		return "Member view", "inactive"
	elseif state == "unknown" then
		return "Permissions unverified (member view)", "warning"
	end
	return "Not in a guild", "inactive"
end

-- Remote trust ------------------------------------------------------------------------

local flagCache = {}
local flagCacheVersion = -1

-- Rank flags for a 0-based rank index, or nil when the game does not answer.
-- (GuildControlGetRankFlags takes a 1-based rank order: unverified on Forever.)
function Permissions.RankFlags(rankIndex)
	if type(rankIndex) ~= "number" then
		return nil
	end
	local version = ns.Roster.Version()
	if version ~= flagCacheVersion then
		flagCache, flagCacheVersion = {}, version
	end
	local cached = flagCache[rankIndex]
	if cached ~= nil then
		return cached or nil
	end
	local flags
	if C_GuildInfo and C_GuildInfo.GuildControlGetRankFlags then
		local ok, result = pcall(C_GuildInfo.GuildControlGetRankFlags, rankIndex + 1)
		if ok and type(result) == "table" and not ns.IsSecret(result) then
			flags = result
		end
	end
	flagCache[rankIndex] = flags or false
	return flags
end

function Permissions.GetOfficerCutoff()
	local record = ns.db and ns.db.shared and ns.db.shared.guildSettings and ns.db.shared.guildSettings.main
	if record and not record.deleted and type(record.officerRankCutoff) == "number" then
		return record.officerRankCutoff
	end
	return nil
end

-- How this client decides who is an officer when it receives data:
--   "cutoff"  the guild master chose an officer rank (most reliable)
--   "flags"   the game answered the rank-flag query (edit officer note)
--   "default" neither is available: the two top ranks (index 0 and 1) are assumed to be
--             officers, as in most guilds. The guild master should confirm or change it.
function Permissions.TrustMode()
	if Permissions.GetOfficerCutoff() then
		return "cutoff"
	end
	if Permissions.RankFlags(0) then
		return "flags"
	end
	return "default"
end

-- What this client believes about a message sender, from the local roster only.
-- Returns nil when the sender is not in the roster (message must be rejected).
-- Otherwise { officer, leader, rankIndex, via } where `via` says how officer was decided:
--   "leader", "cutoff" (guild master's setting), "flags" (rank flag), "default" or "none".
function Permissions.TrustFor(sender)
	local entry = ns.Roster.Find(sender)
	if not entry or entry.rankIndex == nil then
		return nil
	end
	local trust = { officer = false, leader = entry.rankIndex == 0, rankIndex = entry.rankIndex, via = "none" }
	if trust.leader then
		trust.officer, trust.via = true, "leader"
		return trust
	end
	local cutoff = Permissions.GetOfficerCutoff()
	if cutoff then
		trust.officer = entry.rankIndex <= cutoff
		trust.via = "cutoff"
		return trust
	end
	local flags = Permissions.RankFlags(entry.rankIndex)
	if flags then
		trust.officer = flags[OFFICER_FLAG_INDEX] == true
		trust.via = "flags"
		return trust
	end
	trust.officer = entry.rankIndex <= DEFAULT_OFFICER_CUTOFF
	trust.via = "default"
	return trust
end

-- Compares what this client shows the player with what other clients will accept from
-- them. "ok" | "mismatch" (their edits would be rejected) | "unknown".
function Permissions.SelfConsistency()
	local state = Permissions.GetState()
	if state ~= "officer" then
		return "ok"
	end
	local trust = Permissions.TrustFor(ns.Roster.PlayerName())
	if not trust then
		return "unknown"
	end
	if trust.officer then
		return "ok"
	end
	return "mismatch"
end

-- Rank names from the game for the officer-rank setting: array of { index, name }.
function Permissions.RankList()
	local list = {}
	if not (GuildControlGetNumRanks and GuildControlGetRankName) then
		return list
	end
	local ok, total = pcall(GuildControlGetNumRanks)
	if not ok or type(total) ~= "number" then
		return list
	end
	for order = 1, math.min(total, 10) do
		local okName, name = pcall(GuildControlGetRankName, order)
		list[#list + 1] = { index = order - 1, name = okName and type(name) == "string" and name or ("Rank " .. order) }
	end
	return list
end
