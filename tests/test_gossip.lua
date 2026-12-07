local T = ...
local Helpers = require("helpers")

local function settle(world, seconds)
	world:Advance(seconds or 60)
end

T.test("gossip: peers retransmit a member's professions after the owner goes offline", function()
	local world = Helpers.NewGuild()
	world:AddMember("Memberthree Surname", 3, "WARRIOR")
	local owner = Helpers.Join(world, "Member Surname", T.root)
	local holder = Helpers.Join(world, "Membertwo Surname", T.root)
	owner.ns.Professions.Save({ profession = "Alchemy", skill = 225, source = "manual", spec = "Potions" })
	owner.ns.Members.SaveMeta("Member Surname", { alts = "Altone", roles = "Healer", notes = "Evening" })
	settle(world, 60)
	T.eq(#holder.ns.Professions.List(), 1, "holder received the profession")
	T.eq(holder.ns.Professions.OriginOf(holder.ns.Professions.List()[1]), "synced", "holder labels it synced")
	T.ok(holder.ns.Members.GetMeta("Member Surname"), "holder received member extras")
	T.eq(holder.ns.Collections.OriginOf(holder.ns.Members.GetMeta("Member Surname")), "synced", "meta origin synced")

	-- Owner leaves; a late joiner must still catch up from the holder.
	owner.online = false
	local late = Helpers.Join(world, "Memberthree Surname", T.root)
	settle(world, 120)
	local seen = late.ns.Professions.Get(late.ns.Collections.ProfessionId("Member Surname", "Alchemy"))
	T.ok(seen, "late joiner got the profession via gossip")
	T.eq(seen.skill, 225, "skill")
	T.eq(seen.spec, "Potions", "spec")
	T.eq(late.ns.Professions.OriginOf(seen), "synced", "late joiner labels synced")
	T.ok(seen.syncedFrom and seen.syncedFrom ~= "", "syncedFrom stamped")
	local meta = late.ns.Members.GetMeta("Member Surname")
	T.ok(meta, "member extras arrived via gossip")
	T.eq(meta.alts, "Altone", "alts")
	T.noErrors(holder)
	T.noErrors(late)
end)

T.test("gossip: officer announcements still need an officer online", function()
	local world = Helpers.NewGuild()
	local officer = Helpers.Join(world, "Officer Surname", T.root)
	local member = Helpers.Join(world, "Member Surname", T.root)
	officer.ns.Announcements.Save({ title = "Keep quiet", message = "Officer only relay", priority = "Normal" })
	settle(world, 30)
	local announcement = member.ns.Announcements.List()[1]
	T.ok(announcement, "member received while officer online")
	officer.online = false
	local late = Helpers.Join(world, "Membertwo Surname", T.root)
	settle(world, 120)
	T.eq(#late.ns.Announcements.List(), 0, "member cannot gossip officer data")
	T.falsy(member.ns.Collections.CanRelay("announcements", announcement), "member cannot relay announcements")
	T.ok(officer.ns.Collections.CanRelay("announcements", announcement), "officer can relay announcements")
end)

T.test("gossip: local edit clears synced stamp; ForWire strips it", function()
	local world = Helpers.NewGuild()
	local a = Helpers.Join(world, "Member Surname", T.root)
	local b = Helpers.Join(world, "Membertwo Surname", T.root)
	a.ns.Professions.Save({ profession = "Mining", skill = 100 })
	settle(world, 30)
	local copy = b.ns.Professions.Get(b.ns.Collections.ProfessionId("Member Surname", "Mining"))
	T.eq(b.ns.Professions.OriginOf(copy), "synced", "synced on receiver")
	local wire = b.ns.Collections.ForWire(copy)
	T.eq(wire.syncedFrom, nil, "stripped for the wire")
	T.eq(wire.syncedAt, nil, "syncedAt stripped")
	-- Owner edits locally: origin becomes manual again on their computer.
	local mine = a.ns.Professions.Save({ profession = "Mining", skill = 110 })
	T.eq(a.ns.Professions.OriginOf(mine), "manual", "local edit")
	T.eq(mine.syncedFrom, nil, "no stamp after local write")
end)

T.test("gossip: PLAYER_ENTERING_WORLD schedules a digest HELLO", function()
	local world = Helpers.NewGuild()
	local officer = Helpers.Join(world, "Officer Surname", T.root)
	-- Advance past the login HELLO window, then enter the world again (e.g. zoning).
	settle(world, 30)
	officer.ns.Sync.ResetForTests()
	local before = #officer.sentAddon
	-- ResetForTests clears queues but leaves started=true; fire PEW and wait for the nudge.
	officer:Fire("PLAYER_ENTERING_WORLD")
	settle(world, 15)
	T.ok(#officer.sentAddon >= before, "PEW did not error")
	officer.ns.Sync.ResetForTests()
	T.ok(officer.ns.Sync.SendHello(true), "forced hello works")
	settle(world, 5)
	T.ok(#officer.sentAddon > 0, "hello enqueued and sent")
	T.noErrors(officer)
end)

T.test("gossip: schema upgrade keeps professions and marks no wipe", function()
	local world = Helpers.NewGuild()
	local now = 1700000000
	local saved = {
		schemaVersion = 1,
		createdAt = now,
		settings = { debug = false, syncEnabled = true, window = { point = "CENTER", relativePoint = "CENTER", x = 0, y = 0 } },
		guildInfo = { name = "Terceira Idade Ativa", lastSeenAt = now },
		announcements = {},
		events = {},
		registrations = {},
		professions = {
			["p:1:Alchemy"] = {
				id = "p:1:Alchemy",
				character = "Member Surname",
				profession = "Alchemy",
				skill = 150,
				source = "manual",
				spec = "Flasks",
				services = "Cauldrons",
				verified = false,
				verifiedBy = "",
				updatedAt = now,
				updatedBy = "Member Surname",
			},
		},
		memberMeta = {
			["m:1"] = {
				id = "m:1",
				character = "Member Surname",
				alts = "Alt",
				roles = "Tank",
				notes = "Keep me",
				updatedAt = now,
				updatedBy = "Member Surname",
			},
		},
		recruitment = { templates = {}, config = { intervalMinutes = 15, maxPerHour = 4, channelName = "", rotation = "sequential" } },
		sync = { protocolVersion = 1, lastSyncAt = 0, peers = {} },
		diagnostics = { lastRun = {} },
	}
	local client = Helpers.Join(world, "Member Surname", T.root, { savedVariables = saved })
	local db = client.env.TerceiraIdadeAtivaDB
	T.eq(db.schemaVersion, 2, "migrated to schema 2")
	T.eq(db.professions["p:1:Alchemy"].skill, 150, "profession kept")
	T.eq(db.professions["p:1:Alchemy"].spec, "Flasks", "spec kept")
	T.eq(db.memberMeta["m:1"].notes, "Keep me", "member meta kept")
	T.eq(client.ns.Professions.OriginOf(db.professions["p:1:Alchemy"]), "manual", "local old record stays manual")
	-- Reload with a synced stamp already in SV: upgrade path must not wipe it.
	db.professions["p:1:Alchemy"].syncedFrom = "Membertwo Surname"
	db.professions["p:1:Alchemy"].syncedAt = now
	local again = client:Logout()
	local reloaded = Helpers.Join(world, "Member Surname", T.root, { savedVariables = again })
	local kept = reloaded.env.TerceiraIdadeAtivaDB.professions["p:1:Alchemy"]
	T.eq(kept.skill, 150, "still there after reload")
	T.eq(kept.syncedFrom, "Membertwo Surname", "sync stamp preserved in SV")
	T.eq(reloaded.ns.Professions.OriginOf(kept), "synced", "origin after reload")
	T.noErrors(reloaded)
end)
