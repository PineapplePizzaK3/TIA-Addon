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
		bg, border, fg = colors.tabIdle, colors.panelBorder, colors.textDisabled
	elseif state == "hover" then
		bg, border, fg = colors.tabHover, colors.accent, colors.accent
	else
		bg, border, fg = colors.tabIdle, colors.panelBorder, colors.text
	end
	button:SetBackdropColor(unpack(bg))
	button:SetBackdropBorderColor(unpack(border))
	Theme.SetTextColor(button.Label, fg)
end

-- Label padding inside a button, and the room reserved for the label of a button that has
-- something else drawn inside (a dropdown arrow).
local LABEL_PADDING = 6

-- Shows `text` as the button label, cut with "..." when it does not fit. A button without a
-- tooltip of its own then shows the full text as its tooltip.
local function setButtonLabel(button, text)
	button.fullLabel = text
	local room = (button.labelRoom or ((button.nominalWidth or 120) - 2 * LABEL_PADDING))
	local cut = Theme.FitText(button.Label, text or "", math.max(1, room))
	if not button.ownTooltip then
		button.tooltipTitle = cut and text or nil
		button.tooltipLines = nil
	else
		-- The button's own tooltip stays; a cut label is added to it as a last line.
		if button.baseTooltipLines == nil then
			button.baseTooltipLines = button.tooltipLines or false
		end
		local lines = {}
		for _, line in ipairs(button.baseTooltipLines or {}) do
			lines[#lines + 1] = line
		end
		if cut then
			lines[#lines + 1] = text
		end
		button.tooltipLines = #lines > 0 and lines or nil
	end
	return cut
end
Components.SetButtonLabel = setButtonLabel

-- options: width, height, tooltip (title), tooltipLines, onClick(button)
-- A disabled button stays hoverable so its tooltip can say why it is unavailable. The width
-- never exceeds the widest control that fits a panel (Theme.maxControlWidth); a longer label is
-- cut with "..." and shown in full in the tooltip.
function Components.CreateButton(parent, label, options)
	options = options or {}
	local button = CreateFrame("Button", nil, parent, "BackdropTemplate")
	Theme.ApplyBackdrop(button, "panel", colors.tabIdle, colors.panelBorder)
	button.nominalWidth = Theme.ClampWidth(options.width or 120)
	button:SetSize(button.nominalWidth, options.height or 24)

	button.Label = Theme.SingleLine(Theme.CreateText(button, Theme.fonts.normal, colors.text))
	button.Label:SetPoint("LEFT", LABEL_PADDING, 0)
	button.Label:SetPoint("RIGHT", -LABEL_PADDING, 0)
	button.Label:SetJustifyH("CENTER")

	button.onClick = options.onClick
	if options.tooltip then
		button.ownTooltip = true
		Components.SetTooltip(button, options.tooltip, options.tooltipLines)
	end
	setButtonLabel(button, label)

	function button:SetLabel(text)
		setButtonLabel(self, text)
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
		ns.SafeCall("button \"" .. tostring(self.fullLabel or label) .. "\"", self.onClick, self)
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

-- Square icon button (the Settings gear and the close button in the window header).
-- options: size, label (text instead of an icon, e.g. "X"), tooltip, tooltipLines, onClick.
-- Icons come from Components.ApplyIcon. button:SetSelected(bool) marks the page it opens.
function Components.CreateIconButton(parent, options)
	options = options or {}
	local size = options.size or 22
	local button = CreateFrame("Button", nil, parent, "BackdropTemplate")
	Theme.ApplyBackdrop(button, "panel", colors.tabIdle, colors.panelBorder)
	button:SetSize(size, size)
	button.onClick = options.onClick
	button.ownTooltip = true
	button.Icon, button.Label = false, false
	Components.SetTooltip(button, options.tooltip, options.tooltipLines)

	if options.label then
		button.Label = Theme.SingleLine(Theme.CreateText(button, Theme.fonts.normal, colors.text))
		button.Label:SetPoint("CENTER", 0, 0)
		button.Label:SetText(options.label)
	end

	local function paint(self, hover)
		local bg, border, fg = colors.tabIdle, colors.panelBorder, colors.text
		if self.selected then
			bg, border, fg = colors.tabSelected, colors.accent, colors.accent
		elseif hover then
			bg, border, fg = colors.tabHover, colors.accent, colors.accent
		end
		self:SetBackdropColor(unpack(bg))
		self:SetBackdropBorderColor(unpack(border))
		if self.Label then
			Theme.SetTextColor(self.Label, fg)
		end
		if self.Icon and self.Icon.Tint then
			self.Icon:Tint(fg)
		end
	end
	button.Paint = paint

	function button:SetSelected(selected)
		self.selected = selected and true or false
		paint(self, false)
	end

	button:SetScript("OnClick", function(self)
		if self.onClick then
			ns.SafeCall("icon button", self.onClick, self)
		end
	end)
	button:SetScript("OnEnter", function(self)
		paint(self, true)
		Components.ShowTooltip(self)
	end)
	button:SetScript("OnLeave", function(self)
		paint(self, false)
		Components.HideTooltip()
	end)
	paint(button, false)
	return button
end

-- Puts an icon on an icon button, choosing the first source the client accepts:
--   1. the file texture `file` (a Layout.lua token),
--   2. the atlas `atlas` when C_Texture.GetAtlasInfo knows it,
--   3. a gear drawn from flat colour squares, which needs no texture at all.
-- Every call is guarded, so a missing texture can never raise an error. Sets button.iconSource to
-- "file", "atlas" or "drawn" and returns it. The icon is tinted by button:Paint (hover/selected).
function Components.ApplyIcon(button, file, atlas)
	local size = button:GetWidth()
	local iconSize = math.max(8, (type(size) == "number" and size or 22) - 6)

	local function newTexture()
		local texture = button:CreateTexture(nil, "ARTWORK")
		texture:SetSize(iconSize, iconSize)
		texture:SetPoint("CENTER", 0, 0)
		return texture
	end

	local function tintable(texture)
		function texture:Tint(color)
			texture:SetVertexColor(color[1], color[2], color[3], color[4] or 1)
		end
	end

	local texture = newTexture()
	if type(file) == "string" and pcall(texture.SetTexture, texture, file) then
		local ok, current = pcall(texture.GetTexture, texture)
		if ok and current ~= nil then
			tintable(texture)
			button.Icon = texture
			button.iconSource = "file"
			button.Paint(button, false)
			return "file"
		end
	end

	local hasAtlas = false
	if type(atlas) == "string" and C_Texture and C_Texture.GetAtlasInfo then
		local ok, info = pcall(C_Texture.GetAtlasInfo, atlas)
		hasAtlas = ok and info ~= nil
	end
	if hasAtlas and texture.SetAtlas and pcall(texture.SetAtlas, texture, atlas) then
		tintable(texture)
		button.Icon = texture
		button.iconSource = "atlas"
		button.Paint(button, false)
		return "atlas"
	end
	texture:Hide()

	-- Drawn gear: a square ring with a tooth on each side and a centre dot.
	local parts = {}
	local function bar(width, height, x, y)
		local part = button:CreateTexture(nil, "ARTWORK")
		part:SetSize(width, height)
		part:SetPoint("CENTER", x, y)
		parts[#parts + 1] = part
	end
	local ring, thick = iconSize - 6, 2
	bar(ring, thick, 0, (ring - thick) / 2)
	bar(ring, thick, 0, -(ring - thick) / 2)
	bar(thick, ring, (ring - thick) / 2, 0)
	bar(thick, ring, -(ring - thick) / 2, 0)
	bar(thick * 2, thick, 0, ring / 2 + 1)
	bar(thick * 2, thick, 0, -(ring / 2 + 1))
	bar(thick, thick * 2, ring / 2 + 1, 0)
	bar(thick, thick * 2, -(ring / 2 + 1), 0)
	bar(thick * 2, thick * 2, 0, 0)
	local drawn = { parts = parts }
	function drawn:Tint(color)
		for _, part in ipairs(parts) do
			part:SetColorTexture(color[1], color[2], color[3], color[4] or 1)
		end
	end
	button.Icon = drawn
	button.iconSource = "drawn"
	button.Paint(button, false)
	return "drawn"
end

-- Tab button with idle / hover / selected / locked states. `locked` only dims the label
-- (officer-only tab seen by a member); the tab can still be opened to read why.
function Components.CreateTabButton(parent, label)
	local button = CreateFrame("Button", nil, parent, "BackdropTemplate")
	local spacing = Theme.spacing
	Theme.ApplyBackdrop(button, "panel", colors.tabIdle, colors.panelBorder)
	button:SetHeight(spacing.tabHeight)

	button.Label = Theme.SingleLine(Theme.CreateText(button, Theme.fonts.normal, colors.text))
	button.Label:SetPoint("LEFT", LABEL_PADDING, 0)
	button.Label:SetPoint("RIGHT", -LABEL_PADDING, 0)
	button.Label:SetJustifyH("CENTER")
	button.Label:SetText(label)
	button.fullLabel = label
	button.ownTooltip = true
	-- Natural width; Navigation shrinks it with SetFittedWidth when the row would not fit.
	button.naturalWidth = math.max(spacing.tabMinWidth, (button.Label:GetStringWidth() or 60) + spacing.tabPadding)
	button.nominalWidth = button.naturalWidth
	button:SetWidth(button.naturalWidth)

	function button:SetFittedWidth(width)
		self.nominalWidth = width
		self:SetWidth(width)
		self.labelCut = setButtonLabel(self, self.fullLabel)
	end

	local function paint(self, hover)
		local bg = colors.tabIdle
		local border = colors.panelBorder
		local fg = colors.text
		if self.selected then
			bg, border, fg = colors.tabSelected, colors.accent, colors.accent
		elseif self.locked then
			fg = colors.textDisabled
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
		panel.Title = Theme.SingleLine(Theme.CreateText(panel, Theme.fonts.normal, colors.accent))
		panel.Title:SetPoint("TOPLEFT", 12, -10)
		panel.Title:SetPoint("RIGHT", panel, "RIGHT", -12, 0)
		panel.Title:SetJustifyH("LEFT")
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

	heading.Title = Theme.SingleLine(Theme.CreateText(heading, Theme.fonts.large, colors.accent))
	heading.Title:SetPoint("TOPLEFT", 0, 0)
	heading.Title:SetPoint("RIGHT", heading, "RIGHT", 0, 0)
	heading.Title:SetJustifyH("LEFT")
	heading.Title:SetText(title)

	heading.Description = Theme.SingleLine(Theme.CreateText(heading, Theme.fonts.small, colors.textMuted))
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

	card.Label = Theme.SingleLine(Theme.CreateText(card, Theme.fonts.small, colors.textMuted))
	card.Label:SetPoint("TOPLEFT", 12, -10)
	card.Label:SetPoint("RIGHT", card, "RIGHT", -12, 0)
	card.Label:SetJustifyH("LEFT")
	card.Label:SetText(label)

	card.Value = Theme.SingleLine(Theme.CreateText(card, Theme.fonts.large, colors.text))
	card.Value:SetPoint("TOPLEFT", card.Label, "BOTTOMLEFT", 0, -6)
	card.Value:SetPoint("RIGHT", card, "RIGHT", -12, 0)
	card.Value:SetJustifyH("LEFT")

	card:EnableMouse(true)
	card:SetScript("OnEnter", function(self)
		Components.ShowTooltip(self)
	end)
	card:SetScript("OnLeave", Components.HideTooltip)

	-- The value is one line; a value that is cut shows in full in the card's tooltip.
	function card:SetValue(text, kind)
		self.Value:SetText(text)
		Components.SetTooltip(self, label, text ~= nil and tostring(text) or nil)
		Theme.SetTextColor(self.Value, kind == "muted" and colors.textMuted or colors.text)
	end
	return card
end

-- One "Label: value" line. Anchor the returned frame; the value wraps to the right edge.
function Components.CreateKeyValue(parent, label, labelWidth)
	local row = CreateFrame("Frame", nil, parent)
	row:SetHeight(18)

	row.Label = Theme.SingleLine(Theme.CreateText(row, Theme.fonts.small, colors.textMuted))
	row.Label:SetPoint("LEFT", 0, 0)
	row.Label:SetWidth(labelWidth or 120)
	row.Label:SetJustifyH("LEFT")
	row.Label:SetText(label)

	row.Value = Theme.SingleLine(Theme.CreateText(row, Theme.fonts.small, colors.text))
	row.Value:SetPoint("LEFT", row.Label, "RIGHT", 6, 0)
	row.Value:SetPoint("RIGHT", row, "RIGHT", 0, 0)
	row.Value:SetJustifyH("LEFT")

	row:EnableMouse(true)
	row:SetScript("OnEnter", function(self)
		Components.ShowTooltip(self, "ANCHOR_CURSOR")
	end)
	row:SetScript("OnLeave", Components.HideTooltip)

	-- One line; a value that is cut shows in full in the row's tooltip.
	function row:SetValue(text)
		self.Value:SetText(text)
		Components.SetTooltip(self, label, text ~= nil and tostring(text) or nil)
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

	indicator.Text = Theme.SingleLine(Theme.CreateText(indicator, Theme.fonts.small, colors.text))
	indicator.Text:SetPoint("LEFT", indicator.Dot, "RIGHT", 6, 0)
	indicator.Text:SetPoint("RIGHT", indicator, "RIGHT", 0, 0)
	indicator.Text:SetJustifyH("LEFT")

	function indicator:SetStatus(newKind, newText)
		local color = Theme.status[newKind] or Theme.status.inactive
		self.Dot:SetColorTexture(color[1], color[2], color[3], color[4] or 1)
		self.Text:SetText(newText or "")
		self:SetWidth(math.min(14 + (self.Text:GetStringWidth() or 0), self.maxWidth or Theme.maxControlWidth))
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

	state.Title = Theme.SingleLine(Theme.CreateText(state, options.compact and Theme.fonts.normal or Theme.fonts.large, colors.text))
	state.Title:SetPoint("TOP", state.Icon, "BOTTOM", 0, -10)
	state.Title:SetWidth(Theme.ClampWidth(options.compact and 320 or 460))

	state.Text = Theme.CreateText(state, Theme.fonts.body, colors.textMuted)
	state.Text:SetPoint("TOP", state.Title, "BOTTOM", 0, -8)
	state.Text:SetWidth(Theme.ClampWidth(options.compact and 320 or 460))
	state.Text:SetJustifyH("CENTER")
	Theme.LimitLines(state.Text, options.compact and 4 or 5)

	-- Follow the available width when the state is shown in something narrower.
	state:SetScript("OnSizeChanged", function(self, width)
		if type(width) == "number" and width > 0 then
			local room = math.max(40, math.min(Theme.ClampWidth(options.compact and 320 or 460), width - 24))
			self.Title:SetWidth(room)
			self.Text:SetWidth(room)
		end
	end)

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

-- Sets the tooltip of a table row. A row that has its own tooltip keeps it. Otherwise, when any
-- cell is cut with "...", the tooltip shows the cell texts in full. `columns` gives the widths
-- (a column without width takes the rest and is checked by IsTruncated only).
function Components.SetRowTooltip(row, data, columns)
	if data.tooltip then
		row.tooltipTitle, row.tooltipLines = data.tooltip, data.tooltipLines
		return
	end
	local cut = false
	for index, column in ipairs(columns) do
		local cell = row.cells[index]
		if cell and Theme.IsCut(cell, column.width and (column.width - 6) or nil) then
			cut = true
		end
	end
	if not cut then
		row.tooltipTitle, row.tooltipLines = nil, nil
		return
	end
	local texts = {}
	for index = 1, #columns do
		local text = data.cells and data.cells[index]
		if text ~= nil and text ~= "" then
			texts[#texts + 1] = tostring(text)
		end
	end
	row.tooltipTitle = table.remove(texts, 1)
	row.tooltipLines = #texts > 0 and { table.concat(texts, "  |  ") } or nil
end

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
			local cell = Theme.SingleLine(Theme.CreateText(row, Theme.fonts.small, colors.text))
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
		Theme.SetTextColor(tbl.Header.cells[index], colors.accent)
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
			Components.SetRowTooltip(row, data, columns)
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
