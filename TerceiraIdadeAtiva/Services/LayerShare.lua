local _, ns = ...

-- Shares layer readings between guild members who run the addon, over its own addon-message
-- prefix on the GUILD channel (separate from guild data sync, Communication/Sync.lua).
--
--   L1|S|<layer>|<instanceID>|<mapID>|<zone>|<readAt>|<level>|<class>|<flags>   my state
--   L1|Q                                                                       "send yours"
--
-- <layer> is the raw zone ID from LayerDetect, "?" (unknown) or "I" (in an instance).
-- <flags> contains "a" when the member accepts layer requests. One message, never chunked.
-- Nothing here is authenticated: the sender must be in the LOCAL guild roster, and class and
-- level shown come from the roster when it has them. A member can still send a wrong layer.
local Util = ns.Util
local Roster = ns.Roster
local LayerDetect = ns.LayerDetect

local LayerShare = {}
ns.LayerShare = LayerShare

LayerShare.PREFIX = "TIALYR"
LayerShare.TAG = "L1"
-- Seconds. Outgoing: at most one state message per SEND_GAP, answers to queries coalesce into it.
LayerShare.SEND_GAP = 15
LayerShare.HEARTBEAT = 10 * 60
LayerShare.QUERY_COOLDOWN = 60
-- Incoming: one message per sender per SENDER_GAP, the rest are dropped.
LayerShare.SENDER_GAP = 3
-- A peer not heard from for PEER_EXPIRY is forgotten; a reading older than STALE_AFTER is shown as old.
LayerShare.PEER_EXPIRY = 30 * 60
LayerShare.STALE_AFTER = 10 * 60
LayerShare.MAX_READ_AGE = 2 * 60 * 60
LayerShare.MAX_CLOCK_SKEW = 5 * 60
LayerShare.MAX_PEERS = 300
LayerShare.WHISPER_MAX = 120

LayerShare.DEFAULT_WHISPER = "Oi! Pode me convidar pro grupo? Quero trocar de layer, saio logo em seguida. Obrigado!"

local CLASSES = {
	WARRIOR = true, PALADIN = true, HUNTER = true, ROGUE = true, PRIEST = true, SHAMAN = true,
	MAGE = true, WARLOCK = true, DRUID = true, DEATHKNIGHT = true, MONK = true, DEMONHUNTER = true, EVOKER = true,
}

local peers = {}
local lastSentAt
local sendQueued = false
local lastQueryAt
local lastHeard = {}
local lastSentState
local started = false
local sendFunction
local sendWithdrawn
local listeners = {}
local stats = { sent = 0, received = 0, rejected = 0, rateLimited = 0, queries = 0 }
LayerShare.stats = stats
LayerShare.rejections = {}

