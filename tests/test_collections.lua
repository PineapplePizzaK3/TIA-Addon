local T = ...
local Helpers = require("helpers")

local function setup(character)
	local world = Helpers.NewGuild()
	local client = Helpers.Join(world, character or "Member Surname", T.root)
	return client, client.ns.Collections, world
end

local function announcement(client, overrides)
	local now = client.ns.Util.Now()
	local record = {
		id = "a1", title = "Raid night", message = "Bring flasks", priority = "Normal", author = "Officer Surname",
		createdAt = now, expiresAt = 0, updatedAt = now, updatedBy = "Officer Surname",
	}
	for k, v in pairs(overrides or {}) do record[k] = v end
	return record
end

local OFFICER = { officer = true, leader = false }
local MEMBER = { officer = false, leader = false }
local LEADER = { officer = true, leader = true }

T.test("officer-only collections reject members and accept officers", function()
	local client, Collections = setup()
	local result, reason = Collections.ApplyRemote("announcements", announcement(client), "Member Surname", MEMBER)
	T.eq(result, "rejected", "member write")
	T.contains(reason, "officers only", "reason")
	T.eq(#Collections.List("announcements"), 0, "nothing stored")
	T.eq(Collections.ApplyRemote("announcements", announcement(client), "Officer Surname", OFFICER), "applied", "officer write")
	T.eq(#Collections.List("announcements"), 1, "stored")
end)

T.test("a member claiming officer rank in the message gains nothing", function()
	local client, Collections = setup()
	local record = announcement(client, { officer = true, leader = true, trust = { officer = true } })
	T.eq(Collections.ApplyRemote("announcements", record, "Member Surname", MEMBER), "rejected", "extra fields are not authority")
end)

T.test("local edits obey the same rules as remote ones", function()
	local client = setup("Member Surname")
	local record, reason = client.ns.Announcements.Save({ title = "Hi", message = "There" })
	T.eq(record, nil, "member cannot publish")
	T.contains(reason, "officers", "reason")
	local event, why = client.ns.Events.Save({ title = "Raid", startsAt = client.ns.Util.Now() + 3600 })
	T.eq(event, nil, "member cannot create events")
	T.ok(why, "reason given")
end)

T.test("last writer wins, ties break the same way everywhere", function()
	local client, Collections = setup()
	local base = client.ns.Util.Now()
	Collections.ApplyRemote("announcements", announcement(client, { updatedAt = base - 100, title = "Old" }), "Officer Surname", OFFICER)
	T.eq(Collections.ApplyRemote("announcements", announcement(client, { updatedAt = base - 50, title = "Newer" }), "Officer Surname", OFFICER), "applied", "newer")
	T.eq(Collections.ApplyRemote("announcements", announcement(client, { updatedAt = base - 80, title = "Middle" }), "Officer Surname", OFFICER), "stale", "older is stale")
	T.eq(Collections.GetRecord("announcements", "a1").title, "Newer", "newest kept")
	T.eq(Collections.ApplyRemote("announcements", announcement(client, { updatedAt = base - 50, title = "Tie", updatedBy = "Zed Surname" }), "Officer Surname", OFFICER), "applied", "tie: higher updatedBy wins")
	T.eq(Collections.ApplyRemote("announcements", announcement(client, { updatedAt = base - 50, title = "Tie2", updatedBy = "Alpha Surname" }), "Officer Surname", OFFICER), "stale", "tie: lower loses")
end)

T.test("invalid records are rejected, never stored", function()
	local client, Collections = setup()
	for label, record in pairs({
		badPriority = announcement(client, { priority = "Mega" }),
		noTitle = announcement(client, { title = "" }),
		badId = announcement(client, { id = "has space" }),
		futureTime = announcement(client, { updatedAt = client.ns.Util.Now() + 86400 }),
		notTable = "string",
	}) do
		local result = Collections.ApplyRemote("announcements", record, "Officer Surname", OFFICER)
		T.eq(result, "rejected", label)
	end
	T.eq(Collections.ApplyRemote("nonsense", announcement(client), "Officer Surname", OFFICER), "rejected", "unknown collection")
	T.eq(#Collections.List("announcements"), 0, "nothing stored")
end)

T.test("text is cleaned and truncated on the way in", function()
	local client, Collections = setup()
	Collections.ApplyRemote("announcements", announcement(client, { title = "|cffff0000Red|r " .. string.rep("x", 200), message = "a|Hitem:1|h[b]|h" }), "Officer Surname", OFFICER)
	local stored = Collections.GetRecord("announcements", "a1")
	T.ok(#stored.title <= 60, "title truncated")
	T.falsy(stored.title:find("|", 1, true), "no escape codes")
	T.falsy(stored.message:find("|", 1, true), "no hyperlinks")
end)

T.test("registrations: own only, officers may remove", function()
	local client, Collections = setup("Member Surname")
	local now = client.ns.Util.Now()
	local eventId = "e1"
	local function registration(character, by)
		return { id = Collections.RegistrationId(eventId, character), eventId = eventId, character = character, role = "DPS", updatedAt = now, updatedBy = by }
	end
	T.eq(Collections.ApplyRemote("registrations", registration("Membertwo Surname", "Membertwo Surname"), "Membertwo Surname", MEMBER), "applied", "own sign-up")
	T.eq(Collections.ApplyRemote("registrations", registration("Member Surname", "Membertwo Surname"), "Membertwo Surname", MEMBER), "rejected", "signing up someone else")
	T.eq(Collections.ApplyRemote("registrations", registration("Member Surname", "Officer Surname"), "Officer Surname", OFFICER), "applied", "officer may sign someone up")

	local id = Collections.RegistrationId(eventId, "Membertwo Surname")
	local tombstone = { id = id, deleted = true, character = "Membertwo Surname", updatedAt = now + 5, updatedBy = "Member Surname" }
	T.eq(Collections.ApplyRemote("registrations", tombstone, "Member Surname", MEMBER), "rejected", "another member cannot cancel it")
	tombstone.updatedBy = "Officer Surname"
	T.eq(Collections.ApplyRemote("registrations", tombstone, "Officer Surname", OFFICER), "applied", "officer can remove")
	T.ok(Collections.GetRecord("registrations", id).deleted, "tombstone stored")
	T.eq(#Collections.List("registrations"), 1, "one live registration left")
end)

T.test("registration id must match event and character", function()
	local client, Collections = setup()
	local now = client.ns.Util.Now()
	local record = { id = "r:forged", eventId = "e1", character = "Member Surname", role = "Tank", updatedAt = now, updatedBy = "Member Surname" }
	T.eq(Collections.ApplyRemote("registrations", record, "Member Surname", MEMBER), "rejected", "forged id")
end)

T.test("only officers can set the verified flag on a profession", function()
	local client, Collections = setup()
	local now = client.ns.Util.Now()
	local id = Collections.ProfessionId("Member Surname", "Alchemy")
	local record = { id = id, character = "Member Surname", profession = "Alchemy", skill = 300, verified = true, verifiedBy = "Member Surname", updatedAt = now, updatedBy = "Member Surname" }
	T.eq(Collections.ApplyRemote("professions", record, "Member Surname", MEMBER), "applied", "own entry accepted")
	T.eq(Collections.GetRecord("professions", id).verified, false, "verified stripped")
	record.updatedAt = now + 1
	T.eq(Collections.ApplyRemote("professions", record, "Officer Surname", OFFICER), "applied", "officer verification")
	T.eq(Collections.GetRecord("professions", id).verified, true, "verified kept for officers")
	record.updatedAt = now + 2
	record.character = "Membertwo Surname"
	T.eq(Collections.ApplyRemote("professions", record, "Member Surname", MEMBER), "rejected", "entry for someone else")
end)

T.test("guild settings: only the guild master", function()
	local client, Collections = setup()
	local now = client.ns.Util.Now()
	local record = { id = "main", officerRankCutoff = 1, updatedAt = now, updatedBy = "Officer Surname" }
	T.eq(Collections.ApplyRemote("guildSettings", record, "Officer Surname", OFFICER), "rejected", "officer is not enough")
	T.eq(Collections.ApplyRemote("guildSettings", record, "Leader Surname", LEADER), "applied", "guild master")
	T.eq(client.ns.Permissions.GetOfficerCutoff(), 1, "cutoff in effect")
end)

T.test("recruitment config cannot be synced below the safety limits", function()
	local client, Collections = setup()
	local now = client.ns.Util.Now()
	local record = { id = "main", channelName = "x", intervalMinutes = 1, maxPerHour = 60, rotation = "random", autoSendAllowed = true, updatedAt = now, updatedBy = "Officer Surname" }
	T.eq(Collections.ApplyRemote("recruitmentConfig", record, "Officer Surname", OFFICER), "rejected", "too aggressive")
	record.intervalMinutes, record.maxPerHour = 15, 4
	T.eq(Collections.ApplyRemote("recruitmentConfig", record, "Officer Surname", OFFICER), "applied", "sane values")
	T.eq(Collections.GetRecord("recruitmentConfig", "main").autoSendAllowed, false, "automatic sending forced off")
end)

T.test("deleted records stay deleted; old tombstones are pruned", function()
	local client, Collections = setup()
	local now = client.ns.Util.Now()
	Collections.ApplyRemote("announcements", announcement(client, { updatedAt = now - 100 }), "Officer Surname", OFFICER)
	Collections.ApplyRemote("announcements", { id = "a1", deleted = true, updatedAt = now - 50, updatedBy = "Officer Surname" }, "Officer Surname", OFFICER)
	T.eq(#Collections.List("announcements"), 0, "deleted")
	T.eq(Collections.ApplyRemote("announcements", announcement(client, { updatedAt = now - 100 }), "Officer Surname", OFFICER), "stale", "old copy cannot resurrect it")
	T.eq(Collections.PruneTombstones(), 0, "recent tombstone kept")
	client.world:Jump(31 * 86400)
	T.eq(Collections.PruneTombstones(), 1, "old tombstone pruned")
	T.eq(Collections.GetRecord("announcements", "a1"), nil, "gone")
end)

T.test("a full collection refuses new records but accepts updates", function()
	local client, Collections = setup()
	local now = client.ns.Util.Now()
	local limit = Collections.Get("templates").max
	for i = 1, limit do
		local record = { id = "t" .. i, name = "n", text = "hello", language = "EN", enabled = true, updatedAt = now, updatedBy = "Officer Surname" }
		Collections.ApplyRemote("templates", record, "Officer Surname", OFFICER)
	end
	local extra = { id = "overflow", name = "n", text = "hello", language = "EN", enabled = true, updatedAt = now, updatedBy = "Officer Surname" }
	T.eq(Collections.ApplyRemote("templates", extra, "Officer Surname", OFFICER), "rejected", "full")
	local update = { id = "t1", name = "renamed", text = "hello", language = "EN", enabled = true, updatedAt = now + 1, updatedBy = "Officer Surname" }
	T.eq(Collections.ApplyRemote("templates", update, "Officer Surname", OFFICER), "applied", "update still works")
end)

T.test("sender name without a surname still matches the record owner", function()
	local client, Collections = setup()
	local now = client.ns.Util.Now()
	local id = Collections.ProfessionId("Member Surname", "Mining")
	local record = { id = id, character = "Member Surname", profession = "Mining", skill = 100, updatedAt = now, updatedBy = "Member Surname" }
	T.eq(Collections.ApplyRemote("professions", record, "Member", MEMBER), "applied", "first-name sender")
	record.updatedAt = now + 1
	T.eq(Collections.ApplyRemote("professions", record, "Membertwo", MEMBER), "rejected", "different first name")
end)
