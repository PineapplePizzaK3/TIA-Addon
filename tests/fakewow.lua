-- Offline fake of the parts of the WoW client this addon touches.
--
-- This is a TEST DOUBLE written from the README compatibility notes, not the real game:
-- passing tests prove the addon logic, not that Forever behaves this way. Widgets are strict
-- on purpose: calling a widget method that is not listed in WIDGET_METHODS raises an error,
-- so a new (unverified) API use cannot slip in unnoticed.
--
-- A World holds the shared clock, the guild roster and the "network"; each Client is one
-- player's game with its own Lua environment, loaded addon files and SavedVariables.

local FakeWoW = {}

local EPOCH = 1750000000
local START = 1000

-- Widget API -------------------------------------------------------------------------------------

-- Methods that exist and do nothing observable for tests.
local NOOP_METHODS = [[
SetPoint ClearAllPoints SetSize SetWidth SetHeight SetFrameStrata SetToplevel SetClampedToScreen
SetMovable EnableMouse RegisterForDrag StartMoving StopMovingOrSizing SetBackdrop SetBackdropColor
SetBackdropBorderColor SetTextColor SetJustifyH SetJustifyV SetAllPoints SetOwner
AddLine SetFontObject SetAutoFocus SetTextInsets SetMultiLine SetMaxLetters SetClipsChildren
EnableMouseWheel SetFocus ClearFocus HighlightText SetCursorPosition SetNumeric SetVerticalScroll
SetScrollChild SetHeightPixels SetFrameLevel SetEnabled
SetNonSpaceWrap SetShown SetPropagateKeyboardInput SetHitRectInsets SetID SetParent SetTexCoord
EnableKeyboard
]]

local function split(list)
	local set = {}
	for word in list:gmatch("%S+") do
		set[word] = true
	end
	return set
end

local NOOP = split(NOOP_METHODS)

local Frame = {}
Frame.__index = Frame

