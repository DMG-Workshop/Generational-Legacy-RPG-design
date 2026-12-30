## The underworld's errands of several steps, where every errand leads now, and what the two holds are to each other (data/world/under_hold.json;
## the people and the errands of one step: GameUnderFolk, which asks here for any errand with `steps`).
##   Steps are done in order: some with a person (speak, carry, bring: an option in that person's panel, `options` and `act`), some out there
## (kill, go: counted by `on_kill`, `on_look` and `on_cavern`, and the next step begins at once). A step with a person may offer a choice, kept as `pick`:
## later steps may be for that choice alone, and the ending is named after it. The last step is always with a person, who pays.
##   Saved in `GameDynasty.under["errands"]` as every errand: {state, progress} and, only when they say something, `step` (its place in the list) and
## `pick`. An errand is the family's: an heir who comes after carries on at the same step, with what was being carried.
##   The bond of the holds and the house's standing with Stillglass are not saved: they are the sum of what the endings brought about (`bond`,
## `still`). Peace opens the haul road (`roads`), a ride between the two holds.
class_name GameUnderTales
extends RefCounted

const KINDS := ["speak", "carry", "bring", "kill", "go"]
const WITH := ["speak", "carry", "bring"]     # the kinds done with a person


static func _t(key: String, vals: Dictionary = {}) -> String:
	return GameUnderworld.text(key, vals)


static func _dat() -> Dictionary:
	return GameUnderLand.data()


# ---------------------------------------------------------------- where an errand is

static func stepped(id: String) -> bool:
	return GameUnderFolk.errand(id).has("steps")


static func _row(d: GameDynasty, id: String) -> Dictionary:
	return GameUnderFolk._all(d).get(id, {})


static func pick(d: GameDynasty, id: String) -> String:
	return str(_row(d, id).get("pick", ""))


static func taken(d: GameDynasty) -> Array:
	return GameUnderFolk._all(d).keys().filter(func(id): return GameUnderFolk.state(d, str(id)) == "taken")


## The step a taken errand is at, {} for none.
static func step(d: GameDynasty, id: String) -> Dictionary:
	var all: Array = GameUnderFolk.errand(id).get("steps", [])
	var n := int(_row(d, id).get("step", 0))
	return all[n] if GameUnderFolk.state(d, id) == "taken" and n < all.size() else {}


## [the step's number, how many there are], as the choice made stands (before it, the longest way).
static func count(d: GameDynasty, id: String) -> Array:
	var all: Array = GameUnderFolk.errand(id)["steps"]
	var way := pick(d, id)
	var before := 0
	var of := 0
	for i in all.size():
		if way != "" and str(all[i].get("if", way)) != way:
			continue
		of += 1
		if i <= int(_row(d, id).get("step", 0)):
			before += 1
	return [before, of]


## What a step needs before it is done.
static func need(s: Dictionary) -> int:
	return 2 if s.has("from") else maxi(1, int(s.get("count", 1)))


static func progress(d: GameDynasty, id: String) -> int:
	var s := step(d, id)
	if s.is_empty():
		return 0
	if str(s["kind"]) == "bring":
		return mini(need(s), GameCraft.have(d, str(s["material"])))
	return mini(need(s), int(_row(d, id).get("progress", 0)))


## Who a step is done with now, "" for a step out there.
static func who_now(d: GameDynasty, id: String) -> String:
	var s := step(d, id)
	if s.is_empty() or str(s["kind"]) not in WITH:
		return ""
	return str(s["from"]) if s.has("from") and int(_row(d, id).get("progress", 0)) == 0 else str(s["who"])


static func _name(who: String) -> String:
	return str(GameUnderFolk.def(who).get("name", who))


## A step in words, with how far it is.
static func words(d: GameDynasty, id: String) -> String:
	var s := step(d, id)
	if s.is_empty():
		return ""
	var line := _words(s, who_now(d, id))
	return _t("step_count", {"what": line, "n": GameText.num(progress(d, id)), "of": GameText.num(need(s))}) if str(s["kind"]) in ["bring", "kill"] else line


