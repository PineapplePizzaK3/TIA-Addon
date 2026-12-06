local _, ns = ...

-- Dropdown button: shows the current choice with an arrow; clicking it opens a list under the
-- button. Built from plain frames, textures and font strings (no Blizzard dropdown or menu
-- templates). One list frame is shared by all dropdowns, so only one list is open at a time.
--
-- Closing: a click anywhere else (an invisible full-screen button under the list), Escape, a
-- choice, or the dropdown no longer being visible (tab switched, window closed; checked every
-- frame while the list is open).
-- UNVERIFIED on Forever until tested in game (see README): Frame:EnableKeyboard,
-- SetPropagateKeyboardInput and the OnKeyDown script (Escape closes only the list; other keys
-- pass through to the game), Region:GetBottom (list opens upwards near the screen bottom),
-- Frame:RegisterForClicks("AnyUp"), EnableMouseWheel and OnMouseWheel.
local Theme = ns.Theme
local Components = ns.Components
local Forms = ns.Forms
local colors = Theme.colors

local Dropdown = {}
ns.Dropdown = Dropdown

local WHEEL_STEP = 2
local FRAME_LEVEL = 50
local EMPTY_LABEL = "No options"
local ARROW_WIDTHS = { 9, 7, 5, 3, 1 }
local SCROLL_THUMB_WIDTH = 3
local SCROLL_ROOM = 8

local popup
local current
-- Result of Dropdown.Fit for the open list (nil when the game gave no geometry).
local fit

-- Pure geometry of the list: how wide it is, how many rows it shows, whether it opens below or
-- above the button and whether it lines up with the button's right edge, so that the list stays
-- inside `area` (the main window). Screen coordinates, y grows upwards.
--   g.width      wanted width          g.rows        wanted rows (before scrolling)
--   g.rowHeight, g.padding             g.minWidth    narrowest the list gets
--   g.button = { left, right, top, bottom }          g.area = { left, right, top, bottom }
-- The list is never wider than the area; with no room to the right it hangs from the button's
-- right edge; it opens on the side with more room and shows only the rows that fit there.
function Dropdown.Fit(g)
	local margin = 4
	local area, button = g.area, g.button
	local width = math.max(g.minWidth or 0, g.width)
	width = math.min(width, area.right - area.left - 2 * margin)
	local alignRight = button.left + width > area.right - margin
	if alignRight then
		width = math.min(width, button.right - area.left - margin)
	end
	local rowsBelow = math.floor((button.bottom - area.bottom - margin - 2 * g.padding) / g.rowHeight)
	local rowsAbove = math.floor((area.top - button.top - margin - 2 * g.padding) / g.rowHeight)
	local below = rowsBelow >= g.rows or rowsBelow >= rowsAbove
	local rows = math.max(1, math.min(g.rows, below and rowsBelow or rowsAbove))
	return { width = width, rows = rows, below = below, alignRight = alignRight }
end

local function number(value)
	return type(value) == "number" and value == value and value or nil
end

local function frameRect(target)
	local ok, left, right, top, bottom = pcall(function()
		return target:GetLeft(), target:GetRight(), target:GetTop(), target:GetBottom()
	end)
	if ok and number(left) and number(right) and number(top) and number(bottom) then
		return { left = left, right = right, top = top, bottom = bottom }
	end
	return nil
end

