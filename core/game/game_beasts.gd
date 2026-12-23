## Batch C1 of the roadmap (items 116-119; data/creatures/beasts.json, the Beasts panel ui/play/beasts_panel.gd):
##   116 creature personalities: a kept creature's temperament is a pure function of the seed and its id; once the player studies it
##       (saga.beasts.studied) it is shown and multiplies its work, guarding, price and fertility (mult, read by GameRanch and GameBreeding);
##   117 shows and races: a grown creature entered in a town (a fee) places on keyed dice weighted by its traits, mood and temperament;
##       prizes are gold and fame for its line (saga.beasts.fame), which raises the line's sale value;
##   118 a bonded familiar: one grown creature lends the heir a boon (GameHeir.familiar, runtime, synced by GameArts.sync); when the heir
##       dies it grieves (leaves, or its mood sinks) or, if a creature slew the heir, may take revenge (the killer's kind is marked and its
##       next hunt pays more);
##   119 wild migrations: which creature passes through which wilds place this season is a pure function of the seed, the year and the
##       season; hunting it there pays more, and its young are likelier found (this module's own after_battle).
## Everything lives in GameDynasty.saga["beasts"] (saved only when set) and starts from the panel; every roll is on keyed dice. A house
## that never uses it (the autopilot, the golden digests) keeps every number: each hook returns at once and every multiplier is exactly 1.
class_name GameBeasts
extends RefCounted

const PATH := "res://data/creatures/beasts.json"
const KEY := "beasts"
const MULT_KEYS := ["work_mult", "guard_mult", "value_mult", "fertility_mult"]

static var _cache: Dictionary = {}


static func data() -> Dictionary:
	if _cache.is_empty():
		_cache = GameData.load_json(PATH)
	return _cache


static func setting(block: String, key: String) -> Variant:
	return data()[block][key]


static func text(key: String, vals: Dictionary = {}) -> String:
	return str(data()["text"][key]).format(vals)


static func _dice(d: GameDynasty, parts: Array) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = hash([d.seed_value, "beasts"] + parts)
	return r


static func _busy(d: GameDynasty) -> bool:
	return d.state != "life" or d.battle != null or d.has_pending_event()


## The house's beasts state ({} when it has none). Never creates it.
static func state(d: GameDynasty) -> Dictionary:
	if d == null:
		return {}
	var v: Variant = d.saga.get(KEY, {})
	return v if typeof(v) == TYPE_DICTIONARY else {}


static func _part(d: GameDynasty, key: String) -> Dictionary:
	var v: Variant = state(d).get(key, {})
	return v if typeof(v) == TYPE_DICTIONARY else {}


## Writes one part of the state; an empty part is dropped, and an empty state leaves the saga as it was.
static func _put(d: GameDynasty, key: String, v: Dictionary) -> void:
	var s := state(d)
	if v.is_empty():
		s.erase(key)
	else:
		s[key] = v
	if s.is_empty():
		d.saga.erase(KEY)
	else:
		d.saga[KEY] = s


static func _species(e: Dictionary) -> String:
	var sp := str(e.get("species", ""))
	return str(GameCombat.creature_def(sp).get("name", sp)).to_lower()


static func _grown(e: Dictionary, block: String) -> bool:
	return str(e.get("stage", "")) in (data()[block]["stages"] as Array)


static func _season_key(d: GameDynasty) -> String:
	return "%d:%d" % [int(floor(d.world.year)), d.world.season_index()]


# ---------------------------------------------------------------- 116 temperaments

## The creature's temperament id: a weighted pick on dice keyed on the seed and its id. Pure, nothing saved.
static func temperament(d: GameDynasty, e: Dictionary) -> String:
	var t: Dictionary = data()["temperaments"]
	var ids: Array = t.keys()
	ids.sort()
	var total := 0.0
	for id in ids:
		total += float(t[id]["weight"])
	var roll := _dice(d, ["temper", int(e.get("id", 0))]).randf() * total
	for id in ids:
		roll -= float(t[id]["weight"])
		if roll < 0.0:
			return str(id)
	return str(ids.back())


static func temper_def(d: GameDynasty, e: Dictionary) -> Dictionary:
	return data()["temperaments"][temperament(d, e)]


static func studied(d: GameDynasty, e: Dictionary) -> bool:
	return _part(d, "studied").has(str(int(e.get("id", -1))))


