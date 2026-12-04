local _, ns = ...

-- Minimap quick access, two entries that open the same window:
--  1. The addon compartment entry (the minimap list of addons). It comes from the TOC lines
--     IconTexture and AddonCompartmentFunc* and calls the three global functions at the end of
--     this file. Blizzard registers it once at PLAYER_ENTERING_WORLD (README section 15).
--  2. A square flat button on the minimap, built here without libraries. Left click toggles the
--     window, right click opens the Settings page, dragging moves it around the minimap.
-- Size, border, icon, default angle and distance come from the `minimap` section of
-- UI/Layout.lua; hidden state and angle are saved in ns.db.settings.minimap (Services/MinimapIcon.lua).
-- Every game call is guarded: a missing Minimap frame only means the button is not shown.
local Config = ns.Config
local Theme = ns.Theme
local MinimapIcon = ns.MinimapIcon

local MinimapButton = {}
ns.MinimapButton = MinimapButton

local CLICK_GUARD_SECONDS = 0.1

local button
local dragging = false
local unavailable

-- Tooltip ---------------------------------------------------------------------------------------------

-- Shared by the button and the compartment entry. `owner` is the frame the tooltip hangs from.
local function showTooltip(owner, anchor)
	if not (GameTooltip and owner) then
		return
	end
	local colors = Theme.colors
	GameTooltip:SetOwner(owner, anchor or "ANCHOR_LEFT")
	GameTooltip:SetText(Config.DISPLAY_NAME, 1, 1, 1, 1, true)
	GameTooltip:AddLine("Version " .. tostring(ns.version), colors.textMuted[1], colors.textMuted[2], colors.textMuted[3], true)
	for _, line in ipairs({
		"Left-click: open or close the window.",
		"Right-click: open the Settings page.",
	}) do
		GameTooltip:AddLine(line, colors.text[1], colors.text[2], colors.text[3], true)
	end
	if owner == button then
		GameTooltip:AddLine("Drag: move around the minimap.", colors.text[1], colors.text[2], colors.text[3], true)
	end
	GameTooltip:Show()
end

local function hideTooltip()
	if GameTooltip then
		GameTooltip:Hide()
	end
end

-- Actions ---------------------------------------------------------------------------------------------

local function leftClick()
	ns.MainWindow.Toggle()
end

local function rightClick()
	ns.MainWindow.OpenTab(Config.MINIMAP.RIGHT_CLICK_TAB)
end

-- Position ----------------------------------------------------------------------------------------------

local function minimapWidth()
	local ok, width = pcall(Minimap.GetWidth, Minimap)
	return ok and width or nil
end

local function place()
	local x, y = MinimapIcon.OffsetFor(MinimapIcon.Get().angle, MinimapIcon.RadiusFor(minimapWidth()))
	button:ClearAllPoints()
	button:SetPoint("CENTER", Minimap, "CENTER", x, y)
end

-- Angle of the mouse pointer around the minimap centre, or nil when the game does not say.
local function cursorAngle()
	if type(GetCursorPosition) ~= "function" then
		return nil
	end
	local ok, angle = pcall(function()
		local cursorX, cursorY = GetCursorPosition()
		local centerX, centerY = Minimap:GetCenter()
		local scale = Minimap:GetEffectiveScale()
		if not (cursorX and cursorY and centerX and centerY and scale and scale > 0) then
			return nil
		end
		return MinimapIcon.AngleFromPoint(cursorX / scale, cursorY / scale, centerX, centerY)
	end)
	return ok and angle or nil
end

local function dragUpdate()
	local angle = cursorAngle()
	if angle then
		MinimapIcon.SetAngle(angle)
		place()
	end
end

local function startDrag()
	dragging = true
	hideTooltip()
	button:SetScript("OnUpdate", dragUpdate)
end

-- The game may still send a click when the mouse is released after a drag; `dragging` stays true
-- for a moment so that click is ignored.
local function stopDrag()
	button:SetScript("OnUpdate", nil)
	dragUpdate()
	C_Timer.After(CLICK_GUARD_SECONDS, function()
		dragging = false
	end)
end

-- Building ----------------------------------------------------------------------------------------------

-- Icon colour: removes the icon's own colours (Texture:SetDesaturated, used by Blizzard_Communities)
-- and tints what is left with the iconColor token (black by default). Both calls are guarded.
local function tintIcon(texture, layout)
	if layout.iconDesaturate and texture.SetDesaturated then
		if not pcall(texture.SetDesaturated, texture, true) then
			ns.Debug("Minimap button: the icon could not be desaturated.")
		end
	end
	local tint = layout.iconColor
	if not pcall(texture.SetVertexColor, texture, tint[1], tint[2], tint[3], tint[4]) then
		ns.Debug("Minimap button: the icon colour could not be applied.")
	end
end

