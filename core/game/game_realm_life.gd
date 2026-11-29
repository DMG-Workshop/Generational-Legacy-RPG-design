## The life of a realm's arrival ground (roadmap item 23; data/world/realm_life.json). Through a lit realm gate the heir stands in a walled clearing
## (GameGates.arrival_cells). This module says what else is on that floor: the realm's wildlife (`wildlife`, which GameGates.arrival_creatures picks
## from), a warden who stands at a fixed cell and gives one small quest, and, for a quest of the `relic` kind, the thing lying at a far cell.
## A `kill` quest counts the kills made on that floor (`on_kill`, called by the sandbox after a won fight there); a `relic` quest is done by taking
## the relic (`take_relic`). Turning in pays gold and XP (scaled as the notice boards' are), an item and the flag `realm_quest_<realm>`.
## Only the family's doings are saved, inside the gates record (`GameDynasty.gates["realm"]`, written only once a quest is taken, so a family that has
## never gone through a realm gate saves exactly what it did): {realm: {state: "taken" | "done", progress}}. No die of the dynasty's is drawn
## (the relic's cell is a hash of the realm), the autopilot never goes through a gate, and nothing here is the rules of a life.
class_name GameRealmLife
extends RefCounted

const PATH := "res://data/world/realm_life.json"
const KEY := "realm"

static var _cache: Dictionary = {}


static func data() -> Dictionary:
	if _cache.is_empty():
		_cache = GameData.load_json(PATH)
	return _cache


static func setting(key: String) -> Variant:
	return data()["settings"][key]


static func text(key: String, vals: Dictionary = {}) -> String:
	return str(data()["text"][key]).format(vals)


## The realms that have a life (every realm a gate leads to), by id.
static func realms() -> Array:
	var out: Array = data()["realms"].keys()
	out.sort()
	return out


static func has(realm: String) -> bool:
	return data()["realms"].has(realm)


static func def(realm: String) -> Dictionary:
	return data()["realms"].get(realm, {})


## The creatures that stand on a realm's floor ([] for a realm with no life listed).
static func wildlife(realm: String) -> Array:
	return (def(realm).get("wildlife", []) as Array).duplicate()


static func warden(realm: String) -> Dictionary:
	return def(realm).get("warden", {})


static func quest(realm: String) -> Dictionary:
	return def(realm).get("quest", {})


## The cell the warden stands on.
static func warden_cell(realm: String) -> Vector2i:
	var a: Array = warden(realm).get("at", [0, 0])
	return Vector2i(int(a[0]), int(a[1]))


## The cell a relic lies on: a floor cell at least `relic_min_distance` from the way in, picked by a hash of the realm (the same every time), or
## (-1000, -1000) for a realm whose quest is not a relic's.
static func relic_cell(realm: String) -> Vector2i:
	if str(quest(realm).get("kind", "")) != "relic":
		return Vector2i(-1000, -1000)
	var cells := GameGates.arrival_cells(realm)
	var floors: Array = []
	for k in cells:
		if cells[k] == "floor":
			var c := GameInterior._parse(k)
			if Vector2(c).length() >= float(setting("relic_min_distance")) and c != warden_cell(realm):
				floors.append(c)
	floors.sort_custom(func(a, b): return a.y < b.y or (a.y == b.y and a.x < b.x))
	if floors.is_empty():
		return Vector2i(-1000, -1000)
	return floors[absi(hash(["realm relic", realm])) % floors.size()]


# ---------------------------------------------------------------- what the family has done

static func _all(d: GameDynasty) -> Dictionary:
	var v: Variant = d.gates.get(KEY, {})
	return v if typeof(v) == TYPE_DICTIONARY else {}


## {} for a quest not yet taken, else {state, progress}.
static func state_of(d: GameDynasty, realm: String) -> Dictionary:
	return (_all(d).get(realm, {}) as Dictionary).duplicate()


static func _put(d: GameDynasty, realm: String, st: Dictionary) -> void:
	var all := _all(d).duplicate(true)
	all[realm] = st
	d.gates[KEY] = all


static func goal(realm: String) -> int:
	return maxi(1, int(quest(realm).get("count", 1))) if str(quest(realm).get("kind", "")) == "kill" else 1


