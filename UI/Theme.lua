local _, ns = ...

local Theme = {}
ns.Theme = Theme

Theme.colors = {
	background = { 0.06, 0.05, 0.04, 0.96 },
	panel = { 0.11, 0.09, 0.07, 0.95 },
	panelBorder = { 0.45, 0.36, 0.20, 1 },
	gold = { 0.83, 0.69, 0.22, 1 },
	goldDim = { 0.55, 0.45, 0.18, 1 },
	text = { 0.92, 0.88, 0.78, 1 },
	textMuted = { 0.62, 0.58, 0.50, 1 },
	tabIdle = { 0.13, 0.10, 0.08, 1 },
	tabHover = { 0.20, 0.16, 0.10, 1 },
	tabSelected = { 0.30, 0.22, 0.10, 1 },
	warning = { 1.00, 0.70, 0.28, 1 },
}

Theme.goldHex = "ffd4af37"
Theme.mutedHex = "ff9e9480"

-- Texture paths below are used by Blizzard_SharedXML/Backdrop.lua on the Forever branch.

Theme.backdrops = {
	window = {
		bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background-Dark",
		edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Gold-Border",
		tile = true,
		tileEdge = true,
		tileSize = 32,
		edgeSize = 32,
		insets = { left = 11, right = 12, top = 12, bottom = 11 },
	},
	panel = {
		bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
		edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
		tile = true,
		tileEdge = true,
		tileSize = 16,
		edgeSize = 12,
		insets = { left = 3, right = 3, top = 3, bottom = 3 },
	},
}

function Theme.ApplyBackdrop(frame, kind, bg, border)
	if not frame.SetBackdrop then
		return
	end
	frame:SetBackdrop(Theme.backdrops[kind])
	if bg then
		frame:SetBackdropColor(unpack(bg))
	end
	if border then
		frame:SetBackdropBorderColor(unpack(border))
	end
end

function Theme.CreatePanel(parent)
	local panel = CreateFrame("Frame", nil, parent, "BackdropTemplate")
	Theme.ApplyBackdrop(panel, "panel", Theme.colors.panel, Theme.colors.panelBorder)
	return panel
end

function Theme.CreateText(parent, fontObject, color)
	local text = parent:CreateFontString(nil, "OVERLAY", fontObject or "GameFontHighlight")
	if color then
		text:SetTextColor(color[1], color[2], color[3], color[4] or 1)
	end
	return text
end

function Theme.CreateDivider(parent)
	local line = parent:CreateTexture(nil, "ARTWORK")
	line:SetColorTexture(Theme.colors.goldDim[1], Theme.colors.goldDim[2], Theme.colors.goldDim[3], 0.8)
	line:SetHeight(1)
	return line
end

-- Flat themed button with idle / hover / selected states.
function Theme.CreateTabButton(parent, label)
	local button = CreateFrame("Button", nil, parent, "BackdropTemplate")
	Theme.ApplyBackdrop(button, "panel", Theme.colors.tabIdle, Theme.colors.panelBorder)
	button:SetHeight(26)

	button.Label = Theme.CreateText(button, "GameFontNormal", Theme.colors.text)
	button.Label:SetPoint("CENTER")
	button.Label:SetText(label)
	button:SetWidth(math.max(90, (button.Label:GetStringWidth() or 60) + 24))

	function button:SetSelected(selected)
		self.selected = selected
		local bg = selected and Theme.colors.tabSelected or Theme.colors.tabIdle
		self:SetBackdropColor(unpack(bg))
		self:SetBackdropBorderColor(unpack(selected and Theme.colors.gold or Theme.colors.panelBorder))
		local fg = selected and Theme.colors.gold or Theme.colors.text
		self.Label:SetTextColor(fg[1], fg[2], fg[3], 1)
	end

	button:SetScript("OnEnter", function(self)
		if not self.selected then
			self:SetBackdropColor(unpack(Theme.colors.tabHover))
		end
		if self.tooltip and GameTooltip then
			GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
			GameTooltip:SetText(self.tooltip, 1, 1, 1, 1, true)
			GameTooltip:Show()
		end
	end)
	button:SetScript("OnLeave", function(self)
		if not self.selected then
			self:SetBackdropColor(unpack(Theme.colors.tabIdle))
		end
		if GameTooltip then
			GameTooltip:Hide()
		end
	end)

	return button
end

-- Class colour as a hex string ("ffrrggbb"), or nil when unknown.
function Theme.ClassColorHex(classFile)
	if type(classFile) ~= "string" or ns.IsSecret(classFile) then
		return nil
	end
	local color = RAID_CLASS_COLORS and RAID_CLASS_COLORS[classFile]
	if color and color.colorStr then
		return color.colorStr
	end
	return nil
end
