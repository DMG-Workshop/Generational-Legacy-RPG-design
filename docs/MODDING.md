# Making a mod

A mod changes the game's data: it adds feats, spells, creatures, items and events, or changes the numbers that are already there. Mods are data only. The game never loads code from a mod, and its importer leaves out anything that is not data or text.

The example mod in `examples/mods/moonlit_steel` adds a warrior feat with its own animation, makes Cleave wait a turn longer, gives wolves more health and adds two rules (see Rules). Copy it to start your own.

## What a mod is

A mod is a folder with a `mod.json` and a `data` folder:

```
moonlit_steel/
  mod.json
  data/
    feats/feats.json
    art/moves.json
    creatures/creatures.json
    rules/rules.json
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

## Rules

A mod can also add simple **rules**, still as data: "each year, a heir with over 500 gold has a 10% chance to be asked for a tithe". The game reads them with its own small reader; nothing in a rule is ever run as code, so rules are as safe on a phone as any other data.

The game's `data/rules/rules.json` has no rules. A mod adds them by id, like any list kept by id:

```json
{
  "rules": [
    {"id": "moonlit_tithe", "when": "year", "if": "gold > 500", "chance": 0.1,
     "then": [{"gold": -50}],
     "text": "The moon-priests of {place} ask {heir} for a tithe of 50 gold, and it is paid."},
    {"id": "moonlit_third_blood", "when": "succession", "if": "generation >= 3", "once": true,
     "then": [{"flag": "moonlit_third_blood"}],
     "text": "Under a full moon the house of {house} counts three generations of steel."}
  ]
}
```

A rule has:

- `id`: lower-case letters, digits and `_`, unique.
- `when`: the trigger, one of
  - `year`: once for every whole year that passes (however it passes: actions, rest, the world clock).
  - `battle_won`, `battle_lost`: at the end of a fight the heir won or lost and lived through.
  - `succession`: when a new heir takes the name.
  - `arrive`: when the heir reaches a place (a journey in the text game, or walking into a town in the open world).
- `if` (optional): a condition that must hold. Leave it out to always fire.
- `chance` (optional, 0 to 1, default 1): the chance it fires when the condition holds. The dice are keyed on the house's seed, the rule and the moment, so a house plays the same every time, and the game's own dice are never touched.
- `then`: a list of one to eight effects, each a table of one key.
- `once` (optional): `true` fires the rule once in the whole house's story (remembered in the save).
- `text`: the line told in the journal when it fires. It may use `{heir}`, `{house}`, `{place}`, `{gen}` and `{year}`.

### Conditions

Numbers, `'text'` or `"text"`, `true`, `false`, comparisons (`==`, `!=`, `<`, `<=`, `>`, `>=`), `+ - * /`, `and`, `or`, `not` and brackets. Each side of a comparison must be of the same kind; `and`, `or` and `not` take true or false.

Values: `gold`, `level`, `age`, `generation`, `year`, `battles_won`, `hunts`, `roster` (creatures kept), `party` (companions), `potions`, `hp_share` (0 to 1), `place` (its id), `weather` (its id), `class`, `race`.

Functions: `has_flag('x')`, `has_item('id')` (carried or worn), `visited('place')`, `house('hall' | 'yard' | 'ranch' | 'smithy')` (the level of that part of the family house), `min(a, b)`, `max(a, b)`.

Example: `level >= 10 and (place == 'kingshold' or has_flag('met_the_queen')) and gold > 100 * generation`.

### Effects

- `{"gold": n}`: give (or take, with a negative number) whole gold; never below 0.
- `{"xp": n}`: give experience (above 0).
- `{"heal": share}`: mend that share (above 0, at most 1) of the heir's health.
- `{"flag": "name"}`: set a story flag (quests and events that ask for it see it).
- `{"event": "id"}`: begin an event of `data/events/events.json` (not a raid), only if no event is already waiting.
- `{"item": "id"}`: give an item of `data/items/items.json`.
- `{"say": "line"}`: tell one more line in the journal.

### What is checked

Every rule is checked with the rest of the data: an unknown trigger, a condition that does not read (an unknown value or function, the wrong kind on one side, a character it does not know), an unknown effect, an effect given the wrong kind of value, an unknown event or item, a chance outside 0 to 1, a missing text or an unknown placeholder. A mod with a bad rule is turned off at start-up with the reasons, and `tools/mod_check.gd` names them.

### Limits of rules

- No code and no loops: a condition can only read the values and functions above. It cannot reach files, the system or any other part of the game.
- At most 64 rules, eight effects a rule, and 300 characters a condition.
- Rules do not count or store numbers of their own: use a story flag (`flag` and `has_flag`) or `once`.
- The effects are the list above; anything else (statuses, companions, creatures, the house) is not reachable yet.

## Limits

- No code, and no new pictures or sounds yet. A creature or item draws from the game's own art data, which a mod can patch like any other data.
- A mod can only change what the game reads from data, and add the simple rules above. Rules written in code stay as they are.
