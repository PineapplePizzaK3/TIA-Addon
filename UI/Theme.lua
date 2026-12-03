local _, ns = ...

-- Visual constants and tiny helpers. Dark guild-hall look with restrained gold accents.
-- Widgets built from these live in UI/Components.lua.
local Theme = {}
ns.Theme = Theme

Theme.colors = {
	background = { 0.06, 0.05, 0.04, 0.96 },
	panel = { 0.11, 0.09, 0.07, 0.95 },
	panelInset = { 0.08, 0.065, 0.05, 0.95 },
	panelBorder = { 0.45, 0.36, 0.20, 1 },
	gold = { 0.83, 0.69, 0.22, 1 },
	goldDim = { 0.55, 0.45, 0.18, 1 },
	text = { 0.92, 0.88, 0.78, 1 },
	textMuted = { 0.62, 0.58, 0.50, 1 },
	textDisabled = { 0.45, 0.42, 0.36, 1 },
	tabIdle = { 0.13, 0.10, 0.08, 1 },
	tabHover = { 0.20, 0.16, 0.10, 1 },
	tabSelected = { 0.30, 0.22, 0.10, 1 },
	rowStripe = { 1, 1, 1, 0.04 },
	rowHover = { 0.83, 0.69, 0.22, 0.14 },
	warning = { 1.00, 0.70, 0.28, 1 },
}

-- Status indicator colours (kept distinct from the gold accent).
Theme.status = {
	ok = { 0.35, 0.80, 0.40, 1 },
	warning = { 1.00, 0.70, 0.28, 1 },
	error = { 0.90, 0.30, 0.28, 1 },
	inactive = { 0.50, 0.48, 0.44, 1 },
	loading = { 0.95, 0.80, 0.35, 1 },
	locked = { 0.55, 0.45, 0.18, 1 },
	empty = { 0.45, 0.42, 0.36, 1 },
}

Theme.goldHex = "ffd4af37"
Theme.mutedHex = "ff9e9480"
Theme.textHex = "ffebe0c7"
Theme.warningHex = "ffffb347"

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

function Theme.SetTextColor(fontString, color)
	fontString:SetTextColor(color[1], color[2], color[3], color[4] or 1)
end

function Theme.CreateDivider(parent)
	local line = parent:CreateTexture(nil, "ARTWORK")
	line:SetColorTexture(Theme.colors.goldDim[1], Theme.colors.goldDim[2], Theme.colors.goldDim[3], 0.8)
	line:SetHeight(1)
	return line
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

-- Wraps text in the class colour when the class is known; otherwise returns it unchanged.
function Theme.ClassColored(text, classFile)
	local hex = Theme.ClassColorHex(classFile)
	if hex then
		return "|c" .. hex .. text .. "|r"
	end
	return text
end

function Theme.Muted(text)
	return "|c" .. Theme.mutedHex .. text .. "|r"
end

function Theme.Gold(text)
	return "|c" .. Theme.goldHex .. text .. "|r"
end
