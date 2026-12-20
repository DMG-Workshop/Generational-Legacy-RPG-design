## Kept creatures that fight beside the party (roadmap items 55 and 56: "young going out with the party", "party beasts";
## data/creatures/allies.json). The player sends a grown creature of the ranch along (`follows` on its roster entry, saved only
## when true); every fight the party fights (`GameDynasty._begin_battle`: hunts, the open world's contact, landmarks and
## dungeons, legends, events) then has it as one more ally after the companions. It is a fighting body like a hireling's
## (`unit`): an untrained heir's stats at the heir's level, times `power` and its stage's share, shaped by the creature's own
## data against `reference`, carrying meta `creature` (its roster id) and `species`. It is never commanded: at its turn
## `choose` picks its blow by the style its behaviour tags give it (`style_of`), and GameRound keeps it on Auto. One that falls
## is not killed: `after_battle` marks it hurt (`rest_until`, a world year, saved only once set) and it sits out every fight until
## that year. Nothing here draws a die: in a fight its blows and the blows it takes use the fight's own dice, as a companion's do.
## With no creature following (every house until the player sends one, and every autopilot) nothing joins, so every fight,
## the golden digests and the autopilot's results are exactly as before.
class_name GameCreatureAllies
extends RefCounted

const PATH := "res://data/creatures/allies.json"
const TARGETS := ["focus", "weakest", "strongest", "threat"]
const SHAPE := {"str": "atk", "vit": "defense", "agi": "agi", "hp": "hp"}
## The keys of `text` and the blanks each must fill (validate checks them).
const TEXT := {
	"going": ["n", "cap"], "follow_on": [], "follow_off": [], "follows": ["style"], "resting": ["years"], "resting_one": [],
	"stays": ["why"], "joined": ["name"], "left": ["name"], "falls": ["name", "years"], "falls_one": ["name"],
	"too_young": ["name"], "farm": ["name"], "unhappy": ["name"], "ridden": ["name"], "lent": ["name", "c"], "away": ["name"],
	"full": ["cap"], "not_in_life": [], "in_fight": [], "own_mind": ["name"], "chip_full": [], "chip_short": [], "chip_tiny": [], "chip_tip": [],
}

static var _cache: Dictionary = {}


static func data() -> Dictionary:
	if _cache.is_empty():
		_cache = GameData.load_json(PATH)
	return _cache


static func setting(key: String) -> Variant:
	return data()["settings"][key]


static func text(key: String, vals: Dictionary = {}) -> String:
	return str(data()["text"][key]).format(vals)


## How many creatures may go into fights at once.
static func cap(_d: GameDynasty = null) -> int:
	return int(setting("max_following"))


## The kept creatures the player has sent along, in roster order (whether or not they can fight just now).
static func following(d: GameDynasty) -> Array:
	return d.roster.filter(func(e): return bool(e.get("follows", false)))


## "" when this kept creature can fight at all, else why not (its stage, a farm animal, unhappy, carrying a rider, away in
## another realm). A creature resting from its wounds can still fight once rested: see `resting`.
static func why_not(d: GameDynasty, e: Dictionary) -> String:
	var name := str(e.get("name", ""))
	var sp := str(e.get("species", ""))
	if GameFarm.is_farm(sp):
		return text("farm", {"name": name})
	if GameCombat.creature_def(sp).is_empty() or not (data()["stages"] as Dictionary).has(str(e.get("stage", ""))):
		return text("too_young", {"name": name})
	if int(e.get("mood", 0)) < int(setting("min_mood")):
		return text("unhappy", {"name": name})
	if bool(e.get("mounted", false)):
		return text("ridden", {"name": name})
	var rider := GameMount.rider_of(d, e)
	if rider != "":
		return text("lent", {"name": name, "c": str(d.party.member(rider).get("name", rider))})
	if GameRealms.where(e) != GameRealms.home():
		return text("away", {"name": name})
	return ""


## "" when the player may send kept creature `id` along now (or, with `on` false, keep it at home), else why not.
static func follow_why(d: GameDynasty, id: int, on: bool = true) -> String:
	var e := GameRanch.find(d, id)
	if e.is_empty() or d.state != "life" or d.heir == null:
		return text("not_in_life")
	if d.battle != null:
		return text("in_fight")
	if not on:
		return ""
	if bool(e.get("follows", false)):
		return ""
	var why := why_not(d, e)
	if why != "":
		return why
	if following(d).size() >= cap(d):
		return text("full", {"cap": cap(d)})
	return ""


