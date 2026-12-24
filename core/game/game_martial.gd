## Batch A of the roadmap's sixty (items 80 and 100-107; data/combat/martial.json):
##   80 the full ageing curve: a house switch; heirs are weaker young, stronger in their prime and slower but wiser old (stat_mult);
##   100 formations: the party's layout before a fight, changing what it deals and takes (GameBattle._dealt_mult/_taken_mult);
##   101 cunning legends: the hunt board's legend fights with its phases and tells (GameVariety), as an open-world legend does;
##   102 scouting before a hunt: spring an ambush (the foes start vulnerable) or walk into one (the heir starts slowed);
##   103 duels of honour in a town: a stake, rules (first blood, the yield, to the death), three exchanges on keyed dice;
##   104 sieges: a house built up may be besieged; man the walls (a fight) or pay; left a year, a breach;
##   105 the bounty board: three named targets each year, harder than their kind, for gold;
##   106 the arena: five tiers of fights in a town with a barracks; the house's champion is remembered;
##   107 weapon mastery: victories (the battle screen asks) teach the house a weapon kind, a little more damage, half kept by the next heir.
## All of it lives in GameDynasty.saga (saved only when set) and starts from a choice on a screen; every roll is on keyed dice. A house
## with none of it (and the autopilot, and the golden digests) plays exactly as before: each hook returns at once, multiplies by 1.
class_name GameMartial
extends RefCounted

const PATH := "res://data/combat/martial.json"

static var _cache: Dictionary = {}


static func data() -> Dictionary:
	if _cache.is_empty():
		_cache = GameData.load_json(PATH)
	return _cache


static func text(key: String, vals: Dictionary = {}) -> String:
	return GameText.fill(str(data()["text"][key]), vals)


static func _dice(d: GameDynasty, parts: Array) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = hash([d.seed_value, "martial"] + parts)
	return r


static func _busy(d: GameDynasty) -> bool:
	return d.state != "life" or d.battle != null or d.has_pending_event()


static func _on(d: GameDynasty, key: String) -> bool:
	return typeof(d.saga.get(key)) == TYPE_BOOL and bool(d.saga[key])


static func _switch(d: GameDynasty, key: String, on: bool) -> void:
	if on:
		d.saga[key] = true
	else:
		d.saga.erase(key)
	GameArts.sync(d)


# ---------------------------------------------------------------- 80 the ageing curve

static func set_ageing(d: GameDynasty, on: bool) -> void:
	_switch(d, "ageing", on)


static func stage(h: GameHeir) -> Dictionary:
	var f := h.age / maxf(1.0, h.lifespan)
	var st: Array = data()["ageing"]["stages"]
	for s in st:
		if f < float(s["until"]):
			return s
	return st.back()


## What the curve does to stat `s` of a heir of a house that lives by it (GameHeir.ageing, synced at runtime): 1.0 otherwise.
static func stat_mult(h: GameHeir, s: String) -> float:
	if not h.ageing:
		return 1.0
	return 1.0 + float(stage(h).get("stats", {}).get(s, 0.0))


# ---------------------------------------------------------------- 100 formations, 101 cunning, 102 scouting

static func formation(d: GameDynasty) -> Dictionary:
	return data()["formations"].get(str(d.saga.get("formation", "")), {})


static func set_formation(d: GameDynasty, id: String) -> String:
	if data()["formations"].has(id):
		d.saga["formation"] = id
		return text("formation_set", {"name": data()["formations"][id]["name"]})
	d.saga.erase("formation")
	return text("formation_cleared")


static func set_cunning(d: GameDynasty, on: bool) -> void:
	_switch(d, "cunning", on)


static func set_scouting(d: GameDynasty, on: bool) -> void:
	_switch(d, "scouting", on)


static func scout_chance(h: GameHeir) -> float:
	var s: Dictionary = data()["scouting"]
	return clampf(float(s["base"]) + float(s["per_agi"]) * h.stat("agi") / maxf(1.0, GameData.heir_scale(h.gen)) + float(s["class_bonus"].get(h.class_id, 0.0)), 0.0, float(s["max"]))


