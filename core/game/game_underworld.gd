## The underworld as a place the heir walks (roadmap items 41 and 45; data/world/underworld.json; ground: GameUnderLand; creatures:
## GameUnderLife; people and errands: GameUnderFolk). The sandbox's `space` is `world/underworld/<band>`, the spaces GameSpaces has for
## the depth bands, and its `interior` is a window of the band's blocks round the heir (`window`), so nothing far off is made or kept.
##
## Ways (`ways` in the data): the family's own mine once it has broken through (GameMine's gateway: from the gateway cell down there, or by
## Use at the mine's head), and the miners' stair under the last floor of a dungeon, there in every world. The stair leads up again at all
## times, the shaft once it is dug, and the wardens' lift for a house that has met the hold: a heir can always leave the way they came.
##
## Saved in `GameDynasty.under`, written only once the heir has been below: {at: {band, x, z, gen, place, ox, oz} (where they stand; only while
## below), seen: {band: [blocks]}, found: [caverns "c:band:n", landmarks "m:id", "hold", "boss" and the like], marks: {"k:"/"g:" + band + ":" + key: year} (the killed
## and the gathered, let go once they are back), errands: {id: {state, progress, step?, pick?}}, dug: {band: [tiles]} (GameUnderDig)}. Every list is bounded by the plan of the bands.
## Walking pays its days by distance as on the open world's ground (GameSandbox._pay_step). All dice are hashes of the seed, never the
## dynasty's; the autopilot never comes here.
class_name GameUnderworld
extends RefCounted

const NOWHERE := Vector2i(-1000000, -1000000)


static func data() -> Dictionary:
	return GameUnderLand.data()


static func setting(key: String) -> Variant:
	return GameUnderLand.setting(key)


static func text(key: String, vals: Dictionary = {}) -> String:
	return GameText.fill(str(data()["text"][key]), vals)


static func is_under(space: String) -> bool:
	return space.begins_with(GameUnderLand.ROOT)


static func here(sb: GameSandbox) -> bool:
	return is_under(sb.space)


static func band(sb: GameSandbox) -> String:
	return GameUnderLand.band_of(sb.space)


static func band_name(id: String) -> String:
	return str(data()["bands"][id]["name"])


# ---------------------------------------------------------------- what is saved

static func _list(d: GameDynasty, key: String) -> Array:
	return d.under.get(key, [])


static func found(d: GameDynasty, id: String) -> bool:
	return id in _list(d, "found")


## Notes a thing found, once: true the first time.
static func find(d: GameDynasty, id: String) -> bool:
	if found(d, id):
		return false
	var all := _list(d, "found")
	all.append(id)
	d.under["found"] = all
	return true


static func mark_key(kind: String, band_id: String, key: String) -> String:
	return "%s:%s:%s" % [kind, band_id, key]


## The years a mark holds: a killed creature ("k") is back after `foe_years`, a gathered thing ("g") after `gather_years`; the boss and its
## hoard after `boss_years`.
static func _span(id: String) -> float:
	var key := id.get_slice(":", 2)
	if not GameUnderLand.boss(key).is_empty() or data()["things"].get(key, {}).has("of"):
		return float(setting("boss_years"))
	return float(setting("foe_years" if id.begins_with("k") else "gather_years"))


static func marked(d: GameDynasty, kind: String, band_id: String, key: String) -> bool:
	var id := mark_key(kind, band_id, key)
	var m: Dictionary = d.under.get("marks", {})
	return m.has(id) and d.world.year - float(m[id]) < _span(id)


static func mark(d: GameDynasty, kind: String, band_id: String, key: String) -> void:
	var m: Dictionary = d.under.get("marks", {})
	for id in m.keys():   # (what is over is let go, so the list never grows past what stands down there)
		if d.world.year - float(m[id]) >= _span(id):
			m.erase(id)
	m[mark_key(kind, band_id, key)] = d.world.year
	d.under["marks"] = m