## Sends kept creature `id` along into fights (or, with `on` false, keeps it at home). Returns the line told, or "" when
## it was refused (follow_why says why) or nothing changed.
static func set_follow(d: GameDynasty, id: int, on: bool) -> String:
	var e := GameRanch.find(d, id)
	if follow_why(d, id, on) != "" or bool(e.get("follows", false)) == on:
		return ""
	if on:
		e["follows"] = true
	else:
		e.erase("follows")
	var line := text("joined" if on else "left", {"name": str(e.get("name", ""))})
	d._say(line)
	return line


## Years still to rest before a creature hurt in a fight can fight again (0 when it can).
static func rest_left(d: GameDynasty, e: Dictionary) -> float:
	return maxf(0.0, float(e.get("rest_until", 0.0)) - float(d.world.year))


static func resting(d: GameDynasty, e: Dictionary) -> bool:
	return rest_left(d, e) > 0.0


## The creatures that join a fight that begins now: those sent along that can fight and are not resting, at most `cap`.
static func fighters(d: GameDynasty) -> Array:
	var out: Array = []
	for e in d.roster:
		if out.size() >= cap(d):
			break
		if bool(e.get("follows", false)) and why_not(d, e) == "" and not resting(d, e):
			out.append(e)
	return out


## The fighting bodies of the creatures that join a fight now ([] when none follow: the fight is exactly as before).
static func battle_units(d: GameDynasty) -> Array:
	var out: Array = []
	for e in fighters(d):
		out.append(unit(d, e))
	return out


## The share of a fighter's numbers its stage gives (an elder less).
static func stage_share(e: Dictionary) -> float:
	return float((data()["stages"] as Dictionary).get(str(e.get("stage", "")), 0.0))


## How a species' own numbers shape its body: {str, vit, agi, hp}, each a multiplier from its creature data against
## `reference`, moved `shape_weight` of the way and held between shape_min and shape_max.
static func shape_of(species: String) -> Dictionary:
	var c := GameCombat.creature_def(species)
	var ref: Dictionary = setting("reference")
	var w := float(setting("shape_weight"))
	var out := {}
	for s in SHAPE:
		var ratio := float(c.get(SHAPE[s], ref[SHAPE[s]])) / maxf(0.001, float(ref[SHAPE[s]]))
		out[s] = clampf(1.0 + w * (ratio - 1.0), float(setting("shape_min")), float(setting("shape_max")))
	return out


## An untrained body of `cls` and `race` (allies.json's class and race when "") at `level`.
static func _plain(gen: int, level: int, cls: String = "", race: String = "") -> GameHeir:
	var u := GameHeir.new()
	u.class_id = cls if cls != "" else str(setting("class"))
	u.race_id = race if race != "" else str(setting("race"))
	u.gen = gen
	u.level = maxi(1, level)
	return u


## A creature's fighting body at the heir's level, unhurt: `power` of an untrained `cls`/`race` body's stats (allies.json's
## when ""), each of str, vit, agi and hp shaped by the creature's own data (shape_of). A kept creature's (unit) and a raised
## dead foe's (GameRaiseDead.unit) are both built here; neither carries any meta yet.
static func body(d: GameDynasty, sp: String, nm: String, power: float, cls: String = "", race: String = "") -> GameHeir:
	var level := maxi(1, d.heir.level if d.heir != null else 1)
	var u := _plain(d.gen, level, cls, race)
	var shape := shape_of(sp)
	var bonus := {"all_stats": power - 1.0, "str": float(shape["str"]) - 1.0, "vit": float(shape["vit"]) - 1.0,
		"agi": float(shape["agi"]) - 1.0, "hp": 0.0}
	u.archetype_bonus = bonus
	# As a hireling's: VIT feeds health too, so set the health bonus that gives exactly the share wanted at any level.
	var plain_hp := float(_plain(d.gen, level, cls, race).max_hp())
	var mult := 1.0 + u.trait_total("max_hp")
	bonus["hp"] = mult * (power * float(shape["hp"]) * plain_hp / float(u.max_hp()) - 1.0)
	u.name = nm if nm != "" else str(GameCombat.creature_def(sp).get("name", sp))
	u.lifespan = u.compute_lifespan()
	u.full_heal()
	return u


