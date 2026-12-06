Forever lets you enter 5 dungeons an hour, but the game doesn't show how many you've used. Instance Lockout Tracker counts them, shows when the next one frees up, and keeps every character's raid lockouts in one small panel. Open it with `/lockout` or the minimap button.

## Features

- **Your hourly entries.** One timer for each entry you've used, and when the next one frees up. Going back into the same dungeon doesn't count. Resetting it does.
- **Raid lockouts for all your characters.** Bosses killed and time until reset, plus raids you're not saved to this week.
- **Four looks.** **Blizzard** (default) uses Forever's own window style, as if it came with the game, with your faction's crest, class or face as its portrait, and any SharedMedia bar texture you like. **Dial** is a modern dial with an alts-by-raids grid. **Portals** is carved slate with portals that close and reopen. **Sandglass** is obsidian and bronze with draining hourglasses.
- **Minimap button you can turn off.** It shows how many entries you have left, and you can hover over it for the summary. `/lockout` and the addons menu work too, and it shows up in Titan Panel, ChocolateBar or any other Data Broker display.
- **Works solo.** No group needed.
- **Resizable.** Drag the corner to size the panel how you like; the rows and bars reflow to fit. Scale is in the options, and so are text sizes, in points, for the title, headings, main text and details. Lock it once it's where you want it.
- **Reset instances** from the panel.
- **Light and quiet.** Nothing runs while you play. One optional chat line when you use your last entry.

## How it counts

There's no game API for the hourly cap, so Instance Lockout Tracker keeps its own log. It recognizes the copy of the dungeon you're in, so wipes and re-entries don't count twice. When the game says "You have entered too many instances recently", Instance Lockout Tracker trusts the game. It counts per account by default. You can switch to per character in the options.

## Commands

| Command | What it does |
|---|---|
| `/lockout` | Open or close the panel |
| `/lockout reset` | Reset your instances |
| `/lockout theme` | Switch the look |
| `/lockout minimap` | Show or hide the minimap button |
| `/lockout clear` | Forget this hour's entries |
| `/lockout options` | Settings |
| `/lockout status` | Info for bug reports |

## Bugs and ideas

[GitHub Issues](https://github.com/nikpietanze/InstanceLockoutTracker/issues). Include `/lockout status` and any Lua errors.
