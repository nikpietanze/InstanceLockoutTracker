-- Instance Lockout Tracker: how many instances you have left this hour, when the next one
-- frees up, and which raids each of your characters is saved to.

local ADDON_NAME, ns = ...

ns.NAME = "InstanceLockoutTracker" -- Folder, broker and minimap button name.
ns.TITLE = "Instance Lockout Tracker"
ns.SHORT = "Lockouts" -- Chat prefix and tooltip title.
ns.COLOR = "ff8fb8ff"
ns.MEDIA = "Interface\\AddOns\\" .. ADDON_NAME .. "\\Media\\"
ns.HOUR = 3600

local DB_VERSION = 1
ns.DEFAULTS = {
	-- Look
	theme = "blizzard", -- "blizzard" | "dial" | "portals" | "sandglass"
	portrait = "faction", -- Blizzard theme's portrait: "faction" | "class" | "character"
	barTexture = "default", -- Blizzard theme's bar fill: "default" (Forever's own) or a LibSharedMedia statusbar name
	minimapButton = true,
	minimap = { hide = false, minimapPos = 205 }, -- LibDBIcon's own table.
	tooltips = true,
	scale = 100, -- Panel scale, percent: everything, text and all.
	size = {}, -- { w, h }: the size you dragged the panel to, kept in every theme.
	fontSizes = {}, -- Role ("title", "heading", "body", "detail") -> pt, in every theme. Unset roles use the theme's own size.
	locked = false, -- No dragging or resizing.
	-- Hourly cap
	cap = 5,
	scope = "account", -- "account" | "character": whose entries count toward the cap.
	warnLast = true, -- Say so when you use your last entry.
	nudge = false, -- Say so when a slot frees up while you're at the cap.
	-- Raids
	showAlts = true,
	-- Data
	entries = {}, -- { t, map, name, char, copy, guessed } for every instance entered in the last hour.
	visits = {}, -- char -> map -> { copy, seen, reset }: the last copy of each dungeon you were in.
	chars = {}, -- "Name-Realm" -> { name, class, level, saved = { ... }, seen }
	known = {}, -- Raid name -> { total, raid, size }, for listing raids you're not saved to.
	window = nil, -- Saved panel position.
	debug = false,
}

