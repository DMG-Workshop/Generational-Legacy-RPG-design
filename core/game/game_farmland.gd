## The farms that feed the towns (data/world/farmland.json). In a game of world generation GEN or later every town, at home and in the far
## world, has a crop farm and a stock farm on open land outside its wall. A farm is a piece of ground like the family's plot
## (GameWorldGen.zones, `type` "farm"): flat, dry, and nothing wild grows on it. Its house, fields and fences are glyphs that
## GameWildsSites hands to both views with its landmarks', the crop's picture following the season.
##
## What feeds the town is worked out, never stored: a year's harvest and a season's raiders are dice keyed on the seed, the town and the
## date, never the dynasty's, and they move the price of what that kind of farm grows in that town's shops (`price`). The heir can work
## there for pay, buy the farm for the house (it pays each year), and drive raiders off. Only what the family did is saved
## (`GameDynasty.farmland`: {cleared, owned}, written once there is any). A world of an older generation has no farms, and nothing changes.
## Run: godot --headless --path . -s res://tests/test_game_farmland.gd
class_name GameFarmland
extends RefCounted

const PATH := "res://data/world/farmland.json"
const GEN := 3            # the first world generation whose towns have farms
const CROP := "farm_crop" # the glyph of a layout whose picture is the season's (`look`)
const PREFIX := "farm:"
const KINDS := ["crops", "stock"]
const SEASONS := 4
const MOST_YEARS := 60    # how many years of income one stretch of time can pay

static var _cache: Dictionary = {}


static func data() -> Dictionary:
	if _cache.is_empty():
		_cache = GameData.load_json(PATH)
	return _cache


static func setting(key: String) -> Variant:
	return data()["settings"][key]


static func text(key: String, vals: Dictionary = {}) -> String:
	return GameText.fill(str(data()["text"][key]), vals)


# ---------------------------------------------------------------- where they lie

static func make_id(town: String, kind: String) -> String:
	return "%s%s:%s" % [PREFIX, town, kind]


## {town, kind} of a farm's id, {} for any other text.
static func parse(id: String) -> Dictionary:
	if not id.begins_with(PREFIX):
		return {}
	var rest := id.trim_prefix(PREFIX)
	var cut := rest.rfind(":")
	if cut <= 0 or not rest.substr(cut + 1) in KINDS:
		return {}
	return {"town": rest.left(cut), "kind": rest.substr(cut + 1)}


## The best of the spots round a town: `angles` ways at each of the block's distances, the first (keyed on `turn`, 0 to 1) that `score` says is
## 0 or more, else the best there is ({at, score}).
static func _spot(town: Vector2, turn: float, block: Dictionary, score: Callable) -> Dictionary:
	var ways := int(setting("angles"))
	var best := {"at": town, "score": -INF}
	for r in int(block["rings"]):
		for i in ways:
			var a := TAU * (turn + float(i) / float(ways))
			var at := (town + Vector2.from_angle(a) * (float(block["near"]) + float(block["step"]) * float(r))).round()
			var s: float = score.call(at)
			if s >= 0.0:
				return {"at": at, "score": s}
			if s > float(best["score"]):
				best = {"at": at, "score": s}
	return best


static func _road_room(roads: Array, at: Vector2) -> float:
	var least := INF
	for r in roads:
		least = minf(least, GameSpatialLines.distance_to(r, at))
	return least - float(setting("radius")) - float(setting("road_clear"))


## The home towns' farms ({id: tile}), for GameHomeLand.place_positions: `places` [[id, tile, radius, whether it is a town]] of everything already
## laid (the family's plot too), `roads` as GameWorldGen.roads, `edge` what the coast needs, `n` the map's side. A farm with no room at all is left out.
static func home_spots(seed_value: int, places: Array, roads: Array, edge: float, n: float) -> Dictionary:
	var out := {}
	var block: Dictionary = setting("home")
	var r := float(setting("radius"))
	var hold := float(GameWorldGen.setting("water")["clear_inner"])   # (how far past its ground a place is kept level and dry)
	var laid := places.duplicate()
	for p in places:
		if not bool(p[3]):
			continue
		for ki in KINDS.size():
			var score := func(at: Vector2) -> float:
				var s := minf(minf(at.x, at.y), minf(n - 1.0 - at.x, n - 1.0 - at.y)) - edge - r
				for q in laid:
					if q[0] != p[0]:
						var apart := at.distance_to(q[1])
						s = minf(s, minf(apart - float(q[2]) - r - float(block["clear"]), apart - 2.0 * (float(q[2]) + hold)))   # (the land goes by the nearest middle: past half way it is the other's)
				return minf(s, _road_room(roads, at))
			var got := _spot(p[1], _u(seed_value, str(p[0]), KINDS[ki], "place"), block, score)
			if float(got["score"]) < 0.0:
				continue
			var id := make_id(str(p[0]), KINDS[ki])
			out[id] = got["at"]
			laid.append([id, got["at"], r, false])
	return out


