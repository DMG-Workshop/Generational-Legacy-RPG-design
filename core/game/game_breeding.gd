## Breeding at the ranch (roadmap item 57, first part). A creature set to breed (`breeding` on its roster entry) pairs
## each year with a compatible creature of the opposite sex, and the pair may have young. How the young are born is
## GameBirth's rule; who may pair, how often, what the young inherit and how they mutate are in
## data/creatures/breeding_rules.json. Every roll is keyed on the dynasty seed, the year and the two creatures
## (never the dynasty's own dice), so nothing in a life moves, and a ranch that breeds nothing does nothing.
class_name GameBreeding
extends RefCounted

static var _cache: Dictionary = {}


static func data() -> Dictionary:
	if _cache.is_empty():
		_cache = GameData.load_json("res://data/creatures/breeding_rules.json")
	return _cache


static func setting(key: String) -> Variant:
	return data()["settings"][key]


static func text(key: String, vals: Dictionary) -> String:
	return GameText.fill(str(data()["text"][key]), vals)


static func family_of(species: String) -> String:
	for f in data()["families"]:
		if species in data()["families"][f]:
			return str(f)
	return ""


## Whether two species can have young together: both are born, and they are one species, kin (a family) or a recipe.
static func compatible(a: String, b: String) -> bool:
	var k := GameBirth.kind(a, b)
	if k == "":
		return false
	if k == "pure" or k == "hybrid":
		return true
	var fa := family_of(a)
	return fa != "" and fa == family_of(b)


## "pure", "hybrid" or "cross" for a pair that is compatible, else "".
static func kind(a: String, b: String) -> String:
	return GameBirth.kind(a, b) if compatible(a, b) else ""


## What a trait does to a number: the product over the creature's traits of the trait's `key` (1.0 when none says).
static func trait_mult(e: Dictionary, key: String) -> float:
	var m := 1.0
	for t in e.get("traits", []):
		m *= float(data()["traits"].get(str(t), {}).get(key, 1.0))
	return m * GameRealms.mult(e, key)   # and what its worlds do (item 58): 1.0 for a creature of home with no marks


## Whether this creature could have young now (the flag only says it is meant to).
static func able(e: Dictionary) -> bool:
	if not GameBirth.can_breed(str(e.get("species", ""))):
		return false   # a hive is born but never pairs, whatever its flag says
	if not e.get("breeding", false) or e.get("sterile", false) or float(e.get("cooldown", 0.0)) > 0.0:
		return false
	if int(e.get("mood", 0)) < int(setting("min_mood")):
		return false
	return GameRanch.STAGES.find(str(e.get("stage"))) >= GameRanch.STAGES.find(str(setting("min_stage"))) \
			and str(e.get("stage")) != "elder"


## Whether the player may set this creature to breed: it is grown, not old, not sterile, and of a kind that can breed.
static func can_set(e: Dictionary) -> bool:
	return not e.get("sterile", false) and str(e.get("stage")) in ["adult"] and GameBirth.can_breed(str(e.get("species", "")))


## Sets a creature to breed or to rest. Returns whether it was changed (not in a life, no such creature, or one that cannot).
static func set_breeding(d: GameDynasty, id: int, on: bool) -> bool:
	var e := GameRanch.find(d, id)
	if e.is_empty() or d.state != "life" or (on and not can_set(e)):
		return false
	e["breeding"] = on
	if not on:
		_unpair(d, e)   # setting one to rest ends the pairing the player chose for it
	return true


## Whether the player may pair these two: both may be set to breed, opposite sexes, and compatible.
static func can_mate(a: Dictionary, b: Dictionary) -> bool:
	return int(a["id"]) != int(b["id"]) and can_set(a) and can_set(b) and str(a["sex"]) != str(b["sex"]) \
			and compatible(str(a["species"]), str(b["species"]))


## The creatures the player may choose as `e`'s mate, in roster order.
static func mates(d: GameDynasty, e: Dictionary) -> Array:
	return d.roster.filter(func(o): return can_mate(e, o))


