local _, ns = ...

-- Members tab. Three data sources are kept visibly apart:
--   "From the game"   guild roster (level, class, rank, zone, online)
--   "Member-entered"  alts / roles / notes typed in by the member or an officer, synced
--   professions       detected or member-entered (labelled), edited in the Professions tab
local Theme = ns.Theme
local Components = ns.Components
local Forms = ns.Forms
local Util = ns.Util
local colors = Theme.colors

local Tab = {}
ns.MembersTab = Tab

local SORT_VALUES = {
	{ value = "name", label = "Name" },
	{ value = "level", label = "Level" },
	{ value = "rank", label = "Rank" },
	{ value = "class", label = "Class" },
	{ value = "online", label = "Online first" },
}

local function statusText(entry)
	if not entry.online then
		return Theme.Muted("Offline")
	elseif entry.away then
		return "|cffffb347Away|r"
	elseif entry.mobile then
		return "|cff8ec8ffMobile|r"
	end
	return "|cff55cc66Online|r"
end

local function selectedEntry(page)
	local key = page.List:GetSelectedKey()
	return key and ns.Roster.Find(key) or nil
end

local function canEditMeta(entry)
	return ns.Permissions.IsOfficer() or ns.Members.IsMe(entry)
end

local function openEditor(page, entry)
	local editor = page.Editor
	local meta = ns.Members.GetMeta(entry.name)
	page.Detail:Hide()
	editor:Show()
	editor.Heading:SetText("Edit extras for " .. entry.name)
	editor.Alts:SetValue(meta and meta.alts or "")
	editor.Roles:SetValue(meta and meta.roles or "")
	editor.Notes:SetValue(meta and meta.notes or "")
	editor.Feedback:Set("muted", "")
end

local function closeEditor(page)
	page.Editor:Hide()
	page.Detail:Show()
end

local function createEditor(page, parent)
	local editor = CreateFrame("Frame", nil, parent)
	editor:SetPoint("TOPLEFT", parent.Divider, "BOTTOMLEFT", 0, -8)
	editor:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", -12, 10)
	editor.Heading = Theme.SingleLine(Theme.CreateText(editor, Theme.fonts.normal, colors.text))
	editor.Heading:SetPoint("TOPLEFT", 0, 0)
	editor.Heading:SetPoint("RIGHT", editor, "RIGHT", 0, 0)
	editor.Heading:SetJustifyH("LEFT")

	local lim = ns.Validation.LIMITS
	local function add(labelText, anchor, options)
		local label = Forms.CreateLabel(editor, labelText)
		label:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -8)
		options.width = 330
		local box = Forms.CreateEditBox(editor, options)
		box:SetPoint("TOPLEFT", label, "BOTTOMLEFT", 0, -2)
		return box
	end
	editor.Alts = add("Alts (names, member-entered)", editor.Heading, { maxLetters = lim.short })
	editor.Roles = add("Preferred roles (e.g. Tank, Healer)", editor.Alts, { maxLetters = lim.short })
	editor.Notes = add("Notes", editor.Roles, { multiline = true, height = 80, maxLetters = lim.notes })

	editor.Save = Components.CreateButton(editor, "Save", {
		width = 80,
		onClick = function()
			local entry = selectedEntry(page)
			if not entry then
				return
			end
			local record, reason = ns.Members.SaveMeta(entry.name, {
				alts = editor.Alts:GetValue(),
				roles = editor.Roles:GetValue(),
				notes = editor.Notes:GetValue(),
			})
			if not record then
				editor.Feedback:Set("error", reason)
				return
			end
			closeEditor(page)
			Tab.Refresh(page)
		end,
	})
	editor.Save:SetPoint("TOPLEFT", editor.Notes, "BOTTOMLEFT", 0, -10)
	editor.Cancel = Components.CreateButton(editor, "Cancel", {
		width = 80,
		onClick = function()
			closeEditor(page)
		end,
	})
	editor.Cancel:SetPoint("LEFT", editor.Save, "RIGHT", 6, 0)
	editor.Clear = Forms.CreateConfirmButton(editor, "Clear extras", {
		width = 100,
		confirmLabel = "Sure?",
		onConfirm = function()
			local entry = selectedEntry(page)
			if entry then
				local _, reason = ns.Members.RemoveMeta(entry.name)
				if reason then
					editor.Feedback:Set("error", reason)
					return
				end
				closeEditor(page)
				Tab.Refresh(page)
			end
		end,
	})
	editor.Clear:SetPoint("LEFT", editor.Cancel, "RIGHT", 6, 0)
	editor.Feedback = Forms.CreateFeedback(editor)
	editor.Feedback:SetPoint("TOPLEFT", editor.Save, "BOTTOMLEFT", 0, -6)
	editor.Feedback:SetPoint("RIGHT", editor, "RIGHT", 0, 0)
	editor:Hide()
	return editor
end