## "open" (not taken), "taken", "ready" (done, not yet turned in) or "done" (paid).
static func status(d: GameDynasty, realm: String) -> String:
	if quest(realm).is_empty():
		return ""
	var st := state_of(d, realm)
	if st.is_empty():
		return "open"
	if str(st.get("state")) == "done":
		return "done"
	return "ready" if int(st.get("progress", 0)) >= goal(realm) else "taken"


static func objective_text(realm: String) -> String:
	var q := quest(realm)
	if str(q.get("kind", "")) == "relic":
		return text("obj_relic", {"relic": str(q["relic"])})
	var names: Array = (q["targets"] as Array).map(func(t): return _creature_name(str(t)).to_lower())
	return text("obj_kill", {"goal": goal(realm), "names": GameMessages.text("life", "list_or").join(names)})


static func _creature_name(id: String) -> String:
	for c in GameData.creatures:
		if str(c["id"]) == id:
			return str(c["name"])
	return id


static func reward_gold(d: GameDynasty, realm: String) -> int:
	return int(round(float(quest(realm).get("gold", 0)) * GameData.enemy_scale(d.gen) * float(GameData.bal("quest_gold_mult")) * float(setting("gold_mult"))))


static func reward_xp(d: GameDynasty, realm: String) -> int:
	return int(round(float(quest(realm).get("xp", 0)) * GameData.xp_level_scale(d.heir.level) * float(GameData.bal("quest_xp_mult")) * float(setting("xp_mult"))))


static func flag_of(realm: String) -> String:
	return str(setting("flag_prefix")) + realm


# ---------------------------------------------------------------- the floor

## Whether a cell is the warden's, or beside it within `warden_reach`.
static func warden_near(realm: String, x: int, z: int) -> bool:
	return has(realm) and Vector2(float(x - warden_cell(realm).x), float(z - warden_cell(realm).y)).length() <= float(setting("warden_reach"))


## The relic within reach of a cell, while the quest is taken and the relic not yet lifted: its cell, or (-1000, -1000).
static func relic_near(d: GameDynasty, realm: String, x: int, z: int) -> Vector2i:
	var none := Vector2i(-1000, -1000)
	if not relic_on_floor(d, realm):
		return none
	var c := relic_cell(realm)
	return c if Vector2(float(x - c.x), float(z - c.y)).length() <= float(setting("relic_reach")) else none


## Whether the relic lies on the floor now: a relic quest that is taken and not yet done.
static func relic_on_floor(d: GameDynasty, realm: String) -> bool:
	if str(quest(realm).get("kind", "")) != "relic":
		return false
	var st := state_of(d, realm)
	return not st.is_empty() and str(st.get("state")) == "taken" and int(st.get("progress", 0)) < 1


## The hint the status line adds at a cell of a realm's floor ("" when there is nothing to say).
static func hint(d: GameDynasty, realm: String, x: int, z: int) -> String:
	if not has(realm):
		return ""
	if warden_near(realm, x, z):
		return text("near_warden", {"name": str(warden(realm)["name"])})
	if relic_near(d, realm, x, z).x > -1000:
		return text("near_relic", {"relic": str(quest(realm)["relic"])})
	return ""


## Use beside the warden: takes up the quest, tells how it goes, pays it, or thanks the heir. {ok, text}.
static func talk(d: GameDynasty, realm: String) -> Dictionary:
	if not has(realm):
		return {"ok": false, "text": ""}
	var w := warden(realm)
	var vals := {"name": str(w["name"]), "heir": d.heir.name, "realm": GameRealms.name_of(realm), "objective": objective_text(realm), "goal": goal(realm), "relic": str(quest(realm).get("relic", ""))}
	match status(d, realm):
		"open":
			_put(d, realm, {"state": "taken", "progress": 0})
			vals["ask"] = str(data()["text"]["ask"].get(realm, ""))
			var line := text("offer", vals)
			d._say(line)
			return {"ok": true, "text": line, "event": "taken"}
		"taken":
			var st := state_of(d, realm)
			vals["n"] = int(st.get("progress", 0))
			return {"ok": true, "text": text("progress_relic" if str(quest(realm)["kind"]) == "relic" else "progress", vals), "event": "progress"}
		"ready":
			return _pay(d, realm, vals)
	vals["thanks"] = str(data()["text"]["thanks"].get(realm, ""))
	return {"ok": true, "text": text("done", vals), "event": "done"}


