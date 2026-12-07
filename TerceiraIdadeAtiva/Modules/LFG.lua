local _, ns = ...

-- LFG tab: guild members post LFM / LFG notices, others show interest, the owner sees who is
-- interested and invites or whispers them with a click. Posts expire by themselves.
local Theme = ns.Theme
local Components = ns.Components
local Forms = ns.Forms
local Util = ns.Util
local Activities = ns.Activities
local colors = Theme.colors

local Tab = {}
ns.LFGTab = Tab

local ANY = "any"

local function activityFilterValues()
	local values = {
		{ value = ANY, label = "All activities" },
		{ value = "cat:dungeon", label = "All dungeons" },
		{ value = "cat:raid", label = "All raids" },
		{ value = "cat:quest", label = "Quests" },
		{ value = "cat:other", label = "Other" },
	}
	for _, category in ipairs({ "dungeon", "raid" }) do
		for _, entry in ipairs(Activities.InCategory(category)) do
			values[#values + 1] = { value = "act:" .. entry.key, label = entry.name }
		end
	end
	return values
end

local function roleValues(roles, withAny)
	local values = {}
	if withAny then
		values[1] = { value = ANY, label = "Any role" }
	end
	for _, role in ipairs(roles) do
		values[#values + 1] = { value = role, label = role }
	end
	return values
end

local function durationLabel(minutes)
	if minutes % 60 == 0 then
		return ("%d h"):format(minutes / 60)
	end
	return ("%d min"):format(minutes)
end

local function durationValues()
	local values = {}
	for _, minutes in ipairs(ns.Config.LFG.DURATIONS) do
		values[#values + 1] = { value = minutes, label = durationLabel(minutes) }
	end
	return values
end

local function rolesText(post)
	local letters = {}
	for _, role in ipairs(ns.LFG.Roles(post)) do
		letters[#letters + 1] = ns.LFG.ROLE_LETTERS[role]
	end
	return table.concat(letters, "/")
end

local function ownerText(post)
	if ns.LFG.IsMine(post) then
		return Theme.Accent("You")
	end
	local entry = ns.Roster.Find(post.owner)
	local name = Theme.ClassColored(entry and entry.name or post.owner, entry and entry.classFile)
	if entry and not entry.online then
		name = name .. Theme.Muted(" (offline)")
	elseif not entry then
		name = name .. Theme.Muted(" (not in roster)")
	end
	return name
end

local function levelsText(post)
	if post.minLevel == post.maxLevel then
		return tostring(post.minLevel)
	end
	return ("%d-%d"):format(post.minLevel, post.maxLevel)
end

local function selectedPost(page)
	local key = page.List:GetSelectedKey()
	return key and ns.LFG.Get(key) or nil
end

-- Editor --------------------------------------------------------------------------------------

local function showDetail(page)
	page.Editor:Hide()
	page.Detail:Show()
end

local function applyActivityDefaults(editor)
	local entry = Activities.Get(editor.Activity:GetValue())
	if not entry then
		return
	end
	editor.Min:SetValue(tostring(entry.min))
	editor.Max:SetValue(tostring(entry.max))
	local spots = entry.size and (entry.size - 1) or 4
	editor.Spots:SetValue(tostring(editor.Mode:GetValue() == "LFG" and 1 or spots))
end

local function refreshActivityChoices(editor)
	local values = {}
	for _, entry in ipairs(Activities.InCategory(editor.Category:GetValue())) do
		values[#values + 1] = { value = entry.key, label = entry.name }
	end
	editor.Activity:SetValues(values, true)
	applyActivityDefaults(editor)
end

local function refreshModeText(editor)
	local lfm = editor.Mode:GetValue() == "LFM"
	editor.RolesLabel:SetText(lfm and "Roles wanted" or "Roles I can play")
end

local function openEditor(page)
	local editor = page.Editor
	page.Detail:Hide()
	editor:Show()
	editor.Mode:SetValue("LFM")
	editor.Category:SetValue("dungeon")
	refreshActivityChoices(editor)
	refreshModeText(editor)
	for _, toggle in pairs(editor.Roles) do
		toggle:SetChecked(false)
	end
	editor.Duration:SetValue(ns.LFG.DefaultDuration())
	editor.Note:SetValue("")
	editor.Feedback:Set("muted", "Expires by itself; you can close it earlier.")
end

local function savePost(page)
	local editor = page.Editor
	local roleSet = {}
	for role, toggle in pairs(editor.Roles) do
		roleSet[role] = toggle:GetChecked()
	end
	local minutes = editor.Duration:GetValue()
	local record, reason = ns.LFG.Create({
		mode = editor.Mode:GetValue(),
		category = editor.Category:GetValue(),
		activity = editor.Activity:GetValue(),
		roles = ns.LFG.RolesToLetters(roleSet),
		minLevel = editor.Min:GetValue(),
		maxLevel = editor.Max:GetValue(),
		slots = editor.Spots:GetValue(),
		note = editor.Note:GetValue(),
		durationMinutes = minutes,
	})
	if not record then
		editor.Feedback:Set("error", reason)
		return
	end
	ns.LFG.SetDefaultDuration(minutes)
	page.List:SetSelectedKey(record.id)
	showDetail(page)
	Tab.Refresh(page)
	page.Detail.Feedback:Set("ok", "Posted. Guild members online with the addon see it now.")
end

local function labelled(parent, text, control, gapY)
	local label = Forms.CreateLabel(parent, text)
	control:SetPoint("TOPLEFT", label, "BOTTOMLEFT", 0, -(gapY or 2))
	return label
end

local function createEditor(page, parent)
	local editor = CreateFrame("Frame", nil, parent)
	editor:SetPoint("TOPLEFT", parent.Divider, "BOTTOMLEFT", 0, -8)
	editor:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", -12, 10)
	editor.Heading = Theme.SingleLine(Theme.CreateText(editor, Theme.fonts.normal, colors.text))
	editor.Heading:SetPoint("TOPLEFT", 0, 0)
	editor.Heading:SetText("New post")

	editor.Mode = Forms.CreateDropdown(editor, {
		width = 150,
		values = {
			{ value = "LFM", label = "LFM (group needs)" },
			{ value = "LFG", label = "LFG (I need a group)" },
		},
		tooltip = "Post type",
		tooltipLines = { "LFM: your group looks for more players.", "LFG: you look for a group." },
		onChange = function()
			refreshModeText(editor)
			applyActivityDefaults(editor)
		end,
	})
	editor.Mode:SetPoint("TOPLEFT", editor.Heading, "BOTTOMLEFT", 0, -6)

	local categories = {}
	for _, category in ipairs(Activities.CATEGORIES) do
		categories[#categories + 1] = { value = category, label = Activities.CATEGORY_LABELS[category] }
	end
	editor.Category = Forms.CreateDropdown(editor, {
		width = 120,
		values = categories,
		onChange = function()
			refreshActivityChoices(editor)
		end,
	})
	editor.Category:SetPoint("LEFT", editor.Mode, "RIGHT", 6, 0)

	editor.Activity = Forms.CreateDropdown(editor, {
		width = 276,
		prefix = "Activity: ",
		values = {},
		tooltip = "Activity",
		tooltipLines = { "Dungeons and raids come from a Classic Era list written into the addon, with its usual level ranges." },
		onChange = function()
			applyActivityDefaults(editor)
		end,
	})
	editor.Activity:SetPoint("TOPLEFT", editor.Mode, "BOTTOMLEFT", 0, -6)

	editor.RolesLabel = Forms.CreateLabel(editor, "Roles wanted")
	editor.RolesLabel:SetPoint("TOPLEFT", editor.Activity, "BOTTOMLEFT", 0, -10)
	editor.RolesLabel:SetWidth(96)
	editor.Roles = {}
	local previous
	for _, role in ipairs(ns.LFG.ROLE_ORDER) do
		local toggle = Forms.CreateToggle(editor, role)
		if previous then
			toggle:SetPoint("LEFT", previous, "RIGHT", 14, 0)
		else
			toggle:SetPoint("LEFT", editor.RolesLabel, "RIGHT", 6, 0)
		end
		editor.Roles[role] = toggle
		previous = toggle
	end

	local cap = ns.Config.LFG.LEVEL_CAP
	editor.Min = Forms.CreateEditBox(editor, { width = 46, maxLetters = 3, numeric = true })
	local minLabel = labelled(editor, "Min level", editor.Min)
	minLabel:SetPoint("TOPLEFT", editor.RolesLabel, "BOTTOMLEFT", 0, -12)
	editor.Max = Forms.CreateEditBox(editor, { width = 46, maxLetters = 3, numeric = true })
	local maxLabel = labelled(editor, "Max level", editor.Max)
	maxLabel:SetPoint("TOPLEFT", minLabel, "TOPLEFT", 66, 0)
	editor.Spots = Forms.CreateEditBox(editor, { width = 46, maxLetters = 2, numeric = true })
	local spotsLabel = labelled(editor, "Spots", editor.Spots)
	spotsLabel:SetPoint("TOPLEFT", maxLabel, "TOPLEFT", 66, 0)
	editor.Duration = Forms.CreateDropdown(editor, {
		width = 100,
		values = durationValues(),
		tooltip = "Expires after",
		tooltipLines = { "The post closes by itself after this time.", "Your choice becomes the default for your next post." },
	})
	local durationLabelText = labelled(editor, "Expires after", editor.Duration)
	durationLabelText:SetPoint("TOPLEFT", spotsLabel, "TOPLEFT", 66, 0)
	editor.LevelHint = Theme.SingleLine(Theme.CreateText(editor, Theme.fonts.small, colors.textMuted))
	editor.LevelHint:SetPoint("LEFT", editor.Duration, "RIGHT", 8, 0)
	editor.LevelHint:SetPoint("RIGHT", editor, "RIGHT", 0, 0)
	editor.LevelHint:SetJustifyH("LEFT")
	editor.LevelHint:SetText(("1-%d"):format(cap))

	editor.Note = Forms.CreateEditBox(editor, { width = 300, maxLetters = ns.Config.LFG.NOTE_LENGTH, hint = "Short note (optional)" })
	local noteLabel = labelled(editor, "Note", editor.Note)
	noteLabel:SetPoint("TOPLEFT", editor.Min, "BOTTOMLEFT", 0, -8)

	editor.Save = Components.CreateButton(editor, "Post", {
		width = 90,
		onClick = function()
			savePost(page)
		end,
	})
	editor.Save:SetPoint("TOPLEFT", editor.Note, "BOTTOMLEFT", 0, -10)
	editor.Cancel = Components.CreateButton(editor, "Cancel", {
		width = 90,
		onClick = function()
			showDetail(page)
			Tab.Refresh(page)
		end,
	})
	editor.Cancel:SetPoint("LEFT", editor.Save, "RIGHT", 8, 0)
	editor.Feedback = Forms.CreateFeedback(editor)
	editor.Feedback:SetPoint("TOPLEFT", editor.Save, "BOTTOMLEFT", 0, -6)
	editor.Feedback:SetPoint("RIGHT", editor, "RIGHT", 0, 0)
	editor:Hide()
	return editor
end

-- Detail ----------------------------------------------------------------------------------------

local function line(detail, anchor, gap, lines)
	local text = Theme.CreateText(detail, Theme.fonts.small, colors.text)
	text:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, gap or -4)
	text:SetPoint("RIGHT", detail, "RIGHT", 0, 0)
	text:SetJustifyH("LEFT")
	text:SetJustifyV("TOP")
	if lines then
		text:SetHeight(lines * 13 + 2)
		Theme.LimitLines(text, lines)
	else
		Theme.SingleLine(text)
	end
	return text
end

local function selectedInterest(page)
	local key = page.Detail.Interested:GetSelectedKey()
	local record = key and ns.Collections.GetRecord("lfgInterest", key)
	if record and record.status == "active" then
		return record
	end
	return nil
end

local function feedback(page, ok, message)
	page.Detail.Feedback:Set(ok and "ok" or "error", message)
end

local function createDetail(page, parent)
	local detail = CreateFrame("Frame", nil, parent)
	detail:SetPoint("TOPLEFT", parent.Divider, "BOTTOMLEFT", 0, -8)
	detail:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", -12, 10)

	detail.Title = Theme.SingleLine(Theme.CreateText(detail, Theme.fonts.large, colors.text))
	detail.Title:SetPoint("TOPLEFT", 0, 0)
	detail.Title:SetPoint("RIGHT", detail, "RIGHT", 0, 0)
	detail.Title:SetJustifyH("LEFT")
	detail.Owner = line(detail, detail.Title, -6)
	detail.Info = line(detail, detail.Owner, -4, 4)

	detail.Role = Forms.CreateDropdown(detail, { width = 110, prefix = "As: ", values = roleValues(ns.LFG.ROLE_ORDER) })
	detail.Role:SetPoint("TOPLEFT", detail.Info, "BOTTOMLEFT", 0, -6)
	detail.Interest = Components.CreateButton(detail, "I'm interested", {
		width = 112,
		tooltip = "Tell the owner",
		tooltipLines = { "Sends an addon message to the guild; the owner's addon lists you.", "Nothing is posted in chat." },
		onClick = function()
			local post = selectedPost(page)
			if not post then
				return
			end
			local _, reason
			if ns.LFG.MyInterest(post.id) then
				_, reason = ns.LFG.Withdraw(post.id)
				feedback(page, not reason, reason or "Interest withdrawn.")
			else
				_, reason = ns.LFG.ExpressInterest(post.id, detail.Role:GetValue())
				feedback(page, not reason, reason or "The owner has been told (if online with the addon).")
			end
			Tab.Refresh(page)
		end,
	})
	detail.Interest:SetPoint("LEFT", detail.Role, "RIGHT", 6, 0)
	detail.WhisperOwner = Components.CreateButton(detail, "Whisper owner", {
		width = 112,
		tooltip = "Whisper the owner",
		tooltipLines = { "Opens the chat box with a prepared message.", "You send it yourself with Enter." },
		onClick = function()
			local post = selectedPost(page)
			if post then
				feedback(page, ns.LFG.Whisper(post.owner, ns.LFG.OwnerWhisperText(post)))
			end
		end,
	})
	detail.WhisperOwner:SetPoint("LEFT", detail.Interest, "RIGHT", 6, 0)
	detail.Close = Forms.CreateConfirmButton(detail, "Close post", {
		width = 100,
		confirmLabel = "Sure?",
		tooltip = "Close this post",
		tooltipLines = { "Members online with the addon stop seeing it." },
		onConfirm = function()
			local post = selectedPost(page)
			if post then
				local _, reason = ns.LFG.Close(post.id)
				feedback(page, not reason, reason or "Post closed.")
				Tab.Refresh(page)
			end
		end,
	})
	detail.Close:SetPoint("TOPLEFT", detail.Info, "BOTTOMLEFT", 0, -6)

	detail.InterestedLabel = Forms.CreateLabel(detail, "INTERESTED")
	detail.InterestedLabel:SetPoint("TOPLEFT", detail.Role, "BOTTOMLEFT", 0, -8)
	detail.InterestedLabel:SetPoint("RIGHT", detail, "RIGHT", 0, 0)
	detail.Interested = Forms.CreateList(detail, {
		{ label = "Character", width = 128 },
		{ label = "Class", width = 78 },
		{ label = "Lvl", width = 36 },
		{ label = "Role" },
	}, { rowHeight = 18, visibleRows = 5, onSelect = function() Tab.Refresh(page) end })
	detail.Interested:SetPoint("TOPLEFT", detail.InterestedLabel, "BOTTOMLEFT", 0, -2)
	detail.Interested:SetPoint("RIGHT", detail, "RIGHT", 0, 0)
	detail.Interested:SetEmptyState("empty", "Nobody yet", "")

	detail.Invite = Components.CreateButton(detail, "Invite", {
		width = 80,
		tooltip = "Invite to your group",
		tooltipLines = { "Asks the game to invite the selected character (C_PartyInfo.InviteUnit)." },
		onClick = function()
			local interest = selectedInterest(page)
			if interest then
				feedback(page, ns.LFG.Invite(ns.LFG.Describe(interest).name))
			end
		end,
	})
	detail.Invite:SetPoint("TOPLEFT", detail.Interested, "BOTTOMLEFT", 0, -4)
	detail.Whisper = Components.CreateButton(detail, "Whisper", {
		width = 80,
		tooltip = "Whisper the selected character",
		tooltipLines = { "Opens the chat box with a prepared message.", "You send it yourself with Enter." },
		onClick = function()
			local post, interest = selectedPost(page), selectedInterest(page)
			if post and interest then
				feedback(page, ns.LFG.Whisper(ns.LFG.Describe(interest).name, ns.LFG.InviteWhisperText(post)))
			end
		end,
	})
	detail.Whisper:SetPoint("LEFT", detail.Invite, "RIGHT", 6, 0)

	detail.Feedback = Forms.CreateFeedback(detail)
	detail.Feedback:SetPoint("TOPLEFT", detail.Invite, "BOTTOMLEFT", 0, -6)
	detail.Feedback:SetPoint("RIGHT", detail, "RIGHT", 0, 0)

	detail.Empty = Components.CreateStateMessage(detail, { compact = true })
	detail.Empty:SetPoint("TOPLEFT", 0, 0)
	detail.Empty:SetPoint("BOTTOMRIGHT", 0, 30)
	return detail
end

local function expiresText(post)
	return "expires " .. Util.FormatRelative(post.expiresAt - Util.Now())
end

local function refreshInterested(page, post, mine)
	local detail = page.Detail
	local rows = {}
	local interests = ns.LFG.Interests(post.id)
	for _, interest in ipairs(interests) do
		local who = ns.LFG.Describe(interest)
		local self = who.source == "self"
		local name = Theme.ClassColored(who.name, who.classFile)
		if who.online == false then
			name = name .. Theme.Muted(" (offline)")
		end
		rows[#rows + 1] = {
			key = interest.id,
			cells = {
				name,
				who.className .. (self and "*" or ""),
				who.level and (tostring(who.level) .. (self and "*" or "")) or "?",
				interest.role,
			},
			tooltip = who.name,
			tooltipLines = {
				("%s, level %s, as %s"):format(who.className, who.level and tostring(who.level) or "?", interest.role),
				self and "* Class and level reported by their own addon (not in your guild roster)." or "Class and level from the guild roster (game data).",
				"Role chosen by the member.",
				who.online == false and "Offline now." or (who.online and "Online now." or "Online state unknown."),
			},
		}
	end
	detail.Interested:SetData(rows)
	detail.InterestedLabel:SetText(("INTERESTED (%d)%s"):format(#interests, mine and "" or Theme.Muted("  - only the owner can invite")))
	local chosen = selectedInterest(page)
	if chosen and chosen.postId ~= post.id then
		detail.Interested:SetSelectedKey(nil)
		chosen = nil
	end
	local reason = mine and "Select a character in the list first." or "Only the owner of the post can do this."
	detail.Invite:SetDisabledState(not (mine and chosen), reason)
	detail.Whisper:SetDisabledState(not (mine and chosen), reason)
	Components.SetVisible(detail.Invite, mine)
	Components.SetVisible(detail.Whisper, mine)
end

local function refreshDetail(page, post)
	local detail = page.Detail
	local widgets = { detail.Title, detail.Owner, detail.Info, detail.InterestedLabel, detail.Interested }
	for _, widget in ipairs(widgets) do
		Components.SetVisible(widget, post ~= nil)
	end
	Components.SetVisible(detail.Empty, post == nil)
	if not post then
		for _, widget in ipairs({ detail.Role, detail.Interest, detail.WhisperOwner, detail.Close, detail.Invite, detail.Whisper }) do
			widget:Hide()
		end
		detail.Empty:SetState("empty", "No post selected", "Pick a post on the left, or create one with New post.")
		return
	end

	local mine = ns.LFG.IsMine(post)
	local live = ns.LFG.IsLive(post)
	local title = ns.LFG.Title(post)
	detail.Title:SetText(post.status == "closed" and ("|cffff5555[Closed]|r " .. title) or title)
	detail.Owner:SetText(("by %s  |  %s"):format(ownerText(post), expiresText(post)))
	local roles = table.concat(ns.LFG.Roles(post), ", ")
	local info = {
		("%s: %s  |  Levels %s  |  Spots %d"):format(post.mode == "LFM" and "Wants" or "Plays", roles, levelsText(post), post.slots),
		Theme.Muted(("%s from the addon's local list%s"):format(Activities.CATEGORY_LABELS[post.category] or "?", Activities.Get(post.activity) and "" or " (unknown here: newer addon?)")),
	}
	if post.note ~= "" then
		info[#info + 1] = "Note: " .. post.note
	end
	info[#info + 1] = Theme.Muted("Entered by the member; synced from their addon, not verified.")
	detail.Info:SetText(table.concat(info, "\n"))

	Components.SetVisible(detail.Role, not mine)
	Components.SetVisible(detail.Interest, not mine)
	Components.SetVisible(detail.WhisperOwner, not mine)
	Components.SetVisible(detail.Close, mine)
	detail.Close:SetDisabledState(not live, "This post is already closed.")

	if not mine then
		local wanted = post.mode == "LFM" and ns.LFG.Roles(post) or ns.LFG.ROLE_ORDER
		detail.Role:SetValues(roleValues(wanted), true)
		local myInterest = ns.LFG.MyInterest(post.id)
		if myInterest then
			detail.Role:SetValue(myInterest.role)
		end
		detail.Interest:SetLabel(myInterest and "Withdraw" or "I'm interested")
		local inGuild = IsInGuild and IsInGuild()
		detail.Interest:SetDisabledState(not live or not inGuild, inGuild and "This post is closed." or "You are not in a guild.")
		detail.Role:SetDisabledState(myInterest ~= nil, "Withdraw first to change your role.")
	end
	refreshInterested(page, post, mine)
end

-- Page ------------------------------------------------------------------------------------------

local function createFilters(page)
	local filters = CreateFrame("Frame", nil, page)
	filters:SetHeight(24)
	page.filter = {}
	local function changed()
		Tab.Refresh(page)
	end

	page.ActivityFilter = Forms.CreateDropdown(filters, {
		width = 190,
		prefix = "Show: ",
		values = activityFilterValues(),
		menuWidth = 230,
		onChange = function(value)
			page.filter.category = type(value) == "string" and value:match("^cat:(.+)$") or nil
			page.filter.activity = type(value) == "string" and value:match("^act:(.+)$") or nil
			changed()
		end,
	})
	page.ActivityFilter:SetPoint("TOPLEFT", filters, "TOPLEFT", 0, 0)

	page.RoleFilter = Forms.CreateDropdown(filters, {
		width = 130,
		prefix = "Role: ",
		values = roleValues(ns.LFG.ROLE_ORDER, true),
		onChange = function(value)
			page.filter.role = value ~= ANY and value or nil
			changed()
		end,
	})
	page.RoleFilter:SetPoint("LEFT", page.ActivityFilter, "RIGHT", 8, 0)

	page.LevelFilter = Forms.CreateToggle(filters, "Fits my level", {
		tooltip = "Fits my level",
		tooltipLines = { "Only posts whose level range includes your character's level (from the game)." },
		onChange = function(checked)
			page.filter.fitsLevel = checked or nil
			changed()
		end,
	})
	page.LevelFilter:SetPoint("LEFT", page.RoleFilter, "RIGHT", 10, 0)

	page.New = Components.CreateButton(filters, "New post", {
		width = 96,
		onClick = function()
			Tab.OpenEditor(page)
		end,
	})
	page.New:SetPoint("RIGHT", filters, "RIGHT", 0, 0)
	return filters
end

function Tab.OpenEditor(page)
	openEditor(page)
end

function Tab.Create(page)
	Components.CreateModuleHeading(page, "LFG",
		"Group posts from guild members. Only members online with the addon see a post; it expires by itself.")
	page.Filters = createFilters(page)

	page.List = Forms.CreateList(page, {
		{ label = "Activity", width = 150 },
		{ label = "Lvl", width = 50 },
		{ label = "Roles", width = 52 },
		{ label = "Spots", width = 42 },
		{ label = "Owner" },
	}, {
		visibleRows = 13,
		onSelect = function()
			showDetail(page)
			page.Detail.Feedback:Set("muted", "")
			Tab.Refresh(page)
		end,
	})
	page.List:SetEmptyState("empty", "No open posts", "Create one with New post. Members who are offline cannot see posts.")

	page.Panel = Components.CreatePanel(page, "Post")
	page.Detail = createDetail(page, page.Panel)
	page.Editor = createEditor(page, page.Panel)

	ns.Layout.Arrange(page, "lfg", {
		filters = page.Filters,
		list = page.List,
		details = page.Panel,
	}, Theme.spacing.headingHeight)
end

local function postTooltip(post)
	local lines = {
		("%s  |  levels %s  |  %d spot(s)  |  %s"):format(table.concat(ns.LFG.Roles(post), ", "), levelsText(post), post.slots, expiresText(post)),
		"by " .. post.owner,
	}
	if post.note ~= "" then
		lines[#lines + 1] = post.note
	end
	return lines
end

function Tab.Refresh(page)
	local inGuild = IsInGuild and IsInGuild()
	local level = ns.LFG.PlayerLevel()
	page.LevelFilter.Label:SetText(level and ("Fits my level (%d)"):format(level) or "Fits my level")
	page.New:SetDisabledState(not inGuild, "You are not in a guild.")

	local list = ns.LFG.List(page.filter)
	local rows = {}
	local soonest
	for _, post in ipairs(list) do
		local title = ("[%s] %s"):format(post.mode, Activities.Label(post.activity))
		if post.note ~= "" then
			title = title .. Theme.Muted(" *")
		end
		rows[#rows + 1] = {
			key = post.id,
			cells = { title, levelsText(post), rolesText(post), tostring(post.slots), ownerText(post) },
			tooltip = ns.LFG.Title(post),
			tooltipLines = postTooltip(post),
		}
		soonest = math.min(soonest or post.expiresAt, post.expiresAt)
	end
	page.nextExpiry = soonest
	page.List:SetData(rows)
	page.List:SetEmptyState("empty", "No open posts", "Create one with New post. Members who are offline cannot see posts.")
	if not inGuild then
		page.List:SetEmptyState("empty", "Not in a guild", "LFG posts are shared with your guild only.")
	elseif ns.Sync and not ns.Sync.IsEnabled() then
		page.List:SetEmptyState("warning", "Sync is switched off", "Posts are neither sent nor received. Turn sync on in Administration.")
	end

	local post = selectedPost(page)
	if post and not ns.LFG.IsLive(post) and not ns.LFG.IsMine(post) then
		post = nil
	end
	if not post and list[1] then
		post = list[1]
		page.List:SetSelectedKey(post.id)
	end
	if not page.Editor:IsShown() then
		refreshDetail(page, post)
	end
end

-- Once per second: countdowns, and a full refresh when a listed post runs out.
function Tab.Tick(page)
	if page.nextExpiry and Util.Now() >= page.nextExpiry then
		Tab.Refresh(page)
		return
	end
	local post = selectedPost(page)
	if post and not page.Editor:IsShown() and page.Detail.Owner:IsShown() then
		page.Detail.Owner:SetText(("by %s  |  %s"):format(ownerText(post), expiresText(post)))
	end
end

ns.Navigation.RegisterModule("lfg", Tab)
