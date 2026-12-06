-- The panel. Each theme gets its own frame, built the first time it's
-- shown; this file stacks the theme's parts top to bottom and keeps them
-- current. A one-second ticker runs only while the panel is open.

local _, ns = ...

local panels = {} -- Theme key -> frame.
local ticker

local function current()
	return panels[ns.Theme().key]
end

local MIN_WIDTH, MAX_WIDTH, MAX_HEIGHT = 280, 900, 1200

-- The top-left corner is saved in UIParent units, so it doesn't move when
-- the panel's scale or size changes.
local function savePosition(frame)
	local left, top = frame:GetLeft(), frame:GetTop()
	if not left or not top then return end
	local scale = frame:GetScale()
	ns.db.window = { left = left * scale, top = top * scale }
end

local function anchorAt(frame, left, top)
	local scale = frame:GetScale()
	frame:ClearAllPoints()
	frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left / scale, top / scale)
end

local function restorePosition(frame)
	local w = ns.db.window
	if w and w.left then
		anchorAt(frame, w.left, w.top)
	elseif w and w.point then -- Saved before 1.0.0 shipped.
		frame:ClearAllPoints()
		frame:SetPoint(w.point, UIParent, w.relPoint or w.point, w.x or 0, w.y or 0)
	else
		frame:ClearAllPoints()
		frame:SetPoint("CENTER", UIParent, "CENTER", 0, 120)
	end
end

local function minWidth(theme)
	return theme.minWidth or MIN_WIDTH
end

-- The size you dragged the panel to, the same in every theme (each keeps to
-- its own minimum width). Width reflows the content;
-- height can grow past the content (the footer stays at the bottom) but
-- never shrinks below it, so nothing is ever cut off.
local function loadSize(frame)
	local size = ns.db.size
	frame.userWidth = size and size.w and math.max(minWidth(frame.theme), math.min(MAX_WIDTH, size.w)) or nil
	frame.userHeight = size and size.h and math.min(MAX_HEIGHT, size.h) or nil
end

local function saveSize(frame)
	ns.db.size = { w = frame.userWidth, h = frame.userHeight }
end

