local _, ns = ...

-- Guild sync over addon messages (C_ChatInfo.SendAddonMessage, channel GUILD).
--
--   HELLO  "here are my collection digests"       broadcast at login and every 15 minutes
--   INV    "here is what I have (id -> time)"     sent by a peer whose digest differs
--   REQ    "please send me these records"
--   DATA   one record
--
-- Every record is validated and authorised (Database/Collections.lua) before it is stored.
-- The sender is checked against the LOCAL roster; claims inside a message are ignored.
-- Offline members receive nothing: each install keeps its own copy and catches up when
-- someone online talks to it. Nothing here is encrypted or authenticated.
local Config = ns.Config
local Protocol = ns.Protocol
local Collections = ns.Collections
local Permissions = ns.Permissions
local Roster = ns.Roster
local Util = ns.Util

local Sync = {}
ns.Sync = Sync

local SEND_INTERVAL = 0.3
local RETRY_THROTTLED = 2
local RETRY_RESTRICTED = 5
local MAX_QUEUED_MESSAGES = 120
local MAX_RETRIES = 6
local MAX_DEFERRED = 60
local HELLO_INTERVAL = 15 * 60
local MANUAL_COOLDOWN = 30
local HELLO_MIN_GAP = 60
local SUPPRESS_SECONDS = 45
local QUIET_SECONDS = 2
local MAX_DEFERRALS = 12
local RETRY_REQUEST_SECONDS = 25
local MAX_REQUEST_RETRIES = 2
local PEER_ACTIVE_SECONDS = 20 * 60
local BUCKET_CAPACITY = 60
local BUCKET_REFILL_PER_SECOND = 10
local INVENTORY_PAGE = 18
local INVENTORY_MAX = 270
local REQUEST_PAGE = 20

local queue = {}
local pumping = false
local assembler = Protocol.NewAssembler()
local sentIds, sentOrder = {}, {}
local seenIds, seenOrder = {}, {}
local seenVersions = {}
local lastInventorySeen = {}
local lastDataHeard = {}
local buckets = {}
local deferred = {}
local peers = {}
local lastManualAt
local lastHelloAt
local started = false

local stats = { sent = 0, received = 0, applied = 0, stale = 0, rejected = 0, dropped = 0, rateLimited = 0 }
Sync.stats = stats
Sync.rejections = {}

local sendFunction

-- Time source and scheduling are injectable so the logic can be tested offline.
local function clock()
	return GetTime()
end

local function after(seconds, fn)
	C_Timer.After(seconds, function()
		local ok, err = pcall(fn)
		if not ok then
			ns.ReportError("sync", err)
		end
	end)
end