static func _words(s: Dictionary, who: String) -> String:
	match str(s["kind"]):
		"speak":
			return _t("do_speak", {"who": _name(who)})
		"carry":
			return _t("do_fetch" if s.has("from") and who == str(s["from"]) else "do_carry", {"item": str(s["item"]), "who": _name(who)})
		"bring":
			return _t("do_step_bring", {"of": GameText.num(need(s)), "material": GameMaterials.name_of(str(s["material"])).to_lower(), "who": _name(who)})
		"kill":
			return _t("do_step_kill", {"of": GameText.num(need(s))})
	return _t("do_go", {"name": _place(s)})


static func _place(s: Dictionary) -> String:
	return str(_dat()["landmarks"][str(s["mark"])]["name"]) if s.has("mark") else str(_dat()["caverns"][str(s["cavern"])]["name"])


## The first step of an errand not yet taken, in words.
static func first_words(id: String) -> String:
	var s: Dictionary = GameUnderFolk.errand(id)["steps"][0]
	return _words(s, str(s.get("from", s.get("who", ""))))


## A taken errand in one line, of one step or of several: "Glass for the Lamps (step 2 of 3): Bring 5 crystal to Orlo (3 of 5)."
static func line(d: GameDynasty, id: String) -> String:
	var name := str(GameUnderFolk.errand(id)["name"])
	if stepped(id):
		var n := count(d, id)
		return _t("step_line", {"name": name, "n": n[0], "of": n[1], "what": words(d, id)})
	return _t("step_line_open", {"name": name, "what": _single(d, id)})


static func _single(d: GameDynasty, id: String) -> String:
	if GameUnderFolk.progress(d, id) >= GameUnderFolk.goal(id):
		return _t("do_speak", {"who": GameUnderFolk.giver(id)})
	return _t("step_count", {"what": GameUnderFolk.asks(id), "n": GameText.num(GameUnderFolk.progress(d, id)), "of": GameText.num(GameUnderFolk.goal(id))})


## Whether an errand may be asked for yet.
static func ready(d: GameDynasty, id: String) -> bool:
	var after: Array = GameUnderFolk.errand(id).get("after_any", [])
	return after.is_empty() or after.any(func(e): return GameUnderFolk.state(d, str(e)) == "done")


# ---------------------------------------------------------------- going on

static func _write(d: GameDynasty, id: String, n: int, progress_now: int, way: String) -> void:
	var row := {"state": "taken", "progress": progress_now}
	if n > 0:
		row["step"] = n
	if way != "":
		row["pick"] = way
	var all := GameUnderFolk._all(d)
	all[id] = row
	d.under["errands"] = all


## The step is done: what is said of it, and the next begins. {lines}; the last one is paid by GameUnderTales._end.
static func _advance(d: GameDynasty, id: String, way: String) -> Array:
	var all: Array = GameUnderFolk.errand(id)["steps"]
	var n := int(_row(d, id).get("step", 0)) + 1
	while n < all.size() and str(all[n].get("if", way)) != way:
		n += 1
	if n >= all.size():
		return _end(d, id, way)
	_write(d, id, n, 0, way)
	return [_t("step_next", {"what": words(d, id)})]


static func ending(id: String, way: String) -> Dictionary:
	var all: Dictionary = GameUnderFolk.errand(id).get("endings", {})
	return all.get(way, all.values()[0] if not all.is_empty() else {})


static func gold(d: GameDynasty, id: String, way: String = "") -> int:
	return GameUnderworld.gold_of(d, float((ending(id, way) if way != "" else {}).get("gold", GameUnderFolk.errand(id)["gold"])))


static func xp(d: GameDynasty, id: String, way: String = "") -> int:
	return int(round(float((ending(id, way) if way != "" else {}).get("xp", GameUnderFolk.errand(id)["xp"])) * GameData.xp_level_scale(d.heir.level)))


