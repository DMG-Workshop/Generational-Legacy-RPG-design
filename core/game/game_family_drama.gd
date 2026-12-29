## Family drama (roadmap items 70 and 71; data/dynasty/drama.json): three things that grow out of the family.
##   - **Feuds** with the rival houses (GameRivals): a broken promise, a killing, a raid or an insult begins one, with a name. It passes
##     from heir to heir, holds that house's feeling at `feud_top` or worse (so GameRaids.rival_chance finds it ready to raid) and refuses
##     gifts, until it is paid, a marriage joins the houses, enough raids are beaten, or it is forgotten (`feud_fade_gens` generations with
##     no new wrong). There is no second score: the feeling is GameRivals.relation. `in_feud` is what other modules ask.
##   - **Matches**: a grown child at home may be promised to a rival house or a faction's family for a dowry, an alliance or peace. They
##     wed a year later, live there and give up their claim. The child may be against it; breaking the promise costs gold and good will.
##     **Only ever adults**: `marry_age` is the game's own marrying age and never under ADULT, and a child whose birth is not known is a
##     child.
##   - **Who inherits** is GameHeirship's, which stands on all of this and keeps its part in the same state.
##   - **Brothers and sisters**: each pair of children has a bond (-100 to 100), a pure figure of the seed and the two plus what has
##     happened since. It brings quarrels, partings and closeness, and decides who stands by the next heir (GameKin.note_siblings).
## Now and then (`matter_yearly`, then `matter_rest_years` of peace) a question is put to the heir on the Bloodline panel; unanswered, time
## answers it.
##
## It starts with the first marriage the player chooses (`begin`, from the mate panel) in a house of family_gen RULES_GEN or later, so
## the autopilot, the golden scenarios and the replays never meet it. Every roll is on keyed dice. All of it is
## `GameDynasty.bloodline.drama`.
class_name GameFamilyDrama
extends RefCounted

const PATH := "res://data/dynasty/drama.json"
const RULES_GEN := 3   # the family_gen (GameKin.FAMILY_GEN) from which there is any of this
const ADULT := 18      # nobody younger is matched, or sent from home, whatever the data says of their race
const CAUSES := ["promise", "killing", "raid", "insult"]
const HEARTS := ["glad", "content", "resent"]
const TERMS := ["dowry", "alliance", "peace"]
const EFFECTS := ["gold", "bond", "train", "strain", "favour", "leave", "feel", "feud", "heed", "pledge", "contest"]
const CHILD_EFFECTS := ["bond", "train", "favour", "leave"]   # what only a matter about two children can have
const CLAIM_EFFECTS := ["heed", "pledge", "contest"]          # and only one about who inherits (GameHeirship)

static var _cache: Dictionary = {}


static func data() -> Dictionary:
	if _cache.is_empty():
		_cache = GameData.load_json(PATH)
	return _cache


static func setting(key: String) -> float:
	return float(data()["settings"][key])


static func text(key: String, vals: Dictionary = {}) -> String:
	return str(data()["text"][key]).format(vals)


static func _dice(d: GameDynasty, parts: Array) -> RandomNumberGenerator:
	return GameBloodline.dice(d, ["drama"] + parts)


## A gold figure of the data as this generation pays it.
static func _gold(d: GameDynasty, n: float) -> int:
	return int(round(n * GameData.enemy_scale(d.gen)))


static func _year(d: GameDynasty) -> int:
	return int(floor(d.world.year))


static func _tell(d: GameDynasty, line: String, out: Array) -> void:
	if line != "":
		out.append(line)
		d._say(line)


static func _no(why: String) -> Dictionary:
	return {"ok": false, "message": why}


# ---------------------------------------------------------------- the state

## Whether the house has begun to live by any of this.
static func on(d: GameDynasty) -> bool:
	return d.bloodline.has("drama")


## A marriage the player chose has been made (the mate panel, after found_family): from here on the children's years are counted.
static func begin(d: GameDynasty) -> void:
	if d.family_gen < RULES_GEN or d.heir == null:
		return
	if not on(d):
		d.bloodline["drama"] = {"open": true, "since": _year(d)}
	note_children(d)


static func _state(d: GameDynasty) -> Dictionary:
	return d.bloodline.get("drama", {})


static func _list(d: GameDynasty, key: String) -> Array:
	return _state(d).get(key, [])


static func _add(d: GameDynasty, key: String, row: Dictionary) -> void:
	var s := _state(d)
	if not s.has(key):
		s[key] = []
	(s[key] as Array).append(row)


static func _drop(d: GameDynasty, key: String, row: Dictionary) -> void:
	_list(d, key).erase(row)
	if _list(d, key).is_empty():
		_state(d).erase(key)


static func _row(d: GameDynasty, key: String, field: String, value: Variant) -> Dictionary:
	for r in _list(d, key):
		if r[field] == value:
			return r
	return {}


# ---------------------------------------------------------------- the children

## Children not yet counted are counted as born now (a foundling too: nobody knows their age, so they are taken for a babe).
static func note_children(d: GameDynasty) -> void:
	if not on(d) or d.heir == null:
		return
	for c in d.heir.children:
		if _row(d, "kids", "id", c.id).is_empty():
			_add(d, "kids", {"id": c.id, "born": int(ceil(d.world.year))})


## A child's age in whole years, never more than it is, or -1 when their birth is not known. No child is older than their parent's grown
## years, whatever a damaged save says.
static func age_of(d: GameDynasty, c: GameHeir) -> int:
	var k := _row(d, "kids", "id", c.id)
	if k.is_empty() or d.heir == null:
		return -1
	var age := _year(d) - int(k["born"])
	if not GameCreative.ageless(d):
		age = mini(age, int(floor(d.heir.age - d.heir.adult_age())))
	return maxi(0, age)


## The age from which `c` may be promised: the age their people may marry at (GameHeir.family_min_age), never under ADULT.
static func marry_age(c: GameHeir) -> int:
	return maxi(ADULT, int(ceil(c.family_min_age())))


static func is_grown(d: GameDynasty, c: GameHeir) -> bool:
	return age_of(d, c) >= maxi(ADULT, int(ceil(c.adult_age())))


