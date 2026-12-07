local T = ...
local Helpers = require("helpers")

local function settle(world, seconds)
	world:Advance(seconds or 60)
end

T.test("transport: Forever outgoing-restricted flag must not block sending", function()
	-- Reproduces the main-branch bug: AreOutgoingAddonChatMessagesRestricted() == true
	-- in open world while SendAddonMessage still succeeds. Sync must send anyway.
	local world = Helpers.NewGuild()
	local officer = Helpers.Join(world, "Officer Surname", T.root, { outgoingFlagRestricted = true })
	local member = Helpers.Join(world, "Member Surname", T.root, { outgoingFlagRestricted = true })
	T.eq(officer.env.C_ChatInfo.AreOutgoingAddonChatMessagesRestricted(), true, "flag sticky true")
	T.eq(officer.env.C_ChatInfo.InChatMessagingLockdown(), false, "not in lockdown")
	T.falsy(officer.ns.Sync.IsRestricted(), "pre-send gate ignores the sticky flag")
	T.eq(officer.ns.Sync.GetStatus().state, "idle", "status not stuck on restricted")
	officer.ns.Announcements.Save({ title = "Flag test", message = "Must arrive", priority = "Normal" })
	settle(world, 20)
	T.eq(#member.ns.Announcements.List(), 1, "member received despite sticky restricted flag")
	T.ok(officer.ns.Sync.stats.sent > 0, "officer actually sent")
	T.noErrors(officer)
	T.noErrors(member)
end)

T.test("transport: hyphenated CHAT_MSG_ADDON sender matches space PlayerName / roster", function()
	local world = Helpers.NewGuild({ senderFormat = "hyphen" })
	local officer = Helpers.Join(world, "Officer Surname", T.root)
	local member = Helpers.Join(world, "Member Surname", T.root)
	member.ns.Professions.Save({ profession = "Alchemy", skill = 200, source = "manual" })
	settle(world, 60)
	local seen = officer.ns.Professions.Get(officer.ns.Collections.ProfessionId("Member Surname", "Alchemy"))
	T.ok(seen, "officer accepted DATA from First-Surname sender")
	T.eq(seen.skill, 200, "skill")
	T.eq(officer.ns.Sync.stats.rejected, 0, "no trust rejections")
	T.noErrors(officer)
end)

T.test("transport: real InChatMessagingLockdown still holds the queue", function()
	local world = Helpers.NewGuild()
	local officer = Helpers.Join(world, "Officer Surname", T.root)
	local member = Helpers.Join(world, "Member Surname", T.root)
	officer.restricted = true
	officer.ns.Announcements.Save({ title = "Held", message = "During lockdown", priority = "Normal" })
	settle(world, 10)
	T.eq(#member.ns.Announcements.List(), 0, "held while lockdown")
	T.eq(officer.ns.Sync.GetStatus().state, "restricted", "status")
	officer.restricted = false
	settle(world, 30)
	T.eq(#member.ns.Announcements.List(), 1, "delivered after lockdown ends")
end)

T.test("transport: /tia sync status and debug commands", function()
	local world = Helpers.NewGuild()
	local officer = Helpers.Join(world, "Officer Surname", T.root)
	officer:Slash("sync debug on")
	T.ok(officer.ns.Sync.IsDebug(), "debug on")
	officer:Slash("sync status")
	T.contains(officer:ChatText(), "Sync status:", "status header")
	T.contains(officer:ChatText(), "prefix TIAGH", "prefix line")
	T.contains(officer:ChatText(), "AreOutgoing", "mentions the ignored flag")
	officer.ns.Announcements.Save({ title = "Trace me", message = "x", priority = "Normal" })
	settle(world, 10)
	T.contains(officer:ChatText(), "[sync]", "debug lines printed on send")
	T.ok(officer.ns.Sync.stats.sent > 0, "sent counter")
	officer:Slash("sync status")
	T.contains(officer:ChatText(), "recent traffic:", "traffic section")
	T.contains(officer:ChatText(), "sent", "sent traffic logged")
	officer:Slash("sync debug off")
	T.falsy(officer.ns.Sync.IsDebug(), "debug off")
	T.noErrors(officer)
end)

T.test("transport: channel letter-case GUILD still accepted", function()
	local world = Helpers.NewGuild()
	local officer = Helpers.Join(world, "Officer Surname", T.root)
	local member = Helpers.Join(world, "Member Surname", T.root)
	local now = member.ns.Util.Now()
	local id = member.ns.Collections.ProfessionId("Member Surname", "Mining")
	local record = {
		id = id, character = "Member Surname", profession = "Mining", skill = 75,
		source = "manual", spec = "", services = "", verified = false, verifiedBy = "",
		updatedAt = now, updatedBy = "Member Surname",
	}
	local parts = member.ns.Protocol.Encode({ t = "DATA", c = "professions", r = record })
	for _, part in ipairs(parts) do
		officer:Fire("CHAT_MSG_ADDON", "TIAGH", part, "Guild", "Member-Surname")
	end
	settle(world, 5)
	T.ok(officer.ns.Professions.Get(id), "accepted with channel Guild and hyphen sender")
end)