static func _end(d: GameDynasty, id: String, way: String) -> Array:
	var how := way if way != "" else "end"
	var e := ending(id, how)
	var g := gold(d, id, how)
	var x := xp(d, id, how)
	var row := {"state": "done", "progress": 1}
	if way != "":
		row["pick"] = way
	var all := GameUnderFolk._all(d)
	all[id] = row
	d.under["errands"] = all
	d.heir.gold += g
	var lines: Array = [_t("paid", {"thanks": str(e["thanks"]), "h": d.heir.name, "gold": GameText.num(g), "xp": GameText.num(x)})]
	d._say(lines[0])
	if d.heir.gain_xp(x) > 0:
		lines.append(GameMessages.text("life", "level_up_named", {"name": d.heir.name, "level": GameText.num(d.heir.level)}))
	if int(e.get("standing", 0)) > 0:
		GameFrontier.welcome(d)
		GameFrontier._rise(d, int(e["standing"]), lines)
	return lines


## A creature killed below (GameUnderFolk.on_kill): the lines it is worth.
static func on_kill(d: GameDynasty, creature: String) -> Array:
	var out: Array = []
	for id in taken(d):
		var s := step(d, id)
		if str(s.get("kind", "")) != "kill" or creature not in s["targets"]:
			continue
		var n := progress(d, id) + 1
		if n >= need(s):
			out.append(_done_out_there(d, id, s))
		else:
			_write(d, id, int(_row(d, id).get("step", 0)), n, pick(d, id))
			out.append(line(d, id))
	return out


## The heir looks at a landmark: what the errands that led there have to say.
static func on_look(d: GameDynasty, mark: String) -> Array:
	return _gone(d, func(s): return str(s.get("mark", "")) == mark)


## The heir is in a cavern (each step below).
static func on_cavern(d: GameDynasty, band: String, code: String) -> Array:
	return [] if d.under.get("errands", {}).is_empty() else _gone(d, func(s): return str(s.get("cavern", "")) == code and str(s.get("band", "")) == band)


static func _gone(d: GameDynasty, here: Callable) -> Array:
	var out: Array = []
	for id in taken(d):
		var s := step(d, id)
		if str(s.get("kind", "")) == "go" and here.call(s):
			out.append(_done_out_there(d, id, s))
	return out


static func _done_out_there(d: GameDynasty, id: String, s: Dictionary) -> String:
	var next := _advance(d, id, pick(d, id))
	return " ".join([str(s["say"])] + next)


# ---------------------------------------------------------------- with a person

## What can be done with a person for the errands under way: [{id, label, note, why}].
static func options(d: GameDynasty, who: String) -> Array:
	var out: Array = []
	for id in taken(d):
		if not stepped(id) or who_now(d, id) != who:
			continue
		var s := step(d, id)
		var vals := {"name": str(GameUnderFolk.errand(id)["name"]), "item": str(s.get("item", "")), "n": GameText.num(progress(d, id)), "of": GameText.num(need(s))}
		var why := ""
		var note := _t("act_note", vals)
		if str(s["kind"]) == "bring":
			vals["material"] = GameMaterials.name_of(str(s["material"])).to_lower()
			note = _t("act_count", vals)
			why = "" if progress(d, id) >= need(s) else _t("not_yet")
		if s.has("choices"):
			for c in s["choices"]:
				out.append({"id": "step:%s:%s" % [id, c["id"]], "label": str(c["label"]), "note": "%s %s" % [note, c["note"]], "why": why})
			continue
		var key := "act_fetch" if s.has("from") and who == str(s["from"]) and int(_row(d, id).get("progress", 0)) == 0 else "act_" + str(s["kind"])
		out.append({"id": "step:" + id, "label": _t(key, vals), "note": note, "why": why})
	for r in _dat().get("roads", {}):
		if road_open(d, str(r)) and who in _dat()["roads"][r]["ends"]:
			var fee := _road_gold(d, str(r))
			out.append({"id": "ride:" + str(r), "label": _t("ride", {"place": _home_of(other_end(str(r), who))}), "note": _t("ride_note", {"gold": GameText.num(fee)}), "why": "" if d.heir.gold >= fee else _t("poor")})
	return out