static func child(d: GameDynasty, id: int) -> GameHeir:
	if d.heir != null:
		for c in d.heir.children:
			if c.id == id:
				return c
	return null


static func _home(d: GameDynasty, id: int) -> GameHeir:
	return child(d, id) if _row(d, "gone", "id", id).is_empty() else null


## The heir's children still at home: neither wed away nor gone.
static func at_home(d: GameDynasty) -> Array:
	return d.heir.children.filter(func(c): return _row(d, "gone", "id", c.id).is_empty()) if d.heir != null else []


## Who may be chosen as the next heir (GameDynasty._die): a child who gave up their claim is not, unless nobody else is left.
static func candidates(d: GameDynasty, kids: Array) -> Array:
	if not _state(d).has("gone"):
		return kids
	var left := kids.filter(func(c): return _row(d, "gone", "id", c.id).is_empty())
	return left if not left.is_empty() else kids


## Whether the house can spare child `c`: another must be left at home who is not promised.
static func _spare(d: GameDynasty, c: GameHeir) -> bool:
	return at_home(d).any(func(x): return x != c and _row(d, "matches", "id", x.id).is_empty())


# ---------------------------------------------------------------- feuds

## Whether rival house `id` (GameRivals.ids) is in a feud with the family.
static func in_feud(d: GameDynasty, id: String) -> bool:
	return not feud(d, id).is_empty()


## The feud with rival house `id`: {rival, name, cause, by, gen (it began), last (its latest wrong), wins}, or {}.
static func feud(d: GameDynasty, id: String) -> Dictionary:
	return _row(d, "feuds", "rival", id)


static func feuds(d: GameDynasty) -> Array:
	return _list(d, "feuds")


## Begins a feud, or gives an old one a new wrong. Returns the line to tell.
static func begin_feud(d: GameDynasty, id: String, cause: String) -> String:
	if not on(d) or id not in GameRivals.ids() or cause not in CAUSES:
		return ""
	var f := feud(d, id)
	if not f.is_empty():
		f["last"] = d.gen
		return text("feud_again", {"name": GameText.cap_first(str(f["name"]))})
	var ties: Array = d.bloodline.get("ties", [])   # a marriage between the houses is forgotten with the good will
	for i in range(ties.size() - 1, -1, -1):
		if str(ties[i]["kind"]) == "rival" and str(ties[i]["id"]) == id:
			ties.remove_at(i)
	if ties.is_empty():
		d.bloodline.erase("ties")
	GameRivals.shift(d, id, mini(0, int(setting("feud_top")) - GameRivals.relation(d, id)))
	var names: Array = data()["feud_names"][cause]
	var r := _dice(d, ["feud", id, d.gen, cause])
	var name := str(names[r.randi() % names.size()]).format({"surname": GameRivals.surname(d, id)})
	_add(d, "feuds", {"rival": id, "name": name, "cause": cause, "by": d.heir.name, "gen": d.gen, "last": d.gen, "wins": 0})
	for p in pairs(d):   # a common enemy draws the children together
		_shift_bond(d, p[0], p[1], int(setting("feud_bond")))
	return text("feud_begins", {"us": d.dynasty_name, "house": GameRivals.house_name(d, id), "name": name})


## Ends a feud (`how`: paid, marriage, victory or time) and mends the house's feeling to `feud_ended_feel`. Returns the line to tell.
static func end_feud(d: GameDynasty, id: String, how: String, gold: int = 0) -> String:
	var f := feud(d, id)
	if f.is_empty():
		return ""
	_drop(d, "feuds", f)
	GameRivals.shift(d, id, maxi(0, int(setting("feud_ended_feel")) - GameRivals.relation(d, id)))
	return text("end_" + how, {"us": d.dynasty_name, "heir": d.heir.name, "house": GameRivals.house_name(d, id), "name": f["name"], "gold": GameText.num(gold)})


static func pay_cost(d: GameDynasty) -> int:
	return _gold(d, setting("feud_pay_gold"))


static func pay_error(d: GameDynasty, id: String) -> String:
	if not in_feud(d, id) or d.state != "life":
		return text("feud_not")
	return text("poor", {"gold": GameText.num(pay_cost(d))}) if d.heir.gold < pay_cost(d) else ""


## Pays the feud off. Returns {ok, message}.
static func pay_feud(d: GameDynasty, id: String) -> Dictionary:
	var why := pay_error(d, id)
	if why != "":
		return _no(why)
	var gold := pay_cost(d)
	d.heir.gold -= gold
	var line := end_feud(d, id, "paid", gold)
	d._say(line)
	return {"ok": true, "message": line}


## What a feud does to a house's feeling (GameRivals.relation asks): it is never better than `feud_top`.
static func cap_feeling(d: GameDynasty, id: String, n: int) -> int:
	return mini(n, int(setting("feud_top"))) if in_feud(d, id) else n


## Beating a house in a feud to a notice pays the more for it (GameRivals.beat_quest).
static func notice_mult(d: GameDynasty, id: String) -> float:
	return setting("feud_notice_mult") if in_feud(d, id) else 1.0


## The words for a feud on the panel.
static func feud_line(d: GameDynasty, f: Dictionary) -> String:
	var left := maxi(1, int(f["last"]) + int(setting("feud_fade_gens")) - d.gen)
	return " ".join([text("feud_line", {"name": GameText.cap_first(str(f["name"])), "house": GameRivals.house_name(d, str(f["rival"])), "cause": text("cause_" + str(f["cause"])), "by": f["by"], "gen": GameText.num(int(f["gen"]))}),
		text("feud_wins", {"n": GameText.num(int(f["wins"])), "of": GameText.num(int(setting("feud_wins")))}),
		text("feud_fades_one" if left == 1 else "feud_fades", {"n": GameText.num(left)})])


## A rival house's raid is over (GameRaids.defend): beaten off, it counts toward ending a feud; got in, it is a new wrong, or a question
## for the heir. Returns the lines to tell.
static func after_raid(d: GameDynasty, id: String, held: bool) -> Array:
	if not on(d) or id not in GameRivals.ids():
		return []
	var f := feud(d, id)
	if held:
		return [] if f.is_empty() else [_win(d, id)]
	if not f.is_empty():
		return [begin_feud(d, id, "raid")]
	_bring(d, {"id": "raided", "rival": id}, _year(d))
	return [_comes(d)]


