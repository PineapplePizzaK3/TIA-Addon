local _, ns = ...

-- Registry of every synced collection: where it lives in SavedVariables, how to validate
-- a record, and WHO may write it. The same rules apply to local edits and to records
-- received from other members, so the UI can never do more than a peer could.
--
-- Conflict handling: last writer wins by (updatedAt, updatedBy, id). Deletions are
-- tombstones (deleted = true) so they sync like any other change.
local Util = ns.Util
local Validation = ns.Validation

local Collections = {}
ns.Collections = Collections

local TOMBSTONE_DAYS = 30

-- Member-owned collections any online guild peer may retransmit. Receivers still require the
-- sender to be in the local roster; deletions and the verified flag stay owner/officer-only.
-- Addon messages are not authentication: gossip copies are labelled "synced" in the UI.
local GOSSIP = {
	professions = true,
	memberMeta = true,
	registrations = true,
}

-- Local-only annotations; never put on the wire (see ForWire).
local LOCAL_ONLY = { syncedFrom = true, syncedAt = true }

local defs = {}
local order = {}
local listeners = {}

local function norm(name)
	return Util.NormalizeName(name)
end

local same = Util.SameCharacter

function Collections.RegistrationId(eventId, character)
	return ("r:%s:%d"):format(eventId, Util.Hash(norm(character) or ""))
end

function Collections.ProfessionId(character, profession)
	return ("p:%d:%s"):format(Util.Hash(norm(character) or ""), profession)
end

function Collections.MemberMetaId(character)
	return ("m:%d"):format(Util.Hash(norm(character) or ""))
end

function Collections.LFGInterestId(postId, character)
	return ("i:%s:%d"):format(postId, Util.Hash(norm(character) or ""))
end

function Collections.AllowsGossip(name)
	return GOSSIP[name] == true
end

-- Copy of a record safe to send: drops reception stamps so peers do not inherit our labels.
function Collections.ForWire(record)
	if type(record) ~= "table" then
		return record
	end
	local out = Util.Copy(record)
	for key in pairs(LOCAL_ONLY) do
		out[key] = nil
	end
	return out
end

