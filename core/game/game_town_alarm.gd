## A town that notices a hostile creature of the open world (core, no UI; rules in data/world/town_alarm.json, words the `alarm.` lines of the
## `talk` catalog). Two things:
## ITS GUARDS (gate guards, the guards who walk the streets, and the watch of a town of the house's): one who sees a creature in reach of the
## town stops short ("!"), calls the nearest of the others, and they run at it, fight it where they meet it and go back the way they came, to
## their post or their round. States: notice, call, chase, fight, back; `hold` for one who keeps the gate meanwhile.
## ITS PEOPLE: those out of doors near the creature run along their own day's way to the nearer door they can use (home, or their work), stay
## in until it is over, and walk on from that door to where the hour has them. States: flee, in, out.
## **What comes of a fight** is a rule of levels (`power_of`): the creature is driven off, or the guards are beaten back and rest hurt a while.
## The heir gets nothing for it (no gold, XP, drops, deed or quest), nobody of the town dies, and a creature the guards are fighting still hunts
## the heir: in reach of it the ordinary fight begins (GameSandbox._contact). Only `GameSandbox.creatures` are ever looked at, and of those
## neither bosses nor the sea's (`minds`); landmark dwellers, trial and realm creatures, the kept, the raised dead and raiders are not in that
## list. While a raid or a host is about it all gives way (`gives_way`): nobody new is stirred and the guards out go back.
## Runtime only: everything is in `GameDynasty.town_alarm`, never saved, {} when no creature has come by a town; a run's dice are never drawn
## (keyed hashes), and neither the text game nor the autopilot asks. GameVillagers.walkers_near and .present, and GameTownGuard.walkers, answer
## with where these people are (`overlay`), so all that draws, names and talks to people finds them there.
## Nobody thinks but near the heir: with no hostile creature by a town a tick is one look down the list of creatures.
class_name GameTownAlarm
extends RefCounted

const PATH := "res://data/world/town_alarm.json"
const AWAY := ["notice", "call", "chase", "fight", "back"]   # a guard's states off their round
## The groups of lines of the talk catalog this asks for.
const LINES := ["alarm.guard.notice", "alarm.guard.chase", "alarm.guard.fight", "alarm.guard.back", "alarm.guard.hold", "alarm.guard.hurt", "alarm.folk.flee", "alarm.folk.in", "alarm.folk.out",
	"alarm.shout", "alarm.cry", "alarm.guard.won", "alarm.guard.lost", "alarm.guard.gone", "alarm.guard.heir", "alarm.folk.won", "alarm.folk.lost", "alarm.folk.gone", "alarm.folk.heir"]
const NEWS := ["alarm.beast", "alarm.news.seen", "alarm.news.won", "alarm.news.lost"]

static var _cache: Dictionary = {}
static var cells := 0      # cells looked at for ways so far (tests: the work of a tick)
static var looks := 0      # times the town's people were asked for (tests)


static func data() -> Dictionary:
	if _cache.is_empty():
		_cache = GameData.load_json(PATH)
	return _cache


static func _g(key: String) -> float:
	return float(data()["guards"][key])


static func _f(key: String) -> float:
	return float(data()["fight"][key])


static func _p(key: String) -> float:
	return float(data()["folk"][key])


static func _of(d: GameDynasty) -> Dictionary:
	if d.town_alarm.is_empty():
		d.town_alarm = {"who": {}, "foes": {}, "hurt": {}, "told": {}, "news": {}, "shouts": [], "bell": {}, "rung_at": -INF, "town": {}, "seen_at": -INF, "danger_at": -INF}
	return d.town_alarm


## Whether anybody is stirred now.
static func stirred(d: GameDynasty) -> bool:
	return not d.town_alarm.is_empty() and not ((d.town_alarm["who"] as Dictionary).is_empty() and (d.town_alarm["foes"] as Dictionary).is_empty())


## A new visit to the open world (GameSandbox.start): everyone is where the hour has them; what they say of the day stays.
static func settle(d: GameDynasty) -> void:
	if not d.town_alarm.is_empty():
		for k in ["who", "foes"]:
			d.town_alarm[k] = {}
		d.town_alarm["shouts"] = []
		d.town_alarm["bell"] = {}


# ---------------------------------------------------------------- what they mind, and where

## Whether a creature of the open world is one a town minds: wild, hostile, of the land, and no boss.
static func minds(a: Dictionary) -> bool:
	var id := str(a["id"])
	if str(a["mode"]) == "dead" or not bool(GameBehaviour.params(id)["hostile"]) or GameSeaLife.is_sea(id):
		return false
	return not bool(GameCombat.creature_def(id).get("boss", false))


## The town by the heir: {id, x, z, r (how far its wall is from its middle; `green` for one with none)}, or {}.
static func town_near(sb: GameSandbox) -> Dictionary:
	var here := sb.heir_point()
	var best := {}
	var best_d := INF
	var see := float(data()["view_tiles"])
	for place in GameWalls.walled() + GameWalls._far.keys():   # (the four, and the far towns and settlements whose ring stands)
		var a: Dictionary = GameWalls._far[place] if GameWalls._far.has(place) else GameWorldGen.anchor(str(place))
		var r := GameWalls.radius(str(place))
		var far := here.distance_to(Vector2(float(a["x"]), float(a["z"]))) - r
		if far <= see and far < best_d:
			best_d = far
			best = {"id": str(place), "x": float(a["x"]), "z": float(a["z"]), "r": r}
	if not sb.d.kingdom.is_empty():
		for h in GameKingdom.holdings(sb.d):
			var far := here.distance_to(Vector2(float(h["x"]), float(h["z"]))) - float(data()["green"])
			if far <= see and far < best_d and GameWalls.gates(str(h["id"])).is_empty():
				best_d = far
				best = {"id": str(h["id"]), "x": float(h["x"]), "z": float(h["z"]), "r": float(data()["green"])}
	return best


## How far past a town's wall a point is (below 0 within its round).
static func _past(town: Dictionary, p: Vector2) -> float:
	return p.distance_to(Vector2(float(town["x"]), float(town["z"]))) - float(town["r"])


## Whether a raid on the home, or a host before a town, is being met before the heir's eyes: it comes first.
static func gives_way(sb: GameSandbox) -> bool:
	return str(sb.standoff.get("phase", "posts")) not in ["posts", "none"]   # ("none": a raid waits for its answer, and nobody is out meeting it)


# ---------------------------------------------------------------- the tick