## A fight begins (GameDynasty._begin_battle): the formation is laid on the battle, and a hunt the heir scouted begins with an ambush,
## one way or the other. Returns at once for a house with none of it.
static func on_battle(d: GameDynasty, b: GameBattle, kind: String) -> void:
	if d.saga.is_empty():
		return
	var f := formation(d)
	if not f.is_empty() and not b.allies.is_empty():
		b.formation = {"taken": float(f["party_taken"]), "dealt": float(f["party_dealt"])}
	if kind == "hunt" and _on(d, "scouting"):
		var s: Dictionary = data()["scouting"]
		var r := _dice(d, ["scout", d.total_hunts, d.heir.id, int(d.world.year)])
		if r.randf() < scout_chance(d.heir):
			var st: Dictionary = s["ambush_status"]
			for i in b.enemies.size():
				b.apply_status(GameBattle.enemy_ref(i), str(st["id"]), float(st["potency"]), int(st["turns"]), "heir")
			b._say(text("ambush", {"heir": d.heir.name}))
		else:
			var st2: Dictionary = s["ambushed_status"]
			b.apply_status("heir", str(st2["id"]), float(st2["potency"]), int(st2["turns"]), "")
			b._say(text("ambushed", {"heir": d.heir.name}))


# ---------------------------------------------------------------- 103 duels

static func duel_error(d: GameDynasty, rule: String) -> String:
	if _busy(d) or not data()["duels"]["rules"].has(rule):
		return text("busy")
	if d.world.location not in GameTown.towns() or d.heir.gold < stake(d, rule):
		return text("duel_town")
	return ""


static func stake(d: GameDynasty, rule: String) -> int:
	return int(float(data()["duels"]["stake_gold"]) * float(data()["duels"]["rules"].get(rule, {}).get("stake", 1.0)) * GameData.enemy_scale(d.gen))


static func duellist(d: GameDynasty) -> String:
	var names: Array = data()["duels"]["names"]
	return str(names[_dice(d, ["duellist", d.gen, int(d.world.year)]).randi() % names.size()])


## A duel by `rule`: three exchanges on keyed dice, the heir's chance by their level against the generation. Returns {ok, message, won}.
static func duel(d: GameDynasty, rule: String) -> Dictionary:
	var why := duel_error(d, rule)
	if why != "":
		return {"ok": false, "message": why}
	var r: Dictionary = data()["duels"]["rules"][rule]
	var foe := duellist(d)
	var dice := _dice(d, ["duel", rule, d.gen, int(d.world.year), int(d.heir.battles_won), d.heir.gold])
	var p := clampf(0.5 + 0.03 * float(d.heir.level - d.gen * 2), 0.2, 0.85)
	var mine := 0
	var lines: Array = []
	for i in int(data()["duels"]["rounds"]):
		var hit := dice.randf() < p
		mine += 1 if hit else 0
		lines.append(text("duel_exchange", {"who": d.heir.name if hit else foe}))
	var won := mine * 2 > int(data()["duels"]["rounds"])
	var gold := stake(d, rule)
	if won:
		d.heir.gold += gold
		d._add_echo("glory", "duel", text("duel_echo", {"heir": d.heir.name}), float(data()["duels"]["echo"]))
		lines.append(text("duel_won", {"heir": d.heir.name, "foe": foe, "rule": r["name"], "gold": GameText.num(gold)}))
	else:
		d.heir.gold -= gold
		lines.append(text("duel_lost", {"heir": d.heir.name, "foe": foe, "rule": r["name"], "gold": GameText.num(gold)}))
		if dice.randf() < float(r["injury"]):
			d.heir.hp = 1
			lines.append_array(GameLife.after_battle(d, "victory"))
	for l in lines:
		d._say(l)
	var last := str(lines.back())
	if not won and float(r["risk"]) > 0.0 and dice.randf() < float(r["risk"]):
		last = text("duel_killed", {"heir": d.heir.name, "foe": foe})
		d._say(last)
		d.killer_id = ""
		d._die("slain in battle")
	return {"ok": true, "message": last, "won": won}


# ---------------------------------------------------------------- 104 sieges

