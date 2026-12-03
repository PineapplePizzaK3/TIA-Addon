local _, ns = ...

-- Minimap quick access: the saved settings of the minimap button and the geometry of its
-- position. Logic only; the button itself is UI/MinimapButton.lua. Everything is local to this
-- computer (ns.db.settings.minimap = { hide, angle }) and never synced.
--
-- Position: the button sits on a circle around the minimap centre. `angle` is in degrees,
-- 0 = right, 90 = above, 180 = left, 270 = below (the usual maths direction), and the distance
-- from the centre is half the minimap width plus the radiusOffset token from UI/Layout.lua.
local MinimapIcon = {}
ns.MinimapIcon = MinimapIcon

local function layout()
	return ns.Layout.settings.minimap
end

local function normalize(angle)
	return angle % 360
end

local function usableNumber(value)
	if type(value) ~= "number" or ns.IsSecret(value) or value ~= value or value == math.huge or value == -math.huge then
		return nil
	end
	return value
end

local function stored()
	local settings = ns.db and ns.db.settings
	if type(settings) ~= "table" then
		return nil
	end
	if type(settings.minimap) ~= "table" then
		settings.minimap = { hide = false, angle = layout().defaultAngle }
	end
	return settings.minimap
end

-- Current settings with every value checked (hand-edited saved data cannot break the button).
function MinimapIcon.Get()
	local saved = stored() or {}
	local angle = usableNumber(saved.angle)
	return {
		hide = saved.hide == true,
		angle = normalize(angle or layout().defaultAngle),
	}
end

function MinimapIcon.IsHidden()
	return MinimapIcon.Get().hide
end

-- Each setter returns true, or false and a reason.
function MinimapIcon.SetHidden(hide)
	local saved = stored()
	if not saved then
		return false, "Saved data is not ready yet."
	end
	if type(hide) ~= "boolean" then
		return false, "hide must be true or false."
	end
	saved.hide = hide
	return true
end

function MinimapIcon.SetAngle(angle)
	local saved = stored()
	if not saved then
		return false, "Saved data is not ready yet."
	end
	angle = usableNumber(tonumber(angle))
	if not angle then
		return false, "The angle must be a number."
	end
	saved.angle = normalize(angle)
	return true
end

-- Shows the button again at its default place.
function MinimapIcon.Reset()
	local saved = stored()
	if not saved then
		return false, "Saved data is not ready yet."
	end
	saved.hide = false
	saved.angle = layout().defaultAngle
	return true
end

-- Geometry (pure) ---------------------------------------------------------------------------------

-- Angle in degrees [0, 360) of the point (x, y) seen from (centerX, centerY).
function MinimapIcon.AngleFromPoint(x, y, centerX, centerY)
	return normalize(math.deg(math.atan2(y - centerY, x - centerX)))
end

-- Offset of the button centre from the minimap centre.
function MinimapIcon.OffsetFor(angle, radius)
	local radians = math.rad(angle)
	return math.cos(radians) * radius, math.sin(radians) * radius
end

-- Distance from the minimap centre to the button centre. minimapWidth is what the game reports
-- for the Minimap frame; without a usable number the fallbackRadius token is used.
function MinimapIcon.RadiusFor(minimapWidth)
	local width = usableNumber(minimapWidth)
	if width and width > 0 then
		return width / 2 + layout().radiusOffset
	end
	return layout().fallbackRadius
end

-- Text -----------------------------------------------------------------------------------------------

local function plainFunction(owner, name)
	return type(owner) == "table" and type(owner[name]) == "function"
end

-- What the client offers for the addon compartment (README section 15). Nothing here calls it:
-- the entry itself comes from the TOC directives.
function MinimapIcon.CompartmentStatus()
	local frame = AddonCompartmentFrame
	if type(frame) ~= "table" then
		return "AddonCompartmentFrame missing (the entry from the TOC cannot appear)"
	end
	return ("AddonCompartmentFrame present, RegisterAddon %s"):format(plainFunction(frame, "RegisterAddon") and "present" or "missing")
end

function MinimapIcon.StatusLine()
	local settings = MinimapIcon.Get()
	local button = ns.MinimapButton and ns.MinimapButton.State() or "not loaded"
	return ("Minimap button: %s, angle %d, %s. %s."):format(
		settings.hide and "hidden by setting" or "shown by setting",
		math.floor(settings.angle + 0.5) % 360,
		button,
		MinimapIcon.CompartmentStatus()
	)
end
