local _, ns = ...

local Migrations = {}
ns.Migrations = Migrations

-- steps[n] upgrades a database from schema n - 1 to schema n. Each step must be safe to
-- run on partially filled data.
local steps = {}

-- Schema 2: synced records carry updatedAt/updatedBy, and single-record settings move to
-- `shared`. The seeded templates and the Phase 1 recruitment config keep updatedAt = 0 so
-- any real edit from anyone replaces them.
steps[2] = function(db)
	if type(db.shared) ~= "table" then
		db.shared = {}
	end
	for _, key in ipairs({ "guildSettings", "recruitmentConfig", "recruitmentSession" }) do
		if type(db.shared[key]) ~= "table" then
			db.shared[key] = {}
		end
	end

	if type(db.recruitment) ~= "table" then
		db.recruitment = {}
	end
	local old = db.recruitment.config
	if type(old) == "table" and db.shared.recruitmentConfig.main == nil then
		local defaults = ns.Defaults.RecruitmentConfig()
		local interval = tonumber(old.intervalMinutes) or defaults.intervalMinutes
		local perHour = tonumber(old.maxPerHour) or defaults.maxPerHour
		db.shared.recruitmentConfig.main = {
			id = "main",
			autoSendAllowed = false,
			autoStartOnLogin = old.autoStartOnLogin == true,
			channelName = type(old.channelName) == "string" and old.channelName or "",
			intervalMinutes = math.max(10, math.min(240, math.floor(interval))),
			maxPerHour = math.max(1, math.min(6, math.floor(perHour))),
			rotation = old.rotation == "random" and "random" or "sequential",
			updatedAt = 0,
			updatedBy = "default",
		}
	end
	db.recruitment.config = nil

	if type(db.recruitment.templates) ~= "table" then
		db.recruitment.templates = {}
	end
	for id, template in pairs(db.recruitment.templates) do
		if type(template) == "table" then
			template.id = template.id or id
			template.updatedAt = tonumber(template.updatedAt) or 0
			template.updatedBy = type(template.updatedBy) == "string" and template.updatedBy or "default"
		else
			db.recruitment.templates[id] = nil
		end
	end

	if type(db.sync) ~= "table" then
		db.sync = {}
	end
end

-- Returns ok, message. Leaves the data untouched when it comes from a newer version.
function Migrations.Run(db)
	local target = ns.Config.SCHEMA_VERSION
	local current = tonumber(db.schemaVersion) or 0

	if current > target then
		return false, ("Saved data uses schema %d but this version only knows %d. "
			.. "Update the addon; your data was left untouched."):format(current, target)
	end

	for version = current + 1, target do
		local step = steps[version]
		if step then
			local ok, err = pcall(step, db)
			if not ok then
				return false, ("Migration to schema %d failed: %s"):format(version, ns.SafeText(err))
			end
			ns.Debug("Migrated saved data to schema %d.", version)
		end
		db.schemaVersion = version
	end
	return true
end
