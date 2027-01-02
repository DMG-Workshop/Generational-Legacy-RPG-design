## What there is to do at a town's festival (data/world/festival.json; core, no UI). GameTownLife and GameFarLife say which festival a town keeps and when,
## and light its fire; here are the stands round the fire and what comes of a turn at each:
##   - a BOUT (wrestling, the stone lift, archery, the foot race, the dance): three rounds, each with a tell and three moves on three of the heir's stats;
##   - the LONG TABLE: a food out of the pack before three judges;  - the STORYTELLER: one of the family's own tales to three listeners;
##   - the FESTIVAL STALL: things sold only that day;  - the FAMILY, who come round with the heir once.
## Each once for an heir at a festival. Rounds won make a place (`done`): gold, XP, a garland, a deed the town remembers (GameTownMemory), regard where the house
## courts the town (GameKingdom), a blessing for two wins in a day, and a line in the family's own list of festivals won (`annals`).
## `soon` and `news` tell of the next festival near the heir, and a town that thinks well of the family asks them by name.
## Saved as `GameDynasty.festival`, only once there is something: {at {town: {f, d, g, done, run, got, kin, blessed}}, wins {g, n}, annals [..], told day,
## guest {p, d}}. The dice are keyed hashes of the seed, the town, the day, the heir and the round, never the dynasty's; the round's number is drawn whatever the
## move is, so loading a save changes nothing but the choice.
## Run: godot --headless --path . -s res://tests/test_game_festival.gd
class_name GameFestival
extends RefCounted

const PATH := "res://data/world/festival.json"
const KINDS := ["bout", "cook", "tale", "stall"]
const STATS := ["str", "agi", "vit", "mag"]
const STALL := "stall"
const FAMILY := "family"
const WORDS := ["heir", "house", "town", "festival", "act", "about", "rival", "n", "of", "say", "gold", "xp", "item", "who", "foe", "gen", "age", "deed", "when", "place", "year", "distance", "label", "stat"]

static var _cache: Dictionary = {}
static var _spots: Dictionary = {}   # GameTownLife._key -> where a town's stands and dressing are


static func data() -> Dictionary:
	if _cache.is_empty():
		_cache = GameData.load_json(PATH)
	return _cache


static func _s(key: String) -> float:
	return float(data()["settings"][key])


static func text(key: String, vals: Dictionary = {}) -> String:
	return GameText.cap_first(GameText.fill(str(data()["text"][key]), vals))


static func _h(parts: Array) -> int:
	return absi(hash(parts))


static func _pick(list: Array, h: int) -> String:
	return str(list[h % list.size()])


# ---------------------------------------------------------------- the festival and its acts

static func act_def(id: String) -> Dictionary:
	return data()["acts"].get(id, {})


## What a festival has, in order, its stall last.
static func acts_of(festival: String) -> Array:
	return (data()["festivals"].get(festival, {}).get("acts", []) as Array) + [STALL]


## The land a town lies in: its flags' and awnings' colours, what its judges like, its own wares.
static func land_of(d: GameDynasty, place: String) -> Dictionary:
	var biome := "plains"
	if GameFarTravel.is_far_town(place):
		biome = str(GameFarLife.place(place).get("biome", "plains"))
	else:
		var a := GameWorldGen.anchor(place)
		if not a.is_empty():
			biome = GameWorldGen.biome_at(d.seed_value, int(a["x"]), int(a["z"]))
	return data()["lands"].get(biome, data()["lands"]["plains"])


static func _vals(d: GameDynasty, place: String, f: Dictionary) -> Dictionary:
	return {"heir": d.heir.name, "house": d.dynasty_name, "town": GameTownLife._called(d, place), "festival": str(f.get("name", ""))}


## The festival's name by its id, whoever keeps it.
static func festival_name(id: String) -> String:
	for place in GameTownLife.towns():
		var f := GameTownLife.festival_def(str(place))
		if str(f.get("id", "")) == id:
			return str(f["name"])
	return str(GameFarLife.festival_lines(id).get("name", id))


## The people of the house who can come along: the spouse and the children at home.
static func family(d: GameDynasty) -> Array:
	var out: Array = []
	if d.heir == null:
		return out
	if d.heir.spouse != null:
		out.append(d.heir.spouse)
	out.append_array(GameFamilyDrama.at_home(d))
	return out.slice(0, int(_s("family_most")))


static func _grown(d: GameDynasty, who: GameHeir) -> bool:
	return who == d.heir.spouse or GameFamilyHome.stage_of(d, who) == "grown"


# ---------------------------------------------------------------- the state

## What the heir has done at the festival kept in a town today ({} for nothing yet). `make`: a row of the state's own to write in.
static func _rec(d: GameDynasty, place: String, f: Dictionary, make: bool = false) -> Dictionary:
	var day := GameDay.day_number(d)
	var at: Dictionary = d.festival.get("at", {})
	var r: Dictionary = at.get(place, {})
	if not r.is_empty() and int(r["d"]) == day and int(r["g"]) == d.gen and str(r["f"]) == str(f["id"]):
		return r
	if not make:
		return {}
	for p in at.keys():   # (yesterday's are of no more use)
		if int(at[p]["d"]) != day or int(at[p]["g"]) != d.gen or at.size() >= int(_s("places")):
			at.erase(p)
	r = {"f": str(f["id"]), "d": day, "g": d.gen, "done": {}, "run": {}, "got": {}}
	at[place] = r
	d.festival["at"] = at
	return r


## The place the heir took in something today: 1 to 3, 0 for no prize, -1 when they have not had their turn.
static func placed(d: GameDynasty, place: String, act: String) -> int:
	var f := GameTownLife.festival_on(d, place)
	return -1 if f.is_empty() else int(_rec(d, place, f).get("done", {}).get(act, -1))


## Whether the heir has taken part at all today: a turn at a stand, or a share of the feast.
static func attended(d: GameDynasty, place: String) -> bool:
	var f := GameTownLife.festival_on(d, place)
	if f.is_empty():
		return false
	var r := _rec(d, place, f)
	return not r.get("done", {}).is_empty() or r.has("kin") or d.flags.has(GameTownLife._festival_flag(str(f["id"]), GameDay.day_number(d)))


## How many festival prizes this heir has won first (a title counts them).
static func wins(d: GameDynasty) -> int:
	var w: Dictionary = d.festival.get("wins", {})
	return int(w["n"]) if not w.is_empty() and int(w["g"]) == d.gen else 0


static func _guest(d: GameDynasty, place: String) -> bool:
	var g: Dictionary = d.festival.get("guest", {})
	return not g.is_empty() and str(g["p"]) == place and int(g["d"]) == GameDay.day_number(d)


# ---------------------------------------------------------------- the chances