static func _pay(d: GameDynasty, realm: String, vals: Dictionary) -> Dictionary:
	var q := quest(realm)
	var gold := reward_gold(d, realm)
	var xp := reward_xp(d, realm)
	d.heir.gold += gold
	var lines: Array = [text("ready", vals.merged({"gold": GameText.num(gold), "xp": GameText.num(xp)}))]
	if d.heir.gain_xp(xp) > 0:
		lines.append(GameMessages.text("life", "level_up_named", {"name": d.heir.name, "level": GameText.num(d.heir.level)}))
	if q.has("item"):
		lines.append(GameQuests._reward_item(d, str(q["item"])))
	_put(d, realm, {"state": "done", "progress": goal(realm)})
	var line := " ".join(lines)
	d._say(line)
	d.set_flag(flag_of(realm))   # last, so anything the flag completes reports after this
	return {"ok": true, "text": line, "event": "paid", "gold": gold, "xp": xp}


## A won fight on the floor: each creature killed counts for a taken `kill` quest it is a target of. Returns the lines to tell.
static func on_kill(d: GameDynasty, realm: String, creature_id: String) -> Array:
	var out: Array = []
	var q := quest(realm)
	if str(q.get("kind", "")) != "kill" or creature_id not in q.get("targets", []):
		return out
	var st := state_of(d, realm)
	if st.is_empty() or str(st.get("state")) != "taken" or int(st.get("progress", 0)) >= goal(realm):
		return out
	st["progress"] = int(st["progress"]) + 1
	_put(d, realm, st)
	if int(st["progress"]) >= goal(realm):
		out.append(text("quest_done_note", {"realm": GameRealms.name_of(realm), "name": str(warden(realm)["name"])}))
	else:
		out.append(text("kill_count", {"n": int(st["progress"]), "goal": goal(realm)}))
	return out


## Takes the relic the heir stands beside. {ok, text}.
static func take_relic(d: GameDynasty, realm: String, x: int, z: int) -> Dictionary:
	if relic_near(d, realm, x, z).x <= -1000:
		return {"ok": false, "text": text("relic_none")}
	_put(d, realm, {"state": "taken", "progress": 1})
	var line := text("relic_taken", {"heir": d.heir.name, "relic": str(quest(realm)["relic"])})
	var done := text("quest_done_note", {"realm": GameRealms.name_of(realm), "name": str(warden(realm)["name"])})
	d._say(line)
	return {"ok": true, "text": line + " " + done}


# ---------------------------------------------------------------- saving

## The record as it loads: only known realms, a state of "taken" or "done" and a whole progress within the quest's goal. {} for anything else.
static func load_state(v: Variant) -> Dictionary:
	var out := {}
	if typeof(v) != TYPE_DICTIONARY:
		return out
	for realm in v:
		var st: Variant = v[realm]
		if typeof(realm) != TYPE_STRING or not has(realm) or typeof(st) != TYPE_DICTIONARY:
			continue
		var s: Variant = st.get("state")
		var p: Variant = st.get("progress", 0)
		if typeof(s) != TYPE_STRING or s not in ["taken", "done"]:
			continue
		if typeof(p) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(p)):
			p = 0
		out[realm] = {"state": s, "progress": clampi(int(p), 0, goal(realm))}
		if s == "done":
			out[realm]["progress"] = goal(realm)
	return out


# ---------------------------------------------------------------- the data's own check