static func siege(d: GameDynasty) -> Dictionary:
	var v: Variant = d.saga.get("siege", {})
	return v if typeof(v) == TYPE_DICTIONARY else {}


## Why no army may come against the house in year `y`, as the War Room's line ("" when one may): a new house has
## `grace_gens` generations of grace, an heir faces at most `per_heir` sieges, and `rest_years` pass after each.
static func siege_why_not(d: GameDynasty, y: int) -> String:
	var s: Dictionary = data()["sieges"]
	if d.gen <= int(s["grace_gens"]):
		return text("siege_grace", {"n": GameText.num(int(s["grace_gens"]) + 1)})
	if _house_levels(d) < int(s["min_house"]):
		return text("siege_none", {"n": GameText.num(int(s["min_house"]))})
	var last := last_siege(d)
	if not last.is_empty():
		if int(last["gen"]) == d.gen and int(last["count"]) >= int(s["per_heir"]):
			return text("siege_once", {"heir": d.heir.name})
		var left := int(last["year"]) + int(s["rest_years"]) - y
		if left > 0:
			return text("siege_rest", {"n": GameText.num(left)})
	return ""


## When the last army came: {year, gen, count} (count: sieges this generation), or {} before the first.
static func last_siege(d: GameDynasty) -> Dictionary:
	var v: Variant = d.saga.get("siege_last", {})
	return v if typeof(v) == TYPE_DICTIONARY else {}


static func _house_levels(d: GameDynasty) -> int:
	var n := 0
	for k in d.house:
		n += int(d.house[k])
	return n


static func pay_cost(d: GameDynasty) -> int:
	return int(float(d.heir.gold) * float(data()["sieges"]["pay_share"]) * GameSaga.mult(d, "loss_mult"))   # a guard captain (GameEstate) cuts it


static func defend(d: GameDynasty) -> Dictionary:
	if siege(d).is_empty() or _busy(d):
		return {"ok": false, "message": text("busy")}
	var ids: Array = []
	for i in int(siege(d)["foes"]):
		ids.append(GameSaga.era_foe(d))
	if d.start_encounter(ids, "", 1.0) == null:
		return {"ok": false, "message": text("busy")}
	d.saga["fight"] = {"kind": "siege"}
	return {"ok": true, "message": ""}


static func pay_off(d: GameDynasty) -> Dictionary:
	if siege(d).is_empty() or _busy(d):
		return {"ok": false, "message": text("busy")}
	var gold := pay_cost(d)
	d.heir.gold -= gold
	d.saga.erase("siege")
	var line := text("siege_paid", {"heir": d.heir.name, "gold": GameText.num(gold)})
	d._say(line)
	return {"ok": true, "message": line}


static func _breach(d: GameDynasty, msgs: Array) -> void:
	var s: Dictionary = data()["sieges"]
	var gold := int(float(d.heir.gold) * float(s["breach_share"]) * GameSaga.mult(d, "loss_mult") * GameRaids.spared(d))   # the house's own defence saves some (GameRaids)
	d.heir.gold -= gold
	var keys: Array = d.built.keys()
	keys.sort()
	for i in mini(int(s["breach_hits"]), keys.size()):
		var p := str(keys[i]).split(",")
		GameRepair.hurt(d, int(p[0]), int(p[1]), int(p[2]))
	d.saga.erase("siege")
	msgs.append(text("siege_breach", {"gold": GameText.num(gold)}))


# ---------------------------------------------------------------- 105 bounties

## This year's bounties: [{i, foe, name, mult, gold, done}]. Pure (keyed on the seed and the year).
static func bounties(d: GameDynasty) -> Array:
	var b: Dictionary = data()["bounties"]
	var y := int(floor(d.world.year))
	var all: Variant = d.saga.get("bounties", {})
	var done: Array = all.get(str(y), []) if typeof(all) == TYPE_DICTIONARY else []
	var out: Array = []
	for i in int(b["count"]):
		var r := _dice(d, ["bounty", y, i])
		var foe := str(b["foes"][r.randi() % (b["foes"] as Array).size()])
		var eps: Array = b["epithets"]
		var lm: Array = b["level_mult"]
		var gr: Array = b["reward"]
		out.append({"i": i, "foe": foe, "name": "%s %s" % [d._creature_name(foe), eps[r.randi() % eps.size()]], "mult": snappedf(r.randf_range(float(lm[0]), float(lm[1])), 0.01),
			"gold": int(float(r.randi_range(int(gr[0]), int(gr[1]))) * GameData.enemy_scale(d.gen)), "done": i in done})
	return out


