## The life of the towns on a calendar, and how their people take the heir's deeds (roadmap item 22; data/world/town_life.json). The calendar is the open
## world's day (GameDay.day_number). Each town has a MARKET DAY every `market_every` days: between its hours (and not in the weathers that close it) market stalls
## stand in the square, each a trader dealing as the wandering merchant does (GameWildsTrade), a tenth cheaper; and a FESTIVAL once in a `festival_cycle` of
## days: bunting hangs and a feast fire burns in the square, and the heir who uses it feasts (healed, a little XP, the first time a gift), once for each festival
## day. The people of the towns react to the family's DEEDS, read from the dynasty's own state by data rules (bosses slain, quests done, level, generation, gold,
## a house built, creatures kept, story flags): they speak of one when the heir talks to them (GameTalk.talk) or calls out first (GameTalk.greeting), and on a
## festival or market day may speak of that instead. Where the stalls and the fire stand is a hash of the seed and the town (never the dynasty's dice); what is
## said is a hash of the seed, the person, the day and the heir's tile. Only the festival flags are saved (story flags, already saved). Logic only: the screens
## ask, the rules of a life never do, so the autopilot and the golden digests do not move. The towns of the far world keep the same calendar while the heir
## is by them, with festivals of their own (GameFarLife).
class_name GameTownLife
extends RefCounted

const PATH := "res://data/world/town_life.json"
const RULE_KEYS := ["bosses", "quests", "level", "generation", "gold", "built", "creatures", "flag", "flag_prefix"]

static var _cache: Dictionary = {}
static var _layouts: Dictionary = {}   # _key -> {fire, stalls}: time-free, so worked out once
static var _stall_cache: Dictionary = {}   # _key -> the town's stalls as landmarks


## The key of a town's stalls and fire worked out: the seed's, and the town plans' in use (GameTownPlan lays a new game's towns out by
## its seed; an old save keeps the authored ones), so a town laid out again is worked out again.
static func _key(d: GameDynasty, place: String) -> String:
	return "%d|%d|%d|%d|%d|%s" % [d.seed_value, GameTownPlan.seed_now(), GameTownPlan.gen_now(), GameWorldGen.world_seed(), GameWorldGen.world_gen(), place] + ("|%d|%d" % [d.world_gen, GameTown.own_mark(place)] if GameSettle.is_own(place) else "|%d|%d" % [d.far_gen, GameTown.buildings(place).size()] if GameFarTravel.is_far_town(place) else "")   # (and where the town is: GameWorldGen.use_world)


static func data() -> Dictionary:
	if _cache.is_empty():
		_cache = GameData.load_json(PATH)
	return _cache


static func setting(key: String) -> Variant:
	return data()["settings"][key]


static func text(key: String, vals: Dictionary = {}) -> String:
	return str(data()["text"][key]).format(vals)


static func _h(parts: Array) -> int:
	return absi(hash(parts))


# ---------------------------------------------------------------- the calendar

static func towns() -> Array:
	var out: Array = data()["towns"].keys()
	out.sort()
	return out


## The town's festival ({id, name, day, gift}), or {}.
static func festival_def(place: String) -> Dictionary:
	return GameFarLife.festival(place) if GameFarTravel.is_far_town(place) else data()["towns"].get(place, {}).get("festival", {})


## The towns whose market days come round for a dynasty: the four of the home map, the towns of the far world the heir is by, and the settlements
## the house has granted one (GameWorks).
static func markets(d: GameDynasty) -> Array:
	return towns() + GameTown.far_ids() + GameWorks.market_places(d).filter(func(id): return not GameFarTravel.is_far_town(str(id)))


## The words of a festival: {say, call}.
static func festival_words(id: String) -> Dictionary:
	return data()["festival_lines"][id] if data()["festival_lines"].has(id) else GameFarLife.festival_lines(id)


static func town_name(place: String) -> String:
	return GameTalk.town_name(place)


