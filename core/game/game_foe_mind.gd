## How a foe thinks in a fight (data/combat/minds.json): a chart of rules read from the top, once for what to do with its turn (`turns`) and
## once for whom to strike (`targets`); the first rule that fits, and whose chance comes up, is taken, and when none is it strikes whom it
## would have struck without a mind. The wild share a few minds by their nature (a slime has none, a wolf keeps to its pack's prey, a bandit
## knows a healer when it sees one); every legend has a chart of its own, and another when it is hurt. It knows only what it has seen: who
## hurt it, who mended whom, how often the heir stood behind their guard.
## In play as GameSignature is: only with `GameBattle.variety`, for a foe that was `give`n a mind as it was made. Its memory is the foe's
## `v.mind`, saved with the fight. Read with casts: a save may turn ints to floats, and the keys of what it remembers are text.
## Run: godot --headless --path . -s res://tests/test_game_foe_mind.gd
class_name GameFoeMind
extends RefCounted

const PATH := "res://data/combat/minds.json"
const TARGETS := ["finish", "grudge", "nemesis", "pack", "weakest", "healer", "caster", "strongest", "open", "unguarded", "heir"]
const TURNS := ["flee", "flask", "batter", "guard", "shelter", "avenge", "shake"]
const NOBODY := -3

static var _cache: Dictionary = {}


static func data() -> Dictionary:
	if _cache.is_empty():
		var v: Variant = GameData.load_json(PATH)
		_cache = v if typeof(v) == TYPE_DICTIONARY else {}
	return _cache


static func setting(key: String) -> float:
	return float(data()["settings"][key])


## The id of a creature's mind, "" for one that has none (the farm's animals).
static func of(creature: String) -> String:
	return str(data()["of"].get(creature, ""))


static func mind(id: String) -> Dictionary:
	return data()["minds"].get(id, {})


static func _m(e: Dictionary) -> Dictionary:
	return GameVariety._v(e).get("mind", {})


## The chart a foe thinks by now: its mind's, or that of the stage its health has brought it to.
static func chart(e: Dictionary) -> Dictionary:
	var m := _m(e)
	if m.is_empty():
		return {}
	var mi := mind(str(m["id"]))
	var stages: Array = mi.get("stages", [])
	var n := int(m.get("stage", 0))
	return stages[n - 1] if n > 0 and n <= stages.size() else mi


static func give(foe: Dictionary) -> void:
	var id := of(str(foe["id"]))
	if id == "" or bool(foe.get("fearful", false)):
		return
	var v := GameVariety._v(foe)
	v["mind"] = {"id": id, "stage": 0, "hurt": {}, "last": NOBODY, "heals": {}, "guard": 0, "hp": int(foe["hp"]), "lost": 0, "kin": 0, "t": -1, "went": NOBODY, "wait": {}, "used": {}, "told": {}, "held": 0, "run": -1}
	foe["v"] = v


# ---------------------------------------------------------------- what it sees

## A blow of the party's (by: -1 the heir, else a companion's place) took `n` of its health.
static func hurt(b: GameBattle, i: int, by: int, n: int) -> void:
	var m := _m(b.enemies[i])
	if m.is_empty() or n <= 0:
		return
	m["last"] = by
	m["hurt"][str(by)] = int(m["hurt"].get(str(by), 0)) + n


## One of the party mended somebody: every foe that has eyes for it remembers who.
static func healed(b: GameBattle, by: int) -> void:
	for j in b.living_enemies():
		var m := _m(b.enemies[j])
		if not m.is_empty():
			m["heals"][str(by)] = int(m["heals"].get(str(by), 0)) + 1


## The start of its turn, once a round: what the party did since its last one, and whether it is time for another chart.
static func note(b: GameBattle, i: int) -> void:
	var e: Dictionary = b.enemies[i]
	var m := _m(e)
	if m.is_empty() or int(m["t"]) == b.turn:
		return
	m["t"] = b.turn
	m["guard"] = mini(4, int(m["guard"]) + 1) if b.defending else maxi(0, int(m["guard"]) - 1)
	m["lost"] = maxi(0, int(m["hp"]) - int(e["hp"]))
	m["hp"] = int(e["hp"])
	var kin := b.living_enemies().size()
	m["fell"] = kin < int(m["kin"])
	m["kin"] = kin
	var stages: Array = mind(str(m["id"])).get("stages", [])
	while int(m["stage"]) < stages.size() and float(e["hp"]) <= float(stages[int(m["stage"])]["at"]) * float(e["max_hp"]):
		m["stage"] = int(m["stage"]) + 1
		_say(b, e, str(stages[int(m["stage"]) - 1]["say"]))


