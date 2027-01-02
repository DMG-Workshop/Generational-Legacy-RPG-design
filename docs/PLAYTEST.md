# Playtest checklist

Play each build for fifteen minutes before it goes out, with fresh eyes, and write down anything that made you stop, squint or ask "what does that do?". Clunky bits show up here before they show up in a review. The weekly build (`.github/workflows/weekly.yml`, Mondays, or "Run workflow" by hand) leaves a Windows exe as the artifact `weekly-windows-build`, after the smoke play and every suite passed. A release build comes from `release.yml` as before.

## Before you play (1 minute)

- Delete or back up your own save, or pick an empty slot. Start with the tutorial tips on.
- Note the build (the About panel shows the name and version) and the device.

## The 15 minutes

| Minutes | Do | Look for |
|---|---|---|
| 0-1 | Start the game. It opens on the title: with a saved game, a card of it with Continue; without one, New game first. Open Options and About. | The card tells your house, heir, year and when you last played; the name and tagline are right; the splash is not stuck; text is readable at the size you use. |
| 1-3 | New game: found a dynasty: pick a class and race, name the hero. | Every choice explains itself; Back works; nothing is cut off on a phone. |
| 3-6 | Follow the first-heir tips: hunt, train, rest when hurt. Fight a battle by hand, then try auto-battle. | The next step is clear; buttons answer at once; numbers float where you look; the log reads well. |
| 6-8 | Open the shop, the map, the pack and the chronicle. Buy or equip something. | You always know how to get back; a disabled button says why; prices and gold agree. |
| 8-11 | Walk the open world: move, zoom, talk to someone, forage or dig, open the pause menu and save. | Controls feel right (keys, mouse, touch); nothing sticks on walls; the pause menu is complete. |
| 11-14 | Grow old: retire the heir, read the death panel, choose the next heir. | The death is told clearly; what passes to the child is obvious; the family tree updates. |
| 14-15 | Quit and start again. Press Enter (or tap Continue). Back on the title, delete the game, then Undo. | The same house, place and gold come back; Delete asks first and names the house; Undo brings it back. |

## Also check on every build

- One fight at the largest text size, and one with reduced motion and the colour-blind palette on.
- Rotate or resize the window once: no screen should break.
- Android: the app starts, the back gesture does what the on-screen Back does, and a phone call or switching apps does not lose the house.
- Anything in the log: after the session, open `user://logs/godot.log` and look for `ERROR` or `SCRIPT ERROR`.

## Write it down

For each problem: what you did, what you expected, what happened, the build, and the seed if it showed one. Use the game's Report a problem (Menu) for a crash; it attaches the save. Rank the list: **blocks play**, **confusing**, **ugly or clunky**.

## The smoke play (what the machine checks)

`tools/smoke_play.gd` plays a seeded life through the real screens, headless: title, founding, life, hunts on the battle screen, the shop, chronicle, house, map, skill trees, trials, looks, workshop, tavern, board and heirlooms panels, the menu, the open world, the death panel and succession, for three generations, then saves and loads the house. It exits 1 when a screen is not reached, a generation is not played or the save does not load back. Godot exits 0 after a script error, so also look for `SCRIPT ERROR` in its output (the weekly workflow does).

```
godot --headless --path . -s res://tools/smoke_play.gd -- seed=7 gens=3 class=warrior race=human
```

It does not replace the checklist: it cannot tell whether a screen is pleasant, only that it builds.
