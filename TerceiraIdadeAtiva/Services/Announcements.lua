local _, ns = ...

-- Officer announcements. Writing is officer-only (enforced in Database/Collections.lua for
-- local edits and for records received from other members alike).
local Util = ns.Util
local Collections = ns.Collections

local Announcements = {}
ns.Announcements = Announcements

local PRIORITY_RANK = { Urgent = 3, Important = 2, Normal = 1 }
Announcements.PRIORITY_RANK = PRIORITY_RANK

function Announcements.IsExpired(announcement, now)
	local expires = announcement.expiresAt
	return type(expires) == "number" and expires > 0 and expires <= (now or Util.Now())
end

-- Urgent first, then newest. Expired announcements are hidden unless asked for.
function Announcements.List(includeExpired)
	local now = Util.Now()
	local list = {}
	for _, record in ipairs(Collections.List("announcements")) do
		if includeExpired or not Announcements.IsExpired(record, now) then
			list[#list + 1] = record
		end
	end
	table.sort(list, function(a, b)
		local pa, pb = PRIORITY_RANK[a.priority] or 0, PRIORITY_RANK[b.priority] or 0
		if pa ~= pb then
			return pa > pb
		end
		if a.createdAt ~= b.createdAt then
			return a.createdAt > b.createdAt
		end
		return a.id < b.id
	end)
	return list
end

function Announcements.Get(id)
	local record = Collections.GetRecord("announcements", id)
	if record and not record.deleted then
		return record
	end
	return nil
end

-- fields: id (optional, edit), title, message, priority, expiresAt (0 = never)
function Announcements.Save(fields)
	local existing = fields.id and Announcements.Get(fields.id)
	local now = Util.Now()
	return Collections.Put("announcements", {
		id = existing and existing.id or Util.NewId("a"),
		title = fields.title,
		message = fields.message,
		priority = fields.priority or "Normal",
		author = existing and existing.author or ns.Roster.PlayerName(),
		createdAt = existing and existing.createdAt or now,
		expiresAt = fields.expiresAt or 0,
	})
end

function Announcements.Remove(id)
	return Collections.Delete("announcements", id)
end