static func take_bounty(d: GameDynasty, i: int) -> Dictionary:
	var list := bounties(d)
	if _busy(d) or i < 0 or i >= list.size() or bool(list[i]["done"]):
		return {"ok": false, "message": text("busy")}
	var b: Dictionary = list[i]
	if d.start_encounter([b["foe"]], "", float(b["mult"])) == null:
		return {"ok": false, "message": text("busy")}
	d.saga["fight"] = {"kind": "bounty", "i": i, "year": int(floor(d.world.year)), "gold": int(b["gold"]), "name": str(b["name"])}
	return {"ok": true, "message": ""}


# ---------------------------------------------------------------- 106 the arena

static func arena_tier(d: GameDynasty) -> int:
	var a: Variant = d.saga.get("arena", {})
	return int(a.get("tier", 0)) if typeof(a) == TYPE_DICTIONARY else 0


static func arena_error(d: GameDynasty) -> String:
	if _busy(d):
		return text("busy")
	if not d.world.has_service(str(data()["arena"]["service"])):
		return text("arena_none")
	return ""


static func fight_arena(d: GameDynasty) -> Dictionary:
	var why := arena_error(d)
	if why != "":
		return {"ok": false, "message": why}
	var a: Dictionary = data()["arena"]
	var t := mini(arena_tier(d), int(a["tiers"]) - 1)
	var ids: Array = []
	for i in int(a["foes_per_tier"][t]):
		ids.append(GameSaga.era_foe(d))
	if d.start_encounter(ids, "", float(a["level_mult"][t])) == null:
		return {"ok": false, "message": text("busy")}
	d.saga["fight"] = {"kind": "arena", "tier": t}
	return {"ok": true, "message": ""}


# ---------------------------------------------------------------- 107 weapon mastery

static func mastery(d: GameDynasty) -> Dictionary:
	var v: Variant = d.saga.get("mastery", {})
	return v if typeof(v) == TYPE_DICTIONARY else {}


## The heir's damage with the weapon they hold, from the house's mastery of its kind (GameHeir.mastery, synced at runtime): 1.0 with none.
static func mastery_mult(h: GameHeir) -> float:
	if h.mastery.is_empty():
		return 1.0
	var kind := GameFeats.weapon_kind(GameFeats.held_weapon(h))
	return 1.0 + float(data()["mastery"]["per_point"]) * float(h.mastery.get(kind, 0))


# ---------------------------------------------------------------- hooks

