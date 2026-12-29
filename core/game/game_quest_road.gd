## The open world's side of the notice boards' errands (GameErrands): the traveller who walks behind the heir on an escort, the ambush that waits on
## the way, and the captive of a rescue, who stands at the camp, cave, ruin or battlefield nearest the place the notice names until the
## heir has beaten those who hold them. The traveller follows by the companions' own rules (GameCompanions.walk_behind) and waits outside
## a building or a dungeon; nothing here is saved, and a house with no errand under way costs one look at an empty list.
## Run: godot --headless --path . -s res://tests/test_game_errands.gd
class_name GameQuestRoad
extends RefCounted

const LOOK_TICKS := 10               # how often (in steps of the open world) an ambush is looked for

static var _sites: Dictionary = {}   # "seed|world generation|place" -> where a captive of that place is held


# ---------------------------------------------------------------- the captive

## Where the captive of a rescue is held: {tile, name, id (the landmark's, "" with none)}. The landmark of a kind that can hide one
## nearest to the notice's place, else the place itself: a pure function of the world, worked out once.
static func site(d: GameDynasty, q: Dictionary) -> Dictionary:
	var place := str(q["objective"]["target"])
	var key := "%d|%d|%s" % [d.seed_value, d.world_gen, place]
	if _sites.has(key):
		return _sites[key]
	var a := GameTravel.anchor_tile(place)
	var out := {"tile": a, "name": GameQuests.place_name(place), "id": ""}
	var far := place.begins_with("far:")   # (held by the far place itself, on the ground beside it once the heir is by)
	if far and not GameFarPlaces.loaded_places().any(func(p): return str(p["id"]) == place):
		return out
	for r in [] if far else GameNotices.setting("site_reach"):
		var list: Array = GameWildsSites.within(d, float(a.x) + 0.5, float(a.y) + 0.5, float(r)).filter(func(lm): return str(lm["kind"]) in (GameNotices.setting("site_kinds") as Array))
		if not list.is_empty():
			out = {"tile": Vector2i(int(list[0]["x"]), int(list[0]["z"])), "name": GameWildsSites.name_of(list[0]), "id": str(list[0]["id"])}
			break
	var c := Vector2(out["tile"]) + Vector2(0.5, 0.5)
	var at := GameCompanions.free_spot(GameCompanions.walker_ok(GamePath.world_ground(d)), c, c + Vector2(1.0, 1.0))
	out["tile"] = Vector2i(floori(at.x), floori(at.y))
	if _sites.size() >= 64:
		_sites = {}
	_sites[key] = out
	return out


## The rescues still to be made: [{e, q, tile}] of those held within `reach` tiles of a point.
static func captives(d: GameDynasty, x: float, z: float, reach: float) -> Array:
	var out: Array = []
	if d.quests.active.is_empty():
		return out
	for e in GameErrands._open(d, "rescue"):
		var q := GameQuests.def(str(e["id"]))
		var a := GameTravel.anchor_tile(str(q["objective"]["target"]))
		if Vector2(a).distance_to(Vector2(x, z)) > reach + 200.0:   # (far from here: the site is not even looked for)
			continue
		var t: Vector2i = site(d, q)["tile"]
		if Vector2(float(t.x) + 0.5, float(t.y) + 0.5).distance_to(Vector2(x, z)) <= reach:
			out.append({"e": e, "q": q, "tile": t})
	return out


static func _beside(sb: GameSandbox) -> Dictionary:
	if sb.space != "world" or sb.storey() > 0:
		return {}
	var list := captives(sb.d, sb.heir_point().x, sb.heir_point().y, float(GameNotices.setting("captive_reach")))
	return {} if list.is_empty() else list[0]


## The place line beside a captive, "" with none.
static func hint(sb: GameSandbox) -> String:
	var c := _beside(sb)
	return "" if c.is_empty() else GameErrands.text("hint_captive", {"who": GameErrands.who_name(c["q"])})


## Use beside a captive: the fight with those who hold them ({} with none beside the heir).
static func use(sb: GameSandbox) -> Dictionary:
	var c := _beside(sb)
	if c.is_empty():
		return {}
	var d := sb.d
	var e: Dictionary = c["e"]
	if GameCreative.peaceful(d):   # (no one fights an heir of a peaceful house: the captors slip away)
		return _freed(sb, e)
	if not GameErrands.fight(d, c["q"], str(c["q"]["objective"]["target"]), int(d.world.year * 4.0)):
		return {"ok": false, "text": GameBuild.text("nothing_to_use")}
	var line := GameErrands.text("captors", {"foes": GameErrands.foe_names(d), "who": GameErrands.who_name(c["q"])})
	_on_map(sb, e, Vector2(c["tile"]) + Vector2(0.5, 0.5), "captors")
	sb.log.append({"kind": "fight", "text": line})
	return {"ok": true, "text": line}


