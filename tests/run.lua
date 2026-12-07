-- Offline test runner: lua5.1 tests/run.lua [filter]
-- Run from the repository root. Needs only a plain Lua 5.1 interpreter.
local root = arg[0]:match("^(.*)/tests/run%.lua$") or "."
package.path = root .. "/tests/?.lua;" .. package.path

local T = { root = root, cases = {}, failures = 0, passes = 0 }

function T.test(name, fn)
	T.cases[#T.cases + 1] = { name = name, fn = fn, suite = T.suite }
end

local function fail(message, level)
	error(message, (level or 1) + 1)
end

function T.eq(actual, expected, label)
	if actual ~= expected then
		fail(("%s: expected %s, got %s"):format(label or "value", tostring(expected), tostring(actual)), 2)
	end
end

function T.ok(value, label)
	if not value then
		fail((label or "expected a true value") .. " (got " .. tostring(value) .. ")", 2)
	end
end

function T.falsy(value, label)
	if value then
		fail((label or "expected a false value") .. " (got " .. tostring(value) .. ")", 2)
	end
end

function T.contains(text, needle, label)
	if type(text) ~= "string" or not text:find(needle, 1, true) then
		fail(("%s: %q does not contain %q"):format(label or "text", tostring(text), needle), 2)
	end
end

function T.noErrors(client)
	local errors = client:ChatErrors()
	if #errors > 0 then
		fail("addon reported errors:\n  " .. table.concat(errors, "\n  "), 2)
	end
	if client.lastError then
		fail("error handler was called: " .. tostring(client.lastError), 2)
	end
end

local suites = {
	"test_basics", "test_storage", "test_collections", "test_sync", "test_sync_transport", "test_gossip", "test_services", "test_recruitment", "test_ui", "test_layout", "test_targetalert", "test_minimap", "test_dropdown", "test_professions", "test_bounds", "test_layer", "test_lfg",
}
local filter = arg[1]
local seed = tonumber(os.getenv("TIA_TEST_SEED") or "") or 1
for _, suite in ipairs(suites) do
	T.suite = suite
	local chunk = assert(loadfile(root .. "/tests/" .. suite .. ".lua"))
	chunk(T)
end

for _, case in ipairs(T.cases) do
	if not filter or (case.suite .. " " .. case.name):find(filter, 1, true) then
		math.randomseed(seed)
		local ok, err = pcall(case.fn)
		if ok then
			T.passes = T.passes + 1
		else
			T.failures = T.failures + 1
			print(("FAIL  %s / %s\n      %s"):format(case.suite, case.name, tostring(err)))
		end
	end
end
print(("%d passed, %d failed"):format(T.passes, T.failures))
os.exit(T.failures == 0 and 0 or 1)