static func validate() -> Array:
	var bad: Array = []
	var dat := data()
	for k in ["settings", "realms", "text"]:
		if typeof(dat.get(k)) != TYPE_DICTIONARY:
			bad.append("realm_life.json has no '%s'" % k)
	if not bad.is_empty():
		return bad
	for k in ["contact_range", "warden_reach", "relic_reach", "relic_min_distance", "flag_prefix", "gold_mult", "xp_mult"]:
		if not dat["settings"].has(k):
			bad.append("realm_life.json: settings.%s is missing" % k)
	if not bad.is_empty():
		return bad
	for k in ["near_warden", "near_relic", "offer", "progress", "progress_relic", "ready", "done", "obj_kill", "obj_relic", "relic_taken", "relic_none", "kill_count", "quest_done_note"]:
		if not dat["text"].has(k):
			bad.append("realm_life.json: text '%s' is missing" % k)
	for realm in GameRealms.ids():
		if GameRealms.gateable(str(realm)) and not has(str(realm)):
			bad.append("realm_life.json: the realm '%s' has no life" % realm)
	var ids := {}
	for realm in dat["realms"]:
		if not GameRealms.gateable(str(realm)):
			bad.append("realm_life.json: '%s' is not a realm with a gate" % realm)
			continue
		var r: Dictionary = dat["realms"][realm]
		var wl: Array = r.get("wildlife", [])
		if wl.size() < 2:
			bad.append("realm_life.json: the realm '%s' needs at least 2 creatures" % realm)
		for c in wl:
			var cd := GameCombat.creature_def(str(c))
			if cd.is_empty():
				bad.append("realm_life.json: '%s' of '%s' is not a creature" % [c, realm])
			elif cd.get("boss", false) or cd.get("farm", false):
				bad.append("realm_life.json: '%s' of '%s' is a legend or a farm animal, not wildlife" % [c, realm])
			elif not GameBehaviour.params(str(c)).has("sight"):
				bad.append("realm_life.json: '%s' has no behaviour" % c)
		var w: Dictionary = r.get("warden", {})
		for k in ["name", "race", "class", "color", "at"]:
			if not w.has(k):
				bad.append("realm_life.json: the warden of '%s' has no %s" % [realm, k])
		if bad.size() > 0 and not w.has("at"):
			continue
		if not GameData.races.has(str(w["race"])):
			bad.append("realm_life.json: the warden of '%s' has no race '%s'" % [realm, w["race"]])
		var cells := GameGates.arrival_cells(str(realm))
		var wc := warden_cell(str(realm))
		if str(cells.get(GameInterior.key(wc.x, wc.y), "")) != "floor":
			bad.append("realm_life.json: the warden of '%s' does not stand on the floor" % realm)
		var q: Dictionary = r.get("quest", {})
		for k in ["id", "name", "kind", "gold", "xp"]:
			if not q.has(k):
				bad.append("realm_life.json: the quest of '%s' has no %s" % [realm, k])
		if not q.has("kind"):
			continue
		if str(q["id"]) in ids:
			bad.append("realm_life.json: the quest id '%s' repeats" % q["id"])
		ids[str(q["id"])] = true
		match str(q["kind"]):
			"kill":
				if int(q.get("count", 0)) < 1 or not q.has("targets"):
					bad.append("realm_life.json: the kill quest of '%s' needs a count and targets" % realm)
				else:
					for t in q["targets"]:
						if t not in wl:
							bad.append("realm_life.json: the quest of '%s' hunts '%s', who is not on its floor" % [realm, t])
			"relic":
				if str(q.get("relic", "")) == "":
					bad.append("realm_life.json: the relic quest of '%s' names no relic" % realm)
				elif relic_cell(str(realm)).x <= -1000:
					bad.append("realm_life.json: the relic of '%s' has nowhere to lie" % realm)
			_:
				bad.append("realm_life.json: the quest of '%s' is of the unknown kind '%s'" % [realm, q["kind"]])
		if float(q.get("gold", 0)) <= 0.0 or float(q.get("xp", 0)) <= 0.0:
			bad.append("realm_life.json: the quest of '%s' pays no gold or no XP" % realm)
		if q.has("item") and GameItems.item_def(str(q["item"])).is_empty():
			bad.append("realm_life.json: the quest of '%s' pays the unknown item '%s'" % [realm, q["item"]])
		if not dat["text"]["ask"].has(realm) or not dat["text"]["thanks"].has(realm):
			bad.append("realm_life.json: the warden of '%s' has no ask or thanks line" % realm)
	return bad
