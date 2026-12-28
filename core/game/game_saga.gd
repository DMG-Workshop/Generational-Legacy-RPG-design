## The house's saga in the world (roadmap items 88-97; data/world/saga.json):
##   88 a nemesis line: the foe that slew an heir, sworn on the death panel, grows each generation, raids now and then and can be faced;
##   89 the Long Blade, a quest of three stages each finished by a different heir, hung on the family wall as an heirloom;
##   90 a stolen heirloom, taken from the wall and recovered by a fight where word says it went;
##   91 prophecies from an oracle, judged at death (kept: an echo; defied: the next heir's fate is softened);
##   92 the ruins of the old seat, from the second Age on, explored a year at a time and reclaimed;
##   93 towns the family invests in grow into cities, with lower prices there, and slip back if neglected;
##   94 a plague that walks the roads between the towns, cured for gold and potions or profited from;
##   95 wars the family can join while one rages, fighting for a side, sharing the spoils and changing who holds a town;
##   96 offices: mayor or guildmaster for a term, with taxes set low (the town grows) or high (the office pays);
##   97 a patron god whose boon needs a tithe and whose jealousy a rival shrine wakes.
## Everything begins with a choice on a screen (the Saga panel, the death panel); every roll is on dice keyed on the seed; the state is
## `GameDynasty.saga`, saved only when set. `mult` (asked through GameWorldEvents.mult) and `faction_points` (a reason in
## GameFactions.reasons) are exactly 1 and 0 for a house with none, so the autopilot and the golden digests do not move.
class_name GameSaga
extends RefCounted

const PATH := "res://data/world/saga.json"
const KEYS := ["nemesis", "quest", "stolen", "prophecy", "defied", "ruins", "towns", "plague", "war", "holds", "office", "god", "deeds", "fight"]

static var _cache: Dictionary = {}


static func data() -> Dictionary:
	if _cache.is_empty():
		_cache = GameData.load_json(PATH)
	return _cache


static func setting(key: String) -> Variant:
	return data()["settings"][key]


static func text(key: String, vals: Dictionary = {}) -> String:
	return str(data()["text"][key]).format(vals)


static func _dice(d: GameDynasty, parts: Array) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = hash([d.seed_value, "saga"] + parts)
	return r


## Whether the saga has begun for this house (the yearly rolls wait until it has).
static func active(d: GameDynasty) -> bool:
	for k in KEYS:
		if d.saga.has(k):
			return true
	return false


static func _part(d: GameDynasty, key: String) -> Dictionary:
	var v: Variant = d.saga.get(key, {})
	return v if typeof(v) == TYPE_DICTIONARY else {}


static func _place_name(id: String) -> String:
	return str(GameWorld.place(id).get("name", id))


static func _busy(d: GameDynasty) -> bool:
	return d.state != "life" or d.battle != null or d.has_pending_event()


## A foe of the Age for the saga's fights: the first of `foes` whose window holds the generation of the Age.
static func era_foe(d: GameDynasty) -> String:
	var era := d.era_gen()
	var pick := ""
	for id in data()["foes"]:
		for c in GameData.creatures:
			if str(c["id"]) == str(id) and int(c.get("min_gen", 1)) <= era and era <= int(c.get("max_gen", 1 << 30)):
				pick = str(id)
	return pick if pick != "" else str(data()["foes"][0])


## Starts one of the saga's fights; `kind` is remembered so the battle screen's after_battle knows what was won.
static func _fight(d: GameDynasty, ids: Array, mult: float, kind: String, extra: Dictionary = {}) -> Dictionary:
	if d.start_encounter(ids, "", mult) == null:
		return {"ok": false, "message": text("busy")}
	var f := {"kind": kind}
	f.merge(extra)
	d.saga["fight"] = f
	return {"ok": true, "message": ""}


# ---------------------------------------------------------------- 88 nemesis

## Whether the dead heir's killer may be sworn the nemesis (the death panel asks).
static func can_name_nemesis(d: GameDynasty) -> bool:
	return d.state == "succession" and str(d.last_death.get("cause", "")) == "slain in battle" and d.killer_id != "" and _part(d, "nemesis").is_empty()


static func name_nemesis(d: GameDynasty) -> Dictionary:
	if not can_name_nemesis(d):
		return {"ok": false, "message": text("busy")}
	var r := _dice(d, ["nemesis", d.killer_id, d.gen])
	var eps: Array = data()["epithets"]
	var name := "%s %s" % [d._creature_name(d.killer_id), str(eps[r.randi() % eps.size()])]
	d.saga["nemesis"] = {"creature": d.killer_id, "name": name, "since": d.gen, "wins": 0}
	var line := text("nemesis_sworn", {"house": d.dynasty_name, "name": name})
	d._say(line)
	return {"ok": true, "message": line}


static func nemesis_mult(d: GameDynasty) -> float:
	var n := _part(d, "nemesis")
	if n.is_empty():
		return 1.0
	return 1.0 + float(setting("nemesis_growth")) * float(d.gen - int(n["since"])) + float(setting("nemesis_defeat_growth")) * float(n["wins"])


static func face_nemesis(d: GameDynasty) -> Dictionary:
	var n := _part(d, "nemesis")
	if n.is_empty() or _busy(d):
		return {"ok": false, "message": text("busy")}
	return _fight(d, [n["creature"]], nemesis_mult(d), "nemesis")


# ---------------------------------------------------------------- 89 the Long Blade

