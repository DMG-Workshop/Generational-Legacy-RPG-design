## The home's guards go out to meet the raiders (roadmap item 61): while a raid waits for its answer (GameRaids) and the heir is on the
## family's ground in the open world, the raiders are there to be seen, and the guards leave their posts, go to the nearest and fight
## (GameStandoff, which a town's watch can share). Who goes: companions ordered to guard or watch who are on that ground, and the grown
## guard creatures of the ranch, the same who count in GameRaids.defence_of.
## **What is seen is what is reckoned, once.** The blows fall by the raid's own odds (GameRaids.beat_off_chance) and settle nothing: the
## event asks as it always has (`ready`: the screen opens it when they have met), its choice is resolved by the same rules and dice as
## from the text screen, and the raiders then run, break in or leave as it came out (GameDynasty.raid_end). So being there is never
## better or worse than being away, no gold or experience comes of it, and nobody is hurt by it but as GameRaids says.
## With the heir away, or nobody to send, nothing happens and the raid waits as before. Runtime only (GameSandbox.standoff): nothing is
## saved and no dice of the dynasty's are drawn. Settings: `field` in data/creatures/raids.json.
class_name GameHomeGuard
extends RefCounted

const POCKET := 12   # fewer tiles than this shut in together are a pocket (a sealed room), not the home's yard
const ORDERS := ["guard", "watch"]
const SETTINGS := ["reach", "tiles_per_tick", "spawn_min", "hold_at", "posts_at", "guards_max", "raiders_max", "march_every", "march_max", "gather_ticks", "clash_ticks", "linger_ticks"]


static func rules() -> Dictionary:
	return GameRaids.data()["field"]


## Whether the heir is on the family's ground, out of doors.
static func here(sb: GameSandbox) -> bool:
	return sb.space == "world" and sb.d.state == "life" and GameBuild.in_claim(sb.d, sb.heir.x, sb.heir.y)


## The creatures who come in a raid of this kind: those the heir would meet by riding out (the event's own fight).
static func band(kind: String) -> Array:
	return (_fight_of(kind).get("foes", []) as Array).slice(0, int(rules()["raiders_max"]))


## The fight of riding out against a raid of this kind, as its event has it ({} for one that has none).
static func _fight_of(kind: String) -> Dictionary:
	for c in GameEvents.event_def(str(GameRaids.data()["kinds"][kind]["event"])).get("choices", []):
		for o in (c["outcomes"] as Dictionary).values():
			if o.has("fight"):
				return o["fight"]
	return {}


## The guards who can go: [{key, kind ("companion", "walker" or "home"), id, species, at, post}]; `at` and `post` of a creature at home are
## given by `_posts`.
static func guards(sb: GameSandbox) -> Array:
	var d := sb.d
	var out: Array = []
	var able := GameRaids.defenders(d).map(func(c): return c["id"])
	for a in sb.companions:
		if str(a["id"]) in able and GameCompanions.order_of(d, str(a["id"])) in ORDERS and not a.has("aboard"):
			var t := Vector2i(floori(float(a["x"])), floori(float(a["z"])))
			if GameBuild.in_claim(d, t.x, t.y):
				out.append({"key": "p%s" % a["id"], "kind": "companion", "id": a["id"], "at": t, "post": null})
	var ridden := GameMount.mounted(d)
	for e in d.roster:
		var w := GameRanch.work_of(str(e["species"]))
		if w.is_empty() or str(w["kind"]) != "guard" or GameRanch.work_share(e) <= 0.0 or int(e["id"]) == int(ridden.get("id", -1)) or GameMount.rider_of(d, e) != "":
			continue
		var g := {"key": "g%d" % int(e["id"]), "kind": "home", "id": int(e["id"]), "species": str(e["species"]), "at": null, "post": null}
		for a in sb.kept_walkers:   # one the heir has sent along goes from the heir's side, and back to it
			if int(a["cid"]) == int(e["id"]):
				g["kind"] = "walker"
				g["at"] = Vector2i(floori(float(a["x"])), floori(float(a["z"])))
		out.append(g)
	return out.slice(0, int(rules()["guards_max"]))