## Where a town stands: a home town's anchor, the middle of one of the far world the heir is by ({} for neither).
static func _at(place: String) -> Dictionary:
	if not GameFarTravel.is_far_town(place):
		return GameWorldGen.anchor(place)
	var m := GameTown.middle(place)
	return {} if GameWorldGen.is_nowhere(m) else {"x": m.x, "z": m.y}


## Whether today is the town's market day.
static func market_today(d: GameDynasty, place: String) -> bool:
	if not _keeps_market(d, place):
		return false
	return posmod(GameDay.day_number(d) - 1, int(setting("market_every"))) == _market_day(place)


## Whether a town holds a market at all: none does while another holds it against the house (GameWatch).
static func _keeps_market(d: GameDynasty, place: String) -> bool:
	if GameFarTravel.is_far_town(place):
		return GameFarPlaces.raised(place) and not GameWorks.closed_town(d, place)
	return (data()["towns"].has(place) and not GameWorks.closed_town(d, place)) or (GameSettle.is_own(place) and place in GameWorks.market_places(d))


static func _market_day(place: String) -> int:
	return int(data()["towns"][place]["market_day"]) if data()["towns"].has(place) else absi(hash("market_day" + place)) % int(setting("market_every"))


## Whether the market is open now: its day, between its hours, not at night and not in a weather that closes it.
static func market_open(d: GameDynasty, place: String) -> bool:
	var h := GameDay.hour(d)
	return market_today(d, place) and h >= float(setting("open")) and h < float(setting("close")) and not GameDay.is_night(d) and GameDay.weather_id(d) not in setting("closed_weather")


## The festival kept in the town today, from its hour on: its definition, or {}.
static func festival_on(d: GameDynasty, place: String) -> Dictionary:
	var f := festival_def(place)
	if f.is_empty() or GameDay.hour(d) < float(setting("from")) or (GameFarTravel.is_far_town(place) and GameWorks.closed_town(d, place)):
		return {}
	return f if posmod(GameDay.day_number(d) - 1, int(setting("festival_cycle"))) + 1 == int(f["day"]) else {}


## The day number of the next market of a town on or after today.
static func next_market_day(d: GameDynasty, place: String) -> int:
	var every := int(setting("market_every"))
	var day := GameDay.day_number(d)
	return day + posmod(_market_day(place) - (day - 1), every)


# ---------------------------------------------------------------- where things stand

static func _tile_ok(d: GameDynasty, x: int, z: int) -> bool:
	if not GameWorldGen.in_world(x, z) or GameWalls.blocks(x, z) or not GameTown.at(x, z).is_empty():
		return false
	var t := GameWorldGen.tile(d, x, z)
	return not t["water"] and (t["node"] as Dictionary).is_empty()


## The middle of a town's square ({} for no town here): a settlement of the family's has its green.
static func _square(d: GameDynasty, place: String) -> Dictionary:
	if not GameSettle.is_own(place):
		return _at(place)
	var h := GameKingdom.holding(d, place)
	return {"x": h["site"]["green"][0], "z": h["site"]["green"][1]} if h.has("site") else {}


