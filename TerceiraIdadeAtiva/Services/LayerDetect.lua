local _, ns = ...

-- Which layer is this character on? There is no layer API. The known method (README section 17):
-- the GUID of a creature carries the zone instance it was spawned in,
--
--   Creature-0-<serverID>-<instanceID>-<zoneUID>-<npcID>-<spawnUID>
--
-- and the zoneUID differs between layers of the same zone. Blizzard's own code on the Forever
-- branch reads field 6 of such a GUID as the npc id (Blizzard_PTRFeedback_Tooltips.lua), which
-- confirms the field order; that zoneUID means "layer" is community knowledge, not documented.
-- The zoneUID is shown raw: it is not a "Layer 1/2/3" number, and IDs from different zones
-- cannot be compared with each other.
--
-- Readings come from the target, the mouseover unit and nameplates. A reading belongs to the
-- zone it was taken in and is dropped on a zone change, a loading screen, entering an instance,
-- or joining/leaving a group (the server may move the character to the leader's layer).
local Util = ns.Util

local LayerDetect = {}
ns.LayerDetect = LayerDetect

-- After a group change the server moves the character a moment later; readings taken in
-- between may still show the old layer (timing unverified in game).
LayerDetect.GROUP_SETTLE_SECONDS = 8
-- A different ID has to be seen on this many distinct creatures before it replaces a reading:
-- a nameplate of a creature just across a zone border would otherwise flip the result.
LayerDetect.SWITCH_CONFIRMATIONS = 2
LayerDetect.ACCEPTED_KINDS = { Creature = true, Vehicle = true }

local current
local candidate
local settleUntil = 0
local lastInvalidation = { reason = "start", at = 0 }
local listeners = {}
local stats = { readings = 0, ignored = 0, switches = 0 }
LayerDetect.stats = stats
LayerDetect.eventProblems = {}

local function plain(value)
	if value == nil or ns.IsSecret(value) then
		return nil
	end
	return value
end

-- Splits a GUID into its fields. Returns a table or nil plus a reason. Pure; used by tests.
function LayerDetect.ParseGUID(guid)
	if type(guid) ~= "string" or ns.IsSecret(guid) then
		return nil, "no guid"
	end
	local kind, zero, serverId, instanceId, zoneUID, npcId, spawnUID =
		guid:match("^(%a+)%-(%d+)%-(%d+)%-(%d+)%-(%d+)%-(%d+)%-(%x+)$")
	if not kind then
		return nil, "not a creature guid"
	end
	if not LayerDetect.ACCEPTED_KINDS[kind] then
		return nil, "unit type " .. kind
	end
	if #zoneUID > 10 or tonumber(zoneUID) == 0 then
		return nil, "no zone id"
	end
	return {
		kind = kind,
		zero = tonumber(zero),
		serverId = tonumber(serverId),
		instanceId = tonumber(instanceId),
		zoneUID = zoneUID,
		npcId = tonumber(npcId),
		spawnUID = spawnUID,
	}
end

-- Where the player is: { key, mapId, name }. The map id is the comparison key when the client
-- gives one; otherwise the zone name.
function LayerDetect.CurrentZone()
	local mapId
	if C_Map and C_Map.GetBestMapForUnit then
		local ok, value = pcall(C_Map.GetBestMapForUnit, "player")
		value = ok and plain(value) or nil
		if type(value) == "number" and value > 0 then
			mapId = value
		end
	end
	local name
	for _, fn in ipairs({ GetRealZoneText, GetZoneText }) do
		if not name and type(fn) == "function" then
			local ok, value = pcall(fn)
			value = ok and plain(value) or nil
			if type(value) == "string" and value ~= "" then
				name = value
			end
		end
	end
	local key = mapId and ("map:" .. mapId) or (name and ("name:" .. name:lower())) or nil
	return { key = key, mapId = mapId or 0, name = name or "" }
end

function LayerDetect.InInstance()
	if type(IsInInstance) ~= "function" then
		return false
	end
	local ok, inside, kind = pcall(IsInInstance)
	if not ok then
		return false
	end
	inside, kind = plain(inside), plain(kind)
	return inside == true and kind ~= "none"
end

function LayerDetect.Subscribe(fn)
	listeners[#listeners + 1] = fn
end

local function notify(what)
	for _, fn in ipairs(listeners) do
		local ok, err = pcall(fn, what)
		if not ok then
			ns.ReportError("layer listener", err)
		end
	end
end

function LayerDetect.Invalidate(reason)
	local had = current ~= nil
	current, candidate = nil, nil
	lastInvalidation = { reason = reason, at = Util.Now() }
	if reason == "group" then
		settleUntil = GetTime() + LayerDetect.GROUP_SETTLE_SECONDS
	end
	ns.Debug("Layer reading cleared (%s).", reason)
	notify(had and "cleared" or "unchanged")
end

-- Feeds one creature GUID seen on `source` (target, mouseover, nameplate). Returns true when it
-- was used. Separate from Observe so tests can drive it without units.
function LayerDetect.Record(guid, source)
	if LayerDetect.InInstance() then
		stats.ignored = stats.ignored + 1
		return false, "instance"
	end
	if GetTime() < settleUntil then
		stats.ignored = stats.ignored + 1
		return false, "settling"
	end
	local parsed, reason = LayerDetect.ParseGUID(guid)
	if not parsed then
		return false, reason
	end
	local zone = LayerDetect.CurrentZone()
	if not zone.key then
		stats.ignored = stats.ignored + 1
		return false, "zone unknown"
	end
	if current and current.zoneKey ~= zone.key then
		LayerDetect.Invalidate("zone")
	end
	stats.readings = stats.readings + 1
	local now = Util.Now()

	if not current then
		current = {
			layerId = parsed.zoneUID,
			instanceId = parsed.instanceId,
			zoneKey = zone.key,
			mapId = zone.mapId,
			zoneName = zone.name,
			firstAt = now,
			at = now,
			source = source,
			spawns = { [parsed.spawnUID] = true },
			confirmations = 1,
		}
		candidate = nil
		notify("changed")
		return true
	end

	if parsed.zoneUID == current.layerId then
		if not current.spawns[parsed.spawnUID] then
			current.spawns[parsed.spawnUID] = true
			current.confirmations = current.confirmations + 1
		end
		current.at, current.source = now, source
		candidate = nil
		notify("refreshed")
		return true
	end

	if not candidate or candidate.layerId ~= parsed.zoneUID then
		candidate = { layerId = parsed.zoneUID, instanceId = parsed.instanceId, spawns = {}, count = 0 }
	end
	if not candidate.spawns[parsed.spawnUID] then
		candidate.spawns[parsed.spawnUID] = true
		candidate.count = candidate.count + 1
	end
	if candidate.count >= LayerDetect.SWITCH_CONFIRMATIONS then
		stats.switches = stats.switches + 1
		current = {
			layerId = candidate.layerId,
			instanceId = candidate.instanceId,
			zoneKey = zone.key,
			mapId = zone.mapId,
			zoneName = zone.name,
			firstAt = now,
			at = now,
			source = source,
			spawns = candidate.spawns,
			confirmations = candidate.count,
			previous = current.layerId,
		}
		candidate = nil
		notify("changed")
	end
	return true
end

-- Reads the GUID of a unit token. Secret or restricted values are skipped.
function LayerDetect.Observe(unit, source)
	if type(UnitGUID) ~= "function" or type(unit) ~= "string" then
		return false, "no UnitGUID"
	end
	local ok, guid = pcall(UnitGUID, unit)
	if not ok or guid == nil or ns.IsSecret(guid) then
		return false, "no guid"
	end
	return LayerDetect.Record(guid, source or unit)
end

-- state: "known" | "unknown" | "instance" | "settling"
-- Returns state plus the reading (a copy) when known.
function LayerDetect.Get()
	if LayerDetect.InInstance() then
		return "instance"
	end
	local zone = LayerDetect.CurrentZone()
	if current and zone.key and current.zoneKey ~= zone.key then
		LayerDetect.Invalidate("zone")
	end
	if current then
		return "known", {
			layerId = current.layerId,
			instanceId = current.instanceId,
			mapId = current.mapId,
			zoneName = current.zoneName,
			at = current.at,
			firstAt = current.firstAt,
			source = current.source,
			confirmations = current.confirmations,
			previous = current.previous,
		}
	end
	if GetTime() < settleUntil then
		return "settling"
	end
	return "unknown"
end

-- Another ID seen but not confirmed yet: { layerId, count } or nil.
function LayerDetect.Pending()
	return candidate and { layerId = candidate.layerId, count = candidate.count } or nil
end

function LayerDetect.LastInvalidation()
	return lastInvalidation
end

function LayerDetect.ResetForTests()
	current, candidate, settleUntil = nil, nil, 0
	lastInvalidation = { reason = "start", at = 0 }
	for key in pairs(stats) do
		stats[key] = 0
	end
end

-- Events --------------------------------------------------------------------------------------------

local zoneKeyAtEvent

local function on(event, handler)
	local ok, err = pcall(ns.On, event, handler)
	if not ok then
		LayerDetect.eventProblems[#LayerDetect.eventProblems + 1] = event .. ": " .. ns.SafeText(err)
	end
end

on("PLAYER_TARGET_CHANGED", function()
	LayerDetect.Observe("target", "target")
end)
on("UPDATE_MOUSEOVER_UNIT", function()
	LayerDetect.Observe("mouseover", "mouseover")
end)
on("NAME_PLATE_UNIT_ADDED", function(_, unit)
	LayerDetect.Observe(unit, "nameplate")
end)
on("PLAYER_ENTERING_WORLD", function()
	zoneKeyAtEvent = LayerDetect.CurrentZone().key
	LayerDetect.Invalidate("loading")
end)
on("LOADING_SCREEN_ENABLED", function()
	LayerDetect.Invalidate("loading")
end)
on("ZONE_CHANGED_NEW_AREA", function()
	local key = LayerDetect.CurrentZone().key
	if key ~= zoneKeyAtEvent then
		zoneKeyAtEvent = key
		LayerDetect.Invalidate("zone")
	end
end)
on("GROUP_JOINED", function()
	LayerDetect.Invalidate("group")
end)
on("GROUP_LEFT", function()
	LayerDetect.Invalidate("group")
end)
