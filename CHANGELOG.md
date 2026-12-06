# Changelog

## 1.0.1

- The command is now `/ilt`, after the addon's name. `/lockout` still works.

## 1.0.0

First release.

- The panel shows how many dungeons you can still enter this hour, a timer for each entry you've used, and when the next one frees up.
- Going back into the same dungeon doesn't count. Resetting it does. Creature IDs inside the dungeon confirm which copy you're in, and the game's "too many instances" message sets you at the cap.
- Counts per account (default) or per character. The cap is a setting (default 5).
- Raid lockouts for every character you log in on, with bosses killed and time until reset, plus raids you're not saved to this week.
- Four themes: Blizzard (default), Dial, Portals and Sandglass.
- The Blizzard theme's portrait and minimap button show your faction's crest, your class or your character.
- Bar texture option for the Blizzard theme: Forever's own, or any LibSharedMedia statusbar texture.
- A minimap button showing entries left, which you can turn off, plus a summary tooltip, an addon compartment entry and a data broker feed.
- `/lockout` (or `/ilt`) with `reset`, `theme`, `minimap`, `clear`, `options`, `status` and `debug`.
- A Reset instances button in the panel when you're solo or the party leader.
- Drag the panel's bottom-right corner to resize it; the content reflows to the new width. Scale and a lock are in the options.
- Opening the options from the minimap button or the panel keeps the panel open, beside the Settings window, so you can watch each change.
- Text sizes in points, set separately for the title, headings, main text and details. Each starts at the theme's own size. Big text reflows rather than overlapping: the footer button takes its own line, the Dial readout puts values under their keys, long summaries break onto two lines, and the Blizzard window opens wider.
- Optional chat lines when you use your last entry (on by default) and when a slot frees up (off by default).
