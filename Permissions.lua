local _, ns = ...

-- UI access control from the game's own permission APIs. Never from rank names and
-- never from anything another player sends.
--
-- This only decides which controls THIS client shows. It is not authorization for data:
-- Phase 4 sync must validate incoming messages separately and must not use this module
-- to trust a sender.
local Permissions = {}
ns.Permissions = Permissions

-- Phase 1 plan: leader OR officer OR can edit officer notes. Which one fires is shown
-- in the Administration tab and in /tia diag so we can see what Forever reports.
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
