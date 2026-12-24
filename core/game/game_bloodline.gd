## The bloodline (roadmap items 70-79; data/dynasty/bloodline.json): the house's motto and crest (76), its traditions (78) and the
## portraits' frames and epitaphs (77), plus what the other bloodline modules share: the data, the text, the keyed dice, the one
## saved dictionary and the hooks GameDynasty calls. Marriage ties are GameMatches (70), kin of every sort GameKin (71-75) and
## debts and oaths GameDebts (79).
##
## Everything starts from a choice made on a screen, and every roll is on dice keyed on the dynasty seed (never the dynasty's
## own). `GameDynasty.bloodline` is saved only when not empty, and each hook returns before doing anything for a house that has
## none of it, so the autopilot, the golden scenarios and the replays play exactly as before.
class_name GameBloodline
extends RefCounted

const PATH := "res://data/dynasty/bloodline.json"
const KEYS := ["motto", "crest", "traditions", "ties", "kin", "hidden", "regent", "debt", "credit", "oath", "avengers", "drama"]

static var _cache: Dictionary = {}


static func data() -> Dictionary:
	if _cache.is_empty():
		_cache = GameData.load_json(PATH)
	return _cache


static func setting(key: String) -> Variant:
	return data()["settings"][key]


static func text(key: String, vals: Dictionary = {}) -> String:
	return GameText.fill(str(data()["text"][key]), vals)


## Dice keyed on the seed and `parts`, never the dynasty's own.
static func dice(d: GameDynasty, parts: Array) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = hash([d.seed_value, "bloodline"] + parts)
	return r


## A whole number from a [lo, hi] setting, on `r`.
static func span(r: RandomNumberGenerator, key: String) -> int:
	var s: Array = setting(key)
	return r.randi_range(int(s[0]), int(s[1]))


## Whether the house has any bloodline state at all: the hooks return at once when it has none.
static func active(d: GameDynasty) -> bool:
	return not d.bloodline.is_empty()


static func list(d: GameDynasty, key: String) -> Array:
	if typeof(d.bloodline.get(key)) != TYPE_ARRAY:
		d.bloodline[key] = []
	return d.bloodline[key]


## Drops an empty entry, so a house that undoes everything saves as before.
static func tidy(d: GameDynasty) -> void:
	for k in d.bloodline.keys():
		var v: Variant = d.bloodline[k]
		if (typeof(v) == TYPE_ARRAY or typeof(v) == TYPE_DICTIONARY) and v.is_empty():
			d.bloodline.erase(k)
		elif typeof(v) == TYPE_STRING and v == "":
			d.bloodline.erase(k)


# ---------------------------------------------------------------- hooks (called by GameDynasty)

## Each whole year the clock crosses: kin send gifts, wanderers come home, hidden heirs come to light, collectors and avengers call.
static func on_years(d: GameDynasty, years: float, msgs: Array) -> void:
	if not active(d) or years <= 0.0 or d.state != "life" or d.heir == null:
		return
	var end := d.world.year
	var first := int(floor(end - years)) + 1
	for y in range(first, int(floor(end)) + 1):
		GameKin.on_year(d, y, msgs)
		GameDebts.on_year(d, y, msgs)
		GameFamilyDrama.on_year(d, y, msgs)   # weddings, quarrels and slights (only once it has begun)
	GameDebts.after_years(d, msgs)   # the bank's reminders and what follows them, a step at a time


## The heir has died (the record is the one history keeps): the motto and oath are judged.
static func on_death(d: GameDynasty, rec: Dictionary, msgs: Array) -> void:
	if not active(d):
		return
	_judge_motto(d, rec, msgs)
	GameDebts.on_death(d, rec, msgs)


## The new heir `c` takes over from `parent`: the motto's gift, the traditions, the debt passes on.
static func on_succession(d: GameDynasty, parent: GameHeir, c: GameHeir, msgs: Array) -> void:
	if not active(d):
		return
	_motto_gift(d, c, msgs)
	_traditions_on_succession(d, parent, c, msgs)
	GameDebts.on_succession(d, c, msgs)
	GameKin.on_succession(d, c, msgs)
	GameFamilyDrama.on_succession(d, c, msgs)
	tidy(d)