static func quest_stages() -> Array:
	return data()["long_quest"]["stages"]


static func _stage_words(i: int) -> String:
	var s: Dictionary = quest_stages()[i]
	return str(s["words"]).format({"n": GameText.num(int(s.get("n", 0)))})


static func start_quest(d: GameDynasty) -> Dictionary:
	if d.saga.has("quest") or _busy(d):
		return {"ok": false, "message": text("busy")}
	d.saga["quest"] = {"stage": 0, "gens": []}
	var line := text("quest_begun", {"house": d.dynasty_name})
	d._say(line)
	return {"ok": true, "message": line}


## Why this heir cannot finish the next stage, "" when they can.
static func stage_error(d: GameDynasty) -> String:
	var q := _part(d, "quest")
	if q.is_empty() or int(q["stage"]) >= quest_stages().size() or _busy(d):
		return text("busy")
	if d.gen in q["gens"]:
		return text("quest_same_heir")
	var i := int(q["stage"])
	var s: Dictionary = quest_stages()[i]
	var ok := false
	match str(s["kind"]):
		"gold":
			ok = d.heir.gold >= int(s["n"])
		"legend":
			ok = d.slain_bosses.values().any(func(g): return int(g) == d.gen)
		"level":
			ok = d.heir.level >= int(s["n"])
	return "" if ok else text("quest_not_yet", {"words": _stage_words(i)})


static func finish_stage(d: GameDynasty) -> Dictionary:
	var why := stage_error(d)
	if why != "":
		return {"ok": false, "message": why}
	var q := _part(d, "quest")
	var i := int(q["stage"])
	var s: Dictionary = quest_stages()[i]
	if str(s["kind"]) == "gold":
		d.heir.gold -= int(s["n"])
	(q["gens"] as Array).append(d.gen)
	q["stage"] = i + 1
	var line := text("quest_done_stage", {"heir": d.heir.name, "words": _stage_words(i)})
	if int(q["stage"]) >= quest_stages().size():
		d.heirlooms.append({"name": str(data()["long_quest"]["name"]), "boss": "three lifetimes", "gen": d.gen})
		d.heir.heirloom_bonus = d.heirloom_bonus()
		line += " " + text("quest_finished")
	d._say(line)
	return {"ok": true, "message": line}


static func quest_line(d: GameDynasty) -> String:
	var q := _part(d, "quest")
	if q.is_empty():
		return text("quest_none")
	if int(q["stage"]) >= quest_stages().size():
		return text("quest_complete")
	return text("quest_stage", {"i": GameText.num(int(q["stage"]) + 1), "n": GameText.num(quest_stages().size()), "words": _stage_words(int(q["stage"]))})


# ---------------------------------------------------------------- 90 the stolen heirloom

static func stolen(d: GameDynasty) -> Dictionary:
	return _part(d, "stolen")


static func _steal(d: GameDynasty, y: int, msgs: Array) -> void:
	if d.heirlooms.is_empty() or d.saga.has("stolen"):
		return
	var r := _dice(d, ["theft", y])
	if r.randf() >= float(setting("theft_yearly")):
		return
	var i := r.randi() % d.heirlooms.size()
	var h: Dictionary = d.heirlooms[i]
	d.heirlooms.remove_at(i)
	d.heir.heirloom_bonus = d.heirloom_bonus()
	var places: Array = GameData.world["locations"].filter(func(p): return str(p.get("type", "")) != "town").map(func(p): return str(p["id"]))
	var place := str(places[r.randi() % places.size()])
	d.saga["stolen"] = {"heirloom": h, "place": place, "gen": d.gen}
	msgs.append(text("heirloom_stolen", {"name": h.get("name", "?"), "place": _place_name(place)}))


static func recover_error(d: GameDynasty) -> String:
	var s := stolen(d)
	if s.is_empty() or _busy(d):
		return text("busy")
	if d.world.location != str(s["place"]):
		return text("heirloom_there", {"place": _place_name(str(s["place"]))})
	return ""


static func recover(d: GameDynasty) -> Dictionary:
	var why := recover_error(d)
	if why != "":
		return {"ok": false, "message": why}
	var ids: Array = []
	for i in int(setting("recover_foes")):
		ids.append(era_foe(d))
	return _fight(d, ids, 1.0, "heirloom")


# ---------------------------------------------------------------- 91 prophecy

static func prophecy_error(d: GameDynasty) -> String:
	if _busy(d):
		return text("busy")
	if int(_part(d, "prophecy").get("gen", -1)) == d.gen:
		return text("prophecy_one")
	if d.heir.gold < int(setting("prophecy_cost")):
		return text("prophecy_gold", {"gold": GameText.num(int(setting("prophecy_cost")))})
	return ""


static func consult(d: GameDynasty) -> Dictionary:
	var why := prophecy_error(d)
	if why != "":
		return {"ok": false, "message": why}
	d.heir.gold -= int(setting("prophecy_cost"))
	var list: Array = data()["prophecies"]
	var p: Dictionary = list[_dice(d, ["prophecy", d.heir.id]).randi() % list.size()]
	var words := str(p["words"]).format({"heir": d.heir.name, "n": GameText.num(int(p.get("n", 0)))})
	d.saga["prophecy"] = {"id": str(p["id"]), "words": words, "gen": d.gen}
	var line := text("prophecy_told", {"words": words})
	d._say(line)
	return {"ok": true, "message": line}