## The farms of a far block's towns, as runtime places of GameFarPlaces (`farm_group` theirs, never `group`: they are no places of the far world to
## visit or chart). Pure: on a worker it reads only the data and the fields of the land.
static func far_spots(seed_value: int, places: Array, roads: Array) -> Array:
	var out: Array = []
	var block: Dictionary = setting("far")
	var r := float(setting("radius"))
	var f: Dictionary = GameFarLand.settings()
	var land := float(GameFarPlaces.setting("ring_min"))
	var low := float(GameWorldGen.setting("sea_level")) + 4.0
	for p in places:
		if str(p["type"]) != "town":
			continue
		var town := Vector2(float(p["x"]), float(p["z"]))
		for ki in KINDS.size():
			var score := func(at: Vector2) -> float:
				var s := _road_room(roads, at)
				for q in places:
					if q != p:
						s = minf(s, at.distance_to(Vector2(float(q["x"]), float(q["z"]))) - float(GameFarPlaces.kind_def(str(q["type"]))["ring"]) - r - float(block["clear"]))
				for q in out:
					s = minf(s, at.distance_to(Vector2(float(q["x"]), float(q["z"]))) - 2.0 * r - float(block["clear"]))
				if s < 0.0:
					return s
				for i in 9:   # its middle and eight points round its edge: land, and dry
					var t := at if i == 8 else at + Vector2.from_angle(TAU * float(i) / 8.0) * (r + 3.0)
					if not GameFarLand.land_over(seed_value, t.x, t.y, f, land) or str(GameFarLand.natural(seed_value, int(t.x), int(t.y))[2]) != "":
						return -1.0
				return s if GameFarLand.ground_at(seed_value, int(at.x), int(at.y)) >= low else -1.0
			var got := _spot(town, _u(seed_value, str(p["id"]), KINDS[ki], "place"), block, score)
			if float(got["score"]) < 0.0:
				continue
			var at: Vector2 = got["at"]
			out.append(zone(make_id(str(p["id"]), KINDS[ki]), str(p["name"]), str(p["biome"]), at, {"ground": GameFarLand.ground_at(seed_value, int(at.x), int(at.y)), "farm_group": str(p["group"])}))
	return out


## A farm as a piece of the land's ground (GameWorldGen.zones).
static func zone(id: String, town_name: String, biome: String, at: Vector2, more: Dictionary = {}) -> Dictionary:
	var q := parse(id)
	var out := {"id": id, "type": "farm", "kind": q["kind"], "name": name_for(str(q["kind"]), town_name), "place": q["town"], "town_name": town_name, "biome": biome, "x": at.x, "z": at.y, "radius": int(setting("radius"))}
	out.merge(more)
	return out


static func name_for(kind: String, town_name: String) -> String:
	return str(data()["kinds"][kind]["name"]).format({"town": town_name})


## The farms whose middle is within `r` tiles of a point, nearest first (the far world's only where it is loaded).
static func near(d: GameDynasty, x: float, z: float, r: float) -> Array:
	if d.world_gen < GEN:
		return []
	GameWorldGen.sync(d)
	var out: Array = []
	for a in GameWorldGen.zones_near(x, z, r):
		if str(a["type"]) == "farm" and _far(a, x, z) <= r:
			out.append(a)
	out.sort_custom(func(a, b): return _far(a, x, z) < _far(b, x, z))
	return out


static func _far(a: Dictionary, x: float, z: float) -> float:
	return Vector2(x - float(a["x"]) - 0.5, z - float(a["z"]) - 0.5).length()


## The farm whose ground the heir stands on, {} for none.
static func at(d: GameDynasty, x: int, z: int) -> Dictionary:
	var list := near(d, float(x) + 0.5, float(z) + 0.5, float(setting("reach")))
	return {} if list.is_empty() else list[0]


static func get_farm(d: GameDynasty, id: String) -> Dictionary:
	if d.world_gen < GEN or parse(id).is_empty():
		return {}
	GameWorldGen.sync(d)
	for a in GameWorldGen.zones():
		if str(a["id"]) == id:
			return a
	for a in GameWorldGen.runtime_places():
		if str(a["id"]) == id:
			return a
	return {}


## The kinds of farm a town has in this world: both, but for a town with no room for one.
static func kinds_of(d: GameDynasty, town: String) -> Array:
	if d.world_gen < GEN or town == "":
		return []
	GameWorldGen.sync(d)
	if not GameWorldGen.anchor(town).is_empty():
		return KINDS.filter(func(k): return GameWorldGen.zones().any(func(a): return str(a["id"]) == make_id(town, k)))
	return KINDS.filter(func(k): return not get_farm(d, make_id(town, k)).is_empty())


# ---------------------------------------------------------------- how it looks

## The glyphs a block of tiles gets from the farms in it, by GameWorldGen.tile_key (GameWildsSites._block_glyphs).
static func glyphs_in(rect: Rect2i) -> Dictionary:
	var out := {}
	if GameWorldGen.world_gen() < GEN:
		return out
	var c := Vector2(rect.position) + Vector2(rect.size) * 0.5
	for a in GameWorldGen.zones_near(c.x, c.y, float(maxi(rect.size.x, rect.size.y))):
		if str(a["type"]) != "farm":
			continue
		var rows: Array = data()["kinds"][str(a["kind"])]["layout"]
		var corner := _corner(a)
		for j in rows.size():
			var row := str(rows[j])
			for i in row.length():
				var t := corner + Vector2i(i, j)
				if row[i] != "." and rect.has_point(t):
					out[GameWorldGen.tile_key(t.x, t.y)] = str(data()["legend"][row[i]])
	return out


static func _corner(a: Dictionary) -> Vector2i:
	var rows: Array = data()["kinds"][str(a["kind"])]["layout"]
	return Vector2i(int(a["x"]) - str(rows[0]).length() / 2, int(a["z"]) - rows.size() / 2)


