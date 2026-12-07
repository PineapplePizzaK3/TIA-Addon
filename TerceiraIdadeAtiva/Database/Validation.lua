local _, ns = ...

-- Schema validation for every record type. Each validator builds a NEW table from a
-- whitelist of fields, so unknown or oversized data from a peer never reaches storage.
-- Returns the clean record, or nil plus a reason.
local Util = ns.Util

local Validation = {}
ns.Validation = Validation

Validation.PRIORITIES = { "Normal", "Important", "Urgent" }
Validation.ROLES = { "Tank", "Healer", "DPS", "Flex" }
Validation.LANGUAGES = { "EN", "PT" }
Validation.ROTATIONS = { "sequential", "random" }

Validation.LIMITS = {
	id = 48,
	name = 48,
	title = 60,
	message = 600,
	description = 500,
	short = 80,
	notes = 300,
	template = 240,
	maxEventParticipants = 100,
	maxSkill = 999,
	farFuture = 3 * 365 * 86400,
	clockSkew = 600,
}

local function oneOf(list, value)
	for _, item in ipairs(list) do
		if item == value then
			return true
		end
	end
	return false
end
Validation.OneOf = oneOf

local function isFiniteNumber(value)
	return type(value) == "number" and value == value and value > -1e12 and value < 1e12
end

local function text(value, max, allowNewlines)
	if type(value) ~= "string" then
		return nil
	end
	return Util.CleanText(value, max, allowNewlines)
end

local function integer(value, low, high)
	if not isFiniteNumber(value) then
		return nil
	end
	value = math.floor(value)
	if value < low or value > high then
		return nil
	end
	return value
end

function Validation.IsValidId(id)
	return type(id) == "string" and #id >= 1 and #id <= Validation.LIMITS.id and id:match("^[%w_%-:%.]+$") ~= nil
end

-- id, updatedAt, updatedBy, deleted: shared by every synced record.
local function common(raw, now)
	if type(raw) ~= "table" then
		return nil, "not a table"
	end
	if not Validation.IsValidId(raw.id) then
		return nil, "bad id"
	end
	local updatedAt = integer(raw.updatedAt, 0, 4102444800)
	if not updatedAt then
		return nil, "bad updatedAt"
	end
	if now and updatedAt > now + Validation.LIMITS.clockSkew then
		return nil, "updatedAt is in the future"
	end
	local by = text(raw.updatedBy, Validation.LIMITS.name)
	if not by then
		return nil, "bad updatedBy"
	end
	return {
		id = raw.id,
		updatedAt = updatedAt,
		updatedBy = by,
		deleted = raw.deleted == true or nil,
	}
end

-- Deleted records are kept as tombstones: only the common fields survive.
local function finish(clean, raw, build)
	if clean.deleted then
		-- Keep the owner so a deleted record can be re-created by the same member later.
		clean.character = text(raw.character, Validation.LIMITS.name)
		return clean
	end
	local ok, reason = build(clean, raw)
	if not ok then
		return nil, reason
	end
	return clean
end

function Validation.Announcement(raw, now)
	local clean, reason = common(raw, now)
	if not clean then
		return nil, reason
	end
	return finish(clean, raw, function(c, r)
		c.title = text(r.title, Validation.LIMITS.title)
		c.message = text(r.message, Validation.LIMITS.message, true)
		c.author = text(r.author, Validation.LIMITS.name)
		c.priority = r.priority
		c.createdAt = integer(r.createdAt, 0, 4102444800)
		c.expiresAt = integer(r.expiresAt or 0, 0, 4102444800)
		if not (c.title and c.title ~= "" and c.message and c.message ~= "" and c.author) then
			return false, "missing title, message or author"
		end
		if not oneOf(Validation.PRIORITIES, c.priority) then
			return false, "bad priority"
		end
		if not (c.createdAt and c.expiresAt) then
			return false, "bad time"
		end
		return true
	end)
end

function Validation.Event(raw, now)
	local clean, reason = common(raw, now)
	if not clean then
		return nil, reason
	end
	return finish(clean, raw, function(c, r)
		c.title = text(r.title, Validation.LIMITS.title)
		c.description = text(r.description or "", Validation.LIMITS.description, true)
		c.activity = text(r.activity or "", Validation.LIMITS.short)
		c.location = text(r.location or "", Validation.LIMITS.short)
		c.notes = text(r.notes or "", Validation.LIMITS.notes, true)
		c.createdBy = text(r.createdBy, Validation.LIMITS.name)
		c.startsAt = integer(r.startsAt, 1, 4102444800)
		c.maxParticipants = integer(r.maxParticipants or 0, 0, Validation.LIMITS.maxEventParticipants)
		c.status = r.status
		-- Required roles: letters from "TDHF" (Tank, DPS, Healer, Flex), e.g. "THD".
		local roles = type(r.roles) == "string" and r.roles or ""
		if roles:find("[^TDHF]") or #roles > 4 then
			return false, "bad roles"
		end
		c.roles = roles
		if not (c.title and c.title ~= "" and c.createdBy and c.startsAt and c.maxParticipants) then
			return false, "missing title, creator, time or capacity"
		end
		if c.status ~= "active" and c.status ~= "cancelled" then
			return false, "bad status"
		end
		return true
	end)
