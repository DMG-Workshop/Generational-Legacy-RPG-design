## Batch D of the roadmap (items 125-129; data/game/legacy_play.json): ways to play the saga again.
##   125 daily and weekly challenges: a seed and a few rules from the day or week number (pure), founded from the title screen; the
##       rules ride in saga.challenge and act through hooks that are exactly neutral without it (mult, hire_block, gen_cap, the
##       founding); the score is kept as a best per challenge in a local records file (user://challenges.cfg), never in the save;
##   126 ghost runs: a friend's replay (GLRP1:) kept in saga.ghost (capped) is played back headless on its own dynasty to give its
##       history, compared generation by generation with the house's own; nothing of it touches this dynasty's dice;
##   127 New Game+: when a saga ends, a new house is founded keeping one relic or one bloodline trait (saga.ng_plus);
##   128 photo mode: who poses (photo_cast) and the backdrops; ui/play/photo_art.gd paints and saves the PNG;
##   129 an ending for every Age: lines from data by how the house stood in the Age (age_ending, recomputed from GameAges' rows);
##       saga.age_seen holds the last Age whose ending the player was shown (set only by the screen).
## The autopilot and the golden digests never meet any of it: every hook returns at once for a house without the key.
class_name GameLegacyPlay
extends RefCounted

const PATH := "res://data/game/legacy_play.json"
const KINDS := ["daily", "weekly"]

static var _cache: Dictionary = {}
static var _ghosts: Dictionary = {}      # replay text hash -> the played-back history (runtime only)
static var records_path: String = ""     # tests point it elsewhere; "" means the data's records_file


static func data() -> Dictionary:
	if _cache.is_empty():
		_cache = GameData.load_json(PATH)
	return _cache


static func setting(block: String, key: String) -> Variant:
	return data()[block][key]


static func text(key: String, vals: Dictionary = {}) -> String:
	return str(data()["text"].get(key, key)).format(vals)


static func _dice(parts: Array) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = hash(["legacy_play"] + parts)
	return r


static func _i(v: Variant, fallback: int) -> int:
	if typeof(v) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(v)):
		return int(v)
	return fallback


# ---------------------------------------------------------------- 125 challenges

static func rules() -> Dictionary:
	return data()["challenges"]["rules"]


## The period number for a day number (days since 1970-01-01): the day itself, or the week (weeks begin on Mondays).
@warning_ignore("integer_division")
static func period_of(kind: String, day: int) -> int:
	if kind == "weekly":
		return (day + int(data()["challenges"]["week_offset_days"])) / 7
	return day


## Today's day number from the system clock (the screens ask; tests pass their own).
static func today() -> int:
	return int(floor(Time.get_unix_time_from_system() / 86400.0))


## The challenge of `kind` for period `n`: a pure function of the two. {id, kind, n, name, seed, rules}.
static func challenge(kind: String, n: int) -> Dictionary:
	if kind not in KINDS:
		return {}
	var k: Dictionary = data()["challenges"]["kinds"][kind]
	var r := _dice(["challenge", kind, n])
	var chosen: Array = (k["always"] as Array).duplicate()
	var pool: Array = []
	for id in rules():
		if bool(rules()[id].get("pickable", true)) and id not in chosen:
			pool.append(str(id))
	pool.sort()
	for i in mini(int(k["pick"]), pool.size()):
		chosen.append(pool.pop_at(r.randi() % pool.size()))
	return {"id": "%s-%d" % [kind, n], "kind": kind, "n": n, "name": str(k["name"]), "seed": r.randi() % (int(data()["challenges"]["seed_max"]) + 1), "rules": chosen}


static func challenge_of(d: GameDynasty) -> Dictionary:
	var c: Variant = d.saga.get("challenge")
	return c if typeof(c) == TYPE_DICTIONARY else {}


static func _rule_defs(d: GameDynasty) -> Array:
	var c := challenge_of(d)
	if c.is_empty():
		return []
	var out: Array = []
	for id in c.get("rules", []):
		if rules().has(str(id)):
			out.append(rules()[str(id)])
	return out


