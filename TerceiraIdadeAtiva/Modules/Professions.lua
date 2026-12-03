local _, ns = ...

-- Professions tab. Entries are TYPED IN by members: the game does not give this addon a
-- verified way to read another character's recipes. Officers can mark an entry verified
-- after checking it in game; editing an entry clears the flag.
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

local function loadMine(page)
	local mine = page.Mine
	local profession = mine.Profession:GetValue()
	local record = ns.Professions.Get(ns.Collections.ProfessionId(ns.Roster.PlayerName(), profession))
	mine.Skill:SetValue(record and tostring(record.skill) or "")
	mine.Spec:SetValue(record and record.spec or "")
	mine.Services:SetValue(record and record.services or "")
	mine.Remove:SetDisabledState(record == nil, "You have no entry for this profession.")
	mine.Feedback:Set("muted", record and (record.verified and "Verified by " .. record.verifiedBy .. ". Editing clears this." or "Entered by you.") or "")
end

local function createMine(page, parent, anchor)
	local mine = CreateFrame("Frame", nil, parent)
	mine:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -10)
	mine:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", -12, 10)

	mine.Heading = Forms.CreateLabel(mine, "MY ENTRY (current character)")
	mine.Heading:SetPoint("TOPLEFT", 0, 0)

	local values = {}
	for _, name in ipairs(ns.Config.PROFESSIONS) do
		values[#values + 1] = { value = name, label = name }
	end
	mine.Profession = Forms.CreateCycle(mine, {
		width = 150,
		prefix = "Profession: ",
		values = values,
		onChange = function()
			loadMine(page)
		end,
	})
	mine.Profession:SetPoint("TOPLEFT", mine.Heading, "BOTTOMLEFT", 0, -4)

	local skillLabel = Forms.CreateLabel(mine, "Skill")
	skillLabel:SetPoint("LEFT", mine.Profession, "RIGHT", 10, 0)
	mine.Skill = Forms.CreateEditBox(mine, { width = 46, maxLetters = 3, numeric = true })
	mine.Skill:SetPoint("LEFT", skillLabel, "RIGHT", 6, 0)
	local specLabel = Forms.CreateLabel(mine, "Specialisation")
	specLabel:SetPoint("LEFT", mine.Skill, "RIGHT", 10, 0)
	mine.Spec = Forms.CreateEditBox(mine, { width = 110, maxLetters = ns.Validation.LIMITS.short })
	mine.Spec:SetPoint("LEFT", specLabel, "RIGHT", 6, 0)

	local servicesLabel = Forms.CreateLabel(mine, "Services offered (e.g. \"Can craft X, tip appreciated\")")
	servicesLabel:SetPoint("TOPLEFT", mine.Profession, "BOTTOMLEFT", 0, -8)
	mine.Services = Forms.CreateEditBox(mine, { width = 370, maxLetters = ns.Validation.LIMITS.notes })
	mine.Services:SetPoint("TOPLEFT", servicesLabel, "BOTTOMLEFT", 0, -2)

	mine.Save = Components.CreateButton(mine, "Save", {
		width = 80,
		onClick = function()
			local skill = tonumber(mine.Skill:GetValue())
			if not skill then
				mine.Feedback:Set("error", "Enter your skill level as a number.")
				return
			end
			local record, reason = ns.Professions.Save({
				profession = mine.Profession:GetValue(),
				skill = skill,
				spec = mine.Spec:GetValue(),
				services = mine.Services:GetValue(),
			})
			if not record then
				mine.Feedback:Set("error", reason)
				return
			end
			page.List:SetSelectedKey(record.id)
			Tab.Refresh(page)
			mine.Feedback:Set("ok", "Saved and shared with online members.")
		end,
	})
	mine.Save:SetPoint("TOPLEFT", mine.Services, "BOTTOMLEFT", 0, -8)
	mine.Remove = Forms.CreateConfirmButton(mine, "Remove mine", {
		width = 110,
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
	mine.Feedback = Forms.CreateFeedback(mine)
	mine.Feedback:SetPoint("TOPLEFT", mine.Save, "BOTTOMLEFT", 0, -6)
	mine.Feedback:SetPoint("RIGHT", mine, "RIGHT", 0, 0)
	return mine
end

local function createDetail(page, parent)
	local detail = CreateFrame("Frame", nil, parent)
	detail:SetPoint("TOPLEFT", parent.Divider, "BOTTOMLEFT", 0, -8)
	detail:SetPoint("RIGHT", parent, "RIGHT", -12, 0)
	detail:SetHeight(130)

	detail.Title = Theme.CreateText(detail, "GameFontNormalLarge", colors.text)
	detail.Title:SetPoint("TOPLEFT", 0, 0)
	detail.Title:SetPoint("RIGHT", detail, "RIGHT", 0, 0)
	detail.Title:SetJustifyH("LEFT")

	detail.Info = Theme.CreateText(detail, "GameFontHighlightSmall", colors.text)
	detail.Info:SetPoint("TOPLEFT", detail.Title, "BOTTOMLEFT", 0, -6)
	detail.Info:SetPoint("RIGHT", detail, "RIGHT", 0, 0)
	detail.Info:SetJustifyH("LEFT")
	detail.Info:SetJustifyV("TOP")
	detail.Info:SetHeight(58)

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
	local heading = Components.CreateModuleHeading(page, "Professions", "Who can craft what. Typed in by members; officers can verify entries.")
	page.filter = {}
	local function changed()
		Tab.Refresh(page)
	end

	local values = { { value = false, label = "All" } }
	for _, name in ipairs(ns.Config.PROFESSIONS) do
		values[#values + 1] = { value = name, label = name }
	end
	page.ProfessionFilter = Forms.CreateCycle(page, {
		width = 170,
		prefix = "Show: ",
		values = values,
		onChange = function(value)
			page.filter.profession = value or nil
			changed()
		end,
	})
	page.ProfessionFilter:SetPoint("TOPLEFT", heading.Divider, "BOTTOMLEFT", 0, -10)

	page.Search = Forms.CreateEditBox(page, {
		width = 150,
		hint = "Search",
		maxLetters = 40,
		onChange = function(text)
			page.filter.search = text
			changed()
		end,
	})
	page.Search:SetPoint("LEFT", page.ProfessionFilter, "RIGHT", 8, 0)

	page.Verified = Forms.CreateToggle(page, "Verified only", {
		onChange = function(checked)
			page.filter.verifiedOnly = checked or nil
			changed()
		end,
	})
	page.Verified:SetPoint("LEFT", page.Search, "RIGHT", 10, 0)

	page.List = Forms.CreateList(page, {
		{ label = "Character", width = 130 },
		{ label = "Profession", width = 100 },
		{ label = "Skill", width = 46 },
		{ label = "Status" },
	}, {
		visibleRows = 13,
		onSelect = function()
			Tab.Refresh(page)
		end,
	})
	page.List:SetPoint("TOPLEFT", page.ProfessionFilter, "BOTTOMLEFT", 0, -8)
	page.List:SetWidth(450)
	page.List:SetEmptyState("empty", "No professions entered", "Members add their own below, on the right.")

	page.Panel = Components.CreatePanel(page, "Entry")
	page.Panel:SetPoint("TOPLEFT", page.List, "TOPRIGHT", 8, 0)
	page.Panel:SetPoint("BOTTOMRIGHT", page, "BOTTOMRIGHT", 0, 0)
	page.Detail = createDetail(page, page.Panel)
	page.Mine = createMine(page, page.Panel, page.Detail)
	loadMine(page)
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
				tostring(record.skill),
				record.verified and "|cff55cc66Verified|r" or Theme.Muted("Member-entered"),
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
		detail.Title:SetText(("%s  -  %s %d"):format(record.character, record.profession, record.skill))
		local lines = {
			"Specialisation: " .. (record.spec ~= "" and record.spec or "-"),
			"Services: " .. (record.services ~= "" and record.services or "-"),
			record.verified and ("|cff55cc66Verified by " .. record.verifiedBy .. "|r") or Theme.Muted("Entered by the member; not verified."),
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
end

ns.Navigation.RegisterModule("professions", Tab)