## How well a stat becomes the heir, -1 to 1: 0 is the middle of their own four.
static func lean(h: GameHeir, stat: String) -> float:
	var sum := 0.0
	for s in STATS:
		sum += h.stat(s)
	return clampf(h.stat(stat) / maxf(0.01, sum / float(STATS.size())) - 1.0, -1.0, 1.0)


## What every turn at a stand has to it: the calling, the family's cheers and a place kept for a guest.
static func _luck(d: GameDynasty, place: String, f: Dictionary, act: String) -> float:
	var a := act_def(act)
	var p := _s("calling") if d.heir.class_id in a.get("classes", []) else 0.0
	if _rec(d, place, f).has("kin"):
		p += _s("cheer")
	if _guest(d, place):
		p += _s("guest")
	return p


static func _in(p: float) -> float:
	return clampf(p, _s("least"), _s("most"))


## The chance a move wins the round now asked.
static func chance(d: GameDynasty, place: String, f: Dictionary, act: String, round_n: int, move: String) -> float:
	var a := act_def(act)
	var p := _s("base") + _luck(d, place, f, act)
	for m in a["moves"]:
		if str(m["id"]) == move:
			p += _s("lean") * lean(d.heir, str(m["stat"]))
	if str(tell(d, place, act, round_n)["fits"]) == move:
		p += _s("fit")
	if a.has("gear") and str(d.heir.equipment.get("weapon", "")).contains(str(a["gear"])):
		p += _s("gear")
	return _in(p + _s("level") * minf(1.0, float(d.heir.level) / _s("level_full")))


## What a dish is worth to one judge: its price, and whether the land likes that sort of thing.
static func dish_chance(d: GameDynasty, place: String, f: Dictionary, act: String, item: String) -> float:
	var p := _s("cook_base") + _luck(d, place, f, act) + _s("cook_price") * minf(1.0, float(GameItems.item_def(item).get("price", 0)) / _s("cook_price_full"))
	return _in(p + (_s("cook_likes") if _liked(d, place, item) else 0.0))


static func _liked(d: GameDynasty, place: String, item: String) -> bool:
	return (land_of(d, place)["likes"] as Array).any(func(t): return GameItems.has_tag(item, str(t)))


static func _roll(d: GameDynasty, place: String, act: String, round_n: int) -> float:
	return float(_h([d.seed_value, "festival", place, GameDay.day_number(d), d.gen, act, round_n]) % 100000) / 100000.0


## The tell of a round: {say, fits}. No two rounds of a turn show the same.
static func tell(d: GameDynasty, place: String, act: String, round_n: int) -> Dictionary:
	var list: Array = act_def(act)["tells"]
	var order: Array = range(list.size())
	var key := [d.seed_value, "festival tell", place, GameDay.day_number(d), d.gen, act]
	order.sort_custom(func(a, b): return _h(key + [a]) < _h(key + [b]))
	return list[order[round_n % order.size()]]


# ---------------------------------------------------------------- the tales

## The family's own tales the heir can tell today, the best first: [{id, label, weight, line}].
static func tales(d: GameDynasty, place: String) -> Array:
	var f := GameTownLife.festival_on(d, place)
	var v := _vals(d, place, f)
	var out: Array = []
	if not d.slain_bosses.is_empty():
		var ids := d.slain_bosses.keys()
		var foe := str(ids[_h([d.seed_value, "festival tale", place, GameDay.day_number(d)]) % ids.size()])
		out.append(_tale("boss", v.merged({"foe": str(GameCombat.creature_def(foe).get("name", foe))})))
	for e in GameTownMemory.deeds(d, place):
		if bool(GameTownMemory.kind(str(e["k"]))["good"]) and str(e["k"]) != "fest":
			out.append(_tale("deed", v.merged({"deed": GameTownMemory.card(d, e)})))
			break
	var best := {}
	for r in d.history:
		if best.is_empty() or int(r["level"]) > int(best["level"]):
			best = r
	if not best.is_empty():
		out.append(_tale("elder", v.merged({"who": best["name"], "gen": ordinal(int(best["gen"])), "age": GameText.num(int(best["age"]))})))
	if d.heir.battles_won >= 3:
		out.append(_tale("self", v.merged({"n": GameText.num(d.heir.battles_won)})))
	out.append(_tale("founding", v))
	return out.slice(0, int(_s("tales")))


static func _tale(id: String, v: Dictionary) -> Dictionary:
	var t: Dictionary = data()["tales"][id]
	return {"id": id, "weight": float(t["weight"]), "label": GameText.fill(str(t["label"]), v), "line": GameText.fill(str(t["line"]), v)}


static func ordinal(n: int) -> String:
	var end := "th"
	if n % 100 not in [11, 12, 13]:
		end = {1: "st", 2: "nd", 3: "rd"}.get(n % 10, "th")
	return GameText.num(n) + end


# ---------------------------------------------------------------- what can be done

## What a stand (or with "" the whole festival) says and offers now: {title, lead [lines], options [{id, label, note, why (why not, "" when it can be done)}]}.
static func page(d: GameDynasty, place: String, act: String = "") -> Dictionary:
	var f := GameTownLife.festival_on(d, place)
	var v := _vals(d, place, f)
	if f.is_empty() or d.heir == null:
		return {"title": GameTownLife.text("day_festival"), "lead": [text("gone_none")], "options": []}
	if act == "":
		return _programme(d, place, f, v)
	var a := act_def(act)
	if a.is_empty() or act not in acts_of(str(f["id"])):
		return {"title": str(f["name"]), "lead": [text("closed", v.merged({"act": act}))], "options": []}
	var out := {"title": str(a["name"]), "lead": [GameText.fill(str(a["about"]), v)], "options": []}
	var had := placed(d, place, act)
	if had >= 0:
		out["lead"].append(_had_line(had, v))
		return out
	match str(a["kind"]):
		"bout":
			var run := _run(d, place, f, act)
			var t := tell(d, place, act, run[0])
			if run[0] > 0:
				out["lead"].append(text("score", {"n": GameText.num(run[1])}))
			out["lead"].append(text("round", {"n": GameText.num(run[0] + 1), "of": GameText.num(int(_s("rounds"))), "say": t["say"]}))
			for m in a["moves"]:
				var l := lean(d.heir, str(m["stat"]))
				out["options"].append({"id": str(m["id"]), "label": text("move", {"label": m["label"], "stat": text("stat_" + str(m["stat"]))}), "note": text("note_strong" if l > 0.2 else "note_weak" if l < -0.2 else "note_fair", v), "why": ""})
		"cook":
			var foods := dishes(d)
			out["lead"].append(text("cook_none" if foods.is_empty() else "cook_ask"))
			for id in foods:
				out["options"].append({"id": id, "label": GameItems.item_name(id), "note": text("cook_liked" if _liked(d, place, id) else "cook_plain"), "why": ""})
		"tale":
			out["lead"].append(text("tale_ask"))
			for t in tales(d, place):
				out["options"].append({"id": t["id"], "label": t["label"], "note": "", "why": ""})
		"stall":
			out["lead"].append(text("stall_ask"))
			for id in wares(d, place):
				out["options"].append({"id": id, "label": text("ware", {"item": GameItems.item_name(id), "gold": GameText.num(ware_price(d, id))}), "note": GameItems.describe(id) if GameItems.item_def(id).get("slot", "") != "" else str(GameItems.item_def(id).get("description", "")), "why": _ware_why(d, place, f, id)})
	return out


