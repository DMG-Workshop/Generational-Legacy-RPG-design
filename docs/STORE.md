# Generational Legacy: store page

<!-- Made by tools/store_page.gd from data/ui/product.json. Edit the data, not this file. -->

**Title:** Generational Legacy

**Tagline:** Live a life. Die. Your heir carries the house on.

**Short description** (74 characters, the stores allow 80): A family saga of a million generations: live one life, then play the heir.

**Category:** Role Playing. **Genres:** RPG, Dynasty, Roguelite, Pixel art.

**Content note:** Fantasy violence. No online features, purchases or ads.

## Full description

Play an entire family across millions of years. Each hero lives one life: train, hunt, trade, wed, and fall. Then you play the child, and your old hero becomes the parent in the family tree.

What you do passes down. Traits mutate, heirlooms are handed on, debts and curses follow the bloodline, and the world remembers what your grandparents did.

Fight side-view battles with a party of companions, learn class skills and feats, and take on the legends that rise again with every Age. Or turn auto-battle on and let the family fight on its own.

Walk the open world, dig, build a homestead, raise creatures and open gates to other realms. Choose Hard mode with permadeath or an iron-man save if you want the stakes to be real.

Your saves and settings stay on your device. Nothing is sent anywhere.

**Features**

- 999,999 generations, grouped into Ages with their own legends
- Inheritance of traits, heirlooms, titles and curses
- Side-view party battles with auto-battle and manual commands
- An open world to walk, dig and build in
- Three save slots with backups, text size and colour-blind options
- Plays on Windows, Linux, macOS and Android

**Keywords:** dynasty, legacy, family, generations, jrpg, pixel, roguelite, offline

## Screenshots

Draw the store's pictures with `tools/screenshots.gd` in `mode=store` (the command is at its top). The rows are in the order the store shows them; the preview is the stored 1280x720 test image, for a look without a display.

| # | Picture | Caption | Preview |
|---|---|---|---|
| 1 | `store_life.png` | Live a life: hunt, train, trade and build the house. | `tests/screenshots/life.png` |
| 2 | `store_battle.png` | Side-view battles with your party and companions. | `tests/screenshots/battle_town.png` |
| 3 | `store_battle_swamp.png` | Every region is its own fight, with weather and seasons. | `tests/screenshots/battle_swamp.png` |
| 4 | `store_map.png` | Travel a map of towns, wilds and dungeons. | `tests/screenshots/map.png` |
| 5 | `store_skill_tree.png` | Grow a skill tree that your heirs inherit. | `tests/screenshots/skill_tree.png` |
| 6 | `store_chronicle.png` | The chronicle keeps the family tree and every deed. | `tests/screenshots/chronicle.png` |
| 7 | `store_phone_life.png` | Made for the phone too, with big touch targets. | `tests/screenshots/phone_life.png` |
| 8 | `store_phone_battle.png` | Fights fit a phone held sideways. | `tests/screenshots/phone_battle.png` |

## Icon and splash

The icon is `icon.svg`; `assets/product/icon_*.png` are made from it (1024 and 512 for the stores, a 432 foreground, background and one-colour layer for Android's adaptive icon). The splash is `assets/product/splash.png` (1920x1080), shown while the engine starts. Both carry the name, so remake them with `tools/product_art.sh` after a rename.

## Renaming

1. Change `name`, `short_name`, `full_name` and the tagline in `data/ui/product.json`.
2. Set `config/name` in `project.godot` to the same `full_name` (the data check fails when they differ).
3. Set `package/name` (Android) and `application/product_name` (Windows) in `export_presets.cfg`.
4. Run `tools/product_art.sh` to remake the splash, then `godot --headless --path . -s res://tools/store_page.gd` to remake this page.
5. Release file names (`GenerationalLegacy-*`) and the package id are kept so that updates still install over older builds.
