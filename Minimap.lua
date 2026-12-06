-- The minimap button (LibDBIcon), the data broker feed for Titan or
-- ChocolateBar, and the summary tooltip they share with the addon
-- compartment. The button shows how many entries you have left.

local _, ns = ...

local LDB = LibStub("LibDataBroker-1.1")
local DBIcon = LibStub("LibDBIcon-1.0")
local UI = ns.UI

local broker, button, badge, spin
local tooltipTicker, tooltipOwner

local function fillTooltip(tt)
	local now = ns.Now()
	local used = ns.Used(now)
	local cap = ns.db.cap
	tt:ClearLines()
	tt:AddLine(ns.SHORT)
	local capped = #used >= cap
	local r, g, b = 1, 1, 1
	if capped then r, g, b = 1, 0.45, 0.35 end
	tt:AddDoubleLine("Instances this hour", ("%d / %d"):format(#used, cap), 1, 0.82, 0, r, g, b)
	if #used > 0 then
		tt:AddDoubleLine("Next free", ns.Clock(used[1].t + ns.HOUR - now), 1, 0.82, 0, 1, 1, 1)
	end
	local mine = ns.SavedFor(ns.Me(), now)
	if #mine > 0 then
		tt:AddLine(" ")
		for _, lock in ipairs(mine) do
			local done = lock.killed >= lock.total
			local progress = done and "Cleared" or ("%d/%d"):format(lock.killed, lock.total)
			if done then r, g, b = 0.12, 1, 0 else r, g, b = 1, 1, 1 end
			tt:AddDoubleLine(lock.name, progress .. " · " .. ns.Duration(lock.expires - now), 0.75, 0.75, 0.75, r, g, b)
		end
	end
	tt:AddLine(" ")
	tt:AddLine("Left-click: open   Right-click: options", 0.12, 1, 0)
	tt:Show()
end

function ns.ShowTooltip(tt, owner, anchor)
	if not ns.db.tooltips then return end
	tt:SetOwner(owner, anchor or "ANCHOR_LEFT")
	fillTooltip(tt)
	tooltipOwner = owner
	if tooltipTicker then tooltipTicker:Cancel() end
	tooltipTicker = C_Timer.NewTicker(1, function()
		if tt:IsShown() and tt:IsOwned(tooltipOwner) then
			fillTooltip(tt)
		else
			tooltipTicker:Cancel()
			tooltipTicker = nil
		end
	end)
end

function ns.HideTooltip(tt)
	if tooltipTicker then
		tooltipTicker:Cancel()
		tooltipTicker = nil
	end
	tt:Hide()
end

-- Keep the button and broker text in step with the count and theme.
function ns.UpdateMinimap()
	if not broker then return end
	local left, cap = ns.Left(), ns.db.cap
	local theme = ns.Theme()
	broker.text = ("%d/%d"):format(left, cap)
	local icon, coords = ns.ThemeIcon()
	if broker.iconCoords ~= coords then broker.iconCoords = coords end
	if broker.icon ~= icon then broker.icon = icon end
	if not button then return end
	badge:SetText(left)
	if left == 0 then
		badge:SetTextColor(UI.RGB("ff6a55"))
	else
		badge:SetTextColor(1, 1, 1)
	end
	button.icon:SetDesaturated(left == 0)
	if theme.spinIcon and left > 0 then
		if not spin:IsPlaying() then spin:Play() end
	else
		spin:Stop()
	end
end

function ns.SetMinimapButton(on)
	ns.db.minimapButton = on and true or false
	ns.db.minimap.hide = not ns.db.minimapButton
	if ns.db.minimapButton then
		DBIcon:Show(ns.NAME)
	else
		DBIcon:Hide(ns.NAME)
	end
end

local function decorate()
	button = DBIcon:GetMinimapButton(ns.NAME)
	if not button then return end
	badge = button:CreateFontString(nil, "OVERLAY")
	badge:SetFont(UI.FONTS.narrow, 12, "OUTLINE")
	badge:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -2, 3)
	spin = button.icon:CreateAnimationGroup()
	local rotation = spin:CreateAnimation("Rotation")
	rotation:SetDegrees(-360)
	rotation:SetDuration(10)
	spin:SetLooping("REPEAT")
end

ns.OnLoad(function()
	ns.db.minimap.hide = not ns.db.minimapButton
	broker = LDB:NewDataObject(ns.NAME, {
		type = "data source",
		label = ns.SHORT,
		text = "",
		icon = (ns.ThemeIcon()),
		iconCoords = select(2, ns.ThemeIcon()),
		OnClick = function(_, mouseButton)
			if mouseButton == "RightButton" then
				ns.OpenOptions()
			else
				ns.TogglePanel()
			end
		end,
		OnEnter = function(self)
			local x = self:GetCenter()
			local anchor = x and x > UIParent:GetWidth() / 2 and "ANCHOR_LEFT" or "ANCHOR_RIGHT"
			ns.ShowTooltip(GameTooltip, self, anchor)
		end,
		OnLeave = function() ns.HideTooltip(GameTooltip) end,
	})
	DBIcon:Register(ns.NAME, broker, ns.db.minimap)
	decorate()
	ns.UpdateMinimap()
end)

ns.OnChanged(function() ns.UpdateMinimap() end)