local function remember(set, order, key, limit)
	if set[key] then
		return
	end
	set[key] = true
	order[#order + 1] = key
	if #order > limit then
		set[table.remove(order, 1)] = nil
	end
end

local function reject(sender, reason)
	stats.rejected = stats.rejected + 1
	local list = Sync.rejections
	list[#list + 1] = ("%s: %s"):format(ns.SafeText(sender), reason)
	if #list > 10 then
		table.remove(list, 1)
	end
	ns.Debug("Sync rejected from %s: %s", ns.SafeText(sender), reason)
end

-- Availability ----------------------------------------------------------------------------

function Sync.IsEnabled()
	return ns.db ~= nil and ns.db.settings ~= nil and ns.db.settings.syncEnabled ~= false
end

local function boolCall(path1, path2)
	local fn = _G[path1]
	if path2 and type(fn) == "table" then
		fn = fn[path2]
	end
	if type(fn) ~= "function" then
		return false
	end
	local ok, result = pcall(fn)
	return ok and result == true
end

-- True while the client refuses addon messages (boss fights, PvP matches).
function Sync.IsRestricted()
	return boolCall("C_ChatInfo", "InChatMessagingLockdown") or boolCall("C_ChatInfo", "AreOutgoingAddonChatMessagesRestricted")
end

-- Sending ----------------------------------------------------------------------------------

local RESULT_NAMES
local function resultName(result)
	if not RESULT_NAMES then
		RESULT_NAMES = {}
		if Enum and Enum.SendAddonMessageResult then
			for name, value in pairs(Enum.SendAddonMessageResult) do
				RESULT_NAMES[value] = name
			end
		end
	end
	return RESULT_NAMES[result]
end

-- Replaceable in tests. Returns the client's result code (or true / nil for success).
function Sync.SetSendFunction(fn)
	sendFunction = fn
end

local function defaultSend(text)
	if not (C_ChatInfo and C_ChatInfo.SendAddonMessage) then
		return "missing"
	end
	local ok, result = pcall(C_ChatInfo.SendAddonMessage, Config.COMM_PREFIX, text, "GUILD")
	if not ok then
		return "error"
	end
	return result
end

-- Classifies a send result: "ok", "throttle", "restricted", "noguild" or "fail".
local function classify(result)
	if result == nil or result == true or result == 0 or result == "Success" then
		return "ok"
	end
	local name = type(result) == "string" and result or resultName(result)
	if name == "Success" then
		return "ok"
	elseif name == "AddonMessageThrottle" or name == "ChannelThrottle" then
		return "throttle"
	elseif name == "AddOnMessageLockdown" then
		return "restricted"
	elseif name == "NotInGuild" then
		return "noguild"
	end
	return "fail"
end

local pump
local function schedulePump(delay)
	if pumping then
		return
	end
	pumping = true
	after(delay or SEND_INTERVAL, function()
		pumping = false
		pump()
	end)
end

function pump()
	local message = queue[1]
	if not message then
		return
	end
	if not Sync.IsEnabled() or not (IsInGuild and IsInGuild()) then
		queue = {}
		return
	end
	if Sync.IsRestricted() then
		message.waitedRestricted = (message.waitedRestricted or 0) + RETRY_RESTRICTED
		if message.waitedRestricted > 180 then
			stats.dropped = stats.dropped + 1
			table.remove(queue, 1)
		end
		return schedulePump(RETRY_RESTRICTED)
	end

	if message.index == 1 and message.answerKey then
		local heard = seenVersions[message.answerKey]
		if heard and heard.remote and heard.at >= message.queuedAt and heard.ts >= message.answerTs then
			stats.suppressed = (stats.suppressed or 0) + 1
			table.remove(queue, 1)
			return schedulePump(0)
		end
		local lastHeard = lastDataHeard[message.collection]
		if
			lastHeard
			and lastHeard >= message.queuedAt
			and clock() - lastHeard < QUIET_SECONDS
			and (message.deferrals or 0) < MAX_DEFERRALS
		then
			message.deferrals = (message.deferrals or 0) + 1
			return schedulePump(QUIET_SECONDS + math.random() * 2)
		end
	end

	local text = message.parts[message.index]
	local outcome = classify((sendFunction or defaultSend)(text))
	if outcome == "ok" then
		stats.sent = stats.sent + 1
		message.index = message.index + 1
		if message.index > #message.parts then
			table.remove(queue, 1)
		end
		return schedulePump(SEND_INTERVAL)
	elseif outcome == "throttle" or outcome == "restricted" then
		message.retries = (message.retries or 0) + 1
		if message.retries > MAX_RETRIES then
			stats.dropped = stats.dropped + 1
			table.remove(queue, 1)
			return schedulePump(SEND_INTERVAL)
		end
		return schedulePump(outcome == "throttle" and RETRY_THROTTLED or RETRY_RESTRICTED)
	elseif outcome == "noguild" then
		queue = {}
		return
	end
	stats.dropped = stats.dropped + 1
	ns.Debug("Sync send failed (%s); message dropped.", ns.SafeText(text and text:sub(1, 12)))
	table.remove(queue, 1)
	schedulePump(SEND_INTERVAL)
end

-- Queues a message table for sending. `key` replaces an older queued message that has not
-- started sending (a newer edit of the same record supersedes it).
local function enqueue(message, key, answerTs)
	if not Sync.IsEnabled() then
		return false, "sync is off"
	end
	local parts, id = Protocol.Encode(message)
	if not parts then
		ns.Debug("Sync could not encode %s: %s", ns.SafeText(message.t), ns.SafeText(id))
		return false, id
	end
	remember(sentIds, sentOrder, id, 400)
	if key then
		for _, queued in ipairs(queue) do
			if queued.key == key and queued.index == 1 then
				queued.parts = parts
				queued.answerKey = answerTs and (key:gsub("^DATA:", "")) or nil
				queued.answerTs = answerTs
				queued.queuedAt = clock()
				return true
			end
		end
	end
	if #queue >= MAX_QUEUED_MESSAGES then
		stats.dropped = stats.dropped + 1
		return false, "send queue is full"
	end
	queue[#queue + 1] = {
		parts = parts,
		index = 1,
		key = key,
		queuedAt = clock(),
		answerKey = answerTs and (key:gsub("^DATA:", "")) or nil,
		answerTs = answerTs,
		collection = message.c,
	}
	schedulePump(SEND_INTERVAL)
	return true
end

function Sync.QueueLength()
	return #queue
end

-- A local edit: tell everyone now.
function Sync.Publish(name, record)
	if not (IsInGuild and IsInGuild()) then
		return
	end
	local key = name .. ":" .. record.id
	seenVersions[key] = { ts = record.updatedAt, at = clock() }
	enqueue({ t = "DATA", c = name, r = Collections.ForWire(record) }, "DATA:" .. key)
end

local function digests()
	local out = {}
	for _, name in ipairs(Collections.Names()) do
		out[name] = Collections.Digest(name)
	end
	return out
end

-- Pass `false` for automatic nudges (enter-world / new peer) that respect HELLO_MIN_GAP.
-- Any other call (nil/true), including `/tia sync` and tests, always announces.
function Sync.SendHello(force)
	if not (IsInGuild and IsInGuild()) then
		return false, "not in a guild"
	end
	local now = clock()
	if force == false and lastHelloAt and now - lastHelloAt < HELLO_MIN_GAP then
		return false, "hello recently sent"
	end
	lastHelloAt = now
	return enqueue({ t = "HELLO", v = Protocol.VERSION, d = digests() }, "HELLO")
end

-- Sends a record in answer to INV/REQ unless someone else put this version on the wire
-- after the question was asked (`askedAt`): an older broadcast did not reach the asker.
local function sendRecordIfNeeded(name, id, askedAt)
	local record = Collections.GetRecord(name, id)
	if not record then
		return
	end
	if not Collections.CanRelay(name, record) then
		return
	end
	local key = name .. ":" .. id
	local seen = seenVersions[key]
	if seen and seen.ts >= record.updatedAt and seen.at >= askedAt and clock() - seen.at < SUPPRESS_SECONDS then
		return
	end
	seenVersions[key] = { ts = record.updatedAt, at = clock() }
	enqueue({ t = "DATA", c = name, r = Collections.ForWire(record) }, "DATA:" .. key, record.updatedAt)
end

-- Listen before talking: while another member is already answering for this collection,
-- wait until the wire is quiet, then send only what nobody sent.
local function answer(name, id, askedAt, deferrals)
	local heard = lastDataHeard[name]
	if heard and heard >= askedAt and clock() - heard < QUIET_SECONDS and deferrals < MAX_DEFERRALS then
		after(QUIET_SECONDS, function()
			answer(name, id, askedAt, deferrals + 1)
		end)
		return
	end
	sendRecordIfNeeded(name, id, askedAt)
end

local function sendInventory(name)
	local inventory = Collections.Inventory(name)
	local ids = {}
	for id in pairs(inventory) do
		ids[#ids + 1] = id
	end
	table.sort(ids, function(a, b)
		if inventory[a] ~= inventory[b] then
			return inventory[a] > inventory[b]
		end
		return a < b
	end)
	local limit = math.min(#ids, INVENTORY_MAX)
	local pages = math.max(1, math.ceil(limit / INVENTORY_PAGE))
	for page = 1, pages do
		local entries = {}
		for i = (page - 1) * INVENTORY_PAGE + 1, math.min(limit, page * INVENTORY_PAGE) do
			entries[ids[i]] = inventory[ids[i]]
		end
		enqueue({ t = "INV", c = name, e = entries, n = pages })
	end
end

local function sendRequests(name, ids)
	for start = 1, #ids, REQUEST_PAGE do
		local page = {}
		for i = start, math.min(#ids, start + REQUEST_PAGE - 1) do
			page[#page + 1] = ids[i]
		end
		enqueue({ t = "REQ", c = name, ids = page })
	end
end

-- Handlers --------------------------------------------------------------------------------

local function touchPeer(sender, version)
	local key = Util.NormalizeName(sender)
	if not key then
		return
	end
	local peer = peers[key] or { name = sender }
	peer.lastSeen = clock()
	peer.seenAt = Util.Now()
	if version then
		peer.version = version
	end
	peers[key] = peer
end

local handlers = {}
local scheduleRetry

function handlers.HELLO(sender, message)
	local wasKnown = peers[Util.NormalizeName(sender) or ""] ~= nil
	touchPeer(sender, message.v)
	if message.v ~= Protocol.VERSION then
		reject(sender, "incompatible sync version " .. tostring(message.v))
		return
	end
	-- A newly seen peer with the addon: announce our digests too (rate-limited) so they
	-- can pull anything we hold that their HELLO did not already request via INV.
	if not wasKnown then
		after(1 + math.random() * 4, function()
			if Sync.IsEnabled() and IsInGuild and IsInGuild() then
				Sync.SendHello(false)
			end
		end)
	end
	local mine = digests()
	for _, name in ipairs(Collections.Names()) do
		local theirs = message.d[name]
		if theirs and theirs ~= mine[name] then
			local heard = lastInventorySeen[name]
			if not (heard and clock() - heard < 30) then
				-- Random delay so one of several online members answers, not all of them.
				after(1 + math.random() * 5, function()
					local again = lastInventorySeen[name]
					if not (again and clock() - again < 30) then
						sendInventory(name)
					end
				end)
			end
		end
	end
end

-- Answers can be lost (sender went offline, messages held back in combat): ask again for
-- whatever is still missing a while later, a limited number of times.
scheduleRetry = function(name, wanted, remote, attempt)
	after(RETRY_REQUEST_SECONDS, function()
		if not Sync.IsEnabled() then
			return
		end
		local mine = Collections.Inventory(name)
		local missing = {}
		for _, id in ipairs(wanted) do
			if mine[id] == nil or mine[id] < remote[id] then
				missing[#missing + 1] = id
			end
		end
		if #missing > 0 and attempt <= MAX_REQUEST_RETRIES then
			sendRequests(name, missing)
			scheduleRetry(name, missing, remote, attempt + 1)
		end
	end)
end

function handlers.INV(sender, message)
	touchPeer(sender)
	local name = message.c
	if not Collections.Get(name) then
		reject(sender, "inventory for unknown collection")
		return
	end
	lastInventorySeen[name] = clock()
	local remote = message.e
	local mine = Collections.Inventory(name)
	local wanted = {}
	local askedAt = clock()

	for id, remoteTime in pairs(remote) do
		local localTime = mine[id]
		if localTime == nil or localTime < remoteTime then
			wanted[#wanted + 1] = id
		elseif localTime > remoteTime then
			after(0.5 + math.random() * 2.5, function()
				answer(name, id, askedAt, 0)
			end)
		end
	end
	-- A complete inventory also tells us what the peer lacks entirely.
	if message.n == 1 then
		for id in pairs(mine) do
			if remote[id] == nil then
				after(0.5 + math.random() * 2.5, function()
					answer(name, id, askedAt, 0)
				end)
			end
		end
	end
	if #wanted > 0 then
		table.sort(wanted)
		sendRequests(name, wanted)
		scheduleRetry(name, wanted, remote, 1)
	end
end

function handlers.REQ(sender, message)
	touchPeer(sender)
	if not Collections.Get(message.c) then
		reject(sender, "request for unknown collection")
		return
	end
	local askedAt = clock()
	for _, id in pairs(message.ids) do
		after(0.5 + math.random() * 3, function()
			answer(message.c, id, askedAt, 0)
		end)
	end
end

function handlers.DATA(sender, message)
	touchPeer(sender)
	local name = message.c
	if not Collections.Get(name) then
		reject(sender, "data for unknown collection")
		return
	end
	lastDataHeard[name] = clock()
	local trust = Permissions.TrustFor(sender)
	if not trust then
		reject(sender, "sender is not in the guild roster")
		return
	end
	local record = message.r
	if type(record.id) == "string" and type(record.updatedAt) == "number" then
		seenVersions[name .. ":" .. record.id] = { ts = record.updatedAt, at = clock(), remote = true }
	end
	local outcome, reason = Collections.ApplyRemote(name, record, sender, trust)
	if outcome == "applied" then
		stats.applied = stats.applied + 1
		if ns.db and ns.db.sync then
			ns.db.sync.lastSyncAt = Util.Now()
		end
	elseif outcome == "stale" then
		stats.stale = stats.stale + 1
	else
		reject(sender, ("%s record: %s"):format(name, ns.SafeText(reason)))
	end
end

-- Receiving -------------------------------------------------------------------------------

local function takeToken(sender)
	local now = clock()
	local bucket = buckets[sender]
	if not bucket then
		bucket = { tokens = BUCKET_CAPACITY, at = now }
		buckets[sender] = bucket
	end
	bucket.tokens = math.min(BUCKET_CAPACITY, bucket.tokens + (now - bucket.at) * BUCKET_REFILL_PER_SECOND)
	bucket.at = now
	if bucket.tokens < 1 then
		return false
	end
	bucket.tokens = bucket.tokens - 1
	return true
end

local function process(sender, text)
	local body, why = assembler:Add(sender, text, clock())
	if not body then
		if why ~= "partial" then
			reject(sender, why or "bad message")
		end
		return
	end
	local value, reason = Protocol.Deserialize(body)
	if not value then
		reject(sender, "malformed message: " .. ns.SafeText(reason))
		return
	end
	local message, shapeReason = Protocol.ValidateMessage(value)
	if not message then
		reject(sender, "invalid message: " .. ns.SafeText(shapeReason))
		return
	end
	stats.received = stats.received + 1
	handlers[message.t](sender, message)
end

function Sync.HandleAddonMessage(prefix, text, channel, sender)
	if prefix ~= Config.COMM_PREFIX or channel ~= "GUILD" then
		return
	end
	if type(text) ~= "string" or ns.IsSecret(text) or text:sub(1, #Protocol.TAG + 1) ~= Protocol.TAG .. "|" then
		return
	end
	if type(sender) ~= "string" or ns.IsSecret(sender) or sender == "" then
		return
	end
	if not Sync.IsEnabled() then
		return
	end
	local id = Protocol.ParseEnvelope(text)
	if not id then
		return
	end
	-- Loop protection: our own broadcasts echo back to us.
	if sentIds[id] then
		return
	end
	local mine = Util.NormalizeName(Roster.PlayerName())
	if mine and Util.NormalizeName(sender) == mine then
		return
	end
	if not takeToken(sender) then
		stats.rateLimited = stats.rateLimited + 1
		return
	end
	-- The roster arrives a moment after login; hold early messages instead of dropping them.
	if not Roster.IsReady() then
		if #deferred < MAX_DEFERRED then
			deferred[#deferred + 1] = { sender = sender, text = text }
		end
		return
	end
	local dedupKey = sender .. "|" .. id .. "|" .. text:match("^[^|]+|[^|]+|(%d+)|")
	if seenIds[dedupKey] then
		return
	end
	remember(seenIds, seenOrder, dedupKey, 600)
	process(sender, text)
end

local function flushDeferred()
	if not Roster.IsReady() or #deferred == 0 then
		return
	end
	local pending = deferred
	deferred = {}
	for _, item in ipairs(pending) do
		Sync.HandleAddonMessage(Config.COMM_PREFIX, item.text, "GUILD", item.sender)
	end
end

-- Public state ------------------------------------------------------------------------------

function Sync.GetPeers()
	local list = {}
	local now = clock()
	for _, peer in pairs(peers) do
		if now - peer.lastSeen < PEER_ACTIVE_SECONDS then
			list[#list + 1] = peer
		end
	end
	table.sort(list, function(a, b) return a.name < b.name end)
	return list
end

-- state: off | noguild | restricted | queued | idle
function Sync.GetStatus()
	local state
	if not Sync.IsEnabled() then
		state = "off"
	elseif not (IsInGuild and IsInGuild()) then
		state = "noguild"
	elseif Sync.IsRestricted() then
		state = "restricted"
	elseif #queue > 0 then
		state = "queued"
	else
		state = "idle"
	end
	return {
		state = state,
		queued = #queue,
		peers = #Sync.GetPeers(),
		lastSyncAt = ns.db and ns.db.sync and ns.db.sync.lastSyncAt or 0,
		lastHelloAt = lastHelloAt,
		stats = stats,
	}
end

-- Manual "Sync now": refresh the roster and announce our digests.
function Sync.SyncNow()
	local now = clock()
	if lastManualAt and now - lastManualAt < MANUAL_COOLDOWN then
		return false, ("Please wait %d seconds."):format(math.ceil(MANUAL_COOLDOWN - (now - lastManualAt)))
	end
	if not Sync.IsEnabled() then
		return false, "Sync is switched off."
	end
	if not (IsInGuild and IsInGuild()) then
		return false, "You are not in a guild."
	end
	lastManualAt = now
	Roster.Request()
	local ok, reason = Sync.SendHello(true)
	if not ok then
		return false, ns.SafeText(reason)
	end
	return true
end

local function scheduleHello()
	after(HELLO_INTERVAL, function()
		if Sync.IsEnabled() and IsInGuild and IsInGuild() then
			Sync.SendHello(true)
		end
		scheduleHello()
	end)
end

-- Login and zoning back into the world: refresh the roster and compare digests with peers.
local function scheduleWorldHello(delay)
	after(delay, function()
		Roster.Request()
		if Sync.IsEnabled() and IsInGuild and IsInGuild() then
			Sync.SendHello(false)
		end
	end)
end

function Sync.Start()
	if started then
		return
	end
	started = true
	Roster.Subscribe(flushDeferred)
	scheduleWorldHello(8 + math.random() * 6)
	scheduleHello()
end

ns.On("PLAYER_ENTERING_WORLD", function()
	if not started then
		return
	end
	-- Throttled by HELLO_MIN_GAP inside SendHello so login (LOGIN + ENTERING_WORLD) is one HELLO.
	scheduleWorldHello(2 + math.random() * 3)
end)

-- Test support: forget runtime state.
function Sync.ResetForTests()
	queue, pumping = {}, false
	assembler = Protocol.NewAssembler()
	sentIds, sentOrder, seenIds, seenOrder = {}, {}, {}, {}
	seenVersions, lastInventorySeen, lastDataHeard, buckets, deferred, peers = {}, {}, {}, {}, {}, {}
	lastManualAt, lastHelloAt = nil, nil
	for key in pairs(stats) do
		stats[key] = 0
	end
	Sync.rejections = {}
end

ns.On("CHAT_MSG_ADDON", function(_, prefix, text, channel, sender)
	Sync.HandleAddonMessage(prefix, text, channel, sender)
end)

ns.On("PLAYER_LOGIN", function()
	Sync.Start()
end)