## The open ground of a town's square, from `rmin` to `rmax` tiles from its middle: off every building, `door_clear` tiles from a door and off what is kept
## open there, in an order a hash of the seed and the town gives.
static func clear_ground(d: GameDynasty, place: String, rmin: int, rmax: int) -> Array:
	var cands: Array = []
	var a := _square(d, place)
	if a.is_empty():
		return cands
	var no := {}   # what a settlement of the family's keeps clear: its lots, doors and lanes, its well, the ground by its gates
	if GameSettle.is_own(place):
		no = GameWorks.kept_clear(d, GameKingdom.holding(d, place))
	var ax := int(a["x"])
	var az := int(a["z"])
	var doors: Array = GameTown.buildings(place).map(func(b): return b["door"])
	var mast := GameTownPlan.kept_open(place) if not GameFarTravel.is_far_town(place) else GameTownPlan.far_mast_tiles(d.seed_value, place).map(func(t: Vector2i) -> Vector2i: return t + Vector2i(ax, az))   # (a planned town's mooring mast and the tile where the heir is set down)
	if GameFarTravel.is_far_town(place):   # (nor in the ground behind the mast, which is three tiles tall and would hide it)
		var pole := GameFarTravel.mast(place)
		mast = mast + [pole + Vector2i(0, -1), pole + Vector2i(0, -2), pole + Vector2i(0, -3)]
	for dz in range(-rmax, rmax + 1):
		for dx in range(-rmax, rmax + 1):
			if maxi(absi(dx), absi(dz)) < rmin:
				continue
			var t := Vector2i(ax + dx, az + dz)
			var near_door := false
			for dr in doors:
				if maxi(absi(t.x - dr.x), absi(t.y - dr.y)) <= int(setting("door_clear")):
					near_door = true
					break
			if not near_door and not (t in mast) and not no.has(t) and _tile_ok(d, t.x, t.y):
				cands.append(t)
	var keyed: Array = cands.map(func(t: Vector2i) -> Array: return [_h([d.seed_value, "town_life", place, t.x, t.y]), t])   # (each hashed once, not at every comparison)
	keyed.sort_custom(func(p, q): return p[0] < q[0])
	return keyed.map(func(p: Array) -> Vector2i: return p[1])


## Where a town keeps its feast fire and its market stalls: {fire: Vector2i, stalls: [Vector2i]}, ordinary ground in the ring `ring_min` to `ring_max` tiles
## from the anchor, off every building, `door_clear` tiles from a door and off what a planned town keeps open (its mooring mast), at least
## `spacing` apart, in an order a hash of the seed and the town gives.
static func layout(d: GameDynasty, place: String) -> Dictionary:
	var key := _key(d, place)
	if _layouts.has(key):
		return _layouts[key]
	var out := {"fire": GameWorldGen.NOWHERE, "stalls": []}
	var cands := clear_ground(d, place, int(setting("ring_min")), int(setting("ring_max")))
	if not cands.is_empty():
		var mid := _square(d, place)
		var ax := int(mid["x"])
		var az := int(mid["z"])
		var picked: Array = []
		for t in cands:
			if picked.size() > int(setting("stalls")):
				break
			var apart := true
			for p in picked:
				if maxi(absi(t.x - p.x), absi(t.y - p.y)) < int(setting("spacing")):
					apart = false
			if apart:
				picked.append(t)
		if GameFarTravel.is_far_town(place):   # (the fire nearest the middle of the square)
			picked.sort_custom(func(p, q): return maxi(absi(p.x - ax), absi(p.y - az)) < maxi(absi(q.x - ax), absi(q.y - az)) or (maxi(absi(p.x - ax), absi(p.y - az)) == maxi(absi(q.x - ax), absi(q.y - az)) and (p.y < q.y or (p.y == q.y and p.x < q.x))))
		if not picked.is_empty():
			out["fire"] = picked[0]
			out["stalls"] = picked.slice(1)
	if _layouts.size() > 40:
		_layouts.clear()
	_layouts[key] = out
	return out


# ---------------------------------------------------------------- the market stalls

## The open market stalls of the world: [{id, kind, name, place, area, biome, x, z}], shaped as GameWildsTrade asks of a landmark.
static func stalls(d: GameDynasty) -> Array:
	var out: Array = []
	for place in markets(d):
		if market_open(d, str(place)):
			out.append_array(_town_stalls(d, str(place)))
	return out


static func _town_stalls(d: GameDynasty, place: String) -> Array:
	var most := int(setting("stalls"))
	if GameFarTravel.is_far_town(place) and place not in GameWorks.market_places(d):   # (its own small market, until the family grants it a greater)
		most = int(GameFarLife.setting("stalls"))
	var key := "%s|%d" % [_key(d, place), most]
	if _stall_cache.has(key):
		return _stall_cache[key]
	var out: Array = []
	var i := 0
	for t in layout(d, place)["stalls"].slice(0, most):
		var tile := GameWorldGen.tile(d, t.x, t.y)
		out.append({"id": "market:%s:%d" % [place, i], "kind": str(setting("stall_kind")), "name": text("stall_name"), "place": place,
			"area": GameWilds.area_of(t.x, t.y, str(tile["biome"])), "biome": str(tile["biome"]), "x": t.x, "z": t.y})
		i += 1
	if _stall_cache.size() > 40:
		_stall_cache.clear()
	_stall_cache[key] = out
	return out


