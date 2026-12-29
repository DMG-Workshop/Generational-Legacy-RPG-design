## Who inherits, and who disputes it (data/dynasty/heirship.json). It stands on family drama (GameFamilyDrama: the children's years, their
## bonds, the one named heir, matches, matters) and keeps its own part in the same place, `d.bloodline.drama`, so a house that has not begun
## that has none of it: the autopilot's lives, the golden scenarios and old replays are what they were.
##   - **Claims** (`claim`): age, being named, skill, what they were taught, a post. **Wishes** (`wish`): what each of them wants, from the
##     seed. **How sore they are** (`sore`, 0 to 100) about the one likely to be chosen: a pure figure of the two claims, the bond, the
##     wish, the will, what was promised (`pledges`) and what has been done for them or to them (`heed`).
##   - **Before it breaks**: a hint in the journal, a line at home (GameFamilyHome), a matter (drama.json, who `claim`), the choosing
##     screen (`foretell`). To settle it: `talk`, `gift`, `pledge`, `contest`, `honour`, a match, the will.
##   - **The dispute** (`before_heir`, `dispute`): at most one, by the sorest, at `sore_dispute` or more. A council, a share, a town, a duel
##     to yielding, or they walk out and found a branch (`branches`), at worst at feud for `raid_max` raids of hired swords.
## THE BOUNDS. Nobody dies of it: the fights here are GameDynasty's own, but `spares` keeps the heir alive and kin only yield. A child (under
## GameFamilyDrama.ADULT, or of unknown age) never fights, leaves or is sent away: someone speaks for them (`kid`). What is lost is a share of
## the purse at most (`leave_gold`, `raid_loss`), and one town at most, never the last, the capital, or one the house settled itself.
## Dice are GameBloodline.dice, keyed, except inside a fight. Every command goes through `command`, which is also the replay's `kin` op.
class_name GameHeirship
extends RefCounted

const PATH := "res://data/dynasty/heirship.json"
const PLEDGES := ["gold", "town", "post"]
const MOODS := ["calm", "uneasy", "sore", "bitter"]
const BRANCH_MOODS := ["warm", "cold", "feud"]
const COMMANDS := ["begin", "name", "talk", "gift", "pledge", "unpledge", "contest", "honour", "council", "share", "town", "duel", "go", "peace", "ride", "walls"]
const LEAST := {"sore_dispute": 40.0, "dispute_years": 1.0, "raid_max": 0.0, "branch_max": 1.0, "branch_gens": 1.0, "since_years": 1.0}
const MOST := {"leave_gold": 0.3, "share_gold": 0.3, "raid_loss": 0.1, "pledge_gold_share": 0.2, "raid_max": 5.0, "branch_max": 6.0, "raid_swords": 4.0}

static var _cache: Dictionary = {}


static func data() -> Dictionary:
	if _cache.is_empty():
		_cache = GameData.load_json(PATH)
	return _cache


static func setting(key: String) -> float:
	return float(data()["settings"][key])


static func text(key: String, vals: Dictionary = {}) -> String:
	return GameText.fill(str(data()["text"][key]), vals)


static func _dice(d: GameDynasty, parts: Array) -> RandomNumberGenerator:
	return GameBloodline.dice(d, ["heirship"] + parts)


static func _ok(d: GameDynasty, line: String) -> Dictionary:
	d._say(line)
	return {"ok": true, "message": line}


static func _no(why: String) -> Dictionary:
	return {"ok": false, "message": why}


static func on(d: GameDynasty) -> bool:
	return GameFamilyDrama.on(d)


static func _state(d: GameDynasty) -> Dictionary:
	return GameFamilyDrama._state(d)


static func _year(d: GameDynasty) -> int:
	return GameFamilyDrama._year(d)


static func _free(d: GameDynasty) -> bool:
	return on(d) and d.state == "life" and d.heir != null and d.battle == null


# ---------------------------------------------------------------- claims, wishes and how sore they are

## The children who could be chosen: those at home while the heir lives, the candidates of the house's own blood once they do not.
static func children(d: GameDynasty) -> Array:
	return d.candidates.filter(func(c): return GameGrudges.is_child(c)) if d.state == "succession" else GameFamilyDrama.at_home(d)


## How good a claim `c` has, 0 to 100.
static func claim(d: GameDynasty, c: GameHeir) -> int:
	var kids := children(d)
	if c not in kids:
		return int(setting("claim_outsider"))
	var ages: Array = data()["settings"]["claim_age"]
	var older := kids.filter(func(x): return x.id < c.id).size()
	var n := float(ages[mini(older, ages.size() - 1)])
	var best := 1.0
	for x in kids:
		best = maxf(best, GameHall.score(x))
	n += setting("claim_skill") * clampf(GameHall.score(c) / best, 0.0, 1.0)
	n += minf(setting("claim_taught_max"), setting("claim_taught") * float(c.life.get("mentored", 0)))
	if _named(d) == c.id:
		n += setting("claim_named")
	if has_post(d, c):
		n += setting("claim_post")
	return clampi(int(round(n)), 0, 100)


## The id of the child named heir, -1 for none (GameFamilyDrama.favoured, which can no longer be asked once the heir is dead and gone).
static func _named(d: GameDynasty) -> int:
	return int((_state(d).get("favour", {}) as Dictionary).get("id", -1))


## Whoever has the best claim now: the one the others look at.
static func likely(d: GameDynasty) -> GameHeir:
	var best: GameHeir = null
	for c in children(d):
		if _named(d) == c.id:
			return c
		if best == null or claim(d, c) > claim(d, best):
			best = c
	return best


## What `c` wants, a row of `wishes`: a figure of the seed and the child.
static func wish(d: GameDynasty, c: GameHeir) -> Dictionary:
	var rows: Array = data()["wishes"]
	var total := 0.0
	for w in rows:
		total += float(w["weight"])
	var roll := _dice(d, ["wish", c.id]).randf() * total
	for w in rows:
		roll -= float(w["weight"])
		if roll < 0.0:
			return w
	return rows.back()


## How sore `x` is, or would be, at `h` having the house: 0 to 100.
static func sore(d: GameDynasty, x: GameHeir, h: GameHeir) -> int:
	if x == null or h == null or x == h:
		return 0
	var w := wish(d, x)
	var n := setting("sore_base") + float(w["sore"]) + setting("sore_gap") * float(claim(d, x) - claim(d, h))
	n -= setting("sore_bond") * float(GameFamilyDrama.bond(d, x, h))
	n -= float(heed(d, x.id).get("n", 0))
	if _named(d) == x.id:
		n += setting("sore_named")
	var p := pledge_of(d, x)
	if not p.is_empty():
		n -= setting("sore_pledge_wished") if str(p["kind"]) == str(w.get("pledge", "")) else setting("sore_pledge")
	n -= float(GameEstate.will_bond(d, x, h))
	if not GameFamilyDrama.is_grown(d, x) and d.state == "life" or kid_of(d, x):
		n += setting("sore_kid")
	return clampi(int(round(n)), 0, 100)


