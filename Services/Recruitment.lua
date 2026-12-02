local _, ns = ...

-- Recruitment helper. HONEST LIMIT: this client needs a real mouse click for every message
-- sent to a public channel (README section 6.1), so the addon never posts by itself. A
-- "session" schedules REMINDERS: when one is due the addon prepares the next template and
-- the officer sends it with one click (or copies the text). Anti-spam rules below apply to
-- every send, whatever the synced configuration says.
local Util = ns.Util
local Collections = ns.Collections
local Permissions = ns.Permissions
local Validation = ns.Validation

local Recruitment = {}
ns.Recruitment = Recruitment

local TICK_SECONDS = 5
local HEARTBEAT_SECONDS = 90
local STALE_SECONDS = 300
local REPEAT_WINDOW_SECONDS = 2 * 3600
local SKIP_DELAY_SECONDS = 5 * 60
local LOGIN_CHECK_DELAY = 45

local runtime = { pending = nil, nextId = nil, blocked = nil, loginHandled = false }
local listeners = {}

function Recruitment.Subscribe(fn)
	listeners[#listeners + 1] = fn
end

local function changed()
	for _, fn in ipairs(listeners) do
		local ok, err = pcall(fn)
		if not ok then
			ns.ReportError("recruitment listener", err)
		end
	end
end

local function localState()
	return ns.db.recruitment.state
end

-- Configuration and templates -----------------------------------------------------------------

function Recruitment.GetConfig()
	local record = Collections.GetRecord("recruitmentConfig", "main")
	if record and not record.deleted then
		return record
	end
	return ns.Defaults.RecruitmentConfig()
end

-- fields: channelName, intervalMinutes, maxPerHour, rotation, autoStartOnLogin
function Recruitment.SaveConfig(fields)
	local current = Recruitment.GetConfig()
	local record, reason = Collections.Put("recruitmentConfig", {
		id = "main",
		channelName = fields.channelName ~= nil and fields.channelName or current.channelName,
		intervalMinutes = fields.intervalMinutes or current.intervalMinutes,
		maxPerHour = fields.maxPerHour or current.maxPerHour,
		rotation = fields.rotation or current.rotation,
		autoStartOnLogin = fields.autoStartOnLogin ~= nil and fields.autoStartOnLogin or current.autoStartOnLogin,
		autoSendAllowed = false,
	})
	runtime.nextId = nil
	changed()
	return record, reason
end

function Recruitment.Templates()
	local list = Collections.List("templates")
	table.sort(list, function(a, b)
		if a.language ~= b.language then
			return a.language < b.language
		end
		if a.name ~= b.name then
			return a.name < b.name
		end
		return a.id < b.id
	end)
	return list
end

function Recruitment.EnabledTemplates()
	local list = {}
	for _, template in ipairs(Recruitment.Templates()) do
		if template.enabled then
			list[#list + 1] = template
		end
	end
	table.sort(list, function(a, b) return a.id < b.id end)
	return list
end

-- fields: id (optional), name, text, language, enabled
function Recruitment.SaveTemplate(fields)
	local existing = fields.id and Collections.GetRecord("templates", fields.id)
	local record, reason = Collections.Put("templates", {
		id = existing and existing.id or Util.NewId("t"),
		name = fields.name,
		text = fields.text,
		language = fields.language or "EN",
		enabled = fields.enabled == true,
	})
	runtime.nextId = nil
	changed()
	return record, reason
end

function Recruitment.RemoveTemplate(id)
	local record, reason = Collections.Delete("templates", id)
	runtime.nextId = nil
	changed()
	return record, reason
end

-- Channels ----------------------------------------------------------------------------------------

-- Channels the character has joined, read from the game: array of { id, name }.
function Recruitment.Channels()
	local list = {}
	if type(GetChannelList) ~= "function" then
		return list
	end
	local ok, values = pcall(function() return { GetChannelList() } end)
	if not ok or type(values) ~= "table" then
		return list
	end
	for i = 1, #values, 3 do
		local id, name, disabled = values[i], values[i + 1], values[i + 2]
		if type(id) == "number" and type(name) == "string" and not ns.IsSecret(name) and not disabled then
			list[#list + 1] = { id = id, name = name }
		end
	end
	return list
end

-- Channel number for a configured channel name, or nil plus the reason.
function Recruitment.ResolveChannel(name)
	if not name or name == "" then
		return nil, "No channel selected."
	end
	local wanted = name:lower()
	for _, channel in ipairs(Recruitment.Channels()) do
		if channel.name:lower() == wanted then
			return channel.id
		end
	end
	return nil, ("You are not in the channel \"%s\"."):format(name)
end

-- Session --------------------------------------------------------------------------------------------

function Recruitment.GetSessionRecord()
	local record = Collections.GetRecord("recruitmentSession", "main")
	if record and not record.deleted then
		return record
	end
	return nil
end

-- state: "active" | "paused" | "inactive"; stale sessions count as inactive so a closed game
-- cannot block everyone else for ever.
function Recruitment.SessionStatus()
	local record = Recruitment.GetSessionRecord()
	local status = {
		state = "inactive",
		owner = "",
		mine = false,
		stale = false,
		nextAt = 0,
		sentCount = 0,
		startedAt = 0,
		heartbeatAt = 0,
	}
	if not record then
		return status
	end
	status.owner, status.nextAt, status.sentCount = record.owner, record.nextAt, record.sentCount
	status.startedAt, status.heartbeatAt = record.startedAt, record.heartbeatAt
	status.mine = record.owner ~= "" and Util.SameCharacter(record.owner, ns.Roster.PlayerName())
	status.state = record.state
	if record.state == "active" and Util.Now() - record.heartbeatAt > STALE_SECONDS then
		status.state, status.stale = "inactive", true
	end
	return status
end

local function writeSession(fields)
	local record, reason = Collections.Put("recruitmentSession", {
		id = "main",
		owner = fields.owner,
		state = fields.state,
		heartbeatAt = fields.heartbeatAt,
		startedAt = fields.startedAt,
		sentCount = fields.sentCount,
		nextAt = fields.nextAt,
	})
	changed()
	return record, reason
end

local function sessionFields(overrides)
	local record = Recruitment.GetSessionRecord()
	local fields = {
		owner = record and record.owner or "",
		state = record and record.state or "inactive",
		heartbeatAt = record and record.heartbeatAt or 0,
		startedAt = record and record.startedAt or 0,
		sentCount = record and record.sentCount or 0,
		nextAt = record and record.nextAt or 0,
	}
	for key, value in pairs(overrides or {}) do
		fields[key] = value
	end
	return fields
end

-- Anti-spam ------------------------------------------------------------------------------------------------

local function effectiveIntervalSeconds()
	local config = Recruitment.GetConfig()
	return math.max(config.intervalMinutes, Validation.MIN_INTERVAL_MINUTES) * 60
end

local function sentInLastHour(now)
	local kept, state = {}, localState()
	for _, at in ipairs(state.sentTimes) do
		if type(at) == "number" and now - at < 3600 then
			kept[#kept + 1] = at
		end
	end
	state.sentTimes = kept
	return #kept
end

function Recruitment.SentInLastHour()
	return sentInLastHour(Util.Now())
end

-- Earliest time the next message may go out under the interval rule.
function Recruitment.EarliestNextSend()
	local state = localState()
	return (state.lastSentAt or 0) + effectiveIntervalSeconds()
end

-- Chooses the template that would be sent next, without advancing anything.
function Recruitment.PeekTemplate()
	local list = Recruitment.EnabledTemplates()
	if #list == 0 then
		return nil
	end
	local state = localState()
	local lastId = state.lastTemplateId
	if runtime.nextId then
		for _, template in ipairs(list) do
			if template.id == runtime.nextId and (#list == 1 or template.id ~= lastId) then
				return template
			end
		end
	end

	local chosen
	if Recruitment.GetConfig().rotation == "random" then
		local candidates = {}
		for _, template in ipairs(list) do
			if #list == 1 or template.id ~= lastId then
				candidates[#candidates + 1] = template
			end
		end
		chosen = candidates[math.random(1, #candidates)]
	else
		local position = 0
		for index, template in ipairs(list) do
			if template.id == lastId then
				position = index
			end
		end
		chosen = list[position % #list + 1]
	end
	runtime.nextId = chosen.id
	return chosen
end

-- Every rule that must hold before a message may be sent. Returns true, or false plus the
-- reason shown to the officer.
function Recruitment.CanSend(text)
	local now = Util.Now()
	if not (IsInGuild and IsInGuild()) then
		return false, "You are not in a guild."
	end
	if not Permissions.IsOfficer() then
		return false, "Only officers can send recruitment messages."
	end
	if not text or text == "" then
		return false, "There is no enabled template to send."
	end
	local status = Recruitment.SessionStatus()
	if status.state ~= "inactive" and not status.mine then
		return false, ("%s is already running a recruitment session."):format(status.owner)
	end
	local config = Recruitment.GetConfig()
	local channelId, reason = Recruitment.ResolveChannel(config.channelName)
	if not channelId then
		return false, reason
	end
	local state = localState()
	local wait = Recruitment.EarliestNextSend() - now
	if wait > 0 then
		return false, ("Wait %s before sending again (minimum interval)."):format(Util.FormatRelative(wait):gsub("^in ", ""))
	end
	local limit = math.min(config.maxPerHour, Validation.MAX_PER_HOUR_CAP)
	if sentInLastHour(now) >= limit then
		return false, ("Hourly limit reached (%d per hour)."):format(limit)
	end
	if text == state.lastText and now - (state.lastSentAt or 0) < REPEAT_WINDOW_SECONDS then
		return false, "The same message is never sent twice in a row. Enable another template."
	end
	return true, nil, channelId
end

-- Sending ---------------------------------------------------------------------------------------------------------

function Recruitment.GetPending()
	return runtime.pending
end

function Recruitment.GetBlockedReason()
	return runtime.blocked
end

-- The text the next click would send: the prepared reminder, or the previewed template.
function Recruitment.NextText()
	if runtime.pending then
		return runtime.pending.text, runtime.pending.templateId
	end
	local template = Recruitment.PeekTemplate()
	if template then
		return template.text, template.id
	end
	return nil
end

-- MUST be called from a button click: the client only lets hardware events post to channels.
function Recruitment.Send()
	local text, templateId = Recruitment.NextText()
	local ok, reason, channelId = Recruitment.CanSend(text)
	if not ok then
		return false, reason
	end
	if not (C_ChatInfo and C_ChatInfo.SendChatMessage) then
		return false, "This client has no C_ChatInfo.SendChatMessage. Use Copy text instead."
	end
	local called, err = pcall(C_ChatInfo.SendChatMessage, text, "CHANNEL", nil, channelId)
	if not called then
		return false, "The game refused the message: " .. ns.SafeText(err)
	end

	local now = Util.Now()
	local state = localState()
	state.sentTimes[#state.sentTimes + 1] = now
	state.lastSentAt, state.lastText, state.lastTemplateId = now, text, templateId
	runtime.pending, runtime.nextId, runtime.blocked = nil, nil, nil

	local status = Recruitment.SessionStatus()
	if status.mine and status.state ~= "inactive" then
		writeSession(sessionFields({
			sentCount = status.sentCount + 1,
			nextAt = now + effectiveIntervalSeconds(),
			heartbeatAt = now,
		}))
	end
	changed()
	return true
end

-- Drops the current reminder; the next one comes after a short delay with another template.
function Recruitment.Skip()
	local status = Recruitment.SessionStatus()
	runtime.pending, runtime.nextId = nil, nil
	if status.mine and status.state == "active" then
		writeSession(sessionFields({ nextAt = Util.Now() + SKIP_DELAY_SECONDS }))
	end
	changed()
end

-- Start / pause / stop ----------------------------------------------------------------------------------------------------

function Recruitment.Start()
	if not (IsInGuild and IsInGuild()) then
		return false, "You are not in a guild."
	end
	if not Permissions.IsOfficer() then
		return false, "Only officers can start recruitment."
	end
	local status = Recruitment.SessionStatus()
	if status.state ~= "inactive" and not status.mine then
		return false, ("%s is already running a recruitment session."):format(status.owner)
	end
	local config = Recruitment.GetConfig()
	if config.channelName == "" then
		return false, "Choose a channel in the settings first."
	end
	if #Recruitment.EnabledTemplates() == 0 then
		return false, "Enable at least one template first."
	end
	local now = Util.Now()
	local record, reason = writeSession({
		owner = ns.Roster.PlayerName(),
		state = "active",
		heartbeatAt = now,
		startedAt = now,
		sentCount = 0,
		nextAt = math.max(now, Recruitment.EarliestNextSend()),
	})
	if not record then
		return false, reason
	end
	return true
end

function Recruitment.Pause()
	local status = Recruitment.SessionStatus()
	if not status.mine or status.state ~= "active" then
		return false, "You are not running an active session."
	end
	runtime.pending = nil
	local record, reason = writeSession(sessionFields({ state = "paused", heartbeatAt = Util.Now() }))
	return record ~= nil, reason
end

function Recruitment.Resume()
	local status = Recruitment.SessionStatus()
	if not status.mine or status.state ~= "paused" then
		return false, "There is no paused session of yours."
	end
	local now = Util.Now()
	local record, reason = writeSession(sessionFields({
		state = "active",
		heartbeatAt = now,
		nextAt = math.max(now, Recruitment.EarliestNextSend()),
	}))
	return record ~= nil, reason
end

function Recruitment.Stop()
	local status = Recruitment.SessionStatus()
	if status.state ~= "inactive" and not status.mine then
		return false, ("%s owns the running session."):format(status.owner)
	end
	if not Permissions.IsOfficer() then
		return false, "Only officers can stop recruitment."
	end
	runtime.pending = nil
	local record, reason = writeSession(sessionFields({ state = "inactive", owner = "", heartbeatAt = Util.Now() }))
	return record ~= nil, reason
end

-- Scheduler -------------------------------------------------------------------------------------------------------------------

-- Runs every few seconds. Only the session owner's client acts; everyone else just shows
-- the synced status.
function Recruitment.Tick()
	if not ns.db then
		return
	end
	local status = Recruitment.SessionStatus()
	if not (status.mine and status.state == "active") then
		if runtime.pending then
			runtime.pending = nil
			changed()
		end
		return
	end
	if not (IsInGuild and IsInGuild()) or not Permissions.IsOfficer() then
		runtime.pending = nil
		return
	end

	local now = Util.Now()
	if now - status.heartbeatAt >= HEARTBEAT_SECONDS then
		writeSession(sessionFields({ heartbeatAt = now }))
	end
	if runtime.pending or now < status.nextAt then
		return
	end

	local template = Recruitment.PeekTemplate()
	local ok, reason = Recruitment.CanSend(template and template.text)
	if not ok then
		if runtime.blocked ~= reason then
			runtime.blocked = reason
			changed()
		end
		return
	end
	runtime.blocked = nil
	runtime.pending = { templateId = template.id, text = template.text, preparedAt = now }
	ns.Print("A recruitment message is ready: click Send in the reminder window or the Recruitment tab (/tia).")
	changed()
end

-- Never auto-starts after a login unless an officer explicitly configured that; a session
-- left running by a previous login is paused instead of silently resuming.
function Recruitment.HandleLogin()
	if runtime.loginHandled or not ns.db then
		return
	end
	runtime.loginHandled = true
	if not (IsInGuild and IsInGuild()) or not Permissions.IsOfficer() then
		return
	end
	local status = Recruitment.SessionStatus()
	local config = Recruitment.GetConfig()
	if status.mine and status.state == "active" then
		Recruitment.Pause()
		ns.Print("Your recruitment session was paused because you logged in again. Resume it in the Recruitment tab.")
	elseif status.state == "inactive" and config.autoStartOnLogin then
		local ok, reason = Recruitment.Start()
		if not ok then
			ns.Warn("Recruitment auto-start skipped: %s", ns.SafeText(reason))
		end
	end
end

function Recruitment.ResetForTests()
	runtime = { pending = nil, nextId = nil, blocked = nil, loginHandled = false }
end

ns.On("PLAYER_LOGIN", function()
	C_Timer.NewTicker(TICK_SECONDS, function()
		ns.SafeCall("recruitment tick", Recruitment.Tick)
	end)
	C_Timer.After(LOGIN_CHECK_DELAY, function()
		ns.SafeCall("recruitment login", Recruitment.HandleLogin)
	end)
end)