## The picture of the crop on a tile now: the season's, burnt in patches while raiders have the farm.
static func look(d: GameDynasty, x: int, z: int) -> String:
	var looks: Dictionary = data()["looks"]
	var farm := at(d, x, z)
	if not farm.is_empty() and raided(d, str(farm["id"])) and GameWorldGen._lat(d.seed_value, 977, x, z) < float(data()["raid"]["spoiled"]):
		return str(looks["raided"])
	return str(looks[str(d.world.season()["id"])])


## Has the fields drawn again when the season turns, or raiders come or go: `sb.farm_seen` is what the farms near the heir looked like last.
static func follow(sb: GameSandbox) -> void:
	var d := sb.d
	var p := sb.heir_point()
	var now := {}
	for a in near(d, p.x, p.y, float(setting("drawn_reach"))):
		var id := str(a["id"])
		now[id] = "%s|%s" % [d.world.season()["id"], raided(d, id)]
		if sb.farm_seen.has(id) and sb.farm_seen[id] != now[id]:
			var r := int(a["radius"])
			GameWorldGen.note_drawn(Rect2i(int(a["x"]) - r, int(a["z"]) - r, r * 2 + 1, r * 2 + 1))
	sb.farm_seen = now


# ---------------------------------------------------------------- the harvest and the raiders

static func _u(seed_value: int, town: String, kind: String, what: String, n: int = 0) -> float:
	return float(absi(hash([seed_value, "farmland", what, town, kind, n])) % 100003) / 100003.0


static func period(d: GameDynasty) -> int:
	return int(floor(d.world.year * float(SEASONS)))


## The row of `harvest` a town's farms of a kind have in a year (this one without).
static func harvest(d: GameDynasty, town: String, kind: String, year: int = -1) -> Dictionary:
	var y := year if year >= 0 else int(floor(d.world.year))
	var rows: Array = data()["harvest"]
	var total := 0.0
	for r in rows:
		total += float(r["w"])
	var u := _u(d.seed_value, town, kind, "harvest", y) * total
	for r in rows:
		u -= float(r["w"])
		if u < 0.0:
			return r
	return rows.back()


## Whether raiders come to a farm in a season (counted from the founding), whatever was done about them.
static func raid_in(d: GameDynasty, id: String, n: int) -> bool:
	var q := parse(id)
	var raid: Dictionary = data()["raid"]
	if q.is_empty() or n < int(raid["quiet_years"]) * SEASONS or GameCreative.peaceful(d):
		return false
	return _u(d.seed_value, str(q["town"]), str(q["kind"]), "raid", n) * 100.0 < float(raid["percent"])


static func _held(d: GameDynasty, id: String, n: int) -> bool:
	return raid_in(d, id, n) and not (d.farmland.get("cleared", {}).get(id, []) as Array).has(n)


## Whether raiders have a farm now.
static func raided(d: GameDynasty, id: String) -> bool:
	return d.world_gen >= GEN and _held(d, id, period(d))


## Whether a farm is still short after last season's raid.
static func short_now(d: GameDynasty, id: String) -> bool:
	return d.world_gen >= GEN and not raided(d, id) and _held(d, id, period(d) - 1)


## "raided", "after", or the harvest's own id.
static func state(d: GameDynasty, id: String) -> String:
	if raided(d, id):
		return "raided"
	if short_now(d, id):
		return "after"
	var q := parse(id)
	return str(harvest(d, str(q["town"]), str(q["kind"]))["id"])


# ---------------------------------------------------------------- prices

## The kinds of farm an item comes from.
static func grown_by(item: String) -> Array:
	var tags: Array = GameItems.item_def(item).get("tags", [])
	return KINDS.filter(func(k): return (data()["kinds"][k]["foods"]["tags"] as Array).any(func(t): return tags.has(t)))


static func material_by(material: String) -> Array:
	return KINDS.filter(func(k): return (data()["kinds"][k]["foods"]["materials"] as Array).has(material))


## What a town's farm of a kind makes of the price of what it grows: 1.0 with no such farm.
static func kind_mult(d: GameDynasty, town: String, kind: String) -> float:
	if not kinds_of(d, town).has(kind):
		return 1.0
	var id := make_id(town, kind)
	var m := float(harvest(d, town, kind)["price"])
	if raided(d, id):
		m *= float(data()["raid"]["price"])
	elif short_now(d, id):
		m *= float(data()["raid"]["after"])
	return m


static func _mult(d: GameDynasty, kinds: Array) -> float:
	if kinds.is_empty() or d.world_gen < GEN:
		return 1.0
	var m := 0.0
	for k in kinds:
		m += kind_mult(d, d.world.stock_place(), k)
	return m / float(kinds.size())


## A price of the shops here once the town's farms have had their say. `gold` is what it was and `kinds` the farms it comes from (`grown_by`,
## `material_by`). Never brought down to what any shop pays for the thing (`at_best`), so plenty is no way to make money.
static func price(d: GameDynasty, kinds: Array, gold: int, at_best: Callable) -> int:
	var m := _mult(d, kinds)
	if m == 1.0:
		return gold
	var g := maxi(1, int(round(float(gold) * m)))
	return g if m > 1.0 else maxi(g, mini(gold, int(at_best.call()) + 1))


