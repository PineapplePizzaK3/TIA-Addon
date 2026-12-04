local _, ns = ...

-- Announcements tab: everyone reads, officers write. The same rule is enforced again for
-- every record that arrives from another member (Database/Collections.lua).
local Theme = ns.Theme
local Components = ns.Components
local Forms = ns.Forms
local Util = ns.Util
local colors = Theme.colors

local Tab = {}
ns.AnnouncementsTab = Tab

local PRIORITY_HEX = { Urgent = "ffff5555", Important = "ffffb347", Normal = Theme.textHex }

local function priorityText(priority)
	return ("|c%s%s|r"):format(PRIORITY_HEX[priority] or Theme.textHex, priority)
end

local function selectedRecord(page)
	local key = page.List:GetSelectedKey()
	return key and ns.Announcements.Get(key) or nil
end

local function showDetail(page)
	page.Editor:Hide()
	page.Detail:Show()
	page.editing = false
end

local function openEditor(page, record)
	page.editing = true
	page.editingId = record and record.id or nil
	page.Detail:Hide()
	page.Editor:Show()
	page.Editor.Heading:SetText(record and "Edit announcement" or "New announcement")
	page.Editor.Title:SetValue(record and record.title or "")
	page.Editor.Message:SetValue(record and record.message or "")
	page.Editor.Priority:SetValue(record and record.priority or "Normal")
	local days = 0
	if record and record.expiresAt > 0 then
		days = math.max(1, math.ceil((record.expiresAt - Util.Now()) / 86400))
	end
	page.Editor.Expiry:SetValue(tostring(days))
	page.Editor.Feedback:Set("muted", "")
end

local function save(page)
	local editor = page.Editor
	local days = tonumber(editor.Expiry:GetValue()) or 0
	local record, reason = ns.Announcements.Save({
		id = page.editingId,
		title = editor.Title:GetValue(),
		message = editor.Message:GetValue(),
		priority = editor.Priority:GetValue(),
		expiresAt = days > 0 and (Util.Now() + days * 86400) or 0,
	})
	if not record then
		editor.Feedback:Set("error", reason)
		return
	end
	page.List:SetSelectedKey(record.id)
	showDetail(page)
	Tab.Refresh(page)
end