static func _programme(d: GameDynasty, place: String, f: Dictionary, v: Dictionary) -> Dictionary:
	var out := {"title": GameText.cap_first(str(f["name"])), "lead": [text("programme", v.merged({"about": data()["festivals"][str(f["id"])]["about"]}))], "options": []}
	for id in acts_of(str(f["id"])):
		var had := placed(d, place, str(id))
		out["options"].append({"id": "go:" + str(id), "label": str(act_def(id)["name"]), "note": GameText.fill(str(act_def(id)["about"]), v) if had < 0 else _had_line(had, v), "why": ""})
	if not family(d).is_empty():
		var been := _rec(d, place, f).has("kin")
		out["options"].append({"id": FAMILY, "label": text("family_btn"), "note": text("family_note"), "why": text("family_done") if been else ""})
	return out


static func _had_line(p: int, v: Dictionary) -> String:
	return text(["done_none", "done_first", "done_second", "done_third"][clampi(p, 0, 3)], v)


## [the round now asked, from 0; the rounds won] of a bout.
static func _run(d: GameDynasty, place: String, f: Dictionary, act: String) -> Array:
	var r: Array = _rec(d, place, f).get("run", {}).get(act, [0, 0])
	return [int(r[0]), int(r[1])]


## The foods in the heir's pack, one of each.
static func dishes(d: GameDynasty) -> Array:
	var out: Array = []
	for id in d.heir.inventory:
		if GameItems.kind_of(str(id)) == "food" and str(id) not in out:
			out.append(str(id))
	return out


static func wares(d: GameDynasty, place: String) -> Array:
	return (data()["settings"]["wares"] as Array) + (land_of(d, place)["wares"] as Array)


static func ware_price(d: GameDynasty, id: String) -> int:
	return maxi(1, int(round(float(GameItems.price(d, id)) * _s("ware_price"))))


static func _ware_why(d: GameDynasty, place: String, f: Dictionary, id: String) -> String:
	var v := _vals(d, place, f)
	var stack := GameItems.stack_max(id)
	var got := int(_rec(d, place, f).get("got", {}).get(id, 0))
	if stack <= 0 and GameItems.owns(d.heir, id):
		return text("ware_have", v)
	if got >= int(_s("ware_most" if stack > 0 else "gear_most")) or (stack > 0 and GameItems.count(d.heir, id) >= stack):
		return text("ware_out")
	return text("ware_poor", v) if d.heir.gold < ware_price(d, id) else ""


# ---------------------------------------------------------------- doing it

## Does a thing at a town's festival: `act` one of its acts or "family", `choice` a move, a food, a tale or a ware. {ok, text, lines, over (the turn is done)}.
static func act(d: GameDynasty, place: String, what: String, choice: String = "") -> Dictionary:
	if d.heir == null or d.state != "life" or d.battle != null:
		return _no(text("gone_none"))
	var f := GameTownLife.festival_on(d, place)
	if f.is_empty():
		return _no(text("gone_none"))
	if what == FAMILY:
		return _bring(d, place, f)
	var a := act_def(what)
	if a.is_empty() or what not in acts_of(str(f["id"])):
		return _no(text("closed", {"act": what}))
	var v := _vals(d, place, f)
	if placed(d, place, what) >= 0:
		return _no(text("done", v))
	match str(a["kind"]):
		"bout":
			return _bout(d, place, f, what, choice)
		"cook":
			if choice not in dishes(d):
				return _no(text("no_move"))
			var p := dish_chance(d, place, f, what, choice)
			d.heir.inventory.erase(choice)
			return _judged(d, place, f, what, p, text("cook_line", v.merged({"item": GameItems.item_name(choice)})))
		"tale":
			for t in tales(d, place):
				if str(t["id"]) == choice:
					var q := _in(_s("tale_base") + _s("tale_weight") * float(t["weight"]) + _s("lean") * lean(d.heir, "mag") + _luck(d, place, f, what))
					return _judged(d, place, f, what, q, str(t["line"]))
			return _no(text("no_move"))
		"stall":
			return _buy(d, place, f, choice)
	return _no(text("no_move"))


static func _no(why: String) -> Dictionary:
	return {"ok": false, "text": why, "lines": [why], "over": false}


static func _yes(lines: Array, over: bool) -> Dictionary:
	return {"ok": true, "text": " ".join(lines), "lines": lines, "over": over}


static func _bout(d: GameDynasty, place: String, f: Dictionary, act_id: String, move: String) -> Dictionary:
	var a := act_def(act_id)
	if not (a["moves"] as Array).any(func(m): return str(m["id"]) == move):
		return _no(text("no_move"))
	var run := _run(d, place, f, act_id)
	var won := _roll(d, place, act_id, run[0]) < chance(d, place, f, act_id, run[0], move)
	var lines: Array = [_said(d, place, a, act_id, run[0], won)]
	run = [run[0] + 1, run[1] + (1 if won else 0)]
	if run[0] < int(_s("rounds")):
		_rec(d, place, f, true)["run"][act_id] = run
		return _yes(lines, false)
	return _finish(d, place, f, act_id, run[1], lines)


static func _said(d: GameDynasty, place: String, a: Dictionary, act_id: String, n: int, won: bool) -> String:
	var list: Array = a["good" if won else "bad"]
	return _pick(list, _h([d.seed_value, "festival said", place, GameDay.day_number(d), act_id]) + n)


## Three who judge, each with their own mind, at a chance of `p`.
static func _judged(d: GameDynasty, place: String, f: Dictionary, act_id: String, p: float, line: String) -> Dictionary:
	var n := 0
	for i in int(_s("rounds")):
		if _roll(d, place, act_id, i) < p:
			n += 1
	return _finish(d, place, f, act_id, n, [line, _said(d, place, act_def(act_id), act_id, 0, n >= 2)])