local function createDetail(page, parent)
	local detail = CreateFrame("Frame", nil, parent)
	detail:SetPoint("TOPLEFT", parent.Divider, "BOTTOMLEFT", 0, -8)
	detail:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", -12, 10)

	detail.Name = Theme.SingleLine(Theme.CreateText(detail, Theme.fonts.large, colors.text))
	detail.Name:SetPoint("TOPLEFT", 0, 0)
	detail.Name:SetPoint("RIGHT", detail, "RIGHT", 0, 0)
	detail.Name:SetJustifyH("LEFT")

	detail.GameHeading = Forms.CreateLabel(detail, "FROM THE GAME")
	detail.GameHeading:SetPoint("TOPLEFT", detail.Name, "BOTTOMLEFT", 0, -8)
	detail.Rows = {}
	local previous = detail.GameHeading
	for _, key in ipairs({ "Level", "Class", "Rank", "Zone", "Status" }) do
		local row = Components.CreateKeyValue(detail, key, 70)
		row:SetPoint("TOPLEFT", previous, "BOTTOMLEFT", 0, -3)
		row:SetPoint("RIGHT", detail, "RIGHT", 0, 0)
		detail.Rows[key] = row
		previous = row
	end

	detail.ExtraHeading = Forms.CreateLabel(detail, "MEMBER-ENTERED (not verified by the game)")
	detail.ExtraHeading:SetPoint("TOPLEFT", previous, "BOTTOMLEFT", 0, -10)
	detail.Extra = Theme.CreateText(detail, Theme.fonts.small, colors.text)
	detail.Extra:SetPoint("TOPLEFT", detail.ExtraHeading, "BOTTOMLEFT", 0, -4)
	detail.Extra:SetPoint("RIGHT", detail, "RIGHT", 0, 0)
	detail.Extra:SetJustifyH("LEFT")
	detail.Extra:SetJustifyV("TOP")
	detail.Extra:SetHeight(86)
	Theme.LimitLines(detail.Extra, 6)

	detail.ProfHeading = Forms.CreateLabel(detail, "PROFESSIONS (detected or member-entered)")
	detail.ProfHeading:SetPoint("TOPLEFT", detail.Extra, "BOTTOMLEFT", 0, -6)
	detail.Professions = Theme.CreateText(detail, Theme.fonts.small, colors.text)
	detail.Professions:SetPoint("TOPLEFT", detail.ProfHeading, "BOTTOMLEFT", 0, -4)
	detail.Professions:SetPoint("RIGHT", detail, "RIGHT", 0, 0)
	detail.Professions:SetJustifyH("LEFT")
	detail.Professions:SetJustifyV("TOP")
	detail.Professions:SetHeight(44)
	Theme.LimitLines(detail.Professions, 3)

	detail.Edit = Components.CreateButton(detail, "Edit extras", { width = 100 })
	detail.Edit:SetPoint("BOTTOMLEFT", 0, 0)
	detail.Edit.onClick = function()
		local entry = selectedEntry(page)
		if entry then
			openEditor(page, entry)
		end
	end

	detail.Empty = Components.CreateStateMessage(detail, { compact = true })
	detail.Empty:SetPoint("TOPLEFT", 0, 0)
	detail.Empty:SetPoint("BOTTOMRIGHT", 0, 0)
	return detail
end

local function createFilters(page)
	page.filter = { sort = "name" }
	local bar = CreateFrame("Frame", nil, page)
	bar:SetHeight(22)
	local function changed()
		Tab.Refresh(page)
	end

	page.Search = Forms.CreateEditBox(bar, {
		width = 170,
		hint = "Search name, class, rank",
		maxLetters = 40,
		onChange = function(text)
			page.filter.search = text
			changed()
		end,
	})
	page.Search:SetPoint("TOPLEFT", bar, "TOPLEFT", 0, 0)

	page.Online = Forms.CreateToggle(bar, "Online only", {
		onChange = function(checked)
			page.filter.onlineOnly = checked or nil
			changed()
		end,
	})
	page.Online:SetPoint("LEFT", page.Search, "RIGHT", 10, 0)

	page.ClassFilter = Forms.CreateDropdown(bar, {
		width = 170,
		prefix = "Class: ",
		values = { { value = false, label = "All" } },
		onChange = function(value)
			page.filter.classFile = value or nil
			changed()
		end,
	})
	page.ClassFilter:SetPoint("LEFT", page.Online, "RIGHT", 10, 0)

	page.RankFilter = Forms.CreateDropdown(bar, {
		width = 160,
		prefix = "Rank: ",
		values = { { value = false, label = "All" } },
		onChange = function(value)
			page.filter.rankIndex = value or nil
			changed()
		end,
	})
	page.RankFilter:SetPoint("LEFT", page.ClassFilter, "RIGHT", 6, 0)

	page.Sort = Forms.CreateDropdown(bar, {
		width = 140,
		prefix = "Sort: ",
		values = SORT_VALUES,
		onChange = function(value)
			page.filter.sort = value
			changed()
		end,
	})
	page.Sort:SetPoint("LEFT", page.RankFilter, "RIGHT", 6, 0)
	return bar
end