## The challenge's share of a number the rules already have (GameSaga.mult asks): exactly 1.0 without one.
static func mult(d: GameDynasty, key: String) -> float:
	var m := 1.0
	for r in _rule_defs(d):
		m *= float(r.get("mult", {}).get(key, 1.0))
	return m


## Why no companion may be hired (GameParty.hire_block asks): "" without a no-companions challenge.
static func hire_block(d: GameDynasty) -> String:
	for r in _rule_defs(d):
		if typeof(r.get("no_hire")) == TYPE_BOOL and r["no_hire"]:
			return text("no_hire")
	return ""


## The challenge's generation cap (GameHardMode.last_gen asks): 0 means none.
static func gen_cap(d: GameDynasty) -> int:
	var cap := 0
	for r in _rule_defs(d):
		var g := _i(r.get("gen_cap"), 0)
		if g > 0:
			cap = g if cap == 0 else mini(cap, g)
	return cap


## What a founding carries (GameApp.new_game's last argument): {challenge: {...}} or {ng_plus: {...}}. Applied once, to a fresh house.
static func apply_founding(d: GameDynasty, legacy: Dictionary) -> void:
	if legacy.is_empty() or not GameHardMode.is_fresh(d) or d.saga.has("challenge") or d.saga.has("ng_plus"):
		return   # once, at the founding
	if GameCreative.any(d) and typeof(legacy.get("challenge")) == TYPE_DICTIONARY and not (legacy["challenge"] as Dictionary).is_empty():
		return   # a creative house is never a challenge house (GameCreative.conflict)
	var c: Variant = legacy.get("challenge")
	if typeof(c) == TYPE_DICTIONARY and not c.is_empty():
		_found_challenge(d, c)
	var ng: Variant = legacy.get("ng_plus")
	if typeof(ng) == TYPE_DICTIONARY and not ng.is_empty():
		_found_ng_plus(d, ng)


static func _found_challenge(d: GameDynasty, c: Dictionary) -> void:
	var clean := _clean_challenge(c)
	if clean.is_empty():
		return
	d.saga["challenge"] = clean
	var names: Array = []
	for r in _rule_defs(d):
		names.append(str(r["name"]))
		if float(r.get("founder_gold_mult", 1.0)) != 1.0:
			d.heir.gold = int(floor(float(d.heir.gold) * float(r["founder_gold_mult"])))
		if typeof(r.get("curse")) == TYPE_BOOL and r["curse"]:
			var curses := GameData.traits_in(["curse"]).filter(func(t): return t not in d.heir.traits)
			if not curses.is_empty():
				var t: String = curses[_dice(["curse", d.seed_value]).randi() % curses.size()]
				d.heir.traits.append(t)
				d.heir.dormant.erase(t)
				d.heir.lifespan = d.heir.compute_lifespan()
				d.heir.refresh_derived()
				d.heir.full_heal()
				d._say(text("curse_taken", {"heir": d.heir.name, "trait": GameData.trait_name(t)}))
	d._say(text("challenge_begun", {"house": d.dynasty_name, "name": clean["name"], "rules": ", ".join(names)}))


static func _clean_challenge(c: Variant) -> Dictionary:
	if typeof(c) != TYPE_DICTIONARY or str(c.get("kind", "")) not in KINDS or typeof(c.get("n")) not in [TYPE_INT, TYPE_FLOAT] or typeof(c.get("rules")) != TYPE_ARRAY:
		return {}
	var rs: Array = []
	for id in c["rules"]:
		if typeof(id) == TYPE_STRING and rules().has(id) and id not in rs:
			rs.append(id)
	var kind := str(c["kind"])
	var n := _i(c["n"], 0)
	return {"id": "%s-%d" % [kind, n], "kind": kind, "n": n, "name": str(data()["challenges"]["kinds"][kind]["name"]), "seed": _i(c.get("seed"), 0), "rules": rs}


