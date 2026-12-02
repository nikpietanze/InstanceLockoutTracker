# In-game test checklist

Run through this list before tagging a release. Note your client build from `/lockout status` and keep BugSack open.

The counting logic is covered by the fake-client tests in `tests/`. Everything about how things look, and the client's real messages and GUIDs, needs a real client. Nothing below has been verified in game yet.

## Things only the game can answer

These were unknown when Instance Lockout Tracker was written. Check them first, and fix the code or docs if the answer differs.

| Question | How to check | If it's different |
|---|---|---|
| Does the portal refill run the right way? | Use one entry in Portals. The ring around the closed portal should start nearly empty and fill clockwise over the hour. | Flip `s.cd:SetReverse(true)` in `Themes.lua`. |
| What does the reset message say? | `/lockout debug`, reset a dungeon from your portrait menu. | If nothing prints and entering again isn't counted, update `RESET_PATTERN` in `Entries.lua`. |
| What does the cap message say? | Enter dungeons until the game turns you away, with debug on. | Add the exact text to `TOO_MANY` in `Entries.lua`. |
| Do raids count toward the hourly cap? | Use 4 entries, zone into a raid, then try a fifth dungeon. | If the game turns you away, make `isDungeon()` in `Entries.lua` accept raids too. |
| Is the cap per account or per character? | Use 5 entries on one character, then try a dungeon on another. | Change the default `scope` in `Core.lua` and the README. |
| Are creature GUIDs readable in dungeons? | `/lockout status` inside a dungeon after targeting a mob: `copy` should be a hex value, not `nil`. | Copy detection quietly does nothing; counting falls back to "same map, no reset". |
| Do Forever's bronze atlases load outside the character screens? | Sandglass theme: corners should be Forever's bronze brackets, not plain L shapes. | Nothing to fix; the drawn fallback is intended. |
| Does the Blizzard theme's slot icon exist? | Blizzard theme: each slot shows the Classic Dungeonmaster achievement icon, not a question mark. | Change `ENTRY_ICON` in `Themes.lua`. |
| Do the Blizzard theme's slot borders line up? | Blizzard theme: the square frame sits evenly around each icon, like the character sheet's gear slots. | Adjust the `UI-Quickslot2` size and offset in `entrySlot`. |
| Is `ResetInstances()` usable from an addon? | Click Reset instances solo, outside: chat says "... has been reset." | Hide the button and point people at the portrait menu. |

## Load and panel

| Check | Expected result |
|---|---|
| Load | No Lua errors on login or `/reload`. Instance Lockout Tracker appears in the AddOns list with the portal icon. |
| Open | `/lockout` opens the Portals panel: five swirling portals, "All 5 portals open", a Raids section and a footer with the weekly reset. `/lockout` again or Esc closes it. |
| Move | Drag the panel anywhere; it stays put after `/reload`. |
| Empty | With no lockouts: "No raid lockouts this week." |
| Status | `/lockout status` prints the version, build, entries, where you are and the settings. |

## Counting

| Check | Expected result |
|---|---|
| Enter | Zone into a dungeon: one portal closes with a timer near 60:00, and the summary reads "4 portals open · the next opens in 59:5x". |
| Re-enter | Run out and back in (or die and release): still 4 open. |
| `/reload` inside | Still 4 open. |
| Reset | Leave, reset from your portrait (or the panel's button), go back in: 3 open. |
| Last entry | On the 5th entry, chat says "That was your last instance this hour...". With "Warn on your last instance" off, it doesn't. |
| Expiry | An hour after an entry, its portal reopens on its own, with the panel open or closed. The minimap count goes up. |
| Nudge | With "Tell me when a slot frees up" on and all 5 used, chat says so when one frees. |
| Raid | Zoning into a raid doesn't use an entry. |
| Cap message | If the game turns you away, the panel shows every portal closed. |

## Raids and alts

| Check | Expected result |
|---|---|
| Saved | After killing a raid boss, the panel shows the raid with bosses killed (skulls in Portals, diamonds in Sandglass) and time until it resets. |
| Not saved | A raid another character is saved to shows as "not saved" for this one. |
| Alts | Log in on a second character: the first one shows under Alts (Portals and Sandglass), Other characters (Blizzard) or as a row in the grid (Dial), in its class color. |
| Hide alts | Turning off "Show other characters" hides them. "Forget other characters" removes them. |

## Themes

| Check | Expected result |
|---|---|
| Switch | `/lockout theme` cycles Portals → Sandglass → Dial → Blizzard; the options dropdown does the same. An open panel reopens in the new look, in the same place. |
| Sandglass | Used entries are hourglasses with sand draining; the next to free glows gold; free ones are dim with "free". |
| Dial | A ring of ticks, one arc per entry, with lit ticks counting down; the centre shows the next free time. The grid lists characters and raids with dots. With more than four raids known, the rest wrap into a second block. |
| Blizzard | Looks like a stock Forever window: metal frame, portrait, title "Instance Lockouts", red close button. Entries show as icon slots with the game's cooldown sweep; "Dungeon entries 3 / 5" sits beside the portrait. Raids sit under Raid Information-style column headers, and Reset instances is a standard red button in the bottom bar. |
| Scale | Panel size 70% to 150% scales every theme. |
| Cap of 8 | Setting the cap to 8 fits 8 slots in every theme without overlap. |

## Minimap button and tooltip

| Check | Expected result |
|---|---|
| Button | The button shows the theme's icon and a count of entries left. The Portals icon spins slowly until you're at the cap, then stops and greys out with a red 0. |
| Drag | Drag it around the minimap; it stays there after `/reload`. |
| Hide | "Minimap button" off (or `/lockout minimap`) hides it; the addons menu entry still works. |
| Tooltip | Hovering shows instances this hour, next free (ticking) and your lockouts. "Summary tooltip" off hides it. |
| Clicks | Left-click toggles the panel, right-click opens options, on both the button and the addons menu entry. |
| Broker | With Titan Panel or ChocolateBar, a Instance Lockout Tracker feed shows "entries left/cap". |
