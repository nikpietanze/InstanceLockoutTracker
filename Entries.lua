-- The hourly instance cap. The client has no API for it, so Instance Lockout Tracker keeps
-- its own log: every time you zone into a fresh copy of a dungeon, that's an
-- entry, and each entry frees up an hour after you entered.
--
-- Going back into the same copy (after a wipe, or to sell) doesn't count. A
-- copy is "the same" until you reset it or it's been empty for an hour. When a
-- creature's GUID is readable, it names the exact copy and settles any doubt.

local _, ns = ...

local HOUR = ns.HOUR
local VISIT_MEMORY = 2 * HOUR -- How long to remember which copy of a dungeon you were in.
local issecretvalue = issecretvalue or function() return false end

local current -- The dungeon you're in: { map, name, t, copy, entry, previous }.
local schedule -- The C_Timer for the next entry to expire.

local function isDungeon()
	local inside, kind = IsInInstance()
	return inside and kind == "party"
end

local function visitsFor(char)
	local visits = ns.db.visits[char]
	if not visits then
		visits = {}
		ns.db.visits[char] = visits
	end
	return visits
end

function ns.Prune(now)
	now = now or ns.Now()
	local entries = ns.db.entries
	for i = #entries, 1, -1 do
		if entries[i].t + HOUR <= now then table.remove(entries, i) end
	end
	for char, visits in pairs(ns.db.visits) do
		for map, visit in pairs(visits) do
			if now - (visit.seen or 0) > VISIT_MEMORY then visits[map] = nil end
		end
		if next(visits) == nil then ns.db.visits[char] = nil end
	end
end

