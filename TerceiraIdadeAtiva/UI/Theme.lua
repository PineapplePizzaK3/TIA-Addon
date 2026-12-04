local _, ns = ...

-- Visual constants and tiny helpers. Squared flat look: square corners, thin flat borders, a
-- black palette and one discreet accent colour (all of it tokens in UI/Layout.lua).
-- Widgets built from these live in UI/Components.lua.
local Theme = {}
ns.Theme = Theme

-- Colours, fonts and spacing come from UI/Layout.lua, already checked by UI/LayoutEngine.lua.
local settings = ns.Layout.settings

Theme.colors = settings.colors

-- Status indicator colours (kept distinct from the accent).
Theme.status = settings.status

-- Font objects by role, and optional point sizes (0 = the font object's own size).
Theme.fonts = settings.fonts
Theme.fontSizes = settings.fontSizes
Theme.spacing = settings.spacing
Theme.dropdown = settings.dropdown

Theme.accentHex = "ff" .. settings.textColors.accent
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

-- Flat look. Backdrop calls are the ones Blizzard_SharedXML/Backdrop.lua provides on the Forever
-- branch (BackdropTemplate: SetBackdrop, SetBackdropColor, SetBackdropBorderColor). The only
-- texture is ChatFrameBackground, a plain white square that Blizzard_ChatFrameBase uses; it is
-- tinted with the colour tokens for both the fill and the 1 pixel (style.borderSize) border.
Theme.borderSize = settings.style.borderSize
Theme.flatTexture = "Interface\\ChatFrame\\ChatFrameBackground"

local function flatBackdrop()
	local size = Theme.borderSize
	return {
		bgFile = Theme.flatTexture,
		edgeFile = Theme.flatTexture,
		tile = false,
		edgeSize = size,
		insets = { left = size, right = size, top = size, bottom = size },
	}
end

-- Every kind is the same flat square backdrop; the names stay so callers keep saying what a
-- frame is (window or panel).
Theme.backdrops = { window = flatBackdrop(), panel = flatBackdrop() }

local backdropWarned = false

function Theme.ApplyBackdrop(frame, kind, bg, border)
	if not frame.SetBackdrop then
		return
	end
	local ok, err = pcall(frame.SetBackdrop, frame, Theme.backdrops[kind] or Theme.backdrops.panel)
	if not ok then
		if not backdropWarned then
			backdropWarned = true
			ns.Warn("A flat backdrop could not be applied (%s); some frames will have no background.", ns.SafeText(err))
		end
		return
	end
	if bg then
		frame:SetBackdropColor(unpack(bg))
	end
	if border then
		frame:SetBackdropBorderColor(unpack(border))
	end
end

-- Anything a frame draws outside its own rectangle is cut off (Frame:SetClipsChildren is used
-- by Blizzard_ObjectiveTracker and Blizzard_MapCanvas on the Forever branch). It is a safety net
-- behind the width limits below, never the only guard.
function Theme.ClipChildren(frame)
	if frame.SetClipsChildren then
		pcall(frame.SetClipsChildren, frame, true)
	end
end

function Theme.CreatePanel(parent)
	local panel = CreateFrame("Frame", nil, parent, "BackdropTemplate")
	Theme.ApplyBackdrop(panel, "panel", Theme.colors.panel, Theme.colors.panelBorder)
	Theme.ClipChildren(panel)
	return panel
end

-- Widest a single control may be and still fit inside any panel (see Layout.MaxControlWidth).
Theme.maxControlWidth = ns.Layout.MaxControlWidth()

function Theme.ClampWidth(width)
	return math.min(width, Theme.maxControlWidth)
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
	line:SetColorTexture(Theme.colors.panelBorder[1], Theme.colors.panelBorder[2], Theme.colors.panelBorder[3], Theme.colors.panelBorder[4] or 1)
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

function Theme.Accent(text)
	return "|c" .. Theme.accentHex .. text .. "|r"
end

-- Truncation ---------------------------------------------------------------------------------

local ELLIPSIS = "..."

-- Cuts plain text (no colour codes) so that measure(result) <= maxWidth, ending in "..." when
-- something was removed. measure(text) returns the width in pixels. UTF-8 safe: whole
-- characters are removed. Returns the text and whether it was cut.
function Theme.Truncate(text, maxWidth, measure)
	if type(text) ~= "string" or maxWidth == nil or measure(text) <= maxWidth then
		return text, false
	end
	local cut = text
	while #cut > 0 do
		local start = #cut
		while start > 1 do
			local byte = cut:byte(start)
			if byte < 0x80 or byte > 0xBF then
				break
			end
			start = start - 1
		end
		cut = cut:sub(1, start - 1)
		if measure(cut .. ELLIPSIS) <= maxWidth then
			return cut .. ELLIPSIS, true
		end
	end
	return ELLIPSIS, true
end

-- At most `lines` lines of wrapped text; the rest is cut. SetMaxLines is only called when present.
function Theme.LimitLines(fontString, lines)
	if fontString.SetMaxLines then
		pcall(fontString.SetMaxLines, fontString, lines)
	end
	return fontString
end

-- One line, no wrapping: text longer than the font string's width ends in "..." instead of
-- spilling onto more lines. SetWordWrap and SetMaxLines are standard FontString methods that
-- are not verified on Forever, so they are called only when present and never fail.
function Theme.SingleLine(fontString)
	if fontString.SetWordWrap then
		pcall(fontString.SetWordWrap, fontString, false)
	end
	if fontString.SetMaxLines then
		pcall(fontString.SetMaxLines, fontString, 1)
	end
	return fontString
end

-- Sets plain text on a font string with a known width, cutting it with "..." when it does not
-- fit (measured with GetStringWidth, so it works even if SingleLine is not honoured). Returns
-- true when the text was cut, so the caller can show the full text in a tooltip.
function Theme.FitText(fontString, text, maxWidth)
	text = text or ""
	local function measure(candidate)
		fontString:SetText(candidate)
		return fontString:GetStringWidth() or 0
	end
	local fitted, cut = Theme.Truncate(text, maxWidth, measure)
	fontString:SetText(fitted)
	return cut
end

-- True when a single-line font string shows less than its full text: it is wider than `width`
-- or the client reports it as truncated (FontString:IsTruncated, used by Blizzard's own UI).
function Theme.IsCut(fontString, width)
	if width and (fontString:GetStringWidth() or 0) > width then
		return true
	end
	if fontString.IsTruncated then
		local ok, cut = pcall(fontString.IsTruncated, fontString)
		return ok and cut == true
	end
	return false
end
