local _, ns = ...

-- Events tab placeholder. Event storage, sign-ups and sync are Phase 5.
local Components = ns.Components
local Theme = ns.Theme

local Events = {}
ns.Events = Events

function Events.Create(page)
	local heading = Components.CreateModuleHeading(page, "Events", "Guild events with sign-ups. Events are shared between members who are online.")

	page.Create = Components.CreateButton(page, "Create event", {
		width = 120,
		tooltip = "Create event",
		tooltipLines = "Officers will create and cancel events here.",
	})
	page.Create:SetPoint("TOPLEFT", heading.Divider, "BOTTOMLEFT", 0, -10)
	page.Create:SetDisabledState(true, "Event creation arrives in Phase 5.")

	page.MemberNote = Theme.CreateText(page, "GameFontHighlightSmall", Theme.colors.textMuted)
	page.MemberNote:SetPoint("LEFT", page.Create, "RIGHT", 12, 0)
	page.MemberNote:SetText("Only officers can create events. Members will be able to sign up and cancel.")

	local panel = Components.CreatePanel(page, "Upcoming events")
	panel:SetPoint("TOPLEFT", page.Create, "BOTTOMLEFT", 0, -10)
	panel:SetPoint("BOTTOMRIGHT", page, "BOTTOMRIGHT", 0, 24)
	local state = Components.CreateStateMessage(panel)
	state:SetPoint("TOPLEFT", panel.Divider, "BOTTOMLEFT", 0, -4)
	state:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -8, 8)
	state:SetState("empty", "No events scheduled", "Events, sign-ups and role slots arrive in Phase 5.")

	local note = Theme.CreateText(page, "GameFontHighlightSmall", Theme.colors.textMuted)
	note:SetPoint("BOTTOMLEFT", 0, 4)
	note:SetPoint("BOTTOMRIGHT", 0, 4)
	note:SetJustifyH("LEFT")
	note:SetText("Members who are offline cannot receive updates; each install keeps its own copy and catches up when someone online shares changes.")
end

function Events.Refresh(page)
	local officer = ns.Permissions.IsOfficer()
	Components.SetVisible(page.Create, officer)
	Components.SetVisible(page.MemberNote, not officer)
end

ns.Navigation.RegisterModule("events", Events)