static func _prophecy_def(id: String) -> Dictionary:
	for p in data()["prophecies"]:
		if str(p["id"]) == id:
			return p
	return {}


static func _judge_prophecy(d: GameDynasty, rec: Dictionary, msgs: Array) -> void:
	var p := _part(d, "prophecy")
	if p.is_empty() or int(p["gen"]) != int(rec.get("gen", -1)):
		return
	var def := _prophecy_def(str(p["id"]))
	var kept := false
	match str(def.get("test", "")):
		"slain":
			kept = str(rec.get("cause", "")) == "slain in battle"
		"old_age":
			kept = str(rec.get("cause", "")) == "old age"
		"level":
			kept = int(rec.get("level", 0)) >= int(def.get("n", 0))
		"children":
			kept = (rec.get("children", []) as Array).size() >= int(def.get("n", 0))
		"legend":
			kept = d.slain_bosses.values().any(func(g): return int(g) == int(rec.get("gen", -1)))
	var who := str(rec.get("name", "")).get_slice(" ", 0)
	if kept:
		msgs.append(text("prophecy_kept", {"words": p["words"]}))
		d._add_echo("prophecy", str(p["id"]), text("prophecy_echo", {"name": who}), float(setting("prophecy_echo")))
	else:
		msgs.append(text("prophecy_defied", {"name": who}))
		d.saga["defied"] = d.gen
	d.saga.erase("prophecy")


# ---------------------------------------------------------------- 92 ruins of the old seat

static func ruins_open(d: GameDynasty) -> bool:
	return d.age_number() >= int(setting("ruins_from_age"))


static func ruins_state(d: GameDynasty) -> Dictionary:
	var r := _part(d, "ruins")
	if r.is_empty() or int(r.get("age", 0)) != d.age_number():
		return {"age": d.age_number(), "n": 0, "reclaimed": false}
	return r


static func explore_error(d: GameDynasty) -> String:
	if not ruins_open(d):
		return text("ruins_none", {"n": GameText.num(int(setting("ruins_from_age")))})
	if _busy(d):
		return text("busy")
	if bool(ruins_state(d)["reclaimed"]):
		return text("ruins_done")
	return ""


## A year in the ruins: gold, or a fight with what stirs there; the last exploration reclaims the seat.
static func explore(d: GameDynasty) -> Dictionary:
	var why := explore_error(d)
	if why != "":
		return {"ok": false, "message": why}
	var st := ruins_state(d)
	var r := _dice(d, ["ruins", d.age_number(), int(st["n"])])
	st["n"] = int(st["n"]) + 1
	d.saga["ruins"] = st
	var lines: Array = []
	if int(st["n"]) >= int(setting("ruins_reclaim")):
		st["reclaimed"] = true
		lines.append(text("ruins_reclaimed", {"house": d.dynasty_name}))
		d._add_echo("glory", "ruins", text("ruins_echo", {"heir": d.heir.name}), float(setting("ruins_echo")))
	elif r.randf() < float(setting("ruins_fight_chance")):
		d._say(text("ruins_fight"))
		return _fight(d, ["skeleton" if era_foe(d) == "bandit" else era_foe(d)], 1.0, "ruins")
	else:
		var g: Array = setting("ruins_gold")
		var gold := int(float(r.randi_range(int(g[0]), int(g[1]))) * GameData.enemy_scale(d.gen))
		d.heir.gold += gold
		lines.append(text("ruins_gold", {"heir": d.heir.name, "gold": GameText.num(gold)}))
	d.pass_time(1.0, lines)
	return {"ok": true, "message": lines[0]}


# ---------------------------------------------------------------- 93 towns that grow

static func town_points(d: GameDynasty, town: String) -> float:
	return float(_part(d, "towns").get(town, 0.0))


static func town_level(d: GameDynasty, town: String) -> int:
	var lv := 0
	var lvls: Array = setting("prosper_levels")
	for i in lvls.size():
		if town_points(d, town) >= float(lvls[i]):
			lv = i
	return lv


static func invest_error(d: GameDynasty) -> String:
	if _busy(d):
		return text("busy")
	if d.world.location not in GameTown.towns():
		return text("invest_town")
	if d.heir.gold < int(setting("invest_gold")):
		return text("invest_gold", {"gold": GameText.num(int(setting("invest_gold")))})
	return ""


static func invest(d: GameDynasty) -> Dictionary:
	var why := invest_error(d)
	if why != "":
		return {"ok": false, "message": why}
	d.heir.gold -= int(setting("invest_gold"))
	_add_points(d, d.world.location, float(setting("invest_points")))
	var line := text("invested", {"heir": d.heir.name, "town": _place_name(d.world.location), "level": text("town_level_%d" % town_level(d, d.world.location))})
	d._say(line)
	return {"ok": true, "message": line}


static func _add_points(d: GameDynasty, town: String, n: float) -> void:
	var t := _part(d, "towns")
	t[town] = clampf(float(t.get(town, 0.0)) + n, 0.0, 1000.0)
	if float(t[town]) <= 0.0:
		t.erase(town)
	if t.is_empty():
		d.saga.erase("towns")
	else:
		d.saga["towns"] = t


static func town_lines(d: GameDynasty) -> Array:
	var out: Array = []
	for t in GameTown.towns():
		out.append(text("town_line", {"town": _place_name(t), "level": text("town_level_%d" % town_level(d, t)), "points": GameText.num(int(town_points(d, t))),
			"here": text("town_here") if d.world.location == t else ""}))
	return out