-- The entries counting toward your cap right now, soonest to free first.
function ns.Used(now)
	now = now or ns.Now()
	local me, perCharacter = ns.Me(), ns.db.scope == "character"
	local out = {}
	for _, entry in ipairs(ns.db.entries) do
		if entry.t + HOUR > now and (not perCharacter or entry.char == me) then
			out[#out + 1] = entry
		end
	end
	table.sort(out, function(a, b) return a.t < b.t end)
	return out
end

function ns.Left(now)
	return math.max(0, ns.db.cap - #ns.Used(now))
end

-- Seconds until the oldest entry frees up, or nil with none used.
function ns.NextFree(now)
	now = now or ns.Now()
	local used = ns.Used(now)
	if #used == 0 then return nil end
	return used[1].t + HOUR - now
end

-- One timer for the soonest expiry; nothing polls.
function ns.Schedule()
	if schedule then
		schedule:Cancel()
		schedule = nil
	end
	local now = ns.Now()
	local used = ns.Used(now)
	if #used == 0 then return end
	local wasCapped = #used >= ns.db.cap
	local wait = used[1].t + HOUR - now
	schedule = C_Timer.NewTimer(math.max(1, wait + 0.5), function()
		schedule = nil
		ns.Prune()
		if wasCapped and ns.db.nudge and ns.Left() > 0 then
			ns.Print("An instance slot is free again.")
		end
		ns.Schedule()
		ns.Changed()
	end)
end

local function addEntry(t, map, name, copy, guessed)
	local entry = { t = t, map = map, name = name, char = ns.Me(), copy = copy, guessed = guessed }
	table.insert(ns.db.entries, entry)
	ns.Prune()
	ns.Schedule()
	ns.Changed()
	return entry
end

local function removeEntry(entry)
	for i, e in ipairs(ns.db.entries) do
		if e == entry then
			table.remove(ns.db.entries, i)
			break
		end
	end
	ns.Schedule()
	ns.Changed()
end

local function warnIfLast()
	if not ns.db.warnLast then return end
	local now = ns.Now()
	if ns.Left(now) == 0 then
		ns.Print(("That was your last instance this hour. The next one frees up in %s."):format(
			ns.Clock(ns.NextFree(now) or HOUR)))
	end
end

function ns.ClearEntries()
	wipe(ns.db.entries)
	ns.Schedule()
	ns.Changed()
end

function ns.CurrentCopy()
	return current and current.copy
end

-- Creature GUIDs read "Creature-0-server-map-copy-npc-spawn". Watching them
-- only runs from zoning in until the first one is read.
local watcher = CreateFrame("Frame")
local WATCH_EVENTS = { "NAME_PLATE_UNIT_ADDED", "PLAYER_TARGET_CHANGED", "UPDATE_MOUSEOVER_UNIT" }

local function stopWatching()
	for _, event in ipairs(WATCH_EVENTS) do watcher:UnregisterEvent(event) end
end

local function startWatching()
	for _, event in ipairs(WATCH_EVENTS) do watcher:RegisterEvent(event) end
end

function ns.CopyFromGUID(guid, map)
	if type(guid) ~= "string" or issecretvalue(guid) then return nil end
	local kind, _, _, guidMap, copy = strsplit("-", guid)
	if (kind == "Creature" or kind == "Vehicle" or kind == "GameObject") and tonumber(guidMap) == map and copy then
		return copy
	end
	return nil
end

-- The first creature we can read names the copy we're in.
function ns.LearnCopy(copy)
	if not current or not copy then return end
	stopWatching()
	if current.copy == copy then return end
	local visit = visitsFor(ns.Me())[current.map]
	if current.entry and current.previous and copy == current.previous then
		-- We counted this as a fresh copy, but it's the one you were in before.
		ns.Debug(("%s: same copy as before after all, entry removed"):format(current.name))
		removeEntry(current.entry)
		current.entry = nil
		current.warnPending = nil
	elseif not current.entry and current.copy and copy ~= current.copy then
		-- We took this for the copy you were in before, but it's a new one.
		ns.Debug(("%s: new copy %s, counting it"):format(current.name, copy))
		current.entry = addEntry(current.t, current.map, current.name, copy)
		warnIfLast()
	elseif current.entry then
		current.entry.copy = copy
		if current.warnPending then
			current.warnPending = nil
			warnIfLast()
		end
	end
	current.copy = copy
	if visit then visit.copy = copy end
end

watcher:SetScript("OnEvent", function(_, event, unit)
	if event == "PLAYER_TARGET_CHANGED" then
		unit = "target"
	elseif event == "UPDATE_MOUSEOVER_UNIT" then
		unit = "mouseover"
	end
	if not current or not unit then return end
	ns.LearnCopy(ns.CopyFromGUID(UnitGUID(unit), current.map))
end)

local function leaveDungeon(now)
	if not current then return end
	local visit = visitsFor(ns.Me())[current.map]
	if visit then visit.seen = now end
	if current.warnPending then warnIfLast() end -- Never learned the copy; the entry stands.
	current = nil
	stopWatching()
end

-- reloading: true for a /reload inside, which never counts as entering.
function ns.EnterDungeon(now, reloading)
	local name, _, _, _, _, _, _, map = GetInstanceInfo()
	if not map then return end
	local visits = visitsFor(ns.Me())
	local visit = visits[map]
	current = { map = map, name = name, t = now }
	local sameCopy = visit and not visit.reset and now - (visit.seen or 0) < HOUR
	if reloading or sameCopy then
		current.copy = visit and visit.copy
		ns.Debug(("%s: back in the same copy, not counted"):format(tostring(name)))
	else
		-- Kept even after a reset: if the reset failed, the GUID will match it.
		current.previous = visit and visit.copy or nil
		current.entry = addEntry(now, map, name, nil)
		ns.Debug(("%s: new copy, counted (%d of %d)"):format(tostring(name), #ns.Used(now), ns.db.cap))
		if current.previous then
			-- After a reset the GUID may still show it failed; warn once we know.
			current.warnPending = true
		else
			warnIfLast()
		end
	end
	-- Fetched again: adding the entry prunes, which can drop an empty visits table.
	visitsFor(ns.Me())[map] = { name = name, copy = current.copy, seen = now }
	startWatching()
end

function ns.OnZone(isInitialLogin, isReloadingUi)
	local now = ns.Now()
	if isDungeon() then
		local _, _, _, _, _, _, _, map = GetInstanceInfo()
		if current and current.map == map then
			return -- Still here: a loading screen inside the same dungeon.
		end
		leaveDungeon(now)
		ns.EnterDungeon(now, isReloadingUi)
	else
		leaveDungeon(now)
	end
end

-- name: the dungeon the game says was reset, or nil for all of them.
function ns.MarkReset(name)
	local visits = visitsFor(ns.Me())
	local matched = false
	for _, visit in pairs(visits) do
		if name and visit.name == name then
			visit.reset = true
			matched = true
		end
	end
	if not matched then
		for _, visit in pairs(visits) do visit.reset = true end
	end
	ns.Debug(("reset: %s"):format(name or "all"))
end

local lastCapMessage = 0
-- The game turned you away at a portal, so you're at the cap whatever we
-- counted. Fill the count so the panel agrees with the game.
function ns.GameSaysCapped()
	local now = ns.Now()
	local used = #ns.Used(now)
	local cap = ns.db.cap
	if used < cap then
		for _ = used + 1, cap do
			table.insert(ns.db.entries, { t = now, map = 0, name = "?", char = ns.Me(), guessed = true })
		end
		ns.Schedule()
		ns.Changed()
	end
	if now - lastCapMessage > 30 then
		lastCapMessage = now
		local hint = ""
		if used < cap and ns.db.scope == "character" then
			hint = " Your other characters' entries may count too: try counting per account in the options."
		end
		ns.Print(("The game says you've entered too many instances (Instance Lockout Tracker had counted %d of %d).%s"):format(
			used, cap, hint))
	end
end

-- The same test as "Reset all instances" in your portrait menu
-- (UnitPopupResetInstancesButtonMixin). CanShowResetInstances() isn't it:
-- in Forever it says no even when the menu lets you reset.
function ns.CanResetInstances()
	if IsInInstance() then return false end
	if IsInGroup and IsInGroup() then
		local leader = UnitIsGroupLeader("player")
		if not issecretvalue(leader) and not leader then return false end
	end
	if HasLFGRestrictions and HasLFGRestrictions() then return false end
	return true
end

function ns.ResetInstances()
	if not ns.CanResetInstances() then
		ns.Print("You can reset instances when you're outside them, and solo or the party leader.")
		return
	end
	ResetInstances() -- The hook below marks your dungeons as reset.
end

-- The panel's button: the game's own "Reset all instances?" confirmation,
-- like the portrait menu, falling back to resetting straight away.
function ns.ConfirmReset()
	if not ns.CanResetInstances() then return ns.ResetInstances() end
	if StaticPopup_Show and StaticPopupDialogs and StaticPopupDialogs.CONFIRM_RESET_INSTANCES then
		StaticPopup_Show("CONFIRM_RESET_INSTANCES")
	else
		ns.ResetInstances()
	end
end

-- System messages. Built from the client's own strings where it has them.
local function patternFrom(format)
	local p = format:gsub("%%s", "\001")
	p = p:gsub("[%^%$%(%)%%%.%[%]%*%+%-%?]", "%%%0")
	return "^" .. p:gsub("\001", "(.+)") .. "$"
end

local RESET_PATTERN = patternFrom(INSTANCE_RESET_SUCCESS or "%s has been reset.")
local TOO_MANY = {}
for _, text in ipairs({ TRANSFER_ABORT_TOO_MANY_INSTANCES, ERR_TOO_MANY_INSTANCES,
	"You have entered too many instances recently." }) do
	if type(text) == "string" then TOO_MANY[text] = true end
end

function ns.OnSystemMessage(text)
	if type(text) ~= "string" or issecretvalue(text) then return end
	local name = text:match(RESET_PATTERN)
	if name then
		ns.MarkReset(name)
		return
	end
	if TOO_MANY[text] or text:lower():find("too many instances", 1, true) then
		ns.GameSaysCapped()
		return
	end
	if ns.db.debug and text:lower():find("instance", 1, true) then
		ns.Debug("system message: " .. text)
	end
end

ns.OnLoad(function()
	-- Every reset, from this addon, the portrait menu or another addon. The
	-- game's confirmation can arrive as a secret value, so don't wait for it.
	hooksecurefunc("ResetInstances", function() ns.MarkReset(nil) end)
	ns.Prune()
	ns.On("PLAYER_ENTERING_WORLD", ns.OnZone)
	ns.On("CHAT_MSG_SYSTEM", ns.OnSystemMessage)
	ns.On("UI_ERROR_MESSAGE", function(_, message) ns.OnSystemMessage(message) end)
end)

ns.OnLogin(function()
	ns.Schedule()
end)