static func mood(n: int) -> String:
	if n >= int(setting("sore_dispute")):
		return "bitter"
	if n >= int(setting("sore_sore")):
		return "sore"
	return "uneasy" if n >= int(setting("sore_uneasy")) else "calm"


## Whether `c` counts as a child in all of this: nobody under ADULT, or whose birth is not known, fights, leaves or is sent away.
static func kid_of(d: GameDynasty, c: GameHeir) -> bool:
	return not GameFamilyDrama.is_grown(d, c)


## What has been done for a child or to them: {id, n, talk, gift, contest (the years of them), told}; {} for nothing.
static func heed(d: GameDynasty, id: int) -> Dictionary:
	return GameFamilyDrama._row(d, "heed", "id", id)


static func _heed(d: GameDynasty, id: int, by: int, what: String = "") -> void:
	var r := heed(d, id)
	if r.is_empty():
		r = {"id": id, "n": 0}
		GameFamilyDrama._add(d, "heed", r)
	var top := int(setting("heed_max"))
	r["n"] = clampi(int(r["n"]) + by, -top, top)
	if what != "":
		r[what] = _year(d)


## The first year `what` may be done again with child `id`.
static func _again(d: GameDynasty, id: int, what: String) -> int:
	return int(heed(d, id).get(what, -1000000)) + int(setting(what + "_years"))


# ---------------------------------------------------------------- what is promised

## What `c` was promised: {id, kind, town?, name?}, or {}.
static func pledge_of(d: GameDynasty, c: GameHeir) -> Dictionary:
	return GameFamilyDrama._row(d, "pledges", "id", c.id)


static func has_post(d: GameDynasty, c: GameHeir) -> bool:
	return str(pledge_of(d, c).get("kind", "")) == "post" or GameCrown.governors(d).any(func(g): return int(g["id"]) == c.id)


## The town the house could part with now, {} for none: it must keep another, and its capital, a settlement of its own, a town already
## promised, or one a host is at, is never given.
static func spare_town(d: GameDynasty) -> Dictionary:
	var held := GameKingdom.holdings(d)
	if held.size() < 2:
		return {}
	var taken: Array = GameFamilyDrama._list(d, "pledges").map(func(p): return str(p.get("town", "")))
	if held.size() - taken.filter(func(t): return t != "").size() < 2:
		return {}
	for i in range(held.size() - 1, -1, -1):   # (the last to come to the house is the first to go)
		var h: Dictionary = held[i]
		if _can_part(d, h) and str(h["id"]) not in taken:
			return h
	return {}


static func _can_part(d: GameDynasty, h: Dictionary) -> bool:
	return str(h["kind"]) == "town" and not h.has("site") and str(h["id"]) != GameCrown.capital(d) and not GameCrown.is_back(d, str(h["id"])) \
		and not GameWatch.occupied(h) and not GameWatch.threatened(d, str(h["id"])) and d.far_at != str(h["id"])


static func pledge_error(d: GameDynasty, c: GameHeir, kind: String) -> String:
	if not _free(d) or c == null or c not in GameFamilyDrama.at_home(d) or kind not in PLEDGES:
		return text("busy")
	if not pledge_of(d, c).is_empty():
		return text("pledge_have", {"name": c.name})
	if kind != "gold" and kid_of(d, c):
		return text("young", {"name": c.name})
	if kind == "town" and spare_town(d).is_empty():
		return text("pledge_no_town")
	if kind == "post":
		for p in GameFamilyDrama._list(d, "pledges"):
			var other := GameFamilyDrama._home(d, int(p["id"]))
			if str(p["kind"]) == "post" and other != null:
				return text("pledge_post_held", {"name": other.name})
	return ""


static func pledge(d: GameDynasty, c: GameHeir, kind: String) -> Dictionary:
	var why := pledge_error(d, c, kind)
	if why != "":
		return _no(why)
	return _ok(d, _pledge(d, c, kind))


static func _pledge(d: GameDynasty, c: GameHeir, kind: String) -> String:
	var row := {"id": c.id, "kind": kind}
	if kind == "town":
		var t := spare_town(d)
		row.merge({"town": str(t["id"]), "name": str(t["name"])})
	GameFamilyDrama._add(d, "pledges", row)
	return text("pledged_" + kind, {"heir": d.heir.name, "name": c.name, "town": row.get("name", "")})


## Takes a promise back: they do not forget it.
static func unpledge(d: GameDynasty, c: GameHeir) -> Dictionary:
	if not _free(d) or c == null or pledge_of(d, c).is_empty():
		return _no(text("pledge_none", {"name": c.name if c != null else ""}))
	GameFamilyDrama._drop(d, "pledges", pledge_of(d, c))
	_heed(d, c.id, int(setting("broken_heed")))
	return _ok(d, text("unpledged", {"heir": d.heir.name, "name": c.name}))


# ---------------------------------------------------------------- talking, gifts, a contest, sending them out

static func _child_error(d: GameDynasty, c: GameHeir, grown: bool = false) -> String:
	if not _free(d) or c == null or c not in GameFamilyDrama.at_home(d):
		return text("busy")
	return text("young", {"name": c.name}) if grown and kid_of(d, c) else ""


static func talk_error(d: GameDynasty, c: GameHeir) -> String:
	var why := _child_error(d, c)
	if why != "":
		return why
	if GameFamilyDrama.age_of(d, c) < int(setting("kid_from")):
		return text("young", {"name": c.name})
	return text("talk_wait", {"year": GameText.num(_again(d, c.id, "talk"))}) if _year(d) < _again(d, c.id, "talk") else ""


## Asks `c` what they want: it is known from then on, and it helps to be asked.
static func talk(d: GameDynasty, c: GameHeir) -> Dictionary:
	var why := talk_error(d, c)
	if why != "":
		return _no(why)
	_heed(d, c.id, int(setting("talk_heed")), "talk")
	return _ok(d, text("talk_" + str(wish(d, c)["id"]), {"name": c.name}))


static func gift_cost(d: GameDynasty) -> int:
	return GameFamilyDrama._gold(d, setting("gift_gold"))


static func gift_error(d: GameDynasty, c: GameHeir) -> String:
	var why := _child_error(d, c)
	if why != "":
		return why
	if _year(d) < _again(d, c.id, "gift"):
		return text("gift_wait", {"year": GameText.num(_again(d, c.id, "gift"))})
	return text("poor", {"gold": GameText.num(gift_cost(d))}) if d.heir.gold < gift_cost(d) else ""