## The mate the player chose for `e`, or {} when none holds. A choice holds while each names the other and both may still
## breed: one sold, lost, grown old or barren frees the other to pair as the ranch likes. (Both must name each other, so a
## newcomer given a gone creature's id is not taken for it.)
static func mate_of(d: GameDynasty, e: Dictionary) -> Dictionary:
	if int(e.get("mate", 0)) <= 0:
		return {}
	var o := GameRanch.find(d, int(e["mate"]))
	return o if not o.is_empty() and int(o.get("mate", 0)) == int(e["id"]) and can_mate(e, o) else {}


## Chooses the two that breed together (both are set to breed), or with `mate_id` 0 ends `id`'s pairing and leaves the
## choice to the ranch. Returns whether anything changed (not outside a life, not for two who cannot pair).
static func set_mate(d: GameDynasty, id: int, mate_id: int) -> bool:
	var e := GameRanch.find(d, id)
	if e.is_empty() or d.state != "life":
		return false
	if mate_id == 0:
		return _unpair(d, e)
	var o := GameRanch.find(d, mate_id)
	if o.is_empty() or not can_mate(e, o):
		return false
	for c in [e, o]:
		_unpair(d, c)
	e["mate"] = mate_id
	o["mate"] = id
	e["breeding"] = true
	o["breeding"] = true
	return true


static func _unpair(d: GameDynasty, e: Dictionary) -> bool:
	if not e.has("mate"):
		return false
	var o := GameRanch.find(d, int(e["mate"]))
	if not o.is_empty() and int(o.get("mate", 0)) == int(e["id"]):
		o.erase("mate")
	e.erase("mate")
	return true


## The name the player gave this creature's bloodline, else the line's own (the bred line, else the creature's name).
static func line_label(e: Dictionary) -> String:
	var chosen := str(e.get("line_name", ""))
	return chosen if chosen != "" else GameBeasts.line_of(e)


## Whether this creature has a bloodline to name: it was bred into one, or it can found one (the line follows the mother).
static func can_name_line(e: Dictionary) -> bool:
	return str(e.get("line", "")) != "" or str(e.get("line_name", "")) != "" \
			or (str(e.get("sex")) == GameSex.FEMALE and can_set(e))


## A chosen name made safe: one line, no brackets (the screens' text fills and markup use them), no longer than the limit.
static func clean_line_name(v: Variant) -> String:
	if typeof(v) != TYPE_STRING:
		return ""
	var out := ""
	for c in (v as String):
		if c.unicode_at(0) >= 32 and c.unicode_at(0) != 127 and not "{}[]".contains(c):
			out += c
	return out.strip_edges().left(int(setting("line_name_max"))).strip_edges()


## Names the bloodline of creature `id` ("" takes the name off), on every creature kept of that line. The line itself
## (and the fame it earned) is as it was. Returns whether it was done.
static func set_line_name(d: GameDynasty, id: int, name: String) -> bool:
	var e := GameRanch.find(d, id)
	if e.is_empty() or d.state != "life" or not can_name_line(e):
		return false
	var chosen := clean_line_name(name)
	var line := GameBeasts.line_of(e)
	for o in d.roster:
		if GameBeasts.line_of(o) != line:
			continue
		if chosen == "":
			o.erase("line_name")
		else:
			o["line_name"] = chosen
	return true


## The pairs the roster makes now: [[mother, father], ...] in id order, each creature in at most one pair. A creature
## pairs with the first able creature of the opposite sex it is compatible with, except that two the player chose for each
## other (set_mate) pair only with each other.
static func pairs(d: GameDynasty) -> Array:
	var out: Array = []
	var used := {}
	var list: Array = d.roster.duplicate()
	list.sort_custom(func(a, b): return int(a["id"]) < int(b["id"]))
	for e in list:
		if used.has(int(e["id"])) or not able(e):
			continue
		var chosen := mate_of(d, e)
		for o in list:
			if int(o["id"]) == int(e["id"]) or used.has(int(o["id"])) or not able(o):
				continue
			if (int(o["id"]) != int(chosen["id"])) if not chosen.is_empty() else not mate_of(d, o).is_empty():
				continue
			if str(o["sex"]) == str(e["sex"]) or not compatible(str(e["species"]), str(o["species"])):
				continue
			used[int(e["id"])] = true
			used[int(o["id"])] = true
			out.append([e, o] if str(e["sex"]) == GameSex.FEMALE else [o, e])
			break
	return out


