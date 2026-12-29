## Batch C2 of the roadmap (items 120-124; data/world/frontier.json), the text game's frontier:
##   120 a boat: bought from a shipwright, it sails between the coastal places faster than the roads (sail) and out to islands no
##       road reaches (voyage: there and back, a fishing ground with its own rarity table and a one-off find on the first visit);
##   121 the deep hold: once the house has dug deep (GameMine) or found a gateway, the dwarves' city opens (seek_hold); it sells rare
##       ore into the stores and buys goods, and its standing with the house rises with every trade (better prices by tier);
##   122 weather disasters: once the saga has begun, each year a flood, a drought or a wildfire may strike a town (keyed dice): at
##       home it damages built pieces (GameRepair.hurt) and spoils stores; prices rise there for a while (mult); defences cut it;
##   123 roads and bridges: the house funds one between two towns (gold and stores, built over years); then it may ride it (ride),
##       a direct road link is walked at its pace (travel_years, read by GameDynasty.travel) and work there pays more (mult);
##   124 the house's chart: each walked place charted for a little gold, kept by every heir, a saving on charted roads, sold once.
## All of it lives in GameDynasty.saga["frontier"] (saved only when set) and starts from a choice on the Frontier panel, except the
## disasters, which need a saga already begun. Every roll is on keyed dice. A house with none of it plays exactly as before.
class_name GameFrontier
extends RefCounted

const PATH := "res://data/world/frontier.json"
const KEY := "frontier"

static var _cache: Dictionary = {}


static func data() -> Dictionary:
	if _cache.is_empty():
		_cache = GameData.load_json(PATH)
	return _cache


static func setting(key: String) -> Variant:
	return data()["settings"][key]


static func text(key: String, vals: Dictionary = {}) -> String:
	return GameText.fill(str(data()["text"][key]), vals)


static func _dice(d: GameDynasty, parts: Array) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = hash([d.seed_value, KEY] + parts)
	return r


static func _busy(d: GameDynasty) -> bool:
	return d.state != "life" or d.heir == null or d.battle != null or d.has_pending_event()


static func state(d: GameDynasty) -> Dictionary:
	var v: Variant = d.saga.get(KEY, {})
	return v if typeof(v) == TYPE_DICTIONARY else {}


static func _part(d: GameDynasty, key: String) -> Dictionary:
	var v: Variant = state(d).get(key, {})
	return v if typeof(v) == TYPE_DICTIONARY else {}


static func _put(d: GameDynasty, key: String, v: Variant) -> void:
	var st := state(d)
	st[key] = v
	d.saga[KEY] = st


static func _scale(d: GameDynasty, gold: float) -> int:
	return maxi(1, int(round(gold * GameData.enemy_scale(d.gen))))


static func _place_name(id: String) -> String:
	return str(GameWorld.place(id).get("name", id))


static func _fail(why: String) -> Dictionary:
	return {"ok": false, "message": why}


static func _done(d: GameDynasty, lines: Array) -> Dictionary:
	for l in lines:
		d._say(str(l))
	return {"ok": true, "message": str(lines.back()) if not lines.is_empty() else "", "lines": lines}


## A trip of the house's own (by sea or on its road): the same steps as GameDynasty.travel, with the years given.
static func _journey(d: GameDynasty, to: String, years: float, line: String) -> Array:
	var msgs: Array = [line]
	var first := to not in d.world.visited
	d.world.visit(to)
	if first:
		var dest := GameWorld.place(to)
		msgs.append(GameMessages.text("life", "no_one_walked", {"house": d.dynasty_name, "dest": dest["name"], "description": dest.get("description", "")}))
	d.quests.on_arrive(d, to, msgs)
	msgs = d._pass_years(years, msgs)
	if d.state == "life":
		msgs.append_array(GameEvents.on_arrive(d, to))
	return msgs


## What the cost table `c` ({gold, materials}) lacks in the heir's purse and the stores, as a line; "" when it can be paid.
static func _lack(d: GameDynasty, gold: int, mats: Dictionary) -> String:
	var short: Array = []
	if d.heir.gold < gold:
		short.append(text("cost_gold", {"gold": GameText.num(gold)}))
	for m in mats:
		if GameCraft.have(d, str(m)) < int(mats[m]):
			short.append(text("cost_mat", {"n": GameText.num(int(mats[m])), "material": GameMaterials.name_of(str(m)).to_lower()}))
	return "" if short.is_empty() else text("need", {"list": ", ".join(short)})


