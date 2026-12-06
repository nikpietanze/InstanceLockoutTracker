# Contributing

Thanks for helping out. A few ground rules keep Instance Lockout Tracker small and dependable:

- **Scope.** Two questions: can I enter another dungeon right now, and what is each of my characters locked to? Run history, gold, XP or reputation per run, loot and trade logs, alt gold and professions, group sync, chat announcements, run timers, currencies and world bosses are out of scope. Nova Instance Tracker covers those.
- **Nothing runs while you play.** No `OnUpdate`. Event handlers and one timer for the next expiry are fine; anything that ticks must stop when nothing is on screen.
- **Local only.** No addon messages, no network, and no chat output unless the player turned it on or typed a command.
- **Every theme gets every feature.** A change to what the panel shows has to work in Blizzard, Dial, Portals and Sandglass.
- **Run the tests.** `lua5.1 tests/test_logic.lua .` and `lua5.1 tests/test_ui.lua .` must pass. Counting changes need a test in `test_logic.lua`, and new panel code should be reached by `test_ui.lua`.
- **Test in game.** In your PR, say what you tested, on which client build and theme, and what you couldn't verify. [docs/TESTING.md](docs/TESTING.md) has the checklist.
- **No copied code** from addons with incompatible licenses.
- Use tabs for indentation in Lua.

## Layout

| File | What's in it |
|---|---|
| `Core.lua` | Saved variables, events, `/lockout`, addon compartment, status |
| `Entries.lua` | The hourly count: entering, re-entering, resets, creature GUIDs, the game's cap message |
| `Saved.lua` | Saved lockouts per character, known raids, weekly reset |
| `Themes.lua` | The four looks: skins, slots, rows, sections and footers |
| `Panel.lua` | Stacks the active theme's parts; theme switching |
| `Minimap.lua` | Minimap button, data broker feed, summary tooltip |
| `Options.lua` | Esc → Options → AddOns → Instance Lockout Tracker |
| `Media/`, `tools/make_media.py` | Textures, and the script that draws them |
