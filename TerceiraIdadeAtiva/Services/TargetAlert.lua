local _, ns = ...

-- Enemy target alert: warns (message + sound) when a hostile PLAYER targets you.
-- Logic only; the on-screen message is UI/TargetAlertFrame.lua and the settings are in the
-- Settings tab (Modules/Settings.lua). Nothing here is sent to chat or to other players.
--
-- Detection (README section 14): UNIT_TARGET and NAME_PLATE_UNIT_ADDED/REMOVED tell us which
-- unit tokens to look at, and a light poll over the known nameplates, "target" and "focus"
-- covers the case where the game does not fire UNIT_TARGET for those tokens (unverified).
-- A unit alerts when: UnitIsUnit(unit.."target", "player") and UnitIsPlayer(unit) and the unit
-- is hostile. Every game answer is checked with issecretvalue and every call is wrapped in
-- pcall, so Midnight "secret values" or a restricted map can only make us skip, never error.
local Config = ns.Config

local TargetAlert = {}
ns.TargetAlert = TargetAlert

-- Sounds: keys of the SOUNDKIT table (Blizzard_SharedXML SoundKitConstants.lua) and the numeric
-- ids they have there, used only when the SOUNDKIT global is missing.
TargetAlert.SOUNDS = {
	{ key = "RAID_WARNING", label = "Raid warning", fallbackId = 8959 },
	{ key = "READY_CHECK", label = "Ready check", fallbackId = 8960 },
	{ key = "ALARM_CLOCK_WARNING_3", label = "Alarm clock", fallbackId = 12889 },
}

-- Second argument of PlaySound. Blizzard's own UI passes "SFX"; the other names are the usual
-- sound channels and are unverified on Forever (a failure falls back to "SFX", then to none).
TargetAlert.CHANNELS = {
	{ key = "SFX", label = "Effects (SFX)" },
	{ key = "Master", label = "Master" },
	{ key = "Dialog", label = "Dialog" },
	{ key = "Ambience", label = "Ambience" },
}

TargetAlert.ZONE_FILTERS = {
	{ key = "off", label = "Nowhere (always alert)" },
	{ key = "sanctuary", label = "Sanctuary zones" },
	{ key = "friendly", label = "Sanctuary and friendly territory" },
}

local VALID = {}
local function indexKeys(name, list)
	VALID[name] = {}
	for _, item in ipairs(list) do
		VALID[name][item.key] = true
	end
end
indexKeys("soundKey", TargetAlert.SOUNDS)
indexKeys("channel", TargetAlert.CHANNELS)
indexKeys("zoneFilter", TargetAlert.ZONE_FILTERS)

local DEFAULT_NAME = "Jogador desconhecido"

-- State that is never saved ------------------------------------------------------------------------
local inLoading = false
local tracked = {}      -- unit token -> source key of the player we last saw targeting us
local plates = {}       -- nameplate unit tokens currently on screen
local lastAlertAt = {}  -- source key -> GetTime() of its last alert
local lastSoundAt
local zoneCache = {}
local counters = { alerts = 0, unknown = 0, suppressed = 0 }

-- Secret-safe helpers ----------------------------------------------------------------------------------

local function isSecret(value)
	return ns.IsSecret(value)
end

local function plainBoolean(value)
	if value == nil or isSecret(value) or type(value) ~= "boolean" then
		return nil
	end
	return value
end

local function plainString(value)
	if type(value) ~= "string" or isSecret(value) then
		return nil
	end
	return value
end

local function callBoolean(fn, ...)
	if type(fn) ~= "function" then
		return nil
	end
	local ok, value = pcall(fn, ...)
	if not ok then
		return nil
	end
	return plainBoolean(value)
end

-- Settings ----------------------------------------------------------------------------------------------

local function clamp(value, limits, fallback)
	value = tonumber(value)
	if not value or value ~= value then
		return fallback
	end
	return math.max(limits[1], math.min(limits[2], value))
end

local defaultsCache
local function alertDefaults()
	if not defaultsCache then
		defaultsCache = ns.Defaults.Get().settings.alert
	end
	return defaultsCache
end

local function stored()
	local settings = ns.db and ns.db.settings
	if type(settings) ~= "table" then
		return nil
	end
	if type(settings.alert) ~= "table" then
		settings.alert = ns.Util.Copy(alertDefaults())
	end
	return settings.alert
end