static func cost_text(gold: int, mats: Dictionary) -> String:
	var parts: Array = [text("cost_gold", {"gold": GameText.num(gold)})]
	for m in mats:
		parts.append(text("cost_mat", {"n": GameText.num(int(mats[m])), "material": GameMaterials.name_of(str(m)).to_lower()}))
	return ", ".join(parts)


static func _pay(d: GameDynasty, gold: int, mats: Dictionary) -> void:
	d.heir.gold -= gold
	for m in mats:
		GameCraft.add_material(d, str(m), -int(mats[m]))


# ---------------------------------------------------------------- 120 boats, sailing and islands

static func has_boat(d: GameDynasty) -> bool:
	return typeof(state(d).get("boat")) == TYPE_BOOL and bool(state(d)["boat"])


static func boat_price(d: GameDynasty) -> int:
	return _scale(d, float(data()["boat"]["gold"]))


static func boat_error(d: GameDynasty) -> String:
	if _busy(d) or has_boat(d):
		return text("busy")
	var b: Dictionary = data()["boat"]
	var sold: bool = d.world.location in b["places"]
	for s in b["services"]:
		sold = sold or d.world.has_service(str(s))
	if not sold:
		return text("boat_where")
	if d.heir.gold < boat_price(d):
		return text("boat_gold")
	return ""


static func buy_boat(d: GameDynasty) -> Dictionary:
	var why := boat_error(d)
	if why != "":
		return _fail(why)
	var gold := boat_price(d)
	d.heir.gold -= gold
	_put(d, "boat", true)
	return _done(d, [text("boat_bought", {"heir": d.heir.name, "gold": GameText.num(gold)})])


static func coastal(id: String) -> bool:
	return id in data()["boat"]["coast"]


static func _sail_error(d: GameDynasty) -> String:
	if _busy(d):
		return text("busy")
	if not has_boat(d):
		return text("sail_need_boat")
	if not coastal(d.world.location):
		return text("sail_coast")
	return ""


## The sea routes from here: [{to, years}] (the years already shortened by the weather, as a road is).
static func sea_routes(d: GameDynasty) -> Array:
	var out: Array = []
	var here := d.world.location
	for r in data()["boat"]["sea_routes"]:
		if str(r["a"]) == here or str(r["b"]) == here:
			out.append({"to": str(r["b"]) if str(r["a"]) == here else str(r["a"]), "years": float(r["years"]) * float(d.world.weather().get("travel", 1.0))})
	return out


static func sail_error(d: GameDynasty, to: String) -> String:
	var why := _sail_error(d)
	if why != "":
		return why
	return "" if sea_routes(d).any(func(r): return str(r["to"]) == to) else text("sail_coast")


static func sail(d: GameDynasty, to: String) -> Dictionary:
	var why := sail_error(d, to)
	if why != "":
		return _fail(why)
	var years := 0.0
	for r in sea_routes(d):
		if str(r["to"]) == to:
			years = float(r["years"])
	var msgs := _journey(d, to, years, text("sailed", {"heir": d.heir.name, "place": _place_name(to), "span": GameDynasty._span_text(years)}))
	return {"ok": true, "message": str(msgs.back()), "lines": msgs}


static func isle_visits(d: GameDynasty, id: String) -> int:
	return int(_part(d, "isles").get(id, 0))


static func voyage_error(d: GameDynasty, id: String) -> String:
	if not data()["islands"].has(id):
		return text("busy")
	return _sail_error(d)


## A catch at island `id` on its `n`th visit: [{id, name, rarity, fish, gold}] (pure: keyed on the seed, the island and the visit).
static func catch(d: GameDynasty, id: String, n: int) -> Array:
	var isle: Dictionary = data()["islands"][id]
	var table: Array = isle["fish"]
	var total := 0.0
	for f in table:
		total += float(f["weight"])
	var out: Array = []
	for i in int(isle["casts"]):
		var r := _dice(d, ["fish", id, n, i])
		var roll := r.randf() * total
		for f in table:
			roll -= float(f["weight"])
			if roll < 0.0:
				out.append(f)
				break
	return out


