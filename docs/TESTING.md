# In-game test checklist

Run through this list before tagging a release. Note your client build from `/lockout status` and keep BugSack open.

The counting logic is covered by the fake-client tests in `tests/`. Everything about how things look, and the client's real messages and GUIDs, needs a real client. Nothing below has been verified in game yet.

## Things only the game can answer

These were unknown when Instance Lockout Tracker was written. Check them first, and fix the code or docs if the answer differs.

| Question | How to check | If it's different |
|---|---|---|
| Does the portal refill run the right way? | Use one entry in Portals. The ring around the closed portal should start nearly empty and fill clockwise over the hour. | Flip `s.cd:SetReverse(true)` in `Themes.lua`. |
| Is the Portals slate grained, not flat grey? | Open Portals. Look closely at the panel background: faint diagonal lines, leaning right, about 9px apart, like the mockup. There should be no seams or grid, and they should stay the same size when you resize the panel. | Raise the alpha in `grain:SetVertexColor` in `Themes.lua` (the mockup's is 0.018); redraw `Slate` in `tools/make_media.py`. |
| Does the Portals tablet lift off the world? | A soft shadow under the panel, deepest below it, faint at the sides, barely above it. No hard lines or blocks where it fades, even after dragging the panel bigger. The rim: a black outline, a slate band, a dark groove, and a faint light line along the top. | The shadow is `UI.Shadow(frame, 18, 0.55)` in `Portals.Skin` (drop, strength). The rim colours are `bevel` and `groove` in `P`. |
| What does the reset message say? | `/lockout debug`, reset a dungeon from your portrait menu. | If nothing prints and entering again isn't counted, update `RESET_PATTERN` in `Entries.lua`. |
| What does the cap message say? | Enter dungeons until the game turns you away, with debug on. | Add the exact text to `TOO_MANY` in `Entries.lua`. |
| Do raids count toward the hourly cap? | Use 4 entries, zone into a raid, then try a fifth dungeon. | If the game turns you away, make `isDungeon()` in `Entries.lua` accept raids too. |
| Is the cap per account or per character? | Use 5 entries on one character, then try a dungeon on another. | Change the default `scope` in `Core.lua` and the README. |
| Are creature GUIDs readable in dungeons? | `/lockout status` inside a dungeon after targeting a mob: `copy` should be a hex value, not `nil`. | Copy detection quietly does nothing; counting falls back to "same map, no reset". |
| Do Forever's bronze atlases load outside the character screens? | Sandglass theme: corners should be Forever's bronze brackets, not plain L shapes. | Nothing to fix; the drawn fallback is intended. |
| Does the Skills-tab header art stretch cleanly? | Blizzard theme: the "This Hour" and "Raids" headers look like the category headers on the character sheet's Skills tab, with no squashed ends. | Swap `HEADER_ATLAS` in `Themes.lua` for another header atlas, or give the texture a fixed width. |
| Are the faction crests in Forever's files? | Blizzard theme, default Portrait: an Alliance character shows the gold lion on blue, a Horde character the black emblem on red, filling the round portrait. | If you see a class icon instead, `GetFileIDFromPath` can't find `UI_AllianceIcon-round`/`UI_HordeIcon-round`; pick another crest in `CRESTS` in `Themes.lua`. |
| Do custom bar textures sit in Forever's track? | Blizzard theme, Bar texture "Solid", then "Blizzard Character Skills Bar". The fill keeps the bar's rounded ends and dark track, refilling bars are blue, ready ones green, capped ones red, and the fill grows left to right. | If the fill spills past the rounded ends, the mask isn't applying to a plain texture: clip it to `FillArea` instead. If it's upside down, flip the texcoords in `SetFillPercent` in `Themes.lua`. |
| Is `ResetInstances()` usable from an addon? | Click Reset instances solo, outside: chat says "... has been reset." | Hide the button and point people at the portrait menu. |

## Load and panel

| Check | Expected result |
|---|---|
| Load | No Lua errors on login or `/reload`. Instance Lockout Tracker appears in the AddOns list and the minimap addons menu with a gold pocket watch. |
| Open | `/lockout` opens the Blizzard panel: "Dungeon Entries 0 / 5", five green "Ready" rows under This Hour, a Raids section and the weekly reset in the bottom bar. `/lockout` again or Esc closes it. |
| Move | Drag the panel anywhere; it stays put after `/reload`. |
| Resize | The cursor turns into the resize arrows over the bottom-right grip. Drag it in every theme. The top-left corner stays put and the text stays the same size. Wider: Blizzard bars grow (up to about 260px) and names get the rest. Dial fits more raid columns, and Portals and Sandglass slots stay together in the middle. Taller: the space opens above the footer, which stays on the bottom edge. It stops at the screen edge and never gets shorter than the content. It's the same after `/reload`, and in every theme. Watch for: Blizzard bar end caps or the header bar looking stretched at full width. |
| Text sizes | Options > Text: Blizzard reads Title 12, Headings 12, Main text 12, Details 10 pt, and the row names match the game's own 12 pt text (the Skills tab's). Each slider changes only its own text. Switch theme with the options open: the sliders you haven't touched jump to that theme's sizes (Portals: 16/11/13/12); one you set stays in every theme, even if you set it to the theme's own number. Defaults hands it back to the themes. |
| Options beside the panel | Open the panel, then right-click the minimap button. Settings opens and the panel stays open, on top of Settings and to its right (or left, or against the left screen edge if neither side has room). Move a text slider: the panel changes as you drag. Close Settings: the panel goes back where it was. Drag the panel while Settings is open: it stays where you dropped it. The Open button in the options opens the panel without closing Settings. Check that the theme dropdown's menu still opens above the panel. |
| Size across themes | Drag the panel bigger, then switch through all four themes: each opens at your size (Blizzard never narrower than 330). /reload: same size. |
| Big text | Every slider at its top (20/18/18/16 pt), in every theme: nothing overlaps or runs off the panel. Dial: the readout's values sit under their keys and Reset all instances moves under the weekly reset. Portals and Sandglass: the summary under the slots breaks at its "·" onto two lines. Blizzard: the window opens wider (412 instead of 340) and dungeon names aren't cut short. Drag it to its narrowest: the footer says "Weekly 4d 6h" rather than cutting the time. Back at the defaults, every theme looks exactly as before. |
| Title in the title bar | Blizzard, Title at 20 pt and at 10 pt: the title stays centred in Forever's title bar, its letters inside the bar's art. At 12 pt it sits exactly where other Forever windows put theirs. |
| Lock | "Lock the panel" on: the grip disappears and the panel can't be dragged. "Reset position and size" puts it back in the middle, at its normal size and 100% scale. |
| Empty | With no lockouts: "No raid lockouts this week." |
| Status | `/lockout status` prints the version, build, entries, where you are and the settings. |

