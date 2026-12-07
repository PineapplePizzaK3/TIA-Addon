local _, ns = ...

-- Activities for LFG posts: a LOCAL list of the Classic Era dungeons and raids, written into
-- the addon, not read from the game. Level ranges are the usual suggested ranges from Classic
-- Era, not the game's own numbers; whether every instance exists on Forever is unverified
-- (README section 17). Keys are what goes on the wire: never rename one, only add new ones.
local Activities = {}
ns.Activities = Activities

Activities.CATEGORIES = { "dungeon", "raid", "quest", "other" }
Activities.CATEGORY_LABELS = { dungeon = "Dungeon", raid = "Raid", quest = "Quest", other = "Other" }

local LIST = {
	{ key = "rfc", name = "Ragefire Chasm", category = "dungeon", min = 13, max = 18 },
	{ key = "wc", name = "Wailing Caverns", category = "dungeon", min = 17, max = 24 },
	{ key = "dm", name = "The Deadmines", category = "dungeon", min = 17, max = 26 },
	{ key = "sfk", name = "Shadowfang Keep", category = "dungeon", min = 22, max = 30 },
	{ key = "bfd", name = "Blackfathom Deeps", category = "dungeon", min = 24, max = 32 },
	{ key = "stocks", name = "The Stockade", category = "dungeon", min = 24, max = 32 },
	{ key = "gnomer", name = "Gnomeregan", category = "dungeon", min = 29, max = 38 },
	{ key = "rfk", name = "Razorfen Kraul", category = "dungeon", min = 29, max = 38 },
	{ key = "smgy", name = "Scarlet Monastery: Graveyard", category = "dungeon", min = 26, max = 36 },
	{ key = "smlib", name = "Scarlet Monastery: Library", category = "dungeon", min = 29, max = 39 },
	{ key = "smarm", name = "Scarlet Monastery: Armory", category = "dungeon", min = 32, max = 42 },
	{ key = "smcath", name = "Scarlet Monastery: Cathedral", category = "dungeon", min = 35, max = 45 },
	{ key = "rfd", name = "Razorfen Downs", category = "dungeon", min = 37, max = 46 },
	{ key = "ulda", name = "Uldaman", category = "dungeon", min = 41, max = 51 },
	{ key = "zf", name = "Zul'Farrak", category = "dungeon", min = 44, max = 54 },
	{ key = "mara", name = "Maraudon", category = "dungeon", min = 46, max = 55 },
	{ key = "st", name = "Sunken Temple", category = "dungeon", min = 50, max = 60 },
	{ key = "brd", name = "Blackrock Depths", category = "dungeon", min = 52, max = 60 },
	{ key = "lbrs", name = "Lower Blackrock Spire", category = "dungeon", min = 55, max = 60 },
	{ key = "ubrs", name = "Upper Blackrock Spire", category = "dungeon", min = 58, max = 60 },
	{ key = "dme", name = "Dire Maul: East", category = "dungeon", min = 55, max = 60 },
	{ key = "dmw", name = "Dire Maul: West", category = "dungeon", min = 57, max = 60 },
	{ key = "dmn", name = "Dire Maul: North", category = "dungeon", min = 57, max = 60 },
	{ key = "scholo", name = "Scholomance", category = "dungeon", min = 58, max = 60 },
	{ key = "stratl", name = "Stratholme: Live", category = "dungeon", min = 58, max = 60 },
	{ key = "stratu", name = "Stratholme: Undead", category = "dungeon", min = 58, max = 60 },
	{ key = "zg", name = "Zul'Gurub", category = "raid", min = 60, max = 60, size = 20 },
	{ key = "aq20", name = "Ruins of Ahn'Qiraj", category = "raid", min = 60, max = 60, size = 20 },
	{ key = "mc", name = "Molten Core", category = "raid", min = 60, max = 60, size = 40 },
	{ key = "ony", name = "Onyxia's Lair", category = "raid", min = 60, max = 60, size = 40 },
	{ key = "bwl", name = "Blackwing Lair", category = "raid", min = 60, max = 60, size = 40 },
	{ key = "aq40", name = "Temple of Ahn'Qiraj", category = "raid", min = 60, max = 60, size = 40 },
	{ key = "naxx", name = "Naxxramas", category = "raid", min = 60, max = 60, size = 40 },
	{ key = "quest", name = "Quest", category = "quest", min = 1, max = 60 },
	{ key = "other", name = "Other", category = "other", min = 1, max = 60 },
}

local byKey = {}
for _, entry in ipairs(LIST) do
	byKey[entry.key] = entry
end

function Activities.List()
	return LIST
end

function Activities.Get(key)
	return byKey[key]
end

-- Activities of one category, in list order.
function Activities.InCategory(category)
	local out = {}
	for _, entry in ipairs(LIST) do
		if entry.category == category then
			out[#out + 1] = entry
		end
	end
	return out
end

-- Name to show. A key this version does not know comes from a newer addon version.
function Activities.Label(key)
	local entry = byKey[key]
	return entry and entry.name or "Unknown activity"
end