## Sails out to island `id` and back to this harbour: the years pass, the fishing ground is fished, and the first visit finds its find.
static func voyage(d: GameDynasty, id: String) -> Dictionary:
	var why := voyage_error(d, id)
	if why != "":
		return _fail(why)
	var isle: Dictionary = data()["islands"][id]
	var years := float(isle["years"]) * float(d.world.weather().get("travel", 1.0))
	var n := isle_visits(d, id)
	var isles := _part(d, "isles")
	isles[id] = n + 1
	_put(d, "isles", isles)
	var lines: Array = [text("isle_back", {"heir": d.heir.name, "name": isle["name"], "span": GameDynasty._span_text(years)})]
	var fish := 0
	var gold := 0
	var names: Array = []
	for f in catch(d, id, n):
		fish += int(f["fish"])
		gold += _scale(d, float(f["gold"]))
		names.append(text("fish_one", {"rarity": f["rarity"], "name": f["name"]}))
	GameCraft.add_material(d, "fish", fish)
	d.heir.gold += gold
	lines.append(text("isle_catch", {"list": ", ".join(names), "fish": GameText.num(fish), "gold": GameText.num(gold)}))
	if n == 0:
		var find: Dictionary = isle["find"]
		d.heir.gold += _scale(d, float(find["gold"]))
		for m in find["materials"]:
			GameCraft.add_material(d, str(m), int(find["materials"][m]))
		lines.append(str(find["line"]).format({"heir": d.heir.name}))
	var msgs := d._pass_years(years, lines)
	return {"ok": true, "message": str(lines.back()), "lines": msgs, "fish": fish, "gold": gold}


# ---------------------------------------------------------------- 121 the deep hold

## The deepest cell the house has dug at any site (0 with none).
static func deepest(d: GameDynasty) -> int:
	var best := 0
	for site in d.mine:
		var dug: Variant = d.mine[site].get("dug", {}) if typeof(d.mine[site]) == TYPE_DICTIONARY else {}
		if typeof(dug) != TYPE_DICTIONARY:
			continue
		for col in dug:
			for run in dug[col]:
				best = maxi(best, int(run[1]))
	return best


static func found_gateway(d: GameDynasty) -> bool:
	for site in d.mine:
		if not GameMine.gateways(d, str(site)).is_empty():
			return true
	return false


static func hold_open(d: GameDynasty) -> bool:
	return state(d).has("hold") and typeof(state(d)["hold"]) == TYPE_DICTIONARY


static func hold_reached(d: GameDynasty) -> bool:
	return deepest(d) >= int(data()["hold"]["open_depth"]) or found_gateway(d)


static func seek_error(d: GameDynasty) -> String:
	if _busy(d) or hold_open(d):
		return text("busy")
	if not hold_reached(d):
		return text("hold_locked", {"n": GameText.num(int(data()["hold"]["open_depth"])), "now": GameText.num(deepest(d))})
	return ""


static func seek_hold(d: GameDynasty) -> Dictionary:
	var why := seek_error(d)
	if why != "":
		return _fail(why)
	_put(d, "hold", {"standing": 0})
	return _done(d, [text("hold_opened", {"heir": d.heir.name, "name": data()["hold"]["name"]})])


static func standing(d: GameDynasty) -> int:
	return int(_part(d, "hold").get("standing", 0))


static func tier(d: GameDynasty) -> Dictionary:
	var out: Dictionary = data()["hold"]["tiers"][0]
	for t in data()["hold"]["tiers"]:
		if standing(d) >= int(t["at"]):
			out = t
	return out


static func ware_price(d: GameDynasty, i: int) -> int:
	return _scale(d, float(data()["hold"]["wares"][i]["gold"]) * float(tier(d)["buy"]))


static func sell_price(d: GameDynasty, material: String) -> int:
	var lot := mini(int(data()["hold"]["lot"]), GameCraft.have(d, material))
	return _scale(d, float(lot) * float(data()["hold"]["buys"].get(material, 0)) * float(tier(d)["sell"]))


## Why the hold cannot trade now, "" when it can: at one of its doors, or in the hall itself (`in_hall`: the heir speaks with its trader there).
static func trade_error(d: GameDynasty, in_hall: bool = false) -> String:
	if _busy(d) or not hold_open(d):
		return text("busy")
	if d.world.location not in data()["hold"]["doors"] and not in_hall and not GameUnderFolk.at_hold(d):
		return text("hold_where")
	return ""


## The house has walked into the hold by the underworld: its gates are open from now on, as after seeking it out.
static func welcome(d: GameDynasty) -> void:
	if not hold_open(d):
		_put(d, "hold", {"standing": 0})


static func _rise(d: GameDynasty, n: int, lines: Array) -> void:
	var before := str(tier(d)["name"])
	var h := _part(d, "hold")
	h["standing"] = mini(int(data()["hold"]["max_standing"]), int(h.get("standing", 0)) + n)
	_put(d, "hold", h)
	if str(tier(d)["name"]) != before:
		lines.append(text("hold_rise", {"tier": tier(d)["name"]}))