## One tick (GameSandbox.step, before the companions move). Costs a look at two dictionaries when no raid waits and none is being seen off.
## `afloat`: the heir is aboard the family's boat, so not on the ground.
static func tick(sb: GameSandbox, afloat: bool = false) -> void:
	var s := sb.standoff
	if s.is_empty() and sb.d.pending_event.is_empty():
		return
	var kind := GameRaids.waiting(sb.d)
	if afloat or not here(sb):
		stand_down(sb)
		return
	if kind != "" and (s.is_empty() or s["phase"] == "posts"):
		_begin(sb, kind)
		return
	if s.is_empty():
		return
	match str(s["phase"]):
		"none":   # nobody who could be sent
			if kind == "":
				sb.standoff = {}
			return
		"scan":
			if kind == "":
				sb.standoff = {}
			else:
				_scan(sb, s)
			return
	if kind == "" and str(s["phase"]) in ["march", "clash", "ask"]:   # it has been settled
		var end: Dictionary = sb.d.raid_end
		_end(sb, "parted" if end.is_empty() else ("held" if bool(end["held"]) else "taken"))
	_rebuilt(sb, s)
	_keep_guards(sb, s)
	var out := GameStandoff.step(s, GameRaids.beat_off_chance(sb.d, str(s["kind"])), sb.heir)
	if out == "met" or (out == "ask" and int(s["met"]) == 0):
		_tell(sb, "field_met" if out == "met" else "field_apart")
	_move_agents(sb, s)


## Whether the raid now asks for its answer over the map: they have met, and the heir is by.
static func ready(sb: GameSandbox) -> bool:
	return str(sb.standoff.get("phase", "")) == "ask" and GameRaids.waiting(sb.d) != ""


## Everyone back to their own affairs and the raiders out of sight (the heir has left the ground: the raid waits as it did).
static func stand_down(sb: GameSandbox) -> void:
	if sb.standoff.is_empty():
		return
	sb.standoff = {}
	_move_agents(sb, {"guards": []})


## A fight is over (GameSandbox.after_fight): if it was the heir riding out against the raiders, they are gone.
static func after_fight(sb: GameSandbox) -> void:
	if str(sb.standoff.get("phase", "")) in ["march", "clash", "ask"] and GameRaids.waiting(sb.d) == "":
		_end(sb, "fought")


static func _end(sb: GameSandbox, how: String) -> void:
	GameStandoff.finish(sb.standoff, how)
	_tell(sb, "field_" + how)


static func _tell(sb: GameSandbox, key: String) -> void:
	var line := GameRaids.text(key, {"who": GameText.cap_first(str(sb.standoff["who"])), "raiders": sb.standoff["who"]})
	sb.log.append({"kind": "guard", "text": line})
	sb.drop_news.append({"kind": "raid", "text": line})   # (the screen tells each as a toast)


# ---------------------------------------------------------------- the ground

static func _begin(sb: GameSandbox, kind: String) -> void:
	sb.d.raid_end = {}
	if band(kind).is_empty() or guards(sb).is_empty():
		sb.standoff = {"phase": "none"}
		return
	var b := GameBuild.base()
	var mid := Vector2i(floori(float(b["x"])), floori(float(b["z"])))
	var r := int(rules()["reach"])
	var tiles: Array = []
	for x in range(-r, r + 1):
		for z in range(-r, r + 1):
			if x * x + z * z <= r * r and GameBuild.in_claim(sb.d, mid.x + x, mid.y + z):
				tiles.append(mid + Vector2i(x, z))
	tiles.sort_custom(func(p, q): return (p - mid).length_squared() < (q - mid).length_squared() or ((p - mid).length_squared() == (q - mid).length_squared() and p < q))
	sb.standoff = {"phase": "scan", "kind": kind, "tiles": tiles, "i": 0, "ground": {}, "links": {}, "doors": {}, "built": sb.d.built.duplicate()}