## Counting

| Check | Expected result |
|---|---|
| Enter | Zone into a dungeon: the first row shows its name with a blue bar and a timer near 60:00, and beside the portrait it reads "1 / 5" and "4 left · next in 59:5x". |
| Re-enter | Run out and back in (or die and release): still 1 / 5. |
| `/reload` inside | Still 1 / 5. |
| Reset | Leave, reset from your portrait menu or the panel's button (which asks "Are you sure?" like the portrait menu), go back in: 2 / 5. The panel's button is clickable whenever the portrait menu's "Reset all instances" is. |
| Last entry | On the 5th entry, chat says "That was your last instance this hour...". With "Warn on your last instance" off, it doesn't. |
| Expiry | An hour after an entry, its row goes back to a green "Ready" bar on its own, with the panel open or closed. The minimap count goes up. |
| Nudge | With "Tell me when a slot frees up" on and all 5 used, chat says so when one frees. |
| Raid | Zoning into a raid doesn't use an entry. |
| Cap message | If the game turns you away, the panel shows 5 / 5 with red bars. |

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
| Switch | `/lockout theme` cycles Blizzard → Dial → Portals → Sandglass; the options dropdown does the same. An open panel reopens in the new look, in the same place. |
| Sandglass | Used entries are hourglasses with sand draining; the next to free glows gold; free ones are dim with "free". |
| Dial | A ring of ticks, one arc per entry, with lit ticks counting down; the centre shows the next free time. The grid lists characters and raids with dots. With more than four raids known, the rest wrap into a second block. |
| Bar texture | Options → Bar texture: each choice shows a strip of itself, with Forever's own first. Pick one and the open panel's bars change at once. With a SharedMedia pack installed, its textures are listed, and a long list scrolls. Disable the pack: the panel goes back to Forever's bars and the option says "(not loaded)". Greyed out for the other themes. |
| Portrait | Blizzard theme. Portrait set to Faction crest: your faction's crest, on both the panel and the minimap button. Class: your class icon, the same as the spellbook's. Character: your face, the same as the character sheet's; the minimap button keeps the class icon. Switch characters between factions: each shows its own. In the options, Portrait sits indented under Theme and greys out for the other themes. |
| Blizzard | Looks like a stock Forever window: metal frame, your portrait, title "Instance Lockouts", red close button. "Dungeon Entries 3 / 5" sits beside the portrait. Under "This Hour", each entry is a row like the Skills tab: the dungeon's name, then a blue bar that refills over the hour with the time left in it. Bars turn red at the cap, and open slots are full green "Ready" bars. Raids show bosses defeated in the same bars. Reset instances is a standard red button in the bottom bar, greyed out (with a tooltip) when you can't reset. |
| Scale | Scale 70% to 150% scales every theme, text and all, without changing the shape you dragged it to. The panel's top-left corner doesn't move. |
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
