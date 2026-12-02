local _, ns = ...

-- Input and list widgets built from plain frames (no Blizzard templates besides
-- BackdropTemplate). UNVERIFIED on Forever until tested in game: EditBox with SetFontObject /
-- SetAutoFocus / SetTextInsets / SetMultiLine / OnCursorChanged, SetClipsChildren,
-- EnableMouseWheel and OnMouseWheel (see README, Phase 3-7 unverified list).
local Theme = ns.Theme
local Components = ns.Components
local colors = Theme.colors

local Forms = {}
ns.Forms = Forms

-- Text input ----------------------------------------------------------------------------------

local function paintEditBorder(frame, focused)
	frame:SetBackdropBorderColor(unpack(focused and colors.gold or colors.panelBorder))
end

-- options: width, height, multiline, maxLetters, numeric, hint, readOnly, selectOnFocus, onChange(text)
-- Returns the frame that is anchored by the caller (`field`); the EditBox is `field.Edit`.
-- field:SetValue(text) / field:GetValue() / field:SetEnabled(bool) / field:Focus()
function Forms.CreateEditBox(parent, options)
	options = options or {}
	local multiline = options.multiline == true
	local width, height = options.width or 200, options.height or (multiline and 70 or 22)

	local field = CreateFrame("Frame", nil, parent, "BackdropTemplate")
	Theme.ApplyBackdrop(field, "panel", colors.panelInset, colors.panelBorder)
	field:SetSize(width, height)
	if field.SetClipsChildren then
		field:SetClipsChildren(true)
	end

	local edit = CreateFrame("EditBox", nil, field)
	edit:SetFontObject("GameFontHighlight")
	edit:SetAutoFocus(false)
	edit:SetTextInsets(6, 6, 4, 4)
	if options.maxLetters then
		edit:SetMaxLetters(options.maxLetters)
	end
	if multiline then
		edit:SetMultiLine(true)
		edit:SetPoint("TOPLEFT", field, "TOPLEFT", 0, 0)
		edit:SetWidth(width - 2)
		edit:SetHeight(height)
	else
		edit:SetPoint("TOPLEFT", field, "TOPLEFT", 0, 0)
		edit:SetPoint("BOTTOMRIGHT", field, "BOTTOMRIGHT", 0, 0)
	end

	field.Hint = Theme.CreateText(field, "GameFontHighlightSmall", colors.textDisabled)
	field.Hint:SetPoint("TOPLEFT", 8, -5)
	field.Hint:SetText(options.hint or "")

	local function updateHint()
		Components.SetVisible(field.Hint, edit:GetText() == "")
	end

	edit:SetScript("OnEscapePressed", function(self)
		self:ClearFocus()
	end)
	if not multiline then
		edit:SetScript("OnEnterPressed", function(self)
			self:ClearFocus()
		end)
	end
	edit:SetScript("OnEditFocusGained", function(self)
		paintEditBorder(field, true)
		if options.selectOnFocus then
			self:HighlightText()
		end
	end)
	edit:SetScript("OnEditFocusLost", function()
		paintEditBorder(field, false)
	end)
	edit:SetScript("OnTextChanged", function(self, userInput)
		if options.readOnly and userInput then
			self:SetText(field.fixedText or "")
			return
		end
		if options.numeric then
			local text = self:GetText()
			local digits = text:gsub("%D", "")
			if digits ~= text then
				self:SetText(digits)
				return
			end
		end
		updateHint()
		if userInput and options.onChange then
			ns.SafeCall("edit box", options.onChange, self:GetText())
		end
	end)
	if multiline then
		-- Scroll the box so the typing position stays inside the clipped field.
		edit:SetScript("OnCursorChanged", function(self, _, y, _, lineHeight)
			if type(y) ~= "number" or type(lineHeight) ~= "number" then
				return
			end
			local offset = math.max(0, -y + lineHeight + 8 - height)
			self:ClearAllPoints()
			self:SetPoint("TOPLEFT", field, "TOPLEFT", 0, offset)
		end)
	end

	field.Edit = edit

	function field:SetValue(text)
		field.fixedText = text or ""
		edit:SetText(text or "")
		updateHint()
	end

	function field:GetValue()
		return strtrim(edit:GetText() or "")
	end

	function field:SetEnabled(enabled)
		if enabled then
			edit:EnableMouse(true)
		else
			edit:EnableMouse(false)
			edit:ClearFocus()
		end
		field:SetAlpha(enabled and 1 or 0.55)
	end

	function field:Focus()
		edit:SetFocus()
	end

	field:SetValue("")
	return field