static func _climb() -> int:
	return int(GamePath.data()["movers"]["walker"]["max_climb"])


## Looks at the next few tiles of the family's ground (first what can be stood on, then the steps between), so no tick does it all.
static func _scan(sb: GameSandbox, s: Dictionary) -> void:
	var tiles: Array = s["tiles"]
	var n := tiles.size()
	var world := GamePath.world_ground(sb.d)
	for _k in int(rules()["tiles_per_tick"]):
		var i := int(s["i"])
		if i >= n * 2:
			_muster(sb, s)
			return
		if i < n:
			var h: Variant = _height(world, tiles[i])
			if h != null:
				s["ground"][tiles[i]] = h
			if str(sb.d.built.get(GameBuild.key(tiles[i].x, GameBuild.SURFACE, tiles[i].y), "")) == "door":
				s["doors"][tiles[i]] = true
		elif s["ground"].has(tiles[i - n]):
			s["links"][tiles[i - n]] = GameStandoff.links_of(s["ground"], tiles[i - n], _climb())
		s["i"] = i + 1


## The height of a tile a walker can stand on (BUILT on a floor or a door), or null.
static func _height(world: Dictionary, t: Vector2i) -> Variant:
	var c := Vector3i(t.x, GamePath.SURFACE, t.y)
	if not GamePath.passable(world, c, GamePath.data()["movers"]["walker"]):
		return null
	return GameStandoff.BUILT if (world["built"] as Dictionary).has(GamePath.key(c)) else int(world["surface"].call(t.x, t.y)["h"])


## The ground is known: the home is its open tile nearest the middle (never a corner shut off from the rest), the creatures stand at
## their posts round it, and the raiders are at its edge.
static func _muster(sb: GameSandbox, s: Dictionary) -> void:
	var home := GameWorldGen.NOWHERE
	var ways := {}
	var shut := {}
	for t in s["tiles"]:
		if s["ground"].has(t) and not shut.has(t):
			ways = GameStandoff.field(s["links"], t)
			if ways.size() >= POCKET:
				home = t
				break
			shut.merge(ways)
	var who := guards(sb) if not GameWorldGen.is_nowhere(home) else []
	_posts(who, home, ways.keys().filter(func(t): return int(s["ground"][t]) != GameStandoff.BUILT), sb.heir)
	var kind := str(s["kind"])
	var made: Dictionary = {}
	if not who.is_empty():
		made = GameStandoff.make({"ground": s["ground"], "links": s["links"], "doors": s["doors"], "home": home, "guards": who, "foes": band(kind), "rules": rules(),
			"roll": [sb.d.seed_value, "raid_field", sb.d.gen, int(sb.d.flags.get(str(GameRaids.setting("counter_flag")), 0))]})
	if made.is_empty():
		sb.standoff = {"phase": "none"}
		return
	made["kind"] = kind
	made["built"] = s["built"]
	made["who"] = str(GameRaids.data()["kinds"][kind]["who"]).format({"house": GameRivals.house_of_raid(sb.d)})
	sb.standoff = made
	_tell(sb, "field_seen")


## Gives each creature at home its post: spaced round the home, each on a tile of its own out of doors (`open`).
static func _posts(who: Array, home: Vector2i, open: Array, heir: Vector2i) -> void:
	var at_home := who.filter(func(g): return g["kind"] == "home")
	var used := {heir: true}
	for i in at_home.size():
		var want := Vector2(home) + Vector2.from_angle(TAU * (float(i) / float(at_home.size()) + 0.125)) * float(rules()["posts_at"])
		var best := home
		var best_d := INF
		for t in open:
			var dist := Vector2(t).distance_squared_to(want)
			if dist < best_d and not used.has(t):
				best_d = dist
				best = t
		used[best] = true
		at_home[i]["at"] = best
		at_home[i]["post"] = best