## The record as it loads: only what the plan knows, whole and bounded; {} for anything else.
static func load_state(v: Variant) -> Dictionary:
	var out := {}
	if typeof(v) != TYPE_DICTIONARY:
		return out
	var at: Variant = v.get("at")
	if typeof(at) == TYPE_DICTIONARY and str(at.get("band", "")) in GameUnderLand.bands() and typeof(at.get("place")) == TYPE_STRING:
		var good := true
		for k in ["x", "z", "gen", "ox", "oz"]:
			good = good and _whole(at.get(k))
		if good:
			out["at"] = {"band": str(at["band"]), "x": int(at["x"]), "z": int(at["z"]), "gen": int(at["gen"]), "place": str(at["place"]), "ox": int(at["ox"]), "oz": int(at["oz"])}
	var seen := {}
	var sv: Variant = v.get("seen")
	if typeof(sv) == TYPE_DICTIONARY:
		for b in GameUnderLand.bands():
			var list: Variant = sv.get(b)
			if typeof(list) != TYPE_ARRAY:
				continue
			var most := _across(b) * _down(b)
			var kept := {}
			for n in list:
				if _whole(n) and int(n) >= 0 and int(n) < most:
					kept[int(n)] = true
			if not kept.is_empty():
				seen[b] = kept.keys()
	if not seen.is_empty():
		out["seen"] = seen
	var known: Array = []
	var fv: Variant = v.get("found")
	if typeof(fv) == TYPE_ARRAY:
		for id in fv:
			if typeof(id) == TYPE_STRING and id not in known and _known_id(id):
				known.append(id)
	if not known.is_empty():
		out["found"] = known
	var marks := {}
	var mv: Variant = v.get("marks")
	if typeof(mv) == TYPE_DICTIONARY:
		for k in mv:
			if typeof(k) == TYPE_STRING and typeof(mv[k]) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(mv[k])) and marks.size() < int(setting("marks_max")):
				var parts := str(k).split(":")
				if parts.size() == 3 and parts[0] in ["k", "g"] and parts[1] in GameUnderLand.bands() and parts[2].length() <= 24:
					marks[str(k)] = float(mv[k])
	if not marks.is_empty():
		out["marks"] = marks
	var dug := GameUnderDig.load_dug(v.get("dug"))
	if not dug.is_empty():
		out["dug"] = dug
	var errands := GameUnderFolk.load_errands(v.get("errands"))
	if not errands.is_empty():
		out["errands"] = errands
	return out


static func _whole(v: Variant) -> bool:
	return typeof(v) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(v)) and absf(float(v)) < 1.0e9


static func _known_id(id: String) -> bool:
	var p := id.split(":")
	if id in ["hold", "still", "boss"] or data().get("bosses", {}).values().any(func(b): return str(b["found"]) == id):
		return true
	if p.size() == 2 and p[0] == "m":
		return data()["landmarks"].has(p[1])
	if p.size() == 3 and p[0] == "c" and p[1] in GameUnderLand.bands() and p[2].is_valid_int():
		var b: Dictionary = data()["bands"][p[1]]
		return int(p[2]) >= 0 and int(p[2]) < int(b["cols"]) * int(b["rows"]) + (0 if GameUnderAnnex.of(p[1]).is_empty() else 1)
	return false


static func _across(b: String) -> int:
	return ceili(float(GameUnderLand.size(b).x) / float(setting("block")))


static func _down(b: String) -> int:
	return ceili(float(GameUnderLand.size(b).y) / float(setting("block")))


# ---------------------------------------------------------------- the ways in and out

## The tile on the open world the family's shaft comes up at: the head of the mine whose ground the gateway is in, else the gateway's own
## column; NOWHERE while no mine has broken through. With `near` the mine head on that tile, when it is one.
static func shaft_head(d: GameDynasty, near: Vector2i = NOWHERE) -> Vector2i:
	var out := NOWHERE
	var lease := int(GameDelve.cfg("mines")["lease_radius"])
	for g in GameMine.gateways(d, GameDelve.site()):
		var at := Vector2i(int(g["at"][0]), int(g["at"][2]))
		var head := at
		for m in GameDelve.mines(d):
			if absi(int(m["x"]) - at.x) < lease and absi(int(m["z"]) - at.y) < lease:
				head = Vector2i(int(m["x"]), int(m["z"]))
				if head == near:
					return head
		if out == NOWHERE:
			out = head
	return out


## Whether the heir stands at the head of a mine that has broken through.
static func at_head(sb: GameSandbox) -> bool:
	return sb.space == "world" and sb.storey() == 0 and shaft_head(sb.d, sb.heir) == sb.heir and not GameDelve.mine_at(sb.d, sb.heir.x, sb.heir.y).is_empty()


## Whether the heir is in a mine beside the cell that broke through (on it, or a cell away at its depth).
static func at_gateway(sb: GameSandbox) -> bool:
	if not GameDelve.in_mine(sb):
		return false
	for g in GameMine.gateways(sb.d, GameDelve.site()):
		if int(g["at"][1]) == sb.delve_y and maxi(absi(int(g["at"][0]) - sb.heir.x), absi(int(g["at"][2]) - sb.heir.y)) <= 1:
			return true
	return false


## The dungeon the miners' stair is under.
static func stair_dungeon() -> String:
	return str(data()["ways"]["stair"]["dungeon"])