static func gift(d: GameDynasty, c: GameHeir) -> Dictionary:
	var why := gift_error(d, c)
	if why != "":
		return _no(why)
	d.heir.gold -= gift_cost(d)
	_heed(d, c.id, int(setting("gift_heed")), "gift")
	return _ok(d, text("gift_done", {"heir": d.heir.name, "name": c.name}))


## Who `c` would be tried against: the grown child with the best claim but them, null for none.
static func contest_with(d: GameDynasty, c: GameHeir) -> GameHeir:
	var best: GameHeir = null
	for x in GameFamilyDrama.at_home(d):
		if x == c or kid_of(d, x) or not GameFamilyDrama._row(d, "matches", "id", x.id).is_empty():
			continue
		if best == null or claim(d, x) > claim(d, best):
			best = x
	return best


static func contest_error(d: GameDynasty, c: GameHeir) -> String:
	var why := _child_error(d, c, true)
	if why != "":
		return why
	if not GameFamilyDrama._row(d, "matches", "id", c.id).is_empty():
		return text("promised", {"name": c.name})
	var x := contest_with(d, c)
	if x == null:
		return text("contest_none")
	var again := maxi(_again(d, c.id, "contest"), _again(d, x.id, "contest"))
	return text("contest_wait", {"year": GameText.num(again)}) if _year(d) < again else ""


## A fair contest between `c` and the one they are up against: whoever wins is named heir, and the other takes it better than being passed over.
static func contest(d: GameDynasty, c: GameHeir) -> Dictionary:
	var why := contest_error(d, c)
	if why != "":
		return _no(why)
	return _ok(d, _contest(d, c, contest_with(d, c)))


static func _contest(d: GameDynasty, c: GameHeir, x: GameHeir) -> String:
	var span: Array = data()["settings"]["contest_odds"]
	var odds := clampf(0.5 + (GameHall.score(c) - GameHall.score(x)) * setting("contest_skill"), float(span[0]), float(span[1]))
	var won := _dice(d, ["contest", c.id, x.id, _year(d)]).randf() < odds
	GameFamilyDrama._favour(d, c if won else x)
	_heed(d, c.id, int(setting("contest_fair" if won else "contest_lost")), "contest")
	_heed(d, x.id, int(setting("contest_lost" if won else "contest_fair")), "contest")
	return text("contest_won" if won else "contest_lost", {"name": c.name, "other": x.name})


static func honour_cost(d: GameDynasty) -> int:
	return GameFamilyDrama._gold(d, setting("honour_gold"))


static func honour_error(d: GameDynasty, c: GameHeir) -> String:
	var why := _child_error(d, c, true)
	if why != "":
		return why
	if not GameFamilyDrama._row(d, "matches", "id", c.id).is_empty():
		return text("promised", {"name": c.name})
	if not GameFamilyDrama._may_leave(d, c):
		return text("last", {"name": c.name})
	return text("poor", {"gold": GameText.num(honour_cost(d))}) if d.heir.gold < honour_cost(d) else ""


## Sends a grown child out with honour: they found a branch that is a friend of the house, and give up their claim.
static func honour(d: GameDynasty, c: GameHeir) -> Dictionary:
	var why := honour_error(d, c)
	if why != "":
		return _no(why)
	var gold := honour_cost(d)
	d.heir.gold -= gold
	GameFamilyDrama._drop(d, "pledges", pledge_of(d, c))
	GameFamilyDrama._leave(d, c, "left")
	var b := _found(d, _who(c), "warm")
	return _ok(d, text("honour_done", _branch_vals(d, b).merged({"gold": GameText.num(gold)})))


# ---------------------------------------------------------------- the choice, and what is made of it

static func _who(c: GameHeir) -> Dictionary:
	return {"name": c.full_name(), "race_id": c.race_id, "class_id": c.class_id}


## Who would dispute the choice of candidate `i`, the sorest first and at most one: {c, sore}, or {}. Pure. Not one whose own way is already
## settled (a match, the government of a town of a crowned house: GameCrown has its own answer to that), not a foundling, and nobody at all
## in the first years of these rules in a house, so that an old save meets no quarrel it had no word of.
static func rival_for(d: GameDynasty, i: int) -> Dictionary:
	if not on(d) or i < 0 or i >= d.candidates.size() or not _state(d).has("since") or _year(d) < int(_state(d)["since"]) + int(setting("since_years")):
		return {}
	var c: GameHeir = d.candidates[i]
	var best := {}
	for x in d.candidates:
		if x == c or not GameGrudges.is_child(x) or GameKin.is_fostered(x) or GameFamilyDrama.age_of(d, x) < int(setting("kid_from")):
			continue
		if not GameFamilyDrama._row(d, "matches", "id", x.id).is_empty() or not GameFamilyDrama._row(d, "gone", "id", x.id).is_empty():
			continue
		if GameCrown.crowned(d) and GameCrown.governors(d).any(func(g): return int(g["id"]) == x.id):
			continue
		var n := sore(d, x, c)
		if n >= int(setting("sore_dispute")) and (best.is_empty() or n > int(best["sore"])):
			best = {"c": x, "sore": n}
	return best


## Whether `x` is the one who will dispute the choice of `heir_c` (GameKin.way asks: they are neither a helper nor merely gone).
static func disputes(d: GameDynasty, x: GameHeir, heir_c: GameHeir) -> bool:
	return on(d) and d.state == "succession" and rival_for(d, d.candidates.find(heir_c)).get("c") == x


## What the choosing screen says of candidate `i`: [{text, bad}], [] for a house without any of this.
static func foretell(d: GameDynasty, i: int) -> Array:
	if not on(d) or d.state != "succession" or i < 0 or i >= d.candidates.size() or children(d).size() < 2 or not _state(d).has("since"):
		return []
	var r := rival_for(d, i)
	if r.is_empty():
		if GameCrown.trial(d, i).any(func(g): return g["how"] == "back"):   # (a governor would hold a town back: GameCrown says so, and that is no calm)
			return []
		return [{"text": text("foretell_calm"), "bad": false}]
	var x: GameHeir = r["c"]
	if kid_of(d, x):
		return [{"text": GameText.cap_first(text("foretell_kid", {"name": x.name, "speaker": _speaker(d)})), "bad": true}]
	return [{"text": text("foretell", {"name": x.name}), "bad": true}]


## Who speaks for a child: the parent left to them, or the old steward.
static func _speaker(d: GameDynasty) -> String:
	return d.heir.spouse.name if d.heir != null and d.heir.spouse != null else text("speaker_steward")