## The house's numbers for a score: {gens, legends, gold, deaths, score}. Counts every heir recorded and the living heir.
static func score_parts(d: GameDynasty) -> Dictionary:
	var s: Dictionary = data()["challenges"]["score"]
	var legends := 0
	for id in d.ages.legend_totals(d):
		legends += int(d.ages.legend_totals(d)[id])
	var gold := 0
	var deaths := 0
	for row in d.ages.age_rows(d):
		gold += int(row.get("gold_sum", 0))
		deaths += int(row["causes"].get(str(data()["challenges"]["death_cause"]), 0))
	if d.state == "life" and d.heir != null:
		gold += d.heir.gold
		for k in d.heir.kills:
			if GameAges.is_legend(str(k)):
				legends += int(d.heir.kills[k])
	var score := d.gen * int(s["per_generation"]) + legends * int(s["per_legend"]) + gold / maxi(1, int(s["gold_per_point"])) - deaths * int(s["per_battle_death"])
	return {"gens": d.gen, "legends": legends, "gold": gold, "deaths": deaths, "score": maxi(0, score)}


static func _records() -> String:
	return records_path if records_path != "" else str(data()["challenges"]["records_file"])


## The best score kept on this device for a challenge id, or -1.
static func best(id: String) -> int:
	var cf := ConfigFile.new()
	if cf.load(_records()) != OK:
		return -1
	var v: Variant = cf.get_value("best", id, -1)
	return _i(v, -1)


## Keeps `score` for `id` if it beats the best. Returns true when it is a new best. A creative house keeps none, and
## nor does a run with mods in play: the challenge is the same for everyone only on the game's own data (GameMods).
static func record(id: String, score: int, d: GameDynasty = null) -> bool:
	if GameCreative.any(d):
		return false   # a creative house keeps no best score
	if id == "" or score <= best(id) or not GameMods.active().is_empty():
		return false
	var cf := ConfigFile.new()
	cf.load(_records())
	cf.set_value("best", id, score)
	return cf.save(_records()) == OK


# ---------------------------------------------------------------- 126 ghost runs

## Keeps a friend's replay as the house's ghost. Returns {ok, message}. The replay is read (and refused) before anything is kept.
static func set_ghost(d: GameDynasty, replay_text: String) -> Dictionary:
	var t := replay_text.strip_edges()
	var cap := int(data()["ghost"]["max_chars"])
	if t.length() > cap:
		return {"ok": false, "message": text("ghost_too_big", {"n": GameText.num(t.length()), "max": GameText.num(cap)})}
	var g := ghost_of_text(t)
	if not bool(g["ok"]):
		return {"ok": false, "message": text("ghost_bad", {"why": str(g["error"])})}
	d.saga["ghost"] = t
	return {"ok": true, "message": text("ghost_set", {"house": g["house"]})}


static func clear_ghost(d: GameDynasty) -> void:
	d.saga.erase("ghost")


## The ghost of the house, played back (cached by its text): {ok, error, house, rows, diverged, played}.
static func ghost(d: GameDynasty) -> Dictionary:
	var t: Variant = d.saga.get("ghost")
	if typeof(t) != TYPE_STRING:
		return {"ok": false, "error": "", "house": "", "rows": []}
	return ghost_of_text(t)


static func ghost_of_text(t: String) -> Dictionary:
	var key := t.sha256_text()
	if _ghosts.has(key):
		return _ghosts[key]
	var out := {"ok": false, "error": "", "house": "", "rows": [], "diverged": false, "played": 0}
	var r := GameReplay.from_text(t)
	if not bool(r["ok"]):
		out["error"] = str(r["error"])
		return out
	var res := GameReplay.play(r["replay"])
	var gd: GameDynasty = res["dynasty"]
	if gd == null:
		out["error"] = str(res["error"])
		return out
	out["ok"] = true
	out["house"] = gd.dynasty_name
	out["diverged"] = not bool(res["ok"])
	out["played"] = int(res["played"])
	out["rows"] = history_rows(gd)
	if _ghosts.size() > 8:
		_ghosts.clear()
	_ghosts[key] = out
	return out


