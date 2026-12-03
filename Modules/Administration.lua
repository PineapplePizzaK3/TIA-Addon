local _, ns = ...

-- Administration tab. Officers get a status overview and two working diagnostic buttons;
-- every other control is a disabled placeholder. Members see a locked message.
local Components = ns.Components
local Theme = ns.Theme

local Administration = {}
ns.Administration = Administration

local MODULE_COLUMNS = {
	{ label = "Module", width = 150 },
	{ label = "State" },
}

local PLANNED = {
	{ "Members directory", 3 },
	{ "Professions", 3 },
	{ "Synchronisation", 4 },
	{ "Announcements", 5 },
	{ "Events", 5 },
	{ "Recruitment", 6 },
}

local function buildOfficerView(page, view)
	local access = Components.CreatePanel(view, "Your access")
	access:SetPoint("TOPLEFT", 0, 0)
	access:SetSize(414, 120)
	page.Access = Components.CreateStatusIndicator(access, "ok", "")
	page.Access:SetPoint("TOPLEFT", access.Divider, "BOTTOMLEFT", 0, -10)
	local accessText = Theme.CreateText(access, "GameFontHighlightSmall", Theme.colors.textMuted)
	accessText:SetPoint("TOPLEFT", page.Access, "BOTTOMLEFT", 0, -8)
	accessText:SetPoint("RIGHT", access, "RIGHT", -12, 0)
	accessText:SetJustifyH("LEFT")
	accessText:SetText(
		"Read from the game's own permission checks. It only decides which controls this client shows. "
			.. "Data from other members will be validated separately; a message that claims its sender is an officer is never trusted."
	)

	local sync = Components.CreatePanel(view, "Synchronisation")
	sync:SetPoint("LEFT", access, "RIGHT", 8, 0)
	sync:SetPoint("RIGHT", view, "RIGHT", 0, 0)
	sync:SetHeight(120)
	local syncStatus = Components.CreateStatusIndicator(sync, "inactive", "Not available yet (Phase 4)")
	syncStatus:SetPoint("TOPLEFT", sync.Divider, "BOTTOMLEFT", 0, -10)
	local lastSync = Components.CreateKeyValue(sync, "Last sync", 90)
	lastSync:SetPoint("TOPLEFT", syncStatus, "BOTTOMLEFT", 0, -8)
	lastSync:SetPoint("RIGHT", sync, "RIGHT", -12, 0)
	lastSync:SetValue(Theme.Muted("Never"))
	local syncButton = Components.CreateButton(sync, "Sync now", { width = 110, tooltip = "Sync now" })
	syncButton:SetDisabledState(true, "Manual sync arrives in Phase 4.")
	syncButton:SetPoint("TOPLEFT", lastSync, "BOTTOMLEFT", 0, -8)

	local modules = Components.CreatePanel(view, "Modules")
	modules:SetPoint("TOPLEFT", access, "BOTTOMLEFT", 0, -8)
	modules:SetSize(414, 200)
	local moduleTable = Components.CreateTable(modules, MODULE_COLUMNS, { rowHeight = 20, maxRows = 6 })
	moduleTable:SetPoint("TOPLEFT", modules.Divider, "BOTTOMLEFT", 0, -6)
	moduleTable:SetPoint("BOTTOMRIGHT", modules, "BOTTOMRIGHT", -8, 8)
	moduleTable:SetEmptyState("empty", "No modules", "")
	local rows = {}
	for _, entry in ipairs(PLANNED) do
		rows[#rows + 1] = { cells = { entry[1], Theme.Muted(("Not built yet (Phase %d)"):format(entry[2])) } }
	end
	moduleTable:SetRows(rows)

	local tools = Components.CreatePanel(view, "Tools")
	tools:SetPoint("LEFT", modules, "RIGHT", 8, 0)
	tools:SetPoint("RIGHT", view, "RIGHT", 0, 0)
	tools:SetHeight(200)
	local diag = Components.CreateButton(tools, "Run diagnostics", {
		width = 150,
		tooltip = "Run diagnostics",
		tooltipLines = "Prints client and API checks to chat (same as /tia diag).",
		onClick = function()
			ns.Diagnostics.Run()
		end,
	})
	diag:SetPoint("TOPLEFT", tools.Divider, "BOTTOMLEFT", 0, -10)
	local ping = Components.CreateButton(tools, "Test guild messages", {
		width = 150,
		tooltip = "Test guild messages",
		tooltipLines = "Sends one test addon message to the guild and waits for the echo (same as /tia ping).",
		onClick = function()
			ns.Diagnostics.Ping()
		end,
	})
	ping:SetPoint("LEFT", diag, "RIGHT", 6, 0)
	local more = Theme.CreateText(tools, "GameFontHighlightSmall", Theme.colors.textMuted)
	more:SetPoint("TOPLEFT", diag, "BOTTOMLEFT", 0, -12)
	more:SetPoint("RIGHT", tools, "RIGHT", -12, 0)
	more:SetJustifyH("LEFT")
	more:SetText("Moderation of professions, events, announcements and recruitment will be managed from this tab as those modules are built.")
end

function Administration.Create(page)
	local heading = Components.CreateModuleHeading(page, "Administration", "Control centre for officers.")
	page.Gate = Components.CreateOfficerGate(
		page,
		heading.Divider,
		"Administration is for guild officers. If you think you should have access, type /tia diag and share the result with an officer."
	)
	buildOfficerView(page, page.Gate.Officer)
end

function Administration.Refresh(page)
	if not page.Gate:Update() then
		return
	end
	page.Access:SetStatus("ok", "Officer: " .. tostring(page.Gate.source))
end

ns.Navigation.RegisterModule("administration", Administration)