## Does one of `options` or of `wares` (it is known that it can be done). {ok, lines, go?}: `go` is whom the haul road leads to, for the open world's side.
static func act(d: GameDynasty, who: String, id: String) -> Dictionary:
	var what := id.get_slice(":", 1)
	match id.get_slice(":", 0):
		"step":
			return {"ok": true, "lines": _with(d, who, what, id.get_slice(":", 2) if id.get_slice_count(":") > 2 else "")}
		"ride":
			d.heir.gold -= _road_gold(d, what)
			var to := other_end(what, who)
			return {"ok": true, "lines": [_t("rode", {"h": d.heir.name, "place": _home_of(to)})], "go": to}
		"ware":
			return _buy(d, int(what))
		"swap":
			return _sell(d, what)
	return {"ok": false, "lines": [_t("busy")]}


static func _with(d: GameDynasty, who: String, id: String, choice: String) -> Array:
	var s := step(d, id)
	if s.has("from") and int(_row(d, id).get("progress", 0)) == 0:
		_write(d, id, int(_row(d, id).get("step", 0)), 1, pick(d, id))
		return [_t("step_next", {"what": words(d, id)})]
	if str(s["kind"]) == "bring":
		GameCraft.add_material(d, str(s["material"]), -need(s))
	var say := str(s.get("say", ""))
	var way := pick(d, id)
	for c in s.get("choices", []):
		if str(c["id"]) == choice:
			way = choice
			say = str(c.get("say", say))
	var lines: Array = _advance(d, id, way)
	if say != "":
		lines.push_front(_t("said", {"who": _name(who), "say": say}))
	return lines


## The signs over a person's head, as the towns' people have them (GameNpcQuests): somebody who has an errand to give, or for whom something is ready.
static func sign_of(d: GameDynasty, who: String) -> String:
	var asks := false
	for o in GameUnderFolk.errand_options(d, who):
		var kind := str(o["id"]).get_slice(":", 0)
		if kind in ["pay", "step"] and str(o["why"]) == "":
			return GameNpcQuests.DONE
		asks = asks or kind == "take"
	return GameNpcQuests.OFFER if asks else ""


# ---------------------------------------------------------------- where it leads

## Where a taken errand leads now: {band, at, kind, id}, {} when it is nowhere in particular (something to kill, or to gather).
static func target(d: GameDynasty, id: String) -> Dictionary:
	var kind := "folk"
	var to := ""
	if stepped(id):
		var s := step(d, id)
		to = who_now(d, id)
		if str(s["kind"]) == "bring" and progress(d, id) < need(s):
			return {}
		if str(s["kind"]) == "go":
			if s.has("cavern"):
				for c in GameUnderLand.layout(d.seed_value, str(s["band"]))["caverns"]:
					if str(c["code"]) == str(s["cavern"]):
						return {"band": str(s["band"]), "at": Vector2i(c["c"]), "kind": "cavern", "id": str(s["cavern"])}
			kind = "mark"
			to = str(s.get("mark", ""))
	elif GameUnderFolk.progress(d, id) >= GameUnderFolk.goal(id):
		for who in _dat()["folk"]:
			if id in GameUnderFolk.def(who).get("errands", []):
				to = str(who)
	elif str(GameUnderFolk.errand(id)["kind"]) == "find":
		kind = "mark"
		to = str(GameUnderFolk.errand(id)["mark"])
	if to == "":
		return {}
	for b in GameUnderLand.bands():
		var sp := GameUnderLand.spot(d.seed_value, str(b), kind, to)
		if not sp.is_empty():
			return {"band": str(b), "at": sp["at"], "kind": kind, "id": to}
	return {}