static func stalls_in(d: GameDynasty, rect: Rect2i) -> Array:
	return stalls(d).filter(func(s): return rect.has_point(Vector2i(int(s["x"]), int(s["z"]))))


## The open stall within reach of a tile (the nearest), or {}.
static func stall_near(d: GameDynasty, x: int, z: int) -> Dictionary:
	var best := {}
	var best_d := float(setting("stall_reach")) + 0.001
	for s in stalls(d):
		var dist := Vector2(float(int(s["x"]) - x), float(int(s["z"]) - z)).length()
		if dist < best_d:
			best_d = dist
			best = s
	return best


## Use at a stall: the trader's panel opens (the merchant's). {ok, text, open: "merchant", site, landmark}.
static func stall_use(stall: Dictionary) -> Dictionary:
	return {"ok": true, "text": text("stall_open"), "open": "merchant", "site": str(stall["id"]), "landmark": stall}


## What a market stall's trader asks, given the usual price: a tenth less on market day (any other trader's price is not touched).
static func market_price(lm: Dictionary, price: int) -> int:
	if not str(lm.get("id", "")).begins_with("market:"):
		return price
	return maxi(1, int(round(float(price) * float(setting("discount")))))


# ---------------------------------------------------------------- the feast fires

## The festival fires of the world today: [{id, place, festival, name, x, z}], one in each town that keeps a festival now.
static func fires(d: GameDynasty) -> Array:
	var out: Array = []
	for place in towns() + GameTown.far_ids():
		var f := festival_on(d, str(place))
		if f.is_empty():
			continue
		var t: Vector2i = layout(d, str(place))["fire"]
		if not GameWorldGen.is_nowhere(t):
			out.append({"id": "fire:%s" % place, "place": str(place), "festival": str(f["id"]), "name": str(f["name"]), "x": t.x, "z": t.y, "lit": GameDay.hour(d) >= float(setting("fire_lit_from")) or GameDay.is_night(d)})
	return out


static func fires_in(d: GameDynasty, rect: Rect2i) -> Array:
	return fires(d).filter(func(f): return rect.has_point(Vector2i(int(f["x"]), int(f["z"]))))


## The festival towns' bunting is hung over the square: the festival towns' anchors, for the screen to dress: [{place, x, z, name}].
static func squares_in_bunting(d: GameDynasty) -> Array:
	var out: Array = []
	for id in GameWorks.market_places(d):   # (a settlement hangs it out for its market days)
		var h := GameKingdom.holding(d, str(id))
		if h.has("site") and market_open(d, str(id)):
			out.append({"place": id, "x": int(h["site"]["green"][0]), "z": int(h["site"]["green"][1]), "name": h["name"], "half": 3, "off": 2})
	for f in fires(d):
		var a := _at(str(f["place"]))
		out.append({"place": str(f["place"]), "x": int(a["x"]), "z": int(a["z"]), "name": str(f["name"])})
	return out


static func fire_near(d: GameDynasty, x: int, z: int) -> Dictionary:
	var best := {}
	var best_d := float(setting("fire_reach")) + 0.001
	for f in fires(d):
		var dist := Vector2(float(int(f["x"]) - x), float(int(f["z"]) - z)).length()
		if dist < best_d:
			best_d = dist
			best = f
	return best


static func _festival_flag(id: String, day: int) -> String:
	return str(setting("flag_festival")).format({"id": id, "day": day})


## Whether the heir has feasted at the festival today.
static func feasted(d: GameDynasty, fire: Dictionary) -> bool:
	return d.flags.has(_festival_flag(str(fire["festival"]), GameDay.day_number(d)))