static func _say(b: GameBattle, e: Dictionary, line: String, who: String = "") -> void:
	if line != "":
		b._say(line.format({"name": e["name"], "who": who}))


# ---------------------------------------------------------------- whom to strike

## Whom it goes for: -1 the heir, a companion's place, or NOBODY when its chart leaves it to chance. A taunt was answered before this.
static func target(b: GameBattle, i: int) -> int:
	var e: Dictionary = b.enemies[i]
	var m := _m(e)
	if m.is_empty():
		return NOBODY
	if m.has("at_heir"):   # (a blow under the heir's guard)
		m.erase("at_heir")
		return -1
	var up := GameSignature._party(b)
	if up.size() < 2:
		return NOBODY
	for r in chart(e).get("targets", []):
		var who := _pick(b, i, m, r, up)
		if who == NOBODY or b.rng.randf() >= float(r["chance"]):
			continue
		m["went"] = who
		var do := str(r["do"])
		if not m["told"].has(do) and data()["text"].has(do):   # said the first time, so the player sees what it is after
			for j in b.enemies.size():   # (one of them speaks for all)
				if not _m(b.enemies[j]).is_empty():
					_m(b.enemies[j])["told"][do] = true
			_say(b, e, str(data()["text"][do]), b.unit(who).name)
		return who
	return NOBODY


static func _pick(b: GameBattle, i: int, m: Dictionary, r: Dictionary, up: Array) -> int:
	match str(r["do"]):
		"finish":
			var low := _least(up, func(w): return GameSignature._share(b, w))
			return low if GameSignature._share(b, low) < float(r["below"]) else NOBODY
		"weakest":
			return _least(up, func(w): return GameSignature._share(b, w))
		"grudge":
			return int(m["last"]) if int(m["last"]) in up else NOBODY
		"nemesis":
			var most := _least(up, func(w): return -float(m["hurt"].get(str(w), 0)))
			return most if m["hurt"].has(str(most)) else NOBODY
		"healer":
			var hand := _least(up, func(w): return -float(m["heals"].get(str(w), 0)))
			if m["heals"].has(str(hand)):
				return hand
			if bool(r.get("knows", false)):   # it can tell one by the look of them
				for w in up:
					if GameBattle.unit_skill_of(b.unit(w), "heal") >= 0:
						return w
			return NOBODY
		"caster":
			return _least(up, func(w): return -float(b.unit_numbers(w)["max_mp"]))
		"strongest":
			return _least(up, func(w): return -maxf(float(b.unit_numbers(w)["str"]), float(b.unit_numbers(w)["mag"])))
		"open":
			for w in up:
				if b.is_held(b.ref_of(w)) or b.has_status(b.ref_of(w), "vulnerable"):
					return w
			return NOBODY
		"unguarded":
			var bare := up.filter(func(w): return not GameSignature._guarding(b, w))
			return int(bare[b.rng.randi() % bare.size()]) if not bare.is_empty() and bare.size() < up.size() else NOBODY
		"heir":
			return -1
		"pack":   # whom another of the pack last went for
			for j in b.living_enemies():
				var went := int(_m(b.enemies[j]).get("went", NOBODY))
				if j != i and went in up:
					return went
			return _least(up, func(w): return GameSignature._share(b, w))
	return NOBODY


static func _least(up: Array, worth: Callable) -> int:
	var best := int(up[0])
	for w in up:
		if float(worth.call(w)) < float(worth.call(best)):
			best = int(w)
	return best


# ---------------------------------------------------------------- what to do with the turn

## Whether it keeps an announced move back because the party stands ready for it: once for each move, and only a mind with `patience`.
static func holds(b: GameBattle, i: int) -> bool:
	var e: Dictionary = b.enemies[i]
	var m := _m(e)
	if m.is_empty() or int(chart(e).get("patience", 0)) <= int(m["held"]):
		return false
	var up := GameSignature._party(b)
	var ready := up.filter(func(w): return GameSignature._guarding(b, w)).size()
	if not b.defending or ready * 2 < up.size():
		return false
	m["held"] = int(m["held"]) + 1
	_say(b, e, str(data()["text"]["holds"]))
	return true