# ---------------------------------------------------------------- 94 plague

static func plague(d: GameDynasty) -> Dictionary:
	return _part(d, "plague")


static func _plague_year(d: GameDynasty, y: int, msgs: Array) -> void:
	var p := plague(d)
	var r := _dice(d, ["plague", y])
	if p.is_empty():
		if r.randf() < float(setting("plague_yearly")):
			var towns := GameTown.towns()
			var t := str(towns[r.randi() % towns.size()])
			d.saga["plague"] = {t: int(setting("plague_years"))}
			msgs.append(text("plague_begins", {"town": _place_name(t)}))
		return
	for t in p.keys():
		for road in data()["plague_roads"]:
			if t in road:
				var other := str(road[0] if road[1] == t else road[1])
				if not p.has(other) and r.randf() < float(setting("plague_spread")):
					p[other] = int(setting("plague_years"))
					msgs.append(text("plague_spreads", {"town": _place_name(other)}))
	for t in p.keys():
		p[t] = int(p[t]) - 1
		if int(p[t]) <= 0:
			p.erase(t)
			msgs.append(text("plague_ends", {"town": _place_name(t)}))
	if p.is_empty():
		d.saga.erase("plague")


static func cure_error(d: GameDynasty, town: String) -> String:
	if _busy(d) or not plague(d).has(town) or d.world.location != town or d.heir.gold < int(setting("cure_gold")) or d.heir.potions < int(setting("cure_potions")):
		return text("cure_cannot", {"gold": GameText.num(int(setting("cure_gold"))), "potions": GameText.num(int(setting("cure_potions")))})
	return ""


static func cure(d: GameDynasty, town: String) -> Dictionary:
	var why := cure_error(d, town)
	if why != "":
		return {"ok": false, "message": why}
	d.heir.gold -= int(setting("cure_gold"))
	d.heir.potions -= int(setting("cure_potions"))
	plague(d).erase(town)
	if plague(d).is_empty():
		d.saga.erase("plague")
	_deed(d, "church", float(setting("deed_points")), text("deed_cure"))
	var line := text("cured", {"heir": d.heir.name, "town": _place_name(town)})
	d._say(line)
	GameTownMemory.note(d, town, "cured")
	return {"ok": true, "message": line}


static func profit(d: GameDynasty, town: String) -> Dictionary:
	if _busy(d) or not plague(d).has(town) or d.world.location != town:
		return {"ok": false, "message": text("busy")}
	var gold := int(float(setting("profit_gold")) * GameData.enemy_scale(d.gen))
	d.heir.gold += gold
	_deed(d, "church", -float(setting("deed_points")), text("deed_profit"))
	var line := text("profited", {"heir": d.heir.name, "town": _place_name(town), "gold": GameText.num(gold)})
	d._say(line)
	GameTownMemory.note(d, town, "profited")
	return {"ok": true, "message": line}


# ---------------------------------------------------------------- deeds the factions remember

static func _deed(d: GameDynasty, faction: String, points: float, say: String) -> void:
	if not GameFactions.has(faction):
		return
	if typeof(d.saga.get("deeds")) != TYPE_ARRAY:
		d.saga["deeds"] = []
	(d.saga["deeds"] as Array).append({"faction": faction, "points": points, "gen": d.gen, "say": say})
	while (d.saga["deeds"] as Array).size() > 20:
		(d.saga["deeds"] as Array).pop_front()


## What the saga's deeds add to a faction's standing: [{points, n, say}] for GameFactions.reasons; none for a house with none.
static func faction_reasons(d: GameDynasty, faction: String) -> Array:
	var out: Array = []
	for e in d.saga.get("deeds", []):
		if str(e["faction"]) != faction:
			continue
		var w := clampf(1.0 - float(d.gen - int(e["gen"])) / float(setting("deed_memory_gens")), 0.0, 1.0)
		if w > 0.0:
			out.append({"points": float(e["points"]) * w, "n": 0, "say": str(e["say"])})
	return out


# ---------------------------------------------------------------- 95 war

static func war_open(d: GameDynasty) -> bool:
	return GameWorldEvents.active(d) == "war"


static func _side(id: String) -> Dictionary:
	for s in data()["war_sides"]:
		if str(s["id"]) == id:
			return s
	return {}


static func join_war(d: GameDynasty, side: String) -> Dictionary:
	if not war_open(d) or d.saga.has("war") or _side(side).is_empty() or _busy(d):
		return {"ok": false, "message": text("busy")}
	d.saga["war"] = {"side": side, "points": 0, "began": int(d.world_event.get("began", 0))}
	var line := text("war_joined", {"house": d.dynasty_name, "side": _side(side)["name"]})
	d._say(line)
	return {"ok": true, "message": line}


static func fight_for_side(d: GameDynasty) -> Dictionary:
	var w := _part(d, "war")
	if w.is_empty() or not war_open(d) or _busy(d):
		return {"ok": false, "message": text("busy")}
	return _fight(d, [era_foe(d), era_foe(d)], 1.0, "war")