## Use at a feast fire: the heir pays the fare (nothing with the deeds for it), is healed, gains a little XP, and the first time takes the festival's gift;
## once for each festival day. {ok, text}.
static func feast(d: GameDynasty, fire: Dictionary) -> Dictionary:
	var place := str(fire["place"])
	var f := festival_on(d, place)
	var vals := {"heir": d.heir.name, "town": town_name(place), "festival": str(fire.get("name", ""))}
	if f.is_empty() or str(f["id"]) != str(fire["festival"]):
		return {"ok": false, "text": text("feast_none", vals)}
	if feasted(d, fire):
		return {"ok": false, "text": text("feast_had", vals)}
	var free := renown(d) >= int(setting("honour_deeds"))
	var gold := 0 if free else maxi(1, int(round(float(setting("feast_gold")) * GameData.enemy_scale(d.gen))))
	if d.heir.gold < gold:
		return {"ok": false, "text": text("feast_poor", vals.merged({"gold": GameText.num(gold)}))}
	d.heir.gold -= gold
	d.heir.full_heal()
	var xp := maxi(1, int(round(float(setting("feast_xp")) * GameData.xp_level_scale(d.heir.level))))
	var up := d.heir.gain_xp(xp)
	var fare := text("feast_fare_free") if free else text("feast_fare_paid", {"gold": GameText.num(gold)})
	var line := text("feast", vals.merged({"fare": fare, "xp": GameText.num(xp)}))
	if up > 0:
		line += " " + GameMessages.text("life", "level_up_named", {"name": d.heir.name, "level": GameText.num(d.heir.level)})
	var gift_flag := str(setting("flag_gift")).format({"id": str(f["id"])})
	if not d.flags.has(gift_flag) and str(f.get("gift", "")) != "":
		line += " " + text("feast_gift", vals.merged({"gift": GameQuests._reward_item(d, str(f["gift"]))}))
	d._say(line)
	d.set_flag(_festival_flag(str(f["id"]), GameDay.day_number(d)))
	d.set_flag(gift_flag)
	return {"ok": true, "text": line}


# ---------------------------------------------------------------- deeds

static func _holds(d: GameDynasty, rule: Dictionary) -> bool:
	for k in rule:
		var v: Variant = rule[k]
		match str(k):
			"bosses":
				if d.slain_bosses.size() < int(v):
					return false
			"quests":
				if d.quests.total_done() < int(v):
					return false
			"level":
				if d.heir.level < int(v):
					return false
			"generation":
				if d.gen < int(v):
					return false
			"gold":
				if d.heir.gold < int(v):
					return false
			"built":
				if bool(v) == d.built.is_empty():
					return false
			"creatures":
				if d.roster.size() < int(v):
					return false
			"flag":
				if not d.flags.has(str(v)):
					return false
			"flag_prefix":
				if not d.flags.keys().any(func(f): return str(f).begins_with(str(v))):
					return false
			_:
				return false
	return true


## The deeds the family has to its name, in the data's order: [id].
static func deeds(d: GameDynasty) -> Array:
	var out: Array = []
	for dd in data()["deeds"]:
		if _holds(d, dd["rule"]):
			out.append(str(dd["id"]))
	return out


## How many deeds the family has to its name.
static func renown(d: GameDynasty) -> int:
	return deeds(d).size()


static func deed_def(id: String) -> Dictionary:
	for dd in data()["deeds"]:
		if str(dd["id"]) == id:
			return dd
	return {}


## Whether the people of a place speak of its calendar and of the family's deeds: a town's, and a settlement's that holds a market.
static func _speaks(d: GameDynasty, place: String) -> bool:
	return data()["towns"].has(place) or _keeps_market(d, place) or GameFarTravel.is_far_town(place)


## The deeds of the family's the people of a place speak of: in a far town the house does not hold, the few that are heard of there.
static func _told(d: GameDynasty, place: String) -> Array:
	return GameFarFolk.heard_of(deeds(d)) if GameFarTravel.is_far_town(place) and GameKingdom.holding(d, place).is_empty() else deeds(d)