## One row per generation the house has a record of (the heirs history keeps in full, and the living heir): {gen, name, level,
## fate (a cause of death or living), legends, wins}.
static func history_rows(gd: GameDynasty) -> Array:
	var rows: Array = []
	for rec in gd.history:
		var legends := 0
		var kills: Dictionary = rec.get("kills", {}) if typeof(rec.get("kills")) == TYPE_DICTIONARY else {}
		for k in kills:
			if GameAges.is_legend(str(k)):
				legends += _i(kills[k], 0)
		rows.append({"gen": _i(rec.get("gen"), 1), "name": str(rec.get("name", "")), "level": _i(rec.get("level"), 1), "fate": str(rec.get("cause", "")), "legends": legends, "wins": _i(rec.get("battles_won"), 0)})
	if gd.state != "ended" and gd.heir != null and (rows.is_empty() or int(rows.back()["gen"]) < gd.gen):
		var lg := 0
		for k in gd.heir.kills:
			if GameAges.is_legend(str(k)):
				lg += int(gd.heir.kills[k])
		rows.append({"gen": gd.gen, "name": gd.heir.full_name(), "level": gd.heir.level, "fate": text("ghost_living"), "legends": lg, "wins": gd.heir.battles_won})
	return rows


## The house beside its ghost, generation by generation: [{gen, mine, theirs}] ({} where one has no record of that generation).
static func compare(d: GameDynasty) -> Array:
	var g := ghost(d)
	if not bool(g["ok"]):
		return []
	var by: Dictionary = {}
	for r in history_rows(d):
		by[int(r["gen"])] = {"gen": int(r["gen"]), "mine": r, "theirs": {}}
	for r in g["rows"]:
		var e: Dictionary = by.get(int(r["gen"]), {"gen": int(r["gen"]), "mine": {}, "theirs": {}})
		e["theirs"] = r
		by[int(r["gen"])] = e
	var gens := by.keys()
	gens.sort()
	return gens.map(func(k): return by[k])


static func side_line(r: Dictionary) -> String:
	if r.is_empty():
		return text("ghost_empty")
	return text("ghost_side", {"name": r["name"], "level": GameText.num(int(r["level"])), "fate": r["fate"], "legends": GameText.num(int(r["legends"])), "wins": GameText.num(int(r["wins"]))})


# ---------------------------------------------------------------- 127 New Game+

## What an ended house may carry into a new one: [{kind: relic|trait, id, name, boss?}].
static func ng_choices(d: GameDynasty) -> Array:
	var out: Array = []
	for h in d.heirlooms:
		if typeof(h) == TYPE_DICTIONARY and typeof(h.get("name")) == TYPE_STRING:
			out.append({"kind": "relic", "id": str(h["name"]), "name": str(h["name"]), "boss": str(h.get("boss", ""))})
	if d.heir != null:
		var cats: Array = data()["ng_plus"]["trait_categories"]
		for t in d.heir.traits:
			if str(GameData.trait_def(t).get("category", "")) in cats:
				out.append({"kind": "trait", "id": str(t), "name": GameData.trait_name(t)})
	return out


## The founding a New Game+ choice makes: {seed, class, race, sex, bloodline, legacy} for GameApp.new_game. Keyed on the old house.
static func ng_founding(d: GameDynasty, choice: Dictionary) -> Dictionary:
	var r := _dice(["ng", d.seed_value, d.gen, str(choice.get("id", ""))])
	var bl := GameData.traits_in(["bloodline"]).filter(func(t): return t != str(choice.get("id", "")))
	var ng := {"house": d.dynasty_name, "kind": str(choice.get("kind", "")), "id": str(choice.get("id", "")), "name": str(choice.get("name", ""))}
	if choice.has("boss"):
		ng["boss"] = str(choice["boss"])
	return {"seed": r.randi() % (int(data()["ng_plus"]["seed_max"]) + 1), "class": d.heir.class_id, "race": d.heir.race_id, "sex": d.heir.sex,
		"bloodline": str(bl[r.randi() % bl.size()]), "legacy": {"ng_plus": ng}}


