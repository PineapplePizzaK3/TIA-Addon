local _, ns = ...

-- Professions tab. The logged-in character's professions are read from the game client
-- (Professions.Detect) and labelled "Detectado automaticamente"; anything else is typed in by
-- the member and labelled "Manual", because the game gives this addon no way to read another
-- character's skills. Officers can mark an entry verified after checking it in game; editing an
-- entry clears the flag.
local Theme = ns.Theme
local Components = ns.Components
local Forms = ns.Forms
local Util = ns.Util
local colors = Theme.colors

local Tab = {}
ns.ProfessionsTab = Tab

local function selectedRecord(page)
	local key = page.List:GetSelectedKey()
	return key and ns.Professions.Get(key) or nil
end

local DETECTED_LABEL = "Detectado automaticamente"
local MANUAL_LABEL = "Manual"
local SYNCED_LABEL = "Sincronizado de outro membro"

-- Short list badge for a stored record on THIS computer.
local function originBadge(record)
	local origin = ns.Professions.OriginOf(record)
	if origin == "synced" then
		return "Sincronizado"
	elseif origin == "detected" then
		return "Detectado"
	end
	return "Manual"
end

-- Detail line: honest origin, plus the owner's claimed source when the copy was synced.
local function originDetail(record)
	local origin = ns.Professions.OriginOf(record)
	if origin == "synced" then
		local claimed = ns.Professions.SourceOf(record) == "detected" and "claimed detected" or "claimed manual"
		local from = record.syncedFrom and (" from " .. record.syncedFrom) or ""
		return SYNCED_LABEL .. from .. " (" .. claimed .. "; not proof)", false
	elseif origin == "detected" then
		return DETECTED_LABEL, true
	end
	return MANUAL_LABEL, false
end

-- Text and colour that say where the selected profession's numbers come from (mine form).
local function sourceText(profession)
	local detected = ns.Professions.Detected(profession)
	local record = ns.Professions.Get(ns.Collections.ProfessionId(ns.Roster.PlayerName(), profession))
	if detected then
		return DETECTED_LABEL, true
	end
	if record then
		return originDetail(record)
	end
	local state = ns.Professions.DetectionState()
	if state == "unavailable" then
		return MANUAL_LABEL .. " (detec\195\167\195\163o indispon\195\173vel)", false
	elseif state == "ok" then
		return MANUAL_LABEL .. " (n\195\163o detectada)", false
	end
	return MANUAL_LABEL, false
end

local function mineSignature(profession)
	local detected = ns.Professions.Detected(profession)
	local record = ns.Professions.Get(ns.Collections.ProfessionId(ns.Roster.PlayerName(), profession))
	return table.concat({
		detected and ("d" .. detected.skill .. "/" .. tostring(detected.maxSkill)) or "-",
		record and (record.skill .. "/" .. tostring(record.maxSkill) .. ns.Professions.SourceOf(record)) or "-",
	}, "|")
end

local function loadMine(page)
	local mine = page.Mine
	local profession = mine.Profession:GetValue()
	local detected = ns.Professions.Detected(profession)
	local record = ns.Professions.Get(ns.Collections.ProfessionId(ns.Roster.PlayerName(), profession))
	local skill = detected and detected.skill or (record and record.skill)
	local maxSkill = detected and detected.maxSkill or (record and record.maxSkill)
	mine.Skill:SetValue(skill and tostring(skill) or "")
	mine.Max:SetText(maxSkill and ("/ " .. maxSkill) or "")
	mine.Spec:SetValue(record and record.spec or "")
	mine.Services:SetValue(record and record.services or "")
	-- A detected level is the game's number: it cannot be typed over, only spec and services can.
	mine.Skill:SetEnabled(detected == nil)
	local label, isDetected = sourceText(profession)
	mine.Source:SetText(isDetected and Theme.Accent(label) or Theme.Muted(label))
	mine.Remove:SetDisabledState(record == nil, "You have no entry for this profession.")
	mine.Detect:SetDisabledState(false)
	mine.loadedSignature = mineSignature(profession)
	if record then
		local origin = ns.Professions.OriginOf(record)
		local note
		if record.verified then
			note = "Verified by " .. record.verifiedBy .. ". Editing clears this."
		elseif origin == "synced" then
			note = "Copy received from a guild peer; addon messages are not authentication."
		elseif origin == "detected" then
			note = "Read from the game for this character."
		else
			note = "Entered by you."
		end
		mine.Feedback:Set("muted", note)
	else
		mine.Feedback:Set("muted", "")
	end