## What the shop's panel says of it, "" when a shop sells none of it or it is an ordinary year. `items` are the ids and `materials` those it sells.
static func shop_note(d: GameDynasty, items: Array, materials: Array) -> String:
	if d.world_gen < GEN:
		return ""
	var town := d.world.stock_place()
	var lines: Array = []
	for k in kinds_of(d, town):
		if not items.any(func(i): return grown_by(str(i)).has(k)) and not materials.any(func(m): return material_by(str(m)).has(k)):
			continue
		var st := state(d, make_id(town, k))
		if st == "fair":
			continue
		var foods := text("foods_" + str(k))
		var line := text("shop_" + st, {"foods": foods, "name": name_for(k, GameTalk.town_name(town))})
		lines.append(line)
	return " ".join(lines)


# ---------------------------------------------------------------- what the heir can do there

static func owned(d: GameDynasty, id: String) -> bool:
	return d.farmland.get("owned", {}).has(id)


static func _vals(d: GameDynasty, farm: Dictionary) -> Dictionary:
	return {"heir": d.heir.name, "house": "House %s" % d.dynasty_name, "name": farm["name"], "town": farm["town_name"]}


static func work_pay(d: GameDynasty, farm: Dictionary) -> int:
	var amount := float(GameData.bal("work_gold")) * GameData.enemy_scale(d.gen) * float(data()["work"]["mult"]) * float(harvest(d, str(farm["place"]), str(farm["kind"]))["yield"])
	amount *= 1.0 + d.heir.trait_total("work_gold") + d.echo_total("glory")
	amount *= GameWorldEvents.mult(d, "work_gold_mult") * GameSubclass.perk(d.heir, "work_mult")
	return maxi(1, int(round(amount)))


static func buy_price(d: GameDynasty) -> int:
	return maxi(1, int(round(float(data()["own"]["price"]) * GameItems.price_mult(d))))


## Never more than the farm would cost now, whatever the prices are.
static func sell_price(d: GameDynasty) -> int:
	return maxi(1, mini(buy_price(d) - 1, int(round(float(data()["own"]["price"]) * GameData.enemy_scale(d.gen) * float(data()["own"]["sell"])))))


static func year_income(d: GameDynasty) -> int:
	return maxi(1, int(round(float(data()["own"]["income"]) * GameData.enemy_scale(d.gen))))


## What stands at the head of the farm's panel.
static func lead(d: GameDynasty, farm: Dictionary) -> String:
	var v := _vals(d, farm)
	var out := text("lead_" + state(d, str(farm["id"])), v)
	return "%s %s" % [text("lead_owned", v), out] if owned(d, str(farm["id"])) else out


## What can be done at a farm: [{id, label, note, why ("" when it can be done)}].
static func options(d: GameDynasty, farm: Dictionary) -> Array:
	var id := str(farm["id"])
	var v := _vals(d, farm)
	var held := raided(d, id)
	var out: Array = []
	v["years"] = text("years" if d.years_for("work") != 1 else "year", {"n": d.years_for("work")})
	v["gold"] = GameText.num(work_pay(d, farm))
	out.append({"id": "work", "label": text("work", v), "note": text("work_note", v), "why": text("raided_now") if held else ""})
	if owned(d, id):
		v["gold"] = GameText.num(sell_price(d))
		out.append({"id": "sell", "label": text("sell", v), "note": text("sell_note", v), "why": text("raided_now") if held else ""})
	else:
		var cost := buy_price(d)
		v["gold"] = GameText.num(year_income(d))
		var note := text("buy_note", v)
		v["gold"] = GameText.num(cost)
		var why := ""
		if held:
			why = text("raided_now")
		elif (d.farmland.get("owned", {}) as Dictionary).size() >= int(data()["own"]["most"]):
			why = text("too_many")
		elif d.heir.gold < cost:
			why = text("no_gold", v)
		out.append({"id": "buy", "label": text("buy", v), "note": note, "why": why})
	return out


## Does one of `options`: {ok, lines}. (Raiders are a fight on the map: `drive`.)
static func act(d: GameDynasty, id: String, option: String) -> Dictionary:
	var farm := get_farm(d, id)
	if farm.is_empty() or d.state != "life" or d.battle != null:
		return {"ok": false, "lines": [text("gone")]}
	for o in options(d, farm):
		if str(o["id"]) == option and str(o["why"]) != "":
			return {"ok": false, "lines": [str(o["why"])]}
	var v := _vals(d, farm)
	match option:
		"work":
			var g := work_pay(d, farm)
			v["gold"] = GameText.num(g)
			d.heir.gold += g
			var gifts: Array = data()["kinds"][str(farm["kind"])]["gift"]
			var item := str(gifts[absi(hash([d.seed_value, "farm_gift", id, period(d)])) % gifts.size()])
			d.heir.inventory.append(item)
			v["item"] = GameItems.item_name(item).to_lower()
			return {"ok": true, "lines": d._finish_time("work", [text("worked", v)])}
		"buy":
			if owned(d, id):
				return {"ok": false, "lines": [text("gone")]}
			var cost := buy_price(d)
			v["gold"] = GameText.num(cost)
			d.heir.gold -= cost
			var own: Dictionary = d.farmland.get("owned", {})
			own[id] = int(floor(d.world.year))
			d.farmland["owned"] = own
			d._say(text("bought", v))
			return {"ok": true, "lines": [text("bought", v)]}
		"sell":
			if not owned(d, id):
				return {"ok": false, "lines": [text("gone")]}
			var got := sell_price(d)
			v["gold"] = GameText.num(got)
			d.heir.gold += got
			(d.farmland["owned"] as Dictionary).erase(id)
			_tidy(d)
			d._say(text("sold", v))
			return {"ok": true, "lines": [text("sold", v)]}
	return {"ok": false, "lines": [text("gone")]}