## The turn is over with `n` rounds won: the place, its prize, and who hears of it.
static func _finish(d: GameDynasty, place: String, f: Dictionary, act_id: String, n: int, lines: Array) -> Dictionary:
	var r := _rec(d, place, f, true)
	var a := act_def(act_id)
	var h := d.heir
	var spot := 0 if n <= 0 else maxi(1, int(_s("rounds")) - n + 1)
	(r["run"] as Dictionary).erase(act_id)
	r["done"][act_id] = spot
	var v := _vals(d, place, f).merged({"act": str(a["deed"]), "rival": _pick(data()["rivals"], _h([d.seed_value, "festival rival", place, GameDay.day_number(d), act_id]))})
	lines.append(text(["place_none", "place_first", "place_second", "place_third"][spot], v))
	if spot > 0:
		var gold := maxi(1, int(round(float(data()["settings"]["prize_gold"][spot - 1]) * GameData.enemy_scale(d.gen))))
		var xp := maxi(1, int(round(float(data()["settings"]["prize_xp"][spot - 1]) * GameData.xp_level_scale(h.level))))
		h.gold += gold
		var up := h.gain_xp(xp)
		lines.append(text("prize", v.merged({"gold": GameText.num(gold), "xp": GameText.num(xp)})))
		if up > 0:
			lines.append(GameMessages.text("life", "level_up_named", {"name": h.name, "level": GameText.num(h.level)}))
		for c in GameKingdom.courted(d):   # (a house that courts the town is seen to be good company)
			if str(c["id"]) == place:
				c["deeds"] = mini(100, int(c["deeds"]) + int(data()["settings"]["courted"][spot - 1]))
	if spot == 1:
		_first(d, place, f, act_id, r, v, lines)
	elif spot > 1:
		var food := _pick(data()["settings"]["prize_food"], _h([d.seed_value, "festival prize", place, act_id]))
		if GameItems.count(h, food) < GameItems.stack_max(food):
			d.give_item(food)
			lines.append(text("basket", {"item": GameItems.item_name(food)}))
	d._say(" ".join(lines))
	return _yes(lines, true)


static func _first(d: GameDynasty, place: String, f: Dictionary, act_id: String, r: Dictionary, v: Dictionary, lines: Array) -> void:
	d.festival["wins"] = {"g": d.gen, "n": wins(d) + 1}
	var annals: Array = d.festival.get("annals", [])
	annals.append({"g": d.gen, "by": str(d.heir.name).left(40), "f": str(f["id"]), "p": place, "a": act_id, "y": maxi(0, floori(d.world.year))})
	d.festival["annals"] = annals.slice(maxi(0, annals.size() - int(_s("annals"))))
	var garland := str(data()["settings"]["prize_item"])
	if not GameItems.owns(d.heir, garland):
		d.give_item(garland)
		lines.append(text("garland", v))
	var noted := GameTownMemory.note(d, place, "fest", "", [], true)
	if noted != "":
		lines.append(noted)
	var firsts := 0
	for k in r["done"]:
		firsts += 1 if int(r["done"][k]) == 1 else 0
	if firsts >= int(_s("bless_wins")) and not r.has("blessed") and GameCasting.blessing(d).is_empty():
		r["blessed"] = true
		d.blessing = {"spell": str(data()["settings"]["bless_spell"]), "fights": int(_s("bless_fights")), "years": _s("bless_years"), "year": d.world.year, "gen": d.gen, "level": int(_s("bless_level"))}
		lines.append(text("blessed", v.merged({"n": GameText.num(int(_s("bless_fights")))})))


static func _buy(d: GameDynasty, place: String, f: Dictionary, id: String) -> Dictionary:
	if id not in wares(d, place):
		return _no(text("no_move"))
	var why := _ware_why(d, place, f, id)
	if why != "":
		return _no(why)
	var gold := ware_price(d, id)
	var r := _rec(d, place, f, true)
	d.heir.gold -= gold
	d.give_item(id)
	r["got"][id] = int(r["got"].get(id, 0)) + 1
	var line := text("ware_got", _vals(d, place, f).merged({"item": GameItems.item_name(id), "gold": GameText.num(gold)}))
	d._say(line)
	return _yes([line], false)


## The family goes round the stands with the heir: a line for each of them, the children closer to each other, and a weight off the heir's mind.
static func _bring(d: GameDynasty, place: String, f: Dictionary) -> Dictionary:
	var v := _vals(d, place, f)
	var who := family(d)
	if who.is_empty():
		return _no(GameText.fill(str(data()["family"]["none"]), v))
	if _rec(d, place, f).has("kin"):
		return _no(text("family_done"))
	_rec(d, place, f, true)["kin"] = true
	var lines: Array = []
	var small := 0
	for u in who:
		var group := "spouse" if u == d.heir.spouse else "grown" if _grown(d, u) else "child"
		small += 1 if group == "child" else 0
		lines.append(GameText.fill(_pick(data()["family"][group], _h([d.seed_value, "festival family", place, GameDay.day_number(d), u.id])), v.merged({"who": u.name})))
	if GameFamilyDrama.on(d) and GameFamilyDrama.pairs(d).size() > 0:
		for p in GameFamilyDrama.pairs(d):   # (the young ones enjoy it more)
			GameFamilyDrama._shift_bond(d, p[0], p[1], int(_s("family_bond")) * (1 if _grown(d, p[0]) and _grown(d, p[1]) else 2))
		lines.append(str(data()["family"]["bond"]))
	var strain := float(d.heir.life.get("strain", 0.0))
	if strain > 0.0:
		d.heir.life["strain"] = maxf(0.0, strain - _s("family_strain") - _s("child_strain") * float(small))
		lines.append(str(data()["family"]["eased"]))
	d._say(text("family_head") + " " + " ".join(lines))
	return _yes(lines, true)


# ---------------------------------------------------------------- where things stand

