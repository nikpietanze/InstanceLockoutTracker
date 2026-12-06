<p align="center">
  <img src="docs/logo/logo.png" alt="Instance Lockout Tracker logo" width="160">
</p>

<h1 align="center">Instance Lockout Tracker</h1>

<p align="center">
  A small World of Warcraft: Forever addon that keeps track of your instance lockouts. It shows how many dungeons you can still enter this hour, when the next one frees up, and which raids each of your characters is saved to.
</p>

<p align="center">
  <a href="https://github.com/nikpietanze/InstanceLockoutTracker/releases/latest"><img src="https://img.shields.io/github/v/release/nikpietanze/InstanceLockoutTracker?color=8fb8ff" alt="Latest release"></a>
  <a href="https://github.com/nikpietanze/InstanceLockoutTracker/actions/workflows/tests.yml"><img src="https://img.shields.io/github/actions/workflow/status/nikpietanze/InstanceLockoutTracker/tests.yml?label=tests" alt="Tests"></a>
  <a href="LICENSE"><img src="https://img.shields.io/github/license/nikpietanze/InstanceLockoutTracker?color=b48352" alt="MIT license"></a>
</p>

Forever lets you enter 5 dungeons an hour. The game doesn't tell you how many you've used, so Instance Lockout Tracker counts them.

- **Your hourly entries.** Each entry has its own timer, and the panel shows when the next one frees up. Going back into the same dungeon after a wipe doesn't count. Resetting it and going in again does.
- **Raid lockouts for every character.** Bosses killed and time until the reset for each raid you're saved to. The raids you're not saved to this week are listed too, and so are your alts' lockouts.
- **Four looks.** **Blizzard** (the default) uses Forever's own window, bars and fonts, so it looks like part of the game. Its portrait is yours: your faction's crest by default, or your class icon or your character's face. Its bars can use any statusbar texture from LibSharedMedia, including the ones your other addons and SharedMedia packs add. **Dial** is a modern dial with every character's raids in one grid. **Portals** has carved slate, with a portal for each entry that closes when you use it and reopens an hour later. **Sandglass** is obsidian and bronze, with an hourglass for each entry that drains over the hour.
- **A minimap button you can turn off.** It shows how many entries you have left, and hovering over it gives you the summary. The panel also opens from `/lockout` and the addons menu by the minimap.
- **Works solo.** Nothing depends on being in a group.
- **Reset instances** from the panel when you're solo or the party leader.
- **Quiet by default.** It prints one line when you use your last entry (you can turn that off). A line when a slot frees up is available but off by default.
- **Light.** Nothing runs while you play except a few event handlers. The panel's clocks tick only while it's open, and the portal refill is drawn by the client's own cooldown animation.

No run history, no gold or XP tracking, no group sync and no chat spam. If you want those, Nova Instance Tracker does them well.

## How counting works

There's no API for the hourly cap, so Instance Lockout Tracker keeps its own log:

1. Zoning into a dungeon you haven't been in, or one you reset since, counts as an entry. Each entry frees up an hour after you entered.
2. Zoning back into the same copy doesn't count, whether that's after a wipe, a run to a vendor or a `/reload`. A copy counts as the same until you reset it or it's been empty for an hour.
3. When Instance Lockout Tracker can read a creature's ID in the dungeon, it learns exactly which copy you're in. That fixes the count both ways: when someone else reset it while you were out, and when a reset didn't go through.
4. When the game turns you away with "You have entered too many instances recently", Instance Lockout Tracker sets you at the cap, whatever it had counted.

Blizzard hasn't said whether the cap counts per account or per character, so Instance Lockout Tracker counts per account by default. You can switch in the options. Raids don't count toward the hourly cap.

## Commands

| Command | What it does |
|---|---|
| `/lockout` | Open or close the panel |
| `/lockout reset` | Reset your instances (solo or party leader, outside) |
| `/lockout theme [blizzard \| dial \| portals \| sandglass]` | Switch the look, or cycle through them |
| `/lockout minimap` | Show or hide the minimap button |
| `/lockout clear` | Forget this hour's entries, if the count is wrong |
| `/lockout options` | Open the options |
| `/lockout status` | Print what Instance Lockout Tracker knows, for bug reports |
| `/lockout debug` | Echo the game's instance messages in chat |

`/ilt` works as well as `/lockout`. Left-click the minimap button to open the panel and right-click it for options. The addons menu by the minimap does the same.

## Settings

Everything else is under **Esc → Options → AddOns → Instance Lockout Tracker** (or `/lockout options`):

| Section | Settings |
|---|---|
| Look | Theme, portrait and bar texture (Blizzard), minimap button, summary tooltip, scale, lock the panel, reset position and size |
| Text | Sizes in points for the title, headings, main text and details. Each shows the theme's own size until you set it; a size you set stays in every theme until you press Defaults. |
| Hourly cap | Instances per hour (default 5), count per account or per character, warn on your last instance, tell me when a slot frees up |
| Raids | Show other characters, forget other characters |

Drag the panel to move it, and drag its bottom-right corner to resize it: wider rows get longer bars and more room for names, and extra height goes under the list. It can't shrink smaller than its contents. It remembers the position and size, and keeps that size when you switch theme. To make everything bigger, text included, use Scale in the options.

Your entries and every character's lockouts are saved per account in `InstanceLockoutTrackerDB`.

## Install

Download the latest release and extract it into your AddOns folder:

```
World of Warcraft/_forever_/Interface/AddOns/InstanceLockoutTracker/InstanceLockoutTracker.toc
```

You can also clone this repo into that folder as `InstanceLockoutTracker`. Target client: WoW Forever, Interface `16001`.

## Tests

The counting logic, saved lockouts and slash commands run against a fake client:

```
lua5.1 tests/test_logic.lua .
lua5.1 tests/test_ui.lua .
```

`test_ui.lua` draws the panel in all four themes, plus the minimap button, tooltip and options, against stand-in frames. It catches typos and nil calls, not layout. [docs/TESTING.md](docs/TESTING.md) is the in-game checklist to run before a release. The textures in `Media/` are drawn by `tools/make_media.py`.

## License

MIT. See [LICENSE](LICENSE). The libraries in `Libs/` (LibStub, CallbackHandler-1.0, LibDataBroker-1.1, LibDBIcon-1.0 and LibSharedMedia-3.0) keep their own licenses.
