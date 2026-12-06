-- A fake WoW Forever client: enough API to load every Instance Lockout Tracker file (and
-- the real embedded libraries) against stand-in frames, then drive it with
-- events, slash commands and a clock. Run the tests from the repo root.
local M = {}

local function tocFiles(root)
	local files = {}
	for line in io.lines(root .. "/InstanceLockoutTracker.toc") do
		line = line:gsub("\r", "")
		if line ~= "" and not line:find("^##") then
			files[#files + 1] = (line:gsub("\\", "/"))
		end
	end
	return files
end
M.tocFiles = tocFiles

-- Stand-in widgets: every capitalized method exists. The ones Instance Lockout Tracker
-- reads back (text, size, shown state, scripts, points) keep real state.
local noop = function() end
local Widget = {}
Widget.__index = function(_, key)
	if Widget[key] then return Widget[key] end
	if type(key) == "string" and key:find("^%u") then return noop end
	return nil
end
M.Widget = Widget

local all -- Every widget made, so W.fire can reach the event frames.

local function widget(kind, parent, name)
	local w = setmetatable({ _kind = kind, _parent = parent, _name = name, _scripts = {}, _events = {}, _text = "",
		_shown = true, _w = 0, _h = 0, _points = {}, _lines = {} }, Widget)
	all[#all + 1] = w
	return w
end
M.widget = widget

function Widget:SetScript(k, fn) self._scripts[k] = fn end
function Widget:GetScript(k) return self._scripts[k] end
function Widget:HookScript(k, fn)
	local old = self._scripts[k]
	self._scripts[k] = function(...)
		if old then old(...) end
		fn(...)
	end
end
function Widget:RegisterEvent(e) self._events[e] = true end
function Widget:UnregisterEvent(e) self._events[e] = nil end
function Widget:IsEventRegistered(e) return self._events[e] or false end
function Widget:SetText(t) self._text = t == nil and "" or tostring(t) end
function Widget:GetText() return self._text end
-- Roughly the real fonts: Arial Narrow runs about 0.42 em a character, Friz
-- Quadrata and the rest about 0.5. Colour codes take no room.
local function textWidth(self, text)
	local plain = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
	local widest = 0
	for line in (plain .. "\n"):gmatch("(.-)\n") do widest = math.max(widest, #line) end
	local em = (self._font or ""):find("ARIALN") and 0.42 or 0.5
	return widest * (self._fontSize or 12) * em
end
function Widget:GetStringWidth() return textWidth(self, self._text) end
function Widget:GetUnboundedStringWidth() return textWidth(self, self._text) end
function Widget:SetWordWrap(on) self._wrap = on end
function Widget:Show()
	local was = self._shown
	self._shown = true
	if not was and self._scripts.OnShow then self._scripts.OnShow(self) end
end
function Widget:Hide()
	local was = self._shown
	self._shown = false
	if was and self._scripts.OnHide then self._scripts.OnHide(self) end
end
function Widget:SetShown(on) if on then self:Show() else self:Hide() end end
function Widget:IsShown() return self._shown end
function Widget:IsVisible() return self._shown end
function Widget:SetWidth(w) self._w = w end
function Widget:SetHeight(h) self._h = h end
function Widget:SetSize(w, h) self._w, self._h = w, h end
function Widget:GetWidth() return self._w end
function Widget:GetHeight() return self._h end
function Widget:GetSize() return self._w, self._h end
function Widget:SetPoint(...) self._points[#self._points + 1] = { ... } end
function Widget:ClearAllPoints() self._points = {} end
function Widget:GetPoint() return "CENTER", nil, "CENTER", 10, 20 end
function Widget:GetLeft() return self._left or 400 end
function Widget:GetTop() return self._top or 800 end
function Widget:GetScale() return self._scale or 1 end
function Widget:GetEffectiveScale() return 1 end
function Widget:GetCenter() return 900, 600 end
function Widget:GetFrameLevel() return 1 end
function Widget:SetFrameStrata(s) self._strata = s end
function Widget:GetFrameStrata() return self._strata or "MEDIUM" end
function Widget:GetParent() return self._parent end
function Widget:GetName() return self._name end
function Widget:GetVertexColor() return 1, 1, 1, 1 end
function Widget:SetTexture(t, wrapH, wrapV)
	self._texture = t
	self._wrap = wrapH and { wrapH, wrapV }
	return true
end
function Widget:SetHorizTile(on) self._horizTile = on end
function Widget:SetVertTile(on) self._vertTile = on end
function Widget:SetTexCoord(...) self._texCoord = { ... } end
function Widget:SetVertexColor(r, g, b, a) self._color = { r, g, b, a } end
function Widget:SetColorTexture(r, g, b, a) self._color = { r, g, b, a or 1 } end
function Widget:SetTextColor(r, g, b, a) self._color = { r, g, b, a } end
function Widget:SetDesaturated(on) self._desaturated = on end
function Widget:SetAlpha(a) self._alpha = a end
function Widget:SetScale(s) self._scale = s end
function Widget:StartSizing(point, fromMouse) self._sizing = { point, fromMouse } end
function Widget:StopMovingOrSizing() self._sizing = nil end
function Widget:SetEnabled(on) self._enabled = on and true or false end
function Widget:IsEnabled() return self._enabled ~= false end
function Widget:SetCooldown(start, duration) self._cooldown = { start, duration } end
function Widget:SetFont(file, size, flags)
	assert(type(file) == "string" and type(size) == "number", "SetFont needs a file and a size")
	self._font, self._fontSize, self._flags = file, size, flags
end
-- Like the client: a font object brings its whole style, not just the face.
-- Its size, its colour, and its alignment (centred, unless the object's name
-- says Left or Right), replacing whatever the string had.
local FONT_COLORS = { Normal = { 1, 0.82, 0 }, Highlight = { 1, 1, 1 }, Disable = { 0.5, 0.5, 0.5 } }
function Widget:SetFontObject(object)
	assert(type(object) == "string", "font object by name")
	self._font, self._flags, self._fontObject = "Fonts\\" .. object .. ".ttf", "", object
	self._fontSize = object:find("Small") and 10 or 12
	self._justifyH = object:find("Left$") and "LEFT" or object:find("Right$") and "RIGHT" or "CENTER"
	self._justifyV = "MIDDLE"
	local kind = object:match("^GameFont(%u%l+)")
	local c = FONT_COLORS[kind] or { 1, 1, 1 }
	self._color = { c[1], c[2], c[3] }
end
function Widget:SetJustifyH(h) self._justifyH = h end
function Widget:SetJustifyV(v) self._justifyV = v end
function Widget:GetJustifyH() return self._justifyH or "CENTER" end
function Widget:GetJustifyV() return self._justifyV or "MIDDLE" end
function Widget:GetTextColor() local c = self._color or { 1, 1, 1 } return c[1], c[2], c[3], c[4] or 1 end
function Widget:GetFont() return self._font, self._fontSize, self._flags end
function Widget:SetGradient(orientation, a, b)
	assert(orientation == "VERTICAL" or orientation == "HORIZONTAL", "bad gradient orientation")
	assert(type(a) == "table" and type(b) == "table", "SetGradient takes colors")
end
function Widget:CreateTexture(_, layer, _, sublevel)
	local t = widget("Texture", self)
	t._layer, t._sublevel = layer, sublevel
	return t
end
function Widget:CreateMaskTexture() return widget("MaskTexture", self) end
function Widget:CreateFontString() return widget("FontString", self) end
function Widget:CreateAnimationGroup()
	local g = widget("AnimationGroup", self)
	g._playing = false
	function g:CreateAnimation(kind) return widget(kind, self) end
	function g:Play() self._playing = true end
	function g:Stop() self._playing = false end
	function g:IsPlaying() return self._playing end
	return g
end
-- Tooltips record their lines.
function Widget:ClearLines() self._lines = {} end
function Widget:AddLine(text) self._lines[#self._lines + 1] = tostring(text) end
function Widget:AddDoubleLine(a, b) self._lines[#self._lines + 1] = tostring(a) .. " | " .. tostring(b) end
function Widget:IsOwned() return self._shown end
function Widget:SetOwner(owner) self._owner = owner; self._shown = true end

-- opts.setup(W): runs before the files load, to change the fake client.
function M.install(root, savedDB, opts)
	opts = opts or {}
	all = {}
	local W = {
		now = 1765000000, -- GetServerTime()
		clock = 5000, -- GetTime()
		printed = {},
		timers = {},
		inside = false, -- In an instance?
		kind = "none",
		instance = nil, -- { name, map }
		guids = {}, -- unit -> GUID
		secret = {}, -- value -> true for values the client hides
		saved = {}, -- GetSavedInstanceInfo rows
		group = false, -- In a group?
		leader = false, -- Its leader?
		resets = 0,
		raidInfoRequests = 0,
		weekly = 4 * 86400 + 6 * 3600 + 720,
		player = { name = "Vexa", realm = "Doomhowl", class = "ROGUE", level = 60, faction = "Alliance" },
		missingFiles = {}, -- Paths GetFileIDFromPath can't find.
		locale = "enUS",
	}
	W.all = function() return all end

	_G.print = function(...)
		local parts = {}
		for i = 1, select("#", ...) do parts[#parts + 1] = tostring((select(i, ...))) end
		W.printed[#W.printed + 1] = table.concat(parts, " ")
	end
	_G.time = function() return W.now end
	_G.GetServerTime = function() return W.now end
	_G.GetTime = function() return W.clock end
	_G.date = os.date
	_G.GetBuildInfo = function() return "1.60.1", "71139", "Nov 1 2026", 16001 end
	_G.GetLocale = function() return W.locale end
	_G.STANDARD_TEXT_FONT = "Fonts\\FRIZQT__.TTF"
	_G.C_AddOns = { GetAddOnMetadata = function(_, field) return field == "Version" and "@project-version@" or nil end }
	_G.strtrim = function(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end
	_G.strsplit = function(sep, s)
		local out = {}
		for part in (s .. sep):gmatch("(.-)" .. sep:gsub("%p", "%%%0")) do out[#out + 1] = part end
		return unpack(out)
	end
	_G.wipe = function(t) for k in pairs(t) do t[k] = nil end return t end
	_G.tinsert = table.insert
	_G.securecallfunction = function(fn, ...) return fn(...) end
	_G.issecretvalue = function(v) return W.secret[v] == true end
	_G.UnitFullName = function(unit) if unit == "player" then return W.player.name, W.player.realm end end
	_G.UnitName = function(unit) if unit == "player" then return W.player.name end end
	_G.UnitClass = function(unit) if unit == "player" then return "Rogue", W.player.class end end
	-- Lua 5.1 has no bit library; LibSharedMedia needs band.
	_G.bit = _G.bit or { band = function(a, b)
		local r, p = 0, 1
		while a > 0 and b > 0 do
			if a % 2 == 1 and b % 2 == 1 then r = r + p end
			a, b, p = math.floor(a / 2), math.floor(b / 2), p * 2
		end
		return r
	end }
	_G.geterrorhandler = function() return function(msg) error(msg, 2) end end
	_G.C_UIFileAsset = { IsKnownFile = function(file)
		if type(file) == "string" and W.missingFiles[file] then return false end
		return true
	end }
	_G.SetCursor = function(name) W.cursorName = name end
	_G.UnitFactionGroup = function(unit) if unit == "player" then return W.player.faction, W.player.faction end end
	_G.CLASS_ICON_TCOORDS = { ROGUE = { 0.49609375, 0.7421875, 0, 0.25 }, MAGE = { 0.25, 0.49609375, 0, 0.25 } }
	_G.GetFileIDFromPath = function(path)
		if W.missingFiles[path] or W.missingFiles[(path:gsub("%.blp$", ""))] then return nil end
		return 12345
	end
	-- Like the real one, it leaves the texture's crop alone.
	_G.SetPortraitTexture = function(texture, unit) texture._texture = "portrait:" .. unit end
	_G.UnitLevel = function(unit) if unit == "player" then return W.player.level end end
	_G.UnitGUID = function(unit) return W.guids[unit] end
	_G.GetNormalizedRealmName = function() return W.player.realm end
	_G.IsInInstance = function() return W.inside, W.kind end
	_G.GetInstanceInfo = function()
		if not W.instance then return "Eastern Kingdoms", "none", 0, "", 0, 0, false, 0 end
		return W.instance.name, W.kind, 1, "Normal", 5, 0, false, W.instance.map
	end
	_G.GetNumSavedInstances = function() return #W.saved end
	_G.GetSavedInstanceInfo = function(i)
		local s = W.saved[i]
		return s.name, i, s.reset, 3, s.locked ~= false, false, 0, s.raid ~= false, s.size or 20, "Normal",
			s.total, s.killed, false, s.map or 0
	end
	_G.RequestRaidInfo = function() W.raidInfoRequests = W.raidInfoRequests + 1 end
	-- Forever's answer even when you can reset; the addon mustn't rely on it.
	_G.CanShowResetInstances = function() return false end
	_G.IsInGroup = function() return W.group end
	_G.UnitIsGroupLeader = function() return W.leader end
	_G.HasLFGRestrictions = function() return false end
	_G.hooksecurefunc = function(name, fn)
		local original = _G[name]
		_G[name] = function(...)
			local results = { original(...) }
			fn(...)
			return unpack(results)
		end
	end
	_G.InCombatLockdown = function() return W.combat end
	W.cursor = { 0, 0 }
	_G.GetCursorPosition = function() return W.cursor[1], W.cursor[2] end
	_G.ColoredProgressBarMixin = { ColorType = { Red = 1, Green = 2, Blue = 3, White = 4 } }
	_G.ResetInstances = function() W.resets = W.resets + 1 end
	_G.C_DateAndTime = { GetSecondsUntilWeeklyReset = function() return W.weekly end }
	_G.C_Texture = { GetAtlasInfo = function() return nil end }
	_G.CreateColor = function(r, g, b, a) return { r = r, g = g, b = b, a = a } end
	_G.C_ClassColor = {
		GetClassColor = function(class)
			return { GenerateHexColor = function() return class == "ROGUE" and "fffff468" or "ffc69b6d" end }
		end,
	}
	_G.RESET_INSTANCES = "Reset all instances"
	_G.UISpecialFrames = {}

	_G.C_Timer = {
		After = function(seconds, fn) W.timers[#W.timers + 1] = { at = W.clock + seconds, fn = fn } end,
		NewTimer = function(seconds, fn)
			local timer = { at = W.clock + seconds, fn = fn }
			timer.Cancel = function() timer.cancelled = true end
			W.timers[#W.timers + 1] = timer
			return timer
		end,
		NewTicker = function(seconds, fn)
			local ticker = { cancelled = false }
			local function schedule()
				W.timers[#W.timers + 1] = {
					at = W.clock + seconds,
					fn = function()
						if ticker.cancelled then return end
						fn(ticker)
						schedule()
					end,
				}
			end
			ticker.Cancel = function() ticker.cancelled = true end
			ticker.IsCancelled = function() return ticker.cancelled end
			schedule()
			return ticker
		end,
	}

	_G.CreateFrame = function(kind, name, parent, template)
		local f = widget(kind, parent, name)
		if name then _G[name] = f end
		f._template = template
		if template == "ButtonFrameTemplate" then
			-- The parts of Blizzard's window the Blizzard theme touches.
			f.CloseButton = widget("Button", f)
			f.Inset = widget("Frame", f)
			f.TitleText = widget("FontString", f)
			function f:SetTitle(text) self.TitleText:SetText(text) end
			function f:GetTitleText() return self.TitleText end
			f.portrait = widget("Texture", f)
			function f:GetPortrait() return self.portrait end
			function f:SetPortraitToAsset(file) self.portrait:SetTexture(file) end
		elseif template == "ColoredProgressBarTemplate" then
			-- Forever's progress bar (Blizzard_SharedXML/Camelot/ProgressBars).
			f.Text = widget("FontString", f)
			f.FillArea = widget("Frame", f)
			f.Fill = widget("Texture", f)
			function f:SetText(text) self.Text:SetText(text) end
			function f:SetFillPercent(p) self._fill = math.min(1, math.max(0, p)) end
			function f:SetFillTextureByColorType(c) self._colorType = c end
		elseif template == "UIPanelButtonTemplate" then
			f.Text = widget("FontString", f)
			function f:SetText(text) self.Text:SetText(text) end
			function f:GetFontString() return self.Text end
		end
		return f
	end
	_G.UIParent = widget("Frame", nil, "UIParent")
	_G.UIParent:SetSize(1920, 1080)
	_G.Minimap = widget("Frame", _G.UIParent, "Minimap")
	_G.GameTooltip = widget("GameTooltip", _G.UIParent, "GameTooltip")
	_G.GameTooltip._shown = false
	-- Blizzard's Settings window: 920 x 724, HIGH strata, centred.
	_G.SettingsPanel = widget("Frame", _G.UIParent, "SettingsPanel")
	_G.SettingsPanel._shown = false
	_G.SettingsPanel:SetSize(920, 724)
	_G.SettingsPanel._left, _G.SettingsPanel._top = 500, 902
	_G.SettingsPanel._strata = "HIGH"
	_G.HideUIPanel = function(f) f:Hide() end

	-- Native settings: settings write to their table and fire callbacks.
	local callbacks = {}
	W.settings = {}
	W.settingsOpened = nil
	_G.MinimalSliderWithSteppersMixin = { Label = { Right = 2 } }
	_G.CreateSettingsListSectionHeaderInitializer = function(text) return { header = text } end
	_G.CreateSettingsButtonInitializer = function(name, text, onClick) return { button = name, click = onClick } end
	_G.Settings = {
		VarType = { Boolean = "boolean", Number = "number", String = "string" },
		RegisterVerticalLayoutCategory = function(name)
			local layout = { items = {} }
			function layout:AddInitializer(i) self.items[#self.items + 1] = i end
			W.layout = layout
			return { name = name, GetID = function() return 77 end }, layout
		end,
		RegisterAddOnSetting = function(_, variable, key, tbl, varType, name, default)
			assert(type(tbl[key]) == varType, ("%s should be a %s, is %s"):format(key, varType, type(tbl[key])))
			local setting = { variable = variable, key = key, default = default }
			function setting:GetValue() return tbl[key] end
			function setting:SetValue(value)
				tbl[key] = value
				for _, fn in ipairs(callbacks[variable] or {}) do fn(nil, setting, value) end
			end
			function setting:NotifyUpdate()
				W.notified = W.notified or {}
				W.notified[key] = (W.notified[key] or 0) + 1
				for _, fn in ipairs(callbacks[variable] or {}) do fn(nil, setting, tbl[key]) end
			end
			W.settings[key] = setting
			return setting
		end,
		RegisterProxySetting = function(_, variable, varType, name, default, get, set)
			assert(type(get()) == varType, variable .. " getter type")
			local key = variable:gsub("^InstanceLockoutTracker_", "")
			local setting = { variable = variable, key = key, default = default }
			function setting:GetValue() return get() end
			-- Like the client's ApplyValue: no call to the setter if nothing changes.
			function setting:SetValue(value) if get() ~= value then set(value) end end
			function setting:GetDefaultValueDerived() return default end
			function setting:SetValueToDefault() self:SetValue(self:GetDefaultValueDerived()) end
			function setting:NotifyUpdate()
				W.notified = W.notified or {}
				W.notified[key] = (W.notified[key] or 0) + 1
			end
			W.settings[key] = setting
			return setting
		end,
		SetOnValueChangedCallback = function(variable, fn)
			callbacks[variable] = callbacks[variable] or {}
			table.insert(callbacks[variable], fn)
		end,
		CreateCheckbox = function() return {} end,
		CreateSliderOptions = function()
			return { SetLabelFormatter = function(self, _, fn) self.format = fn end }
		end,
		CreateSlider = function(_, setting, options)
			assert(type(options.format(setting:GetValue())) == "string")
			W.sliders = W.sliders or {}
			local init = { label = function() return options.format(setting:GetValue()) end }
			W.sliders[setting.key] = init
			return init
		end,
		CreateControlTextContainer = function()
			local c = { data = {} }
			function c:Add(value, label) self.data[#self.data + 1] = { value = value, label = label } end
			function c:GetData() return self.data end
			return c
		end,
		CreateDropdown = function(_, setting, options)
			local data = options()
			local found = false
			for _, d in ipairs(data) do if d.value == setting.default then found = true end end
			assert(found, "dropdown default missing from its options")
			local init = { setting = setting, data = data, options = options }
			function init:SetParentInitializer(parent, predicate) self.parent, self.predicate = parent, predicate end
			W.initializers = W.initializers or {}
			W.initializers[setting.key] = init
			return init
		end,
		RegisterAddOnCategory = function() end,
		-- Like the client: Settings is a "center" UI panel, and showing one
		-- runs CloseWindows(), which hides everything in UISpecialFrames.
		OpenToCategory = function(id)
			W.settingsOpened = id
			for _, name in ipairs(_G.UISpecialFrames) do
				local frame = _G[name]
				if frame and frame:IsShown() then frame:Hide() end
			end
			_G.SettingsPanel:Show()
		end,
	}

	-- Like the real client, SlashCmdList entries move into a hidden table
	-- the first time the chat box runs a command.
	local slashProxy = {}
	_G.SlashCmdList = setmetatable({}, { __index = slashProxy })
	_G.InstanceLockoutTrackerDB = savedDB
	_G.LibStub = nil

	function W.fire(event, ...)
		for _, f in ipairs(all) do
			if f._events[event] and f._scripts.OnEvent then f._scripts.OnEvent(f, event, ...) end
		end
	end

	-- Moves both clocks forward and runs any timers that came due.
	function W.advance(seconds)
		local target = W.clock + seconds
		while true do
			local soonest
			for i, timer in ipairs(W.timers) do
				if timer.at <= target and (not soonest or timer.at < W.timers[soonest].at) then soonest = i end
			end
			if not soonest then break end
			local timer = table.remove(W.timers, soonest)
			local step = timer.at - W.clock
			if step > 0 then
				W.clock = timer.at
				W.now = W.now + step
			end
			if not timer.cancelled then timer.fn() end
		end
		W.now = W.now + (target - W.clock)
		W.clock = target
	end

	function W.slash(msg)
		for key, fn in pairs(_G.SlashCmdList) do slashProxy[key] = fn end
		_G.SlashCmdList.INSTANCELOCKOUTTRACKER(msg)
	end

	-- Zone into a dungeon (or out, with no name).
	function W.zone(name, map, flags)
		flags = flags or {}
		if name then
			W.inside, W.kind = true, flags.kind or "party"
			W.instance = { name = name, map = map }
		else
			W.inside, W.kind, W.instance = false, "none", nil
		end
		W.guids = {}
		W.fire("PLAYER_ENTERING_WORLD", flags.login or false, flags.reload or false)
	end

	-- A creature in the current dungeon copy shows up on your target.
	function W.target(copy, map)
		W.guids.target = ("Creature-0-4212-%d-%s-12345-0000ABCDEF"):format(map or W.instance.map, copy)
		W.fire("PLAYER_TARGET_CHANGED")
	end

	function W.system(text)
		W.fire("CHAT_MSG_SYSTEM", text, "", "", "", "")
	end

	if opts.setup then opts.setup(W) end

	W.ns = {}
	for _, file in ipairs(tocFiles(root)) do
		local chunk = assert(loadfile(root .. "/" .. file))
		if file:find("^Libs/") then
			chunk()
		else
			chunk("InstanceLockoutTracker", W.ns)
		end
	end
	W.fire("ADDON_LOADED", "InstanceLockoutTracker")
	W.fire("PLAYER_LOGIN")
	if not opts.noWorld then W.zone(nil) end
	W.advance(0)
	W.db = _G.InstanceLockoutTrackerDB
	W.printed = {}
	return W
end

return M
