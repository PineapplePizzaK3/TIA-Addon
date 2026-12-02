local _, ns = ...

-- Members tab placeholder. The roster directory (GetGuildRosterInfo) is Phase 3, so the
-- table is built but intentionally empty and the filters are disabled.
local Components = ns.Components
local Theme = ns.Theme

local Members = {}
ns.Members = Members

local COLUMNS = {
	{ label = "Name", width = 230 },
	{ label = "Class", width = 130 },
	{ label = "Level", width = 70 },
	{ label = "Rank", width = 170 },
	{ label = "Status" },
}

local FILTERS = { "Class", "Rank", "Profession", "Online only" }

function Members.Create(page)
	local heading = Components.CreateModuleHeading(page, "Members", "Guild roster from the game, with member-entered extras marked separately.")

	local previous
	for _, label in ipairs(FILTERS) do
		local button = Components.CreateButton(page, label, { width = 110, tooltip = label .. " filter" })
		button:SetDisabledState(true, "Available when the roster directory is built (Phase 3).")
		if previous then
			button:SetPoint("LEFT", previous, "RIGHT", 6, 0)
		else
			button:SetPoint("TOPLEFT", heading.Divider, "BOTTOMLEFT", 0, -10)
		end
		previous = button
	end

	local search = Components.CreateStatusIndicator(page, "inactive", "Search: not available yet")
	search:SetPoint("LEFT", previous, "RIGHT", 16, 0)

	local panel = Components.CreatePanel(page)
	panel:SetPoint("TOPLEFT", heading.Divider, "BOTTOMLEFT", 0, -42)
	panel:SetPoint("BOTTOMRIGHT", page, "BOTTOMRIGHT", 0, 24)

	page.Table = Components.CreateTable(panel, COLUMNS, { maxRows = 12 })
	page.Table:SetPoint("TOPLEFT", 8, -8)
	page.Table:SetPoint("BOTTOMRIGHT", -8, 8)
	page.Table:SetEmptyState(
		"empty",
		"Roster not shown yet",
		"The member list (name, class, level, rank, online status) arrives in Phase 3. Nothing is stored or guessed in the meantime."
	)

	local note = Theme.CreateText(page, "GameFontHighlightSmall", Theme.colors.textMuted)
	note:SetPoint("BOTTOMLEFT", 0, 4)
	note:SetPoint("BOTTOMRIGHT", 0, 4)
	note:SetJustifyH("LEFT")
	note:SetText("Data sources will be labelled: game data, member-entered, officer-verified, synced from another member.")
end

function Members.Refresh()
	-- Static for now; the roster directory is built in Phase 3.
end

ns.Navigation.RegisterModule("members", Members)
