## The raised dead (GameRaiseDead) on the open world: those with the heir walk behind them as companions on `follow` do (the same ring,
## routes, river crossings and catch-up, GameCompanions.walk_behind), and those a town's guards turned away (GameUndeadWelcome) stand and
## wait outside its walls near the gate the heir came in by. The waiting spot is worked out from a keyed hash (`spot`: open ground a
## walker can stand on, off the road, clear of the gate, the signposts and the wall, apart from one another); a town with no gate has them
## wait at the edge of its ground, on the heir's side. They walk between the two: to the spot when turned away, back to the heir when
## the gate's fee is paid or the heir leaves the town (`note`), put there at once only when the way is too long or is not found.
## Runtime only (GameSandbox.dead_walkers): nothing here is saved, no die is drawn, and a house with no dead costs nothing. All
## numbers are undead_welcome.json `stand`.
## Run: godot --headless --path . -s res://tests/test_game_dead_walk.gd
class_name GameDeadWalk
extends RefCounted

const STAND := ["reach", "search", "apart", "road_gap", "gate_gap", "post_gap", "wall_gap", "sight_gap", "sight_rise", "leave_margin", "walk_max", "walk_slack"]


static func setting(key: String) -> float:
	return float((GameUndeadWelcome.data()["stand"] as Dictionary)[key])


# ---------------------------------------------------------------- where the heir is

## Notes whether the heir has left the ground of the town whose guards mind the dead: off it (by `leave_margin` tiles, so walking along
## the edge does not flip it) the dead are with the heir (GameDynasty.undead_along), back on it those not let in wait outside again. The
## line of each goes to the sandbox's log only. `quiet` says nothing (the open world has just been opened).
static func note(sb: GameSandbox, quiet: bool = false, sailing: bool = false) -> void:
	var d := sb.d
	var was := sb.dead_along
	if d.undead.is_empty() or GameUndeadWelcome.stance(str(d.world.location)) == "":
		sb.dead_along = false
	elif sb.space == "world":   # (indoors they stay as they were at the door)
		if _on_ground(d, sb.heir):
			sb.dead_along = false
		elif not was and _well_off(d, sb.heir) and (quiet or not sailing or sb.dead_walkers.all(func(a: Dictionary) -> bool: return a.has("aboard"))):   # (those left on the shore cannot follow over the water: they come once the heir is ashore)
			sb.dead_along = true
	d.undead_along = sb.dead_along
	if quiet or was == sb.dead_along or d.undead.is_empty():
		return
	var line := GameUndeadWelcome.back_line(d) if not sb.dead_along else GameUndeadWelcome.left_line(d)
	if line != "":
		sb.log.append({"kind": "arrive", "text": line})


static func _on_ground(d: GameDynasty, t: Vector2i) -> bool:
	return str(GameSpaces.space(GameSpaces.at_tile(t.x, t.y)).get("place", "")) == str(d.world.location)


static func _well_off(d: GameDynasty, t: Vector2i) -> bool:
	var m := int(setting("leave_margin"))
	for dir in GamePath.DIRS8:
		if _on_ground(d, t + (dir as Vector2i) * m):
			return false
	return true


# ---------------------------------------------------------------- where they wait

## The gate of `place` nearest a tile ({} for a town with none), the first of its list on a tie.
static func gate_for(place: String, near: Vector2i) -> Dictionary:
	var best := {}
	var best_d := INF
	for g in GameWalls.gates(place):
		var dist := Vector2((g["outer"] as Vector2i) - near).length_squared()
		if dist < best_d:
			best_d = dist
			best = g
	return best


## Whether a tile is outside a town: not within its wall, or, for a town with none, not on its ground.
static func _outside(place: String, walled: bool, t: Vector2i) -> bool:
	if walled:
		return not GameWalls.inside(place, t)
	var a := GameWorldGen.anchor(place)
	return str(GameSpaces.space(GameSpaces.at_tile(t.x, t.y)).get("place", "")) != place and Vector2(t.x - float(a["x"]), t.y - float(a["z"])).length() > float(a.get("radius", 0.0))


## The tile the dead gather round: just outside the gate, or, with no gate, just off the town's ground on the side the heir is.
static func _from(place: String, gate: Dictionary, near: Vector2i) -> Vector2i:
	if not gate.is_empty():
		return gate["outer"]
	var a := GameTravel.anchor_tile(place)
	var dir := Vector2(near - a)
	dir = dir.normalized() if dir.length() > 0.5 else Vector2(0, 1)
	for r in range(1, 200):
		var t := a + Vector2i((dir * float(r)).round())
		if _outside(place, false, t):
			return t
	return a