static func _called(d: GameDynasty, place: String) -> String:
	return str(GameKingdom.holding(d, place).get("name", GameTalk.town_name(place))) if GameSettle.is_own(place) or GameFarTravel.is_far_town(place) else town_name(place)


static func _vals(d: GameDynasty, place: String, festival: String = "") -> Dictionary:
	return {"heir": d.heir.name, "house": d.dynasty_name, "town": _called(d, place), "festival": festival}


static func _pick(lines: Array, h: int, vals: Dictionary) -> String:
	return "" if lines.is_empty() else str(lines[h % lines.size()]).format(vals)


## What a person of a town adds to what they say when the heir talks to them, a hash `h` choosing: the festival if one is kept in their town now, else a deed of the
## family's (`deed_say_percent` of the time), else a word on the market (`market_say_percent`). "" for no one in a town, a sleeper or a monster, and when nothing fits.
static func say(d: GameDynasty, who: Dictionary, h: int) -> String:
	var place := str(who.get("place", ""))
	if not _speaks(d, place) or str(who.get("creature", "")) != "" or bool(who.get("asleep", false)):
		return ""
	var f := festival_on(d, place)
	if not f.is_empty():
		return _pick(festival_words(str(f["id"]))["say"], h / 7, _vals(d, place, str(f["name"])))
	var list := _told(d, place)
	if not list.is_empty() and h % 100 < int(setting("deed_say_percent")):
		var dd := deed_def(str(list[(h / 100) % list.size()]))
		return _pick(dd["say"], h / 10007, _vals(d, place))
	if market_open(d, place) and (h / 100) % 100 < int(setting("market_say_percent")):
		return _pick(data()["market_lines"]["say"], h / 7, _vals(d, place))
	return GameFarLife.soon(d, place, h / 1009, _vals(d, place)) if GameFarTravel.is_far_town(place) else ""


## What a person of a town calls out to the heir before they are spoken to (GameTalk.greeting): the festival, else a deed (`deed_call_percent`), else the market. "" for none.
static func call_line(d: GameDynasty, who: Dictionary, day: int) -> String:
	var place := str(who.get("place", ""))
	if not _speaks(d, place) or str(who.get("creature", "")) != "" or bool(who.get("asleep", false)):
		return ""
	var h := _h([d.seed_value, "town call", str(who.get("id", "")), day])
	var f := festival_on(d, place)
	if not f.is_empty():
		return _pick(festival_words(str(f["id"]))["call"], h, _vals(d, place, str(f["name"])))
	var list := _told(d, place)
	if not list.is_empty() and h % 100 < int(setting("deed_call_percent")):
		return _pick(deed_def(str(list[(h / 100) % list.size()]))["call"], h / 10007, _vals(d, place))
	if market_open(d, place):
		return _pick(data()["market_lines"]["call"], h / 7, _vals(d, place))
	return ""


# ---------------------------------------------------------------- the status and the hints

## The town the tile is within `note_reach` of (the nearest), or "".
static func town_near(x: int, z: int) -> String:
	var best := ""
	var best_d := float(setting("note_reach"))
	for place in towns() + GameTown.far_ids():
		var a := _at(str(place))
		if a.is_empty():
			continue
		var dist := Vector2(float(x) - float(a["x"]), float(z) - float(a["z"])).length()
		if dist <= best_d:
			best_d = dist
			best = str(place)
	return best


## The line on the calendar when the heir is near a town: its festival, or its market day. "" otherwise.
static func note(d: GameDynasty, heir: Vector2i) -> String:
	var place := town_near(heir.x, heir.y)
	for id in GameWorks.market_places(d):
		var h := GameKingdom.holding(d, str(id))
		if Vector2(heir - Vector2i(int(h["x"]), int(h["z"]))).length() <= float(setting("note_reach")):
			place = str(id)
	if place == "":
		return ""
	var f := festival_on(d, place)
	if not f.is_empty():
		return GameText.cap_first(text("note_festival", {"festival": str(f["name"]), "town": town_name(place)}))
	if market_today(d, place):
		return text("note_market", {"town": _called(d, place), "open": "%d:00" % int(setting("open")), "close": "%d:00" % int(setting("close"))})
	return GameFestival.note(d, place) if place in towns() or GameFarTravel.is_far_town(place) else ""   # (a festival in the next days)