## A pair's chance of young in a year: by kind, and by the parents' traits.
static func fertility(mother: Dictionary, father: Dictionary, d: GameDynasty = null) -> float:
	var k := kind(str(mother["species"]), str(father["species"]))
	if k == "":
		return 0.0
	var base := float(setting("fertility")[k])
	var skill := GameSubclass.perk(d.heir, "fertility_mult") * GameCompanionJobs.fertility_mult(d) if d != null else 1.0
	return clampf(base * trait_mult(mother, "fertility_mult") * trait_mult(father, "fertility_mult") * skill * GameBeasts.mult(d, mother, "fertility_mult") * GameBeasts.mult(d, father, "fertility_mult"), 0.0, 1.0)


static func _rng(d: GameDynasty, parts: Array) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = hash([d.seed_value, "breed"] + parts)
	return r


## Time passes: cooldowns run down, and for each year that ended (a whole year number the world clock crossed)
## each pair rolls for young. `year_end` is the world's year now (a parameter so a test can set it). Lines are told
## and journalled.
static func on_years(d: GameDynasty, years: float, msgs: Array, year_end: float = -1.0) -> void:
	if d.roster.is_empty() or years <= 0.0:
		return
	for e in d.roster:
		e["cooldown"] = maxf(0.0, float(e.get("cooldown", 0.0)) - years)
	var end := d.world.year if year_end < 0.0 else year_end
	var first := int(floor(end - years)) + 1
	var last := int(floor(end))
	for y in range(first, last + 1):
		for pair in pairs(d):
			var mother: Dictionary = pair[0]
			var father: Dictionary = pair[1]
			var r := _rng(d, [y, int(mother["id"]), int(father["id"])])
			if GameRoster.full(d):   # no room: the young are not born, and the player is told why (once, for the pair that would have had them)
				if r.randf() < fertility(mother, father, d):
					var full_line := text("pen_full", {"mother": str(mother["name"]), "father": str(father["name"])})
					d._say(full_line)
					msgs.append(full_line)
					return
				continue
			if r.randf() >= fertility(mother, father, d):
				continue
			for line in _birth(d, mother, father, r):
				d._say(line)
				msgs.append(line)


## Young are born to the pair. Returns the lines to tell.
static func _birth(d: GameDynasty, mother: Dictionary, father: Dictionary, r: RandomNumberGenerator) -> Array:
	var ms := str(mother["species"])
	var fs := str(father["species"])
	var k := kind(ms, fs)
	var species := ms
	if k == "hybrid":
		var s := str(GameBirth.recipe_for(ms, fs).get("species", ""))
		if s != "" and GameBirth.born(s) != "none":
			species = s
	var mode := GameBirth.mode(ms, fs)
	if mode == "":
		return []
	var name_rng := RandomNumberGenerator.new()
	name_rng.seed = r.randi()
	var e := GameRoster.add(d, species, GameInheritance.random_name(name_rng))
	if e.is_empty():
		return []
	e["born"] = mode
	e["stage"] = "egg" if mode == "egg" else "young"
	e["young"] = GameBirth.young_of(ms, fs)
	e["bred"] = true
	e["parents"] = [str(mother["name"]), str(father["name"])]
	e["line"] = str(mother.get("line", "")) if str(mother.get("line", "")) != "" else str(mother["name"])
	if k == "cross":
		e["lines"] = [ms, fs]
	if str(mother.get("line_name", "")) != "":
		e["line_name"] = mother["line_name"]
	var traits: Array = []
	for parent in [mother, father]:
		for t in parent.get("traits", []):
			if t not in traits and r.randf() < float(setting("trait_pass_chance")):
				traits.append(t)
	var out: Array = []
	var pool: Array = data()["traits"].keys()
	pool.sort()
	var mutated := ""
	if r.randf() < float(setting("mutation_chance")) * GameSubclass.perk(d.heir, "mutation_mult"):
		var t := str(pool[r.randi() % pool.size()])
		if t not in traits:
			traits.append(t)
			mutated = t
	e["traits"] = traits.slice(0, int(setting("max_traits")))
	if mutated != "" and mutated in e["traits"]:
		out.append(text("mutates", {"name": e["name"], "trait": str(data()["traits"][mutated]["name"])}))
	if r.randf() < float(setting("sterile_chance")[k]):
		e["sterile"] = true
		out.append(text("sterile", {"name": e["name"]}))
	mother["cooldown"] = float(setting("cooldown")[mode])
	out.append_array(GameRealms.on_birth(d, e, mother, father))   # young of two worlds (only through open gates)
	var def := GameCombat.creature_def(ms)
	var vals := {"mother": str(mother["name"]), "name": e["name"], "young": e["young"], "species": str(def.get("name", ms)).to_lower()}
	out.push_front(text("born_egg" if mode == "egg" else "born_live", vals))
	return out