static func _on_map(sb: GameSandbox, e: Dictionary, at: Vector2, what: String) -> void:
	GameTraffic._on_map(sb, at, [at])
	sb.fight_site = {"id": what, "quest": str(e["id"])}


static func _freed(sb: GameSandbox, e: Dictionary) -> Dictionary:
	var said: Array = []
	GameErrands.set_free(sb.d, e, said)
	for m in said:
		sb.d._say(str(m))
		sb.log.append({"kind": "site", "text": str(m)})
	sb.drop_news.append({"text": str(said[0]), "kind": "news", "bad": false})
	return {"ok": true, "text": str(said[0])}


## After a fight begun here (GameSandbox._after_landmark_fight): the captors beaten, the captive is free. (What an ambush came to GameErrands has told.)
static func after_fight(sb: GameSandbox, site_of: Dictionary) -> void:
	if str(site_of["id"]) != "captors":
		return
	var e := sb.d.quests.entry(str(site_of["quest"]))
	if e.is_empty() or sb.d.quests.is_complete(e):
		return
	if sb.d.last_result == "victory":
		_freed(sb, e)
	else:
		sb.log.append({"kind": "site", "text": GameErrands.text("captors_fled", {"who": GameErrands.who_name(GameQuests.def(str(e["id"])))})})


## Winning a landmark's own fight frees whoever is held there too.
static func site_won(sb: GameSandbox, lm: Dictionary) -> void:
	if sb.d.quests.active.is_empty():
		return
	for e in GameErrands._open(sb.d, "rescue"):
		if str(site(sb.d, GameQuests.def(str(e["id"])))["id"]) == str(lm["id"]):
			_freed(sb, e)


## Pins on the map where an errand leads now: the board that pays, the town where a traveller waits, or the place someone is held. Returns
## the name of the place pinned, "" for none.
static func pin(d: GameDynasty, id: String) -> String:
	var e := d.quests.entry(id)
	var q := GameQuests.def(id)
	if e.is_empty() or q.is_empty():
		return ""
	if GameQuests.kind(q) == "rescue" and not d.quests.is_complete(e):
		var s := site(d, q)
		var nm := "%s (%s)" % [GameErrands.who_name(q), s["name"]]
		return nm if GameTravel.set_pin_point(d, s["tile"].x, s["tile"].y, nm) else ""
	if q.has("npc"):
		if not d.quests.is_complete(e) and GameQuests.kind(q) in ["visit", "deliver"]:
			var place := str(q["objective"]["target"])
			return _pin_place(d, place)
		if GameNpcQuests.found_still(d, q):   # (back to whoever asked)
			var at := GameNpcQuests.spot(d, str(q["npc"]))
			var who := GameText.cap_first(GameNpcQuests.asker(d, q))
			return who if GameTravel.set_pin_point(d, at.x, at.y, who) else ""
	var town := str(q["giver"]) if e.has("waits") else GameQuests.pay_town(q)
	return _pin_place(d, town)


static func _pin_place(d: GameDynasty, place: String) -> String:
	var nm := GameQuests.place_name(place)
	if place.begins_with("far:"):   # (a far place is known by its id only while the heir is by it)
		var t := GameTravel.anchor_tile(place)
		return nm if t != GameTravel.NONE and GameTravel.set_pin_point(d, t.x, t.y, nm) else ""
	return nm if GameTravel.set_pin(d, place) else ""


# ---------------------------------------------------------------- the traveller

## One step of the open world: the travellers walk behind the heir (`view` is the companions' own), and what waits on the road comes. True
## when a fight has begun.
static func step(sb: GameSandbox, view: Dictionary) -> bool:
	var d := sb.d
	if d.quests.active.is_empty() and sb.travellers.is_empty():
		return false
	var want := GameErrands.escorts(d)
	if want.is_empty():
		sb.travellers = []
		return false
	var have := {}
	for a in sb.travellers:
		have[str(a["id"])] = a
	var first := d.party.members.size() + sb.kept_walkers.size()
	var list: Array = []
	for e in want:
		var id := str(e["id"])
		list.append(have[id] if have.has(id) else GameCompanions.seat(first + list.size(), id, sb.heir_point().x, sb.heir_point().y, view["walkable"]))
	sb.travellers = list if sb.aboard() else GameCompanions.walk_behind(list, view, first)
	if sb.tick % LOOK_TICKS != 0:
		return false
	for e in want:
		if waits_at(d, e, sb.heir) and spring(sb, e):
			return true
	return false