static func buy_ware(d: GameDynasty, i: int, in_hall: bool = false) -> Dictionary:
	var why := trade_error(d, in_hall)
	var wares: Array = data()["hold"]["wares"]
	if why == "" and (i < 0 or i >= wares.size()):
		why = text("busy")
	if why == "" and d.heir.gold < ware_price(d, i):
		why = text("hold_gold")
	if why != "":
		return _fail(why)
	var w: Dictionary = wares[i]
	var gold := ware_price(d, i)
	d.heir.gold -= gold
	GameCraft.add_material(d, str(w["material"]), int(w["qty"]))
	var lines: Array = [text("hold_bought", {"heir": d.heir.name, "qty": GameText.num(int(w["qty"])), "material": GameMaterials.name_of(str(w["material"])).to_lower(), "gold": GameText.num(gold)})]
	_rise(d, int(data()["hold"]["per_buy"]), lines)
	return _done(d, lines)


static func sell_goods(d: GameDynasty, material: String, in_hall: bool = false) -> Dictionary:
	var why := trade_error(d, in_hall)
	if why == "" and not data()["hold"]["buys"].has(material):
		why = text("busy")
	if why == "" and GameCraft.have(d, material) <= 0:
		why = text("hold_have")
	if why != "":
		return _fail(why)
	var qty := mini(int(data()["hold"]["lot"]), GameCraft.have(d, material))
	var gold := sell_price(d, material)
	GameCraft.add_material(d, material, -qty)
	d.heir.gold += gold
	var lines: Array = [text("hold_sold", {"heir": d.heir.name, "qty": GameText.num(qty), "material": GameMaterials.name_of(material).to_lower(), "gold": GameText.num(gold)})]
	_rise(d, int(data()["hold"]["per_sell"]), lines)
	return _done(d, lines)


# ---------------------------------------------------------------- 122 weather disasters

## The disasters running now: {town: {kind, until}}.
static func strikes(d: GameDynasty) -> Dictionary:
	return _part(d, "strikes")


static func defences(d: GameDynasty, town: String) -> Array:
	var v: Variant = _part(d, "defences").get(town, [])
	return v if typeof(v) == TYPE_ARRAY else []


static func defended(d: GameDynasty, town: String, kind: String) -> bool:
	return str(data()["disasters"]["kinds"][kind]["defence"]) in defences(d, town)


static func defence_cost(d: GameDynasty, id: String) -> Dictionary:
	var def: Dictionary = data()["disasters"]["defences"][id]
	return {"gold": _scale(d, float(def["gold"])), "materials": def["materials"]}


static func defence_error(d: GameDynasty, id: String) -> String:
	if _busy(d) or not data()["disasters"]["defences"].has(id):
		return text("busy")
	var town := d.world.location
	if town not in setting("towns"):
		return text("defence_town")
	if id in defences(d, town):
		return text("defence_have")
	var c := defence_cost(d, id)
	return _lack(d, int(c["gold"]), c["materials"])


static func build_defence(d: GameDynasty, id: String) -> Dictionary:
	var why := defence_error(d, id)
	if why != "":
		return _fail(why)
	var c := defence_cost(d, id)
	_pay(d, int(c["gold"]), c["materials"])
	var town := d.world.location
	var all := _part(d, "defences")
	var mine: Array = defences(d, town).duplicate()
	mine.append(id)
	all[town] = mine
	_put(d, "defences", all)
	GameTownMemory.note(d, town, "work", id)
	return _done(d, [text("defence_built", {"heir": d.heir.name, "name": data()["disasters"]["defences"][id]["name"], "town": _place_name(town)})])


## The price rise a running disaster puts on `town` (1.0 with none): halved toward 1 by the matching defence.
static func strike_price(d: GameDynasty, town: String) -> float:
	var s: Variant = strikes(d).get(town)
	if typeof(s) != TYPE_DICTIONARY or float(s.get("until", 0.0)) <= d.world.year:
		return 1.0
	var kind := str(s["kind"])
	var p := float(data()["disasters"]["kinds"][kind]["price"])
	if defended(d, town, kind):
		p = 1.0 + (p - 1.0) * (1.0 - float(data()["disasters"]["defences"][data()["disasters"]["kinds"][kind]["defence"]]["cut"]))
	return p


