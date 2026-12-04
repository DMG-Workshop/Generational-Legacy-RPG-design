# Making a mod

A mod changes the game's data: it adds feats, spells, creatures, items and events, or changes the numbers that are already there. Mods are data only. The game never loads code from a mod, and its importer leaves out anything that is not data or text.

The example mod in `examples/mods/moonlit_steel` adds a warrior feat with its own animation, makes Cleave wait a turn longer, and gives wolves more health. Copy it to start your own.

## What a mod is

A mod is a folder with a `mod.json` and a `data` folder:

```
moonlit_steel/
  mod.json
  data/
    feats/feats.json
    art/moves.json
    creatures/creatures.json
```

`mod.json`:

```json
{
  "id": "moonlit_steel",
  "name": "Moonlit Steel",
  "version": "1.0.0",
  "author": "Your name",
  "description": "What it does, in a sentence or two.",
  "requires": []
}
```

- `id`: lower-case letters, digits and `_`. It names the mod's folder when the mod is imported, and saves and replays record it.
- `requires`: the ids of mods that must be on for this one to play. Those mods are applied first.

## How a file patches the game's

Each JSON file under the mod's `data` folder patches the game's file at the same path under the game's `data` folder. You write only what changes:

- **Tables merge key by key.** `{"settings": {"yearly": 0.03}}` changes one setting and keeps the others.
- **`null` removes a key.** `{"settings": {"old_rule": null}}`.
- **Lists of entries with an `id` merge by id.**
  - An entry with an id the game knows changes only the fields you give: `{"creatures": [{"id": "wolf", "hp": 60}]}`.
  - An entry with a new id is added.
  - `{"id": "wolf", "$remove": true}` takes one out.
- **Any other list is replaced whole.**
- **`"$replace": true` at the top of a file replaces the game's file outright.**
- **A file the game does not have** becomes the whole of it. Only files the game reads matter.

Where two mods change the same thing, the one later in the order on the Mods screen wins.

## The checks

Every set of mods is checked before it is played: each system runs its own checks on the patched data, the same ones the game's own data must pass. On top of that, a **new** entry in a list or table must have every field that all the game's own entries of that kind have, each of the same kind (a number, text, true or false, a list or a table). An existing value you change must stay the same kind.

So a mod that adds a creature is told everything a creature needs. That includes its stats, how it is born, its drops, where it spawns, how it behaves and how it attacks on screen. A mod that adds a feat is told it needs an animation in `data/art/moves.json`.

Check a mod before sharing it:

```
godot --headless --path . -s res://tools/mod_check.gd -- path/to/your_mod
```

It applies only the mods you name, in that order, prints every problem, and exits 1 if there are any. Name several mods to check them together.

In the game, a set of mods is checked when it changes, at the next start. A set that fails is turned off, the game starts again without it, and the Mods screen lists the problems. A set that passed is not checked again until a mod is changed, added or removed.

## Installing and turning on

- **On a computer:** the Mods screen (title menu) has **Open the mods folder**. Put the mod's folder in it.
- **Anywhere:** **Import a mod (.zip)** unpacks a mod's zip. The zip holds one mod, its `mod.json` at the top or in one folder. Only `.json`, `.txt` and `.md` files are unpacked, and a path that would leave the mod's folder refuses the whole zip.

Turn a mod on with **Turn on** and set the order with **Earlier** and **Later**. Changes apply when the game starts again: **Restart now** on a computer, or close and reopen the game on a phone.

## Saves, replays and challenges

- **Saves:** a house saved with mods records them. Loading it with different mods writes a line in the journal saying so.
- **Replays:** a replay records its mods and plays only with the same ones. It says what differs.
- **Unmodded play:** with no mods on, the game reads exactly its own data and its saves are exactly as before.

## Limits

- No code, and no new pictures or sounds yet. A creature or item draws from the game's own art data, which a mod can patch like any other data.
- A mod can only change what the game reads from data. Rules written in code stay as they are.
