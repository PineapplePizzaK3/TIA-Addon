local T = ...
local Helpers = require("helpers")

-- Dropdown buttons (UI/Dropdown.lua) on the fake client. Frames are test doubles: these tests
-- prove the widget logic (selection, open/close, scrolling, list updates), not how Forever
-- draws or routes input (README section 15.4).

local function join(character, options)
	local world = Helpers.NewGuild()
	return Helpers.Join(world, character or "Officer Surname", T.root, options), world
end

local function numbered(count)
	local values = {}
	for index = 1, count do
		values[index] = { value = index, label = "Item " .. index }
	end
	return values
end

local function shownLabels(popup)
	local labels = {}
	for _, row in ipairs(popup.rows) do
		if row:IsShown() then
			labels[#labels + 1] = row.Label:GetText()
		end
	end
	return labels
end

local function standalone(client, options)
	options = options or {}
	options.values = options.values or numbered(5)
	return client.ns.Forms.CreateDropdown(client.env.UIParent, options)
end

T.test("dropdown: no control cycles on click any more", function()
	local client = join()
	T.eq(client.ns.Forms.CreateCycle, nil, "cycle button removed")
	client:Slash("")
	local expected = {
		members = { "ClassFilter", "RankFilter", "Sort" },
		professions = { "ProfessionFilter" },
		settings = { "Alert" },
	}
	for _, tab in ipairs(client.ns.Config.TABS) do
		client.ns.Navigation.Show(tab.key)
		client.world:Advance(2)
	end
	client.ns.Navigation.Show("settings")
	for key, names in pairs(expected) do
		local page = client.ns.Navigation.GetPage(key)
		for _, name in ipairs(names) do
			T.ok(page[name], key .. "." .. name .. " exists")
		end
	end
	local members = client.ns.Navigation.GetPage("members")
	for _, name in ipairs(expected.members) do
		T.ok(members[name].IsOpen and members[name].SetValues, name .. " is a dropdown")
	end
	local alert = client.ns.Navigation.GetPage("settings").Alert
	for _, name in ipairs({ "SoundKey", "Channel", "Cooldown", "Duration", "Zone" }) do
		T.ok(alert[name].IsOpen, "Settings " .. name .. " is a dropdown")
	end
	T.noErrors(client)
end)

T.test("dropdown: clicking opens the list, a second click or the catcher closes it", function()
	local client = join()
	local dropdown = standalone(client)
	T.falsy(dropdown:IsOpen(), "closed at first")
	T.eq(client.ns.Dropdown.GetPopup(), nil, "list frame is created on demand")
	dropdown:Click()
	local popup = client.ns.Dropdown.GetPopup()
	T.ok(dropdown:IsOpen() and popup:IsShown() and popup.Catcher:IsShown(), "opened with its catcher")
	T.eq(#shownLabels(popup), 5, "all rows shown")
	T.eq(shownLabels(popup)[1], "Item 1", "labels without the prefix")
	popup.Catcher:Click()
	T.falsy(dropdown:IsOpen(), "click outside closes")
	T.falsy(popup:IsShown() or popup.Catcher:IsShown(), "frames hidden")
	dropdown:Click()
	T.ok(dropdown:IsOpen(), "reopens")
	dropdown:Close()
	T.falsy(dropdown:IsOpen(), "Close() closes")
	T.noErrors(client)
end)

T.test("dropdown: Escape closes only the list, other keys pass through", function()
	local client = join()
	local dropdown = standalone(client)
	dropdown:Click()
	local popup = client.ns.Dropdown.GetPopup()
	local propagate
	popup.SetPropagateKeyboardInput = function(_, value) propagate = value end
	popup._scripts.OnKeyDown(popup, "W")
	T.eq(propagate, true, "movement keys keep working")
	T.ok(dropdown:IsOpen(), "still open")
	popup._scripts.OnKeyDown(popup, "ESCAPE")
	T.eq(propagate, false, "Escape is consumed")
	T.falsy(dropdown:IsOpen(), "list closed")
	T.noErrors(client)
end)

T.test("dropdown: choosing a row selects it, calls onChange once and closes", function()
	local client = join()
	local seen = {}
	local dropdown = standalone(client, {
		prefix = "Pick: ",
		onChange = function(value) seen[#seen + 1] = value end,
	})
	T.eq(dropdown.Label:GetText(), "Pick: Item 1", "first value shown with the prefix")
	T.ok(Helpers.Choose(client, dropdown, "Item 3"), "row found")
	T.eq(dropdown:GetValue(), 3, "value")
	T.eq(dropdown.Label:GetText(), "Pick: Item 3", "label updated")
	T.eq(#seen, 1, "one callback")
	T.eq(seen[1], 3, "callback value")
	T.falsy(dropdown:IsOpen(), "closed after choosing")
	T.ok(Helpers.Choose(client, dropdown, "Item 3"), "row found again")
	T.eq(#seen, 1, "choosing the current value again changes nothing")
	T.falsy(dropdown:IsOpen(), "still closes")
	dropdown:SetValue(5)
	T.eq(dropdown:GetValue(), 5, "SetValue selects")
	T.eq(#seen, 1, "SetValue does not call onChange")
	T.noErrors(client)
end)

T.test("dropdown: the selected row is marked and hover highlights a row", function()
	local client = join()
	local dropdown = standalone(client)
	dropdown:SetValue(2)
	dropdown:Click()
	local popup = client.ns.Dropdown.GetPopup()
	T.falsy(popup.rows[1].Marker:IsShown(), "other row unmarked")
	T.ok(popup.rows[2].Marker:IsShown(), "selected row marked")
	local colors = client.ns.Theme.colors
	local painted
	popup.rows[1].Background.SetColorTexture = function(_, r, g, b, a) painted = { r, g, b, a } end
	popup.rows[1]._scripts.OnEnter(popup.rows[1])
	T.eq(painted[1], colors.rowHover[1], "hover colour")
	popup.rows[1]._scripts.OnLeave(popup.rows[1])
	T.eq(painted[1], colors.panelInset[1], "back to normal")
	T.noErrors(client)
end)

T.test("dropdown: long lists show max rows, scroll and open on the selection", function()
	local client = join()
	local dropdown = standalone(client, { values = numbered(25) })
	local max = client.ns.Theme.dropdown.maxRows
	dropdown:Click()
	local popup = client.ns.Dropdown.GetPopup()
	T.eq(#shownLabels(popup), max, "only maxRows rows")
	T.ok(popup.Thumb:IsShown(), "scroll thumb shown")
	T.eq(shownLabels(popup)[1], "Item 1", "starts at the top")
	popup._scripts.OnMouseWheel(popup, -1)
	T.eq(shownLabels(popup)[1], "Item 3", "wheel down scrolls")
	popup._scripts.OnMouseWheel(popup, 1)
	T.eq(shownLabels(popup)[1], "Item 1", "wheel up scrolls back")
	popup._scripts.OnMouseWheel(popup, 1)
	T.eq(shownLabels(popup)[1], "Item 1", "cannot scroll above the first item")
	for _ = 1, 20 do
		popup._scripts.OnMouseWheel(popup, -1)
	end
	T.eq(shownLabels(popup)[max], "Item 25", "cannot scroll past the last item")
	dropdown:Close()

	dropdown:SetValue(24)
	dropdown:Click()
	local found = false
	for _, label in ipairs(shownLabels(popup)) do
		found = found or label == "Item 24"
	end
	T.ok(found, "the selected item is scrolled into view")
	T.ok(Helpers.Choose(client, dropdown, "Item 22"), "a scrolled row can be chosen")
	T.eq(dropdown:GetValue(), 22, "chosen value")
	T.noErrors(client)
end)

T.test("dropdown: short lists have no thumb and the list is as tall as its rows", function()
	local client = join()
	local dropdown = standalone(client, { values = numbered(3) })
	dropdown:Click()
	local popup = client.ns.Dropdown.GetPopup()
	local cfg = client.ns.Theme.dropdown
	T.falsy(popup.Thumb:IsShown(), "no thumb")
	T.eq(popup:GetHeight(), 3 * cfg.rowHeight + 2 * cfg.padding, "height")
	T.ok(popup:GetWidth() >= cfg.minWidth, "never narrower than the minimum")
	T.noErrors(client)
end)

T.test("dropdown: changing the options while open updates the rows and keeps the value", function()
	local client = join()
	local dropdown = standalone(client, { values = numbered(3) })
	dropdown:SetValue(2)
	dropdown:Click()
	local popup = client.ns.Dropdown.GetPopup()
	dropdown:SetValues({ { value = 9, label = "Nine" }, { value = 2, label = "Two" }, { value = 7, label = "Seven" }, { value = 1, label = "One" } }, true)
	T.eq(table.concat(shownLabels(popup), ","), "Nine,Two,Seven,One", "rows follow the new list")
	T.eq(dropdown:GetValue(), 2, "same value kept")
	T.eq(dropdown.Label:GetText(), "Two", "label follows")
	dropdown:SetValues({ { value = 5, label = "Five" } }, true)
	T.eq(dropdown:GetValue(), 5, "first value when the old one is gone")
	T.eq(#shownLabels(popup), 1, "list shrinks")
	dropdown:SetValues({}, false)
	T.eq(shownLabels(popup)[1], "No options", "empty list says so")
	T.eq(dropdown:GetValue(), nil, "no value")
	popup.rows[1]:Click()
	T.ok(dropdown:IsOpen(), "the placeholder row cannot be chosen")
	T.noErrors(client)
end)

T.test("dropdown: false is a normal value (the All entries) and keep=false resets", function()
	local client = join()
	local list = { { value = false, label = "All" }, { value = "a", label = "A" } }
	local dropdown = standalone(client, { values = list })
	T.eq(dropdown:GetValue(), false, "All selected first")
	dropdown:SetValue("a")
	dropdown:SetValues(list, false)
	T.eq(dropdown:GetValue(), false, "keep=false goes back to the first value")
	dropdown:SetValue("a")
	dropdown:SetValues(list, true)
	T.eq(dropdown:GetValue(), "a", "keep=true stays")
	T.noErrors(client)
end)

T.test("dropdown: only one list is open at a time", function()
	local client = join()
	local first = standalone(client)
	local second = standalone(client)
	first:Click()
	second:Click()
	T.falsy(first:IsOpen(), "first closed")
	T.ok(second:IsOpen(), "second open")
	T.ok(client.ns.Dropdown.IsOpen(), "module reports it")
	T.noErrors(client)
end)

T.test("dropdown: the list closes by itself when its dropdown is no longer visible", function()
	local client = join()
	client:Slash("")
	client.ns.Navigation.Show("members")
	local page = client.ns.Navigation.GetPage("members")
	page.Sort:Click()
	local popup = client.ns.Dropdown.GetPopup()
	T.ok(page.Sort:IsOpen(), "open")
	popup._scripts.OnUpdate(popup)
	T.ok(page.Sort:IsOpen(), "stays open while visible")
	client.ns.Navigation.Show("overview")
	popup._scripts.OnUpdate(popup)
	T.falsy(page.Sort:IsOpen(), "closed after a tab change")
	T.falsy(popup:IsShown(), "list hidden")

	client.ns.Navigation.Show("members")
	page.Sort:Click()
	client:Slash("hide")
	popup._scripts.OnUpdate(popup)
	T.falsy(page.Sort:IsOpen(), "closed when the window hides")
	T.falsy(popup.Catcher:IsShown(), "catcher hidden too")
	T.noErrors(client)
end)

T.test("dropdown: a disabled dropdown does not open", function()
	local client = join()
	local dropdown = standalone(client)
	dropdown:SetDisabledState(true, "Not now")
	dropdown:Click()
	T.falsy(dropdown:IsOpen(), "stays closed")
	dropdown:SetDisabledState(false)
	dropdown:Click()
	T.ok(dropdown:IsOpen(), "opens when enabled")
	T.noErrors(client)
end)

T.test("dropdown: the list opens above the button near the bottom of the screen", function()
	local client = join()
	local dropdown = standalone(client)
	dropdown:Click()
	local popup = client.ns.Dropdown.GetPopup()
	local anchors = {}
	popup.SetPoint = function(_, point, _, relative) anchors[#anchors + 1] = point .. ">" .. relative end
	dropdown:Close()
	dropdown._bottom = 800
	dropdown:Click()
	T.eq(anchors[#anchors], "TOPLEFT>BOTTOMLEFT", "below when there is room")
	dropdown:Close()
	dropdown._bottom = 20
	dropdown:Click()
	T.eq(anchors[#anchors], "BOTTOMLEFT>TOPLEFT", "above when it would leave the screen")
	T.noErrors(client)
end)

T.test("dropdown: a failing onChange is reported, not thrown", function()
	local client = join()
	local dropdown = standalone(client, { onChange = function() error("boom") end })
	T.ok(Helpers.Choose(client, dropdown, "Item 2"), "row found")
	T.eq(dropdown:GetValue(), 2, "selection still applied")
	T.ok(#client:ChatErrors() > 0, "error reported in chat")
end)

T.test("dropdown: Members filters work through the dropdowns and keep their values", function()
	local client, world = join()
	client:Slash("")
	client.ns.Navigation.Show("members")
	local page = client.ns.Navigation.GetPage("members")
	T.ok(Helpers.Choose(client, page.ClassFilter, "Mage"), "class row found")
	T.eq(page.filter.classFile, "MAGE", "class filter applied")
	T.eq(page.ClassFilter.Label:GetText(), "Class: Mage", "label shows the choice")
	T.ok(Helpers.Choose(client, page.Sort, "Level"), "sort row found")
	T.eq(page.filter.sort, "level", "sort key unchanged")
	T.ok(Helpers.Choose(client, page.ClassFilter, "All"), "All row found")
	T.eq(page.filter.classFile, nil, "All clears the class filter")
	client.ns.Navigation.Show("overview")
	client.ns.Navigation.Show("members")
	T.eq(page.Sort:GetValue(), "level", "choice survives a tab change")
	T.eq(world:MemberCount(), 5, "roster untouched")
	T.noErrors(client)
end)

T.test("dropdown: the Rank list follows the roster", function()
	local client, world = join()
	client:Slash("")
	client.ns.Navigation.Show("members")
	local page = client.ns.Navigation.GetPage("members")
	local before = #page.RankFilter.values
	T.ok(Helpers.Choose(client, page.RankFilter, "Member"), "rank row found")
	T.eq(page.filter.rankIndex, 3, "rank index stored as before")
	page.RankFilter:Click()
	local popup = client.ns.Dropdown.GetPopup()
	world:AddMember("Fresh Surname", 4, "MAGE")
	client.ns.Roster.Refresh()
	client:Fire("GUILD_ROSTER_UPDATE")
	world:Advance(1)
	T.eq(#page.RankFilter.values, before + 1, "new rank added to the list")
	T.eq(page.RankFilter:GetValue(), 3, "selected rank kept")
	T.eq(#shownLabels(popup), before + 1, "open list shows the new rank")
	T.noErrors(client)
end)
