local _, ns = ...

-- Events tab: officers create and manage events, members sign up with a role. Members can
-- only change their own registration; officers can remove anyone's.
local Theme = ns.Theme
local Components = ns.Components
local Forms = ns.Forms
local Util = ns.Util
local colors = Theme.colors

local Tab = {}
ns.EventsTab = Tab

local ROLE_VALUES = {}
for _, role in ipairs(ns.Validation.ROLES) do
	ROLE_VALUES[#ROLE_VALUES + 1] = { value = role, label = role }
end

local function selectedEvent(page)
	local key = page.List:GetSelectedKey()
	return key and ns.Events.Get(key) or nil
end

local function showDetail(page)
	page.Editor:Hide()
	page.Detail:Show()
end

local function openEditor(page, event)
	local editor = page.Editor
	page.editingId = event and event.id or nil
	page.Detail:Hide()
	editor:Show()
	editor.Heading:SetText(event and "Edit event" or "New event")
	local startsAt = event and event.startsAt or (Util.Now() + 86400)
	editor.Title:SetValue(event and event.title or "")
	editor.Date:SetValue(Util.FormatDate(startsAt))
	editor.Time:SetValue(event and Util.FormatClock(startsAt) or "20:00")
	editor.Max:SetValue(event and tostring(event.maxParticipants) or "0")
	editor.Activity:SetValue(event and event.activity or "")
	editor.Location:SetValue(event and event.location or "")
	editor.Description:SetValue(event and event.description or "")
	editor.Notes:SetValue(event and event.notes or "")
	for role, toggle in pairs(editor.Roles) do
		toggle:SetChecked(event ~= nil and event.roles:find(ns.Events.ROLE_LETTERS[role], 1, true) ~= nil)
	end
	editor.Feedback:Set("muted", "")
end

local function saveEditor(page)
	local editor = page.Editor
	local startsAt = Util.ParseDateTime(editor.Date:GetValue(), editor.Time:GetValue())
	if not startsAt then
		editor.Feedback:Set("error", "Date must be YYYY-MM-DD and time HH:MM (24h).")
		return
	end
	local roleSet = {}
	for role, toggle in pairs(editor.Roles) do
		roleSet[role] = toggle:GetChecked()
	end
	local record, reason = ns.Events.Save({
		id = page.editingId,
		title = editor.Title:GetValue(),
		description = editor.Description:GetValue(),
		activity = editor.Activity:GetValue(),
		location = editor.Location:GetValue(),
		notes = editor.Notes:GetValue(),
		startsAt = startsAt,
		maxParticipants = tonumber(editor.Max:GetValue()) or 0,
		roles = ns.Events.RolesToLetters(roleSet),
	})
	if not record then
		editor.Feedback:Set("error", reason)
		return
	end
	page.List:SetSelectedKey(record.id)
	showDetail(page)
	Tab.Refresh(page)
end

-- Label plus edit box below it; the caller anchors the label.
local function field(editor, labelText, width, options)
	options = options or {}
	options.width = width
	local label = Forms.CreateLabel(editor, labelText)
	local box = Forms.CreateEditBox(editor, options)
	box:SetPoint("TOPLEFT", label, "BOTTOMLEFT", 0, -2)
	return box, label
end

local function createEditor(page, parent)
	local editor = CreateFrame("Frame", nil, parent)
	editor:SetPoint("TOPLEFT", parent.Divider, "BOTTOMLEFT", 0, -8)
	editor:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", -12, 10)
	editor.Heading = Theme.SingleLine(Theme.CreateText(editor, Theme.fonts.normal, colors.text))
	editor.Heading:SetPoint("TOPLEFT", 0, 0)

	local lim = ns.Validation.LIMITS
	local titleBox, titleLabel = field(editor, "Title", 370, { maxLetters = lim.title })
	titleLabel:SetPoint("TOPLEFT", editor.Heading, "BOTTOMLEFT", 0, -6)
	editor.Title = titleBox

	local dateBox, dateLabel = field(editor, "Date (YYYY-MM-DD)", 120, { maxLetters = 10 })
	dateLabel:SetPoint("TOPLEFT", titleBox, "BOTTOMLEFT", 0, -6)
	editor.Date = dateBox
	local timeBox, timeLabel = field(editor, "Time (HH:MM)", 70, { maxLetters = 5 })
	timeLabel:SetPoint("TOPLEFT", dateBox, "TOPRIGHT", 12, 14)
	editor.Time = timeBox
	local maxBox, maxLabel = field(editor, "Max (0 = no limit)", 70, { maxLetters = 3, numeric = true })
	maxLabel:SetPoint("TOPLEFT", timeBox, "TOPRIGHT", 12, 14)
	editor.Max = maxBox

	local activity, activityLabel = field(editor, "Activity (dungeon, raid, ...)", 180, { maxLetters = lim.short })
	activityLabel:SetPoint("TOPLEFT", dateBox, "BOTTOMLEFT", 0, -6)
	editor.Activity = activity
	local location, locationLabel = field(editor, "Location / meeting point", 180, { maxLetters = lim.short })
	locationLabel:SetPoint("TOPLEFT", activity, "TOPRIGHT", 12, 14)
	editor.Location = location

	editor.Roles = {}
	local rolesLabel = Forms.CreateLabel(editor, "Roles needed")
	rolesLabel:SetPoint("TOPLEFT", activity, "BOTTOMLEFT", 0, -8)
	local previous
	for _, role in ipairs(ns.Events.ROLE_ORDER) do
		local toggle = Forms.CreateToggle(editor, role)
		if previous then
			toggle:SetPoint("LEFT", previous, "RIGHT", 14, 0)
		else
			toggle:SetPoint("LEFT", rolesLabel, "RIGHT", 10, 0)
		end
		editor.Roles[role] = toggle
		previous = toggle
	end

	local description, descriptionLabel = field(editor, "Description", 370, { multiline = true, height = 52, maxLetters = lim.description })
	descriptionLabel:SetPoint("TOPLEFT", rolesLabel, "BOTTOMLEFT", 0, -8)
	editor.Description = description
	local notes, notesLabel = field(editor, "Notes", 370, { multiline = true, height = 40, maxLetters = lim.notes })
	notesLabel:SetPoint("TOPLEFT", description, "BOTTOMLEFT", 0, -6)
	editor.Notes = notes

	editor.Save = Components.CreateButton(editor, "Save", {
		width = 90,
		onClick = function()
			saveEditor(page)
		end,
	})
	editor.Save:SetPoint("TOPLEFT", editor.Notes, "BOTTOMLEFT", 0, -10)
	editor.Cancel = Components.CreateButton(editor, "Cancel", {
		width = 90,
		onClick = function()
			showDetail(page)
		end,
	})
	editor.Cancel:SetPoint("LEFT", editor.Save, "RIGHT", 8, 0)
	editor.Feedback = Forms.CreateFeedback(editor)
	editor.Feedback:SetPoint("LEFT", editor.Cancel, "RIGHT", 10, 0)
	editor.Feedback:SetPoint("RIGHT", editor, "RIGHT", 0, 0)
	editor:Hide()
	return editor
end

local function line(detail, anchor, font, color, gap, height)
	local text = Theme.CreateText(detail, font or Theme.fonts.small, color or colors.text)
	text:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, gap or -4)
	text:SetPoint("RIGHT", detail, "RIGHT", 0, 0)
	text:SetJustifyH("LEFT")
	text:SetJustifyV("TOP")
	if height then
		text:SetHeight(height)
		Theme.LimitLines(text, math.max(1, math.floor(height / 13)))
	else
		Theme.SingleLine(text)
	end
	return text