## Goes down its chart. True when its turn went on what it chose; false when it goes on to its moves and its blow.
static func turn(b: GameBattle, i: int) -> bool:
	var e: Dictionary = b.enemies[i]
	var m := _m(e)
	if m.is_empty():
		return false
	if int(m["run"]) >= 0 and int(m["run"]) < b.turn:   # it looked for a way out last round, and nobody stopped it
		b.foe_runs(i)
		return true
	for r in chart(e).get("turns", []):
		var do := str(r["do"])
		if int(m["wait"].get(do, -1)) > b.turn or (r.has("uses") and int(m["used"].get(do, 0)) >= int(r["uses"])):
			continue
		if not _fits(b, i, m, r) or (r.has("chance") and b.rng.randf() >= float(r["chance"])):
			continue
		m["wait"][do] = b.turn + int(r.get("wait", 1))
		m["used"][do] = int(m["used"].get(do, 0)) + 1
		return _do(b, i, m, r)
	return false


static func _fits(b: GameBattle, i: int, m: Dictionary, r: Dictionary) -> bool:
	var e: Dictionary = b.enemies[i]
	if r.has("below") and float(e["hp"]) >= float(r["below"]) * float(e["max_hp"]):
		return false
	match str(r["do"]):
		"flee":
			return not GameVariety.is_great(e) and int(m["run"]) < 0
		"batter":
			return b.defending and int(m["guard"]) >= int(r["after"])
		"guard":
			return float(m["lost"]) >= float(r["lost"]) * float(e["max_hp"])
		"avenge":
			return bool(m.get("fell", false))
		"shelter":
			return _hurt_kin(b, i, float(r["kin_below"])) >= 0
		"shake":
			return _ills(b, i).size() >= int(r["ills"])
	return true


static func _do(b: GameBattle, i: int, m: Dictionary, r: Dictionary) -> bool:
	var e: Dictionary = b.enemies[i]
	var ref := b.enemy_ref(i)
	var do := str(r["do"])
	_say(b, e, str(data()["text"][do]), b.heir.name if do == "batter" else "")
	match do:
		"flee":
			m["run"] = b.turn
			return true
		"flask":
			GameSignature._heal(b, i, int(round(float(r["heal"]) * float(e["max_hp"]))))
			return true
		"batter":   # it has seen that guard before: this one blow is meant for it
			GameVariety._v(e)["now"] = float(r["mult"])
			m["at_heir"] = true
			return false
		"guard":
			b.events.append({"type": "guard_up", "index": i})
			b.apply_status(ref, "guarded", setting("guard"), 2)
			return true
		"shelter":
			b.apply_status(b.enemy_ref(_hurt_kin(b, i, float(r["kin_below"]))), "guarded", setting("shelter"), 2)
			return true
		"avenge":
			b.apply_status(ref, "empowered", setting("avenge"), 3)
			return false
		"shake":
			for id in _ills(b, i):
				b.remove_status(ref, id)
			return true
	return false


static func _hurt_kin(b: GameBattle, i: int, below: float) -> int:
	for j in b.living_enemies():
		var k: Dictionary = b.enemies[j]
		if j != i and float(k["hp"]) < below * float(k["max_hp"]) and not b.has_status(b.enemy_ref(j), "guarded"):
			return j
	return -1


static func _ills(b: GameBattle, i: int) -> Array:
	return b.status_list(b.enemy_ref(i)).filter(func(st): return bool(GameCombat.status_def(str(st["id"])).get("harmful", false))).map(func(st): return str(st["id"]))


# ---------------------------------------------------------------- the data's own check