## Strikes `town` with a disaster of `kind` in year `y`: the home town's built pieces and stores suffer. Returns the lines.
static func strike(d: GameDynasty, town: String, kind: String, y: int) -> Array:
	var def: Dictionary = data()["disasters"]["kinds"][kind]
	var all := strikes(d)
	all[town] = {"kind": kind, "until": float(y) + float(def["years"])}
	_put(d, "strikes", all)
	var lines: Array = [text("storm_struck", {"kind": def["name"], "town": _place_name(town)})]
	if town != str(setting("home_town")):
		return lines
	var cut := 0.0
	if defended(d, town, kind):
		cut = float(data()["disasters"]["defences"][def["defence"]]["cut"])
		lines.append(text("storm_cut", {"defence": data()["disasters"]["defences"][def["defence"]]["name"]}))
	var hits := int(floor(float(def["hits"]) * (1.0 - cut)))
	var keys: Array = d.built.keys()
	keys.sort()
	var r := _dice(d, ["strike", y, town])
	var hurt := 0
	for i in mini(hits, keys.size()):
		var k := str(keys.pop_at(r.randi() % keys.size()))
		var p := k.split(",")
		if GameRepair.hurt(d, int(p[0]), int(p[1]), int(p[2]))["ok"]:
			hurt += 1
	var spoiled := 0
	for m in data()["disasters"]["spoils"]:
		var lose := int(floor(float(GameCraft.have(d, str(m))) * float(def["spoil"]) * (1.0 - cut)))
		if lose > 0:
			GameCraft.add_material(d, str(m), -lose)
			spoiled += lose
	if hurt > 0 or spoiled > 0:
		lines.append(text("storm_home", {"kind": def["name"], "hits": GameText.num(hurt), "spoiled": GameText.num(spoiled)}))
	return lines


static func _pick_kind(r: RandomNumberGenerator, town: String) -> String:
	var w: Dictionary = data()["disasters"]["weights"][town]
	var total := 0.0
	for k in w:
		total += float(w[k])
	var roll := r.randf() * total
	for k in w:
		roll -= float(w[k])
		if roll < 0.0:
			return str(k)
	return str(w.keys().back())


# ---------------------------------------------------------------- 123 roads and bridges

static func road_key(a: String, b: String) -> String:
	return "%s|%s" % ([a, b] if a < b else [b, a])


static func road_def(a: String, b: String) -> Dictionary:
	for l in data()["roads"]["links"]:
		if road_key(str(l["a"]), str(l["b"])) == road_key(a, b):
			return l
	return {}


## The year the road between a and b is (or will be) finished; -1 when not funded.
static func road_ready(d: GameDynasty, a: String, b: String) -> float:
	var v: Variant = _part(d, "roads").get(road_key(a, b))
	return float(v) if typeof(v) in [TYPE_INT, TYPE_FLOAT] else -1.0


static func road_built(d: GameDynasty, a: String, b: String) -> bool:
	var y := road_ready(d, a, b)
	return y >= 0.0 and y <= d.world.year


static func road_cost(d: GameDynasty, l: Dictionary) -> Dictionary:
	return {"gold": _scale(d, float(l["gold"])), "materials": l["materials"]}


static func fund_error(d: GameDynasty, a: String, b: String) -> String:
	var l := road_def(a, b)
	if _busy(d) or l.is_empty() or road_ready(d, a, b) >= 0.0:
		return text("busy")
	if d.world.location != a and d.world.location != b:
		return text("road_where")
	var c := road_cost(d, l)
	return _lack(d, int(c["gold"]), c["materials"])


static func fund_road(d: GameDynasty, a: String, b: String) -> Dictionary:
	var why := fund_error(d, a, b)
	if why != "":
		return _fail(why)
	var l := road_def(a, b)
	var c := road_cost(d, l)
	_pay(d, int(c["gold"]), c["materials"])
	var roads := _part(d, "roads")
	roads[road_key(a, b)] = d.world.year + float(l["build_years"])
	_put(d, "roads", roads)
	GameTownMemory.note(d, a, "road", b)
	GameTownMemory.note(d, b, "road", a)
	return _done(d, [text("road_funded", {"heir": d.heir.name, "kind": l["kind"], "a": _place_name(a), "b": _place_name(b), "years": GameText.num(int(l["build_years"]))})])