## Goes down by a way ("shaft" or "stair") from where the heir is. {ok, text}.
static func enter(sb: GameSandbox, way: String) -> Dictionary:
	var d := sb.d
	if d.battle != null or d.state != "life":
		return {"ok": false, "text": text("busy")}
	var lines: Array = []
	if way == "shaft":
		if not (at_head(sb) or at_gateway(sb)):
			return {"ok": false, "text": text("hint_shaft_blind")}
		if sb.space == "world":
			sb.outside = sb.heir
		else:
			var haul := GameDelve.haul_cart(d)   # (the cart goes up as the heir goes down)
			if haul != "":
				lines.append(haul)
			sb.delve_at = GameWorldGen.NOWHERE
			sb.delve_y = 0
	lines.append(text("in_" + way, {"h": d.heir.name}))
	var ride := GameUnderMount.going_down(d)   # (a sure-footed mount comes down, the others wait above)
	if ride != "":
		lines.append(ride)
	var from_dungeon := GameDungeons.is_dungeon(sb.space)
	if not from_dungeon and sb.space == "world":
		sb.walk_goal = GameTravel.NONE
	arrive_by(sb, str(GameUnderLand.bands()[0]), way)
	for l in lines:
		sb.log.append({"kind": "door", "text": l})
	return {"ok": true, "text": " ".join(lines + [_welcome(sb)])}


## Puts the heir at a way of a band, with everyone who follows them.
static func arrive_by(sb: GameSandbox, band_id: String, way: String) -> void:
	set_down(sb, band_id, GameUnderLand.spot(sb.d.seed_value, band_id, "way", way)["at"])


## Puts the heir on a tile of a band: the window of ground round them, those who follow, the creatures about.
static func set_down(sb: GameSandbox, band_id: String, at: Vector2i) -> void:
	sb.space = GameUnderLand.space_of(band_id)
	sb.interior = {}
	sb.denizens = []
	sb.fight_foes = []
	sb.route = []
	sb.heir = at
	sb.landed += 1
	window(sb)
	GameUnderLife.refresh(sb, true)
	sb.companions = sb._seat_companions()
	sb.walkers_in()
	note(sb)
	GameMount.sync(sb.d)   # (a mount of the deep carries again)


## The line for where they have come out, after the first sight of it is told.
static func _welcome(sb: GameSandbox) -> String:
	return text("in", {"h": sb.d.heir.name, "place": str(cavern(sb)["name"])})


## Whether a way is open to the house: it has found all that the way `needs`. No way up needs anything but the wardens' lift.
static func way_open(d: GameDynasty, way: String) -> bool:
	return (data()["ways"][way].get("needs", []) as Array).all(func(id): return found(d, str(id)))


## Why a way is shut, in words.
static func _shut(d: GameDynasty, way: String) -> String:
	var needs: Array = data()["ways"][way].get("needs", [])
	return text(str(data()["ways"][way].get("shut", "shut_" + way)), {"n": GameText.num(needs.filter(func(id): return found(d, str(id))).size()), "of": GameText.num(needs.size())})


## Leaves by the way the heir stands on. {ok, text}.
static func leave(sb: GameSandbox, way: String) -> Dictionary:
	var d := sb.d
	var w: Dictionary = data()["ways"][way]
	if not way_open(d, way):
		return {"ok": false, "text": _shut(d, way)}
	match str(w["to"]):
		"band":
			var line := text(way, {"h": d.heir.name})
			sb.log.append({"kind": "door", "text": line})
			arrive_by(sb, str(w["band"]), str(w["way"]))
			return {"ok": true, "text": line}
		"surface":
			var head := shaft_head(d, sb.outside)
			if head == NOWHERE:
				return {"ok": false, "text": text("hint_shaft_blind")}
			return _up(sb, head, text("out_shaft", {"h": d.heir.name}))
		"dungeon":
			var place := str(w["dungeon"])
			var floor_id := GameDungeonFloors.space_of(place, GameDungeonFloors.count(place))
			var door: Dictionary = GameSpaces.space("world/" + place)["door"]
			sb.outside = Vector2i(int(door["x"]), int(door["z"]))
			_forget(sb)
			d.noticed_traps = {}
			return sb.change_floor(floor_id, GameDungeonFloors.deep_stair(floor_id), text("out_stair", {"h": d.heir.name, "place": str(GameSpaces.space("world/" + place)["name"])}))
		"town":
			var town := str(w["town"])
			var a := GameTravel.arrival_tile(sb.outside, town)
			return _up(sb, a, text("out_" + way, {"h": d.heir.name, "town": str(GameWorld.place(town)["name"])}))
	return {"ok": false, "text": text("nothing")}


static func _forget(sb: GameSandbox) -> void:
	var line := GameUnderMount.going_up(sb.d)
	if line != "":
		sb.log.append({"kind": "mount", "text": line})
	sb.d.under.erase("at")
	GameMount.sync(sb.d)
	GameUnderLand.forget_blocks()


static func _up(sb: GameSandbox, at: Vector2i, line: String) -> Dictionary:
	_forget(sb)
	sb.outside = GameSettle.clear_of(at)
	sb.landed += 1
	var out := sb.go_out(line)
	sb._arrive()
	sb.remember()
	return out


