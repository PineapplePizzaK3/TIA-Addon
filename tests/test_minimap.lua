local T = ...
local Helpers = require("helpers")

-- Minimap quick access: the native button and the addon compartment entry. The fake client
-- (tests/fakewow.lua) has a 140 wide Minimap centred at (500, 400); these tests prove the
-- addon's decisions, not that Forever places or renders the button this way (README section 15).

local WINDOW = "TerceiraIdadeAtivaMainWindow"
local BUTTON = "TerceiraIdadeAtivaMinimapButton"

local function setup(options, character)
	local world = Helpers.NewGuild()
	local client = Helpers.Join(world, character or "Member Surname", T.root, options)
	return client, world
end

local function windowShown(client)
	local frame = client.env[WINDOW]
	return frame ~= nil and frame:IsShown()
end

local function near(actual, expected, label)
	T.ok(math.abs(actual - expected) < 0.001, ("%s: expected %s, got %s"):format(label, tostring(expected), tostring(actual)))
end

local function readFile(path)
	local handle = assert(io.open(path, "rb"))
	local text = handle:read("*a")
	handle:close()
	return text
end

T.test("minimap: the button is built on the minimap at the default angle and distance", function()
	local client = setup()
	local ns = client.ns
	local button = client.env[BUTTON]
	T.ok(button, "named button exists")
	T.eq(ns.MinimapButton.GetFrame(), button, "same frame")
	T.eq(button:GetParent(), client.env.Minimap, "child of the minimap")
	T.ok(button:IsShown(), "shown")
	T.eq(button:GetWidth(), 32, "size token")
	T.eq(button.Icon._texture, "Interface\\Icons\\ACHIEVEMENT_GUILDPERK_MOBILEBANKING", "icon token")
	T.eq(button.Ring._mask, nil, "square: no circular mask on the border")
	T.eq(button.Icon._mask, nil, "square: no circular mask on the icon")
	T.eq(button.Disc._mask, nil, "square: no circular mask on the background")
	T.eq(button.Ring._color[1], 0.3, "light grey border")
	T.eq(button.Disc._color[1], 0.85, "light background so a black icon stays visible")
	T.eq(button.Icon._desaturated, true, "icon colours removed before tinting")
	T.eq(button.Icon._vertex[1] + button.Icon._vertex[2] + button.Icon._vertex[3], 0, "icon tinted black")
	T.eq(button.Icon._vertex[4], 1, "icon fully opaque")
	-- 225 degrees, radius 140 / 2 + 5 = 75
	local point = button._lastPoint
	T.eq(point[1], "CENTER", "point")
	T.eq(point[2], client.env.Minimap, "relative to the minimap")
	near(point[4], 75 * math.cos(math.rad(225)), "x offset")
	near(point[5], 75 * math.sin(math.rad(225)), "y offset")
	T.noErrors(client)
end)

T.test("minimap: left click toggles the window, right click opens the Settings tab", function()
	local client = setup()
	local button = client.env[BUTTON]
	button:Click("LeftButton")
	T.ok(windowShown(client), "opened")
	button:Click("LeftButton")
	T.falsy(windowShown(client), "closed")
	button:Click("RightButton")
	T.ok(windowShown(client), "right click opens the window")
	T.eq(client.ns.Navigation.GetSelected(), "settings", "on the Settings tab")
	button:Click("LeftButton")
	T.falsy(windowShown(client), "left click closes it again")
	T.noErrors(client)
end)

T.test("minimap: the tooltip shows the name, version and the hints, and hides on leave", function()
	local client = setup()
	local button = client.env[BUTTON]
	button._scripts.OnEnter(button)
	local tooltip = client.tooltip
	T.eq(tooltip.owner, button, "owner")
	T.eq(tooltip.title, client.ns.Config.DISPLAY_NAME, "name")
	T.contains(tooltip.lines[1], "Version", "version line")
	T.contains(table.concat(tooltip.lines, "\n"), "Left-click", "left click hint")
	T.contains(table.concat(tooltip.lines, "\n"), "Right-click", "right click hint")
	T.contains(table.concat(tooltip.lines, "\n"), "Drag", "drag hint")
	T.ok(tooltip.shown, "shown")
	button._scripts.OnLeave(button)
	T.falsy(client.tooltip.shown, "hidden")
	T.noErrors(client)
end)