## The tile the dead one `id` waits on outside `place` for a heir who came in near `near`, clear of the `taken` tiles, or NOWHERE when there
## is no such ground: of the tiles a walker reaches from the gate within `reach` tiles that may be stood on (`_free`), the one with the
## fewest things before it to hide it (`_hidden`), and of those the lowest hash of the seed, the town, the gate, the dead one and the tile;
## if there is none, the nearest within `search` tiles.
static func spot(d: GameDynasty, place: String, near: Vector2i, id: int, taken: Array, walkable: Callable) -> Vector2i:
	if GameWorldGen.anchor(place).is_empty():
		return GameWorldGen.NOWHERE
	var gate := gate_for(place, near)
	var walled := not gate.is_empty()
	var from := _from(place, gate, near)
	var key := str(gate.get("id", place))
	var wide := int(setting("search"))
	var seen := {from: true}
	var queue: Array = [from]
	var head := 0
	var best := GameWorldGen.NOWHERE
	var best_h := INF
	var far_best := GameWorldGen.NOWHERE
	var far_d := INF
	while head < queue.size():
		var t: Vector2i = queue[head]
		head += 1
		var dist := Vector2(t - from).length()
		if dist <= setting("reach"):
			var h := float(hash([d.seed_value, "dead_wait", place, key, id, t.x, t.y]))
			if h < best_h:
				h += 1.0e10 * float(_hidden(d, t, walkable))
			if h < best_h and _free(d, place, walled, t, taken):
				best_h = h
				best = t
		elif not GameWorldGen.is_nowhere(best):
			continue   # (one is found by the gate: no need to look further off)
		elif dist < far_d and _free(d, place, walled, t, taken):
			far_d = dist
			far_best = t
		for dir in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var n: Vector2i = t + dir
			if seen.has(n) or absi(n.x - from.x) > wide or absi(n.y - from.y) > wide:
				continue
			seen[n] = true
			if _outside(place, walled, n) and bool(walkable.call(float(n.x) + 0.5, float(n.y) + 0.5)):
				queue.append(n)
	return best if not GameWorldGen.is_nowhere(best) else far_best


## How many things (trees, rocks, a rise of the ground) within `sight_gap` tiles south-east of a tile would hide a figure on it: the
## 2.5D view looks from there (and from the south the view from above draws what stands in front). 0 is a clear view.
static func _hidden(d: GameDynasty, t: Vector2i, walkable: Callable) -> int:
	var n := 0
	var h := GameWorldGen.height_at(d.seed_value, t.x, t.y)
	for k in range(0, int(setting("sight_gap")) + 1):
		for o in [Vector2i(k, k), Vector2i(k + 1, k), Vector2i(k, k + 1), Vector2i(k + 1, k - 1), Vector2i(k - 1, k + 1)]:
			if o.x >= 0 and o.y >= 0 and not bool(walkable.call(float(t.x + o.x) + 0.5, float(t.y + o.y) + 0.5)):
				n += 1
	for k in range(1, 4 * int(setting("sight_gap")) + 1):   # (a hill hides from further off than a tree)
		if float(GameWorldGen.height_at(d.seed_value, t.x + k, t.y + k) - h) > setting("sight_rise") * float(k):
			n += 1
	return n


## Whether one may wait on a tile a walker can stand on: outside the town, `road_gap` tiles off any road, `gate_gap` from a gate's passage,
## `wall_gap` from the wall (a tall wall would hide them), `post_gap` from a signpost, `apart` from the others, with nothing built there
## and no door on it.
static func _free(d: GameDynasty, place: String, walled: bool, t: Vector2i, taken: Array) -> bool:
	for o in taken:
		if Vector2(t - (o as Vector2i)).length() < setting("apart"):
			return false
	if not _outside(place, walled, t) or GameWalls.cleared(t.x, t.y) or d.built.has(GameBuild.key(t.x, GameBuild.SURFACE, t.y)) or GameSpaces.interior_at(t.x, t.y) != "":
		return false
	var rg := int(setting("road_gap"))
	for dz in range(-rg, rg + 1):
		for dx in range(-rg, rg + 1):
			if GameRoads.lane(t.x + dx, t.y + dz) or GameRoads.on_road(d, t.x + dx, t.y + dz):
				return false
	var wg := int(setting("wall_gap"))
	for dz in range(-wg, wg + 1):
		for dx in range(-wg, wg + 1):
			if GameWalls.kind_at(t.x + dx, t.y + dz) != "":
				return false
	for g in GameWalls.gates(place):
		for p in g["tiles"]:
			if Vector2(t - (p as Vector2i)).length() < setting("gate_gap"):
				return false
	return GameRoads.post_near(d, float(t.x) + 0.5, float(t.y) + 0.5, setting("post_gap")).is_empty()