# ---------------------------------------------------------------- motto and crest (76)

static func mottos() -> Array:
	return data()["mottos"]


static func motto(id: String) -> Dictionary:
	for m in mottos():
		if str(m["id"]) == id:
			return m
	return {}


static func motto_of(d: GameDynasty) -> Dictionary:
	return motto(str(d.bloodline.get("motto", "")))


## Chooses the motto, once for the whole house. Returns {ok, message}.
static func choose_motto(d: GameDynasty, id: String) -> Dictionary:
	if not motto_of(d).is_empty():
		return {"ok": false, "message": text("motto_taken")}
	var m := motto(id)
	if m.is_empty():
		return {"ok": false, "message": text("motto_taken")}
	d.bloodline["motto"] = id
	var line := text("motto_chosen", {"house": d.dynasty_name, "words": m["words"]})
	d._say(line)
	return {"ok": true, "message": line}


static func motto_line(d: GameDynasty) -> String:
	var m := motto_of(d)
	if m.is_empty():
		return text("motto_none")
	return text("motto_is", {"words": m["words"], "say": m["say"], "xp": GameText.num(int(setting("motto_xp")))})


## Whether the life in `rec` lived up to motto `m`.
static func kept_motto(d: GameDynasty, m: Dictionary, rec: Dictionary) -> bool:
	var need := float(m.get("min", 0))
	match str(m["deed"]):
		"legend":
			for b in d.slain_bosses:
				if int(d.slain_bosses[b]) == int(rec.get("gen", -1)):
					return true
			return false
		"old_age":
			return str(rec.get("cause", "")) == "old age"
		"children":
			return float((rec.get("children", []) as Array).size()) >= need
		"gold":
			return float(rec.get("gold", 0)) >= need
		"battles":
			return float(rec.get("battles_won", 0)) >= need
		"level":
			return float(rec.get("level", 0)) >= need
	return false


static func _judge_motto(d: GameDynasty, rec: Dictionary, msgs: Array) -> void:
	var m := motto_of(d)
	if m.is_empty() or not kept_motto(d, m, rec):
		return
	var who := str(rec.get("name", "")).get_slice(" ", 0)
	msgs.append(text("motto_kept", {"name": who, "words": m["words"]}))
	d._add_echo("motto", str(m["id"]), text("motto_echo", {"name": who, "words": m["words"]}), float(setting("motto_echo")))
	d.bloodline["motto_kept"] = int(rec.get("gen", d.gen))


static func _motto_gift(d: GameDynasty, c: GameHeir, msgs: Array) -> void:
	if int(d.bloodline.get("motto_kept", -1)) != d.gen - 1:
		return
	d.bloodline.erase("motto_kept")
	var xp := int(setting("motto_xp"))
	c.gain_xp(xp)
	msgs.append(text("motto_xp", {"name": c.name, "xp": GameText.num(xp)}))


static func crest_parts() -> Dictionary:
	return data()["crest"]


static func field(id: String) -> Dictionary:
	for f in crest_parts()["fields"]:
		if str(f["id"]) == id:
			return f
	return {}


## Chooses the crest (it may be changed: a crest is only how the house shows itself). Returns {ok, message}.
static func choose_crest(d: GameDynasty, shape: String, field_id: String, charge: String) -> Dictionary:
	var c := crest_parts()
	if shape not in c["shapes"] or field(field_id).is_empty() or charge not in c["charges"]:
		return {"ok": false, "message": text("crest_none")}
	d.bloodline["crest"] = {"shape": shape, "field": field_id, "charge": charge}
	var line := text("crest_chosen", {"house": d.dynasty_name, "crest": crest_line(d)})
	d._say(line)
	return {"ok": true, "message": line}


static func crest_of(d: GameDynasty) -> Dictionary:
	var c: Variant = d.bloodline.get("crest", {})
	return c if typeof(c) == TYPE_DICTIONARY else {}


