local _, ns = ...

local Defaults = {}
ns.Defaults = Defaults

-- Shape of TerceiraIdadeAtivaDB. Storage fills in any missing key from here without
-- overwriting what is already saved. Tables that are empty here are collections
-- (keyed by id); their contents are never touched by the merge.
function Defaults.Get()
	return {
		schemaVersion = ns.Config.SCHEMA_VERSION,
		createdAt = 0,

		settings = {
			debug = false,
			syncEnabled = true,
			-- Enemy target alert (Services/TargetAlert.lua). Local to this computer, never synced.
			alert = {
				enabled = true,
				sound = true,
				soundKey = "RAID_WARNING",
				channel = "SFX",
				cooldownSeconds = 5,
				durationSeconds = 4,
				zoneFilter = "sanctuary",
			},
			-- Minimap button (Services/MinimapIcon.lua). Local to this computer, never synced.
			-- `angle` is in degrees around the minimap; a new database starts at the angle from UI/Layout.lua.
			minimap = {
				hide = false,
				angle = (ns.Layout and ns.Layout.settings.minimap.defaultAngle) or 225,
			},
			-- LFG tab (Services/LFG.lua). Local to this computer, never synced: how long a new post
			-- lasts by default, and whether a chat line tells you about new interest in your posts.
			lfg = {
				durationMinutes = 30,
				notify = true,
			},
			window = {
				point = "CENTER",
				relativePoint = "CENTER",
				x = 0,
				y = 0,
			},
		},

		-- Cached from the game API; refreshed from the client, never trusted over it.
		guildInfo = {
			name = "",
			lastSeenAt = 0,
		},

		announcements = {},
		events = {},
		registrations = {},
		professions = {},
		memberMeta = {},

		-- Synced LFG collections. Records expire within hours and are pruned without tombstones.
		-- Storage's default merge creates both tables in older schema 2 data, so no migration is
		-- needed, and an addon version without LFG leaves them alone.
		lfg = {
			posts = {},
			interests = {},
		},

		-- Synced collections that hold exactly one record, keyed "main".
		shared = {
			guildSettings = {},
			recruitmentConfig = {},
			recruitmentSession = {},
		},

		recruitment = {
			templates = {},
			-- Local anti-spam memory (never synced): when we last posted and what.
			state = {
				sentTimes = {},
				lastTemplateId = "",
				lastText = "",
				lastSentAt = 0,
			},
		},

		sync = {
			protocolVersion = ns.Config.COMM_PROTOCOL_VERSION,
			lastSyncAt = 0,
			peers = {},
		},

		diagnostics = {
			lastRun = {},
		},
	}
end

-- Seeded only when the database is first created, so deleting them later sticks.
function Defaults.SeedRecruitmentTemplates()
	return {
		["tpl-en-1"] = {
			id = "tpl-en-1",
			name = "Friendly guild (EN)",
			language = "EN",
			enabled = true,
			updatedAt = 0,
			updatedBy = "default",
			text = "Looking for a friendly and active guild? Join Terceira Idade Ativa! Casual players welcome. Whisper us for an invite!",
		},
		["tpl-pt-1"] = {
			id = "tpl-pt-1",
			name = "Guilda amig\195\161vel (PT)",
			language = "PT",
			enabled = true,
			updatedAt = 0,
			updatedBy = "default",
			text = "Procurando uma guilda amig\195\161vel e ativa? Venha fazer parte da Terceira Idade Ativa! "
				.. "Jogadores casuais s\195\163o bem-vindos!",
		},
	}
end

-- Recruitment settings used until an officer saves their own. Automatic sending stays off:
-- the client needs a real click for every public-channel message (README section 6.1).
function Defaults.RecruitmentConfig()
	return {
		id = "main",
		autoSendAllowed = false,
		autoStartOnLogin = false,
		channelName = "",
		intervalMinutes = 15,
		maxPerHour = 4,
		rotation = "sequential",
		updatedAt = 0,
		updatedBy = "default",
	}
end
