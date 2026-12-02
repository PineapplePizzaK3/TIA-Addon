local _, ns = ...

-- Profession entries are typed in by members (the game offers no verified way to read
-- another character's recipes). Officers can mark an entry as verified after checking it.
local Util = ns.Util
local Collections = ns.Collections

local Professions = {}
ns.Professions = Professions

function Professions.Get(id)
	local record = Collections.GetRecord("professions", id)
	if record and not record.deleted then
		return record
	end
	return nil
end

-- filter: { profession = name|nil, search = text|nil, verifiedOnly = bool }
function Professions.List(filter)
	filter = filter or {}
	local search = filter.search and filter.search ~= "" and filter.search:lower() or nil
	local list = {}
	for _, record in ipairs(Collections.List("professions")) do
		local keep = true
		if filter.profession and record.profession ~= filter.profession then
			keep = false
		elseif filter.verifiedOnly and not record.verified then
			keep = false
		elseif search then
			local haystack = (record.character .. " " .. record.profession .. " " .. record.spec .. " " .. record.services):lower()
			keep = haystack:find(search, 1, true) ~= nil
		end
		if keep then
			list[#list + 1] = record
		end
	end
	table.sort(list, function(a, b)
		if a.profession ~= b.profession then
			return a.profession < b.profession
		end
		if a.skill ~= b.skill then
			return a.skill > b.skill
		end
		return a.character < b.character
	end)
	return list
end

function Professions.ForCharacter(character)
	local list = {}
	for _, record in ipairs(Collections.List("professions")) do
		if Util.SameCharacter(record.character, character) then
			list[#list + 1] = record
		end
	end
	table.sort(list, function(a, b) return a.profession < b.profession end)
	return list
end

function Professions.Counts()
	local counts = {}
	for _, record in ipairs(Collections.List("professions")) do
		counts[record.profession] = (counts[record.profession] or 0) + 1
	end
	return counts
end

-- Saves the logged-in character's entry. Editing always clears the verified flag: an
-- officer verified the OLD values, not the new ones.
-- fields: profession, skill, spec, services (character defaults to the player)
function Professions.Save(fields)
	local character = fields.character or ns.Roster.PlayerName()
	return Collections.Put("professions", {
		id = Collections.ProfessionId(character, fields.profession),
		character = character,
		profession = fields.profession,
		skill = fields.skill,
		spec = fields.spec or "",
		services = fields.services or "",
		verified = false,
		verifiedBy = "",
	})
end

-- Officer: set or clear the verified flag without changing the entry.
function Professions.SetVerified(id, verified)
	if not ns.Permissions.IsOfficer() then
		return nil, "Only officers can verify an entry."
	end
	local record = Professions.Get(id)
	if not record then
		return nil, "That entry no longer exists."
	end
	local fields = Util.Copy(record)
	fields.verified = verified == true
	fields.verifiedBy = verified and ns.Roster.PlayerName() or ""
	return Collections.Put("professions", fields)
end

function Professions.Remove(id)
	return Collections.Delete("professions", id)
end
