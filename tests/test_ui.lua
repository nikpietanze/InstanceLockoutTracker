-- Smoke tests for the panel in all four themes, the minimap button,
-- tooltip and options, against stand-in frames. They can't show that
-- anything looks right; they run every drawing path so typos and nil calls
-- fail here instead of in game.
-- Usage: lua5.1 tests/test_ui.lua [repo root]
local root = arg[1] or "."
package.path = root .. "/tests/?.lua;" .. package.path
local mock = require("wowmock")
local realPrint = print

local passed, failed = 0, 0
local function test(name, fn)
	local ok, err = pcall(fn)
	_G.print = realPrint
	if ok then
		passed = passed + 1
		print("  ok   " .. name)
	else
		failed = failed + 1
		print("  FAIL " .. name .. "\n       " .. tostring(err))
	end
end

local function eq(actual, expected, msg)
	if actual ~= expected then
		error((msg and (msg .. ": ") or "") .. "expected " .. tostring(expected) .. ", got " .. tostring(actual), 2)
	end
end

-- Every font string's text under a frame, joined, to search.
local function texts(W, frame)
	local out = {}
	local function under(w)
		local p = w
		while p do
			if p == frame then return true end
			p = p._parent
		end
		return false
	end
	for _, w in ipairs(W.all()) do
		if w._kind == "FontString" and w._shown and w._text ~= "" and under(w) then
			local parent, visible = w._parent, true
			while parent and parent ~= frame do
				if not parent._shown then visible = false end
				parent = parent._parent
			end
			if visible then out[#out + 1] = w._text end
		end
	end
	return table.concat(out, "\n")
end

local function has(haystack, needle, msg)
	if not haystack:find(needle, 1, true) then
		error((msg or "missing text") .. ": " .. needle .. "\n--- got:\n" .. haystack, 2)
	end
end

-- Three entries used, two raids saved, one alt with lockouts and one without.
local function busy(theme)
	local now = 1765000000
	local W = mock.install(root, {
		theme = theme,
		chars = {
			["Gorgrom-Doomhowl"] = { name = "Gorgrom", class = "WARRIOR", saved = {
				{ name = "Hyjal Summit", expires = now + 360000, killed = 5, total = 5, raid = true, size = 20 },
				{ name = "Barrow Deeps", expires = now + 360000, killed = 2, total = 4, raid = true, size = 10 },
			} },
			["Aldric-Doomhowl"] = { name = "Aldric", class = "MAGE", saved = {} },
		},
		known = {
			["Hyjal Summit"] = { total = 5, raid = true, size = 20 },
			["Barrow Deeps"] = { total = 4, raid = true, size = 10 },
			["Onyxia's Lair"] = { total = 1, raid = true, size = 40 },
		},
	})
	W.saved = {
		{ name = "Hyjal Summit", reset = 360000, total = 5, killed = 3, size = 20 },
		{ name = "Onyxia's Lair", reset = 360000, total = 1, killed = 1, size = 40 },
	}
	W.fire("UPDATE_INSTANCE_INFO")
	for i, age in ipairs({ 47 * 60, 31 * 60, 12 * 60 }) do
		table.insert(W.db.entries, { t = W.now - age, map = 2876, name = "Shaper's Terrace", char = "Vexa-Doomhowl" })
	end
	W.ns.Schedule()
	W.advance(0)
	return W
end

local function panel(W)
	return _G["InstanceLockoutTrackerPanel" .. W.ns.Theme().label]
end

print("UI smoke tests")

for _, theme in ipairs({ "portals", "sandglass", "dial", "blizzard" }) do
	test(theme .. ": opens with a busy hour and lockouts", function()
		local W = busy(theme)
		W.slash("")
		local f = panel(W)
		assert(f and f:IsShown(), "panel shown")
		assert(f:GetHeight() > 150, "panel has height: " .. f:GetHeight())
		local text = texts(W, f)
		if theme == "portals" then
			has(text, "2 portals open")
			has(text, "Hyjal Summit")
			has(text, "Barrow Deeps")
			has(text, "not saved")
			has(text, "Gorgrom")
			has(text, "Hyjal 5/5 · Barrow 2/4")
		elseif theme == "sandglass" then
			has(text, "3 of 5")
			has(text, "resets in 4d 4h")
			has(text, "free")
		elseif theme == "blizzard" then
			has(text, "Instance Lockouts")
			has(text, "3 / 5")
			has(text, "2 left · next in 13:00")
			has(text, "Ready")
			has(text, "3/5 bosses defeated")
			has(text, "Cleared")
			has(text, "Not saved")
			has(text, "Gorgrom")
			has(text, "Hyjal 5/5 · Barrow 2/4")
		else
			has(text, "3 / 5")
			has(text, "Shaper's Terrace")
			has(text, "HYJAL")
			has(text, "3/5")
			has(text, "Gorgrom")
		end
		has(text, "13:00", "the soonest entry's clock")
		has(text, "Weekly reset in")
	end)

	test(theme .. ": ticks, frees slots as they expire and fills up", function()
		local W = busy(theme)
		W.slash("")
		local f = panel(W)
		W.advance(5)
		has(texts(W, f), "12:55")
		W.advance(13 * 60)
		eq(W.ns.Left(), 3, "the oldest freed up")
		for i = 1, 3 do
			W.zone("Dungeon " .. i, 4000 + i)
			W.zone(nil)
		end
		W.advance(1)
		eq(W.ns.Left(), 0)
		local text = texts(W, f)
		if theme == "portals" then has(text, "Every portal is closed") end
		if theme == "sandglass" then has(text, "All 5 entries used") end
		if theme == "dial" then has(text, "5 / 5") end
		if theme == "blizzard" then has(text, "0 left") end
	end)

	test(theme .. ": empty state and a cap of 8", function()
		local W = mock.install(root, { theme = theme, cap = 8 })
		W.slash("")
		local text = texts(W, panel(W))
		if theme == "dial" then
			has(text, "No raid lockouts yet.")
			has(text, "FREE")
		elseif theme == "blizzard" then
			has(text, "No raid lockouts this week.")
			has(text, "All 8 available this hour")
		else
			has(text, "No raid lockouts this week.")
			has(text, theme == "portals" and "All 8 portals open" or "All 8 entries free")
		end
	end)
end

test("the panel toggles, closes with Esc and remembers where it was", function()
	local W = busy("portals")
	W.slash("")
	local f = panel(W)
	W.slash("")
	eq(f:IsShown(), false)
	local listed = false
	for _, name in ipairs(UISpecialFrames) do
		if name == "InstanceLockoutTrackerPanelPortals" then listed = true end
	end
	assert(listed, "in UISpecialFrames")
	f._scripts.OnDragStop(f)
	assert(W.db.window and W.db.window.point == "CENTER", "position saved")
end)

test("switching theme while open swaps panels", function()
	local W = busy("portals")
	W.slash("")
	local portals = panel(W)
	W.slash("theme dial")
	eq(portals:IsShown(), false)
	local dial = _G.InstanceLockoutTrackerPanelDial
	assert(dial and dial:IsShown(), "dial shown")
	W.settings.theme:SetValue("sandglass")
	eq(dial:IsShown(), false)
	assert(_G.InstanceLockoutTrackerPanelSandglass:IsShown(), "sandglass shown")
end)

test("blizzard: built on Forever's own window, and its close button works", function()
	local W = busy("blizzard")
	W.slash("")
	local f = panel(W)
	eq(f._template, "ButtonFrameTemplate")
	assert(f._portrait, "portrait set")
	eq(f.footer.button._template, "UIPanelButtonTemplate")
	f.CloseButton._scripts.OnClick(f.CloseButton)
	eq(f:IsShown(), false)
	local cooldowns = 0
	for _, w in ipairs(W.all()) do
		if w._kind == "Cooldown" and w._cooldown and w._shown then cooldowns = cooldowns + 1 end
	end
	eq(cooldowns, 3, "one sweep per used entry")
end)

test("dial: a fifth raid wraps to a second block instead of vanishing", function()
	local W = busy("dial")
	for _, name in ipairs({ "Molten Core", "Blackwing Lair", "Zul'Gurub" }) do
		W.db.known[name] = { total = 8, raid = true, size = 40 }
	end
	W.db.chars["Gorgrom-Doomhowl"].saved[3] =
		{ name = "Zul'Gurub", expires = W.now + 360000, killed = 3, total = 8, raid = true, size = 40 }
	W.slash("")
	local text = texts(W, panel(W))
	for _, short in ipairs({ "BARROW", "HYJAL", "ONYXIA", "MOLTEN", "BLACKWING", "ZUL" }) do
		has(text, short)
	end
	has(text, "3/8", "Gorgrom's Zul'Gurub progress")
end)

test("the ticker stops when the panel closes", function()
	local W = busy("portals")
	W.slash("")
	W.slash("")
	local before = #W.timers
	W.advance(10)
	assert(#W.timers <= before, "no ticker left running")
end)

test("portal slots set their cooldown once per entry", function()
	local W = busy("portals")
	W.slash("")
	local cooldowns = {}
	for _, w in ipairs(W.all()) do
		if w._kind == "Cooldown" and w._cooldown then cooldowns[#cooldowns + 1] = w end
	end
	eq(#cooldowns, 3)
	local first = cooldowns[1]._cooldown[1]
	W.advance(3)
	eq(cooldowns[1]._cooldown[1], first, "not restarted by the ticker")
	eq(cooldowns[1]._cooldown[2], 3600)
end)

test("reset button shows only when you can reset", function()
	local W = busy("portals")
	W.slash("")
	local f = panel(W)
	assert(f.footer.button:IsShown())
	W.canReset = false
	W.ns.Changed()
	W.advance(0)
	eq(f.footer.button:IsShown(), false)
	W.canReset = true
	W.ns.Changed()
	W.advance(0)
	f.footer.button._scripts.OnClick(f.footer.button)
	eq(W.resets, 1)
end)

test("minimap button: count, broker text, spin and hide", function()
	local W = busy("portals")
	local button = _G.LibDBIcon10_InstanceLockoutTracker
	assert(button, "LibDBIcon made the button")
	local badge
	for _, w in ipairs(W.all()) do
		if w._kind == "FontString" and w._parent == button then badge = w end
	end
	eq(badge:GetText(), "2")
	local broker = LibStub("LibDataBroker-1.1"):GetDataObjectByName("InstanceLockoutTracker")
	eq(broker.text, "2/5")
	eq(broker.icon, W.ns.MEDIA .. "IconPortals")
	W.slash("theme dial")
	W.advance(0)
	eq(broker.icon, W.ns.MEDIA .. "IconDial")
	W.settings.minimapButton:SetValue(false)
	eq(W.db.minimap.hide, true)
end)

test("tooltip lists the count, next free and your lockouts, and keeps ticking", function()
	local W = busy("portals")
	local broker = LibStub("LibDataBroker-1.1"):GetDataObjectByName("InstanceLockoutTracker")
	broker.OnEnter(_G.LibDBIcon10_InstanceLockoutTracker)
	local lines = table.concat(GameTooltip._lines, "\n")
	assert(lines:find("Instances this hour | 3 / 5", 1, true), lines)
	assert(lines:find("Next free | 13:00", 1, true), lines)
	assert(lines:find("Onyxia's Lair | Cleared", 1, true), lines)
	W.advance(2)
	lines = table.concat(GameTooltip._lines, "\n")
	assert(lines:find("Next free | 12:58", 1, true), lines)
	broker.OnLeave()
	eq(GameTooltip:IsShown(), false)
	W.db.tooltips = false
	broker.OnEnter(_G.LibDBIcon10_InstanceLockoutTracker)
	eq(GameTooltip:IsShown(), false)
end)

test("compartment click and hover", function()
	local W = busy("portals")
	InstanceLockoutTracker_OnCompartmentClick(nil, "LeftButton")
	assert(panel(W):IsShown())
	InstanceLockoutTracker_OnCompartmentClick(nil, "RightButton")
	eq(W.settingsOpened, 77)
	InstanceLockoutTracker_OnCompartmentEnter(nil, UIParent)
	assert(GameTooltip:IsShown())
	InstanceLockoutTracker_OnCompartmentLeave()
	eq(GameTooltip:IsShown(), false)
end)

test("options: every setting registered, scale and alts redraw", function()
	local W = busy("portals")
	for _, key in ipairs({ "theme", "minimapButton", "tooltips", "scale", "cap", "scope", "warnLast", "nudge", "showAlts" }) do
		assert(W.settings[key], key .. " registered")
	end
	W.slash("")
	W.settings.scale:SetValue(120)
	eq(panel(W)._scale, 1.2)
	W.settings.showAlts:SetValue(false)
	W.advance(0)
	local text = texts(W, panel(W))
	assert(not text:find("Gorgrom", 1, true), "alts hidden")
	for _, item in ipairs(W.layout.items) do
		if item.click then item.click() end
	end
	eq(W.db.chars["Gorgrom-Doomhowl"], nil, "Forget ran")
end)

test("non-Western clients use the client's own font", function()
	local W = mock.install(root, nil, { setup = function(W) W.locale = "koKR" end })
	eq(W.ns.UI.FONTS.morpheus, STANDARD_TEXT_FONT)
	W.slash("")
end)

print(("%d passed, %d failed"):format(passed, failed))
os.exit(failed == 0 and 0 or 1)