## One tick (GameSandbox.step), after the creatures have moved and before one of them reaches the heir.
static func tick(sb: GameSandbox) -> void:
	var d := sb.d
	var on := stirred(d)
	var raid := raided_feast(sb)
	if sb.creatures.is_empty() and not on and raid == "":
		return
	var wild := sb.creatures.filter(minds)
	if wild.is_empty() and not on and raid == "":
		return
	var town := town_near(sb)
	if town.is_empty():
		if not on:
			return
		town = d.town_alarm["town"]
	var aside := gives_way(sb)
	if aside and not on and raid == "":
		return
	var c := {"raid": raid, "sb": sb, "d": d, "town": town, "wild": {}, "shut": GameWalls.shut_now(d), "cells": int(_g("search_cells")), "at": d.world_seconds, "aside": aside}
	for a in wild:
		c["wild"][int(a["uid"])] = a
	if sb.tick % int(data()["look_ticks"]) == 0 and not aside and not wild.is_empty():
		_look(c)
	if raid != "" and sb.tick % int(data()["look_ticks"]) == 0 and str(town["id"]) == raid:   # (a host at the gate: the festival is over until it has gone)
		var foe := {"id": GameWatch.band(d, str(GameWatch.threat(d).get("foe", "bandits")), 1)[0], "uid": -1}
		for w in _roster(c):
			if w.has("home") and w.has("feast") and not w.has("alarm"):
				_frighten(c, w, foe)
	if not stirred(d):
		return
	c["al"] = d.town_alarm
	_foes(c)
	for id in (d.town_alarm["who"] as Dictionary).keys():
		var w: Dictionary = d.town_alarm["who"][id]
		w["t"] += 1
		if Vector2(float(w["x"]), float(w["z"])).distance_to(sb.heir_point()) > float(data()["forget_tiles"]):
			d.town_alarm["who"].erase(id)   # (out of anybody's sight)
		elif w["role"] == "guard":
			_guard(c, w)
		else:
			_folk(c, w)


## The town keeping its festival before whose gate a host of the house's enemies now stands (GameTownGuard), or "".
static func raided_feast(sb: GameSandbox) -> String:
	if not sb.standoff.has("town") or str(sb.standoff["phase"]) in ["posts", "end"]:
		return ""
	var town := str(sb.standoff["town"])
	return town if GameFestivalWalk.today(sb.d, town) else ""


static func _at(w: Dictionary) -> Vector2:
	return Vector2(float(w["x"]), float(w["z"]))


static func _u(d: GameDynasty, parts: Array) -> float:
	return float(absi(hash([d.seed_value, "alarm"] + parts)) % 1000003) / 1000003.0


static func _sees(c: Dictionary, from: Vector2, to: Vector2) -> bool:
	return GameWalls.line_clear(from, to, bool(c["shut"]), 0.25, Callable(), (c["d"] as GameDynasty).built)


static func is_guard(w: Dictionary) -> bool:
	return str(w.get("job_id", "")) in data()["guards"]["jobs"] or str(w["id"]).begins_with("watch:") or str(w["id"]).begins_with("rider")


static func _hurt(c: Dictionary, id: String) -> bool:
	return (c["d"] as GameDynasty).town_alarm.get("hurt", {}).get(id, -INF) > float(c["at"])


## Everyone out of doors here, those already stirred where they are.
static func _roster(c: Dictionary) -> Array:
	looks += 1
	var sb: GameSandbox = c["sb"]
	var p := sb.heir_point()
	var see := float(data()["view_tiles"])
	var out := GameVillagers.walkers_near(c["d"], p.x, p.y, see, GameDay.hour(c["d"]), int(_g("search_cells")))   # (never the ways of a whole town in one tick)
	for w in GameTownGuard.walkers(sb, p.x, p.y, see):
		w["watch"] = true
		out.append(w)
	return out.filter(func(w): return _at(w).distance_to(p) <= see)


## Who of the town sees one of them now.
static func _look(c: Dictionary) -> void:
	var d: GameDynasty = c["d"]
	var town: Dictionary = c["town"]
	var close := (c["wild"] as Dictionary).values().filter(func(a): return _past(town, _at(a)) <= _g("leash") + _p("fear"))
	if close.is_empty():
		return
	var all := _roster(c)
	c["all"] = all
	var calm := _g("again_ticks")
	var seen: Array = []   # [distance, guard, creature]
	var scared: Array = []
	for w in all:
		var p := _at(w)
		if is_guard(w):
			if w.has("alarm") or _hurt(c, str(w["id"])):
				continue
			var best := {}
			var best_d := _g("sight")
			for a in close:
				var f: Dictionary = d.town_alarm.get("foes", {}).get(int(a["uid"]), {})
				if _past(town, _at(a)) > _g("care") or str(f.get("state", "")) in ["driven", "feared"] or (str(f.get("state", "")) == "left" and int(f["t"]) < calm):
					continue
				var far := p.distance_to(_at(a))
				if far <= best_d and (_guard_sees(c, p, _at(a)) or _from_gate(c, w, _at(a))):
					best_d = far
					best = a
			if not best.is_empty():
				seen.append([best_d, w, best])
		elif w.has("home") and str(w.get("alarm", "")) in ["", "out"]:
			for a in close:
				if str(d.town_alarm.get("foes", {}).get(int(a["uid"]), {}).get("state", "")) == "driven":
					continue
				var far := p.distance_to(_at(a))
				if far <= _p("near") or (far <= _p("fear") and _sees(c, p, _at(a))):
					scared.append([w, a])
					break
	seen.sort_custom(func(p, q): return p[0] < q[0] or (p[0] == q[0] and str(p[1]["id"]) < str(q[1]["id"])))
	for s in seen:
		_notice(c, s[1], s[2], "")
	for s in scared:
		_frighten(c, s[0], s[1])
		_fetch(c, s[0], s[1])


## Somebody frightened fetches the guards: the nearest within `call` comes, though none has seen the creature, when none is after it yet.
static func _fetch(c: Dictionary, w: Dictionary, a: Dictionary) -> void:
	var d: GameDynasty = c["d"]
	var f: Dictionary = _of(d)["foes"].get(int(a["uid"]), {})
	if _past(c["town"], _at(a)) > _g("care") or str(f.get("state", "")) in ["driven", "feared"] or (str(f.get("state", "")) == "left" and int(f["t"]) < _g("again_ticks")) or not _out(d, int(a["uid"])).is_empty():
		return
	var best := {}
	for o in c["all"]:
		if is_guard(o) and not o.has("alarm") and not _hurt(c, str(o["id"])) and not _is_away(d, str(o["id"])) and _at(o).distance_to(_at(w)) <= _g("call") and _free(c, o) \
				and (best.is_empty() or _at(o).distance_to(_at(w)) < _at(best).distance_to(_at(w))):
			best = o
	if not best.is_empty():
		_notice(c, best, a, str(w["id"]))