-- Current settings with every value checked (hand-edited saved data cannot break the alert).
function TargetAlert.Get()
	local defaults = alertDefaults()
	local saved = stored() or defaults
	local out = {
		enabled = saved.enabled ~= false,
		sound = saved.sound ~= false,
		cooldownSeconds = clamp(saved.cooldownSeconds, Config.ALERT.COOLDOWN_LIMITS, defaults.cooldownSeconds),
		durationSeconds = clamp(saved.durationSeconds, Config.ALERT.DURATION_LIMITS, defaults.durationSeconds),
	}
	for _, name in ipairs({ "soundKey", "channel", "zoneFilter" }) do
		out[name] = VALID[name][saved[name]] and saved[name] or defaults[name]
	end
	return out
end

-- Returns true, or false and a reason.
function TargetAlert.Set(name, value)
	local saved = stored()
	if not saved then
		return false, "Saved data is not ready yet."
	end
	if name == "enabled" or name == "sound" then
		if type(value) ~= "boolean" then
			return false, name .. " must be on or off."
		end
	elseif name == "cooldownSeconds" then
		value = tonumber(value)
		local limits = Config.ALERT.COOLDOWN_LIMITS
		if not value or value < limits[1] or value > limits[2] then
			return false, ("Cooldown must be between %d and %d seconds."):format(limits[1], limits[2])
		end
	elseif name == "durationSeconds" then
		value = tonumber(value)
		local limits = Config.ALERT.DURATION_LIMITS
		if not value or value < limits[1] or value > limits[2] then
			return false, ("Duration must be between %d and %d seconds."):format(limits[1], limits[2])
		end
	elseif VALID[name] then
		if not VALID[name][value] then
			return false, "Unknown " .. name .. "."
		end
	else
		return false, "Unknown setting " .. tostring(name) .. "."
	end
	saved[name] = value
	zoneCache = {}
	return true
end

function TargetAlert.IsEnabled()
	return TargetAlert.Get().enabled
end

-- Availability ------------------------------------------------------------------------------------------

