local _, ns = ...

-- Wire format for guild sync. Pure Lua (no game API): a restricted serialiser with hard
-- limits, message chunking to the 255-byte addon-message limit, and reassembly.
--
-- Envelope of one addon message:   S1|<msgId>|<index>|<total>|<chunk>
-- Reassembled body:                a serialised table with a `t` field (message type)
--
-- Nothing here is encrypted or authenticated. Anything decoded is untrusted input.
local Protocol = {}
ns.Protocol = Protocol

Protocol.VERSION = 1
Protocol.TAG = "S" .. Protocol.VERSION
Protocol.CHUNK_BYTES = 200
Protocol.MAX_CHUNKS = 24
Protocol.MAX_BODY_BYTES = Protocol.CHUNK_BYTES * Protocol.MAX_CHUNKS
Protocol.MAX_DEPTH = 4
Protocol.MAX_NODES = 600
Protocol.MAX_STRING = 700
Protocol.MAX_AGE_SECONDS = 30
Protocol.MAX_BUFFERS_PER_SENDER = 3

-- Serialiser ----------------------------------------------------------------------------
-- s<len>:<bytes>   n<number>;   T   F   {<key><value>...}

local function encodeValue(value, depth, out)
	local kind = type(value)
	if kind == "string" then
		out[#out + 1] = "s" .. #value .. ":" .. value
	elseif kind == "number" then
		if value ~= value or value == math.huge or value == -math.huge then
			error("cannot encode a non-finite number")
		end
		out[#out + 1] = "n" .. ("%.14g"):format(value) .. ";"
	elseif kind == "boolean" then
		out[#out + 1] = value and "T" or "F"
	elseif kind == "table" then
		if depth >= Protocol.MAX_DEPTH then
			error("table nested too deeply")
		end
		out[#out + 1] = "{"
		local keys = {}
		for key in pairs(value) do
			keys[#keys + 1] = key
		end
		table.sort(keys, function(a, b)
			if type(a) == type(b) then
				return a < b
			end
			return type(a) == "number"
		end)
		for _, key in ipairs(keys) do
			encodeValue(key, depth + 1, out)
			encodeValue(value[key], depth + 1, out)
		end
		out[#out + 1] = "}"
	else
		error("cannot encode a " .. kind)
	end
end

function Protocol.Serialize(value)
	local out = {}
	encodeValue(value, 0, out)
	return table.concat(out)
end

-- Returns the decoded value, or nil plus a reason. Never raises on bad input.
function Protocol.Deserialize(text)
	if type(text) ~= "string" or #text == 0 or #text > Protocol.MAX_BODY_BYTES then
		return nil, "bad size"
	end
	local pos, nodes = 1, 0

	local function fail(reason)
		error({ reason = reason }, 0)
	end

	local decode
	function decode(depth)
		nodes = nodes + 1
		if nodes > Protocol.MAX_NODES then
			fail("too many values")
		end
		local tag = text:sub(pos, pos)
		pos = pos + 1
		if tag == "s" then
			local len, colon = text:match("^(%d+):()", pos)
			len = tonumber(len)
			if not len or len > Protocol.MAX_STRING then
				fail("bad string length")
			end
			local start = colon
			if start + len - 1 > #text then
				fail("truncated string")
			end
			pos = start + len
			return text:sub(start, start + len - 1)
		elseif tag == "n" then
			local number, stop = text:match("^([%-%+%d%.eE]+);()", pos)
			number = tonumber(number)
			if not number or number ~= number or number == math.huge or number == -math.huge then
				fail("bad number")
			end
			pos = stop
			return number
		elseif tag == "T" then
			return true
		elseif tag == "F" then
			return false
		elseif tag == "{" then
			if depth >= Protocol.MAX_DEPTH then
				fail("nested too deeply")
			end
			local result = {}
			while text:sub(pos, pos) ~= "}" do
				if pos > #text then
					fail("unterminated table")
				end
				local key = decode(depth + 1)
				if type(key) ~= "string" and type(key) ~= "number" then
					fail("bad key")
				end
				result[key] = decode(depth + 1)
			end
			pos = pos + 1
			return result
		end
		fail("unknown tag")
	end

	local ok, value = pcall(decode, 0)
	if not ok then
		return nil, type(value) == "table" and value.reason or "malformed"
	end
	if pos ~= #text + 1 then
		return nil, "trailing data"
	end
	return value
end

-- Chunking -----------------------------------------------------------------------------

local ID_CHARS = "0123456789abcdefghijklmnopqrstuvwxyz"

function Protocol.NewMessageId()
	local chars = {}
	for _ = 1, 8 do
		local n = math.random(1, 36)
		chars[#chars + 1] = ID_CHARS:sub(n, n)
	end
	return table.concat(chars)
end

-- Splits a value into addon-message strings. Returns an array of strings and the
-- message id, or nil plus a reason when the value is too large.
function Protocol.Encode(value, messageId)
	local ok, body = pcall(Protocol.Serialize, value)
	if not ok then
		return nil, tostring(body)
	end
	if #body > Protocol.MAX_BODY_BYTES then
		return nil, "message too large"
	end
	messageId = messageId or Protocol.NewMessageId()
	local total = math.max(1, math.ceil(#body / Protocol.CHUNK_BYTES))
	local parts = {}
	for index = 1, total do
		local chunk = body:sub((index - 1) * Protocol.CHUNK_BYTES + 1, index * Protocol.CHUNK_BYTES)
		parts[index] = ("%s|%s|%d|%d|%s"):format(Protocol.TAG, messageId, index, total, chunk)
	end
	return parts, messageId
end

-- Parses the envelope of one addon message. Returns id, index, total, chunk or nil, reason.
function Protocol.ParseEnvelope(text)
	if type(text) ~= "string" or #text > 255 then
		return nil, "bad size"
	end
	local tag, id, index, total, chunk = text:match("^(%w+)|(%w+)|(%d+)|(%d+)|(.*)$")
	if tag ~= Protocol.TAG then
		return nil, "not a sync message"
	end
	index, total = tonumber(index), tonumber(total)
	if #id ~= 8 or not index or not total or total < 1 or total > Protocol.MAX_CHUNKS or index < 1 or index > total then
		return nil, "bad envelope"
	end
	return id, index, total, chunk
end

-- Reassembly -----------------------------------------------------------------------------

-- Collects chunks per (sender, message id) with time and count limits.
-- Add(sender, text, now) returns: body | nil, reason  (reason "partial" while incomplete)
local Assembler = {}
Assembler.__index = Assembler

function Protocol.NewAssembler()
	return setmetatable({ buffers = {}, perSender = {} }, Assembler)
end

function Assembler:Prune(now)
	for key, buffer in pairs(self.buffers) do
		if now - buffer.startedAt > Protocol.MAX_AGE_SECONDS then
			self.buffers[key] = nil
			self.perSender[buffer.sender] = (self.perSender[buffer.sender] or 1) - 1
		end
	end
end

function Assembler:Add(sender, text, now)
	local id, index, total, chunk = Protocol.ParseEnvelope(text)
	if not id then
		return nil, index
	end
	self:Prune(now)
	if total == 1 then
		return chunk
	end

	local key = sender .. "\0" .. id
	local buffer = self.buffers[key]
	if not buffer then
		if (self.perSender[sender] or 0) >= Protocol.MAX_BUFFERS_PER_SENDER then
			return nil, "too many partial messages"
		end
		buffer = { sender = sender, total = total, parts = {}, count = 0, startedAt = now }
		self.buffers[key] = buffer
		self.perSender[sender] = (self.perSender[sender] or 0) + 1
	end
	if buffer.total ~= total then
		return nil, "inconsistent chunk count"
	end
	if not buffer.parts[index] then
		buffer.parts[index] = chunk
		buffer.count = buffer.count + 1
	end
	if buffer.count < total then
		return nil, "partial"
	end
	self.buffers[key] = nil
	self.perSender[sender] = self.perSender[sender] - 1
	return table.concat(buffer.parts)
end

-- Message schemas -------------------------------------------------------------------------

Protocol.TYPES = { HELLO = true, INV = true, REQ = true, DATA = true }

local function isString(value, max)
	return type(value) == "string" and #value >= 1 and #value <= (max or 64)
end

-- Checks the shape of a decoded message. Record contents are validated later, per
-- collection. Returns the message or nil plus a reason.
function Protocol.ValidateMessage(message)
	if type(message) ~= "table" or not Protocol.TYPES[message.t] then
		return nil, "unknown type"
	end
	local kind = message.t
	if kind == "HELLO" then
		if type(message.v) ~= "number" or type(message.d) ~= "table" then
			return nil, "bad HELLO"
		end
		for name, digest in pairs(message.d) do
			if not isString(name, 32) or not isString(digest, 32) then
				return nil, "bad digest"
			end
		end
	elseif kind == "INV" then
		if not isString(message.c, 32) or type(message.e) ~= "table" or type(message.n) ~= "number" then
			return nil, "bad INV"
		end
		for id, ts in pairs(message.e) do
			if not isString(id, 48) or type(ts) ~= "number" then
				return nil, "bad inventory entry"
			end
		end
	elseif kind == "REQ" then
		if not isString(message.c, 32) or type(message.ids) ~= "table" then
			return nil, "bad REQ"
		end
		local count = 0
		for _, id in pairs(message.ids) do
			count = count + 1
			if not isString(id, 48) or count > 30 then
				return nil, "bad request list"
			end
		end
	elseif kind == "DATA" then
		if not isString(message.c, 32) or type(message.r) ~= "table" then
			return nil, "bad DATA"
		end
	end
	return message
end