## Candidate `i` is about to take over (GameDynasty.choose_heir, before anything has changed): who will dispute it, and who would speak for
## whom, is written down while the family is still there to be asked.
static func before_heir(d: GameDynasty, i: int) -> void:
	if not on(d):
		return
	var s := _state(d)
	if s.has("dispute"):   # one left open by an heir who did not live to answer it: they went their own way
		if not bool(s["dispute"]["kid"]):
			_found(d, s["dispute"], "cold")
		s.erase("dispute")
	var r := rival_for(d, i)
	if r.is_empty():
		return
	var x: GameHeir = r["c"]
	var c: GameHeir = d.candidates[i]
	var voices: Array = []
	for v in d.candidates:
		if v != x and v != c and GameGrudges.is_child(v) and not kid_of(d, v) and voices.size() < 4:
			voices.append({"name": v.name, "for": GameFamilyDrama.bond(d, v, c) >= GameFamilyDrama.bond(d, v, x)})
	var out := _who(x)
	out.merge({"kid": kid_of(d, x), "speaker": _speaker(d), "sore": int(r["sore"]), "gap": claim(d, c) - claim(d, x), "voices": voices, "until": _year(d) + int(setting("dispute_years")) + maxi(0, GameFamilyDrama.ADULT - int(floor(c.adult_age()))), "refused": false})
	s["dispute"] = out


## The new heir has taken over (GameFamilyDrama.on_succession, the children not yet forgotten): what was promised is paid, and the dispute opens.
static func on_succession(d: GameDynasty, c: GameHeir, msgs: Array) -> void:
	var s := _state(d)
	var q := dispute(d)
	var purse := d.heir.gold
	for p in GameFamilyDrama._list(d, "pledges"):
		var x: GameHeir = null
		for k in d.candidates:
			x = k if k.id == int(p["id"]) else x
		if x == null or x == c or str(q.get("name", "")) == x.full_name():
			continue
		match str(p["kind"]):
			"gold":
				var gold := mini(d.heir.gold, int(float(purse) * setting("pledge_gold_share")))
				d.heir.gold -= gold
				msgs.append(text("kept_gold", {"name": x.name, "gold": GameText.num(gold)}))
			"town":
				var h := GameKingdom.holding(d, str(p["town"]))
				if h.is_empty() or GameKingdom.holdings(d).size() < 2 or not _can_part(d, h):
					continue
				var b := _found(d, _who(x), "warm", h)
				msgs.append(text("kept_town", _branch_vals(d, b)))
			"post":
				_kin(d, _who(x), "helper")
				msgs.append(text("kept_post", {"name": x.name}))
		GameKin._drop_rival(d, x.full_name())
	for k in ["pledges", "heed"]:
		s.erase(k)
	if q.is_empty():
		return
	GameKin._drop_rival(d, str(q["name"]))   # (they are no grudge in the distance now: they are at the table)
	var key := "dispute_opens_kid" if bool(q["kid"]) else ("dispute_opens_down" if str(d.last_death.get("cause", "")) == "stepped down" else "dispute_opens")
	msgs.append(GameText.cap_first(text(key, _vals(d, q))))


## Writes a relative among the house's kin, in place of whatever they were there before.
static func _kin(d: GameDynasty, who: Dictionary, role: String) -> void:
	var kin := GameBloodline.list(d, "kin")
	for i in range(kin.size() - 1, -1, -1):
		if str(kin[i]["name"]) == str(who["name"]) and int(kin[i]["gen"]) == d.gen:
			kin.remove_at(i)
	kin.append({"name": who["name"], "race_id": who["race_id"], "class_id": who["class_id"], "gen": d.gen, "role": role})
	while kin.size() > int(GameBloodline.setting("kin_max")):
		kin.pop_front()


# ---------------------------------------------------------------- the dispute

## The dispute waiting on the heir's word: {name, race_id, class_id, kid, speaker, sore, gap, voices [{name, for}], until, refused}, or {}.
static func dispute(d: GameDynasty) -> Dictionary:
	return _state(d).get("dispute", {})


static func _first(name: String) -> String:
	return name.get_slice(" ", 0)


static func _vals(d: GameDynasty, q: Dictionary) -> Dictionary:
	return {"name": _first(str(q["name"])), "heir": d.heir.name, "speaker": q.get("speaker", ""), "house": d.dynasty_name}


## The chance, 0 to 1, that a council finds for the heir.
static func council_odds(d: GameDynasty) -> float:
	var q := dispute(d)
	if q.is_empty():
		return 0.0
	var span: Array = data()["settings"]["council_odds"]
	var n := setting("council_base") + setting("council_gap") * float(q["gap"]) - setting("council_sore") * (float(q["sore"]) - setting("sore_dispute"))
	for v in q["voices"]:
		n += setting("council_voice") * (1.0 if bool(v["for"]) else -1.0)
	return clampf(n, float(span[0]), float(span[1]))


static func share_cost(d: GameDynasty) -> int:
	return int(float(d.heir.gold) * setting("share_gold"))


## The dispute in words for the panel: {title, text, until, choices: [{id, label, tip, why_not}]}, {} for none.
static func question(d: GameDynasty) -> Dictionary:
	var q := dispute(d)
	if q.is_empty() or d.state != "life":
		return {}
	var vals := _vals(d, q)
	var said: Array = []
	for side in [true, false]:
		var names: Array = q["voices"].filter(func(v): return bool(v["for"]) == side).map(func(v): return v["name"])
		if not names.is_empty():
			said.append(text("voices_for" if side else "voices_against", vals.merged({"names": _names(names)})))
	var kid := bool(q["kid"])
	var words := text("dispute_text_kid" if kid else "dispute_text", vals.merged({"voices": " ".join(said) if not said.is_empty() else text("voices_none")}))
	if bool(q["refused"]):
		words += " " + text("dispute_refused", vals)
	var out := {"title": text("dispute_heading"), "text": GameText.cap_first(words), "until": text("dispute_until", {"year": GameText.num(int(q["until"]))}), "choices": []}
	var add := func(id: String, more: Dictionary = {}, tip: String = "") -> void:
		out["choices"].append({"id": id, "label": text(id, vals.merged(more)), "tip": tip, "why_not": dispute_error(d, id)})
	add.call("council", {"pct": GameText.num(int(round(council_odds(d) * 100.0)))})
	add.call("share", {"gold": GameText.num(share_cost(d))})
	if not kid:
		var t := spare_town(d)
		if not t.is_empty():
			add.call("town", {"town": t["name"]})
		add.call("duel", {}, text("duel_tip"))
		add.call("go", {}, text("go_tip"))
	return out


static func _names(names: Array) -> String:
	return str(names[0]) if names.size() == 1 else text("list_and", {"list": ", ".join(names.slice(0, -1)), "last": names[-1]})


