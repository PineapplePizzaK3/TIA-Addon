local _, ns = ...

-- Small pure helpers shared by storage, sync and UI. No game API except GetServerTime/time.
local Util = {}
ns.Util = Util

function Util.Now()
	if type(GetServerTime) == "function" then
		local ok, value = pcall(GetServerTime)
		if ok and type(value) == "number" then
			return value
		end
	end
	return time()
end

function Util.Copy(value)
	if type(value) ~= "table" then
		return value
	end
	local out = {}
	for k, v in pairs(value) do
		out[k] = Util.Copy(v)
	end
	return out
end

function Util.Clamp(value, low, high)
	if value < low then
		return low
	elseif value > high then
		return high
	end
	return value
end

function Util.Count(tbl)
	local n = 0
	for _ in pairs(tbl) do
		n = n + 1
	end
	return n
end

-- Cuts a string to at most `max` bytes without leaving half of a UTF-8 character.
function Util.Truncate(text, max)
	if #text <= max then
		return text
	end
	local cut = max
	-- Step back over continuation bytes (10xxxxxx) so the next byte starts a character.
	while cut > 0 do
		local byte = text:byte(cut + 1)
		if byte and byte >= 128 and byte < 192 then
			cut = cut - 1
		else
			break
		end
	end
	return text:sub(1, cut)
end

-- Plain text from user input: no control characters, no UI escape sequences.
function Util.CleanText(text, max, allowNewlines)
	if type(text) ~= "string" then
		return ""
	end
	text = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|T.-|t", ""):gsub("|H.-|h(.-)|h", "%1")
	text = text:gsub("|", "/")
	if allowNewlines then
		text = text:gsub("[%z\1-\9\11-\31\127]", "")
	else
		text = text:gsub("[%z\1-\31\127]", " ")
	end
	text = strtrim(text)
	return Util.Truncate(text, max)
end

-- Forever identity is first + surname. The live client writes that as "First-Surname"
-- in folders and chat (surname sits where a realm used to; confirmed in game), while
-- UnitName* returns the two parts separately and Roster.PlayerName joins them with a
-- space. CHAT_MSG_ADDON may also append a realm label ("First-Surname-70").
--
-- We split on spaces/hyphens/underscores into tokens, drop a trailing realm label when
-- it matches GetRealmName() or is all digits, then join with spaces. Never treat the
-- surname itself as a realm (the old "%-%S+$" strip turned "Coreander-Shoeberry" into
-- "coreander" and broke TrustFor for every peer).
function Util.NormalizeName(name)
	if type(name) ~= "string" then
		return nil
	end
	local tokens = {}
	for token in strtrim(name):gmatch("[^%s%-_]+") do
		tokens[#tokens + 1] = token:lower()
	end
	if #tokens == 0 then
		return nil
	end
	if #tokens >= 3 then
		local last = tokens[#tokens]
		local realm = ""
		if GetRealmName then
			local ok, value = pcall(GetRealmName)
			if ok and type(value) == "string" then
				realm = value
			end
		end
		local realmKey = realm:gsub("[%s%-_]+", ""):lower()
		if (realmKey ~= "" and last == realmKey) or last:match("^%d+$") then
			tokens[#tokens] = nil
		end
	end
	return table.concat(tokens, " ")
end

-- Same character? Equal after normalising, or one side lacks the surname the other has.
function Util.SameCharacter(a, b)
	local x, y = Util.NormalizeName(a), Util.NormalizeName(b)
	if not x or not y then
		return false
	end
	if x == y then
		return true
	end
	local fx, fy = x:match("^(%S+)"), y:match("^(%S+)")
	if fx ~= fy then
		return false
	end
	return not x:find(" ") or not y:find(" ")
end

local ID_CHARS = "0123456789abcdefghijklmnopqrstuvwxyz"
local idCounter = 0

-- Short id, unique enough across guild members: time + counter + random.
function Util.NewId(prefix)
	idCounter = idCounter + 1
	local n = Util.Now() * 1000 + idCounter
	local chars = {}
	for _ = 1, 7 do
		local digit = n % 36 + 1
		chars[#chars + 1] = ID_CHARS:sub(digit, digit)
		n = math.floor(n / 36)
	end
	local rnd = {}
	for _ = 1, 4 do
		local digit = math.random(1, 36)
		rnd[#rnd + 1] = ID_CHARS:sub(digit, digit)
	end
	return (prefix or "") .. table.concat(chars):reverse() .. table.concat(rnd)
end

-- Cheap, stable string hash (not cryptographic) for change detection.
function Util.Hash(text)
	local h = 5381
	for i = 1, #text do
		h = (h * 33 + text:byte(i)) % 2147483647
	end
	return h
end

-- "2026-12-24" and "19:30" (local time of this computer) to an epoch, or nil.
function Util.ParseDateTime(dateText, timeText)
	local y, m, d = tostring(dateText or ""):match("^(%d%d%d%d)%-(%d%d?)%-(%d%d?)$")
	local hh, mm = tostring(timeText or ""):match("^(%d%d?):(%d%d)$")
	if not (y and hh) then
		return nil
	end
	y, m, d, hh, mm = tonumber(y), tonumber(m), tonumber(d), tonumber(hh), tonumber(mm)
	if m < 1 or m > 12 or d < 1 or d > 31 or hh > 23 or mm > 59 or y < 2020 or y > 2100 then
		return nil
	end
	local epoch = time({ year = y, month = m, day = d, hour = hh, min = mm, sec = 0 })
	if type(epoch) ~= "number" then
		return nil
	end
	return epoch
end

function Util.FormatDateTime(epoch)
	if type(epoch) ~= "number" or epoch <= 0 then
		return "-"
	end
	return date("%Y-%m-%d %H:%M", epoch)
end

function Util.FormatDate(epoch)
	if type(epoch) ~= "number" or epoch <= 0 then
		return ""
	end
	return date("%Y-%m-%d", epoch)
end

function Util.FormatClock(epoch)
	if type(epoch) ~= "number" or epoch <= 0 then
		return ""
	end
	return date("%H:%M", epoch)
end

-- "in 2h 5m" / "5m ago" style text.
function Util.FormatRelative(seconds)
	local future = seconds >= 0
	seconds = math.abs(seconds)
	local text
	if seconds < 60 then
		text = "less than a minute"
	elseif seconds < 3600 then
		text = ("%dm"):format(math.floor(seconds / 60))
	elseif seconds < 86400 then
		text = ("%dh %dm"):format(math.floor(seconds / 3600), math.floor(seconds % 3600 / 60))
	else
		text = ("%dd %dh"):format(math.floor(seconds / 86400), math.floor(seconds % 86400 / 3600))
	end
	if text == "less than a minute" then
		return future and "in under a minute" or "under a minute ago"
	end
	return future and ("in " .. text) or (text .. " ago")
end