## The family's built roads out of here: [{to, years, kind}].
static func roads_from(d: GameDynasty, here: String) -> Array:
	var out: Array = []
	for l in data()["roads"]["links"]:
		var a := str(l["a"])
		var b := str(l["b"])
		if (a == here or b == here) and road_built(d, a, b):
			out.append({"to": b if a == here else a, "years": float(l["years"]) * float(d.world.weather().get("travel", 1.0)), "kind": str(l["kind"])})
	return out


static func ride_error(d: GameDynasty, to: String) -> String:
	if _busy(d):
		return text("busy")
	return "" if roads_from(d, d.world.location).any(func(r): return str(r["to"]) == to) else text("road_where")


static func ride(d: GameDynasty, to: String) -> Dictionary:
	var why := ride_error(d, to)
	if why != "":
		return _fail(why)
	var r: Dictionary = roads_from(d, d.world.location).filter(func(x): return str(x["to"]) == to)[0]
	var msgs := _journey(d, to, float(r["years"]), text("road_rode", {"heir": d.heir.name, "kind": r["kind"], "place": _place_name(to), "span": GameDynasty._span_text(float(r["years"]))}))
	return {"ok": true, "message": str(msgs.back()), "lines": msgs}


# ---------------------------------------------------------------- 124 the chart

static func chart(d: GameDynasty) -> Array:
	var v: Variant = state(d).get("chart", [])
	return v if typeof(v) == TYPE_ARRAY else []


static func chart_note(id: String) -> String:
	return str(data()["chart"]["notes"].get(id, data()["chart"]["note_default"]))


static func chart_price(d: GameDynasty) -> int:
	return _scale(d, float(data()["chart"]["gold"]))


static func chart_error(d: GameDynasty, id: String) -> String:
	if _busy(d) or GameWorld.place(id).is_empty():
		return text("busy")
	if id in chart(d):
		return text("chart_already", {"place": _place_name(id)})
	if id not in d.world.visited:
		return text("chart_unvisited")
	if d.heir.gold < chart_price(d):
		return text("chart_gold")
	return ""


static func chart_place(d: GameDynasty, id: String) -> Dictionary:
	var why := chart_error(d, id)
	if why != "":
		return _fail(why)
	d.heir.gold -= chart_price(d)
	var c: Array = chart(d).duplicate()
	c.append(id)
	_put(d, "chart", c)
	return _done(d, [text("chart_done", {"heir": d.heir.name, "place": _place_name(id)})])


static func chart_sold(d: GameDynasty) -> bool:
	return typeof(state(d).get("chart_sold")) == TYPE_BOOL and bool(state(d)["chart_sold"])


static func chart_value(d: GameDynasty) -> int:
	return _scale(d, float(data()["chart"]["sale_per_place"]) * float(chart(d).size()))


static func sell_chart_error(d: GameDynasty) -> String:
	if _busy(d):
		return text("busy")
	if chart_sold(d):
		return text("chart_sold_already")
	if not d.world.has_service(str(data()["chart"]["service"])):
		return text("chart_need_service")
	if chart(d).size() < int(data()["chart"]["min_places"]):
		return text("chart_need_more", {"n": GameText.num(int(data()["chart"]["min_places"]))})
	return ""


static func sell_chart(d: GameDynasty) -> Dictionary:
	var why := sell_chart_error(d)
	if why != "":
		return _fail(why)
	var gold := chart_value(d)
	d.heir.gold += gold
	_put(d, "chart_sold", true)
	return _done(d, [text("chart_sold", {"heir": d.heir.name, "gold": GameText.num(gold)})])


# ---------------------------------------------------------------- hooks

## The years a road trip from `from` to `to` takes (GameDynasty.travel asks): `years` exactly for a house with no frontier; a direct
## link the house has built a road along goes at the road's pace, and a road between two charted places is a little quicker.
static func travel_years(d: GameDynasty, from: String, to: String, years: float) -> float:
	if not d.saga.has(KEY):
		return years
	var out := years
	var l := road_def(from, to)
	if not l.is_empty() and road_built(d, from, to):
		out = minf(out, float(l["years"]) * float(d.world.weather().get("travel", 1.0)))
	var c := chart(d)
	if from in c and to in c:
		out *= float(data()["chart"]["travel_mult"])
	return out


## The frontier's share of a number the rules already have (GameSaga.mult asks): 1.0 for a house with no frontier.
static func mult(d: GameDynasty, key: String) -> float:
	if not d.saga.has(KEY) or d.world == null:
		return 1.0
	var here := d.world.location
	var m := 1.0
	if key == "price_mult":
		m *= strike_price(d, here)
	if key == "work_gold_mult" and not roads_from(d, here).is_empty():
		m *= float(data()["roads"]["work_mult"])
	return m


