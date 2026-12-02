local _, ns = ...

-- Joins the three sources the Members tab shows, keeping them apart:
--   game roster   (Roster.lua, read from the client)
--   member extras (memberMeta: alts / roles / notes typed by the member or an officer)
--   professions   (Professions.lua)
local Util = ns.Util
local Collections = ns.Collections

local Members = {}
ns.Members = Members

Members.SORTS = { "name", "level", "rank", "class", "online" }

function Members.GetMeta(character)
	local record = Collections.GetRecord("memberMeta", Collections.MemberMetaId(character))
	if record and not record.deleted then
		return record
	end
	return nil
end

-- filter: { search, onlineOnly, classFile, rankIndex, sort }
function Members.Query(filter)
	filter = filter or {}
	local search = filter.search and filter.search ~= "" and filter.search:lower() or nil
	local list = {}
	for _, entry in ipairs(ns.Roster.List()) do
		local keep = true
		if filter.onlineOnly and not entry.online then
			keep = false
		elseif filter.classFile and entry.classFile ~= filter.classFile then
			keep = false
		elseif filter.rankIndex and entry.rankIndex ~= filter.rankIndex then
			keep = false
		elseif search then
			keep = (entry.name .. " " .. entry.className .. " " .. entry.rankName):lower():find(search, 1, true) ~= nil
		end
		if keep then
			list[#list + 1] = entry
		end
	end

	local sort = filter.sort or "name"
	table.sort(list, function(a, b)
		if sort == "level" and a.level ~= b.level then
			return a.level > b.level
		elseif sort == "rank" and a.rankIndex ~= b.rankIndex then
			return (a.rankIndex or 99) < (b.rankIndex or 99)
		elseif sort == "class" and a.className ~= b.className then
			return a.className < b.className
		elseif sort == "online" and a.online ~= b.online then
			return a.online
		end
		return a.name:lower() < b.name:lower()
	end)
	return list
end

-- fields: alts, roles, notes. Members edit their own entry; officers any.
function Members.SaveMeta(character, fields)
	return Collections.Put("memberMeta", {
		id = Collections.MemberMetaId(character),
		character = character,
		alts = fields.alts or "",
		roles = fields.roles or "",
		notes = fields.notes or "",
	})
end

function Members.RemoveMeta(character)
	return Collections.Delete("memberMeta", Collections.MemberMetaId(character))
end

-- Distinct class files present in the roster, for the class filter.
function Members.Classes()
	local seen, list = {}, {}
	for _, entry in ipairs(ns.Roster.List()) do
		if entry.classFile and not seen[entry.classFile] then
			seen[entry.classFile] = true
			list[#list + 1] = { classFile = entry.classFile, className = entry.className }
		end
	end
	table.sort(list, function(a, b) return a.className < b.className end)
	return list
end

function Members.Ranks()
	local seen, list = {}, {}
	for _, entry in ipairs(ns.Roster.List()) do
		if entry.rankIndex and not seen[entry.rankIndex] then
			seen[entry.rankIndex] = true
			list[#list + 1] = { rankIndex = entry.rankIndex, rankName = entry.rankName }
		end
	end
	table.sort(list, function(a, b) return a.rankIndex < b.rankIndex end)
	return list
end

-- Names of the logged-in player's characters known to the roster are not available from
-- the game, so "mine" is simply the current character.
function Members.IsMe(entry)
	return Util.SameCharacter(entry.name, ns.Roster.PlayerName())
end