## What the family has built or taken down since the last look (only when it has).
static func _rebuilt(sb: GameSandbox, s: Dictionary) -> void:
	var built := sb.d.built
	if s["phase"] == "posts" or built.size() == (s["built"] as Dictionary).size():
		return
	var world := GamePath.world_ground(sb.d)
	for k in built.keys() + (s["built"] as Dictionary).keys():
		if built.has(k) != s["built"].has(k):
			var p := str(k).split(",")
			var t := Vector2i(int(p[0]), int(p[2]))
			if int(p[1]) == GameBuild.SURFACE and (t - (s["home"] as Vector2i)).length() <= float(rules()["reach"]) and GameBuild.in_claim(sb.d, t.x, t.y):
				GameStandoff.change(s, t, _height(world, t), _climb())
	s["built"] = built.duplicate()


## A guard who has left the family, been sent along, taken a rider or fallen too low to stand is not at their post any more.
static func _keep_guards(sb: GameSandbox, s: Dictionary) -> void:
	s["guards"] = (s["guards"] as Array).filter(func(g):
		match str(g["kind"]):
			"companion":
				return sb.companions.any(func(a): return a["id"] == g["id"])
			"walker":
				return sb.kept_walkers.any(func(a): return int(a["cid"]) == int(g["id"]))
		var e := GameRanch.find(sb.d, int(g["id"]))
		return not e.is_empty() and not bool(e.get("mounted", false)) and not sb.kept_walkers.any(func(a): return int(a["cid"]) == int(g["id"])))


## The companions and creatures of the party who are out stand where the fight has them (`held`: they take no step of their own); the
## others are let go, back to their own orders.
static func _move_agents(sb: GameSandbox, s: Dictionary) -> void:
	var out := {}
	for g in s["guards"]:
		out[g["key"]] = g
	for a in sb.companions + sb.kept_walkers:
		var g: Dictionary = out.get("g%d" % int(a["cid"]) if a.has("cid") else "p%s" % a["id"], {})
		if g.is_empty() or g["kind"] == "home":
			a.erase("held")
			continue
		a["held"] = true
		a["mode"] = "work" if s["phase"] == "clash" else "intercept"
		a["route"] = []
		a["x"] = float(g["at"].x) + 0.5
		a["z"] = float(g["at"].y) + 0.5


## The raiders and the creatures at their posts, as agents the screen draws like any creature ({uid, id, x, z, side}); only on the
## open world's ground. They are not in `sb.creatures`: nothing chases, tames or fights them.
static func figures(sb: GameSandbox) -> Array:
	var out: Array = []
	if sb.standoff.is_empty() or not sb.standoff.has("n") or sb.space != "world":
		return out
	for g in sb.standoff["guards"]:
		if g["kind"] == "home":
			out.append({"uid": g["key"], "id": g["species"], "x": float(g["at"].x) + 0.5, "z": float(g["at"].y) + 0.5})
	var foes: Array = sb.standoff["foes"]
	var level := raider_level(sb)
	for i in foes.size():
		if not bool(foes[i]["gone"]):
			out.append({"uid": "raid%d" % i, "id": foes[i]["id"], "x": float(foes[i]["at"].x) + 0.5, "z": float(foes[i]["at"].y) + 0.5, "raider": true, "level": level})
	return out


## The level of those who come: what the heir would meet by riding out (the event's own fight), or by leading the town's defence.
static func raider_level(sb: GameSandbox) -> int:
	var s := sb.standoff
	if s.has("town"):
		return GameWatch.host_level(sb.d, GameKingdom.holding(sb.d, str(s["town"])))
	return GameEvents.fight_level(sb.d, _fight_of(str(s["kind"])))