## Where a town puts its festival, whichever it is: {stands: [tiles], tables, lanterns, crowd, ground (all of it that is open)}. Open ground round its middle, off its doors, its feast fire and
## where its market stalls go; a stand has open ground before it and beside it for who keeps it.
static func _layout(d: GameDynasty, place: String) -> Dictionary:
	var key := GameTownLife._key(d, place)
	if _spots.has(key):
		return _spots[key]
	var out := {"stands": [], "tables": [], "lanterns": [], "crowd": [], "ground": []}
	var lay := GameTownLife.layout(d, place)
	var fire: Vector2i = lay["fire"]
	if not GameWorldGen.is_nowhere(fire):
		var ground := GameTownLife.clear_ground(d, place, 2, int(_s("ring_max")))
		out["ground"] = ground
		var open := {}
		for t in ground:
			open[t] = true
		var gap := func(a: Vector2i, b: Vector2i) -> int: return maxi(absi(a.x - b.x), absi(a.y - b.y))
		var near: Array = ground.duplicate()
		near.sort_custom(func(a, b):
			var p := Vector2(a - fire).length_squared()
			var q := Vector2(b - fire).length_squared()
			return p < q or (p == q and (a.y < b.y or (a.y == b.y and a.x < b.x))))
		var taken: Array = [fire] + lay["stalls"]
		for t in near:
			if out["stands"].size() < int(_s("stands")) and open.has(t + Vector2i(1, 0)) and open.has(t + Vector2i(0, 1)) and taken.all(func(o): return gap.call(t, o) >= int(_s("stand_apart"))):
				out["stands"].append(t)
				taken.append(t)
		var full := {}   # the tiles of the stands, those who keep them and those before them
		for t in taken:
			for dz in range(-1, 2):
				for dx in range(-1, 2):
					full[t + Vector2i(dx, dz)] = true
		for row in [["tables", 2], ["lanterns", 4]]:   # (the tables by the fire, the lanterns about the square)
			for t in near:
				if out[row[0]].size() < int(_s(row[0])) and not full.has(t) and (row[0] == "lanterns" or open.has(t + Vector2i(1, 0)) and not full.has(t + Vector2i(1, 0))) and (out["tables"] + out["lanterns"]).all(func(o): return gap.call(t, o) >= (int(row[1]) if o in out[row[0]] else 2)):
					out[row[0]].append(t)
		for t in out["tables"] + out["lanterns"]:
			full[t] = true
			full[t + Vector2i(1, 0)] = true
		for t in near:
			if out["crowd"].size() < int(_s("revellers")) * 2 and t != fire and not full.has(t + Vector2i(0, -1)) and (not full.has(t) or gap.call(t, fire) == 1) and out["crowd"].all(func(o): return gap.call(t, o) >= 2):
				out["crowd"].append(t)
	if _spots.size() > 40:
		_spots.clear()
	_spots[key] = out
	return out


## The stands of the festivals kept now: [{id, place, festival, act, name, sign, x, z}].
static func stands(d: GameDynasty) -> Array:
	var out: Array = []
	for f in GameTownLife.fires(d):
		var acts := acts_of(str(f["festival"]))
		var at: Array = _layout(d, str(f["place"]))["stands"]
		for i in mini(acts.size(), at.size()):
			var id := str(acts[acts.size() - 1] if i == at.size() - 1 else acts[i])   # (with too little ground for them all there is still the stall)
			out.append({"id": "fest:%s:%s" % [f["place"], id], "place": str(f["place"]), "festival": str(f["festival"]), "act": id, "name": str(act_def(id)["name"]), "sign": str(act_def(id)["sign"]), "x": at[i].x, "z": at[i].y})
	return out


static func stands_in(d: GameDynasty, rect: Rect2i) -> Array:
	return stands(d).filter(func(s): return rect.has_point(Vector2i(int(s["x"]), int(s["z"]))))


## The square's dressing: [{what "table" or "lantern", place, x, z, lit}].
static func dressing_in(d: GameDynasty, rect: Rect2i) -> Array:
	var out: Array = []
	for f in GameTownLife.fires(d):
		var lay := _layout(d, str(f["place"]))
		for t in lay["tables"]:
			if rect.has_point(t):
				out.append({"what": "table", "place": str(f["place"]), "x": t.x, "z": t.y, "lit": false})
		for t in lay["lanterns"]:
			if rect.has_point(t):
				out.append({"what": "lantern", "place": str(f["place"]), "x": t.x, "z": t.y, "lit": bool(f["lit"])})
	return out


## The stand within reach of a tile (the nearest), or {}.
static func stand_near(d: GameDynasty, x: int, z: int) -> Dictionary:
	var best := {}
	var best_d := _s("stand_reach") + 0.001
	for s in stands(d):
		var dist := minf(Vector2(float(int(s["x"]) - x), float(int(s["z"]) - z)).length(), Vector2(float(int(s["x"]) + 1 - x), float(int(s["z"]) - z)).length())
		if dist < best_d:
			best_d = dist
			best = s.merged({"dist": dist})
	return best


## Use at a festival: a stand's page, or by the fire the feast and what there is to do. {} away from both. {ok, text, open: "festival", place, act}.
static func use(d: GameDynasty, x: int, z: int) -> Dictionary:
	var s := stand_near(d, x, z)
	var fire := GameTownLife.fire_near(d, x, z)
	if not s.is_empty() and (fire.is_empty() or float(s["dist"]) <= Vector2(float(int(fire["x"]) - x), float(int(fire["z"]) - z)).length()):
		return {"ok": true, "text": text("open_line", {"festival": GameTownLife.festival_on(d, str(s["place"]))["name"], "act": s["name"]}), "open": "festival", "place": str(s["place"]), "act": str(s["act"])}
	if fire.is_empty():
		return {}
	var r := GameTownLife.feast(d, fire)
	r.merge({"open": "festival", "place": str(fire["place"]), "act": ""})
	return r


static func hint(d: GameDynasty, x: int, z: int) -> String:
	var s := stand_near(d, x, z)
	if s.is_empty():
		return ""
	var fire := GameTownLife.fire_near(d, x, z)
	if not fire.is_empty() and Vector2(float(int(fire["x"]) - x), float(int(fire["z"]) - z)).length() < float(s["dist"]):
		return ""
	return text("hint" if placed(d, str(s["place"]), str(s["act"])) < 0 else "hint_done", {"act": s["name"], "heir": d.heir.name})


## Those who keep the stands, the festival's crowd and, once they came, the heir's own family, as the screen draws townsfolk (GameQuestRoad.people).
static func folk(d: GameDynasty, x: float, z: float, reach: float) -> Array:
	var out: Array = []
	var here := Vector2(x, z)
	for f in GameTownLife.fires(d):
		var place := str(f["place"])
		var mid := Vector2(float(f["x"]) + 0.5, float(f["z"]) + 0.5)
		if mid.distance_to(here) > reach + 2.0 * _s("ring_max"):
			continue
		for s in stands(d):
			if str(s["place"]) == place:
				var w: Dictionary = act_def(str(s["act"]))["host"]
				out.append(_figure("fest|%s|%s" % [place, s["act"]], str(w["class"]), str(w["race"]), str(w["color"]), float(s["x"]) + 1.55, float(s["z"]) + 0.75, -1, "%s (%s)" % [w["job"], s["name"]]))
		var spots: Array = _layout(d, place)["crowd"]
		var many := int(_s("revellers")) if GameDay.hour(d) >= 12.0 else int(_s("revellers")) / 2
		var kin: Array = family(d) if _rec(d, place, GameTownLife.festival_on(d, place)).has("kin") else []
		for i in mini(spots.size(), many + kin.size()):
			var t: Vector2i = spots[i]
			var side := 1 if mid.x >= float(t.x) + 0.5 else -1
			if i < kin.size():
				var u: GameHeir = kin[i]
				var g := _figure("fest|%s|kin%d" % [place, u.id], u.class_id, u.race_id, str(GameData.classes[u.class_id]["color"]), float(t.x) + 0.5, float(t.y) + 0.5, side, u.name)
				g["scale"] = float(g["scale"]) * (1.0 if _grown(d, u) else 0.7)
				out.append(g)
				continue
			var h := _h([d.seed_value, "festival crowd", place, GameDay.day_number(d), i])
			var classes := ["warrior", "mage", "rogue", "cleric", "ranger", "druid"]
			var races := ["human", "human", "halfling", "dwarf", "elf", "half_elf", "gnome"]
			out.append(_figure("fest|%s|%d" % [place, i], classes[h % classes.size()], races[(h / 11) % races.size()], str(_flags(d, place)[(h / 101) % 3]), float(t.x) + 0.35 + float(h / 1009 % 4) * 0.1, float(t.y) + 0.5, side, text("reveller")))
	return out.filter(func(w): return Vector2(float(w["x"]), float(w["z"])).distance_to(here) <= reach)


