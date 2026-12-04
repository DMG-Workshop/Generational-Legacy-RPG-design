## Loads and caches all JSON content for the playable slice. No game logic here.
class_name GameData
extends RefCounted

const TRAIT_FILES := [
	"res://data/traits/bloodline.json",
	"res://data/traits/blessings.json",
	"res://data/traits/curses.json",
	"res://data/traits/acquired.json",
	"res://data/traits/mutations.json",
	"res://data/traits/divine.json",
	"res://data/traits/racial.json",
]

static var _loaded := false
static var traits: Dictionary = {}
static var classes: Dictionary = {}
static var races: Dictionary = {}
static var world: Dictionary = {}
static var items: Dictionary = {}
static var quests: Array = []
static var events: Array = []
static var companions: Array = []
static var creatures: Array = []
static var balance: Dictionary = {}
static var names: Dictionary = {}
static var combat: Dictionary = {}   # spells, statuses, elements, formations (see GameCombat), rounds (see GameRound)
static var diseases: Dictionary = {}   # {settings, diseases}: read through GameDisease
static var plague: Dictionary = {}     # looting, toxins, vials: read through GamePlague
static var breeding: Dictionary = {}   # {settings, recipes}: how creatures are born and bred, read through GameBirth
static var ages: Dictionary = {}       # {settings, text}: read through GameAges
static var feats: Dictionary = {}      # {settings, kinds, weapon_kinds, statuses, feats}: read through GameFeats
static var skill_trees: Dictionary = {}   # {settings, trees}: read through GameSkillTree
static var keystones: Dictionary = {}     # {keystones}: read through GameSkillTree
static var mobile: Dictionary = {}        # {settings}: touch hints and UI scale, read through ui/play/ui_settings.gd
static var titles: Dictionary = {}        # {settings, titles}: earned names and honours, read through core/game/game_titles.gd
static var messages: Dictionary = {}      # {lines}: player-facing text by key, read through core/game/game_messages.gd
static var life: Dictionary = {}          # {lines}: the rest of the game's text by key (data/text/life.json), read through GameMessages.text
static var tutorial: Dictionary = {}      # {wounded_below, steps}: the first-heir tips, read through core/game/game_tutorial.gd


static func load_json(path: String) -> Variant:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		push_error("GameData: cannot open %s" % path)
		return null
	var parsed = JSON.parse_string(f.get_as_text())
	if parsed == null:
		push_error("GameData: invalid JSON in %s" % path)
	return GameMods.apply(path, parsed)   # the mods in play patch it (the game's own data, untouched, with none)


## A data file as parsed and patched by the mods in play, or null (quietly) when there is no such file: for the
## screens and systems that keep their own copy of one file. Every read of data/ goes through here or load_json,
## so a mod reaches every system.
static func read(path: String) -> Variant:
	if not FileAccess.file_exists(path):
		return GameMods.apply(path, null)
	return GameMods.apply(path, JSON.parse_string(FileAccess.get_file_as_string(path)))


static func load_all() -> void:
	if _loaded:
		return
	traits.clear()
	for path in TRAIT_FILES:
		var d = load_json(path)
		if d == null:
			continue
		for t in d["traits"]:
			traits[t["id"]] = t
	# Drop mutation/conflict targets that have no definition.
	for id in traits:
		var t: Dictionary = traits[id]
		t["mutations"] = (t.get("mutations", []) as Array).filter(func(m): return traits.has(m))
	classes.clear()
	for c in load_json("res://data/classes/classes.json")["classes"]:
		classes[c["id"]] = c
	races.clear()
	for r in load_json("res://data/races/races.json")["races"]:
		races[r["id"]] = r
	creatures = load_json("res://data/creatures/creatures.json")["creatures"]
	world = load_json("res://data/world/world.json")
	items.clear()
	for it in load_json("res://data/items/items.json")["items"]:
		items[it["id"]] = it
	quests = load_json("res://data/quests/quests.json")["quests"]
	events = load_json("res://data/events/events.json")["events"]
	companions = load_json("res://data/companions/companions.json")["companions"]
	balance = load_json("res://data/game/balance.json")
	names = load_json("res://data/game/names.json")
	combat = {"spells": load_json("res://data/spells/spells.json"), "statuses": load_json("res://data/combat/statuses.json"), "elements": load_json("res://data/combat/elements.json"), "formations": load_json("res://data/combat/formations.json"),
		"rounds": load_json("res://data/combat/rounds.json")}
	diseases = load_json("res://data/diseases/diseases.json")
	plague = load_json("res://data/diseases/plague.json")
	breeding = load_json("res://data/creatures/breeding.json")
	ages = load_json("res://data/ages/ages.json")
	feats = load_json("res://data/feats/feats.json")
	skill_trees = load_json("res://data/skill_trees/settings.json")
	skill_trees["trees"] = skill_trees["trees"].map(func(t): return load_json("res://data/skill_trees/%s.json" % t))
	keystones = load_json("res://data/keystones/keystones.json")
	mobile = load_json("res://data/ui/mobile.json")
	tutorial = load_json("res://data/ui/tutorial.json")
	messages = load_json("res://data/text/battle.json")
	life = load_json("res://data/text/life.json")
	titles = load_json("res://data/titles/titles.json")
	_loaded = true


static func bal(key: String) -> Variant:
	load_all()
	return balance[key]


static func trait_def(id: String) -> Dictionary:
	load_all()
	return traits.get(id, {"id": id, "name": id.capitalize(), "description": "", "effects": [], "mutations": [], "conflicts": [], "inherit_chance": 0.3, "dormant_chance": 0.0, "fate_modifier": 0.0, "category": "unknown"})


static func trait_name(id: String) -> String:
	return trait_def(id).get("name", id)


## Traits that may be gifted to spouses / appear spontaneously.
static func traits_in(categories: Array) -> Array:
	load_all()
	var out: Array = []
	for id in traits:
		if traits[id].get("category", "") in categories:
			out.append(id)
	out.sort()
	return out


## Classes / races a founder can pick (hybrids only arise from mixed parents).
static func starting_ids(table: Dictionary) -> Array:
	load_all()
	var out: Array = []
	for id in table:
		if table[id].get("starting", true):
			out.append(id)
	out.sort()
	return out


## The hybrid born from two parents of different kinds, or "" if none is defined.
static func hybrid_of(table: Dictionary, a: String, b: String) -> String:
	if a == b:
		return ""
	for id in table:
		var parents: Array = table[id].get("parents", [])
		if parents.size() == 2 and a in parents and b in parents:
			return id
	return ""


## Monsters spawn at the hunter's level: their stats and XP grow with it.
static func enemy_level_scale(level: int) -> float:
	return 1.0 + float(bal("enemy_growth_per_level")) * float(level - 1)


static func xp_level_scale(level: int) -> float:
	return 1.0 + float(bal("xp_growth_per_level")) * float(level - 1)


static func enemy_scale(gen: int) -> float:
	return 1.0 + float(bal("enemy_scale_per_gen")) * float(gen - 1)


static func heir_scale(gen: int) -> float:
	return 1.0 + float(bal("heir_scale_per_gen")) * float(gen - 1)