static func study_error(d: GameDynasty, e: Dictionary) -> String:
	if _busy(d) or e.is_empty():
		return text("busy")
	if str(e.get("stage", "")) == "egg":
		return text("study_egg")
	return ""


## Learns a creature's temperament: from now on it is shown and in force. Returns {ok, message}.
static func study(d: GameDynasty, id: int) -> Dictionary:
	var e := GameRanch.find(d, id)
	var why := study_error(d, e)
	if why != "":
		return {"ok": false, "message": why}
	var s := _part(d, "studied")
	s[str(id)] = true
	_put(d, "studied", s)
	var t := temper_def(d, e)
	var line := text("studied", {"heir": d.heir.name, "name": str(e["name"]), "temper": t["name"], "about": str(t["about"]).capitalize()})
	d._say(line)
	return {"ok": true, "message": line}


## What this module does to one of a kept creature's numbers (MULT_KEYS): its studied temperament and its line's fame. Exactly 1.0
## for a house with no beasts state, a creature never studied (and a line with no fame), or no dynasty at all.
static func mult(d: GameDynasty, e: Dictionary, key: String) -> float:
	if d == null or not d.saga.has(KEY):
		return 1.0
	var m := 1.0
	if studied(d, e):
		m *= float(temper_def(d, e)["mults"].get(key, 1.0))
	if key == "value_mult":
		var f := fame(d, line_of(e))
		if f > 0:
			m *= 1.0 + float(setting("shows", "fame_value")) * float(mini(f, int(setting("shows", "fame_max"))))
	return m


# ---------------------------------------------------------------- 117 shows and races

## The line a creature carries fame for: its bred line, else its own name (its young will carry it).
static func line_of(e: Dictionary) -> String:
	var l := str(e.get("line", ""))
	return l if l != "" else str(e.get("name", ""))


static func fame(d: GameDynasty, line: String) -> int:
	return int(_part(d, "fame").get(line, 0))


static func show_fee(d: GameDynasty) -> int:
	return int(float(setting("shows", "fee")) * GameData.enemy_scale(d.gen))


static func show_error(d: GameDynasty, e: Dictionary, kind: String) -> String:
	if _busy(d) or e.is_empty() or not data()["shows"]["kinds"].has(kind):
		return text("busy")
	if d.world.location not in GameTown.towns():
		return text("show_town")
	if not _grown(e, "shows"):
		return text("show_grown")
	if str(_part(d, "entered").get(str(int(e["id"])), "")) == _season_key(d):
		return text("show_done", {"name": str(e["name"])})
	if d.heir.gold < show_fee(d):
		return text("show_gold")
	return ""


## The creature's standing before the dice: the base, its traits, its mood and (if studied) its temperament.
static func show_score(d: GameDynasty, e: Dictionary, kind: String) -> float:
	var s: Dictionary = data()["shows"]
	var k: Dictionary = s["kinds"][kind]
	var v := float(s["base"])
	for t in e.get("traits", []):
		v += float(k["trait_bonus"].get(str(t), 0.0))
	v += float(s["mood_weight"]) * float(e.get("mood", 0)) / float(GameRanch.setting("mood_max"))
	if str(e.get("stage", "")) == "elder":
		v *= float(k["elder"])
	if studied(d, e):
		v *= float(temper_def(d, e)[kind])
	return v


## Enters a grown creature in a town's show or race: pays the fee, places on keyed dice, pays the prize and fame. Returns {ok, message, place}.
static func enter(d: GameDynasty, id: int, kind: String) -> Dictionary:
	var e := GameRanch.find(d, id)
	var why := show_error(d, e, kind)
	if why != "":
		return {"ok": false, "message": why}
	var s: Dictionary = data()["shows"]
	var fee := show_fee(d)
	d.heir.gold -= fee
	var en := _part(d, "entered")
	en[str(id)] = _season_key(d)
	_put(d, "entered", en)
	var r := _dice(d, ["show", kind, id, _season_key(d), d.world.location])
	var score := show_score(d, e, kind) + float(s["luck"]) * r.randf()
	var town := str(GameWorld.place(d.world.location).get("name", d.world.location))
	var vals := {"name": str(e["name"]), "kind": s["kinds"][kind]["name"], "town": town, "fee": GameText.num(fee), "line": GameBreeding.line_label(e)}
	var line := text("show_unplaced", vals)
	var placed := 0
	for p in s["places"]:
		if score >= float(p["at"]):
			placed = int(p["place"])
			var gold := int(float(p["prize"]) * GameData.enemy_scale(d.gen))
			d.heir.gold += gold
			var fm := _part(d, "fame")
			fm[line_of(e)] = mini(int(fm.get(line_of(e), 0)) + int(p["fame"]), int(s["fame_max"]))
			_put(d, "fame", fm)
			vals.merge({"place": GameText.num(placed), "gold": GameText.num(gold), "fame": GameText.num(int(p["fame"]))})
			line = text("show_placed", vals)
			break
	d._say(line)
	return {"ok": true, "message": line, "place": placed}


