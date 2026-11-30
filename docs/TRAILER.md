# Trailer storyboard

A trailer cannot be filmed from the build server, so this is the shot list to record from a real build (1080p, reduced motion off, music on). Length: 60 seconds. Captions are the on-screen text; the name and tagline come from `data/ui/product.json`, so a rename changes only the first and last card. Each shot names how to get it: the store pictures come from `tools/screenshots.gd mode=store`; moving shots are screen recordings of play.

| # | Time | Shot | How to get it | Caption |
|---|---|---|---|---|
| 1 | 0-4 s | The splash on black, the family-tree mark fades in. | `assets/product/splash.png`. | (the name) |
| 2 | 4-9 s | The hero as a child in the house, then a hunt. Quick cuts of a sword swing and a hit number. | Life screen, then a hunt on the battle screen. | "Live one life." |
| 3 | 9-15 s | A battle in the swamp with the party: a skill, a crit, the foe falling. | Battle at Mirefen (`store_battle_swamp`), recorded. | "Fight with your companions." |
| 4 | 15-21 s | The heir grows old; the death panel opens; the child steps up. | Retire, the death panel, the succession screen. | "Then play the heir." |
| 5 | 21-28 s | The family tree growing generation by generation, titles lighting up. | Chronicle, Family Tree tab, after `gens=` of play (see `tools/screenshots.gd`). | "Every deed is passed down." |
| 6 | 28-36 s | The open world at dawn: walking, a town, a gate, rain beginning. | Open world at Hearthmere, time speeded. | "A world that remembers." |
| 7 | 36-43 s | Digging down, building a house, raising creatures. | Sandbox Dig and Build; the ranch tab. | "Dig. Build. Raise a homestead." |
| 8 | 43-49 s | Skill tree and gear: a legendary item drops with a beam. | `store_skill_tree`, then a loot drop. | "Grow the bloodline." |
| 9 | 49-54 s | The phone layout: a fight and the life screen on a phone held sideways. | `store_phone_battle`, `store_phone_life`. | "On computer and phone." |
| 10 | 54-60 s | Title card: the name, the tagline, platforms and "Wishlist now". | The splash art with the tagline. | (name, tagline) |

Audio: the town theme under shots 2 to 6, the fight theme at the cut to shot 3, the death sting at shot 4, a held chord for the end card. Keep every shot under seven seconds. No text is spoken.

Before recording: use a fixed seed (77 is what the store pictures use), turn the tutorial tips off, and check the HUD has no debug text.
