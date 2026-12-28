# Generations

A 999,999-generation JRPG/CRPG hybrid where you play an entire family saga across millions of years of fantasy history. Every choice, trait, and failure ripples through your bloodline forever.

## Vision

Play one heir's full life, then continue as their child while your old character becomes an NPC parent. Traits, debts, heirlooms, reputation, and curses pass down and mutate. The world remembers what your ancestors did—factions reward or hunt you based on family history, NPCs judge you by your grandparents' choices, and geography itself changes as civilizations rise and fall.

## Features

- **999,999 Generations:** the world turns through Ages of 1,100 generations, each stronger than the last; legends rise again with every Age, and the saga ends with the heir of generation 999,999
- **Trait Inheritance:** Bloodline powers mutate, dormant traits resurface, conflicts create friction
- **Fate & Failure:** Random failures shape heirs into Restorers, Rebels, Redeemers, or Successors
- **Legacy Echoes:** Every ancestral act becomes a story that affects descendants
- **Multiple Worlds:** Nine realms with time dilation, teleportation networks, and persistent estates
- **Layered Combat:** Final Fantasy side-view with class mechanics, skill trees, and ancestral arts
- **Spells and Areas:** foes stand in front and back rows; bursts, cones, lines and field-wide spells strike every foe they reach, casters learn a spellbook as they level, and burns, poisons, stuns, wards and haste tick turn by turn
- **Feats:** martial techniques bought with feat points earned at level milestones and readied in a few slots, changed only in a town or right after a rest: cleaves, charges, stuns and rallies that cost no MP but wait out a cooldown, and tricks of the ground such as a rockslide in the mountains or caltrops that keep biting
- **First-heir tips:** a short tip above the actions names what to do next (hunt, train, rest when hurt, found a family, retire) and marks its button; a tip on the succession screen follows. Skip them any time, or turn them on and off under Menu
- **Auto-battle:** a switch beside Hunt (and in every battle) that lets hunts fight themselves turn by turn with the autopilot's choices, one hunt after another, until the player presses Stop, takes over, or the heir's health runs low
- **An open world:** walk, ride, sail or fly over a world far wider than one life can cross, in 2.5D or from above; walled towns with people who work, sleep, talk and ask for help; dungeons, mines, weather, seasons and night
- **Dig & build:** raise a homestead with rooms of use, farm and breed creatures, rebuild ruins into towns, and rule a kingdom with its own market, watch and allies
- **Data-Driven:** All content (traits, classes, jobs, creatures) in JSON; logic independent of rendering

## Getting Started

### Prerequisites

- Godot 4.x (free, open-source)
- GDScript (Python-like scripting language)

### Project Structure

```
/docs/GDD.md             Full game design
/docs/ROADMAP.md         What is done and what is next
/docs/MOBILE.md          Touch, text size and Android/iOS export
/docs/STORE.md           Store page text, made from data/ui/product.json
/docs/PLAYTEST.md        The 15-minute playtest checklist and the smoke play
/docs/TRAILER.md         Trailer storyboard
/CLAUDE.md               Project guidance & architecture
/data/                   JSON content: classes, combat, game balance, ui, ...
/core/game/              Game logic (no rendering)
/ui/play/                Screens for the playable game
/tests/                  Headless test suites (see TESTING.md)
```

The game's code is `core/game/` (the rules) and `ui/play/` (the screens). See CLAUDE.md.

## Play it

1. Open the project in Godot 4.x once (so it registers the script classes), then press **F5**.
   Or from a terminal: `godot --path .`
2. Found a dynasty (class, people, bloodline and an optional seed). The game opens in the open world; the menu (Escape) leads to the family's panels and to the text game, where an heir lives a year or two at a time.
3. When an heir dies, choose which child carries the legacy. Traits pass on, go dormant, mutate and conflict; failures at Fate milestones shape the next heir.

Code: `core/game/` (logic, no rendering), `ui/play/` (screens), data in `data/classes`, `data/creatures`, `data/game`, `data/traits`, `data/spells`, `data/feats` and `data/combat` (statuses, elements, formations and packs).

Tests (headless): each `tests/test_game_*.gd`, e.g. `godot --headless --path . -s res://tests/test_game_generations.gd`, which also plays a house through to the end of generation 999,999. See TESTING.md for how to run them all and what each covers.

### Windows build

`export_presets.cfg` has a **Windows Desktop** preset (x86_64, PCK embedded, no code signing)
that writes a single self-contained `build/windows/GenerationalLegacy.exe`. With Godot 4.7.2 and
its export templates installed (**Editor > Manage Export Templates**, or unpack
`Godot_v4.7.2-stable_export_templates.tpz` into `%APPDATA%\Godot\export_templates\4.7.2.stable\`):

```powershell
New-Item -ItemType Directory -Force build\windows   # Godot will not create the folder itself
godot --headless --path . --import                   # first time only, registers script classes
godot --headless --path . --export-release "Windows Desktop"
```

Use `--export-debug` instead for a debug build; it also emits a `*.console.exe` wrapper that keeps
a terminal open for `print()` output. `build/` is git-ignored.

To get the Android APK and this exe without building anything yourself, publish a release on GitHub and
the files are attached to it. See [docs/RELEASING.md](docs/RELEASING.md).

## Development Roadmap

What is built and what is left is in `docs/ROADMAP.md`. Nobody has yet recorded a test on a real phone.

## Design Principles

1. **Logic First:** Battle, traits, reputation, and simulation run independently of rendering
2. **Data Driven:** No hardcoding; all content in JSON
3. **Deterministic:** Seeded RNG for reproducible generations
4. **Modular:** Each system is testable in isolation
5. **Persistence:** The world never forgets

## Documentation

Read `docs/GDD.md` for the complete design. It covers:
- Trait system with mutations and conflicts
- Fate and failure mechanics
- Generations and Ages (the playable game runs 999,999 generations, in Ages of 1,100)
- Combat with layered mechanics
- Nine worlds with time dilation
- High-magic setting with 9 peoples and 12 schools

## Contributing

This is a solo project. Work through one item of the roadmap at a time, with its tests; `CLAUDE.md` has the rules of the code.

## License

Copyright (c) 2026 DMG Workshop. **All rights reserved**: the code and content may not be reused without permission (`LICENSE`). What it is made with has its own: the Godot Engine (MIT) and the Silkscreen font (SIL Open Font License 1.1, `assets/fonts/`). The game shows both, and every part of the engine, under **About > Licences**.

---

**Status:** In development, playable | **Started:** Oct 2026