## The hint the place line adds beside an open stall or a feast fire.
static func hint(d: GameDynasty, x: int, z: int) -> String:
	if not stall_near(d, x, z).is_empty():
		return text("near_stall")
	var f := fire_near(d, x, z)
	if not f.is_empty():
		return text("near_fire_done" if feasted(d, f) else "near_fire", {"festival": str(f["name"]), "heir": d.heir.name})
	return ""


# ---------------------------------------------------------------- the data's own check

static func _words(s: String) -> Array:
	var out: Array = []
	var from := s.find("{")
	while from >= 0:
		var to := s.find("}", from)
		if to < 0:
			break
		out.append(s.substr(from + 1, to - from - 1))
		from = s.find("{", to)
	return out


static func _check_lines(bad: Array, where: String, lines: Variant, min_n: int) -> void:
	if typeof(lines) != TYPE_ARRAY or (lines as Array).size() < min_n:
		bad.append("town_life.json: %s needs at least %d lines" % [where, min_n])
		return
	for l in lines:
		if typeof(l) != TYPE_STRING or str(l).strip_edges() == "":
			bad.append("town_life.json: %s has a line that is not text" % where)
			continue
		for w in _words(str(l)):
			if str(w) not in ["heir", "house", "town", "festival"]:
				bad.append("town_life.json: %s uses the unknown word {%s}" % [where, w])