T.test("minimap: dragging follows the mouse around the minimap and the angle is saved", function()
	local client = setup()
	local ns = client.ns
	local button = client.env[BUTTON]
	client.cursor = { 500, 500 }
	button._scripts.OnDragStart(button)
	T.ok(button._scripts.OnUpdate, "follows the mouse while dragging")
	button._scripts.OnUpdate(button)
	near(ns.MinimapIcon.Get().angle, 90, "angle above the centre")
	near(button._lastPoint[4], 0, "x above the centre")
	near(button._lastPoint[5], 75, "y above the centre")
	client.cursor = { 700, 400 }
	button._scripts.OnUpdate(button)
	near(ns.MinimapIcon.Get().angle, 0, "angle right of the centre")
	client.cursor = { 400, 300 }
	button._scripts.OnDragStop(button)
	T.eq(button._scripts.OnUpdate, nil, "stops following")
	near(ns.MinimapIcon.Get().angle, 225, "last position saved")
	T.noErrors(client)
end)

T.test("minimap: the saved angle survives a reload and the mouse position is scaled by the minimap scale", function()
	local first, world = setup()
	local button = first.env[BUTTON]
	first.env.Minimap._scale = 2
	first.cursor = { 1000, 1200 }
	button._scripts.OnDragStart(button)
	button._scripts.OnUpdate(button)
	button._scripts.OnDragStop(button)
	near(first.ns.MinimapIcon.Get().angle, 90, "scaled cursor above the centre")
	local saved = first:Logout()
	local client = Helpers.Join(world, "Member Surname", T.root, { savedVariables = saved })
	near(client.ns.MinimapIcon.Get().angle, 90, "angle restored")
	near(client.env[BUTTON]._lastPoint[5], 75, "button placed at the saved angle")
	T.noErrors(client)
end)

T.test("minimap: a click right after a drag is ignored, a later click works", function()
	local client, world = setup()
	local button = client.env[BUTTON]
	button._scripts.OnDragStart(button)
	button._scripts.OnDragStop(button)
	button:Click("LeftButton")
	T.falsy(windowShown(client), "click right after the drag ignored")
	world:Advance(0.5)
	button:Click("LeftButton")
	T.ok(windowShown(client), "later click opens the window")
	T.noErrors(client)
end)

T.test("minimap: /tia minimap off, on and reset", function()
	local client = setup()
	local ns = client.ns
	local button = client.env[BUTTON]
	ns.MinimapIcon.SetAngle(10)
	client:Slash("minimap off")
	T.falsy(button:IsShown(), "hidden")
	T.eq(ns.db.settings.minimap.hide, true, "saved as hidden")
	T.contains(client:ChatText(), "Minimap button", "confirmation")
	client:Slash("minimap on")
	T.ok(button:IsShown(), "shown again")
	T.eq(ns.db.settings.minimap.hide, false, "saved as shown")
	near(ns.MinimapIcon.Get().angle, 10, "angle kept by on")
	client:Slash("minimap off")
	client:Slash("minimap reset")
	T.ok(button:IsShown(), "reset shows it")
	near(ns.MinimapIcon.Get().angle, 225, "reset puts it at the default angle")
	near(button._lastPoint[4], 75 * math.cos(math.rad(225)), "reset moved the frame")
	client:Slash("minimap")
	T.contains(client:ChatText(), "Use /tia minimap on, off or reset", "status and help")
	client:Slash("minimap sideways")
	T.contains(client:ChatText(), "Unknown option \"sideways\"", "unknown option")
	T.noErrors(client)
end)

T.test("minimap: starting with the button hidden does not create it until it is switched on", function()
	local first, world = setup()
	first:Slash("minimap off")
	local saved = first:Logout()
	local client = Helpers.Join(world, "Member Surname", T.root, { savedVariables = saved })
	T.eq(client.ns.MinimapButton.GetFrame(), nil, "not created while hidden")
	T.eq(client.env[BUTTON], nil, "no frame")
	client:Slash("minimap on")
	T.ok(client.env[BUTTON]:IsShown(), "created and shown")
	T.noErrors(client)
end)

