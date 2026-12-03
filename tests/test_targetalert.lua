local T = ...
local Helpers = require("helpers")

-- Enemy target alert. The fake client answers from client.units (see tests/fakewow.lua); these
-- tests prove the addon's decisions, not that Forever answers this way (README section 14).

local MESSAGE = "ALERTA: %s (Nv %s) est\195\161 te targetando!"

local function setup(options)
	local world = Helpers.NewGuild()
	local client = Helpers.Join(world, "Member Surname", T.root, options)
	return client, world
end

local function enemy(client, token, fields)
	local unit = {
		player = true, enemy = true, friend = false, targetsPlayer = true,
		name = "Gnarlak", level = 58, guid = "Player-1-0001",
	}
	for key, value in pairs(fields or {}) do
		unit[key] = value
	end
	client.units[token] = unit
	return unit
end

local function alerts(client)
	return client.ns.TargetAlert.GetCounters().alerts
end

T.test("alert: an enemy player who targets you shows the message with name and level, and plays the sound", function()
	local client = setup()
	enemy(client, "nameplate1")
	client:Fire("NAME_PLATE_UNIT_ADDED", "nameplate1")
	local frame = client.ns.TargetAlertFrame
	T.ok(frame.IsShown(), "message shown")
	T.eq(frame.GetText(), MESSAGE:format("Gnarlak", "58"), "message text")
	T.eq(#client.sounds, 1, "one sound")
	T.eq(client.sounds[1].id, 8959, "RAID_WARNING sound id")
	T.eq(client.sounds[1].channel, "SFX", "sound channel")
	T.noErrors(client)
end)

T.test("alert: UNIT_TARGET on a nameplate, the target and the focus all trigger it", function()
	local client = setup()
	for index, token in ipairs({ "nameplate3", "target", "focus" }) do
		enemy(client, token, { name = "Enemy" .. index, guid = "Player-1-" .. index })
		client:Fire("UNIT_TARGET", token)
		T.eq(client.ns.TargetAlertFrame.GetText(), MESSAGE:format("Enemy" .. index, "58"), token .. " message")
	end
	T.eq(alerts(client), 3, "three alerts")
	T.noErrors(client)
end)

T.test("alert: units that are not hostile players are ignored", function()
	local client = setup()
	enemy(client, "nameplate1", { player = false, name = "Wolf" })
	enemy(client, "nameplate2", { enemy = false, friend = true, name = "Friend" })
	enemy(client, "nameplate3", { targetsPlayer = false, name = "Elsewhere" })
	enemy(client, "nameplate4", { exists = false })
	enemy(client, "nameplate5", { enemy = false, canAttack = false, name = "Neutral" })
	for index = 1, 5 do
		client:Fire("NAME_PLATE_UNIT_ADDED", "nameplate" .. index)
	end
	T.eq(alerts(client), 0, "no alert")
	T.falsy(client.ns.TargetAlertFrame.IsShown(), "nothing shown")
	T.eq(#client.sounds, 0, "no sound")
	T.noErrors(client)
end)

T.test("alert: UnitCanAttack is used when UnitIsEnemy says no, but friends never count", function()
	local client = setup()
	enemy(client, "nameplate1", { enemy = false, canAttack = true, name = "Duelist" })
	client:Fire("UNIT_TARGET", "nameplate1")
	T.eq(alerts(client), 1, "attackable player alerts")
	enemy(client, "nameplate2", { enemy = false, canAttack = true, friend = true, guid = "Player-1-0002" })
	client:Fire("UNIT_TARGET", "nameplate2")
	T.eq(alerts(client), 1, "friend does not")
end)

T.test("alert: unknown or skull level shows ??", function()
	local client = setup()
	enemy(client, "nameplate1", { level = -1 })
	client:Fire("UNIT_TARGET", "nameplate1")
	T.eq(client.ns.TargetAlertFrame.GetText(), MESSAGE:format("Gnarlak", "??"), "skull level")
	enemy(client, "nameplate2", { level = false, guid = "Player-1-0002", name = "Nolevel" })
	client:Fire("UNIT_TARGET", "nameplate2")
	T.eq(client.ns.TargetAlertFrame.GetText(), MESSAGE:format("Nolevel", "??"), "nil level")
	enemy(client, "nameplate3", { secret = { level = true }, guid = "Player-1-0003", name = "Hidden" })
	client:Fire("UNIT_TARGET", "nameplate3")
	T.eq(client.ns.TargetAlertFrame.GetText(), MESSAGE:format("Hidden", "??"), "secret level")
	T.noErrors(client)
end)

T.test("alert: a player who keeps targeting you alerts once, even while the poll keeps looking", function()
	local client, world = setup()
	enemy(client, "nameplate1")
	client:Fire("NAME_PLATE_UNIT_ADDED", "nameplate1")
	world:Advance(30)
	client:Fire("UNIT_TARGET", "nameplate1")
	T.eq(alerts(client), 1, "one alert")
	T.eq(#client.sounds, 1, "one sound")
end)

T.test("alert: the same player is silenced for the cooldown, a different player is not", function()
	local client, world = setup()
	local unit = enemy(client, "nameplate1")
	client:Fire("UNIT_TARGET", "nameplate1")
	unit.targetsPlayer = false
	client:Fire("UNIT_TARGET", "nameplate1")
	world:Advance(2)
	unit.targetsPlayer = true
	client:Fire("UNIT_TARGET", "nameplate1")
	T.eq(alerts(client), 1, "same player within the cooldown")
	T.eq(client.ns.TargetAlert.GetCounters().suppressed, 1, "counted as suppressed")

	unit.targetsPlayer = false
	client:Fire("UNIT_TARGET", "nameplate1")
	world:Advance(4)
	unit.targetsPlayer = true
	client:Fire("UNIT_TARGET", "nameplate1")
	T.eq(alerts(client), 2, "same player after the cooldown")

	enemy(client, "nameplate2", { name = "Second", guid = "Player-1-0002" })
	client:Fire("UNIT_TARGET", "nameplate2")
	T.eq(alerts(client), 3, "different player at once")
	T.eq(client.ns.TargetAlertFrame.GetText(), MESSAGE:format("Second", "58"), "message updated")
	T.noErrors(client)
end)

T.test("alert: the sound is limited to one per second when several enemies target you together", function()
	local client, world = setup()
	for index = 1, 4 do
		enemy(client, "nameplate" .. index, { name = "Enemy" .. index, guid = "Player-1-" .. index })
		client:Fire("UNIT_TARGET", "nameplate" .. index)
	end
	T.eq(alerts(client), 4, "four messages")
	T.eq(#client.sounds, 1, "one sound")
	world:Advance(1.5)
	enemy(client, "nameplate5", { name = "Enemy5", guid = "Player-1-5" })
	client:Fire("UNIT_TARGET", "nameplate5")
	T.eq(#client.sounds, 2, "sound again after a second")
end)

T.test("alert: the poll finds a target the game did not announce with an event", function()
	local client, world = setup()
	enemy(client, "target")
	world:Advance(1)
	T.eq(alerts(client), 1, "found by the poll")
	client.units.target.targetsPlayer = false
	world:Advance(7)
	client.units.target.targetsPlayer = true
	world:Advance(1)
	T.eq(alerts(client), 2, "found again after it stopped and the cooldown passed")
end)

T.test("alert: a removed nameplate forgets its player, so a new player on the same token alerts", function()
	local client = setup()
	enemy(client, "nameplate1")
	client:Fire("UNIT_TARGET", "nameplate1")
	client:Fire("NAME_PLATE_UNIT_REMOVED", "nameplate1")
	enemy(client, "nameplate1", { name = "Newcomer", guid = "Player-1-0002" })
	client:Fire("NAME_PLATE_UNIT_ADDED", "nameplate1")
	T.eq(alerts(client), 2, "two alerts")
end)

T.test("alert: events for other unit tokens are ignored", function()
	local client = setup()
	enemy(client, "party1")
	enemy(client, "raid5")
	client:Fire("UNIT_TARGET", "party1")
	client:Fire("UNIT_TARGET", "raid5")
	client:Fire("UNIT_TARGET", nil)
	client:Fire("UNIT_TARGET", 42)
	T.eq(alerts(client), 0, "nothing")
	T.noErrors(client)
end)

T.test("alert: quiet during loading screens and while dead", function()
	local client, world = setup()
	enemy(client, "nameplate1")
	client:Fire("LOADING_SCREEN_ENABLED")
	client:Fire("NAME_PLATE_UNIT_ADDED", "nameplate1")
	world:Advance(2)
	T.eq(alerts(client), 0, "silent while loading")
	client:Fire("LOADING_SCREEN_DISABLED")
	client.dead = true
	client:Fire("NAME_PLATE_UNIT_ADDED", "nameplate1")
	world:Advance(2)
	T.eq(alerts(client), 0, "silent while dead")
	client.dead = false
	world:Advance(1)
	T.eq(alerts(client), 1, "alerts again once alive")
	T.noErrors(client)
end)

T.test("alert: a loading screen hides the message and PLAYER_ENTERING_WORLD ends the quiet time", function()
	local client = setup()
	enemy(client, "nameplate1")
	client:Fire("UNIT_TARGET", "nameplate1")
	T.ok(client.ns.TargetAlertFrame.IsShown(), "shown")
	client:Fire("LOADING_SCREEN_ENABLED")
	T.falsy(client.ns.TargetAlertFrame.IsShown(), "hidden by the loading screen")
	client:Fire("PLAYER_ENTERING_WORLD")
	client:Fire("UNIT_TARGET", "nameplate1")
	T.eq(alerts(client), 2, "alerts after entering the world")
end)

T.test("alert: the zone filter silences sanctuaries (and friendly areas when chosen)", function()
	local client, world = setup()
	enemy(client, "nameplate1")
	client.zoneType = "sanctuary"
	client:Fire("NAME_PLATE_UNIT_ADDED", "nameplate1")
	T.eq(alerts(client), 0, "sanctuary is quiet by default")
	T.eq(client.ns.TargetAlert.QuietReason(), "zone", "reason")

	client.zoneType = "friendly"
	world:Advance(1)
	T.eq(alerts(client), 1, "friendly area still alerts with the default filter")

	T.ok(client.ns.TargetAlert.Set("zoneFilter", "friendly"), "filter set")
	client.units.nameplate1.targetsPlayer = false
	client:Fire("UNIT_TARGET", "nameplate1")
	world:Advance(10)
	client.units.nameplate1.targetsPlayer = true
	client:Fire("UNIT_TARGET", "nameplate1")
	T.eq(alerts(client), 1, "friendly area is quiet now")

	T.ok(client.ns.TargetAlert.Set("zoneFilter", "off"), "filter off")
	client.zoneType = "sanctuary"
	world:Advance(1)
	T.eq(alerts(client), 2, "no filter always alerts")
	T.noErrors(client)
end)

T.test("alert: without C_PvP the sanctuary check falls back to UnitIsPVPSanctuary", function()
	local client = setup({ noZoneApi = true })
	enemy(client, "nameplate1")
	client.sanctuary = true
	client:Fire("UNIT_TARGET", "nameplate1")
	T.eq(alerts(client), 0, "quiet in a sanctuary")
	client.world:Advance(1)
	client.sanctuary = false
	client:Fire("UNIT_TARGET", "nameplate1")
	T.eq(alerts(client), 1, "alerts outside")
	T.noErrors(client)
end)

T.test("alert: secret or failing game answers are skipped without errors", function()
	local client, world = setup()
	enemy(client, "nameplate1", { secret = { targetsPlayer = true } })
	enemy(client, "nameplate2", { fail = { targetsPlayer = true }, guid = "Player-1-0002" })
	enemy(client, "nameplate3", { secret = { player = true }, guid = "Player-1-0003" })
	enemy(client, "nameplate4", { fail = { enemy = true }, canAttack = false, guid = "Player-1-0004" })
	for index = 1, 4 do
		client:Fire("NAME_PLATE_UNIT_ADDED", "nameplate" .. index)
	end
	world:Advance(3)
	T.eq(alerts(client), 0, "no alert on unknown answers")
	T.ok(client.ns.TargetAlert.GetCounters().unknown > 0, "unknown answers counted")
	T.noErrors(client)
end)

T.test("alert: a secret or missing name and GUID still produce a safe message", function()
	local client = setup()
	enemy(client, "nameplate1", { secret = { name = true, guid = true } })
	client:Fire("UNIT_TARGET", "nameplate1")
	T.eq(client.ns.TargetAlertFrame.GetText(), MESSAGE:format("Jogador desconhecido", "58"), "fallback name")
	enemy(client, "nameplate2", { name = "Bob|cffff0000X|r", guid = nil })
	client:Fire("UNIT_TARGET", "nameplate2")
	T.ok(not client.ns.TargetAlertFrame.GetText():find("|", 1, true), "escape codes removed from the name")
	T.eq(alerts(client), 2, "both alerted")
	T.noErrors(client)
end)

T.test("alert: on, off and test commands", function()
	local client, world = setup()
	enemy(client, "nameplate1")
	client:Slash("alert off")
	T.contains(client:ChatText(), "Enemy target alert", "off confirmed")
	client:Fire("NAME_PLATE_UNIT_ADDED", "nameplate1")
	world:Advance(1)
	T.eq(alerts(client), 0, "off: silent")
	T.falsy(client.ns.TargetAlert.IsEnabled(), "stored as off")

	client:Slash("alert test")
	T.eq(client.ns.TargetAlertFrame.GetText(), MESSAGE:format("Jogador Teste", "60"), "test message while off")
	T.eq(#client.sounds, 1, "test sound while off")

	client:Slash("alert on")
	world:Advance(1)
	T.eq(alerts(client), 1, "on: alerts")
	client:Slash("alert")
	T.contains(client:ChatText(), "cooldown 5s", "status line")
	client:Slash("alert nonsense")
	T.contains(client:ChatText(), "Unknown option", "bad option explained")
	T.noErrors(client)
end)

T.test("alert: sound can be switched off and a refused channel falls back to SFX", function()
	local client = setup()
	enemy(client, "nameplate1")
	T.ok(client.ns.TargetAlert.Set("channel", "Master"), "channel set")
	client.refusedChannels.Master = true
	client:Fire("UNIT_TARGET", "nameplate1")
	T.eq(#client.sounds, 2, "tried Master, then SFX")
	T.eq(client.sounds[1].channel, "Master", "first try")
	T.eq(client.sounds[2].channel, "SFX", "fallback")

	T.ok(client.ns.TargetAlert.Set("sound", false), "sound off")
	enemy(client, "nameplate2", { guid = "Player-1-0002" })
	client.world:Advance(2)
	client:Fire("UNIT_TARGET", "nameplate2")
	T.eq(#client.sounds, 2, "no sound when switched off")
	T.eq(alerts(client), 2, "message still shown")
	T.noErrors(client)
end)

T.test("alert: settings are validated and stored per character", function()
	local client = setup()
	local Alert = client.ns.TargetAlert
	local ok, reason = Alert.Set("cooldownSeconds", 0)
	T.falsy(ok, "cooldown below the limit")
	T.contains(reason, "between", "reason")
	T.falsy(Alert.Set("durationSeconds", 100), "duration above the limit")
	T.falsy(Alert.Set("soundKey", "NOPE"), "unknown sound")
	T.falsy(Alert.Set("channel", "Loud"), "unknown channel")
	T.falsy(Alert.Set("enabled", "yes"), "not a boolean")
	T.falsy(Alert.Set("whatever", 1), "unknown setting")
	T.ok(Alert.Set("cooldownSeconds", 12), "cooldown")
	T.ok(Alert.Set("durationSeconds", 6), "duration")
	T.ok(Alert.Set("soundKey", "READY_CHECK"), "sound")
	T.eq(client.ns.db.settings.alert.cooldownSeconds, 12, "saved in the saved variables")
	local saved = client:Logout()
	local again = Helpers.Join(client.world, "Member Surname", T.root, { savedVariables = saved })
	T.eq(again.ns.TargetAlert.Get().cooldownSeconds, 12, "kept after a reload")
	T.eq(again.ns.TargetAlert.Get().soundKey, "READY_CHECK", "sound kept")
end)

T.test("alert: older saved data without the alert settings gets the defaults and no schema bump", function()
	local first = setup()
	local saved = first:Logout()
	saved.settings.alert = nil
	local client = Helpers.Join(first.world, "Member Surname", T.root, { savedVariables = saved })
	local settings = client.ns.TargetAlert.Get()
	T.eq(settings.enabled, true, "on by default")
	T.eq(settings.sound, true, "sound on by default")
	T.eq(settings.cooldownSeconds, 5, "cooldown default")
	T.eq(settings.durationSeconds, 4, "duration default")
	T.eq(settings.zoneFilter, "sanctuary", "zone default")
	T.eq(client.ns.db.schemaVersion, client.ns.Config.SCHEMA_VERSION, "schema unchanged")
	T.noErrors(client)
end)

T.test("alert: hand-edited saved values cannot break the alert", function()
	local first = setup()
	local saved = first:Logout()
	saved.settings.alert = {
		enabled = "maybe", cooldownSeconds = -5, durationSeconds = "long", soundKey = 12, channel = {}, zoneFilter = "everywhere",
	}
	local client = Helpers.Join(first.world, "Member Surname", T.root, { savedVariables = saved })
	local settings = client.ns.TargetAlert.Get()
	T.eq(settings.cooldownSeconds, 1, "cooldown clamped")
	T.eq(settings.durationSeconds, 4, "duration default")
	T.eq(settings.soundKey, "RAID_WARNING", "sound default")
	T.eq(settings.channel, "SFX", "channel default")
	T.eq(settings.zoneFilter, "sanctuary", "zone default")
	enemy(client, "nameplate1")
	client:Fire("UNIT_TARGET", "nameplate1")
	T.eq(alerts(client), 1, "still alerts")
	T.noErrors(client)
end)

T.test("alert: the message fades in, stays and fades out, then hides", function()
	local client, world = setup()
	enemy(client, "nameplate1")
	client:Fire("UNIT_TARGET", "nameplate1")
	local frame = client.ns.TargetAlertFrame.GetFrame()
	local alpha
	frame.SetAlpha = function(_, value) alpha = value end
	local tick = frame._scripts.OnUpdate
	T.ok(tick, "OnUpdate set")

	world:Advance(0.075)
	tick(frame)
	T.ok(alpha > 0 and alpha < 1, "fading in")
	world:Advance(1)
	tick(frame)
	T.eq(alpha, 1, "fully visible")
	world:Advance(2.5)
	tick(frame)
	T.ok(alpha > 0 and alpha < 1, "fading out")
	world:Advance(1)
	tick(frame)
	T.falsy(frame:IsShown(), "hidden after the duration")
	T.eq(frame._scripts.OnUpdate, nil, "OnUpdate removed")

	client:Fire("UNIT_TARGET", "nameplate1")
	T.falsy(frame:IsShown(), "same player, cooldown still running")
	world:Advance(6)
	client.units.nameplate1.targetsPlayer = false
	client:Fire("UNIT_TARGET", "nameplate1")
	client.units.nameplate1.targetsPlayer = true
	client:Fire("UNIT_TARGET", "nameplate1")
	T.ok(frame:IsShown(), "shown again")
	T.noErrors(client)
end)

T.test("alert: the message frame is named and sized from Layout.lua", function()
	local client = setup()
	client:Slash("alert test")
	local frame = client.ns.TargetAlertFrame.GetFrame()
	T.eq(frame:GetName(), "TerceiraIdadeAtivaAlertFrame", "named frame")
	T.eq(frame:GetWidth(), 760, "width from Layout.lua")
	T.eq(frame:GetHeight(), 70, "height from Layout.lua")
	T.noErrors(client)
end)

T.test("alert: the Settings tab shows the controls and changes the stored settings", function()
	local client = setup()
	client:Slash("")
	client.ns.Navigation.Show("settings")
	local page = client.ns.Navigation.GetPage("settings")
	local panel = page.Alert
	T.ok(panel, "alert panel built")
	T.eq(panel.Enabled:GetChecked(), true, "enabled shown")
	panel.Enabled:Click()
	T.falsy(client.ns.TargetAlert.IsEnabled(), "toggle switched it off")
	panel.Enabled:Click()
	T.ok(client.ns.TargetAlert.IsEnabled(), "and on again")
	panel.Sound:Click()
	T.falsy(client.ns.TargetAlert.Get().sound, "sound switched off")
	T.ok(Helpers.Choose(client, panel.Cooldown, "10 s"), "cooldown row found")
	T.eq(client.ns.TargetAlert.Get().cooldownSeconds, 10, "cooldown chosen")
	T.ok(Helpers.Choose(client, panel.Duration, "6 s"), "duration row found")
	T.eq(client.ns.TargetAlert.Get().durationSeconds, 6, "duration chosen")
	T.ok(Helpers.Choose(client, panel.SoundKey, "Ready check"), "sound row found")
	T.eq(client.ns.TargetAlert.Get().soundKey, "READY_CHECK", "sound chosen")
	T.ok(Helpers.Choose(client, panel.Channel, "Master"), "channel row found")
	T.eq(client.ns.TargetAlert.Get().channel, "Master", "channel chosen")
	T.ok(Helpers.Choose(client, panel.Zone, "Sanctuary and friendly territory"), "zone row found")
	T.eq(client.ns.TargetAlert.Get().zoneFilter, "friendly", "zone chosen")
	panel.Test:Click()
	T.eq(client.ns.TargetAlertFrame.GetText(), MESSAGE:format("Jogador Teste", "60"), "test button shows the message")
	T.contains(panel.Status:GetText(), "Enemy target alert", "status line")
	client.world:Advance(2)
	client:Fire("GUILD_ROSTER_UPDATE")
	T.noErrors(client)
end)

T.test("alert: missing game functions are reported instead of failing", function()
	local client = setup()
	client.env.UnitIsUnit = nil
	local availability = client.ns.TargetAlert.Availability()
	T.falsy(availability.ok, "reported as unavailable")
	T.eq(availability.missing[1], "UnitIsUnit", "names the function")
	enemy(client, "nameplate1")
	client:Fire("UNIT_TARGET", "nameplate1")
	T.eq(alerts(client), 0, "no alert")
	T.noErrors(client)
end)

T.test("alert: the alert never sends chat or addon messages", function()
	local client, world = setup()
	enemy(client, "nameplate1")
	client:Fire("UNIT_TARGET", "nameplate1")
	client:Slash("alert test")
	world:Advance(10)
	T.eq(#client.sentChat, 0, "no chat messages")
	for _, sent in ipairs(client.sentAddon) do
		T.falsy(sent.text:find("Gnarlak", 1, true) or sent.text:find("ALERTA", 1, true), "no alert text in addon messages")
	end
end)