# ---------------------------------------------------------------- 118 the familiar

static func familiar(d: GameDynasty) -> Dictionary:
	var f := _part(d, "familiar")
	if f.is_empty():
		return {}
	return GameRanch.find(d, int(f.get("id", -1)))


static func boon_stat(d: GameDynasty, e: Dictionary) -> String:
	return str(temper_def(d, e)["familiar_stat"])


## The boon the familiar lends the living heir: {stat: mult}, {} with none.
static func boon(d: GameDynasty) -> Dictionary:
	var e := familiar(d)
	if e.is_empty():
		return {}
	return {boon_stat(d, e): 1.0 + float(setting("familiar", "boon"))}


## What the familiar does to stat `s` (GameHeir.familiar, synced at runtime): exactly 1.0 without one.
static func familiar_mult(h: GameHeir, s: String) -> float:
	if h.familiar.is_empty():
		return 1.0
	return float(h.familiar.get(s, 1.0))


static func bond_error(d: GameDynasty, e: Dictionary) -> String:
	if _busy(d) or e.is_empty():
		return text("busy")
	if not _grown(e, "familiar"):
		return text("bond_grown")
	if int(_part(d, "familiar").get("id", -1)) == int(e["id"]):
		return text("bond_already")
	return ""


static func _stat_name(s: String) -> String:
	return str(data()["text"]["boon_stat"].get(s, s))


static func _pct() -> String:
	return GameText.num(int(round(float(setting("familiar", "boon")) * 100.0)))


## Bonds a grown creature to the heir, in place of any other. Returns {ok, message}.
static func bond(d: GameDynasty, id: int) -> Dictionary:
	var e := GameRanch.find(d, id)
	var why := bond_error(d, e)
	if why != "":
		return {"ok": false, "message": why}
	_put(d, "familiar", {"id": id, "gen": d.gen, "name": str(e["name"])})
	GameArts.sync(d)
	var line := text("bonded", {"heir": d.heir.name, "name": str(e["name"]), "pct": _pct(), "stat": _stat_name(boon_stat(d, e))})
	d._say(line)
	return {"ok": true, "message": line}


static func unbond(d: GameDynasty) -> Dictionary:
	var e := familiar(d)
	if _busy(d) or e.is_empty():
		return {"ok": false, "message": text("busy")}
	_put(d, "familiar", {})
	GameArts.sync(d)
	var line := text("unbonded", {"heir": d.heir.name, "name": str(e["name"])})
	d._say(line)
	return {"ok": true, "message": line}


static func revenge_gold(d: GameDynasty) -> int:
	return int(float(setting("familiar", "revenge_gold")) * GameData.enemy_scale(d.gen))


## The kinds marked for revenge: {creature id: {gen, heir}}.
static func revenge(d: GameDynasty) -> Dictionary:
	return _part(d, "revenge")


# ---------------------------------------------------------------- 119 migrations

## This season's migrations: [{creature, place, rare}], a pure function of the seed, the year and the season (and the Age's creatures).
static func migrations(d: GameDynasty) -> Array:
	var out: Array = []
	var season := str(d.world.season()["id"])
	var era := d.era_gen()
	var y := int(floor(d.world.year))
	for m in data()["migrations"]["migrants"]:
		if season not in (m["seasons"] as Array):
			continue
		var c := GameCombat.creature_def(str(m["creature"]))
		if c.is_empty() or int(c.get("min_gen", 1)) > era or era > int(c.get("max_gen", 1 << 30)):
			continue
		var r := _dice(d, ["migrate", y, season, str(m["creature"])])
		var roll := r.randf()
		var places: Array = m["places"]
		var place := str(places[r.randi() % places.size()])
		if bool(m["rare"]) and roll >= float(m.get("chance", 1.0)):
			continue
		out.append({"creature": str(m["creature"]), "place": place, "rare": bool(m["rare"])})
	return out


