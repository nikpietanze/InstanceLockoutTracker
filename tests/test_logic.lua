-- Logic tests: the hourly count, saved lockouts and slash commands, run
-- against the fake client in wowmock.lua.
-- Usage: lua5.1 tests/test_logic.lua [repo root]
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

local function printed(W, pattern)
	for _, line in ipairs(W.printed) do
		if line:find(pattern) then return line end
	end
	return nil
end

local function fresh(db, opts) return mock.install(root, db, opts) end

local TERRACE, BLACKMAW = 2876, 2881

print("Logic tests")

test("a fresh install has the defaults", function()
	local W = fresh()
	eq(W.db.theme, "blizzard")
	eq(W.db.cap, 5)
	eq(W.db.scope, "account")
	eq(W.db.minimapButton, true)
	eq(W.ns.Left(), 5)
	eq(W.ns.NextFree(), nil)
end)

test("zoning into a dungeon counts an entry", function()
	local W = fresh()
	W.zone("Shaper's Terrace", TERRACE)
	eq(#W.ns.Used(), 1)
	eq(W.ns.Left(), 4)
	eq(W.ns.Used()[1].name, "Shaper's Terrace")
	eq(W.ns.Used()[1].char, "Vexa-Doomhowl")
end)

test("going back into the same copy doesn't count", function()
	local W = fresh()
	W.zone("Shaper's Terrace", TERRACE)
	W.advance(300)
	W.zone(nil)
	W.advance(60)
	W.zone("Shaper's Terrace", TERRACE)
	eq(#W.ns.Used(), 1)
end)

test("a loading screen inside the dungeon doesn't count", function()
	local W = fresh()
	W.zone("Shaper's Terrace", TERRACE)
	W.zone("Shaper's Terrace", TERRACE)
	eq(#W.ns.Used(), 1)
end)

test("a /reload inside doesn't count", function()
	local W = fresh()
	W.zone("Shaper's Terrace", TERRACE, { reload = true })
	eq(#W.ns.Used(), 0)
end)

test("after a reset, going in again counts", function()
	local W = fresh()
	W.zone("Shaper's Terrace", TERRACE)
	W.zone(nil)
	W.system("Shaper's Terrace has been reset.")
	W.zone("Shaper's Terrace", TERRACE)
	eq(#W.ns.Used(), 2)
end)

test("a reset of one dungeon leaves the others alone", function()
	local W = fresh()
	W.zone("Shaper's Terrace", TERRACE)
	W.zone(nil)
	W.zone("Blackmaw Hold", BLACKMAW)
	W.zone(nil)
	W.system("Blackmaw Hold has been reset.")
	W.zone("Shaper's Terrace", TERRACE)
	eq(#W.ns.Used(), 2, "Terrace wasn't reset")
	W.zone(nil)
	W.zone("Blackmaw Hold", BLACKMAW)
	eq(#W.ns.Used(), 3, "Blackmaw was")
end)

test("a reset message the client hides is ignored", function()
	local W = fresh()
	W.zone("Shaper's Terrace", TERRACE)
	W.zone(nil)
	W.secret["Shaper's Terrace has been reset."] = true
	W.system("Shaper's Terrace has been reset.")
	W.zone("Shaper's Terrace", TERRACE)
	eq(#W.ns.Used(), 1)
end)

test("a new copy seen on a creature counts, even without a reset message", function()
	local W = fresh()
	W.zone("Shaper's Terrace", TERRACE)
	W.target("00001A2B")
	eq(W.ns.Used()[1].copy, "00001A2B")
	W.zone(nil)
	-- Someone else reset it; we didn't see the message.
	W.zone("Shaper's Terrace", TERRACE)
	eq(#W.ns.Used(), 1, "assumed the same copy")
	W.target("00009F00")
	eq(#W.ns.Used(), 2, "a different copy is a new entry")
end)

test("the same copy seen after a failed reset takes the entry back", function()
	local W = fresh()
	W.zone("Shaper's Terrace", TERRACE)
	W.target("00001A2B")
	W.zone(nil)
	W.ns.ResetInstances() -- Someone was still inside, so it didn't really reset.
	W.zone("Shaper's Terrace", TERRACE)
	eq(#W.ns.Used(), 2, "counted after the reset")
	W.target("00001A2B")
	eq(#W.ns.Used(), 1, "same copy, so not a new entry")
end)

test("after a reset, the last-entry warning waits until the copy is known", function()
	local W = fresh()
	W.zone("Shaper's Terrace", TERRACE)
	W.target("00001A2B")
	W.zone(nil)
	for i = 1, 3 do
		W.zone("Dungeon " .. i, 3000 + i)
		W.zone(nil)
	end
	W.ns.ResetInstances()
	W.zone("Shaper's Terrace", TERRACE)
	eq(W.ns.Left(), 0)
	eq(printed(W, "last instance"), nil, "not before the copy is known")
	W.target("00001A2B") -- Someone was still inside: same copy.
	eq(W.ns.Left(), 1)
	eq(printed(W, "last instance"), nil, "never, since it didn't count")
	W.zone(nil)
	W.ns.ResetInstances()
	W.zone("Shaper's Terrace", TERRACE)
	W.target("00007777")
	assert(printed(W, "last instance"), "warned once the new copy showed")
end)

test("hidden GUIDs and other maps' GUIDs teach nothing", function()
	local W = fresh()
	W.zone("Shaper's Terrace", TERRACE)
	local guid = "Creature-0-4212-2876-0000AAAA-12345-0000ABCDEF"
	W.secret[guid] = true
	W.guids.target = guid
	W.fire("PLAYER_TARGET_CHANGED")
	eq(W.ns.CurrentCopy(), nil)
	W.target("0000BBBB", 1234)
	eq(W.ns.CurrentCopy(), nil)
	eq(W.ns.CopyFromGUID("Player-4212-0ABCDEF", TERRACE), nil)
end)

test("an hour after the last visit, the copy is gone and entering counts", function()
	local W = fresh()
	W.zone("Shaper's Terrace", TERRACE)
	W.zone(nil)
	W.advance(3700)
	W.zone("Shaper's Terrace", TERRACE)
	eq(#W.ns.Used(), 1, "the first entry expired, the second counts")
	eq(#W.db.entries, 1)
end)

test("raids don't count toward the hourly cap", function()
	local W = fresh()
	W.zone("Hyjal Summit", 3001, { kind = "raid" })
	eq(#W.ns.Used(), 0)
end)

test("entries free up an hour after you entered", function()
	local W = fresh()
	W.zone("Shaper's Terrace", TERRACE)
	W.advance(600)
	W.zone(nil)
	eq(W.ns.NextFree(), 3000)
	W.advance(2999)
	eq(W.ns.Left(), 4)
	W.advance(2)
	eq(W.ns.Left(), 5)
	eq(#W.db.entries, 0, "pruned by the expiry timer")
end)

test("the fifth entry warns, and the nudge says when a slot frees", function()
	local W = fresh()
	W.db.nudge = true
	for i = 1, 5 do
		W.zone("Dungeon " .. i, 3000 + i)
		W.zone(nil)
		W.advance(60)
	end
	eq(W.ns.Left(), 0)
	assert(printed(W, "That was your last instance this hour"), "warned on the last one")
	W.printed = {}
	W.advance(3600)
	assert(printed(W, "An instance slot is free again"), "nudged")
end)

test("no warning or nudge when they're off", function()
	local W = fresh()
	W.db.warnLast = false
	for i = 1, 5 do
		W.zone("Dungeon " .. i, 3000 + i)
		W.zone(nil)
	end
	W.advance(3700)
	eq(#W.printed, 0)
end)

test("per account counts every character, per character only yours", function()
	local W = fresh()
	table.insert(W.db.entries, { t = W.now - 100, map = 1, name = "Wailing Caverns", char = "Gorgrom-Doomhowl" })
	table.insert(W.db.entries, { t = W.now - 50, map = 2, name = "Deadmines", char = "Vexa-Doomhowl" })
	eq(#W.ns.Used(), 2)
	W.db.scope = "character"
	eq(#W.ns.Used(), 1)
	eq(W.ns.Used()[1].name, "Deadmines")
end)

test("the game's too-many-instances message fills the count", function()
	local W = fresh()
	W.db.scope = "character"
	W.zone("Shaper's Terrace", TERRACE)
	W.zone(nil)
	W.system("You have entered too many instances recently.")
	eq(W.ns.Left(), 0)
	local line = printed(W, "too many instances")
	assert(line and line:find("counted 1 of 5"), line)
	assert(line:find("per account"), "suggests counting per account")
	W.printed = {}
	W.fire("UI_ERROR_MESSAGE", 1, "You have entered too many instances recently.")
	eq(#W.printed, 0, "doesn't repeat itself within 30 seconds")
end)

test("the cap message when you're already at the cap adds nothing", function()
	local W = fresh()
	for i = 1, 5 do
		W.zone("Dungeon " .. i, 3000 + i)
		W.zone(nil)
	end
	W.system("You have entered too many instances recently.")
	eq(#W.db.entries, 5)
end)

test("a lower cap and per-character scope reschedule", function()
	local W = fresh()
	W.zone("Shaper's Terrace", TERRACE)
	W.zone(nil)
	W.settings.cap:SetValue(1)
	eq(W.ns.Left(), 0)
	W.settings.cap:SetValue(5)
	eq(W.ns.Left(), 4)
end)

test("saved lockouts are recorded with expiry and bosses", function()
	local W = fresh()
	W.saved = {
		{ name = "Onyxia's Lair", reset = 3600 * 24, total = 1, killed = 1, size = 40 },
		{ name = "Hyjal Summit", reset = 3600 * 100, total = 5, killed = 3, size = 20 },
		{ name = "Old Lockout", reset = 0, total = 4, killed = 4 },
	}
	W.fire("UPDATE_INSTANCE_INFO")
	local mine = W.ns.SavedFor("Vexa-Doomhowl")
	eq(#mine, 2)
	eq(mine[1].name, "Hyjal Summit")
	eq(mine[1].killed, 3)
	eq(mine[1].expires, W.now + 360000)
	eq(W.db.chars["Vexa-Doomhowl"].class, "ROGUE")
	local known = W.ns.KnownRaids()
	eq(known[1], "Hyjal Summit", "smaller raids first")
	eq(known[2], "Onyxia's Lair")
end)

test("expired lockouts drop out", function()
	local W = fresh()
	W.saved = { { name = "Hyjal Summit", reset = 600, total = 5, killed = 2 } }
	W.fire("UPDATE_INSTANCE_INFO")
	eq(#W.ns.SavedFor("Vexa-Doomhowl"), 1)
	W.advance(601)
	eq(#W.ns.SavedFor("Vexa-Doomhowl"), 0)
end)

test("characters: you first, then alts with lockouts", function()
	local db = {
		chars = {
			["Gorgrom-Doomhowl"] = { name = "Gorgrom", class = "WARRIOR", saved = {
				{ name = "Hyjal Summit", expires = 1765000000 + 9999, killed = 5, total = 5, raid = true } } },
			["Aldric-Doomhowl"] = { name = "Aldric", class = "MAGE", saved = {} },
		},
	}
	local W = fresh(db)
	local chars = W.ns.Characters()
	eq(#chars, 2)
	eq(chars[1].key, "Vexa-Doomhowl")
	assert(chars[1].me)
	eq(chars[2].key, "Gorgrom-Doomhowl")
	W.db.showAlts = false
	eq(#W.ns.Characters(), 1)
	W.ns.ForgetAlts()
	eq(W.db.chars["Gorgrom-Doomhowl"], nil)
	assert(W.db.chars["Vexa-Doomhowl"], "keeps you")
end)

test("a boss kill asks for fresh lockouts", function()
	local W = fresh()
	local before = W.raidInfoRequests
	W.fire("BOSS_KILL", 1, "Onyxia")
	W.advance(3)
	eq(W.raidInfoRequests, before + 1)
end)

test("short raid names", function()
	local W = fresh()
	eq(W.ns.ShortName("Hyjal Summit"), "Hyjal")
	eq(W.ns.ShortName("Onyxia's Lair"), "Onyxia")
	eq(W.ns.ShortName("The Deadmines"), "Deadmines")
	eq(W.ns.ShortName("Barrow Deeps"), "Barrow")
end)

test("clock and duration formats", function()
	local W = fresh()
	eq(W.ns.Clock(725), "12:05")
	eq(W.ns.Clock(3725), "1:02:05")
	eq(W.ns.Clock(-4), "0:00")
	eq(W.ns.Duration(370000), "4d 6h")
	eq(W.ns.Duration(7300), "2h 1m")
	eq(W.ns.Duration(20), "1m")
end)

test("/ilt reset resets when you can, and says why when you can't", function()
	local W = fresh()
	W.slash("reset")
	eq(W.resets, 1)
	W.group, W.leader = true, false
	W.slash("reset")
	eq(W.resets, 1)
	assert(printed(W, "solo or the party leader"))
	W.leader = true
	W.slash("reset")
	eq(W.resets, 2, "the group leader can")
	W.group, W.inside = false, true
	W.slash("reset")
	eq(W.resets, 2, "not from inside an instance")
end)

test("a reset from the portrait menu marks your dungeons too", function()
	local W = fresh()
	W.zone("Shaper's Terrace", 2876)
	W.zone(nil)
	ResetInstances() -- What the portrait menu's confirmation calls.
	W.zone("Shaper's Terrace", 2876)
	eq(#W.ns.Used(), 2, "counted as a fresh copy")
end)

test("/ilt theme switches, cycles and rejects unknown names", function()
	local W = fresh()
	W.slash("theme")
	eq(W.db.theme, "dial", "alphabetical, from Blizzard")
	W.slash("theme sandglass")
	eq(W.db.theme, "sandglass")
	W.slash("theme")
	eq(W.db.theme, "blizzard", "cycles back around")
	W.slash("theme bogus")
	eq(W.db.theme, "blizzard")
	assert(printed(W, "No theme called"))
end)

test("/ilt minimap hides and shows the button", function()
	local W = fresh()
	W.slash("minimap")
	eq(W.db.minimapButton, false)
	eq(W.db.minimap.hide, true)
	W.slash("minimap")
	eq(W.db.minimap.hide, false)
end)

test("/ilt clear, status, debug, help and options", function()
	local W = fresh()
	W.zone("Shaper's Terrace", TERRACE)
	W.slash("status")
	assert(printed(W, "1 of 5 used"), "status shows the count")
	W.slash("clear")
	eq(#W.db.entries, 0)
	W.slash("debug")
	eq(W.db.debug, true)
	W.system("Your instance lock was extended.")
	assert(printed(W, "system message: Your instance lock"), "debug echoes instance messages")
	W.slash("help")
	assert(printed(W, "/ilt reset"))
	assert(not printed(W, "/lockout"), "help only shows /ilt")
	eq(_G.SLASH_INSTANCELOCKOUTTRACKER1, "/ilt", "/ilt is the command")
	eq(_G.SLASH_INSTANCELOCKOUTTRACKER2, "/lockout", "1.0.0's /lockout still works")
	eq(_G.SlashCmdList.INSTANCELOCKOUTTRACKER ~= nil, true)
	W.slash("options")
	eq(W.settingsOpened, 77)
end)

test("settings don't try to open in combat", function()
	local W = fresh()
	W.combat = true
	W.slash("options")
	eq(W.settingsOpened, nil)
	assert(printed(W, "in combat"))
end)

test("entries persist across a reload", function()
	local W = fresh()
	W.zone("Shaper's Terrace", TERRACE)
	local W2 = fresh(W.db)
	eq(#W2.ns.Used(), 1)
end)

print(("%d passed, %d failed"):format(passed, failed))
os.exit(failed == 0 and 0 or 1)