static func validate() -> Array:
	var bad: Array = []
	var dat := data()
	for k in ["settings", "families", "traits", "text"]:
		if not dat.has(k):
			bad.append("breeding_rules.json: %s is missing" % k)
	if not bad.is_empty():
		return bad
	var s: Dictionary = dat["settings"]
	for k in ["min_stage", "min_mood", "fertility", "sterile_chance", "cooldown", "trait_pass_chance", "mutation_chance", "max_traits", "line_name_max"]:
		if not s.has(k):
			bad.append("breeding_rules.json: settings.%s is missing" % k)
	if not bad.is_empty():
		return bad
	if not GameRanch.STAGES.has(str(s["min_stage"])):
		bad.append("breeding_rules.json: min_stage '%s' is not a stage" % s["min_stage"])
	for kind_name in ["pure", "hybrid", "cross"]:
		if not s["fertility"].has(kind_name) or float(s["fertility"][kind_name]) < 0.0 or float(s["fertility"][kind_name]) > 1.0:
			bad.append("breeding_rules.json: fertility.%s must be between 0 and 1" % kind_name)
		if not s["sterile_chance"].has(kind_name) or float(s["sterile_chance"][kind_name]) < 0.0 or float(s["sterile_chance"][kind_name]) > 1.0:
			bad.append("breeding_rules.json: sterile_chance.%s must be between 0 and 1" % kind_name)
	for m in ["egg", "live"]:
		if not s["cooldown"].has(m) or float(s["cooldown"][m]) < 0.0:
			bad.append("breeding_rules.json: cooldown.%s must be 0 or more" % m)
	for k in ["trait_pass_chance", "mutation_chance"]:
		if float(s[k]) < 0.0 or float(s[k]) > 1.0:
			bad.append("breeding_rules.json: %s must be between 0 and 1" % k)
	if int(s["max_traits"]) < 1:
		bad.append("breeding_rules.json: max_traits must be at least 1")
	if int(s["line_name_max"]) < 1:
		bad.append("breeding_rules.json: line_name_max must be at least 1")
	var seen := {}
	for f in dat["families"]:
		for sp in dat["families"][f]:
			if GameBirth.born(str(sp)) == "none":
				bad.append("breeding_rules.json: family '%s' names '%s', which is not born" % [f, sp])
			if seen.has(str(sp)):
				bad.append("breeding_rules.json: '%s' is in two families (%s and %s)" % [sp, seen[str(sp)], f])
			seen[str(sp)] = f
	for t in dat["traits"]:
		var def: Dictionary = dat["traits"][t]
		if not def.has("name") or not def.has("about"):
			bad.append("breeding_rules.json: trait '%s' needs a name and an about" % t)
		for k in def:
			if k not in ["name", "about", "mood_loss_mult", "value_mult", "work_mult", "guard_mult", "fertility_mult"]:
				bad.append("breeding_rules.json: trait '%s' has an unknown effect '%s'" % [t, k])
			elif k not in ["name", "about"] and float(def[k]) <= 0.0:
				bad.append("breeding_rules.json: trait '%s' %s must be above 0" % [t, k])
	for r in GameData.breeding.get("recipes", []):
		var sp := str(r.get("species", ""))
		if sp != "" and GameBirth.born(sp) == "none":
			bad.append("breeding.json: recipe '%s' makes '%s', which is not a born creature" % [r.get("id", "?"), sp])
	for k in ["born_egg", "born_live", "sterile", "mutates", "breed_on", "breed_off", "pairs", "line", "cross", "sterile_note", "traits", "bred", "bred_grown", "pen_full", "mate_any", "mate_with", "name_line", "name_save", "name_cancel", "name_hint"]:
		if not dat["text"].has(k):
			bad.append("breeding_rules.json: text.%s is missing" % k)
	return bad