## A heir who was below when the game was left stands there again, if it is still them, at the same place of the text game; `clear`: they
## got away from a fight, and come out in a cavern with nothing near.
static func resume(sb: GameSandbox, clear: bool = false) -> void:
	var at: Dictionary = sb.d.under.get("at", {})
	if at.is_empty():
		return
	if int(at["gen"]) != sb.d.gen or str(at["place"]) != str(sb.d.world.location) or sb.aboard():
		sb.d.under.erase("at")
		GameMount.sync(sb.d)   # (an heir after them, or gone elsewhere by the map: above ground)
		return
	var t := Vector2i(int(at["x"]), int(at["z"]))
	var b := str(at["band"])
	if not GameUnderLand.walkable(GameUnderDig.kind_at(sb.d, b, t.x, t.y)):
		t = Vector2i(GameUnderLand.layout(sb.d.seed_value, b)["caverns"][GameUnderLand.cavern_at(GameUnderLand.layout(sb.d.seed_value, b), t.x, t.y)]["c"])
	sb.outside = Vector2i(int(at["ox"]), int(at["oz"]))
	set_down(sb, b, t)
	if clear:
		set_down(sb, b, GameUnderLife.clear_spot(sb))


# ---------------------------------------------------------------- walking there

## The blocks round the heir in `sb.interior`, each made as it comes near and dropped when it is well behind. True when it changed.
static func window(sb: GameSandbox) -> bool:
	var b := band(sb)
	var r := int(setting("radius_blocks"))
	var n := int(setting("block"))
	var at := GameUnderLand.block_at(sb.heir.x, sb.heir.y)
	var fresh := sb.interior.is_empty()
	if sb.under_block == at and not fresh:
		return false
	for k in sb.interior.keys():
		var c := GameInterior._parse(k)
		if absi(floori(float(c.x) / n) - at.x) > r or absi(floori(float(c.y) / n) - at.y) > r:
			sb.interior.erase(k)
	for z in range(at.y - r, at.y + r + 1):
		for x in range(at.x - r, at.x + r + 1):
			var q := Vector2i(x, z)
			if fresh or maxi(absi(q.x - sb.under_block.x), absi(q.y - sb.under_block.y)) > r:
				sb.interior.merge(GameUnderDig.cells(sb.d, b, q))
	sb.under_block = at
	for s in GameUnderLand.layout(sb.d.seed_value, b)["spots"]:   # what has been gathered is gone until it is back
		if str(s["kind"]) == "node" and sb.interior.has(GameInterior.key(s["at"].x, s["at"].y)):
			_dress(sb, b, s)
	return true


static func _dress(sb: GameSandbox, b: String, s: Dictionary) -> void:
	var k := GameInterior.key(s["at"].x, s["at"].y)
	var ld := GameUnderLand.land_of(str(sb.interior[k]))
	sb.interior[k] = (GameUnderLand.FLOOR + ld) if marked(sb.d, "g", b, str(s["key"])) else ("ub_node:" + ld)


static func cavern(sb: GameSandbox) -> Dictionary:
	var lay := GameUnderLand.layout(sb.d.seed_value, band(sb))
	return lay["caverns"][GameUnderLand.cavern_at(lay, sb.heir.x, sb.heir.y)]


## After a step below: the ground ahead, where the heir stands (for the save and the hold's trade), and what is seen for the first time.
static func arrive(sb: GameSandbox) -> void:
	window(sb)
	GameUnderLife.refresh(sb)
	note(sb)


static func note(sb: GameSandbox) -> void:
	var d := sb.d
	var b := band(sb)
	d.under["at"] = {"band": b, "x": sb.heir.x, "z": sb.heir.y, "gen": d.gen, "place": str(d.world.location), "ox": sb.outside.x, "oz": sb.outside.y}
	var seen: Dictionary = d.under.get("seen", {})
	var list: Array = seen.get(b, [])
	var across := _across(b)
	for dz in [-6, 6]:
		for dx in [-6, 6]:
			var q := GameUnderLand.block_at(sb.heir.x + dx, sb.heir.y + dz)
			var n := q.y * across + q.x
			if q.x >= 0 and q.y >= 0 and q.x < across and q.y < _down(b) and n not in list:
				list.append(n)
	seen[b] = list
	d.under["seen"] = seen
	var c := cavern(sb)
	if Vector2(sb.heir).distance_to(c["c"]) <= float(c["r"]) and find(d, "c:%s:%d" % [b, int(c["i"])]):
		var line := text("first_cavern", {"h": d.heir.name, "place": str(c["name"]), "about": str(GameUnderLand.land(str(c["land"]))["about"])})
		sb.log.append({"kind": "arrive", "text": line})
		d._say(line)
		if str(c["settled"]) == "hold":
			GameUnderFolk.meet_hold(sb)
		elif str(c["settled"]) == "still":
			GameUnderTales.meet(sb)


