-- The four looks. Each theme builds the same parts (a skin, the hourly
-- slots, section headers, raid rows, alt rows or a matrix, and a footer);
-- Panel.lua stacks them. The first three are drawn from the textures in
-- Media/ and the client's fonts, tinted here; Blizzard uses the game's own.

local _, ns = ...

local HOUR = ns.HOUR
local MEDIA = ns.MEDIA
local UI = {}
ns.UI = UI

-- Morpheus and Friz have no CJK or Korean glyphs; those clients use their own font everywhere.
local WESTERN = { enUS = true, enGB = true, deDE = true, frFR = true, esES = true, esMX = true, itIT = true,
	ptBR = true, ruRU = true }
local western = WESTERN[GetLocale and GetLocale() or "enUS"]
local cyrillic = GetLocale and GetLocale() == "ruRU"
UI.FONTS = {
	friz = western and (cyrillic and "Fonts\\FRIZQT___CYR.TTF" or "Fonts\\FRIZQT__.TTF") or STANDARD_TEXT_FONT,
	morpheus = western and (cyrillic and "Fonts\\MORPHEUS_CYR.TTF" or "Fonts\\MORPHEUS.ttf") or STANDARD_TEXT_FONT,
	narrow = western and "Fonts\\ARIALN.TTF" or STANDARD_TEXT_FONT,
}

-- "8fb8ff" -> 0.56, 0.72, 1
function UI.RGB(hex, alpha)
	local r, g, b = tonumber(hex:sub(1, 2), 16), tonumber(hex:sub(3, 4), 16), tonumber(hex:sub(5, 6), 16)
	return r / 255, g / 255, b / 255, alpha or 1
end

function UI.Hex(hex, text)
	return "|cff" .. hex .. text .. "|r"
end

-- Text comes in four roles, each with its own size in points:
--   title    the panel's name
--   heading  section headers and column labels
--   body     the rows: dungeon and raid names, characters, the main readout
--   detail   everything secondary: times, summaries, notes, text in bars, the footer
-- Each theme sets its own sizes (theme.fonts); the Text options override
-- them one role at a time (db.fontSizes). Numbers drawn inside artwork (the
-- dial, portal and hourglass timers) are sized to their art and stay put.
UI.ROLES = { "title", "heading", "body", "detail" }
UI.ROLE_RANGE = { title = { 10, 20 }, heading = { 9, 18 }, body = { 9, 18 }, detail = { 8, 16 } }

function UI.FontSize(role)
	local chosen = ns.db and ns.db.fontSizes and ns.db.fontSizes[role]
	return chosen or ns.Theme().fonts[role]
end

-- Every font string the panels make, so a size change reaches them all in
-- place. Each keeps its font in fs.base: { file, flags, role or size }, plus
-- the Blizzard font object it was styled from, if any.
UI.fontStrings = {}

