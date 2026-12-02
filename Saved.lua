-- Saved lockouts (raids, and any dungeon the game saves you to), kept for
-- every character you log in, so the panel can show your alts too.

local _, ns = ...

local REQUEST_THROTTLE = 10
local lastRequest = 0

local function record()
	local key = ns.Me()
	local char = ns.db.chars[key]
	if not char then
		char = { saved = {} }
		ns.db.chars[key] = char
	end
	return char, key
end

function ns.RecordCharacter()
	local char = record()
	char.name = UnitName("player")
	local _, class = UnitClass("player")
	char.class = class
	char.level = UnitLevel("player")
	char.seen = ns.Now()
end

-- Asks the server for fresh lockouts; UPDATE_INSTANCE_INFO answers.
function ns.RequestSaved(force)
	local now = GetTime()
	if not force and now - lastRequest < REQUEST_THROTTLE then return end
	lastRequest = now
	RequestRaidInfo()
end

function ns.ScanSaved()
	if ns.Me() == "?" then return end -- Too early in loading to know who you are.
	local now = ns.Now()
	local char = record()
	local saved = {}
	for i = 1, GetNumSavedInstances() do
		local name, _, reset, _, locked, extended, _, isRaid, maxPlayers, difficultyName, total, killed =
			GetSavedInstanceInfo(i)
		if name and reset and reset > 0 and (locked or extended) then
			saved[#saved + 1] = {
				name = name,
				expires = now + reset,
				killed = killed or 0,
				total = total or 0,
				raid = isRaid and true or false,
				size = maxPlayers,
				difficulty = difficultyName,
			}
			ns.db.known[name] = { total = total or 0, raid = isRaid and true or false, size = maxPlayers }
		end
	end
	table.sort(saved, function(a, b)
		if a.raid ~= b.raid then return a.raid end
		return a.name < b.name
	end)
	char.saved = saved
	char.scanned = now
	ns.Changed()
end

-- A character's lockouts that haven't expired yet.
function ns.SavedFor(key, now)
	now = now or ns.Now()
	local char = ns.db.chars[key]
	local out = {}
	if not char or not char.saved then return out end
	for _, lock in ipairs(char.saved) do
		if lock.expires > now then out[#out + 1] = lock end
	end
	return out
end

-- You first, then (with alts on) every other character with a lockout.
-- Each item is { key, char, saved, me }.
function ns.Characters(now)
	now = now or ns.Now()
	local me = ns.Me()
	local list = { { key = me, char = ns.db.chars[me] or {}, saved = ns.SavedFor(me, now), me = true } }
	if ns.db.showAlts then
		local others = {}
		for key, char in pairs(ns.db.chars) do
			if key ~= me then
				local saved = ns.SavedFor(key, now)
				if #saved > 0 then
					others[#others + 1] = { key = key, char = char, saved = saved }
				end
			end
		end
		table.sort(others, function(a, b) return a.key < b.key end)
		for _, item in ipairs(others) do list[#list + 1] = item end
	end
	return list
end

-- Every raid any character has been saved to, so the panel can list the
-- ones you're not saved to this week as well.
function ns.KnownRaids()
	local list = {}
	for name, info in pairs(ns.db.known) do
		if info.raid then list[#list + 1] = name end
	end
	table.sort(list, function(a, b)
		local sa, sb = ns.db.known[a].size or 0, ns.db.known[b].size or 0
		if sa ~= sb then return sa < sb end
		return a < b
	end)
	return list
end

-- "Hyjal Summit" -> "Hyjal", "Onyxia's Lair" -> "Onyxia", "The Deadmines" -> "Deadmines".
function ns.ShortName(name)
	local word = name:match("^[Tt]he (%S+)") or name:match("^(%S+)") or name
	return (word:gsub("'s$", ""):gsub(",$", ""))
end

function ns.WeeklyReset()
	if C_DateAndTime and C_DateAndTime.GetSecondsUntilWeeklyReset then
		return C_DateAndTime.GetSecondsUntilWeeklyReset() or 0
	end
	return 0
end

function ns.ForgetAlts()
	local me = ns.Me()
	for key in pairs(ns.db.chars) do
		if key ~= me then ns.db.chars[key] = nil end
	end
	ns.Changed()
end

-- Drop lockouts that have run out, so SavedVariables stay small.
local function pruneSaved(now)
	for _, char in pairs(ns.db.chars) do
		local saved = char.saved
		if saved then
			for i = #saved, 1, -1 do
				if saved[i].expires <= now then table.remove(saved, i) end
			end
		end
	end
end

ns.OnLoad(function()
	if not ns.db.known then ns.db.known = {} end
	ns.On("UPDATE_INSTANCE_INFO", ns.ScanSaved)
	ns.On("BOSS_KILL", function()
		C_Timer.After(2, function() ns.RequestSaved(true) end)
	end)
	ns.On("PLAYER_LEVEL_UP", function(level)
		local char = record()
		char.level = level
	end)
end)

ns.OnLogin(function()
	pruneSaved(ns.Now())
	ns.RecordCharacter()
	ns.RequestSaved(true)
end)
