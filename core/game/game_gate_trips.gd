## Fast travel from the gates, as the world map offers it (roadmap item 33; the rules of the arches are GameGates', the stepping through is
## GameSandbox.step_through). A gate the family knows is a marker on the map; its card says where it is and whether it works, and offers
## Walk to the gate (a walk in legs to the open tile in front of it, GameTravel) from anywhere, or, when the heir stands at an arch,
## Step through to this other gate of the same road (the trip's charge and time are GameGates'). Every refusal is a line of text. Pure of the
## dynasty's dice and nothing is saved.
class_name GameGateTrips
extends RefCounted

const NONE := GameWorldGen.NOWHERE


static func text(key: String, vals: Dictionary = {}) -> String:
	return GameWorldMap.text(key, vals)


## The gate the heir stands at (within the arch's reach), or "": only on the surface of the open world.
static func here(sb: GameSandbox) -> String:
	if sb.space != "world" or sb.storey() > 0 or sb.heir_y != GameBuild.SURFACE:
		return ""
	return GameGates.near(sb.d, sb.heir.x, sb.heir.y)


## What a gate's card says: {id, name, mode, mode_name, place, tiles, dir}.
static func card(d: GameDynasty, from: Vector2i, id: String) -> Dictionary:
	if not GameGates.has(id):
		return {}
	var t := GameGates.tile_of(d, id)
	var mode := str(GameGates.state(d, id)["mode"])
	return {"id": id, "name": GameGates.name_of(id), "mode": mode, "mode_name": GameGates.mode_name(mode).to_lower(), "place": GameGates.place_name(d, id),
		"tiles": GameTravel.tiles(from, t), "dir": GameTravel.compass(from, t)}


## Why the heir cannot step through to the gate `dest` from here, or "".
static func refusal(sb: GameSandbox, dest: String) -> String:
	var v := {"heir": sb.d.heir.name, "name": GameGates.name_of(dest)}
	if not GameGates.has(dest):
		return GameGates.text("no_gate")
	var block := sb.gate_block()
	if block != "":
		return block
	var at := here(sb)
	if at == "":
		return text("gate_not_at", v)
	if at == dest:
		return text("gate_same", v)
	var plan := GameGates.travel_plan(sb.d, at, dest)
	if not bool(plan["ok"]):
		return str(plan["why"])
	return ""


## Steps through from the gate the heir stands at to `dest`: GameSandbox.step_through's {ok, text, lines?} (a refusal says why).
static func go(sb: GameSandbox, dest: String) -> Dictionary:
	var why := refusal(sb, dest)
	if why != "":
		return {"ok": false, "text": why}
	return sb.step_through(here(sb), dest)


## Sets the heir walking to the tile in front of a gate: {ok, text}.
static func walk(sb: GameSandbox, id: String) -> Dictionary:
	var v := {"heir": sb.d.heir.name, "name": GameGates.name_of(id)}
	if not GameGates.has(id):
		return {"ok": false, "text": GameGates.text("no_gate")}
	if sb.space != "world":
		return {"ok": false, "text": GameTravel.text("book_indoors", v)}
	if sb.heir_y != GameBuild.SURFACE or sb.storey() > 0:
		return {"ok": false, "text": GameTravel.text("book_upstairs", v)}
	var front := GameGates.front_of(sb.d, id)
	if sb.heir == front or Vector2(sb.heir - front).length() <= 1.5:
		return {"ok": true, "text": text("gate_same", v)}
	sb.route = []
	sb.walk_goal = front
	sb.walk_place = "gate:" + id
	sb.walk_replans = 0
	var line := text("gate_walk_start", v)
	sb.log.append({"kind": "travel", "text": line})
	if not GameTravel.plan_next(sb):
		var last := str(sb.log[sb.log.size() - 1]["text"])
		return {"ok": false, "text": last if last != line else text("gate_walk_stalled", v)}
	return {"ok": true, "text": line}


static func validate() -> Array:
	var bad: Array = []
	var t: Dictionary = GameWorldMap.data()["text"]
	for k in ["gate_title", "gate_where", "gate_btn_walk", "gate_btn_go", "gate_walk_start", "gate_walk_stalled", "gate_walk_arrived", "gate_not_at", "gate_same", "gate_none_known"]:
		if str(t.get(k, "")) == "":
			bad.append("worldmap.json: text.%s is missing" % k)
	return bad