static func _war_year(d: GameDynasty, y: int, msgs: Array) -> void:
	var w := _part(d, "war")
	if w.is_empty() or war_open(d):
		return
	d.saga.erase("war")
	var side := _side(str(w["side"]))
	var other: Dictionary = data()["war_sides"].filter(func(s): return str(s["id"]) != str(w["side"]))[0]
	var r := _dice(d, ["war", int(w["began"]), y])
	var p := minf(float(setting("war_win_max")), float(setting("war_base_win")) + float(setting("war_win_per_point")) * float(w["points"]))
	var towns := GameTown.towns()
	var town := str(towns[r.randi() % towns.size()])
	var holds := _part(d, "holds")
	var kept := GameKingdom.holds(d, town)   # a town of the house's own stays so, whoever wins
	if r.randf() < p:
		var gold := int(float(setting("war_reward")) * GameData.enemy_scale(d.gen))
		d.heir.gold += gold
		if not kept:
			holds[town] = str(side["id"])
		_deed(d, str(side["faction"]), float(setting("war_win_points")), text("deed_war_won"))
		_deed(d, str(other["faction"]), float(setting("war_loss_points")), text("deed_war_enemy"))
		msgs.append(text("war_won_kept" if kept else "war_won", {"side": side["name"], "side_cap": str(side["name"]).capitalize(), "house": d.dynasty_name, "gold": GameText.num(gold), "town": _place_name(town)}))
	else:
		if not kept:
			holds[town] = str(other["id"])
		_deed(d, str(side["faction"]), float(setting("war_loss_points")) * 0.5, text("deed_war_lost"))
		_deed(d, str(other["faction"]), float(setting("war_loss_points")), text("deed_war_enemy"))
		msgs.append(text("war_lost_kept" if kept else "war_lost", {"side": side["name"], "other_cap": str(other["name"]).capitalize(), "town": _place_name(town)}))
	if kept:
		msgs.append(GameKingdom.text("war_kept", {"town": _place_name(town), "house": d.dynasty_name}))
	holds["_side"] = str(side["id"])
	d.saga["holds"] = holds


static func hold_lines(d: GameDynasty) -> Array:
	var out: Array = []
	var h := _part(d, "holds")
	for t in h:
		if str(t) != "_side" and not GameKingdom.holds(d, str(t)):   # (a town of the house's own is held by no side)
			out.append(text("hold_line", {"town": _place_name(str(t)), "side": _side(str(h[t])).get("name", "?")}))
	return out


## The side the last war left a town to, by name, "" for none.
static func held_by(d: GameDynasty, town: String) -> String:
	var h := _part(d, "holds")
	return str(_side(str(h[town])).get("name", "")) if h.has(town) and not GameKingdom.holds(d, town) else ""


# ---------------------------------------------------------------- 96 offices

static func _office_def(id: String) -> Dictionary:
	for o in data()["offices"]:
		if str(o["id"]) == id:
			return o
	return {}


static func office_name(id: String, town: String) -> String:
	return str(_office_def(id).get("name", id)).format({"town": _place_name(town)})


static func stand_error(d: GameDynasty, id: String) -> String:
	if _busy(d) or d.saga.has("office"):
		return text("busy")
	var town := d.world.location
	if town not in GameTown.towns() or d.heir.gold < int(setting("campaign_gold")):
		return text("office_cannot", {"gold": GameText.num(int(setting("campaign_gold")))})
	if id == "mayor" and GameKingdom.holds(d, town):
		return GameKingdom.text("office_owned", {"town": _place_name(town)})
	var need := str(_office_def(id).get("needs", ""))
	if need != "" and not d.world.has_service(need):
		return text("office_needs", {"town": _place_name(town)})
	return ""


static func stand(d: GameDynasty, id: String) -> Dictionary:
	var why := stand_error(d, id)
	if why != "":
		return {"ok": false, "message": why}
	d.heir.gold -= int(setting("campaign_gold"))
	var town := d.world.location
	var o := _office_def(id)
	var chance := clampf(float(setting("election_base")) + float(setting("election_per_standing")) * float(GameFactions.standing(d, str(o["faction"]))), 0.05, 0.95)
	var name := office_name(id, town)
	var line := ""
	if _dice(d, ["election", id, town, d.gen, int(d.world.year)]).randf() < chance:
		d.saga["office"] = {"id": id, "town": town, "until": int(floor(d.world.year)) + int(setting("office_years")), "tax": "low", "gen": d.gen}
		line = text("office_won", {"heir": d.heir.name, "office": name})
	else:
		line = text("office_lost", {"heir": d.heir.name, "office": name})
	d._say(line)
	return {"ok": true, "message": line}


## The office of mayor the heir holds in a town, by name, "" for none. (A guildmaster leads the guild, not the town.)
static func office_in(d: GameDynasty, town: String) -> String:
	var o := _part(d, "office")
	return office_name("mayor", town) if str(o.get("id", "")) == "mayor" and str(o.get("town", "")) == town else ""


## Ends the heir's term as mayor of a town whose charter the house has bought: true when there was one.
static func end_office(d: GameDynasty, town: String) -> bool:
	return office_in(d, town) != "" and d.saga.erase("office")


static func set_tax(d: GameDynasty, tax: String) -> void:
	var o := _part(d, "office")
	if not o.is_empty() and tax in ["low", "high"]:
		o["tax"] = tax


static func office_line(d: GameDynasty) -> String:
	var o := _part(d, "office")
	if o.is_empty():
		return text("office_none")
	var tax := text("tax_low") if str(o["tax"]) == "low" else text("tax_high", {"gold": GameText.num(int(setting("tax_gold")))})
	return text("office_line", {"heir": d.heir.name, "office": office_name(str(o["id"]), str(o["town"])), "until": GameText.num(int(o["until"])), "tax": tax})


