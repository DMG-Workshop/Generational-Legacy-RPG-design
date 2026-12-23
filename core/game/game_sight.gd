## How far the heir sees in the open world (data/world/sight.json). `mult(d)` is 1 with nothing to help, else the best `sight` of
## any item the heir carries or wears (they do not stack) times the calling's `sight_mult` perk (GameSubclass.perk, the Wayfinder's),
## at most `max_mult`. GameWeatherFx.view_radius widens the veil of bad weather by it (and lifts it when the weather's sight times
## this reaches 1), and GameWildsSites/GameGates.discover_near find landmarks and waygates that much farther off. An item with
## `chart: true` (the surveyor's chart) is spent by `use_chart` to mark the landmarks, waygates and places within `chart_tiles` of
## the heir (GameWorld.chart, which the world map names). Pure rules: no dice, and nothing saved but what those already save.
## Run: godot --headless --path . -s res://tests/test_game_sight.gd
class_name GameSight
extends RefCounted

const PATH := "res://data/world/sight.json"

static var _cache: Dictionary = {}


static func data() -> Dictionary:
	if _cache.is_empty():
		_cache = GameData.load_json(PATH)
	return _cache


static func setting(key: String) -> float:
	return float(data()["settings"][key])


static func text(key: String, vals: Dictionary = {}) -> String:
	return str(data()["text"][key]).format(vals)


## An item's own sight (1 for an item without one).
static func item_sight(id: String) -> float:
	return float(GameData.items.get(id, {}).get("sight", 1.0))


static func is_chart(id: String) -> bool:
	return bool(GameData.items.get(id, {}).get("chart", false))


## Everything the heir has: the pack, every bag and what is worn.
static func _owned(h: GameHeir) -> Array:
	var out: Array = h.inventory.duplicate()
	for bag in h.bags:
		out.append_array(h.bags[bag] as Array)
	for slot in h.equipment:
		if str(h.equipment[slot]) != "":
			out.append(str(h.equipment[slot]))
	return out


## The item the heir has with the best sight, or "" when none helps.
static func best_item(h: GameHeir) -> String:
	var best := ""
	var best_m := 1.0
	if h == null:
		return best
	for id in _owned(h):
		var m := item_sight(str(id))
		if m > best_m:
			best_m = m
			best = str(id)
	return best


## The heir's sight as a multiplier (1 with no item and no calling that helps).
static func mult(d: GameDynasty) -> float:
	if d == null or d.heir == null:
		return 1.0
	var best := best_item(d.heir)
	var m := maxf(item_sight(best) if best != "" else 1.0, GameFieldSpells.light_sight(d)) * GameSubclass.perk(d.heir, "sight_mult")
	return clampf(m, 1.0, setting("max_mult"))


## A range in tiles (a `see_range`) as the heir's sight makes it.
static func range_of(d: GameDynasty, base: float) -> float:
	return base * mult(d)


## The line the status shows about the heir's sight while the weather hides something, "" when it is plain or the sky clear.
static func note(d: GameDynasty) -> String:
	var m := mult(d)
	if m <= 1.0 or GameDay.sight_mult(d) >= 1.0:
		return ""
	var best := best_item(d.heir)
	var what: String = GameItems.item_name(best) if best != "" else str(GameSubclass.def(d.heir.subclass).get("name", ""))
	if GameFieldSpells.light_sight(d) > (item_sight(best) if best != "" else 1.0):
		what = GameFieldSpells.text("sight")
	return text("sight", {"pct": int(round((m - 1.0) * 100.0)), "what": what})


# ---------------------------------------------------------------- the surveyor's chart

static func chart_count(h: GameHeir) -> int:
	var n := 0
	for id in h.inventory:
		n += 1 if is_chart(str(id)) else 0
	for bag in h.bags:
		for id in h.bags[bag]:
			n += 1 if is_chart(str(id)) else 0
	return n


## Takes one chart from the pack (or the first bag that holds one). "" when there is none, else the chart's id.
static func take_chart(h: GameHeir) -> String:
	for id in h.inventory:
		if is_chart(str(id)):
			h.inventory.erase(id)
			return str(id)
	for bag in h.bags.keys():
		for id in h.bags[bag]:
			if is_chart(str(id)):
				GameBags._remove(h, str(id))
				return str(id)
	return ""


## Finds the landmarks and waygates within `r` tiles of (x, z), for a chart or a spell that senses them (GameFieldSpells): {landmarks, gates}, the
## ones newly found. Only the player's own doing in the open world comes here, never the autopilot.
static func uncover(d: GameDynasty, x: int, z: int, r: float) -> Dictionary:
	return {"landmarks": GameWildsSites.discover_near(d, x, z, r), "gates": GameGates.discover_near(d, x, z, r)}


## Marks what lies within `chart_tiles` of (x, z): landmarks and waygates found, places charted. {landmarks, gates, places} (counts of new).
static func chart_at(d: GameDynasty, x: int, z: int) -> Dictionary:
	var r := setting("chart_tiles")
	var found := uncover(d, x, z, r)
	var ids: Array = []
	for a in GameWorldGen.anchors_near(float(x), float(z), float(r)):
		var id := str(a["id"])
		if GameTravel.is_town(id):
			continue   # every town is known already
		if Vector2(float(a["x"]) - float(x), float(a["z"]) - float(z)).length() <= r:
			ids.append(id)
	var places := d.world.chart(ids)
	return {"landmarks": (found["landmarks"] as Array).size(), "gates": (found["gates"] as Array).size(), "places": places}


# ---------------------------------------------------------------- the data

static func validate() -> Array:
	var bad: Array = []
	var dat := data()
	for k in ["settings", "text"]:
		if not dat.has(k):
			bad.append("sight.json: %s is missing" % k)
	if not bad.is_empty():
		return bad
	for k in ["max_mult", "chart_tiles"]:
		if not dat["settings"].has(k):
			bad.append("sight.json: settings.%s is missing" % k)
	for k in ["charted", "charted_nothing", "none", "indoors", "upstairs", "fight", "sight"]:
		if not dat["text"].has(k):
			bad.append("sight.json: text.%s is missing" % k)
	if not bad.is_empty():
		return bad
	if setting("max_mult") <= 1.0 or setting("chart_tiles") <= float(GameWilds.setting("see_range")):
		bad.append("sight.json: max_mult must be above 1 and chart_tiles beyond the wilds' see_range")
	GameData.load_all()
	var sights := 0
	var charts := 0
	for id in GameData.items:
		var it: Dictionary = GameData.items[id]
		if it.has("sight"):
			sights += 1
			var m := float(it["sight"])
			if m <= 1.0 or m > setting("max_mult"):
				bad.append("items.json: %s's sight must be above 1 and at most sight.json's max_mult" % id)
			if str(it.get("shop", "")) != "" or str(it.get("slot", "")) != "":
				bad.append("items.json: %s has a sight, so it must be carried (no slot) and in no old shop (shop \"\")" % id)
		if bool(it.get("chart", false)):
			charts += 1
			if str(it.get("kind", "")) != "map" or str(it.get("shop", "")) != "" or int(it.get("stack", 1)) < 2:
				bad.append("items.json: %s is a chart, so it must be a map that stacks and in no old shop (shop \"\")" % id)
	if sights == 0 or charts == 0:
		bad.append("items.json: no item has a sight, or none is a chart")
	if not GameSubclass.data()["perks"].has("sight_mult"):
		bad.append("subclasses.json: the perk sight_mult is missing")
	return bad
