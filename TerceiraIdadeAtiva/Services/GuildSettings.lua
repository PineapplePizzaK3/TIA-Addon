local _, ns = ...

-- Guild-wide settings that only the guild master may change and that every client uses to
-- decide whose officer-only records to accept.
local Collections = ns.Collections
local Permissions = ns.Permissions

local GuildSettings = {}
ns.GuildSettings = GuildSettings

-- Highest rank index (0 = guild master) treated as officer, or nil when not set.
function GuildSettings.GetOfficerCutoff()
	return Permissions.GetOfficerCutoff()
end

function GuildSettings.SetOfficerCutoff(rankIndex)
	if not Permissions.IsLeader() then
		return nil, "Only the guild master can change this."
	end
	return Collections.Put("guildSettings", { id = "main", officerRankCutoff = rankIndex })
end

function GuildSettings.ClearOfficerCutoff()
	if not Permissions.IsLeader() then
		return nil, "Only the guild master can change this."
	end
	return Collections.Delete("guildSettings", "main")
end