static func _office_year(d: GameDynasty, y: int, msgs: Array) -> void:
	var o := _part(d, "office")
	if o.is_empty():
		return
	var name := office_name(str(o["id"]), str(o["town"]))
	if str(o["tax"]) == "high":
		d.heir.gold += int(setting("tax_gold"))
		msgs.append(text("tax_paid", {"office": name, "heir": d.heir.name, "gold": GameText.num(int(setting("tax_gold")))}))
	else:
		_add_points(d, str(o["town"]), float(setting("low_tax_points")))
	if y >= int(o["until"]) or int(o.get("gen", d.gen)) != d.gen:
		d.saga.erase("office")
		_deed(d, str(_office_def(str(o["id"]))["faction"]), float(setting("deed_points")), text("deed_office"))
		msgs.append(text("office_ends", {"heir": d.heir.name, "office": name}))


# ---------------------------------------------------------------- 97 a patron god

static func _god(id: String) -> Dictionary:
	for g in data()["gods"]:
		if str(g["id"]) == id:
			return g
	return {}


static func choose_god(d: GameDynasty, id: String) -> Dictionary:
	if d.saga.has("god"):
		return {"ok": false, "message": text("god_one")}
	if _god(id).is_empty():
		return {"ok": false, "message": text("busy")}
	d.saga["god"] = {"id": id, "favor": int(setting("favor_start"))}
	var line := text("god_chosen", {"house": d.dynasty_name, "name": _god(id)["name"]})
	d._say(line)
	return {"ok": true, "message": line}


static func god_line(d: GameDynasty) -> String:
	var g := _part(d, "god")
	if g.is_empty():
		return text("god_none")
	var def := _god(str(g["id"]))
	var f := int(g["favor"])
	var state := text("god_full", {"say": def["say"]})
	if f < int(setting("favor_curse")):
		state = text("god_cursed")
	elif f < int(setting("favor_full")):
		state = text("god_cold")
	return text("god_line", {"name": def["name"], "favor": GameText.num(f), "state": state})


static func pray_rival(d: GameDynasty) -> Dictionary:
	var g := _part(d, "god")
	if g.is_empty() or _busy(d) or not d.world.has_service("temple"):
		return {"ok": false, "message": text("busy")}
	var hp := mini(d.heir.max_hp() - d.heir.hp, int(float(d.heir.max_hp()) * float(setting("rival_heal_share"))))
	d.heir.hp += hp
	g["favor"] = clampi(int(g["favor"]) + int(setting("favor_rival")), 0, 100)
	var line := text("prayed_rival", {"heir": d.heir.name, "hp": GameText.num(hp), "name": _god(str(g["id"]))["name"]})
	d._say(line)
	return {"ok": true, "message": line}


static func _god_year(d: GameDynasty, msgs: Array) -> void:
	var g := _part(d, "god")
	if g.is_empty():
		return
	var name := str(_god(str(g["id"]))["name"])
	var tithe := int(setting("tithe_gold"))
	if d.heir.gold >= tithe:
		d.heir.gold -= tithe
		g["favor"] = clampi(int(g["favor"]) + int(setting("favor_paid")), 0, 100)
		msgs.append(text("god_tithe", {"gold": GameText.num(tithe), "name": name}))
	else:
		g["favor"] = clampi(int(g["favor"]) + int(setting("favor_unpaid")), 0, 100)
		msgs.append(text("god_unpaid", {"name": name}))


# ---------------------------------------------------------------- the multiplier (GameWorldEvents.mult asks)

## The saga's share of a number the rules already have (price, work gold, fight XP, sickness): exactly 1.0 for a house with none.
static func mult(d: GameDynasty, key: String) -> float:
	var m := GameRooms.mult(d, key)   # a strongroom the family built (1.0 without one)
	if d.saga.is_empty():
		return m
	var here := d.world.location if d.world != null else ""
	if key == "price_mult":
		m *= 1.0 - float(setting("prosper_price")) * float(town_level(d, here))
		var h := _part(d, "holds")
		if h.has(here) and not GameKingdom.holds(d, here):   # (no side sets the prices in a town of the house's own)
			m *= float(setting("hold_price")) if str(h[here]) == str(h.get("_side", "")) else float(setting("held_price"))
		var o := _part(d, "office")
		if not o.is_empty() and str(o["town"]) == here and str(o["tax"]) == "low":
			m *= float(setting("low_tax_price"))
		if plague(d).has(here):
			m *= float(setting("plague_price"))
	if key == "disease_mult" and plague(d).has(here):
		m *= float(setting("plague_disease"))
	var g := _part(d, "god")
	if not g.is_empty():
		var def := _god(str(g["id"]))
		if str(def["boon"]) == key:
			var f := int(g["favor"])
			if f >= int(setting("favor_full")):
				m *= float(def["mult"])
			elif f < int(setting("favor_curse")):
				m /= float(def["mult"])
	m *= GameFrontier.mult(d, key)   # a disaster's prices, the house's roads (1 for a house with no frontier)
	m *= GameEstate.mult(d, key)   # the market ledger's prices, a guard captain's cut of losses (1.0 with no estate)
	return m * GameLegacyPlay.mult(d, key)   # a challenge's rules (1.0 without one)


# ---------------------------------------------------------------- hooks