end

local function createDetail(page, parent)
	local detail = CreateFrame("Frame", nil, parent)
	detail:SetPoint("TOPLEFT", parent.Divider, "BOTTOMLEFT", 0, -8)
	detail:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", -12, 10)

	detail.Title = Theme.SingleLine(Theme.CreateText(detail, Theme.fonts.large, colors.text))
	detail.Title:SetPoint("TOPLEFT", 0, 0)
	detail.Title:SetPoint("RIGHT", detail, "RIGHT", 0, 0)
	detail.Title:SetJustifyH("LEFT")
	detail.When = line(detail, detail.Title, nil, colors.accent, -6)
	detail.Info = line(detail, detail.When, nil, colors.textMuted)
	detail.Roles = line(detail, detail.Info, nil, colors.text)
	detail.Description = line(detail, detail.Roles, nil, colors.text, -6, 40)

	detail.Participants = Forms.CreateList(detail, {
		{ label = "Role", width = 70 },
		{ label = "Character" },
	}, { rowHeight = 18, visibleRows = 5, onSelect = function() Tab.Refresh(page) end })
	detail.Participants:SetPoint("TOPLEFT", detail.Description, "BOTTOMLEFT", 0, -6)
	detail.Participants:SetPoint("RIGHT", detail, "RIGHT", 0, 0)
	detail.Participants:SetEmptyState("empty", "Nobody signed up yet", "")

	detail.Role = Forms.CreateDropdown(detail, { width = 120, prefix = "Role: ", values = ROLE_VALUES })
	detail.Role:SetPoint("TOPLEFT", detail.Participants, "BOTTOMLEFT", 0, -6)
	detail.SignUp = Components.CreateButton(detail, "Sign up", { width = 90 })
	detail.SignUp:SetPoint("LEFT", detail.Role, "RIGHT", 6, 0)
	detail.SignUp.onClick = function()
		local event = selectedEvent(page)
		if not event then
			return
		end
		local _, reason = ns.Events.Register(event.id, detail.Role:GetValue())
		detail.Feedback:Set(reason and "error" or "ok", reason or "You are signed up.")
		Tab.Refresh(page)
	end
	detail.Leave = Components.CreateButton(detail, "Cancel sign-up", { width = 110 })
	detail.Leave:SetPoint("LEFT", detail.SignUp, "RIGHT", 6, 0)
	detail.Leave.onClick = function()
		local event = selectedEvent(page)
		if event then
			local _, reason = ns.Events.Unregister(event.id)
			detail.Feedback:Set(reason and "error" or "ok", reason or "Sign-up cancelled.")
			Tab.Refresh(page)
		end
	end

	detail.New = Components.CreateButton(detail, "New event", { width = 80 })
	detail.New:SetPoint("TOPLEFT", detail.Role, "BOTTOMLEFT", 0, -6)
	detail.New.onClick = function()
		openEditor(page, nil)
	end
	detail.Edit = Components.CreateButton(detail, "Edit", { width = 56 })
	detail.Edit:SetPoint("LEFT", detail.New, "RIGHT", 4, 0)
	detail.Edit.onClick = function()
		local event = selectedEvent(page)
		if event then
			openEditor(page, event)
		end
	end
	detail.Cancel = Components.CreateButton(detail, "Cancel event", { width = 90 })
	detail.Cancel:SetPoint("LEFT", detail.Edit, "RIGHT", 4, 0)
	detail.Cancel.onClick = function()
		local event = selectedEvent(page)
		if event then
			local _, reason
			if event.status == "cancelled" then
				_, reason = ns.Events.Reactivate(event.id)
			else
				_, reason = ns.Events.Cancel(event.id)
			end
			detail.Feedback:Set(reason and "error" or "ok", reason or "Updated.")
			Tab.Refresh(page)
		end
	end
	detail.Remove = Forms.CreateConfirmButton(detail, "Delete", {
		width = 62,
		confirmLabel = "Sure?",
		onConfirm = function()
			local event = selectedEvent(page)
			if event then
				local _, reason = ns.Events.Remove(event.id)
				detail.Feedback:Set(reason and "error" or "ok", reason or "Event deleted.")
				Tab.Refresh(page)
			end
		end,
	})
	detail.Remove:SetPoint("LEFT", detail.Cancel, "RIGHT", 4, 0)
	detail.Kick = Forms.CreateConfirmButton(detail, "Remove sign-up", {
		width = 100,
		confirmLabel = "Sure?",
		tooltip = "Remove the selected participant",
		onConfirm = function()
			local event = selectedEvent(page)
			local key = detail.Participants:GetSelectedKey()
			if event and key then
				local _, reason = ns.Collections.Delete("registrations", key)
				detail.Feedback:Set(reason and "error" or "ok", reason or "Sign-up removed.")
				detail.Participants:SetSelectedKey(nil)
				Tab.Refresh(page)
			end
		end,
	})
	detail.Kick:SetPoint("LEFT", detail.Remove, "RIGHT", 4, 0)

	detail.Feedback = Forms.CreateFeedback(detail)
	detail.Feedback:SetPoint("TOPLEFT", detail.New, "BOTTOMLEFT", 0, -6)
	detail.Feedback:SetPoint("RIGHT", detail, "RIGHT", 0, 0)

	detail.Empty = Components.CreateStateMessage(detail, { compact = true })
	detail.Empty:SetPoint("TOPLEFT", 0, 0)
	detail.Empty:SetPoint("BOTTOMRIGHT", 0, 40)
	return detail
