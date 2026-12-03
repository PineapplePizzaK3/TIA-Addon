local _, ns = ...

-- Reusable widgets. Only plain frame, texture, font-string and tooltip calls that
-- Phase 1 already used, plus GameTooltip:AddLine (standard widget method, see README).
local Theme = ns.Theme
local colors = Theme.colors

local Components = {}
ns.Components = Components

function Components.SetVisible(region, visible)
	if visible then
		region:Show()
	else
		region:Hide()
	end
end

-- Tooltips ------------------------------------------------------------------------------

-- Frames carry `tooltipTitle` and optional `tooltipLines` (array of strings). Frames that
-- also set `tooltipWarning` (e.g. why a button is disabled) show it last in amber.
function Components.SetTooltip(frame, title, lines)
	frame.tooltipTitle = title
	if type(lines) == "string" then
		lines = { lines }
	end
	frame.tooltipLines = lines
end

function Components.ShowTooltip(owner, anchor)
	if not (GameTooltip and owner.tooltipTitle) then
		return
	end
	GameTooltip:SetOwner(owner, anchor or "ANCHOR_BOTTOM")
	GameTooltip:SetText(owner.tooltipTitle, 1, 1, 1, 1, true)
	if owner.tooltipLines then
		for _, line in ipairs(owner.tooltipLines) do
			GameTooltip:AddLine(line, colors.text[1], colors.text[2], colors.text[3], true)
		end
	end
	if owner.tooltipWarning then
		GameTooltip:AddLine(owner.tooltipWarning, colors.warning[1], colors.warning[2], colors.warning[3], true)
	end
	GameTooltip:Show()
end

function Components.HideTooltip()
	if GameTooltip then
		GameTooltip:Hide()
	end
end

-- Buttons -------------------------------------------------------------------------------

local function styleButton(button, state)
	local bg, border, fg
	if button.disabledState then
		bg, border, fg = colors.tabIdle, colors.goldDim, colors.textDisabled
	elseif state == "hover" then
		bg, border, fg = colors.tabHover, colors.gold, colors.gold
	else
		bg, border, fg = colors.tabIdle, colors.panelBorder, colors.text
	end
	button:SetBackdropColor(unpack(bg))
	button:SetBackdropBorderColor(unpack(border))
	Theme.SetTextColor(button.Label, fg)
end

-- options: width, height, tooltip (title), tooltipLines, onClick(button)
-- A disabled button stays hoverable so its tooltip can say why it is unavailable.
function Components.CreateButton(parent, label, options)
	options = options or {}
	local button = CreateFrame("Button", nil, parent, "BackdropTemplate")
	Theme.ApplyBackdrop(button, "panel", colors.tabIdle, colors.panelBorder)
	button:SetSize(options.width or 120, options.height or 24)

	button.Label = Theme.CreateText(button, Theme.fonts.normal, colors.text)
	button.Label:SetPoint("CENTER")
	button.Label:SetText(label)

	button.onClick = options.onClick
	if options.tooltip then
		Components.SetTooltip(button, options.tooltip, options.tooltipLines)
	end

	function button:SetLabel(text)
		self.Label:SetText(text)
	end

	-- reason: shown in the tooltip while disabled.
	function button:SetDisabledState(disabled, reason)
		self.disabledState = disabled and true or false
		self.tooltipWarning = disabled and reason or nil
		styleButton(self, "idle")
	end

	button:SetScript("OnClick", function(self)
		if self.disabledState or not self.onClick then
			return
		end
		ns.SafeCall("button \"" .. tostring(label) .. "\"", self.onClick, self)
	end)
	button:SetScript("OnEnter", function(self)
		styleButton(self, "hover")
		Components.ShowTooltip(self)
	end)
	button:SetScript("OnLeave", function(self)
		styleButton(self, "idle")
		Components.HideTooltip()
	end)

	styleButton(button, "idle")
	return button
end