T.test("minimap: the Settings tab toggle and reset button change the saved setting", function()
	local client = setup()
	local ns = client.ns
	client:Slash("")
	ns.Navigation.Show("settings")
	local panel = ns.Navigation.GetPage("settings").Minimap
	T.ok(panel, "minimap panel built")
	T.eq(panel.Show:GetChecked(), true, "shown by default")
	panel.Show:Click()
	T.eq(ns.db.settings.minimap.hide, true, "switched off")
	T.falsy(client.env[BUTTON]:IsShown(), "button hidden")
	T.contains(panel.Status:GetText(), "hidden by setting", "status line")
	panel.Show:Click()
	T.eq(ns.db.settings.minimap.hide, false, "switched on")
	ns.MinimapIcon.SetAngle(40)
	panel.ResetButton:Click()
	near(ns.MinimapIcon.Get().angle, 225, "position reset")
	T.noErrors(client)
end)

T.test("minimap: older saved data without the minimap settings gets the defaults and no schema bump", function()
	local first, world = setup()
	local saved = first:Logout()
	saved.settings.minimap = nil
	local client = Helpers.Join(world, "Member Surname", T.root, { savedVariables = saved })
	local settings = client.ns.MinimapIcon.Get()
	T.eq(settings.hide, false, "shown by default")
	T.eq(settings.angle, 225, "default angle")
	T.eq(client.ns.db.schemaVersion, client.ns.Config.SCHEMA_VERSION, "schema unchanged")
	T.eq(client.ns.Config.SCHEMA_VERSION, 2, "still schema 2")
	T.ok(client.env[BUTTON]:IsShown(), "button shown")
	T.noErrors(client)
end)

T.test("minimap: hand-edited saved values cannot break the button", function()
	local first, world = setup()
	local saved = first:Logout()
	saved.settings.minimap = { hide = "yes", angle = "left" }
	local client = Helpers.Join(world, "Member Surname", T.root, { savedVariables = saved })
	T.eq(client.ns.MinimapIcon.Get().hide, false, "wrong type repaired")
	T.eq(client.ns.MinimapIcon.Get().angle, 225, "wrong type repaired to the default angle")
	client.ns.db.settings.minimap.angle = 0 / 0
	T.eq(client.ns.MinimapIcon.Get().angle, 225, "NaN replaced")
	client.ns.db.settings.minimap.angle = 725
	T.eq(client.ns.MinimapIcon.Get().angle, 5, "angle wrapped into 0 to 360")
	client.ns.db.settings.minimap = "broken"
	T.eq(client.ns.MinimapIcon.Get().angle, 225, "non-table replaced")
	T.noErrors(client)
end)

T.test("minimap: geometry helpers", function()
	local Icon = setup().ns.MinimapIcon
	near(Icon.AngleFromPoint(10, 0, 0, 0), 0, "right")
	near(Icon.AngleFromPoint(0, 10, 0, 0), 90, "up")
	near(Icon.AngleFromPoint(-10, 0, 0, 0), 180, "left")
	near(Icon.AngleFromPoint(0, -10, 0, 0), 270, "down")
	local x, y = Icon.OffsetFor(90, 50)
	near(x, 0, "offset x")
	near(y, 50, "offset y")
	T.eq(Icon.RadiusFor(140), 75, "half the width plus the offset")
	T.eq(Icon.RadiusFor(nil), 105, "fallback radius without a width")
	T.eq(Icon.RadiusFor(0 / 0), 105, "fallback radius for NaN")
	T.eq(Icon.RadiusFor("wide"), 105, "fallback radius for text")
	T.ok(Icon.SetAngle("12"), "numeric text accepted")
	near(Icon.Get().angle, 12, "converted")
	local ok = Icon.SetAngle("north")
	T.falsy(ok, "text refused")
	T.falsy(Icon.SetHidden("no"), "non-boolean refused")
end)