## What the map rings in a band for the errands under way: [{errand, at}]; one that leads to the other band is ringed at the way there.
static func marks(d: GameDynasty, band: String) -> Array:
	var out: Array = []
	for id in taken(d):
		var t := target(d, id)
		if t.is_empty():
			continue
		var at: Vector2i = t["at"] if str(t["band"]) == band else _way_to(d, band)
		out.append({"errand": id, "at": at})
	return out


static func _way_to(d: GameDynasty, band: String) -> Vector2i:
	return GameUnderLand.spot(d.seed_value, band, "way", "down" if band == str(GameUnderLand.bands()[0]) else "up")["at"]


## The status line's word on the errand under way that is nearest at hand, "" with none.
static func hint(sb: GameSandbox) -> String:
	var d := sb.d
	var band := GameUnderworld.band(sb)
	var best := ""
	var best_d := INF
	for id in taken(d):
		var t := target(d, id)
		var what := words(d, id) if stepped(id) else _single(d, id)
		if t.is_empty():
			if best == "":
				best = _t("where_none", {"what": what})
			continue
		var same: bool = str(t["band"]) == band
		var at: Vector2i = t["at"] if same else _way_to(d, band)
		var far := Vector2(at - sb.heir).length() + (0.0 if same else 1000.0)
		if far >= best_d:
			continue
		best_d = far
		var way := GameTravel.distance(GameTravel.tiles(sb.heir, at), GameTravel.compass(sb.heir, at))
		if not same:
			way = _t("way_down" if band == str(GameUnderLand.bands()[0]) else "way_up", {"way": way})
		best = _t("where", {"what": what, "way": way})
	return best


# ---------------------------------------------------------------- the two holds

static func _sum(d: GameDynasty, key: String) -> int:
	var n := 0
	var all := GameUnderFolk._all(d)
	for id in all:
		if stepped(str(id)) and str(all[id]["state"]) == "done":
			n += int(ending(str(id), str(all[id].get("pick", "end"))).get(key, 0))
	return n


static func _tier(rows: Array, n: int) -> Dictionary:
	var out: Dictionary = rows[0]
	for t in rows:
		if n >= int(t["at"]):
			out = t
	return out


## How Karak Ostrum and Stillglass stand to each other.
static func bond(d: GameDynasty) -> int:
	return _sum(d, "bond")


static func bond_name(d: GameDynasty) -> String:
	return str(_tier(_dat()["trade"]["bonds"], bond(d))["name"])


static func still_tier(d: GameDynasty) -> Dictionary:
	return _tier(_dat()["trade"]["hold"]["tiers"], _sum(d, "still"))


## Whether the house has found the second hold.
static func met(d: GameDynasty) -> bool:
	return GameUnderworld.found(d, "still")


## The first time the house walks into the second hold.
static func meet(sb: GameSandbox) -> void:
	if GameUnderworld.find(sb.d, "still"):
		var words_now := _t("still_met", {"name": str(_dat()["trade"]["hold"]["name"])})
		sb.log.append({"kind": "arrive", "text": words_now})
		sb.d._say(words_now)


static func standing_line(d: GameDynasty, who: String) -> String:
	var parts: Array = []
	if who.begins_with("still"):
		parts.append(_t("still_standing", {"tier": str(still_tier(d)["name"])}))
	if who.begins_with("still") or met(d) or bond(d) != 0:
		parts.append(_t("bond", {"bond": bond_name(d)}))
	return " ".join(parts)


static func road_open(d: GameDynasty, id: String) -> bool:
	var r: Dictionary = _dat()["roads"][id]
	return GameUnderFolk.state(d, str(r["errand"])) == "done" and pick(d, str(r["errand"])) == str(r["ending"])


static func other_end(id: String, who: String) -> String:
	var ends: Array = _dat()["roads"][id]["ends"]
	return str(ends[1] if who == str(ends[0]) else ends[0])


static func _road_gold(d: GameDynasty, id: String) -> int:
	return GameUnderworld.gold_of(d, float(_dat()["roads"][id]["gold"]))