## The window of the ground as one GamePath can search, and a walk to a tile of it (GameSandbox.set_route).
static func set_route(sb: GameSandbox, target: Vector2i) -> Dictionary:
	if target == sb.heir:
		return {"ok": true, "why": "", "steps": 0}
	var goal := target
	if not GameInterior.passable(sb.interior, goal.x, goal.y):   # (a click on a person or a vein walks up to it)
		var best := INF
		for a in GameInterior.AROUND:
			var q: Vector2i = target + a
			var dist := Vector2(q - sb.heir).length() + (100.0 if GameUnderHeat.ringed(sb, q) else 0.0)   # (and not onto a crack, if it can be helped)
			if GameInterior.passable(sb.interior, q.x, q.y) and dist < best:
				best = dist
				goal = q
		if best == INF:
			return {"ok": false, "why": text("blocked"), "steps": 0}
	if goal == sb.heir:
		return {"ok": true, "why": "", "steps": 0}
	var from := Vector3i(sb.heir.x, -1, sb.heir.y)
	var nodes := int(GameSandbox.setting("route_nodes"))
	var res := {"found": false}
	if GameUnderHeat.in_band(band(sb)) and not GameUnderHeat.is_vent(str(sb.interior.get(GameInterior.key(goal.x, goal.y), ""))):   # (round the bursting cracks, when there is a way)
		var ground := sb.floor_ground()
		ground["surface"] = func(x: int, z: int) -> Dictionary: return {"h": 0, "water": false, "biome": "plains", "block": not sb.floor_ok(float(x), float(z)) or GameUnderHeat.is_vent(str(sb.interior.get(GameInterior.key(x, z), "")))}
		res = GamePath.find(ground, from, Vector3i(goal.x, -1, goal.y), "walker", nodes)
	if not res["found"]:
		res = GamePath.find(sb.floor_ground(), from, Vector3i(goal.x, -1, goal.y), "walker", nodes)
	if not res["found"]:
		return {"ok": false, "why": text("blocked"), "steps": 0}
	for i in range(1, (res["path"] as Array).size()):
		sb.route.append(Vector2i(res["path"][i].x, res["path"][i].z))
	return {"ok": true, "why": "", "steps": sb.route.size()}


## Whether nobody should come to rest on a tile: a way, or beside a person or a thing the heir uses.
static func keep_clear(sb: GameSandbox, t: Vector2i) -> bool:
	if GameUnderLand.thing_of(str(sb.interior.get(GameInterior.key(t.x, t.y), ""))) == "way":
		return true
	for s in GameUnderLand.SIDES:
		if GameUnderLand.thing_of(str(sb.interior.get(GameInterior.key(t.x + s.x, t.y + s.y), ""))) in ["folk", "mark"]:
			return true
	return false


# ---------------------------------------------------------------- Use, and what the heir is told

## What the heir could use from where they stand: the spot, or {}.
static func usable(sb: GameSandbox) -> Dictionary:
	var sv := sb.d.seed_value
	var b := band(sb)
	var way := GameUnderLand.spot_near(sv, b, sb.heir.x, sb.heir.y, ["way"], 0.5)
	if not way.is_empty():
		return way
	var best := {}
	var best_d := float(setting("reach")) + 0.001
	for s in GameUnderLand.layout(sv, b)["spots"]:
		if str(s["kind"]) not in ["folk", "node", "mark", "thing"]:
			continue
		var dd := Vector2(s["at"] - sb.heir).length()
		if dd < best_d and not (str(s["kind"]) == "node" and marked(sb.d, "g", b, str(s["key"]))):
			best_d = dd
			best = s
	return best


## The place line: the cavern and what can be used from here.
static func status_line(sb: GameSandbox) -> String:
	var line := text("place", {"place": str(cavern(sb)["name"]), "band": band_name(band(sb))})
	var h := hint(sb)
	if h == "":
		h = GameUnderTales.hint(sb)   # (nothing to use here: where an errand leads)
	return line if h == "" else line + " " + h


