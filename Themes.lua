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

function UI.Text(parent, font, size, hex, flags, layer)
	local fs = parent:CreateFontString(nil, layer or "OVERLAY")
	fs:SetFont(UI.FONTS[font] or font, size, flags or "")
	if hex then fs:SetTextColor(UI.RGB(hex)) end
	fs:SetWordWrap(false)
	fs:SetJustifyV("MIDDLE")
	return fs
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
	b.text = UI.Text(b, style.font, style.size, style.color)
	b.text:SetPoint("CENTER")
	b.text:SetText(label)
	b:SetSize(b.text:GetStringWidth() + (style.padX or 0) * 2, style.height or 18)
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
	b:SetScript("OnClick", function() ns.ResetInstances() end)
	return b
end

local function footer(parent, style)
	local f = container(parent, 22)
	f.weekly = UI.Text(f, "narrow", 12, style.sub)
	f.weekly:SetPoint("LEFT")
	f.button = textButton(f, RESET_INSTANCES and RESET_INSTANCES:gsub("%.%.%.$", "") or "Reset instances", style.button)
	f.button:SetPoint("RIGHT")
	function f:Update(now)
		local weekly = ns.WeeklyReset()
		self.weekly:SetText(weekly > 0 and ("Weekly reset in %s"):format(ns.Duration(weekly)) or "")
		self.button:SetShown(not CanShowResetInstances or CanShowResetInstances())
	end
	return f
end

