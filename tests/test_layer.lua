local T = ...
local Helpers = require("helpers")
local FakeWoW = require("fakewow")

-- Layer detection and sharing (Services/LayerDetect.lua, Services/LayerShare.lua, Modules/Layer.lua).
-- GUIDs, zones and chat functions are mocks shaped like the Forever API documentation; how the
-- real client fills creature GUIDs per layer is on the in-game checklist (README section 17).

local ELWYNN = { mapId = 1429, name = "Elwynn Forest" }
local WESTFALL = { mapId = 1436, name = "Westfall" }

local function guid(zoneUID, spawn, kind)
	return ("%s-0-5250-0-%s-299-%s"):format(kind or "Creature", tostring(zoneUID), spawn or "0000ABCDEF")
end

-- Adds the zone, instance and chat-frame functions this feature reads to a client's environment.
local function addMocks(client, options)
	options = options or {}
	client.zone = options.zone or ELWYNN
	client.instance = false
	client.opened = {}
	local env = client.env
	env.C_Map = {
		GetBestMapForUnit = function(unit)
			if unit ~= "player" then return nil end
			return client.zone.mapId
		end,
	}
	env.GetRealZoneText = function() return client.zone.name end
	env.GetZoneText = function() return client.zone.name end
	env.IsInInstance = function()
		if client.instance then return true, "party" end
		return false, "none"
	end
	-- FakeWoW installs ChatFrameUtil by default for LFG; layer tests that want a
	-- missing or OpenChat-only API must clear or replace that mock here.
	if options.chat == "none" then
		env.ChatFrameUtil = nil
		env.ChatFrame_OpenChat = nil
	else
		env.ChatFrameUtil = {
			OpenChat = function(text) client.opened[#client.opened + 1] = { method = "OpenChat", text = text } end,
		}
		if options.chat ~= "openonly" then
			env.ChatFrameUtil.SendTellWithMessage = function(name, text)
				client.opened[#client.opened + 1] = { method = "SendTellWithMessage", name = name, text = text }
			end
		end
	end
end

local function join(world, character, options)
	options = options or {}
	local client = world:NewClient({ character = character, repoDir = T.root, class = options.class })
	addMocks(client, options)
	client:LoadAddon(T.root)
	client:Login()
	world:Advance(1)
	client.ns.Roster.Refresh()
	return client
end

local function target(client, zoneUID, spawn, kind)
	client.units.target = { guid = guid(zoneUID, spawn, kind) }
	client:Fire("PLAYER_TARGET_CHANGED")
end

local function sentLayer(client)
	local list = {}
	for _, item in ipairs(client.sentAddon) do
		if item.text:sub(1, 3) == "L1|" then
			list[#list + 1] = item.text
		end
	end
	return list
end

-- GUID parsing ----------------------------------------------------------------------------------------

T.test("layer: creature GUIDs are split into their fields; others are refused", function()
	local client = join(Helpers.NewGuild(), "Member Surname")
	local Detect = client.ns.LayerDetect
	local parsed = Detect.ParseGUID("Creature-0-5250-0-12345-299-00004A2F1B")
	T.ok(parsed, "creature parsed")
	T.eq(parsed.kind, "Creature", "kind")
	T.eq(parsed.serverId, 5250, "server id")
	T.eq(parsed.instanceId, 0, "instance id (continent)")
	T.eq(parsed.zoneUID, "12345", "zone id kept as text")
	T.eq(parsed.npcId, 299, "npc id is field 6, as Blizzard_PTRFeedback reads it")
	T.eq(parsed.spawnUID, "00004A2F1B", "spawn uid")
	T.ok(Detect.ParseGUID("Vehicle-0-5250-1-777-1234-00000000AA"), "vehicle accepted")
	local cases = {
		{ "Player-5250-0A1B2C3D", "player" },
		{ "Pet-0-5250-0-12345-416-0100000001", "pet" },
		{ "GameObject-0-5250-0-12345-1617-0000000001", "game object" },
		{ "Creature-0-5250-0-0-299-00004A2F1B", "zone id 0" },
		{ "Creature-0-5250-0-12345-299", "too few fields" },
		{ "Creature-0-5250-0-12345678901-299-00004A2F1B", "zone id too long" },
		{ "", "empty" },
	}
	for _, case in ipairs(cases) do
		T.falsy(Detect.ParseGUID(case[1]), case[2] .. " refused")
	end
	T.falsy(Detect.ParseGUID(nil), "nil refused")
	T.falsy(Detect.ParseGUID(FakeWoW.SECRET), "secret refused")
	T.noErrors(client)
end)

-- Detection -------------------------------------------------------------------------------------------

T.test("layer: unknown until a creature is seen, then the raw ID with its age and source", function()
	local world = Helpers.NewGuild()
	local client = join(world, "Member Surname")
	local Detect = client.ns.LayerDetect
	T.eq(Detect.Get(), "unknown", "unknown at first")
	client.units.target = { guid = "Player-5250-0A1B2C3D", player = true }
	client:Fire("PLAYER_TARGET_CHANGED")
	T.eq(Detect.Get(), "unknown", "a player does not count")
	target(client, 4021, "0000000001")
	local state, reading = Detect.Get()
	T.eq(state, "known", "known after a creature")
	T.eq(reading.layerId, "4021", "raw zone ID")
	T.eq(reading.zoneName, "Elwynn Forest", "zone of the reading")
	T.eq(reading.source, "target", "source")
	T.eq(reading.confirmations, 1, "one creature")
	world:Advance(125)
	local _, later = Detect.Get()
	T.eq(client.ns.Util.Now() - later.at, 125, "age grows")
	client.units.mouseover = { guid = guid(4021, "0000000002") }
	client:Fire("UPDATE_MOUSEOVER_UNIT")
	client.units.nameplate3 = { guid = guid(4021, "0000000003") }
	client:Fire("NAME_PLATE_UNIT_ADDED", "nameplate3")
	_, reading = Detect.Get()
	T.eq(reading.confirmations, 3, "mouseover and nameplate confirm it")
	T.eq(reading.source, "nameplate", "latest source")
	client.units.mouseover = { guid = FakeWoW.SECRET }
	client:Fire("UPDATE_MOUSEOVER_UNIT")
	client.units.nameplate4 = { fail = { guid = true } }
	client:Fire("NAME_PLATE_UNIT_ADDED", "nameplate4")
	T.eq(select(2, Detect.Get()).layerId, "4021", "secret or failing GUIDs are skipped")
	T.noErrors(client)
end)

T.test("layer: a different ID needs two creatures before it replaces the reading", function()
	local client = join(Helpers.NewGuild(), "Member Surname")
	local Detect = client.ns.LayerDetect
	target(client, 100, "01")
	target(client, 100, "02")
	target(client, 200, "03")
	T.eq(select(2, Detect.Get()).layerId, "100", "one stray creature does not flip it")
	T.eq(Detect.Pending().layerId, "200", "pending ID is shown")
	target(client, 200, "03")
	T.eq(select(2, Detect.Get()).layerId, "100", "the same creature twice is one confirmation")
	target(client, 200, "04")
	local _, reading = Detect.Get()
	T.eq(reading.layerId, "200", "switched after a second creature")
	T.eq(reading.previous, "100", "previous ID remembered")
	T.eq(Detect.Pending(), nil, "nothing pending")
	T.eq(Detect.stats.switches, 1, "switch counted")
end)

T.test("layer: zone change, loading screen, group change and instances clear the reading", function()
	local world = Helpers.NewGuild()
	local client = join(world, "Member Surname")
	local Detect = client.ns.LayerDetect

	target(client, 100, "01")
	client.zone = WESTFALL
	client:Fire("ZONE_CHANGED_NEW_AREA")
	T.eq(Detect.Get(), "unknown", "zone change")
	T.eq(Detect.LastInvalidation().reason, "zone", "reason recorded")

	target(client, 300, "01")
	client.zone = ELWYNN
	T.eq(Detect.Get(), "unknown", "a zone change without the event is noticed too")
	target(client, 100, "01")
	T.eq(select(2, Detect.Get()).zoneName, "Elwynn Forest", "reading belongs to the new zone")

	client:Fire("LOADING_SCREEN_ENABLED")
	T.eq(Detect.Get(), "unknown", "loading screen")
	target(client, 100, "01")
	client:Fire("PLAYER_ENTERING_WORLD", false, false)
	T.eq(Detect.Get(), "unknown", "entering the world")

	target(client, 100, "01")
	client:Fire("GROUP_JOINED")
	T.eq(Detect.Get(), "settling", "group joined: waiting for the move")
	target(client, 500, "02")
	T.eq(Detect.Get(), "settling", "readings right after joining are ignored")
	world:Advance(Detect.GROUP_SETTLE_SECONDS + 1)
	T.eq(Detect.Get(), "unknown", "then unknown")
	target(client, 500, "02")
	T.eq(select(2, Detect.Get()).layerId, "500", "new layer read")
	client:Fire("GROUP_LEFT")
	T.eq(Detect.Get(), "settling", "group left too")

	world:Advance(10)
	client.instance = true
	T.eq(Detect.Get(), "instance", "instance state")
	target(client, 900, "09")
	client.instance = false
	T.eq(Detect.Get(), "unknown", "nothing was read inside the instance")
	T.noErrors(client)
end)

T.test("layer: missing zone and instance APIs leave the layer unknown without errors", function()
	local world = Helpers.NewGuild()
	local client = world:NewClient({ character = "Member Surname", repoDir = T.root })
	client:LoadAddon(T.root)
	client:Login()
	world:Advance(1)
	target(client, 100, "01")
	T.eq(client.ns.LayerDetect.Get(), "unknown", "no zone, no reading")
	client:Slash("")
	client.ns.Navigation.Show("layer")
	world:Advance(2)
	T.noErrors(client)
end)

-- Sharing ---------------------------------------------------------------------------------------------

local function pair()
	local world = Helpers.NewGuild()
	world.members[4].level = 42
	local a = join(world, "Member Surname", { class = "MAGE" })
	local b = join(world, "Membertwo Surname", { class = "PRIEST" })
	world:Advance(30)
	return world, a, b
end

T.test("layer: members exchange layers on the guild channel and see who is elsewhere", function()
	local world, a, b = pair()
	target(a, 100, "01")
	target(b, 200, "01")
	world:Advance(20)

	local message = sentLayer(a)[#sentLayer(a)]
	T.ok(message:find("^L1|S|100|0|1429|Elwynn Forest|%d+|60|MAGE|%-$"), "state message format: " .. message)
	T.ok(#message <= 255, "fits one addon message")

	local list, mine = b.ns.LayerShare.List()
	T.eq(mine.layerId, "200", "my layer")
	T.eq(#list, 1, "one member in my zone")
	T.eq(list[1].name, "Member Surname", "roster name")
	T.eq(list[1].relation, "different", "different layer")
	T.eq(list[1].level, 42, "level from the roster, not the message")
	T.eq(list[1].levelSource, "roster", "level source")
	T.eq(list[1].classFile, "MAGE", "class from the roster")

	target(b, 100, "02")
	target(b, 100, "03")
	world:Advance(20)
	list = b.ns.LayerShare.List()
	T.eq(list[1].relation, "same", "same layer after the move")
	local groups = b.ns.LayerShare.Groups()
	T.eq(#groups, 1, "one group")
	T.eq(groups[1].layerId, "100", "grouped by raw ID")
	T.eq(groups[1].mine, true, "my group")
	T.eq(groups[1].names[1], "Member Surname", "member in my group")

	a.zone = WESTFALL
	a:Fire("ZONE_CHANGED_NEW_AREA")
	target(a, 700, "01")
	world:Advance(20)
	T.eq(#b.ns.LayerShare.List(), 0, "member in another zone is hidden by default")
	list = b.ns.LayerShare.List({ allZones = true })
	T.eq(list[1].relation, "otherzone", "shown with all zones, not compared")
	T.eq(list[1].layerId, "700", "their raw ID")
	T.noErrors(a)
	T.noErrors(b)
end)

T.test("layer: outgoing state is rate limited and a query is answered once", function()
	local world, a, b = pair()
	local before = #sentLayer(a)
	for i = 1, 6 do
		target(a, 100 + i, "0" .. i)
		target(a, 100 + i, "1" .. i)
	end
	world:Advance(60)
	local sent = #sentLayer(a) - before
	T.ok(sent >= 1 and sent <= 5, "many changes, few messages (" .. sent .. ")")

	world:Advance(120)
	local ok = b.ns.LayerShare.Query()
	T.ok(ok, "query sent")
	local ok2, reason = b.ns.LayerShare.Query()
	T.falsy(ok2, "second query refused")
	T.contains(reason, "Aguarde", "cooldown explained")
	before = #sentLayer(a)
	world:Advance(30)
	T.eq(#sentLayer(a) - before, 1, "one answer")
	T.eq(b.ns.LayerShare.GetPeer("Member Surname").layerId, "106", "answer received")
end)

T.test("layer: incoming messages are checked against the roster and the format", function()
	local world, _, b = pair()
	local Share = b.ns.LayerShare
	local function deliver(sender, text)
		b:Fire("CHAT_MSG_ADDON", "TIALYR", text, "GUILD", sender)
		world:Advance(Share.SENDER_GAP + 1)
	end
	local now = b.ns.Util.Now()
	local good = ("L1|S|555|0|1429|Elwynn Forest|%d|60|WARRIOR|a"):format(now)
	deliver("Stranger Surname", good)
	T.eq(Share.GetPeer("Stranger Surname"), nil, "not in the roster: ignored")
	T.contains(Share.rejections[#Share.rejections], "roster", "reason recorded")

	deliver("Member Surname", good)
	T.contains(Share.rejections[#Share.rejections], "class does not match", "class must match the roster")
	T.ok(Share.GetPeer("Member Surname").layerId ~= "555", "the claim was not stored")

	deliver("Leader Surname", good)
	local peer = Share.GetPeer("Leader Surname")
	T.ok(peer, "valid message stored")
	T.eq(peer.accepts, true, "opt-in flag")

	local bad = {
		"L1|S|abc|0|1429|Elwynn|1|60|WARRIOR|a",
		"L1|S|555|0|1429|Elwynn|1|600|WARRIOR|a",
		"L1|S|555|0|1429|Elwynn|1|60|NOTACLASS|a",
		"L1|S|555|0|1429|Elwynn",
		"L1|S|0|0|1429|Elwynn|1|60|WARRIOR|a",
		"L1|X",
		string.rep("x", 300),
	}
	for _, text in ipairs(bad) do
		deliver("Officer Surname", text)
	end
	T.eq(Share.GetPeer("Officer Surname"), nil, "malformed messages rejected")
	deliver("Officer Surname", ("L1|S|555|0|1429|Elwynn Forest|%d|60|PRIEST|-"):format(now + 3600))
	T.eq(Share.GetPeer("Officer Surname"), nil, "reading time in the future rejected")
	deliver("Officer Surname", ("L1|S|555|0|1429|Elwynn Forest|%d|60|PRIEST|-"):format(now - 3 * 3600))
	T.eq(Share.GetPeer("Officer Surname").layerId, nil, "a reading hours old is shown as unknown")

	for _ = 1, 10 do
		b:Fire("CHAT_MSG_ADDON", "TIALYR", (good:gsub("WARRIOR", "DRUID")), "GUILD", "Officertwo Surname")
	end
	T.eq(Share.GetPeer("Officertwo Surname"), nil, "class mismatch")
	T.ok(Share.stats.rateLimited >= 9, "flood from one sender is dropped")
	b:Fire("CHAT_MSG_ADDON", "TIALYR", good, "WHISPER", "Leader Surname")
	b:Fire("CHAT_MSG_ADDON", "OTHER", good, "GUILD", "Leader Surname")
	b:Fire("CHAT_MSG_ADDON", "TIALYR", FakeWoW.SECRET, "GUILD", "Leader Surname")
	T.noErrors(b)
end)

T.test("layer: switching sharing off tells the others once and then stays quiet", function()
	local world, a, b = pair()
	target(a, 100, "01")
	world:Advance(20)
	T.eq(b.ns.LayerShare.GetPeer("Member Surname").layerId, "100", "shared")
	a.ns.LayerShare.Set("share", false)
	world:Advance(5)
	T.eq(b.ns.LayerShare.GetPeer("Member Surname").layerId, nil, "withdrawn")
	local before = #sentLayer(a)
	target(a, 300, "01")
	target(a, 300, "02")
	world:Advance(1300)
	T.eq(#sentLayer(a), before, "nothing sent while off")
	T.eq(a.env.TerceiraIdadeAtivaDB.settings.layer.share, false, "saved per computer")
end)

-- Invite request ----------------------------------------------------------------------------------------

T.test("layer: Pedir invite opens a prefilled whisper and never sends chat", function()
	local world = Helpers.NewGuild()
	local client = join(world, "Member Surname")
	local Share = client.ns.LayerShare
	local ok, method = Share.RequestInvite("Leader Surname")
	T.ok(ok, "opened")
	T.eq(method, "ChatFrameUtil.SendTellWithMessage", "Blizzard whisper helper used")
	T.eq(client.opened[1].name, "Leader Surname", "whisper target")
	T.eq(client.opened[1].text, Share.DEFAULT_WHISPER, "default message")
	T.eq(#client.sentChat, 0, "nothing sent")

	T.falsy(Share.Set("whisperText", "   "), "empty message refused")
	T.ok(Share.Set("whisperText", "Invite |cffff0000pls|r " .. string.rep("x", 200)), "long message saved")
	local saved = Share.Settings().whisperText
	T.ok(#saved <= Share.WHISPER_MAX, "cut to the limit")
	T.falsy(saved:find("|", 1, true), "no escape codes")

	T.falsy(Share.RequestInvite("Member Surname"), "not to myself")
	T.falsy(Share.RequestInvite(nil), "needs a name")

	local fallback = join(world, "Membertwo Surname", { chat = "openonly" })
	local _, fallbackMethod = fallback.ns.LayerShare.RequestInvite("Leader Surname")
	T.eq(fallbackMethod, "ChatFrameUtil.OpenChat", "falls back to OpenChat")
	T.eq(fallback.opened[1].text, "/w Leader Surname " .. fallback.ns.LayerShare.DEFAULT_WHISPER, "slash whisper line")

	local none = join(world, "Officer Surname", { chat = "none" })
	local okNone, reason = none.ns.LayerShare.RequestInvite("Leader Surname")
	T.falsy(okNone, "no chat API")
	T.contains(reason, "/w Leader Surname", "tells what to type")
	T.eq(#none.sentChat, 0, "still nothing sent")
end)

-- Tab -----------------------------------------------------------------------------------------------------

T.test("layer tab: unknown state, member list with highlight, invite button and options", function()
	local world, a, b = pair()
	b:Slash("")
	b.ns.Navigation.Show("layer")
	local page = b.ns.Navigation.GetPage("layer")
	T.ok(page and not page.failed, "tab built")
	T.eq(page.Status.Indicator.Text:GetText(), "Layer desconhecido", "unknown shown")
	T.eq(page.Invite.disabledState, true, "invite needs a selection")

	target(a, 100, "01")
	target(b, 200, "01")
	world:Advance(20)
	T.contains(page.Status.Indicator.Text:GetText(), "Layer ID 200", "my raw ID")
	T.contains(page.Status.Rows.Leitura.Value:GetText(), "alvo", "source shown")
	local row = page.List.rows[1]
	T.ok(row and row:IsShown(), "member row")
	T.contains(row.cells[3]:GetText(), "|cffffb347100", "different layer highlighted")
	T.contains(page.Groups:GetText(), "200", "groups line")

	row:Click()
	T.eq(page.Invite.disabledState, false, "invite enabled for a member on another layer")
	T.contains(page.Invite.tooltipWarning or "", "n\195\163o marcou", "warns that they did not opt in")
	page.Invite:Click()
	T.eq(b.opened[#b.opened].name, "Member Surname", "whisper prepared")
	T.eq(#b.sentChat, 0, "nothing sent")

	world:Advance(65)
	T.contains(page.Status.Rows.Leitura.Value:GetText(), "h\195\161 1 min", "age ticks while open")

	Helpers.Choose(b, page.ZoneFilter, "Todas as zonas")
	T.eq(b.ns.LayerShare.Settings().showAllZones, true, "dropdown saved")
	page.Options.Accept:Click()
	T.eq(b.ns.LayerShare.Settings().acceptRequests, true, "opt-in saved")
	world:Advance(20)
	T.eq(a.ns.LayerShare.GetPeer("Membertwo Surname").accepts, true, "opt-in reaches the others")

	b.instance = true
	world:Advance(2)
	T.contains(page.Status.Indicator.Text:GetText(), "inst\195\162ncia", "instance shown")
	T.noErrors(a)
	T.noErrors(b)
end)