## What a guard sees: a shut gate has its spyhole and its wicket, so by night they look and go out through it as by day (the people do not).
static func _guard_sees(c: Dictionary, from: Vector2, to: Vector2) -> bool:
	return GameWalls.line_clear(from, to, false, 0.25, Callable(), (c["d"] as GameDynasty).built)


## A guard at a gate looks out through it, open or shut, not only from where they stand beside it.
static func _from_gate(c: Dictionary, w: Dictionary, at: Vector2) -> bool:
	for g in GameWalls.gates(str(w["place"])) if str(w.get("gate", "")) != "" else []:
		if str(g["id"]) == str(w["gate"]):
			var mid: Vector2i = g["centre"]
			return _guard_sees(c, Vector2(mid) + Vector2(0.5, 0.5), at)
	return false


static func _creature_name(id: String) -> String:
	return str(GameCombat.creature_def(id).get("name", id)).to_lower()


## The guards out after a creature (or, with -1, after any).
static func _out(d: GameDynasty, uid: int = -1) -> Array:
	return (d.town_alarm.get("who", {}) as Dictionary).values().filter(func(w): return w["role"] == "guard" and w["state"] in ["notice", "call", "chase", "fight"] and (uid < 0 or int(w["uid"]) == uid))


## Whether a guard may leave: of a gate's guards on duty one always stays, if there are two.
static func _free(c: Dictionary, w: Dictionary) -> bool:
	var gate := str(w.get("gate", ""))
	if gate == "":
		return true
	var mates := (c["all"] as Array).filter(func(o): return str(o.get("gate", "")) == gate)
	return mates.size() < 2 or mates.any(func(o): return o["id"] != w["id"] and not (str(o.get("alarm", "")) in AWAY or _is_away(c["d"], str(o["id"]))))


static func _is_away(d: GameDynasty, id: String) -> bool:
	return str(d.town_alarm.get("who", {}).get(id, {}).get("state", "")) in AWAY


## A guard sees a creature, or is called to it (`by`): the beat, and off they go if there is a place for one more.
static func _notice(c: Dictionary, w: Dictionary, a: Dictionary, by: String) -> void:
	var d: GameDynasty = c["d"]
	var al := _of(d)
	var uid := int(a["uid"])
	if (al["who"] as Dictionary).has(str(w["id"])):
		return
	var first := not (al["foes"] as Dictionary).has(uid) or str(al["foes"][uid]["state"]) == "left"
	if first:
		al["foes"][uid] = {"uid": uid, "id": str(a["id"]), "level": GameSandbox.level_of(a), "x": float(a["x"]), "z": float(a["z"]), "state": "seen", "t": 0, "hit": -1000, "called": false, "trail": []}
		al["town"] = c["town"]
	var goes := _out(d).size() < int(_g("out")) and _out(d, uid).size() < int(_g("send")) and _free(c, w)
	var r := _record(c, w, "guard", "notice" if goes else "hold")
	r["uid"] = uid
	r["by"] = by
	r["hit"] = -1000
	r["trail"] = [_at(w)]
	_face(r, _at(a))
	if first and float(al["seen_at"]) < float(c["at"]) - 20.0:
		_tell(c, "alarm.news.seen", str(a["id"]))
	if first:
		al["seen_at"] = c["at"]


static func _record(c: Dictionary, w: Dictionary, role: String, state: String) -> Dictionary:
	var kept := w.duplicate()
	kept.erase("alarm")
	var r := {"id": str(w["id"]), "role": role, "state": state, "t": 0, "x": float(w["x"]), "z": float(w["z"]), "dx": int(w["dx"]), "w": kept, "src": "watch" if w.has("watch") else "street"}
	if w.has("home"):
		var trip := GameVillagers.trip_of(c["d"], w["home"], int(w["n"]))
		r["s"] = float(GameVillagers.along(trip, GameDay.hour(c["d"]))["s"])
		r["trip"] = trip
	_of(c["d"])["who"][r["id"]] = r
	return r


static func _face(r: Dictionary, to: Vector2) -> void:
	if absf(to.x - float(r["x"])) > 0.05:
		r["dx"] = 1 if to.x > float(r["x"]) else -1


static func _tell(c: Dictionary, key: String, id: String) -> void:
	var line := GameText.cap_first(GameTalk.text(key, {"town": GameTalk.town_name(str(c["town"]["id"])), "creature": _creature_name(id)}))
	var sb: GameSandbox = c["sb"]
	sb.log.append({"kind": "guard", "text": line})
	if key != "alarm.news.seen":   # (the guard's own shout tells that; the screen tells how it ends as a toast)
		sb.drop_news.append({"kind": "raid", "text": line})


## Words over somebody's head, for the screen to take (`take_shouts`).
static func _shout(c: Dictionary, r: Dictionary, group: String, id: String) -> void:
	var al := _of(c["d"])
	if (al["shouts"] as Array).size() < 4:
		var n := absi(hash([(c["d"] as GameDynasty).seed_value, group, r["id"], int(c["at"])])) % GameTalk.variants(group) + 1
		al["shouts"].append({"id": r["id"], "text": GameText.cap_first(GameTalk.text("%s.%d" % [group, n], {"creature": _creature_name(id)}))})


## What has just been called out in the street: [{id (whose), text}], once.
static func take_shouts(d: GameDynasty) -> Array:
	if d.town_alarm.is_empty() or (d.town_alarm["shouts"] as Array).is_empty():
		return []
	var out: Array = d.town_alarm["shouts"]
	d.town_alarm["shouts"] = []
	return out


## The guard who calls has the town's bell rung, for the screen to take (`take_bell`): once for a creature that comes, not again within
## `bell_seconds`.
static func _ring(c: Dictionary, w: Dictionary) -> void:
	var al: Dictionary = c["al"]
	if float(c["at"]) - float(al["rung_at"]) < _g("bell_seconds") and float(c["at"]) >= float(al["rung_at"]):
		return
	al["rung_at"] = float(c["at"])
	al["bell"] = {"x": float(w["x"]), "z": float(w["z"])}


