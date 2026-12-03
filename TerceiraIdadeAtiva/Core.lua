local ADDON, ns = ...

local Config = ns.Config

ns.ADDON = ADDON
ns.version = (C_AddOns and C_AddOns.GetAddOnMetadata and C_AddOns.GetAddOnMetadata(ADDON, "Version")) or "?"
ns.db = nil
-- Runtime-only state; never written to SavedVariables.
ns.state = { loaded = false, loggedIn = false, dbHealthy = false }

local function isSecret(value)
	return issecretvalue ~= nil and issecretvalue(value)
end
ns.IsSecret = isSecret

-- Readable text for any value, without inspecting secrets.
function ns.SafeText(value, fallback)
	if value == nil then
		return fallback or "?"
	elseif isSecret(value) then
		return "<secret>"
	end
	return tostring(value)
end

-- Chat output -------------------------------------------------------------------------

local function emit(text)
	local frame = DEFAULT_CHAT_FRAME
	if frame and frame.AddMessage then
		frame:AddMessage(text)
	else
		print(text)
	end
end

function ns.Print(fmt, ...)
	emit(Config.CHAT_PREFIX .. " " .. (select("#", ...) > 0 and fmt:format(...) or fmt))
end

function ns.Warn(fmt, ...)
	emit(Config.CHAT_PREFIX .. " |cffffb347" .. (select("#", ...) > 0 and fmt:format(...) or fmt) .. "|r")
end

function ns.Error(fmt, ...)
	emit(Config.CHAT_PREFIX .. " |cffff5555" .. (select("#", ...) > 0 and fmt:format(...) or fmt) .. "|r")
end

function ns.IsDebug()
	return ns.db ~= nil and ns.db.settings ~= nil and ns.db.settings.debug == true
end

function ns.Debug(fmt, ...)
	if not ns.IsDebug() then
		return
	end
	emit(Config.CHAT_PREFIX .. " |cff8888ff[debug]|r " .. (select("#", ...) > 0 and fmt:format(...) or fmt))
end

-- Reports an error from our own code: one concise chat line, full detail to the
-- client's error handler (visible with /console scriptErrors 1 or an error addon).
function ns.ReportError(where, err)
	ns.Error("Error in %s: %s", where, ns.SafeText(err))
	local handler = geterrorhandler and geterrorhandler()
	if handler then
		handler(err)
	end
end

-- Calls fn with pcall; returns true plus results, or false after reporting the error.
function ns.SafeCall(where, fn, ...)
	local results = { pcall(fn, ...) }
	if not results[1] then
		ns.ReportError(where, results[2])
		return false
	end
	return unpack(results)
end

-- Events ------------------------------------------------------------------------------

local eventFrame = CreateFrame("Frame")
local handlers = {}

function ns.On(event, handler)
	local list = handlers[event]
	if not list then
		list = {}
		handlers[event] = list
		eventFrame:RegisterEvent(event)
	end
	list[#list + 1] = handler
end

eventFrame:SetScript("OnEvent", function(_, event, ...)
	local list = handlers[event]
	if not list then
		return
	end
	for i = 1, #list do
		local ok, err = pcall(list[i], event, ...)
		if not ok then
			ns.ReportError(event, err)
		end
	end
end)

ns.On("ADDON_LOADED", function(_, name)
	if name ~= ADDON then
		return
	end
	ns.state.loaded = true
	ns.state.dbHealthy = ns.Storage.Initialize()
	ns.Debug("Loaded v%s, schema %s.", ns.version, ns.SafeText(ns.db and ns.db.schemaVersion))
end)

ns.On("PLAYER_LOGIN", function()
	ns.state.loggedIn = true

	local interface = select(4, GetBuildInfo())
	if type(interface) == "number" and interface ~= Config.EXPECTED_INTERFACE then
		ns.Warn("Client interface %d differs from the tested %d. Please report any errors.", interface, Config.EXPECTED_INTERFACE)
	end

	if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then
		local result = C_ChatInfo.RegisterAddonMessagePrefix(Config.COMM_PREFIX)
		ns.state.prefixResult = result
		ns.Debug("RegisterAddonMessagePrefix(%s) = %s", Config.COMM_PREFIX, ns.SafeText(result))
	end

	if not ns.state.dbHealthy then
		ns.Warn("Saved data could not be fully initialised; see the messages above. Type /tia diag for details.")
	end
	ns.Debug("Ready. Type /tia to open the window.")
end)

-- Addon compartment entry (TOC: AddonCompartmentFunc). Must be a global.
function TerceiraIdadeAtiva_OnCompartmentClick()
	if ns.MainWindow then
		ns.MainWindow.Toggle()
	end
end
