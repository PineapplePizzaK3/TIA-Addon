local _, ns = ...

-- Settings tab: choices that only affect this computer. Today it holds the enemy target
-- alert (Services/TargetAlert.lua). Nothing here is shared with the guild.
local Theme = ns.Theme
local Components = ns.Components
local Forms = ns.Forms
local colors = Theme.colors

local Tab = {}
ns.SettingsTab = Tab

local COOLDOWN_CHOICES = { 3, 5, 10, 15, 30, 60 }
local DURATION_CHOICES = { 2, 3, 4, 6, 8, 10 }

local function listValues(list)
	local values = {}
	for _, item in ipairs(list) do
		values[#values + 1] = { value = item.key, label = item.label }
	end
	return values
end

-- Seconds choices; a saved value that is not in the list is added so it is never lost.
local function secondsValues(choices, current)
	local values = {}
	local found = false
	for _, seconds in ipairs(choices) do
		if seconds == current then
			found = true
		end
	end
	local list = { unpack(choices) }
	if not found then
		list[#list + 1] = current
		table.sort(list)
	end
	for _, seconds in ipairs(list) do
		values[#values + 1] = { value = seconds, label = seconds .. " s" }
	end
	return values
end

local function save(panel, name, value)
	local ok, reason = ns.TargetAlert.Set(name, value)
	if ok then
		panel.Feedback:Set("ok", "Saved.")
	else
		panel.Feedback:Set("error", reason)
	end
end

local function createAlert(page, parent)
	local panel = Components.CreatePanel(parent, "Enemy target alert")

	panel.Info = Theme.CreateText(panel, Theme.fonts.small, colors.textMuted)
	panel.Info:SetPoint("TOPLEFT", panel.Divider, "BOTTOMLEFT", 0, -6)
	panel.Info:SetPoint("RIGHT", panel, "RIGHT", -12, 0)
	panel.Info:SetJustifyH("LEFT")
	panel.Info:SetJustifyV("TOP")
	panel.Info:SetHeight(48)
	panel.Info:SetText("Shows a message and plays a sound when an enemy player starts targeting you. Only hostile players are reported; nothing is sent to chat or to other players.")

	panel.Enabled = Forms.CreateToggle(panel, "Alert when an enemy player targets me", {
		tooltip = "Enemy target alert",
		tooltipLines = "Same as /tia alert on and /tia alert off.",
		onChange = function(checked)
			save(panel, "enabled", checked)
			Tab.Refresh(page)
		end,
	})
	panel.Enabled:SetPoint("TOPLEFT", panel.Info, "BOTTOMLEFT", 0, -8)

	panel.Sound = Forms.CreateToggle(panel, "Play a warning sound", {
		onChange = function(checked)
			save(panel, "sound", checked)
			Tab.Refresh(page)
		end,
	})
	panel.Sound:SetPoint("TOPLEFT", panel.Enabled, "BOTTOMLEFT", 0, -8)

	panel.SoundKey = Forms.CreateCycle(panel, {
		width = 190,
		prefix = "Sound: ",
		values = listValues(ns.TargetAlert.SOUNDS),
		tooltipLines = "Click to change the sound. It plays once when you change it.",
		onChange = function(value)
			save(panel, "soundKey", value)
			ns.TargetAlert.PlaySound()
		end,
	})
	panel.SoundKey:SetPoint("TOPLEFT", panel.Sound, "BOTTOMLEFT", 0, -8)

	panel.Channel = Forms.CreateCycle(panel, {
		width = 190,
		prefix = "Volume: ",
		values = listValues(ns.TargetAlert.CHANNELS),
		tooltipLines = "Which game volume slider controls the alert sound.",
		onChange = function(value)
			save(panel, "channel", value)
		end,
	})
	panel.Channel:SetPoint("LEFT", panel.SoundKey, "RIGHT", 8, 0)

	panel.Cooldown = Forms.CreateCycle(panel, {
		width = 190,
		prefix = "Same player again after: ",
		values = secondsValues(COOLDOWN_CHOICES, ns.TargetAlert.Get().cooldownSeconds),
		tooltipLines = "A player who keeps targeting you is announced once per this time. A different player is announced at once.",
		onChange = function(value)
			save(panel, "cooldownSeconds", value)
		end,
	})
	panel.Cooldown:SetPoint("TOPLEFT", panel.SoundKey, "BOTTOMLEFT", 0, -8)

	panel.Duration = Forms.CreateCycle(panel, {
		width = 190,
		prefix = "Message stays: ",
		values = secondsValues(DURATION_CHOICES, ns.TargetAlert.Get().durationSeconds),
		tooltipLines = "How long the message stays on screen, fading included.",
		onChange = function(value)
			save(panel, "durationSeconds", value)
		end,
	})
	panel.Duration:SetPoint("LEFT", panel.Cooldown, "RIGHT", 8, 0)

	panel.Zone = Forms.CreateCycle(panel, {
		width = 388,
		prefix = "Stay quiet in: ",
		values = listValues(ns.TargetAlert.ZONE_FILTERS),
		tooltipLines = "Areas where the alert is switched off. Needs the game to report the area type (unverified, see README).",
		onChange = function(value)
			save(panel, "zoneFilter", value)
		end,
	})
	panel.Zone:SetPoint("TOPLEFT", panel.Cooldown, "BOTTOMLEFT", 0, -8)

	panel.Test = Components.CreateButton(panel, "Test alert", {
		width = 110,
		tooltip = "Test alert",
		tooltipLines = "Shows a sample message and plays the sound (same as /tia alert test).",
		onClick = function()
			local _, played = ns.TargetAlert.Test()
			panel.Feedback:Set(played and "ok" or "muted", played and "Sample alert shown." or "Sample alert shown (no sound played).")
		end,
	})
	panel.Test:SetPoint("TOPLEFT", panel.Zone, "BOTTOMLEFT", 0, -12)

	panel.Feedback = Forms.CreateFeedback(panel)
	panel.Feedback:SetPoint("LEFT", panel.Test, "RIGHT", 10, 0)
	panel.Feedback:SetPoint("RIGHT", panel, "RIGHT", -12, 0)

	panel.Status = Theme.CreateText(panel, Theme.fonts.small, colors.textMuted)
	panel.Status:SetPoint("TOPLEFT", panel.Test, "BOTTOMLEFT", 0, -12)
	panel.Status:SetPoint("RIGHT", panel, "RIGHT", -12, 0)
	panel.Status:SetJustifyH("LEFT")
	panel.Status:SetJustifyV("TOP")
	panel.Status:SetHeight(48)
	return panel
end

local function refreshAlert(panel)
	local settings = ns.TargetAlert.Get()
	panel.Enabled:SetChecked(settings.enabled)
	panel.Sound:SetChecked(settings.sound)
	panel.SoundKey:SetValue(settings.soundKey)
	panel.Channel:SetValue(settings.channel)
	panel.Cooldown:SetValues(secondsValues(COOLDOWN_CHOICES, settings.cooldownSeconds), false)
	panel.Cooldown:SetValue(settings.cooldownSeconds)
	panel.Duration:SetValues(secondsValues(DURATION_CHOICES, settings.durationSeconds), false)
	panel.Duration:SetValue(settings.durationSeconds)
	panel.Zone:SetValue(settings.zoneFilter)
	panel.Status:SetText(ns.TargetAlert.StatusLine())
end

function Tab.Create(page)
	Components.CreateModuleHeading(page, "Settings", "Choices that only affect this computer.")
	page.Alert = createAlert(page, page)
	ns.Layout.Arrange(page, "settings", { alert = page.Alert }, Theme.spacing.headingHeight)
end

function Tab.Refresh(page)
	refreshAlert(page.Alert)
end

ns.Navigation.RegisterModule("settings", Tab)