## The bell that has just been rung: {x, z (where the guard stood)}, once; {} for none.
static func take_bell(d: GameDynasty) -> Dictionary:
	if d.town_alarm.is_empty() or (d.town_alarm["bell"] as Dictionary).is_empty():
		return {}
	var out: Dictionary = d.town_alarm["bell"]
	d.town_alarm["bell"] = {}
	return out


# ---------------------------------------------------------------- the creatures they are after

static func _foes(c: Dictionary) -> void:
	var al: Dictionary = c["al"]
	for uid in (al["foes"] as Dictionary).keys():
		var f: Dictionary = al["foes"][uid]
		f["t"] += 1
		var a: Dictionary = c["wild"].get(uid, {})
		if a.is_empty():   # (gone: the heir met it, or it was left far behind)
			if str(f["state"]) not in ["driven", "feared", "left", "heir"]:
				_news(c, f, "gone")
			al["foes"].erase(uid)
			continue
		if str(f["state"]) == "driven":
			_run_off(c, f, a)
			continue
		var at_it := _out(c["d"], uid).filter(func(w): return w["state"] == "fight")
		if str(f["state"]) == "fight":
			a["x"] = f["x"]   # it stands at bay: whatever step it took is taken back
			a["z"] = f["z"]
			if at_it.is_empty():
				f["state"] = "seen"
				continue
			f["n"] += 1
			if int(f["n"]) % int(_f("blow_ticks")) == 0:
				var w: Dictionary = at_it[int(_u(c["d"], ["who", uid, f["n"]]) * at_it.size()) % at_it.size()]
				if _u(c["d"], ["blow", uid, f["n"]]) < power_of(c["d"], at_it.size()) / (power_of(c["d"], at_it.size()) + float(f["level"])):
					f["hit"] = (c["sb"] as GameSandbox).tick
				else:
					w["hit"] = (c["sb"] as GameSandbox).tick
			if int(f["n"]) >= int(_f("ticks")):
				_settle_fight(c, f, at_it)
		else:
			f["x"] = float(a["x"])
			f["z"] = float(a["z"])
			if str(f["state"]) == "feared" and float(f["t"]) * float(GameSandbox.setting("tick_seconds")) >= _f("hurt_seconds"):
				f["state"] = "left"   # (those it beat back have healed: they may try it again)
				f["t"] = int(_g("again_ticks"))
			if str(f["state"]) == "seen" and _out(c["d"], uid).is_empty():
				f["state"] = "left"
				f["t"] = 0


## What `n` guards together are worth against a creature's level.
static func power_of(d: GameDynasty, n: int) -> float:
	return maxf(_f("level_min"), roundf(float(d.heir.level) * _f("level_share"))) * (1.0 + _f("help") * float(maxi(0, n - 1)))


## Whether `n` guards drive off a creature of `level` met on a day (its throw is a hash of the seed, the creature and the day).
static func drives_off(d: GameDynasty, n: int, level: int, uid: int) -> bool:
	var throw := 1.0 + (_u(d, ["luck", uid, GameDay.day_number(d)]) * 2.0 - 1.0) * _f("luck")
	return power_of(d, n) * throw >= float(level)


static func _settle_fight(c: Dictionary, f: Dictionary, who: Array) -> void:
	var d: GameDynasty = c["d"]
	var won := drives_off(d, who.size(), int(f["level"]), int(f["uid"]))
	f["state"] = "driven" if won else "feared"
	f["t"] = 0
	_news(c, f, "won" if won else "lost")
	_tell(c, "alarm.news.won" if won else "alarm.news.lost", str(f["id"]))
	for w in who:
		if not won:
			d.town_alarm["hurt"][w["id"]] = float(c["at"]) + _f("hurt_seconds")
	if not won:   # (the heir may have run from that creature today: they remember it)
		var held := GameTownMemory.beaten(d, str(c["al"]["town"].get("id", "")), str(f["id"]), who.map(func(w): return w["id"]))
		if held != "":
			(c["sb"] as GameSandbox).drop_news.append({"kind": "raid", "text": held})
	if won:
		var sb: GameSandbox = c["sb"]
		sb.rest_until = maxf(sb.rest_until, d.world_seconds + _f("rest_seconds"))


## A creature put to flight: out by the nearest gate when it is within the wall, then straight away from the town, and gone.
static func _run_off(c: Dictionary, f: Dictionary, a: Dictionary) -> void:
	var sb: GameSandbox = c["sb"]
	var p := GameBehaviour.params(str(a["id"]))
	var town: Dictionary = c["al"]["town"]
	var at := _at(f)
	var fly := bool(p["flier"])
	var speed := maxf(float(p["speed"]) * _f("drive"), _f("drive_min"))
	var mid := Vector2(float(town["x"]), float(town["z"]))
	if not fly and GameWalls.inside(str(town["id"]), Vector2i(at.floor())) and not GameWalls.gates(str(town["id"])).is_empty():
		var gate := {}
		for g in GameWalls.gates(str(town["id"])):
			if gate.is_empty() or Vector2(g["centre"]).distance_to(at) < Vector2(gate["centre"]).distance_to(at):
				gate = g
		_go(c, f, Vector2((gate["centre"] as Vector2i) + (gate["dir"] as Vector2i) * 3) + Vector2(0.5, 0.5), speed, false)
	else:
		var way := (at - mid).normalized() if at.distance_to(mid) > 0.1 else Vector2.RIGHT
		var to := GameBehaviour._move(at, way, speed, fly, _walk(c, bool(c["shut"])), true)
		f["x"] = to.x
		f["z"] = to.y
	f["stuck"] = int(f.get("stuck", 0)) + 1 if at.distance_to(_at(f)) < 0.05 else 0
	a["x"] = f["x"]
	a["z"] = f["z"]
	a["mode"] = "flee"
	a["target"] = {}
	if _past(town, _at(f)) >= _f("gone") or int(f["t"]) >= int(_f("drive_ticks")) or int(f["stuck"]) >= 8:
		sb.creatures.erase(a)
		c["wild"].erase(int(f["uid"]))
		c["al"]["foes"].erase(int(f["uid"]))


## The heir has met some of the creatures the guards were after (GameSandbox._contact): the fight is the heir's.
static func taken(sb: GameSandbox, gone: Array) -> void:
	if not stirred(sb.d):
		return
	GameTownMemory.met(sb.d, gone)
	for a in gone:
		var f: Dictionary = sb.d.town_alarm["foes"].get(int(a["uid"]), {})
		if not f.is_empty():
			_news({"d": sb.d, "al": sb.d.town_alarm}, f, "heir")
			f["state"] = "heir"


