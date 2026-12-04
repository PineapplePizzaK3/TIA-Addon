local _, ns = ...

-- Small reminder shown to the officer who runs a recruitment session when a message is due.
-- The click on "Send" is what lets the game post to the channel (see README section 6.1).
local Theme = ns.Theme
local Components = ns.Components
local colors = Theme.colors

local Prompt = {}
ns.RecruitPrompt = Prompt

local frame

local function create()
	frame = CreateFrame("Frame", "TerceiraIdadeAtivaRecruitPrompt", UIParent, "BackdropTemplate")
	frame:SetSize(360, 128)
	frame:SetPoint("TOP", UIParent, "TOP", 0, -140)
	frame:SetFrameStrata("DIALOG")
	frame:SetClampedToScreen(true)
	frame:SetMovable(true)
	frame:EnableMouse(true)
	frame:RegisterForDrag("LeftButton")
	frame:SetScript("OnDragStart", function(self)
		self:StartMoving()
	end)
	frame:SetScript("OnDragStop", function(self)
		self:StopMovingOrSizing()
	end)
	frame:Hide()
	Theme.ApplyBackdrop(frame, "window", colors.background)

	frame.Title = Theme.SingleLine(Theme.CreateText(frame, Theme.fonts.normal, colors.accent))
	frame.Title:SetPoint("TOPLEFT", 12, -10)
	frame.Title:SetPoint("RIGHT", frame, "RIGHT", -12, 0)
	frame.Title:SetJustifyH("LEFT")
	frame.Title:SetText("Recruitment message due")

	frame.Text = Theme.CreateText(frame, Theme.fonts.small, colors.text)
	frame.Text:SetPoint("TOPLEFT", frame.Title, "BOTTOMLEFT", 0, -6)
	frame.Text:SetPoint("RIGHT", frame, "RIGHT", -12, 0)
	frame.Text:SetJustifyH("LEFT")
	frame.Text:SetJustifyV("TOP")
	frame.Text:SetHeight(42)
	Theme.LimitLines(frame.Text, 3)

	frame.Send = Components.CreateButton(frame, "Send", { width = 100 })
	frame.Send:SetPoint("BOTTOMLEFT", 12, 12)
	frame.Send.onClick = function()
		local ok, reason = ns.Recruitment.Send()
		if not ok then
			ns.Warn("Recruitment: %s", tostring(reason))
		end
	end
	frame.Skip = Components.CreateButton(frame, "Skip", { width = 70 })
	frame.Skip:SetPoint("LEFT", frame.Send, "RIGHT", 6, 0)
	frame.Skip.onClick = function()
		ns.Recruitment.Skip()
	end
	frame.Open = Components.CreateButton(frame, "Open Guild Hub", { width = 120 })
	frame.Open:SetPoint("BOTTOMRIGHT", -12, 12)
	frame.Open.onClick = function()
		ns.MainWindow.Show()
		ns.Navigation.Show("recruitment")
	end
	C_Timer.NewTicker(2, function()
		if frame:IsShown() then
			ns.SafeCall("recruitment prompt", Prompt.Update)
		end
	end)
end

function Prompt.Update()
	local pending = ns.Recruitment.GetPending()
	if not pending then
		if frame then
			frame:Hide()
		end
		return
	end
	if not frame then
		create()
	end
	frame.Text:SetText(ns.Util.Truncate(pending.text, 150))
	local ok, reason = ns.Recruitment.CanSend(pending.text)
	frame.Send:SetDisabledState(not ok, reason)
	frame:Show()
end

ns.Recruitment.Subscribe(function()
	ns.SafeCall("recruitment prompt", Prompt.Update)
end)