-- Up to `max` icons in a row for bosses killed, then "3 / 5" or "cleared".
local function bossRow(parent, file, killedHex, aliveHex, aliveAlpha, size, gap, textHex)
	local f = container(parent, size)
	f.icons = {}
	f.text = UI.Text(f, "narrow", 12, textHex)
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
-- Portals: carved slate and arcane light (the default).
------------------------------------------------------------------------
local P = {
	bgTop = "23272e", bg = "1a1d22", edge = "4a515b", outer = "0a0b0d", title = "cfd8ff", text = "dfe6ee",
	sub = "8d97a3", arc = "8fb8ff", violet = "7b5cf0", bone = "e9dcc0", dim = "4f5763", well = "0b0d11",
	rim = "3d434c", rimFree = "59607a", warn = "ff8c7a",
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
	local bg = UI.Rect(frame, P.bg, 1, "BACKGROUND", -8)
	UI.Gradient(bg, "VERTICAL", P.bg, 1, P.bgTop, 1)
	bg:SetAllPoints()
	local grain = UI.Rect(frame, "ffffff", 0.015, "BACKGROUND", -7)
	grain:SetAllPoints()
	local aura = UI.Tex(frame, "Glow", "BACKGROUND", "6e78ff", 0.22, -6)
	aura:SetBlendMode("ADD")
	aura:SetPoint("TOP", frame, "TOP", 0, 40)
	aura:SetSize(360, 200)
	UI.Border(frame, P.outer, 1, 0)
	UI.Border(frame, P.edge, 0.9, 1)
	UI.Border(frame, "ffffff", 0.05, 2)
	frame.title = UI.Text(frame, "morpheus", 16, P.title)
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
	f.summary = UI.Text(f, "friz", 12, P.sub)
	f.summary:SetPoint("TOP", well, "BOTTOM", 0, -9)

	function f:Update(used, cap, now)
		local inner = self:GetWidth()
		local size = math.min(42, (inner - 16 - (cap - 1) * 6) / cap)
		local step = cap > 1 and (inner - 16 - size) / (cap - 1) or 0
		for i = 1, math.max(cap, #self.slots) do
			local slot = self.slots[i]
			if i <= cap then
				if not slot then
					slot = portalSlot(self)
					self.slots[i] = slot
				end
				slot:SetScale(size / 42)
				slot:ClearAllPoints()
				local x = (8 + size / 2 + (i - 1) * step) / (size / 42)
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
		self.summary:SetText(text)
	end
	return f
end

function Portals.Section(parent, label)
	local f = container(parent, 22)
	f.label = UI.Text(f, "morpheus", 11, "6f7a88")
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
	f.name = UI.Text(f, "friz", 13, P.text)
	f.name:SetPoint("TOPLEFT", 0, -3)
	f.time = UI.Text(f, "narrow", 12, P.sub)
	f.time:SetPoint("TOPRIGHT", 0, -4)
	f.lock = UI.Tex(f, "Lock", "ARTWORK", P.sub)
	f.lock:SetSize(11, 11)
	f.lock:SetPoint("RIGHT", f.time, "LEFT", -3, 0)
	f.name:SetPoint("RIGHT", f.lock, "LEFT", -8, 0)
	f.name:SetJustifyH("LEFT")
	f.bosses = bossRow(f, "Skull", P.bone, P.dim, 0.9, 12, 3, P.sub)
	f.bosses:SetPoint("TOPLEFT", 0, -20)
	f.bosses:SetPoint("RIGHT")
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
			self:SetHeight(24)
		else
			self.name:SetTextColor(UI.RGB(P.text))
			self.time:SetText(ns.Duration(lock.expires - now))
			self.lock:Show()
			self.bosses:Show()
			self.bosses:Set(lock.killed, lock.total)
			self:SetHeight(38)
		end
	end
	return f
end

local function altRow(parent, nameFont, subHex)
	local f = container(parent, 20)
	f.name = UI.Text(f, nameFont, 13)
	f.name:SetPoint("LEFT")
	f.summary = UI.Text(f, "narrow", 12, subHex)
	f.summary:SetPoint("RIGHT")
	f.summary:SetPoint("LEFT", f.name, "RIGHT", 10, 0)
	f.summary:SetJustifyH("RIGHT")
	function f:Set(item)
		self.name:SetText((item.char.name or item.key:match("^[^-]+")))
		self.name:SetTextColor(UI.RGB(UI.ClassHex(item.char.class)))
		self.summary:SetText(#item.saved > 0 and UI.AltSummary(item.saved) or "Nothing saved")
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
	local fs = UI.Text(parent, "friz", 12, P.sub)
	return fs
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
	frame.title = UI.Text(frame, "morpheus", 16, S.gold)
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
	f.summary = UI.Text(f, "friz", 12, S.sub)
	f.summary:SetPoint("BOTTOM", 0, 2)
	function f:Update(used, cap, now)
		local inner = self:GetWidth()
		local scale = math.min(1, (inner - (cap - 1) * 4) / cap / (GLASS + 8))
		local step = cap > 1 and (inner - GLASS * scale) / (cap - 1) or 0
		for i = 1, math.max(cap, #self.slots) do
			local slot = self.slots[i]
			if i <= cap then
				if not slot then
					slot = hourglassSlot(self)
					self.slots[i] = slot
				end
				slot:SetScale(scale)
				slot:ClearAllPoints()
				slot:SetPoint("TOPLEFT", self, "TOPLEFT", ((i - 1) * step) / scale, 0)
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
		self.summary:SetText(text)
	end
	return f
end

function Sandglass.Section(parent, label)
	local f = container(parent, 24)
	f.label = UI.Text(f, "morpheus", 11, S.edge)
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
	f.name = UI.Text(f, "friz", 13, S.gold)
	f.name:SetPoint("TOPLEFT", 0, -3)
	f.time = UI.Text(f, "narrow", 12, S.sub)
	f.time:SetPoint("TOPRIGHT", 0, -4)
	f.name:SetPoint("RIGHT", f.time, "LEFT", -8, 0)
	f.name:SetJustifyH("LEFT")
	f.bosses = bossRow(f, "Diamond", S.sand, S.edge, 0.55, 9, 4, S.sub)
	f.bosses:SetPoint("TOPLEFT", 0, -20)
	f.bosses:SetPoint("RIGHT")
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
			self:SetHeight(24)
		else
			self.name:SetTextColor(UI.RGB(S.gold))
			self.time:SetText("resets in " .. ns.Duration(lock.expires - now))
			self.bosses:Show()
			self.bosses:Set(lock.killed, lock.total)
			self:SetHeight(38)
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
	return UI.Text(parent, "friz", 12, S.sub)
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
	frame.title = UI.Text(frame, "narrow", 13, D.sub)
	frame.title:SetPoint("TOPLEFT", 14, -12)
	frame.title:SetText("LOCKOUTS")
	frame.close = closeButton(frame, D.sub)
	frame.headerHeight = 34
end

function Dial.Slots(parent)
	local f = container(parent, DIAL + 4)
	f.dial = dial(f)
	f.dial:SetPoint("TOPLEFT")
	f.rows = {}
	for i, label in ipairs({ "Entries", "Last entered", "Weekly reset", "Counting" }) do
		local key = UI.Text(f, "narrow", 14, D.sub)
		key:SetPoint("TOPLEFT", f.dial, "TOPRIGHT", 14, -8 - (i - 1) * 21)
		key:SetText(label)
		local value = UI.Text(f, "narrow", 14, D.text)
		value:SetPoint("TOPRIGHT", f, "TOPRIGHT", 0, -8 - (i - 1) * 21)
		value:SetPoint("LEFT", key, "RIGHT", 6, 0)
		value:SetJustifyH("RIGHT")
		f.rows[i] = value
	end
	function f:Update(used, cap, now)
		self.dial:Update(used, cap, now)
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
	f.label = UI.Text(f, "narrow", 11, D.sub)
	f.label:SetPoint("BOTTOMLEFT", 0, 4)
	f.label:SetText(label)
	f.note = UI.Text(f, "narrow", 11, D.sub)
	f.note:SetPoint("BOTTOMRIGHT", 0, 4)
	f.note:SetText(note and note:upper() or "")
	return f
end

-- Characters down the side, raids across the top.
function Dial.Matrix(parent)
	local f = container(parent, 20)
	f.cells = {}
	f.lines = {}
	f.empty = UI.Text(f, "narrow", 13, D.sub)
	f.empty:SetPoint("TOPLEFT", 0, -4)
	local NAME_W, ROW_H = 84, 22
	local function cell(i)
		local c = f.cells[i]
		if not c then
			c = {}
			c.text = UI.Text(f, "narrow", 13, D.text)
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
			self:SetHeight(24)
			return
		end
		self.empty:Hide()
		-- Four raids across; more wrap into another block below.
		local perRow = math.min(#raids, 4)
		local colW = (self:GetWidth() - NAME_W) / perRow
		local n, rule, top = 0, 0, 0
		local function put(text, hex, x, y, justify)
			n = n + 1
			local c = cell(n)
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
				put(ns.ShortName(raids[j]):upper(), D.sub, NAME_W + (j - first) * colW, top)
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
	return UI.Text(parent, "narrow", 13, D.sub)
end

------------------------------------------------------------------------
-- Blizzard: Forever's own window, buttons and fonts, as if the game
-- shipped it. The frame is ButtonFrameTemplate, so it picks up whatever
-- art Forever gives its other windows.
------------------------------------------------------------------------
local PORTRAIT = "Interface\\EncounterJournal\\UI-EJ-PortraitIcon"
local ENTRY_ICON = "Interface\\Icons\\Achievement_Dungeon_ClassicDungeonMaster"
local SLOT = 36

local function blizzText(parent, fontObject, justify)
	local fs = parent:CreateFontString(nil, "OVERLAY", fontObject)
	fs:SetWordWrap(false)
	fs:SetJustifyH(justify or "LEFT")
	return fs
end

-- An action-button-like slot: the entry icon, the game's own cooldown sweep
-- while it's used, and the time it frees up underneath.
local function entrySlot(parent)
	local s = CreateFrame("Frame", nil, parent)
	s:SetSize(SLOT, SLOT + 18)
	s.icon = s:CreateTexture(nil, "BORDER")
	s.icon:SetSize(SLOT, SLOT)
	s.icon:SetPoint("TOP")
	if s.icon:SetTexture(ENTRY_ICON) == false then
		s.icon:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark")
	end
	-- The same frame Forever puts around the character sheet's item slots.
	s.border = s:CreateTexture(nil, "ARTWORK")
	s.border:SetTexture("Interface\\Buttons\\UI-Quickslot2")
	s.border:SetSize(SLOT * 47 / 37, SLOT * 47 / 37)
	s.border:SetPoint("CENTER", s.icon, "CENTER", 0, -1)
	s.cd = CreateFrame("Cooldown", nil, s, "CooldownFrameTemplate")
	s.cd:ClearAllPoints()
	s.cd:SetAllPoints(s.icon)
	s.cd:SetHideCountdownNumbers(true)
	s.time = blizzText(s, "GameFontHighlightSmall", "CENTER")
	s.time:SetPoint("TOP", s.icon, "BOTTOM", 0, -5)

	function s:Set(state, entry, now)
		if state == "free" then
			self.cd:Hide()
			self.cdFor = nil
			self.icon:SetVertexColor(1, 1, 1)
			self.time:SetText("Ready")
			self.time:SetTextColor(0.12, 1, 0)
			return
		end
		if self.cdFor ~= entry.t then
			self.cd:SetCooldown(GetTime() - (now - entry.t), HOUR)
			self.cdFor = entry.t
		end
		self.cd:Show()
		self.icon:SetVertexColor(0.6, 0.6, 0.6)
		self.time:SetText(ns.Clock(entry.t + HOUR - now))
		if state == "next" then
			self.time:SetTextColor(1, 0.82, 0)
		else
			self.time:SetTextColor(1, 1, 1)
		end
	end
	return s
end

local Blizzard = {
	key = "blizzard",
	label = "Blizzard",
	icon = PORTRAIT,
	template = "ButtonFrameTemplate",
	width = 320,
	pad = 14,
	bottomPad = 0, -- The footer sits in the frame's button bar.
	footerGap = 8,
	raidsLabel = RAIDS or "Raids",
	raidsNote = "Resets in",
	altsLabel = "Other characters",
	alts = "list",
}

function Blizzard.Skin(frame)
	frame:SetTitle("Instance Lockouts")
	frame:SetPortraitToAsset(PORTRAIT)
	frame.CloseButton:SetScript("OnClick", function() frame:Hide() end)
	-- The strip beside the portrait, above the inset: this hour at a glance.
	frame.entriesLabel = blizzText(frame, "GameFontNormal")
	frame.entriesLabel:SetPoint("TOPLEFT", 66, -31)
	frame.entriesLabel:SetText("Dungeon entries")
	frame.entriesCount = blizzText(frame, "GameFontHighlight", "RIGHT")
	frame.entriesCount:SetPoint("TOPRIGHT", -14, -31)
	frame.entriesNote = blizzText(frame, "GameFontHighlightSmall")
	frame.entriesNote:SetPoint("TOPLEFT", frame.entriesLabel, "BOTTOMLEFT", 0, -4)
	frame.headerHeight = 70
end

function Blizzard.Slots(parent)
	local f = container(parent, SLOT + 18 + 6)
	f.slots = {}
	function f:Update(used, cap, now)
		local inner = self:GetWidth()
		local scale = math.min(1, (inner - (cap - 1) * 6) / cap / SLOT)
		local gap = cap > 1 and math.min(14, (inner - cap * SLOT * scale) / (cap - 1)) or 0
		local span = cap * SLOT * scale + (cap - 1) * gap
		local left = (inner - span) / 2
		for i = 1, math.max(cap, #self.slots) do
			local slot = self.slots[i]
			if i <= cap then
				if not slot then
					slot = entrySlot(self)
					self.slots[i] = slot
				end
				slot:SetScale(scale)
				slot:ClearAllPoints()
				slot:SetPoint("TOPLEFT", self, "TOPLEFT", (left + (i - 1) * (SLOT * scale + gap)) / scale, -4 / scale)
				slot:Show()
				local entry = used[i]
				slot:Set(entry and (i == 1 and "next" or "used") or "free", entry, now)
			elseif slot then
				slot:Hide()
			end
		end
		local frame = self:GetParent()
		local remaining = math.max(0, cap - #used)
		frame.entriesCount:SetText(("%d / %d"):format(#used, cap))
		if remaining == 0 then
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

-- A column header like the Raid Information window's.
function Blizzard.Section(parent, label, note)
	local f = container(parent, 24)
	local function tab(l, r)
		local t = f:CreateTexture(nil, "BACKGROUND")
		t:SetTexture("Interface\\FriendsFrame\\WhoFrame-ColumnTabs")
		t:SetTexCoord(l, r, 0, 0.75)
		return t
	end
	local left, right, mid = tab(0, 0.078125), tab(0.90625, 0.96875), tab(0.078125, 0.90625)
	left:SetWidth(5)
	left:SetPoint("TOPLEFT")
	left:SetPoint("BOTTOMLEFT")
	right:SetWidth(4)
	right:SetPoint("TOPRIGHT")
	right:SetPoint("BOTTOMRIGHT")
	mid:SetPoint("TOPLEFT", left, "TOPRIGHT")
	mid:SetPoint("BOTTOMRIGHT", right, "BOTTOMLEFT")
	f.label = blizzText(f, "GameFontHighlightSmall")
	f.label:SetPoint("LEFT", 8, 0)
	f.label:SetText(label)
	f.note = blizzText(f, "GameFontHighlightSmall", "RIGHT")
	f.note:SetPoint("RIGHT", -8, 0)
	f.note:SetText(note or "")
	return f
end

function Blizzard.RaidRow(parent)
	local f = container(parent, 34)
	f.name = blizzText(f, "GameFontNormal")
	f.name:SetPoint("TOPLEFT", 6, -4)
	f.time = blizzText(f, "GameFontHighlightSmall", "RIGHT")
	f.time:SetPoint("TOPRIGHT", -6, -5)
	f.name:SetPoint("RIGHT", f.time, "LEFT", -8, 0)
	f.progress = blizzText(f, "GameFontHighlightSmall")
	f.progress:SetPoint("TOPLEFT", 6, -20)
	function f:Set(lock, now)
		self.name:SetText(lock.name)
		if lock.unsaved then
			self.name:SetTextColor(0.5, 0.5, 0.5)
			self.time:SetText("Not saved")
			self.time:SetTextColor(0.5, 0.5, 0.5)
			self.progress:Hide()
			self:SetHeight(22)
			return
		end
		self.name:SetTextColor(1, 0.82, 0)
		self.time:SetText(ns.Duration(lock.expires - now))
		self.time:SetTextColor(1, 1, 1)
		if lock.total > 0 and lock.killed >= lock.total then
			self.progress:SetText("Cleared")
			self.progress:SetTextColor(0.12, 1, 0)
		else
			self.progress:SetText(("%d/%d bosses defeated"):format(lock.killed, lock.total))
			self.progress:SetTextColor(0.8, 0.8, 0.8)
		end
		self.progress:Show()
		self:SetHeight(34)
	end
	return f
end

function Blizzard.AltRow(parent)
	local f = container(parent, 20)
	f.name = blizzText(f, "GameFontNormal")
	f.name:SetPoint("LEFT", 6, 0)
	f.summary = blizzText(f, "GameFontHighlightSmall", "RIGHT")
	f.summary:SetPoint("RIGHT", -6, 0)
	f.summary:SetPoint("LEFT", f.name, "RIGHT", 10, 0)
	function f:Set(item)
		self.name:SetText(item.char.name or item.key:match("^[^-]+"))
		self.name:SetTextColor(UI.RGB(UI.ClassHex(item.char.class)))
		self.summary:SetText(#item.saved > 0 and UI.AltSummary(item.saved) or "Nothing saved")
	end
	return f
end

-- The weekly reset on the left of the button bar, a standard red button on the right.
function Blizzard.Footer(parent)
	local f = container(parent, 26)
	f.weekly = blizzText(f, "GameFontNormalSmall")
	f.weekly:SetPoint("BOTTOMLEFT", parent, "BOTTOMLEFT", 12, 9)
	f.button = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
	f.button:SetText(RESET_INSTANCES and RESET_INSTANCES:gsub("%.%.%.$", "") or "Reset instances")
	local label = f.button:GetFontString()
	f.button:SetSize(math.max(120, (label and label:GetStringWidth() or 0) + 28), 22)
	f.button:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", -6, 3)
	f.button:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_TOP")
		GameTooltip:SetText(RESET_INSTANCES or "Reset all instances")
		GameTooltip:AddLine("Starts fresh copies of the dungeons you've been in. Works when you're solo or the party leader and everyone is outside.", 1, 1, 1, true)
		GameTooltip:Show()
	end)
	f.button:SetScript("OnLeave", function() GameTooltip:Hide() end)
	f.button:SetScript("OnClick", function() ns.ResetInstances() end)
	function f:Update(now)
		local weekly = ns.WeeklyReset()
		self.weekly:SetText(weekly > 0 and ("Weekly reset in %s"):format(ns.Duration(weekly)) or "")
		self.button:SetShown(not CanShowResetInstances or CanShowResetInstances())
	end
	return f
end

function Blizzard.Empty(parent)
	return blizzText(parent, "GameFontDisable")
end

ns.Themes = { portals = Portals, sandglass = Sandglass, dial = Dial, blizzard = Blizzard }
ns.THEME_ORDER = { "portals", "sandglass", "dial", "blizzard" }

function ns.Theme()
	return ns.Themes[ns.db and ns.db.theme] or Portals
end