static func crest_line(d: GameDynasty) -> String:
	var c := crest_of(d)
	if c.is_empty():
		return text("crest_none")
	return text("crest_is", {"shape": str(c["shape"]).capitalize(), "field": str(field(str(c["field"])).get("name", "")).to_lower(), "charge": c["charge"]})


# ---------------------------------------------------------------- traditions (78)

static func tradition_def(id: String) -> Dictionary:
	for t in data()["traditions"]:
		if str(t["id"]) == id:
			return t
	return {}


## The value of what tradition `t` tracks for a death record or a living heir.
static func _value_of(t: Dictionary, rec: Variant) -> String:
	var key := str(t["what"])
	if rec is GameHeir:
		var h: GameHeir = rec
		match key:
			"class":
				return h.class_id
			"race":
				return h.race_id
		return ""
	match key:
		"class":
			return str(rec.get("class_id", ""))
		"race":
			return str(rec.get("race_id", ""))
		"cause":
			return str(rec.get("cause", ""))
	return ""


static func _name_of(t: Dictionary, value: String) -> String:
	var n := value
	match str(t["what"]):
		"class":
			n = str(GameData.classes.get(value, {}).get("name", value))
		"race":
			n = str(GameData.races.get(value, {}).get("name", value))
	return str(t["name"]).format({"name": n})


## What the last `tradition_run` heirs share that the house could keep: [{id, value, name}]. Pure.
static func offers(d: GameDynasty) -> Array:
	var run := int(setting("tradition_run"))
	var recs: Array = d.history.slice(maxi(0, d.history.size() - run))
	var out: Array = []
	if recs.size() < run:
		return out
	for t in data()["traditions"]:
		var v := _value_of(t, recs[0])
		if v == "" or (t.has("value") and v != str(t["value"])):
			continue
		var same := true
		for r in recs:
			if _value_of(t, r) != v:
				same = false
		if same and kept(d, str(t["id"])).is_empty():
			out.append({"id": str(t["id"]), "value": v, "name": _name_of(t, v)})
	return out


static func traditions(d: GameDynasty) -> Array:
	return list(d, "traditions")


static func kept(d: GameDynasty, id: String) -> Dictionary:
	for t in d.bloodline.get("traditions", []):
		if str(t.get("id", "")) == id:
			return t
	return {}


## Keeps an offered tradition. Returns {ok, message}.
static func keep_tradition(d: GameDynasty, id: String) -> Dictionary:
	if not kept(d, id).is_empty():
		return {"ok": false, "message": text("tradition_already")}
	if (d.bloodline.get("traditions", []) as Array).size() >= int(setting("traditions_max")):
		return {"ok": false, "message": text("tradition_full")}
	for o in offers(d):
		if str(o["id"]) == id:
			traditions(d).append({"id": id, "value": o["value"], "name": o["name"], "gen": d.gen})
			var line := text("tradition_kept", {"house": d.dynasty_name, "name": o["name"]})
			d._say(line)
			return {"ok": true, "message": line}
	return {"ok": false, "message": text("tradition_full")}


## A tradition is honoured or broken as an heir is chosen: a class or race tradition by the new heir, a way of dying by the old.
static func _traditions_on_succession(d: GameDynasty, parent: GameHeir, c: GameHeir, msgs: Array) -> void:
	var rec: Dictionary = d.last_death if not d.last_death.is_empty() else {}
	var keep: Array = []
	for t in d.bloodline.get("traditions", []):
		var def := tradition_def(str(t.get("id", "")))
		if def.is_empty():
			continue
		var now := _value_of(def, rec) if str(def["what"]) == "cause" else _value_of(def, c)
		if now == str(t["value"]):
			for s in GameHeir.STATS:
				if s == _main_stat(c):
					c.training[s] = float(c.training.get(s, 0.0)) + float(setting("tradition_training"))
			msgs.append(text("tradition_honoured", {"name": c.name, "tradition": t["name"]}))
			keep.append(t)
		else:
			var held := int(float(c.gold) * float(setting("tradition_break_share")))
			c.gold -= held
			msgs.append(text("tradition_broken", {"name": c.name if str(def["what"]) != "cause" else parent.name, "tradition": t["name"], "gold": GameText.num(held)}))
	d.bloodline["traditions"] = keep