end

-- Cycle button ----------------------------------------------------------------------------------

-- options: width, prefix ("Role: "), values = { { value = x, label = "text" }, ... },
-- onChange(value). Each click moves to the next value.
function Forms.CreateCycle(parent, options)
	options = options or {}
	local values = options.values or {}
	local index = 1

	local button
	local function paint()
		local current = values[index]
		button:SetLabel((options.prefix or "") .. (current and current.label or "-"))
	end

	button = Components.CreateButton(parent, "", {
		width = options.width or 160,
		tooltip = options.tooltip,
		tooltipLines = options.tooltipLines or "Click to change.",
		onClick = function(self)
			self:Step()
		end,
	})

	function button:Step()
		if #values == 0 then
			return
		end
		index = index % #values + 1
		paint()
		if options.onChange then
			options.onChange(values[index].value)
		end
	end

	function button:SetValues(newValues, keep)
		local previous = keep and values[index] and values[index].value
		values = newValues or {}
		index = 1
		if previous ~= nil then
			for position, item in ipairs(values) do
				if item.value == previous then
					index = position
				end
			end
		end
		paint()
	end

	function button:SetValue(value)
		for position, item in ipairs(values) do
			if item.value == value then
				index = position
			end
		end
		paint()
	end

	function button:GetValue()
		return values[index] and values[index].value
	end

	paint()
	return button
end

-- Checkbox ------------------------------------------------------------------------------------------

-- options: tooltip, tooltipLines, onChange(checked)
function Forms.CreateToggle(parent, label, options)
	options = options or {}
	local toggle = CreateFrame("Button", nil, parent)
	toggle:SetHeight(20)

	toggle.Box = CreateFrame("Frame", nil, toggle, "BackdropTemplate")
	Theme.ApplyBackdrop(toggle.Box, "panel", colors.panelInset, colors.panelBorder)
	toggle.Box:SetSize(16, 16)
	toggle.Box:SetPoint("LEFT", 0, 0)

	toggle.Fill = toggle.Box:CreateTexture(nil, "ARTWORK")
	toggle.Fill:SetColorTexture(colors.gold[1], colors.gold[2], colors.gold[3], 1)
	toggle.Fill:SetPoint("TOPLEFT", 4, -4)
	toggle.Fill:SetPoint("BOTTOMRIGHT", -4, 4)
	toggle.Fill:Hide()

	toggle.Label = Theme.CreateText(toggle, "GameFontHighlightSmall", colors.text)
	toggle.Label:SetPoint("LEFT", toggle.Box, "RIGHT", 6, 0)
	toggle.Label:SetText(label)
	toggle:SetWidth(26 + (toggle.Label:GetStringWidth() or 80))

	if options.tooltip then
		Components.SetTooltip(toggle, options.tooltip, options.tooltipLines)
	end

	toggle.checked = false
	function toggle:SetChecked(checked)
		self.checked = checked and true or false
		Components.SetVisible(self.Fill, self.checked)
	end

	function toggle:GetChecked()
		return self.checked
	end

	function toggle:SetEnabled(enabled)
		self.disabledState = not enabled
		Theme.SetTextColor(self.Label, enabled and colors.text or colors.textDisabled)
	end

	toggle:SetScript("OnClick", function(self)
		if self.disabledState then
			return
		end
		self:SetChecked(not self.checked)
		if options.onChange then
			ns.SafeCall("toggle", options.onChange, self.checked)
		end
	end)
	toggle:SetScript("OnEnter", function(self)
		Components.ShowTooltip(self)
	end)
	toggle:SetScript("OnLeave", Components.HideTooltip)
	return toggle
