local T = ...
local Helpers = require("helpers")

local function phaseOneDatabase()
	return {
		schemaVersion = 1,
		createdAt = 5,
		settings = { debug = true, window = { point = "TOP", relativePoint = "TOP", x = 10, y = -20 } },
		guildInfo = { name = "Terceira Idade Ativa", lastSeenAt = 3 },
		announcements = {}, events = {}, registrations = {}, professions = {}, memberMeta = {},
		recruitment = {
			templates = { ["tpl-en-1"] = { id = "tpl-en-1", name = "Mine", language = "EN", enabled = true, text = "Hello there" } },
			config = { autoSendAllowed = true, autoStartOnLogin = true, channelName = "TIA Recruit", intervalMinutes = 3, maxPerHour = 50, rotation = "random" },
		},
		sync = { protocolVersion = 1, lastSyncAt = 0, peers = {} },
		diagnostics = { lastRun = {} },
	}
end

T.test("a fresh install gets schema 2 and the seeded templates", function()
	local world = Helpers.NewGuild()
	local client = Helpers.Join(world, "Member Surname", T.root)
	local db = client.env.TerceiraIdadeAtivaDB
	T.eq(db.schemaVersion, client.ns.Config.SCHEMA_VERSION, "schema")
	T.eq(#client.ns.Collections.List("templates"), 2, "seeded templates")
	T.noErrors(client)
end)

T.test("schema 1 data migrates without losing anything and clamps unsafe settings", function()
	local world = Helpers.NewGuild()
	local client = Helpers.Join(world, "Officer Surname", T.root, { savedVariables = phaseOneDatabase() })
	local db = client.env.TerceiraIdadeAtivaDB
	T.eq(db.schemaVersion, 2, "schema")
	T.eq(db.settings.window.x, 10, "window position kept")
	T.eq(db.settings.debug, true, "debug kept")
	T.eq(db.recruitment.templates["tpl-en-1"].name, "Mine", "user template kept")
	T.eq(db.recruitment.templates["tpl-en-1"].updatedAt, 0, "template stamped as default-age")
	local config = db.shared.recruitmentConfig.main
	T.eq(config.intervalMinutes, 10, "interval raised to the minimum")
	T.eq(config.maxPerHour, 6, "hourly limit capped")
	T.eq(config.autoSendAllowed, false, "automatic sending can never be on")
	T.eq(config.channelName, "TIA Recruit", "channel kept")
	T.eq(db.recruitment.config, nil, "old config location removed")
	T.noErrors(client)
end)

T.test("data from a newer version is left untouched", function()
	local world = Helpers.NewGuild()
	local future = { schemaVersion = 99, mystery = { 1, 2, 3 } }
	local client = Helpers.Join(world, "Officer Surname", T.root, { savedVariables = future })
	T.eq(client.env.TerceiraIdadeAtivaDB.schemaVersion, 99, "schema untouched")
	T.eq(client.env.TerceiraIdadeAtivaDB.mystery[2], 2, "content untouched")
	T.contains(client:ChatText(), "Update the addon", "user is told")
end)

T.test("unreadable saved data is reset with a warning", function()
	local world = Helpers.NewGuild()
	local client = Helpers.Join(world, "Officer Surname", T.root, { savedVariables = "garbage" })
	T.eq(type(client.env.TerceiraIdadeAtivaDB), "table", "replaced")
	T.contains(client:ChatText(), "unreadable", "user is told")
end)

T.test("saved data survives a reload", function()
	local world = Helpers.NewGuild()
	local first = Helpers.Join(world, "Officer Surname", T.root)
	first.ns.Announcements.Save({ title = "Hello", message = "World", priority = "Normal" })
	local saved = first:Logout()
	local second = Helpers.Join(world, "Officer Surname", T.root, { savedVariables = saved })
	T.eq(#second.ns.Announcements.List(), 1, "announcement still there")
	T.noErrors(second)
end)

T.test("window position is stored", function()
	local world = Helpers.NewGuild()
	local client = Helpers.Join(world, "Officer Surname", T.root)
	client.ns.Storage.SetWindowPosition("TOP", "TOP", 12.4, -7.6)
	local point, _, x, y = client.ns.Storage.GetWindowPosition()
	T.eq(point, "TOP", "point")
	T.eq(x, 12, "x")
	T.eq(y, -8, "y")
	client.ns.Storage.ResetWindowPosition()
	T.eq(select(3, client.ns.Storage.GetWindowPosition()), 0, "reset")
end)
