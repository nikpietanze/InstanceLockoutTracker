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

for _, theme in ipairs({ "blizzard", "dial", "portals", "sandglass" }) do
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
			has(text, "3 / 5 bosses")
			has(text, "Shaper's Terrace")
			has(text, "Open slot")
			has(text, "Resets in 4d 4h")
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
	f._left, f._top = 300, 700
	f._scripts.OnDragStop(f)
	assert(W.db.window and W.db.window.left == 300 and W.db.window.top == 700, "top-left corner saved")
end)

-- The last TOPLEFT point set on a frame, as { x, y }.
local function topLeft(f)
	local p = f._points[#f._points]
	eq(p[1], "TOPLEFT")
	return p[4], p[5]
end

-- Drag the grip from the panel's bottom-right corner by dx, dy (screen
-- pixels; dy down is negative), and let go. While the client is sizing the
-- frame (StartSizing), it follows the mouse and fires OnSizeChanged.
local function dragGrip(W, f, dx, dy)
	f.grip._scripts.OnMouseDown(f.grip, "LeftButton")
	if f._sizing then
		local s = f:GetScale()
		f:SetSize(f:GetWidth() + dx / s, f:GetHeight() - dy / s)
		f._scripts.OnSizeChanged(f, f:GetWidth(), f:GetHeight())
	end
	f.grip._scripts.OnMouseUp(f.grip)
end

local function near(a, b, msg)
	assert(math.abs(a - b) < 0.01, ("%s: expected %s, got %s"):format(msg or "value", tostring(b), tostring(a)))
end

test("dragging the corner resizes the panel, not its scale, and remembers it", function()
	for _, theme in ipairs({ "blizzard", "dial", "portals", "sandglass" }) do
		local W = busy(theme)
		W.slash("")
		local f = panel(W)
		f._left, f._top = 400, 800
		local w0, h0 = f:GetWidth(), f:GetHeight()
		eq(w0, f.theme.width, theme .. ": opens at its normal width")
		dragGrip(W, f, 200, -100)
		eq(f:GetScale(), 1, theme .. ": scale untouched")
		eq(W.db.scale, 100, theme .. ": scale setting untouched")
		near(f:GetWidth(), w0 + 200, theme .. " width")
		near(f:GetHeight(), h0 + 100, theme .. " height")
		near(f.inner, w0 + 200 - 2 * f.theme.pad, theme .. " content width")
		local x, y = topLeft(f)
		near(x, 400, theme .. ": top-left corner stays put (x)")
		near(y, 800, theme .. ": top-left corner stays put (y)")
		eq(f._sizing, nil, theme .. ": stops following the mouse")
		near(W.db.size.w, w0 + 200, theme .. " saved width")
		near(W.db.size.h, h0 + 100, theme .. " saved height")
		-- The footer stays on the bottom edge, under the added height.
		local p = f.footer._points[#f.footer._points]
		eq(p[1], "BOTTOMLEFT", theme .. ": footer pinned to the bottom")
		eq(p[2], f)
		-- Reopening restores it.
		W.slash("")
		W.slash("")
		near(f:GetWidth(), w0 + 200, theme .. " width after reopening")
		near(f:GetHeight(), h0 + 100, theme .. " height after reopening")
		-- Narrower than the content allows, and shorter than it: stops at both.
		dragGrip(W, f, -2000, 2000)
		eq(f:GetWidth(), f.theme.minWidth or 280, theme .. ": minimum width")
		near(f:GetHeight(), f.contentHeight, theme .. ": never shorter than its content")
		eq(W.db.size.h, nil, theme .. ": no extra height to remember")
		-- Past the screen's edges: stops there (the panel's at 400, 800 on a 1920-wide screen).
		dragGrip(W, f, 5000, -5000)
		eq(f:GetWidth(), 900, theme .. ": maximum width")
		eq(f:GetHeight(), 800, theme .. ": no taller than the space below its top edge")
		eq(f:GetScale(), 1)
	end
end)

test("sizes saved per theme by test builds become the one size", function()
	local W = mock.install(root, { theme = "dial", sizes = { dial = { w = 410, h = 520 }, blizzard = { w = 360 } } })
	eq(W.db.sizes, nil, "old table gone")
	eq(W.db.size.w, 410, "the theme you were on")
	eq(W.db.size.h, 520)
	W.slash("")
	eq(panel(W):GetWidth(), 410)
	W = mock.install(root, { theme = "portals", sizes = { blizzard = { w = 360 } } })
	eq(W.db.size.w, 360, "or any you had")
	W = mock.install(root, { sizes = {} })
	eq(next(W.db.size), nil, "none")
end)

test("resizing is Blizzard's own: native sizing from the corner, resize cursor, no OnUpdate", function()
	local W = busy("blizzard")
	W.slash("")
	local f = panel(W)
	f.grip._scripts.OnEnter(f.grip)
	eq(W.cursorName, "UI_RESIZE_CURSOR", "resize cursor over the grip")
	f.grip._scripts.OnLeave(f.grip)
	eq(W.cursorName, nil, "normal cursor after")
	f.grip._scripts.OnMouseDown(f.grip, "LeftButton")
	eq(f._sizing[1], "BOTTOMRIGHT", "the client sizes from the corner")
	eq(f._sizing[2], true, "starting from the mouse")
	f:SetSize(500, f:GetHeight())
	f._scripts.OnSizeChanged(f, 500, f:GetHeight())
	-- Closing it mid-drag stops sizing and keeps the size.
	W.slash("")
	eq(f._sizing, nil, "Esc mid-drag stops sizing")
	eq(W.db.size.w, 500)
	for _, w in ipairs(W.all()) do
		assert(not w._scripts.OnUpdate, "nothing runs every frame")
	end
	-- Someone else resizing it (not the grip) isn't treated as a drag.
	W.slash("")
	f:SetSize(700, 900)
	f._scripts.OnSizeChanged(f, 700, 900)
	eq(f.userWidth, 500, "panel keeps your size")
	eq(W.db.size.w, 500)
end)

test("resizing works at any scale: the grip follows the mouse", function()
	local W = busy("portals")
	W.settings.scale:SetValue(150)
	W.slash("")
	local f = panel(W)
	f._left, f._top = 200, 500 -- In the panel's own (scaled) units.
	dragGrip(W, f, 150, 0) -- 150 screen pixels is 100 of the panel's at 150%.
	near(f:GetWidth(), 400, "width in panel units")
	eq(f:GetScale(), 1.5)
end)

