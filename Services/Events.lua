local _, ns = ...

-- Guild events and sign-ups. Officers write events; members write only their own
-- registration (see the authorize rules in Database/Collections.lua).
local Util = ns.Util
local Collections = ns.Collections

local Events = {}
ns.Events = Events

local PAST_AFTER_SECONDS = 2 * 3600
Events.ROLE_LETTERS = { Tank = "T", Healer = "H", DPS = "D", Flex = "F" }
Events.ROLE_ORDER = { "Tank", "Healer", "DPS", "Flex" }

function Events.IsPast(event, now)
	return event.startsAt + PAST_AFTER_SECONDS < (now or Util.Now())
end

function Events.Get(id)
	local record = Collections.GetRecord("events", id)
	if record and not record.deleted then
		return record
	end
	return nil
end

-- Soonest first. Past events are hidden unless asked for; cancelled ones are always listed
-- (members should see that an event was cancelled) until they are past.
function Events.List(includePast)
	local now = Util.Now()
	local list = {}
	for _, record in ipairs(Collections.List("events")) do
		if includePast or not Events.IsPast(record, now) then
			list[#list + 1] = record
		end
	end
	table.sort(list, function(a, b)
		if a.startsAt ~= b.startsAt then
			return a.startsAt < b.startsAt
		end
		return a.id < b.id
	end)
	return list
end

-- Required roles as an array of role names, from the stored letters.
function Events.RequiredRoles(event)
	local out = {}
	for _, role in ipairs(Events.ROLE_ORDER) do
		if event.roles:find(Events.ROLE_LETTERS[role], 1, true) then
			out[#out + 1] = role
		end
	end
	return out
end

function Events.RolesToLetters(roleSet)
	local letters = ""
	for _, role in ipairs(Events.ROLE_ORDER) do
		if roleSet[role] then
			letters = letters .. Events.ROLE_LETTERS[role]
		end
	end
	return letters
end

function Events.Registrations(eventId)
	local list = {}
	for _, record in ipairs(Collections.List("registrations")) do
		if record.eventId == eventId then
			list[#list + 1] = record
		end
	end
	table.sort(list, function(a, b)
		if a.updatedAt ~= b.updatedAt then
			return a.updatedAt < b.updatedAt
		end
		return a.character < b.character
	end)
	return list
end

-- total, and a count per role.
function Events.Counts(eventId)
	local counts = { total = 0, Tank = 0, Healer = 0, DPS = 0, Flex = 0 }
	for _, record in ipairs(Events.Registrations(eventId)) do
		counts.total = counts.total + 1
		counts[record.role] = (counts[record.role] or 0) + 1
	end
	return counts
end

-- Open spots, or nil when the event has no limit.
function Events.SpotsLeft(event, counts)
	if event.maxParticipants == 0 then
		return nil
	end
	return event.maxParticipants - (counts or Events.Counts(event.id)).total
end

function Events.MyRegistration(eventId)
	local id = Collections.RegistrationId(eventId, ns.Roster.PlayerName())
	local record = Collections.GetRecord("registrations", id)
	if record and not record.deleted then
		return record
	end
	return nil
end

-- fields: id (optional), title, description, activity, location, startsAt, maxParticipants,
-- roles (letters), notes
function Events.Save(fields)
	local existing = fields.id and Events.Get(fields.id)
	return Collections.Put("events", {
		id = existing and existing.id or Util.NewId("e"),
		title = fields.title,
		description = fields.description or "",
		activity = fields.activity or "",
		location = fields.location or "",
		notes = fields.notes or "",
		startsAt = fields.startsAt,
		maxParticipants = fields.maxParticipants or 0,
		roles = fields.roles or "",
		status = existing and existing.status or "active",
		createdBy = existing and existing.createdBy or ns.Roster.PlayerName(),
	})
end

function Events.SetStatus(id, status)
	local event = Events.Get(id)
	if not event then
		return nil, "That event no longer exists."
	end
	local fields = Util.Copy(event)
	fields.status = status
	return Collections.Put("events", fields)
end

function Events.Cancel(id)
	return Events.SetStatus(id, "cancelled")
end

function Events.Reactivate(id)
	return Events.SetStatus(id, "active")
end

-- Deleting an event also writes tombstones for its registrations so nobody keeps orphans.
function Events.Remove(id)
	for _, registration in ipairs(Events.Registrations(id)) do
		Collections.Delete("registrations", registration.id)
	end
	return Collections.Delete("events", id)
end

-- The logged-in character signs up (or changes role).
function Events.Register(eventId, role)
	local event = Events.Get(eventId)
	if not event then
		return nil, "That event no longer exists."
	end
	if event.status ~= "active" then
		return nil, "This event was cancelled."
	end
	if Events.IsPast(event) then
		return nil, "This event is over."
	end
	if not ns.Validation.OneOf(ns.Validation.ROLES, role) then
		return nil, "Choose a role first."
	end
	local mine = Events.MyRegistration(eventId)
	if not mine and Events.SpotsLeft(event) and Events.SpotsLeft(event) <= 0 then
		return nil, "This event is full."
	end
	local character = ns.Roster.PlayerName()
	return Collections.Put("registrations", {
		id = Collections.RegistrationId(eventId, character),
		eventId = eventId,
		character = character,
		role = role,
	})
end

-- Own registration, or any registration for an officer.
function Events.Unregister(eventId, character)
	local id = Collections.RegistrationId(eventId, character or ns.Roster.PlayerName())
	return Collections.Delete("registrations", id)
end