-- Tab button with idle / hover / selected / locked states. `locked` only dims the label
-- (officer-only tab seen by a member); the tab can still be opened to read why.
function Components.CreateTabButton(parent, label)
	local button = CreateFrame("Button", nil, parent, "BackdropTemplate")
	local spacing = Theme.spacing
	Theme.ApplyBackdrop(button, "panel", colors.tabIdle, colors.panelBorder)
	button:SetHeight(spacing.tabHeight)

	button.Label = Theme.CreateText(button, Theme.fonts.normal, colors.text)
	button.Label:SetPoint("CENTER")
	button.Label:SetText(label)
	button:SetWidth(math.max(spacing.tabMinWidth, (button.Label:GetStringWidth() or 60) + spacing.tabPadding))

	local function paint(self, hover)
		local bg = colors.tabIdle
		local border = colors.panelBorder
		local fg = colors.text
		if self.selected then
			bg, border, fg = colors.tabSelected, colors.gold, colors.gold
		elseif self.locked then
			fg = colors.textDisabled
			border = colors.goldDim
		end
		if hover and not self.selected then
			bg = colors.tabHover
		end
		self:SetBackdropColor(unpack(bg))
		self:SetBackdropBorderColor(unpack(border))
		Theme.SetTextColor(self.Label, fg)
	end

	function button:SetSelected(selected)
		self.selected = selected
		paint(self, false)
	end

	function button:SetLocked(locked)
		self.locked = locked and true or false
		paint(self, false)
	end

	button:SetScript("OnEnter", function(self)
		paint(self, true)
		Components.ShowTooltip(self)
	end)
	button:SetScript("OnLeave", function(self)
		paint(self, false)
		Components.HideTooltip()
	end)

	return button
end

-- Panels --------------------------------------------------------------------------------

-- Bordered panel. With a title it also gets `panel.Title` and `panel.Divider`;
-- content should be anchored below `panel.Divider` (or `panel.Title`).
function Components.CreatePanel(parent, title)
	local panel = Theme.CreatePanel(parent)
	if title then
		panel.Title = Theme.CreateText(panel, Theme.fonts.normal, colors.gold)
		panel.Title:SetPoint("TOPLEFT", 12, -10)
		panel.Title:SetText(title)
		panel.Divider = Theme.CreateDivider(panel)
		panel.Divider:SetPoint("TOPLEFT", panel.Title, "BOTTOMLEFT", 0, -6)
		panel.Divider:SetPoint("RIGHT", panel, "RIGHT", -12, 0)
	end
	return panel
end

-- Module page heading: title, one-line description, divider. Returns the frame;
-- anchor page content to `heading.Divider`.
function Components.CreateModuleHeading(parent, title, description)
	local heading = CreateFrame("Frame", nil, parent)
	heading:SetPoint("TOPLEFT", 0, 0)
	heading:SetPoint("TOPRIGHT", 0, 0)
	heading:SetHeight(Theme.spacing.headingHeight)

	heading.Title = Theme.CreateText(heading, Theme.fonts.large, colors.gold)
	heading.Title:SetPoint("TOPLEFT", 0, 0)
	heading.Title:SetText(title)

	heading.Description = Theme.CreateText(heading, Theme.fonts.small, colors.textMuted)
	heading.Description:SetPoint("TOPLEFT", heading.Title, "BOTTOMLEFT", 0, -4)
	heading.Description:SetPoint("RIGHT", heading, "RIGHT", 0, 0)
	heading.Description:SetJustifyH("LEFT")
	heading.Description:SetText(description or "")

	heading.Divider = Theme.CreateDivider(heading)
	heading.Divider:SetPoint("BOTTOMLEFT", 0, 0)
	heading.Divider:SetPoint("BOTTOMRIGHT", 0, 0)
	return heading
end

-- Small summary tile: muted label above a large value.
function Components.CreateStatCard(parent, label, width)
	local card = Theme.CreatePanel(parent)
	card:SetSize(width or 200, 62)

	card.Label = Theme.CreateText(card, Theme.fonts.small, colors.textMuted)
	card.Label:SetPoint("TOPLEFT", 12, -10)
	card.Label:SetText(label)

	card.Value = Theme.CreateText(card, Theme.fonts.large, colors.text)
	card.Value:SetPoint("TOPLEFT", card.Label, "BOTTOMLEFT", 0, -6)
	card.Value:SetPoint("RIGHT", card, "RIGHT", -12, 0)
	card.Value:SetJustifyH("LEFT")

	function card:SetValue(text, kind)
		self.Value:SetText(text)
		Theme.SetTextColor(self.Value, kind == "muted" and colors.textMuted or colors.text)
	end
	return card
end

-- One "Label: value" line. Anchor the returned frame; the value wraps to the right edge.
function Components.CreateKeyValue(parent, label, labelWidth)
	local row = CreateFrame("Frame", nil, parent)
	row:SetHeight(18)

	row.Label = Theme.CreateText(row, Theme.fonts.small, colors.textMuted)
	row.Label:SetPoint("LEFT", 0, 0)
	row.Label:SetWidth(labelWidth or 120)
	row.Label:SetJustifyH("LEFT")
	row.Label:SetText(label)

	row.Value = Theme.CreateText(row, Theme.fonts.small, colors.text)
	row.Value:SetPoint("LEFT", row.Label, "RIGHT", 6, 0)
	row.Value:SetPoint("RIGHT", row, "RIGHT", 0, 0)
	row.Value:SetJustifyH("LEFT")

	function row:SetValue(text)
		self.Value:SetText(text)
	end
	return row