end

local function createMine(page, parent, anchor)
	local mine = CreateFrame("Frame", nil, parent)
	mine:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -10)
	mine:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", -12, 10)

	mine.Heading = Forms.CreateLabel(mine, "MY PROFESSIONS (current character)")
	mine.Heading:SetPoint("TOPLEFT", 0, 0)

	local values = {}
	for _, name in ipairs(ns.Config.PROFESSIONS) do
		values[#values + 1] = { value = name, label = name }
	end
	mine.Profession = Forms.CreateDropdown(mine, {
		width = 150,
		prefix = "",
		values = values,
		onChange = function()
			loadMine(page)
		end,
	})
	mine.Profession:SetPoint("TOPLEFT", mine.Heading, "BOTTOMLEFT", 0, -4)

	mine.Source = Theme.SingleLine(Theme.CreateText(mine, Theme.fonts.small, colors.text))
	mine.Source:SetPoint("LEFT", mine.Profession, "RIGHT", 10, 0)
	mine.Source:SetPoint("RIGHT", mine, "RIGHT", 0, 0)
	mine.Source:SetJustifyH("LEFT")

	mine.Skill = Forms.CreateEditBox(mine, { width = 46, maxLetters = 3, numeric = true })
	mine.Skill:SetPoint("TOPLEFT", mine.Profession, "BOTTOMLEFT", 34, -8)
	local skillLabel = Forms.CreateLabel(mine, "Skill")
	skillLabel:SetPoint("RIGHT", mine.Skill, "LEFT", -6, 0)
	mine.Max = Theme.SingleLine(Theme.CreateText(mine, Theme.fonts.small, colors.textMuted))
	mine.Max:SetPoint("LEFT", mine.Skill, "RIGHT", 8, 0)
	mine.Max:SetWidth(44)
	mine.Max:SetJustifyH("LEFT")
	mine.Spec = Forms.CreateEditBox(mine, { width = 130, maxLetters = ns.Validation.LIMITS.short })
	mine.Spec:SetPoint("LEFT", mine.Max, "RIGHT", 40, 0)
	local specLabel = Forms.CreateLabel(mine, "Spec.")
	specLabel:SetPoint("RIGHT", mine.Spec, "LEFT", -6, 0)

	local servicesLabel = Forms.CreateLabel(mine, "Services offered (e.g. \"Can craft X, tip appreciated\")")
	servicesLabel:SetPoint("TOPLEFT", mine.Skill, "BOTTOMLEFT", -34, -8)
	mine.Services = Forms.CreateEditBox(mine, { width = 340, maxLetters = ns.Validation.LIMITS.notes })
	mine.Services:SetPoint("TOPLEFT", servicesLabel, "BOTTOMLEFT", 0, -2)

	mine.Save = Components.CreateButton(mine, "Save", {
		width = 70,
		onClick = function()
			local profession = mine.Profession:GetValue()
			local detected = ns.Professions.Detected(profession)
			local skill = detected and detected.skill or tonumber(mine.Skill:GetValue())
			if not skill then
				mine.Feedback:Set("error", "Enter your skill level as a number.")
				return
			end
			local record, reason = ns.Professions.Save({
				profession = profession,
				skill = skill,
				maxSkill = detected and detected.maxSkill or nil,
				source = detected and "detected" or "manual",
				spec = mine.Spec:GetValue(),
				services = mine.Services:GetValue(),
			})
			if not record then
				mine.Feedback:Set("error", reason)
				return
			end
			page.List:SetSelectedKey(record.id)
			Tab.Refresh(page)
			loadMine(page)
			mine.Feedback:Set("ok", "Saved and shared with online members.")
		end,
	})
	mine.Save:SetPoint("TOPLEFT", mine.Services, "BOTTOMLEFT", 0, -8)
	mine.Remove = Forms.CreateConfirmButton(mine, "Remove mine", {
		width = 100,
		confirmLabel = "Sure?",
		onConfirm = function()
			local id = ns.Collections.ProfessionId(ns.Roster.PlayerName(), mine.Profession:GetValue())
			local _, reason = ns.Professions.Remove(id)
			Tab.Refresh(page)
			loadMine(page)
			if reason then
				mine.Feedback:Set("error", reason)
			end
		end,
	})
	mine.Remove:SetPoint("LEFT", mine.Save, "RIGHT", 6, 0)
	mine.Detect = Components.CreateButton(mine, "Detect now", {
		width = 100,
		tooltip = "Read my professions from the game",
		tooltipLines = { "Reads your skills from the game client and saves them.", "Runs by itself at login and when a skill changes." },
		onClick = function()
			local result, written = ns.Professions.Detect()
			Tab.Refresh(page)
			loadMine(page)
			if not result.ok then
				mine.Feedback:Set("error", "Detection is unavailable: " .. tostring(result.reason) .. " Enter your professions by hand.")
			elseif #result.entries == 0 then
				mine.Feedback:Set("muted", "The game reported no primary professions for this character.")
			else
				mine.Feedback:Set("ok", ("Detected %d profession(s), %d updated."):format(#result.entries, written))
			end
		end,
	})
	mine.Detect:SetPoint("LEFT", mine.Remove, "RIGHT", 6, 0)
	mine.Feedback = Forms.CreateFeedback(mine)
	mine.Feedback:SetPoint("TOPLEFT", mine.Save, "BOTTOMLEFT", 0, -6)
	mine.Feedback:SetPoint("RIGHT", mine, "RIGHT", 0, 0)
	return mine
end

local function createDetail(page, parent)
	local detail = CreateFrame("Frame", nil, parent)
	detail:SetPoint("TOPLEFT", parent.Divider, "BOTTOMLEFT", 0, -8)
	detail:SetPoint("RIGHT", parent, "RIGHT", -12, 0)
	detail:SetHeight(128)

	detail.Title = Theme.SingleLine(Theme.CreateText(detail, Theme.fonts.large, colors.text))
	detail.Title:SetPoint("TOPLEFT", 0, 0)
	detail.Title:SetPoint("RIGHT", detail, "RIGHT", 0, 0)
	detail.Title:SetJustifyH("LEFT")

	detail.Info = Theme.CreateText(detail, Theme.fonts.small, colors.text)
	detail.Info:SetPoint("TOPLEFT", detail.Title, "BOTTOMLEFT", 0, -6)
	detail.Info:SetPoint("RIGHT", detail, "RIGHT", 0, 0)
	detail.Info:SetJustifyH("LEFT")
	detail.Info:SetJustifyV("TOP")
	detail.Info:SetHeight(66)
	Theme.LimitLines(detail.Info, 5)

	detail.Verify = Components.CreateButton(detail, "Verify", { width = 90 })
	detail.Verify:SetPoint("BOTTOMLEFT", 0, 0)
	detail.Verify.onClick = function()
		local record = selectedRecord(page)
		if record then
			local _, reason = ns.Professions.SetVerified(record.id, not record.verified)
			detail.Feedback:Set(reason and "error" or "ok", reason or (record.verified and "Verification removed." or "Marked as verified."))
			Tab.Refresh(page)
		end
	end
	detail.Delete = Forms.CreateConfirmButton(detail, "Remove entry", {
		width = 100,
		confirmLabel = "Sure?",
		onConfirm = function()
			local record = selectedRecord(page)
			if record then
				local _, reason = ns.Professions.Remove(record.id)
				detail.Feedback:Set(reason and "error" or "ok", reason or "Entry removed.")
				Tab.Refresh(page)
			end
		end,
	})
	detail.Delete:SetPoint("LEFT", detail.Verify, "RIGHT", 6, 0)
	detail.Feedback = Forms.CreateFeedback(detail)
	detail.Feedback:SetPoint("LEFT", detail.Delete, "RIGHT", 8, 0)
	detail.Feedback:SetPoint("RIGHT", detail, "RIGHT", 0, 0)

	detail.Empty = Components.CreateStateMessage(detail, { compact = true })
	detail.Empty:SetPoint("TOPLEFT", 0, 0)
	detail.Empty:SetPoint("BOTTOMRIGHT", 0, 30)
	return detail
end

function Tab.Create(page)
	Components.CreateModuleHeading(page, "Professions", "Who can craft what. Your own are detected from the game; the rest is typed in. Officers can verify.")
	page.filter = {}
	page.Filters = CreateFrame("Frame", nil, page)
	page.Filters:SetHeight(24)
	local function changed()
		Tab.Refresh(page)
	end

	local values = { { value = false, label = "All" } }
	for _, name in ipairs(ns.Config.PROFESSIONS) do
		values[#values + 1] = { value = name, label = name }
	end
	page.ProfessionFilter = Forms.CreateDropdown(page.Filters, {
		width = 170,
		prefix = "Show: ",
		values = values,
		onChange = function(value)
			page.filter.profession = value or nil
			changed()
		end,
	})
	page.ProfessionFilter:SetPoint("TOPLEFT", page.Filters, "TOPLEFT", 0, 0)

	page.Search = Forms.CreateEditBox(page.Filters, {
		width = 150,
		hint = "Search",
		maxLetters = 40,
		onChange = function(text)
			page.filter.search = text
			changed()
		end,
	})
	page.Search:SetPoint("LEFT", page.ProfessionFilter, "RIGHT", 8, 0)

	page.Verified = Forms.CreateToggle(page.Filters, "Verified only", {
		onChange = function(checked)
			page.filter.verifiedOnly = checked or nil
			changed()
		end,
	})
	page.Verified:SetPoint("LEFT", page.Search, "RIGHT", 10, 0)

	page.List = Forms.CreateList(page, {
		{ label = "Character", width = 130 },
		{ label = "Profession", width = 100 },
		{ label = "Skill", width = 62 },
		{ label = "Status" },
	}, {
		visibleRows = 13,
		onSelect = function()
			Tab.Refresh(page)
		end,
	})
	page.List:SetEmptyState("empty", "No professions entered", "Members add their own below, on the right.")

	page.Panel = Components.CreatePanel(page, "Entry")
	page.Detail = createDetail(page, page.Panel)
	page.Mine = createMine(page, page.Panel, page.Detail)
	loadMine(page)

	ns.Layout.Arrange(page, "professions", {
		filters = page.Filters,
		list = page.List,
		details = page.Panel,
	}, Theme.spacing.headingHeight)
end

function Tab.Refresh(page)
	local isOfficer = ns.Permissions.IsOfficer()
	local list = ns.Professions.List(page.filter)
	local rows = {}
	for _, record in ipairs(list) do
		rows[#rows + 1] = {
			key = record.id,
			cells = {
				record.character,
				record.profession,
				record.maxSkill and ("%d/%d"):format(record.skill, record.maxSkill) or tostring(record.skill),
				record.verified and "|cff55cc66Verified|r" or Theme.Muted(originBadge(record)),
			},
		}
	end
	page.List:SetData(rows)

	local record = selectedRecord(page)
	if not record and list[1] then
		record = list[1]
		page.List:SetSelectedKey(record.id)
	end

	local detail = page.Detail
	for _, widget in ipairs({ detail.Title, detail.Info }) do
		Components.SetVisible(widget, record ~= nil)
	end
	Components.SetVisible(detail.Empty, record == nil)
	if record then
		detail.Title:SetText(("%s  -  %s %s"):format(record.character, record.profession, record.maxSkill and ("%d/%d"):format(record.skill, record.maxSkill) or tostring(record.skill)))
		local origin = ns.Professions.OriginOf(record)
		local originLabel = originDetail(record)
		local trustNote
		if record.verified then
			trustNote = "|cff55cc66Verified by " .. record.verifiedBy .. "|r"
		elseif origin == "synced" then
			trustNote = Theme.Muted("Received over guild addon messages; not authentication. Ask an officer to verify.")
		elseif origin == "detected" then
			trustNote = Theme.Muted("Read by the member's game client; not verified by an officer.")
		else
			trustNote = Theme.Muted("Entered by the member; not verified.")
		end
		local lines = {
			"Origin: " .. originLabel,
			"Specialisation: " .. (record.spec ~= "" and record.spec or "-"),
			"Services: " .. (record.services ~= "" and record.services or "-"),
			trustNote,
			Theme.Muted(("Last updated by %s, %s"):format(record.updatedBy, Util.FormatDate(record.updatedAt))),
		}
		detail.Info:SetText(table.concat(lines, "\n"))
	else
		detail.Empty:SetState("empty", "Nothing selected", "Pick an entry on the left.")
	end
	local reason = "Only officers can verify or remove other members' entries."
	detail.Verify:SetLabel(record and record.verified and "Unverify" or "Verify")
	detail.Verify:SetDisabledState(not isOfficer or not record, isOfficer and "Select an entry first." or reason)
	local ownRecord = record and ns.Util.SameCharacter(record.character, ns.Roster.PlayerName())
	detail.Delete:SetDisabledState(not record or not (isOfficer or ownRecord), record and reason or "Select an entry first.")

	local profession = page.Mine.Profession:GetValue()
	if page.Mine.loadedSignature ~= mineSignature(profession) then
		loadMine(page)
	end
end

ns.Navigation.RegisterModule("professions", Tab)