static func _main_stat(c: GameHeir) -> String:
	var best := "str"
	for s in GameHeir.STATS:
		if c.base_of(s) > c.base_of(best):
			best = s
	return best


# ---------------------------------------------------------------- portraits (77)

## A portrait's frame, epitaph and trophy, from what the record (or the living heir, `n.living`) already holds. Pure.
static func portrait_extras(d: GameDynasty, n: Dictionary) -> Dictionary:
	var p: Dictionary = data()["portrait"]
	var cause := str(n.get("cause", ""))
	var frame := "living" if bool(n.get("living", false)) else str(p["frames"].get(cause, p["frames"]["default"]))
	var epitaph := text("portrait_epitaph_living")
	if not bool(n.get("living", false)):
		if cause == "old age":
			epitaph = text("portrait_epitaph_old")
		elif cause == "slain in battle":
			epitaph = text("portrait_epitaph_slain", {"foe": _killer_of(d, int(n.get("gen", 0)))})
		else:
			epitaph = text("portrait_epitaph_other", {"cause": d._cause_text(cause) if cause != "" else "?"})
	var trophy := ""
	var gen := int(n.get("gen", 0))
	for b in d.slain_bosses:
		if int(d.slain_bosses[b]) == gen:
			trophy = text("portrait_trophy", {"what": d._creature_name(str(b))})
			break
	if trophy == "":
		var kills: Dictionary = n.get("kills", {})
		var best := ""
		for k in kills:
			if best == "" or int(kills[k]) > int(kills[best]) or (int(kills[k]) == int(kills[best]) and str(k) < best):
				best = str(k)
		if best != "":
			trophy = text("portrait_trophy", {"what": d._creature_name(best)})
	return {"frame": frame, "frame_color": str(p["frame_colors"][frame]), "epitaph": epitaph, "trophy": trophy}


## The foe the echoes remember slaying the heir of generation `gen`, or the last killer, or "a foe".
static func _killer_of(d: GameDynasty, gen: int) -> String:
	for e in d.echoes:
		if str(e.get("kind", "")) == "slayer" and int(e.get("gen", -1)) == gen:
			return d._creature_name(str(e["key"]))
	if gen == d.gen and d.killer_id != "":
		return d._creature_name(d.killer_id)
	return "a foe"


# ---------------------------------------------------------------- saving

## The saved bloodline made safe: only the known keys, each of the right type; the modules clean their own entries.
static func load_state(v: Variant) -> Dictionary:
	var out: Dictionary = {}
	if typeof(v) != TYPE_DICTIONARY:
		return out
	if typeof(v.get("motto")) == TYPE_STRING and not motto(v["motto"]).is_empty():
		out["motto"] = v["motto"]
	if typeof(v.get("motto_kept")) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(v["motto_kept"])):
		out["motto_kept"] = int(v["motto_kept"])
	var c: Variant = v.get("crest")
	if typeof(c) == TYPE_DICTIONARY and str(c.get("shape", "")) in crest_parts()["shapes"] and not field(str(c.get("field", ""))).is_empty() and str(c.get("charge", "")) in crest_parts()["charges"]:
		out["crest"] = {"shape": str(c["shape"]), "field": str(c["field"]), "charge": str(c["charge"])}
	var ts: Array = []
	if typeof(v.get("traditions")) == TYPE_ARRAY:
		for t in v["traditions"]:
			if typeof(t) == TYPE_DICTIONARY and not tradition_def(str(t.get("id", ""))).is_empty() and typeof(t.get("value")) == TYPE_STRING:
				ts.append({"id": str(t["id"]), "value": str(t["value"]), "name": str(t.get("name", "")), "gen": _int(t.get("gen"), 1)})
	if not ts.is_empty():
		out["traditions"] = ts.slice(0, int(setting("traditions_max")))
	GameMatches.load_into(v, out)
	GameKin.load_into(v, out)
	GameDebts.load_into(v, out)
	GameFamilyDrama.load_into(v, out)
	return out


