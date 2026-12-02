local _, ns = ...

local HELP = {
	"/tia - open or close the Guild Hub window",
	"/tia show | hide - open or close the window",
	"/tia debug [on|off] - toggle debug messages",
	"/tia diag - print client and API diagnostics",
	"/tia ping - test guild addon messages (sends one message)",
	"/tia sync - ask online members to compare guild data now",
	"/tia resetpos - move the window back to the centre",
	"/tia version - show addon and data versions",
}

local commands = {}

commands[""] = function()
	ns.MainWindow.Toggle()
end
commands.show = function()
	ns.MainWindow.Show()
end
commands.hide = function()
	ns.MainWindow.Hide()
end

commands.debug = function(arg)
	if not (ns.db and ns.db.settings) then
		ns.Warn("Saved data is not ready yet.")
		return
	end
	local value
	if arg == "on" then
		value = true
	elseif arg == "off" then
		value = false
	else
		value = not ns.db.settings.debug
	end
	ns.db.settings.debug = value
	ns.Print("Debug messages %s.", value and "|cff55ff55on|r" or "|cffff5555off|r")
end

commands.diag = function()
	ns.Diagnostics.Run()
end
commands.ping = function()
	ns.Diagnostics.Ping()
end
commands.sync = function()
	local ok, reason = ns.Sync.SyncNow()
	if ok then
		ns.Print("Sync request sent. Only members who are online can answer.")
	else
		ns.Warn("%s", tostring(reason))
	end
end
commands.resetpos = function()
	ns.MainWindow.ResetPosition()
	ns.Print("Window position reset.")
end

commands.version = function()
	local _, _, _, interface = GetBuildInfo()
	ns.Print("Version %s, saved data schema %s (expects %d), client interface %s.",
		ns.version, ns.SafeText(ns.db and ns.db.schemaVersion), ns.Config.SCHEMA_VERSION, ns.SafeText(interface))
end

commands.help = function()
	ns.Print("Commands:")
	for _, line in ipairs(HELP) do
		ns.Print("  %s", line)
	end
end

SLASH_TERCEIRAIDADEATIVA1 = "/tia"
SLASH_TERCEIRAIDADEATIVA2 = "/terceira"
SlashCmdList.TERCEIRAIDADEATIVA = function(input)
	input = strtrim((input or ""):lower())
	local command, arg = input:match("^(%S*)%s*(.-)$")
	local handler = commands[command or ""]
	if not handler then
		ns.Warn("Unknown command \"%s\".", command)
		commands.help()
		return
	end
	ns.SafeCall("/tia " .. (command or ""), handler, arg)
end
