## The family's own pins on the world map, each with a name and a note (roadmap item 33; data/world/worldmap.json `pins` and the `mypin_*`
## text). `GameDynasty.map_pins` is a list of {id, x, z, name, note}, saved only once there is one, and checked on load (a bad entry is
## dropped, a saved one never crashes the load). Beside them the single `map_pin` (GameTravel) stays as it was: it is the pin the minimap and
## the goal arrow point at, and "track" makes one of these pins it. Pure of the dynasty's dice: nothing here draws one.
class_name GameMapPins
extends RefCounted


static func setting(key: String) -> Variant:
	return GameWorldMap.data()["pins"][key]


static func text(key: String, vals: Dictionary = {}) -> String:
	return GameWorldMap.text(key, vals)


static func _clip(v: Variant, n: int) -> String:
	if typeof(v) != TYPE_STRING:
		return ""
	var s := str(v).replace("\n", " ").replace("\r", " ").replace("\t", " ").strip_edges()
	return s.substr(0, n)


## A saved list, checked: entries with a place on the map, the length limits and a number each; the rest dropped, the list at its limit.
static func clean(v: Variant) -> Array:
	var out: Array = []
	if typeof(v) != TYPE_ARRAY:
		return out
	var seen := {}
	for e in v:
		if typeof(e) != TYPE_DICTIONARY:
			continue
		var p: Dictionary = e
		var ok := true
		for k in ["x", "z", "id"]:
			if typeof(p.get(k)) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(p[k])):
				ok = false
		if not ok:
			continue
		var x := int(p["x"])
		var z := int(p["z"])
		var id := int(p["id"])
		if not GameWorldGen.in_bounds(x, z) or id < 1 or seen.has(id):
			continue
		seen[id] = true
		var nm := _clip(p.get("name", ""), int(setting("name_max")))
		out.append({"id": id, "x": x, "z": z, "name": nm if nm != "" else str(setting("default_name")), "note": _clip(p.get("note", ""), int(setting("note_max")))})
		if out.size() >= int(setting("max")):
			break
	return out


static func find(d: GameDynasty, id: int) -> Dictionary:
	for p in d.map_pins:
		if int(p["id"]) == id:
			return p
	return {}


static func _next_id(d: GameDynasty) -> int:
	var top := 0
	for p in d.map_pins:
		top = maxi(top, int(p["id"]))
	return top + 1


## Drops a pin at a tile: {ok, why, id}. Refused off the map, at the limit, or on top of a pin that is there already.
static func add(d: GameDynasty, x: int, z: int, nm: String = "", note: String = "") -> Dictionary:
	if not GameWorldGen.in_bounds(x, z):
		return {"ok": false, "why": text("mypin_bad"), "id": 0}
	if d.map_pins.size() >= int(setting("max")):
		return {"ok": false, "why": text("mypin_full", {"max": setting("max")}), "id": 0}
	var reach := int(setting("clear_tiles"))
	for p in d.map_pins:
		if Vector2(Vector2i(int(p["x"]), int(p["z"])) - Vector2i(x, z)).length() <= float(reach):
			return {"ok": false, "why": text("mypin_near", {"tiles": reach, "name": p["name"]}), "id": int(p["id"])}
	var id := _next_id(d)
	var label := _clip(nm, int(setting("name_max")))
	d.map_pins.append({"id": id, "x": x, "z": z, "name": label if label != "" else "%s %d" % [setting("default_name"), id], "note": _clip(note, int(setting("note_max")))})
	return {"ok": true, "why": "", "id": id}


## Changes the name and the note of a pin (an empty name keeps the old one). False for a pin that is not there.
static func update(d: GameDynasty, id: int, nm: String, note: String) -> bool:
	var p := find(d, id)
	if p.is_empty():
		return false
	var was_tracked := tracking(d, id)
	var label := _clip(nm, int(setting("name_max")))
	if label != "":
		p["name"] = label
	p["note"] = _clip(note, int(setting("note_max")))
	if was_tracked:
		GameTravel.set_pin_point(d, int(p["x"]), int(p["z"]), str(p["name"]))   # the minimap keeps the new name
	return true


## Takes a pin down; the minimap's pin goes too if it was this one.
static func remove(d: GameDynasty, id: int) -> bool:
	for i in d.map_pins.size():
		if int(d.map_pins[i]["id"]) == id:
			if tracking(d, id):
				GameTravel.clear_pin(d)
			d.map_pins.remove_at(i)
			return true
	return false


## A marker for every pin: {id, name, note, x, z, cell, tracked}.
static func markers(d: GameDynasty) -> Array:
	var out: Array = []
	for p in d.map_pins:
		out.append({"id": int(p["id"]), "name": str(p["name"]), "note": str(p["note"]), "x": int(p["x"]), "z": int(p["z"]),
			"cell": GameWorldMap.cell_of(int(p["x"]), int(p["z"])), "tracked": tracking(d, int(p["id"]))})
	return out


## Whether the minimap's pin is this one (the same tile and name).
static func tracking(d: GameDynasty, id: int) -> bool:
	var p := find(d, id)
	if p.is_empty() or not d.map_pin.has("x"):
		return false
	return int(d.map_pin["x"]) == int(p["x"]) and int(d.map_pin["z"]) == int(p["z"]) and str(d.map_pin.get("name", "")) == str(p["name"])


## Points the minimap at a pin (its tile and name become the dynasty's one `map_pin`). Stops pointing when it already does.
static func track(d: GameDynasty, id: int) -> bool:
	var p := find(d, id)
	if p.is_empty():
		return false
	if tracking(d, id):
		GameTravel.clear_pin(d)
		return true
	return GameTravel.set_pin_point(d, int(p["x"]), int(p["z"]), str(p["name"]))


## "Camp: 212 tiles NE" for a pin from a tile.
static func line(p: Dictionary, from: Vector2i) -> String:
	var at := Vector2i(int(p["x"]), int(p["z"]))
	return text("pin_under", {"name": p["name"], "distance": GameTravel.distance(GameTravel.tiles(from, at), GameTravel.compass(from, at))})


static func validate() -> Array:
	var bad: Array = []
	var v = GameWorldMap.data().get("pins")
	if typeof(v) != TYPE_DICTIONARY:
		return ["worldmap.json: pins is missing"]
	for k in ["max", "name_max", "note_max", "reach_px", "clear_tiles"]:
		if typeof(v.get(k)) not in [TYPE_INT, TYPE_FLOAT] or int(v[k]) < 1:
			bad.append("worldmap.json: pins.%s must be at least 1" % k)
	if str(v.get("default_name", "")) == "":
		bad.append("worldmap.json: pins.default_name is missing")
	var t: Dictionary = GameWorldMap.data()["text"]
	for k in ["btn_drop", "btn_save_pin", "btn_remove_pin", "btn_track_pin", "btn_untrack_pin", "mypin_title", "mypin_none", "mypin_dropped", "mypin_saved", "mypin_removed",
			"mypin_full", "mypin_bad", "mypin_near", "mypin_title_list", "mypin_list_none", "spot_title", "spot_line", "pin_name_hint", "pin_note_hint", "btn_zoom_in",
			"btn_zoom_out", "btn_centre", "view_line"]:
		if str(t.get(k, "")) == "":
			bad.append("worldmap.json: text.%s is missing" % k)
	return bad