# ---------------------------------------------------------------- a guard

static func _guard(c: Dictionary, w: Dictionary) -> void:
	var al: Dictionary = c["al"]
	var f: Dictionary = al["foes"].get(int(w["uid"]), {})
	var live: bool = not f.is_empty() and str(f["state"]) in ["seen", "fight"] and not bool(c["aside"])
	if bool(c["aside"]) and w["src"] == "watch":
		al["who"].erase(w["id"])   # (the watch has a host to meet: GameTownGuard has them)
		return
	match str(w["state"]):
		"hold":
			if not live:
				al["who"].erase(w["id"])
			else:
				_face(w, _at(f))
		"notice":
			if not live:
				_state(w, "back")
			elif int(w["t"]) >= int(_g("notice_ticks" if str(w["by"]) == "" else "called_ticks")):
				if bool(f["called"]):
					_state(w, "chase")
				else:
					_state(w, "call")
					f["called"] = true
					_shout(c, w, "alarm.shout", str(f["id"]))
					_call(c, w, f)
					_ring(c, w)
			else:
				_face(w, _at(f))
		"call":
			if not live:
				_state(w, "back")
			elif int(w["t"]) >= int(_g("call_ticks")):
				_state(w, "chase")
		"chase":
			if not live or int(w["t"]) >= int(_g("chase_ticks")) or _past(al["town"], _at(f)) > _g("leash") or _past(al["town"], _at(w)) > _g("leash"):
				_state(w, "back")
			elif _at(w).distance_to(_at(f)) <= _g("touch") and _guard_sees(c, _at(w), _at(f)):
				_state(w, "fight")
				_face(w, _at(f))
				if str(f["state"]) != "fight":
					f["state"] = "fight"
					f["n"] = 0
			else:
				var was := _at(w)
				_go(c, w, _at(f), minf(_g("run"), maxf(0.0, was.distance_to(_at(f)) - 0.9)), false)
				_step_on(w, was)
		"fight":
			if not live or str(f["state"]) != "fight":
				_state(w, "back")
		"back":
			_back(c, w)


static func _state(w: Dictionary, state: String) -> void:
	w["state"] = state
	w["t"] = 0
	w.erase("search")
	w["route"] = []


## Calls the nearest of the others within hearing.
static func _call(c: Dictionary, w: Dictionary, f: Dictionary) -> void:
	if not c.has("all"):
		c["all"] = _roster(c)
	var near: Array = (c["all"] as Array).filter(func(o): return is_guard(o) and not o.has("alarm") and not _hurt(c, str(o["id"])) and not (c["al"]["who"] as Dictionary).has(str(o["id"])) and _at(o).distance_to(_at(w)) <= _g("call"))
	near.sort_custom(func(p, q): return _at(p).distance_to(_at(w)) < _at(q).distance_to(_at(w)) or (_at(p).distance_to(_at(w)) == _at(q).distance_to(_at(w)) and str(p["id"]) < str(q["id"])))
	for o in near:
		if _out(c["d"], int(f["uid"])).size() >= int(_g("send")):
			return
		if _free(c, o):
			_notice(c, o, c["wild"].get(int(f["uid"]), f), str(w["id"]))


## Keeps the way a guard has come (`trail`, points; any loop cut out), which is the way back.
static func _step_on(w: Dictionary, was: Vector2) -> void:
	var now := _at(w)
	if now == was:
		return
	_face(w, now + (now - was))
	var trail: Array = w["trail"]
	for i in trail.size():
		if (trail[i] as Vector2).distance_to(now) < 0.5:
			trail.resize(i + 1)
			return
	trail.append(now)


## Back the way they came to where they left their post or round, then on to where the hour has them.
static func _back(c: Dictionary, w: Dictionary) -> void:
	var al: Dictionary = c["al"]
	var trail: Array = w["trail"]
	var left := _g("walk")
	while left > 0.0 and not trail.is_empty():
		if trail.size() > 1 and int(w["t"]) % 4 == 1 and _clear(_walk(c, false), _at(w), trail[0]):
			trail.resize(1)   # (straight across to it)
		var to: Vector2 = trail.back()
		var far := _at(w).distance_to(to)
		var p := _at(w).move_toward(to, left)
		_face(w, to)
		w["x"] = p.x
		w["z"] = p.y
		left -= far
		if left >= 0.0:
			trail.pop_back()
	if left <= 0.0:
		return
	if w.has("trip"):
		_rejoin(c, w, left)
		return
	if w["src"] == "watch" and int(w["t"]) < 200:   # (its pair walks round the square: they catch it up)
		for o in GameTownGuard.posted(c["d"], GameKingdom.holding(c["d"], str(w["w"]["place"]))):
			if str(o["id"]) == str(w["id"]) and _at(o).distance_to(_at(w)) > left:
				var was := _at(w)
				_go(c, w, _at(o), left, false)
				_face(w, _at(w) + (_at(w) - was))
				return
	al["who"].erase(w["id"])


# ---------------------------------------------------------------- the people

static func _frighten(c: Dictionary, w: Dictionary, a: Dictionary) -> void:
	var al := _of(c["d"])
	var r: Dictionary = al["who"].get(str(w["id"]), {})
	if r.is_empty():
		r = _record(c, w, "folk", "flee")
		if (r["trip"] as Dictionary).is_empty():
			al["who"].erase(r["id"])
			return
		if int(_u(c["d"], ["cry", w["id"], int(c["at"])]) * _p("cry")) == 0:
			_shout(c, r, "alarm.cry", str(a["id"]))
	if (al["town"] as Dictionary).is_empty() or not al["foes"].has(int(a["uid"])):
		al["town"] = c["town"]
	_state(r, "flee")
	r["foe"] = str(a["id"])
	r["way"] = _way_in(c, r)
	r["turned"] = -100
	_note(c["d"], r["id"], str(c["town"]["id"]), "gone", str(a["id"]))


## Whether the far end of somebody's way is a door they can use: where they work, not a field or a street.
static func _works_in(r: Dictionary) -> bool:
	if _looped(r):   # (a festival day ends at their own door too)
		return true
	return str(r["trip"]["work"]) not in ["", "field", "patrol"]