static func _flags(d: GameDynasty, place: String) -> Array:
	return land_of(d, place)["flags"]


static func _figure(id: String, cls: String, race: String, color: String, x: float, z: float, dx: int, job: String) -> Dictionary:
	return {"id": id, "class": cls, "race": race, "color": color, "creature": "", "scale": GameVillagers.scale_of(race), "x": x, "z": z, "dx": dx, "job": job, "job_id": "festival", "place": "", "gate": ""}


# ---------------------------------------------------------------- word of it

## The days until a town's next festival (0: today, until midnight), -1 for a town that keeps none.
static func days_to(d: GameDynasty, place: String) -> int:
	var f := GameTownLife.festival_def(place)
	if f.is_empty() or GameWorks.closed_town(d, place):
		return -1
	var cycle := int(GameTownLife.setting("festival_cycle"))
	return posmod(int(f["day"]) - 1 - (GameDay.day_number(d) - 1), cycle)


## The festivals kept within `days` days in towns within `soon_tiles` tiles of `from`, the soonest and then the nearest first: [{place, id, name, days, tiles, at}].
static func soon(d: GameDynasty, from: Vector2i, days: int) -> Array:
	var out: Array = []
	for p in GameTownLife.towns() + GameTown.far_ids():
		var place := str(p)
		var n := days_to(d, place)
		var a := GameTownLife._at(place)
		if n < 0 or n > days or a.is_empty():
			continue
		var at := Vector2i(int(a["x"]), int(a["z"]))
		var far := GameTravel.tiles(from, at)
		if far <= int(_s("soon_tiles")):
			var f := GameTownLife.festival_def(place)
			out.append({"place": place, "id": str(f["id"]), "name": str(f["name"]), "days": n, "tiles": far, "at": at})
	out.sort_custom(func(a, b): return a["days"] < b["days"] or (a["days"] == b["days"] and (a["tiles"] < b["tiles"] or (a["tiles"] == b["tiles"] and a["place"] < b["place"]))))
	return out


static func when(days: int) -> String:
	return str(data()["text"]["when_today" if days == 0 else "when_tomorrow" if days == 1 else "when_days"]).format({"n": GameText.num(days)})


## The festival to make for (GameGoal): one today or tomorrow near the heir that they have not been to, {} for none; `at` is its fire once it burns.
static func to_go(d: GameDynasty, from: Vector2i) -> Dictionary:
	for s in soon(d, from, 1):
		if attended(d, s["place"]):
			continue
		if not GameTownLife.festival_on(d, s["place"]).is_empty():
			var fire: Vector2i = GameTownLife.layout(d, s["place"])["fire"]
			if not GameWorldGen.is_nowhere(fire):
				s["at"] = fire
		return s
	return {}


## What a town makes of the family, all its people together (GameTownMemory).
static func _liking(d: GameDynasty, place: String) -> float:
	return (GameTownMemory.deeds(d, place) as Array).reduce(func(sum, e): return sum + GameTownMemory.weight(d, e), 0.0)


## The day's word of a festival near the heir, once a day: a town that thinks well of the family asks them by name (and keeps them a place), else the soonest
## within `soon_days` days. The line, kept in the journal, or "".
static func news(d: GameDynasty, from: Vector2i) -> String:
	var day := GameDay.day_number(d)
	if d.heir == null or d.state != "life" or int(d.festival.get("told", -1)) == day:
		return ""
	var list := soon(d, from, maxi(int(_s("soon_days")), int(_s("invite_days")))).filter(func(s): return not attended(d, s["place"]))
	for s in list:
		var on := day + int(s["days"])
		var g: Dictionary = d.festival.get("guest", {})
		if _liking(d, s["place"]) >= _s("invite_mind") and not (not g.is_empty() and str(g["p"]) == str(s["place"]) and int(g["d"]) == on):
			d.festival["guest"] = {"p": str(s["place"]), "d": on}
			return _tell(d, text("invite", _vals(d, s["place"], s).merged({"when": when(int(s["days"]))})))
	list = list.filter(func(s): return int(s["days"]) <= int(_s("soon_days")))
	if list.is_empty():
		return ""
	var s: Dictionary = list[0]
	var n := int(s["days"])
	return _tell(d, text("soon_today" if n == 0 else "soon_tomorrow" if n == 1 else "soon_days_line", _vals(d, s["place"], s).merged({"n": GameText.num(n), "distance": GameTravel.distance(int(s["tiles"]), GameTravel.compass(from, s["at"]))})))


static func _tell(d: GameDynasty, line: String) -> String:
	d.festival["told"] = GameDay.day_number(d)
	d._say(line)
	return line


## The town's news when the heir is near it and no festival is on: one in the next days. "" for none.
static func note(d: GameDynasty, place: String) -> String:
	var n := days_to(d, place)
	if n < 1 or n > int(_s("soon_days")):
		return ""
	return text("note_tomorrow" if n == 1 else "note_days", _vals(d, place, GameTownLife.festival_def(place)).merged({"n": GameText.num(n)}))


## Whether a town of the map is marked: it keeps its festival now.
static func marked(d: GameDynasty, place: String) -> bool:
	return (GameTownLife.data()["towns"].has(place) or GameFarTravel.is_far_town(place)) and days_to(d, place) == 0 and not GameTownLife.festival_on(d, place).is_empty()


## The world map's line on a town's festival, today or in the next days; "" for none.
static func map_line(d: GameDynasty, place: String) -> String:
	if not (GameTownLife.data()["towns"].has(place) or GameFarTravel.is_far_town(place)):
		return ""
	var n := days_to(d, place)
	if n < 0 or n > int(_s("soon_days")):
		return ""
	return text("map_now" if marked(d, place) else "map_soon", {"festival": GameTownLife.festival_def(place)["name"], "when": when(n)})


## The festivals the family has won, the latest first, for the Chronicle.
static func annals(d: GameDynasty) -> Array:
	var out: Array = []
	for e in d.festival.get("annals", []):
		out.push_front(text("annals_line", {"year": GameText.num(int(e["y"])), "who": e["by"], "deed": act_def(str(e["a"]))["deed"], "festival": festival_name(str(e["f"])), "place": GameTalk.town_name(str(e["p"]))}))
	return out