## The whole New Game+ in one call (tests and tools; the ending screen goes through GameApp.new_game with ng_founding).
static func new_game_plus(d: GameDynasty, choice: Dictionary) -> GameDynasty:
	var f := ng_founding(d, choice)
	var nd := GameDynasty.new_game(int(f["seed"]), "", str(f["class"]), str(f["bloodline"]), str(f["race"]), str(f["sex"]))
	apply_founding(nd, f["legacy"])
	return nd


static func _found_ng_plus(d: GameDynasty, ng: Dictionary) -> void:
	var kind := str(ng.get("kind", ""))
	var id := str(ng.get("id", ""))
	if id == "" or typeof(ng.get("house")) != TYPE_STRING:
		return
	if kind == "relic":
		d.heirlooms.append({"name": id, "boss": str(ng.get("boss", "")), "gen": 1})
		d.heir.heirloom_bonus = d.heirloom_bonus()
	elif kind == "trait" and GameData.traits.has(id):
		if id not in d.heir.traits:
			d.heir.traits.append(id)
		d.heir.dormant.erase(id)
		d.heir.lifespan = d.heir.compute_lifespan()
	else:
		return
	d.heir.refresh_derived()
	d.heir.full_heal()
	d.saga["ng_plus"] = {"house": str(ng["house"]), "kind": kind, "id": id, "name": str(ng.get("name", id))}
	d._say(text("ng_begun", {"house": d.dynasty_name, "old": ng["house"], "name": str(ng.get("name", id))}))


# ---------------------------------------------------------------- 128 photo mode

## Who poses, in order: the heir, the spouse, the children, then the companions (GameParty.unit), at most max_figures.
static func photo_cast(d: GameDynasty) -> Array:
	var out: Array = [d.heir]
	if d.heir.spouse != null:
		out.append(d.heir.spouse)
	for c in d.heir.children:
		out.append(c)
	for m in d.party.members:
		out.append(d.party.unit(d, m))
	return out.slice(0, int(data()["photo"]["max_figures"]))


static func backdrops() -> Dictionary:
	return data()["photo"]["backdrops"]


static func default_caption(d: GameDynasty) -> String:
	return text("photo_caption_default", {"house": d.dynasty_name, "gen": GameText.num(d.gen), "year": GameText.num(int(d.world.year))})


# ---------------------------------------------------------------- 129 the Ages' endings

## How the house stood in Age `age` (from GameAges' rows, so it survives folding): {legends, battle_deaths, gold_avg, greatest_level, motto, heirs, from, to}.
static func age_stats(d: GameDynasty, age: int) -> Dictionary:
	for row in d.ages.age_rows(d):
		if int(row["age"]) != age:
			continue
		var legends := 0
		for l in row["legends"]:
			legends += int(l.get("times", 1))
		var known := int(row.get("gold_known", 0))
		return {"legends": legends, "battle_deaths": int(row["causes"].get(str(data()["challenges"]["death_cause"]), 0)),
			"gold_avg": int(row.get("gold_sum", 0)) / maxi(1, known) if known > 0 else 0, "greatest_level": int(row["greatest"].get("level", 0)) if typeof(row["greatest"]) == TYPE_DICTIONARY else 0,
			"motto": 0 if GameBloodline.motto_of(d).is_empty() else 1, "heirs": int(row["heirs"]), "from": int(row["from"]), "to": int(row["to"])}
	return {}


## The closing scene of Age `age`: {age, title, lines}; {} for an Age that has not ended.
static func age_ending(d: GameDynasty, age: int) -> Dictionary:
	if age < 1 or age >= d.age_number():
		return {}
	var st := age_stats(d, age)
	if st.is_empty():
		return {}
	var ae: Dictionary = data()["age_endings"]
	var lines: Array = [text("age_opening", {"age": GameText.num(age), "house": d.dynasty_name, "heirs": GameText.num(int(st["heirs"])), "from": GameText.num(int(st["from"])), "to": GameText.num(int(st["to"]))})]
	var motto := GameBloodline.motto_of(d)
	for r in ae["rules"]:
		if lines.size() > int(ae["max_lines"]):
			break
		var v := int(st.get(str(r["stat"]), 0))
		if r.has("min") and v < int(r["min"]):
			continue
		if r.has("max") and v > int(r["max"]):
			continue
		lines.append(str(r["line"]).format({"n": GameText.num(v), "house": d.dynasty_name, "age": GameText.num(age), "motto": str(motto.get("words", ""))}))
	return {"age": age, "title": text("age_title", {"age": GameText.num(age)}), "lines": lines}