-- Dragging the bottom-right grip resizes the panel the way Blizzard's own
-- resize button does (PanelResizeButtonMixin): the client follows the mouse
-- with StartSizing, and OnSizeChanged clamps and reflows. No OnUpdate.
local function startSizing(f)
	if ns.db.locked then return end
	local scale = f:GetScale()
	anchorAt(f, f:GetLeft() * scale, f:GetTop() * scale) -- The top-left corner stays put.
	-- No further than the screen's right and bottom edges, so the panel never
	-- gets pushed back on screen (it's clamped) and its corner stays put.
	f.maxW = math.min(MAX_WIDTH, UIParent:GetWidth() / scale - f:GetLeft())
	f.maxH = math.min(MAX_HEIGHT, f:GetTop())
	f.sizing = true
	f:StartSizing("BOTTOMRIGHT", true)
end

local function onSizeChanged(f, w, h)
	if not f.sizing or f.reflowing then return end
	f.userWidth = math.max(minWidth(f.theme), math.min(f.maxW, w))
	f.userHeight = math.max(0, math.min(f.maxH, h))
	f.reflowing = true
	f:Refresh() -- Applies the clamped width, and never less height than the content.
	f.reflowing = false
end

local function stopSizing(f)
	if not f.sizing then return end
	f.sizing = false
	f:StopMovingOrSizing()
	-- Remember only as much height as you added past the content.
	if f.userHeight and f.contentHeight and f.userHeight <= f.contentHeight then f.userHeight = nil end
	saveSize(f)
	local scale = f:GetScale()
	anchorAt(f, f:GetLeft() * scale, f:GetTop() * scale) -- Back on our own anchor.
	savePosition(f)
end

local function makeGrip(f)
	local grip = CreateFrame("Button", nil, f)
	local size, inset = f.theme.gripSize or 14, f.theme.gripInset or 2
	grip:SetSize(size, size)
	grip:SetPoint("BOTTOMRIGHT", -inset, inset)
	grip:SetFrameLevel(f:GetFrameLevel() + 20)
	-- The same art as Blizzard's own resize grip (PanelResizeButtonTemplate).
	grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
	grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
	grip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
	grip:SetScript("OnMouseDown", function(_, button)
		if button == "LeftButton" then startSizing(f) end
	end)
	grip:SetScript("OnMouseUp", function() stopSizing(f) end)
	grip:SetScript("OnEnter", function()
		if SetCursor and not ns.db.locked then SetCursor("UI_RESIZE_CURSOR") end
	end)
	grip:SetScript("OnLeave", function()
		if SetCursor then SetCursor(nil) end
	end)
	grip:SetShown(not ns.db.locked)
	return grip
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
	f:SetResizable(true)
	f:SetScript("OnSizeChanged", onSizeChanged)
	f:EnableMouse(true)
	f:RegisterForDrag("LeftButton")
	f:SetScript("OnDragStart", function(self)
		if not ns.db.locked then self:StartMoving() end
	end)
	f:SetScript("OnDragStop", function(self)
		self:StopMovingOrSizing()
		self.besideSettings = nil -- You put it there: it stays when Settings closes.
		savePosition(self)
	end)
	f:Hide()
	theme.Skin(f)
	f.grip = makeGrip(f)
	f.inner = theme.width - theme.pad * 2
	f.slots = theme.Slots(f)
	f.raidsHeader = theme.Section(f, theme.raidsLabel, theme.raidsNote)
	f.altsHeader = theme.altsLabel and theme.Section(f, theme.altsLabel) or nil
	f.matrix = theme.alts == "matrix" and theme.Matrix(f) or nil
	f.empty = theme.Empty(f)
	f.footer = theme.Footer(f)
	f.raidRows, f.altRows = {}, {}
	table.insert(UISpecialFrames, name) -- Esc closes it.

	local y
	local function stack(child, gap, indent)
		y = y - (gap or 0)
		indent = indent or 0
		child:ClearAllPoints()
		child:SetPoint("TOPLEFT", f, "TOPLEFT", theme.pad + indent, y)
		child:SetWidth(f.inner - indent)
		if child.Fit then child:Fit() end -- Headers size to their text.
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
		-- Unless you've sized it yourself, it opens wide enough for its text.
		self:SetWidth(self.userWidth or (theme.NaturalWidth and theme.NaturalWidth() or theme.width))
		self.inner = self:GetWidth() - theme.pad * 2
		self.slots:SetWidth(self.inner)
		y = -(theme.HeaderHeight and theme.HeaderHeight(self) or self.headerHeight)
		-- Every part sizes itself before it's stacked: stack() reads its height.
		self.slots:Update(used, ns.db.cap, now)
		stack(self.slots, 0)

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
				self.empty:SetHeight(math.max(22, ns.UI.FontSize("body") + 10))
				stack(self.empty, 2, theme.emptyIndent)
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

		self.footer:SetWidth(self.inner) -- It lays itself out to fit.
		self.footer:Update(now)
		stack(self.footer, theme.footerGap or 12)
		self.contentHeight = -y + (theme.bottomPad or 12)
		self:SetHeight(math.max(self.contentHeight, self.userHeight or 0))
		-- Pinned to the bottom, under any height you added.
		self.footer:ClearAllPoints()
		self.footer:SetPoint("BOTTOMLEFT", self, "BOTTOMLEFT", theme.pad, theme.bottomPad or 12)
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
		local height = self.slots:GetHeight()
		self.slots:Update(used, ns.db.cap, now)
		-- Its text took another line (or one fewer): everything under it moves.
		if self.slots:GetHeight() ~= height then self:Refresh() end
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
	f:SetScript("OnHide", function(self)
		stopSizing(self) -- Closed mid-drag (Esc).
		if ticker then
			ticker:Cancel()
			ticker = nil
		end
	end)
	return f
end

-- Blizzard's Settings window closes every other window as it opens (it's a
-- "center" UI panel), and sits above them. Our options live there, and you
-- want to see each change as you make it: so while Settings is open the
-- panel sits above it, and beside it rather than under it. That's not
-- saved: when Settings closes, the panel goes back where you put it.
local function relativeScale(frame)
	return frame:GetEffectiveScale() / UIParent:GetEffectiveScale()