static func _win(d: GameDynasty, id: String) -> String:
	var f := feud(d, id)
	f["wins"] = int(f["wins"]) + 1
	if int(f["wins"]) >= int(setting("feud_wins")):
		return end_feud(d, id, "victory")
	return text("feud_win", {"house": GameRivals.house_name(d, id), "name": f["name"]})


## The heir rides out against the raiders of `id` (GameEvents): the fight that follows is remembered until it ends.
static func ride_out(d: GameDynasty, id: String) -> void:
	if on(d) and id in GameRivals.ids():
		_state(d)["riders"] = id


## A fight has ended (GameDynasty.finish_battle); nothing unless it was against a rival house's riders. Won, it counts in a feud, or the
## blood spilled may begin one.
static func after_fight(d: GameDynasty, result: String, msgs: Array) -> void:
	if not _state(d).has("riders"):
		return
	var id := str(_state(d)["riders"])
	_state(d).erase("riders")
	if result != "victory" or d.state != "life":
		return
	if in_feud(d, id):
		_tell(d, _win(d, id), msgs)
	elif _dice(d, ["killing", id, _year(d)]).randf() < setting("feud_kill_chance"):
		_tell(d, begin_feud(d, id, "killing"), msgs)


# ---------------------------------------------------------------- brothers and sisters

## Every two children at home, in birth order.
static func pairs(d: GameDynasty) -> Array:
	var kids := at_home(d)
	var out: Array = []
	for i in kids.size():
		for j in range(i + 1, kids.size()):
			out.append([kids[i], kids[j]])
	return out


## How two of the heir's children get on, -100 (bitter) to 100 (close): a figure of their own from the seed, worse the more one outshines
## the other, better for twins, and what has happened since.
static func bond(d: GameDynasty, a: GameHeir, b: GameHeir) -> int:
	if a.id > b.id:
		return bond(d, b, a)
	var spread := int(setting("bond_spread"))
	var n := float(_dice(d, ["bond", a.id, b.id]).randi_range(-spread, spread))
	n -= minf(setting("bond_gap_max"), absf(GameHall.score(a) - GameHall.score(b)) * setting("bond_gap"))
	if GameKin.twin_of(d, d.heir, a) == b:
		n += setting("bond_twin")
	for r in _list(d, "bonds"):
		if int(r["a"]) == a.id and int(r["b"]) == b.id:
			n += float(r["n"])
	return clampi(int(round(n)), -100, 100)


static func bond_word(d: GameDynasty, a: GameHeir, b: GameHeir) -> String:
	var n := bond(d, a, b)
	if n <= int(setting("bond_bitter")):
		return text("bond_bitter")
	if n <= int(setting("bond_jealous")):
		return text("bond_jealous")
	return text("bond_close") if n >= int(setting("bond_close")) else text("bond_even")


static func _shift_bond(d: GameDynasty, a: GameHeir, b: GameHeir, by: int) -> void:
	var lo := mini(a.id, b.id)
	var hi := maxi(a.id, b.id)
	for r in _list(d, "bonds"):
		if int(r["a"]) == lo and int(r["b"]) == hi:
			r["n"] = clampi(int(r["n"]) + by, -200, 200)
			return
	_add(d, "bonds", {"a": lo, "b": hi, "n": by})


## The child named heir, or null.
static func favoured(d: GameDynasty) -> GameHeir:
	var f: Dictionary = _state(d).get("favour", {})
	return _home(d, int(f["id"])) if not f.is_empty() else null


static func name_error(d: GameDynasty, c: GameHeir) -> String:
	if not on(d) or d.state != "life" or c == null or c not in at_home(d) or not _row(d, "matches", "id", c.id).is_empty():
		return text("named_no")
	var f: Dictionary = _state(d).get("favour", {})
	if favoured(d) == c:
		return text("named_already", {"name": c.name})
	return text("named_wait") if not f.is_empty() and int(f["year"]) == _year(d) else ""


## Names `c` the heir: the brothers and sisters close to them are glad, the others grow jealous. Returns {ok, message}.
static func name_heir(d: GameDynasty, c: GameHeir) -> Dictionary:
	var why := name_error(d, c)
	if why != "":
		return _no(why)
	_favour(d, c)
	var line := text("named", {"heir": d.heir.name, "name": c.name})
	d._say(line)
	return {"ok": true, "message": line}


static func _favour(d: GameDynasty, c: GameHeir) -> void:
	var before := favoured(d)
	if before == c:
		return
	for x in at_home(d):
		if x != c:
			_shift_bond(d, c, x, int(setting("favour_lost" if x == before else ("favour_warm" if bond(d, c, x) >= 0 else "favour_cool"))))
	_state(d)["favour"] = {"id": c.id, "year": _year(d)}


static func sit_cost(d: GameDynasty) -> int:
	return _gold(d, setting("sit_gold"))


## `paid` leaves the gold out: a feast in the family's own dining hall comes from the stores (GameRooms).
static func sit_error(d: GameDynasty, paid: bool = false) -> String:
	if not on(d) or d.state != "life" or at_home(d).size() < 2:
		return text("sit_none")
	var again := int(_state(d).get("sat", -1000000)) + int(setting("sit_rest_years"))
	if _year(d) < again:
		return text("sit_wait", {"year": GameText.num(again)})
	return text("poor", {"gold": GameText.num(sit_cost(d))}) if not paid and d.heir.gold < sit_cost(d) else ""


## The children at one table (whoever set it): every bond is a little better, and it is not done again for some years.
static func sit_together(d: GameDynasty) -> void:
	for p in pairs(d):
		_shift_bond(d, p[0], p[1], int(setting("sit_bond")))
	_state(d)["sat"] = _year(d)


## Brings the children to one table: every bond is a little better. Returns {ok, message}.
static func sit_down(d: GameDynasty) -> Dictionary:
	var why := sit_error(d)
	if why != "":
		return _no(why)
	d.heir.gold -= sit_cost(d)
	sit_together(d)
	var line := text("sit_done", {"heir": d.heir.name})
	d._say(line)
	return {"ok": true, "message": line}