## Whether the ambush for a traveller waits at a tile: past its share of the way from the town they set out from, outside every town.
static func waits_at(d: GameDynasty, e: Dictionary, t: Vector2i) -> bool:
	if not GameErrands.ambush_due(e):
		return false
	var q := GameQuests.def(str(e["id"]))
	var from := GameTravel.anchor_tile(str(q["giver"]))
	var way := Vector2(from).distance_to(Vector2(GameTravel.anchor_tile(str(q["objective"]["target"]))))
	var share := lerpf(float(GameNotices.setting("ambush_from")), float(GameNotices.setting("ambush_to")), GameErrands.keyed(str(e["id"]), "share")) + float(e.get("met", 0)) * float(GameNotices.setting("ambush_again"))
	return Vector2(from).distance_to(Vector2(t)) >= share * way and not GameSandbox.in_town(t.x, t.y)


## Where on a way walked from the map (GameWalkTrip) an ambush waits: the index of the tile, -1 for none.
static func on_path(d: GameDynasty, path: Array) -> int:
	if d.quests.active.is_empty() or GameCreative.peaceful(d):
		return -1
	var due := GameErrands.escorts(d).filter(func(e): return GameErrands.ambush_due(e))
	if due.is_empty():
		return -1
	for i in range(1, path.size()):
		for e in due:
			if waits_at(d, e, path[i]):
				return i
	return -1


## Starts the ambush where the heir stands, if one waits there: true when a fight has begun.
static func spring(sb: GameSandbox, e: Dictionary) -> bool:
	var d := sb.d
	if d.battle != null or d.state != "life" or sb.space != "world" or sb.storey() > 0 or sb.aboard() or GameMount.flying(sb) or GameCreative.peaceful(d):
		return false
	var line := GameErrands.ambush(d, e)
	if line == "":
		return false
	_on_map(sb, e, sb.heir_point() + Vector2(1.0, 0.0), "ambush")
	sb.log.append({"kind": "fight", "text": line})
	return true


## Every ambush that waits where the heir stands (a walk from the map stopped there).
static func spring_here(sb: GameSandbox) -> bool:
	return GameErrands.escorts(sb.d).any(func(e): return waits_at(sb.d, e, sb.heir) and spring(sb, e))


# ---------------------------------------------------------------- for the screen

## The travellers and captives within `reach` tiles of a point as the screen draws townsfolk (GameVillagers.walkers_near): nothing with no errand.
static func people(sb: GameSandbox, x: float, z: float, reach: float) -> Array:
	var d := sb.d
	var out: Array = []
	if sb.space != "world":
		return out
	out.append_array(GameFarmland.folk(d, x, z, reach))   # (and the farmers at work outside the towns)
	out.append_array(GameFestival.folk(d, x, z, reach))   # (those who keep the stands of a festival, and its crowd)
	if d.quests.active.is_empty():
		return out
	if not sb.aboard():
		for a in sb.travellers:
			var q := GameQuests.def(str(a["id"]))
			if not q.is_empty() and Vector2(float(a["x"]), float(a["z"])).distance_to(Vector2(x, z)) <= reach:
				out.append(_figure(q, float(a["x"]), float(a["z"]), 1 if sb.heir_point().x >= float(a["x"]) else -1, "traveller"))
	for c in captives(d, x, z, reach):
		out.append(_figure(c["q"], float(c["tile"].x) + 0.5, float(c["tile"].y) + 0.5, 1, "captive"))
	return out


static func _figure(q: Dictionary, x: float, z: float, dx: int, what: String) -> Dictionary:
	var w: Dictionary = q["who"]
	return {"id": "q:" + str(q["id"]), "class": str(w["class"]), "race": str(w["race"]), "color": str(w["color"]), "creature": "", "scale": GameVillagers.scale_of(str(w["race"])), "x": x, "z": z, "dx": dx,
		"job": GameErrands.text(what, {"who": str(w["name"])}), "job_id": what, "place": "", "gate": ""}
