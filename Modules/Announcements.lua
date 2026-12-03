local _, ns = ...

-- Announcements tab placeholder. Creating, storing and syncing announcements is Phase 5.
local Components = ns.Components
local Theme = ns.Theme

local Announcements = {}
ns.Announcements = Announcements

function Announcements.Create(page)
	local heading = Components.CreateModuleHeading(page, "Announcements", "News from the guild officers, with Normal, Important and Urgent priority.")

	page.Create = Components.CreateButton(page, "New announcement", {
		width = 140,
		tooltip = "New announcement",
		tooltipLines = "Officers will write announcements here.",
	})
	page.Create:SetPoint("TOPLEFT", heading.Divider, "BOTTOMLEFT", 0, -10)
	page.Create:SetDisabledState(true, "Announcements arrive in Phase 5.")

	page.MemberNote = Theme.CreateText(page, "GameFontHighlightSmall", Theme.colors.textMuted)
	page.MemberNote:SetPoint("LEFT", page.Create, "RIGHT", 12, 0)
	page.MemberNote:SetText("Only officers can post announcements. Everyone can read them here and on the Overview tab.")

	local panel = Components.CreatePanel(page, "Announcements")
	panel:SetPoint("TOPLEFT", page.Create, "BOTTOMLEFT", 0, -10)
	panel:SetPoint("BOTTOMRIGHT", page, "BOTTOMRIGHT", 0, 24)
	local state = Components.CreateStateMessage(panel)
	state:SetPoint("TOPLEFT", panel.Divider, "BOTTOMLEFT", 0, -4)
	state:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -8, 8)
	state:SetState("empty", "No announcements yet", "Nothing has been posted. Announcements arrive in Phase 5.")

	local note = Theme.CreateText(page, "GameFontHighlightSmall", Theme.colors.textMuted)
	note:SetPoint("BOTTOMLEFT", 0, 4)
	note:SetPoint("BOTTOMRIGHT", 0, 4)
	note:SetJustifyH("LEFT")
	note:SetText("Members who are offline cannot receive updates; each install keeps its own copy and catches up when someone online shares changes.")
end

function Announcements.Refresh(page)
	local officer = ns.Permissions.IsOfficer()
	Components.SetVisible(page.Create, officer)
	Components.SetVisible(page.MemberNote, not officer)
end

ns.Navigation.RegisterModule("announcements", Announcements)