## Whether their way is a festival day's: from their own door round to it again (GameFestivalWalk).
static func _looped(r: Dictionary) -> bool:
	return str(r["trip"]["work"]) == GameFestivalWalk.WORK


## Which way they run: -1 home, 1 to the door they work behind. The nearer, unless the creature is that way.
static func _way_in(c: Dictionary, r: Dictionary) -> int:
	var home := float(r["s"])
	var work := float(r["trip"]["length"]) - home if _works_in(r) else INF
	var first := -1 if home <= work else 1
	if _beset(c, r, first) and not _beset(c, r, -first):
		return -first
	return first


## Whether a creature stands by the next few tiles of the way that way.
static func _beset(c: Dictionary, r: Dictionary, way: int) -> bool:
	for k in [1.5, 3.5, 5.5]:
		var s := float(r["s"]) + float(way) * float(k)
		if s < 0.0 or s > float(r["trip"]["length"]):
			break
		var e := GameVillagers._at(r["trip"]["path"], s, true)
		for a in c["wild"].values():
			var near := Vector2(float(e["x"]), float(e["z"])).distance_to(_at(a))
			if near <= _p("shy") and (not r.has("x") or near < _at(r).distance_to(_at(a))):   # (one they would run toward; past one beside them they run on)
				return true
	return false


static func _put(r: Dictionary, s: float) -> void:
	var e := GameVillagers._at(r["trip"]["path"], s, s >= float(r["s"]))
	r["s"] = s
	r["x"] = e["x"]
	r["z"] = e["z"]
	r["dx"] = e["dx"]


## Whether a creature is still about: not yet done with by the guards, or near where somebody is or where the hour would have them go.
static func _danger(c: Dictionary, r: Dictionary) -> bool:
	if str(c["raid"]) != "" and str(r["w"].get("place", "")) == str(c["raid"]):
		return true
	if (c["wild"] as Dictionary).is_empty():
		return false
	var e := GameVillagers._at(r["trip"]["path"], float(GameVillagers.along(r["trip"], GameDay.hour(c["d"]))["s"]), true)
	for a in c["wild"].values():
		var state := str(c["al"]["foes"].get(int(a["uid"]), {}).get("state", ""))
		if state in ["seen", "fight"] or (state != "driven" and minf(_at(r).distance_to(_at(a)), _at(e).distance_to(_at(a))) <= _p("fear") + 4.0):
			return true
	return false


static func _folk(c: Dictionary, r: Dictionary) -> void:
	var length := float(r["trip"]["length"])
	match str(r["state"]):
		"flee":
			if int(r["t"]) <= 1:
				return   # (the start)
			if int(r["t"]) - int(r["turned"]) > 6 and _beset(c, r, int(r["way"])) and not _beset(c, r, -int(r["way"])):
				r["way"] = -int(r["way"])
				r["turned"] = r["t"]
			elif int(r["way"]) == 1 and not _works_in(r) and not _beset(c, r, -1):
				r["way"] = -1   # (there is no door that way: home as soon as the creature is off it)
			var to := float(r["s"]) + float(r["way"]) * _p("run")
			_put(r, clampf(to, 0.0, length))
			if to <= 0.0 or (to >= length and _works_in(r)):
				_state(r, "in")
				r["safe"] = float(c["at"]) + _p("linger_seconds")
			elif not _danger(c, r):
				if int(r["t"]) > 20:
					_state(r, "out")   # (a long way from any door, and it has gone)
		"in":
			if _danger(c, r):
				r["safe"] = float(c["at"]) + _p("linger_seconds")
			elif float(c["at"]) >= float(r["safe"]):
				_state(r, "out")
		"out":
			_rejoin(c, r, _p("walk"))


## On along their own way to where the hour has them, out of doors or in at either end; then they are the hour's again.
static func _rejoin(c: Dictionary, r: Dictionary, step: float) -> void:
	var on := GameVillagers.along(r["trip"], GameDay.hour(c["d"]))
	var goal := float(on["s"])
	if _looped(r) and not bool(on["out"]) and (goal <= 0.0 or goal >= float(r["trip"]["length"])):   # (home by the nearer end, whichever the day left them at)
		goal = 0.0 if float(r["s"]) < float(r["trip"]["length"]) * 0.5 else float(r["trip"]["length"])
	var to := move_toward(float(r["s"]), goal, step)
	if to == goal:
		c["al"]["who"].erase(r["id"])
		return
	_put(r, to)


# ---------------------------------------------------------------- moving

## What can be stood on, gates shut or not.
static func _walk(c: Dictionary, shut: bool) -> Callable:
	var key := "walk%s" % shut
	if not c.has(key):
		var d: GameDynasty = c["d"]
		c[key] = func(x: float, z: float) -> bool: return GameBehaviour.ground_walkable(d, floori(x), floori(z), shut, true)
	return c[key]


static func _clear(walk: Callable, from: Vector2, to: Vector2) -> bool:
	return from.distance_to(to) <= 24.0 and GameBehaviour._step_clear(walk, from, to)


## The gate to make for first, on a way from one side of a town's wall to the other: the nearest the goal that lies straight ahead (its
## middle), or INF.
static func _by_gate(c: Dictionary, at: Vector2, goal: Vector2, walk: Callable) -> Vector2:
	var id := str(c["al"]["town"]["id"])
	if GameWalls.inside(id, Vector2i(at.floor())) == GameWalls.inside(id, Vector2i(goal.floor())):
		return Vector2.INF
	var best := Vector2.INF
	for g in GameWalls.gates(id):
		var mid := Vector2(g["centre"] as Vector2i) + Vector2(0.5, 0.5)
		if at.distance_to(mid) > 0.6 and mid.distance_to(goal) < 20.0 and mid.distance_to(goal) < best.distance_to(goal) and _clear(walk, at, mid):
			best = mid
	return best


