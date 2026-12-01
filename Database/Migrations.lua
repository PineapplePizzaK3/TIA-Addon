local _, ns = ...

local Migrations = {}
ns.Migrations = Migrations

-- steps[n] upgrades a database from schema n - 1 to schema n. Each step must be safe to
-- run on partially filled data. Schema 1 is the first release, so there are none yet.
local steps = {}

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
