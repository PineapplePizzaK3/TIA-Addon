local _, ns = ...

-- LFG / LFM posts for guild members. A post belongs to the character who wrote it; only that
-- character may change or close it, and any member may add (or withdraw) their own interest.
-- Both are synced collections (Database/Collections.lua): received records are validated and
-- checked against the sender in the local guild roster. Nothing here is authenticated.
--
-- Inviting and whispering only ever happen inside a click: Invite calls the game's invite
-- function, Whisper opens the chat box with a prepared text that the player sends (or not)
-- with Enter. This file never sends chat by itself.
local Config = ns.Config
local Util = ns.Util
local Collections = ns.Collections
local Activities = ns.Activities

local LFG = {}
ns.LFG = LFG

LFG.ROLE_ORDER = { "Tank", "Healer", "DPS" }
LFG.ROLE_LETTERS = { Tank = "T", Healer = "H", DPS = "D" }

local lastCreateAt
local lastInterestAt = {}
local notified = {}

local function cfg()
	return Config.LFG
end

local function me()
	return ns.Roster.PlayerName()
end

local function clock()
	return GetTime()
end

-- Settings (local to this computer) ------------------------------------------------------------

local function settings()
	return ns.db and ns.db.settings and ns.db.settings.lfg
end

function LFG.DefaultDuration()
	local s = settings()
	local minutes = s and tonumber(s.durationMinutes)
	for _, allowed in ipairs(cfg().DURATIONS) do
		if allowed == minutes then
			return minutes
		end
	end
	return cfg().DEFAULT_DURATION_MINUTES
end

function LFG.SetDefaultDuration(minutes)
	local s = settings()
	if not s then
		return false, "Saved data is not ready."
	end
	for _, allowed in ipairs(cfg().DURATIONS) do
		if allowed == minutes then
			s.durationMinutes = minutes
			return true
		end
	end
	return false, "Choose one of the listed durations."
end

function LFG.NotifyEnabled()
	local s = settings()
	return s == nil or s.notify ~= false
end

function LFG.SetNotify(on)
	local s = settings()
	if not s then
		return false, "Saved data is not ready."
	end
	s.notify = on and true or false
	return true
end

-- Roles ------------------------------------------------------------------------------------------

function LFG.RolesToLetters(roleSet)
	local letters = ""
	for _, role in ipairs(LFG.ROLE_ORDER) do
		if roleSet[role] then
			letters = letters .. LFG.ROLE_LETTERS[role]
		end
	end
	return letters
end