static func _hunted(d: GameDynasty) -> Array:
	var h := _part(d, "hunted")
	var v: Variant = h.get(_season_key(d), [])
	return v if typeof(v) == TYPE_ARRAY else []


## Why a migration cannot be hunted now ("" when it can). `met`: the heir stands beside it on the map (GameTraffic), which is where it passes.
static func hunt_error(d: GameDynasty, m: Dictionary, met: bool = false) -> String:
	if _busy(d):
		return text("busy")
	if not met and d.world.location != str(m["place"]):
		return text("migration_away", {"place": GameWorld.place(str(m["place"])).get("name", m["place"])})
	if str(m["creature"]) in _hunted(d):
		return text("migration_done")
	return ""


## Hunts a migration where it passes: a fight of the migrating creature (a herd, or one rare beast stronger than its kind).
static func hunt(d: GameDynasty, i: int, met: bool = false) -> Dictionary:
	var list := migrations(d)
	if i < 0 or i >= list.size():
		return {"ok": false, "message": text("busy")}
	var m: Dictionary = list[i]
	var why := hunt_error(d, m, met)
	if why != "":
		return {"ok": false, "message": why}
	var g: Dictionary = data()["migrations"]
	var ids: Array = []
	for n in (1 if bool(m["rare"]) else int(g["herd_foes"])):
		ids.append(str(m["creature"]))
	if d.start_encounter(ids, str(m["place"]), float(g["rare_level" if bool(m["rare"]) else "herd_level"])) == null:
		return {"ok": false, "message": text("busy")}
	var h := {_season_key(d): _hunted(d) + [str(m["creature"])]}   # only this season is kept
	_put(d, "hunted", h)
	var s := state(d)
	s["fight"] = {"kind": "migration", "creature": str(m["creature"]), "place": str(m["place"]), "rare": bool(m["rare"])}
	d.saga[KEY] = s
	return {"ok": true, "message": ""}


# ---------------------------------------------------------------- hooks

## Re-reads the familiar onto the living heir (GameArts.sync calls it). {} with none.
static func sync(d: GameDynasty) -> void:
	if d.heir != null:
		d.heir.familiar = boon(d)


## A kept creature has left the roster (sold, freed, slaughtered, taken by raiders): what this module held about it goes too.
static func forget(d: GameDynasty, id: int) -> void:
	if not d.saga.has(KEY):
		return
	var k := str(id)
	for part in ["studied", "entered"]:
		var p := _part(d, part)
		if p.has(k):
			p.erase(k)
			_put(d, part, p)
	if int(_part(d, "familiar").get("id", -1)) == id:
		_put(d, "familiar", {})
	GameArts.sync(d)


## The battle screen has settled a fight: a migration hunt pays more and may leave young beside the dead (this module's own dice), and
## a win over a kind marked for revenge pays the house. Returns the lines told. Nothing at all for a house with no beasts state.
static func after_battle(d: GameDynasty, result: String, enemies: Array) -> Array:
	var out: Array = []
	if not d.saga.has(KEY):
		return out
	var s := state(d)
	var fv: Variant = s.get("fight", {})
	var f: Dictionary = fv if typeof(fv) == TYPE_DICTIONARY else {}
	s.erase("fight")
	if s.is_empty():
		d.saga.erase(KEY)
	var won := result == "victory" and d.state == "life" and d.heir != null
	if won and str(f.get("kind", "")) == "migration":
		var g: Dictionary = data()["migrations"]
		var sp := str(f["creature"])
		var gold := int(float(g["rare_gold" if bool(f.get("rare", false)) else "herd_gold"]) * GameData.enemy_scale(d.gen))
		d.heir.gold += gold
		out.append(text("migration_won", {"creature": d._creature_name(sp), "gold": GameText.num(gold)}))
		var r := _dice(d, ["migrant_young", sp, str(f.get("place", "")), d.total_hunts])
		if r.randf() < minf(1.0, GameFinding.chance(d.heir, sp) * float(g["find_mult"])):
			if GameRoster.full(d):
				out.append(GameFinding.text("full", {"parent": d._creature_name(sp).to_lower()}))
			else:
				var nr := RandomNumberGenerator.new()
				nr.seed = r.randi()
				var e := GameRoster.add(d, sp, GameInheritance.random_name(nr))
				if not e.is_empty():
					GameFinding._found(d)
					out.append(GameFinding.text(str(e["born"]), {"parent": d._creature_name(sp).to_lower(), "h": d.heir.name, "young": e["young"], "name": e["name"]}))
	if won:
		var rv := revenge(d)
		for en in enemies:
			var id := str(en.get("id", ""))
			if rv.has(id) and not bool(en.get("fled", false)):
				var rv_heir: String = str(rv[id].get("heir", "")) if typeof(rv[id]) == TYPE_DICTIONARY else ""
				var gold2 := revenge_gold(d)
				d.heir.gold += gold2
				rv.erase(id)
				_put(d, "revenge", rv)
				out.append(text("revenge_paid", {"foe": d._creature_name(id).to_lower(), "heir": str(rv_heir), "gold": GameText.num(gold2)}))
	for l in out:
		d._say(l)
	return out