static func _int(v: Variant, fallback: int) -> int:
	if typeof(v) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(v)):
		return int(v)
	return fallback


static func _num(v: Variant, fallback: float) -> float:
	if typeof(v) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(v)):
		return float(v)
	return fallback


# ---------------------------------------------------------------- data check

static func validate() -> Array:
	var out: Array = []
	var d := data()
	for k in ["settings", "mottos", "crest", "traditions", "oaths", "portrait", "text"]:
		if not d.has(k):
			out.append("bloodline.json has no %s" % k)
	if not out.is_empty():
		return out
	for k in ["dowry_gold", "match_debt_gold", "gift_gold", "wanderer_gift_gold", "hidden_after_gens", "regent_cut", "regent_years"]:
		var s: Variant = d["settings"].get(k)
		if typeof(s) != TYPE_ARRAY or s.size() != 2 or float(s[0]) > float(s[1]):
			out.append("bloodline setting %s must be [lo, hi]" % k)
	for k in ["match_house_chance", "match_rival_share", "match_debt_chance", "helper_chance", "wanderer_chance", "helper_yearly", "twin_yearly", "wanderer_return_yearly", "hidden_chance", "twin_chance", "regent_usurp_chance", "tradition_break_share", "collector_share", "collector_yearly", "avenger_yearly", "avenger_hp_share", "loan_interest"]:
		var x := float(d["settings"].get(k, -1))
		if x < 0.0 or x > 1.0:
			out.append("bloodline setting %s must be 0 to 1" % k)
	if float(d["settings"]["helper_chance"]) + float(d["settings"]["wanderer_chance"]) > 1.0:
		out.append("helper_chance and wanderer_chance together must not pass 1")
	var seen := {}
	for m in d["mottos"]:
		if seen.has(m.get("id")) or str(m.get("deed", "")) not in ["legend", "old_age", "children", "gold", "battles", "level"]:
			out.append("motto %s: a repeated id or an unknown deed" % str(m.get("id")))
		seen[m.get("id")] = true
	for t in d["traditions"]:
		if str(t.get("what", "")) not in ["class", "race", "cause"] or not str(t.get("name", "")).length():
			out.append("tradition %s: unknown 'what' or no name" % str(t.get("id")))
	for o in d["oaths"]:
		if str(o.get("what", "")) not in ["legend", "family", "level"]:
			out.append("oath %s: unknown 'what'" % str(o.get("id")))
	for f in d["portrait"]["frames"].values():
		if not d["portrait"]["frame_colors"].has(f):
			out.append("portrait frame %s has no colour" % str(f))
	if not d["portrait"]["frame_colors"].has("living"):
		out.append("portrait frame_colors needs 'living'")
	for k in ["loan_base", "loan_min", "loan_worth_share", "loan_kept", "loan_broken", "loan_kept_max", "loan_harms_max", "loan_harm_points", "loan_due_years", "loan_grace_years", "loan_cap"]:
		if not GameLoad.is_num(d["settings"].get(k)) or float(d["settings"][k]) <= 0.0:
			return out + ["bloodline setting %s must be above 0" % k]
	if float(d["settings"]["loan_cap"]) < 1.0 or float(d["settings"]["loan_worth_share"]) >= 1.0:
		out.append("a loan's interest may not stop below the loan (loan_cap), nor a loan pass what the house owns (loan_worth_share)")
	if float(d["settings"]["loan_interest"]) <= float(GameEstate.data()["vault"]["interest"]):
		out.append("a loan must cost more than the vault pays, or borrowing would be free gold")
	if d["settings"]["loan_shares"].is_empty() or d["settings"]["loan_shares"].any(func(x): return float(x) <= 0.0 or float(x) > 1.0):
		out.append("loan_shares must each be above 0 and at most 1")
	if not GameFactions.has(d["settings"].get("loan_faction")):
		out.append("loan_faction must be a faction")
	return out