static func dispute_error(d: GameDynasty, how: String) -> String:
	var q := dispute(d)
	if q.is_empty() or not _free(d) or how not in ["council", "share", "town", "duel", "go"]:
		return text("busy")
	if how == "council" and bool(q["refused"]):
		return text("council_done")
	if bool(q["kid"]) and how in ["town", "duel", "go"]:
		return text("young", {"name": _first(str(q["name"]))})
	if how == "duel" and d.heir.age < float(GameFamilyDrama.ADULT):
		return text("heir_young", {"heir": d.heir.name, "age": GameText.num(GameFamilyDrama.ADULT)})
	return text("pledge_no_town") if how == "town" and spare_town(d).is_empty() else ""


## Answers the dispute. Returns {ok, message}; a duel has begun when `d.battle` is set.
static func settle(d: GameDynasty, how: String) -> Dictionary:
	var why := dispute_error(d, how)
	if why != "":
		return _no(why)
	var q := dispute(d)
	var vals := _vals(d, q)
	match how:
		"council":
			return _ok(d, _council(d))
		"share":
			return _ok(d, _share(d))
		"town":
			var h := spare_town(d)
			var b := _found(d, q, "warm", h)
			_state(d).erase("dispute")
			return _ok(d, text("town_done", vals.merged({"town": b["town"]["name"]})))
		"duel":
			return _duel(d, q)
	return _ok(d, _walks_out(d))


static func _council(d: GameDynasty) -> String:
	var q := dispute(d)
	var kid := bool(q["kid"])
	if _dice(d, ["council", d.gen, str(q["name"])]).randf() < council_odds(d):
		_state(d).erase("dispute")
		return text("council_won_kid" if kid else "council_won", _vals(d, q))
	q["refused"] = true
	return text("council_lost", _vals(d, q))


static func _share(d: GameDynasty) -> String:
	var q := dispute(d)
	var gold := share_cost(d)
	d.heir.gold -= gold
	_state(d).erase("dispute")
	if not bool(q["kid"]):
		_kin(d, q, "helper")
	return text("share_done_kid" if bool(q["kid"]) else "share_done", _vals(d, q).merged({"gold": GameText.num(gold)}))


## They leave with part of what there is and found a branch of their own: at feud when they were bitter enough, only cold after a duel.
static func _walks_out(d: GameDynasty, duel: bool = false) -> String:
	var q := dispute(d)
	var bitter: bool = int(q["sore"]) >= int(setting("sore_bitter")) and not duel
	var gold := int(float(d.heir.gold) * setting("leave_gold"))
	d.heir.gold -= gold
	var b := _found(d, q, "feud" if bitter else "cold", spare_town(d) if bitter else {})
	_state(d).erase("dispute")
	var vals := _branch_vals(d, b).merged({"gold": GameText.num(gold), "heir": d.heir.name})
	if duel:
		return text("duel_lost", vals)
	return text("walks_town" if b.has("town") else "walks", vals) + (" " + text("walks_feud", vals) if bitter else "")


# ---------------------------------------------------------------- the fights: a duel to yielding, and hired swords

static func _duel(d: GameDynasty, q: Dictionary) -> Dictionary:
	var span: Array = data()["settings"]["duel_level"]
	var level := lerpf(float(span[0]), float(span[1]), clampf(float(q["sore"]) / 100.0, 0.0, 1.0))
	var foe := d.foe_for("bandit", maxi(1, roundi(float(d.heir.level) * level)))
	foe.merge({"name": q["name"], "xp": 0, "gold": 0, "heirship": "duel"}, true)
	var line := text("duel_begins", _vals(d, q))
	d._say(line)
	q["until"] = int(q["until"]) + 1   # (the time the fight takes is not held against the heir)
	d.begin_duel(foe)   # (the heir alone: this is between the two of them)
	return {"ok": true, "message": line}


## Whether the fight `b` is one of these: a defeat in it never kills (GameDynasty.finish_battle).
static func spares(b: GameBattle) -> bool:
	return b != null and b.enemies.any(func(e): return e.has("heirship"))


## A duel has been won: the one who yielded is on their feet and no kill, so nothing is taken from them or raised (GameDynasty.finish_battle).
static func yields(b: GameBattle) -> void:
	for e in b.enemies:
		if str(e.get("heirship", "")) == "duel":
			e["fled"] = true


## The heir who lost is hurt, and alive.
static func spare(d: GameDynasty) -> void:
	d.heir.hp = clampi(roundi(float(d.heir.max_hp()) * setting("duel_hurt")), 1, d.heir.max_hp())


## One of these fights is over (GameDynasty.finish_battle; nothing for any other). To flee is to yield.
static func after_fight(d: GameDynasty, b: GameBattle, msgs: Array) -> void:
	if not spares(b) or d.state != "life" or not on(d):
		return
	var won := b.result == "victory"
	var line := ""
	if b.enemies.any(func(e): return str(e.get("heirship", "")) == "duel"):
		var q := dispute(d)
		if q.is_empty():
			return
		if won:
			_state(d).erase("dispute")
			_kin(d, q, "wanderer")
			line = text("duel_won", _vals(d, q))
		else:
			line = _walks_out(d, true)
	else:
		for br in branches(d):
			if br.has("raid"):
				br.erase("raid")
				if won:
					br["wins"] = int(br["wins"]) + 1
					line = text("raid_won")
				else:
					line = text("raid_lost", {"heir": d.heir.name, "gold": GameText.num(_robbed(d))})
				_say(d, line, msgs)
				_feud_ends(d, br, msgs)
				return
	if line != "":
		_say(d, line, msgs)


static func _say(d: GameDynasty, line: String, msgs: Array) -> void:
	msgs.append(line)
	d._say(line)


# ---------------------------------------------------------------- branches

## The branches of the family: [{name, race_id, class_id, gen, seat, since, mood, wins, raids, raid? (the year hired swords come by), town?}].
static func branches(d: GameDynasty) -> Array:
	return GameFamilyDrama._list(d, "branches")


## Founds a branch, with a town of the house's when `h` is one. The oldest makes room for it.
static func _found(d: GameDynasty, who: Dictionary, how: String, h: Dictionary = {}) -> Dictionary:
	var seats: Array = data()["seats"]
	var free := seats.filter(func(x): return not branches(d).any(func(b): return b["seat"] == x))
	var b := {"name": str(who["name"]), "race_id": who["race_id"], "class_id": who["class_id"], "gen": d.gen, "since": _year(d), "mood": how, "wins": 0, "raids": 0,
		"seat": str(free[_dice(d, ["seat", str(who["name"]), d.gen]).randi() % free.size()])}
	if not h.is_empty():
		b["seat"] = str(h["name"])
		b["town"] = {"id": h["id"], "name": h["name"], "x": h["x"], "z": h["z"], "arch": h["arch"], "since": h["since"], "paid": h["paid"], "homes": h["homes"]}
		GameKingdom._leave(d, str(h["id"]))
	while branches(d).size() >= int(setting("branch_max")):
		GameFamilyDrama._drop(d, "branches", branches(d)[0])
	GameFamilyDrama._add(d, "branches", b)
	return b