## Each pass of years: a familiar or a studied creature that is gone from the roster (old age, wandered off) is forgotten.
static func on_years(d: GameDynasty, years: float, msgs: Array) -> void:
	if not d.saga.has(KEY) or years <= 0.0:
		return
	var f := _part(d, "familiar")
	if not f.is_empty() and familiar(d).is_empty():
		var line := text("familiar_lost", {"name": str(f.get("name", "")), "heir": d.heir.name if d.heir != null else ""})
		_put(d, "familiar", {})
		msgs.append(line)
		d._say(line)
	for part in ["studied", "entered"]:
		var p := _part(d, part)
		for k in p.keys():
			if GameRanch.find(d, int(str(k))).is_empty():
				p.erase(k)
		_put(d, part, p)
	GameArts.sync(d)


## The heir has died and the next takes over: the familiar grieves, or avenges a heir slain by a creature. The bond ends.
static func on_succession(d: GameDynasty, msgs: Array) -> void:
	var e := familiar(d)
	if e.is_empty():
		if not _part(d, "familiar").is_empty():
			_put(d, "familiar", {})
		return
	var g: Dictionary = data()["familiar"]
	var dead := str(d.last_death.get("name", ""))
	var r := _dice(d, ["grief", int(e["id"]), d.gen])
	var vals := {"name": str(e["name"]), "heir": dead}
	var line: String
	if str(d.last_death.get("cause", "")) == "slain in battle" and d.killer_id != "" and r.randf() < float(g["revenge_chance"]):
		var rv := revenge(d)
		rv[d.killer_id] = {"gen": d.gen, "heir": dead}
		_put(d, "revenge", rv)
		vals["foe"] = d._creature_name(d.killer_id).to_lower()
		line = text("revenge", vals)
	elif r.randf() < float(g["leave_chance"]):
		line = text("grief_leaves", vals)
		d.roster.erase(e)
		forget(d, int(e["id"]))
	else:
		e["mood"] = maxi(1, int(e["mood"]) - int(g["grief_mood"]))
		line = text("grief_mood", vals)
	_put(d, "familiar", {})
	GameArts.sync(d)
	msgs.append(line)
	d._say(line)


# ---------------------------------------------------------------- saving

static func _int_keys(v: Variant, ok_value: Callable) -> Dictionary:
	var out := {}
	if typeof(v) != TYPE_DICTIONARY:
		return out
	for k in v:
		if str(k).is_valid_int() and ok_value.call(v[k]):
			out[str(int(str(k)))] = v[k]
	return out