## The raiders the heir can see now (none lost in the fog), as `figures` gives them: what a click names and the minimap shows.
static func raiders(sb: GameSandbox) -> Array:
	if sb.standoff.is_empty():
		return []
	return figures(sb).filter(func(a): return a.has("raider") and GameWeatherFx.seen_by_heir(sb.d, sb.heir_point(), float(a["x"]), float(a["z"])))


## What a raider is, as GameSandbox.name_at names a creature: {kind "raider", name, id, uid, level, con}.
static func named(sb: GameSandbox, a: Dictionary) -> Dictionary:
	return {"kind": "raider", "name": str(GameCombat.creature_def(str(a["id"])).get("name", a["id"])), "id": str(a["id"]), "uid": str(a["uid"]), "level": int(a["level"]), "con": sb.con(int(a["level"]))}


## One line on who they are and what the heir can do about them: they are not fought one by one, their event asks once they are met.
static func about(sb: GameSandbox) -> String:
	var s := sb.standoff
	var key := "raider_over" if str(s.get("phase", "")) == "end" else "raider_about"
	if s.has("town"):
		return GameWatch.text(key, {"who": GameKingdom.sentence(str(s["who"])), "town": s["name"]})
	return GameRaids.text(key, {"who": GameText.cap_first(str(s["who"]))})


## Where one of the guards nearest the heir stands (GameWorldGen.NOWHERE with none): where to go to stand with them.
static func nearest_guard(sb: GameSandbox) -> Vector2i:
	var best := GameWorldGen.NOWHERE
	for g in sb.standoff.get("guards", []):
		if GameWorldGen.is_nowhere(best) or ((g["at"] as Vector2i) - sb.heir).length_squared() < (best - sb.heir).length_squared():
			best = g["at"]
	return best


## What to mark over the fighters while the raid is on: [{key (as the screen draws them), kind, id (its species), foe, x, z, struck (ticks since they were hit)}].
static func marks(sb: GameSandbox) -> Array:
	var out: Array = []
	var s := sb.standoff
	if not s.has("n") or s["phase"] == "posts" or sb.space != "world":
		return out
	var add := func(a: Dictionary, key: String, kind: String, foe: bool) -> void:
		out.append({"key": key, "kind": kind, "id": a.get("species", a["id"]), "foe": foe, "x": float(a["at"].x) + 0.5, "z": float(a["at"].y) + 0.5, "struck": int(s["n"]) - int(a["hit"])})
	for g in s["guards"]:
		add.call(g, {"companion": "p%s", "walker": "k%s", "home": "cg%s", "watch": "v%s"}[g["kind"]] % g["id"], {"companion": "companion", "watch": "villager"}.get(g["kind"], "creature"), false)
	for i in (s["foes"] as Array).size():
		if not bool(s["foes"][i]["gone"]):
			add.call(s["foes"][i], "craid%d" % i, "creature", true)
	return out


## Problems with the `field` settings and words, one line each (GameRaids.validate).
static func errors(dat: Dictionary) -> Array:
	var bad: Array = []
	var f: Variant = dat.get("field")
	if typeof(f) != TYPE_DICTIONARY:
		return ["raids.json: field is missing"]
	for k in SETTINGS:
		if not GameLoad.is_num(f.get(k)) or float(f[k]) < 1.0 or float(f[k]) != floorf(float(f[k])):
			bad.append("raids.json: field.%s must be a whole number of 1 or more" % k)
	if bad.is_empty() and (int(f["reach"]) > 24 or int(f["tiles_per_tick"]) > 200 or int(f["guards_max"]) > 12 or int(f["raiders_max"]) > 8):
		bad.append("raids.json: field asks for too much a tick (reach to 24, tiles_per_tick to 200, guards_max to 12, raiders_max to 8)")
	for k in ["field_seen", "field_met", "field_apart", "field_held", "field_taken", "field_parted", "field_fought", "raider_about", "raider_over"]:
		if not (dat["text"] as Dictionary).has(k):
			bad.append("raids.json: text.%s is missing" % k)
	return bad