function Tab.Create(page)
	Components.CreateModuleHeading(page, "Members", "Guild roster from the game, plus extras that members and officers add.")
	page.Filters = createFilters(page)

	page.List = Forms.CreateList(page, {
		{ label = "Name", width = 140 },
		{ label = "Lvl", width = 36 },
		{ label = "Class", width = 84 },
		{ label = "Rank", width = 96 },
		{ label = "Status" },
	}, {
		visibleRows = 13,
		onSelect = function()
			closeEditor(page)
			Tab.Refresh(page)
		end,
	})

	page.Panel = Components.CreatePanel(page, "Member")
	page.Detail = createDetail(page, page.Panel)
	page.Editor = createEditor(page, page.Panel)

	ns.Layout.Arrange(page, "members", {
		filters = page.Filters,
		list = page.List,
		details = page.Panel,
	}, Theme.spacing.headingHeight)
end

local function classValues()
	local values = { { value = false, label = "All" } }
	for _, item in ipairs(ns.Members.Classes()) do
		values[#values + 1] = { value = item.classFile, label = item.className }
	end
	return values
end

local function rankValues()
	local values = { { value = false, label = "All" } }
	for _, item in ipairs(ns.Members.Ranks()) do
		values[#values + 1] = { value = item.rankIndex, label = item.rankName }
	end
	return values
end

local function professionsText(character)
	local parts = {}
	for _, record in ipairs(ns.Professions.ForCharacter(character)) do
		local level = record.maxSkill and ("%d/%d"):format(record.skill, record.maxSkill) or tostring(record.skill)
		local origin = ns.Professions.OriginOf(record)
		local label = origin == "synced" and "synced" or (origin == "detected" and "detected" or "manual")
		parts[#parts + 1] = ("%s %s (%s%s)"):format(record.profession, level, record.verified and "verified, " or "", label)
	end
	if #parts == 0 then
		return Theme.Muted("None known. Members' own are detected; others add theirs in the Professions tab.")
	end
	return table.concat(parts, ", ")
end

local function refreshDetail(page, entry)
	local detail = page.Detail
	local widgets = { detail.Name, detail.GameHeading, detail.ExtraHeading, detail.Extra, detail.ProfHeading, detail.Professions, detail.Edit }
	for _, widget in ipairs(widgets) do
		Components.SetVisible(widget, entry ~= nil)
	end
	for _, row in pairs(detail.Rows) do
		Components.SetVisible(row, entry ~= nil)
	end
	Components.SetVisible(detail.Empty, entry == nil)
	if not entry then
		local guild = ns.GuildInfo.Get()
		detail.Empty:SetState(guild.inGuild and "empty" or "empty", "No member selected", guild.inGuild and "Pick a member on the left." or "You are not in a guild.")
		return
	end

	detail.Name:SetText(Theme.ClassColored(entry.name, entry.classFile))
	detail.Rows.Level:SetValue(tostring(entry.level))
	detail.Rows.Class:SetValue(Theme.ClassColored(entry.className, entry.classFile))
	detail.Rows.Rank:SetValue(entry.rankName)
	detail.Rows.Zone:SetValue(entry.zone ~= "" and entry.zone or "-")
	detail.Rows.Status:SetValue(statusText(entry))

	local meta = ns.Members.GetMeta(entry.name)
	if meta then
		local lines = {
			"Alts: " .. (meta.alts ~= "" and meta.alts or "-"),
			"Roles: " .. (meta.roles ~= "" and meta.roles or "-"),
			"Notes: " .. (meta.notes ~= "" and meta.notes or "-"),
			Theme.Muted(("Entered by %s, %s"):format(meta.updatedBy, Util.FormatDate(meta.updatedAt))),
		}
		detail.Extra:SetText(table.concat(lines, "\n"))
	else
		detail.Extra:SetText(Theme.Muted("Nothing entered yet."))
	end
	detail.Professions:SetText(professionsText(entry.name))
	local allowed = canEditMeta(entry)
	detail.Edit:SetDisabledState(not allowed, "You can edit your own extras. Officers can edit anyone's.")
end

function Tab.Refresh(page)
	page.ClassFilter:SetValues(classValues(), true)
	page.RankFilter:SetValues(rankValues(), true)

	local guild = ns.GuildInfo.Get()
	local members = ns.Members.Query(page.filter)
	local rows = {}
	for _, entry in ipairs(members) do
		rows[#rows + 1] = {
			key = entry.name,
			cells = {
				Theme.ClassColored(entry.name, entry.classFile),
				tostring(entry.level),
				entry.className,
				entry.rankName,
				statusText(entry),
			},
		}
	end
	page.List:SetData(rows)

	if not guild.inGuild then
		page.List:SetEmptyState("empty", "Not in a guild", "Join the guild to see its roster.")
	elseif not ns.Roster.IsReady() then
		page.List:SetEmptyState("loading", "Loading the guild roster", "The game is sending it. This tab updates by itself.")
	else
		page.List:SetEmptyState("empty", "No members match", "Change or clear the filters.")
	end

	local entry = selectedEntry(page)
	if not entry and members[1] then
		entry = members[1]
		page.List:SetSelectedKey(entry.name)
	end
	if not page.Editor:IsShown() then
		refreshDetail(page, entry)
	end
end

ns.Navigation.RegisterModule("members", Tab)
