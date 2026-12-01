local _, ns = ...

local Storage = {}
ns.Storage = Storage

local SAVED_VARIABLE = "TerceiraIdadeAtivaDB"

local function copy(value)
	if type(value) ~= "table" then
		return value
	end
	local out = {}
	for k, v in pairs(value) do
		out[k] = copy(v)
	end
	return out
end

-- Adds missing keys from defaults and replaces values whose type is wrong.
-- Recurses only into tables that have keys in the defaults; empty default tables are
-- collections whose entries belong to the user. Returns the number of repaired values.
local function mergeDefaults(target, defaults, path, repaired)
	for key, default in pairs(defaults) do
		local value = target[key]
		if value == nil then
			target[key] = copy(default)
		elseif type(value) ~= type(default) then
			target[key] = copy(default)
			repaired[#repaired + 1] = path .. tostring(key)
		elseif type(default) == "table" and next(default) ~= nil then
			mergeDefaults(value, default, path .. tostring(key) .. ".", repaired)
		end
	end
end

local function createFresh()
	local db = ns.Defaults.Get()
	db.createdAt = time()
	db.recruitment.templates = ns.Defaults.SeedRecruitmentTemplates()
	return db
end

-- Loads, migrates and validates the SavedVariables. Returns true when the data is
-- fully usable. Never wipes existing data except when it is not a table at all.
function Storage.Initialize()
	local healthy = true
	local db = _G[SAVED_VARIABLE]

	if db == nil then
		db = createFresh()
		ns.Debug("Created new saved data (schema %d).", db.schemaVersion)
	elseif type(db) ~= "table" then
		ns.Warn("Saved data was unreadable (%s) and has been reset.", type(db))
		db = createFresh()
		healthy = false
	else
		local ok, message = ns.Migrations.Run(db)
		if not ok then
			ns.Error(message)
			healthy = false
		end

		-- Data from a newer version may use shapes we do not know; do not "repair" it.
		if (tonumber(db.schemaVersion) or 0) <= ns.Config.SCHEMA_VERSION then
			local repaired = {}
			mergeDefaults(db, ns.Defaults.Get(), "", repaired)
			if #repaired > 0 then
				ns.Warn("Reset %d invalid saved value(s) to defaults: %s", #repaired, table.concat(repaired, ", ", 1, math.min(#repaired, 5)))
			end
		end
	end

	_G[SAVED_VARIABLE] = db
	ns.db = db
	return healthy
end

function Storage.GetWindowPosition()
	local window = ns.db and ns.db.settings and ns.db.settings.window
	if type(window) ~= "table" then
		return "CENTER", "CENTER", 0, 0
	end
	local point = type(window.point) == "string" and window.point or "CENTER"
	local relativePoint = type(window.relativePoint) == "string" and window.relativePoint or "CENTER"
	return point, relativePoint, tonumber(window.x) or 0, tonumber(window.y) or 0
end

function Storage.SetWindowPosition(point, relativePoint, x, y)
	if not (ns.db and ns.db.settings) then
		return
	end
	ns.db.settings.window = {
		point = point or "CENTER",
		relativePoint = relativePoint or "CENTER",
		x = math.floor((x or 0) + 0.5),
		y = math.floor((y or 0) + 0.5),
	}
end

function Storage.ResetWindowPosition()
	Storage.SetWindowPosition("CENTER", "CENTER", 0, 0)
end