# ---------------------------------------------------------------- one tick

## One tick for the house's dead on the open world: the new agents, in the order of GameDynasty.undead ([] with none). An agent is in
## GameCompanions' shape plus `did` (the dead one's id), `species`, `state` ("with", "wait", or "join" while it walks back to the heir),
## `spot` (the tile it waits on) and `left` (ticks before it is put where it is going). `view` is GameCompanions.view.
## One at rest keeps off the heir's tile and those of the `others` (the companions and the kept creatures), the side of `from` first.
## While the heir is aboard the boat (`sailing`), those with them are GameBoat.muster's to place; one turned away meanwhile leaves her when the heir does.
static func step(d: GameDynasty, agents: Array, view: Dictionary, first_index: int, others: Array = [], from: Vector2i = Vector2i.ZERO, sailing: bool = false) -> Array:
	if d.undead.is_empty():
		return []
	var have := {}
	var taken: Array = []
	var out_ids := {}
	for e in GameUndeadWelcome.waiting(d):
		out_ids[int(e["id"])] = true
	var place := str(d.world.location)
	for a in agents:
		have[int(a["did"])] = a
		if out_ids.has(int(a["did"])) and str(a["state"]) == "wait" and str(a["at"]) == place:
			taken.append(a["spot"])
	var heir := Vector2(float(view["heir"]["x"]), float(view["heir"]["z"]))
	var walkable: Callable = view["walkable"]
	var stood := {Vector2i(heir.floor()): true}
	for t in others:
		stood[t] = true
	var out: Array = []
	for e in d.undead:
		var id := int(e["id"])
		var index := first_index + out.size()
		var a: Dictionary = (have[id] as Dictionary).duplicate(true) if have.has(id) else {}
		if sailing and (a.has("aboard") or not out_ids.has(id)):
			if a.is_empty():
				a = _new(e, index, heir, walkable)
			a["state"] = "with"
			out.append(a)
			continue
		if out_ids.has(id):
			var fresh := a.is_empty()
			if fresh:
				a = _new(e, index, heir, walkable)
			_wait(d, a, place, heir, taken, view, fresh)
			if not GameWorldGen.is_nowhere(a["spot"]):   # (no ground at all to wait on: not seen)
				out.append(a)
			continue
		if a.is_empty():
			a = _new(e, index, heir, walkable)
		elif str(a["state"]) == "wait":
			a["state"] = "join"
			a["left"] = _ticks(GameCompanions._pos(a).distance_to(heir))
			a["route"] = []
		if str(a["state"]) == "join":
			var dist := GameCompanions._pos(a).distance_to(heir)
			a["left"] = int(a["left"]) - 1
			if dist <= float(GameCompanions.setting("follow_max")) or int(a["left"]) < 0:
				a["state"] = "with"
			else:
				GameCompanions._unstick(a, view)
				if GameCompanions._go(a, heir, view):
					a["left"] = 0   # water in the way: caught up as one left far behind
				out.append(a)
				continue
		var b: Dictionary = GameCompanions.walk_behind([a], view, index)[0]
		GameCreatureAllies.settle(b, a, stood, from, func(_t: Vector2i) -> bool: return false, walkable, view)
		out.append(b)
	return out


## One tick of the dead on an interior's floor (GameCreatureAllies.step_floor, with the same `view` and `room`): those who were with the
## heir at the door. One turned away stays where it waits outside (`outside`, the open world's agents), even if it is paid for meanwhile.
static func step_floor(d: GameDynasty, agents: Array, outside: Array, view: Dictionary, room: Dictionary) -> Array:
	var stay := {}
	for a in outside:
		if str(a["state"]) == "wait":
			stay[int(a["did"])] = true
	for e in GameUndeadWelcome.waiting(d):
		stay[int(e["id"])] = true
	var who: Array = d.undead.filter(func(e: Dictionary) -> bool: return not stay.has(int(e["id"])))
	return GameCreatureAllies.step_floor(d, agents, view, room, who, "did")


