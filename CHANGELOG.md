# Changelog

## 1.0.0

First release.

- The panel shows how many dungeons you can still enter this hour, a timer for each entry you've used, and when the next one frees up.
- Going back into the same dungeon doesn't count. Resetting it does. Creature IDs inside the dungeon confirm which copy you're in, and the game's "too many instances" message sets you at the cap.
- Counts per account (default) or per character. The cap is a setting (default 5).
- Raid lockouts for every character you log in on, with bosses killed and time until reset, plus raids you're not saved to this week.
- Four themes: Portals (default), Instance Lockout Tracker, Dial and Blizzard.
- A minimap button showing entries left, which you can turn off, plus a summary tooltip, an addon compartment entry and a data broker feed.
- `/lockout` (or `/ilt`) with `reset`, `theme`, `minimap`, `clear`, `options`, `status` and `debug`.
- A Reset instances button in the panel when you're solo or the party leader.
- Optional chat lines when you use your last entry (on by default) and when a slot frees up (off by default).