local function createEditor(page, parent)
	local editor = CreateFrame("Frame", nil, parent)
	editor:SetPoint("TOPLEFT", parent.Divider, "BOTTOMLEFT", 0, -8)
	editor:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", -12, 10)

	editor.Heading = Theme.SingleLine(Theme.CreateText(editor, Theme.fonts.normal, colors.text))
	editor.Heading:SetPoint("TOPLEFT", 0, 0)

	local titleLabel = Forms.CreateLabel(editor, "Title")
	titleLabel:SetPoint("TOPLEFT", editor.Heading, "BOTTOMLEFT", 0, -8)
	editor.Title = Forms.CreateEditBox(editor, { width = 370, maxLetters = ns.Validation.LIMITS.title })
	editor.Title:SetPoint("TOPLEFT", titleLabel, "BOTTOMLEFT", 0, -2)

	local messageLabel = Forms.CreateLabel(editor, "Message")
	messageLabel:SetPoint("TOPLEFT", editor.Title, "BOTTOMLEFT", 0, -8)
	editor.Message = Forms.CreateEditBox(editor, { width = 370, height = 100, multiline = true, maxLetters = ns.Validation.LIMITS.message })
	editor.Message:SetPoint("TOPLEFT", messageLabel, "BOTTOMLEFT", 0, -2)

	local values = {}
	for _, priority in ipairs(ns.Validation.PRIORITIES) do
		values[#values + 1] = { value = priority, label = priority }
	end
	editor.Priority = Forms.CreateDropdown(editor, { width = 160, prefix = "Priority: ", values = values })
	editor.Priority:SetPoint("TOPLEFT", editor.Message, "BOTTOMLEFT", 0, -8)

	local expiryLabel = Forms.CreateLabel(editor, "Expires in days (0 = never)")
	expiryLabel:SetPoint("LEFT", editor.Priority, "RIGHT", 12, 0)
	editor.Expiry = Forms.CreateEditBox(editor, { width = 44, maxLetters = 3, numeric = true })
	editor.Expiry:SetPoint("LEFT", expiryLabel, "RIGHT", 8, 0)

	editor.Save = Components.CreateButton(editor, "Save", {
		width = 90,
		onClick = function()
			save(page)
		end,
	})
	editor.Save:SetPoint("TOPLEFT", editor.Priority, "BOTTOMLEFT", 0, -10)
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

local function createDetail(page, parent)
	local detail = CreateFrame("Frame", nil, parent)
	detail:SetPoint("TOPLEFT", parent.Divider, "BOTTOMLEFT", 0, -8)
	detail:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", -12, 10)

	detail.Title = Theme.SingleLine(Theme.CreateText(detail, Theme.fonts.large, colors.text))
	detail.Title:SetPoint("TOPLEFT", 0, 0)
	detail.Title:SetPoint("RIGHT", detail, "RIGHT", 0, 0)
	detail.Title:SetJustifyH("LEFT")

	detail.Meta = Theme.SingleLine(Theme.CreateText(detail, Theme.fonts.small, colors.textMuted))
	detail.Meta:SetPoint("TOPLEFT", detail.Title, "BOTTOMLEFT", 0, -6)
	detail.Meta:SetPoint("RIGHT", detail, "RIGHT", 0, 0)
	detail.Meta:SetJustifyH("LEFT")

	detail.Message = Theme.CreateText(detail, Theme.fonts.body, colors.text)
	detail.Message:SetPoint("TOPLEFT", detail.Meta, "BOTTOMLEFT", 0, -12)
	detail.Message:SetPoint("RIGHT", detail, "RIGHT", 0, 0)
	detail.Message:SetJustifyH("LEFT")
	detail.Message:SetJustifyV("TOP")
	detail.Message:SetPoint("BOTTOM", detail, "BOTTOM", 0, 36)
	Theme.LimitLines(detail.Message, 14)

	detail.Empty = Components.CreateStateMessage(detail, { compact = true })
	detail.Empty:SetPoint("TOPLEFT", 0, 0)
	detail.Empty:SetPoint("BOTTOMRIGHT", 0, 40)

	detail.New = Components.CreateButton(detail, "New", { width = 80, tooltip = "New announcement" })
	detail.New:SetPoint("BOTTOMLEFT", 0, 0)
	detail.New.onClick = function()
		openEditor(page, nil)
	end
	detail.Edit = Components.CreateButton(detail, "Edit", { width = 80, tooltip = "Edit the selected announcement" })
	detail.Edit:SetPoint("LEFT", detail.New, "RIGHT", 6, 0)
	detail.Edit.onClick = function()
		local record = selectedRecord(page)
		if record then
			openEditor(page, record)
		end
	end
	detail.Delete = Forms.CreateConfirmButton(detail, "Delete", {
		width = 80,
		confirmLabel = "Sure?",
		tooltip = "Delete the selected announcement",
		onConfirm = function()
			local record = selectedRecord(page)
			if record then
				local _, reason = ns.Announcements.Remove(record.id)
				detail.Feedback:Set(reason and "error" or "ok", reason or "Deleted.")
				Tab.Refresh(page)
			end
		end,
	})
	detail.Delete:SetPoint("LEFT", detail.Edit, "RIGHT", 6, 0)
	detail.Feedback = Forms.CreateFeedback(detail)
	detail.Feedback:SetPoint("LEFT", detail.Delete, "RIGHT", 10, 0)
	detail.Feedback:SetPoint("RIGHT", detail, "RIGHT", 0, 0)
	return detail
end

function Tab.Create(page)
	Components.CreateModuleHeading(page, "Announcements", "News from the guild officers. Only officers can post; everyone can read.")

	page.List = Forms.CreateList(page, {
		{ label = "Priority", width = 76 },
		{ label = "Title", width = 190 },
		{ label = "Author", width = 100 },
		{ label = "Posted" },
	}, {
		visibleRows = 13,
		onSelect = function()
			showDetail(page)
			Tab.Refresh(page)
		end,
	})
	page.List:SetEmptyState("empty", "No announcements", "None posted yet, or none has reached this computer.")

	page.Panel = Components.CreatePanel(page, "Announcement")
	page.Detail = createDetail(page, page.Panel)
	page.Editor = createEditor(page, page.Panel)

	ns.Layout.Arrange(page, "announcements", {
		list = page.List,
		details = page.Panel,
	}, Theme.spacing.headingHeight)
end

function Tab.Refresh(page)
	local isOfficer = ns.Permissions.IsOfficer()
	local list = ns.Announcements.List(isOfficer)
	local now = Util.Now()

	local rows = {}
	for _, item in ipairs(list) do
		local expired = ns.Announcements.IsExpired(item, now)
		rows[#rows + 1] = {
			key = item.id,
			cells = {
				priorityText(item.priority),
				expired and Theme.Muted(item.title .. " (expired)") or item.title,
				item.author,
				Util.FormatDate(item.createdAt),
			},
		}
	end
	page.List:SetData(rows)

	local record = selectedRecord(page)
	if not record and list[1] then
		record = list[1]
		page.List:SetSelectedKey(record.id)
	end

	local detail = page.Detail
	if record then
		detail.Empty:Hide()
		detail.Title:SetText(record.title)
		local expires = record.expiresAt > 0 and ("  |  expires " .. Util.FormatDate(record.expiresAt)) or ""
		detail.Meta:SetText(("%s  |  by %s  |  %s%s"):format(priorityText(record.priority), record.author, Util.FormatDateTime(record.createdAt), expires))
		detail.Message:SetText(record.message)
		detail.Title:Show()
		detail.Meta:Show()
		detail.Message:Show()
	else
		detail.Title:Hide()
		detail.Meta:Hide()
		detail.Message:Hide()
		detail.Empty:SetState("empty", "Nothing selected", isOfficer and "Click New to write the first announcement." or "Officers' announcements will appear here.")
		detail.Empty:Show()
	end

	local reason = "Only officers can change announcements."
	detail.New:SetDisabledState(not isOfficer, reason)
	detail.Edit:SetDisabledState(not isOfficer or not record, isOfficer and "Select an announcement first." or reason)
	detail.Delete:SetDisabledState(not isOfficer or not record, isOfficer and "Select an announcement first." or reason)
end

ns.Navigation.RegisterModule("announcements", Tab)