static func validate() -> Array:
	var bad: Array = []
	var dat := data()
	for k in ["settings", "towns", "deeds", "festival_lines", "market_lines", "text"]:
		if not dat.has(k):
			bad.append("town_life.json: %s is missing" % k)
	if not bad.is_empty():
		return bad
	for id in GameFarFolk.data().get("deeds", []):   # (those heard of in the far world)
		if deed_def(str(id)).is_empty():
			bad.append("far_folk.json: the deed '%s' is none of town_life.json" % id)
	var s: Dictionary = dat["settings"]
	for k in ["market_every", "open", "close", "closed_weather", "stalls", "stall_reach", "stall_kind", "discount", "festival_cycle", "from", "fire_lit_from", "fire_reach", "feast_gold", "feast_xp",
			"honour_deeds", "deed_say_percent", "deed_call_percent", "market_say_percent", "note_reach", "ring_min", "ring_max", "spacing", "door_clear", "flag_festival", "flag_gift"]:
		if not s.has(k):
			bad.append("town_life.json: settings.%s is missing" % k)
	if not bad.is_empty():
		return bad
	if int(s["market_every"]) < 2 or int(s["festival_cycle"]) < 4:
		bad.append("town_life.json: a market is at most every other day and a festival cycle at least 4 days")
	if float(s["open"]) < 0.0 or float(s["close"]) <= float(s["open"]) or float(s["close"]) > 24.0 or float(s["from"]) < 0.0 or float(s["from"]) >= 24.0:
		bad.append("town_life.json: the market hours and the festival hour are inside a day")
	if float(s["discount"]) <= 0.0 or float(s["discount"]) > 1.0:
		bad.append("town_life.json: the market discount is above 0 and at most 1")
	if int(s["stalls"]) < 1 or int(s["ring_min"]) < 1 or int(s["ring_max"]) <= int(s["ring_min"]) or int(s["spacing"]) < 1:
		bad.append("town_life.json: at least one stall, a ring that is a ring and a spacing of 1 or more")
	for k in ["deed_say_percent", "deed_call_percent", "market_say_percent"]:
		if int(s[k]) < 0 or int(s[k]) > 100:
			bad.append("town_life.json: %s is a percentage" % k)
	if not (str(s["flag_festival"]).contains("{id}") and str(s["flag_festival"]).contains("{day}") and str(s["flag_gift"]).contains("{id}")):
		bad.append("town_life.json: the festival flags need {id} and {day}")
	if not GameWildsSites._def(str(s["stall_kind"])).has("merchant"):
		bad.append("town_life.json: the stall kind '%s' is not a trader" % s["stall_kind"])
	var days := {}
	var markets := {}
	var ids := {}
	for place in GameTown.towns():
		if not dat["towns"].has(place):
			bad.append("town_life.json: the town '%s' has no calendar" % place)
	for place in dat["towns"]:
		var t: Dictionary = dat["towns"][place]
		if GameWorldGen.anchor(str(place)).is_empty():
			bad.append("town_life.json: '%s' is no place" % place)
			continue
		var md := int(t.get("market_day", -1))
		if md < 0 or md >= int(s["market_every"]):
			bad.append("town_life.json: the market day of '%s' is not inside a market week" % place)
		if markets.has(md):
			bad.append("town_life.json: '%s' and '%s' hold their market on the same day" % [markets[md], place])
		markets[md] = place
		var f: Dictionary = t.get("festival", {})
		for k in ["id", "name", "day", "gift"]:
			if not f.has(k):
				bad.append("town_life.json: the festival of '%s' has no %s" % [place, k])
		if not f.has("id") or not f.has("day"):
			continue
		if int(f["day"]) < 1 or int(f["day"]) > int(s["festival_cycle"]):
			bad.append("town_life.json: the festival of '%s' is not on a day of the cycle" % place)
		if days.has(int(f["day"])):
			bad.append("town_life.json: the festivals of '%s' and '%s' fall on the same day" % [days[int(f["day"])], place])
		days[int(f["day"])] = place
		if ids.has(str(f["id"])):
			bad.append("town_life.json: the festival id '%s' repeats" % f["id"])
		ids[str(f["id"])] = true
		if str(f.get("gift", "")) != "" and GameItems.item_def(str(f["gift"])).is_empty():
			bad.append("town_life.json: the gift of '%s' is no item" % f["id"])
		if not dat["festival_lines"].has(str(f["id"])):
			bad.append("town_life.json: the festival '%s' has no lines" % f["id"])
		else:
			_check_lines(bad, "festival %s say" % f["id"], dat["festival_lines"][str(f["id"])].get("say"), 2)
			_check_lines(bad, "festival %s call" % f["id"], dat["festival_lines"][str(f["id"])].get("call"), 1)
	for fid in dat["festival_lines"]:
		if not ids.has(str(fid)):
			bad.append("town_life.json: festival lines for '%s', a festival no town keeps" % fid)
	_check_lines(bad, "market say", dat["market_lines"].get("say"), 2)
	_check_lines(bad, "market call", dat["market_lines"].get("call"), 1)
	var seen := {}
	for dd in dat["deeds"]:
		var id := str(dd.get("id", ""))
		if id == "" or seen.has(id):
			bad.append("town_life.json: a deed has no id or repeats '%s'" % id)
		seen[id] = true
		if typeof(dd.get("rule")) != TYPE_DICTIONARY or (dd["rule"] as Dictionary).is_empty():
			bad.append("town_life.json: the deed '%s' has no rule" % id)
		else:
			for k in dd["rule"]:
				if str(k) not in RULE_KEYS:
					bad.append("town_life.json: the deed '%s' has the unknown rule '%s'" % [id, k])
		_check_lines(bad, "deed %s say" % id, dd.get("say"), 2)
		_check_lines(bad, "deed %s call" % id, dd.get("call"), 1)
	for k in ["stall_name", "trader", "stall_open", "near_stall", "near_fire", "near_fire_done", "feast", "feast_fare_paid", "feast_fare_free", "feast_gift", "feast_none", "feast_poor", "feast_had", "note_market", "note_festival"]:
		if not dat["text"].has(k):
			bad.append("town_life.json: text '%s' is missing" % k)
	return bad
