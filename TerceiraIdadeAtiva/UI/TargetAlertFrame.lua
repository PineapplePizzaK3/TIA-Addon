local _, ns = ...

-- The on-screen message of the enemy target alert: one frame on UIParent that fades in, holds
-- and fades out. Position, size, font, colours, strata, fades and the message text all come
-- from the `alert` section of UI/Layout.lua (checked by UI/LayoutEngine.lua); how long it
-- stays is the "duration" setting. The frame ignores the mouse so it never blocks clicks.
local Theme = ns.Theme

local TargetAlertFrame = {}
ns.TargetAlertFrame = TargetAlertFrame

local frame
local startedAt = 0
local totalSeconds = 0

-- FontString:GetFont / SetFont are unverified on Forever (README); a failure keeps the font
-- object's own size.
local function applyFontSize(fontString, size)
	if not size or size <= 0 or not (fontString.GetFont and fontString.SetFont) then
		return
	end
	local ok = pcall(function()
		local file, _, flags = fontString:GetFont()
		if file then
			fontString:SetFont(file, size, flags)
		end
	end)
	if not ok then
		ns.Debug("Alert font size could not be applied; using the default size.")
	end
end

-- Never wider or taller than the screen (the Layout.lua limits allow up to 1600 x 300).
local SCREEN_MARGIN = 20

local function fittedSize(layout)
	local width, height = layout.width, layout.height
	local ok, screenWidth, screenHeight = pcall(function()
		return UIParent:GetWidth(), UIParent:GetHeight()
	end)
	if ok and type(screenWidth) == "number" and screenWidth > 0 then
		width = math.min(width, math.max(100, screenWidth - 2 * SCREEN_MARGIN))
	end
	if ok and type(screenHeight) == "number" and screenHeight > 0 then
		height = math.min(height, math.max(20, screenHeight - 2 * SCREEN_MARGIN))
	end
	return width, height
end

local baseFontSize

-- The message is one line. If it is wider than the frame its font shrinks (down to a readable
-- minimum) so the name stays whole; FontString:SetFont is unverified on Forever, and if it does
-- not work the single-line text is cut with "..." by the client instead.
local MIN_FONT_SIZE = 12

local function fitText()
	local text = frame.Text
	local room = math.max(20, frame:GetWidth() - 24)
	applyFontSize(text, baseFontSize)
	local width = text:GetStringWidth() or 0
	if width > room and baseFontSize and baseFontSize > 0 then
		applyFontSize(text, math.max(MIN_FONT_SIZE, math.floor(baseFontSize * room / width)))
	end
end

local function build()
	local layout = ns.Layout.settings.alert
	frame = CreateFrame("Frame", ns.Config.ALERT.FRAME_NAME, UIParent, "BackdropTemplate")
	frame:SetSize(fittedSize(layout))
	frame:SetClampedToScreen(true)
	frame:SetPoint(layout.anchor, UIParent, layout.anchor, layout.x, layout.y)
	frame:SetFrameStrata(layout.strata)
	frame:EnableMouse(false)
	if layout.showBackground then
		Theme.ApplyBackdrop(frame, "panel", layout.background, layout.border)
	end

	frame.Text = Theme.SingleLine(Theme.CreateText(frame, layout.font, layout.textColor))
	frame.Text:SetPoint("TOPLEFT", 12, -8)
	frame.Text:SetPoint("BOTTOMRIGHT", -12, 8)
	frame.Text:SetJustifyH("CENTER")
	frame.Text:SetJustifyV("MIDDLE")
	baseFontSize = layout.fontSize
	applyFontSize(frame.Text, baseFontSize)
	frame:Hide()
end

local function alphaAt(elapsed)
	local layout = ns.Layout.settings.alert
	local fadeOutStart = math.max(layout.fadeIn, totalSeconds - layout.fadeOut)
	if layout.fadeIn > 0 and elapsed < layout.fadeIn then
		return elapsed / layout.fadeIn
	end
	if layout.fadeOut > 0 and elapsed > fadeOutStart then
		return math.max(0, (totalSeconds - elapsed) / layout.fadeOut)
	end
	return 1
end

local function onUpdate()
	local elapsed = GetTime() - startedAt
	if elapsed >= totalSeconds then
		TargetAlertFrame.Hide()
		return
	end
	frame:SetAlpha(alphaAt(elapsed))
end

-- Shows `text` for `seconds` (fades included). A new message replaces the current one.
function TargetAlertFrame.Show(text, seconds)
	if not frame and not ns.SafeCall("creating the alert message", build) then
		frame = nil
		return false
	end
	frame.Text:SetText(text)
	fitText()
	startedAt = GetTime()
	totalSeconds = math.max(0.5, tonumber(seconds) or 4)
	frame:SetAlpha(alphaAt(0))
	frame:SetScript("OnUpdate", onUpdate)
	frame:Show()
	return true
end

function TargetAlertFrame.Hide()
	if frame then
		frame:SetScript("OnUpdate", nil)
		frame:Hide()
	end
end

function TargetAlertFrame.IsShown()
	return frame ~= nil and frame:IsShown()
end

function TargetAlertFrame.GetText()
	return frame and frame.Text:GetText() or nil
end

-- The frame itself, once it exists (used by tests).
function TargetAlertFrame.GetFrame()
	return frame
end
