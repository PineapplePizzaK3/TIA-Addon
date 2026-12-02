local T = ...
local Helpers = require("helpers")

local SCENARIOS = {
	officer = { character = "Officer Surname" },
	member = { character = "Member Surname" },
	unknown = { character = "Officer Surname", noOfficerApi = true },
	noguild = { character = "Officer Surname", inGuild = false },
}

local function visitAllTabs(client)
	local ns = client.ns
	client:Slash("")
	for _, tab in ipairs(ns.Config.TABS) do
		ns.Navigation.Show(tab.key)
		T.eq(ns.Navigation.GetSelected(), tab.key, "selected tab")
		client.world:Advance(2)
		client:Fire("GUILD_ROSTER_UPDATE")
		client.world:Advance(1)
	end
end

for name, options in pairs(SCENARIOS) do
	T.test("every tab builds and refreshes without errors: " .. name, function()
		local world = Helpers.NewGuild()
		local client = Helpers.Join(world, options.character, T.root, {
			noOfficerApi = options.noOfficerApi, inGuild = options.inGuild,
		})
		visitAllTabs(client)
		T.noErrors(client)
		for _, key in ipairs({ "recruitment", "administration" }) do
			local page = client.ns.Navigation.GetPage(key)
			T.ok(page and page.Gate, key .. " page has a gate")
			local expectOfficer = name == "officer"
			T.eq(page.Gate.Officer:IsShown(), expectOfficer, key .. " officer view shown")
			T.eq(page.Gate.Locked:IsShown(), not expectOfficer, key .. " locked view shown")
		end
	end)
end

T.test("slash commands run without errors", function()
	local world = Helpers.NewGuild()
	local client = Helpers.Join(world, "Officer Surname", T.root)
	for _, command in ipairs({ "show", "hide", "show", "resetpos", "version", "help", "diag", "debug on", "debug off", "sync", "bogus" }) do
		client:Slash(command)
		world:Advance(1)
	end
	T.noErrors(client)
end)