static func hint(sb: GameSandbox) -> String:
	var s := usable(sb)
	if s.is_empty():
		var beast := GameUnderMount.hint(sb)
		if beast == "":
			beast = GameUnderHeat.hint(sb)
		return beast if beast != "" else GameUnderDig.hint(sb)
	var d := sb.d
	var id := str(s["id"])
	match str(s["kind"]):
		"way":
			match id:
				"shaft":
					return text("hint_shaft" if shaft_head(d) != NOWHERE else "hint_shaft_blind")
				"stair":
					return text("hint_stair", {"place": str(GameSpaces.space("world/" + stair_dungeon())["name"])})
			if not way_open(d, id):
				return _shut(d, id)
			var w: Dictionary = data()["ways"][id]
			if str(w["to"]) == "town":
				return text("hint_" + id, {"town": str(GameWorld.place(str(w["town"]))["name"])})
			var b := str(w["band"])
			return text("hint_" + id, {"ask": GameUnderLife.ask_line(d, b)} if GameUnderLand.bands().find(b) > GameUnderLand.bands().find(band(sb)) else {})
		"folk":
			return text("hint_folk", {"name": str(GameUnderFolk.def(id)["name"])})
		"node":
			return text("hint_node", {"name": str(data()["finds"][id]["name"])})
		"mark":
			return text("hint_mark", {"name": str(data()["landmarks"][id]["name"])})
	if id == "camp_fire":
		return text("hint_fire")
	if id == "listening_glass":
		return text("hint_glass")
	return _hoard_line(d, band(sb), id)


## What is said of the hoard `id` of a great beast: free to take, taken, or guarded.
static func _hoard_line(d: GameDynasty, b: String, id: String) -> String:
	var t: Dictionary = data()["things"][id]
	if hoard_open(d, b, id):
		return str(t.get("open", text("hint_hoard")))
	return text("hoard_empty") if marked(d, "g", b, id) else str(t.get("shut", text("hint_hoard_guarded")))


static func hoard_open(d: GameDynasty, b: String, id: String) -> bool:
	return marked(d, "k", b, str(data()["things"][id]["of"])) and not marked(d, "g", b, id)


## The Use action below. {ok, text, open?}.
static func use(sb: GameSandbox) -> Dictionary:
	var s := usable(sb)
	if s.is_empty():
		var beast := GameUnderMount.near(sb)
		return {"ok": false, "text": text("nothing")} if beast.is_empty() else sb.tame(str(beast["id"]))
	var id := str(s["id"])
	if str(s["kind"]) == "way":
		return leave(sb, id)
	if str(s["kind"]) == "folk":
		var said := "%s: \"%s\"" % [GameUnderFolk.def(id)["name"], GameUnderFolk.line(sb.d, id)]
		sb.log.append({"kind": "talk", "text": said})
		return {"ok": true, "text": said, "open": "under", "folk": id}
	var r := command(sb.d, {"do": "take", "band": band(sb), "key": str(s["key"])})
	for l in r["lines"]:
		sb.log.append({"kind": "dungeon", "text": str(l)})
	if bool(r["ok"]) and str(s["kind"]) == "node":
		_dress(sb, band(sb), s)
		sb.dirty.append(s["at"])
	return {"ok": r["ok"], "text": " ".join(r["lines"])}


## Everything below that changes the family, in one place (GameReplay's `under` op): {do: "take", band, key} gathers a thing, looks at a
## landmark, rests at the fire or takes the hoard; {do: "dig", band, key: "x,z"} cuts a tile of rock (GameUnderDig.cut); {do: "heat"} is the burst of a crack under the heir (GameUnderHeat.burn); {do: "folk", who, id} is an answer to one of the people (GameUnderFolk.act). Where the
## heir stands is not checked here (nor replayed). {ok, lines}.
static func command(d: GameDynasty, cmd: Dictionary) -> Dictionary:
	if d.battle != null or d.state != "life" or not d.pending_event.is_empty():
		return {"ok": false, "lines": [text("busy")]}
	match str(cmd.get("do", "")):
		"folk":
			return GameUnderFolk.act(d, str(cmd.get("who", "")), str(cmd.get("id", "")))
		"heat":
			return GameUnderHeat.burn(d)
		"dig":   # (`key` is the tile, "x,z": GameUnderDig says whether it can be cut)
			var at := str(cmd.get("key", "")).split(",")
			if str(cmd.get("band", "")) in GameUnderLand.bands() and at.size() == 2 and at[0].is_valid_int() and at[1].is_valid_int() and at[0].length() < 6 and at[1].length() < 6:
				return GameUnderDig.cut(d, str(cmd["band"]), Vector2i(int(at[0]), int(at[1])))
		"take":
			var b := str(cmd.get("band", ""))
			if b in GameUnderLand.bands():
				for s in GameUnderLand.layout(d.seed_value, b)["spots"]:
					if str(s["key"]) == str(cmd.get("key", "")) and str(s["kind"]) in ["node", "mark", "thing"]:
						return _take(d, b, s)
	return {"ok": false, "lines": [text("nothing")]}


static func _dice(d: GameDynasty, tags: Array) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = hash([d.seed_value, "under_take"] + tags)
	return r


## Gold as the house's Age pays it.
static func gold_of(d: GameDynasty, n: float) -> int:
	return maxi(1, int(round(n * GameData.enemy_scale(d.gen))))