## The hold somebody lives in, by name.
static func _home_of(who: String) -> String:
	for code in _dat()["caverns"]:
		for s in _dat()["caverns"][code].get("spots", []):
			if str(s["id"]) == who:
				return str(_dat()["caverns"][code]["name"])
	return ""


## Sets the heir down before somebody at the other end of the haul road.
static func ride_to(sb: GameSandbox, who: String) -> void:
	for b in GameUnderLand.bands():
		var sp := GameUnderLand.spot(sb.d.seed_value, str(b), "folk", who)
		if sp.is_empty():
			continue
		for s in GameUnderLand.SIDES:
			var q: Vector2i = sp["at"] + s
			if GameUnderLand.walkable(str(GameUnderLand.block_cells(sb.d.seed_value, str(b), GameUnderLand.block_at(q.x, q.y)).get(GameInterior.key(q.x, q.y), ""))):
				sb.log.append({"kind": "door", "text": _t("rode", {"h": sb.d.heir.name, "place": _home_of(who)})})
				GameUnderworld.set_down(sb, str(b), q)
				return


# ---------------------------------------------------------------- the glass and the glassblowers' trade

## What the Listening Glass has to tell: only the hall, or the whole Deep once its ears are out.
static func listen(d: GameDynasty) -> String:
	if GameUnderFolk.state(d, "quiet_places") != "done":
		return _t("glass_quiet", {"h": d.heir.name})
	var lay := GameUnderLand.layout(d.seed_value, "deep")
	var many := {}
	for s in lay["spots"]:
		if str(s["kind"]) == "post" and not GameUnderworld.marked(d, "k", "deep", str(s["key"])):
			var nm := str(lay["caverns"][int(s["cavern"])]["name"])
			many[nm] = int(many.get(nm, 0)) + 1
	var parts: Array = many.keys().map(func(n): return _t("glass_place", {"name": n, "n": many[n]}))
	return _t("glass_hears", {"list": _t("glass_none") if parts.is_empty() else GameMessages.text("life", "list_comma").join(parts),
		"boss": _t("glass_no_wyrm" if GameUnderworld.marked(d, "k", "deep", str(_dat()["boss"]["creature"])) else "glass_wyrm")})


static func _wares() -> Array:
	return _dat()["trade"]["hold"]["wares"]


static func ware_price(d: GameDynasty, i: int) -> int:
	var w: Dictionary = _wares()[i]
	return GameFrontier._scale(d, float(w["gold"] if w.has("gold") else GameItems.item_def(str(w["item"]))["price"]) * float(still_tier(d)["buy"]))


static func sell_price(d: GameDynasty, material: String) -> int:
	var h: Dictionary = _dat()["trade"]["hold"]
	return GameFrontier._scale(d, float(mini(int(h["lot"]), GameCraft.have(d, material))) * float(h["buys"][material]) * float(still_tier(d)["sell"]))


## The trade of Stillglass with a person: all of it at its own trader, and once the holds trade, some of its glass on the scale of Karak Ostrum's.
static func wares(d: GameDynasty, who: String) -> Array:
	var out: Array = []
	var own := str(GameUnderFolk.def(who).get("does", "")) == "wares"
	for i in _wares().size():
		var w: Dictionary = _wares()[i]
		if not own and (not w.has("bond") or bond(d) < int(w["bond"])):
			continue
		var price := ware_price(d, i)
		var label := _t("buy_item", {"item": GameItems.item_name(str(w["item"])), "gold": GameText.num(price)}) if w.has("item") else _t("buy_material", {"qty": GameText.num(int(w["qty"])), "material": GameMaterials.name_of(str(w["material"])).to_lower(), "gold": GameText.num(price)})
		var def := GameItems.item_def(str(w.get("item", "")))
		out.append({"id": "ware:%d" % i, "label": label, "note": str(def.get("description", "")) + (" " + _effects(def) if not def.is_empty() else ""), "why": "" if d.heir.gold >= price else _t("poor")})
	if own:
		var h: Dictionary = _dat()["trade"]["hold"]
		for m in h["buys"]:
			var have := GameCraft.have(d, str(m))
			if have > 0:
				out.append({"id": "swap:" + str(m), "label": _t("sell_material", {"qty": GameText.num(mini(int(h["lot"]), have)), "material": GameMaterials.name_of(str(m)).to_lower(), "gold": GameText.num(sell_price(d, str(m)))}),
					"note": _t("sell_note", {"n": GameText.num(have)}), "why": ""})
	return out