static func _branch_vals(d: GameDynasty, b: Dictionary) -> Dictionary:
	return {"name": _first(str(b["name"])), "house": d.dynasty_name, "seat": b["seat"], "town": (b.get("town", {}) as Dictionary).get("name", ""), "heir": d.heir.name,
		"n": GameText.num(int(b["wins"])), "of": GameText.num(int(setting("raid_wins"))), "year": GameText.num(int(b.get("raid", 0)))}


static func branch_line(d: GameDynasty, b: Dictionary) -> String:
	var bits: Array = [text("branch_" + str(b["mood"]), _branch_vals(d, b))]
	if b.has("town"):
		bits.append(text("branch_town", _branch_vals(d, b)))
	if b.has("raid"):
		bits.append(text("raid_line", _branch_vals(d, b)))
	return " ".join(bits)


static func peace_cost(d: GameDynasty, b: Dictionary) -> int:
	return GameFamilyDrama._gold(d, setting("peace_gold") * (setting("peace_feud") if str(b["mood"]) == "feud" else 1.0))


static func peace_error(d: GameDynasty, b: Dictionary) -> String:
	if not _free(d) or b.is_empty() or str(b["mood"]) == "warm":
		return text("busy")
	return text("poor", {"gold": GameText.num(peace_cost(d, b))}) if d.heir.gold < peace_cost(d, b) else ""


static func peace(d: GameDynasty, b: Dictionary) -> Dictionary:
	var why := peace_error(d, b)
	if why != "":
		return _no(why)
	var gold := peace_cost(d, b)
	d.heir.gold -= gold
	b["mood"] = "warm"
	b["since"] = _year(d)
	b.erase("raid")
	return _ok(d, text("peace_done", _branch_vals(d, b).merged({"gold": GameText.num(gold)})))


static func raid_error(d: GameDynasty, b: Dictionary) -> String:
	return "" if _free(d) and b.has("raid") and not d.has_pending_event() else text("busy")


static func ride_error(d: GameDynasty, b: Dictionary) -> String:
	var why := raid_error(d, b)
	return text("heir_young", {"heir": d.heir.name, "age": GameText.num(GameFamilyDrama.ADULT)}) if why == "" and d.heir.age < float(GameFamilyDrama.ADULT) else why


## Rides out against the hired swords of a branch at feud.
static func ride(d: GameDynasty, b: Dictionary) -> Dictionary:
	if ride_error(d, b) != "":
		return _no(ride_error(d, b))
	b["raid"] = int(b["raid"]) + 1
	var line := text("raid_begins", _branch_vals(d, b))
	d._say(line)
	var swords: Array = []
	for i in int(setting("raid_swords")):
		swords.append("bandit")
	d.start_encounter(swords, "hearthmere", setting("raid_level"))
	for e in d.battle.enemies:
		e.merge({"name": text("raid_foe"), "heirship": "raid"}, true)
	d.battle_kind = "event"
	return {"ok": true, "message": line}


static func _robbed(d: GameDynasty) -> int:
	var gold := int(float(d.heir.gold) * setting("raid_loss"))
	d.heir.gold -= gold
	return gold


static func walls(d: GameDynasty, b: Dictionary) -> Dictionary:
	if raid_error(d, b) != "":
		return _no(raid_error(d, b))
	var msgs: Array = []
	_raided(d, b, msgs)
	return {"ok": true, "message": " ".join(msgs)}


static func _raided(d: GameDynasty, b: Dictionary, msgs: Array) -> void:
	b.erase("raid")
	_say(d, text("raid_took", {"gold": GameText.num(_robbed(d))}), msgs)
	_feud_ends(d, b, msgs)


## A feud with kin is short: enough raids beaten, or `raid_max` of them, and it is over.
static func _feud_ends(d: GameDynasty, b: Dictionary, msgs: Array) -> void:
	if str(b["mood"]) == "feud" and not b.has("raid") and (int(b["wins"]) >= int(setting("raid_wins")) or int(b["raids"]) >= int(setting("raid_max"))):
		b["mood"] = "cold"
		b["since"] = _year(d)
		_say(d, text("feud_over", _branch_vals(d, b)), msgs)


## A branch at peace comes home: its town with it, when the house has room for it and it is nobody's by now.
static func _returns(d: GameDynasty, b: Dictionary, msgs: Array) -> void:
	GameFamilyDrama._drop(d, "branches", b)
	var near := d.gen - int(b["gen"]) <= 1
	var line := text("returns" if near else "returns_kin", _branch_vals(d, b))
	if b.has("town") and not GameKingdom.holds(d, str(b["town"]["id"])) and GameKingdom.holdings(d).size() < int(GameKingdom.data()["limits"]["holdings"]):
		var row: Dictionary = (b["town"] as Dictionary).duplicate()
		row.merge({"kind": "town", "order": GameKingdom._n("order", "start"), "low": 0, "tax": "fair", "share": 0, "chest": 0, "feast": -1})
		GameKingdom._put(d, "regard", GameKingdom.courted(d).filter(func(r): return str(r["id"]) != str(row["id"])))
		GameKingdom._put(d, "holdings", GameKingdom.holdings(d) + [row])
		GameLeague.on_held(d, str(row["id"]))
		line += " " + text("returns_town", _branch_vals(d, b))
	if near:
		_kin(d, b, "returned")
	_say(d, line, msgs)


# ---------------------------------------------------------------- the years

## One whole year `y` (GameFamilyDrama.on_year): a dispute left unanswered, the branches, a hint of what is coming.
static func on_year(d: GameDynasty, y: int, msgs: Array) -> void:
	var s := _state(d)
	if not s.has("since"):
		s["since"] = y
	if d.battle != null:   # (a duel or a raid is being fought: it is not decided behind the heir's back)
		return
	var q := dispute(d)
	if not q.is_empty() and y > int(q["until"]):
		if bool(q["kid"]):   # whoever speaks for a child has the council called, and what it finds is done
			if not bool(q["refused"]):
				_say(d, _council(d), msgs)
			if not dispute(d).is_empty():
				_say(d, _share(d), msgs)
		else:
			_say(d, _walks_out(d), msgs)
	for b in branches(d).duplicate():
		if d.gen - int(b["gen"]) >= int(setting("branch_gens")):
			GameFamilyDrama._drop(d, "branches", b)
			_say(d, text("branch_forgotten", _branch_vals(d, b)), msgs)
		elif str(b["mood"]) == "feud":
			if b.has("raid"):
				if y > int(b["raid"]):
					_raided(d, b, msgs)
			elif _dice(d, ["raid", str(b["name"]), y]).randf() < setting("raid_yearly"):
				b["raid"] = y + 1
				b["raids"] = int(b["raids"]) + 1
				_say(d, text("raid_told", _branch_vals(d, b)), msgs)
		elif str(b["mood"]) == "warm" and y >= int(b["since"]) + int(setting("return_after")) and _dice(d, ["home", str(b["name"]), y]).randf() < setting("return_yearly"):
			_returns(d, b, msgs)
	for p in GameFamilyDrama._list(d, "pledges").duplicate():
		var c := GameFamilyDrama._home(d, int(p["id"]))
		if c == null or p.has("town") and not GameKingdom.holds(d, str(p["town"])):
			GameFamilyDrama._drop(d, "pledges", p)
			if c != null:
				_say(d, text("pledge_lapses", {"town": p["name"], "name": c.name, "heir": d.heir.name}), msgs)
	_hint(d, msgs)