## Each whole year once the saga has begun: the nemesis raids, a theft, the plague walks, a war ends, an office pays, the tithe.
static func on_years(d: GameDynasty, years: float, msgs: Array) -> void:
	if not active(d) or years <= 0.0 or d.state != "life" or d.heir == null:
		return
	var told: Array = []
	var end := d.world.year
	for y in range(int(floor(end - years)) + 1, int(floor(end)) + 1):
		var n := _part(d, "nemesis")
		if not n.is_empty() and d.heir.gold > 0:
			var r := _dice(d, ["raid", y])
			if r.randf() < float(setting("nemesis_raid_yearly")):
				var take := maxi(1, int(float(d.heir.gold) * float(setting("nemesis_raid_share"))))
				d.heir.gold -= take
				told.append(text("nemesis_raids", {"name": n["name"], "gold": GameText.num(take)}))
		_steal(d, y, told)
		_plague_year(d, y, told)
		_war_year(d, y, told)
		_office_year(d, y, told)
		_god_year(d, told)
		var t := _part(d, "towns")
		for k in t.keys():
			_add_points(d, str(k), -float(setting("prosper_decay")))
	for m in told:
		msgs.append(m)
		d._say(m)


## The battle screen has settled a fight: a saga fight (the nemesis, a thief, a war, the ruins) has its outcome. Returns lines told.
static func after_battle(d: GameDynasty, result: String) -> Array:
	var out: Array = []
	var f := _part(d, "fight")
	if f.is_empty() or str(f.get("kind", "")) not in ["nemesis", "heirloom", "war", "ruins"]:
		return out   # a fight of GameMartial's (a siege, a bounty, the arena) is its to settle
	d.saga.erase("fight")
	var won := result == "victory"
	match str(f["kind"]):
		"nemesis":
			var n := _part(d, "nemesis")
			if n.is_empty():
				return out
			if won:
				var gold := int(float(setting("nemesis_reward")) * GameData.enemy_scale(d.gen))
				if d.heir != null and d.state == "life":
					d.heir.gold += gold
					d._add_echo("glory", "nemesis", text("nemesis_echo", {"heir": d.heir.name, "name": n["name"]}), float(setting("nemesis_echo")))
				out.append(text("nemesis_slain", {"name": n["name"], "gold": GameText.num(gold)}))
				d.saga.erase("nemesis")
			else:
				n["wins"] = int(n["wins"]) + 1
				out.append(text("nemesis_won", {"name": n["name"]}))
		"heirloom":
			var s := stolen(d)
			if won and not s.is_empty():
				d.heirlooms.append(s["heirloom"])
				if d.heir != null:
					d.heir.heirloom_bonus = d.heirloom_bonus()
				d.saga.erase("stolen")
				out.append(text("heirloom_back", {"name": s["heirloom"].get("name", "?")}))
		"war":
			var w := _part(d, "war")
			if won and not w.is_empty():
				w["points"] = int(w["points"]) + int(setting("war_point"))
				out.append(text("war_point", {"side": _side(str(w["side"]))["name"]}))
	for line in out:
		d._say(line)
	return out


## The heir has died: the prophecy is judged.
static func on_death(d: GameDynasty, rec: Dictionary, msgs: Array) -> void:
	if d.saga.is_empty():
		return
	_judge_prophecy(d, rec, msgs)
	d.saga.erase("fight")


## The new heir takes over: a defied prophecy softens their fate.
static func on_succession(d: GameDynasty, c: GameHeir, msgs: Array) -> void:
	if d.saga.has("defied"):
		d.saga.erase("defied")
		c.fate_value *= 1.0 - float(setting("defied_fate"))
		msgs.append(text("prophecy_softened", {"heir": c.name}))


# ---------------------------------------------------------------- saving