## How a child `c` not chosen takes the choice of `heir_c` (GameKin.note_siblings asks): "helper" when close to them, "against" when
## jealous of them or when they had been named heir themselves, "promised" when their own wedding is near (on_succession keeps it), "" when it is as it was before any of this.
static func takes_it(d: GameDynasty, c: GameHeir, heir_c: GameHeir) -> String:
	if not on(d) or _row(d, "kids", "id", c.id).is_empty() or _row(d, "kids", "id", heir_c.id).is_empty():
		return ""
	if not _row(d, "matches", "id", c.id).is_empty():
		return "promised"
	if favoured(d) == c:
		return "against"
	var n := bond(d, c, heir_c) + GameEstate.will_bond(d, c, heir_c)   # (and what the will leaves them by name)
	if n >= int(setting("bond_close")):
		return "helper"
	return "against" if n <= int(setting("bond_bitter")) else ""


# ---------------------------------------------------------------- matches

## Why no match can be sought for `c` now, "" when it can.
static func match_error(d: GameDynasty, c: GameHeir) -> String:
	if d.state != "life" or d.heir == null or not on(d):
		return text("match_mourning")
	if c == null or c not in at_home(d):
		return text("match_gone", {"name": c.name if c != null else ""})
	if age_of(d, c) < 0:
		return text("match_unknown", {"name": c.name})
	if age_of(d, c) < marry_age(c):
		return text("match_young", {"name": c.name, "age": GameText.num(marry_age(c))})
	if not _row(d, "matches", "id", c.id).is_empty():
		return text("match_promised", {"name": c.name})
	return "" if _spare(d, c) else text("match_last")


## The houses that would take `c`, a child who may be matched: every rival house and one faction's family, each a grown match, as
## [{kind, house, name, terms, gold, heart}]. Pure: a figure of the seed, the child and the house.
static func offers(d: GameDynasty, c: GameHeir) -> Array:
	var out: Array = []
	if match_error(d, c) != "":
		return out
	var houses: Array = GameRivals.ids().map(func(id): return ["rival", id])
	var facs := GameFactions.ids()
	facs.sort()
	if not facs.is_empty():
		houses.append(["faction", str(facs[_dice(d, ["suitor", c.id]).randi() % facs.size()])])
	for h in houses:
		var kind := str(h[0])
		var id := str(h[1])
		var r := _dice(d, ["offer", c.id, kind, id])
		var enemy := kind == "rival" and GameRivals.relation(d, id) <= int(GameRivals.setting("raid_below"))
		var terms := "dowry" if r.randf() < setting("terms_dowry_share") and kind == "rival" else "alliance"
		var gold := 0
		var span: Array = data()["settings"]["dowry_gold"]
		var purse := _gold(d, float(r.randi_range(int(span[0]), int(span[1]))))
		if enemy:
			terms = "peace"
		elif terms == "dowry":
			gold = purse
		var roll := r.randf()
		var resent := setting("heart_resent") + (setting("heart_resent_enemy") if enemy else 0.0)
		var heart := "resent" if roll < resent else ("glad" if roll >= 1.0 - setting("heart_glad") else "content")
		out.append({"kind": kind, "house": id, "name": _house_name(d, kind, id), "terms": terms, "gold": gold, "heart": heart})
	return out


static func _house_name(d: GameDynasty, kind: String, id: String) -> String:
	return GameRivals.house_name(d, id) if kind == "rival" else GameFactions.name_of(id)


static func offer_line(c: GameHeir, o: Dictionary) -> String:
	return text("offer", {"house": GameText.cap_first(str(o["name"])), "terms": text("terms_" + str(o["terms"]), {"gold": GameText.num(int(o["gold"]))}), "heart": text("ask_" + str(o["heart"]), {"name": c.name})})


## Promises `c` to a house that offers. Returns {ok, message}.
static func agree(d: GameDynasty, c: GameHeir, kind: String, house: String) -> Dictionary:
	var why := match_error(d, c)
	if why != "":
		return _no(why)
	for o in offers(d, c):
		if o["kind"] != kind or o["house"] != house:
			continue
		var year := _year(d) + int(setting("wed_after_years"))
		_add(d, "matches", {"id": c.id, "kind": kind, "house": house, "terms": o["terms"], "gold": o["gold"], "heart": o["heart"], "year": year})
		if favoured(d) == c:
			_state(d).erase("favour")
		var line := text("agreed_" + str(o["heart"]), {"heir": d.heir.name, "name": c.name, "house": o["name"], "year": GameText.num(year)})
		d._say(line)
		return {"ok": true, "message": line}
	return _no(text("match_no_offer"))


## The promises made: [{id, name, kind, house, house_name, terms, gold, heart, year}].
static func matches(d: GameDynasty) -> Array:
	var out: Array = []
	for m in _list(d, "matches"):
		var c := child(d, int(m["id"]))
		if c != null:
			out.append(m.merged({"name": c.name, "house_name": _house_name(d, str(m["kind"]), str(m["house"]))}))
	return out


## The children in lines for the panel: their age, who is named heir, who is promised, and who has gone.
static func child_lines(d: GameDynasty) -> Array:
	var out: Array = []
	for c in d.heir.children:
		var g := _row(d, "gone", "id", c.id)
		if not g.is_empty():
			out.append(text("child_wed" if g["why"] == "wed" else "child_left", {"name": c.name, "house": g["house"]}))
			continue
		var age := age_of(d, c)
		var bits: Array = [text("child_line" if age >= 0 else "child_line_unknown", {"name": c.name, "age": GameText.num(age)})]
		if favoured(d) == c:
			bits.append(text("child_named"))
		for m in matches(d):
			if int(m["id"]) == c.id:
				bits.append(text("child_promised", {"house": m["house_name"], "year": GameText.num(int(m["year"])), "heart": text("heart_" + str(m["heart"]))}))
		out.append("; ".join(bits))
	return out


static func hear_cost(d: GameDynasty) -> int:
	return _gold(d, setting("hear_gold"))