## The battle screen has settled a fight: the saga's own fights (a siege, a bounty, the arena) have their outcome, and a victory
## teaches the house the weapon in hand. Returns the lines told.
static func after_battle(d: GameDynasty, result: String) -> Array:
	var out: Array = []
	var won := result == "victory"
	var fv: Variant = d.saga.get("fight", {})
	var f: Dictionary = fv if typeof(fv) == TYPE_DICTIONARY else {}
	var alive := d.state == "life" and d.heir != null
	match str(f.get("kind", "")):
		"siege":
			d.saga.erase("fight")
			if won:
				var gold := int(float(data()["sieges"]["hold_gold"]) * GameData.enemy_scale(d.gen))
				if alive:
					d.heir.gold += gold
					d._add_echo("glory", "siege", text("siege_echo", {"heir": d.heir.name}), float(data()["sieges"]["hold_echo"]))
				d.saga.erase("siege")
				out.append(text("siege_held", {"gold": GameText.num(gold)}))
			elif alive:
				_breach(d, out)
		"bounty":
			d.saga.erase("fight")
			if won and alive:
				d.heir.gold += int(f["gold"])
				var all: Variant = d.saga.get("bounties", {})
				var y := str(int(f["year"]))
				var done: Array = all.get(y, []) if typeof(all) == TYPE_DICTIONARY else []
				done.append(int(f["i"]))
				d.saga["bounties"] = {y: done}
				out.append(text("bounty_paid", {"heir": d.heir.name, "name": f["name"], "gold": GameText.num(int(f["gold"]))}))
		"arena":
			d.saga.erase("fight")
			var a: Dictionary = data()["arena"]
			if won and alive:
				var t := int(f["tier"]) + 1
				var gold := int(float(a["purse"]) * float(t) * GameData.enemy_scale(d.gen))
				d.heir.gold += gold
				var sv: Variant = d.saga.get("arena", {})
				var st: Dictionary = sv if typeof(sv) == TYPE_DICTIONARY else {}
				st["tier"] = maxi(int(st.get("tier", 0)), t)
				out.append(text("arena_won", {"heir": d.heir.name, "tier": GameText.num(t), "gold": GameText.num(gold)}))
				if t >= int(a["tiers"]) and not st.has("champion"):
					st["champion"] = d.gen
					d._add_echo("glory", "arena", text("arena_echo", {"heir": d.heir.name}), float(a["champion_echo"]))
					out.append(text("arena_champion_now", {"heir": d.heir.name}))
				d.saga["arena"] = st
			elif alive:
				out.append(text("arena_lost", {"heir": d.heir.name}))
	if won and alive:
		var kind := GameFeats.weapon_kind(GameFeats.held_weapon(d.heir))
		if kind != "":
			var m := mastery(d)
			m[kind] = mini(int(data()["mastery"]["max"]), int(m.get(kind, 0)) + int(data()["mastery"]["per_win"]))
			d.saga["mastery"] = m
			GameArts.sync(d)
			out.append(text("mastery_gain", {"heir": d.heir.name, "kind": kind, "n": GameText.num(int(m[kind]))}))
	for l in out:
		d._say(l)
	return out


## Each whole year once the saga has begun: a house built up may be besieged; a siege left a whole year breaches the walls.
static func on_years(d: GameDynasty, years: float, msgs: Array) -> void:
	if d.saga.is_empty() or d.state != "life" or d.heir == null or years <= 0.0 or GameCreative.safe(d):   # a creative safe house is never besieged
		return
	var s: Dictionary = data()["sieges"]
	var told: Array = []
	var end := d.world.year
	for y in range(int(floor(end - years)) + 1, int(floor(end)) + 1):
		if not siege(d).is_empty():
			# a siege gives the house a whole year to answer, and never breaches while its own fight is on
			var fv: Variant = d.saga.get("fight", {})
			var fighting := typeof(fv) == TYPE_DICTIONARY and str(fv.get("kind", "")) == "siege"
			if int(siege(d)["year"]) + 1 < y and not fighting:
				_breach(d, told)
			continue
		if siege_why_not(d, y) == "" and _dice(d, ["siege", y]).randf() < float(s["yearly"]):
			var last := last_siege(d)
			d.saga["siege"] = {"year": y, "foes": int(s["foes"])}
			d.saga["siege_last"] = {"year": y, "gen": d.gen, "count": (int(last["count"]) if int(last.get("gen", -1)) == d.gen else 0) + 1}
			told.append(text("siege_begins"))
	for m in told:
		msgs.append(m)
		d._say(m)


## The new heir takes over: the house keeps a share of its mastery; a siege does not outlive the heir it came for.
static func on_succession(d: GameDynasty) -> void:
	d.saga.erase("siege")
	var m := mastery(d)
	if m.is_empty():
		return
	for k in m.keys():
		m[k] = int(floor(float(m[k]) * float(data()["mastery"]["carry"])))
		if int(m[k]) <= 0:
			m.erase(k)
	if m.is_empty():
		d.saga.erase("mastery")