end

local function besideSettings(f)
	local s = SettingsPanel
	if not (s and s:IsShown() and f:IsShown()) then return end
	f:SetFrameStrata("DIALOG")
	f:Raise()
	-- Both in UIParent's units.
	local ss, fs = relativeScale(s), relativeScale(f)
	local sl, st, fl, ft = s:GetLeft(), s:GetTop(), f:GetLeft(), f:GetTop()
	if not (sl and st and fl and ft) then return end
	sl, st, fl, ft = sl * ss, st * ss, fl * fs, ft * fs
	local sr, sb = sl + s:GetWidth() * ss, st - s:GetHeight() * ss
	local fw = f:GetWidth() * fs
	local fr, fb = fl + fw, ft - f:GetHeight() * fs
	if fr <= sl or fl >= sr or fb >= st or ft <= sb then return end -- Already clear of it.
	local screen, gap = UIParent:GetWidth(), 8
	local x
	if screen - sr >= fw + gap then
		x = sr + gap -- To its right,
	elseif sl >= fw + gap then
		x = sl - gap - fw -- or its left,
	else
		-- No room either side (common at 1080p: Settings is 920 of about 1365).
		-- Against the left edge, it covers part of the category list, where
		-- ours is already picked, and never the controls you're using.
		x = 0
	end
	f.besideSettings = true
	f:ClearAllPoints()
	f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x / fs, st / fs)
end

local function settingsClosed()
	for _, panel in pairs(panels) do
		panel:SetFrameStrata("MEDIUM")
		if panel.besideSettings then
			panel.besideSettings = nil
			if panel:IsShown() then restorePosition(panel) end
		end
	end
end

local hookedSettings
function ns.ShowPanel()
	if not hookedSettings and SettingsPanel then
		SettingsPanel:HookScript("OnHide", settingsClosed)
		hookedSettings = true
	end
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
	-- Text you haven't sized follows each theme's own sizes.
	ns.UI.ApplyFonts()
	loadSize(f)
	restorePosition(f)
	if f:IsShown() then f:Refresh() else f:Show() end -- OnShow refreshes.
	f:Raise()
	besideSettings(f)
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

-- Scale changed: rescale in place, top-left corner fixed.
function ns.ApplyScale()
	local scale = (ns.db.scale or 100) / 100
	for _, panel in pairs(panels) do
		if panel:IsShown() then
			local left, top = panel:GetLeft(), panel:GetTop()
			if left and top then
				local old = panel:GetScale()
				panel:SetScale(scale)
				anchorAt(panel, left * old, top * old)
				savePosition(panel)
			else
				panel:SetScale(scale)
			end
		end
	end
end

function ns.UpdatePortraits()
	for _, panel in pairs(panels) do
		if panel.UpdatePortrait then panel:UpdatePortrait() end
	end
end

function ns.ApplyLock()
	for _, panel in pairs(panels) do panel.grip:SetShown(not ns.db.locked) end
end

function ns.ResetWindow()
	ns.SetOption("scale", 100)
	ns.db.window = nil -- After the rescale, which saves where the panel is.
	ns.db.size = {}
	for _, panel in pairs(panels) do
		panel.userWidth, panel.userHeight = nil, nil
		if panel:IsShown() then
			restorePosition(panel)
			panel:Refresh()
		end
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