T.test("minimap: without a Minimap frame nothing breaks and the status says why", function()
	local client = setup({ noMinimap = true })
	T.eq(client.ns.MinimapButton.GetFrame(), nil, "no button")
	T.contains(client.ns.MinimapIcon.StatusLine(), "Minimap frame missing", "status")
	client:Slash("minimap off")
	client:Slash("minimap on")
	client:Slash("minimap reset")
	client:Fire("PLAYER_ENTERING_WORLD")
	T.noErrors(client)
end)

T.test("minimap: a refused round mask is survived", function()
	local client = setup({ maskFails = true })
	T.ok(client.env[BUTTON]:IsShown(), "button works without the mask")
	client.env[BUTTON]:Click("LeftButton")
	T.ok(windowShown(client), "still clickable")
	T.noErrors(client)
end)

T.test("minimap: a missing cursor function and a minimap without a centre leave the angle alone", function()
	local client = setup()
	local button = client.env[BUTTON]
	client.env.GetCursorPosition = nil
	button._scripts.OnDragStart(button)
	button._scripts.OnUpdate(button)
	button._scripts.OnDragStop(button)
	near(client.ns.MinimapIcon.Get().angle, 225, "unchanged without GetCursorPosition")

	client.env.GetCursorPosition = function() return 600, 400 end
	client.env.Minimap._center = nil
	button._scripts.OnDragStart(button)
	button._scripts.OnUpdate(button)
	button._scripts.OnDragStop(button)
	near(client.ns.MinimapIcon.Get().angle, 225, "unchanged without a centre")
	T.noErrors(client)
end)

T.test("minimap: the addon compartment functions open the window, the Settings tab and show a tooltip", function()
	local client = setup()
	local env = client.env
	env.TerceiraIdadeAtiva_OnCompartmentClick("TerceiraIdadeAtiva", "LeftButton")
	T.ok(windowShown(client), "left click opens")
	env.TerceiraIdadeAtiva_OnCompartmentClick("TerceiraIdadeAtiva", "LeftButton")
	T.falsy(windowShown(client), "left click closes")
	env.TerceiraIdadeAtiva_OnCompartmentClick("TerceiraIdadeAtiva", "RightButton")
	T.ok(windowShown(client), "right click opens")
	T.eq(client.ns.Navigation.GetSelected(), "settings", "on the Settings tab")
	env.TerceiraIdadeAtiva_OnCompartmentClick("TerceiraIdadeAtiva")
	T.falsy(windowShown(client), "no button name counts as a left click")

	local entry = {}
	env.TerceiraIdadeAtiva_OnCompartmentEnter("TerceiraIdadeAtiva", entry)
	T.eq(client.tooltip.owner, entry, "tooltip hangs from the list entry")
	T.eq(client.tooltip.anchor, "ANCHOR_LEFT", "anchor")
	T.eq(client.tooltip.title, client.ns.Config.DISPLAY_NAME, "name")
	T.falsy(table.concat(client.tooltip.lines, "\n"):find("Drag", 1, true), "no drag hint on the list entry")
	env.TerceiraIdadeAtiva_OnCompartmentLeave("TerceiraIdadeAtiva", entry)
	T.falsy(client.tooltip.shown, "tooltip hidden")
	env.TerceiraIdadeAtiva_OnCompartmentEnter("TerceiraIdadeAtiva", nil)
	T.noErrors(client)
end)

T.test("minimap: the TOC names the compartment functions and an icon equal to the layout token", function()
	local client = setup()
	local toc = readFile(T.root .. "/TerceiraIdadeAtiva/TerceiraIdadeAtiva.toc")
	local icon = toc:match("## IconTexture:%s*([^\r\n]+)")
	T.ok(icon, "IconTexture line")
	T.eq(icon, client.ns.Layout.settings.minimap.icon, "TOC icon equals the Layout.lua icon")
	for directive, name in pairs({
		AddonCompartmentFunc = "TerceiraIdadeAtiva_OnCompartmentClick",
		AddonCompartmentFuncOnEnter = "TerceiraIdadeAtiva_OnCompartmentEnter",
		AddonCompartmentFuncOnLeave = "TerceiraIdadeAtiva_OnCompartmentLeave",
	}) do
		T.eq(toc:match("## " .. directive .. ":%s*([^\r\n]+)"), name, directive .. " line")
		T.eq(type(client.env[name]), "function", name .. " is a global function")
	end
end)