## A step of `speed` tiles toward a goal, straight when the way is clear, else along a way looked for a few cells a tick (GamePath.Search), all
## who look sharing `search_cells`. While it is looked for they stand.
static func _go(c: Dictionary, m: Dictionary, goal: Vector2, speed: float, shut: bool) -> void:
	if speed <= 0.0:
		return
	var at := _at(m)
	var walk := _walk(c, shut)
	if _clear(walk, at, goal):
		m["route"] = []
		m.erase("search")
		var p := at.move_toward(goal, speed)
		m["x"] = p.x
		m["z"] = p.y
		return
	if int(m.get("t", 0)) % 3 == 0 or m.has("gate_way") or not m.has("search"):   # (through the wall by an open gate, when it lies straight to it: most ways are that)
		var mid := _by_gate(c, at, goal, walk)
		m.erase("gate_way")
		if mid != Vector2.INF:
			var p := at.move_toward(mid, speed)
			m["x"] = p.x
			m["z"] = p.y
			m["route"] = []
			m["gate_way"] = true
			m.erase("search")
			return
	var tile := Vector2i(goal.floor())
	var route: Array = m.get("route", [])
	if (route.is_empty() and not m.has("search")) or maxi(absi(int(m["to"].x) - tile.x), absi(int(m["to"].y) - tile.y)) > 5:
		route = []
		m["to"] = tile
		m["search"] = GamePath.Search.new(GamePath.world_ground(c["d"], null, GameWorldGen.MINE_SITE, shut), Vector3i(floori(at.x), GamePath.SURFACE, floori(at.y)), Vector3i(tile.x, GamePath.SURFACE, tile.y), GamePath.data()["movers"]["walker"], int(_g("search_max")))
	if m.has("search"):
		var s: GamePath.Search = m["search"]
		var was := s.expanded
		var over := int(c["cells"]) > 0 and s.advance(int(c["cells"]))
		cells += s.expanded - was
		c["cells"] = int(c["cells"]) - (s.expanded - was)
		if not over:
			return
		m.erase("search")
		route = (s.result()["path"] as Array).slice(1).map(func(t: Vector3i) -> Vector2: return Vector2(float(t.x) + 0.5, float(t.z) + 0.5))
	while speed > 0.0 and not route.is_empty():
		var far := at.distance_to(route[0])
		at = at.move_toward(route[0], speed)
		speed -= far
		if speed >= 0.0:
			route.pop_front()
	m["route"] = route
	m["x"] = at.x
	m["z"] = at.y


# ---------------------------------------------------------------- what others see of it

## The people of a list from GameVillagers.walkers_near (`src` "street") or GameTownGuard.walkers ("watch"), those stirred where they are now
## (`alarm`: their state), without those who have gone in, and with those who are out though the hour has them in.
static func overlay(d: GameDynasty, list: Array, x: float, z: float, radius: float, src: String) -> Array:
	var who: Dictionary = d.town_alarm["who"]
	if who.is_empty():
		return list
	var out: Array = []
	var had := {}
	for w in list:
		var r: Dictionary = who.get(str(w["id"]), {})
		if r.is_empty():
			out.append(w)
			continue
		had[r["id"]] = true
		if r["state"] != "in":
			out.append(_drawn(w, r))
	for id in who:
		var r: Dictionary = who[id]
		if not had.has(id) and r["src"] == src and r["state"] != "in" and _at(r).distance_to(Vector2(x, z)) <= radius + 2.0:
			out.append(_drawn((r["w"] as Dictionary).duplicate(), r))
	return out


static func _drawn(w: Dictionary, r: Dictionary) -> Dictionary:
	w["x"] = r["x"]
	w["z"] = r["z"]
	w["dx"] = r["dx"]
	w["alarm"] = r["state"]
	w.erase("act")
	return w


## Everyone stirred who is out of doors, as a walker where they are now.
static func runners(d: GameDynasty) -> Array:
	return [] if d.town_alarm.is_empty() else overlay(d, [], 0.0, 0.0, INF, "street") + overlay(d, [], 0.0, 0.0, INF, "watch")


## The watch of the house's towns who are out after a creature, near a point: no other list names them.
static func watch_out(d: GameDynasty, x: float, z: float, radius: float) -> Array:
	return [] if d.town_alarm.is_empty() else overlay(d, [], x, z, radius, "watch")


## Whether resident `i` of a house is in it, if they are stirred: 1 in, 0 out, -1 not stirred.
static func at_home(d: GameDynasty, b: Dictionary, i: int) -> int:
	var who: Dictionary = d.town_alarm["who"]
	if who.is_empty():
		return -1
	var all := GameVillagers.residents(b)
	var r: Dictionary = who.get(str(all[i]["id"]), {}) if i < all.size() else {}
	return -1 if r.is_empty() else (1 if r["state"] == "in" and (float(r["s"]) <= 0.0 or (_looped(r) and float(r["s"]) >= float(r["trip"]["length"]))) else 0)


static func busy(d: GameDynasty, id: String) -> bool:
	return not d.town_alarm.is_empty() and (d.town_alarm["who"] as Dictionary).has(id)


## What to mark over them, as GameHomeGuard.marks gives it: {key, kind, id, foe, x, z, struck, sign, scale}. `sign` is "alert" (a guard has
## seen it), "call", "fright", "out" (a guard on the way or in the fight) or, for the creature, "foe"; `struck` ticks since a blow.
static func marks(sb: GameSandbox) -> Array:
	var out: Array = []
	if not stirred(sb.d) or sb.space != "world":
		return out
	for r in (sb.d.town_alarm["who"] as Dictionary).values():
		var sign := ""
		match str(r["state"]):
			"notice":
				sign = "alert"
			"call":
				sign = "call"
			"chase", "fight":
				sign = "out"
			"hold":
				sign = "alert" if int(r["t"]) < int(_p("mark_ticks")) * 2 else ""
			"flee":
				sign = "fright" if int(r["t"]) < int(_p("mark_ticks")) else ""
		if sign != "":
			out.append({"key": "v%s" % r["id"], "kind": "villager", "id": "", "foe": false, "x": float(r["x"]), "z": float(r["z"]), "struck": sb.tick - int(r.get("hit", -1000)), "sign": sign, "scale": float(r["w"]["scale"])})
	for f in (sb.d.town_alarm["foes"] as Dictionary).values():
		if str(f["state"]) in ["seen", "fight"]:
			out.append({"key": "c%s" % f["uid"], "kind": "creature", "id": f["id"], "foe": true, "x": float(f["x"]), "z": float(f["z"]), "struck": sb.tick - int(f["hit"]), "sign": "foe", "scale": 1.0})
	return out


# ---------------------------------------------------------------- what they say

static func _note(d: GameDynasty, id: String, place: String, how: String, foe: String) -> void:
	_of(d)["told"][id] = {"day": GameDay.day_number(d), "how": how, "foe": foe, "place": place}


