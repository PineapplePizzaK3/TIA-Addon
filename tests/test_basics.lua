local T = ...
local Helpers = require("helpers")

local function officerClient()
	local world = Helpers.NewGuild()
	return Helpers.Join(world, "Officer Surname", T.root), world
end

T.test("addon loads and logs in without errors (officer)", function()
	local client = officerClient()
	T.noErrors(client)
	T.eq(client.ns.Permissions.GetState(), "officer", "state")
end)

T.test("Util: names, text cleaning, dates", function()
	local Util = officerClient().ns.Util
	T.eq(Util.NormalizeName("  Bob   Smith "), "bob smith", "normalize spaces")
	T.eq(Util.NormalizeName("Coreander-Shoeberry"), "coreander shoeberry", "Forever hyphen surname")
	T.eq(Util.NormalizeName("Coreander-Shoeberry-70"), "coreander shoeberry", "trailing numeric realm id")
	T.ok(Util.SameCharacter("Bob Smith", "bob smith"), "case")
	T.ok(Util.SameCharacter("Coreander Shoeberry", "Coreander-Shoeberry"), "space vs hyphen")
	T.ok(Util.SameCharacter("Bob", "Bob Smith"), "sender without surname")
	T.falsy(Util.SameCharacter("Bob Jones", "Bob Smith"), "different surname")
	T.falsy(Util.SameCharacter("Rob Smith", "Bob Smith"), "different first name")
	T.eq(Util.CleanText("a|cffff0000red|rb|Hitem:1|h[x]|h|c", 50), "aredb[x]/c", "escape codes stripped")
	T.eq(Util.CleanText("line1\nline2", 50), "line1 line2", "newlines flattened")
	T.eq(Util.CleanText("x\ny\1", 50, true), "x\ny", "newlines kept, other control chars removed")
	T.eq(#Util.CleanText(string.rep("a", 500), 20), 20, "truncated")
	local epoch = Util.ParseDateTime("2026-12-24", "19:30")
	T.ok(epoch, "parse")
	T.eq(Util.FormatDateTime(epoch), "2026-12-24 19:30", "round trip")
	T.eq(Util.ParseDateTime("2026-13-01", "10:00"), nil, "bad month")
	T.eq(Util.ParseDateTime("2026-12-24", "25:00"), nil, "bad hour")
	T.eq(Util.ParseDateTime("garbage", "10:00"), nil, "garbage")
	T.contains(Util.FormatRelative(-7200), "ago", "past")
	T.contains(Util.FormatRelative(7200), "in ", "future")
end)

T.test("Protocol: serializer round trip and limits", function()
	local Protocol = officerClient().ns.Protocol
	local value = { t = "DATA", c = "events", r = { id = "e1", n = 5, flag = true, list = { 1, 2, 3 } } }
	local text = Protocol.Serialize(value)
	local back = Protocol.Deserialize(text)
	T.eq(back.r.id, "e1", "string")
	T.eq(back.r.n, 5, "number")
	T.eq(back.r.flag, true, "boolean")
	T.eq(back.r.list[3], 3, "array")

	T.eq(Protocol.Deserialize("not a table"), nil, "garbage rejected")
	T.eq(Protocol.Deserialize("{{{{{{{{{{{{}}}}}}}}}}}}"), nil, "deep nesting rejected")
	local deep = {}
	local cursor = deep
	for _ = 1, 10 do cursor.x = {}; cursor = cursor.x end
	local ok = pcall(Protocol.Serialize, deep)
	local decoded = ok and Protocol.Deserialize(Protocol.Serialize(deep)) or nil
	T.eq(decoded, nil, "values deeper than the limit never decode")
end)

T.test("Protocol: chunking, out-of-order reassembly, limits", function()
	local Protocol = officerClient().ns.Protocol
	local big = {}
	for i = 1, 40 do big["k" .. i] = string.rep("v", 30) .. i end
	local parts, id = Protocol.Encode(big)
	T.ok(parts and #parts > 1, "needs several chunks")
	for _, part in ipairs(parts) do
		T.ok(#part <= 255, "every part fits an addon message")
	end
	local assembler = Protocol.NewAssembler()
	local body
	for index = #parts, 1, -1 do
		local result, reason = assembler:Add("Someone Surname", parts[index], 100)
		if index > 1 then T.eq(reason, "partial", "partial until the last chunk") else body = result end
	end
	T.ok(body, "reassembled")
	T.eq(Protocol.Deserialize(body).k7, string.rep("v", 30) .. 7, "content intact")
	T.ok(id and #id == 8, "message id")

	local tooBig = {}
	for i = 1, 200 do tooBig["k" .. i] = string.rep("z", 60) end
	local refused, reason = Protocol.Encode(tooBig)
	T.eq(refused, nil, "oversized message refused")
	T.ok(reason, "with a reason")
end)

T.test("Protocol: assembler expiry and per-sender cap", function()
	local Protocol = officerClient().ns.Protocol
	local parts = Protocol.Encode({ blob = string.rep("x", 600) }, "aaaaaaaa")
	T.ok(#parts >= 3, "multi-part")
	local assembler = Protocol.NewAssembler()
	assembler:Add("A Surname", parts[1], 0)
	local result, reason = assembler:Add("A Surname", parts[2], 1000)
	T.eq(result, nil, "late chunk does not complete an expired buffer")
	T.eq(reason, "partial", "starts a new buffer")
	for n = 1, 6 do
		local p = Protocol.Encode({ blob = string.rep("x", 600) }, ("id%06d"):format(n))
		local _, why = assembler:Add("Spammer Surname", p[1], 2000)
		if n > Protocol.MAX_BUFFERS_PER_SENDER then
			T.eq(why, "too many partial messages", "buffer cap")
		end
	end
end)

T.test("Protocol: envelope and message validation", function()
	local Protocol = officerClient().ns.Protocol
	T.eq(Protocol.ParseEnvelope("S1|abcdefgh|2|1|x"), nil, "index above total")
	T.eq(Protocol.ParseEnvelope("S1|abc|1|1|x"), nil, "short id")
	T.eq(Protocol.ParseEnvelope("XX|abcdefgh|1|1|x"), nil, "wrong tag")
	T.eq(Protocol.ParseEnvelope(string.rep("a", 300)), nil, "too long")
	T.ok(Protocol.ParseEnvelope("S1|abcdefgh|1|1|x"), "valid")
	T.eq(Protocol.ValidateMessage({ t = "WAT" }), nil, "unknown type")
	T.eq(Protocol.ValidateMessage({ t = "HELLO", v = 1, d = { events = 5 } }), nil, "digest must be a string")
	T.ok(Protocol.ValidateMessage({ t = "HELLO", v = 1, d = { events = "1:2" } }), "valid HELLO")
	T.eq(Protocol.ValidateMessage({ t = "REQ", c = "events", ids = { "a" } }) ~= nil, true, "valid REQ")
end)