static func _chart_problems(who: String, c: Dictionary) -> Array:
	var bad: Array = []
	for r in c.get("targets", []):
		if str(r.get("do", "")) not in TARGETS:
			bad.append("%s has the unknown target rule '%s'" % [who, r.get("do", "")])
		if float(r.get("chance", 0.0)) <= 0.0 or float(r.get("chance", 0.0)) > setting("surest"):
			bad.append("%s: the chance of '%s' must be above 0 and at most %s, or it could be led by the nose" % [who, r.get("do", ""), setting("surest")])
		if str(r.get("do", "")) == "finish" and (float(r.get("below", 0.0)) <= 0.0 or float(r.get("below", 0.0)) > 0.5):
			bad.append("%s: finish needs below, at most 0.5" % who)
	var needs := {"flee": ["below", "chance"], "flask": ["below", "heal", "uses"], "batter": ["after", "mult"], "guard": ["lost", "wait"], "shelter": ["kin_below", "wait"], "avenge": ["uses"], "shake": ["ills", "wait"]}
	for r in c.get("turns", []):
		var do := str(r.get("do", ""))
		if do not in TURNS:
			bad.append("%s has the unknown turn rule '%s'" % [who, do])
			continue
		for k in needs[do]:
			if float(r.get(k, 0.0)) <= 0.0:
				bad.append("%s: '%s' needs %s" % [who, do, k])
		if do == "batter" and float(r.get("mult", 0.0)) > 2.0:
			bad.append("%s: batter must not undo more than the guard (mult at most 2)" % who)
		if do == "flask" and float(r.get("heal", 0.0)) > 0.3:
			bad.append("%s: a flask heals at most 0.3" % who)
	return bad


static func validate() -> Array:
	var bad: Array = []
	var dat := data()
	for k in ["settings", "text", "minds", "of"]:
		if typeof(dat.get(k)) != TYPE_DICTIONARY:
			return ["minds.json has no '%s'" % k]
	for k in ["surest", "guard", "shelter", "avenge"]:
		if float(dat["settings"].get(k, 0.0)) <= 0.0 or float(dat["settings"].get(k, 0.0)) >= 1.0:
			bad.append("minds: settings.%s must be between 0 and 1" % k)
	for k in TURNS + ["holds"]:
		if not str(dat["text"].get(k, "")).contains("{name}"):
			bad.append("minds: text.%s needs a line with {name}" % k)
	for k in dat["text"]:
		if k in TARGETS and not (str(dat["text"][k]).contains("{name}") and str(dat["text"][k]).contains("{who}")):
			bad.append("minds: text.%s needs {name} and {who}" % k)
	var used := {}
	for c in GameData.creatures:
		var id := of(str(c["id"]))
		if id == "" and not bool(c.get("farm", false)):
			bad.append("minds: %s has no mind" % c["id"])
		elif id != "" and mind(id).is_empty():
			bad.append("minds: %s has the unknown mind '%s'" % [c["id"], id])
		if bool(c.get("boss", false)):
			if used.has(id):
				bad.append("minds: %s, a legend, thinks as %s does" % [c["id"], used[id]])
			if mind(id).get("stages", []).is_empty():
				bad.append("minds: %s, a legend, has no second chart (stages)" % c["id"])
		used[id] = c["id"]
	for id in dat["of"]:
		if GameCombat.creature_def(str(id)).is_empty():
			bad.append("minds: of names '%s', which is no creature" % id)
	var charts := {}
	for id in dat["minds"]:
		var mi: Dictionary = dat["minds"][id]
		if not used.has(id):
			bad.append("minds: nobody has the mind '%s'" % id)
		if str(mi.get("about", "")) == "":
			bad.append("minds: '%s' does not say what it is (about)" % id)
		bad.append_array(_chart_problems("minds: '%s'" % id, mi))
		var last := 1.0
		for s in mi.get("stages", []):
			if float(s.get("at", 0.0)) <= 0.0 or float(s.get("at", 0.0)) >= last:
				bad.append("minds: the stages of '%s' must fall from below 1 toward 0" % id)
			last = float(s.get("at", 0.0))
			if not str(s.get("say", "")).contains("{name}"):
				bad.append("minds: a stage of '%s' needs a line with {name} (say)" % id)
			bad.append_array(_chart_problems("minds: '%s' at %s" % [id, last], s))
		var same := JSON.stringify([mi.get("targets", []), mi.get("turns", []), mi.get("patience", 0), mi.get("stages", []).map(func(s): return [s.get("targets", []), s.get("turns", [])])])
		if charts.has(same):
			bad.append("minds: '%s' thinks just as '%s' does" % [id, charts[same]])
		charts[same] = id
	return bad