end

function Validation.Registration(raw, now)
	local clean, reason = common(raw, now)
	if not clean then
		return nil, reason
	end
	return finish(clean, raw, function(c, r)
		c.eventId = r.eventId
		c.character = text(r.character, Validation.LIMITS.name)
		c.role = r.role
		if not Validation.IsValidId(c.eventId) or not (c.character and c.character ~= "") then
			return false, "bad event or character"
		end
		if not oneOf(Validation.ROLES, c.role) then
			return false, "bad role"
		end
		return true
	end)
end

function Validation.Profession(raw, now)
	local clean, reason = common(raw, now)
	if not clean then
		return nil, reason
	end
	return finish(clean, raw, function(c, r)
		c.character = text(r.character, Validation.LIMITS.name)
		c.profession = r.profession
		c.skill = integer(r.skill, 0, Validation.LIMITS.maxSkill)
		-- Optional: older records (and older clients) have neither field.
		c.maxSkill = integer(r.maxSkill, 1, Validation.LIMITS.maxSkill)
		c.source = r.source == "detected" and "detected" or "manual"
		c.spec = text(r.spec or "", Validation.LIMITS.short)
		c.services = text(r.services or "", Validation.LIMITS.notes, true)
		c.verified = r.verified == true
		c.verifiedBy = c.verified and text(r.verifiedBy or "", Validation.LIMITS.name) or ""
		if not (c.character and c.character ~= "" and c.skill) then
			return false, "bad character or skill"
		end
		if not oneOf(ns.Config.PROFESSIONS, c.profession) then
			return false, "unknown profession"
		end
		return true
	end)
end

function Validation.MemberMeta(raw, now)
	local clean, reason = common(raw, now)
	if not clean then
		return nil, reason
	end
	return finish(clean, raw, function(c, r)
		c.character = text(r.character, Validation.LIMITS.name)
		c.alts = text(r.alts or "", Validation.LIMITS.short)
		c.roles = text(r.roles or "", Validation.LIMITS.short)
		c.notes = text(r.notes or "", Validation.LIMITS.notes, true)
		if not (c.character and c.character ~= "") then
			return false, "bad character"
		end
		return true
	end)
end

function Validation.Template(raw, now)
	local clean, reason = common(raw, now)
	if not clean then
		return nil, reason
	end
	return finish(clean, raw, function(c, r)
		c.name = text(r.name, Validation.LIMITS.name)
		c.text = text(r.text, Validation.LIMITS.template)
		c.language = r.language
		c.enabled = r.enabled == true
		if not (c.name and c.name ~= "" and c.text and c.text ~= "") then
			return false, "missing name or text"
		end
		if not oneOf(Validation.LANGUAGES, c.language) then
			return false, "bad language"
		end
		return true
	end)
end

-- Limits are deliberately conservative: recruitment messages to public channels must
-- never be sent faster than this, whatever a synced config says.
Validation.MIN_INTERVAL_MINUTES = 10
Validation.MAX_INTERVAL_MINUTES = 240
Validation.MAX_PER_HOUR_CAP = 6

function Validation.RecruitmentConfig(raw, now)
	local clean, reason = common(raw, now)
	if not clean then
		return nil, reason
	end
	return finish(clean, raw, function(c, r)
		c.channelName = text(r.channelName or "", Validation.LIMITS.name)
		c.intervalMinutes = integer(r.intervalMinutes, Validation.MIN_INTERVAL_MINUTES, Validation.MAX_INTERVAL_MINUTES)
		c.maxPerHour = integer(r.maxPerHour, 1, Validation.MAX_PER_HOUR_CAP)
		c.rotation = r.rotation
		c.autoStartOnLogin = r.autoStartOnLogin == true
		-- Automatic sending is not possible on this client (README section 6.1).
		c.autoSendAllowed = false
		if not (c.channelName and c.intervalMinutes and c.maxPerHour) then
			return false, "interval or limit out of range"
		end
		if not oneOf(Validation.ROTATIONS, c.rotation) then
			return false, "bad rotation"
		end
		return true
	end)
end

Validation.SESSION_STATES = { "active", "paused", "inactive" }

function Validation.RecruitmentSession(raw, now)
	local clean, reason = common(raw, now)
	if not clean then
		return nil, reason
	end
	return finish(clean, raw, function(c, r)
		c.owner = text(r.owner or "", Validation.LIMITS.name)
		c.state = r.state
		c.heartbeatAt = integer(r.heartbeatAt or 0, 0, 4102444800)
		c.startedAt = integer(r.startedAt or 0, 0, 4102444800)
		c.sentCount = integer(r.sentCount or 0, 0, 100000)
		c.nextAt = integer(r.nextAt or 0, 0, 4102444800)
		if not (c.owner and c.heartbeatAt and c.startedAt and c.sentCount and c.nextAt) then
			return false, "bad session"
		end
		if not oneOf(Validation.SESSION_STATES, c.state) then
			return false, "bad state"
		end
		return true
	end)