## What a farm of the house's brings in for one year (counted from the founding): its harvest, less a season for each the raiders had it.
static func income_of(d: GameDynasty, id: String, year: int) -> float:
	var q := parse(id)
	var lost := 0
	for s in SEASONS:
		if _held(d, id, year * SEASONS + s):
			lost += 1
	return float(year_income(d)) * float(harvest(d, str(q["town"]), str(q["kind"]), year)["yield"]) * (1.0 - float(lost) / float(SEASONS))


## Years went by: the house's farms pay for each whole one (nothing with none), and what is long over is forgotten.
static func on_years(d: GameDynasty, _years: float, msgs: Array) -> void:
	if d.farmland.is_empty():
		return
	var now := int(floor(d.world.year))
	var sum := 0.0
	var own: Dictionary = d.farmland.get("owned", {})
	for id in own:
		for y in range(maxi(int(own[id]), now - MOST_YEARS), now):
			sum += income_of(d, str(id), y)
		own[id] = maxi(int(own[id]), now)
	var gold := int(round(sum))
	if gold > 0:
		d.heir.gold += gold
		var line := text("income", {"house": "House %s" % d.dynasty_name, "gold": GameText.num(gold)})
		msgs.append(line)
		d._say(line)
	_tidy(d)


static func _tidy(d: GameDynasty) -> void:
	var c: Dictionary = d.farmland.get("cleared", {})
	for id in c.keys():
		c[id] = (c[id] as Array).filter(func(n): return int(n) >= period(d) - 2 * SEASONS)
		if (c[id] as Array).is_empty():
			c.erase(id)
	for k in ["cleared", "owned"]:
		if d.farmland.has(k) and (d.farmland[k] as Dictionary).is_empty():
			d.farmland.erase(k)


# ---------------------------------------------------------------- the raiders

## Who has a farm this season: creature ids, the same until they are gone.
static func raiders_of(d: GameDynasty, id: String) -> Array:
	if not raided(d, id):
		return []
	var raid: Dictionary = data()["raid"]
	var h := absi(hash([d.seed_value, "farm_raiders", id, period(d)]))
	var most := int(raid["count"][1]) if d.heir.level >= int(raid["pair_level"]) else int(raid["count"][0])
	var out: Array = []
	for i in int(raid["count"][0]) + h % (most - int(raid["count"][0]) + 1):
		out.append(str(raid["foes"][(h / 7) % (raid["foes"] as Array).size()]))
	return out


static func _names(ids: Array) -> String:
	return GameMessages.text("life", "list_comma").join(ids.map(func(i): return str(GameCombat.creature_def(str(i)).get("name", i))))


## The raiders of a farm where they stand now, as the agents the screen draws.
static func raiders_at(d: GameDynasty, farm: Dictionary) -> Array:
	return _stood(d, farm, raiders_of(d, str(farm["id"])), "raider", float(data()["raid"]["spread"]))


## The farm's animals, wandering a little each hour, gone while raiders are there (and by night, in the barn).
static func animals_at(d: GameDynasty, farm: Dictionary) -> Array:
	if raided(d, str(farm["id"])) or not _by_day(d):
		return []
	var of: Array = data()["kinds"][str(farm["kind"])]["animals"]
	var ids: Array = []
	for i in (int(setting("animals")) if str(farm["kind"]) == "stock" else of.size()):
		ids.append(of[i % of.size()])
	var out: Array = []
	var corner := _corner(farm)
	var open: Array = _open_tiles(farm)
	var slot := int(floor(GameDay.hour(d) * 2.0))
	for i in ids.size():
		var t: Vector2i = corner + (open[absi(hash([d.seed_value, "farm_stock", str(farm["id"]), i, GameDay.day_number(d), slot])) % open.size()] as Vector2i)
		out.append(_agent(farm, str(ids[i]), "animal", i, float(t.x) + 0.5, float(t.y) + 0.5))
	return out


## The tiles of a layout an animal may stand on: inside its pens (stock), or round the house (crops).
static func _open_tiles(farm: Dictionary) -> Array:
	var rows: Array = data()["kinds"][str(farm["kind"])]["layout"]
	var out: Array = []
	for j in range(1, rows.size() - 1):
		for i in range(1, str(rows[j]).length() - 1):
			if str(rows[j])[i] == "." and (str(farm["kind"]) != "stock" or _penned(rows, i, j)):
				out.append(Vector2i(i, j))
	return out


## Whether a tile has fence on both sides of it in its row and column, the outer fence aside: the inside of a pen.
static func _penned(rows: Array, i: int, j: int) -> bool:
	var row := str(rows[j])
	var left := row.rfind("f", i)
	var up := false
	for k in range(1, j):
		up = up or str(rows[k])[i] == "f"
	return left > 0 and up and j < rows.size() - 2