test("blizzard: bars widen with the panel, within the range Forever stretches them", function()
	local W = busy("blizzard")
	W.slash("")
	local f = panel(W)
	local function bars()
		local widths = {}
		for _, row in ipairs(f.slots.rows) do
			if row:IsShown() then widths[#widths + 1] = row.bar:GetWidth() end
		end
		for _, row in ipairs(f.raidRows) do
			if row:IsShown() then widths[#widths + 1] = row.bar:GetWidth() end
		end
		return widths
	end
	local function all(expected, label)
		local widths = bars()
		assert(#widths == 8, label .. ": 5 entry bars and 3 raid bars, got " .. #widths)
		for _, w in ipairs(widths) do eq(w, expected, label) end
	end
	all(158, "normal width: half the row")
	dragGrip(W, f, 110, 0)
	all(213, "wider")
	dragGrip(W, f, 400, 0)
	all(260, "wide: capped at Forever's widest")
	dragGrip(W, f, -2000, 0)
	all(153, "narrowest")
	local note = f.slots.header.note._points
	eq(note[#note][1], "CENTER", "column label centred")
	eq(note[#note][4], -2 - 153 / 2, "over the bars")
	-- Names keep the rest of the row: left edge to the bar.
	local name = f.slots.rows[1].name._points
	eq(name[#name][2], f.slots.rows[1].bar, "name runs up to the bar")
	-- The weekly reset can't run under the button.
	local weekly = f.footer.weekly._points
	eq(weekly[#weekly][2], f.footer.button, "weekly reset stops at the button")
end)

-- Horizontal extent of each shown slot, in the slots part's units.
local function slotSpans(f)
	local spans = {}
	for _, slot in ipairs(f.slots.slots) do
		if slot:IsShown() then
			local p, s = slot._points[#slot._points], slot:GetScale()
			local left = p[1] == "CENTER" and p[4] * s - slot:GetWidth() * s / 2 or p[4] * s
			spans[#spans + 1] = { left, left + slot:GetWidth() * s }
		end
	end
	return spans
end

test("portals and sandglass: slots spread to fit, and centre when the panel is wide", function()
	for _, theme in ipairs({ "portals", "sandglass" }) do
		for _, cap in ipairs({ 1, 5, 10 }) do
			local W = busy(theme)
			W.db.cap = cap
			W.slash("")
			local f = panel(W)
			for _, dx in ipairs({ 0, -2000, 600 }) do
				if dx ~= 0 then dragGrip(W, f, dx, 0) end
				local label = ("%s cap %d width %d"):format(theme, cap, f:GetWidth())
				local spans = slotSpans(f)
				eq(#spans, cap, label .. ": every slot shown")
				local inner = f.slots:GetWidth()
				assert(spans[1][1] >= -0.01 and spans[#spans][2] <= inner + 0.01, label .. ": inside the panel")
				for i = 2, #spans do
					assert(spans[i][1] >= spans[i - 1][2] - 0.01, label .. ": slots don't overlap")
				end
				-- Centred: the same margin each side.
				near(spans[1][1], inner - spans[#spans][2], label .. ": centred")
				if cap > 1 then
					local gap = spans[2][1] - spans[1][2]
					local size = spans[1][2] - spans[1][1]
					assert(gap <= size, label .. ": spaced as one row, not scattered (gap " .. gap .. ")")
				end
			end
		end
	end
end)

test("dial: a wider panel fits more raids across before wrapping", function()
	local W = busy("dial")
	for _, name in ipairs({ "Molten Core", "Blackwing Lair", "Zul'Gurub" }) do
		W.db.known[name] = { total = 8, raid = true, size = 40 }
	end
	W.slash("")
	local f = panel(W)
	local wrapped = f.matrix:GetHeight()
	dragGrip(W, f, 300, 0) -- 600 wide: room for all six.
	assert(f.matrix:GetHeight() < wrapped, "one block instead of two: " .. f.matrix:GetHeight() .. " vs " .. wrapped)
	local text = texts(W, f)
	for _, short in ipairs({ "BARROW", "HYJAL", "ONYXIA", "MOLTEN", "BLACKWING", "ZUL" }) do
		has(text, short)
	end
end)

test("the scale slider rescales in place without changing the size, and Reset puts both back", function()
	local W = busy("blizzard")
	W.slash("")
	local f = panel(W)
	f._left, f._top = 500, 900
	dragGrip(W, f, 60, -40)
	local w, h = f:GetWidth(), f:GetHeight()
	W.settings.scale:SetValue(80)
	eq(f:GetScale(), 0.8)
	eq(f:GetWidth(), w, "scale leaves the size alone")
	eq(f:GetHeight(), h)
	local x, y = topLeft(f)
	assert(math.abs(x * 0.8 - 500) < 0.01 and math.abs(y * 0.8 - 900) < 0.01, "corner kept")
	W.ns.ResetWindow()
	eq(W.db.scale, 100)
	eq(W.db.window, nil)
	eq(next(W.db.size), nil, "size forgotten")
	eq(f:GetWidth(), 340, "back to the normal width")
	eq(f:GetHeight(), f.contentHeight, "and just tall enough")
	eq(f._points[#f._points][1], "CENTER")
end)

test("locking hides the grip and stops dragging", function()
	local W = busy("blizzard")
	W.slash("")
	local f = panel(W)
	local moved = false
	f.StartMoving = function() moved = true end
	W.settings.locked:SetValue(true)
	eq(f.grip:IsShown(), false)
	f._scripts.OnDragStart(f)
	eq(moved, false)
	f.grip._scripts.OnMouseDown(f.grip, "LeftButton")
	eq(f._sizing, nil, "grip does nothing while locked")
	W.settings.locked:SetValue(false)
	eq(f.grip:IsShown(), true)
	f._scripts.OnDragStart(f)
	eq(moved, true)
end)

local function visibleIn(w, f)
	while w do
		if not w._shown then return false end
		if w == f then return true end
		w = w._parent
	end
	return false
end

local THEME_FONTS = {
	blizzard = { title = 12, heading = 12, body = 12, detail = 10 },
	dial = { title = 13, heading = 11, body = 13, detail = 12 },
	portals = { title = 16, heading = 11, body = 13, detail = 12 },
	sandglass = { title = 16, heading = 11, body = 13, detail = 12 },
}

-- Font strings in a panel, by role ("art" for text drawn into artwork).
local function fontsByRole(W, f)
	local out = { title = {}, heading = {}, body = {}, detail = {}, art = {} }
	for _, fs in ipairs(W.ns.UI.fontStrings) do
		local p = fs
		while p and p ~= f do p = p._parent end
		if p == f then table.insert(out[fs.base.role or "art"], fs) end
	end
	return out
end

test("text: four sizes in points, each starting at the theme's own", function()
	for theme, own in pairs(THEME_FONTS) do
		local W = busy(theme)
		W.slash("")
		local f = panel(W)
		local roles = fontsByRole(W, f)
		local artBefore = {}
		for _, fs in ipairs(roles.art) do artBefore[fs] = fs._fontSize end
		for role, size in pairs(own) do
			eq(W.settings["font_" .. role]:GetValue(), size, theme .. " " .. role .. ": starts at the theme's own")
			assert(#roles[role] > 0, theme .. ": has " .. role .. " text")
			for _, fs in ipairs(roles[role]) do eq(fs._fontSize, size, theme .. " " .. role) end
		end
		-- Each role set on its own: only that role's text changes.
		local chosen = { title = 18, heading = 14, body = 15, detail = 11 }
		for role, size in pairs(chosen) do
			W.settings["font_" .. role]:SetValue(size)
			W.advance(0)
			for r, list in pairs(fontsByRole(W, f)) do
				if r ~= "art" then
					local expect = (chosen[r] and W.db.fontSizes[r]) or own[r]
					for _, fs in ipairs(list) do eq(fs._fontSize, expect, theme .. ": " .. r .. " after setting " .. role) end
				end
			end
		end
		-- Text drawn into the artwork keeps the size its art was drawn for.
		for _, fs in ipairs(roles.art) do eq(fs._fontSize, artBefore[fs], theme .. ": art text untouched") end
		-- Back to the theme's own: it follows the theme again.
		for role in pairs(chosen) do W.settings["font_" .. role]:SetValueToDefault() end
		eq(next(W.db.fontSizes), nil, theme .. ": nothing stored")
		for role, size in pairs(own) do
			for _, fs in ipairs(fontsByRole(W, f)[role]) do eq(fs._fontSize, size, theme .. " " .. role .. " restored") end
		end
	end
end)

test("text: moving a size slider changes only the size, never alignment or colour", function()
	for _, theme in ipairs({ "blizzard", "dial", "portals", "sandglass" }) do
		local W = busy(theme)
		W.slash("")
		W.advance(0)
		local f = panel(W)
		-- The Dial readout's values go left under their keys when big text
		-- stacks them; that's the layout, tested on its own.
		local stacks = {}
		if theme == "dial" then for _, value in ipairs(f.slots.rows) do stacks[value] = true end end
		local function styles()
			local out = {}
			for _, fs in ipairs(W.ns.UI.fontStrings) do
				if visibleIn(fs, f) and fs._text ~= "" then
					local r, g, b = fs:GetTextColor()
					out[fs] = ("%s %s %.2f,%.2f,%.2f"):format(stacks[fs] and "-" or fs:GetJustifyH(), fs:GetJustifyV(), r, g, b)
				end
			end
			return out
		end
		local before = styles()
		local count = 0
		for _ in pairs(before) do count = count + 1 end
		assert(count > 10, theme .. ": found the text")
		for _, role in ipairs(W.ns.UI.ROLES) do
			local range = W.ns.UI.ROLE_RANGE[role]
			for _, size in ipairs({ range[2], range[1], range[2] - 1 }) do
				W.settings["font_" .. role]:SetValue(size)
				-- The style straight after the change, and after the panel redraws.
				for _, when in ipairs({ "at once", "after the redraw" }) do
					local after = styles()
					for fs, style in pairs(before) do
						if after[fs] then
							eq(after[fs], style, ("%s, %s at %d pt, %s: %q keeps its alignment and colour"):format(
								theme, role, size, when, fs._text))
						end
					end
					W.advance(0)
				end
			end
		end
	end
end)

test("text: a raid row greyed out and back keeps its alignment", function()
	local W = busy("blizzard")
	W.slash("")
	W.advance(0)
	local f = panel(W)
	local unsaved
	for _, row in ipairs(f.raidRows) do
		if row:IsShown() and row.name._text == "Barrow Deeps" then unsaved = row end
	end
	assert(unsaved, "found the unsaved raid")
	eq(unsaved.name:GetJustifyH(), "LEFT", "greyed name on the left")
	local r, g, b = unsaved.name:GetTextColor()
	eq(("%.1f,%.1f,%.1f"):format(r, g, b), "0.5,0.5,0.5", "and grey")
end)

test("text: the right role on the right text", function()
	local W = busy("blizzard")
	W.slash("")
	local f = panel(W)
	local function role(fs) return fs.base.role end
	eq(role(f.TitleText), "title", "window title")
	eq(role(f.entriesLabel), "heading", "Dungeon Entries")
	eq(role(f.entriesCount), "body", "3 / 5")
	eq(role(f.entriesNote), "detail", "2 left · next in ...")
	eq(role(f.slots.header.label), "heading", "This Hour")
	eq(role(f.slots.header.note), "detail", "Frees in")
	eq(role(f.slots.rows[1].name), "body", "dungeon name")
	eq(role(f.slots.rows[1].bar.Text), "detail", "time in the bar")
	eq(role(f.raidRows[1].name), "body", "raid name")
	eq(role(f.raidRows[1].reset), "detail", "Resets in")
	eq(role(f.footer.weekly), "detail", "weekly reset")
	-- Greying a row out keeps its role.
	eq(role(f.slots.rows[5].name), "body", "Open slot")
	W = busy("dial")
	W.slash("")
	f = panel(W)
	local headers, names = 0, 0
	for _, c in ipairs(f.matrix.cells) do
		if c.text._shown and c.text._text ~= "" then
			if c.text._text:upper() == c.text._text and c.text._text:find("%a") then
				eq(role(c.text), "heading", "raid column label " .. c.text._text)
				headers = headers + 1
			elseif c.text._text == "Gorgrom" or c.text._text == "Vexa" then
				eq(role(c.text), "body", "character name")
				names = names + 1
			end
		end
	end
	assert(headers >= 3 and names >= 2, "checked the grid")
	eq(f.slots.dial.big.base.role, nil, "the dial's number is art")
end)

test("text: switching theme follows the new theme's sizes, keeps yours, and relabels", function()
	local W = busy("blizzard")
	W.slash("")
	W.settings.font_body:SetValue(15)
	W.settings.theme:SetValue("portals")
	eq(W.settings.font_title:GetValue(), 16, "Portals' own title")
	eq(W.settings.font_body:GetValue(), 15, "your main text size carries over")
	for _, role in ipairs({ "title", "heading", "body", "detail" }) do
		assert((W.notified or {})["font_" .. role], role .. " slider told to relabel")
	end
	local f = panel(W)
	for _, fs in ipairs(fontsByRole(W, f).title) do eq(fs._fontSize, 16, "Portals title at 16") end
	for _, fs in ipairs(fontsByRole(W, f).body) do eq(fs._fontSize, 15, "body at 15") end
	-- Defaults on Portals means Portals' own.
	W.settings.font_body:SetValueToDefault()
	eq(W.settings.font_body:GetValue(), 13)
	-- Without going through the options, too.
	W.db.fontSizes.detail = 14
	W.db.theme = "blizzard"
	W.ns.ApplyLook()
	for _, fs in ipairs(fontsByRole(W, panel(W)).detail) do eq(fs._fontSize, 14, "Blizzard detail at 14") end
	for _, fs in ipairs(fontsByRole(W, panel(W)).title) do eq(fs._fontSize, 12, "Blizzard title, its own 12") end
end)

test("text: a size you set stays yours in every theme, even the theme's own number", function()
	local W = busy("blizzard")
	W.slash("")
	-- Blizzard's main text is 12; nudge it up and back to 12: that's a choice.
	W.settings.font_body:SetValue(13)
	W.settings.font_body:SetValue(12)
	W.settings.font_title:SetValue(14)
	for _, theme in ipairs({ "dial", "portals", "sandglass", "blizzard" }) do
		W.settings.theme:SetValue(theme)
		W.advance(0)
		eq(W.settings.font_body:GetValue(), 12, theme .. ": your 12 pt main text")
		eq(W.settings.font_title:GetValue(), 14, theme .. ": your 14 pt title")
		for _, fs in ipairs(fontsByRole(W, panel(W)).body) do eq(fs._fontSize, 12, theme .. " body on screen") end
		-- The ones you haven't set are each theme's own.
		eq(W.settings.font_detail:GetValue(), THEME_FONTS[theme].detail, theme .. ": its own details")
	end
	-- Saved as yours, across a reload.
	eq(W.db.fontSizes.body, 12)
	-- Defaults hands them back to the themes, even when the number doesn't change.
	W.settings.font_body:SetValueToDefault()
	W.settings.font_title:SetValueToDefault()
	eq(W.db.fontSizes.body, nil, "main text follows the theme again")
	eq(W.db.fontSizes.title, nil)
	assert((W.notified or {}).font_title, "the slider shows the theme's size")
	W.settings.theme:SetValue("portals")
	eq(W.settings.font_body:GetValue(), 13, "Portals' own 13")
	eq(W.settings.font_title:GetValue(), 16, "Portals' own 16")
end)

test("text: old single-size settings from test builds are dropped", function()
	local W = mock.install(root, { textScale = 120, textSize = 2 })
	eq(W.db.textScale, nil)
	eq(W.db.textSize, nil)
	eq(next(W.db.fontSizes), nil)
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

-- Layout check, since the fake client can't draw: every part Panel.lua
-- stacks must sit below the one before it, nothing a part anchors inside it
-- may run past its bottom, and the frame must be tall enough for all of it.
local function stackedParts(W, f)
	local parts = {}
	for _, w in ipairs(W.all()) do
		local p = w._points[#w._points]
		-- Stacked parts sit at the content padding; skin decorations (corner brackets) don't.
		if w._parent == f and w._shown and p and p[1] == "TOPLEFT" and p[2] == f and p[3] == "TOPLEFT"
			and p[4] >= f.theme.pad then
			parts[#parts + 1] = { w = w, x = p[4], top = p[5], bottom = p[5] - w:GetHeight() }
		end
	end
	table.sort(parts, function(a, b) return a.top > b.top end)
	-- The footer is pinned to the bottom edge instead.
	local p = f.footer._points[#f.footer._points]
	if f.footer._shown and p and p[1] == "BOTTOMLEFT" and p[2] == f and p[3] == "BOTTOMLEFT" then
		local bottom = -f:GetHeight() + p[5]
		parts[#parts + 1] = { w = f.footer, x = p[4], top = bottom + f.footer:GetHeight(), bottom = bottom }
	end
	return parts
end

-- Where things land on screen, from their anchors (the panel's top-left at
-- 0,0, y going down). Text with only one anchor is as wide as its words.
local function solver(W, f)
	local cache = {}
	local function scaleOf(w) local s = 1 while w and w ~= f do s = s * (w._scale or 1) w = w._parent end return s end
	local function at(r, name)
		local x = name:find("LEFT") and r.l or name:find("RIGHT") and r.r or (r.l + r.r) / 2
		local y = name:find("TOP") and r.t or name:find("BOTTOM") and r.b or (r.t + r.b) / 2
		return x, y
	end
	local rect
	rect = function(w)
		if w == f then return { l = 0, r = f:GetWidth(), t = 0, b = f:GetHeight() } end
		if cache[w] ~= nil then return cache[w] or nil end
		cache[w] = false
		local s, l, r, cx, t, b, cy = scaleOf(w)
		local any = false
		for _, p in ipairs(w._points) do
			local point, rel, relPoint, x, y = p[1], p[2], p[3], p[4], p[5]
			if type(rel) ~= "table" then x, y, rel, relPoint = rel, relPoint, w._parent, point
			elseif type(relPoint) ~= "string" then x, y, relPoint = relPoint, x, point end
			local rr = rel and rect(rel)
			if rr then
				any = true
				local ax, ay = at(rr, relPoint)
				ax, ay = ax + (x or 0) * s, ay - (y or 0) * s
				if point:find("LEFT") then l = ax elseif point:find("RIGHT") then r = ax else cx = ax end
				if point:find("TOP") then t = ay elseif point:find("BOTTOM") then b = ay else cy = ay end
			end
		end
		if not any then return nil end
		local isText = w._kind == "FontString"
		local ww = (w._w > 0 or not isText) and w._w * s or w:GetStringWidth() * s
		local lines = isText and select(2, w._text:gsub("\n", "")) + 1 or 1
		local hh = (w._h > 0 or not isText) and w._h * s or (lines * (w._fontSize or 12) + (lines - 1) * 3) * s
		if not (l and r) then
			if l then r = l + ww elseif r then l = r - ww elseif cx then l, r = cx - ww / 2, cx + ww / 2 end
		end
		if not (t and b) then
			if t then b = t + hh elseif b then t = b - hh elseif cy then t, b = cy - hh / 2, cy + hh / 2 end
		end
		if not (l and r and t and b) then return nil end
		cache[w] = { l = l, r = r, t = t, b = b }
		return cache[w]
	end
	return rect
end

-- Every line of text sits inside the panel, clear of every other line, and
-- the text that matters isn't cut short.
local function checkText(W, f, label)
	local rect = solver(W, f)
	local texts = {}
	for _, w in ipairs(W.all()) do
		if w._kind == "FontString" and w._text ~= "" and visibleIn(w, f) then
			local r = rect(w)
			if r then texts[#texts + 1] = { w = w, r = r } end
		end
	end
	assert(#texts > 5, label .. ": found the text")
	local function name(t) return ("%q"):format(t.w._text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
	for i, a in ipairs(texts) do
		assert(a.r.l >= -0.5 and a.r.r <= f:GetWidth() + 0.5,
			("%s: %s runs off the side (%.0f to %.0f in %.0f)"):format(label, name(a), a.r.l, a.r.r, f:GetWidth()))
		for j = i + 1, #texts do
			local b = texts[j]
			local overlap = math.min(a.r.r, b.r.r) - math.max(a.r.l, b.r.l) > 0.5
				and math.min(a.r.b, b.r.b) - math.max(a.r.t, b.r.t) > 0.5
			assert(not overlap, ("%s: %s runs into %s"):format(label, name(a), name(b)))
		end
	end
	return texts, rect
end

local function fits(fs, rect, label)
	local r = rect(fs)
	assert(fs:GetUnboundedStringWidth() <= r.r - r.l + 0.5,
		("%s: %q is cut short (%.0f wide in %.0f)"):format(label, fs._text, fs:GetUnboundedStringWidth(), r.r - r.l))
end

local function checkLayout(W, f, label)
	local _, rect = checkText(W, f, label)
	local parts = stackedParts(W, f)
	assert(#parts >= 3, label .. ": found the stacked parts")
	eq(parts[#parts].w, f.footer, label .. ": footer last")
	for _, part in ipairs(parts) do
		-- Out to the right padding, whatever its indent.
		near(part.x - f.theme.pad + part.w:GetWidth(), f.inner, label .. ": part reaches the content's right edge")
	end
	near(f.inner, f:GetWidth() - 2 * f.theme.pad, label .. ": content width follows the panel")
	for i = 2, #parts do
		assert(parts[i].top <= parts[i - 1].bottom + 0.01, ("%s: part %d (top %.1f) overlaps the one above (bottom %.1f)"):format(
			label, i, parts[i].top, parts[i - 1].bottom))
	end
	assert(parts[#parts].bottom >= -f:GetHeight() - 0.01, ("%s: content runs %.1fpx past the bottom of the frame"):format(
		label, -f:GetHeight() - parts[#parts].bottom))
	-- Text stays inside its part, however it's anchored.
	for i, part in ipairs(parts) do
		local box = rect(part.w)
		for _, w in ipairs(W.all()) do
			if w._kind == "FontString" and w._text ~= "" and visibleIn(w, part.w) and w ~= part.w then
				local r = rect(w)
				assert(not r or (r.t >= box.t - 0.5 and r.b <= box.b + 0.5), ("%s: %q in part %d runs outside it (%.1f-%.1f, part %.1f-%.1f)"):format(
					label, w._text, i, r and r.t or 0, r and r.b or 0, box.t, box.b))
			end
		end
	end
	for i, part in ipairs(parts) do
		for _, w in ipairs(W.all()) do
			local p = w._points[#w._points]
			if w._parent == part.w and w._shown and p and p[1] == "TOPLEFT" and p[2] == part.w and p[3] == "TOPLEFT"
				and type(p[5]) == "number" and w:GetHeight() > 0 then
				assert(p[5] - w:GetHeight() >= -part.w:GetHeight() - 0.01, ("%s: something in part %d runs past its bottom"):format(label, i))
			end
		end
	end
	return parts
end

test("text sizes: smallest to largest, normal width to narrowest, everything fits", function()
	for _, theme in ipairs({ "blizzard", "dial", "portals", "sandglass" }) do
		for _, sizes in ipairs({ "min", "default", "max" }) do
			for _, narrow in ipairs({ false, true }) do
				local label = ("%s, %s text%s"):format(theme, sizes, narrow and ", narrowest" or "")
				local W = busy(theme)
				for _, role in ipairs(W.ns.UI.ROLES) do
					local range = W.ns.UI.ROLE_RANGE[role]
					W.db.fontSizes[role] = sizes == "min" and range[1] or sizes == "max" and range[2] or nil
				end
				W.slash("")
				local f = panel(W)
				f._left, f._top = 400, 800
				checkLayout(W, f, label .. ", the very first frame")
				if sizes == "default" and not narrow then eq(f.footer.stacked, nil, label .. ": footer on one line from the first frame") end
				if narrow then dragGrip(W, f, -2000, 0) end
				W.advance(61) -- And still after the clocks tick.
				checkLayout(W, f, label)
				local _, rect = checkText(W, f, label)
				-- The weekly reset always shows its time.
				local weekly = f.footer.weekly
				assert(weekly._text:find("%dd %dh"), label .. ": weekly reset has its time")
				fits(weekly, rect, label .. " weekly reset")
				if theme == "dial" then
					for i, value in ipairs(f.slots.rows) do fits(value, rect, label .. " readout " .. i) end
					local keys = f.slots.keys
					for _, key in ipairs(keys) do fits(key, rect, label .. " readout key") end
				end
				if f.slots.summary then fits(f.slots.summary, rect, label .. " summary") end
				if theme == "blizzard" and not narrow then
					-- At the size it opens at, names are never cut short and the
					-- weekly reset still says what it is.
					for _, row in ipairs(f.slots.rows) do
						if row:IsShown() then fits(row.name, rect, label .. " dungeon name") end
					end
					for _, row in ipairs(f.raidRows) do
						if row:IsShown() then fits(row.name, rect, label .. " raid name") end
					end
				end
				if theme == "blizzard" then
					assert(weekly._text:find("^Weekly"), label .. ": says it's the weekly reset")
					if narrow and sizes == "max" then
						eq(f.slots.rows[1].bar:GetWidth(), 140, label .. ": bars give way to names")
						eq(f.raidRows[1].bar:GetWidth(), 140, label .. ": raid bars line up with them")
					end
				end
				-- At the theme's own sizes and width, it looks exactly as designed.
				if sizes == "default" and not narrow then
					eq(f.footer.stacked, nil, label .. ": footer on one line")
					eq(f.slots.stacked, nil, label .. ": readout in two columns")
					if f.slots.summary then assert(not f.slots.summary._text:find("\n"), label .. ": summary on one line") end
					if theme == "blizzard" then assert(weekly._text:find("^Weekly reset in "), label .. ": weekly reset in full") end
				end
			end
		end
	end
end)

test("text sizes: the Blizzard title stays centred in the title bar", function()
	local W = busy("blizzard")
	W.slash("")
	local f = panel(W)
	local function offset() for _, p in ipairs(f.TitleText._points) do if p[1] == "TOP" then return p[3] end end end
	eq(offset(), -5, "12 pt: where the template puts it")
	W.settings.font_title:SetValue(20)
	W.advance(0)
	eq(offset(), -1, "20 pt: still inside the 20 px bar")
	W.settings.font_title:SetValue(10)
	W.advance(0)
	eq(offset(), -6, "10 pt")
end)

test("text sizes: the Blizzard window opens wider for bigger main text, unless you sized it", function()
	local W = busy("blizzard")
	W.slash("")
	local f = panel(W)
	eq(f:GetWidth(), 340, "its own width at 12 pt")
	W.settings.font_detail:SetValue(16)
	W.settings.font_heading:SetValue(18)
	W.advance(0)
	eq(f:GetWidth(), 340, "other sizes leave it alone")
	W.settings.font_body:SetValue(18)
	W.advance(0)
	assert(f:GetWidth() > 340, "wider for 18 pt names")
	-- A width you dragged to stays yours.
	dragGrip(W, f, -30, 0)
	local w = f:GetWidth()
	W.settings.font_body:SetValue(16)
	W.advance(0)
	eq(f:GetWidth(), w, "your width kept")
	-- The other themes reflow instead.
	W = busy("dial")
	W.db.fontSizes.body = 18
	W.slash("")
	eq(panel(W):GetWidth(), 300, "dial keeps its width")
end)

test("text sizes: big text reflows instead of colliding", function()
	local W = busy("dial")
	for _, role in ipairs(W.ns.UI.ROLES) do W.db.fontSizes[role] = W.ns.UI.ROLE_RANGE[role][2] end
	W.slash("")
	local f = panel(W)
	assert(f.slots.stacked, "dial: values go under their keys")
	assert(f.footer.stacked, "dial: the button takes its own line")
	local h = f.slots:GetHeight()
	W.db.fontSizes = {}
	W.ns.UI.ApplyFonts()
	W.advance(0)
	eq(f.slots.stacked, nil, "dial: back to two columns")
	eq(f.footer.stacked, nil, "dial: back on one line")
	assert(f.slots:GetHeight() < h, "dial: and shorter again")
	W = busy("portals")
	W.db.fontSizes.detail = 16
	W.slash("")
	f = panel(W)
	assert(f.slots.summary._text:find("\n"), "portals: summary breaks at the dot")
	W = busy("blizzard")
	W.db.fontSizes.detail = 16
	W.slash("")
	f = panel(W)
	dragGrip(W, f, -2000, 0)
	assert(not f.footer.weekly._text:find("^Weekly reset in"), "blizzard: says less in the button bar")
end)

test("text sizes: a summary that changes length on a tick reflows the panel", function()
	local W = busy("portals")
	W.db.fontSizes.detail = 13
	W.slash("")
	W.advance(0)
	local f = panel(W)
	local refreshes = 0
	local refresh = f.Refresh
	f.Refresh = function(self) refreshes = refreshes + 1 return refresh(self) end
	local h = f.slots:GetHeight()
	-- The summary's clock ticks down without changing how many lines it takes.
	W.advance(1)
	eq(refreshes, 0, "a tick on its own doesn't rebuild the panel")
	f.slots:SetHeight(h + 7) -- As if the last tick had laid out two lines.
	W.advance(1)
	assert(refreshes > 0, "height changed: the panel reflows")
	checkLayout(W, f, "portals after the summary changed lines")
end)

test("the size you drag it to is the size in every theme", function()
	local W = busy("blizzard")
	W.slash("")
	local f = panel(W)
	dragGrip(W, f, 60, -150)
	local w, h = f:GetWidth(), f:GetHeight()
	eq(w, 400)
	for _, theme in ipairs({ "dial", "portals", "sandglass", "blizzard" }) do
		W.settings.theme:SetValue(theme)
		W.advance(0)
		local p = panel(W)
		eq(p.theme.key, theme)
		eq(p:GetWidth(), 400, theme .. ": your width")
		eq(p:GetHeight(), math.max(h, p.contentHeight), theme .. ": your height (or its content, if taller)")
		checkLayout(W, p, theme .. " at your size")
	end
	-- Narrower than Blizzard allows: Blizzard stops at its own minimum,
	-- and the others still get your width.
	W.settings.theme:SetValue("dial")
	dragGrip(W, panel(W), -2000, 0)
	eq(panel(W):GetWidth(), 280, "dial at 280")
	W.settings.theme:SetValue("blizzard")
	eq(panel(W):GetWidth(), 330, "blizzard at its minimum")
	W.settings.theme:SetValue("portals")
	eq(panel(W):GetWidth(), 280, "portals back at your 280")
end)

test("layout: nothing overlaps, in any theme, on the first open or after", function()
	for _, theme in ipairs({ "blizzard", "dial", "portals", "sandglass" }) do
		-- A busy hour with alts, opened for the first time.
		local W = busy(theme)
		W.slash("")
		local f = panel(W)
		checkLayout(W, f, theme .. " busy, first open")
		W.advance(61)
		checkLayout(W, f, theme .. " busy, after a minute of ticks")
		-- Fresh install, nothing saved, a bigger cap.
		W = mock.install(root, { theme = theme, cap = 8 })
		W.slash("")
		checkLayout(W, panel(W), theme .. " empty, cap 8, first open")
		W.settings.cap:SetValue(3)
		W.advance(0)
		checkLayout(W, panel(W), theme .. " cap changed to 3 while open")
		-- Resized: wide and tall, then as small as it goes, then reopened.
		W = busy(theme)
		W.slash("")
		f = panel(W)
		dragGrip(W, f, 260, -180)
		checkLayout(W, f, theme .. " dragged wide and tall")
		near(f.footer._points[#f.footer._points][5], f.theme.bottomPad or 12, theme .. ": footer on the bottom edge")
		W.advance(61)
		checkLayout(W, f, theme .. " resized, after a minute of ticks")
		dragGrip(W, f, -2000, 2000)
		checkLayout(W, f, theme .. " dragged as small as it goes")
		for _, role in ipairs({ "title", "heading", "body", "detail" }) do
			W.settings["font_" .. role]:SetValue(W.ns.UI.ROLE_RANGE[role][2])
		end
		W.advance(0)
		checkLayout(W, f, theme .. " smallest, largest text")
		W.slash("")
		W.slash("")
		checkLayout(W, f, theme .. " reopened after resizing")
	end
	-- Blizzard: the parts sit inside the inset, above the button bar.
	local W = busy("blizzard")
	W.slash("")
	local f = panel(W)
	local parts = checkLayout(W, f, "blizzard inset")
	assert(parts[1].top <= -60, "first part starts inside the inset")
	local footer = parts[#parts]
	eq(footer.w, f.footer)
	assert(math.abs(footer.bottom + f:GetHeight()) < 0.01, "footer fills the button bar to the bottom")
	assert(parts[#parts - 1].bottom >= footer.top, "content ends above the button bar")
end)

test("blizzard: built on Forever's own window, and its close button works", function()
	local W = busy("blizzard")
	W.slash("")
	local f = panel(W)
	eq(f._template, "ButtonFrameTemplate")
	eq(f.portrait._texture, "Interface\\Icons\\UI_AllianceIcon-round", "portrait is the player's crest")
	eq(f.footer.button._template, "UIPanelButtonTemplate")
	f.CloseButton._scripts.OnClick(f.CloseButton)
	eq(f:IsShown(), false)
	-- Entry bars: three refilling (blue), two ready (green), in Forever's own bar.
	local blue, green = {}, 0
	for _, row in ipairs(f.slots.rows) do
		if row.bar._colorType == 3 then blue[#blue + 1] = row.bar._fill end
		if row.bar._colorType == 2 and row.bar._fill == 1 then green = green + 1 end
	end
	eq(#blue, 3)
	eq(green, 2)
	assert(math.abs(blue[1] - 47 / 60) < 0.01, "oldest entry is 47 minutes into its hour: " .. blue[1])
end)

test("blizzard: the reset button greys out and says why", function()
	local W = busy("blizzard")
	W.group, W.leader = true, false
	W.slash("")
	local button = panel(W).footer.button
	eq(button:IsShown(), true, "stays in the button bar")
	eq(button:IsEnabled(), false)
	button._scripts.OnEnter(button)
	assert(table.concat(GameTooltip._lines, "\n"):find("Not available right now", 1, true), "explains")
	W.group = false
	W.ns.Changed()
	W.advance(0)
	eq(button:IsEnabled(), true)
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

test("every texture the themes ask for is in Media", function()
	for _, theme in ipairs({ "blizzard", "dial", "portals", "sandglass" }) do
		local W = busy(theme)
		W.slash("")
		W.advance(0)
		local media, count = W.ns.MEDIA, 0
		for _, w in ipairs(W.all()) do
			local file = type(w._texture) == "string" and w._texture:sub(1, #media) == media and w._texture:sub(#media + 1)
			if file then
				count = count + 1
				local f = io.open(root .. "/Media/" .. file .. ".tga", "rb")
				assert(f, theme .. ": Media/" .. file .. ".tga is missing")
				f:close()
			end
		end
		assert(theme == "blizzard" or count > 0, theme .. " drew none of its own art")
	end
end)

test("portals: the slate grain tiles at 1:1 across the whole panel, as faint as the mockup", function()
	local W = busy("portals")
	W.slash("")
	local grain
	for _, w in ipairs(W.all()) do
		if w._texture == W.ns.MEDIA .. "Slate" then grain = w end
	end
	assert(grain, "no slate texture")
	eq(grain._parent, panel(W), "on the panel itself")
	eq(grain._horizTile and grain._vertTile, true, "tiled both ways, not stretched")
	eq(grain._wrap and grain._wrap[1], "REPEAT")
	eq(grain._wrap and grain._wrap[2], "REPEAT")
	eq(#grain._points, 2, "spans the panel, so it follows a resize")
	eq(grain._color[4], 0.018, "the mockup's strength")
end)

test("portals: the mockup's drop shadow and bevel, at any size", function()
	local W = busy("portals")
	W.slash("")
	local f = panel(W)
	for _, size in ipairs({ { 300, 400 }, { 520, 760 } }) do
		f:SetSize(size[1], size[2])
		local rect = solver(W, f)
		local pieces, l, r, t, b, area = 0, math.huge, -math.huge, math.huge, -math.huge, 0
		for _, w in ipairs(W.all()) do
			if w._texture == W.ns.MEDIA .. "Shadow" and w._parent == f then
				pieces = pieces + 1
				eq(w._layer .. w._sublevel, "BACKGROUND-8", "under everything")
				eq(w._color[1] + w._color[2] + w._color[3], 0, "black")
				eq(w._color[4], 0.55, "the mockup's strength")
				local p = rect(w)
				assert(p and p.r > p.l and p.b > p.t, "shadow piece has no area")
				l, r, t, b = math.min(l, p.l), math.max(r, p.r), math.min(t, p.t), math.max(b, p.b)
				area = area + (p.r - p.l) * (p.b - p.t)
			end
		end
		eq(pieces, 8, "four corners and four edges")
		local w, h = size[1], size[2]
		eq(l, -60, "reaches past the left") eq(r, w + 60, "reaches past the right")
		eq(t, -42, "a little above, since it drops 18") eq(b, h + 78, "most below")
		-- Eight pieces with no gaps or overlaps fill the ring around the middle.
		eq(area, (w + 120) * (h + 120) - (w + 120 - 240) * (h + 120 - 240), "no gaps or overlaps")
	end
	local bg
	for _, w in ipairs(W.all()) do
		if w._parent == f and w._layer == "BACKGROUND" and w._sublevel == -7 then bg = w end
	end
	assert(bg, "the slate's gradient sits just above the shadow")
	local colors = {}
	for _, w in ipairs(W.all()) do
		if w._parent == f and w._layer == "BORDER" and w._color then
			local key = ("%.3f,%.3f,%.3f,%.2f"):format(unpack(w._color))
			colors[key] = (colors[key] or 0) + 1
		end
	end
	local function count(hex, alpha) return colors[("%.3f,%.3f,%.3f,%.2f"):format(W.ns.UI.RGB(hex, alpha))] or 0 end
	eq(count("2c3138", 1), 8, "two pixels of slate bevel")
	eq(count("0e1013", 1), 4, "then the dark groove")
	eq(count("ffffff", 0.08), 1, "a highlight along the top")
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
	W.group, W.leader = true, false
	W.ns.Changed()
	W.advance(0)
	eq(f.footer.button:IsShown(), false)
	W.group = false
	W.ns.Changed()
	W.advance(0)
	f.footer.button._scripts.OnClick(f.footer.button)
	eq(W.resets, 1)
end)

test("the panel's reset button asks first, with the game's own confirmation", function()
	local W = busy("blizzard")
	local shown
	_G.StaticPopupDialogs = { CONFIRM_RESET_INSTANCES = { OnAccept = function() ResetInstances() end } }
	_G.StaticPopup_Show = function(which) shown = which end
	W.slash("")
	local f = panel(W)
	f.footer.button._scripts.OnClick(f.footer.button)
	eq(shown, "CONFIRM_RESET_INSTANCES")
	eq(W.resets, 0, "nothing until you say yes")
	StaticPopupDialogs.CONFIRM_RESET_INSTANCES.OnAccept()
	eq(W.resets, 1)
	_G.StaticPopupDialogs, _G.StaticPopup_Show = nil, nil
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

test("blizzard: the portrait is your faction crest, class or face, and the minimap button matches", function()
	local W = busy("blizzard")
	W.slash("")
	local f = panel(W)
	local broker = LibStub("LibDataBroker-1.1"):GetDataObjectByName("InstanceLockoutTracker")
	local ALLIANCE, HORDE = "Interface\\Icons\\UI_AllianceIcon-round", "Interface\\Icons\\UI_HordeIcon-round"
	local CIRCLES = "Interface\\TargetingFrame\\UI-Classes-Circles"
	local function shows(file, coords, label)
		eq(f.portrait._texture, file, label .. ": portrait")
		if coords then
			for i = 1, 4 do eq(f.portrait._texCoord[i], coords[i], label .. ": portrait crop") end
		end
	end
	eq(W.db.portrait, "faction", "faction crest by default")
	shows(ALLIANCE, { 0, 1, 0, 1 }, "alliance")
	eq(broker.icon, ALLIANCE, "minimap button: crest too")
	-- Same account, a Horde character: the crest follows the faction.
	W.player.faction = "Horde"
	W.fire("UNIT_FACTION", "player")
	shows(HORDE, nil, "horde")
	eq(broker.icon, HORDE, "minimap follows")
	-- Someone else's faction changing doesn't matter.
	W.player.faction = "Alliance"
	W.fire("UNIT_FACTION", "target")
	shows(HORDE, nil, "other units ignored")
	-- No faction yet (a pandaren on the Wandering Isle): their class.
	W.player.faction = "Neutral"
	W.fire("NEUTRAL_FACTION_SELECT_RESULT", true)
	shows(CIRCLES, CLASS_ICON_TCOORDS.ROGUE, "neutral")
	eq(broker.icon, CIRCLES)
	eq(broker.iconCoords, CLASS_ICON_TCOORDS.ROGUE, "minimap crops to the class")
	-- A client without the crest art: class again, never a blank circle.
	W.player.faction = "Alliance"
	W.missingFiles[ALLIANCE] = true
	W.fire("PLAYER_ENTERING_WORLD", false, false)
	shows(CIRCLES, CLASS_ICON_TCOORDS.ROGUE, "crest missing")
	W.missingFiles[ALLIANCE] = nil
	-- Class, from the option.
	W.settings.portrait:SetValue("class")
	shows(CIRCLES, CLASS_ICON_TCOORDS.ROGUE, "class option")
	-- Your face, as on the character sheet; the minimap keeps the class icon.
	W.settings.portrait:SetValue("character")
	eq(f.portrait._texture, "portrait:player", "character portrait")
	shows("portrait:player", { 0, 1, 0, 1 }, "the whole face, not the class icon's crop")
	eq(broker.icon, CIRCLES, "minimap: a face is unreadable that small")
	W.fire("UNIT_PORTRAIT_UPDATE", "player")
	eq(f.portrait._texture, "portrait:player", "redrawn when your look changes")
	-- And back: the face's crop doesn't leak into the crest.
	W.settings.portrait:SetValue("faction")
	shows(ALLIANCE, { 0, 1, 0, 1 }, "back to the crest")
	-- Other themes keep their own icon.
	W.slash("theme portals")
	eq(broker.icon, W.ns.MEDIA .. "IconPortals")
	eq(broker.iconCoords, nil)
end)

test("options: Portrait and Bar texture sit under Theme and only apply to Blizzard", function()
	for _, key in ipairs({ "portrait", "barTexture" }) do
		local W = busy("blizzard")
		local init = W.initializers[key]
		eq(init.parent, W.initializers.theme, key .. ": indented under Theme")
		eq(init.predicate(), true, key .. ": enabled for Blizzard")
		W.settings.theme:SetValue("dial")
		eq(init.predicate(), false, key .. ": greyed out for other themes")
	end
end)

test("blizzard: bar texture swaps the fill, keeps the colours, and comes back", function()
	local W = busy("blizzard")
	W.slash("")
	local f = panel(W)
	local used, ready = f.slots.rows[1].bar, f.slots.rows[5].bar
	-- Forever's own by default: the coloured atlas, untinted.
	eq(W.db.barTexture, "default")
	eq(used._colorType, 3, "blue atlas")
	eq(used.Fill._texture, nil, "no texture of ours")
	-- Solid: a plain texture, tinted per colour, cropped upright to the fill.
	W.settings.barTexture:SetValue("Solid")
	W.advance(0)
	eq(used.Fill._texture, "Interface\\Buttons\\WHITE8X8")
	eq(used.Fill._color[1], W.ns.BAR_TINTS.Blue[1], "refilling: blue")
	eq(ready.Fill._color[2], W.ns.BAR_TINTS.Green[2], "ready: green")
	local c = used.Fill._texCoord
	assert(c[1] == 0 and math.abs(c[2] - 47 / 60) < 0.01 and c[3] == 0 and c[4] == 1, "upright crop to the fill")
	-- Forever re-applies the fill when the bar resizes: still upright.
	used:SetFillPercent(0.5)
	eq(used.Fill._texCoord[3], 0, "upright after a resize")
	-- At the cap: red.
	for i = 1, 2 do table.insert(W.db.entries, { t = W.now - 60, map = 2876, name = "Shaper's Terrace", char = "Vexa-Doomhowl" }) end
	W.ns.Changed()
	W.advance(0)
	eq(used.Fill._color[1], W.ns.BAR_TINTS.Red[1], "capped: red")
	-- Back to Forever's own: the atlas again, untinted.
	used._colorType = nil
	W.settings.barTexture:SetValue("default")
	W.advance(0)
	eq(used._colorType, 1, "red atlas again")
	eq(used.Fill._color[1], 1, "tint cleared")
end)

test("bar texture: missing addons fall back, and late textures show up", function()
	local W = busy("blizzard")
	W.db.barTexture = "Glossy" -- From a SharedMedia pack that isn't loaded.
	W.slash("")
	local f = panel(W)
	local bar = f.slots.rows[1].bar
	eq(bar._colorType, 3, "Forever's own until it loads")
	local labels = {}
	for _, d in ipairs(W.initializers.barTexture.options()) do labels[d.value] = d.label end
	has(labels.Glossy, "(not loaded)", "still listed, marked")
	-- Its addon loads and registers it: the panel picks it up.
	local LSM = LibStub("LibSharedMedia-3.0")
	LSM:Register("statusbar", "Glossy", "Interface\\AddOns\\SharedMedia\\glossy.tga")
	W.advance(0)
	eq(bar.Fill._texture, "Interface\\AddOns\\SharedMedia\\glossy.tga", "drawn once registered")
	-- Registered, but the file isn't in this client: Forever's own, not an empty bar.
	W.missingFiles["Interface\\RaidFrame\\Raid-Bar-Hp-Fill"] = true
	bar._colorType = nil
	W.settings.barTexture:SetValue("Blizzard Raid Bar")
	W.advance(0)
	eq(bar._colorType, 3, "falls back to Forever's own")
end)

test("bar texture menu: previews, Forever first, only files the client has, scrolls when long", function()
	local W = busy("blizzard")
	W.missingFiles["Interface\\RaidFrame\\Raid-Bar-Hp-Fill"] = true
	local init = W.initializers.barTexture
	local data = init.options()
	eq(data[1].value, "default", "Forever's own first")
	has(data[1].label, "|A:common-stat-bar-blue:", "its preview is the real bar")
	local values = {}
	for _, d in ipairs(data) do values[d.value] = d.label end
	has(values.Solid or "", "|TInterface\\Buttons\\WHITE8X8:", "Solid with a preview strip")
	assert(values.Blizzard, "LibSharedMedia's built-ins listed")
	eq(values["Blizzard Raid Bar"], nil, "a file the client lacks isn't offered")
	-- Short list: no scrolling.
	local root = { SetScrollMode = function(self, h) self.scroll = h end }
	init.customOptionHandler(root)
	eq(root.scroll, nil, "short list doesn't scroll")
	local LSM = LibStub("LibSharedMedia-3.0")
	for i = 1, 20 do LSM:Register("statusbar", "Pack " .. i, "Interface\\AddOns\\Pack\\" .. i .. ".tga") end
	init.customOptionHandler(root)
	assert(root.scroll and root.scroll > 0, "long list scrolls")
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

local function lastPoint(f) return f._points[#f._points] end

test("opening the options keeps the panel open, above Settings and beside it", function()
	local W = busy("blizzard")
	W.slash("")
	local f = panel(W)
	f._left, f._top = 790, 700 -- Where Settings opens.
	local saved = W.db.window
	local broker = LibStub("LibDataBroker-1.1"):GetDataObjectByName("InstanceLockoutTracker")
	broker.OnClick(_G.LibDBIcon10_InstanceLockoutTracker, "RightButton")
	assert(SettingsPanel:IsShown(), "Settings open")
	assert(f:IsShown(), "panel still open")
	eq(f:GetFrameStrata(), "DIALOG", "above Settings (HIGH)")
	local p = lastPoint(f)
	eq(p[1], "TOPLEFT")
	eq(p[4], 1420 + 8, "just right of Settings")
	eq(p[5], 902, "level with its top")
	eq(W.db.window, saved, "not saved as your position")
	-- Changes show as you make them.
	W.settings.font_body:SetValue(15)
	W.advance(0)
	assert(f:IsShown())
	for _, fs in ipairs(fontsByRole(W, f).body) do eq(fs._fontSize, 15) end
	-- Settings closes: back where you had it, and back to its usual layer.
	f._left, f._top = 790, 700
	SettingsPanel:Hide()
	assert(f:IsShown(), "panel stays open")
	eq(f:GetFrameStrata(), "MEDIUM")
	p = lastPoint(f)
	assert(not (p[1] == "TOPLEFT" and p[4] == 1428), "moved back")
	eq(f.besideSettings, nil)
end)

test("beside Settings: left if the right is full, untouched if already clear, closed stays closed", function()
	local W = busy("dial")
	W.slash("")
	local f = panel(W)
	SettingsPanel._left = 990 -- Dragged right: no room for the panel there.
	f._left, f._top = 1000, 800
	W.ns.OpenOptions()
	local p = lastPoint(f)
	eq(p[4], 990 - 8 - 300, "to its left")
	SettingsPanel:Hide()
	-- Already clear of it: not moved.
	SettingsPanel._left = 500
	f._left, f._top = 40, 800
	f:ClearAllPoints()
	f:SetPoint("CENTER")
	W.ns.OpenOptions()
	eq(lastPoint(f)[1], "CENTER", "left where it is")
	eq(f:GetFrameStrata(), "DIALOG", "but still above")
	SettingsPanel:Hide()
	-- No room either side (1080p: about 1365 wide): over the category list
	-- on the left, never over the controls on the right.
	UIParent:SetSize(1365, 768)
	SettingsPanel._left, SettingsPanel._top = 222, 746
	f._left, f._top = 400, 700
	W.ns.OpenOptions()
	eq(lastPoint(f)[4], 0, "left edge")
	eq(lastPoint(f)[5], 746, "level with Settings")
	SettingsPanel:Hide()
	UIParent:SetSize(1920, 1080)
	-- Closed when you open the options: stays closed.
	W.slash("")
	assert(not f:IsShown())
	W.ns.OpenOptions()
	assert(not f:IsShown(), "not opened for you")
	-- The options' own Open button opens it beside Settings, leaving Settings open.
	for _, item in ipairs(W.layout.items) do
		if item.button == "Open the panel" then item.click() end
	end
	assert(SettingsPanel:IsShown(), "Settings stays open")
	assert(f:IsShown(), "panel open")
	eq(f:GetFrameStrata(), "DIALOG")
	SettingsPanel:Hide()
end)

test("beside Settings: drag it somewhere and it stays there", function()
	local W = busy("portals")
	W.slash("")
	local f = panel(W)
	f._left, f._top = 790, 700
	W.ns.OpenOptions()
	eq(f.besideSettings, true)
	f._scripts.OnDragStart(f)
	f._left, f._top = 60, 500
	f._scripts.OnDragStop(f)
	eq(W.db.window.left, 60, "saved where you dropped it")
	local where = lastPoint(f)
	SettingsPanel:Hide()
	assert(lastPoint(f) == where, "not moved back when Settings closes")
	eq(f.besideSettings, nil)
end)

test("options: every setting registered, scale and alts redraw", function()
	local W = busy("portals")
	for _, key in ipairs({ "theme", "portrait", "minimapButton", "tooltips", "scale", "font_title", "font_heading", "font_body", "font_detail", "locked", "cap", "scope", "warnLast", "nudge", "showAlts" }) do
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
