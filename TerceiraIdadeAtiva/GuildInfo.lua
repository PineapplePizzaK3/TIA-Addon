local _, ns = ...

-- Read-only snapshot of the player's guild from the game API (IsInGuild, GetGuildInfo,
-- GetNumGuildMembers: all used since Phase 1). Nothing is stored.
local GuildInfo = {}
ns.GuildInfo = GuildInfo

local function plainNumber(value)
	if type(value) == "number" and not ns.IsSecret(value) then
		return value
	end
	return nil
end

-- Returns a table:
--   inGuild   boolean
--   loading   true while the client has not delivered guild data yet
--   name, rankName, rankIndex, total, online   nil when unknown
function GuildInfo.Get()
	local info = { inGuild = false, loading = false }
	if not (IsInGuild and IsInGuild()) then
		return info
	end
	info.inGuild = true

	local guildName, rankName, rankIndex = GetGuildInfo("player")
	if type(guildName) == "string" and not ns.IsSecret(guildName) and guildName ~= "" then
		info.name = guildName
		info.rankName = type(rankName) == "string" and not ns.IsSecret(rankName) and rankName or nil
		info.rankIndex = plainNumber(rankIndex)
	else
		info.loading = true
	end

	local total, online = GetNumGuildMembers()
	total = plainNumber(total)
	if total and total > 0 then
		info.total = total
		info.online = plainNumber(online)
	else
		-- The roster arrives asynchronously after C_GuildInfo.GuildRoster().
		info.rosterLoading = true
	end
	return info
end
