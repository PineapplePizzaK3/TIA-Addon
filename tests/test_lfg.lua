local T = ...
local Helpers = require("helpers")

-- LFG posts, interest, invite and whisper, expiry, validation and the LFG tab.

local function settle(world, seconds)
	world:Advance(seconds or 10)
end

local function guild(memberLevel)
	local world = Helpers.NewGuild()
	for _, member in ipairs(world.members) do
		if member.name == "Member Surname" then
			member.level = memberLevel or 20
		end
	end
	return world
end

local function newPair(options)
	options = options or {}
	local world = guild(options.memberLevel)
	local owner = Helpers.Join(world, "Officer Surname", T.root, options.ownerOptions)
	local member = Helpers.Join(world, "Member Surname", T.root, options.memberOptions or { level = options.memberLevel or 20 })
	return world, owner, member
end

local function post(client, overrides)
	local fields = { mode = "LFM", activity = "dm", roles = "TH", minLevel = 17, maxLevel = 26, slots = 3, note = "Need a tank", durationMinutes = 30 }
	for k, v in pairs(overrides or {}) do fields[k] = v end
	return client.ns.LFG.Create(fields)
end

-- A record as another member's addon would put it on the wire.
local function rawPost(client, overrides)
	local now = client.ns.Util.Now()
	local record = {
		id = "lforged" .. math.random(1000, 9999), v = 1, owner = client.character, mode = "LFM", category = "dungeon", activity = "dm",
		roles = "D", minLevel = 17, maxLevel = 26, slots = 2, note = "", createdAt = now, expiresAt = now + 1800,
		status = "open", updatedAt = now, updatedBy = client.character,
	}
	for k, v in pairs(overrides or {}) do record[k] = v end
	return record
end

local function send(client, collection, record)
	local parts = client.ns.Protocol.Encode({ t = "DATA", c = collection, r = record })
	for _, part in ipairs(parts) do
		client.env.C_ChatInfo.SendAddonMessage("TIAGH", part, "GUILD")
	end
end

