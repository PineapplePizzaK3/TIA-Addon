local _, ns = ...

local HELP = {
	"/tia - open or close the Guild Hub window",
	"/tia show | hide - open or close the window",
	"/tia settings - open the Settings page (the gear button in the window header)",
	"/tia debug [on|off] - toggle debug messages",
	"/tia diag - print client and API diagnostics",
	"/tia ping - test guild addon messages (sends one message)",
	"/tia sync - ask online members to compare guild data now",
	"/tia sync status - prefix, last send/recv, peers, rejections",
	"/tia sync debug [on|off] - log every sync send/recv/reject in chat",
	"/tia resetpos - move the window back to the centre",
	"/tia alert [test|on|off] - enemy target alert: show a sample, switch on or off, or show its status",
	"/tia minimap [on|off|reset] - show or hide the minimap button, or put it back at its default place",
	"/tia lfg [notify on|off] - open the LFG tab, or switch the chat notice about interest in your posts",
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

commands.settings = function()
	ns.MainWindow.OpenTab(ns.Config.SETTINGS_PAGE.key)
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

commands.alert = function(arg)
	if arg == "test" then
		local _, played = ns.TargetAlert.Test()
		ns.Print("Sample enemy target alert shown%s.", played and "" or " (no sound played)")
	elseif arg == "on" or arg == "off" then
		local ok, reason = ns.TargetAlert.Set("enabled", arg == "on")
		if ok then
			ns.Print("Enemy target alert %s.", arg == "on" and "|cff55ff55on|r" or "|cffff5555off|r")
			ns.Navigation.Refresh()
		else
			ns.Warn("%s", tostring(reason))
		end
	elseif arg == "" then
		ns.Print("%s", ns.TargetAlert.StatusLine())
		ns.Print("Use /tia alert test, /tia alert on or /tia alert off.")
	else
		ns.Warn("Unknown option \"%s\". Use /tia alert test, on or off.", arg)
	end
end

commands.minimap = function(arg)
	if arg == "on" or arg == "off" then
		local ok, reason = ns.MinimapButton.SetHidden(arg == "off")
		if ok then
			ns.Print("Minimap button %s.", arg == "on" and "|cff55ff55shown|r" or "|cffff5555hidden|r")
			ns.Navigation.Refresh()
		else
			ns.Warn("%s", tostring(reason))
		end
	elseif arg == "reset" then
		local ok, reason = ns.MinimapButton.Reset()
		if ok then
			ns.Print("Minimap button shown at its default place.")
			ns.Navigation.Refresh()
		else
			ns.Warn("%s", tostring(reason))
		end
	elseif arg == "" then
		ns.Print("%s", ns.MinimapIcon.StatusLine())
		ns.Print("Use /tia minimap on, off or reset.")
	else
		ns.Warn("Unknown option \"%s\". Use /tia minimap on, off or reset.", arg)
	end
end

commands.lfg = function(arg)
	local switch = arg:match("^notify%s+(%S+)$")
	if switch == "on" or switch == "off" then
		local ok, reason = ns.LFG.SetNotify(switch == "on")
		if ok then
			ns.Print("LFG interest notices %s.", switch == "on" and "|cff55ff55on|r" or "|cffff5555off|r")
		else
			ns.Warn("%s", tostring(reason))
		end
	elseif arg == "" then
		ns.MainWindow.OpenTab("lfg")
	else
		ns.Warn("Unknown option \"%s\". Use /tia lfg or /tia lfg notify on|off.", arg)
	end
end

commands.diag = function()
	ns.Diagnostics.Run()
end
commands.ping = function()
	ns.Diagnostics.Ping()
end
commands.sync = function(arg)
	arg = strtrim(arg or "")
	if arg == "status" then
		ns.Sync.PrintStatus()
		return
	end
	if arg == "debug" or arg == "debug on" or arg == "debug off" then
		local mode = arg:match("^debug%s*(.*)$") or ""
		local enabled
		if mode == "on" then
			enabled = true
		elseif mode == "off" then
			enabled = false
		else
			enabled = not ns.Sync.IsDebug()
		end
		ns.Sync.SetDebug(enabled)
		ns.Print("Sync debug %s.", enabled and "|cff55ff55on|r" or "|cffff5555off|r")
		return
	end
	if arg ~= "" then
		ns.Warn("Unknown sync option \"%s\". Use /tia sync, /tia sync status or /tia sync debug.", arg)
		return
	end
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
