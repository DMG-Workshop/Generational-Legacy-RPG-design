## Necromancers raise the dead (data/creatures/raised.json). After a won fight a heir whose class keeps necromancy (`classes`:
## the necromancer and the hybrids born of one, the dread knight and the warlock, who draw on the necromancer's skill tree) may
## raise one of that fight's slain foes as an undead servant, while fewer than `cap` stand. GameDynasty.finish_battle lays the
## fight's dead out as `raise_offer` (runtime only, gone once time passes or the next fight begins, as the bodies are); `raise`
## takes one. A servant is kept in `GameDynasty.undead` ([{id, species, name, until (a world year), auto?}], saved only when
## there is one) and follows the party into every fight exactly as a kept creature does (GameCreatureAllies: a body at the
## heir's level shaped by its own creature data, after the companions and the kept creatures; foes tougher by `foe_hp` each),
## with one difference: it takes orders like a companion (GameRound and GamePartyOrders treat it as one; its Auto switch is
## kept on its entry). It knows no spells and readies no feats. Knocked down in a fight it is destroyed for good
## (`after_battle`); otherwise it crumbles once the world's year reaches `until` (`on_years`, from GameDynasty._pass_years).
## The towns' guards may turn the dead away (GameUndeadWelcome: an entry with `waiting` fights in no fight until it comes in or the heir leaves).
## No die is drawn: how long a body lasts is a keyed value from the dynasty seed and its id. A house with no undead (every
## house until a necromancer raises one, and every autopilot, which never does) fights, saves and replays exactly as before.
class_name GameRaiseDead
extends RefCounted