# ---------------------------------------------------------------- the save

static func _place_ok(p: Variant) -> bool:
	return typeof(p) == TYPE_STRING and (GameTownLife.data()["towns"].has(p) or GameFarTravel.is_far_town(p))


## The state out of a save, which may hold anything: only what is known, bounded.
static func load_state(v: Variant) -> Dictionary:
	var out := {}
	if typeof(v) != TYPE_DICTIONARY:
		return out
	var at := {}
	for p in GameLoad.dict(v.get("at")):
		var r: Variant = v["at"][p]
		if not _place_ok(p) or typeof(r) != TYPE_DICTIONARY or not data()["festivals"].has(str(r.get("f", ""))) or at.size() >= int(_s("places")):
			continue
		var e := {"f": str(r["f"]), "d": GameLoad.whole(r.get("d"), 0, 0), "g": GameLoad.whole(r.get("g"), 1, 1), "done": {}, "run": {}, "got": {}}
		for a in GameLoad.dict(r.get("done")):
			if a in acts_of(e["f"]) and a != STALL:
				e["done"][a] = GameLoad.whole(r["done"][a], 0, 0, 3)
		for a in GameLoad.dict(r.get("run")):
			var n: Variant = r["run"][a]
			if a in acts_of(e["f"]) and str(act_def(a)["kind"]) == "bout" and not e["done"].has(a) and typeof(n) == TYPE_ARRAY and (n as Array).size() == 2:
				var turn := GameLoad.whole(n[0], 0, 0, int(_s("rounds")) - 1)
				e["run"][a] = [turn, GameLoad.whole(n[1], 0, 0, turn)]
		for i in GameLoad.dict(r.get("got")):
			if GameData.items.has(str(i)) and e["got"].size() < 12:
				e["got"][str(i)] = GameLoad.whole(r["got"][i], 0, 0, 99)
		for k in ["kin", "blessed"]:
			if r.get(k) == true:
				e[k] = true
		at[p] = e
	if not at.is_empty():
		out["at"] = at
	var w := GameLoad.dict(v.get("wins"))
	if GameLoad.whole(w.get("n"), 0, 0) > 0:
		out["wins"] = {"g": GameLoad.whole(w.get("g"), 1, 1), "n": GameLoad.whole(w.get("n"), 0, 0)}
	var annals_in: Array = []
	for e in GameLoad.dicts(v.get("annals")):
		if _place_ok(e.get("p")) and data()["festivals"].has(str(e.get("f", ""))) and not act_def(str(e.get("a", ""))).is_empty() and str(e.get("a", "")) != STALL:
			annals_in.append({"g": GameLoad.whole(e.get("g"), 1, 1), "by": GameLoad.text(e.get("by")).left(40), "f": str(e["f"]), "p": str(e["p"]), "a": str(e["a"]), "y": GameLoad.whole(e.get("y"), 0, 0)})
	if not annals_in.is_empty():
		out["annals"] = annals_in.slice(maxi(0, annals_in.size() - int(_s("annals"))))
	if v.has("told"):
		out["told"] = GameLoad.whole(v["told"], 0, 0)
	var g := GameLoad.dict(v.get("guest"))
	if _place_ok(g.get("p")):
		out["guest"] = {"p": str(g["p"]), "d": GameLoad.whole(g.get("d"), 0, 0)}
	return out


# ---------------------------------------------------------------- the data's own check

static func _check_line(bad: Array, where: String, line: Variant) -> void:
	if typeof(line) != TYPE_STRING or str(line).strip_edges() == "":
		bad.append("festival.json: %s is not a line of text" % where)
		return
	for w in GameTownLife._words(str(line)):
		if str(w) not in WORDS:
			bad.append("festival.json: %s uses the unknown word {%s}" % [where, w])


static func _check_lines(bad: Array, where: String, lines: Variant, least: int) -> void:
	if typeof(lines) != TYPE_ARRAY or (lines as Array).size() < least:
		bad.append("festival.json: %s needs at least %d lines" % [where, least])
		return
	for l in lines:
		_check_line(bad, where, l)