## Each whole year once the saga has begun: a disaster may strike a town; disasters run out; roads are finished.
static func on_years(d: GameDynasty, years: float, msgs: Array) -> void:
	if d.saga.is_empty() or d.state != "life" or d.heir == null or years <= 0.0:
		return
	var told: Array = []
	var end := d.world.year
	var dis: Dictionary = data()["disasters"]
	var towns: Array = setting("towns")
	for y in range(int(floor(end - years)) + 1, int(floor(end)) + 1):
		var r := _dice(d, ["disaster", y])
		if r.randf() < float(dis["chance"]):
			var town := str(towns[r.randi() % towns.size()])
			told.append_array(strike(d, town, _pick_kind(r, town), y))
	if d.saga.has(KEY):
		var all := strikes(d)
		for town in all.keys():
			if float(all[town]["until"]) <= end:
				told.append(text("storm_over", {"town": _place_name(str(town)), "kind": dis["kinds"][all[town]["kind"]]["name"]}))
				all.erase(town)
		if state(d).has("strikes"):
			_put(d, "strikes", all)
		var roads := _part(d, "roads")
		var done: Array = state(d).get("told", []) if typeof(state(d).get("told")) == TYPE_ARRAY else []
		for k in roads:
			if float(roads[k]) <= end and str(k) not in done:
				var p := str(k).split("|")
				told.append(text("road_done", {"kind": road_def(p[0], p[1])["kind"], "a": _place_name(p[0]), "b": _place_name(p[1])}))
				done.append(str(k))
		if not done.is_empty():
			_put(d, "told", done)
	for m in told:
		msgs.append(m)
		d._say(m)


## The new heir takes over: the boat, the hold's standing, the roads and the chart stay with the house; nothing to do but keep it.
static func on_succession(_d: GameDynasty) -> void:
	pass


static func load_into(v: Dictionary, out: Dictionary) -> void:
	var f: Variant = v.get(KEY)
	if typeof(f) != TYPE_DICTIONARY:
		return
	var st := {}
	if typeof(f.get("boat")) == TYPE_BOOL and f["boat"]:
		st["boat"] = true
	var isles: Variant = f.get("isles")
	if typeof(isles) == TYPE_DICTIONARY:
		var clean := {}
		for k in isles:
			if data()["islands"].has(str(k)) and typeof(isles[k]) in [TYPE_INT, TYPE_FLOAT] and int(isles[k]) > 0:
				clean[str(k)] = int(isles[k])
		if not clean.is_empty():
			st["isles"] = clean
	var h: Variant = f.get("hold")
	if typeof(h) == TYPE_DICTIONARY:
		st["hold"] = {"standing": clampi(GameSaga._i(h.get("standing"), 0), 0, int(data()["hold"]["max_standing"]))}
	var s: Variant = f.get("strikes")
	if typeof(s) == TYPE_DICTIONARY:
		var clean2 := {}
		for t in s:
			var e: Variant = s[t]
			if str(t) in setting("towns") and typeof(e) == TYPE_DICTIONARY and data()["disasters"]["kinds"].has(str(e.get("kind", ""))) and typeof(e.get("until")) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(e["until"])):
				clean2[str(t)] = {"kind": str(e["kind"]), "until": float(e["until"])}
		if not clean2.is_empty():
			st["strikes"] = clean2
	var df: Variant = f.get("defences")
	if typeof(df) == TYPE_DICTIONARY:
		var clean3 := {}
		for t in df:
			if str(t) in setting("towns") and typeof(df[t]) == TYPE_ARRAY:
				var ids: Array = []
				for id in df[t]:
					if typeof(id) == TYPE_STRING and data()["disasters"]["defences"].has(id) and id not in ids:
						ids.append(id)
				if not ids.is_empty():
					clean3[str(t)] = ids
		if not clean3.is_empty():
			st["defences"] = clean3
	var rd: Variant = f.get("roads")
	if typeof(rd) == TYPE_DICTIONARY:
		var clean4 := {}
		for k in rd:
			var p := str(k).split("|")
			if p.size() == 2 and road_key(p[0], p[1]) == str(k) and not road_def(p[0], p[1]).is_empty() and typeof(rd[k]) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(rd[k])):
				clean4[str(k)] = float(rd[k])
		if not clean4.is_empty():
			st["roads"] = clean4
			var told: Variant = f.get("told")
			if typeof(told) == TYPE_ARRAY:
				var t2: Array = (told as Array).filter(func(x): return typeof(x) == TYPE_STRING and clean4.has(x))
				if not t2.is_empty():
					st["told"] = t2
	var c: Variant = f.get("chart")
	if typeof(c) == TYPE_ARRAY:
		var ids2: Array = []
		for id in c:
			if typeof(id) == TYPE_STRING and not GameWorld.place(id).is_empty() and id not in ids2:
				ids2.append(id)
		if not ids2.is_empty():
			st["chart"] = ids2
	if typeof(f.get("chart_sold")) == TYPE_BOOL and f["chart_sold"]:
		st["chart_sold"] = true
	if not st.is_empty():
		out[KEY] = st


