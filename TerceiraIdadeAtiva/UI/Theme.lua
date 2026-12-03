local _, ns = ...

-- Visual constants and tiny helpers. Dark guild-hall look with restrained gold accents.
-- Widgets built from these live in UI/Components.lua.
local Theme = {}
ns.Theme = Theme

-- Colours, fonts and spacing come from UI/Layout.lua, already checked by UI/LayoutEngine.lua.
local settings = ns.Layout.settings

Theme.colors = settings.colors

-- Status indicator colours (kept distinct from the gold accent).
Theme.status = settings.status

-- Font objects by role, and optional point sizes (0 = the font object's own size).
Theme.fonts = settings.fonts
Theme.fontSizes = settings.fontSizes
Theme.spacing = settings.spacing
Theme.dropdown = settings.dropdown

Theme.goldHex = "ff" .. settings.textColors.gold
Theme.mutedHex = "ff" .. settings.textColors.muted
Theme.textHex = "ff" .. settings.textColors.text
Theme.warningHex = "ff" .. settings.textColors.warning

local sizeByFont = {}
for role, font in pairs(Theme.fonts) do
	if Theme.fontSizes[role] and Theme.fontSizes[role] > 0 then
		sizeByFont[font] = Theme.fontSizes[role]
	end
end

-- FontString:GetFont / SetFont are only called when a size is set in UI/Layout.lua
-- (unverified on Forever; see README).
local function applyFontSize(text, fontObject)
	local size = sizeByFont[fontObject]
	if not size or not (text.GetFont and text.SetFont) then
		return
	end
	local ok, err = pcall(function()
		local file, _, flags = text:GetFont()
		if file then
			text:SetFont(file, size, flags)
		end
	end)
	if not ok then
		sizeByFont[fontObject] = nil
		ns.Warn("Font size from UI/Layout.lua could not be applied (%s); using the default size.", ns.SafeText(err))
	end
end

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
	fontObject = fontObject or Theme.fonts.body
	local text = parent:CreateFontString(nil, "OVERLAY", fontObject)
	applyFontSize(text, fontObject)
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