static func _stood(d: GameDynasty, farm: Dictionary, ids: Array, what: String, spread: float) -> Array:
	var out: Array = []
	for i in ids.size():
		var u := _u(d.seed_value, str(farm["id"]), what, "stand", i * 97 + int(floor(GameDay.hour(d))))
		var a := TAU * (u + float(i) / float(ids.size()))
		out.append(_agent(farm, str(ids[i]), what, i, float(farm["x"]) + 0.5 + cos(a) * (1.0 + spread * u), float(farm["z"]) + 0.5 + sin(a) * (1.0 + spread * u)))
	return out


static func _agent(farm: Dictionary, creature: String, what: String, i: int, x: float, z: float) -> Dictionary:
	return {"id": creature, "creature": creature, "x": x, "z": z, "mode": "idle", "uid": "%s#%s%d" % [farm["id"], what, i], "site": str(farm["id"]), "farm": what,
		"scale": float(setting("scales").get(creature, 1.0))}


static func _by_day(d: GameDynasty) -> bool:
	var h := GameDay.hour(d)
	return h >= float(setting("folk_from")) and h < float(setting("folk_to"))


## The animals and raiders within sight of the heir (GameSandbox.landmark_dwellers).
static func agents(sb: GameSandbox) -> Array:
	var out: Array = []
	var p := sb.heir_point()
	for farm in near(sb.d, p.x, p.y, float(GameWilds.setting("see_range")) + 24.0):
		out.append_array(raiders_at(sb.d, farm))
		out.append_array(animals_at(sb.d, farm))
	return out


## The farmer out in the fields by day, as the screen draws townsfolk (GameQuestRoad.people); none while raiders are there.
static func folk(d: GameDynasty, x: float, z: float, reach: float) -> Array:
	var out: Array = []
	if d.world_gen < GEN or not _by_day(d):
		return out
	for farm in near(d, x, z, reach + 10.0):
		if raided(d, str(farm["id"])):
			continue
		var h := absi(hash([d.seed_value, "farmer", str(farm["id"]), GameDay.day_number(d), int(floor(GameDay.hour(d)))]))
		var px := float(farm["x"]) + 0.5 + float(h % 7) - 3.0
		var pz := float(farm["z"]) + 0.5 + float((h / 7) % 3)
		if Vector2(px, pz).distance_to(Vector2(x, z)) <= reach:
			out.append({"id": "farmer|" + str(farm["id"]), "class": "ranger", "race": "human", "color": "#9a7440", "creature": "", "scale": GameVillagers.scale_of("human"), "x": px, "z": pz, "dx": 1 if h % 2 == 0 else -1,
				"job": text("farmer"), "job_id": "farmer", "place": "", "gate": ""})
	return out


static func hint(sb: GameSandbox) -> String:
	var farm := at(sb.d, sb.heir.x, sb.heir.y)
	if farm.is_empty():
		return ""
	return text("hint_raided" if raided(sb.d, str(farm["id"])) else "hint", {"name": farm["name"]})


## Use on a farm's ground: its panel, or the raiders on it met. {} off any farm.
static func use(sb: GameSandbox) -> Dictionary:
	var farm := at(sb.d, sb.heir.x, sb.heir.y)
	if farm.is_empty():
		return {}
	if raided(sb.d, str(farm["id"])):
		return drive(sb, str(farm["id"]))
	var line := lead(sb.d, farm)
	sb.log.append({"kind": "site", "text": line})
	return {"ok": true, "text": line, "open": "farm", "farm": str(farm["id"])}


## The heir sets on the raiders of a farm, or they on the heir who walks up to them: a fight on the map. {ok, text}.
static func drive(sb: GameSandbox, id: String) -> Dictionary:
	var d := sb.d
	var farm := get_farm(d, id)
	var foes := raiders_of(d, id)
	if farm.is_empty() or foes.is_empty() or d.battle != null or d.state != "life":
		return {"ok": false, "text": text("gone")}
	var v := _vals(d, farm)
	if d.start_encounter(foes, "", float(data()["raid"]["level_mult"])) == null:
		return {"ok": false, "text": text("gone")}
	var spots := raiders_at(d, farm).map(func(a): return Vector2(float(a["x"]), float(a["z"])))
	GameTraffic._on_map(sb, spots[0], spots)
	sb.sneaking = false
	sb.fight_site = {"id": id, "farm": period(d)}
	v["foes"] = _names(foes)
	var line := text("fight", v)
	sb.log.append({"kind": "fight", "text": line})
	return {"ok": true, "text": line}


## Raiders the heir has walked right up to fight (GameSandbox.step). Whether a fight began.
static func meet(sb: GameSandbox) -> bool:
	var d := sb.d
	if d.world_gen < GEN or d.battle != null or d.state != "life" or sb.space != "world" or sb.storey() > 0 or GameCreative.peaceful(d):
		return false
	var p := sb.heir_point()
	for farm in near(d, p.x, p.y, float(setting("reach"))):
		for a in raiders_at(d, farm):
			if sb.reaches_heir(a, GameSneak.scale(sb, float(GameSandbox.setting("contact_range")))) and not GameCamp.shields(sb, a) and not GameFieldSpells.wards(d, a):
				return bool(drive(sb, str(farm["id"]))["ok"])
	return false