function LFG.Roles(post)
	local out = {}
	for _, role in ipairs(LFG.ROLE_ORDER) do
		if post.roles:find(LFG.ROLE_LETTERS[role], 1, true) then
			out[#out + 1] = role
		end
	end
	return out
end

function LFG.HasRole(post, role)
	local letter = LFG.ROLE_LETTERS[role]
	return letter ~= nil and post.roles:find(letter, 1, true) ~= nil
end

-- Reads ------------------------------------------------------------------------------------------

function LFG.IsLive(post, now)
	return post ~= nil and not post.deleted and post.status == "open" and post.expiresAt > (now or Util.Now())
end

function LFG.IsMine(post)
	return post ~= nil and Util.SameCharacter(post.owner, me())
end

-- A post that has not expired (open or closed), or nil.
function LFG.Get(id)
	local post = id and Collections.GetRecord("lfg", id)
	if post and not post.deleted and post.expiresAt > Util.Now() then
		return post
	end
	return nil
end

-- The logged-in character's level from the game, or nil.
function LFG.PlayerLevel()
	local ok, level = pcall(UnitLevel, "player")
	if ok and type(level) == "number" and not ns.IsSecret(level) and level > 0 then
		return level
	end
	local self = ns.Roster.Self()
	return self and self.level > 0 and self.level or nil
end

function LFG.FitsLevel(post, level)
	return level ~= nil and level >= post.minLevel and level <= post.maxLevel
end

-- filter: { category, activity, role, fitsLevel = true, level } (all optional).
-- Open posts only, newest first; the player's own posts are always listed.
function LFG.List(filter)
	filter = filter or {}
	local now = Util.Now()
	local level = filter.level or (filter.fitsLevel and LFG.PlayerLevel())
	local list = {}
	for _, post in ipairs(Collections.List("lfg")) do
		local keep = LFG.IsLive(post, now)
		if keep and not LFG.IsMine(post) then
			if filter.category and post.category ~= filter.category then
				keep = false
			elseif filter.activity and post.activity ~= filter.activity then
				keep = false
			elseif filter.role and not LFG.HasRole(post, filter.role) then
				keep = false
			elseif filter.fitsLevel and not LFG.FitsLevel(post, level) then
				keep = false
			end
		end
		if keep then
			list[#list + 1] = post
		end
	end
	table.sort(list, function(a, b)
		if a.createdAt ~= b.createdAt then
			return a.createdAt > b.createdAt
		end
		return a.id < b.id
	end)
	return list
end

function LFG.OpenPostsOfMine()
	local count = 0
	for _, post in ipairs(Collections.List("lfg")) do
		if LFG.IsLive(post) and LFG.IsMine(post) then
			count = count + 1
		end
	end
	return count
end

-- Active interest in a post, oldest first.
function LFG.Interests(postId)
	local now = Util.Now()
	local list = {}
	for _, record in ipairs(Collections.List("lfgInterest")) do
		if record.postId == postId and record.status == "active" and record.expiresAt > now then
			list[#list + 1] = record
		end
	end
	table.sort(list, function(a, b)
		if a.updatedAt ~= b.updatedAt then
			return a.updatedAt < b.updatedAt
		end
		return a.character < b.character
	end)
	return list
end

function LFG.MyInterest(postId)
	local record = Collections.GetRecord("lfgInterest", Collections.LFGInterestId(postId, me()))
	if record and record.status == "active" and record.expiresAt > Util.Now() then
		return record
	end
	return nil
end

-- Who an interested member is. Class, level and online state come from the guild roster (game
-- data) when the character is in it; otherwise the values the member's own addon reported.
function LFG.Describe(interest)
	local entry = ns.Roster.Find(interest.character)
	if entry then
		return {
			name = entry.name,
			classFile = entry.classFile,
			className = entry.className ~= "" and entry.className or (entry.classFile or "?"),
			level = entry.level,
			online = entry.online,
			source = "roster",
		}
	end
	return {
		name = interest.character,
		classFile = interest.classFile ~= "" and interest.classFile or nil,
		className = interest.classFile ~= "" and interest.classFile or "?",
		level = interest.level > 0 and interest.level or nil,
		online = nil,
		source = "self",
	}
end

function LFG.Title(post)
	local name = Activities.Label(post.activity)
	return ("%s %s"):format(post.mode, name)
end

-- Writes -----------------------------------------------------------------------------------------

-- fields: mode, category, activity, roles (letters), minLevel, maxLevel, slots, note,
-- durationMinutes
function LFG.Create(fields)
	if not (IsInGuild and IsInGuild()) then
		return nil, "You are not in a guild."
	end
	local now = clock()
	if lastCreateAt and now - lastCreateAt < cfg().CREATE_COOLDOWN_SECONDS then
		return nil, ("Please wait %d seconds before posting again."):format(math.ceil(cfg().CREATE_COOLDOWN_SECONDS - (now - lastCreateAt)))
	end
	if LFG.OpenPostsOfMine() >= cfg().MAX_OPEN_PER_OWNER then
		return nil, ("You already have %d open posts. Close one first."):format(cfg().MAX_OPEN_PER_OWNER)
	end
	local activity = Activities.Get(fields.activity)
	if not activity then
		return nil, "Choose an activity."
	end
	if (fields.roles or "") == "" then
		return nil, "Choose at least one role."
	end
	local minutes = tonumber(fields.durationMinutes) or LFG.DefaultDuration()
	if minutes < 1 or minutes > cfg().MAX_DURATION_MINUTES then
		return nil, "Choose a duration from the list."
	end
	local minLevel, maxLevel = tonumber(fields.minLevel), tonumber(fields.maxLevel)
	if not (minLevel and maxLevel) or minLevel < 1 or maxLevel > cfg().LEVEL_CAP or minLevel > maxLevel then
		return nil, ("Levels must be between 1 and %d, lowest first."):format(cfg().LEVEL_CAP)
	end
	local slots = tonumber(fields.slots)
	if not slots or slots < 1 or slots > cfg().MAX_SLOTS then
		return nil, ("Spots must be between 1 and %d."):format(cfg().MAX_SLOTS)
	end
	local created = Util.Now()
	local record, reason = Collections.Put("lfg", {
		id = Util.NewId("l"),
		v = cfg().RECORD_VERSION,
		owner = me(),
		mode = fields.mode or "LFM",
		category = activity.category,
		activity = activity.key,
		roles = fields.roles,
		minLevel = math.floor(minLevel),
		maxLevel = math.floor(maxLevel),
		slots = math.floor(slots),
		note = fields.note or "",
		createdAt = created,
		expiresAt = created + math.floor(minutes) * 60,
		status = "open",
	})
	if record then
		lastCreateAt = now
	end
	return record, reason
end

function LFG.Close(id)
	local post = LFG.Get(id)
	if not post then
		return nil, "That post has expired or no longer exists."
	end
	if not LFG.IsMine(post) then
		return nil, "Only the owner can close a post."
	end
	if post.status == "closed" then
		return post
	end
	local fields = Util.Copy(post)
	fields.status = "closed"
	return Collections.Put("lfg", fields)
end

local function interestAllowed(postId)
	local now = clock()
	local last = lastInterestAt[postId]
	if last and now - last < cfg().INTEREST_COOLDOWN_SECONDS then
		return false
	end
	lastInterestAt[postId] = now
	return true
end

local function playerClassFile()
	local ok, _, classFile = pcall(UnitClass, "player")
	if ok and type(classFile) == "string" and not ns.IsSecret(classFile) then
		return classFile
	end
	return ""
end

function LFG.ExpressInterest(postId, role)
	local post = LFG.Get(postId)
	if not LFG.IsLive(post) then
		return nil, "That post is closed or has expired."
	end
	if LFG.IsMine(post) then
		return nil, "This is your own post."
	end
	if not ns.Validation.OneOf(ns.Validation.LFG_ROLES, role) then
		return nil, "Choose a role first."
	end
	if post.mode == "LFM" and not LFG.HasRole(post, role) then
		return nil, ("This group is not looking for a %s."):format(role)
	end
	if not interestAllowed(postId) then
		return nil, "Please wait a moment."
	end
	local character = me()
	return Collections.Put("lfgInterest", {
		id = Collections.LFGInterestId(postId, character),
		v = cfg().RECORD_VERSION,
		postId = postId,
		character = character,
		role = role,
		status = "active",
		expiresAt = post.expiresAt,
		level = LFG.PlayerLevel() or 0,
		classFile = playerClassFile(),
	})
end

function LFG.Withdraw(postId)
	local mine = LFG.MyInterest(postId)
	if not mine then
		return nil, "You have not shown interest in this post."
	end
	if not interestAllowed(postId) then
		return nil, "Please wait a moment."
	end
	local fields = Util.Copy(mine)
	fields.status = "withdrawn"
	return Collections.Put("lfgInterest", fields)
end

-- Game actions (only from a click) -------------------------------------------------------------

-- Invites a character to the player's group. Returns ok, message.
function LFG.Invite(name)
	if type(name) ~= "string" or name == "" then
		return false, "Select a character first."
	end
	local invite = C_PartyInfo and C_PartyInfo.InviteUnit
	if type(invite) ~= "function" then
		invite = InviteUnit
	end
	if type(invite) ~= "function" then
		return false, "This client has no invite function (C_PartyInfo.InviteUnit). Invite from the guild roster instead."
	end
	if C_PartyInfo and type(C_PartyInfo.CanInvite) == "function" then
		local ok, allowed = pcall(C_PartyInfo.CanInvite)
		if ok and allowed == false then
			return false, "The game says you cannot invite right now (only the group leader can)."
		end
	end
	local ok, err = pcall(invite, name)
	if not ok then
		return false, "The game refused the invite: " .. ns.SafeText(err)
	end
	return true, ("Invite for %s handed to the game; its answer appears in chat."):format(name)
end

-- Opens the chat box with "/w name text" filled in. The player sends it with Enter.
function LFG.Whisper(name, text)
	if type(name) ~= "string" or name == "" then
		return false, "Select a character first."
	end
	text = Util.CleanText(text or "", 200)
	local util = ChatFrameUtil
	local fn = util and util.SendTellWithMessage or ChatFrame_SendTellWithMessage
	local ok, err
	if type(fn) == "function" then
		ok, err = pcall(fn, name, text)
	elseif type(ChatFrame_OpenChat) == "function" then
		ok, err = pcall(ChatFrame_OpenChat, "/w " .. name .. " " .. text)
	else
		return false, "This client has no chat function to open a whisper. Whisper /w " .. name .. " by hand."
	end
	if not ok then
		return false, "Could not open the chat box: " .. ns.SafeText(err)
	end
	return true, "Whisper ready in the chat box; press Enter to send it."
end

-- Prepared whisper texts. Nothing is sent until the player presses Enter in the chat box.
function LFG.InviteWhisperText(post)
	return ("Oi! Vi seu interesse no meu grupo (%s). Posso te convidar?"):format(LFG.Title(post))
end

function LFG.OwnerWhisperText(post)
	return ("Oi! Vi seu an\195\186ncio de grupo (%s) no addon da guilda. Ainda tem vaga?"):format(LFG.Title(post))
end

-- Housekeeping and notices -----------------------------------------------------------------------

-- One local chat line when someone shows interest in one of your posts (never sent anywhere).
local function onChange(name, id, source)
	if name ~= "lfgInterest" or source ~= "remote" or not id or not LFG.NotifyEnabled() then
		return
	end
	local record = Collections.GetRecord("lfgInterest", id)
	if not (record and record.status == "active") or notified[id] then
		return
	end
	local post = LFG.Get(record.postId)
	if not (post and LFG.IsMine(post)) then
		return
	end
	notified[id] = true
	ns.Print("%s is interested in your post %s (%s). Open /tia lfg to invite or whisper.", record.character, LFG.Title(post), record.role)
end

function LFG.Prune()
	return Collections.PruneExpired(Util.Now())
end

function LFG.ResetForTests()
	lastCreateAt = nil
	lastInterestAt, notified = {}, {}
end

Collections.Subscribe(onChange)

ns.On("PLAYER_LOGIN", function()
	LFG.Prune()
	C_Timer.NewTicker(cfg().PRUNE_SECONDS, function()
		ns.SafeCall("LFG cleanup", LFG.Prune)
	end)
end)