static func validate() -> Array:
	var out: Array = []
	var d := data()
	for k in ["settings", "boat", "islands", "hold", "disasters", "roads", "chart", "text"]:
		if not d.has(k):
			out.append("frontier.json has no %s" % k)
	if not out.is_empty():
		return out
	var towns: Array = d["settings"]["towns"]
	for t in towns:
		if GameWorld.place(str(t)).get("type", "") != "town":
			out.append("frontier: %s is not a town" % str(t))
	if str(d["settings"]["home_town"]) not in towns:
		out.append("frontier: the home town must be one of the towns")
	for p in d["boat"]["coast"] + d["boat"]["places"] + d["hold"]["doors"]:
		if GameWorld.place(str(p)).is_empty():
			out.append("frontier: unknown place %s" % str(p))
	for r in d["boat"]["sea_routes"]:
		if str(r["a"]) not in d["boat"]["coast"] or str(r["b"]) not in d["boat"]["coast"] or float(r["years"]) <= 0.0:
			out.append("frontier: a sea route must join two coastal places and take some time")
		for l in GameWorld.place(str(r["a"])).get("links", []):
			if str(l["to"]) == str(r["b"]) and float(r["years"]) >= float(l["years"]):
				out.append("frontier: sailing %s-%s must be quicker than the road" % [r["a"], r["b"]])
	for id in d["islands"]:
		var isle: Dictionary = d["islands"][id]
		if not GameWorld.place(str(id)).is_empty():
			out.append("frontier: island %s must not be a place on the road map" % str(id))
		if (isle["fish"] as Array).is_empty() or int(isle["casts"]) < 1 or float(isle["years"]) <= 0.0:
			out.append("frontier: island %s needs fish, casts and years" % str(id))
		for m in isle["find"]["materials"]:
			if not GameMaterials.has(str(m)):
				out.append("frontier: island %s finds unknown material %s" % [id, m])
	for w in d["hold"]["wares"]:
		if not GameMaterials.has(str(w["material"])):
			out.append("frontier: the hold sells unknown material %s" % str(w["material"]))
	for m in d["hold"]["buys"]:
		if not GameMaterials.has(str(m)):
			out.append("frontier: the hold buys unknown material %s" % str(m))
	var last := -1
	for t in d["hold"]["tiers"]:
		if int(t["at"]) <= last:
			out.append("frontier: hold tiers must rise")
		last = int(t["at"])
	for k in d["disasters"]["kinds"]:
		if not d["disasters"]["defences"].has(str(d["disasters"]["kinds"][k]["defence"])):
			out.append("frontier: disaster %s has no defence" % str(k))
		if float(d["disasters"]["kinds"][k]["price"]) < 1.0:
			out.append("frontier: a disaster raises prices")
	for t in towns:
		if not d["disasters"]["weights"].has(t):
			out.append("frontier: no disaster weights for %s" % str(t))
	for id in d["disasters"]["defences"]:
		for m in d["disasters"]["defences"][id]["materials"]:
			if not GameMaterials.has(str(m)):
				out.append("frontier: defence %s needs unknown material %s" % [id, m])
	for l in d["roads"]["links"]:
		if str(l["a"]) not in towns or str(l["b"]) not in towns:
			out.append("frontier: a road joins two of the towns")
		for m in l["materials"]:
			if not GameMaterials.has(str(m)):
				out.append("frontier: a road needs unknown material %s" % str(m))
	for id in d["chart"]["notes"]:
		if GameWorld.place(str(id)).is_empty():
			out.append("frontier: a chart note for unknown place %s" % str(id))
	if float(d["chart"]["travel_mult"]) <= 0.0 or float(d["chart"]["travel_mult"]) > 1.0:
		out.append("frontier: the chart's travel saving must be in (0, 1]")
	return out