local function register(world, widget)
	world.widgets[#world.widgets + 1] = widget
end

function Frame:new(world, kind, name, parent)
	local widget = setmetatable({
		_world = world, _kind = kind, _name = name, _parent = parent,
		_shown = true, _text = "", _scripts = {}, _events = {}, _points = 0, _checked = false,
	}, Frame)
	register(world, widget)
	return widget
end

function Frame:SetText(text) self._text = text == nil and "" or tostring(text) end
function Frame:GetText() return self._text end
function Frame:GetNumber() return tonumber(self._text) or 0 end
function Frame:SetScript(name, fn) self._scripts[name] = fn end
function Frame:GetScript(name) return self._scripts[name] end
function Frame:HookScript(name, fn) self._scripts[name] = fn end
function Frame:Show()
	local was = self._shown
	self._shown = true
	if not was and self._scripts.OnShow then self._scripts.OnShow(self) end
end
function Frame:Hide()
	local was = self._shown
	self._shown = false
	if was and self._scripts.OnHide then self._scripts.OnHide(self) end
end
function Frame:IsShown() return self._shown end
function Frame:IsVisible()
	local f = self
	while f do
		if not f._shown then return false end
		f = f._parent
	end
	return true
end
function Frame:SetAlpha(value) self._alpha = value end
function Frame:GetAlpha() return self._alpha or 1 end
function Frame:RegisterEvent(event)
	if self._client and self._client.unknownEvents and self._client.unknownEvents[event] then
		error("fake client: unknown event " .. tostring(event), 0)
	end
	self._events[event] = true
end
function Frame:UnregisterEvent(event) self._events[event] = nil end
function Frame:RegisterForClicks() end
function Frame:GetPoint() return "CENTER", nil, "CENTER", 0, 0 end
function Frame:SetPoint(...)
	self._points = self._points + 1
	self._lastPoint = { ... }
end
-- A path listed in client.missingTextures does not exist: SetTexture leaves no texture behind
-- (what GetTexture answers for a missing file is unverified on Forever; the addon checks both).
function Frame:SetTexture(path)
	local client = self._client
	if client and client.missingTextures and client.missingTextures[path] then
		self._texture = nil
		return
	end
	self._texture = path
end
function Frame:GetTexture() return self._texture end
function Frame:SetAtlas(name)
	local client = self._client
	if client and client.atlasFails then
		error("fake client: SetAtlas refused", 0)
	end
	self._atlas = name
end
function Frame:SetColorTexture(r, g, b, a) self._color = { r, g, b, a } end
function Frame:SetDesaturated(value) self._desaturated = value end
function Frame:SetVertexColor(r, g, b, a) self._vertex = { r, g, b, a } end
function Frame:IsTruncated() return self._width ~= nil and (6 * #self._text) > self._width end
function Frame:SetFont(file, size, flags) self._font = { file, size, flags } end
function Frame:SetWordWrap(value) self._wordWrap = value end
function Frame:SetMaxLines(value) self._maxLines = value end
function Frame:SetMask(path)
	if self._client and self._client.maskFails then
		error("fake client: SetMask refused", 0)
	end
	self._mask = path
end
function Frame:GetStringWidth() return 6 * #self._text end
function Frame:GetStringHeight() return 12 end
function Frame:GetFont() return "Fonts\\FRIZQT__.TTF", 12, "" end
function Frame:GetBottom() return self._bottom end
function Frame:GetLeft() return self._left end
function Frame:GetRight() return self._right end
function Frame:GetTop() return self._top end
function Frame:GetWidth() return self._width or 100 end
function Frame:GetHeight() return self._height or 20 end
function Frame:SetWidth(w) self._width = w end
function Frame:SetHeight(h) self._height = h end
function Frame:SetSize(w, h) self._width, self._height = w, h end
function Frame:GetCenter()
	if self._center then return self._center[1], self._center[2] end
end
function Frame:GetEffectiveScale() return self._scale or 1 end
function Frame:GetParent() return self._parent end
function Frame:GetName() return self._name end
function Frame:GetNumLines() return 1 end
function Frame:HasFocus() return self._focused == true end
function Frame:GetVerticalScroll() return self._scroll or 0 end
function Frame:CreateFontString(_, _, _)
	local text = Frame:new(self._world, "FontString", nil, self)
	text._client = self._client
	return text
end
function Frame:CreateTexture()
	local texture = Frame:new(self._world, "Texture", nil, self)
	texture._client = self._client
	return texture
end
function Frame:SetChecked(value) self._checked = value and true or false end
function Frame:GetChecked() return self._checked end

-- Simulated user actions used by tests.
function Frame:Click(mouseButton)
	if self._scripts.OnClick then self._scripts.OnClick(self, mouseButton or "LeftButton") end
end

Frame.__index = function(self, key)
	local method = rawget(Frame, key)
	if method ~= nil then
		return method
	end
	if NOOP[key] then
		return function() end
	end
	if type(key) == "string" and key:match("^%u") then
		error("fake client: widget method not in the strict list: " .. key, 2)
	end
	return nil
end

-- World --------------------------------------------------------------------------------------------

local World = {}
World.__index = World

-- options.ranks: rank names, index 1 = guild master. options.members: { name, rank (0-based), class }
function FakeWoW.NewWorld(options)
	options = options or {}
	local world = setmetatable({
		now = START,
		timers = {},
		clients = {},
		widgets = {},
		guildName = options.guildName or "Terceira Idade Ativa",
		ranks = options.ranks or { "Guild Master", "Officer", "Veteran", "Member", "Initiate" },
		members = options.members or {},
		senderFormat = options.senderFormat or "full",
	}, World)
	return world
end

function World:Epoch() return EPOCH + (self.now - START) end

function World:AddMember(name, rank, class)
	self.members[#self.members + 1] = { name = name, rank = rank, class = class or "MAGE" }
end

local function runTimer(timer)
	timer.fn()
end

-- Advances the virtual clock, firing timers in order.
function World:Advance(seconds)
	local target = self.now + seconds
	local guard = 0
	while true do
		local best, bestIndex
		for index, timer in ipairs(self.timers) do
			if not timer.cancelled and timer.at <= target and (not best or timer.at < best.at) then
				best, bestIndex = timer, index
			end
		end
		if not best then
			break
		end
		guard = guard + 1
		if guard > 200000 then
			error("fake client: timer loop does not terminate")
		end
		self.now = math.max(self.now, best.at)
		if best.every then
			best.at = best.at + best.every
		else
			table.remove(self.timers, bestIndex)
		end
		runTimer(best)
	end
	self.now = target
end

-- Moves the clock forward without replaying every timer in between (days of play time).
function World:Jump(seconds)
	self.now = self.now + seconds
	for _, timer in ipairs(self.timers) do
		if timer.at < self.now then
			timer.at = self.now
		end
	end
end

function World:After(seconds, fn)
	local timer = { at = self.now + seconds, fn = fn }
	self.timers[#self.timers + 1] = timer
	return timer
end

function World:Deliver(sender, prefix, text)
	for _, client in ipairs(self.clients) do
		if client.online and client.inGuild then
			self:After(0.05, function()
				if client.online then
					client:Fire("CHAT_MSG_ADDON", prefix, text, "GUILD", client.world:SenderName(sender))
				end
			end)
		end
	end
end

function World:SenderName(sender)
	if self.senderFormat == "first" then
		return sender.character:match("^(%S+)")
	end
	-- Forever chat/folders use First-Surname (hyphen where a realm used to sit).
	if self.senderFormat == "hyphen" then
		return (sender.character:gsub("%s+", "-"))
	end
	return sender.character
end

function World:MemberCount()
	return #self.members
end

-- Client -------------------------------------------------------------------------------------------------

local Client = {}
Client.__index = Client

local ENUM_SEND = {
	Success = 0, InvalidPrefix = 1, InvalidMessage = 2, AddonMessageThrottle = 3, InvalidChatType = 4,
	NotInGroup = 5, TargetRequiresLogin = 6, InvalidChannel = 7, ChannelThrottle = 8, GeneralError = 9,
	NotInGuild = 10, AddOnMessageLockdown = 11, TargetOffline = 12,
}

-- options: character ("First Surname"), class, level, inGuild, savedVariables, repoDir,
--          officerPermission (what the game's own check says), rankFlags (table or nil),
--          channels ({ {id, name} }), restricted, noOfficerApi,
--          noZoneApi (no C_PvP.GetZonePVPInfo),
--          afterFile (function(path, ns) called after each addon file loads), noMinimap (no Minimap
--          frame), compartment (AddonCompartmentFrame exists), maskFails (Texture:SetMask raises),
--          missingTextures ({ [path] = true }: those files do not exist), atlases ({ [name] = true }:
--          atlases C_Texture.GetAtlasInfo knows), atlasFails (Texture:SetAtlas raises),
--          professionApi ("both" (default), "book", "skillinfo" or "none": which profession APIs
--          exist), skills (the character's skill lines, see client.skills below), skillApiFails
--          ({ book = true, skillinfo = true }: that API raises)
function World:NewClient(options)
	options = options or {}
	local client = setmetatable({
		world = self,
		character = options.character or "Tester Surname",
		class = options.class or "MAGE",
		level = options.level or 60,
		inGuild = options.inGuild ~= false,
		online = true,
		officerPermission = options.officerPermission,
		rankFlags = options.rankFlags,
		noOfficerApi = options.noOfficerApi,
		channels = options.channels or { { 1, "General" }, { 5, "TIA Recruit" } },
		restricted = options.restricted or false,
		-- Forever keeps AreOutgoingAddonChatMessagesRestricted true in open world; only
		-- InChatMessagingLockdown (client.restricted) must block the pre-send gate.
		outgoingFlagRestricted = options.outgoingFlagRestricted,
		units = {},
		sounds = {},
		refusedChannels = {},
		sentAddon = {},
		sentChat = {},
		chat = {},
		prefixes = {},
		repoDir = options.repoDir,
		afterFile = options.afterFile,
		maskFails = options.maskFails,
		missingTextures = options.missingTextures,
		atlasFails = options.atlasFails,
		skills = options.skills or {},
		unknownEvents = options.unknownEvents,
		skillApiFails = options.skillApiFails or {},
		widgets = nil,
	}, Client)
	self.clients[#self.clients + 1] = client
	client:_buildEnvironment(options)
	return client
end

function Client:MemberEntry()
	for _, member in ipairs(self.world.members) do
		if member.name == self.character then
			return member
		end
	end
	return nil
end

function Client:Fire(event, ...)
	for _, widget in ipairs(self.world.widgets) do
		if widget._client == self and widget._events[event] and widget._scripts.OnEvent then
			widget._scripts.OnEvent(widget, event, ...)
		end
	end
end

function Client:_buildEnvironment(options)
	local world, client = self.world, self
	local env = setmetatable({}, { __index = _G })
	env._G = env
	self.env = env

	local function newWidget(kind, name, parent)
		local widget = Frame:new(world, kind, name, parent)
		widget._client = client
		if name then env[name] = widget end
		return widget
	end
	function env.CreateFrame(kind, name, parent)
		local widget = newWidget(kind, name, parent)
		if kind == "EditBox" then
			widget._shown = true
		end
		return widget
	end
	env.UIParent = newWidget("Frame", "UIParent")
	env.UIParent._width, env.UIParent._height = 1920, 1080
	env.GameTooltip = newWidget("GameTooltip", "GameTooltip")
	-- client.tooltip records what the last tooltip showed: { owner, anchor, title, lines, shown }.
	function env.GameTooltip.SetOwner(_, owner, anchor) client.tooltip = { owner = owner, anchor = anchor, lines = {}, shown = false } end
	function env.GameTooltip.SetText(_, text) client.tooltip = client.tooltip or { lines = {} }; client.tooltip.title = text end
	function env.GameTooltip.AddLine(_, text) client.tooltip = client.tooltip or { lines = {} }; table.insert(client.tooltip.lines, text) end
	function env.GameTooltip.Show() if client.tooltip then client.tooltip.shown = true end end
	function env.GameTooltip.Hide() if client.tooltip then client.tooltip.shown = false end end
	env.UISpecialFrames = {}
	-- The minimap: a 140 wide frame centred at (500, 400); client.cursor is what GetCursorPosition returns.
	-- options.noMinimap leaves the Minimap frame out; options.compartment adds AddonCompartmentFrame.
	if not options.noMinimap then
		env.Minimap = newWidget("Minimap", "Minimap")
		env.Minimap._width, env.Minimap._height, env.Minimap._center = 140, 140, { 500, 400 }
	end
	client.cursor = { 0, 0 }
	env.GetCursorPosition = function() return client.cursor[1], client.cursor[2] end
	if options.compartment then
		env.AddonCompartmentFrame = { RegisterAddon = function() end }
	end
	env.DEFAULT_CHAT_FRAME = { AddMessage = function(_, message) client.chat[#client.chat + 1] = message end }
	env.SlashCmdList = {}
	env.RAID_CLASS_COLORS = { MAGE = { colorStr = "ff3fc7eb" }, PRIEST = { colorStr = "ffffffff" }, WARRIOR = { colorStr = "ffc79c6e" } }
	env.WOW_PROJECT_ID, env.WOW_PROJECT_CAMELOT = 18, 18
	env.date = os.date
	env.strtrim = function(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end
	env.geterrorhandler = function() return function(err) client.errors = (client.errors or 0) + 1; client.lastError = err end end
	env.InCombatLockdown = function() return false end
	env.GetBuildInfo = function() return "1.60.1", "71091", "Nov 20 2026", 16001 end
	-- Forever: realm label is empty / unused for identity (folder id may still appear on wire).
	env.GetRealmName = function() return client.realmName or "" end
	env.GetTime = function() return world.now end
	env.time = function(t) if t then return os.time(t) end return world:Epoch() end
	env.GetServerTime = function() return world:Epoch() end
	if not options.noAtlasApi then
		env.C_Texture = { GetAtlasInfo = function(name) return options.atlases and options.atlases[name] and { width = 32, height = 32 } or nil end }
	end
	-- client.skills = { { name, skillID, rank, maxRank, kind = "primary"|"secondary"|"other"|"header" } }:
	-- GetProfessions/GetProfessionInfo list the primary and secondary ones (the Forever ProfessionsBook
	-- call order), C_SkillInfo lists them all as tables with the SkillInfoDocumentation field names.
	local professionApi = options.professionApi or "both"
	if professionApi == "both" or professionApi == "book" then
		env.GetProfessions = function()
			if client.skillApiFails.book then error("fake client: GetProfessions raised", 0) end
			local indexes = {}
			for index, skill in ipairs(client.skills) do
				if skill.kind == "primary" or skill.kind == "secondary" then
					indexes[#indexes + 1] = index
				end
			end
			return indexes[1], indexes[2], indexes[3], indexes[4], indexes[5]
		end
		env.GetProfessionInfo = function(index)
			local skill = client.skills[index]
			if not skill then error("fake client: bad profession index", 0) end
			return skill.name, "Interface\\Icons\\Trade", skill.rank, skill.maxRank, 0, 0, skill.skillID
		end
	end
	if professionApi == "both" or professionApi == "skillinfo" then
		env.C_SkillInfo = {
			GetNumSkillLines = function()
				if client.skillApiFails.skillinfo then error("fake client: GetNumSkillLines raised", 0) end
				return #client.skills
			end,
			GetSkillLineInfo = function(index)
				local skill = client.skills[index]
				if not skill then return nil end
				return {
					skillID = skill.skillID, name = skill.name, isHeader = skill.kind == "header",
					rank = skill.rank, maxRank = skill.maxRank, parentSkillLineID = 0,
				}
			end,
		}
	end
	env.C_AddOns = { GetAddOnMetadata = function() return "test" end }
	env.C_Timer = {
		After = function(seconds, fn) world:After(seconds, fn) end,
		NewTicker = function(seconds, fn)
			local timer = { at = world.now + seconds, every = seconds, fn = fn }
			world.timers[#world.timers + 1] = timer
			return { Cancel = function() timer.cancelled = true end }
		end,
	}
	env.UnitClass = function() return client.class:sub(1, 1) .. client.class:sub(2):lower(), client.class end
	-- Other units (enemy players, nameplates, ...): client.units[token] = {
	--   player, enemy, canAttack, friend, name, level, guid, targetsPlayer, exists (default true),
	--   secret = { field = true } answers with a secret value, fail = { field = true } raises }
	-- See tests/test_targetalert.lua. Without an entry a token does not exist.
	local SECRET = setmetatable({}, { __tostring = function() return "<secret>" end })
	FakeWoW.SECRET = SECRET
	env.issecretvalue = function(value) return value == SECRET end
	local function unitField(unit, field, fallback)
		local entry = client.units[unit]
		if entry and entry.fail and entry.fail[field] then
			error("fake client: restricted unit data (" .. field .. ")", 0)
		end
		if entry and entry.secret and entry.secret[field] then
			return SECRET
		end
		if entry == nil then
			return fallback
		end
		return entry[field]
	end
	env.UnitExists = function(unit)
		local entry = client.units[unit]
		return entry ~= nil and entry.exists ~= false
	end
	env.UnitIsUnit = function(a, b)
		local base = type(a) == "string" and a:match("^(.-)target$")
		if base and b == "player" then
			return unitField(base, "targetsPlayer", false)
		end
		return a == b
	end
	env.UnitIsPlayer = function(unit) return unitField(unit, "player", false) end
	env.UnitIsEnemy = function(unit) return unitField(unit, "enemy", false) end
	env.UnitCanAttack = function(_, unit)
		local entry = client.units[unit]
		if entry and entry.canAttack == nil and not (entry.secret and entry.secret.canAttack) then
			return entry.enemy == true
		end
		return unitField(unit, "canAttack", false)
	end
	env.UnitIsFriend = function(_, unit) return unitField(unit, "friend", false) end
	env.UnitName = function(unit) return unitField(unit, "name", nil) end
	env.UnitGUID = function(unit) return unitField(unit, "guid", nil) end
	env.UnitIsDeadOrGhost = function() return client.dead end
	env.UnitIsPVPSanctuary = function() return client.sanctuary end
	if not options.noZoneApi then
		env.C_PvP = { GetZonePVPInfo = function() return client.zoneType end }
	end
	env.SOUNDKIT = { RAID_WARNING = 8959, READY_CHECK = 8960, ALARM_CLOCK_WARNING_3 = 12889 }
	env.PlaySound = function(id, channel)
		client.sounds[#client.sounds + 1] = { id = id, channel = channel }
		if channel ~= nil and client.refusedChannels[channel] then
			error("fake client: unknown sound channel " .. tostring(channel), 0)
		end
		return true, 1
	end
	env.UnitLevel = function(unit)
		if unit ~= nil and unit ~= "player" then
			return unitField(unit, "level", nil)
		end
		return client.level
	end
	env.UnitNameUnmodified = function()
		local first, last = client.character:match("^(%S+)%s*(.*)$")
		return first, last ~= "" and last or nil
	end
	env.NameUtil = {
		GetUnmodifiedUnitFullName = function(unit)
			if unit ~= nil and unit ~= "player" then
				return unitField(unit, "name", nil)
			end
			return client.character
		end,
	}

	env.IsInGuild = function() return client.inGuild end
	env.GetGuildInfo = function()
		if not client.inGuild then return nil end
		local entry = client:MemberEntry()
		local rank = entry and world.ranks[entry.rank + 1] or "Member"
		return world.guildName, rank, entry and entry.rank or 3
	end
	env.GetNumGuildMembers = function()
		local online = 0
		for _, c in ipairs(world.clients) do if c.online then online = online + 1 end end
		return #world.members, online, online
	end
	env.GetGuildRosterInfo = function(index)
		local member = world.members[index]
		if not member then return nil end
		local online = false
		for _, c in ipairs(world.clients) do
			if c.character == member.name and c.online then online = true end
		end
		return member.name, world.ranks[member.rank + 1], member.rank, member.level or 60, member.class:sub(1, 1) .. member.class:sub(2):lower(),
			"Zone", "", "", online, 0, member.class, 0, 0, false, false, 0, "guid-" .. index
	end
	env.IsGuildLeader = function()
		local entry = client:MemberEntry()
		return entry ~= nil and entry.rank == 0
	end
	env.GuildControlGetNumRanks = function() return #world.ranks end
	env.GuildControlGetRankName = function(order) return world.ranks[order] end
	env.GetChannelList = function()
		local list = {}
		for _, channel in ipairs(client.channels) do
			list[#list + 1], list[#list + 2], list[#list + 3] = channel[1], channel[2], false
		end
		return unpack(list)
	end
	env.GetChannelName = function(id)
		for _, channel in ipairs(client.channels) do
			if channel[1] == id then return id, channel[2] end
		end
		return 0, nil
	end

	local function officerCheck()
		if client.officerPermission ~= nil then return client.officerPermission end
		local entry = client:MemberEntry()
		return entry ~= nil and entry.rank <= 1
	end
	env.C_GuildInfo = {
		GuildRoster = function()
			world:After(0.1, function() client:Fire("GUILD_ROSTER_UPDATE") end)
		end,
	}
	if not options.noOfficerApi then
		env.C_GuildInfo.IsGuildOfficer = function() return officerCheck() end
		env.C_GuildInfo.CanEditOfficerNote = function() return officerCheck() end
		env.C_GuildInfo.CanViewOfficerNote = function() return officerCheck() end
	end
	if options.rankFlags then
		env.C_GuildInfo.GuildControlGetRankFlags = function(order)
			return options.rankFlags[order]
		end
	end

	env.Enum = { SendAddonMessageResult = ENUM_SEND }
	env.C_ChatInfo = {
		RegisterAddonMessagePrefix = function(prefix) client.prefixes[prefix] = true; return 0 end,
		IsAddonMessagePrefixRegistered = function(prefix) return client.prefixes[prefix] == true end,
		InChatMessagingLockdown = function() return client.restricted end,
		AreOutgoingAddonChatMessagesRestricted = function()
			if client.outgoingFlagRestricted ~= nil then
				return client.outgoingFlagRestricted
			end
			-- Default Forever-like: flag is sticky-true even when sends succeed.
			return true
		end,
		SendAddonMessage = function(prefix, text, channel)
			if client.restricted then return ENUM_SEND.AddOnMessageLockdown end
			if not client.prefixes[prefix] then return ENUM_SEND.InvalidPrefix end
			if #text > 255 then return ENUM_SEND.InvalidMessage end
			if channel ~= "GUILD" then return ENUM_SEND.InvalidChatType end
			if not client.inGuild then return ENUM_SEND.NotInGuild end
			if client.sendHook then
				local verdict = client.sendHook(text)
				if verdict ~= nil then return verdict end
			end
			client.sentAddon[#client.sentAddon + 1] = { at = world.now, text = text }
			world:Deliver(client, prefix, text)
			return ENUM_SEND.Success
		end,
		SendChatMessage = function(text, chatType, _, channelId)
			if client.chatNeedsClick and not client.inClick then
				error("ADDON_ACTION_FORBIDDEN: SendChatMessage needs a hardware event", 0)
			end
			client.sentChat[#client.sentChat + 1] = { at = world.now, text = text, chatType = chatType, channel = channelId }
		end,
	}

	-- Party invites and the chat box (LFG tab). client.invites lists the names handed to
	-- C_PartyInfo.InviteUnit; client.whispers lists chat boxes opened with a prepared whisper
	-- (nothing is sent: the player would press Enter). options.partyApi: "c" (default, the
	-- Forever C_PartyInfo), "global" (only an InviteUnit global) or "none"; options.chatApi:
	-- "util" (default, ChatFrameUtil), "openchat" (only ChatFrame_OpenChat) or "none".
	-- client.canInvite = false makes C_PartyInfo.CanInvite answer false; client.inviteFails raises.
	client.invites, client.whispers = {}, {}
	local function invite(name)
		if client.inviteFails then error("fake client: invite refused", 0) end
		client.invites[#client.invites + 1] = name
	end
	local partyApi = options.partyApi or "c"
	if partyApi == "c" then
		env.C_PartyInfo = { InviteUnit = invite, CanInvite = function() return client.canInvite ~= false end }
	elseif partyApi == "global" then
		env.InviteUnit = invite
	end
	local chatApi = options.chatApi or "util"
	if chatApi == "util" then
		env.ChatFrameUtil = {
			SendTellWithMessage = function(name, text)
				client.whispers[#client.whispers + 1] = { name = name, text = text }
			end,
		}
	elseif chatApi == "openchat" then
		env.ChatFrame_OpenChat = function(text)
			client.whispers[#client.whispers + 1] = { raw = text }
		end
	end

	env.TerceiraIdadeAtivaDB = options.savedVariables
end

-- Loads the addon files in TOC order, as the game would.
function Client:LoadAddon(repoDir)
	local addonDir = (repoDir or self.repoDir) .. "/TerceiraIdadeAtiva"
	local ns = {}
	self.ns = ns
	for line in io.lines(addonDir .. "/TerceiraIdadeAtiva.toc") do
		line = line:gsub("\r", "")
		if not line:match("^#") and line:match("%S") then
			local path = line:gsub("\\", "/")
			local chunk = assert(loadfile(addonDir .. "/" .. path))
			setfenv(chunk, self.env)
			chunk("TerceiraIdadeAtiva", ns)
			if self.afterFile then
				self.afterFile(path, ns)
			end
		end
	end
	return ns
end

-- ADDON_LOADED + PLAYER_LOGIN, then the roster answer the real game sends.
function Client:Login()
	self.online = true
	self:Fire("ADDON_LOADED", "TerceiraIdadeAtiva")
	self:Fire("PLAYER_LOGIN")
	self.world:Advance(1)
end

function Client:Logout()
	self.online = false
	return self.env.TerceiraIdadeAtivaDB
end

function Client:Slash(text)
	self.env.SlashCmdList.TERCEIRAIDADEATIVA(text)
end

-- Runs fn as a hardware-event click (channels only accept chat from a click).
function Client:InClick(fn)
	self.inClick = true
	local results = { pcall(fn) }
	self.inClick = false
	if not results[1] then error(results[2], 0) end
	return unpack(results, 2)
end

function Client:ChatErrors()
	local list = {}
	for _, line in ipairs(self.chat) do
		if line:find("Error in", 1, true) then list[#list + 1] = line end
	end
	return list
end

function Client:ChatText()
	return table.concat(self.chat, "\n")
end

FakeWoW.ENUM_SEND = ENUM_SEND
return FakeWoW