local function build()
	local layout = ns.Layout.settings.minimap
	local border = layout.borderWidth
	local frame = CreateFrame("Button", Config.MINIMAP.BUTTON_NAME, Minimap)
	frame:SetSize(layout.size, layout.size)
	frame:SetFrameStrata(layout.strata)
	frame:SetFrameLevel(layout.frameLevel)
	frame:SetClampedToScreen(true)
	frame:RegisterForClicks("AnyUp")
	frame:RegisterForDrag("LeftButton")

	frame.Ring = frame:CreateTexture(nil, "BACKGROUND")
	frame.Ring:SetAllPoints()
	local ring = layout.borderColor
	frame.Ring:SetColorTexture(ring[1], ring[2], ring[3], ring[4])

	frame.Disc = frame:CreateTexture(nil, "BORDER")
	frame.Disc:SetPoint("TOPLEFT", border, -border)
	frame.Disc:SetPoint("BOTTOMRIGHT", -border, border)
	local disc = layout.backgroundColor
	frame.Disc:SetColorTexture(disc[1], disc[2], disc[3], disc[4])

	frame.Icon = frame:CreateTexture(nil, "ARTWORK")
	frame.Icon:SetSize(layout.iconSize, layout.iconSize)
	frame.Icon:SetPoint("CENTER", 0, 0)
	frame.Icon:SetTexture(layout.icon)
	frame.Icon:SetTexCoord(layout.iconTrim, 1 - layout.iconTrim, layout.iconTrim, 1 - layout.iconTrim)
	tintIcon(frame.Icon, layout)

	frame.Highlight = frame:CreateTexture(nil, "HIGHLIGHT")
	frame.Highlight:SetAllPoints()
	local highlight = layout.highlightColor
	frame.Highlight:SetColorTexture(highlight[1], highlight[2], highlight[3], highlight[4])

	frame:SetScript("OnClick", function(_, mouseButton)
		if dragging then
			return
		end
		if mouseButton == "RightButton" then
			ns.SafeCall("minimap button right click", rightClick)
		else
			ns.SafeCall("minimap button click", leftClick)
		end
	end)
	frame:SetScript("OnEnter", function(self)
		if not dragging then
			ns.SafeCall("minimap button tooltip", showTooltip, self)
		end
	end)
	frame:SetScript("OnLeave", hideTooltip)
	frame:SetScript("OnMouseDown", function(self)
		self.Icon:ClearAllPoints()
		self.Icon:SetPoint("CENTER", 1, -1)
	end)
	frame:SetScript("OnMouseUp", function(self)
		self.Icon:ClearAllPoints()
		self.Icon:SetPoint("CENTER", 0, 0)
	end)
	frame:SetScript("OnDragStart", function()
		ns.SafeCall("minimap button drag", startDrag)
	end)
	frame:SetScript("OnDragStop", function()
		ns.SafeCall("minimap button drag", stopDrag)
	end)

	button = frame
end

-- Creates the button on first use, then shows, moves or hides it to match the saved settings.
function MinimapButton.Refresh()
	if MinimapIcon.IsHidden() then
		if button then
			button:Hide()
		end
		return
	end
	if not button then
		if type(Minimap) ~= "table" then
			unavailable = "Minimap frame missing"
			return
		end
		if not ns.SafeCall("creating the minimap button", build) then
			button = nil
			unavailable = "creation failed"
			return
		end
		unavailable = nil
	end
	place()
	button:Show()
end

-- Applies a change made in the Settings tab or with /tia minimap.
function MinimapButton.SetHidden(hide)
	local ok, reason = MinimapIcon.SetHidden(hide)
	if ok then
		MinimapButton.Refresh()
	end
	return ok, reason
end

function MinimapButton.Reset()
	local ok, reason = MinimapIcon.Reset()
	if ok then
		MinimapButton.Refresh()
	end
	return ok, reason
end

function MinimapButton.GetFrame()
	return button
end

function MinimapButton.State()
	if button then
		return button:IsShown() and "button shown" or "button hidden"
	end
	return unavailable and ("button not created (" .. unavailable .. ")") or "button not created yet"
end

ns.On("PLAYER_LOGIN", MinimapButton.Refresh)
-- The minimap can change size or scale when the interface reloads; keep the button on its edge.
ns.On("PLAYER_ENTERING_WORLD", function()
	if button then
		MinimapButton.Refresh()
	end
end)

-- Addon compartment entry ---------------------------------------------------------------------------------
-- Globals named by the TOC: AddonCompartmentFunc, AddonCompartmentFuncOnEnter and
-- AddonCompartmentFuncOnLeave. Blizzard calls them as (addonName, buttonName) and
-- (addonName, menuButtonFrame) (Blizzard_Minimap/Camelot AddonCompartment.lua).

function TerceiraIdadeAtiva_OnCompartmentClick(_, buttonName)
	if not ns.MainWindow then
		return
	end
	if buttonName == "RightButton" then
		ns.SafeCall("addon compartment right click", rightClick)
	else
		ns.SafeCall("addon compartment click", leftClick)
	end
end

function TerceiraIdadeAtiva_OnCompartmentEnter(_, menuButtonFrame)
	ns.SafeCall("addon compartment tooltip", showTooltip, menuButtonFrame, "ANCHOR_LEFT")
end

function TerceiraIdadeAtiva_OnCompartmentLeave()
	hideTooltip()
end