## A kept creature's fighting body at the heir's level, unhurt (built afresh for every fight: a creature that stood at the
## end of one is whole for the next). Meta `creature` is its roster id and `species` its kind.
static func unit(d: GameDynasty, e: Dictionary) -> GameHeir:
	var sp := str(e.get("species", ""))
	var u := body(d, sp, str(e.get("name", "")), float(setting("power")) * stage_share(e))
	u.set_meta("creature", int(e.get("id", 0)))
	u.set_meta("species", sp)
	return u


static func is_creature(u: GameHeir) -> bool:
	return u != null and u.has_meta("creature")


## The style a species fights by: the first of `style_tags` it has (its behaviour tags, "pack" for a swarming kind), else
## the default.
static func style_of(species: String) -> String:
	var tags := GameBehaviour.tags_of(species)
	for row in data()["style_tags"]:
		if str(row["tag"]) in tags:
			return str(row["style"])
	return str(setting("default_style"))


## What a creature ally does at its turn: brace when hurt below its style's `defend_below`, else strike the foe its style
## goes for (the party's focus first, when the player set one), with its own element. Draws no dice.
static func choose(b: GameBattle, ai: int) -> Dictionary:
	var u := b.unit(ai)
	var sp := str(u.get_meta("species", ""))
	var st: Dictionary = data()["styles"].get(style_of(sp), {})
	var share := float(u.hp) / maxf(1.0, float(b.unit_numbers(ai)["max_hp"]))
	if share < float(st.get("defend_below", 0.0)):
		return {"act": "defend"}
	return {"act": "attack", "target": _target(b, str(st.get("target", "focus"))),
		"element": str(GameCombat.creature_def(sp).get("element", ""))}


static func _target(b: GameBattle, how: String) -> int:
	var living := b.living_enemies()
	if how == "focus" or living.is_empty() or (b.pin >= 0 and b.pin in living):
		return b.press_target("auto")
	var best := -1
	var best_v := 0.0
	for i in living:
		var v: float
		match how:
			"weakest":
				v = -float(b.enemies[i]["hp"])
			"strongest":
				v = float(b.enemies[i]["atk"])
			_:
				v = b.foe_threat(i)
		if best < 0 or v > best_v:
			best = i
			best_v = v
	return best


## After a fight (the end of GameDynasty.finish_battle, once the fight's own years have passed): a creature that fell is hurt
## and rests `rest_years` from now, so it sits out at least the next fight. Returns the lines to tell. No dice.
static func after_battle(d: GameDynasty, b: GameBattle) -> Array:
	var msgs: Array = []
	for u in b.allies:
		if not is_creature(u) or u.hp > 0:
			continue
		var e := GameRanch.find(d, int(u.get_meta("creature")))
		if e.is_empty():
			continue
		var years := float(setting("rest_years"))
		e["rest_until"] = float(d.world.year) + years
		var shown := GameRanch.years_text(years)
		msgs.append(text("falls_one" if shown == "1" else "falls", {"name": str(e.get("name", "")), "years": shown}))
	return msgs


## What the Creatures tab says of a kept creature's going into fights: "" for one that cannot fight at all and is not sent.
static func status_line(d: GameDynasty, e: Dictionary) -> String:
	var why := why_not(d, e)
	if not bool(e.get("follows", false)):
		return ""
	if why != "":
		return text("stays", {"why": why})
	if resting(d, e):
		var shown := GameRanch.years_text(rest_left(d, e))
		return text("resting_one") if shown == "1" else text("resting", {"years": shown})
	return text("follows", {"style": text("style_" + style_of(str(e.get("species", ""))))})


## A saved roster entry's `follows` and `rest_until` kept on the cleaned entry (GameRoster.load_list), only when set and sound.
static func load_entry(src: Dictionary, entry: Dictionary) -> void:
	if typeof(src.get("follows")) == TYPE_BOOL and bool(src["follows"]):
		entry["follows"] = true
	var r: Variant = src.get("rest_until")
	if typeof(r) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(r)) and float(r) > 0.0:
		entry["rest_until"] = minf(float(r), 1.0e7)