const PATH := "res://data/creatures/raised.json"
## The keys of `text` and the blanks each must fill (validate checks them).
const TEXT := {
	"head": ["n", "cap"], "head_none": [], "note": [], "none": [], "row": ["kind", "years"], "row_one": ["kind"], "row_soon": ["kind"],
	"release": [], "sure_release": [], "released": ["name"], "risen_name": ["foe"], "raised": ["h", "foe", "name", "years"],
	"crumbles": ["name"], "destroyed": ["name"], "offer_head": ["h", "n", "cap"], "offer_full": ["h", "cap"], "raise_button": ["foe"],
	"raise_tip": [], "legend": [], "not_a_creature": ["foe"], "not_slain": ["foe"], "not_necromancer": [], "full": ["cap"],
	"not_now": [], "in_fight": [], "no_dead": [],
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


# ---------------------------------------------------------------- who raises, and how many

## Whether this heir's class keeps necromancy (any rank: the cap says how many).
static func is_necromancer(h: GameHeir) -> bool:
	return h != null and (data()["classes"] as Dictionary).has(h.class_id)


## How many dead the heir can hold at once: their class's base, plus each of `cap_nodes` taken far enough, at most cap_max.
## 0 for a heir who is no necromancer.
static func cap(d: GameDynasty) -> int:
	var h := d.heir
	if not is_necromancer(h):
		return 0
	var n := int(data()["classes"][h.class_id])
	for row in data()["cap_nodes"]:
		if GameSkillTree.rank(h, str(row["node"])) >= int(row["rank"]):
			n += int(row["add"])
	return clampi(n, 0, int(setting("cap_max")))


## Whether a foe of `species` can be raised: "" when it can, else why not (`foe` is the name the line uses).
static func body_why(species: String, foe: String, boss: bool = false) -> String:
	var c := GameCombat.creature_def(species)
	if boss or bool(c.get("boss", false)):
		return text("legend")
	if c.is_empty():
		return text("not_a_creature", {"foe": foe})
	var kind := str((data()["no_body"] as Dictionary).get(species, ""))
	if kind != "":
		return text("no_body_" + kind, {"foe": foe})
	return ""


## The slain foes of a won fight that a necromancer heir may look over: [{foe (its index in the fight), id, name, why}], one per
## kind and name (the first of them), `why` "" for one that can be raised. [] for a heir who is no necromancer or a fight not
## won. Draws no dice.
static func offer(d: GameDynasty, b: GameBattle) -> Array:
	var out: Array = []
	if b == null or b.result != "victory" or d.state != "life" or not is_necromancer(d.heir):
		return out
	var seen := {}
	for i in b.enemies.size():
		var e: Dictionary = b.enemies[i]
		if bool(e.get("fled", false)) or int(e.get("hp", 0)) > 0:
			continue   # a foe that ran off left no body
		var sp := str(e.get("id", ""))
		var key := sp + "|" + str(e.get("name", ""))
		if seen.has(key):
			continue
		seen[key] = true
		out.append({"foe": i, "id": sp, "name": str(e.get("name", sp)), "why": body_why(sp, str(e.get("name", sp)), bool(e.get("boss", false)))})
	return out


## "" when the heir may raise the slain foe `foe` (its index in the fight just won) now, else why not.
static func raise_why(d: GameDynasty, foe: int) -> String:
	if d.state != "life" or d.heir == null:
		return text("not_now")
	if d.battle != null:
		return text("in_fight")
	if not is_necromancer(d.heir):
		return text("not_necromancer")
	var row := _offered(d, foe)
	if row.is_empty():
		return text("no_dead")
	if str(row["why"]) != "":
		return str(row["why"])
	if d.undead.size() >= cap(d):
		return text("full", {"cap": cap(d)})
	return ""


static func _offered(d: GameDynasty, foe: int) -> Dictionary:
	for row in d.raise_offer:
		if int(row["foe"]) == foe:
			return row
	return {}


## The offer rows the heir can raise now (the screen's Raise buttons): [] when none, or when there is no room.
static func choices(d: GameDynasty) -> Array:
	return d.raise_offer.filter(func(r): return raise_why(d, int(r["foe"])) == "")


## How many years a body raised now with `id` lasts: years_min to years_max, by a value keyed on the dynasty seed and the id.
static func lasts(d: GameDynasty, id: int) -> float:
	var r := RandomNumberGenerator.new()
	r.seed = hash([d.seed_value, "raise_dead", id])
	var lo := float(setting("years_min"))
	return snappedf(lo + (float(setting("years_max")) - lo) * r.randf(), 0.1)


## Raises the slain foe `foe` of the fight just won: it joins the house's dead, and no other of that fight can be raised.
## Returns the line told, or "" when it was refused (raise_why says why). Draws no dice.
static func raise(d: GameDynasty, foe: int) -> String:
	if raise_why(d, foe) != "":
		return ""
	var row := _offered(d, foe)
	d.raise_offer = []
	var sp := str(row["id"])
	var kind := str(GameCombat.creature_def(sp).get("name", sp))
	var nm := text("risen_name", {"foe": kind})
	var same := d.undead.filter(func(u): return str(u.get("name", "")).begins_with(nm)).size()
	if same > 0:
		nm += " " + str(same + 1)
	var id := d._take_id()
	var years := lasts(d, id)
	d.undead.append({"id": id, "species": sp, "name": nm, "until": snappedf(float(d.world.year) + years, 0.01)})
	var line := text("raised", {"h": d.heir.name, "foe": str(row["name"]).to_lower(), "name": nm, "years": GameRanch.years_text(years)})
	d._say(line)
	return line


## Lets a raised servant fall still for good. Returns the line told ("" when there is none such, or nobody leads the house).
static func release(d: GameDynasty, id: int) -> String:
	var e := find(d, id)
	if e.is_empty() or d.state != "life" or d.battle != null:
		return ""
	d.undead.erase(e)
	var line := text("released", {"name": str(e.get("name", ""))})
	d._say(line)
	return line


static func find(d: GameDynasty, id: int) -> Dictionary:
	for e in d.undead:
		if int(e.get("id", -1)) == id:
			return e
	return {}


## Years before a servant crumbles (0 once due).
static func years_left(d: GameDynasty, e: Dictionary) -> float:
	return maxf(0.0, float(e.get("until", 0.0)) - float(d.world.year))


## What the Chronicle says of a servant: its kind and the years it has left.
static func row_line(d: GameDynasty, e: Dictionary) -> String:
	var sp := str(e.get("species", ""))
	var kind := str(GameCombat.creature_def(sp).get("name", sp)).to_lower()
	var left := years_left(d, e)
	if left < 1.0:
		return text("row_soon", {"kind": kind})
	var shown := GameRanch.years_text(left)
	return text("row_one", {"kind": kind}) if shown == "1" else text("row", {"kind": kind, "years": shown})


# ---------------------------------------------------------------- in fights

## The fighting bodies of the house's dead for a fight that begins now ([] with none: the fight is exactly as before).
static func battle_units(d: GameDynasty) -> Array:
	var out: Array = []
	for e in d.undead:
		if bool(e.get("waiting", false)) and not d.undead_along:
			continue   # turned away at a town's gate: it waits outside the walls (GameUndeadWelcome)
		out.append(unit(d, e))
	return out


## A servant's body at the heir's level, unhurt, built as a kept creature's is (GameCreatureAllies.body) from `power` of an
## untrained `class`/`race` body. Meta `undead` is its id, `species` its kind, and `undead_entry` its entry (GameRound keeps its
## Auto switch there, as it keeps a companion's on the party member).
static func unit(d: GameDynasty, e: Dictionary) -> GameHeir:
	var sp := str(e.get("species", ""))
	var u := GameCreatureAllies.body(d, sp, str(e.get("name", "")), float(setting("power")), str(setting("class")), str(setting("race")))
	u.set_meta("undead", int(e.get("id", 0)))
	u.set_meta("species", sp)
	u.set_meta("undead_entry", e)
	return u


static func is_undead(u: GameHeir) -> bool:
	return u != null and u.has_meta("undead")


## After a fight (the end of GameDynasty.finish_battle): a servant knocked down is destroyed for good. Returns the lines to
## tell. No dice; nothing at all with none in the fight.
static func after_battle(d: GameDynasty, b: GameBattle) -> Array:
	var msgs: Array = []
	for u in b.allies:
		if not is_undead(u) or u.hp > 0:
			continue
		var e := find(d, int(u.get_meta("undead")))
		if e.is_empty():
			continue
		d.undead.erase(e)
		msgs.append(text("destroyed", {"name": str(e.get("name", ""))}))
	return msgs


## The world's years have passed (GameDynasty._pass_years): a body whose time is up crumbles. Nothing at all with none.
static func on_years(d: GameDynasty, _years: float, msgs: Array) -> void:
	if d.undead.is_empty():
		return
	for e in d.undead.duplicate():
		if float(e.get("until", 0.0)) <= float(d.world.year):
			d.undead.erase(e)
			var line := text("crumbles", {"name": str(e.get("name", ""))})
			d._say(line)
			msgs.append(line)


# ---------------------------------------------------------------- saving

## A saved list made safe: wrong shapes, unknown kinds, kinds that could never be raised and repeated ids are dropped.
static func load_list(v: Variant) -> Array:
	var out: Array = []
	var seen := {}
	for e in GameLoad.dicts(v):
		var id := GameLoad.whole(e.get("id"), -1, -1, 1 << 30)
		var sp := GameLoad.text(e.get("species"))
		if id < 0 or seen.has(id) or body_why(sp, sp) != "":
			continue
		if not GameLoad.is_num(e.get("until")):
			continue
		var entry := {"id": id, "species": sp, "name": GameLoad.text(e.get("name"), sp), "until": GameLoad.num(e.get("until"), 0.0, 0.0, 1.0e7)}
		if typeof(e.get("auto")) == TYPE_BOOL:
			entry["auto"] = bool(e["auto"])
		if typeof(e.get("waiting")) == TYPE_BOOL and bool(e["waiting"]):   # turned away at a town's gate (GameUndeadWelcome)
			entry["waiting"] = true
		out.append(entry)
		seen[id] = true
	return out


static func validate() -> Array:
	var bad: Array = []
	var dat := data()
	for k in ["settings", "classes", "cap_nodes", "no_body", "look", "text"]:
		if not dat.has(k):
			return ["raised.json: %s is missing" % k]
	var s: Dictionary = dat["settings"]
	for k in ["power", "foe_hp", "class", "race", "years_min", "years_max", "cap_max"]:
		if not s.has(k):
			return ["raised.json: settings.%s is missing" % k]
	if float(s["power"]) <= 0.0 or float(s["power"]) > 2.0:
		bad.append("raised.json: power must be above 0 and at most 2")
	if float(s["foe_hp"]) < 0.0 or float(s["foe_hp"]) > 2.0:
		bad.append("raised.json: foe_hp is from 0 to 2")
	if float(s["years_min"]) <= 0.0 or float(s["years_max"]) < float(s["years_min"]):
		bad.append("raised.json: years_min must be above 0 and years_max at least years_min")
	if int(s["cap_max"]) < 1:
		bad.append("raised.json: cap_max must be at least 1")
	if not GameData.classes.has(str(s["class"])):
		bad.append("raised.json: class '%s' is not a class" % s["class"])
	if not GameData.races.has(str(s["race"])):
		bad.append("raised.json: race '%s' is not a race" % s["race"])
	var trees: Dictionary = {}
	for c in dat["classes"]:
		if not GameData.classes.has(str(c)):
			bad.append("raised.json: '%s' is not a class" % c)
			continue
		if int(dat["classes"][c]) < 0:
			bad.append("raised.json: class %s's base cap must not be negative" % c)
		trees[c] = GameSkillTree.trees_for(str(c))
	for row in dat["cap_nodes"]:
		if typeof(row) != TYPE_DICTIONARY or GameSkillTree.node(str(row.get("node", ""))).is_empty():
			bad.append("raised.json: cap_nodes names an unknown node: %s" % str(row))
			continue
		if int(row.get("rank", 0)) < 1 or int(row["rank"]) > GameSkillTree.max_rank(str(row["node"])):
			bad.append("raised.json: cap node %s's rank must be from 1 to its max_rank" % row["node"])
		if int(row.get("add", 0)) < 1:
			bad.append("raised.json: cap node %s must add at least 1" % row["node"])
		var tree := str(GameSkillTree.node(str(row["node"])).get("tree", ""))
		for c in trees:
			if tree not in trees[c]:
				bad.append("raised.json: class %s cannot take cap node %s (not in its skill trees)" % [c, row["node"]])
	for sp in dat["no_body"]:
		if GameCombat.creature_def(str(sp)).is_empty():
			bad.append("raised.json: no_body names '%s', which is not a creature" % sp)
		if not dat["text"].has("no_body_" + str(dat["no_body"][sp])):
			bad.append("raised.json: text.no_body_%s is missing" % dat["no_body"][sp])
		elif not str(dat["text"]["no_body_" + str(dat["no_body"][sp])]).contains("{foe}"):
			bad.append("raised.json: text.no_body_%s must fill {foe}" % dat["no_body"][sp])
	var look: Dictionary = dat["look"]
	if float(look.get("grey", -1.0)) < 0.0 or float(look.get("grey", 2.0)) > 1.0:
		bad.append("raised.json: look.grey is from 0 to 1")
	if not Color.html_is_valid(str(look.get("tint", ""))):
		bad.append("raised.json: look.tint must be a colour")
	for k in TEXT:
		if not dat["text"].has(k):
			bad.append("raised.json: text.%s is missing" % k)
			continue
		for blank in TEXT[k]:
			if not str(dat["text"][k]).contains("{%s}" % blank):
				bad.append("raised.json: text.%s must fill {%s}" % [k, blank])
	return bad