local function computeFit()
	fit = nil
	local mainWindow = ns.MainWindow and ns.MainWindow.GetFrame and ns.MainWindow.GetFrame()
	local area = mainWindow and frameRect(mainWindow)
	local button = current and frameRect(current)
	if not (area and button) then
		return
	end
	local cfg = Theme.dropdown
	fit = Dropdown.Fit({
		width = current.menuWidth or math.max(current:GetWidth(), cfg.minWidth),
		minWidth = cfg.minWidth,
		rows = math.max(1, math.min(#current.values, cfg.maxRows)),
		rowHeight = cfg.rowHeight,
		padding = cfg.padding,
		button = button,
		area = area,
	})
end

local function paintRow(row)
	local selected = current and row.index ~= nil and row.index == current.index
	local background = colors.panelInset
	if row.hovered and row.index ~= nil then
		background = colors.rowHover
	elseif selected then
		background = colors.tabSelected
	end
	row.Background:SetColorTexture(background[1], background[2], background[3], background[4] or 1)
	Components.SetVisible(row.Marker, selected)
	if row.index == nil then
		Theme.SetTextColor(row.Label, colors.textDisabled)
	else
		Theme.SetTextColor(row.Label, selected and colors.accent or colors.text)
	end
end

local function visibleRows(total)
	local rows = math.max(1, math.min(total, Theme.dropdown.maxRows))
	if fit then
		rows = math.min(rows, fit.rows)
	end
	return rows
end

local function clampOffset(offset, total)
	return math.max(0, math.min(offset, total - visibleRows(total)))
end

local function paintArrow(dropdown)
	local open = current == dropdown
	for index, stripe in ipairs(dropdown.Arrow) do
		stripe:ClearAllPoints()
		local line = open and (#ARROW_WIDTHS - index) or (index - 1)
		stripe:SetPoint("CENTER", dropdown, "RIGHT", -13, 2 - line)
	end
end

local function render()
	local cfg = Theme.dropdown
	local values = current.values
	local total = #values
	local shown = visibleRows(total)
	popup.offset = clampOffset(popup.offset, total)
	local scrolls = total > shown

	local width = fit and fit.width or current.menuWidth or math.max(current:GetWidth(), cfg.minWidth)
	popup:SetSize(width, shown * cfg.rowHeight + 2 * cfg.padding)

	for index = 1, cfg.maxRows do
		local row = popup.rows[index]
		if index <= shown then
			row:ClearAllPoints()
			row:SetPoint("TOPLEFT", popup, "TOPLEFT", cfg.padding, -(cfg.padding + (index - 1) * cfg.rowHeight))
			row:SetPoint("TOPRIGHT", popup, "TOPRIGHT", -(cfg.padding + (scrolls and SCROLL_ROOM or 0)), -(cfg.padding + (index - 1) * cfg.rowHeight))
			local position = popup.offset + index
			local item = values[position]
			row.hovered = false
			if total == 0 then
				row.index = nil
				row.Label:SetText(EMPTY_LABEL)
			else
				row.index = position
				row.Label:SetText(item.label)
			end
			row.tooltipTitle = nil
			if row.index and Theme.IsCut(row.Label, width - 2 * cfg.padding - (scrolls and SCROLL_ROOM or 0) - 16) then
				row.tooltipTitle = item.label
			end
			paintRow(row)
			row:Show()
		else
			row.index = nil
			row:Hide()
		end
	end

	if scrolls then
		local track = shown * cfg.rowHeight
		local maxOffset = total - shown
		local thumbHeight = math.max(12, math.floor(track * shown / total))
		local top = cfg.padding + math.floor((track - thumbHeight) * popup.offset / maxOffset)
		popup.Thumb:SetHeight(thumbHeight)
		popup.Thumb:ClearAllPoints()
		popup.Thumb:SetPoint("TOPRIGHT", popup, "TOPRIGHT", -2, -top)
		popup.Thumb:Show()
	else
		popup.Thumb:Hide()
	end
end

local function place()
	popup:ClearAllPoints()
	local below, right = true, false
	if fit then
		below, right = fit.below, fit.alignRight
	else
		local bottom = current:GetBottom()
		if type(bottom) == "number" and bottom - popup:GetHeight() < 0 then
			below = false
		end
	end
	local near, far = right and "RIGHT" or "LEFT", right and "RIGHT" or "LEFT"
	if below then
		popup:SetPoint("TOP" .. near, current, "BOTTOM" .. far, 0, -2)
	else
		popup:SetPoint("BOTTOM" .. near, current, "TOP" .. far, 0, 2)
	end
end

local function setKeyboard(on)
	if not (popup.EnableKeyboard and popup.SetPropagateKeyboardInput) then
		return
	end
	pcall(popup.EnableKeyboard, popup, on)
end

function Dropdown.IsOpen()
	return current ~= nil
end

function Dropdown.Close()
	local dropdown = current
	if not dropdown then
		return
	end
	current = nil
	fit = nil
	setKeyboard(false)
	popup.Catcher:Hide()
	popup:Hide()
	paintArrow(dropdown)
end

local function createRow()
	local cfg = Theme.dropdown
	local row = CreateFrame("Button", nil, popup)
	row:SetHeight(cfg.rowHeight)

	row.Background = row:CreateTexture(nil, "BACKGROUND")
	row.Background:SetAllPoints(row)

	row.Marker = row:CreateTexture(nil, "ARTWORK")
	row.Marker:SetColorTexture(colors.accent[1], colors.accent[2], colors.accent[3], 1)
	row.Marker:SetWidth(3)
	row.Marker:SetPoint("TOPLEFT", row, "TOPLEFT", 0, -2)
	row.Marker:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 0, 2)

	row.Label = Theme.SingleLine(Theme.CreateText(row, Theme.fonts.small, colors.text))
	row.Label:SetJustifyH("LEFT")
	row.Label:SetPoint("LEFT", row, "LEFT", 10, 0)
	row.Label:SetPoint("RIGHT", row, "RIGHT", -6, 0)

	row:SetScript("OnEnter", function(self)
		self.hovered = true
		paintRow(self)
		Components.ShowTooltip(self, "ANCHOR_RIGHT")
	end)
	row:SetScript("OnLeave", function(self)
		self.hovered = false
		paintRow(self)
		Components.HideTooltip()
	end)
	row:SetScript("OnClick", function(self)
		if self.index == nil or not current then
			return
		end
		local dropdown, chosen = current, self.index
		Dropdown.Close()
		dropdown:Choose(chosen)
	end)
	return row
end

local function createPopup()
	local cfg = Theme.dropdown
	local catcher = CreateFrame("Button", nil, UIParent)
	catcher:SetAllPoints(UIParent)
	catcher:SetFrameStrata(cfg.strata)
	catcher:SetFrameLevel(FRAME_LEVEL)
	catcher:EnableMouse(true)
	catcher:RegisterForClicks("AnyUp")
	catcher:SetScript("OnClick", Dropdown.Close)
	catcher:Hide()

	popup = CreateFrame("Frame", nil, UIParent, "BackdropTemplate")
	popup:SetFrameStrata(cfg.strata)
	popup:SetFrameLevel(FRAME_LEVEL + 1)
	Theme.ApplyBackdrop(popup, "panel", colors.dropdownList, colors.accent)
	popup:EnableMouse(true)
	popup:EnableMouseWheel(true)
	popup:Hide()
	popup.Catcher = catcher
	popup.offset = 0
	popup.rows = {}

	popup.Thumb = popup:CreateTexture(nil, "OVERLAY")
	popup.Thumb:SetColorTexture(colors.accentDim[1], colors.accentDim[2], colors.accentDim[3], 1)
	popup.Thumb:SetWidth(SCROLL_THUMB_WIDTH)
	popup.Thumb:Hide()

	for index = 1, cfg.maxRows do
		popup.rows[index] = createRow()
	end

	popup:SetScript("OnMouseWheel", function(self, delta)
		if not current then
			return
		end
		self.offset = clampOffset(self.offset + (delta > 0 and -WHEEL_STEP or WHEEL_STEP), #current.values)
		render()
	end)
	popup:SetScript("OnUpdate", function()
		if current and not current:IsVisible() then
			Dropdown.Close()
		end
	end)
	popup:SetScript("OnHide", Dropdown.Close)
	popup:SetScript("OnKeyDown", function(self, key)
		if key == "ESCAPE" then
			self:SetPropagateKeyboardInput(false)
			Dropdown.Close()
		else
			self:SetPropagateKeyboardInput(true)
		end
	end)
end

function Dropdown.Open(dropdown)
	if dropdown.disabledState or current == dropdown then
		return
	end
	if not popup then
		createPopup()
	end
	Dropdown.Close()
	current = dropdown
	computeFit()
	local total = #dropdown.values
	popup.offset = clampOffset(dropdown.index - math.ceil(Theme.dropdown.maxRows / 2), total)
	render()
	place()
	popup.Catcher:Show()
	popup:Show()
	setKeyboard(true)
	paintArrow(dropdown)
end

-- Test and diagnostics access to the shared list frame (nil until the first dropdown opens).
function Dropdown.GetPopup()
	return popup
end

-- options: width, height, prefix ("Role: "), values = { { value = x, label = "text" }, ... },
-- onChange(value), tooltip, tooltipLines, menuWidth (list width; default the button width).
-- dropdown:SetValues(values, keep) replaces the choices (keep = stay on the same value when it
-- still exists, otherwise the first); SetValue(value) selects without calling onChange;
-- GetValue(); Open(); Close(); IsOpen(). The first value is selected until told otherwise.
function Forms.CreateDropdown(parent, options)
	options = options or {}
	local dropdown

	dropdown = Components.CreateButton(parent, "", {
		width = options.width or 160,
		height = options.height,
		tooltip = options.tooltip,
		tooltipLines = options.tooltipLines or "Click to choose.",
		onClick = function(self)
			if current == self then
				Dropdown.Close()
			else
				Dropdown.Open(self)
			end
		end,
	})
	dropdown.values = options.values or {}
	dropdown.index = 1
	dropdown.menuWidth = options.menuWidth

	dropdown.Label:ClearAllPoints()
	dropdown.Label:SetJustifyH("LEFT")
	dropdown.Label:SetPoint("LEFT", dropdown, "LEFT", 8, 0)
	dropdown.Label:SetPoint("RIGHT", dropdown, "RIGHT", -22, 0)
	dropdown.labelRoom = dropdown.nominalWidth - 30

	dropdown.Arrow = {}
	for index, width in ipairs(ARROW_WIDTHS) do
		local stripe = dropdown:CreateTexture(nil, "OVERLAY")
		stripe:SetColorTexture(colors.accent[1], colors.accent[2], colors.accent[3], 1)
		stripe:SetSize(width, 1)
		dropdown.Arrow[index] = stripe
	end
	paintArrow(dropdown)

	local function paint()
		local item = dropdown.values[dropdown.index]
		local text = (options.prefix or "") .. (item and item.label or "-")
		local cut = Components.SetButtonLabel(dropdown, text)
		if dropdown.ownTooltip then
			local hint = options.tooltipLines or "Click to choose."
			hint = type(hint) == "string" and { hint } or hint
			dropdown.tooltipLines = { unpack(hint) }
			if cut then
				dropdown.tooltipLines[#dropdown.tooltipLines + 1] = text
			end
		end
	end

	function dropdown:Open()
		Dropdown.Open(self)
	end

	function dropdown:Close()
		if current == self then
			Dropdown.Close()
		end
	end

	function dropdown:IsOpen()
		return current == self
	end

	-- A choice made by the user: moves to it and tells onChange (only when it differs).
	function dropdown:Choose(index)
		local item = self.values[index]
		if not item or index == self.index then
			return
		end
		self.index = index
		paint()
		if options.onChange then
			ns.SafeCall("dropdown", options.onChange, item.value)
		end
	end

	function dropdown:SetValues(newValues, keep)
		local previous, hadPrevious = nil, false
		local item = keep and self.values[self.index]
		if item then
			previous, hadPrevious = item.value, true
		end
		self.values = newValues or {}
		self.index = 1
		if hadPrevious then
			for position, candidate in ipairs(self.values) do
				if candidate.value == previous then
					self.index = position
					break
				end
			end
		end
		paint()
		if current == self then
			computeFit()
			popup.offset = clampOffset(popup.offset, #self.values)
			render()
			place()
		end
	end

	function dropdown:SetValue(value)
		for position, candidate in ipairs(self.values) do
			if candidate.value == value then
				self.index = position
				break
			end
		end
		paint()
		if current == self then
			render()
		end
	end

	function dropdown:GetValue()
		local item = self.values[self.index]
		return item and item.value
	end

	paint()
	return dropdown
end
