local _, ns = ...

-- Recruitment tab (officers). The addon cannot post to a public channel by itself on this
-- client: every message needs a real click (README section 6.1). A session therefore
-- schedules reminders and the officer sends each message with one click, or copies the text.
local Theme = ns.Theme
local Components = ns.Components
local Forms = ns.Forms
local Util = ns.Util
local Validation = ns.Validation
local colors = Theme.colors

local Tab = {}
ns.RecruitmentTab = Tab

local INTERVALS = { 10, 15, 20, 30, 45, 60, 90, 120, 180, 240 }

local function intervalValues()
	local values = {}
	for _, minutes in ipairs(INTERVALS) do
		if minutes >= Validation.MIN_INTERVAL_MINUTES and minutes <= Validation.MAX_INTERVAL_MINUTES then
			values[#values + 1] = { value = minutes, label = minutes .. " min" }
		end
	end
	return values
end

local function maxValues()
	local values = {}
	for n = 1, Validation.MAX_PER_HOUR_CAP do
		values[#values + 1] = { value = n, label = n .. " / hour" }
	end
	return values
end

local function rotationValues()
	return { { value = "sequential", label = "In order" }, { value = "random", label = "Random" } }
end

local function languageValues()
	local values = {}
	for _, language in ipairs(Validation.LANGUAGES) do
		values[#values + 1] = { value = language, label = language }
	end
	return values
end

local function stateText(status)
	if status.state == "active" then
		return "|cff55cc66Active|r"
	elseif status.state == "paused" then
		return "|cffffb347Paused|r"
	end
	return status.stale and "Inactive (owner went silent)" or "Inactive"
end

-- Session panel ----------------------------------------------------------------------------------

local function createSession(page, parent)
	local panel = Components.CreatePanel(parent, "Session")
	panel:SetPoint("TOPLEFT", 0, 0)
	panel:SetSize(410, 164)

	panel.Rows = {}
	local previous = panel.Divider
	for _, key in ipairs({ "Status", "Owner", "Next reminder", "Sent this session", "Sent last hour" }) do
		local row = Components.CreateKeyValue(panel, key, 120)
		row:SetPoint("TOPLEFT", previous, "BOTTOMLEFT", 0, previous == panel.Divider and -8 or -2)
		row:SetPoint("RIGHT", panel, "RIGHT", -12, 0)
		panel.Rows[key] = row
		previous = row
	end

	panel.Start = Components.CreateButton(panel, "Start", { width = 90 })
	panel.Start:SetPoint("BOTTOMLEFT", 12, 12)
	panel.Pause = Components.CreateButton(panel, "Pause", { width = 90 })
	panel.Pause:SetPoint("LEFT", panel.Start, "RIGHT", 6, 0)
	panel.Resume = Components.CreateButton(panel, "Resume", { width = 90 })
	panel.Resume:SetPoint("LEFT", panel.Pause, "RIGHT", 6, 0)
	panel.Stop = Components.CreateButton(panel, "Stop", { width = 90 })
	panel.Stop:SetPoint("LEFT", panel.Resume, "RIGHT", 6, 0)

	local function run(fn)
		return function()
			local ok, reason = fn()
			page.Message.Feedback:Set(ok and "ok" or "error", ok and "Done." or reason)
			Tab.Refresh(page)
		end
	end
	panel.Start.onClick = run(ns.Recruitment.Start)
	panel.Pause.onClick = run(ns.Recruitment.Pause)
	panel.Resume.onClick = run(ns.Recruitment.Resume)
	panel.Stop.onClick = run(ns.Recruitment.Stop)
	return panel
end

local function refreshSession(panel)
	local status = ns.Recruitment.SessionStatus()
	local config = ns.Recruitment.GetConfig()
	panel.Rows.Status:SetValue(stateText(status))
	panel.Rows.Owner:SetValue(status.owner ~= "" and (status.owner .. (status.mine and " (you)" or "")) or "-")
	if status.state == "active" then
		local wait = status.nextAt - Util.Now()
		panel.Rows["Next reminder"]:SetValue(wait <= 0 and "Due now" or Util.FormatRelative(wait))
	else
		panel.Rows["Next reminder"]:SetValue("-")
	end
	panel.Rows["Sent this session"]:SetValue(tostring(status.sentCount))
	panel.Rows["Sent last hour"]:SetValue(("%d of %d allowed"):format(ns.Recruitment.SentInLastHour(), math.min(config.maxPerHour, Validation.MAX_PER_HOUR_CAP)))

	local foreign = status.state ~= "inactive" and not status.mine
	local other = ("%s is running the session."):format(status.owner)
	panel.Start:SetDisabledState(status.state ~= "inactive", foreign and other or "A session of yours is already running.")
	panel.Pause:SetDisabledState(not (status.mine and status.state == "active"), "Only the owner of an active session can pause it.")
	panel.Resume:SetDisabledState(not (status.mine and status.state == "paused"), "You have no paused session.")
	panel.Stop:SetDisabledState(status.state == "inactive" or foreign, foreign and other or "No session is running.")
end

-- Message panel ----------------------------------------------------------------------------------

local function createMessage(page, parent, anchor)
	local panel = Components.CreatePanel(parent, "Next message")
	panel:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -8)
	panel:SetPoint("BOTTOMRIGHT", parent, "BOTTOMLEFT", 410, 0)

	panel.Which = Theme.CreateText(panel, "GameFontHighlightSmall", colors.gold)
	panel.Which:SetPoint("TOPLEFT", panel.Divider, "BOTTOMLEFT", 0, -8)
	panel.Which:SetPoint("RIGHT", panel, "RIGHT", -12, 0)
	panel.Which:SetJustifyH("LEFT")

	panel.Text = Theme.CreateText(panel, "GameFontHighlight", colors.text)
	panel.Text:SetPoint("TOPLEFT", panel.Which, "BOTTOMLEFT", 0, -6)
	panel.Text:SetPoint("RIGHT", panel, "RIGHT", -12, 0)
	panel.Text:SetJustifyH("LEFT")
	panel.Text:SetJustifyV("TOP")
	panel.Text:SetHeight(64)

	local copyLabel = Forms.CreateLabel(panel, "Or copy the text (click the box, Ctrl+C) and paste it yourself:")
	copyLabel:SetPoint("TOPLEFT", panel.Text, "BOTTOMLEFT", 0, -6)
	panel.Copy = Forms.CreateEditBox(panel, { width = 380, readOnly = true, selectOnFocus = true })
	panel.Copy:SetPoint("TOPLEFT", copyLabel, "BOTTOMLEFT", 0, -2)

	panel.Send = Components.CreateButton(panel, "Send to channel", {
		width = 130,
		tooltip = "Send to channel",
		tooltipLines = "Sends the message above once. The game gives no confirmation, so check the channel.",
	})
	panel.Send:SetPoint("TOPLEFT", panel.Copy, "BOTTOMLEFT", 0, -10)
	panel.Send.onClick = function()
		local ok, reason = ns.Recruitment.Send()
		panel.Feedback:Set(ok and "ok" or "error", ok and "Sent to the game. Check the channel to confirm." or reason)
		Tab.Refresh(page)
	end
	panel.Skip = Components.CreateButton(panel, "Skip", { width = 70, tooltip = "Skip this message", tooltipLines = "Prepares another template and waits five minutes." })
	panel.Skip:SetPoint("LEFT", panel.Send, "RIGHT", 6, 0)
	panel.Skip.onClick = function()
		ns.Recruitment.Skip()
		Tab.Refresh(page)
	end
	panel.Feedback = Forms.CreateFeedback(panel)
	panel.Feedback:SetPoint("LEFT", panel.Skip, "RIGHT", 8, 0)
	panel.Feedback:SetPoint("RIGHT", panel, "RIGHT", -10, 0)

	panel.Blocked = Theme.CreateText(panel, "GameFontHighlightSmall", colors.warning)
	panel.Blocked:SetPoint("TOPLEFT", panel.Send, "BOTTOMLEFT", 0, -6)
	panel.Blocked:SetPoint("RIGHT", panel, "RIGHT", -12, 0)
	panel.Blocked:SetJustifyH("LEFT")
	return panel
end

local function refreshMessage(panel)
	local text, templateId = ns.Recruitment.NextText()
	local pending = ns.Recruitment.GetPending()
	if text then
		local template = ns.Collections.GetRecord("templates", templateId)
		panel.Which:SetText((pending and "READY TO SEND  -  " or "Preview  -  ") .. (template and (template.name .. " (" .. template.language .. ")") or ""))
		panel.Text:SetText(text)
		if panel.Copy.fixedText ~= text then
			panel.Copy:SetValue(text)
		end
	else
		panel.Which:SetText("No enabled template")
		panel.Text:SetText(Theme.Muted("Enable at least one template on the right."))
		panel.Copy:SetValue("")
	end
	local ok, reason = ns.Recruitment.CanSend(text)
	panel.Send:SetDisabledState(not ok, reason)
	local blocked = ns.Recruitment.GetBlockedReason()
	panel.Blocked:SetText(not ok and reason or blocked or "")
end

-- Settings panel -----------------------------------------------------------------------------------

local function loadSettings(page)
	local panel = page.Settings
	local config = ns.Recruitment.GetConfig()
	panel.loadedAt = config.updatedAt
	panel.Interval:SetValue(config.intervalMinutes)
	panel.Max:SetValue(config.maxPerHour)
	panel.Rotation:SetValue(config.rotation)
	panel.AutoStart:SetChecked(config.autoStartOnLogin)
	panel.channelName = config.channelName
end

local function channelValues(selected)
	local values = {}
	local found = false
	for _, channel in ipairs(ns.Recruitment.Channels()) do
		values[#values + 1] = { value = channel.name, label = channel.name }
		if channel.name == selected then
			found = true
		end
	end
	if selected and selected ~= "" and not found then
		table.insert(values, 1, { value = selected, label = selected .. " (not joined)" })
	end
	if #values == 0 then
		values[1] = { value = "", label = "(join a channel first)" }
	end
	return values
end

local function createSettings(page, parent)
	local panel = Components.CreatePanel(parent, "Settings (shared with all officers)")
	panel:SetPoint("TOPLEFT", parent, "TOPLEFT", 418, 0)
	panel:SetPoint("RIGHT", parent, "RIGHT", 0, 0)
	panel:SetHeight(142)

	panel.Channel = Forms.CreateCycle(panel, {
		width = 396,
		prefix = "Channel: ",
		values = channelValues(""),
		tooltip = "Channel",
		tooltipLines = "Channels you have joined, read from the game. Click to cycle.",
		onChange = function(value)
			panel.channelName = value
		end,
	})
	panel.Channel:SetPoint("TOPLEFT", panel.Divider, "BOTTOMLEFT", 0, -8)

	panel.Interval = Forms.CreateCycle(panel, { width = 126, prefix = "Every ", values = intervalValues() })
	panel.Interval:SetPoint("TOPLEFT", panel.Channel, "BOTTOMLEFT", 0, -6)
	panel.Max = Forms.CreateCycle(panel, { width = 126, prefix = "Max ", values = maxValues() })
	panel.Max:SetPoint("LEFT", panel.Interval, "RIGHT", 6, 0)
	panel.Rotation = Forms.CreateCycle(panel, { width = 126, prefix = "Order: ", values = rotationValues() })
	panel.Rotation:SetPoint("LEFT", panel.Max, "RIGHT", 6, 0)

	panel.AutoStart = Forms.CreateToggle(panel, "Start a session when an officer logs in", {
		tooltip = "Off by default",
		tooltipLines = "Only prepares reminders; nothing is ever sent without a click.",
	})
	panel.AutoStart:SetPoint("TOPLEFT", panel.Interval, "BOTTOMLEFT", 0, -8)

	panel.Save = Components.CreateButton(panel, "Save settings", { width = 110 })
	panel.Save:SetPoint("TOPLEFT", panel.AutoStart, "BOTTOMLEFT", 0, -6)
	panel.Feedback = Forms.CreateFeedback(panel)
	panel.Feedback:SetPoint("LEFT", panel.Save, "RIGHT", 8, 0)
	panel.Feedback:SetPoint("RIGHT", panel, "RIGHT", -10, 0)
	panel.Save.onClick = function()
		local _, reason = ns.Recruitment.SaveConfig({
			channelName = panel.channelName or "",
			intervalMinutes = panel.Interval:GetValue(),
			maxPerHour = panel.Max:GetValue(),
			rotation = panel.Rotation:GetValue(),
			autoStartOnLogin = panel.AutoStart:GetChecked(),
		})
		panel.Feedback:Set(reason and "error" or "ok", reason or "Saved and shared.")
		loadSettings(page)
		Tab.Refresh(page)
	end
	return panel
end

-- Templates panel -------------------------------------------------------------------------------------

local function loadTemplate(page, template)
	local panel = page.Templates
	panel.templateId = template and template.id or nil
	panel.Name:SetValue(template and template.name or "")
	panel.Text:SetValue(template and template.text or "")
	panel.Language:SetValue(template and template.language or "EN")
	panel.Enabled:SetChecked(template == nil or template.enabled)
	panel.Delete:SetDisabledState(template == nil, "Select a template first.")
end

local function createTemplates(page, parent, anchor)
	local panel = Components.CreatePanel(parent, "Templates")
	panel:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -8)
	panel:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", 0, 0)

	panel.List = Forms.CreateList(panel, {
		{ label = "Name", width = 220 },
		{ label = "Lang", width = 44 },
		{ label = "Use" },
	}, {
		rowHeight = 18,
		visibleRows = 3,
		onSelect = function(key)
			loadTemplate(page, ns.Collections.GetRecord("templates", key))
		end,
	})
	panel.List:SetPoint("TOPLEFT", panel.Divider, "BOTTOMLEFT", 0, -4)
	panel.List:SetPoint("RIGHT", panel, "RIGHT", -12, 0)

	local nameLabel = Forms.CreateLabel(panel, "Name")
	nameLabel:SetPoint("TOPLEFT", panel.List, "BOTTOMLEFT", 0, -4)
	panel.Name = Forms.CreateEditBox(panel, { width = 190, maxLetters = Validation.LIMITS.name })
	panel.Name:SetPoint("TOPLEFT", nameLabel, "BOTTOMLEFT", 0, -2)
	panel.Language = Forms.CreateCycle(panel, { width = 90, prefix = "Lang: ", values = languageValues() })
	panel.Language:SetPoint("LEFT", panel.Name, "RIGHT", 8, 0)
	panel.Enabled = Forms.CreateToggle(panel, "Enabled")
	panel.Enabled:SetPoint("LEFT", panel.Language, "RIGHT", 10, 0)

	local textLabel = Forms.CreateLabel(panel, "Message text (max 240 characters)")
	textLabel:SetPoint("TOPLEFT", panel.Name, "BOTTOMLEFT", 0, -4)
	panel.Text = Forms.CreateEditBox(panel, { width = 396, height = 40, multiline = true, maxLetters = Validation.LIMITS.template })
	panel.Text:SetPoint("TOPLEFT", textLabel, "BOTTOMLEFT", 0, -2)

	panel.New = Components.CreateButton(panel, "New", { width = 60 })
	panel.New:SetPoint("TOPLEFT", panel.Text, "BOTTOMLEFT", 0, -6)
	panel.New.onClick = function()
		panel.List:SetSelectedKey(nil)
		loadTemplate(page, nil)
	end
	panel.Save = Components.CreateButton(panel, "Save", { width = 70 })
	panel.Save:SetPoint("LEFT", panel.New, "RIGHT", 4, 0)
	panel.Save.onClick = function()
		local record, reason = ns.Recruitment.SaveTemplate({
			id = panel.templateId,
			name = panel.Name:GetValue(),
			text = panel.Text:GetValue(),
			language = panel.Language:GetValue(),
			enabled = panel.Enabled:GetChecked(),
		})
		if record then
			panel.templateId = record.id
			panel.List:SetSelectedKey(record.id)
		end
		panel.Feedback:Set(record and "ok" or "error", record and "Saved and shared." or reason)
		Tab.Refresh(page)
	end
	panel.Delete = Forms.CreateConfirmButton(panel, "Delete", {
		width = 70,
		confirmLabel = "Sure?",
		onConfirm = function()
			if panel.templateId then
				local _, reason = ns.Recruitment.RemoveTemplate(panel.templateId)
				panel.Feedback:Set(reason and "error" or "ok", reason or "Deleted.")
				panel.List:SetSelectedKey(nil)
				loadTemplate(page, nil)
				Tab.Refresh(page)
			end
		end,
	})
	panel.Delete:SetPoint("LEFT", panel.Save, "RIGHT", 4, 0)
	panel.Feedback = Forms.CreateFeedback(panel)
	panel.Feedback:SetPoint("LEFT", panel.Delete, "RIGHT", 8, 0)
	panel.Feedback:SetPoint("RIGHT", panel, "RIGHT", -10, 0)
	return panel
end

-- Module ---------------------------------------------------------------------------------------------------

function Tab.Create(page)
	local heading = Components.CreateModuleHeading(page, "Recruitment", "Officers prepare recruitment messages. Every message is sent by a click - the addon never posts on its own.")
	page.Gate = Components.CreateOfficerGate(page, heading.Divider, "Recruitment is run by guild officers. Members do not need to do anything here.")
	local officer = page.Gate.Officer

	page.Session = createSession(page, officer)
	page.Message = createMessage(page, officer, page.Session)
	page.Settings = createSettings(page, officer)
	page.Templates = createTemplates(page, officer, page.Settings)
	loadSettings(page)
	loadTemplate(page, nil)
end

function Tab.Refresh(page)
	if not page.Gate:Update() then
		return
	end
	refreshSession(page.Session)
	refreshMessage(page.Message)

	local config = ns.Recruitment.GetConfig()
	if page.Settings.loadedAt ~= config.updatedAt then
		loadSettings(page)
	end
	page.Settings.Channel:SetValues(channelValues(page.Settings.channelName or config.channelName), false)
	page.Settings.Channel:SetValue(page.Settings.channelName or config.channelName)

	local rows = {}
	for _, template in ipairs(ns.Recruitment.Templates()) do
		rows[#rows + 1] = {
			key = template.id,
			cells = { template.name, template.language, template.enabled and "|cff55cc66On|r" or Theme.Muted("Off") },
		}
	end
	page.Templates.List:SetData(rows)
	page.Templates.List:SetEmptyState("empty", "No templates", "Create one below.")
end

-- Once per second: only the clock-driven parts.
function Tab.Tick(page)
	if page.Gate.state == "officer" then
		refreshSession(page.Session)
		refreshMessage(page.Message)
	end
end

ns.Navigation.RegisterModule("recruitment", Tab)