## How it ended: those who went will say so, and the town talks of it.
static func _news(c: Dictionary, f: Dictionary, how: String) -> void:
	var d: GameDynasty = c["d"]
	var al: Dictionary = c["al"]
	var day := GameDay.day_number(d)
	var place := str(al["town"].get("id", ""))
	al["news"][place] = {"day": day, "how": how, "foe": f["id"]}
	for id in (al["told"] as Dictionary).keys():
		if int(al["told"][id]["day"]) != day:
			al["told"].erase(id)
		elif str(al["told"][id]["foe"]) == str(f["id"]):
			al["told"][id]["how"] = how
	for w in _out(d, int(f["uid"])):
		_note(d, w["id"], place, how, str(f["id"]))


## A short word from someone who is running, fighting or hiding ("" for anybody else).
static func say_now(d: GameDynasty, who: Dictionary, h: int, vals: Dictionary) -> String:
	if not busy(d, str(who["id"])):
		return ""
	var r: Dictionary = d.town_alarm["who"][str(who["id"])]
	var state := str(r["state"])
	if r["role"] == "guard":
		if state == "back" and hurt(d, r["id"]):
			state = "hurt"
		elif state == "call":
			state = "notice"
	var foe := str(r.get("foe", d.town_alarm["foes"].get(int(r.get("uid", -1)), {}).get("id", d.town_alarm["told"].get(r["id"], {}).get("foe", ""))))
	return GameText.cap_first(GameTalk._variant("alarm.%s.%s" % [r["role"], state], h, vals.merged({"creature": _creature_name(foe) if foe != "" else GameTalk.text("alarm.beast")}, true)))


static func hurt(d: GameDynasty, id: String) -> bool:
	return not d.town_alarm.is_empty() and float(d.town_alarm["hurt"].get(id, -INF)) > d.world_seconds


## What someone says of it the same day: whoever went or ran, and some of the others of the town ("" when nothing came).
static func say_after(d: GameDynasty, who: Dictionary, h: int, vals: Dictionary) -> String:
	if d.town_alarm.is_empty():
		return ""
	var id := str(who["id"])
	var told: Dictionary = d.town_alarm["told"].get(id, {})
	var part: bool = not told.is_empty() and int(told["day"]) == GameDay.day_number(d)
	if not part:
		told = d.town_alarm["news"].get(str(who.get("place", "")), {})
		if told.is_empty() or int(told["day"]) != GameDay.day_number(d) or h / 11 % 100 >= int(data()["speak_percent"]):
			return ""
	var of := "guard" if part and is_guard(who) else "folk"
	return GameText.cap_first(GameTalk._variant("alarm.%s.%s" % [of, told["how"]], h, vals.merged({"creature": _creature_name(str(told["foe"]))}, true)))


# ---------------------------------------------------------------- the data

static func validate() -> Array:
	var bad: Array = []
	var dat := data()
	for block in ["guards", "fight", "folk"]:
		if typeof(dat.get(block)) != TYPE_DICTIONARY:
			return ["town_alarm.json: %s is missing" % block]
	var need := {
		"guards": ["sight", "care", "call", "notice_ticks", "called_ticks", "call_ticks", "send", "out", "run", "walk", "touch", "leash", "chase_ticks", "again_ticks", "search_cells", "search_max"],
		"fight": ["ticks", "blow_ticks", "level_share", "level_min", "help", "luck", "hurt_seconds", "drive", "drive_min", "drive_ticks", "gone", "rest_seconds"],
		"folk": ["fear", "near", "shy", "run", "walk", "linger_seconds", "mark_ticks", "cry"]}
	for block in need:
		for k in need[block]:
			if not GameLoad.is_num(dat[block].get(k)) or float(dat[block][k]) <= 0.0:
				bad.append("town_alarm.json: %s.%s must be a number above 0" % [block, k])
	for k in ["look_ticks", "view_tiles", "forget_tiles", "green", "speak_percent"]:
		if not GameLoad.is_num(dat.get(k)) or float(dat[k]) < 1.0:
			bad.append("town_alarm.json: %s must be a number of 1 or more" % k)
	if not bad.is_empty():
		return bad
	var g: Dictionary = dat["guards"]
	var pace := float(GameVillagers.data()["walk"]["tiles_per_hour"]) * 24.0 / float(GameDay.data()["settings"]["day_seconds"]) * float(GameSandbox.setting("tick_seconds"))
	if int(g["send"]) > int(g["out"]) or int(g["out"]) > 12:
		bad.append("town_alarm.json: guards.send is at most guards.out, and that at most 12")
	if int(g["search_cells"]) > 64 or int(g["search_max"]) > 4000:
		bad.append("town_alarm.json: guards.search_cells is at most 64 a tick, search_max at most 4000")
	if float(g["touch"]) > float(GameSandbox.setting("contact_range")):
		bad.append("town_alarm.json: guards.touch is at most the reach of a creature (sandbox.json contact_range)")
	if float(g["care"]) >= float(g["leash"]):
		bad.append("town_alarm.json: guards.care is below guards.leash")
	if float(g["leash"]) <= 2.0 or float(g["leash"]) > 24.0 or float(dat["fight"]["gone"]) <= float(g["leash"]):
		bad.append("town_alarm.json: guards.leash is above 2 and at most 24, and a creature driven off is gone beyond it")
	if float(dat["fight"]["luck"]) >= 1.0:
		bad.append("town_alarm.json: fight.luck is below 1")
	if float(dat["folk"]["walk"]) <= pace or float(dat["folk"]["run"]) <= float(dat["folk"]["walk"]) or float(g["walk"]) <= pace or float(g["run"]) <= float(g["walk"]):
		bad.append("town_alarm.json: a walk back is quicker than a villager's own (%.2f tiles a tick, or they never catch their day up), and a run quicker than that" % pace)
	if float(dat["folk"]["near"]) > float(dat["folk"]["fear"]) or float(dat["folk"]["shy"]) > float(dat["folk"]["near"]):
		bad.append("town_alarm.json: folk.shy is at most folk.near, and that at most folk.fear")
	if float(dat["forget_tiles"]) <= float(dat["view_tiles"]) or float(dat["speak_percent"]) > 100.0:
		bad.append("town_alarm.json: forget_tiles is beyond view_tiles, and speak_percent at most 100")
	var jobs := GameVillagers.data()["jobs"].map(func(j): return str(j["id"])) as Array
	if typeof(g.get("jobs")) != TYPE_ARRAY or (g["jobs"] as Array).is_empty() or (g["jobs"] as Array).any(func(j): return str(j) not in jobs):
		bad.append("town_alarm.json: guards.jobs names at least one job of villagers.json, and no others")
	return bad