end

-- Two-step button for destructive actions: the first click arms it, the second confirms.
-- options: width, confirmLabel, tooltip, tooltipLines, onConfirm
function Forms.CreateConfirmButton(parent, label, options)
	options = options or {}
	local armedToken = 0
	local button
	button = Components.CreateButton(parent, label, {
		width = options.width,
		tooltip = options.tooltip,
		tooltipLines = options.tooltipLines,
		onClick = function(self)
			if self.armed then
				self.armed = false
				armedToken = armedToken + 1
				self:SetLabel(label)
				if options.onConfirm then
					options.onConfirm()
				end
				return
			end
			self.armed = true
			armedToken = armedToken + 1
			local token = armedToken
			self:SetLabel(options.confirmLabel or "Click again to confirm")
			C_Timer.After(5, function()
				if button.armed and armedToken == token then
					button.armed = false
					button:SetLabel(label)
				end
			end)
		end,
	})
	return button
end

-- One line of feedback text ("Saved.", an error, ...). kind: ok | error | muted
function Forms.CreateFeedback(parent)
	local line = Theme.CreateText(parent, "GameFontHighlightSmall", colors.textMuted)
	line:SetJustifyH("LEFT")
	function line:Set(kind, text)
		local color = colors.textMuted
		if kind == "ok" then
			color = Theme.status.ok
		elseif kind == "error" then
			color = Theme.status.error
		end
		Theme.SetTextColor(self, color)
		self:SetText(text or "")
	end
	return line
end

-- Label above a field: returns the font string.
function Forms.CreateLabel(parent, text)
	local label = Theme.CreateText(parent, "GameFontHighlightSmall", colors.textMuted)
	label:SetJustifyH("LEFT")
	label:SetText(text)
	return label
end

-- Scrolling list --------------------------------------------------------------------------------------

