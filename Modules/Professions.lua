local _, ns = ...

-- Professions tab placeholder: lists the nine professions with no records.
-- Recording and moderation arrive in Phase 3; there is no game API for other players' professions.
local Components = ns.Components
local Theme = ns.Theme

local Professions = {}
ns.Professions = Professions

local COLUMNS = {
	{ label = "Profession", width = 240 },
	{ label = "Crafters", width = 120 },
	{ label = "Status" },
}

function Professions.Create(page)
	local heading = Components.CreateModuleHeading(
		page,
		"Professions",
		"Who can craft what. Members will enter their own; officers will moderate."
	)

	local panel = Components.CreatePanel(page)
	panel:SetPoint("TOPLEFT", heading.Divider, "BOTTOMLEFT", 0, -10)
	panel:SetPoint("BOTTOMRIGHT", page, "BOTTOMRIGHT", 0, 24)

	page.Table = Components.CreateTable(panel, COLUMNS, { maxRows = 9 })
	page.Table:SetPoint("TOPLEFT", 8, -8)
	page.Table:SetPoint("BOTTOMRIGHT", -8, 8)
	page.Table:SetEmptyState("empty", "No profession records", "")

	local rows = {}
	for _, name in ipairs(ns.Config.PROFESSIONS) do
		rows[#rows + 1] = {
			cells = { name, Theme.Muted("-"), Theme.Muted("No records yet (Phase 3)") },
			tooltip = name,
			tooltipLines = "No one has recorded this profession. Entries will be member-entered and shown as unverified until an officer confirms them.",
		}
	end
	page.Table:SetRows(rows)

	local note = Theme.CreateText(page, "GameFontHighlightSmall", Theme.colors.textMuted)
	note:SetPoint("BOTTOMLEFT", 0, 4)
	note:SetPoint("BOTTOMRIGHT", 0, 4)
	note:SetJustifyH("LEFT")
	note:SetText("Profession skill is self-reported. It will be labelled member-entered or officer-verified, never presented as game data.")
end

function Professions.Refresh()
	-- Static for now; records are added in Phase 3.
end

ns.Navigation.RegisterModule("professions", Professions)