static func validate() -> Array:
	var bad: Array = []
	var dat := data()
	for k in ["settings", "stages", "styles", "style_tags", "text"]:
		if not dat.has(k):
			return ["allies.json: %s is missing" % k]
	var s: Dictionary = dat["settings"]
	for k in ["max_following", "min_mood", "power", "foe_hp", "rest_years", "class", "race", "reference", "shape_weight", "shape_min", "shape_max", "default_style"]:
		if not s.has(k):
			return ["allies.json: settings.%s is missing" % k]
	if int(s["max_following"]) < 1:
		bad.append("allies.json: max_following must be at least 1")
	if int(s["min_mood"]) < 0 or int(s["min_mood"]) > int(GameRanch.setting("mood_max")):
		bad.append("allies.json: min_mood is from 0 to the ranch's mood_max")
	if float(s["power"]) <= 0.0 or float(s["power"]) > 2.0:
		bad.append("allies.json: power must be above 0 and at most 2")
	if float(s["foe_hp"]) < 0.0 or float(s["foe_hp"]) > 2.0:
		bad.append("allies.json: foe_hp is from 0 to 2")
	if float(s["rest_years"]) <= 0.0:
		bad.append("allies.json: rest_years must be above 0")
	if not GameData.classes.has(str(s["class"])):
		bad.append("allies.json: class '%s' is not a class" % s["class"])
	if not GameData.races.has(str(s["race"])):
		bad.append("allies.json: race '%s' is not a race" % s["race"])
	for f in SHAPE.values():
		if float((s["reference"] as Dictionary).get(f, 0.0)) <= 0.0:
			bad.append("allies.json: reference.%s must be above 0" % f)
	if float(s["shape_weight"]) < 0.0 or float(s["shape_weight"]) > 1.0:
		bad.append("allies.json: shape_weight is from 0 to 1")
	if float(s["shape_min"]) <= 0.0 or float(s["shape_min"]) > 1.0 or float(s["shape_max"]) < 1.0:
		bad.append("allies.json: shape_min must be above 0 and at most 1, shape_max at least 1")
	for st in dat["stages"]:
		if st not in GameRanch.STAGES:
			bad.append("allies.json: stage '%s' is not a stage" % st)
		elif st in ["egg", "young"]:
			bad.append("allies.json: an %s cannot fight" % st)
		var v := float(dat["stages"][st])
		if v <= 0.0 or v > 1.5:
			bad.append("allies.json: stage %s's share must be above 0 and at most 1.5" % st)
	if dat["stages"].is_empty():
		bad.append("allies.json: no stage can fight")
	for id in dat["styles"]:
		var row: Dictionary = dat["styles"][id]
		if str(row.get("target", "")) not in TARGETS:
			bad.append("allies.json: style %s's target must be one of %s" % [id, ", ".join(TARGETS)])
		var db := float(row.get("defend_below", -1.0))
		if db < 0.0 or db >= 1.0:
			bad.append("allies.json: style %s's defend_below is from 0 to under 1" % id)
		if not dat["text"].has("style_" + str(id)):
			bad.append("allies.json: text.style_%s is missing" % id)
	if not dat["styles"].has(str(s["default_style"])):
		bad.append("allies.json: default_style '%s' is not a style" % s["default_style"])
	var known_tags: Array = GameBehaviour.data()["order"].duplicate()
	known_tags.append("pack")
	for row in dat["style_tags"]:
		if typeof(row) != TYPE_DICTIONARY or str(row.get("tag", "")) not in known_tags:
			bad.append("allies.json: style_tags has an unknown behaviour tag: %s" % str(row))
		elif not dat["styles"].has(str(row.get("style", ""))):
			bad.append("allies.json: style_tags gives '%s' the unknown style '%s'" % [row["tag"], row.get("style", "")])
	for k in TEXT:
		if not dat["text"].has(k):
			bad.append("allies.json: text.%s is missing" % k)
			continue
		for blank in TEXT[k]:
			if not str(dat["text"][k]).contains("{%s}" % blank):
				bad.append("allies.json: text.%s must fill {%s}" % [k, blank])
	return bad