static func hear_error(d: GameDynasty, c: GameHeir) -> String:
	var m := _row(d, "matches", "id", c.id) if c != null else {}
	if m.is_empty() or str(m["heart"]) != "resent" or d.state != "life":
		return text("hear_no")
	return text("poor", {"gold": GameText.num(hear_cost(d))}) if d.heir.gold < hear_cost(d) else ""


## Hears out a child promised against their wishes: they come to terms with it. Returns {ok, message}.
static func hear(d: GameDynasty, c: GameHeir) -> Dictionary:
	var why := hear_error(d, c)
	if why != "":
		return _no(why)
	d.heir.gold -= hear_cost(d)
	_row(d, "matches", "id", c.id)["heart"] = "content"
	var line := text("heard", {"heir": d.heir.name, "name": c.name})
	d._say(line)
	return {"ok": true, "message": line}


## What breaking a promise costs now, never more than the heir has.
static func break_cost(d: GameDynasty) -> int:
	return mini(d.heir.gold, maxi(_gold(d, setting("break_gold_min")), int(float(d.heir.gold) * setting("break_gold_share"))))


## Breaks the promise made for `c`: gold, and a feud with a rival house or a faction's displeasure. Returns {ok, message}.
static func break_match(d: GameDynasty, c: GameHeir) -> Dictionary:
	var m := _row(d, "matches", "id", c.id) if c != null else {}
	if m.is_empty() or d.state != "life":
		return _no(text("match_no_offer"))
	var gold := break_cost(d)
	d.heir.gold -= gold
	_drop(d, "matches", m)
	var out: Array = []
	_tell(d, text("broken", {"heir": d.heir.name, "house": _house_name(d, str(m["kind"]), str(m["house"])), "name": c.name, "gold": GameText.num(gold)}), out)
	_tell(d, _wrong(d, m), out)
	return {"ok": true, "message": " ".join(out)}


## A promise in ruins: the house wronged takes it as it does.
static func _wrong(d: GameDynasty, m: Dictionary) -> String:
	if str(m["kind"]) == "rival":
		return begin_feud(d, str(m["house"]), "promise")
	GameMatches.add_tie(d, "faction", str(m["house"]), true)
	return ""


static func _leave(d: GameDynasty, c: GameHeir, why: String, house: String = "") -> void:
	_add(d, "gone", {"id": c.id, "why": why, "house": house})
	GameEstate.child_left(d, c)   # (what the will left them by name stays with the house)
	if favoured(d) == null:
		_state(d).erase("favour")


static func _kin(d: GameDynasty, c: GameHeir, role: String) -> void:
	var kin := GameBloodline.list(d, "kin")
	kin.append({"name": c.full_name(), "race_id": c.race_id, "class_id": c.class_id, "gen": d.gen, "role": role})
	while kin.size() > int(GameBloodline.setting("kin_max")):
		kin.pop_front()


static func _grudge(d: GameDynasty, c: GameHeir) -> void:
	if d.rivals.size() < int(GameHall.setting("rival_max")):
		d.rivals.append({"name": c.full_name(), "race_id": c.race_id, "class_id": c.class_id, "gen": d.gen, "grudge": GameHall.setting("grudge_base")})


## The wedding day of promise `m`. One still against it may be gone that morning.
static func _wed(d: GameDynasty, m: Dictionary, out: Array, may_flee: bool = true) -> void:
	_drop(d, "matches", m)
	var c := _home(d, int(m["id"])) if may_flee else _wed_child(d, int(m["id"]))
	if c == null:
		return
	var house := _house_name(d, str(m["kind"]), str(m["house"]))
	if may_flee and str(m["heart"]) == "resent" and _dice(d, ["flee", c.id]).randf() < setting("flee_chance"):
		_leave(d, c, "left")
		_kin(d, c, "wanderer")
		_tell(d, text("fled", {"name": c.name, "house": house}), out)
		_tell(d, _wrong(d, m), out)
		return
	_leave(d, c, "wed", house)
	d.heir.gold += int(m["gold"])
	_tell(d, text("wed_" + str(m["terms"]), {"name": c.name, "house": house, "gold": GameText.num(int(m["gold"]))}), out)
	if str(m["kind"]) == "rival":
		_tell(d, end_feud(d, str(m["house"]), "marriage"), out)
	if str(m["terms"]) == "dowry":
		GameRivals.shift(d, str(m["house"]), int(setting("dowry_feel")))
	else:
		GameMatches.add_tie(d, str(m["kind"]), str(m["house"]))
	if str(m["heart"]) == "glad":
		_kin(d, c, "helper")
		_tell(d, text("wed_glad", {"name": c.name}), out)
	elif str(m["heart"]) == "resent":
		_grudge(d, c)
		_tell(d, text("wed_resent", {"name": c.name}), out)


static func _wed_child(d: GameDynasty, id: int) -> GameHeir:
	for c in d.candidates:   # (during a succession the children are the dead heir's)
		if c.id == id:
			return c
	return null


# ---------------------------------------------------------------- matters: the questions put to the heir

static func matter_def(id: String) -> Dictionary:
	for m in data()["matters"]:
		if str(m["id"]) == id:
			return m
	return {}


## The question waiting: {id, title, text, until, choices: [{id, label, cost, why_not}]}, or {}.
static func matter(d: GameDynasty) -> Dictionary:
	var m: Dictionary = _state(d).get("matter", {})
	if m.is_empty() or d.state != "life" or not _stands(d, m):
		return {}
	var def := matter_def(str(m["id"]))
	var vals := _names(d, m)
	var out := {"id": str(m["id"]), "title": str(def["title"]).format(vals), "text": str(def["text"]).format(vals), "until": int(m["until"]), "choices": []}
	for c in def["choices"]:
		var cost := _gold(d, float(c["effects"].get("gold", 0)))
		var label := str(c["label"]).format(vals)
		out["choices"].append({"id": str(c["id"]), "cost": cost, "label": text("choice_cost", {"label": label, "gold": GameText.num(cost)}) if cost > 0 else label,
			"why_not": text("poor", {"gold": GameText.num(cost)}) if d.heir.gold < cost else ""})
	return out