static func _take(d: GameDynasty, b: String, s: Dictionary) -> Dictionary:
	var id := str(s["id"])
	if id == "listening_glass":
		return {"ok": true, "lines": [GameUnderTales.listen(d)]}
	if id == "camp_fire":
		return {"ok": true, "lines": d.rest_for(float(setting("rest_years"))).map(func(m): return str(m))}
	if str(s["kind"]) == "mark":
		return _look(d, id)
	var hoard: bool = data()["things"].get(id, {}).has("of")
	if hoard and not hoard_open(d, b, id):
		return {"ok": false, "lines": [_hoard_line(d, b, id)]}
	if marked(d, "g", b, str(s["key"])):
		return {"ok": false, "lines": [text("gone")]}
	var f: Dictionary = data()["things"][id] if hoard else data()["finds"][id]
	mark(d, "g", b, str(s["key"]))
	var r := _dice(d, [b, s["key"], floori(d.world.year)])
	var parts: Array = []
	var got := {}
	for m in f.get("materials", {}):
		got[str(m)] = int(f["materials"][m])
	var rows: Array = f.get("yields", [])
	if bool(f.get("one_of", false)):
		rows = [rows[r.randi_range(0, rows.size() - 1)]]
	for y in rows:
		got[str(y["material"])] = r.randi_range(int(y["min"]), int(y["max"]))
	for m in got:
		GameCraft.add_material(d, m, got[m])
		parts.append(text("gather_list", {"n": GameText.num(got[m]), "material": GameMaterials.name_of(m).to_lower()}))
	if f.has("gold"):
		var gold := gold_of(d, float(r.randi_range(int(f["gold"][0]), int(f["gold"][1]))))
		d.heir.gold += gold
		parts.push_front(text("gather_gold", {"n": GameText.num(gold)}))
	if f.has("gift"):
		d.give_item(str(f["gift"]))
		parts.append(GameItems.item_name(str(f["gift"])))
	var lines: Array = [GameText.fill(str(f.get("took", data()["text"]["hoard_first" if hoard else "gathered"])), {"h": d.heir.name, "verb": str(f.get("verb", "")), "name": GameText.a_an(str(f["name"]).to_lower()), "list": GameMessages.text("life", "list_comma").join(parts)})]
	if hoard:
		d._say(lines[0])
	for i in int(f.get("items", 1)) if f.has("item_boost") else 0:
		lines.append(GameLoot._give(d, GameLoot.roll_item(r, d.gen, float(f["item_boost"]) * GameSubclass.perk(d.heir, "rarity_mult"))))
	return {"ok": true, "lines": lines}


## A landmark: what it is every time, and what it gives the first time the house finds it.
static func _look(d: GameDynasty, id: String) -> Dictionary:
	var m: Dictionary = data()["landmarks"][id]
	var vals := {"h": d.heir.name, "name": str(m["name"]), "text": str(m["text"])}
	if not find(d, "m:" + id):
		return {"ok": true, "lines": [text("mark_again", {"name": str(m["name"]).left(1).to_upper() + str(m["name"]).substr(1), "text": str(m["text"])})] + GameUnderTales.on_look(d, id)}
	var lines: Array = [text("mark_first", vals)]
	d._say(lines[0])
	var parts: Array = []
	var xp := int(round(float(m["xp"]) * GameData.xp_level_scale(d.heir.level)))
	parts.append(text("mark_xp", {"n": GameText.num(xp)}))
	if int(m["gold"]) > 0:
		var gold := gold_of(d, float(m["gold"]))
		d.heir.gold += gold
		parts.append(text("gather_gold", {"n": GameText.num(gold)}))
	for k in m["materials"]:
		GameCraft.add_material(d, str(k), int(m["materials"][k]))
		parts.append(text("gather_list", {"n": int(m["materials"][k]), "material": GameMaterials.name_of(str(k)).to_lower()}))
	lines.append(text("mark_got", {"h": d.heir.name, "list": GameMessages.text("life", "list_comma").join(parts)}))
	if d.heir.gain_xp(xp) > 0:
		lines.append(GameMessages.text("life", "level_up_named", {"name": d.heir.name, "level": GameText.num(d.heir.level)}))
	if m.has("item_boost"):
		lines.append(GameLoot._give(d, GameLoot.roll_item(_dice(d, [id]), d.gen, float(m["item_boost"]) * GameSubclass.perk(d.heir, "rarity_mult"))))
	lines.append_array(GameUnderFolk.on_find(d, id))
	lines.append_array(GameUnderTales.on_look(d, id))
	return {"ok": true, "lines": lines}


# ---------------------------------------------------------------- the data