static func _effects(def: Dictionary) -> String:
	return GameItems.describe_effects(def["effects"]) if str(def.get("slot", "")) != "" else str(def.get("note", ""))


static func _buy(d: GameDynasty, i: int) -> Dictionary:
	var w: Dictionary = _wares()[i]
	var price := ware_price(d, i)
	d.heir.gold -= price
	var what := ""
	if w.has("item"):
		d.give_item(str(w["item"]))
		what = GameText.a_an(GameItems.item_name(str(w["item"])))
	else:
		GameCraft.add_material(d, str(w["material"]), int(w["qty"]))
		what = _t("gather_list", {"n": GameText.num(int(w["qty"])), "material": GameMaterials.name_of(str(w["material"])).to_lower()})
	return {"ok": true, "lines": [_t("bought", {"h": d.heir.name, "what": what, "gold": GameText.num(price)})]}


static func _sell(d: GameDynasty, material: String) -> Dictionary:
	var n := mini(int(_dat()["trade"]["hold"]["lot"]), GameCraft.have(d, material))
	var got := sell_price(d, material)
	GameCraft.add_material(d, material, -n)
	d.heir.gold += got
	return {"ok": true, "lines": [_t("sold", {"h": d.heir.name, "what": _t("gather_list", {"n": GameText.num(n), "material": GameMaterials.name_of(material).to_lower()}), "gold": GameText.num(got)})]}


## How much farther the lamp the heir carries reaches, in tiles (GameFieldSpells.light_tiles).
static func lamp_tiles(d: GameDynasty) -> float:
	return 2.0 if d.heir != null and "still_lamp" in d.heir.inventory else 0.0


# ---------------------------------------------------------------- loading and the data

## One errand of several steps as it loads: a step there is, for the choice that was made, and no more than it can hold. {} for nonsense.
static func load_row(id: String, raw: Dictionary) -> Dictionary:
	var all: Array = GameUnderFolk.errand(id)["steps"]
	var chooses := -1
	var ways: Array = []
	for i in all.size():
		if all[i].has("choices"):
			chooses = i
			ways = (all[i]["choices"] as Array).map(func(c): return str(c["id"]))
	var way := str(raw["pick"]) if typeof(raw.get("pick")) == TYPE_STRING and raw["pick"] in ways else ""
	if str(raw["state"]) == "done" and (way != "" or ways.is_empty()):
		var out := {"state": "done", "progress": 1}
		if way != "":
			out["pick"] = way
		return out
	var n := 0
	if GameUnderworld._whole(raw.get("step", 0)):
		n = clampi(int(raw.get("step", 0)), 0, all.size() - 1)
	if str(raw["state"]) == "done":
		n = chooses   # (done, and nobody knows how: back to where it was decided)
	if chooses >= 0 and n > chooses and way == "":
		n = chooses
	if n <= chooses:
		way = ""
	while str(all[n].get("if", way)) != way:
		n += 1
	var row := {"state": "taken", "progress": 0}
	var p: Variant = raw.get("progress", 0)
	if GameUnderworld._whole(p):
		row["progress"] = clampi(int(p), 0, need(all[n]) - 1)
	if n > 0:
		row["step"] = n
	if way != "":
		row["pick"] = way
	return row