end

function Tab.Create(page)
	Components.CreateModuleHeading(page, "Events", "Guild events with sign-ups. Times are shown in your computer's time zone.")

	page.List = Forms.CreateList(page, {
		{ label = "When", width = 116 },
		{ label = "Event", width = 170 },
		{ label = "Signed up", width = 70 },
		{ label = "Status" },
	}, {
		visibleRows = 15,
		onSelect = function()
			showDetail(page)
			Tab.Refresh(page)
		end,
	})
	page.List:SetEmptyState("empty", "No upcoming events", "Officers can create one with New event.")

	page.Panel = Components.CreatePanel(page, "Event")
	page.Detail = createDetail(page, page.Panel)
	page.Editor = createEditor(page, page.Panel)

	ns.Layout.Arrange(page, "events", {
		list = page.List,
		details = page.Panel,
	}, Theme.spacing.headingHeight)
end

local function capacityText(event, counts)
	if event.maxParticipants > 0 then
		return ("%d/%d"):format(counts.total, event.maxParticipants)
	end
	return tostring(counts.total)
end

local function refreshDetail(page, event, isOfficer)
	local detail = page.Detail
	local widgets = { detail.Title, detail.When, detail.Info, detail.Roles, detail.Description, detail.Participants, detail.Role, detail.SignUp, detail.Leave }
	for _, widget in ipairs(widgets) do
		Components.SetVisible(widget, event ~= nil)
	end
	Components.SetVisible(detail.Empty, event == nil)

	local reason = "Only officers can manage events."
	detail.New:SetDisabledState(not isOfficer, reason)
	local noEvent = isOfficer and "Select an event first." or reason
	for _, button in ipairs({ detail.Edit, detail.Cancel, detail.Remove }) do
		button:SetDisabledState(not isOfficer or not event, noEvent)
	end

	if not event then
		detail.Empty:SetState("empty", "No event selected", "Pick an event on the left.")
		detail.Kick:SetDisabledState(true, noEvent)
		detail.Leave:SetDisabledState(true, "Select an event first.")
		return
	end

	local counts = ns.Events.Counts(event.id)
	local cancelled = event.status == "cancelled"
	detail.Title:SetText(cancelled and ("|cffff5555[Cancelled]|r " .. event.title) or event.title)
	detail.When:SetText(Util.FormatDateTime(event.startsAt) .. Theme.Muted(" (your computer's time)  |  by " .. event.createdBy))
	local info = {}
	if event.activity ~= "" then
		info[#info + 1] = event.activity
	end
	if event.location ~= "" then
		info[#info + 1] = "at " .. event.location
	end
	detail.Info:SetText(table.concat(info, "  "))
	local needs = ns.Events.RequiredRoles(event)
	detail.Roles:SetText(("Signed up: %s%s  |  Tank %d  Healer %d  DPS %d  Flex %d%s"):format(
		capacityText(event, counts),
		event.maxParticipants > 0 and ns.Events.SpotsLeft(event, counts) < 0 and " (over capacity)" or "",
		counts.Tank, counts.Healer, counts.DPS, counts.Flex,
		#needs > 0 and ("  |  Needs: " .. table.concat(needs, ", ")) or ""))
	local text = event.description
	if event.notes ~= "" then
		text = text .. (text ~= "" and "\n" or "") .. Theme.Muted("Notes: " .. event.notes)
	end
	detail.Description:SetText(text)

	local rows = {}
	for _, registration in ipairs(ns.Events.Registrations(event.id)) do
		rows[#rows + 1] = { key = registration.id, cells = { registration.role, registration.character } }
	end
	detail.Participants:SetData(rows)

	local mine = ns.Events.MyRegistration(event.id)
	local closed = cancelled or ns.Events.IsPast(event)
	detail.SignUp:SetLabel(mine and "Update role" or "Sign up")
	detail.SignUp:SetDisabledState(closed or not (IsInGuild and IsInGuild()), cancelled and "This event was cancelled." or "This event is over.")
	detail.Leave:SetDisabledState(not mine, "You are not signed up.")
	detail.Cancel:SetLabel(cancelled and "Reopen event" or "Cancel event")
	local hasSelection = detail.Participants:GetSelectedKey() ~= nil
	detail.Kick:SetDisabledState(not isOfficer or not hasSelection, isOfficer and "Select a participant in the list first." or reason)
end

function Tab.Refresh(page)
	local isOfficer = ns.Permissions.IsOfficer()
	local list = ns.Events.List()

	local rows = {}
	for _, item in ipairs(list) do
		local counts = ns.Events.Counts(item.id)
		rows[#rows + 1] = {
			key = item.id,
			cells = {
				Util.FormatDateTime(item.startsAt),
				item.title,
				capacityText(item, counts),
				item.status == "cancelled" and "|cffff5555Cancelled|r" or "Open",
			},
		}
	end
	page.List:SetData(rows)

	local event = selectedEvent(page)
	if not event and list[1] then
		event = list[1]
		page.List:SetSelectedKey(event.id)
	end
	if not page.Editor:IsShown() then
		refreshDetail(page, event, isOfficer)
	end
end

ns.Navigation.RegisterModule("events", Tab)