local loadCallbacks, loginCallbacks = {}, {}
function ns.OnLoad(fn) loadCallbacks[#loadCallbacks + 1] = fn end
function ns.OnLogin(fn) loginCallbacks[#loginCallbacks + 1] = fn end

function ns.Print(message)
	print("|c" .. ns.COLOR .. ns.SHORT .. "|r " .. tostring(message))
end

function ns.Debug(message)
	if ns.db and ns.db.debug then
		ns.Print("|cff888888" .. tostring(message) .. "|r")
	end
end

function ns.Version()
	local version = C_AddOns.GetAddOnMetadata(ADDON_NAME, "Version")
	-- Split the token so the packager only substitutes it in the TOC.
	if not version or version == "@project" .. "-version@" then
		return "dev"
	end
	return version
end

function ns.Now()
	return GetServerTime and GetServerTime() or time()
end

local me
function ns.Me()
	if me then return me end
	local name, realm = UnitFullName("player")
	if not name then return "?" end
	if not realm or realm == "" then
		realm = GetNormalizedRealmName and GetNormalizedRealmName() or ""
	end
	if realm == "" then return name end
	me = name .. "-" .. realm
	return me
end

-- 3725 -> "1:02:05", 725 -> "12:05".
function ns.Clock(seconds)
	seconds = math.max(0, math.floor(seconds + 0.5))
	local h, m, s = math.floor(seconds / 3600), math.floor(seconds % 3600 / 60), seconds % 60
	if h > 0 then return ("%d:%02d:%02d"):format(h, m, s) end
	return ("%d:%02d"):format(m, s)
end

-- 370000 -> "4d 6h", 7300 -> "2h 1m", 300 -> "5m".
function ns.Duration(seconds)
	seconds = math.max(0, math.floor(seconds))
	local d, h, m = math.floor(seconds / 86400), math.floor(seconds % 86400 / 3600), math.floor(seconds % 3600 / 60)
	if d > 0 then return ("%dd %dh"):format(d, h) end
	if h > 0 then return ("%dh %dm"):format(h, m) end
	return ("%dm"):format(math.max(1, m))
end

local function copy(value)
	if type(value) ~= "table" then return value end
	local out = {}
	for k, v in pairs(value) do out[k] = copy(v) end
	return out
end

function ns.Migrate(db)
	-- Pre-release test builds had a single text size (a percentage, then an offset).
	db.textScale, db.textSize = nil, nil
	-- They also kept a size per theme; the one you were using becomes the size.
	if db.sizes then
		db.size = db.size or db.sizes[db.theme or ns.DEFAULTS.theme] or select(2, next(db.sizes))
		db.sizes = nil
	end
	for key, value in pairs(ns.DEFAULTS) do
		if db[key] == nil then
			db[key] = copy(value)
		end
	end
	db.version = DB_VERSION
	return db
end

-- Event dispatch: modules call ns.On(event, fn) instead of making frames.
local frame = CreateFrame("Frame")
local handlers = {}
function ns.On(event, fn)
	if not handlers[event] then
		handlers[event] = {}
		frame:RegisterEvent(event)
	end
	table.insert(handlers[event], fn)
end

function ns.Off(event)
	handlers[event] = nil
	frame:UnregisterEvent(event)
end

frame:RegisterEvent("ADDON_LOADED")
frame:RegisterEvent("PLAYER_LOGIN")
frame:SetScript("OnEvent", function(self, event, ...)
	if event == "ADDON_LOADED" then
		if ... ~= ADDON_NAME then return end
		self:UnregisterEvent("ADDON_LOADED")
		InstanceLockoutTrackerDB = ns.Migrate(InstanceLockoutTrackerDB or {})
		ns.db = InstanceLockoutTrackerDB
		for _, fn in ipairs(loadCallbacks) do fn() end
		return
	elseif event == "PLAYER_LOGIN" then
		self:UnregisterEvent("PLAYER_LOGIN")
		for _, fn in ipairs(loginCallbacks) do fn() end
		return
	end
	local list = handlers[event]
	if list then
		for i = 1, #list do list[i](...) end
	end
end)

-- Something changed. Everything that shows it redraws once on the next
-- frame, however many changes arrive.
local changePending
local listeners = {}
function ns.OnChanged(fn) listeners[#listeners + 1] = fn end
function ns.Changed()
	if changePending then return end
	changePending = true
	C_Timer.After(0, function()
		changePending = false
		for _, fn in ipairs(listeners) do fn() end
	end)
end

local function printStatus()
	local version, build, _, interface = GetBuildInfo()
	local now = ns.Now()
	ns.Print(("%s on client %s (%s), interface %s"):format(ns.Version(), version, build, interface))
	local used = ns.Used(now)
	print(("  entries: %d of %d used, counting per %s, %d logged in the last hour"):format(#used, ns.db.cap,
		ns.db.scope, #ns.db.entries))
	for _, entry in ipairs(used) do
		print(("    %s %s, %s ago, frees in %s%s"):format(entry.char or "?", entry.name or "?",
			ns.Clock(now - entry.t), ns.Clock(entry.t + ns.HOUR - now), entry.guessed and " (from the game's message)" or ""))
	end
	local inside, kind = IsInInstance()
	local name, _, _, _, _, _, _, mapID = GetInstanceInfo()
	print(("  here: %s (%s, map %s, copy %s)"):format(tostring(name), inside and tostring(kind) or "outside",
		tostring(mapID), tostring(ns.CurrentCopy and ns.CurrentCopy() or "?")))
	local chars = 0
	for _ in pairs(ns.db.chars) do chars = chars + 1 end
	local mine = ns.db.chars[ns.Me()]
	print(("  characters: %d known, %d saved here, weekly reset in %s"):format(chars,
		mine and mine.saved and #mine.saved or 0, ns.Duration(ns.WeeklyReset())))
	print(("  theme=%s minimap=%s scale=%d text=%s locked=%s warnLast=%s nudge=%s alts=%s"):format(ns.db.theme,
		tostring(ns.db.minimapButton), ns.db.scale, ns.UI and ns.UI.FontSize and ("%d/%d/%d/%d pt"):format(ns.UI.FontSize("title"), ns.UI.FontSize("heading"),
		ns.UI.FontSize("body"), ns.UI.FontSize("detail")) or "?", tostring(ns.db.locked),
		tostring(ns.db.warnLast), tostring(ns.db.nudge), tostring(ns.db.showAlts)))
end

local function printHelp()
	ns.Print("Commands:")
	print("  /ilt - open or close the panel")
	print("  /ilt reset - reset your instances (solo or party leader, outside)")
	print("  /ilt theme [blizzard | dial | portals | sandglass] - switch the look")
	print("  /ilt minimap - show or hide the minimap button")
	print("  /ilt clear - forget this hour's entries, if the count is wrong")
	print("  /ilt options | status | debug | help")
end

-- Addon compartment (the addons button by the minimap).
function InstanceLockoutTracker_OnCompartmentClick(_, mouseButton)
	if mouseButton == "RightButton" then
		ns.OpenOptions()
	else
		ns.TogglePanel()
	end
end

function InstanceLockoutTracker_OnCompartmentEnter(_, button)
	ns.ShowTooltip(GameTooltip, button, "ANCHOR_LEFT")
end

function InstanceLockoutTracker_OnCompartmentLeave()
	ns.HideTooltip(GameTooltip)
end

function ns.SlashCommand(input)
	input = strtrim(input or "")
	local word, rest = input:match("^(%S*)%s*(.-)$")
	word = (word or ""):lower()
	rest = (rest or ""):lower()

	if word == "" or word == "show" or word == "toggle" then
		ns.TogglePanel()
	elseif word == "options" or word == "config" or word == "settings" then
		ns.OpenOptions()
	elseif word == "reset" then
		ns.ResetInstances()
	elseif word == "theme" then
		ns.SetTheme(rest ~= "" and rest or nil)
	elseif word == "minimap" then
		ns.SetMinimapButton(not ns.db.minimapButton)
		ns.Print(ns.db.minimapButton and "Minimap button shown." or "Minimap button hidden. /ilt minimap brings it back.")
	elseif word == "clear" then
		ns.ClearEntries()
		ns.Print("Forgot this hour's instance entries.")
	elseif word == "status" then
		printStatus()
	elseif word == "debug" then
		ns.db.debug = not ns.db.debug
		ns.Print(ns.db.debug and "Debug on: instance messages and entry decisions print in chat." or "Debug off.")
	else
		printHelp()
	end
end

SLASH_INSTANCELOCKOUTTRACKER1 = "/ilt"
SLASH_INSTANCELOCKOUTTRACKER2 = "/lockout" -- 1.0.0's command; still works, no longer shown.
SlashCmdList.INSTANCELOCKOUTTRACKER = function(input) ns.SlashCommand(input) end
