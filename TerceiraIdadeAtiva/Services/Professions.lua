local _, ns = ...

-- Profession entries come from two sources, always labelled in the UI:
--   "detected": read from the game client for the logged-in character (never for anyone else:
--               there is no way to read another character's skills), see Professions.Scan.
--   "manual":   typed in by the member, the fallback when detection is unavailable or does not
--               recognise a profession. Records saved before detection existed count as manual.
-- Officers can mark an entry as verified after checking it in game.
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

Professions.SOURCE_DETECTED = "detected"
Professions.SOURCE_MANUAL = "manual"
Professions.ORIGIN_SYNCED = "synced"

-- Claimed skill origin on the owner's client: "detected" or "manual".
-- Old records have no `source` and were all typed in. This is not proof when the
-- record arrived over sync — use OriginOf for the honest label on this computer.
function Professions.SourceOf(record)
	return record and record.source == Professions.SOURCE_DETECTED and Professions.SOURCE_DETECTED or Professions.SOURCE_MANUAL
end

-- How THIS computer got the numbers: "synced" (from a peer), "detected" (game API
-- on this character), or "manual". Addon messages are not authentication.
function Professions.OriginOf(record)
	return Collections.OriginOf(record)
end

-- Saves the logged-in character's entry. Editing always clears the verified flag: an
-- officer verified the OLD values, not the new ones.
-- fields: profession, skill, maxSkill (optional), source (optional, default manual), spec,
-- services (character defaults to the player)
function Professions.Save(fields)
	local character = fields.character or ns.Roster.PlayerName()
	return Collections.Put("professions", {
		id = Collections.ProfessionId(character, fields.profession),
		character = character,
		profession = fields.profession,
		skill = fields.skill,
		maxSkill = fields.maxSkill,
		source = fields.source == Professions.SOURCE_DETECTED and Professions.SOURCE_DETECTED or Professions.SOURCE_MANUAL,
		spec = fields.spec or "",
		services = fields.services or "",
		verified = false,
		verifiedBy = "",
	})
end

-- Detection ----------------------------------------------------------------------------------

-- Skill-line ids of the primary professions. NOT verified against the Forever client (they are the
-- ids Blizzard uses on other clients): when the id is unknown the English name below is used.
local SKILL_LINE_PROFESSIONS = {
	[171] = "Alchemy",
	[164] = "Blacksmithing",
	[333] = "Enchanting",
	[202] = "Engineering",
	[182] = "Herbalism",
	[165] = "Leatherworking",
	[186] = "Mining",
	[393] = "Skinning",
	[197] = "Tailoring",
}

local function professionByName(name)
	if type(name) ~= "string" then
		return nil
	end
	local wanted = name:lower()
	for _, known in ipairs(ns.Config.PROFESSIONS) do
		if known:lower() == wanted then
			return known
		end
	end
	return nil
end

-- Maps what the client reports to one of Config.PROFESSIONS (nil for first aid, cooking, ...).
local function identify(skillLine, name)
	return (type(skillLine) == "number" and SKILL_LINE_PROFESSIONS[skillLine]) or professionByName(name)
end

local function plainNumber(value)
	return type(value) == "number" and value == value and value or nil
end

local function addEntry(entries, seen, skillLine, name, rank, maxRank)
	local profession = identify(skillLine, name)
	rank, maxRank = plainNumber(rank), plainNumber(maxRank)
	if profession and rank and not seen[profession] then
		seen[profession] = true
		entries[#entries + 1] = {
			profession = profession,
			skill = math.max(0, math.floor(rank)),
			maxSkill = maxRank and maxRank > 0 and math.floor(maxRank) or nil,
		}
	end
end

-- GetProfessions() returns up to five indexes (two primary professions, cooking, fishing, first
-- aid); GetProfessionInfo(index) returns name, texture, rank, maxRank, numSpells, spellOffset,
-- skillLine (the argument order Forever's own ProfessionsBook uses).
local function scanProfessionBook(entries, seen)
	local indexes = { GetProfessions() }
	for slot = 1, 5 do
		local index = indexes[slot]
		if type(index) == "number" then
			local name, _, rank, maxRank, _, _, skillLine = GetProfessionInfo(index)
			addEntry(entries, seen, skillLine, name, rank, maxRank)
		end
	end
	return true
end

-- C_SkillInfo.GetNumSkillLines() / GetSkillLineInfo(index): a table with skillID, name, isHeader,
-- rank and maxRank (the fields documented in SkillInfoDocumentation).
local function scanSkillLines(entries, seen)
	local total = C_SkillInfo.GetNumSkillLines()
	if type(total) ~= "number" then
		return false
	end
	for index = 1, total do
		local info = C_SkillInfo.GetSkillLineInfo(index)
		if type(info) == "table" and not info.isHeader then
			addEntry(entries, seen, info.skillID, info.name, info.rank, info.maxRank)
		end
	end
	return true
end

local SCANNERS = {
	{ name = "GetProfessions", available = function() return type(GetProfessions) == "function" and type(GetProfessionInfo) == "function" end, run = scanProfessionBook },
	{ name = "C_SkillInfo", available = function() return type(C_SkillInfo) == "table" and type(C_SkillInfo.GetNumSkillLines) == "function" and type(C_SkillInfo.GetSkillLineInfo) == "function" end, run = scanSkillLines },
}

-- Reads the logged-in character's primary professions from the client. Every API is called
-- through pcall and checked for nil first; the first one that works wins.
-- Returns { ok = true, source = <api name>, entries = { { profession, skill, maxSkill } } } or
-- { ok = false, reason = <text> } when no API is available or all of them failed.
function Professions.Scan()
	local failure
	for _, scanner in ipairs(SCANNERS) do
		local present, available = pcall(scanner.available)
		if present and available then
			local entries, seen = {}, {}
			local ok, result = pcall(scanner.run, entries, seen)
			if ok and result then
				table.sort(entries, function(a, b) return a.profession < b.profession end)
				return { ok = true, source = scanner.name, entries = entries }
			end
			failure = scanner.name .. " failed" .. (ok and "" or ": " .. tostring(result))
		end
	end
	return { ok = false, reason = failure or "The game offers no profession API this addon can use." }
end

local detection = { state = "pending", reason = nil, source = nil, byProfession = {} }

-- "pending" (not scanned yet), "ok" or "unavailable"
function Professions.DetectionState()
	return detection.state, detection.reason, detection.source
end

-- The last scan's entry for one of the player's professions, or nil.
function Professions.Detected(profession)
	return detection.byProfession[profession]
end

-- Scans and saves what changed into the logged-in character's own entries (the SavedVariables
-- record that Sync already shares). Nothing is written when the numbers did not change, and a
-- profession that disappears from the scan is NOT deleted: the list may be only half loaded
-- right after login, and a wrong deletion would spread to the guild. Returns the scan result and
-- the number of records written.
function Professions.Detect()
	local result = Professions.Scan()
	if not result.ok then
		detection.state, detection.reason, detection.source = "unavailable", result.reason, nil
		detection.byProfession = {}
		return result, 0
	end
	detection.state, detection.reason, detection.source = "ok", nil, result.source
	detection.byProfession = {}
	local written = 0
	if not ns.db then
		return result, 0
	end
	local character = ns.Roster.PlayerName()
	for _, entry in ipairs(result.entries) do
		detection.byProfession[entry.profession] = entry
		local existing = Professions.Get(Collections.ProfessionId(character, entry.profession))
		local unchanged = existing
			and existing.skill == entry.skill
			and existing.maxSkill == entry.maxSkill
			and Professions.SourceOf(existing) == Professions.SOURCE_DETECTED
		if not unchanged then
			local saved = Professions.Save({
				character = character,
				profession = entry.profession,
				skill = entry.skill,
				maxSkill = entry.maxSkill,
				source = Professions.SOURCE_DETECTED,
				spec = existing and existing.spec or "",
				services = existing and existing.services or "",
			})
			if saved then
				written = written + 1
			end
		end
	end
	return result, written
end

-- Events that can change the player's skills. Each is registered on its own through pcall because
-- RegisterEvent raises an error for an event name the client does not know.
local DETECTION_EVENTS = { "PLAYER_LOGIN", "PLAYER_ENTERING_WORLD", "SKILL_LINES_CHANGED", "TRADE_SKILL_LIST_UPDATE" }
Professions.DETECTION_EVENTS = DETECTION_EVENTS

local function onSkillEvent()
	Professions.Detect()
end

for _, event in ipairs(DETECTION_EVENTS) do
	pcall(ns.On, event, onSkillEvent)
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