## After a fight begun by `drive` (GameSandbox._after_landmark_fight): won, the season the raiders came in counts as saved, and the farm and the town are grateful.
static func after_fight(sb: GameSandbox, site: Dictionary) -> void:
	var d := sb.d
	var id := str(site["id"])
	var q := parse(id)
	var farm := get_farm(d, id)
	if q.is_empty() or farm.is_empty():
		return
	var v := _vals(d, farm)
	if d.last_result != "victory":
		sb.log.append({"kind": "site", "text": text("fled", v)})
		return
	var c: Dictionary = d.farmland.get("cleared", {})
	var list: Array = c.get(id, [])
	if not list.has(int(site["farm"])):
		list.append(int(site["farm"]))
	c[id] = list
	d.farmland["cleared"] = c
	var gold := maxi(1, int(round(float(data()["raid"]["thanks"]) * GameData.enemy_scale(d.gen))))
	d.heir.gold += gold
	v["gold"] = GameText.num(gold)
	var line := text("won", v)
	d._say(line)
	sb.log.append({"kind": "site", "text": line})
	sb.drop_news.append({"text": line, "kind": "news", "bad": false})
	GameTownMemory.note(d, str(farm["place"]), "farm")
	follow(sb)


## The news that raiders are at a farm near the heir, once each (`told_farms` is the sandbox's own, never saved): "" for none.
static func news(sb: GameSandbox) -> String:
	var d := sb.d
	var p := sb.heir_point()
	for farm in near(d, p.x, p.y, float(setting("news_reach"))):
		var id := str(farm["id"])
		if raided(d, id) and int(sb.told_farms.get(id, -1)) != period(d):
			sb.told_farms[id] = period(d)
			var v := _vals(d, farm)
			v["way"] = GameRoads._way(Vector2(float(farm["x"]), float(farm["z"])) - p)
			return text("news", v)
	return ""


# ---------------------------------------------------------------- saving

## What the family did, as it loads: only ids that name a farm, whole numbers, no more farms than a house may own.
static func load_state(v: Variant) -> Dictionary:
	var out := {}
	if typeof(v) != TYPE_DICTIONARY:
		return out
	var cleared := {}
	if typeof(v.get("cleared")) == TYPE_DICTIONARY:
		for id in v["cleared"]:
			if parse(str(id)).is_empty() or typeof(v["cleared"][id]) != TYPE_ARRAY or cleared.size() >= 64:
				continue
			var list: Array = []
			for n in v["cleared"][id]:
				if typeof(n) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(n)) and absf(float(n)) < 1.0e9 and list.size() < 16:
					list.append(int(n))
			if not list.is_empty():
				cleared[str(id)] = list
	var own := {}
	if typeof(v.get("owned")) == TYPE_DICTIONARY:
		for id in v["owned"]:
			var y: Variant = v["owned"][id]
			if not parse(str(id)).is_empty() and typeof(y) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(y)) and absf(float(y)) < 1.0e9 and own.size() < int(data()["own"]["most"]):
				own[str(id)] = maxi(0, int(y))
	if not cleared.is_empty():
		out["cleared"] = cleared
	if not own.is_empty():
		out["owned"] = own
	return out


# ---------------------------------------------------------------- the data

static func _num(v: Variant, lo: float, hi: float) -> bool:
	return typeof(v) in [TYPE_INT, TYPE_FLOAT] and float(v) >= lo and float(v) <= hi


static func validate() -> Array:
	return problems(data())