## The open world's agents once the heir is out of doors again: those who came in are set down beside the heir anew, the rest (turned away, or
## too big for the building) are where they stood.
static func out_again(outside: Array, inside: Array) -> Array:
	var came := {}
	for a in inside:
		came[int(a["did"])] = true
	return outside.filter(func(a: Dictionary) -> bool: return not came.has(int(a["did"])))


static func _new(e: Dictionary, index: int, heir: Vector2, walkable: Callable) -> Dictionary:
	var id := int(e["id"])
	var a := GameCompanions.seat(index, "dead:%d" % id, heir.x, heir.y, walkable)
	a["uid"] = 2000000 + id
	a["did"] = id
	a["species"] = str(e.get("species", ""))
	a["state"] = "with"
	a["at"] = ""
	a["spot"] = GameWorldGen.NOWHERE
	a["left"] = 0
	return a


## The ticks a walk of `dist` tiles is given before the walker is put there (0 for one longer than `walk_max`).
static func _ticks(dist: float) -> int:
	return 0 if dist > setting("walk_max") else ceili(dist / float(GameCompanions.setting("speed")) * setting("walk_slack")) + 4


## One tick of one turned away: its spot is chosen when it is first turned away (and again if something now stands there), it walks there
## and stands. A `fresh` one (the open world just opened) is there already.
static func _wait(d: GameDynasty, a: Dictionary, place: String, heir: Vector2, taken: Array, view: Dictionary, fresh: bool) -> void:
	var w: Callable = view["walkable"]
	var t: Vector2i = a["spot"]
	if str(a["state"]) != "wait" or str(a["at"]) != place or GameWorldGen.is_nowhere(t) or not bool(w.call(float(t.x) + 0.5, float(t.y) + 0.5)):
		taken.erase(t)
		t = spot(d, place, Vector2i(heir.floor()), int(a["did"]), taken, w)
		a["spot"] = t
		a["at"] = place
		a["state"] = "wait"
		a["mode"] = "trail"
		a["route"] = []
		if GameWorldGen.is_nowhere(t):
			return
		taken.append(t)
		a["left"] = 0 if fresh else _ticks(GameCompanions._pos(a).distance_to(GameCompanions._mid(t)))
	var at := GameCompanions._mid(t)
	if GameCompanions._pos(a).distance_to(at) > 0.01:
		a["left"] = int(a["left"]) - 1
		if int(a["left"]) >= 0:
			GameCompanions._unstick(a, view)
			if GameCompanions._go(a, at, view):
				a["left"] = 0
		if int(a["left"]) < 0:
			a["x"] = at.x
			a["z"] = at.y
	if GameCompanions._pos(a).distance_to(at) <= 0.01:
		a["mode"] = "hold"
		a["route"] = []
	a["post_x"] = a["x"]
	a["post_z"] = a["z"]


# ---------------------------------------------------------------- data

static func validate() -> Array:
	var bad: Array = []
	var s: Variant = GameUndeadWelcome.data().get("stand")
	if typeof(s) != TYPE_DICTIONARY:
		return ["undead_welcome.json: stand is missing"]
	for k in STAND:
		if typeof((s as Dictionary).get(k)) not in [TYPE_INT, TYPE_FLOAT] or float(s[k]) < 0.0:
			bad.append("undead_welcome.json: stand.%s must be a number of 0 or more" % k)
	if not bad.is_empty():
		return bad
	if float(s["reach"]) <= maxf(float(s["gate_gap"]), float(s["wall_gap"])) or float(s["search"]) < float(s["reach"]) or float(s["search"]) > 40.0:
		bad.append("undead_welcome.json: stand.reach must be more than gate_gap and wall_gap, and search from reach to 40")
	if float(s["apart"]) < 1.5:
		bad.append("undead_welcome.json: stand.apart must be at least 1.5, or they stand on one another")
	if float(s["road_gap"]) < 1.0 or float(s["road_gap"]) > 4.0 or float(s["wall_gap"]) > 6.0 or float(s["sight_gap"]) > 4.0:
		bad.append("undead_welcome.json: stand.road_gap is from 1 to 4 and wall_gap at most 6, sight_gap at most 4")
	if float(s["leave_margin"]) < 1.0 or float(s["walk_slack"]) < 1.0:
		bad.append("undead_welcome.json: stand.leave_margin and walk_slack must be at least 1")
	return bad
