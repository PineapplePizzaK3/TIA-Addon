local T = ...
local Helpers = require("helpers")

local function newPair()
	local world = Helpers.NewGuild()
	local officer = Helpers.Join(world, "Officer Surname", T.root)
	local member = Helpers.Join(world, "Member Surname", T.root)
	return world, officer, member
end

local function settle(world, seconds)
	world:Advance(seconds or 60)
end

local function totalSent(...)
	local n = 0
	for _, client in ipairs({ ... }) do n = n + #client.sentAddon end
	return n
end

T.test("an officer's announcement reaches an online member", function()
	local world, officer, member = newPair()
	local record = officer.ns.Announcements.Save({ title = "Raid tonight", message = "21:00 server time", priority = "Important" })
	T.ok(record, "saved locally")
	settle(world, 10)
	local seen = member.ns.Announcements.List()
	T.eq(#seen, 1, "member has it")
	T.eq(seen[1].title, "Raid tonight", "content")
	T.eq(seen[1].priority, "Important", "priority")
	T.noErrors(officer)
	T.noErrors(member)
end)

T.test("a member who was offline catches up at next login", function()
	local world = Helpers.NewGuild()
	local officer = Helpers.Join(world, "Officer Surname", T.root)
	officer.ns.Announcements.Save({ title = "While you were away", message = "Patch notes", priority = "Normal" })
	officer.ns.Events.Save({ title = "Dungeon night", startsAt = officer.ns.Util.Now() + 7200, roles = "THD", maxParticipants = 5 })
	settle(world, 30)
	local member = Helpers.Join(world, "Member Surname", T.root)
	T.eq(#member.ns.Announcements.List(), 0, "nothing yet")
	settle(world, 90)
	T.eq(#member.ns.Announcements.List(), 1, "announcement arrived")
	T.eq(#member.ns.Events.List(), 1, "event arrived")
	T.ok(member.ns.Sync.GetStatus().lastSyncAt > 0, "last sync time recorded")
	T.noErrors(member)
end)

T.test("member sign-ups reach officers, officers can remove them", function()
	local world, officer, member = newPair()
	local event = officer.ns.Events.Save({ title = "Raid", startsAt = officer.ns.Util.Now() + 7200, maxParticipants = 10 })
	settle(world, 10)
	T.ok(member.ns.Events.Register(event.id, "Healer"), "member registers")
	settle(world, 10)
	local seen = officer.ns.Events.Registrations(event.id)
	T.eq(#seen, 1, "officer sees the sign-up")
	T.eq(seen[1].role, "Healer", "role")
	T.ok(officer.ns.Events.Unregister(event.id, "Member Surname"), "officer removes it")
	settle(world, 10)
	T.eq(#member.ns.Events.Registrations(event.id), 0, "member's copy updated")
	T.eq(member.ns.Events.MyRegistration(event.id), nil, "no longer registered")
end)

T.test("a member client forging officer data is rejected by everyone", function()
	local world, officer, member = newPair()
	local other = Helpers.Join(world, "Membertwo Surname", T.root)
	local Protocol = member.ns.Protocol
	local now = member.ns.Util.Now()
	local forged = { id = "forged1", title = "Send gold to me", message = "Free loot", priority = "Urgent", author = "Leader Surname",
		createdAt = now, expiresAt = 0, updatedAt = now, updatedBy = "Leader Surname" }
	local parts = Protocol.Encode({ t = "DATA", c = "announcements", r = forged })
	for _, part in ipairs(parts) do member.env.C_ChatInfo.SendAddonMessage("TIAGH", part, "GUILD") end
	settle(world, 10)
	T.eq(#officer.ns.Announcements.List(), 0, "officer did not accept")
	T.eq(#other.ns.Announcements.List(), 0, "other member did not accept")
	T.ok(officer.ns.Sync.stats.rejected >= 1, "rejection counted")
	T.contains(officer.ns.Sync.rejections[#officer.ns.Sync.rejections], "Member Surname", "rejection names the sender")
end)

T.test("messages from someone not in the guild roster are ignored", function()
	local world, officer = newPair()
	local stranger = world:NewClient({ character = "Stranger Surname", repoDir = T.root })
	stranger:LoadAddon(T.root)
	stranger:Login()
	stranger.ns.Roster.Refresh()
	local before = #officer.ns.Announcements.List()
	local Protocol = stranger.ns.Protocol
	local now = stranger.ns.Util.Now()
	local record = { id = "s1", title = "Hi", message = "There", priority = "Normal", author = "Stranger Surname", createdAt = now, expiresAt = 0, updatedAt = now, updatedBy = "Stranger Surname" }
	for _, part in ipairs(Protocol.Encode({ t = "DATA", c = "announcements", r = record })) do
		stranger.env.C_ChatInfo.SendAddonMessage("TIAGH", part, "GUILD")
	end
	settle(world, 10)
	T.eq(#officer.ns.Announcements.List(), before, "nothing stored")
	T.ok(officer.ns.Sync.stats.rejected >= 1, "counted as rejected")
end)

T.test("garbage on the addon channel never raises errors", function()
	local world, officer, member = newPair()
	local junk = { "", "S1|", "S1|abcdefgh|1|1|", "S1|abcdefgh|1|1|{{{{", "S1|abcdefgh|1|1|{t=\"DATA\"}", "S1|abcdefgh|9|3|x", string.rep("z", 255), "\0\1\2", "S1|abcdefgh|1|1|t=HELLO;v=" }
	for _, text in ipairs(junk) do
		officer.env.C_ChatInfo.SendAddonMessage("TIAGH", text, "GUILD")
	end
	settle(world, 10)
	T.noErrors(member)
	T.noErrors(officer)
end)

T.test("a flooding sender is rate limited", function()
	local world, officer, member = newPair()
	local Protocol = member.ns.Protocol
	local parts = Protocol.Encode({ t = "HELLO", v = 1, d = { events = "0:0" } })
	for i = 1, 300 do
		member.env.C_ChatInfo.SendAddonMessage("TIAGH", (parts[1]:gsub("^S1|%w+|", "S1|" .. ("%08d"):format(i) .. "|")), "GUILD")
	end
	settle(world, 5)
	T.ok(officer.ns.Sync.stats.rateLimited > 0, "rate limiter engaged")
	T.noErrors(officer)
end)

T.test("after convergence the addon goes quiet", function()
	local world, officer, member = newPair()
	officer.ns.Announcements.Save({ title = "One", message = "Two", priority = "Normal" })
	member.ns.Professions.Save({ profession = "Alchemy", skill = 150 })
	settle(world, 120)
	local before = totalSent(officer, member)
	settle(world, 600)
	T.eq(totalSent(officer, member), before, "no traffic while nothing changes (HELLO comes every 15 minutes)")
	settle(world, 400)
	local after = totalSent(officer, member)
	T.ok(after - before <= 4, "only periodic HELLO messages afterwards, got " .. (after - before))
	T.eq(#member.ns.Announcements.List(), 1, "still in sync")
	T.eq(#officer.ns.Professions.List(), 1, "still in sync")
end)

T.test("many members online do not multiply the answers", function()
	local world = Helpers.NewGuild()
	local officer = Helpers.Join(world, "Officer Surname", T.root)
	for i = 1, 6 do
		officer.ns.Announcements.Save({ title = "News " .. i, message = "Body " .. i, priority = "Normal" })
	end
	settle(world, 30)
	local clients = {}
	for _, name in ipairs({ "Officertwo Surname", "Membertwo Surname" }) do
		clients[#clients + 1] = Helpers.Join(world, name, T.root)
	end
	settle(world, 120)
	for _, client in ipairs(clients) do
		T.eq(#client.ns.Announcements.List(), 6, client.character .. " has everything")
	end
	local newcomer = Helpers.Join(world, "Member Surname", T.root)
	local before = totalSent(officer, clients[1], clients[2])
	settle(world, 120)
	T.eq(#newcomer.ns.Announcements.List(), 6, "newcomer synced")
	local sentForNewcomer = totalSent(officer, clients[1], clients[2]) - before
	T.ok(sentForNewcomer <= 6 * 3 + 6, "answers are shared between peers, sent " .. sentForNewcomer)
end)

T.test("conflicting offline edits converge to the same value everywhere", function()
	local world = Helpers.NewGuild()
	local a = Helpers.Join(world, "Officer Surname", T.root)
	local b = Helpers.Join(world, "Officertwo Surname", T.root)
	local base = a.ns.Announcements.Save({ title = "Base", message = "Text", priority = "Normal" })
	settle(world, 30)
	b.sendHook = function() return 3 end
	a.sendHook = function() return 3 end
	a.ns.Announcements.Save({ id = base.id, title = "From A", message = "Text", priority = "Normal" })
	world:Advance(2)
	b.ns.Announcements.Save({ id = base.id, title = "From B", message = "Text", priority = "Normal" })
	a.sendHook, b.sendHook = nil, nil
	a.ns.Sync.SendHello()
	b.ns.Sync.SendHello()
	settle(world, 120)
	T.eq(a.ns.Announcements.Get(base.id).title, b.ns.Announcements.Get(base.id).title, "same winner")
	T.eq(a.ns.Announcements.Get(base.id).title, "From B", "the later edit wins")
end)

T.test("large records are chunked and reassembled", function()
	local world, officer, member = newPair()
	local description = string.rep("Long description. ", 28)
	local event = officer.ns.Events.Save({ title = "Big event", description = description, notes = string.rep("n", 290), activity = "Raid", location = "Somewhere", startsAt = officer.ns.Util.Now() + 9000, roles = "TDHF", maxParticipants = 40 })
	T.ok(event, "saved")
	settle(world, 10)
	local seen = member.ns.Events.Get(event.id)
	T.ok(seen, "arrived")
	T.eq(seen.description, officer.ns.Events.Get(event.id).description, "description intact")
	T.ok(#officer.sentAddon > 1, "needed several addon messages")
end)

T.test("works when the sender name arrives without a surname", function()
	local world = Helpers.NewGuild({ senderFormat = "first" })
	local officer = Helpers.Join(world, "Officer Surname", T.root)
	local member = Helpers.Join(world, "Member Surname", T.root)
	officer.ns.Announcements.Save({ title = "Hello", message = "Short name", priority = "Normal" })
	member.ns.Professions.Save({ profession = "Mining", skill = 75 })
	settle(world, 60)
	T.eq(#member.ns.Announcements.List(), 1, "officer trusted via first-name fallback")
	T.eq(#officer.ns.Professions.List(), 1, "member's own entry accepted")
end)

T.test("restricted periods hold messages back and send them afterwards", function()
	local world, officer, member = newPair()
	officer.restricted = true
	officer.ns.Announcements.Save({ title = "Queued", message = "During a boss fight", priority = "Normal" })
	settle(world, 20)
	T.eq(#member.ns.Announcements.List(), 0, "nothing sent while restricted")
	T.eq(officer.ns.Sync.GetStatus().state, "restricted", "status says so")
	T.ok(officer.ns.Sync.QueueLength() > 0, "still queued")
	officer.restricted = false
	settle(world, 30)
	T.eq(#member.ns.Announcements.List(), 1, "delivered afterwards")
end)

T.test("throttled sends are retried", function()
	local world, officer, member = newPair()
	local refusals = 0
	officer.sendHook = function()
		if refusals < 3 then refusals = refusals + 1; return 3 end
	end
	officer.ns.Announcements.Save({ title = "Retry", message = "Please", priority = "Normal" })
	settle(world, 60)
	T.eq(#member.ns.Announcements.List(), 1, "delivered after retries")
end)

T.test("sync can be switched off: nothing is sent or accepted", function()
	local world, officer, member = newPair()
	member.env.TerceiraIdadeAtivaDB.settings.syncEnabled = false
	T.eq(member.ns.Sync.GetStatus().state, "off", "status")
	officer.ns.Announcements.Save({ title = "Nope", message = "Not for you", priority = "Normal" })
	settle(world, 60)
	T.eq(#member.ns.Announcements.List(), 0, "member ignores sync")
	member.ns.Professions.Save({ profession = "Cooking", skill = 10 })
	settle(world, 30)
	T.eq(#officer.ns.Professions.List(), 0, "member sends nothing")
	local ok = member.ns.Sync.SyncNow()
	T.falsy(ok, "manual sync refused while off")
end)

T.test("manual sync has a cooldown", function()
	local world, officer = newPair()
	T.ok(officer.ns.Sync.SyncNow(), "first")
	local ok, reason = officer.ns.Sync.SyncNow()
	T.falsy(ok, "second refused")
	T.contains(reason, "wait", "says why")
	world:Advance(31)
	T.ok(officer.ns.Sync.SyncNow(), "allowed again")
end)

T.test("guild master's officer rank setting widens who is trusted", function()
	local world = Helpers.NewGuild()
	world:AddMember("Veteran Surname", 2, "MAGE")
	local leader = Helpers.Join(world, "Leader Surname", T.root)
	local veteran = Helpers.Join(world, "Veteran Surname", T.root, { officerPermission = true })
	local member = Helpers.Join(world, "Member Surname", T.root)
	T.eq(veteran.ns.Permissions.SelfConsistency(), "mismatch", "rank 2 is not trusted by default")
	veteran.ns.Announcements.Save({ title = "Veteran news", message = "x", priority = "Normal" })
	settle(world, 20)
	T.eq(#member.ns.Announcements.List(), 0, "rejected before the setting exists")
	T.ok(leader.ns.GuildSettings.SetOfficerCutoff(2), "guild master sets the limit")
	settle(world, 20)
	T.eq(member.ns.Permissions.GetOfficerCutoff(), 2, "member received the setting")
	T.eq(veteran.ns.Permissions.SelfConsistency(), "ok", "now consistent")
	veteran.ns.Announcements.Save({ title = "Veteran news 2", message = "y", priority = "Normal" })
	settle(world, 20)
	local titles = {}
	for _, item in ipairs(member.ns.Announcements.List()) do titles[item.title] = true end
	T.ok(titles["Veteran news 2"], "accepted after the setting")
	local ok = veteran.ns.GuildSettings.SetOfficerCutoff(3)
	T.falsy(ok, "an officer cannot change the limit")
end)

T.test("without any setting the top two ranks are assumed to be officers", function()
	local world = Helpers.NewGuild()
	world:AddMember("Veteran Surname", 2, "MAGE")
	local leader = Helpers.Join(world, "Leader Surname", T.root)
	local veteran = Helpers.Join(world, "Veteran Surname", T.root, { officerPermission = true })
	local member = Helpers.Join(world, "Member Surname", T.root)
	T.eq(member.ns.Permissions.TrustMode(), "default", "mode")
	leader.ns.Announcements.Save({ title = "From the master", message = "x", priority = "Normal" })
	settle(world, 20)
	T.eq(#member.ns.Announcements.List(), 1, "guild master trusted")
	veteran.ns.Announcements.Save({ title = "From a third rank", message = "y", priority = "Normal" })
	settle(world, 20)
	T.eq(#member.ns.Announcements.List(), 1, "third rank not trusted")
end)

T.test("rank flags are used when the game answers the query", function()
	local flags = { [1] = { [12] = true }, [2] = { [12] = true }, [3] = {}, [4] = {}, [5] = {} }
	local world = Helpers.NewGuild()
	local officer = Helpers.Join(world, "Officer Surname", T.root, { rankFlags = flags })
	local member = Helpers.Join(world, "Member Surname", T.root, { rankFlags = flags })
	T.eq(member.ns.Permissions.TrustMode(), "flags", "mode")
	officer.ns.Announcements.Save({ title = "Flag based", message = "x", priority = "Normal" })
	settle(world, 20)
	T.eq(#member.ns.Announcements.List(), 1, "accepted")
end)

T.test("clearing local data then syncing restores it", function()
	local world, officer, member = newPair()
	officer.ns.Announcements.Save({ title = "Keep me", message = "x", priority = "Normal" })
	settle(world, 20)
	member.ns.Collections.ClearAll()
	T.eq(#member.ns.Announcements.List(), 0, "cleared")
	member.ns.Sync.SendHello()
	settle(world, 60)
	T.eq(#member.ns.Announcements.List(), 1, "restored from the officer")
end)