## Whether everyone a matter is about is still there to be spoken of.
static func _stands(d: GameDynasty, m: Dictionary) -> bool:
	if str(matter_def(str(m["id"])).get("who", "")) == "rival":
		return str(m.get("rival", "")) in GameRivals.ids() and not in_feud(d, str(m["rival"]))
	var a := _home(d, int(m.get("a", -1)))
	var b := _home(d, int(m.get("b", -1)))
	return a != null and b != null and a != b and (not matter_def(str(m["id"])).get("leaves", false) or _may_leave(d, b))


static func _may_leave(d: GameDynasty, c: GameHeir) -> bool:
	return is_grown(d, c) and _row(d, "matches", "id", c.id).is_empty() and _spare(d, c)


static func _names(d: GameDynasty, m: Dictionary) -> Dictionary:
	var out := {"heir": d.heir.name}
	if m.has("rival"):
		out["house"] = GameRivals.house_name(d, str(m["rival"]))
		out["head"] = GameRivals.head(d, str(m["rival"]))["name"]
	else:
		out["a"] = child(d, int(m["a"])).name
		out["b"] = child(d, int(m["b"])).name
	return out


static func _bring(d: GameDynasty, m: Dictionary, y: int) -> void:
	m["until"] = y + int(setting("matter_wait_years"))
	_state(d)["matter"] = m
	_state(d)["rest"] = y + int(setting("matter_rest_years"))


static func _comes(d: GameDynasty) -> String:
	return text("matter_comes", {"title": str(matter(d).get("title", ""))})


## Answers the waiting question with choice `id`. Returns {ok, message}.
static func answer(d: GameDynasty, id: String) -> Dictionary:
	var now := matter(d)
	for c in now.get("choices", []):
		if str(c["id"]) == id:
			if str(c["why_not"]) != "":
				return _no(str(c["why_not"]))
			var out: Array = []
			_settle(d, id, out)
			return {"ok": true, "message": " ".join(out)}
	return _no(text("matter_over"))


static func _settle(d: GameDynasty, choice: String, out: Array) -> void:
	var m: Dictionary = _state(d)["matter"]
	_state(d).erase("matter")
	for c in matter_def(str(m["id"]))["choices"]:
		if str(c["id"]) != choice:
			continue
		_tell(d, str(c["say"]).format(_names(d, m)), out)
		_apply(d, m, c["effects"], out)


static func _apply(d: GameDynasty, m: Dictionary, fx: Dictionary, out: Array) -> void:
	var a := child(d, int(m.get("a", -1)))
	var b := child(d, int(m.get("b", -1)))
	d.heir.gold -= mini(d.heir.gold, _gold(d, float(fx.get("gold", 0))))
	if fx.has("strain"):
		d.heir.life["strain"] = clampf(float(d.heir.life.get("strain", 0.0)) + float(fx["strain"]), 0.0, 100.0)
	if fx.has("favour"):
		_favour(d, a if str(fx["favour"]) == "a" else b)
	if fx.has("bond"):
		_shift_bond(d, a, b, int(fx["bond"]))
	if fx.has("train"):
		for c in [a, b]:
			var s := GameBloodline._main_stat(c)
			c.training[s] = float(c.training.get(s, 0.0)) + float(fx["train"])
	if fx.has("leave"):
		_leave(d, b, "left")
		if str(fx["leave"]) == "wander":
			_kin(d, b, "wanderer")
		else:
			_grudge(d, b)
	if fx.has("heed"):
		GameHeirship._heed(d, b.id, int(fx["heed"]))
	if fx.has("pledge") and GameHeirship.pledge_error(d, b, str(fx["pledge"])) == "":
		_tell(d, GameHeirship._pledge(d, b, str(fx["pledge"])), out)
	if fx.has("contest"):
		_tell(d, GameHeirship._contest(d, b, a), out)
	if fx.has("feel"):
		GameRivals.shift(d, str(m["rival"]), int(fx["feel"]))
	if fx.has("feud"):
		_tell(d, begin_feud(d, str(m["rival"]), str(fx["feud"])), out)


## The matters that could come up now, each once for everyone it could be about: [{weight, m}].
static func _possible(d: GameDynasty) -> Array:
	var out: Array = []
	var named := favoured(d)
	var grown := pairs(d).filter(func(p): return is_grown(d, p[0]) and is_grown(d, p[1]))
	for def in data()["matters"]:
		if float(def["weight"]) <= 0.0:
			continue
		var lo := int(def.get("min", -100))
		var hi := int(def.get("max", 100))
		if str(def["who"]) == "rival":
			for id in GameRivals.ids():
				var n := GameRivals.relation(d, id)
				if n >= lo and n <= hi:
					out.append({"weight": float(def["weight"]), "m": {"id": def["id"], "rival": id}})
			continue
		if str(def["who"]) == "claim":   # one who minds who is likely to have the house asks for something ({a} is who that is)
			for x in GameHeirship.sorest(d):
				if int(x["sore"]) >= lo and int(x["sore"]) <= hi and GameHeirship.pledge_of(d, x["c"]).is_empty() and is_grown(d, GameHeirship.likely(d)):
					out.append({"weight": float(def["weight"]), "m": {"id": def["id"], "a": GameHeirship.likely(d).id, "b": x["c"].id}})
			continue
		for p in grown:
			var n := bond(d, p[0], p[1])
			if n >= lo and n <= hi:
				var first: GameHeir = p[1] if p[1] == named else p[0]   # the one named heir is never the one to go
				out.append({"weight": float(def["weight"]), "m": {"id": def["id"], "a": first.id, "b": (p[0] if first == p[1] else p[1]).id}})
	return out.filter(func(x): return _stands(d, x["m"]))


# ---------------------------------------------------------------- hooks (GameBloodline calls them)