-- columns: { { label, width, justify }, ... } (last column takes the rest).
-- options: rowHeight (20), visibleRows (10), onSelect(key, rowData)
-- list:SetData({ { key = "id", cells = { "a", "b" }, tooltip = "t", tooltipLines = {...} } })
function Forms.CreateList(parent, columns, options)
	options = options or {}
	local rowHeight = options.rowHeight or 20
	local visibleRows = options.visibleRows or 10

	local list = CreateFrame("Frame", nil, parent)
	list.data = {}
	list.offset = 0
	list.rows = {}
	list:EnableMouseWheel(true)

	local function layoutCells(row)
		local cells = {}
		local x = 6
		for index, column in ipairs(columns) do
			local cell = Theme.CreateText(row, "GameFontHighlightSmall", colors.text)
			cell:SetJustifyH(column.justify or "LEFT")
			cell:SetPoint("LEFT", row, "LEFT", x, 0)
			if index == #columns then
				cell:SetPoint("RIGHT", row, "RIGHT", -6, 0)
			else
				cell:SetWidth(column.width - 6)
				x = x + column.width
			end
			cells[index] = cell
		end
		return cells
	end

	list.Header = CreateFrame("Frame", nil, list)
	list.Header:SetPoint("TOPLEFT", 0, 0)
	list.Header:SetPoint("TOPRIGHT", 0, 0)
	list.Header:SetHeight(rowHeight)
	local headerCells = layoutCells(list.Header)
	for index, column in ipairs(columns) do
		headerCells[index]:SetText(column.label)
		Theme.SetTextColor(headerCells[index], colors.gold)
	end
	list.Divider = Theme.CreateDivider(list)
	list.Divider:SetPoint("TOPLEFT", list.Header, "BOTTOMLEFT", 0, 0)
	list.Divider:SetPoint("TOPRIGHT", list.Header, "BOTTOMRIGHT", 0, 0)

	list.Empty = Components.CreateStateMessage(list, { compact = true })
	list.Empty:SetPoint("TOPLEFT", list.Divider, "BOTTOMLEFT", 0, -4)
	list.Empty:SetPoint("BOTTOMRIGHT", list, "BOTTOMRIGHT", 0, 20)

	local function paintRow(row)
		local selected = row.key ~= nil and row.key == list.selectedKey
		local color = selected and colors.tabSelected or row.stripe
		row.Background:SetColorTexture(color[1], color[2], color[3], color[4] or 1)
	end

	local function createRow(index)
		local row = CreateFrame("Button", nil, list)
		row:SetHeight(rowHeight)
		row:SetPoint("TOPLEFT", list.Divider, "BOTTOMLEFT", 0, -((index - 1) * rowHeight) - 1)
		row:SetPoint("TOPRIGHT", list.Divider, "BOTTOMRIGHT", 0, -((index - 1) * rowHeight) - 1)
		row.Background = row:CreateTexture(nil, "BACKGROUND")
		row.Background:SetPoint("TOPLEFT", 0, 0)
		row.Background:SetPoint("BOTTOMRIGHT", 0, 0)
		row.stripe = index % 2 == 0 and colors.rowStripe or { 0, 0, 0, 0 }
		row.cells = layoutCells(row)
		row:SetScript("OnEnter", function(self)
			self.Background:SetColorTexture(unpack(colors.rowHover))
			Components.ShowTooltip(self, "ANCHOR_CURSOR")
		end)
		row:SetScript("OnLeave", function(self)
			paintRow(self)
			Components.HideTooltip()
		end)
		row:SetScript("OnClick", function(self)
			if self.key == nil then
				return
			end
			list:SetSelectedKey(self.key)
			if options.onSelect then
				ns.SafeCall("list selection", options.onSelect, self.key, self.data)
			end
		end)
		return row
	end

	list.Footer = Theme.CreateText(list, "GameFontHighlightSmall", colors.textMuted)
	list.Footer:SetPoint("BOTTOMLEFT", 6, 2)

	local function render()
		local total = #list.data
		local maxOffset = math.max(0, total - visibleRows)
		list.offset = math.max(0, math.min(list.offset, maxOffset))
		for index = 1, visibleRows do
			local row = list.rows[index]
			local data = list.data[list.offset + index]
			if data then
				if not row then
					row = createRow(index)
					list.rows[index] = row
				end
				row.key, row.data = data.key, data
				for cellIndex = 1, #columns do
					row.cells[cellIndex]:SetText(data.cells and data.cells[cellIndex] or "")
				end
				row.tooltipTitle, row.tooltipLines = data.tooltip, data.tooltipLines
				paintRow(row)
				row:Show()
			elseif row then
				row.key, row.data = nil, nil
				row:Hide()
			end
		end
		Components.SetVisible(list.Empty, total == 0)
		if total > visibleRows then
			list.Footer:SetText(("%d-%d of %d  (mouse wheel scrolls)"):format(list.offset + 1, math.min(total, list.offset + visibleRows), total))
		elseif total > 0 then
			list.Footer:SetText(("%d shown"):format(total))
		else
			list.Footer:SetText("")
		end
	end

	function list:SetData(data)
		self.data = data or {}
		render()
	end

	function list:SetSelectedKey(key)
		self.selectedKey = key
		for _, row in ipairs(self.rows) do
			paintRow(row)
		end
	end

	function list:GetSelectedKey()
		return self.selectedKey
	end

	function list:SetEmptyState(kind, title, text)
		self.Empty:SetState(kind, title, text)
	end

	function list:Scroll(delta)
		self.offset = self.offset + delta
		render()
	end

	list:SetScript("OnMouseWheel", function(self, delta)
		self:Scroll(delta > 0 and -3 or 3)
	end)

	list.visibleRows = visibleRows
	list.rowHeight = rowHeight
	list:SetHeight(rowHeight * (visibleRows + 1) + 24)
	render()
	return list
end
