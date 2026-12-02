local _, ns = ...

-- Recruitment tab placeholder. Officers see the (disabled) control layout; members see a
-- locked message. Nothing here sends chat messages. Real behaviour is Phase 6.
local Components = ns.Components
local Theme = ns.Theme

local Recruitment = {}
ns.Recruitment = Recruitment

local LATER = "Recruitment controls arrive in Phase 6."

local function disabledButton(parent, label, width, reason)
	local button = Components.CreateButton(parent, label, { width = width, tooltip = label })
	button:SetDisabledState(true, reason or LATER)
	return button
end

local function buildOfficerView(view)
	local session = Components.CreatePanel(view, "Session")
	session:SetPoint("TOPLEFT", 0, 0)
	session:SetSize(300, 210)

	session.Status = Components.CreateStatusIndicator(session, "inactive", "Inactive")
	session.Status:SetPoint("TOPLEFT", session.Divider, "BOTTOMLEFT", 0, -10)

	local nextRow = Components.CreateKeyValue(session, "Next message", 110)
	nextRow:SetPoint("TOPLEFT", session.Status, "BOTTOMLEFT", 0, -10)
	nextRow:SetPoint("RIGHT", session, "RIGHT", -12, 0)
	nextRow:SetValue(Theme.Muted("-"))

	local count = Components.CreateKeyValue(session, "Sent this session", 110)
	count:SetPoint("TOPLEFT", nextRow, "BOTTOMLEFT", 0, -4)
	count:SetPoint("RIGHT", session, "RIGHT", -12, 0)
	count:SetValue(Theme.Muted("0"))

	local start = disabledButton(session, "Start", 84)
	start:SetPoint("TOPLEFT", count, "BOTTOMLEFT", 0, -14)
	local pause = disabledButton(session, "Pause", 84)
	pause:SetPoint("LEFT", start, "RIGHT", 6, 0)
	local stop = disabledButton(session, "Stop", 84)
	stop:SetPoint("LEFT", pause, "RIGHT", 6, 0)

	local config = Components.CreatePanel(view, "Configuration")
	config:SetPoint("TOPLEFT", session, "TOPRIGHT", 8, 0)
	config:SetPoint("RIGHT", view, "RIGHT", 0, 0)
	config:SetHeight(210)

	local previous
	for _, label in ipairs({ "Templates", "Channel", "Interval and limits", "Rotation" }) do
		local row = Components.CreateKeyValue(config, label, 140)
		if previous then
			row:SetPoint("TOPLEFT", previous, "BOTTOMLEFT", 0, -8)
		else
			row:SetPoint("TOPLEFT", config.Divider, "BOTTOMLEFT", 0, -10)
		end
		row:SetPoint("RIGHT", config, "RIGHT", -12, 0)
		row:SetValue(Theme.Muted("Not configurable yet"))
		previous = row
	end
	local manage = disabledButton(config, "Manage templates", 140)
	manage:SetPoint("TOPLEFT", previous, "BOTTOMLEFT", 0, -14)
	local preview = disabledButton(config, "Preview next message", 160)
	preview:SetPoint("LEFT", manage, "RIGHT", 6, 0)

	local about = Components.CreatePanel(view, "Automatic sending")
	about:SetPoint("TOPLEFT", session, "BOTTOMLEFT", 0, -8)
	about:SetPoint("RIGHT", view, "RIGHT", 0, 0)
	about:SetHeight(110)
	about.Status = Components.CreateStatusIndicator(about, "warning", "Not available: expected to need a click for every message")
	about.Status:SetPoint("TOPLEFT", about.Divider, "BOTTOMLEFT", 0, -8)
	local text = Theme.CreateText(about, "GameFontHighlightSmall", Theme.colors.textMuted)
	text:SetPoint("TOPLEFT", about.Status, "BOTTOMLEFT", 0, -6)
	text:SetPoint("RIGHT", about, "RIGHT", -12, 0)
	text:SetJustifyH("LEFT")
	text:SetText(
		"Blizzard's API documentation says messages to public channels need a real click, so a timer cannot post them. "
			.. "Phase 6 will prepare the next message for you to send by clicking. This comes from documentation and is not yet confirmed in this game client. "
			.. "No messages are sent from this tab."
	)
end

function Recruitment.Create(page)
	local heading = Components.CreateModuleHeading(page, "Recruitment", "Officer tools for guild recruitment messages. Nothing is sent from here yet.")
	page.Gate = Components.CreateOfficerGate(
		page,
		heading.Divider,
		"Recruitment is managed by officers. Ask an officer if you would like to help recruit."
	)
	buildOfficerView(page.Gate.Officer)
end

function Recruitment.Refresh(page)
	page.Gate:Update()
end

ns.Navigation.RegisterModule("recruitment", Recruitment)
