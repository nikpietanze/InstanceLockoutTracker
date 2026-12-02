-- The panel. Each theme gets its own frame, built the first time it's
-- shown; this file stacks the theme's parts top to bottom and keeps them
-- current. A one-second ticker runs only while the panel is open.

local _, ns = ...

local panels = {} -- Theme key -> frame.
local ticker

local function current()
	return panels[ns.Theme().key]
end

local function savePosition(frame)
	local point, _, relPoint, x, y = frame:GetPoint()
	ns.db.window = { point = point, relPoint = relPoint, x = x, y = y }
end

local function restorePosition(frame)
	frame:ClearAllPoints()
	local w = ns.db.window
	if w and w.point then
		frame:SetPoint(w.point, UIParent, w.relPoint or w.point, w.x or 0, w.y or 0)
	else
		frame:SetPoint("CENTER", UIParent, "CENTER", 0, 120)
	end
end

-- Raids to list for you: your lockouts, then raids you're not saved to.
local function raidList(mine)
	local list, seen = {}, {}
	for _, lock in ipairs(mine) do
		list[#list + 1] = lock
		seen[lock.name] = true
	end
	for _, name in ipairs(ns.KnownRaids()) do
		if not seen[name] then
			list[#list + 1] = { name = name, unsaved = true }
		end
	end
	return list
end

local function build(theme)
	local name = "InstanceLockoutTrackerPanel" .. theme.label
	local f = CreateFrame("Frame", name, UIParent, theme.template)
	f.theme = theme
	f:SetSize(theme.width, 200)
	f:SetFrameStrata("MEDIUM")
	f:SetToplevel(true)
	f:SetClampedToScreen(true)
	f:SetMovable(true)
	f:EnableMouse(true)
	f:RegisterForDrag("LeftButton")
	f:SetScript("OnDragStart", function(self) self:StartMoving() end)
	f:SetScript("OnDragStop", function(self)
		self:StopMovingOrSizing()
		savePosition(self)
	end)
	f:Hide()
	theme.Skin(f)
	f.inner = theme.width - theme.pad * 2
	f.slots = theme.Slots(f)
	f.slots:SetWidth(f.inner)
	f.raidsHeader = theme.Section(f, theme.raidsLabel, theme.raidsNote)
	f.altsHeader = theme.altsLabel and theme.Section(f, theme.altsLabel) or nil
	f.matrix = theme.alts == "matrix" and theme.Matrix(f) or nil
	f.empty = theme.Empty(f)
	f.footer = theme.Footer(f)
	f.raidRows, f.altRows = {}, {}
	table.insert(UISpecialFrames, name) -- Esc closes it.

	local y
	local function stack(child, gap)
		y = y - (gap or 0)
		child:ClearAllPoints()
		child:SetPoint("TOPLEFT", f, "TOPLEFT", theme.pad, y)
		child:SetWidth(f.inner)
		child:Show()
		y = y - child:GetHeight()
	end

	local function rows(pool, make, items, set, gap)
		for i, item in ipairs(items) do
			local row = pool[i]
			if not row then
				row = make(f)
				pool[i] = row
			end
			row:SetWidth(f.inner)
			set(row, item)
			stack(row, i == 1 and gap or 0)
		end
		for i = #items + 1, #pool do pool[i]:Hide() end
	end

	function f:Refresh()
		local now = ns.Now()
		local used = ns.Used(now)
		self.usedCount = #used
		self.ticks = 0
		y = -self.headerHeight
		stack(self.slots, 0)
		self.slots:Update(used, ns.db.cap, now)

		local chars = ns.Characters(now)
		stack(self.raidsHeader, 6)
		self.empty:Hide()
		if self.matrix then
			self.matrix:SetWidth(self.inner)
			self.matrix:Set(chars, ns.KnownRaids(), now)
			stack(self.matrix, 2)
		else
			local list = raidList(chars[1].saved)
			if #list == 0 then
				self.empty:SetText("No raid lockouts this week.")
				self.empty:SetJustifyH("LEFT")
				self.empty:SetHeight(22)
				stack(self.empty, 2)
			end
			rows(self.raidRows, theme.RaidRow, list, function(row, lock) row:Set(lock, now) end, 2)
			local alts = {}
			for i = 2, #chars do alts[#alts + 1] = chars[i] end
			if #alts > 0 then
				stack(self.altsHeader, 8)
			else
				self.altsHeader:Hide()
			end
			rows(self.altRows, theme.AltRow, alts, function(row, item) row:Set(item) end, 4)
		end

		stack(self.footer, theme.footerGap or 12)
		self.footer:Update(now)
		self:SetHeight(-y + (theme.bottomPad or 12))
	end

	-- Once a second: just the clocks, unless an entry ran out.
	function f:Tick()
		local now = ns.Now()
		local used = ns.Used(now)
		self.ticks = (self.ticks or 0) + 1
		if #used ~= self.usedCount or self.ticks >= 60 then
			self:Refresh()
			return
		end
		self.slots:Update(used, ns.db.cap, now)
	end

	f:SetScript("OnShow", function(self)
		self:Refresh()
		ns.RequestSaved()
		if not ticker then
			ticker = C_Timer.NewTicker(1, function()
				local panel = current()
				if panel and panel:IsShown() then panel:Tick() end
			end)
		end
	end)
	f:SetScript("OnHide", function()
		if ticker then
			ticker:Cancel()
			ticker = nil
		end
	end)
	return f
end

function ns.ShowPanel()
	local theme = ns.Theme()
	for key, panel in pairs(panels) do
		if key ~= theme.key then panel:Hide() end
	end
	local f = panels[theme.key]
	if not f then
		f = build(theme)
		panels[theme.key] = f
	end
	f:SetScale((ns.db.scale or 100) / 100)
	restorePosition(f)
	f:Show()
	f:Raise()
end

function ns.HidePanel()
	for _, panel in pairs(panels) do panel:Hide() end
end

function ns.IsPanelShown()
	local f = current()
	return f and f:IsShown() or false
end

function ns.TogglePanel()
	if ns.IsPanelShown() then
		ns.HidePanel()
	else
		ns.ShowPanel()
	end
end

-- Theme or scale changed: reopen in the new look if it was open.
function ns.ApplyLook()
	local open = false
	for _, panel in pairs(panels) do
		if panel:IsShown() then open = true end
	end
	ns.HidePanel()
	if open then ns.ShowPanel() end
	if ns.UpdateMinimap then ns.UpdateMinimap() end
end

-- key: a theme key, or nil to move to the next one.
function ns.SetTheme(key)
	if key and not ns.Themes[key] then
		ns.Print(("No theme called %q. Try %s."):format(key, table.concat(ns.THEME_ORDER, ", ")))
		return
	end
	if not key then
		for i, k in ipairs(ns.THEME_ORDER) do
			if k == ns.db.theme then
				key = ns.THEME_ORDER[i % #ns.THEME_ORDER + 1]
				break
			end
		end
		key = key or ns.THEME_ORDER[1]
	end
	ns.SetOption("theme", key)
	ns.Print(("Theme: %s."):format(ns.Themes[key].label))
end

ns.OnChanged(function()
	local f = current()
	if f and f:IsShown() then f:Refresh() end
end)
