local T = ...
local Helpers = require("helpers")

-- Profession auto-detection (Services/Professions.lua, Modules/Professions.lua). The fake client
-- (tests/fakewow.lua) mocks GetProfessions/GetProfessionInfo and C_SkillInfo with the signatures
-- documented in the README; these tests prove the addon's decisions, not that Forever returns
-- these values (README section 15).

local ALCHEMY, MINING, COOKING = 171, 186, 185

local function skill(name, id, rank, max, kind)
	return { name = name, skillID = id, rank = rank, maxRank = max, kind = kind or "primary" }
end

local function setup(options, character)
	local world = Helpers.NewGuild()
	options = options or {}
	local client = Helpers.Join(world, character or "Member Surname", T.root, options)
	return client, world
end

local function mineId(client, profession)
	return client.ns.Collections.ProfessionId(client.ns.Roster.PlayerName(), profession)
end

T.test("professions: GetProfessions is read first and saved into the character's own record", function()
	local client = setup({
		skills = { skill("Alchemy", ALCHEMY, 150, 225), skill("Mining", MINING, 75, 150), skill("Cooking", COOKING, 40, 75, "secondary") },
	})
	local P = client.ns.Professions
	local state, _, source = P.DetectionState()
	T.eq(state, "ok", "detection state")
	T.eq(source, "GetProfessions", "first API wins")
	local alchemy = P.Get(mineId(client, "Alchemy"))
	T.ok(alchemy, "alchemy saved")
	T.eq(alchemy.skill, 150, "skill")
	T.eq(alchemy.maxSkill, 225, "max skill")
	T.eq(alchemy.source, "detected", "source")
	T.eq(P.SourceOf(alchemy), "detected", "SourceOf")
	T.eq(alchemy.character, "Member Surname", "own character")
	T.eq(P.Get(mineId(client, "Mining")).skill, 75, "mining saved")
	T.eq(P.Get(mineId(client, "Cooking")), nil, "cooking is not a guild profession")
	T.eq(#P.List(), 2, "only the two primary professions")
	T.noErrors(client)
end)

T.test("professions: C_SkillInfo is the fallback when GetProfessions is not available or raises", function()
	local client = setup({ professionApi = "skillinfo", skills = { skill("Mining", MINING, 33, 75) } })
	local _, _, source = client.ns.Professions.DetectionState()
	T.eq(source, "C_SkillInfo", "skill lines used")
	T.eq(client.ns.Professions.Get(mineId(client, "Mining")).skill, 33, "saved")

	local raising = setup({ skills = { skill("Mining", MINING, 12, 75) }, skillApiFails = { book = true } })
	local _, _, source2 = raising.ns.Professions.DetectionState()
	T.eq(source2, "C_SkillInfo", "pcall caught the failing API and the next one was used")
	T.eq(raising.ns.Professions.Get(mineId(raising, "Mining")).skill, 12, "saved")
	T.noErrors(raising)
end)

T.test("professions: no usable API leaves detection unavailable and manual entry working", function()
	local none = setup({ professionApi = "none", skills = { skill("Mining", MINING, 33, 75) } })
	local state, reason = none.ns.Professions.DetectionState()
	T.eq(state, "unavailable", "state")
	T.ok(reason and #reason > 0, "reason given")
	T.eq(#none.ns.Professions.List(), 0, "nothing invented")
	local manual = none.ns.Professions.Save({ profession = "Mining", skill = 20 })
	T.ok(manual, "manual save works")
	T.eq(none.ns.Professions.SourceOf(manual), "manual", "manual source")
	T.noErrors(none)

	local failing = setup({ skills = { skill("Mining", MINING, 33, 75) }, skillApiFails = { book = true, skillinfo = true } })
	T.eq(failing.ns.Professions.DetectionState(), "unavailable", "both APIs raising")
	T.eq(#failing.ns.Professions.List(), 0, "nothing saved")
	T.noErrors(failing)
end)

T.test("professions: skill-line id and the English name both identify a profession", function()
	local byName = setup({ skills = { skill("Alchemy", 99999, 10, 75) } })
	T.ok(byName.ns.Professions.Get(mineId(byName, "Alchemy")), "unknown id, known English name")
	local byId = setup({ skills = { skill("Alquimia", ALCHEMY, 10, 75) } })
	T.ok(byId.ns.Professions.Get(mineId(byId, "Alchemy")), "known id, localized name")
	local neither = setup({ skills = { skill("Alquimia", 99999, 10, 75) } })
	T.eq(#neither.ns.Professions.List(), 0, "an unknown profession is skipped, not guessed")
	T.noErrors(neither)
end)

T.test("professions: events re-scan, writes happen only on change and spec/services are kept", function()
	local client, world = setup({ skills = { skill("Alchemy", ALCHEMY, 150, 225) } })
	local P = client.ns.Professions
	local id = mineId(client, "Alchemy")
	P.Save({ profession = "Alchemy", skill = 150, maxSkill = 225, source = "detected", spec = "Potions", services = "Flasks" })
	local before = P.Get(id).updatedAt
	world:Advance(5)
	client:Fire("SKILL_LINES_CHANGED")
	T.eq(P.Get(id).updatedAt, before, "unchanged numbers: no write")

	client.skills[1].rank = 160
	client:Fire("SKILL_LINES_CHANGED")
	local record = P.Get(id)
	T.eq(record.skill, 160, "new level saved")
	T.eq(record.spec, "Potions", "spec kept")
	T.eq(record.services, "Flasks", "services kept")
	T.eq(record.verified, false, "verification cleared by a change")

	client.skills[1].rank = 170
	client:Fire("TRADE_SKILL_LIST_UPDATE")
	T.eq(P.Get(id).skill, 170, "TRADE_SKILL_LIST_UPDATE re-scans")
	client.skills[1].rank = 180
	client:Fire("PLAYER_ENTERING_WORLD")
	T.eq(P.Get(id).skill, 180, "PLAYER_ENTERING_WORLD re-scans")
	T.noErrors(client)
end)

T.test("professions: a profession missing from a scan is never deleted automatically", function()
	local client = setup({ skills = { skill("Alchemy", ALCHEMY, 150, 225), skill("Mining", MINING, 75, 150) } })
	local P = client.ns.Professions
	table.remove(client.skills, 2)
	client:Fire("SKILL_LINES_CHANGED")
	T.ok(P.Get(mineId(client, "Mining")), "mining record kept")
	T.eq(P.Detected("Mining"), nil, "but no longer reported as detected")
	T.noErrors(client)
end)

T.test("professions: a manual record becomes detected once the client reports the profession", function()
	local client = setup({ skills = {} })
	local P = client.ns.Professions
	P.Save({ profession = "Mining", skill = 10 })
	T.eq(P.SourceOf(P.Get(mineId(client, "Mining"))), "manual", "typed in by hand")
	client.skills[1] = skill("Mining", MINING, 55, 75)
	client:Fire("SKILL_LINES_CHANGED")
	local record = P.Get(mineId(client, "Mining"))
	T.eq(record.skill, 55, "client value wins")
	T.eq(P.SourceOf(record), "detected", "relabelled")
end)

T.test("professions: records from before the change count as manual and validate", function()
	local client = setup({ professionApi = "none" })
	local Validation = client.ns.Validation
	local old = {
		id = "x", character = "Member Surname", profession = "Mining", skill = 50, spec = "", services = "",
		verified = false, verifiedBy = "", updatedAt = client.ns.Util.Now(), updatedBy = "Member Surname", rev = 1,
	}
	T.eq(client.ns.Professions.SourceOf(old), "manual", "no source field means manual")
	local clean = Validation.Profession(old, client.ns.Util.Now())
	T.ok(clean, "old record still valid")
	T.eq(clean.source, "manual", "defaults to manual")
	T.eq(clean.maxSkill, nil, "no max skill")
	local bad = Validation.Profession({ id = "y", character = "Member Surname", profession = "Mining", skill = 50, source = "hacked", maxSkill = 9999999,
		updatedAt = client.ns.Util.Now(), updatedBy = "Member Surname", rev = 1 }, client.ns.Util.Now())
	T.eq(bad and bad.source, "manual", "unknown source value becomes manual")
	T.eq(bad and bad.maxSkill, nil, "out-of-range max skill dropped")
end)

T.test("professions: detected values travel to an officer through the existing sync", function()
	local world = Helpers.NewGuild()
	local officer = Helpers.Join(world, "Officer Surname", T.root)
	local member = Helpers.Join(world, "Member Surname", T.root, { skills = { skill("Mining", MINING, 75, 150) } })
	world:Advance(60)
	local seen = officer.ns.Professions.Get(mineId(member, "Mining"))
	T.ok(seen, "officer received the member's profession")
	T.eq(seen.skill, 75, "skill")
	T.eq(seen.maxSkill, 150, "max skill")
	T.eq(seen.source, "detected", "source")
	T.noErrors(officer)
	T.noErrors(member)
end)

T.test("professions: the tab labels detected and manual data and locks the detected skill", function()
	local client = setup({ skills = { skill("Mining", MINING, 75, 150) } })
	client:Slash("")
	client.ns.Navigation.Show("professions")
	client.world:Advance(2)
	local page = client.ns.Navigation.GetPage("professions")
	local mine = page.Mine
	T.ok(Helpers.Choose(client, mine.Profession, "Mining"), "choose Mining")
	T.contains(mine.Source:GetText(), "Detectado automaticamente", "source label")
	T.eq(mine.Skill:GetValue(), "75", "skill from the game")
	T.eq(mine.Skill:GetAlpha(), 0.55, "detected skill field is greyed out and read-only")
	T.ok(mine.Max:GetText():find("150", 1, true), "max shown")

	T.ok(Helpers.Choose(client, mine.Profession, "Alchemy"), "choose Alchemy")
	T.contains(mine.Source:GetText(), "Manual", "undetected profession is manual")
	T.eq(mine.Skill:GetAlpha(), 1, "manual skill field is editable")
	mine.Skill:SetValue("30")
	mine.Save:Click()
	local saved = client.ns.Professions.Get(mineId(client, "Alchemy"))
	T.ok(saved, "manual save")
	T.eq(saved.skill, 30, "manual skill")
	T.eq(saved.source, "manual", "manual source")
	T.noErrors(client)
end)

T.test("professions: Detect now re-reads the client and reports an unavailable API", function()
	local client = setup({ skills = { skill("Mining", MINING, 75, 150) } })
	client:Slash("")
	client.ns.Navigation.Show("professions")
	local mine = client.ns.Navigation.GetPage("professions").Mine
	client.skills[1].rank = 80
	mine.Detect:Click()
	T.eq(client.ns.Professions.Get(mineId(client, "Mining")).skill, 80, "button re-scans")

	local none = setup({ professionApi = "none" })
	none:Slash("")
	none.ns.Navigation.Show("professions")
	local page = none.ns.Navigation.GetPage("professions")
	page.Mine.Detect:Click()
	T.noErrors(none)
end)

T.test("professions: an event name the client does not know does not break loading", function()
	local world = Helpers.NewGuild()
	local client = world:NewClient({ character = "Member Surname", repoDir = T.root, unknownEvents = { SKILL_LINES_CHANGED = true, TRADE_SKILL_LIST_UPDATE = true } })
	client:LoadAddon(T.root)
	client:Login()
	T.noErrors(client)
end)