## The saved saga made safe. Unknown keys are dropped; each kept entry is checked for type.
static func load_state(v: Variant) -> Dictionary:
	var out := {}
	if typeof(v) != TYPE_DICTIONARY:
		return out
	var n: Variant = v.get("nemesis")
	if typeof(n) == TYPE_DICTIONARY and typeof(n.get("creature")) == TYPE_STRING and typeof(n.get("name")) == TYPE_STRING:
		out["nemesis"] = {"creature": n["creature"], "name": n["name"], "since": _i(n.get("since"), 1), "wins": maxi(0, _i(n.get("wins"), 0))}
	var q: Variant = v.get("quest")
	if typeof(q) == TYPE_DICTIONARY and typeof(q.get("gens")) == TYPE_ARRAY:
		out["quest"] = {"stage": clampi(_i(q.get("stage"), 0), 0, quest_stages().size()), "gens": (q["gens"] as Array).filter(func(x): return typeof(x) in [TYPE_INT, TYPE_FLOAT]).map(func(x): return int(x))}
	var s: Variant = v.get("stolen")
	if typeof(s) == TYPE_DICTIONARY and typeof(s.get("heirloom")) == TYPE_DICTIONARY and not GameWorld.place(str(s.get("place", ""))).is_empty():
		out["stolen"] = {"heirloom": s["heirloom"], "place": str(s["place"]), "gen": _i(s.get("gen"), 1)}
	var p: Variant = v.get("prophecy")
	if typeof(p) == TYPE_DICTIONARY and not _prophecy_def(str(p.get("id", ""))).is_empty() and typeof(p.get("words")) == TYPE_STRING:
		out["prophecy"] = {"id": str(p["id"]), "words": p["words"], "gen": _i(p.get("gen"), 1)}
	if typeof(v.get("defied")) in [TYPE_INT, TYPE_FLOAT]:
		out["defied"] = int(v["defied"])
	var r: Variant = v.get("ruins")
	if typeof(r) == TYPE_DICTIONARY:
		out["ruins"] = {"age": _i(r.get("age"), 1), "n": maxi(0, _i(r.get("n"), 0)), "reclaimed": (typeof(r.get("reclaimed")) == TYPE_BOOL and r.get("reclaimed"))}
	for k in ["towns", "plague", "holds"]:
		var t: Variant = v.get(k)
		if typeof(t) != TYPE_DICTIONARY:
			continue
		var clean := {}
		for town in t:
			if str(town) == "_side" and k == "holds" and not _side(str(t[town])).is_empty():
				clean["_side"] = str(t[town])
			elif str(town) in GameTown.towns():
				if k == "holds" and typeof(t[town]) == TYPE_STRING and not _side(str(t[town])).is_empty():
					clean[str(town)] = str(t[town])
				elif k != "holds" and typeof(t[town]) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(t[town])) and float(t[town]) > 0.0:
					clean[str(town)] = float(t[town]) if k == "towns" else int(t[town])
		if not clean.is_empty():
			out[k] = clean
	var w: Variant = v.get("war")
	if typeof(w) == TYPE_DICTIONARY and not _side(str(w.get("side", ""))).is_empty():
		out["war"] = {"side": str(w["side"]), "points": maxi(0, _i(w.get("points"), 0)), "began": _i(w.get("began"), 0)}
	var o: Variant = v.get("office")
	if typeof(o) == TYPE_DICTIONARY and not _office_def(str(o.get("id", ""))).is_empty() and str(o.get("town", "")) in GameTown.towns():
		out["office"] = {"id": str(o["id"]), "town": str(o["town"]), "until": _i(o.get("until"), 0), "tax": "high" if str(o.get("tax", "")) == "high" else "low", "gen": _i(o.get("gen"), 1)}
	var g: Variant = v.get("god")
	if typeof(g) == TYPE_DICTIONARY and not _god(str(g.get("id", ""))).is_empty():
		out["god"] = {"id": str(g["id"]), "favor": clampi(_i(g.get("favor"), int(setting("favor_start"))), 0, 100)}
	if typeof(v.get("deeds")) == TYPE_ARRAY:
		var deeds: Array = []
		for e in v["deeds"]:
			if typeof(e) == TYPE_DICTIONARY and GameFactions.has(e.get("faction")) and typeof(e.get("points")) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(e["points"])):
				deeds.append({"faction": e["faction"], "points": float(e["points"]), "gen": _i(e.get("gen"), 1), "say": str(e.get("say", ""))})
		if not deeds.is_empty():
			out["deeds"] = deeds.slice(maxi(0, deeds.size() - 20))
	var f: Variant = v.get("fight")
	if typeof(f) == TYPE_DICTIONARY and str(f.get("kind", "")) in ["nemesis", "heirloom", "war", "ruins"]:
		out["fight"] = {"kind": str(f["kind"])}
	GameLife.load_saga_into(v, out)
	GameArts.load_into(v, out)
	GameMartial.load_into(v, out)
	GameLegacyPlay.load_into(v, out)
	GameFrontier.load_into(v, out)
	GameBeasts.load_into(v, out)
	GameEstate.load_into(v, out)
	return out


static func _i(v: Variant, fallback: int) -> int:
	if typeof(v) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(v)):
		return int(v)
	return fallback


static func validate() -> Array:
	var out: Array = []
	var d := data()
	for k in ["settings", "epithets", "foes", "long_quest", "prophecies", "plague_roads", "war_sides", "offices", "gods", "text"]:
		if not d.has(k):
			out.append("saga.json has no %s" % k)
	if not out.is_empty():
		return out
	for id in d["foes"]:
		if not GameData.creatures.any(func(c): return str(c["id"]) == str(id)):
			out.append("saga foe %s is not a creature" % str(id))
	var towns := GameTown.towns()
	for road in d["plague_roads"]:
		if road.size() != 2 or str(road[0]) not in towns or str(road[1]) not in towns:
			out.append("plague road %s must join two towns" % str(road))
	for s in d["war_sides"]:
		if not GameFactions.has(s.get("faction")):
			out.append("war side %s: unknown faction" % str(s.get("id")))
	if (d["war_sides"] as Array).size() != 2:
		out.append("a war has two sides")
	for o in d["offices"]:
		if not GameFactions.has(o.get("faction")):
			out.append("office %s: unknown faction" % str(o.get("id")))
	for g in d["gods"]:
		if str(g.get("boon", "")) not in ["price_mult", "work_gold_mult", "hunt_xp_mult", "hunt_gold_mult", "disease_mult"] or float(g.get("mult", 0)) <= 0.0:
			out.append("god %s: unknown boon or no mult" % str(g.get("id")))
	for p in d["prophecies"]:
		if str(p.get("test", "")) not in ["slain", "old_age", "level", "children", "legend"]:
			out.append("prophecy %s: unknown test" % str(p.get("id")))
	for st in d["long_quest"]["stages"]:
		if str(st.get("kind", "")) not in ["gold", "legend", "level"]:
			out.append("quest stage: unknown kind %s" % str(st.get("kind")))
	if not GameFactions.has("church"):
		out.append("the plague's deeds need the church faction")
	return out