static func load_into(v: Dictionary, out: Dictionary) -> void:
	var b: Variant = v.get(KEY)
	if typeof(b) != TYPE_DICTIONARY:
		return
	var s := {}
	var st := _int_keys(b.get("studied"), func(x): return typeof(x) == TYPE_BOOL and x)
	if not st.is_empty():
		s["studied"] = st
	var en := _int_keys(b.get("entered"), func(x): return typeof(x) == TYPE_STRING)
	if not en.is_empty():
		s["entered"] = en
	var fm: Variant = b.get("fame")
	if typeof(fm) == TYPE_DICTIONARY:
		var clean := {}
		for k in fm:
			if typeof(fm[k]) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(fm[k])) and int(fm[k]) > 0:
				clean[str(k)] = mini(int(fm[k]), int(setting("shows", "fame_max")))
		if not clean.is_empty():
			s["fame"] = clean
	var f: Variant = b.get("familiar")
	if typeof(f) == TYPE_DICTIONARY and typeof(f.get("id")) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(f["id"])):
		s["familiar"] = {"id": int(f["id"]), "gen": GameSaga._i(f.get("gen"), 1), "name": str(f.get("name", ""))}
	var rv: Variant = b.get("revenge")
	if typeof(rv) == TYPE_DICTIONARY:
		var clean2 := {}
		for k in rv:
			var mark: Variant = rv[k]
			if not GameCombat.creature_def(str(k)).is_empty() and typeof(mark) == TYPE_DICTIONARY and typeof(mark.get("heir")) == TYPE_STRING:
				clean2[str(k)] = {"gen": GameSaga._i(mark.get("gen"), 1), "heir": str(mark["heir"])}
		if not clean2.is_empty():
			s["revenge"] = clean2
	var h: Variant = b.get("hunted")
	if typeof(h) == TYPE_DICTIONARY:
		for k in h:
			if typeof(h[k]) == TYPE_ARRAY:
				var list: Array = (h[k] as Array).filter(func(x): return typeof(x) == TYPE_STRING)
				if not list.is_empty():
					s["hunted"] = {str(k): list}
	var fi: Variant = b.get("fight")
	if typeof(fi) == TYPE_DICTIONARY and str(fi.get("kind", "")) == "migration" and typeof(fi.get("creature")) == TYPE_STRING:
		s["fight"] = {"kind": "migration", "creature": str(fi["creature"]), "place": str(fi.get("place", "")), "rare": typeof(fi.get("rare")) == TYPE_BOOL and fi["rare"]}
	if not s.is_empty():
		out[KEY] = s


static func validate() -> Array:
	var out: Array = []
	var d := data()
	for k in ["temperaments", "shows", "familiar", "migrations", "text"]:
		if not d.has(k):
			out.append("beasts.json has no %s" % k)
	if not out.is_empty():
		return out
	for id in d["temperaments"]:
		var t: Dictionary = d["temperaments"][id]
		if float(t.get("weight", 0)) <= 0.0:
			out.append("temperament %s needs a positive weight" % id)
		for k in t.get("mults", {}):
			if k not in MULT_KEYS or float(t["mults"][k]) <= 0.0:
				out.append("temperament %s: bad multiplier %s" % [id, k])
		if str(t.get("familiar_stat", "")) not in GameHeir.STATS:
			out.append("temperament %s: unknown familiar stat" % id)
		for kind in d["shows"]["kinds"]:
			if float(t.get(kind, 0.0)) <= 0.0:
				out.append("temperament %s needs a positive %s" % [id, kind])
	for kind in d["shows"]["kinds"]:
		for t in d["shows"]["kinds"][kind]["trait_bonus"]:
			if not GameBreeding.data()["traits"].has(str(t)):
				out.append("show %s: unknown trait %s" % [kind, t])
	var last := 99.0
	for p in d["shows"]["places"]:
		if float(p["at"]) >= last:
			out.append("show places must fall")
		last = float(p["at"])
	for st in d["shows"]["stages"] + d["familiar"]["stages"]:
		if str(st) not in GameRanch.STAGES:
			out.append("unknown stage %s" % st)
	var seasons: Array = GameData.world["seasons"].map(func(x): return str(x["id"]))
	var wilds: Array = []
	for p in GameData.world["locations"]:
		if str(p.get("type", "")) == "wilds":
			wilds.append(str(p["id"]))
	for m in d["migrations"]["migrants"]:
		var c := GameCombat.creature_def(str(m["creature"]))
		if c.is_empty() or GameBirth.born(str(m["creature"])) == "none" or bool(c.get("farm", false)) or bool(c.get("boss", false)):
			out.append("migrant %s must be a wild creature that is born" % m["creature"])
		for s in m["seasons"]:
			if str(s) not in seasons:
				out.append("migrant %s: unknown season %s" % [m["creature"], s])
		if (m["places"] as Array).is_empty():
			out.append("migrant %s has no place" % m["creature"])
		for p in m["places"]:
			if str(p) not in wilds:
				out.append("migrant %s: %s is not a wilds place" % [m["creature"], p])
	return out