## A grown child who has grown sorer than anyone has said is spoken of in the journal, once for each step of it, and one of them a year.
static func _hint(d: GameDynasty, msgs: Array) -> void:
	if not GameFamilyDrama._list(d, "matches").is_empty():   # (a wedding to come is all anybody talks of)
		return
	for x in sorest(d):
		var step := MOODS.find(mood(int(x["sore"])))
		var c: GameHeir = x["c"]
		if step <= int(heed(d, c.id).get("told", 0)):
			continue
		_heed(d, c.id, 0)
		heed(d, c.id)["told"] = step
		_say(d, text("hint_" + MOODS[step], {"name": c.name, "other": likely(d).name}), msgs)
		return


## The grown children at home who mind who is likely to be chosen, the sorest first: [{c, sore}].
static func sorest(d: GameDynasty) -> Array:
	var out: Array = []
	var first := likely(d) if on(d) and d.state == "life" else null
	if first == null or kid_of(d, first) and _named(d) != first.id:
		return out   # (nobody minds before there is anybody to mind)
	for c in GameFamilyDrama.at_home(d):
		if c == first or kid_of(d, c) or not GameFamilyDrama._row(d, "matches", "id", c.id).is_empty():
			continue
		var n := sore(d, c, first)
		if mood(n) != "calm":
			out.append({"c": c, "sore": n})
	out.sort_custom(func(a, b): return int(a["sore"]) > int(b["sore"]) if int(a["sore"]) != int(b["sore"]) else a["c"].id < b["c"].id)
	return out


# ---------------------------------------------------------------- words for the panel

static func claim_line(d: GameDynasty, c: GameHeir) -> String:
	var n := claim(d, c)
	var first := likely(d)
	var bits := {"name": c.name, "claim": text("claim_strong" if n >= 50 else ("claim_fair" if n >= 30 else "claim_weak")),
		"wish": text("wish_" + str(wish(d, c)["id"])) if heed(d, c.id).has("talk") else text("wish_unknown"),
		"mood": text("mood_first") if c == first else text("mood_" + mood(sore(d, c, first)))}
	var p := pledge_of(d, c)
	if not p.is_empty():
		bits["mood"] += "; " + text("pledge_" + str(p["kind"]), {"town": p.get("name", "")})
	return text("claim_line", bits)


# ---------------------------------------------------------------- one way in, for the screens, the replays and the bot

## Does one of COMMANDS: `who` is a child's id, or a branch's place in the list; `what` a kind of promise. Returns {ok, message}.
static func command(d: GameDynasty, what: String, who: int = -1, kind: String = "") -> Dictionary:
	if what == "begin":
		if d.state != "life" or d.heir == null or d.heir.spouse == null:
			return _no(text("busy"))
		GameFamilyDrama.begin(d)
		return {"ok": on(d), "message": ""}
	if not _free(d) or d.has_pending_event():
		return _no(text("busy"))
	if what in ["council", "share", "town", "duel", "go"]:
		return settle(d, what)
	if what in ["peace", "ride", "walls"]:
		var b: Dictionary = branches(d)[who] if who >= 0 and who < branches(d).size() else {}
		return peace(d, b) if what == "peace" else (ride(d, b) if what == "ride" else walls(d, b))
	var c := GameFamilyDrama.child(d, who)
	match what:
		"name":
			return GameFamilyDrama.name_heir(d, c)
		"talk":
			return talk(d, c)
		"gift":
			return gift(d, c)
		"pledge":
			return pledge(d, c, kind)
		"unpledge":
			return unpledge(d, c)
		"contest":
			return contest(d, c)
		"honour":
			return honour(d, c)
	return _no(text("busy"))


## The autopilot's part (GameBot.step): it hears the sore, gives them what it can afford, and answers a dispute with a council, then a share.
## Nothing at all, and no dice, for a house without any of this.
static func autopilot(d: GameDynasty) -> void:
	if not _free(d) or d.has_pending_event():
		return
	GameFamilyDrama.note_children(d)
	if not dispute(d).is_empty():
		if command(d, "council")["ok"] and dispute(d).is_empty():
			return
		command(d, "share")
	for i in branches(d).size():
		if str(branches(d)[i]["mood"]) != "warm" and d.heir.gold >= 4 * peace_cost(d, branches(d)[i]):
			command(d, "peace", i)
	for x in sorest(d):
		var c: GameHeir = x["c"]
		command(d, "talk", c.id)
		if d.heir.gold >= 4 * gift_cost(d):
			command(d, "gift", c.id)
		if mood(int(x["sore"])) in ["sore", "bitter"] and pledge_of(d, c).is_empty():
			var want := str(wish(d, c).get("pledge", "gold"))
			command(d, "pledge", c.id, want if pledge_error(d, c, want) == "" else "gold")


## Which candidate the autopilot chooses: the one named, else the first nobody would dispute, else the first.
static func bot_pick(d: GameDynasty) -> int:
	if not on(d):
		return 0
	var named := d.candidates.find_custom(func(c): return c.id == _named(d))
	if named >= 0:
		return named
	for i in d.candidates.size():
		if rival_for(d, i).is_empty():
			return i
	return 0


# ---------------------------------------------------------------- saving