static func load_into(v: Dictionary, out: Dictionary) -> void:
	for k in ["ageing", "cunning", "scouting"]:
		if typeof(v.get(k)) == TYPE_BOOL and v[k]:
			out[k] = true
	if typeof(v.get("formation")) == TYPE_STRING and data()["formations"].has(v["formation"]):
		out["formation"] = v["formation"]
	var s: Variant = v.get("siege")
	if typeof(s) == TYPE_DICTIONARY and typeof(s.get("year")) in [TYPE_INT, TYPE_FLOAT]:
		out["siege"] = {"year": int(s["year"]), "foes": clampi(GameSaga._i(s.get("foes"), 3), 1, 6)}
	var sl: Variant = v.get("siege_last")
	if typeof(sl) == TYPE_DICTIONARY and typeof(sl.get("year")) in [TYPE_INT, TYPE_FLOAT] and typeof(sl.get("gen")) in [TYPE_INT, TYPE_FLOAT]:
		out["siege_last"] = {"year": int(sl["year"]), "gen": maxi(1, int(sl["gen"])), "count": maxi(1, GameSaga._i(sl.get("count"), 1))}
	var b: Variant = v.get("bounties")
	if typeof(b) == TYPE_DICTIONARY:
		for y in b:
			if typeof(b[y]) == TYPE_ARRAY:
				out["bounties"] = {str(y): (b[y] as Array).filter(func(x): return typeof(x) in [TYPE_INT, TYPE_FLOAT]).map(func(x): return int(x))}
	var a: Variant = v.get("arena")
	if typeof(a) == TYPE_DICTIONARY:
		var st := {"tier": clampi(GameSaga._i(a.get("tier"), 0), 0, int(data()["arena"]["tiers"]))}
		if typeof(a.get("champion")) in [TYPE_INT, TYPE_FLOAT]:
			st["champion"] = int(a["champion"])
		out["arena"] = st
	var m: Variant = v.get("mastery")
	if typeof(m) == TYPE_DICTIONARY:
		var clean := {}
		for k in m:
			if typeof(m[k]) in [TYPE_INT, TYPE_FLOAT] and int(m[k]) > 0:
				clean[str(k)] = mini(int(m[k]), int(data()["mastery"]["max"]))
		if not clean.is_empty():
			out["mastery"] = clean
	var f: Variant = v.get("fight")
	if typeof(f) == TYPE_DICTIONARY and str(f.get("kind", "")) in ["siege", "bounty", "arena"]:
		out["fight"] = f.duplicate()


static func validate() -> Array:
	var out: Array = []
	var d := data()
	for k in ["ageing", "formations", "scouting", "duels", "sieges", "bounties", "arena", "mastery", "text"]:
		if not d.has(k):
			out.append("martial.json has no %s" % k)
	if not out.is_empty():
		return out
	var last := 0.0
	for s in d["ageing"]["stages"]:
		if float(s["until"]) <= last:
			out.append("ageing stages must rise")
		last = float(s["until"])
		for st in s.get("stats", {}):
			if st not in GameHeir.STATS:
				out.append("ageing stage %s: unknown stat %s" % [s["id"], st])
	var sg: Dictionary = d["sieges"]
	if float(sg.get("yearly", 0)) <= 0.0 or float(sg.get("yearly", 0)) > 1.0:
		out.append("sieges: yearly is a chance above 0, at most 1")
	if int(sg.get("grace_gens", -1)) < 1:
		out.append("sieges: a new house needs grace_gens of 1 or more")
	if int(sg.get("rest_years", -1)) < 0 or int(sg.get("per_heir", 0)) < 1:
		out.append("sieges: rest_years is 0 or more and per_heir 1 or more")
	for f in d["formations"].values():
		if float(f["party_taken"]) <= 0.0 or float(f["party_dealt"]) <= 0.0:
			out.append("a formation needs positive multipliers")
	for k in ["ambush_status", "ambushed_status"]:
		if GameCombat.status_def(str(d["scouting"][k]["id"])).is_empty():
			out.append("scouting %s: unknown status" % k)
	for id in d["bounties"]["foes"]:
		if not GameData.creatures.any(func(c): return str(c["id"]) == str(id)):
			out.append("bounty foe %s is not a creature" % str(id))
	var a: Dictionary = d["arena"]
	if (a["foes_per_tier"] as Array).size() != int(a["tiers"]) or (a["level_mult"] as Array).size() != int(a["tiers"]):
		out.append("the arena needs foes and a level for every tier")
	return out