static func validate() -> Array:
	var bad: Array = []
	var dat := data()
	for k in ["settings", "walk", "acts", "festivals", "lands", "rivals", "family", "tales", "text"]:
		if not dat.has(k):
			return ["festival.json: %s is missing" % k]
	var s: Dictionary = dat["settings"]
	for k in ["rounds", "base", "lean", "fit", "calling", "gear", "level", "level_full", "cheer", "guest", "least", "most", "cook_base", "cook_price", "cook_price_full", "cook_likes", "tale_base", "tale_weight", "tales", "bless_wins", "bless_fights",
			"bless_level", "bless_years", "family_bond", "family_strain", "child_strain", "family_most", "ware_most", "gear_most", "ware_price", "stands", "stand_reach", "stand_apart", "tables", "lanterns", "revellers", "ring_max", "soon_days", "soon_tiles", "invite_days", "invite_mind", "annals", "places"]:
		if not GameLoad.is_num(s.get(k)) or float(s[k]) <= 0.0:
			bad.append("festival.json: settings.%s must be a number above 0" % k)
	for k in ["prize_gold", "prize_xp", "courted"]:
		if typeof(s.get(k)) != TYPE_ARRAY or (s[k] as Array).size() != 3 or not (s[k] as Array).all(func(n): return GameLoad.is_num(n) and float(n) > 0.0) or float(s[k][0]) < float(s[k][1]) or float(s[k][1]) < float(s[k][2]):
			bad.append("festival.json: settings.%s is three numbers, the first place's the most" % k)
	if not bad.is_empty():
		return bad
	bad.append_array(GameFestivalWalk.validate(dat))
	if int(s["rounds"]) != 3:
		bad.append("festival.json: a turn is three rounds (three places)")
	if float(s["least"]) >= float(s["most"]) or float(s["most"]) >= 1.0:
		bad.append("festival.json: a chance lies between least and most, and nothing is sure")
	if int(s["annals"]) > 60 or int(s["places"]) > 12:
		bad.append("festival.json: at most 60 annals and 12 places (the save stays small)")
	if int(s["stand_apart"]) < 3:
		bad.append("festival.json: stands are at least 3 tiles apart (one stands beside each)")
	GameData.load_all()
	for id in [s.get("prize_item", "")] + GameLoad.arr(s.get("prize_food")) + GameLoad.arr(s.get("wares")):
		if GameItems.item_def(str(id)).is_empty():
			bad.append("festival.json: settings names '%s', which is no item" % id)
	for id in GameLoad.arr(s.get("prize_food")):
		if GameItems.stack_max(str(id)) <= 0:
			bad.append("festival.json: prize_food '%s' does not stack" % id)
	if GameLoad.arr(s.get("prize_food")).is_empty() or GameLoad.arr(s.get("wares")).is_empty():
		bad.append("festival.json: prize_food and wares name at least one item each")
	if GameCasting.kind_of(str(s.get("bless_spell", ""))) != "blessing":
		bad.append("festival.json: bless_spell '%s' is not a blessing" % s.get("bless_spell", ""))
	var races: Array = GameData.races.keys()
	for id in dat["acts"]:
		var a: Dictionary = dat["acts"][id]
		var tag := "the act '%s'" % id
		if str(a.get("kind", "")) not in KINDS:
			bad.append("festival.json: %s is of no known kind" % tag)
			continue
		for k in ["name", "sign", "about"]:
			_check_line(bad, "%s %s" % [tag, k], a.get(k))
		var w := GameLoad.dict(a.get("host"))
		if not GameData.classes.has(str(w.get("class", ""))) or str(w.get("race", "")) not in races or not str(w.get("color", "")).begins_with("#") or str(w.get("job", "")) == "":
			bad.append("festival.json: the host of %s needs a known class and race, a color and a job" % tag)
		for c in a.get("classes", []):
			if not GameData.classes.has(str(c)):
				bad.append("festival.json: %s names the unknown class '%s'" % [tag, c])
		if id == STALL:
			continue
		if str(a["kind"]) == "stall":
			bad.append("festival.json: the only stall is '%s'" % STALL)
		_check_line(bad, "%s deed" % tag, a.get("deed"))
		_check_lines(bad, "%s good" % tag, a.get("good"), 2)
		_check_lines(bad, "%s bad" % tag, a.get("bad"), 2)
		if str(a["kind"]) != "bout":
			continue
		var moves: Array = GameLoad.arr(a.get("moves"))
		if moves.size() != 3:
			bad.append("festival.json: %s has three moves" % tag)
		var stats := {}
		var fits := {}
		for m in moves:
			if str(m.get("stat", "")) not in STATS or stats.has(str(m["stat"])) or str(m.get("label", "")) == "":
				bad.append("festival.json: the moves of %s need a label and three different stats" % tag)
			stats[str(m.get("stat", ""))] = true
			fits[str(m.get("id", ""))] = 0
		if GameLoad.arr(a.get("tells")).size() < 3:
			bad.append("festival.json: %s needs a tell for each round" % tag)
		for t in GameLoad.arr(a.get("tells")):
			_check_line(bad, "%s tell" % tag, t.get("say"))
			if not fits.has(str(t.get("fits", ""))):
				bad.append("festival.json: a tell of %s fits no move of it" % tag)
			else:
				fits[str(t["fits"])] += 1
		for m in fits:
			if fits[m] == 0:
				bad.append("festival.json: no tell of %s asks for '%s'" % [tag, m])
	if not dat["acts"].has(STALL):
		bad.append("festival.json: there is no '%s'" % STALL)
	var ids: Array = GameTownLife.towns().map(func(p): return str(GameTownLife.festival_def(str(p)).get("id", ""))) + GameFarLife.data()["festivals"].map(func(f): return str(f["id"]))
	for id in ids:
		if not dat["festivals"].has(id):
			bad.append("festival.json: the festival '%s' has nothing to do at it" % id)
	for id in dat["festivals"]:
		if id not in ids:
			bad.append("festival.json: no town keeps the festival '%s'" % id)
		var acts: Array = GameLoad.arr(dat["festivals"][id].get("acts"))
		if acts.size() < 3 or acts.size() >= int(s["stands"]):
			bad.append("festival.json: the festival '%s' has from 3 to %d things to do, besides the stall" % [id, int(s["stands"]) - 1])
		var seen := {}
		for a in acts:
			if act_def(str(a)).is_empty() or str(a) == STALL or seen.has(a):
				bad.append("festival.json: the festival '%s' names '%s', which is no act, the stall or there twice" % [id, a])
			seen[a] = true
		_check_line(bad, "festival %s about" % id, dat["festivals"][id].get("about"))
	for b in GameFarPlaces.data()["names"]["wilds_last"].keys():
		if not dat["lands"].has(b):
			bad.append("festival.json: the land '%s' has no colours" % b)
	for b in dat["lands"]:
		var l: Dictionary = dat["lands"][b]
		if GameLoad.arr(l.get("flags")).size() != 3 or GameLoad.arr(l.get("awning")).size() != 2 or not (GameLoad.arr(l.get("flags")) + GameLoad.arr(l.get("awning"))).all(func(c): return Color.html_is_valid(str(c))):
			bad.append("festival.json: the land '%s' needs three flag colours and two for its awnings" % b)
		for i in GameLoad.arr(l.get("wares")):
			if GameItems.item_def(str(i)).is_empty():
				bad.append("festival.json: the land '%s' sells '%s', which is no item" % [b, i])
		if not GameData.items.keys().any(func(i): return GameItems.kind_of(i) == "food" and GameLoad.arr(l.get("likes")).any(func(t): return GameItems.has_tag(i, str(t)))):
			bad.append("festival.json: no food is to the taste of the land '%s'" % b)
	_check_lines(bad, "rivals", dat["rivals"], 4)
	for k in ["spouse", "child", "grown"]:
		_check_lines(bad, "family %s" % k, dat["family"].get(k), 2)
	for k in ["bond", "eased", "none"]:
		_check_line(bad, "family %s" % k, dat["family"].get(k))
	for k in ["founding", "self", "boss", "deed", "elder"]:
		var t := GameLoad.dict(dat["tales"].get(k))
		_check_line(bad, "tale %s label" % k, t.get("label"))
		_check_line(bad, "tale %s line" % k, t.get("line"))
		if not GameLoad.is_num(t.get("weight")) or float(t["weight"]) < 0.0 or float(t["weight"]) > 1.0:
			bad.append("festival.json: the tale '%s' weighs from 0 to 1" % k)
	for k in ["programme", "open_line", "gone_none", "done", "done_first", "done_second", "done_third", "done_none", "closed", "no_move", "round", "score", "note_strong", "note_fair", "note_weak", "stat_str", "stat_agi", "stat_vit", "stat_mag", "move",
			"cook_ask", "cook_none", "cook_liked", "cook_plain", "cook_line", "tale_ask", "stall_ask", "ware", "ware_out", "ware_poor", "ware_got", "ware_have", "place_first", "place_second", "place_third", "place_none", "prize", "garland", "basket", "blessed",
			"family_btn", "family_note", "family_done", "family_head", "back", "leave", "hint", "hint_done", "reveller", "soon_today", "soon_tomorrow", "soon_days_line", "invite", "when_today", "when_tomorrow", "when_days", "note_tomorrow", "note_days",
			"map_now", "map_soon", "annals_head", "annals_line", "annals_wins"]:
		_check_line(bad, "text %s" % k, dat["text"].get(k))
	return bad