## The same for data given (tests).
static func problems(dat: Dictionary) -> Array:
	var bad: Array = []
	for k in ["settings", "kinds", "legend", "looks", "raid", "work", "own", "text"]:
		if typeof(dat.get(k)) != TYPE_DICTIONARY:
			return ["farmland.json: %s is missing" % k]
	if typeof(dat.get("harvest")) != TYPE_ARRAY or (dat["harvest"] as Array).is_empty():
		return ["farmland.json: harvest is missing"]
	var s: Dictionary = dat["settings"]
	var want := {"radius": [6, 16], "angles": [4, 64], "road_clear": [2, 20], "reach": [4, 16], "folk_from": [0, 24], "folk_to": [0, 24], "animals": [0, 12],
		"news_reach": [0, 400], "note_ticks": [1, 600], "drawn_reach": [16, 400]}
	for k in want:
		if not _num(s.get(k), want[k][0], want[k][1]):
			bad.append("farmland.json: settings.%s must be a number from %s to %s" % [k, want[k][0], want[k][1]])
	for b in ["home", "far"]:
		for k in {"near": 0, "step": 0, "rings": 0, "clear": 0}:
			if typeof(s.get(b)) != TYPE_DICTIONARY or not _num(s[b].get(k), 1, 200):
				bad.append("farmland.json: settings.%s.%s must be a number from 1 to 200" % [b, k])
	if not bad.is_empty():
		return bad
	if typeof(s.get("scales")) != TYPE_DICTIONARY or (s["scales"] as Dictionary).keys().any(func(k): return not GameFarm.is_farm(str(k)) or not _num(s["scales"][k], 0.2, 2)):
		bad.append("farmland.json: settings.scales must give farm animals a size from 0.2 to 2")
	var ring := float(GameWorldGen.setting("anchor_radius")["town"]) + 12.0   # (past the wall)
	for b in ["home", "far"]:
		if float(s[b]["near"]) - float(s["radius"]) < ring:
			bad.append("farmland.json: settings.%s.near must keep a farm outside the town's wall (%d or more)" % [b, int(ring + float(s["radius"]))])
	var glyphs := GameWilds.glyph_ids()
	for k in dat["legend"]:
		if str(k).length() != 1 or (str(dat["legend"][k]) != CROP and not glyphs.has(str(dat["legend"][k]))):
			bad.append("farmland.json: legend '%s' must be one letter naming a glyph of wilds.json" % k)
	for k in ["spring", "summer", "autumn", "winter", "raided"]:
		if not glyphs.has(str(dat["looks"].get(k, ""))):
			bad.append("farmland.json: looks.%s must name a glyph of wilds.json" % k)
	for k in KINDS:
		if typeof(dat["kinds"].get(k)) != TYPE_DICTIONARY:
			bad.append("farmland.json: kinds.%s is missing" % k)
			continue
		var kd: Dictionary = dat["kinds"][k]
		if not "{town}" in str(kd.get("name", "")):
			bad.append("farmland.json: kinds.%s.name must hold {town}" % k)
		var rows: Variant = kd.get("layout")
		if typeof(rows) != TYPE_ARRAY or (rows as Array).is_empty():
			bad.append("farmland.json: kinds.%s.layout is missing" % k)
			continue
		var w := str(rows[0]).length()
		var doors := 0
		for r in rows:
			if str(r).length() != w:
				bad.append("farmland.json: kinds.%s.layout has rows of different lengths" % k)
			for ch in str(r):
				if ch != "." and not dat["legend"].has(ch):
					bad.append("farmland.json: kinds.%s.layout uses '%s', which the legend does not have" % [k, ch])
				elif ch != "." and str(dat["legend"][ch]) == "cot_door_low":
					doors += 1
		if doors != 1:
			bad.append("farmland.json: kinds.%s.layout needs one house (one door)" % k)
		if Vector2(w, (rows as Array).size()).length() * 0.5 > float(s["radius"]) + 1.0:
			bad.append("farmland.json: kinds.%s.layout does not fit settings.radius" % k)
		for a in kd.get("animals", [""]):
			if not GameFarm.is_farm(str(a)):
				bad.append("farmland.json: kinds.%s.animals names %s, which is no farm animal" % [k, a])
		for i in kd.get("gift", [""]):
			if GameItems.item_def(str(i)).is_empty():
				bad.append("farmland.json: kinds.%s.gift names %s, which is no item" % [k, i])
		var foods: Variant = kd.get("foods")
		if typeof(foods) != TYPE_DICTIONARY or typeof(foods.get("tags")) != TYPE_ARRAY or typeof(foods.get("materials")) != TYPE_ARRAY:
			bad.append("farmland.json: kinds.%s.foods needs tags and materials" % k)
			continue
		for m in foods["materials"]:
			if GameMaterials.get_material(str(m)).is_empty():
				bad.append("farmland.json: kinds.%s.foods names %s, which is no material" % [k, m])
	for h in dat["harvest"]:
		if not dat["text"].has("lead_" + str(h.get("id", ""))) or not _num(h.get("w"), 1, 1000) or not _num(h.get("price"), 0.5, 2) or not _num(h.get("yield"), 0.1, 3):
			bad.append("farmland.json: harvest %s needs a lead_ text, w 1 or more, price 0.5 to 2 and yield 0.1 to 3" % h.get("id", "?"))
	var raid: Dictionary = dat["raid"]
	var rw := {"percent": [0, 50], "quiet_years": [0, 100], "price": [1, 3], "after": [1, 3], "spoiled": [0, 1], "pair_level": [1, 100], "level_mult": [0.2, 3], "spread": [0, 8], "thanks": [0, 1000]}
	for k in rw:
		if not _num(raid.get(k), rw[k][0], rw[k][1]):
			bad.append("farmland.json: raid.%s must be a number from %s to %s" % [k, rw[k][0], rw[k][1]])
	if typeof(raid.get("count")) != TYPE_ARRAY or (raid["count"] as Array).size() != 2 or not _num(raid["count"][0], 1, 4) or not _num(raid["count"][1], raid["count"][0], 4):
		bad.append("farmland.json: raid.count must be two numbers from 1 to 4, the lower first")
	if typeof(raid.get("foes")) != TYPE_ARRAY or (raid["foes"] as Array).is_empty() or (raid["foes"] as Array).any(func(f): return GameCombat.creature_def(str(f)).is_empty()):
		bad.append("farmland.json: raid.foes must name creatures")
	if not _num(dat["work"].get("mult"), 0.1, 5):
		bad.append("farmland.json: work.mult must be a number from 0.1 to 5")
	for k in {"price": [1, 100000], "income": [1, 100000], "sell": [0.1, 0.9], "most": [1, 32]}:
		if not _num(dat["own"].get(k), {"price": 1, "income": 1, "sell": 0.1, "most": 1}[k], {"price": 100000, "income": 100000, "sell": 0.9, "most": 32}[k]):
			bad.append("farmland.json: own.%s is out of range" % k)
	for k in ["hint", "hint_raided", "lead_after", "lead_raided", "lead_owned", "work", "work_note", "worked", "buy", "buy_note", "bought", "sell", "sell_note", "sold",
			"no_gold", "raided_now", "too_many", "gone", "income", "fight", "won", "fled", "news", "shop_good", "shop_poor", "shop_raided", "shop_after", "foods_crops", "foods_stock", "farmer", "leave", "year", "years"]:
		if str(dat["text"].get(k, "")) == "":
			bad.append("farmland.json: text.%s is missing" % k)
	return bad