## Every Age that has ended, oldest first.
static func age_endings(d: GameDynasty) -> Array:
	var out: Array = []
	for a in range(1, d.age_number()):
		var e := age_ending(d, a)
		if not e.is_empty():
			out.append(e)
	return out


## The Age whose ending the life screen should open, or 0: the last Age passed, if the player has not been shown it.
static func pending_age(d: GameDynasty) -> int:
	var last := d.age_number() - 1
	if last < 1 or d.state != "life":
		return 0
	return last if last > _i(d.saga.get("age_seen"), 0) else 0


## The screen has shown Age `age`'s ending (the only place saga.age_seen is set).
static func mark_seen(d: GameDynasty, age: int) -> void:
	if age > _i(d.saga.get("age_seen"), 0):
		d.saga["age_seen"] = age


# ---------------------------------------------------------------- saving and checks

static func load_into(v: Dictionary, out: Dictionary) -> void:
	var c := _clean_challenge(v.get("challenge"))
	if not c.is_empty():
		out["challenge"] = c
	var g: Variant = v.get("ghost")
	if typeof(g) == TYPE_STRING and g.begins_with(GameReplay.PREFIX) and g.length() <= int(data()["ghost"]["max_chars"]):
		out["ghost"] = g
	var ng: Variant = v.get("ng_plus")
	if typeof(ng) == TYPE_DICTIONARY and typeof(ng.get("house")) == TYPE_STRING and str(ng.get("kind", "")) in ["relic", "trait"] and typeof(ng.get("id")) == TYPE_STRING:
		out["ng_plus"] = {"house": ng["house"], "kind": str(ng["kind"]), "id": ng["id"], "name": str(ng.get("name", ng["id"]))}
	if typeof(v.get("age_seen")) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(v["age_seen"])) and int(v["age_seen"]) > 0:
		out["age_seen"] = int(v["age_seen"])


static func validate() -> Array:
	var out: Array = []
	var d := data()
	for k in ["challenges", "ghost", "ng_plus", "photo", "age_endings", "text"]:
		if not d.has(k):
			out.append("legacy_play.json has no %s" % k)
	if not out.is_empty():
		return out
	var known_mults := ["price_mult", "hunt_gold_mult", "hunt_xp_mult", "work_gold_mult", "disease_mult"]
	for id in rules():
		var r: Dictionary = rules()[id]
		for k in ["name", "say"]:
			if not r.has(k):
				out.append("challenge rule %s has no %s" % [id, k])
		for m in r.get("mult", {}):
			if m not in known_mults or float(r["mult"][m]) <= 0.0:
				out.append("challenge rule %s: bad multiplier %s" % [id, m])
	for kind in KINDS:
		var k: Dictionary = d["challenges"]["kinds"].get(kind, {})
		if k.is_empty():
			out.append("no challenge kind %s" % kind)
			continue
		for id in k["always"]:
			if not rules().has(id):
				out.append("challenge kind %s: unknown rule %s" % [kind, id])
	for c in d["ng_plus"]["trait_categories"]:
		if GameData.traits_in([c]).is_empty():
			out.append("ng_plus: no trait of category %s" % c)
	var p: Dictionary = d["photo"]
	if (p["backdrops"] as Dictionary).is_empty():
		out.append("photo: no backdrops")
	for ch in p["font"]:
		var rows: Array = p["font"][ch]
		if rows.size() != int(p["font_h"]) or rows.any(func(row): return str(row).length() != int(p["font_w"])):
			out.append("photo font %s: wrong size" % ch)
	for r in d["age_endings"]["rules"]:
		if str(r.get("stat", "")) not in ["legends", "battle_deaths", "gold_avg", "greatest_level", "motto"]:
			out.append("age ending rule: unknown stat %s" % str(r.get("stat", "")))
	return out
