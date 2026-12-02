local _, ns = ...

-- In-memory copy of the game's guild roster (GetGuildRosterInfo). Never saved: the game is
-- the source of truth and the roster is re-read whenever the client reports a change.
-- Officer notes are intentionally not read.
--
-- GetGuildRosterInfo return order is taken from the retail API (README section 3); every
-- field is type-checked here, so a different order on Forever shows up as missing data
-- rather than wrong data.
local Util = ns.Util

local Roster = {}
ns.Roster = Roster

local REFRESH_DELAY = 0.5

local members = {}
local byName = {}
local byFirstName = {}
local ready = false
local refreshQueued = false
local lastRefreshAt = 0
local version = 0
local listeners = {}

local function plainString(value)
	if type(value) == "string" and not ns.IsSecret(value) then
		return value
	end
	return nil
end

local function plainNumber(value)
	if type(value) == "number" and not ns.IsSecret(value) then
		return value
	end
	return nil
end

-- "Firstname Surname", or just the name when the client gives no surname.
function Roster.PlayerName()
	if NameUtil and NameUtil.GetUnmodifiedUnitFullName then
		local ok, name = pcall(NameUtil.GetUnmodifiedUnitFullName, "player")
		if ok and plainString(name) and name ~= "" then
			return name
		end
	end
	local name, surname = UnitNameUnmodified("player")
	name = plainString(name) or "Unknown"
	surname = plainString(surname)
	if surname and surname ~= "" then
		return name .. " " .. surname
	end
	return name
end

local ROSTER_REQUEST_COOLDOWN = 15
local lastRequest

-- Asks the server for fresh roster data; the answer arrives as GUILD_ROSTER_UPDATE.
function Roster.Request()
	if not (IsInGuild and IsInGuild()) or not (C_GuildInfo and C_GuildInfo.GuildRoster) then
		return
	end
	local now = GetTime()
	if lastRequest and now - lastRequest < ROSTER_REQUEST_COOLDOWN then
		return
	end
	lastRequest = now
	C_GuildInfo.GuildRoster()
end

function Roster.Subscribe(fn)
	listeners[#listeners + 1] = fn
end

function Roster.Refresh()
	lastRefreshAt = GetTime()
	local newMembers, newByName, newByFirst = {}, {}, {}

	if IsInGuild and IsInGuild() and GetNumGuildMembers and GetGuildRosterInfo then
		local total = plainNumber((GetNumGuildMembers()))
		for index = 1, total or 0 do
			local ok, name, rankName, rankIndex, level, className, zone, _, _, isOnline, status, classFile, _, _, isMobile, _, _, guid =
				pcall(GetGuildRosterInfo, index)
			name = ok and plainString(name) or nil
			if name and name ~= "" then
				local entry = {
					name = name,
					rankName = plainString(rankName) or "?",
					rankIndex = plainNumber(rankIndex),
					level = plainNumber(level) or 0,
					className = plainString(className) or "",
					classFile = plainString(classFile),
					zone = plainString(zone) or "",
					online = isOnline == true,
					mobile = isMobile == true,
					away = status == 1 or status == 2,
					guid = plainString(guid),
				}
				newMembers[#newMembers + 1] = entry
				local key = Util.NormalizeName(name)
				if key then
					newByName[key] = entry
					local first = key:match("^(%S+)")
					newByFirst[first] = newByFirst[first] == nil and entry or false
				end
			end
		end
	end

	members, byName, byFirstName = newMembers, newByName, newByFirst
	ready = #members > 0
	version = version + 1
	for _, fn in ipairs(listeners) do
		local ok, err = pcall(fn)
		if not ok then
			ns.ReportError("roster listener", err)
		end
	end
end

-- Coalesces bursts of GUILD_ROSTER_UPDATE into one read.
function Roster.QueueRefresh()
	if refreshQueued then
		return
	end
	refreshQueued = true
	C_Timer.After(REFRESH_DELAY, function()
		refreshQueued = false
		Roster.Refresh()
	end)
end

function Roster.IsReady()
	return ready
end

function Roster.Version()
	return version
end

function Roster.LastRefresh()
	return lastRefreshAt
end

function Roster.List()
	return members
end

function Roster.Count()
	local online = 0
	for _, entry in ipairs(members) do
		if entry.online then
			online = online + 1
		end
	end
	return #members, online
end

-- Entry for a character name as used in chat, addon messages or saved records.
function Roster.Find(name)
	local key = Util.NormalizeName(name)
	if not key then
		return nil
	end
	if byName[key] then
		return byName[key]
	end
	-- A sender shown without its surname still maps to the roster entry if that name is unique.
	if not key:find(" ") then
		return byFirstName[key] or nil
	end
	return nil
end

function Roster.Self()
	return Roster.Find(Roster.PlayerName())
end

ns.On("GUILD_ROSTER_UPDATE", Roster.QueueRefresh)
ns.On("PLAYER_GUILD_UPDATE", Roster.QueueRefresh)
ns.On("PLAYER_LOGIN", Roster.QueueRefresh)