## The saved part of the drama that is this module's, made safe (GameFamilyDrama.load_into, after its own): anything damaged is left out, and
## a dispute or a branch comes back only whole.
static func load_into(src: Dictionary, s: Dictionary) -> void:
	if GameLoad.is_num(src.get("since")):
		s["since"] = GameLoad.whole(src["since"], 0)
	var rows: Array = []
	for r in GameLoad.dicts(src.get("heed")):
		if GameFamilyDrama._id(r.get("id")):
			var top := int(setting("heed_max"))
			var row := {"id": int(r["id"]), "n": GameLoad.whole(r.get("n"), 0, -top, top)}
			for k in ["talk", "gift", "contest"]:
				if GameLoad.is_num(r.get(k)):
					row[k] = GameLoad.whole(r[k], 0)
			if GameLoad.is_num(r.get("told")):
				row["told"] = GameLoad.whole(r["told"], 0, 0, MOODS.size() - 1)
			rows.append(row)
	GameFamilyDrama._keep(s, "heed", rows, {})
	rows = []
	for r in GameLoad.dicts(src.get("pledges")):
		var kind := GameLoad.text(r.get("kind"))
		if not GameFamilyDrama._id(r.get("id")) or kind not in PLEDGES or kind == "town" and GameLoad.text(r.get("town")) == "":
			continue
		var row := {"id": int(r["id"]), "kind": kind}
		if kind == "town":
			row.merge({"town": GameLoad.text(r["town"]), "name": GameLoad.text(r.get("name"), GameLoad.text(r["town"]))})
		rows.append(row)
	GameFamilyDrama._keep(s, "pledges", rows, {})
	var q := GameLoad.dict(src.get("dispute"))
	if _load_who(q):
		var voices: Array = []
		for v in GameLoad.dicts(q.get("voices")).slice(0, 4):
			if GameLoad.text(v.get("name")) != "":
				voices.append({"name": GameLoad.text(v["name"]), "for": GameLoad.flag(v.get("for"))})
		s["dispute"] = {"name": q["name"], "race_id": q["race_id"], "class_id": q["class_id"], "kid": GameLoad.flag(q.get("kid"), true), "speaker": GameLoad.text(q.get("speaker"), text("speaker_steward")),
			"sore": GameLoad.whole(q.get("sore"), 60, 0, 100), "gap": GameLoad.whole(q.get("gap"), 0, -100, 100), "voices": voices, "until": GameLoad.whole(q.get("until"), 0), "refused": GameLoad.flag(q.get("refused"))}
	rows = []
	for r in GameLoad.dicts(src.get("branches")):
		if not _load_who(r) or GameLoad.text(r.get("mood")) not in BRANCH_MOODS or GameLoad.text(r.get("seat")) == "":
			continue
		var b := {"name": r["name"], "race_id": r["race_id"], "class_id": r["class_id"], "gen": GameLoad.whole(r.get("gen"), 1, 1), "since": GameLoad.whole(r.get("since"), 0), "mood": r["mood"],
			"wins": GameLoad.whole(r.get("wins"), 0, 0, 100), "raids": GameLoad.whole(r.get("raids"), 0, 0, 100), "seat": r["seat"]}
		if GameLoad.is_num(r.get("raid")) and r["mood"] == "feud":
			b["raid"] = GameLoad.whole(r["raid"], 0)
		var t := GameLoad.dict(r.get("town"))
		var at := GameKingdom._load_place(t, {}) if not t.is_empty() and not GameSettle.is_own(GameLoad.text(t.get("id"))) else {}
		if not at.is_empty():
			b["town"] = {"id": at["id"], "name": at["name"], "x": at["x"], "z": at["z"], "arch": at["arch"], "since": GameLoad.whole(t.get("since"), 0, 0),
				"paid": GameLoad.whole(t.get("paid"), 0, 0, GameKingdom.GOLD_MAX), "homes": GameLoad.whole(t.get("homes"), GameKingdom._n("charter", "homes"), 1, 200)}
		rows.append(b)
	if not rows.is_empty():
		s["branches"] = rows.slice(0, int(setting("branch_max")))


static func _load_who(v: Dictionary) -> bool:
	return GameLoad.text(v.get("name")) != "" and GameData.races.has(GameLoad.text(v.get("race_id"))) and GameData.classes.has(GameLoad.text(v.get("class_id")))


# ---------------------------------------------------------------- data check

static func validate() -> Array:
	var bad: Array = []
	var dat := data()
	for k in ["settings", "wishes", "seats", "text"]:
		if not dat.has(k):
			return ["heirship.json has no %s" % k]
	var s: Dictionary = dat["settings"]
	for k in s:
		var spans: bool = k in ["claim_age", "contest_odds", "council_odds", "duel_level"]
		if spans != (typeof(s[k]) == TYPE_ARRAY) or not (s[k] if spans else [s[k]]).all(func(n): return GameLoad.is_num(n)):
			return ["heirship.json: setting %s must be %s" % [k, "a list of numbers" if spans else "a number"]]
	for k in ["contest_odds", "council_odds", "duel_level"]:
		if s[k].size() != 2 or float(s[k][0]) > float(s[k][1]) or float(s[k][0]) <= 0.0 or k != "duel_level" and float(s[k][1]) >= 1.0:
			bad.append("heirship.json: %s must be [lo, hi], and no odds are certain" % k)
	if s["claim_age"].is_empty():
		bad.append("heirship.json: claim_age needs a figure for the eldest")
	for k in LEAST:
		if float(s[k]) < float(LEAST[k]):
			bad.append("heirship.json: %s must be %s or more" % [k, str(LEAST[k])])
	for k in MOST:
		if float(s[k]) > float(MOST[k]) or float(s[k]) < 0.0:
			bad.append("heirship.json: %s must be 0 to %s, so that no quarrel ruins a house" % [k, str(MOST[k])])
	for k in ["raid_yearly", "return_yearly", "duel_hurt"]:
		if float(s[k]) <= 0.0 or float(s[k]) > 1.0:
			bad.append("heirship.json: %s must be above 0, up to 1" % k)
	if not (float(s["sore_uneasy"]) < float(s["sore_sore"]) and float(s["sore_sore"]) < float(s["sore_dispute"]) and float(s["sore_dispute"]) < float(s["sore_bitter"])):
		bad.append("heirship.json: sore_uneasy, sore_sore, sore_dispute and sore_bitter must rise: it shows before it breaks")
	var seen := {}
	for w in GameLoad.dicts(dat["wishes"]):
		var id := str(w.get("id", ""))
		if id == "" or seen.has(id) or not GameLoad.is_num(w.get("weight")) or float(w["weight"]) <= 0.0 or not GameLoad.is_num(w.get("sore")) or w.has("pledge") and w["pledge"] not in PLEDGES:
			bad.append("heirship.json: wish '%s' needs its own id, a weight, a sore and a pledge that can be made" % id)
		seen[id] = true
		for k in ["wish_", "talk_"]:
			if not dat["text"].has(k + id):
				bad.append("heirship.json: no words for %s%s" % [k, id])
	if seen.is_empty():
		bad.append("heirship.json: no wishes")
	if GameLoad.strs(dat["seats"]).size() <= int(s["branch_max"]):
		bad.append("heirship.json: more seats than branches are needed")
	if GameCombat.creature_def("bandit").is_empty():
		bad.append("heirship.json: a duel and hired swords need the creature 'bandit'")
	return bad