end

-- LFG posts and interest. Both carry `v` (Config.LFG.RECORD_VERSION); a record from a newer
-- format is refused with a reason that names the version, never half-read.
Validation.LFG_MODES = { "LFM", "LFG" }
Validation.LFG_POST_STATES = { "open", "closed" }
Validation.LFG_INTEREST_STATES = { "active", "withdrawn" }
Validation.LFG_ROLES = { "Tank", "Healer", "DPS" }

local function lfgVersion(r)
	local v = integer(r.v, 1, 1000)
	if not v then
		return nil, "bad LFG record version"
	end
	if v > ns.Config.LFG.RECORD_VERSION then
		return nil, ("LFG record format v%d is newer than this addon (v%d); update the addon"):format(v, ns.Config.LFG.RECORD_VERSION)
	end
	return v
end

local function maxLifetime()
	return ns.Config.LFG.MAX_DURATION_MINUTES * 60
end

function Validation.LFGPost(raw, now)
	local clean, reason = common(raw, now)
	if not clean then
		return nil, reason
	end
	return finish(clean, raw, function(c, r)
		local v, why = lfgVersion(r)
		if not v then
			return false, why
		end
		local cfg = ns.Config.LFG
		c.v = v
		c.owner = text(r.owner, Validation.LIMITS.name)
		c.mode = r.mode
		c.category = r.category
		c.activity = r.activity
		c.note = text(r.note or "", cfg.NOTE_LENGTH)
		c.roles = r.roles
		c.minLevel = integer(r.minLevel, 1, 100)
		c.maxLevel = integer(r.maxLevel, 1, 100)
		c.slots = integer(r.slots, 1, cfg.MAX_SLOTS)
		c.createdAt = integer(r.createdAt, 1, 4102444800)
		c.expiresAt = integer(r.expiresAt, 1, 4102444800)
		c.status = r.status
		if not (c.owner and c.owner ~= "") then
			return false, "missing owner"
		end
		if not oneOf(Validation.LFG_MODES, c.mode) then
			return false, "bad mode"
		end
		if not oneOf(ns.Activities.CATEGORIES, c.category) then
			return false, "bad category"
		end
		-- An activity key this version does not know (a newer list) is kept and shown as unknown.
		if not (type(c.activity) == "string" and c.activity:match("^[%w_]+$") and #c.activity <= 32) then
			return false, "bad activity"
		end
		local known = ns.Activities.Get(c.activity)
		if known and known.category ~= c.category then
			return false, "activity does not match its category"
		end
		if type(c.roles) ~= "string" or c.roles == "" or #c.roles > 3 or c.roles:find("[^THD]") then
			return false, "bad roles"
		end
		if not (c.minLevel and c.maxLevel and c.minLevel <= c.maxLevel) then
			return false, "bad level range"
		end
		if not (c.slots and c.createdAt and c.expiresAt) then
			return false, "bad slots or time"
		end
		if c.expiresAt <= c.createdAt or c.expiresAt - c.createdAt > maxLifetime() then
			return false, "bad expiry"
		end
		if c.createdAt > c.updatedAt + Validation.LIMITS.clockSkew then
			return false, "created after its last update"
		end
		if not oneOf(Validation.LFG_POST_STATES, c.status) then
			return false, "bad status"
		end
		return true
	end)
end

function Validation.LFGInterest(raw, now)
	local clean, reason = common(raw, now)
	if not clean then
		return nil, reason
	end
	return finish(clean, raw, function(c, r)
		local v, why = lfgVersion(r)
		if not v then
			return false, why
		end
		c.v = v
		c.postId = r.postId
		c.character = text(r.character, Validation.LIMITS.name)
		c.role = r.role
		c.status = r.status
		c.expiresAt = integer(r.expiresAt, 1, 4102444800)
		-- Self-reported by the member's own client; the post owner prefers the guild roster.
		c.level = integer(r.level or 0, 0, 100)
		c.classFile = type(r.classFile) == "string" and r.classFile:match("^%u+$") and #r.classFile <= 16 and r.classFile or ""
		if not Validation.IsValidId(c.postId) or not (c.character and c.character ~= "") then
			return false, "bad post or character"
		end
		if not oneOf(Validation.LFG_ROLES, c.role) then
			return false, "bad role"
		end
		if not oneOf(Validation.LFG_INTEREST_STATES, c.status) then
			return false, "bad status"
		end
		if not (c.expiresAt and c.level) then
			return false, "bad expiry or level"
		end
		if c.expiresAt > c.updatedAt + maxLifetime() + Validation.LIMITS.clockSkew then
			return false, "expiry too far ahead"
		end
		return true
	end)
end

-- Highest rank index (0 = guild master) that counts as officer. Only the guild master
-- may set it.
function Validation.GuildSettings(raw, now)
	local clean, reason = common(raw, now)
	if not clean then
		return nil, reason
	end
	return finish(clean, raw, function(c, r)
		c.officerRankCutoff = integer(r.officerRankCutoff, 0, 9)
		if not c.officerRankCutoff then
			return false, "bad cutoff"
		end
		return true
	end)
end