local function lastRejection(client)
	local list = client.ns.Sync.rejections
	return list[#list] or ""
end

-- Data and sync -----------------------------------------------------------------------------

T.test("lfg: a post reaches online guild members with its fields intact", function()
	local world, owner, member = newPair()
	local record, reason = post(owner)
	T.ok(record, "posted: " .. tostring(reason))
	settle(world)
	local seen = member.ns.LFG.List()
	T.eq(#seen, 1, "member lists it")
	T.eq(seen[1].owner, "Officer Surname", "owner")
	T.eq(seen[1].activity, "dm", "activity")
	T.eq(seen[1].category, "dungeon", "category from the local activity list")
	T.eq(seen[1].roles, "TH", "roles")
	T.eq(seen[1].slots, 3, "spots")
	T.eq(seen[1].note, "Need a tank", "note")
	T.eq(seen[1].expiresAt - seen[1].createdAt, 1800, "30 minutes")
	T.eq(seen[1].v, owner.ns.Config.LFG.RECORD_VERSION, "record version")
	T.noErrors(owner)
	T.noErrors(member)
end)

T.test("lfg: interest reaches the owner, who sees roster class and level and gets one chat notice", function()
	local world, owner, member = newPair()
	local record = post(owner)
	settle(world)
	local interest, reason = member.ns.LFG.ExpressInterest(record.id, "Healer")
	T.ok(interest, "interest saved: " .. tostring(reason))
	settle(world)
	local list = owner.ns.LFG.Interests(record.id)
	T.eq(#list, 1, "owner sees it")
	local who = owner.ns.LFG.Describe(list[1])
	T.eq(who.name, "Member Surname", "name")
	T.eq(who.classFile, "MAGE", "class from the roster")
	T.eq(who.level, 20, "level from the roster")
	T.eq(who.source, "roster", "labelled as game data")
	T.eq(list[1].role, "Healer", "role chosen by the member")
	local chat = owner:ChatText()
	T.contains(chat, "Member Surname is interested in your post", "chat notice")
	local _, count = chat:gsub("is interested in your post", "")
	T.eq(count, 1, "one notice")
	T.eq(#owner.sentChat + #member.sentChat, 0, "no chat message was sent by anyone")
	T.noErrors(owner)
	T.noErrors(member)
end)

T.test("lfg: withdrawn interest disappears for the owner", function()
	local world, owner, member = newPair()
	local record = post(owner)
	settle(world)
	member.ns.LFG.ExpressInterest(record.id, "Tank")
	settle(world)
	T.eq(#owner.ns.LFG.Interests(record.id), 1, "listed")
	local ok, reason = member.ns.LFG.Withdraw(record.id)
	T.ok(ok, "withdrawn: " .. tostring(reason))
	settle(world)
	T.eq(#owner.ns.LFG.Interests(record.id), 0, "gone")
	T.eq(member.ns.LFG.MyInterest(record.id), nil, "member's own view")
end)

T.test("lfg: interest rules: own post, wrong role, closed post, cooldown", function()
	local world, owner, member = newPair()
	local record = post(owner)
	settle(world)
	local _, own = owner.ns.LFG.ExpressInterest(record.id, "Tank")
	T.contains(own, "your own post", "not on your own post")
	local _, wrong = member.ns.LFG.ExpressInterest(record.id, "DPS")
	T.contains(wrong, "not looking for a DPS", "LFM roles respected")
	T.ok(member.ns.LFG.ExpressInterest(record.id, "Tank"), "valid")
	local _, again = member.ns.LFG.Withdraw(record.id)
	T.contains(again, "wait", "rate limited locally")
	owner.ns.LFG.Close(record.id)
	settle(world)
	world:Advance(5)
	member.ns.LFG.Withdraw(record.id)
	world:Advance(5)
	local _, closed = member.ns.LFG.ExpressInterest(record.id, "Tank")
	T.contains(closed, "closed", "closed post refuses interest")
end)

T.test("lfg: only the owner closes a post, and the close reaches everyone", function()
	local world, owner, member = newPair()
	local record = post(owner)
	settle(world)
	local _, reason = member.ns.LFG.Close(record.id)
	T.contains(reason, "Only the owner", "member cannot close it locally")
	local forged = member.ns.Util.Copy(member.ns.LFG.Get(record.id))
	forged.status = "closed"
	forged.updatedAt = forged.updatedAt + 5
	forged.updatedBy = "Member Surname"
	send(member, "lfg", forged)
	settle(world)
	T.eq(owner.ns.LFG.Get(record.id).status, "open", "forged close rejected")
	T.contains(lastRejection(owner), "not your post", "reason")
	T.ok(owner.ns.LFG.Close(record.id), "owner closes")
	settle(world)
	T.eq(member.ns.LFG.Get(record.id).status, "closed", "member's copy closed")
	T.eq(#member.ns.LFG.List(), 0, "no longer listed")
end)

T.test("lfg: posts expire by themselves, are pruned and never come back", function()
	local world, owner, member = newPair()
	local record = post(owner, { durationMinutes = 15 })
	settle(world)
	T.eq(#member.ns.LFG.List(), 1, "listed")
	world:Advance(15 * 60 + 1)
	T.eq(#member.ns.LFG.List(), 0, "hidden as soon as it expires")
	world:Advance(70)
	T.eq(member.ns.Collections.GetRecord("lfg", record.id), nil, "pruned from saved data")
	T.eq(owner.ns.Collections.GetRecord("lfg", record.id), nil, "pruned on the owner's side too")
	T.eq(owner.ns.Collections.CanRelay("lfg", record), false, "an expired record is never relayed")
	local stale = rawPost(owner, { id = record.id, createdAt = record.createdAt, expiresAt = record.expiresAt, updatedAt = record.updatedAt + 1 })
	send(owner, "lfg", stale)
	settle(world)
	T.eq(member.ns.Collections.GetRecord("lfg", record.id), nil, "a late copy of an expired post is dropped")
	T.noErrors(member)
end)

T.test("lfg: a member who logs in later receives open posts from the online owner", function()
	local world = guild()
	local owner = Helpers.Join(world, "Officer Surname", T.root)
	local record = post(owner, { durationMinutes = 60 })
	post(owner, { activity = "rfc", minLevel = 13, maxLevel = 18, durationMinutes = 15 })
	world:Advance(20 * 60)
	local member = Helpers.Join(world, "Member Surname", T.root, { level = 20 })
	settle(world, 120)
	local list = member.ns.LFG.List()
	T.eq(#list, 1, "only the post that is still open")
	T.eq(list[1].id, record.id, "the right one")
	T.noErrors(member)
end)

T.test("lfg: forged and foreign posts are rejected", function()
	local world, owner, member = newPair()
	send(member, "lfg", rawPost(member, { owner = "Leader Surname" }))
	settle(world)
	T.eq(#owner.ns.LFG.List(), 0, "post claiming another owner rejected")
	T.contains(lastRejection(owner), "not your post", "reason")

	local stranger = world:NewClient({ character = "Stranger Surname", repoDir = T.root })
	stranger:LoadAddon(T.root)
	stranger:Login()
	stranger.ns.Roster.Refresh()
	send(stranger, "lfg", rawPost(stranger))
	settle(world)
	T.eq(#owner.ns.LFG.List(), 0, "sender outside the guild roster rejected")
	T.contains(lastRejection(owner), "not in the guild roster", "reason")

	local forgedInterest = {
		id = owner.ns.Collections.LFGInterestId("labc", "Leader Surname"), v = 1, postId = "labc", character = "Leader Surname",
		role = "Tank", status = "active", expiresAt = owner.ns.Util.Now() + 600, level = 60, classFile = "WARRIOR",
		updatedAt = owner.ns.Util.Now(), updatedBy = "Leader Surname",
	}
	send(member, "lfgInterest", forgedInterest)
	settle(world)
	T.eq(#owner.ns.Collections.List("lfgInterest"), 0, "interest in someone else's name rejected")
	T.noErrors(owner)
end)

T.test("lfg: a newer record format is refused with a reason that says to update", function()
	local world, owner, member = newPair()
	send(member, "lfg", rawPost(member, { v = 2, futureField = "x" }))
	settle(world)
	T.eq(#owner.ns.LFG.List(), 0, "not stored")
	T.contains(lastRejection(owner), "update the addon", "reason")
end)

T.test("lfg: posting is rate limited and capped at three open posts, also for received posts", function()
	local world, owner, member = newPair()
	T.ok(post(owner), "first")
	local _, reason = post(owner)
	T.contains(reason, "wait", "cooldown")
	world:Advance(21)
	T.ok(post(owner), "second")
	world:Advance(21)
	T.ok(post(owner), "third")
	world:Advance(21)
	local _, cap = post(owner)
	T.contains(cap, "3 open posts", "local cap")

	for i = 1, 4 do
		send(member, "lfg", rawPost(member, { id = "lmember" .. i }))
		world:Advance(1)
	end
	settle(world)
	local count = 0
	for _, item in ipairs(owner.ns.LFG.List()) do
		if item.owner == "Member Surname" then count = count + 1 end
	end
	T.eq(count, 3, "fourth open post from one member rejected")
	T.contains(lastRejection(owner), "too many open posts", "reason")
end)

T.test("lfg: validation of levels, roles, expiry, activity and category", function()
	local _, owner = newPair()
	local V = owner.ns.Validation
	local now = owner.ns.Util.Now()
	local function check(overrides)
		return V.LFGPost(rawPost(owner, overrides), now)
	end
	T.ok(check({}), "valid")
	local _, r1 = check({ minLevel = 30, maxLevel = 20 })
	T.contains(r1, "level range", "reversed levels")
	local _, r2 = check({ roles = "TF" })
	T.contains(r2, "roles", "unknown role letter")
	local _, r3 = check({ roles = "" })
	T.contains(r3, "roles", "no role")
	local _, r4 = check({ expiresAt = now + 5 * 3600 })
	T.contains(r4, "expiry", "longer than the maximum duration")
	local _, r5 = check({ activity = "mc" })
	T.contains(r5, "category", "raid key in the dungeon category")
	local _, r6 = check({ slots = 0 })
	T.contains(r6, "slots", "no spots")
	local _, r7 = check({ mode = "LFX" })
	T.contains(r7, "mode", "bad mode")
	local unknown = check({ activity = "future_dungeon" })
	T.ok(unknown, "an activity key from a newer list is kept")
	T.eq(owner.ns.Activities.Label("future_dungeon"), "Unknown activity", "and shown as unknown")
	local long = check({ note = string.rep("x", 200) })
	T.eq(#long.note, owner.ns.Config.LFG.NOTE_LENGTH, "note cut to its limit")
	local _, r8 = V.LFGInterest({ id = "x", v = 1, postId = "p", character = "A", role = "Flex", status = "active", expiresAt = now + 60, updatedAt = now, updatedBy = "A" }, now)
	T.contains(r8, "role", "interest role")
	local _, del = owner.ns.Collections.Delete("lfg", "nothing")
	T.ok(del, "deleting is not offered")
end)

T.test("lfg: filters by activity, category, role and my level", function()
	local world = guild(20)
	local owner = Helpers.Join(world, "Officer Surname", T.root)
	local other = Helpers.Join(world, "Officertwo Surname", T.root)
	local member = Helpers.Join(world, "Member Surname", T.root, { level = 20 })
	post(owner, { activity = "dm", roles = "T" })
	post(other, { activity = "mc", minLevel = 60, maxLevel = 60, roles = "HD", slots = 10 })
	settle(world)
	local LFG = member.ns.LFG
	T.eq(#LFG.List(), 2, "all")
	T.eq(#LFG.List({ category = "raid" }), 1, "raids")
	T.eq(LFG.List({ activity = "dm" })[1].activity, "dm", "one activity")
	T.eq(#LFG.List({ role = "Tank" }), 1, "tank wanted")
	T.eq(#LFG.List({ role = "Healer" }), 1, "healer wanted")
	T.eq(#LFG.List({ fitsLevel = true }), 1, "fits a level 20 character")
	T.eq(LFG.List({ fitsLevel = true })[1].activity, "dm", "the Deadmines post")
end)

-- Game actions ---------------------------------------------------------------------------------

T.test("lfg: invite uses C_PartyInfo.InviteUnit, respects CanInvite and never raises", function()
	local _, owner = newPair()
	local LFG = owner.ns.LFG
	local ok, message = LFG.Invite("Member Surname")
	T.ok(ok, "invited")
	T.contains(message, "handed to the game", "honest wording")
	T.eq(owner.invites[1], "Member Surname", "name passed as given")
	owner.canInvite = false
	ok, message = LFG.Invite("Member Surname")
	T.falsy(ok, "refused when the game says no")
	T.contains(message, "group leader", "reason")
	owner.canInvite = nil
	owner.inviteFails = true
	ok, message = LFG.Invite("Member Surname")
	T.falsy(ok, "error caught")
	T.contains(message, "refused", "reason")
	T.eq(#owner.invites, 1, "only the successful call recorded")

	local world2 = guild()
	local global = Helpers.Join(world2, "Officer Surname", T.root, { partyApi = "global" })
	T.ok(global.ns.LFG.Invite("Member Surname"), "falls back to an InviteUnit global")
	local none = Helpers.Join(world2, "Officertwo Surname", T.root, { partyApi = "none" })
	local okNone, why = none.ns.LFG.Invite("Member Surname")
	T.falsy(okNone, "no API")
	T.contains(why, "no invite function", "says so")
	T.noErrors(owner)
end)

T.test("lfg: whisper only opens the chat box with a prepared text", function()
	local world, owner = newPair()
	local record = post(owner)
	local ok, message = owner.ns.LFG.Whisper("Member Surname", owner.ns.LFG.InviteWhisperText(record))
	T.ok(ok, "opened")
	T.contains(message, "press Enter", "player sends it")
	T.eq(owner.whispers[1].name, "Member Surname", "target")
	T.contains(owner.whispers[1].text, "The Deadmines", "prepared text names the activity")
	T.eq(#owner.sentChat, 0, "nothing sent")

	local fallback = Helpers.Join(world, "Officertwo Surname", T.root, { chatApi = "openchat" })
	T.ok(fallback.ns.LFG.Whisper("Member Surname", "Hi|cffff0000 there"), "ChatFrame_OpenChat fallback")
	T.eq(fallback.whispers[1].raw, "/w Member Surname Hi there", "escape codes removed")
	local none = Helpers.Join(world, "Membertwo Surname", T.root, { chatApi = "none" })
	local okNone, why = none.ns.LFG.Whisper("Member Surname", "Hi")
	T.falsy(okNone, "no chat API")
	T.contains(why, "by hand", "says what to do")
end)

-- Storage ----------------------------------------------------------------------------------------

T.test("lfg: schema 2 data without LFG tables loads unchanged and gains them, no schema bump", function()
	local world = guild()
	local first = Helpers.Join(world, "Officer Surname", T.root)
	first.ns.Announcements.Save({ title = "Keep", message = "me", priority = "Normal" })
	local saved = first:Logout()
	saved.lfg = nil
	saved.settings.lfg = nil
	T.eq(saved.schemaVersion, 2, "schema 2 before")
	local second = Helpers.Join(world, "Officer Surname", T.root, { savedVariables = saved })
	local db = second.env.TerceiraIdadeAtivaDB
	T.eq(db.schemaVersion, 2, "schema unchanged")
	T.eq(type(db.lfg.posts), "table", "posts table created")
	T.eq(type(db.lfg.interests), "table", "interests table created")
	T.eq(db.settings.lfg.durationMinutes, 30, "default duration")
	T.eq(#second.ns.Announcements.List(), 1, "other data kept")
	T.falsy(second:ChatText():find("invalid saved value", 1, true), "nothing reported as repaired")
	T.ok(post(second), "LFG works on the upgraded data")
	T.noErrors(second)
end)

T.test("lfg: posts and the default duration survive a reload; the default is configurable", function()
	local world = guild()
	local first = Helpers.Join(world, "Officer Surname", T.root)
	T.ok(first.ns.LFG.SetDefaultDuration(60), "60 minutes")
	T.falsy(first.ns.LFG.SetDefaultDuration(7), "not in the list")
	local record = first.ns.LFG.Create({ mode = "LFM", activity = "dm", roles = "T", minLevel = 17, maxLevel = 26, slots = 1 })
	T.eq(record.expiresAt - record.createdAt, 3600, "default used")
	local saved = first:Logout()
	local second = Helpers.Join(world, "Officer Surname", T.root, { savedVariables = saved })
	T.eq(second.ns.LFG.DefaultDuration(), 60, "setting kept")
	T.ok(second.ns.LFG.Get(record.id), "post kept")
	saved.settings.lfg.durationMinutes = "junk"
	local third = Helpers.Join(world, "Officer Surname", T.root, { savedVariables = saved })
	T.eq(third.ns.LFG.DefaultDuration(), 30, "invalid value falls back")
end)

T.test("lfg: /tia lfg opens the tab and toggles the notice", function()
	local world, owner, member = newPair()
	owner:Slash("lfg")
	T.eq(owner.ns.Navigation.GetSelected(), "lfg", "tab open")
	owner:Slash("lfg notify off")
	T.falsy(owner.ns.LFG.NotifyEnabled(), "off")
	local record = post(owner)
	settle(world)
	member.ns.LFG.ExpressInterest(record.id, "Tank")
	settle(world)
	T.falsy(owner:ChatText():find("is interested", 1, true), "no notice while off")
	owner:Slash("lfg notify on")
	T.ok(owner.ns.LFG.NotifyEnabled(), "on")
	owner:Slash("diag")
	T.contains(owner:ChatText(), "C_PartyInfo.InviteUnit present", "diagnostics line")
	T.noErrors(owner)
end)

-- The tab ------------------------------------------------------------------------------------------

local function rowsOf(list)
	local out = {}
	for _, row in ipairs(list.rows) do
		if row:IsShown() and row.key then out[#out + 1] = row end
	end
	return out
end

T.test("lfg tab: create, show interest, invite and whisper by clicking", function()
	local world, owner, member = newPair()
	owner:Slash("lfg")
	local page = owner.ns.Navigation.GetPage("lfg")
	page.New:Click()
	local editor = page.Editor
	T.ok(editor:IsShown(), "editor open")
	T.ok(Helpers.Choose(owner, editor.Activity, "The Deadmines"), "activity chosen")
	T.eq(editor.Min:GetValue(), "17", "min level from the activity list")
	T.eq(editor.Max:GetValue(), "26", "max level from the activity list")
	editor.Save:Click()
	T.contains(editor.Feedback:GetText(), "role", "a role is required")
	editor.Roles.Tank:Click()
	editor.Roles.Healer:Click()
	T.ok(Helpers.Choose(owner, editor.Duration, "1 h"), "duration chosen")
	editor.Note:SetValue("Quick run")
	editor.Save:Click()
	T.falsy(editor:IsShown(), "editor closed")
	T.ok(page.Detail:IsShown(), "detail shown")
	T.eq(owner.ns.LFG.DefaultDuration(), 60, "chosen duration remembered")
	T.ok(page.Detail.Close:IsShown(), "owner can close")
	T.falsy(page.Detail.Interest:IsShown(), "no interest button on your own post")
	settle(world)

	member:Slash("lfg")
	local mpage = member.ns.Navigation.GetPage("lfg")
	local rows = rowsOf(mpage.List)
	T.eq(#rows, 1, "member sees one post")
	T.contains(rows[1].cells[1]:GetText(), "The Deadmines", "activity cell")
	T.ok(rows[1].tooltipTitle, "row has a tooltip with the full text")
	T.ok(Helpers.Choose(member, mpage.RoleFilter, "DPS"), "role filter")
	T.eq(#rowsOf(mpage.List), 0, "no DPS wanted")
	T.ok(Helpers.Choose(member, mpage.RoleFilter, "Any role"), "filter reset")
	mpage.LevelFilter:Click()
	T.eq(#rowsOf(mpage.List), 1, "fits level 20")
	rows = rowsOf(mpage.List)
	rows[1]:Click()
	local detail = mpage.Detail
	T.ok(detail.Interest:IsShown(), "interest button")
	T.ok(Helpers.Choose(member, detail.Role, "Healer"), "role chosen")
	detail.Interest:Click()
	T.contains(detail.Feedback:GetText(), "owner has been told", "feedback")
	T.eq(detail.Interest.fullLabel, "Withdraw", "button turns into Withdraw")
	settle(world)

	owner.ns.Navigation.Show("lfg")
	local orows = rowsOf(page.Detail.Interested)
	T.eq(#orows, 1, "owner sees the interested member")
	T.contains(orows[1].cells[1]:GetText(), "Member Surname", "name")
	T.eq(orows[1].cells[3]:GetText(), "20", "level from the roster")
	T.eq(orows[1].cells[4]:GetText(), "Healer", "role")
	T.ok(page.Detail.Invite.disabledState, "invite needs a selection")
	orows[1]:Click()
	T.falsy(page.Detail.Invite.disabledState, "invite enabled")
	page.Detail.Invite:Click()
	T.eq(owner.invites[1], "Member Surname", "invited on click")
	page.Detail.Whisper:Click()
	T.eq(owner.whispers[1].name, "Member Surname", "whisper opened on click")
	T.eq(#owner.sentChat, 0, "no chat sent")

	page.Detail.Close:Click()
	page.Detail.Close:Click()
	settle(world)
	member.ns.Navigation.Show("lfg")
	T.eq(#rowsOf(mpage.List), 0, "closed post gone for the member")
	T.noErrors(owner)
	T.noErrors(member)
end)

T.test("lfg tab: countdown ticks and expiry refreshes the list", function()
	local world, owner, member = newPair()
	post(owner, { durationMinutes = 15 })
	settle(world)
	member:Slash("lfg")
	local page = member.ns.Navigation.GetPage("lfg")
	T.eq(#rowsOf(page.List), 1, "listed")
	T.contains(page.Detail.Owner:GetText(), "expires in", "countdown")
	world:Advance(16 * 60)
	T.eq(#rowsOf(page.List), 0, "gone after expiry without user action")
	T.ok(page.Detail.Empty:IsShown(), "empty state shown")
	T.noErrors(member)
end)

T.test("lfg tab: members outside a guild get an honest empty state", function()
	local world = guild()
	local client = Helpers.Join(world, "Officer Surname", T.root, { inGuild = false })
	client:Slash("lfg")
	local page = client.ns.Navigation.GetPage("lfg")
	T.ok(page.New.disabledState, "cannot post")
	local _, reason = client.ns.LFG.Create({ activity = "dm", roles = "T", minLevel = 1, maxLevel = 60, slots = 1 })
	T.contains(reason, "not in a guild", "service refuses too")
	T.noErrors(client)
end)