static func validate() -> Array:
	var bad: Array = []
	var dat := _dat()
	var folk: Dictionary = dat["folk"]
	for id in dat["errands"]:
		var e: Dictionary = dat["errands"][id]
		if not e.has("steps"):
			continue
		var tag := "under_hold.json: the errand %s" % id
		var ways: Array = []
		var steps: Array = e["steps"]
		for i in steps.size():
			var s: Dictionary = steps[i]
			var kind := str(s.get("kind", ""))
			if kind not in KINDS:
				bad.append("%s has a step of an unknown kind" % tag)
				continue
			if kind in WITH and (not folk.has(str(s.get("who", ""))) or not folk.has(str(s.get("from", s["who"])))):
				bad.append("%s has a step with nobody there is" % tag)
			if kind == "bring" and not GameMaterials.has(str(s.get("material", ""))):
				bad.append("%s asks for an unknown material" % tag)
			if kind == "carry" and str(s.get("item", "")) == "":
				bad.append("%s has nothing to carry" % tag)
			if kind == "carry" and not s.has("from") and i > 0 and str(steps[i - 1]["kind"]) == "go" and not steps[i - 1].has("say"):
				bad.append("%s does not say where what is carried came from" % tag)
			if kind == "go" and not dat["landmarks"].has(str(s.get("mark", ""))) and not (dat["caverns"].has(str(s.get("cavern", ""))) and dat["bands"].has(str(s.get("band", "")))):
				bad.append("%s leads to no place there is" % tag)
			if kind == "kill":
				var there: Array = []
				for l in dat["lands"]:
					there.append_array((dat["lands"][l]["foes"] as Array).map(func(x): return str(x["id"])))
				if (s.get("targets", []) as Array).is_empty() or not (s["targets"] as Array).all(func(t): return str(t) in there):
					bad.append("%s hunts something that is not below" % tag)
			if kind in ["kill", "go"] and (str(s.get("say", "")) == "" or s.has("choices")):
				bad.append("%s: a step out there says what is seen, and leaves no choice" % tag)
			if s.has("choices"):
				if not ways.is_empty():
					bad.append("%s leaves more than one choice" % tag)
				ways = (s["choices"] as Array).map(func(c): return str(c["id"]))
			if s.has("if") and str(s["if"]) not in ways:
				bad.append("%s has a step for a choice nobody makes" % tag)
		if steps.is_empty() or str(steps[-1].get("kind", "")) not in WITH or steps[-1].has("if"):
			bad.append("%s must end with a person, whatever was chosen" % tag)
		if (e["endings"] as Dictionary).keys() != (ways if not ways.is_empty() else ["end"]):
			bad.append("%s needs an ending for each choice" % tag)
		for w in e["endings"]:
			if str(e["endings"][w].get("thanks", "")) == "":
				bad.append("%s ends without a word" % tag)
		for a in e.get("after_any", []):
			if not dat["errands"].has(str(a)):
				bad.append("%s waits for an errand there is not" % tag)
	for r in dat["roads"]:
		var rd: Dictionary = dat["roads"][r]
		if (rd["ends"] as Array).size() != 2 or not (rd["ends"] as Array).all(func(w): return folk.has(str(w))) or not dat["errands"].get(str(rd["errand"]), {}).get("endings", {}).has(str(rd["ending"])):
			bad.append("under_hold.json: the road %s needs two people and an ending" % r)
	var h: Dictionary = dat["trade"]["hold"]
	for w in h["wares"]:
		if w.has("item"):
			if GameItems.item_def(str(w["item"])).is_empty():
				bad.append("under_hold.json: Stillglass sells the unknown %s" % w["item"])
		elif not GameMaterials.has(str(w["material"])) or int(w["qty"]) < 1 or float(w["gold"]) <= 0.0:
			bad.append("under_hold.json: Stillglass sells the unknown %s" % w["material"])
	for m in h["buys"]:
		if not GameMaterials.has(str(m)):
			bad.append("under_hold.json: Stillglass buys the unknown %s" % m)
	for w in h["wares"]:   # (nobody gets rich by carrying a thing across the hall)
		if w.has("material") and h["buys"].has(str(w["material"])):
			bad.append("under_hold.json: Stillglass buys and sells %s" % w["material"])
	return bad