## One whole year `y`: weddings, a question left unanswered, and now and then a new one.
static func on_year(d: GameDynasty, y: int, msgs: Array) -> void:
	if not on(d):
		return
	var s := _state(d)
	for m in _list(d, "matches").duplicate():
		if y >= int(m["year"]):
			_wed(d, m, msgs)
	GameHeirship.on_year(d, y, msgs)   # a dispute left open, the branches of the family, a hint of who minds
	if s.has("matter"):
		if not _stands(d, s["matter"]):
			s.erase("matter")
		elif y > int(s["matter"]["until"]):
			_settle(d, str(matter_def(str(s["matter"]["id"]))["ignored"]), msgs)
		return
	if y < mini(int(s.get("rest", y)), y + int(setting("matter_rest_years"))):   # (a damaged save cannot put it off for ever)
		return
	var r := _dice(d, ["matter", y])
	if r.randf() >= setting("matter_yearly"):
		return
	var all := _possible(d)
	var total := 0.0
	for x in all:
		total += float(x["weight"])
	var roll := r.randf() * total
	for x in all:
		roll -= float(x["weight"])
		if roll < 0.0 or x == all.back():
			_bring(d, x["m"], y)
			_tell(d, _comes(d), msgs)
			return


## The new heir `c` takes over (GameDynasty.choose_heir tells `msgs`): promises made for the others are kept, the one made for them is let
## go, old feuds are forgotten and the rest pass on. What was between the children goes with them (GameKin.note_siblings has read it).
static func on_succession(d: GameDynasty, c: GameHeir, msgs: Array) -> void:
	if not on(d):
		return
	var s := _state(d)
	var journal := d.journal   # (choose_heir says every line of `msgs` itself, once)
	d.journal = []
	GameHeirship.on_succession(d, c, msgs)   # what was promised is paid, and whoever will not have the new heir says so
	for m in _list(d, "matches").duplicate():
		if int(m["id"]) == c.id:
			msgs.append(text("lapses", {"name": c.name, "house": _house_name(d, str(m["kind"]), str(m["house"]))}))
		else:
			_wed(d, m, msgs, false)
	for f in feuds(d).duplicate():
		if d.gen - int(f["last"]) >= int(setting("feud_fade_gens")):
			msgs.append(end_feud(d, str(f["rival"]), "time"))
		else:
			msgs.append(text("feud_passes", {"name": GameText.cap_first(str(f["name"])), "house": GameRivals.house_name(d, str(f["rival"])), "heir": c.name}))
	d.journal = journal
	for k in ["kids", "bonds", "gone", "matches", "favour", "sat", "riders"]:
		s.erase(k)
	if s.has("matter") and not s["matter"].has("rival"):
		s.erase("matter")


## The player has married into rival house `id` (GameMatches.note_match): a feud with it is over.
static func on_tie(d: GameDynasty, id: String) -> String:
	return end_feud(d, id, "marriage")


# ---------------------------------------------------------------- saving

## The saved drama made safe, in a fixed order. A child whose birth year is damaged is dropped, and so counts as too young for anything.
static func load_into(v: Dictionary, out: Dictionary) -> void:
	if typeof(v.get("drama")) != TYPE_DICTIONARY:
		return
	var src: Dictionary = v["drama"]
	var s := {"open": true}
	var rivals := GameRivals.ids()
	var ids := {}
	var kids: Array = []
	for k in GameLoad.dicts(src.get("kids")):
		if _id(k.get("id")) and GameLoad.is_num(k.get("born")) and absf(float(k["born"])) < 1.0e9:
			kids.append({"id": int(k["id"]), "born": int(ceil(float(k["born"])))})
	_keep(s, "kids", kids, ids)
	var bonds: Array = []
	for b in GameLoad.dicts(src.get("bonds")):
		if _id(b.get("a")) and _id(b.get("b")) and int(b["a"]) < int(b["b"]):
			bonds.append({"a": int(b["a"]), "b": int(b["b"]), "n": GameLoad.whole(b.get("n"), 0, -200, 200)})
	_keep(s, "bonds", bonds)
	var gone: Array = []
	for g in GameLoad.dicts(src.get("gone")):
		if _id(g.get("id")) and GameLoad.text(g.get("why")) in ["wed", "left"]:
			gone.append({"id": int(g["id"]), "why": str(g["why"]), "house": GameLoad.text(g.get("house"))})
	_keep(s, "gone", gone, {})
	var made: Array = []
	for x in GameLoad.dicts(src.get("matches")):
		var kind := GameLoad.text(x.get("kind"))
		var house := GameLoad.text(x.get("house"))
		var known := (kind == "rival" and house in rivals) or (kind == "faction" and GameFactions.has(house))
		if known and _id(x.get("id")) and ids.has(int(x["id"])) and GameLoad.text(x.get("terms")) in TERMS and GameLoad.text(x.get("heart")) in HEARTS and GameLoad.is_num(x.get("year")):
			made.append({"id": int(x["id"]), "kind": kind, "house": house, "terms": str(x["terms"]), "gold": GameLoad.whole(x.get("gold"), 0, 0, 1000000),
				"heart": str(x["heart"]), "year": GameLoad.whole(x["year"], 0)})
	_keep(s, "matches", made, {})
	var f := GameLoad.dict(src.get("favour"))
	if _id(f.get("id")):
		s["favour"] = {"id": int(f["id"]), "year": GameLoad.whole(f.get("year"), 0)}
	var m := GameLoad.dict(src.get("matter"))
	if m.get("id") is String and not matter_def(m["id"]).is_empty() and GameLoad.is_num(m.get("until")):
		if str(matter_def(m["id"])["who"]) == "rival":
			if m.get("rival") is String and m["rival"] in rivals:
				s["matter"] = {"id": m["id"], "rival": m["rival"], "until": GameLoad.whole(m["until"], 0)}
		elif _id(m.get("a")) and _id(m.get("b")):
			s["matter"] = {"id": m["id"], "a": int(m["a"]), "b": int(m["b"]), "until": GameLoad.whole(m["until"], 0)}
	for k in ["rest", "sat"]:
		if GameLoad.is_num(src.get(k)):
			s[k] = GameLoad.whole(src[k], 0)
	if src.get("riders") is String and src["riders"] in rivals:
		s["riders"] = src["riders"]
	var seen := {}
	var feuds_in: Array = []
	for x in GameLoad.dicts(src.get("feuds")):
		if x.get("rival") is String and x["rival"] in rivals and not seen.has(x["rival"]) and x.get("cause") is String and x["cause"] in CAUSES and x.get("name") is String and x["name"] != "":
			seen[x["rival"]] = true
			var gen := GameLoad.whole(x.get("gen"), 1, 1)
			feuds_in.append({"rival": x["rival"], "name": x["name"], "cause": x["cause"], "by": GameLoad.text(x.get("by")), "gen": gen,
				"last": GameLoad.whole(x.get("last"), gen, gen), "wins": GameLoad.whole(x.get("wins"), 0, 0, 1000)})
	_keep(s, "feuds", feuds_in)
	GameHeirship.load_into(src, s)
	out["drama"] = s