end

-- Status indicators ---------------------------------------------------------------------

-- Coloured square plus text. kind: ok | warning | error | inactive | loading | locked | empty.
function Components.CreateStatusIndicator(parent, kind, text)
	local indicator = CreateFrame("Frame", nil, parent)
	indicator:SetHeight(16)

	indicator.Dot = indicator:CreateTexture(nil, "ARTWORK")
	indicator.Dot:SetSize(8, 8)
	indicator.Dot:SetPoint("LEFT", 0, 0)

	indicator.Text = Theme.CreateText(indicator, Theme.fonts.small, colors.text)
	indicator.Text:SetPoint("LEFT", indicator.Dot, "RIGHT", 6, 0)

	function indicator:SetStatus(newKind, newText)
		local color = Theme.status[newKind] or Theme.status.inactive
		self.Dot:SetColorTexture(color[1], color[2], color[3], color[4] or 1)
		self.Text:SetText(newText or "")
		self:SetWidth(14 + (self.Text:GetStringWidth() or 0))
	end

	indicator:SetStatus(kind, text)
	return indicator
end

-- Empty / loading / error / locked states ------------------------------------------------

-- Centered message block that fills its parent when anchored by the caller.
-- options.compact: smaller type, no big spacing (for use inside panels).
-- options.opaque: draws a solid background (used to cover a page that failed to build).
function Components.CreateStateMessage(parent, options)
	options = options or {}
	local state = CreateFrame("Frame", nil, parent, "BackdropTemplate")
	if options.opaque then
		Theme.ApplyBackdrop(state, "panel", colors.background, colors.panelBorder)
	end

	state.Icon = state:CreateTexture(nil, "ARTWORK")
	state.Icon:SetSize(10, 10)
	state.Icon:SetPoint("CENTER", 0, options.compact and 28 or 40)

	state.Title = Theme.CreateText(state, options.compact and Theme.fonts.normal or Theme.fonts.large, colors.text)
	state.Title:SetPoint("TOP", state.Icon, "BOTTOM", 0, -10)

	state.Text = Theme.CreateText(state, Theme.fonts.body, colors.textMuted)
	state.Text:SetPoint("TOP", state.Title, "BOTTOM", 0, -8)
	state.Text:SetWidth(options.compact and 320 or 460)
	state.Text:SetJustifyH("CENTER")

	-- kind: empty | loading | error | locked
	function state:SetState(kind, title, text)
		local color = Theme.status[kind] or Theme.status.empty
		self.Icon:SetColorTexture(color[1], color[2], color[3], 1)
		self.Title:SetText(title or "")
		self.Text:SetText(text or "")
	end

	return state
end

-- Officer gate ---------------------------------------------------------------------------

local GATE_MESSAGES = {
	member = { "locked", "Officers only", "This section is for guild officers. Ask an officer if you need something changed." },
	noguild = { "empty", "Not in a guild", "Join Terceira Idade Ativa to use guild features." },
	unknown = {
		"warning",
		"Permissions could not be verified",
		"The game did not answer the officer-permission checks, so the member view is shown as a safe fallback. "
			.. "Type /tia diag and report the IsGuildOfficer line.",
	},
}

-- Splits a page into an officer view and a locked view. Fill `gate.Officer` with the
-- controls officers may see; call `gate:Update()` on every refresh.
-- `lockedText` overrides the message members get. Returns the gate table.
function Components.CreateOfficerGate(parent, anchorTop, lockedText)
	local gate = {}

	gate.Officer = CreateFrame("Frame", nil, parent)
	gate.Officer:SetPoint("TOPLEFT", anchorTop, "BOTTOMLEFT", 0, -10)
	gate.Officer:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", 0, 0)

	gate.Locked = Components.CreateStateMessage(parent)
	gate.Locked:SetPoint("TOPLEFT", anchorTop, "BOTTOMLEFT", 0, -10)
	gate.Locked:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", 0, 0)

	function gate:Update()
		local state, source = ns.Permissions.GetState()
		self.state = state
		self.source = source
		if state == "officer" then
			self.Locked:Hide()
			self.Officer:Show()
			return true
		end
		local message = GATE_MESSAGES[state] or GATE_MESSAGES.unknown
		local text = message[3]
		if state == "member" and lockedText then
			text = lockedText
		end
		self.Locked:SetState(message[1], message[2], text)
		self.Officer:Hide()
		self.Locked:Show()
		return false
	end

	return gate
end

-- Tables --------------------------------------------------------------------------------