static func validate() -> Array:
	var bad: Array = GameUnderLand.validate()
	var dat := data()
	for k in ["finds", "landmarks", "things", "ways", "boss", "folk", "errands", "text"]:
		if typeof(dat.get(k)) != TYPE_DICTIONARY:
			bad.append("underworld.json: %s is missing" % k)
	if not bad.is_empty():
		return bad
	for id in dat["lands"]:
		for f in dat["lands"][id]["finds"]:
			if not dat["finds"].has(str(f["id"])):
				bad.append("underworld.json: the land %s has the unknown find %s" % [id, f["id"]])
	for group in ["finds", "things"]:
		for id in dat[group]:
			var f: Dictionary = dat[group][id]
			for m in (f.get("materials", {}) as Dictionary).keys() + (f.get("yields", []) as Array).map(func(y): return y["material"]):
				if not GameMaterials.has(str(m)):
					bad.append("underworld.json: %s gives the unknown material %s" % [id, m])
			for y in f.get("yields", []):
				if int(y["min"]) < 1 or int(y["max"]) < int(y["min"]):
					bad.append("underworld.json: %s must give at least 1 of %s" % [id, y["material"]])
	for id in dat["landmarks"]:
		var m: Dictionary = dat["landmarks"][id]
		if not dat["caverns"].has(str(m["cavern"])):
			bad.append("underworld.json: the landmark %s stands in no cavern" % id)
		for k in m["materials"]:
			if not GameMaterials.has(str(k)):
				bad.append("underworld.json: the landmark %s gives the unknown material %s" % [id, k])
	for code in dat["caverns"]:
		for s in dat["caverns"][code].get("spots", []):
			var from: Dictionary = {"way": dat["ways"], "folk": dat["folk"], "thing": dat["things"]}.get(str(s["kind"]), {str(s["id"]): true})
			if not from.has(str(s["id"])):
				bad.append("underworld.json: the cavern %s has the unknown %s %s" % [code, s["kind"], s["id"]])
	for id in dat["things"]:
		var t: Dictionary = dat["things"][id]
		if t.has("of") and GameUnderLand.boss(str(t["of"])).is_empty():
			bad.append("underworld.json: nobody guards %s" % id)
		if t.has("gift") and GameItems.item_def(str(t["gift"])).is_empty():
			bad.append("underworld.json: %s holds an unknown gift" % id)
	for id in dat["ways"]:
		var w: Dictionary = dat["ways"][id]
		for n in w.get("needs", []):
			if not _known_id(str(n)):
				bad.append("underworld.json: the way %s needs what nobody can find" % id)
		if w.has("needs") and not dat["text"].has(str(w.get("shut", "shut_" + str(id)))):
			bad.append("underworld.json: the way %s is shut and does not say why" % id)
		if not dat["text"].has("hint_" + str(id)):
			bad.append("underworld.json: the way %s has no hint" % id)
		match str(w["to"]):
			"band":
				if not dat["ways"].has(str(w["way"])) or not dat["bands"].has(str(w["band"])):
					bad.append("underworld.json: the way %s leads nowhere" % id)
				elif str(dat["ways"][str(w["way"])].get("way", "")) != str(id) or GameUnderLand.band_of_way(str(w["way"])) != str(w["band"]):
					bad.append("underworld.json: the way %s has no way back" % id)
				elif dat["bands"].keys().find(str(w["band"])) < dat["bands"].keys().find(GameUnderLand.band_of_way(str(id))) and w.has("needs"):
					bad.append("underworld.json: the way %s leads up and must always be open" % id)
				for k in [str(id), "way_" + str(id)]:
					if not dat["text"].has(k):
						bad.append("underworld.json: the way %s has no text %s" % [id, k])
			"dungeon":
				if str(w["dungeon"]) not in GameDungeons.dungeon_ids() or GameDungeonFloors.count(str(w["dungeon"])) < 2:
					bad.append("underworld.json: the way %s needs a dungeon of several floors" % id)
			"town":
				if str(GameWorld.place(str(w["town"])).get("type", "")) != "town":
					bad.append("underworld.json: the way %s needs a town" % id)
	for band_id in dat["bands"]:   # every way in, the people, the great beasts, and what an errand or a way asks for are in every template
		var tpl: Array = dat["bands"][band_id]["templates"].map(func(t): return "".join(PackedStringArray(t)))
		var once := {}
		for code in "".join(PackedStringArray(tpl)):
			if dat["caverns"][code].has("spots") or dat["caverns"][code].has("name"):
				once[code] = true
			elif dat["landmarks"].values().any(func(m): return str(m["cavern"]) == code):
				for all in tpl:
					if not (all as String).contains(code):
						bad.append("underworld.json: a template of %s has no %s, where a landmark stands" % [band_id, code])
		for only in dat["bands"][band_id]["joined_only"]:
			once[str(only)] = true
			once[str(dat["bands"][band_id]["joined_only"][only])] = true
		for code in once:
			for all in tpl:
				if (all as String).count(code) != 1:
					bad.append("underworld.json: a template of %s must have one %s" % [band_id, code])
	return bad