T.test("minimap: the diagnostics list the button and the compartment frame", function()
	local client = setup({ compartment = true })
	client:Slash("diag")
	local text = client:ChatText()
	T.contains(text, "Minimap button: Minimap button: shown by setting", "button line")
	T.contains(text, "AddonCompartmentFrame present, RegisterAddon present", "compartment line")
	T.contains(text, "Minimap frame: present, GetCursorPosition present", "frame line")
	local plain = setup()
	plain:Slash("diag")
	T.contains(plain:ChatText(), "AddonCompartmentFrame missing", "missing compartment reported")
	T.noErrors(client)
	T.noErrors(plain)
end)

T.test("minimap: layout tokens are validated and fall back to safe defaults", function()
	local client = setup({
		afterFile = function(path, ns)
			if path == "UI/Layout.lua" then
				local tokens = ns.LayoutSettings.minimap
				tokens.size = 5
				tokens.borderWidth = "thick"
				tokens.defaultAngle = 400
				tokens.radiusOffset = 1000
				tokens.fallbackRadius = 0
				tokens.strata = "BACKGROUND"
				tokens.icon = "|cffff0000bad"
				tokens.iconTrim = 0.9
				tokens.borderColor = { 2, 0, 0 }
				tokens.frameLevel = 0
			end
		end,
	})
	local minimap = client.ns.Layout.settings.minimap
	T.eq(minimap.size, 32, "size default")
	T.eq(minimap.borderWidth, 1, "border default")
	T.eq(minimap.defaultAngle, 225, "angle default")
	T.eq(minimap.radiusOffset, 5, "radius offset default")
	T.eq(minimap.fallbackRadius, 105, "fallback radius default")
	T.eq(minimap.strata, "MEDIUM", "strata default")
	T.eq(minimap.icon, "Interface\\Icons\\ACHIEVEMENT_GUILDPERK_MOBILEBANKING", "icon default")
	T.eq(minimap.iconTrim, 0.08, "trim default")
	T.eq(minimap.borderColor[1], 0.3, "colour default")
	T.eq(minimap.frameLevel, 8, "frame level default")
	T.eq(#client.ns.Layout.problems, 10, "every problem counted")
	T.noErrors(client)
end)

T.test("minimap: an icon that does not fit inside the border is reported and shrunk", function()
	local client = setup({
		afterFile = function(path, ns)
			if path == "UI/Layout.lua" then
				ns.LayoutSettings.minimap.size = 24
				ns.LayoutSettings.minimap.iconSize = 40
			end
		end,
	})
	local minimap = client.ns.Layout.settings.minimap
	T.eq(minimap.size, 24, "valid size kept")
	T.eq(minimap.iconSize, 22, "icon shrunk to size minus both borders")
	T.eq(#client.ns.Layout.problems, 1, "reported")
	T.eq(client.env[BUTTON].Icon:GetWidth(), 22, "button uses the fitted size")
	T.noErrors(client)
end)

T.test("minimap: a valid layout changes the default angle for a new database and the button size", function()
	local client = setup({
		afterFile = function(path, ns)
			if path == "UI/Layout.lua" then
				ns.LayoutSettings.minimap.defaultAngle = 90
				ns.LayoutSettings.minimap.size = 40
				ns.LayoutSettings.minimap.iconSize = 30
				ns.LayoutSettings.minimap.radiusOffset = 10
			end
		end,
	})
	T.eq(#client.ns.Layout.problems, 0, "valid tokens")
	T.eq(client.ns.db.settings.minimap.angle, 90, "new database starts at the token angle")
	local button = client.env[BUTTON]
	T.eq(button:GetWidth(), 40, "size")
	near(button._lastPoint[5], 80, "distance = 70 + 10")
	T.noErrors(client)
end)