-- columns: array of { label = "Name", width = 160, justify = "LEFT" }; the last column
-- takes the remaining width. options: rowHeight (22), maxRows (12).
-- There is no scrolling yet: rows beyond maxRows are counted, not drawn.
function Components.CreateTable(parent, columns, options)
	options = options or {}
	local rowHeight = options.rowHeight or 22
	local maxRows = options.maxRows or 12

	local tbl = CreateFrame("Frame", nil, parent)
	tbl.rows = {}

	local function layoutCells(row, cellStrings)
		local x = 6
		for index, column in ipairs(columns) do
			local cell = Theme.CreateText(row, Theme.fonts.small, colors.text)
			cell:SetJustifyH(column.justify or "LEFT")
			cell:SetPoint("LEFT", row, "LEFT", x, 0)
			if index == #columns then
				cell:SetPoint("RIGHT", row, "RIGHT", -6, 0)
			else
				cell:SetWidth(column.width - 6)
				x = x + column.width
			end
			cellStrings[index] = cell
		end
	end

	tbl.Header = CreateFrame("Frame", nil, tbl)
	tbl.Header:SetPoint("TOPLEFT", 0, 0)
	tbl.Header:SetPoint("TOPRIGHT", 0, 0)
	tbl.Header:SetHeight(rowHeight)
	tbl.Header.cells = {}
	layoutCells(tbl.Header, tbl.Header.cells)
	for index, column in ipairs(columns) do
		tbl.Header.cells[index]:SetText(column.label)
		Theme.SetTextColor(tbl.Header.cells[index], colors.gold)
	end
	tbl.Divider = Theme.CreateDivider(tbl)
	tbl.Divider:SetPoint("TOPLEFT", tbl.Header, "BOTTOMLEFT", 0, 0)
	tbl.Divider:SetPoint("TOPRIGHT", tbl.Header, "BOTTOMRIGHT", 0, 0)

	tbl.Empty = Components.CreateStateMessage(tbl, { compact = true })
	tbl.Empty:SetPoint("TOPLEFT", tbl.Divider, "BOTTOMLEFT", 0, -4)
	tbl.Empty:SetPoint("BOTTOMRIGHT", tbl, "BOTTOMRIGHT", 0, 0)

	tbl.Overflow = Theme.CreateText(tbl, Theme.fonts.small, colors.textMuted)
	tbl.Overflow:SetPoint("BOTTOMLEFT", 6, 2)
	tbl.Overflow:Hide()

	local function createRow(index)
		local row = CreateFrame("Button", nil, tbl)
		row:SetHeight(rowHeight)
		row:SetPoint("TOPLEFT", tbl.Divider, "BOTTOMLEFT", 0, -((index - 1) * rowHeight) - 1)
		row:SetPoint("TOPRIGHT", tbl.Divider, "BOTTOMRIGHT", 0, -((index - 1) * rowHeight) - 1)

		row.Background = row:CreateTexture(nil, "BACKGROUND")
		row.Background:SetPoint("TOPLEFT", 0, 0)
		row.Background:SetPoint("BOTTOMRIGHT", 0, 0)
		local stripe = index % 2 == 0 and colors.rowStripe or { 0, 0, 0, 0 }
		row.stripe = stripe
		row.Background:SetColorTexture(stripe[1], stripe[2], stripe[3], stripe[4])

		row.cells = {}
		layoutCells(row, row.cells)

		row:SetScript("OnEnter", function(self)
			self.Background:SetColorTexture(unpack(colors.rowHover))
			Components.ShowTooltip(self, "ANCHOR_CURSOR")
		end)
		row:SetScript("OnLeave", function(self)
			local s = self.stripe
			self.Background:SetColorTexture(s[1], s[2], s[3], s[4])
			Components.HideTooltip()
		end)
		return row
	end

	-- rows: array of { cells = { "text", ... }, tooltip = "title", tooltipLines = {...} }
	function tbl:SetRows(rows)
		rows = rows or {}
		local shown = math.min(#rows, maxRows)
		for index = 1, shown do
			local row = self.rows[index]
			if not row then
				row = createRow(index)
				self.rows[index] = row
			end
			local data = rows[index]
			for cellIndex = 1, #columns do
				row.cells[cellIndex]:SetText(data.cells and data.cells[cellIndex] or "")
			end
			row.tooltipTitle = data.tooltip
			row.tooltipLines = data.tooltipLines
			row:Show()
		end
		for index = shown + 1, #self.rows do
			self.rows[index]:Hide()
		end
		if #rows > maxRows then
			self.Overflow:SetText(("%d more not shown"):format(#rows - maxRows))
			self.Overflow:Show()
		else
			self.Overflow:Hide()
		end
		if #rows == 0 then
			self.Empty:Show()
		else
			self.Empty:Hide()
		end
	end

	function tbl:SetEmptyState(kind, title, text)
		self.Empty:SetState(kind, title, text)
	end

	tbl:SetRows({})
	return tbl
end