local function reject(sender, reason)
	stats.rejected = stats.rejected + 1
	local list = LayerShare.rejections
	list[#list + 1] = ("%s: %s"):format(ns.SafeText(sender), reason)
	if #list > 10 then
		table.remove(list, 1)
	end
	ns.Debug("Layer message from %s rejected: %s", ns.SafeText(sender), reason)
end

local function after(seconds, fn)
	C_Timer.After(seconds, function()
		local ok, err = pcall(fn)
		if not ok then
			ns.ReportError("layer share", err)
		end
	end)
end

function LayerShare.Subscribe(fn)
	listeners[#listeners + 1] = fn
end

local function notify()
	for _, fn in ipairs(listeners) do
		local ok, err = pcall(fn)
		if not ok then
			ns.ReportError("layer listener", err)
		end
	end
end

-- Settings (ns.db.settings.layer, this computer only) ------------------------------------------

local DEFAULTS = { share = true, acceptRequests = false, showAllZones = false }

function LayerShare.Settings()
	local settings = ns.db and ns.db.settings
	if type(settings) ~= "table" then
		local copy = Util.Copy(DEFAULTS)
		copy.whisperText = LayerShare.DEFAULT_WHISPER
		return copy
	end
	if type(settings.layer) ~= "table" then
		settings.layer = {}
	end
	local layer = settings.layer
	for key, value in pairs(DEFAULTS) do
		if type(layer[key]) ~= "boolean" then
			layer[key] = value
		end
	end
	if type(layer.whisperText) ~= "string" or Util.CleanText(layer.whisperText, LayerShare.WHISPER_MAX) == "" then
		layer.whisperText = LayerShare.DEFAULT_WHISPER
	end
	return layer
end

-- Returns true, or false plus a reason.
function LayerShare.Set(key, value)
	local settings = LayerShare.Settings()
	if key == "whisperText" then
		local text = type(value) == "string" and Util.CleanText(value, LayerShare.WHISPER_MAX) or ""
		if text == "" then
			return false, "A mensagem n\195\163o pode ficar vazia."
		end
		settings.whisperText = text
	elseif DEFAULTS[key] ~= nil then
		if type(value) ~= "boolean" then
			return false, "Valor inv\195\161lido."
		end
		local changed = settings[key] ~= value
		settings[key] = value
		if changed and key == "share" and not value then
			sendWithdrawn()
		elseif changed and (key == "share" or key == "acceptRequests") then
			LayerShare.QueueSend()
		end
	else
		return false, "Op\195\167\195\163o desconhecida."
	end
	notify()
	return true
end

-- Wire format -------------------------------------------------------------------------------------

local function cleanZone(text)
	text = type(text) == "string" and text:gsub("[|\r\n]", " ") or ""
	return Util.Truncate(strtrim(text), 40)
end

-- My state as a table (also what the UI shows for "me").
function LayerShare.MyState()
	local state, reading = LayerDetect.Get()
	local zone = LayerDetect.CurrentZone()
	local level = UnitLevel and UnitLevel("player")
	local _, classFile = UnitClass("player")
	local mine = {
		state = state,
		layerId = reading and reading.layerId or nil,
		instanceId = reading and reading.instanceId or 0,
		mapId = reading and reading.mapId or zone.mapId,
		zone = reading and reading.zoneName or zone.name,
		readAt = reading and reading.at or 0,
		level = type(level) == "number" and not ns.IsSecret(level) and level or 0,
		classFile = type(classFile) == "string" and not ns.IsSecret(classFile) and classFile or "",
		accepts = LayerShare.Settings().acceptRequests == true,
	}
	return mine
end

function LayerShare.EncodeState(mine)
	local layer = mine.layerId or (mine.state == "instance" and "I" or "?")
	return ("%s|S|%s|%d|%d|%s|%d|%d|%s|%s"):format(
		LayerShare.TAG,
		layer,
		tonumber(mine.instanceId) or 0,
		tonumber(mine.mapId) or 0,
		cleanZone(mine.zone),
		tonumber(mine.readAt) or 0,
		tonumber(mine.level) or 0,
		mine.classFile ~= "" and mine.classFile or "?",
		mine.accepts and "a" or "-"
	)
end

-- Parses a received message. Returns { kind = "Q" } or { kind = "S", ... }, or nil plus a reason.
function LayerShare.Decode(text)
	if type(text) ~= "string" or #text > 255 then
		return nil, "bad size"
	end
	if text == LayerShare.TAG .. "|Q" then
		return { kind = "Q" }
	end
	local layer, instanceId, mapId, zone, readAt, level, classFile, flags =
		text:match("^L1|S|([^|]*)|(%d+)|(%d+)|([^|]*)|(%d+)|(%d+)|([^|]*)|([^|]*)$")
	if not layer then
		return nil, "malformed"
	end
	if not (layer == "?" or layer == "I" or (layer:match("^%d+$") and #layer <= 10 and tonumber(layer) > 0)) then
		return nil, "bad layer"
	end
	if #instanceId > 6 or #mapId > 7 or #readAt > 12 or #level > 3 then
		return nil, "bad number"
	end
	level = tonumber(level)
	if level > 100 then
		return nil, "bad level"
	end
	if classFile ~= "?" and not CLASSES[classFile] then
		return nil, "bad class"
	end
	if #zone > 40 or not flags:match("^[%a%-]?$") then
		return nil, "bad field"
	end
	return {
		kind = "S",
		layerId = (layer ~= "?" and layer ~= "I") and layer or nil,
		state = layer == "I" and "instance" or (layer == "?" and "unknown" or "known"),
		instanceId = tonumber(instanceId),
		mapId = tonumber(mapId),
		zone = zone,
		readAt = tonumber(readAt),
		level = level,
		classFile = classFile ~= "?" and classFile or nil,
		accepts = flags == "a",
	}
end

-- Sending -------------------------------------------------------------------------------------------

function LayerShare.SetSendFunction(fn)
	sendFunction = fn
end

local function isRestricted()
	return ns.Sync and ns.Sync.IsRestricted and ns.Sync.IsRestricted() or false
end

local function defaultSend(text)
	if not (C_ChatInfo and C_ChatInfo.SendAddonMessage) then
		return false
	end
	local ok, result = pcall(C_ChatInfo.SendAddonMessage, LayerShare.PREFIX, text, "GUILD")
	return ok and (result == nil or result == true or result == 0)
end

local function send(text)
	if not (IsInGuild and IsInGuild()) or isRestricted() then
		return false
	end
	local ok = (sendFunction or defaultSend)(text)
	if ok then
		stats.sent = stats.sent + 1
	end
	return ok
end

local function canShare()
	return LayerShare.Settings().share == true and IsInGuild and IsInGuild()
end

local function sendStateNow()
	sendQueued = false
	if not canShare() then
		return
	end
	local mine = LayerShare.MyState()
	local text = LayerShare.EncodeState(mine)
	if send(text) then
		lastSentAt = GetTime()
		lastSentState = text
	end
end

-- Sends my state soon, at most once per SEND_GAP; several calls in between send once.
function LayerShare.QueueSend()
	if sendQueued or not canShare() then
		return
	end
	sendQueued = true
	local wait = 1
	if lastSentAt then
		wait = math.max(wait, LayerShare.SEND_GAP - (GetTime() - lastSentAt))
	end
	after(wait, sendStateNow)
end

-- Asks every member with the addon to send their state. Returns true or false plus a reason.
function LayerShare.Query()
	if not (IsInGuild and IsInGuild()) then
		return false, "Voc\195\170 n\195\163o est\195\161 em uma guilda."
	end
	local now = GetTime()
	if lastQueryAt and now - lastQueryAt < LayerShare.QUERY_COOLDOWN then
		return false, ("Aguarde %d s para pedir de novo."):format(math.ceil(LayerShare.QUERY_COOLDOWN - (now - lastQueryAt)))
	end
	if isRestricted() then
		return false, "O jogo est\195\161 bloqueando mensagens de addon agora (combate de chefe ou PvP)."
	end
	if not send(LayerShare.TAG .. "|Q") then
		return false, "O jogo recusou a mensagem; tente de novo em instantes."
	end
	lastQueryAt = now
	-- Receivers drop a second message from the same sender within SENDER_GAP.
	after(LayerShare.SENDER_GAP + 1, LayerShare.QueueSend)
	return true
end

-- Tells the others once that my layer is no longer shared, so they stop showing the old one.
function sendWithdrawn()
	if not (IsInGuild and IsInGuild()) then
		return
	end
	local mine = LayerShare.MyState()
	mine.state, mine.layerId, mine.readAt, mine.accepts = "unknown", nil, 0, false
	if send(LayerShare.EncodeState(mine)) then
		lastSentAt = GetTime()
	end
end

-- Receiving -----------------------------------------------------------------------------------------

local function peerCount()
	local count = 0
	for _ in pairs(peers) do
		count = count + 1
	end
	return count
end

function LayerShare.HandleAddonMessage(prefix, text, channel, sender)
	if prefix ~= LayerShare.PREFIX or channel ~= "GUILD" then
		return
	end
	if type(text) ~= "string" or ns.IsSecret(text) or type(sender) ~= "string" or ns.IsSecret(sender) or sender == "" then
		return
	end
	if Util.SameCharacter(sender, Roster.PlayerName()) then
		return
	end
	local key = Util.NormalizeName(sender)
	local now = GetTime()
	if lastHeard[key] and now - lastHeard[key] < LayerShare.SENDER_GAP then
		stats.rateLimited = stats.rateLimited + 1
		return
	end
	lastHeard[key] = now

	local entry = Roster.Find(sender)
	if not entry then
		reject(sender, Roster.IsReady() and "not in the guild roster" or "roster not loaded yet")
		return
	end
	local message, reason = LayerShare.Decode(text)
	if not message then
		reject(sender, reason)
		return
	end
	stats.received = stats.received + 1
	if message.kind == "Q" then
		stats.queries = stats.queries + 1
		LayerShare.QueueSend()
		return
	end

	if message.classFile and entry.classFile and message.classFile ~= entry.classFile then
		reject(sender, "class does not match the roster")
		return
	end
	local epoch = Util.Now()
	if message.readAt > epoch + LayerShare.MAX_CLOCK_SKEW then
		reject(sender, "reading time in the future")
		return
	end
	if message.state == "known" and epoch - message.readAt > LayerShare.MAX_READ_AGE then
		message.state, message.layerId = "unknown", nil
	end

	local rosterKey = Util.NormalizeName(entry.name)
	if not peers[rosterKey] and peerCount() >= LayerShare.MAX_PEERS then
		reject(sender, "too many members tracked")
		return
	end
	peers[rosterKey] = {
		name = entry.name,
		state = message.state,
		layerId = message.layerId,
		instanceId = message.instanceId,
		mapId = message.mapId,
		zone = message.zone,
		readAt = message.readAt,
		receivedAt = epoch,
		level = entry.level and entry.level > 0 and entry.level or message.level,
		levelSource = (entry.level and entry.level > 0) and "roster" or "message",
		classFile = entry.classFile or message.classFile,
		className = entry.className,
		accepts = message.accepts,
	}
	notify()
end

-- Peers and comparison ------------------------------------------------------------------------------

local function sameZone(a, b)
	if (a.mapId or 0) > 0 and (b.mapId or 0) > 0 then
		return a.mapId == b.mapId
	end
	return a.zone ~= "" and b.zone ~= "" and a.zone:lower() == b.zone:lower()
end
LayerShare.SameZone = sameZone

-- relation: "same" | "different" | "unknown" (either side has no reading) | "otherzone" | "instance"
function LayerShare.Compare(peer, mine)
	if peer.state == "instance" then
		return "instance"
	end
	if not sameZone(peer, mine) then
		return "otherzone"
	end
	if not peer.layerId or not mine.layerId then
		return "unknown"
	end
	return peer.layerId == mine.layerId and "same" or "different"
end

local function prune()
	local epoch = Util.Now()
	for key, peer in pairs(peers) do
		if epoch - peer.receivedAt > LayerShare.PEER_EXPIRY then
			peers[key] = nil
		end
	end
end

-- Peers to show, each with `relation`, `online` (from the roster) and `age` (seconds since the
-- reading). options.allZones: include other zones. Sorted: same zone first, then by layer, name.
function LayerShare.List(options)
	options = options or {}
	prune()
	local mine = LayerShare.MyState()
	local epoch = Util.Now()
	local list = {}
	for _, peer in pairs(peers) do
		local entry = Roster.Find(peer.name)
		local online = entry == nil or entry.online
		local relation = LayerShare.Compare(peer, mine)
		if online and (options.allZones or relation ~= "otherzone") then
			local row = Util.Copy(peer)
			row.relation = relation
			row.age = peer.readAt > 0 and math.max(0, epoch - peer.readAt) or nil
			row.stale = row.age ~= nil and row.age > LayerShare.STALE_AFTER
			list[#list + 1] = row
		end
	end
	local order = { different = 1, same = 2, unknown = 3, instance = 4, otherzone = 5 }
	table.sort(list, function(a, b)
		if order[a.relation] ~= order[b.relation] then
			return order[a.relation] < order[b.relation]
		end
		if (a.layerId or "") ~= (b.layerId or "") then
			return (a.layerId or "") < (b.layerId or "")
		end
		return a.name < b.name
	end)
	return list, mine
end

-- Members in my zone grouped by layer ID: { { layerId, names = {...}, mine = bool }, ... }.
function LayerShare.Groups()
	local list, mine = LayerShare.List({ allZones = false })
	local groups, byId = {}, {}
	if mine.layerId then
		byId[mine.layerId] = { layerId = mine.layerId, names = {}, mine = true }
		groups[1] = byId[mine.layerId]
	end
	for _, peer in ipairs(list) do
		if peer.layerId and (peer.relation == "same" or peer.relation == "different") then
			local group = byId[peer.layerId]
			if not group then
				group = { layerId = peer.layerId, names = {}, mine = false }
				byId[peer.layerId] = group
				groups[#groups + 1] = group
			end
			group.names[#group.names + 1] = peer.name
		end
	end
	return groups
end

function LayerShare.GetPeer(name)
	local key = Util.NormalizeName(name)
	return key and peers[key] or nil
end

-- Invite request ------------------------------------------------------------------------------------

-- Opens the chat box with "/w Name <message>" for the player to read and send. Never sends.
-- Returns true plus the method used, or false plus a reason.
function LayerShare.RequestInvite(name)
	if type(name) ~= "string" or name == "" then
		return false, "Escolha um membro na lista."
	end
	if Util.SameCharacter(name, Roster.PlayerName()) then
		return false, "Esse personagem \195\169 voc\195\170."
	end
	local text = LayerShare.Settings().whisperText
	if ChatFrameUtil and type(ChatFrameUtil.SendTellWithMessage) == "function" then
		local ok, err = pcall(ChatFrameUtil.SendTellWithMessage, name, text)
		if ok then
			return true, "ChatFrameUtil.SendTellWithMessage"
		end
		ns.Debug("SendTellWithMessage failed: %s", ns.SafeText(err))
	end
	local line = ("/w %s %s"):format(name, text)
	local openers = {
		{ "ChatFrameUtil.OpenChat", ChatFrameUtil and ChatFrameUtil.OpenChat },
		{ "ChatFrame_OpenChat", ChatFrame_OpenChat },
	}
	for _, opener in ipairs(openers) do
		if type(opener[2]) == "function" then
			local ok = pcall(opener[2], line)
			if ok then
				return true, opener[1]
			end
		end
	end
	return false, "N\195\163o foi poss\195\173vel abrir o chat. Digite: " .. line
end

-- Diagnostics ---------------------------------------------------------------------------------------

function LayerShare.Status()
	return {
		peers = peerCount(),
		lastSentAt = lastSentAt,
		lastSentState = lastSentState,
		stats = stats,
	}
end

function LayerShare.ResetForTests()
	peers, lastHeard = {}, {}
	lastSentAt, lastQueryAt, lastSentState, sendQueued = nil, nil, nil, false
	for key in pairs(stats) do
		stats[key] = 0
	end
	LayerShare.rejections = {}
end

-- Keeps a known layer from expiring on the other side. Nothing is repeated while the layer is
-- unknown: that is what the others assume anyway.
local function heartbeat()
	after(LayerShare.HEARTBEAT, function()
		if LayerDetect.Get() == "known" then
			LayerShare.QueueSend()
		end
		heartbeat()
	end)
end

function LayerShare.Start()
	if started then
		return
	end
	started = true
	if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then
		local ok, result = pcall(C_ChatInfo.RegisterAddonMessagePrefix, LayerShare.PREFIX)
		ns.Debug("RegisterAddonMessagePrefix(%s) = %s", LayerShare.PREFIX, ns.SafeText(ok and result or "error"))
	end
	after(10 + math.random() * 5, function()
		if canShare() then
			LayerShare.Query()
		end
	end)
	heartbeat()
end

-- Readings refreshed by every mouseover only update the age, which the tab redraws once per
-- second anyway; only a new or cleared layer is worth a message and a refresh.
LayerDetect.Subscribe(function(what)
	if what == "changed" or what == "cleared" then
		LayerShare.QueueSend()
		notify()
	end
end)

ns.On("CHAT_MSG_ADDON", function(_, prefix, text, channel, sender)
	LayerShare.HandleAddonMessage(prefix, text, channel, sender)
end)

ns.On("PLAYER_LOGIN", function()
	LayerShare.Start()
end)