-- Lists the game functions the alert needs and which of them this client does not have.
function TargetAlert.Availability()
	local missing = {}
	local function need(name, present)
		if not present then
			missing[#missing + 1] = name
		end
	end
	need("UnitIsUnit", type(UnitIsUnit) == "function")
	need("UnitIsPlayer", type(UnitIsPlayer) == "function")
	need("UnitExists", type(UnitExists) == "function")
	need("UnitLevel", type(UnitLevel) == "function")
	need("UnitName", type(UnitName) == "function")
	need("UnitIsEnemy or UnitCanAttack", type(UnitIsEnemy) == "function" or type(UnitCanAttack) == "function")
	return { ok = #missing == 0, missing = missing }
end

-- Reading a unit ----------------------------------------------------------------------------------------

local function isWatchedUnit(unit)
	if type(unit) ~= "string" or isSecret(unit) then
		return false
	end
	return unit == "target" or unit == "focus" or unit == "mouseover" or unit:match("^nameplate%d+$") ~= nil
end

local function isHostile(unit)
	local enemy = callBoolean(UnitIsEnemy, unit, "player")
	if enemy == true then
		return true
	end
	local attackable = callBoolean(UnitCanAttack, "player", unit)
	if attackable == true then
		return callBoolean(UnitIsFriend, "player", unit) ~= true
	end
	return false
end

local function unitName(unit)
	local name
	if NameUtil and NameUtil.GetUnmodifiedUnitFullName then
		local ok, value = pcall(NameUtil.GetUnmodifiedUnitFullName, unit)
		name = ok and plainString(value) or nil
	end
	if not name or name == "" then
		local ok, value = pcall(UnitName, unit)
		name = ok and plainString(value) or nil
	end
	if name then
		name = ns.Util.CleanText(name, 40)
	end
	if not name or name == "" then
		return nil
	end
	return name
end

local function unitLevelText(unit)
	local ok, level = pcall(UnitLevel, unit)
	if ok and type(level) == "number" and not isSecret(level) and level == level and level > 0 then
		return tostring(math.floor(level))
	end
	return "??"
end

local function sourceKey(unit)
	if type(UnitGUID) == "function" then
		local ok, guid = pcall(UnitGUID, unit)
		guid = ok and plainString(guid) or nil
		if guid and guid ~= "" then
			return guid
		end
	end
	return nil
end

-- Returns "targeting", info | "not" | "unknown". "unknown" means the game would not tell us
-- (secret value, missing API, error); callers treat it as "do nothing".
local function evaluate(unit)
	local exists = callBoolean(UnitExists, unit)
	if exists == nil then
		return "unknown"
	elseif exists == false then
		return "not"
	end

	local targetsMe = callBoolean(UnitIsUnit, unit .. "target", "player")
	if targetsMe == nil then
		return "unknown"
	elseif targetsMe == false then
		return "not"
	end

	local isPlayer = callBoolean(UnitIsPlayer, unit)
	if isPlayer == nil then
		return "unknown"
	elseif isPlayer == false then
		return "not"
	end

	if not isHostile(unit) then
		return "not"
	end

	local name = unitName(unit)
	local key = sourceKey(unit) or (name and ("name:" .. name:lower())) or ("unit:" .. unit)
	return "targeting", { key = key, name = name or DEFAULT_NAME, level = unitLevelText(unit) }
end

-- Message and sound -------------------------------------------------------------------------------------

function TargetAlert.FormatMessage(name, level)
	local format = ns.Layout.settings.alert.format
	local text = format:gsub("{name}", function()
		return name
	end)
	text = text:gsub("{level}", function()
		return level
	end)
	return text
end

local function soundId(key)
	if SOUNDKIT and type(SOUNDKIT[key]) == "number" then
		return SOUNDKIT[key]
	end
	for _, sound in ipairs(TargetAlert.SOUNDS) do
		if sound.key == key then
			return sound.fallbackId
		end
	end
	return nil
end

-- Plays the chosen sound. Returns true when the game accepted it.
function TargetAlert.PlaySound(settings)
	settings = settings or TargetAlert.Get()
	if not settings.sound then
		return false
	end
	local id = soundId(settings.soundKey)
	if not id or type(PlaySound) ~= "function" then
		ns.Debug("Alert sound unavailable (PlaySound or sound id missing).")
		return false
	end
	local attempts = { settings.channel }
	if settings.channel ~= "SFX" then
		attempts[#attempts + 1] = "SFX"
	end
	attempts[#attempts + 1] = false
	for _, channel in ipairs(attempts) do
		local ok, played
		if channel then
			ok, played = pcall(PlaySound, id, channel)
		else
			ok, played = pcall(PlaySound, id)
		end
		if ok and played ~= false then
			return true
		end
		ns.Debug("PlaySound(%s, %s) was refused: %s", id, channel or "default", ns.SafeText(played))
	end
	return false
end

local function show(text, settings)
	if ns.TargetAlertFrame then
		ns.TargetAlertFrame.Show(text, settings.durationSeconds)
	end
end

-- The kind of area the player is in ("sanctuary", "friendly", ... or nil). Looked up at most
-- once per game frame because the poll asks once per nameplate.
local function zoneType()
	local now = GetTime()
	if zoneCache.at == now then
		return zoneCache.value
	end
	local pvpType
	if C_PvP and C_PvP.GetZonePVPInfo then
		local ok, value = pcall(C_PvP.GetZonePVPInfo)
		pvpType = ok and plainString(value) or nil
	end
	if pvpType == nil and callBoolean(UnitIsPVPSanctuary, "player") == true then
		pvpType = "sanctuary"
	end
	zoneCache = { at = now, value = pvpType }
	return pvpType
end

-- When the alert must stay quiet. Returns a short reason, or nil.
function TargetAlert.QuietReason(settings)
	settings = settings or TargetAlert.Get()
	if not settings.enabled then
		return "off"
	end
	if inLoading then
		return "loading"
	end
	if callBoolean(UnitIsDeadOrGhost, "player") == true then
		return "dead"
	end
	if settings.zoneFilter ~= "off" then
		local pvpType = zoneType()
		if pvpType == "sanctuary" or (settings.zoneFilter == "friendly" and pvpType == "friendly") then
			return "zone"
		end
	end
	return nil
end

local function pruneCooldowns(now, cooldown)
	local count = 0
	for _ in pairs(lastAlertAt) do
		count = count + 1
	end
	if count < 100 then
		return
	end
	for key, at in pairs(lastAlertAt) do
		if now - at >= cooldown then
			lastAlertAt[key] = nil
		end
	end
end

-- Raises the alert for a source unless that same source alerted within the cooldown.
local function raise(info, settings)
	local now = GetTime()
	local last = lastAlertAt[info.key]
	if last and now - last < settings.cooldownSeconds then
		counters.suppressed = counters.suppressed + 1
		return false
	end
	pruneCooldowns(now, settings.cooldownSeconds)
	lastAlertAt[info.key] = now
	counters.alerts = counters.alerts + 1

	show(TargetAlert.FormatMessage(info.name, info.level), settings)
	if not lastSoundAt or now - lastSoundAt >= Config.ALERT.SOUND_GAP_SECONDS then
		lastSoundAt = now
		TargetAlert.PlaySound(settings)
	end
	ns.Debug("Enemy target alert: %s (level %s).", info.name, info.level)
	return true
end

-- Looks at one unit token and alerts when it has just started targeting the player.
function TargetAlert.CheckUnit(unit)
	if not isWatchedUnit(unit) then
		return
	end
	local settings = TargetAlert.Get()
	if not settings.enabled or inLoading then
		tracked[unit] = nil
		return
	end
	local status, info = evaluate(unit)
	if status == "targeting" then
		if TargetAlert.QuietReason(settings) then
			tracked[unit] = nil
		elseif tracked[unit] ~= info.key then
			tracked[unit] = info.key
			raise(info, settings)
		end
	elseif status == "not" then
		tracked[unit] = nil
	else
		counters.unknown = counters.unknown + 1
	end
end

-- Shows a sample alert (and plays the sound) regardless of the on/off switch.
function TargetAlert.Test()
	local settings = TargetAlert.Get()
	show(TargetAlert.FormatMessage("Jogador Teste", "60"), settings)
	local played = TargetAlert.PlaySound(settings)
	return true, played
end

function TargetAlert.GetCounters()
	return counters
end

-- Forgets what the unit tokens pointed at (they change at loading screens).
function TargetAlert.Reset()
	tracked, plates, lastAlertAt, lastSoundAt, zoneCache = {}, {}, {}, nil, {}
end

function TargetAlert.StatusLine()
	local settings = TargetAlert.Get()
	local availability = TargetAlert.Availability()
	local parts = {
		settings.enabled and "on" or "off",
		"sound " .. (settings.sound and "on" or "off"),
		("cooldown %ds"):format(settings.cooldownSeconds),
		("duration %ds"):format(settings.durationSeconds),
	}
	local line = "Enemy target alert: " .. table.concat(parts, ", ") .. "."
	if not availability.ok then
		line = line .. " Missing game functions: " .. table.concat(availability.missing, ", ") .. "."
	end
	return line
end

-- Events ------------------------------------------------------------------------------------------------

ns.On("UNIT_TARGET", function(_, unit)
	if isWatchedUnit(unit) then
		TargetAlert.CheckUnit(unit)
	end
end)

ns.On("NAME_PLATE_UNIT_ADDED", function(_, unit)
	if isWatchedUnit(unit) then
		plates[unit] = true
		TargetAlert.CheckUnit(unit)
	end
end)

ns.On("NAME_PLATE_UNIT_REMOVED", function(_, unit)
	if type(unit) == "string" and not isSecret(unit) then
		plates[unit] = nil
		tracked[unit] = nil
	end
end)

ns.On("LOADING_SCREEN_ENABLED", function()
	inLoading = true
	TargetAlert.Reset()
	if ns.TargetAlertFrame then
		ns.TargetAlertFrame.Hide()
	end
end)

ns.On("LOADING_SCREEN_DISABLED", function()
	inLoading = false
end)

ns.On("PLAYER_ENTERING_WORLD", function()
	inLoading = false
end)

local function poll()
	if not TargetAlert.IsEnabled() or inLoading then
		return
	end
	for unit in pairs(plates) do
		TargetAlert.CheckUnit(unit)
	end
	TargetAlert.CheckUnit("target")
	TargetAlert.CheckUnit("focus")
end

ns.On("PLAYER_LOGIN", function()
	C_Timer.NewTicker(Config.ALERT.POLL_SECONDS, function()
		local ok, err = pcall(poll)
		if not ok then
			ns.Debug("Enemy target alert poll failed: %s", ns.SafeText(err))
		end
	end)
	local availability = TargetAlert.Availability()
	if not availability.ok then
		ns.Warn("Enemy target alert is unavailable: this client lacks %s.", table.concat(availability.missing, ", "))
	end
end)