static func _id(v: Variant) -> bool:
	return GameLoad.is_num(v) and float(v) >= 0.0 and float(v) < 1.0e15


## Keeps a list that is not empty; with `ids`, one row for each id, which are written there.
static func _keep(s: Dictionary, key: String, rows: Array, ids: Variant = null) -> void:
	var out: Array = []
	for r in rows:
		if ids != null:
			if ids.has(r["id"]):
				continue
			ids[r["id"]] = true
		out.append(r)
	if not out.is_empty():
		s[key] = out.slice(0, 64)


# ---------------------------------------------------------------- data check

static func validate() -> Array:
	var bad: Array = []
	var dat := data()
	for k in ["settings", "feud_names", "matters", "text"]:
		if not dat.has(k):
			bad.append("drama.json has no %s" % k)
	if not bad.is_empty():
		return bad
	var s: Dictionary = dat["settings"]
	for k in ["matter_yearly", "matter_rest_years", "matter_wait_years", "feud_top", "feud_ended_feel", "feud_pay_gold", "feud_wins", "feud_fade_gens", "feud_kill_chance", "feud_notice_mult",
			"feud_bond", "wed_after_years", "dowry_feel", "terms_dowry_share", "heart_glad", "heart_resent", "heart_resent_enemy", "flee_chance", "hear_gold", "break_gold_min", "break_gold_share",
			"bond_spread", "bond_gap", "bond_gap_max", "bond_twin", "bond_close", "bond_jealous", "bond_bitter", "favour_warm", "favour_cool", "favour_lost", "sit_gold", "sit_bond", "sit_rest_years"]:
		if not GameLoad.is_num(s.get(k)):
			return bad + ["drama.json: setting %s must be a number" % k]
	for k in ["matter_yearly", "feud_kill_chance", "terms_dowry_share", "heart_glad", "heart_resent", "heart_resent_enemy", "flee_chance", "break_gold_share"]:
		if float(s[k]) < 0.0 or float(s[k]) > 1.0:
			bad.append("drama.json: %s must be 0 to 1" % k)
	if float(s["heart_glad"]) + float(s["heart_resent"]) + float(s["heart_resent_enemy"]) > 1.0:
		bad.append("drama.json: the hearts must not pass 1 together")
	for k in ["matter_rest_years", "feud_wins", "feud_fade_gens", "wed_after_years", "sit_rest_years", "matter_wait_years"]:
		if float(s[k]) < 1.0:
			bad.append("drama.json: %s must be 1 or more" % k)
	if float(s["feud_top"]) > float(GameRivals.setting("raid_below")) or float(s["feud_ended_feel"]) <= float(GameRivals.setting("raid_below")):
		bad.append("drama.json: a feud makes a house ready to raid and its end does not (feud_top, feud_ended_feel against raid_below)")
	if not (float(s["bond_bitter"]) < float(s["bond_jealous"]) and float(s["bond_jealous"]) < float(s["bond_close"])):
		bad.append("drama.json: bond_bitter, bond_jealous and bond_close must rise")
	var span: Variant = s.get("dowry_gold")
	if typeof(span) != TYPE_ARRAY or span.size() != 2 or float(span[0]) > float(span[1]) or float(span[0]) < 0.0:
		bad.append("drama.json: dowry_gold must be [lo, hi]")
	for c in CAUSES:
		if GameLoad.strs(dat["feud_names"].get(c)).is_empty() or not dat["text"].has("cause_" + c):
			bad.append("drama.json: the feud cause %s needs names and words" % c)
	var seen := {}
	for m in dat["matters"]:
		var id := str(m.get("id", ""))
		if id == "" or seen.has(id) or str(m.get("who", "")) not in ["pair", "rival", "claim"] or not GameLoad.is_num(m.get("weight")) or str(m.get("title", "")) == "" or str(m.get("text", "")) == "":
			bad.append("drama.json: matter '%s' needs its own id, a who (pair, rival or claim), a weight, a title and a text" % id)
			continue
		seen[id] = true
		var free := false
		var picks: Array = []
		for c in GameLoad.dicts(m.get("choices")):
			picks.append(str(c.get("id", "")))
			var fx := GameLoad.dict(c.get("effects"))
			free = free or not fx.has("gold")
			if str(c.get("label", "")) == "" or str(c.get("say", "")) == "":
				bad.append("drama.json: %s/%s needs a label and a say" % [id, c.get("id")])
			for k in fx:
				if k not in EFFECTS or (k in CHILD_EFFECTS and m["who"] == "rival") or (k in CLAIM_EFFECTS and m["who"] != "claim") or (k in ["feel", "feud"] and m["who"] != "rival"):
					bad.append("drama.json: %s/%s has an effect it cannot (%s)" % [id, c.get("id"), k])
			if fx.has("feud") and fx["feud"] not in CAUSES or fx.has("leave") and fx["leave"] not in ["wander", "grudge"] or fx.has("favour") and fx["favour"] not in ["a", "b"] or fx.has("pledge") and fx["pledge"] not in GameHeirship.PLEDGES:
				bad.append("drama.json: %s/%s: an unknown feud, leave, favour or pledge" % [id, c.get("id")])
			if fx.has("leave") and not m.get("leaves", false):
				bad.append("drama.json: %s must be marked leaves, as a choice sends a child away" % id)
			if str(c.get("id", "")) == str(m.get("ignored", "")) and fx.has("gold"):
				bad.append("drama.json: %s: what time chooses must cost no gold" % id)
		if picks.size() < 2 or str(m.get("ignored", "")) not in picks or not free:
			bad.append("drama.json: %s needs two choices or more, a free one, and an ignored one of them" % id)
	if matter_def("raided").is_empty():
		bad.append("drama.json: the matter 'raided' is missing")
	return bad