-- Only ever SetFont: it changes the face and size and nothing else. (A font
-- object would also reset the string's alignment and colour.)
local function applySize(fs)
	local base = fs.base
	local size = base.role and UI.FontSize(base.role) or base.size
	if base.file and size then fs:SetFont(base.file, size, base.flags) end
end

local function track(fs, base)
	if not fs.base then UI.fontStrings[#UI.fontStrings + 1] = fs end
	fs.base = base
	applySize(fs)
end

-- Style a string from a Blizzard font object (GameFontNormal and friends):
-- the game's face, colour and shadow, at a role's size. Set once, and again
-- only when the style changes (a row going grey); the role carries over.
function UI.SetFontObject(fs, object, role)
	role = role or (fs.base and fs.base.role)
	if fs.base and fs.base.object == object and fs.base.role == role then return end
	-- A font object brings its own alignment too; the string keeps its own.
	local justifyH, justifyV
	if fs.base then justifyH, justifyV = fs:GetJustifyH(), fs:GetJustifyV() end
	fs:SetFontObject(object)
	if justifyH then
		fs:SetJustifyH(justifyH)
		fs:SetJustifyV(justifyV)
	end
	local file, size, flags = fs:GetFont()
	track(fs, { object = object, role = role, file = file, flags = flags, size = not role and size or nil })
end

-- Move a font string to another role (a reused cell that's now a header).
function UI.SetRole(fs, role)
	if fs.base.role == role then return end
	fs.base.role = role
	applySize(fs)
end

function UI.ApplyFonts()
	for _, fs in ipairs(UI.fontStrings) do applySize(fs) end
	ns.Changed() -- Rows resize to their new text.
end

-- size: a role name, or a number for text that's part of the artwork.
function UI.Text(parent, font, size, hex, flags, layer)
	local fs = parent:CreateFontString(nil, layer or "OVERLAY")
	local role = type(size) == "string" and size or nil
	track(fs, { file = UI.FONTS[font] or font, size = not role and size or nil, role = role, flags = flags or "" })
	if hex then fs:SetTextColor(UI.RGB(hex)) end
	fs:SetWordWrap(false)
	fs:SetJustifyV("MIDDLE")
	return fs
end

-- How wide the text is at its size, before any truncation.
function UI.TextWidth(fs)
	return fs.GetUnboundedStringWidth and fs:GetUnboundedStringWidth() or fs:GetStringWidth()
end

-- One line if it fits the width, else broken at its " · " onto two.
-- Returns how many lines it took.
function UI.SetFittedText(fs, text, width)
	fs:SetText(text)
	if UI.TextWidth(fs) <= width or not text:find(" · ") then return 1 end
	fs:SetText((text:gsub(" · ", "\n", 1)))
	return 2
end

function UI.Tex(parent, file, layer, hex, alpha, sublevel)
	local tex = parent:CreateTexture(nil, layer or "ARTWORK", nil, sublevel)
	tex:SetTexture(MEDIA .. file)
	if hex then tex:SetVertexColor(UI.RGB(hex, alpha)) end
	return tex
end

function UI.Rect(parent, hex, alpha, layer, sublevel)
	local tex = parent:CreateTexture(nil, layer or "BACKGROUND", nil, sublevel)
	tex:SetColorTexture(UI.RGB(hex, alpha))
	return tex
end

function UI.Gradient(tex, orientation, fromHex, fromAlpha, toHex, toAlpha)
	tex:SetColorTexture(1, 1, 1, 1)
	tex:SetGradient(orientation, CreateColor(UI.RGB(fromHex, fromAlpha)), CreateColor(UI.RGB(toHex, toAlpha)))
end

-- A 1px frame around a region, `inset` pixels in from its edge.
function UI.Border(frame, hex, alpha, inset, layer)
	inset = inset or 0
	local function edge(p1, p2, w, h)
		local t = UI.Rect(frame, hex, alpha, layer or "BORDER")
		t:SetPoint(p1, frame, p1, (p1:find("LEFT") and inset or -inset), (p1:find("TOP") and -inset or inset))
		t:SetPoint(p2, frame, p2, (p2:find("LEFT") and inset or -inset), (p2:find("TOP") and -inset or inset))
		if w then t:SetWidth(w) end
		if h then t:SetHeight(h) end
		return t
	end
	edge("TOPLEFT", "TOPRIGHT", nil, 1)
	edge("BOTTOMLEFT", "BOTTOMRIGHT", nil, 1)
	edge("TOPLEFT", "BOTTOMLEFT", 1, nil)
	edge("TOPRIGHT", "BOTTOMRIGHT", 1, nil)
end

-- A soft drop shadow behind a panel, like CSS box-shadow: 0 <drop>px 40px
-- black. Media/Shadow is a blurred square 60px in from its edges; its
-- 120px corners are drawn as they are and the strips between them stretch,
-- so it fits any size. The middle is under the panel, so it isn't drawn.
function UI.Shadow(frame, drop, alpha)
	local SIZE, REACH, CORNER = 256, 60, 120
	local c, m = CORNER / SIZE, 1 - CORNER / SIZE
	local function piece(...)
		local t = frame:CreateTexture(nil, "BACKGROUND", nil, -8)
		t:SetTexture(MEDIA .. "Shadow")
		t:SetVertexColor(0, 0, 0, alpha)
		t:SetTexCoord(...)
		return t
	end
	local tl, tr, bl, br = piece(0, c, 0, c), piece(m, 1, 0, c), piece(0, c, m, 1), piece(m, 1, m, 1)
	for _, corner in ipairs({ tl, tr, bl, br }) do corner:SetSize(CORNER, CORNER) end
	tl:SetPoint("TOPLEFT", frame, "TOPLEFT", -REACH, REACH - drop)
	tr:SetPoint("TOPRIGHT", frame, "TOPRIGHT", REACH, REACH - drop)
	bl:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", -REACH, -REACH - drop)
	br:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", REACH, -REACH - drop)
	-- Each strip runs between two corners' inner edges.
	local function strip(a, pointA, b, pointB, ...)
		local t = piece(...)
		t:SetPoint("TOPLEFT", a, pointA)
		t:SetPoint("BOTTOMRIGHT", b, pointB)
	end
	strip(tl, "TOPRIGHT", tr, "BOTTOMLEFT", c, m, 0, c) -- Top.
	strip(bl, "TOPRIGHT", br, "BOTTOMLEFT", c, m, m, 1) -- Bottom.
	strip(tl, "BOTTOMLEFT", bl, "TOPRIGHT", 0, c, c, m) -- Left.
	strip(tr, "BOTTOMLEFT", br, "TOPRIGHT", m, 1, c, m) -- Right.
end

function UI.ClassHex(class)
	local color = class and (C_ClassColor and C_ClassColor.GetClassColor(class) or RAID_CLASS_COLORS and RAID_CLASS_COLORS[class])
	if color and color.GenerateHexColor then return color:GenerateHexColor():sub(3) end
	if color and color.r then return ("%02x%02x%02x"):format(color.r * 255, color.g * 255, color.b * 255) end
	return "ffffff"
end

-- "Hyjal 5/5 · Barrow 2/4"
function UI.AltSummary(saved)
	local parts = {}
	for _, lock in ipairs(saved) do
		parts[#parts + 1] = ("%s %d/%d"):format(ns.ShortName(lock.name), lock.killed, lock.total)
	end
	return table.concat(parts, " · ")
end

local function container(parent, height)
	local f = CreateFrame("Frame", nil, parent)
	f:SetHeight(height)
	return f
end

-- Portals and Sandglass raid rows: the name on top, bosses under it.
local function raidRowHeights(unsaved)
	local body, detail = UI.FontSize("body"), UI.FontSize("detail")
	if unsaved then return math.max(24, body + 11) end
	local bossesY = body + 7
	return bossesY + math.max(12, detail) + 6, bossesY
end

-- The space for the panel's title: as designed, plus however much bigger
-- than the theme's own size you've made the title.
local function titleHeader(designed, themeTitle)
	return function() return designed + math.max(0, UI.FontSize("title") - themeTitle) end
end

local function closeButton(frame, hex)
	local b = CreateFrame("Button", nil, frame)
	b:SetSize(16, 16)
	b:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -10, -10)
	b.icon = UI.Tex(b, "Close", "ARTWORK", hex, 0.8)
	b.icon:SetAllPoints()
	b:SetScript("OnEnter", function(self) self.icon:SetVertexColor(1, 1, 1, 1) end)
	b:SetScript("OnLeave", function(self) self.icon:SetVertexColor(UI.RGB(hex, 0.8)) end)
	b:SetScript("OnClick", function() frame:Hide() end)
	return b
end

-- A text button: the footer's Reset instances.
local function textButton(parent, label, style)
	local b = CreateFrame("Button", nil, parent)
	b.text = UI.Text(b, style.font, "detail", style.color)
	b.text:SetPoint("CENTER")
	b.text:SetText(label)
	function b:Fit() -- Around its label, at any detail size.
		self:SetSize(self.text:GetStringWidth() + (style.padX or 0) * 2,
			math.max(style.height or 18, UI.FontSize("detail") + 6))
	end
	b:Fit()
	if style.fill then
		b.bg = UI.Rect(b, style.fill, 1, "BACKGROUND")
		UI.Gradient(b.bg, "VERTICAL", style.fill, 1, style.fillTop or style.fill, 1)
		b.bg:SetAllPoints()
		UI.Border(b, style.edge, 1, 0)
	end
	b:SetScript("OnEnter", function(self)
		self.text:SetTextColor(1, 1, 1)
		GameTooltip:SetOwner(self, "ANCHOR_TOP")
		GameTooltip:SetText(RESET_INSTANCES or "Reset all instances")
		GameTooltip:AddLine("Starts fresh copies of the dungeons you've been in. Works when you're solo or the party leader and everyone is outside.", 1, 1, 1, true)
		GameTooltip:Show()
	end)
	b:SetScript("OnLeave", function(self)
		self.text:SetTextColor(UI.RGB(style.color))
		GameTooltip:Hide()
	end)
	b:SetScript("OnClick", function() ns.ConfirmReset() end)
	return b
end

local function footer(parent, style)
	local f = container(parent, 22)
	f.weekly = UI.Text(f, "narrow", "detail", style.sub)
	f.button = textButton(f, RESET_INSTANCES and RESET_INSTANCES:gsub("%.%.%.$", "") or "Reset instances", style.button)
	-- Side by side when they fit; with big text on a narrow panel the button
	-- takes its own line under the weekly reset instead of running over it.
	local GAP = 10
	function f:Update(now)
		local weekly = ns.WeeklyReset()
		self.weekly:SetText(weekly > 0 and ("Weekly reset in %s"):format(ns.Duration(weekly)) or "")
		self.button:SetShown(ns.CanResetInstances())
		self.button:Fit()
		local button = self.button:IsShown() and self.button:GetWidth() + GAP or 0
		self.weekly:ClearAllPoints()
		self.button:ClearAllPoints()
		if UI.TextWidth(self.weekly) + button <= self:GetWidth() then
			self.stacked = nil
			self.weekly:SetPoint("LEFT")
			self.button:SetPoint("RIGHT")
			if self.button:IsShown() then
				self.weekly:SetPoint("RIGHT", self.button, "LEFT", -GAP, 0)
			else
				self.weekly:SetPoint("RIGHT")
			end
			self:SetHeight(math.max(22, self.button:GetHeight() + 2))
		else
			self.stacked = true
			local line = UI.FontSize("detail") + 4
			self.weekly:SetPoint("TOPLEFT", 0, -2)
			self.weekly:SetPoint("TOPRIGHT", 0, -2) -- Never past the edge.
			self.button:SetPoint("TOPRIGHT", 0, -line - 4)
			self:SetHeight(line + 4 + self.button:GetHeight() + 2)
		end
	end
	return f
end

-- Up to `max` icons in a row for bosses killed, then "3 / 5" or "cleared".
local function bossRow(parent, file, killedHex, aliveHex, aliveAlpha, size, gap, textHex)
	local f = container(parent, size)
	f.icons = {}
	f.text = UI.Text(f, "narrow", "detail", textHex)
	function f:Set(killed, total)
		local shown = math.min(total, 10)
		for i = 1, math.max(shown, #self.icons) do
			local icon = self.icons[i]
			if i <= shown then
				if not icon then
					icon = UI.Tex(self, file, "ARTWORK")
					icon:SetSize(size, size)
					icon:SetPoint("LEFT", self, "LEFT", (i - 1) * (size + gap), 0)
					self.icons[i] = icon
				end
				if i <= killed then
					icon:SetVertexColor(UI.RGB(killedHex))
				else
					icon:SetVertexColor(UI.RGB(aliveHex, aliveAlpha))
				end
				icon:Show()
			elseif icon then
				icon:Hide()
			end
		end
		self.text:ClearAllPoints()
		self.text:SetPoint("LEFT", self, "LEFT", shown * (size + gap) + 4, 0)
		self.text:SetText(killed >= total and total > 0 and "cleared" or ("%d / %d"):format(killed, total))
	end
	return f
end

------------------------------------------------------------------------
-- Portals: carved slate and arcane light.
------------------------------------------------------------------------
local P = {
	bgTop = "23272e", bg = "1a1d22", edge = "4a515b", outer = "0a0b0d", title = "cfd8ff", text = "dfe6ee",
	sub = "8d97a3", arc = "8fb8ff", violet = "7b5cf0", bone = "e9dcc0", dim = "4f5763", well = "0b0d11",
	rim = "3d434c", rimFree = "59607a", warn = "ff8c7a", bevel = "2c3138", groove = "0e1013",
}

local function portalSlot(parent)
	local s = CreateFrame("Frame", nil, parent)
	s:SetSize(42, 42)
	s.glow = UI.Tex(s, "Glow", "BACKGROUND", "6e78ff", 0.6)
	s.glow:SetBlendMode("ADD")
	s.glow:SetPoint("CENTER")
	s.glow:SetSize(76, 76)
	s.well = UI.Tex(s, "Disc", "BORDER", P.well)
	s.well:SetPoint("CENTER")
	s.well:SetSize(42, 42)
	s.swirl = UI.Tex(s, "Swirl", "ARTWORK")
	s.swirl:SetPoint("CENTER")
	s.swirl:SetSize(38, 38)
	s.spin = s.swirl:CreateAnimationGroup()
	local rotation = s.spin:CreateAnimation("Rotation")
	rotation:SetDegrees(-360)
	rotation:SetDuration(7)
	s.spin:SetLooping("REPEAT")
	s.track = UI.Tex(s, "RingThin", "ARTWORK", P.arc, 0.14, 1)
	s.track:SetPoint("CENTER")
	s.track:SetSize(48, 48)
	s.rim = UI.Tex(s, "Ring", "OVERLAY", P.rim)
	s.rim:SetPoint("CENTER")
	s.rim:SetSize(50, 50)
	-- The client animates the refill itself; we set it once per entry.
	s.cd = CreateFrame("Cooldown", nil, s, "CooldownFrameTemplate")
	s.cd:ClearAllPoints() -- The template fills the slot; the ring sits a little wider.
	s.cd:SetPoint("CENTER")
	s.cd:SetSize(48, 48)
	s.cd:SetSwipeTexture(MEDIA .. "RingThin")
	s.cd:SetSwipeColor(UI.RGB(P.arc))
	s.cd:SetDrawEdge(false)
	s.cd:SetDrawBling(false)
	s.cd:SetHideCountdownNumbers(true)
	s.cd:SetReverse(true)
	s.top = CreateFrame("Frame", nil, s)
	s.top:SetAllPoints()
	s.top:SetFrameLevel(s.cd:GetFrameLevel() + 2)
	s.time = UI.Text(s.top, "narrow", 12, P.arc, "OUTLINE")
	s.time:SetPoint("CENTER", 0, 0)

	function s:Set(state, entry, now)
		if state == "free" then
			self.swirl:SetAlpha(1)
			self.swirl:SetDesaturated(false)
			if not self.spin:IsPlaying() then self.spin:Play() end
			self.glow:Show()
			self.rim:SetVertexColor(UI.RGB(P.rimFree))
			self.cd:Hide()
			self.cdFor = nil
			self.time:Hide()
			return
		end
		self.spin:Stop()
		self.swirl:SetAlpha(0.12)
		self.swirl:SetDesaturated(true)
		self.glow:Hide()
		self.rim:SetVertexColor(UI.RGB(P.rim))
		if self.cdFor ~= entry.t then
			self.cd:SetCooldown(GetTime() - (now - entry.t), HOUR)
			self.cdFor = entry.t
		end
		self.cd:Show()
		self.time:Show()
		self.time:SetText(ns.Clock(entry.t + HOUR - now))
		self.time:SetTextColor(UI.RGB(state == "next" and "ffffff" or P.arc))
	end
	return s
end

local Portals = {
	key = "portals",
	fonts = { title = 16, heading = 11, body = 13, detail = 12 },
	HeaderHeight = titleHeader(40, 16),
	label = "Portals",
	icon = MEDIA .. "IconPortals",
	spinIcon = true,
	width = 300,
	pad = 16,
	colors = P,
	raidsLabel = "RAIDS",
	altsLabel = "ALTS",
	alts = "list",
}

function Portals.Skin(frame)
	UI.Shadow(frame, 18, 0.55) -- Lifts the tablet off the world, as in the mockup.
	local bg = UI.Rect(frame, P.bg, 1, "BACKGROUND", -7)
	UI.Gradient(bg, "VERTICAL", P.bg, 1, P.bgTop, 1)
	bg:SetAllPoints()
	-- The slate's grain: fine diagonal stripes, tiled at 1:1 so they stay
	-- the same size however the panel is resized.
	local grain = frame:CreateTexture(nil, "BACKGROUND", nil, -6)
	grain:SetTexture(MEDIA .. "Slate", "REPEAT", "REPEAT")
	grain:SetHorizTile(true)
	grain:SetVertTile(true)
	grain:SetVertexColor(1, 1, 1, 0.018)
	grain:SetPoint("TOPLEFT", 1, -1) -- Inside the outer edge.
	grain:SetPoint("BOTTOMRIGHT", -1, 1)
	local aura = UI.Tex(frame, "Glow", "BACKGROUND", "6e78ff", 0.22, -5)
	aura:SetBlendMode("ADD")
	aura:SetPoint("TOPLEFT", frame, "TOPLEFT", -30, 40) -- Spans the panel at any width.
	aura:SetPoint("TOPRIGHT", frame, "TOPRIGHT", 30, 40)
	aura:SetHeight(200)
	-- The tablet's bevel: a near-black outline, two pixels of slate, then a
	-- dark groove, with a faint highlight along the top.
	UI.Border(frame, P.outer, 1, 0)
	UI.Border(frame, P.bevel, 1, 1)
	UI.Border(frame, P.bevel, 1, 2)
	UI.Border(frame, P.groove, 1, 3)
	local highlight = UI.Rect(frame, "ffffff", 0.08, "BORDER", 1)
	highlight:SetPoint("TOPLEFT", 1, -1)
	highlight:SetPoint("TOPRIGHT", -1, -1)
	highlight:SetHeight(1)
	frame.title = UI.Text(frame, "morpheus", "title", P.title)
	frame.title:SetShadowColor(0.43, 0.47, 1, 0.6)
	frame.title:SetShadowOffset(0, 0)
	frame.title:SetPoint("TOPLEFT", 16, -12)
	frame.title:SetText("Lockouts")
	frame.close = closeButton(frame, P.sub)
	frame.headerHeight = 40
end

function Portals.Slots(parent)
	local f = container(parent, 90)
	local well = UI.Rect(f, "121418", 1, "BACKGROUND")
	UI.Gradient(well, "VERTICAL", "191c21", 1, "101216", 1)
	well:SetPoint("TOPLEFT")
	well:SetPoint("TOPRIGHT")
	well:SetHeight(64)
	local shade = UI.Rect(f, "000000", 0.6, "BORDER")
	shade:SetPoint("TOPLEFT", well)
	shade:SetPoint("TOPRIGHT", well)
	shade:SetHeight(2)
	local lip = UI.Rect(f, "ffffff", 0.05, "BORDER")
	lip:SetPoint("BOTTOMLEFT", well)
	lip:SetPoint("BOTTOMRIGHT", well)
	lip:SetHeight(1)
	f.slots = {}
	f.summary = UI.Text(f, "friz", "detail", P.sub)
	f.summary:SetPoint("TOPLEFT", well, "BOTTOMLEFT", 0, -9)
	f.summary:SetPoint("TOPRIGHT", well, "BOTTOMRIGHT", 0, -9)
	f.summary:SetJustifyH("CENTER")
	f.summary:SetWordWrap(true) -- For its own line break; it's measured to fit.

	function f:Update(used, cap, now)
		local inner = self:GetWidth()
		local size = math.min(42, (inner - 16 - (cap - 1) * 6) / cap)
		-- Spread across the well, but no further apart than reads as one row:
		-- a wide panel centres them instead.
		local step = cap > 1 and math.min(size * 1.75, (inner - 16 - size) / (cap - 1)) or 0
		local left = (inner - size - (cap - 1) * step) / 2
		for i = 1, math.max(cap, #self.slots) do
			local slot = self.slots[i]
			if i <= cap then
				if not slot then
					slot = portalSlot(self)
					self.slots[i] = slot
				end
				slot:SetScale(size / 42)
				slot:ClearAllPoints()
				local x = (left + size / 2 + (i - 1) * step) / (size / 42)
				slot:SetPoint("CENTER", well, "LEFT", x, 0)
				slot:Show()
				local entry = used[i]
				slot:Set(entry and (i == 1 and "next" or "used") or "free", entry, now)
			elseif slot then
				slot:Hide()
			end
		end
		local open = math.max(0, cap - #used)
		local text
		if #used == 0 then
			text = ("All %d portals open"):format(cap)
		elseif open == 0 then
			text = UI.Hex(P.warn, "Every portal is closed") .. " · the next opens in " .. UI.Hex(P.text, ns.Clock(used[1].t + HOUR - now))
		else
			text = UI.Hex(P.text, ("%d %s open"):format(open, open == 1 and "portal" or "portals"))
				.. " · the next opens in " .. UI.Hex(P.text, ns.Clock(used[1].t + HOUR - now))
		end
		local lines = UI.SetFittedText(self.summary, text, inner)
		-- The well, then the summary under it.
		self:SetHeight(78 + UI.FontSize("detail") + (lines - 1) * (UI.FontSize("detail") + 3))
	end
	return f
end

function Portals.Section(parent, label)
	local f = container(parent, 22)
	function f:Fit() self:SetHeight(math.max(22, UI.FontSize("heading") + 11)) end
	f.label = UI.Text(f, "morpheus", "heading", "6f7a88")
	f.label:SetPoint("BOTTOMLEFT", 0, 3)
	f.label:SetText(label)
	local line = UI.Rect(f, P.rim, 1, "ARTWORK")
	UI.Gradient(line, "HORIZONTAL", P.rim, 1, P.rim, 0)
	line:SetHeight(1)
	line:SetPoint("LEFT", f.label, "RIGHT", 8, 0)
	line:SetPoint("RIGHT", f, "RIGHT")
	return f
end

function Portals.RaidRow(parent)
	local f = container(parent, 36)
	f.name = UI.Text(f, "friz", "body", P.text)
	f.name:SetPoint("TOPLEFT", 0, -3)
	f.time = UI.Text(f, "narrow", "detail", P.sub)
	f.time:SetPoint("TOPRIGHT", 0, -4)
	f.lock = UI.Tex(f, "Lock", "ARTWORK", P.sub)
	f.lock:SetSize(11, 11)
	f.lock:SetPoint("RIGHT", f.time, "LEFT", -3, 0)
	f.name:SetPoint("RIGHT", f.lock, "LEFT", -8, 0)
	f.name:SetJustifyH("LEFT")
	f.bosses = bossRow(f, "Skull", P.bone, P.dim, 0.9, 12, 3, P.sub)
	local rule = UI.Rect(f, "ffffff", 0.05, "BORDER")
	rule:SetHeight(1)
	rule:SetPoint("BOTTOMLEFT")
	rule:SetPoint("BOTTOMRIGHT")
	function f:Set(lock, now)
		self.name:SetText(lock.name)
		if lock.unsaved then
			self.name:SetTextColor(UI.RGB(P.sub))
			self.time:SetText("not saved")
			self.lock:Hide()
			self.bosses:Hide()
			self:SetHeight(raidRowHeights(true))
		else
			self.name:SetTextColor(UI.RGB(P.text))
			self.time:SetText(ns.Duration(lock.expires - now))
			self.lock:Show()
			local height, bossesY = raidRowHeights(false)
			self.bosses:ClearAllPoints()
			self.bosses:SetPoint("TOPLEFT", 0, -bossesY)
			self.bosses:SetPoint("RIGHT")
			self.bosses:Show()
			self.bosses:Set(lock.killed, lock.total)
			self:SetHeight(height)
		end
	end
	return f
end

local function altRow(parent, nameFont, subHex)
	local f = container(parent, 20)
	f.name = UI.Text(f, nameFont, "body")
	f.name:SetPoint("LEFT")
	f.summary = UI.Text(f, "narrow", "detail", subHex)
	f.summary:SetPoint("RIGHT")
	f.summary:SetPoint("LEFT", f.name, "RIGHT", 10, 0)
	f.summary:SetJustifyH("RIGHT")
	function f:Set(item)
		self.name:SetText((item.char.name or item.key:match("^[^-]+")))
		self.name:SetTextColor(UI.RGB(UI.ClassHex(item.char.class)))
		self.summary:SetText(#item.saved > 0 and UI.AltSummary(item.saved) or "Nothing saved")
		self:SetHeight(math.max(20, UI.FontSize("body") + 7))
	end
	return f
end

function Portals.AltRow(parent)
	return altRow(parent, "friz", P.sub)
end

function Portals.Footer(parent)
	return footer(parent, {
		sub = P.sub,
		button = { font = "narrow", size = 12, color = P.title, padX = 8, height = 20, fill = "20242b", fillTop = "2f3540", edge = P.edge },
	})
end

function Portals.Empty(parent)
	return UI.Text(parent, "friz", "body", P.sub)
end

------------------------------------------------------------------------
-- Sandglass: obsidian and bronze.
------------------------------------------------------------------------
local S = {
	bg = "17120f", bgTop = "2a2018", edge = "8a6a3e", gold = "ffd100", text = "f2e6cf", sub = "a89679",
	sand = "e2b866", frame = "a8844e", free = "5c4a33", warn = "ff7a5c",
}

-- Rows of the 64px hourglass art (tools/make_media.py draws to these).
local TOP_SAND = { 12, 31 }
local PILE = { 42, 57 }
local NECK = 32
local GLASS = 40 -- Display size of the 64px canvas.

local function crop(tex, slot, rowTop, rowBottom)
	local k = GLASS / 64
	tex:ClearAllPoints()
	tex:SetPoint("TOPLEFT", slot.art, "TOPLEFT", 0, -rowTop * k)
	tex:SetPoint("TOPRIGHT", slot.art, "TOPRIGHT", 0, -rowTop * k)
	tex:SetHeight(math.max(0.01, (rowBottom - rowTop) * k))
	tex:SetTexCoord(0, 1, rowTop / 64, rowBottom / 64)
end

local function hourglassSlot(parent)
	local s = CreateFrame("Frame", nil, parent)
	s:SetSize(GLASS, GLASS + 16)
	s.art = CreateFrame("Frame", nil, s)
	s.art:SetSize(GLASS, GLASS)
	s.art:SetPoint("TOP")
	s.glow = UI.Tex(s.art, "Glow", "BACKGROUND", S.gold, 0.35)
	s.glow:SetBlendMode("ADD")
	s.glow:SetPoint("CENTER")
	s.glow:SetSize(GLASS * 1.6, GLASS * 1.6)
	s.top = UI.Tex(s.art, "SandTop", "ARTWORK", S.sand)
	s.pile = UI.Tex(s.art, "SandPile", "ARTWORK", S.sand, 0.9)
	s.stream = UI.Rect(s.art, S.sand, 0.8, "ARTWORK")
	s.stream:SetWidth(1)
	s.frame = UI.Tex(s.art, "Hourglass", "OVERLAY", S.frame)
	s.frame:SetAllPoints(s.art)
	s.time = UI.Text(s, "narrow", 12, S.sub)
	s.time:SetPoint("BOTTOM", 0, 0)

	function s:Set(state, entry, now)
		local k = GLASS / 64
		if state == "free" then
			self.frame:SetVertexColor(UI.RGB(S.free))
			self.top:Hide()
			self.stream:Hide()
			self.glow:Hide()
			crop(self.pile, self, PILE[1], PILE[2])
			self.pile:SetVertexColor(UI.RGB(S.sand, 0.35))
			self.pile:Show()
			self.time:SetText("free")
			self.time:SetTextColor(0.56, 0.75, 0.42)
			return
		end
		local left = math.max(0, math.min(1, (entry.t + HOUR - now) / HOUR))
		self.frame:SetVertexColor(UI.RGB(S.frame))
		local topRow = TOP_SAND[2] - (TOP_SAND[2] - TOP_SAND[1]) * left
		if left > 0.02 then
			crop(self.top, self, topRow, TOP_SAND[2])
			self.top:Show()
		else
			self.top:Hide()
		end
		local pileRow = PILE[2] - (PILE[2] - PILE[1]) * (1 - left)
		crop(self.pile, self, pileRow, PILE[2])
		self.pile:SetVertexColor(UI.RGB(S.sand, 0.9))
		self.pile:Show()
		self.stream:ClearAllPoints()
		self.stream:SetPoint("TOP", self.art, "TOPLEFT", GLASS / 2, -NECK * k)
		self.stream:SetHeight(math.max(1, (pileRow - NECK) * k))
		self.stream:Show()
		self.glow:SetShown(state == "next")
		self.time:SetText(ns.Clock(entry.t + HOUR - now))
		self.time:SetTextColor(UI.RGB(state == "next" and S.gold or S.sub))
	end
	return s
end

local Sandglass = {
	key = "sandglass",
	fonts = { title = 16, heading = 11, body = 13, detail = 12 },
	HeaderHeight = titleHeader(38, 16),
	label = "Sandglass",
	icon = MEDIA .. "IconSandglass",
	width = 300,
	pad = 16,
	colors = S,
	raidsLabel = "SAVED",
	altsLabel = "ALTS",
	alts = "list",
}

-- Forever's own bronze, from the character screens, when the client has it in game.
local function atlas(name)
	return C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(name) and name or nil
end

function Sandglass.Skin(frame)
	local base = UI.Rect(frame, S.bg, 1, "BACKGROUND", -8)
	base:SetAllPoints()
	local bronze = atlas("heavybronze-frame-background")
	if bronze then
		local art = frame:CreateTexture(nil, "BACKGROUND", nil, -7)
		art:SetAtlas(bronze)
		art:SetAllPoints()
		art:SetAlpha(0.5)
	end
	local glow = UI.Rect(frame, S.bgTop, 1, "BACKGROUND", -6)
	UI.Gradient(glow, "VERTICAL", S.bg, 0, S.bgTop, 0.9)
	glow:SetPoint("TOPLEFT")
	glow:SetPoint("TOPRIGHT")
	glow:SetHeight(140)
	UI.Border(frame, "000000", 1, 0)
	UI.Border(frame, S.edge, 1, 1)
	UI.Border(frame, "ffdca0", 0.07, 2)
	-- Corner brackets: Forever's pieces when present, else drawn.
	for _, corner in ipairs({ "TL", "TR", "BL", "BR" }) do
		local point = (corner:sub(1, 1) == "T" and "TOP" or "BOTTOM") .. (corner:sub(2) == "L" and "LEFT" or "RIGHT")
		local x = corner:sub(2) == "L" and -3 or 3
		local y = corner:sub(1, 1) == "T" and 3 or -3
		local piece = atlas("heavybronze-horz-cornerbracket-" .. corner)
		if piece then
			local t = frame:CreateTexture(nil, "OVERLAY")
			t:SetAtlas(piece)
			t:SetSize(22, 22)
			t:SetPoint(point, frame, point, x, y)
		else
			local h = UI.Rect(frame, S.edge, 1, "OVERLAY")
			h:SetSize(14, 2)
			h:SetPoint(point, frame, point, x, y)
			local v = UI.Rect(frame, S.edge, 1, "OVERLAY")
			v:SetSize(2, 14)
			v:SetPoint(point, frame, point, x, y)
		end
	end
	frame.title = UI.Text(frame, "morpheus", "title", S.gold)
	frame.title:SetShadowColor(0, 0, 0, 1)
	frame.title:SetShadowOffset(1, -1)
	frame.title:SetPoint("TOPLEFT", 16, -12)
	frame.title:SetText("Lockouts")
	frame.close = closeButton(frame, S.sub)
	frame.headerHeight = 38
end

function Sandglass.Slots(parent)
	local f = container(parent, GLASS + 16 + 26)
	f.slots = {}
	f.summary = UI.Text(f, "friz", "detail", S.sub)
	f.summary:SetPoint("BOTTOMLEFT", 0, 2)
	f.summary:SetPoint("BOTTOMRIGHT", 0, 2)
	f.summary:SetJustifyH("CENTER")
	f.summary:SetWordWrap(true) -- For its own line break; it's measured to fit.
	function f:Update(used, cap, now)
		local inner = self:GetWidth()
		local scale = math.min(1, (inner - (cap - 1) * 4) / cap / (GLASS + 8))
		local size = GLASS * scale
		local step = cap > 1 and math.min(size * 1.9, (inner - size) / (cap - 1)) or 0
		local left = (inner - size - (cap - 1) * step) / 2 -- Centred when the panel is wide.
		for i = 1, math.max(cap, #self.slots) do
			local slot = self.slots[i]
			if i <= cap then
				if not slot then
					slot = hourglassSlot(self)
					self.slots[i] = slot
				end
				slot:SetScale(scale)
				slot:ClearAllPoints()
				slot:SetPoint("TOPLEFT", self, "TOPLEFT", (left + (i - 1) * step) / scale, 0)
				slot:Show()
				local entry = used[i]
				slot:Set(entry and (i == 1 and "next" or "used") or "free", entry, now)
			elseif slot then
				slot:Hide()
			end
		end
		local text
		if #used == 0 then
			text = ("All %d entries free"):format(cap)
		elseif #used >= cap then
			text = UI.Hex(S.warn, ("All %d entries used"):format(cap)) .. " · next free in " .. UI.Hex(S.text, ns.Clock(used[1].t + HOUR - now))
		else
			text = UI.Hex(S.text, ("%d of %d"):format(#used, cap)) .. " entries used · next free in "
				.. UI.Hex(S.text, ns.Clock(used[1].t + HOUR - now))
		end
		local lines = UI.SetFittedText(self.summary, text, inner)
		-- The glasses, then the summary.
		self:SetHeight(GLASS + 16 + UI.FontSize("detail") + 14 + (lines - 1) * (UI.FontSize("detail") + 3))
	end
	return f
end

function Sandglass.Section(parent, label)
	local f = container(parent, 24)
	function f:Fit() self:SetHeight(math.max(24, UI.FontSize("heading") + 13)) end
	f.label = UI.Text(f, "morpheus", "heading", S.edge)
	f.label:SetPoint("CENTER", 0, -1)
	f.label:SetText(label)
	local left = UI.Rect(f, S.edge, 1, "ARTWORK")
	UI.Gradient(left, "HORIZONTAL", S.edge, 0, S.edge, 1)
	left:SetHeight(1)
	left:SetPoint("LEFT")
	left:SetPoint("RIGHT", f.label, "LEFT", -8, 0)
	local right = UI.Rect(f, S.edge, 1, "ARTWORK")
	UI.Gradient(right, "HORIZONTAL", S.edge, 1, S.edge, 0)
	right:SetHeight(1)
	right:SetPoint("LEFT", f.label, "RIGHT", 8, 0)
	right:SetPoint("RIGHT")
	return f
end

function Sandglass.RaidRow(parent)
	local f = container(parent, 36)
	f.name = UI.Text(f, "friz", "body", S.gold)
	f.name:SetPoint("TOPLEFT", 0, -3)
	f.time = UI.Text(f, "narrow", "detail", S.sub)
	f.time:SetPoint("TOPRIGHT", 0, -4)
	f.name:SetPoint("RIGHT", f.time, "LEFT", -8, 0)
	f.name:SetJustifyH("LEFT")
	f.bosses = bossRow(f, "Diamond", S.sand, S.edge, 0.55, 9, 4, S.sub)
	local rule = UI.Rect(f, S.edge, 0.25, "BORDER")
	rule:SetHeight(1)
	rule:SetPoint("BOTTOMLEFT")
	rule:SetPoint("BOTTOMRIGHT")
	function f:Set(lock, now)
		self.name:SetText(lock.name)
		if lock.unsaved then
			self.name:SetTextColor(UI.RGB(S.sub))
			self.time:SetText("not saved")
			self.bosses:Hide()
			self:SetHeight(raidRowHeights(true))
		else
			self.name:SetTextColor(UI.RGB(S.gold))
			self.time:SetText("resets in " .. ns.Duration(lock.expires - now))
			local height, bossesY = raidRowHeights(false)
			self.bosses:ClearAllPoints()
			self.bosses:SetPoint("TOPLEFT", 0, -bossesY)
			self.bosses:SetPoint("RIGHT")
			self.bosses:Show()
			self.bosses:Set(lock.killed, lock.total)
			self:SetHeight(height)
		end
	end
	return f
end

function Sandglass.AltRow(parent)
	return altRow(parent, "friz", S.sub)
end

function Sandglass.Footer(parent)
	return footer(parent, { sub = S.sub, button = { font = "narrow", size = 12, color = S.gold, height = 18 } })
end

function Sandglass.Empty(parent)
	return UI.Text(parent, "friz", "body", S.sub)
end

------------------------------------------------------------------------
-- Dial: a modern glass HUD.
------------------------------------------------------------------------
local D = {
	bg = "0e1116", line = "ffffff", text = "e8edf2", sub = "8a96a3", acc = "e7b45a", free = "5fd18a", bad = "d8624a",
}
local DIAL = 96
local TICKS = 60

local function dial(parent)
	local d = CreateFrame("Frame", nil, parent)
	d:SetSize(DIAL, DIAL)
	d.ticks = {}
	local radius = DIAL / 2 - 7
	for i = 0, TICKS - 1 do
		local a = i / TICKS * math.pi * 2
		local t = UI.Tex(d, "Tick", "ARTWORK", D.line, 0.08)
		t:SetSize(4, 12)
		t:SetPoint("CENTER", d, "CENTER", radius * math.sin(a), radius * math.cos(a))
		t:SetRotation(-a)
		d.ticks[i + 1] = t
	end
	d.big = UI.Text(d, "narrow", 22, D.text)
	d.big:SetPoint("CENTER", 0, 5)
	d.small = UI.Text(d, "narrow", 10, D.sub)
	d.small:SetPoint("TOP", d.big, "BOTTOM", 0, -2)

	function d:Update(used, cap, now)
		local per = math.max(1, math.floor(TICKS / cap))
		local gap = per >= 3 and 1 or 0
		local capped = #used >= cap
		for i = 1, TICKS do
			local tick = self.ticks[i]
			local slot = math.floor((i - 1) / per) + 1
			local within = (i - 1) % per + 1
			if slot > cap or within > per - gap then
				tick:Hide()
			else
				tick:Show()
				local entry = used[slot]
				if entry then
					local lit = math.ceil((entry.t + HOUR - now) / HOUR * (per - gap))
					if within <= lit then
						tick:SetVertexColor(UI.RGB(capped and D.bad or D.acc))
					else
						tick:SetVertexColor(UI.RGB(D.line, 0.08))
					end
				else
					tick:SetVertexColor(UI.RGB(D.free, 0.6))
				end
			end
		end
		if #used == 0 then
			self.big:SetText(cap)
			self.small:SetText("FREE")
		else
			self.big:SetText(ns.Clock(used[1].t + HOUR - now))
			self.small:SetText("NEXT FREE")
		end
	end
	return d
end

local Dial = {
	key = "dial",
	fonts = { title = 13, heading = 11, body = 13, detail = 12 },
	HeaderHeight = titleHeader(34, 13),
	label = "Dial",
	icon = MEDIA .. "IconDial",
	width = 300,
	pad = 14,
	colors = D,
	raidsLabel = "RAIDS",
	raidsNote = "bosses killed",
	alts = "matrix",
}

function Dial.Skin(frame)
	local bg = UI.Rect(frame, D.bg, 0.92, "BACKGROUND", -8)
	bg:SetAllPoints()
	UI.Border(frame, D.line, 0.09, 0)
	frame.title = UI.Text(frame, "narrow", "title", D.sub)
	frame.title:SetPoint("TOPLEFT", 14, -12)
	frame.title:SetText("LOCKOUTS")
	frame.close = closeButton(frame, D.sub)
	frame.headerHeight = 34
end

function Dial.Slots(parent)
	local f = container(parent, DIAL + 4)
	f.dial = dial(f)
	f.dial:SetPoint("TOPLEFT")
	f.rows, f.keys = {}, {}
	for i, label in ipairs({ "Entries", "Last entered", "Weekly reset", "Counting" }) do
		local key = UI.Text(f, "narrow", "body", D.sub)
		key:SetText(label)
		local value = UI.Text(f, "narrow", "body", D.text)
		value:SetJustifyH("RIGHT")
		f.keys[i], f.rows[i] = key, value
	end
	function f:Update(used, cap, now)
		self.dial:Update(used, cap, now)
		self:SetValues(used, cap)
		-- Keys and values in two columns beside the dial when they fit. With
		-- big text or a narrow panel, each value goes under its key instead,
		-- so nothing gets cut short.
		local body = UI.FontSize("body")
		local room = self:GetWidth() - DIAL - 14
		local keys, values = 0, 0
		for i, key in ipairs(self.keys) do
			keys = math.max(keys, UI.TextWidth(key))
			values = math.max(values, UI.TextWidth(self.rows[i]))
		end
		self.stacked = keys + 8 + values > room or nil
		local step = self.stacked and (2 * body + 10) or (body + 8)
		for i, key in ipairs(self.keys) do
			local y = -8 - (i - 1) * step
			local value = self.rows[i]
			key:ClearAllPoints()
			value:ClearAllPoints()
			key:SetPoint("TOPLEFT", self.dial, "TOPRIGHT", 14, y)
			if self.stacked then
				value:SetPoint("TOPLEFT", key, "BOTTOMLEFT", 0, -2)
				value:SetPoint("RIGHT", self, "RIGHT")
				value:SetJustifyH("LEFT")
			else
				value:SetPoint("TOPRIGHT", self, "TOPRIGHT", 0, y)
				value:SetPoint("LEFT", key, "RIGHT", 8, 0)
				value:SetJustifyH("RIGHT")
			end
		end
		self:SetHeight(math.max(DIAL + 4, 8 + #self.keys * step))
	end
	function f:SetValues(used, cap)
		self.rows[1]:SetText(("%d / %d"):format(#used, cap))
		self.rows[1]:SetTextColor(UI.RGB(#used >= cap and D.bad or D.text))
		local last = used[#used]
		self.rows[2]:SetText(last and last.name ~= "?" and last.name or "—")
		local weekly = ns.WeeklyReset()
		self.rows[3]:SetText(weekly > 0 and ns.Duration(weekly) or "—")
		self.rows[4]:SetText(ns.db.scope == "character" and "Character" or "Account")
	end
	return f
end

function Dial.Section(parent, label, note)
	local f = container(parent, 26)
	function f:Fit() self:SetHeight(math.max(26, UI.FontSize("heading") + 15)) end
	f.label = UI.Text(f, "narrow", "heading", D.sub)
	f.label:SetPoint("BOTTOMLEFT", 0, 4)
	f.label:SetText(label)
	f.note = UI.Text(f, "narrow", "heading", D.sub)
	f.note:SetPoint("BOTTOMRIGHT", 0, 4)
	f.note:SetText(note and note:upper() or "")
	return f
end

-- Characters down the side, raids across the top.
function Dial.Matrix(parent)
	local f = container(parent, 20)
	f.cells = {}
	f.lines = {}
	f.empty = UI.Text(f, "narrow", "body", D.sub)
	f.empty:SetPoint("TOPLEFT", 0, -4)
	local NAME_W, COL_MIN, COL_MAX = 84, 46, 90
	local function cell(i)
		local c = f.cells[i]
		if not c then
			c = {}
			c.text = UI.Text(f, "narrow", "body", D.text)
			c.dot = UI.Tex(f, "Dot", "ARTWORK")
			c.dot:SetSize(9, 9)
			f.cells[i] = c
		end
		return c
	end
	local function line(i)
		local l = f.lines[i]
		if not l then
			l = UI.Rect(f, D.line, 0.09, "BORDER")
			l:SetHeight(1)
			f.lines[i] = l
		end
		return l
	end

	function f:Set(chars, raids, now)
		for _, c in ipairs(self.cells) do
			c.text:Hide()
			c.dot:Hide()
		end
		for _, l in ipairs(self.lines) do l:Hide() end
		if #raids == 0 then
			self.empty:SetText("No raid lockouts yet.")
			self.empty:Show()
			self:SetHeight(math.max(24, UI.FontSize("body") + 11))
			return
		end
		local ROW_H = math.max(22, UI.FontSize("body") + 9)
		self.empty:Hide()
		-- As many raids across as fit (four at the normal width); the rest
		-- wrap into another block below.
		local perRow = math.max(1, math.min(#raids, math.floor((self:GetWidth() - NAME_W) / COL_MIN)))
		-- Columns stay close enough to read across a row on a wide panel.
		local colW = math.min(COL_MAX, (self:GetWidth() - NAME_W) / perRow)
		local n, rule, top = 0, 0, 0
		local function put(text, hex, x, y, justify, role)
			n = n + 1
			local c = cell(n)
			UI.SetRole(c.text, role or "body")
			c.text:ClearAllPoints()
			c.text:SetWidth(justify == "LEFT" and NAME_W - 4 or colW)
			c.text:SetPoint("TOPLEFT", self, "TOPLEFT", x, y)
			c.text:SetHeight(ROW_H)
			c.text:SetJustifyH(justify or "CENTER")
			c.text:SetText(text)
			c.text:SetTextColor(UI.RGB(hex))
			c.text:Show()
			return c
		end
		for first = 1, #raids, perRow do
			local last = math.min(#raids, first + perRow - 1)
			for j = first, last do
				put(ns.ShortName(raids[j]):upper(), D.sub, NAME_W + (j - first) * colW, top, nil, "heading")
			end
			for r, item in ipairs(chars) do
				local y = top - r * ROW_H
				rule = rule + 1
				local l = line(rule)
				l:ClearAllPoints()
				l:SetPoint("TOPLEFT", self, "TOPLEFT", 0, y)
				l:SetPoint("TOPRIGHT", self, "TOPRIGHT", 0, y)
				l:Show()
				put(item.char.name or item.key:match("^[^-]+"), UI.ClassHex(item.char.class), 0, y, "LEFT")
				for j = first, last do
					local lock
					for _, s in ipairs(item.saved) do
						if s.name == raids[j] then lock = s break end
					end
					local partial = lock and lock.killed < lock.total
					local c = put(partial and ("   %d/%d"):format(lock.killed, lock.total) or "", D.text,
						NAME_W + (j - first) * colW, y)
					c.dot:ClearAllPoints()
					c.dot:SetPoint("CENTER", c.text, "CENTER", partial and -14 or 0, 0)
					if not lock then
						c.dot:SetTexture(MEDIA .. "DotLine")
						c.dot:SetVertexColor(UI.RGB(D.sub, 0.6))
					elseif lock.killed >= lock.total then
						c.dot:SetTexture(MEDIA .. "Dot")
						c.dot:SetVertexColor(UI.RGB(D.acc))
					else
						c.dot:SetTexture(MEDIA .. "Dot")
						c.dot:SetVertexColor(UI.RGB(D.acc, 0.45))
					end
					c.dot:Show()
				end
			end
			top = top - (#chars + 1) * ROW_H - 10
		end
		self:SetHeight(-top - 6)
	end
	return f
end

function Dial.Footer(parent)
	return footer(parent, {
		sub = D.sub,
		button = { font = "narrow", size = 12, color = D.text, padX = 8, height = 20, fill = "1b2028", fillTop = "232a33", edge = "3a4350" },
	})
end

function Dial.Empty(parent)
	return UI.Text(parent, "narrow", "body", D.sub)
end

------------------------------------------------------------------------
-- Blizzard (the default): built from the same pieces as Forever's own windows. The frame
-- is ButtonFrameTemplate; headers, rows and bars match the character
-- sheet's Skills and Reputation tabs (ColoredProgressBarTemplate).
------------------------------------------------------------------------
local PORTRAIT = "Interface\\Icons\\INV_Misc_PocketWatch_01" -- Last resort only.

-- The portrait is yours, the way Forever's own windows do it: your faction's
-- crest, your class, or your character's face. A character with no faction
-- yet (a pandaren before choosing) gets their class instead.
local CRESTS = {
	Alliance = "Interface\\Icons\\UI_AllianceIcon-round",
	Horde = "Interface\\Icons\\UI_HordeIcon-round",
}
local CLASS_CIRCLES = "Interface\\TargetingFrame\\UI-Classes-Circles" -- As SetPortraitToClassIcon uses.
-- Uncropped: the disc already reaches past the portrait's round mask, and
-- any crop clips the crest's edges.
local FULL_COORDS = { 0, 1, 0, 1 }

-- Is this file (a path or a file ID) in the client? Unknown art draws as
-- nothing, so anything optional is checked before it's used.
function ns.FileKnown(file)
	if type(file) == "number" then return true end
	if C_UIFileAsset and C_UIFileAsset.IsKnownFile then return C_UIFileAsset.IsKnownFile(file) and true or false end
	if GetFileIDFromPath then return GetFileIDFromPath(file) ~= nil end
	return true
end
local inClient = ns.FileKnown

local function playerFaction()
	local faction = UnitFactionGroup("player")
	if issecretvalue and issecretvalue(faction) then return nil end
	return faction
end

-- kind: "faction" | "class" | "character". Returns the file and texcoords
-- that stand for the player. The character's face can't be a file, so
-- "character" gives the class icon here (the minimap button); the panel
-- draws the face itself.
function ns.Emblem(kind)
	if kind ~= "class" and kind ~= "character" then
		local crest = CRESTS[playerFaction()]
		if crest and inClient(crest) then return crest, FULL_COORDS end
	end
	local _, class = UnitClass("player")
	local coords = class and CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[class]
	if coords then return CLASS_CIRCLES, coords end
	return PORTRAIT, FULL_COORDS
end

-- The minimap and broker icon: the Blizzard theme's follows the portrait.
function ns.ThemeIcon()
	local theme = ns.Theme()
	if theme.emblem then return ns.Emblem(ns.db and ns.db.portrait) end
	return theme.icon, nil
end
local BUTTON_BAR = 36 -- The strip under the inset; the template's is 26, too tight for a button.

local function blizzText(parent, fontObject, role, justify)
	local fs = parent:CreateFontString(nil, "OVERLAY")
	UI.SetFontObject(fs, fontObject, role)
	fs:SetWordWrap(false)
	fs:SetJustifyH(justify or "LEFT")
	return fs
end

local function barColor(name)
	local types = ColoredProgressBarMixin and ColoredProgressBarMixin.ColorType
	return types and types[name]
end

-- Bars take half the row and grow with the panel, from 140 up to 260: the
-- widest Forever stretches this bar itself (the stable's experience bar).
-- Names come first, though: with big text the bars give up room to them,
-- down to their 140.
local function nameRoom() return UI.FontSize("body") * 9 + 16 end -- A long dungeon name.
local function barWidth(rowWidth)
	return math.max(140, math.min(260, math.floor(math.min(rowWidth * 0.5, rowWidth - nameRoom()))))
end

-- Bar textures: Forever's own fills by default, or any statusbar texture
-- from LibSharedMedia (its built-ins, plus whatever your other addons and
-- SharedMedia packs register). Only the fill changes: the track and its
-- rounded mask stay Forever's.
local LSM = LibStub and LibStub("LibSharedMedia-3.0", true)
ns.LSM = LSM

-- A custom texture brings its own shading, so it gets one flat tint per
-- colour. Green is the middle of Forever's green fill (sampled in game);
-- red and blue are matched to it in weight.
local TINTS = {
	Green = { 0.38, 0.66, 0.20 },
	Blue = { 0.24, 0.50, 0.90 },
	Red = { 0.80, 0.20, 0.14 },
	White = { 0.90, 0.90, 0.90 },
}
ns.BAR_TINTS = TINTS

-- The fill file for the Bar texture option, or nil for Forever's own.
function ns.BarTexture()
	local key = ns.db and ns.db.barTexture
	if not key or key == "default" or not LSM then return nil end
	local file = LSM:Fetch("statusbar", key, true)
	if file and ns.FileKnown(file) then return file end
	return nil -- Its addon isn't loaded: Forever's own until it is.
end

-- Forever's progress bar, right-aligned in a row, as on the Skills tab.
local function progressBar(row)
	local bar = CreateFrame("Frame", nil, row, "ColoredProgressBarTemplate")
	bar:SetSize(barWidth(0), 29)
	bar:SetPoint("RIGHT", -2, 0)
	UI.SetFontObject(bar.Text, "GameFontHighlightSmall", "detail")
	-- Forever's fill percent flips the texcoords to suit its atlas; a plain
	-- texture needs them upright. Its own resize handler calls this too.
	local setFill = bar.SetFillPercent
	function bar:SetFillPercent(percent)
		setFill(self, percent)
		if self.file then self.Fill:SetTexCoord(0, self.fillPercent or percent, 0, 1) end
	end
	function bar:SetBar(percent, colorName, text, dim)
		local file = ns.BarTexture()
		if file then
			if self.file ~= file then
				self.Fill:SetTexture(file)
				self.file, self.color = file, nil
			end
			self.Fill:SetVertexColor(unpack(TINTS[colorName] or TINTS.White))
		else
			if self.file then
				self.file, self.color = nil, nil
				self.Fill:SetVertexColor(1, 1, 1)
			end
			local color = barColor(colorName)
			if color and self.color ~= color then
				self:SetFillTextureByColorType(color)
				self.color = color
			end
		end
		self:SetFillPercent(percent)
		self:SetText(text)
		if dim then
			self.Text:SetTextColor(0.5, 0.5, 0.5)
		else
			self.Text:SetTextColor(1, 1, 1)
		end
	end
	return bar
end

local Blizzard = {
	key = "blizzard",
	-- The game's own: GameFontNormal/Highlight are 12 pt, the Small ones 10.
	fonts = { title = 12, heading = 12, body = 12, detail = 10 },
	label = "Blizzard",
	icon = PORTRAIT,
	emblem = true, -- Its icon is the player's portrait choice (ns.ThemeIcon).
	template = "ButtonFrameTemplate",
	width = 340,
	minWidth = 330, -- The weekly reset and the button side by side.
	pad = 12,
	bottomPad = 0, -- The footer sits in the frame's button bar.
	footerGap = 8,
	emptyIndent = 6, -- In line with the row names.
	gripSize = 16, -- Blizzard's own grip size.
	gripInset = 4,
	raidsLabel = RAIDS or "Raids",
	altsLabel = "Other Characters",
	alts = "list",
}

-- Its bars are a fixed design, so bigger main text opens a wider window
-- rather than cutting dungeon names short.
function Blizzard.NaturalWidth()
	return Blizzard.width + math.max(0, UI.FontSize("body") - Blizzard.fonts.body) * 12
end

function Blizzard.Skin(frame)
	frame:SetTitle("Instance Lockouts")
	UI.SetFontObject(frame.GetTitleText and frame:GetTitleText() or frame.TitleText, "GameFontNormal", "title")
	function frame:UpdatePortrait()
		local portrait = self:GetPortrait()
		if ns.db.portrait == "character" and SetPortraitTexture then
			portrait:SetTexCoord(0, 1, 0, 1)
			SetPortraitTexture(portrait, "player") -- As the character sheet does.
			return
		end
		local file, coords = ns.Emblem(ns.db.portrait)
		self:SetPortraitToAsset(file)
		portrait:SetTexCoord(unpack(coords))
	end
	frame:UpdatePortrait()
	frame.CloseButton:SetScript("OnClick", function() frame:Hide() end)
	frame.Inset:ClearAllPoints()
	frame.Inset:SetPoint("TOPLEFT", 4, -60)
	frame.Inset:SetPoint("BOTTOMRIGHT", -6, BUTTON_BAR)
	-- Beside the portrait, above the inset: this hour at a glance.
	frame.entriesLabel = blizzText(frame, "GameFontNormal", "heading")
	frame.entriesLabel:SetPoint("TOPLEFT", 66, -31)
	frame.entriesLabel:SetText("Dungeon Entries")
	frame.entriesCount = blizzText(frame, "GameFontHighlight", "body", "RIGHT")
	frame.entriesCount:SetPoint("TOPRIGHT", -14, -31)
	frame.entriesNote = blizzText(frame, "GameFontHighlightSmall", "detail")
	frame.entriesNote:SetPoint("TOPLEFT", frame.entriesLabel, "BOTTOMLEFT", 0, -4)
	frame.headerHeight = 64
end

-- "Dungeon Entries" and its note sit between the title bar and the inset;
-- bigger text moves the inset down rather than spilling into it.
-- The template puts its 12 pt title 5 down in a 20 px title bar; any other
-- size stays centred in the bar the same way.
local TITLE_BAR = 20
function Blizzard.HeaderHeight(frame)
	local title = frame.GetTitleText and frame:GetTitleText() or frame.TitleText
	if title then
		title:ClearAllPoints()
		title:SetPoint("TOP", 0, -math.max(0, (TITLE_BAR - UI.FontSize("title")) / 2 + 1))
		title:SetPoint("LEFT")
		title:SetPoint("RIGHT")
	end
	local insetTop = math.max(60, 31 + UI.FontSize("heading") + 4 + UI.FontSize("detail") + 3)
	frame.Inset:SetPoint("TOPLEFT", 4, -insetTop)
	return insetTop + 4
end

-- The Skills tab's category header: a full-width bar with a gold name.
local HEADER_ATLAS = "common-button-list-collapseExpand"

local function header(parent, label, note)
	local f = container(parent, 28)
	function f:Fit() self:SetHeight(math.max(28, UI.FontSize("heading") + 14)) end
	local bg = f:CreateTexture(nil, "BACKGROUND")
	if atlas(HEADER_ATLAS) then
		bg:SetAtlas(HEADER_ATLAS)
	else
		bg:SetTexture("Interface\\FriendsFrame\\WhoFrame-ColumnTabs")
		bg:SetTexCoord(0.078125, 0.90625, 0, 0.75)
	end
	bg:SetAllPoints()
	f.label = blizzText(f, "GameFontNormalLeft", "heading")
	f.label:SetPoint("LEFT", 10, 0)
	f.label:SetText(label)
	f.note = blizzText(f, "GameFontHighlightSmall", "detail", "RIGHT")
	f.note:SetPoint("RIGHT", -10, 0)
	f.note:SetText(note or "")
	return f
end

local function entryRow(parent)
	local f = container(parent, 30)
	f.bar = progressBar(f)
	f.name = blizzText(f, "GameFontHighlight", "body")
	f.name:SetPoint("LEFT", 6, 0)
	f.name:SetPoint("RIGHT", f.bar, "LEFT", -10, 0)
	function f:Set(entry, now, capped)
		if not entry then
			self.name:SetText("Open slot")
			UI.SetFontObject(self.name, "GameFontDisable")
			self.bar:SetBar(1, "Green", "Ready")
			return
		end
		self.name:SetText(entry.name ~= "?" and entry.name or "Unknown dungeon")
		UI.SetFontObject(self.name, "GameFontHighlight")
		-- Refills over the hour, like a cooldown coming back.
		self.bar:SetBar((now - entry.t) / HOUR, capped and "Red" or "Blue", ns.Clock(entry.t + HOUR - now))
	end
	return f
end

function Blizzard.Slots(parent)
	local f = container(parent, 28)
	f.header = header(f, "This Hour", "Frees in")
	f.header:SetPoint("TOPLEFT")
	f.header:SetPoint("TOPRIGHT")
	f.rows = {}
	function f:Update(used, cap, now)
		local capped = #used >= cap
		local bar = barWidth(self:GetWidth())
		self.header:Fit()
		local top, rowHeight = self.header:GetHeight(), math.max(30, UI.FontSize("body") + 14)
		-- The column label sits over the bars, whatever their width.
		self.header.note:ClearAllPoints()
		self.header.note:SetPoint("CENTER", self.header, "RIGHT", -2 - bar / 2, 0)
		self.header.note:SetJustifyH("CENTER")
		for i = 1, math.max(cap, #self.rows) do
			local row = self.rows[i]
			if i <= cap then
				if not row then
					row = entryRow(self)
					self.rows[i] = row
				end
				row.bar:SetWidth(bar)
				row:ClearAllPoints()
				row:SetHeight(rowHeight)
				row:SetPoint("TOPLEFT", self, "TOPLEFT", 0, -top - (i - 1) * rowHeight)
				row:SetPoint("TOPRIGHT", self, "TOPRIGHT", 0, -top - (i - 1) * rowHeight)
				row:Show()
				row:Set(used[i], now, capped)
			elseif row then
				row:Hide()
			end
		end
		self:SetHeight(top + cap * rowHeight)

		local frame = self:GetParent()
		local remaining = math.max(0, cap - #used)
		frame.entriesCount:SetText(("%d / %d"):format(#used, cap))
		if capped then
			frame.entriesCount:SetTextColor(1, 0.13, 0.13)
		else
			frame.entriesCount:SetTextColor(1, 1, 1)
		end
		if #used == 0 then
			frame.entriesNote:SetText(("All %d available this hour"):format(cap))
		else
			frame.entriesNote:SetText(("%d left · next in %s"):format(remaining, ns.Clock(used[1].t + HOUR - now)))
		end
	end
	return f
end

function Blizzard.Section(parent, label)
	return header(parent, label)
end

-- Raid name and reset on the left, bosses defeated in the bar.
function Blizzard.RaidRow(parent)
	local f = container(parent, 32)
	f.bar = progressBar(f)
	f.name = blizzText(f, "GameFontHighlight", "body")
	f.name:SetPoint("TOPLEFT", 6, -3)
	f.name:SetPoint("RIGHT", f.bar, "LEFT", -10, 0)
	f.reset = blizzText(f, "GameFontDisableSmall", "detail")
	f.reset:SetPoint("BOTTOMLEFT", 6, 4)
	function f:Set(lock, now)
		self.bar:SetWidth(barWidth(self:GetWidth()))
		self.name:SetText(lock.name)
		if lock.unsaved then
			UI.SetFontObject(self.name, "GameFontDisable")
			self.reset:SetText("")
			self.name:ClearAllPoints()
			self.name:SetPoint("LEFT", 6, 0)
			self.name:SetPoint("RIGHT", self.bar, "LEFT", -10, 0)
			self.bar:SetBar(0, "Blue", "Not saved", true)
			self:SetHeight(math.max(30, UI.FontSize("body") + 16))
			return
		end
		UI.SetFontObject(self.name, "GameFontHighlight")
		self.name:ClearAllPoints()
		self.name:SetPoint("TOPLEFT", 6, -3)
		self.name:SetPoint("RIGHT", self.bar, "LEFT", -10, 0)
		self.reset:SetText("Resets in " .. ns.Duration(lock.expires - now))
		-- Name and reset time stacked, with the bar beside them.
		self:SetHeight(math.max(32, UI.FontSize("body") + UI.FontSize("detail") + 10))
		local total = math.max(lock.total, 1)
		if lock.total > 0 and lock.killed >= lock.total then
			self.bar:SetBar(1, "Green", "Cleared")
		else
			self.bar:SetBar(lock.killed / total, "Blue", ("%d / %d bosses"):format(lock.killed, lock.total))
		end
	end
	return f
end

function Blizzard.AltRow(parent)
	local f = container(parent, 22)
	f.name = blizzText(f, "GameFontNormal", "body")
	f.name:SetPoint("LEFT", 6, 0)
	f.summary = blizzText(f, "GameFontHighlightSmall", "detail", "RIGHT")
	f.summary:SetPoint("RIGHT", -6, 0)
	f.summary:SetPoint("LEFT", f.name, "RIGHT", 10, 0)
	function f:Set(item)
		self.name:SetText(item.char.name or item.key:match("^[^-]+"))
		self.name:SetTextColor(UI.RGB(UI.ClassHex(item.char.class)))
		self.summary:SetText(#item.saved > 0 and UI.AltSummary(item.saved) or "Nothing saved")
		self:SetHeight(math.max(22, UI.FontSize("body") + 10))
	end
	return f
end

-- The weekly reset on the left of the button bar, a standard red button on
-- the right that greys out when the game won't let you reset. Both sit
-- centred in the bar, the same distance in from each side.
function Blizzard.Footer(parent)
	local f = container(parent, BUTTON_BAR)
	f.button = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
	f.button:SetText(RESET_INSTANCES and RESET_INSTANCES:gsub("%.%.%.$", "") or "Reset instances")
	local label = f.button:GetFontString()
	f.button:SetSize(math.max(120, (label and label:GetStringWidth() or 0) + 28), 22)
	-- Centred between the frame's bottom edge (about 4px of border) and the inset.
	local mid = (BUTTON_BAR + 4) / 2
	-- 24 in from each side: room on the right for the resize grip in the corner.
	f.button:SetPoint("RIGHT", parent, "BOTTOMRIGHT", -24, mid)
	f.weekly = blizzText(f, "GameFontNormalSmall", "detail")
	f.weekly:SetPoint("LEFT", parent, "BOTTOMLEFT", 24, mid)
	f.weekly:SetPoint("RIGHT", f.button, "LEFT", -8, 0) -- Truncates rather than runs under it.
	f.button:SetMotionScriptsWhileDisabled(true)
	f.button:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_TOP")
		GameTooltip:SetText(RESET_INSTANCES or "Reset all instances")
		GameTooltip:AddLine("Starts fresh copies of the dungeons you've been in.", 1, 1, 1, true)
		if not self:IsEnabled() then
			GameTooltip:AddLine("Not available right now: you need to be outside, and solo or the party leader.", 1, 0.13, 0.13, true)
		end
		GameTooltip:Show()
	end)
	f.button:SetScript("OnLeave", function() GameTooltip:Hide() end)
	f.button:SetScript("OnClick", function() ns.ConfirmReset() end)
	-- The button bar can't grow, so big text says less rather than lose the time.
	local WEEKLY = { "Weekly reset in %s", "Weekly reset %s", "Weekly %s", "%s" }
	function f:Update(now)
		local weekly = ns.WeeklyReset()
		local room = parent:GetWidth() - 24 - 24 - self.button:GetWidth() - 8
		self.weekly:SetText("")
		if weekly > 0 then
			for _, form in ipairs(WEEKLY) do
				self.weekly:SetText(form:format(ns.Duration(weekly)))
				if UI.TextWidth(self.weekly) <= room then break end
			end
		end
		self.button:SetEnabled(ns.CanResetInstances())
	end
	return f
end

function Blizzard.Empty(parent)
	return blizzText(parent, "GameFontDisable", "body")
end

-- Faction, class art and your face can change under an open panel: logging
-- in, a pandaren choosing a side, new gear on the portrait.
local function portraitChanged(unit)
	if unit and unit ~= "player" then return end
	if ns.UpdatePortraits then ns.UpdatePortraits() end
	if ns.UpdateMinimap then ns.UpdateMinimap() end
end
ns.On("PLAYER_ENTERING_WORLD", function() portraitChanged() end)
ns.On("NEUTRAL_FACTION_SELECT_RESULT", function() portraitChanged() end)
ns.On("UNIT_FACTION", portraitChanged)
ns.On("UNIT_PORTRAIT_UPDATE", portraitChanged)

-- A SharedMedia texture can register after the panel first draws (its
-- addon loads later): redraw once the chosen one turns up.
ns.OnLoad(function()
	if not LSM then return end
	LSM.RegisterCallback(ns, "LibSharedMedia_Registered", function(_, mediatype, key)
		if mediatype == "statusbar" and key == ns.db.barTexture then ns.Changed() end
	end)
end)

ns.Themes = { blizzard = Blizzard, dial = Dial, portals = Portals, sandglass = Sandglass }
ns.THEME_ORDER = { "blizzard", "dial", "portals", "sandglass" } -- Alphabetical; Blizzard is the default.

function ns.Theme()
	return ns.Themes[ns.db and ns.db.theme] or Blizzard
end