-- Honest origin on THIS computer: "synced" | "detected" | "manual".
-- "detected" is only meaningful for professions (game API on the owner's client).
function Collections.OriginOf(record)
	if type(record) ~= "table" then
		return "manual"
	end
	if type(record.syncedFrom) == "string" and record.syncedFrom ~= "" then
		return "synced"
	end
	if record.source == "detected" then
		return "detected"
	end
	return "manual"
end

-- ctx = { sender = name as given, officer = bool, leader = bool, existing = record|nil, remote = bool }
local function officerOnly(_, ctx)
	if ctx.officer then
		return true
	end
	return false, "officers only"
end

local function ownOrOfficer(record, ctx)
	if ctx.officer then
		return true
	end
	if not same(record.character, ctx.sender) then
		return false, "not your character"
	end
	if ctx.existing and ctx.existing.character and not same(ctx.existing.character, record.character) then
		return false, "record belongs to someone else"
	end
	return true
end

-- Live member-owned records may arrive from any guild peer (gossip). Tombstones stay strict.
local function gossipOrOwn(record, ctx, ownerCheck)
	if record.deleted then
		return ownerCheck(record, ctx)
	end
	if ctx.remote then
		return true
	end
	return ownerCheck(record, ctx)
end

local function define(def)
	defs[def.name] = def
	order[#order + 1] = def.name
end

define({
	name = "announcements",
	container = function(db) return db.announcements end,
	validate = Validation.Announcement,
	authorize = officerOnly,
	max = 150,
})
define({
	name = "events",
	container = function(db) return db.events end,
	validate = Validation.Event,
	authorize = officerOnly,
	max = 200,
})
define({
	name = "registrations",
	container = function(db) return db.registrations end,
	validate = Validation.Registration,
	authorize = function(record, ctx)
		if record.id ~= Collections.RegistrationId(record.eventId or "", record.character or "") and not record.deleted then
			return false, "registration id does not match"
		end
		if record.deleted then
			-- A tombstone carries no character; only the existing owner or an officer may delete.
			if ctx.officer then
				return true
			end
			if ctx.existing and same(ctx.existing.character, ctx.sender) then
				return true
			end
			return false, "not your registration"
		end
		return gossipOrOwn(record, ctx, ownOrOfficer)
	end,
	max = 3000,
})
define({
	name = "professions",
	container = function(db) return db.professions end,
	validate = Validation.Profession,
	authorize = function(record, ctx)
		if record.deleted then
			if ctx.officer then
				return true
			end
			if ctx.existing and same(ctx.existing.character, ctx.sender) then
				return true
			end
			return false, "not your record"
		end
		if record.id ~= Collections.ProfessionId(record.character, record.profession) then
			return false, "profession id does not match"
		end
		-- Only an officer's own message can carry the verified flag.
		if record.verified and not ctx.officer then
			record.verified = false
			record.verifiedBy = ""
		end
		return gossipOrOwn(record, ctx, ownOrOfficer)
	end,
	max = 1500,
})
define({
	name = "memberMeta",
	container = function(db) return db.memberMeta end,
	validate = Validation.MemberMeta,
	authorize = function(record, ctx)
		if record.deleted then
			if ctx.officer or (ctx.existing ~= nil and same(ctx.existing.character, ctx.sender)) then
				return true
			end
			return false, "not your record"
		end
		if record.id ~= Collections.MemberMetaId(record.character) then
			return false, "member id does not match"
		end
		return gossipOrOwn(record, ctx, ownOrOfficer)
	end,
	max = 1000,
})
define({
	name = "templates",
	container = function(db) return db.recruitment.templates end,
	validate = Validation.Template,
	authorize = officerOnly,
	max = 40,
})
define({
	name = "recruitmentConfig",
	container = function(db) return db.shared.recruitmentConfig end,
	validate = Validation.RecruitmentConfig,
	authorize = function(record, ctx)
		if record.id ~= "main" then
			return false, "bad singleton id"
		end
		return officerOnly(record, ctx)
	end,
	max = 1,
})
define({
	name = "recruitmentSession",
	container = function(db) return db.shared.recruitmentSession end,
	validate = Validation.RecruitmentSession,
	authorize = function(record, ctx)
		if record.id ~= "main" then
			return false, "bad singleton id"
		end
		return officerOnly(record, ctx)
	end,
	max = 1,
})
define({
	name = "guildSettings",
	container = function(db) return db.shared.guildSettings end,
	validate = Validation.GuildSettings,
	authorize = function(record, ctx)
		if record.id ~= "main" then
			return false, "bad singleton id"
		end
		if ctx.leader then
			return true
		end
		return false, "guild master only"
	end,
	max = 1,
})

-- LFG records expire (`expired`): an expired record is never stored, relayed or listed, and
-- PruneExpired removes it without a tombstone. Closing is a status change, not a delete.
local function lfgExpired(record, now)
	return type(record.expiresAt) ~= "number" or record.expiresAt <= now
end

local function openPostsOf(owner, exceptId, now)
	local count = 0
	for _, post in ipairs(Collections.List("lfg")) do
		if post.id ~= exceptId and post.status == "open" and not lfgExpired(post, now) and same(post.owner, owner) then
			count = count + 1
		end
	end
	return count
end

define({
	name = "lfg",
	container = function(db) return db.lfg.posts end,
	validate = Validation.LFGPost,
	expired = lfgExpired,
	authorize = function(record, ctx)
		if record.deleted then
			return false, "LFG posts are closed, not deleted"
		end
		if not same(record.owner, ctx.sender) then
			return false, "not your post"
		end
		if ctx.existing and not same(ctx.existing.owner, record.owner) then
			return false, "post belongs to someone else"
		end
		if record.status == "open" and openPostsOf(record.owner, record.id, Util.Now()) >= ns.Config.LFG.MAX_OPEN_PER_OWNER then
			return false, "too many open posts"
		end
		return true
	end,
	max = 300,
})
define({
	name = "lfgInterest",
	container = function(db) return db.lfg.interests end,
	validate = Validation.LFGInterest,
	expired = lfgExpired,
	authorize = function(record, ctx)
		if record.deleted then
			return false, "interest is withdrawn, not deleted"
		end
		if record.id ~= Collections.LFGInterestId(record.postId, record.character) then
			return false, "interest id does not match"
		end
		if not same(record.character, ctx.sender) then
			return false, "not your character"
		end
		if ctx.existing and not same(ctx.existing.character, record.character) then
			return false, "record belongs to someone else"
		end
		return true
	end,
	max = 1500,
})

function Collections.Names()
	return order
end

function Collections.Get(name)
	return defs[name]
end

local function container(name)
	local def = defs[name]
	if not (def and ns.db) then
		return nil
	end
	return def.container(ns.db)
end

-- Newer wins; ties are broken the same way on every client so all converge.
function Collections.IsNewer(candidate, existing)
	if not existing then
		return true
	end
	if candidate.updatedAt ~= existing.updatedAt then
		return candidate.updatedAt > existing.updatedAt
	end
	if candidate.updatedBy ~= existing.updatedBy then
		return candidate.updatedBy > existing.updatedBy
	end
	return false
end

function Collections.Subscribe(fn)
	listeners[#listeners + 1] = fn
end

local function notify(name, id, source)
	for _, fn in ipairs(listeners) do
		local ok, err = pcall(fn, name, id, source)
		if not ok then
			ns.ReportError("collection listener", err)
		end
	end
end

-- Reads -------------------------------------------------------------------------------

function Collections.GetRecord(name, id)
	local store = container(name)
	return store and store[id] or nil
end

-- Live records (no tombstones) as an array, unsorted.
function Collections.List(name)
	local out = {}
	local store = container(name)
	if store then
		for _, record in pairs(store) do
			if not record.deleted then
				out[#out + 1] = record
			end
		end
	end
	return out
end

-- Number of records, tombstones included, and a change-detection hash.
function Collections.Digest(name)
	local store = container(name)
	local count, sum = 0, 0
	if store then
		for id, record in pairs(store) do
			count = count + 1
			sum = (sum + Util.Hash(id) + (record.updatedAt or 0) % 1000003) % 2147483647
		end
	end
	return ("%d:%d"):format(count, sum)
end

-- id -> updatedAt for every record (tombstones included).
function Collections.Inventory(name)
	local out = {}
	local store = container(name)
	if store then
		for id, record in pairs(store) do
			out[id] = record.updatedAt or 0
		end
	end
	return out
end

-- Writes ------------------------------------------------------------------------------

local function countRecords(store)
	return Util.Count(store)
end

local function store(name, record, source)
	local target = container(name)
	local def = defs[name]
	if not (target and def) then
		return false, "storage not ready"
	end
	if not target[record.id] and countRecords(target) >= def.max then
		return false, "collection is full"
	end
	target[record.id] = record
	notify(name, record.id, source)
	return true
end

-- Applies a record received from another member. `sender` is the addon-message sender
-- string; `trust` = { officer = bool, leader = bool } comes from the local roster,
-- never from the message. Accepted gossip copies are stamped with syncedFrom/syncedAt
-- (local only) so the UI can label them honestly.
-- Returns "applied", "stale" or "rejected", plus a reason.
function Collections.ApplyRemote(name, raw, sender, trust)
	local def = defs[name]
	if not def then
		return "rejected", "unknown collection"
	end
	local target = container(name)
	if not target then
		return "rejected", "storage not ready"
	end
	local now = Util.Now()
	local record, reason = def.validate(raw, now)
	if not record then
		return "rejected", "invalid: " .. tostring(reason)
	end
	if def.expired and def.expired(record, now) then
		return "stale"
	end
	local existing = target[record.id]
	if not Collections.IsNewer(record, existing) then
		return "stale"
	end
	local ok, why = def.authorize(record, {
		sender = sender,
		officer = trust.officer == true,
		leader = trust.leader == true,
		existing = existing,
		remote = true,
	})
	if not ok then
		return "rejected", why or "not allowed"
	end
	record.syncedFrom = sender
	record.syncedAt = Util.Now()
	local stored, storeReason = store(name, record, "remote")
	if not stored then
		return "rejected", storeReason
	end
	return "applied"
end

-- Live member-owned records may be retransmitted by any peer that already holds them.
-- Officer-only data and tombstones still require the sender to be allowed to write them.
function Collections.CanRelay(name, record)
	local def = defs[name]
	if not (def and ns.db and type(record) == "table") then
		return false
	end
	if def.expired and def.expired(record, Util.Now()) then
		return false
	end
	if GOSSIP[name] and not record.deleted then
		return true
	end
	local ok = def.authorize(Util.Copy(record), {
		sender = ns.Roster.PlayerName(),
		officer = ns.Permissions.IsOfficer(),
		leader = ns.Permissions.IsLeader(),
		existing = container(name) and container(name)[record.id] or nil,
		remote = false,
	})
	return ok == true
end

-- Local edit. `fields` are the new field values; common fields are stamped here.
-- Returns the stored record, or nil plus a reason shown to the user.
function Collections.Put(name, fields)
	local def = defs[name]
	local target = container(name)
	if not (def and target and ns.db) then
		return nil, "Saved data is not ready."
	end
	local existing = target[fields.id]
	local me = ns.Roster.PlayerName()
	local now = Util.Now()
	local candidate = Util.Copy(fields)
	candidate.updatedAt = existing and math.max(now, (existing.updatedAt or 0) + 1) or now
	candidate.updatedBy = me
	-- A local write is authoritative for this computer: drop any previous sync stamp.
	candidate.syncedFrom = nil
	candidate.syncedAt = nil
	local record, reason = def.validate(candidate, now + Validation.LIMITS.clockSkew)
	if not record then
		return nil, "Invalid data: " .. tostring(reason)
	end
	if def.expired and def.expired(record, now) then
		return nil, "This has already expired."
	end
	local ok, why = def.authorize(record, {
		sender = me,
		officer = ns.Permissions.IsOfficer(),
		leader = ns.Permissions.IsLeader(),
		existing = existing,
		remote = false,
	})
	if not ok then
		return nil, why or "You are not allowed to do that."
	end
	record.syncedFrom = nil
	record.syncedAt = nil
	local stored, storeReason = store(name, record, "local")
	if not stored then
		return nil, "Could not save: " .. tostring(storeReason)
	end
	if ns.Sync then
		ns.Sync.Publish(name, record)
	end
	return record
end

-- Local delete: writes a tombstone.
function Collections.Delete(name, id)
	local existing = Collections.GetRecord(name, id)
	if not existing then
		return nil, "That entry no longer exists."
	end
	return Collections.Put(name, { id = id, deleted = true, character = existing.character })
end

-- Housekeeping ------------------------------------------------------------------------

-- Drops old tombstones. Run at login, never during sync.
function Collections.PruneTombstones()
	if not ns.db then
		return 0
	end
	local cutoff = Util.Now() - TOMBSTONE_DAYS * 86400
	local removed = 0
	for _, name in ipairs(order) do
		local target = container(name)
		if target then
			for id, record in pairs(target) do
				if record.deleted and (record.updatedAt or 0) < cutoff then
					target[id] = nil
					removed = removed + 1
				end
			end
		end
	end
	return removed
end

-- Removes expired records of collections that expire (LFG). No tombstones: every client
-- drops them by itself.
function Collections.PruneExpired(now)
	if not ns.db then
		return 0
	end
	now = now or Util.Now()
	local removed = 0
	for _, name in ipairs(order) do
		local def = defs[name]
		local target = def.expired and container(name)
		if target then
			local changed = false
			for id, record in pairs(target) do
				if def.expired(record, now) then
					target[id] = nil
					removed = removed + 1
					changed = true
				end
			end
			if changed then
				notify(name, nil, "expired")
			end
		end
	end
	return removed
end

-- Removes every synced record from this computer (Administration, with confirmation).
function Collections.ClearAll()
	if not ns.db then
		return
	end
	for _, name in ipairs(order) do
		local target = container(name)
		if target then
			for id in pairs(target) do
				target[id] = nil
			end
		end
		notify(name, nil, "clear")
	end
end

ns.On("PLAYER_LOGIN", function()
	Collections.PruneTombstones()
end)
