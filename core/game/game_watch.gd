## The kingdom, stage 3: the Watch (data/world/watch.json; the section ui/play/kingdom_watch.gd of the Kingdom panel). The house hires a
## watch for its towns and hosts come against them: one is told a whole year ahead, then stands before the town as an event (`town_invasion`
## in events.json, marked `kingdom`) that asks whether the watch is trusted, the heir leads, or the host is paid off.
## STATE: `watch` in a holding (written only once there is something to say of it, in the order of BLANK): `n` people of grade `grade`, the
## paid years they have at it (`paid`), the year their `captain` was made (-1: none), how many were `hired` in `year`, the year the town
## last fell (`lost`) and the year it was occupied (`taken`), both -1 for never, by whom (`foe`, `rival`), the year the heir last `tried`
## to free it, how many homes stand empty since (`gone`) and how often a host was paid off (`bought`). And `kingdom.threat`:
## {id, foe, rival, force (hundredths), year (it was told), come (the year it arrived, -1 before), last (the year of the last one)}.
## THE RULES ARE THOSE OF `kingdom_gen` LAWS (2): a house on 1 has no watch to hire and no host ever comes, until the player adopts the new
## laws on the panel. Rolls are keyed on the seed, the town and the year, never the dynasty's dice; the fights are the usual battles.
## WHAT IS SEEN IS RECKONED ONCE: `trust` has one keyed roll. The heir who leads and is beaten, or flees, leaves the town to that same roll, so
## leading is never worse for the town than trusting, and costs the heir the ride and the risk. In the open world GameTownGuard shows it.
## The threat stays until it is settled (`_settle`): an heir who dies on the way, or a save that lost its fight, finds it waiting again.
## Nobody under 18 rules: no host comes or is told then, and those years do not count toward losing an occupied town.
class_name GameWatch
extends RefCounted

const PATH := "res://data/world/watch.json"
const LAWS := 2
const HOWS := ["trust", "lead", "pay"]   # what an event's outcome `defend_town` may be
const BLANK := {"n": 0, "grade": 0, "paid": 0, "captain": -1, "hired": 0, "year": -1, "lost": -1, "taken": -1, "foe": "", "rival": "", "tried": -1, "gone": 0, "bought": 0}

static var _cache: Dictionary = {}


static func data() -> Dictionary:
	if _cache.is_empty():
		_cache = GameData.load_json(PATH)
	return _cache


static func text(key: String, vals: Dictionary = {}) -> String:
	return str(data()["text"][key]).format(vals)


## The same said of one holding: a settlement has no gates, so some lines have words of their own for it (`<key>_open`).
static func told_of(h: Dictionary, key: String, vals: Dictionary = {}) -> String:
	return text(key + "_open" if h.has("site") and data()["text"].has(key + "_open") else key, vals)


static func _n(part: String, key: String) -> int:
	return int(data()[part][key])


static func _f(part: String, key: String) -> float:
	return float(data()[part][key])


static func _pct(f: float) -> String:
	return GameText.num(int(round(f * 100.0)))


# ---------------------------------------------------------------- the state

static func laws(d: GameDynasty) -> bool:
	return d.kingdom_gen >= LAWS


## The watch of a holding as it is written (to read only: `_write` changes it).
static func of(h: Dictionary) -> Dictionary:
	return h.get("watch", BLANK)


static func _write(h: Dictionary, changes: Dictionary) -> void:
	var w := {}
	for k in BLANK:
		w[k] = changes.get(k, of(h)[k])
	if w == BLANK:
		h.erase("watch")
	else:
		h["watch"] = w
	GameSettle.changed()   # (a settlement's buildings show it when it falls and when it is freed)


## Whether a town is held against the house: it pays nothing and hears nobody until it is freed.
static func occupied(h: Dictionary) -> bool:
	return h.has("watch") and int(h["watch"]["taken"]) >= 0


## The host that has been told of or stands before a town, {} for none.
static func threat(d: GameDynasty) -> Dictionary:
	var t: Dictionary = d.kingdom.get("threat", {})
	return t if str(t.get("id", "")) != "" else {}


static func last(d: GameDynasty) -> int:
	return int((d.kingdom.get("threat", {}) as Dictionary).get("last", -1))


static func _put_threat(d: GameDynasty, id: String, foe: String, rival: String, force: int, year: int, come: int, last_year: int) -> void:
	if id == "":
		GameLeague.riders_home(d)
	GameKingdom._put(d, "threat", {} if id == "" and last_year < 0 else {"id": id, "foe": foe, "rival": rival, "force": force, "year": year, "come": come, "last": last_year})


## The town whose event waits for its answer now, "" for none.
static func waiting(d: GameDynasty) -> String:
	if d.pending_event.is_empty() or str(d.pending_event.get("id", "")) != str(data()["event"]) or str(d.pending_event.get("stage", "")) == "result":
		return ""
	return str(threat(d).get("id", ""))


## Whether the waiting event is this one with nothing behind it (a damaged save): GameEvents lets it go.
static func stale(d: GameDynasty) -> bool:
	return str(d.pending_event.get("id", "")) == str(data()["event"]) and str(d.pending_event.get("stage", "")) != "result" and waiting(d) == ""


## Who a host is, by its kind and, for a rival's, its house.
static func who(d: GameDynasty, foe: String, rival: String) -> String:
	return str(data()["foes"].get(foe, data()["foes"]["bandits"])["who"]).format({"house": GameRivals.house_name(d, rival) if rival != "" else ""})


static func host(d: GameDynasty) -> String:
	var t := threat(d)
	return who(d, str(t.get("foe", "")), str(t.get("rival", "")))


static func holder(d: GameDynasty, h: Dictionary) -> String:
	return who(d, str(of(h)["foe"]), str(of(h)["rival"]))


# ---------------------------------------------------------------- the watch

static func grade(i: int) -> Dictionary:
	return data()["grades"][clampi(i, 0, data()["grades"].size() - 1)]


static func _pay(d: GameDynasty, n: int, g: int, captain: bool) -> int:
	var base := float(n) * float(grade(g)["pay"]) + (_f("watch", "captain") if captain else 0.0)
	return 0 if base <= 0.0 else GameKingdom._gold(d, base)


## What a holding's watch costs a year, less what the law of the realm takes off it (GameCrown).
static func wages(d: GameDynasty, h: Dictionary) -> int:
	return roundi(float(_pay(d, int(of(h)["n"]), int(of(h)["grade"]), int(of(h)["captain"]) >= 0)) * GameCrown.wage_mult(d))


## How many people of a grade make a full watch for a town (more add nothing).
static func full(h: Dictionary, g: int) -> int:
	return mini(_n("watch", "max"), ceili(_full(h) / float(grade(g)["counts"])))


static func _full(h: Dictionary) -> float:
	return _f("defence", "full_base") + float(h["homes"]) / _f("defence", "homes_per_guard")


static func captain_name(d: GameDynasty, h: Dictionary) -> String:
	var i := absi(hash([d.seed_value, "watch_captain", h["id"], int(of(h)["captain"])]))
	var given: Array = GameData.names["given"]
	var sur: Array = GameData.names["surnames"]
	var name := str(sur[(i / 97) % sur.size()])
	if name == d.dynasty_name:   # (no kin of the house)
		name = str(sur[(i / 97 + 1) % sur.size()])
	return "%s %s" % [given[i % given.size()], name]


## Why nothing of a town's watch can be changed now, "" when it can.
static func _shut(d: GameDynasty, id: String) -> String:
	var h := GameKingdom.holding(d, id)
	if h.is_empty() or not laws(d) or GameKingdom._busy(d):
		return GameKingdom.text("busy")
	return GameKingdom.shut_error(d, h)


## Gold for a town: from its own chest when that can pay the whole, else from the heir's purse.
static func _chest_pays(h: Dictionary, gold: int) -> bool:
	return int(h["chest"]) >= gold


static func _spend(d: GameDynasty, h: Dictionary, gold: int) -> void:
	if _chest_pays(h, gold):
		h["chest"] = int(h["chest"]) - gold
	else:
		d.heir.gold -= gold


static func _can_pay(d: GameDynasty, h: Dictionary, gold: int) -> String:
	return "" if _chest_pays(h, gold) or d.heir.gold >= gold else text("gold_short", {"gold": GameText.num(gold)})


static func hire_gold(d: GameDynasty, h: Dictionary, n: int = 1) -> int:
	return _pay(d, n, int(of(h)["grade"]), false)


static func hire_error(d: GameDynasty, id: String, n: int = 1) -> String:
	var why := _shut(d, id)
	if why != "":
		return why
	var h := GameKingdom.holding(d, id)
	var w := of(h)
	if n < 1 or int(w["n"]) + n > _n("watch", "max"):
		return text("hire_max", {"n": GameText.num(int(w["n"]))})
	if (int(w["hired"]) if int(w["year"]) == GameKingdom._year(d) else 0) + n > _n("watch", "hire_year"):
		return text("hire_year")
	return _can_pay(d, h, hire_gold(d, h, n))


## Takes people on at the grade the watch has: a year's pay down.
static func hire(d: GameDynasty, id: String, n: int = 1) -> Dictionary:
	var why := hire_error(d, id, n)
	if why != "":
		return GameKingdom._no(why)
	var h := GameKingdom.holding(d, id)
	var w := of(h)
	_spend(d, h, hire_gold(d, h, n))
	var y := GameKingdom._year(d)
	# new hands know less: the paid years are shared out among more people
	_write(h, {"n": int(w["n"]) + n, "paid": int(w["paid"]) * int(w["n"]) / (int(w["n"]) + n), "hired": (int(w["hired"]) if int(w["year"]) == y else 0) + n, "year": y})
	return GameKingdom._ok(d, text("hired", {"n": GameText.num(n), "town": h["name"]}))


static func dismiss(d: GameDynasty, id: String, n: int = 1) -> Dictionary:
	var why := _shut(d, id)
	var h := GameKingdom.holding(d, id)
	if why != "" or n < 1 or n > int(of(h)["n"]):
		return GameKingdom._no(why if why != "" else GameKingdom.text("busy"))
	_lose(h, n)
	return GameKingdom._ok(d, text("dismissed", {"n": GameText.num(n), "town": h["name"]}))


## `n` people fewer. A watch too small to lead has no captain; with nobody left it starts again as militia.
static func _lose(h: Dictionary, n: int) -> void:
	var left := maxi(0, int(of(h)["n"]) - n)
	var to := {"n": left}
	if left < _n("watch", "captain_min"):
		to["captain"] = -1
	if left == 0:
		to.merge({"grade": 0, "paid": 0})
	_write(h, to)


static func raise_error(d: GameDynasty, id: String) -> String:
	var why := _shut(d, id)
	if why != "":
		return why
	var h := GameKingdom.holding(d, id)
	var w := of(h)
	if int(w["n"]) <= 0:
		return GameKingdom.text("busy")
	if int(w["grade"]) >= data()["grades"].size() - 1:
		return text("raise_top")
	var wait := _n("watch", "train_years") - int(w["paid"])
	if wait > 0:
		return text("raise_wait_one" if wait == 1 else "raise_wait", {"n": GameText.num(wait), "grade": grade(int(w["grade"]) + 1)["one"]})
	return _can_pay(d, h, raise_gold(d, h))


## What the next grade costs more a year (paid at once for the first).
static func raise_gold(d: GameDynasty, h: Dictionary) -> int:
	var w := of(h)
	return maxi(1, _pay(d, int(w["n"]), int(w["grade"]) + 1, false) - _pay(d, int(w["n"]), int(w["grade"]), false))


static func raise_grade(d: GameDynasty, id: String) -> Dictionary:
	var why := raise_error(d, id)
	if why != "":
		return GameKingdom._no(why)
	var h := GameKingdom.holding(d, id)
	_spend(d, h, raise_gold(d, h))
	_write(h, {"grade": int(of(h)["grade"]) + 1, "paid": 0})
	return GameKingdom._ok(d, text("raised", {"town": h["name"], "grade": grade(int(of(h)["grade"]))["one"]}))


static func captain_error(d: GameDynasty, id: String) -> String:
	var why := _shut(d, id)
	if why != "":
		return why
	var h := GameKingdom.holding(d, id)
	if int(of(h)["n"]) < _n("watch", "captain_min"):
		return text("captain_min", {"n": GameText.num(_n("watch", "captain_min"))})
	return _can_pay(d, h, _pay(d, 0, 0, true)) if int(of(h)["captain"]) < 0 else ""


## Appoints a captain (a year's pay down), or lets the one there go.
static func captain(d: GameDynasty, id: String) -> Dictionary:
	var why := captain_error(d, id)
	if why != "":
		return GameKingdom._no(why)
	var h := GameKingdom.holding(d, id)
	if int(of(h)["captain"]) >= 0:
		var was := captain_name(d, h)
		_write(h, {"captain": -1})
		return GameKingdom._ok(d, text("captain_gone", {"name": was, "town": h["name"]}))
	_spend(d, h, _pay(d, 0, 0, true))
	_write(h, {"captain": maxi(0, GameKingdom._year(d))})
	return GameKingdom._ok(d, text("captain_made", {"name": captain_name(d, h), "town": h["name"]}))


## The year's pay has been met, or not (GameKingdom.on_years, which takes it before the house has its share): unpaid, part of them leave.
static func paid(h: Dictionary, was: bool, told: Array) -> void:
	var n := int(of(h)["n"])
	if n <= 0:
		return
	if was:
		_write(h, {"paid": mini(99, int(of(h)["paid"]) + 1)})
		return
	var go := ceili(float(n) * _f("watch", "leave"))
	_lose(h, go)
	told.append(text("unpaid_one" if go == 1 else "unpaid", {"town": h["name"], "n": GameText.num(go)}))


# ---------------------------------------------------------------- the defence

## A town's defence: GameDefence.strength of its watch, its people, its captain and its walls: {share, lines}. A chartered town is walled;
## a settlement stands open.
static func defence_of(h: Dictionary) -> Dictionary:
	var w := of(h)
	var r: Dictionary = data()["defence"]
	var walled := str(h["kind"]) == "town"
	return GameDefence.strength({
		"guards": minf(1.0, float(w["n"]) * float(grade(int(w["grade"]))["counts"]) / _full(h)) * float(r["guards_max"]),
		"defenders": [float(h["homes"]) / float(r["folk_homes"])],
		"captain": 1.0 if int(w["captain"]) >= 0 else 0.0,
		"walls": float(r["town_walls"]) if walled else float(GameWorks.walls(h)),
		"gates": float(r["town_gates"]) if walled or GameWorks.walls(h) > 0 else 0.0,
	}, r)


## The strength of its own a town has; `stood` is what a host meets.
static func strength(h: Dictionary) -> float:
	return float(defence_of(h)["share"])


## How a town stands against the host that is after it: its own defence and any allies' riders beside it (GameLeague).
static func stood(d: GameDynasty, h: Dictionary) -> Dictionary:
	return GameLeague.stand(d, h, defence_of(h))


static func word(share: float) -> String:
	return text("word_" + ["weak", "fair", "strong", "great"][clampi(int(floor(share * 4.0)), 0, 3)])


## The chance that a town left to its watch beats off a host of `force` (hundredths).
static func odds(h: Dictionary, force: int) -> float:
	return _odds(strength(h), force)


static func _odds(share: float, force: int) -> float:
	return GameDefence.against(share, float(force) / 100.0) * _f("outcome", "beat_max")


## The odds against the host told of or come, for the town it is after.
static func threat_odds(d: GameDynasty) -> float:
	return _odds(float(stood(d, GameKingdom.holding(d, str(threat(d)["id"])))["share"]), int(threat(d)["force"]))


# ---------------------------------------------------------------- the years

## The chance in a year that a host sets out against a holding: more homes draw it, a good defence puts it off, and a town that has just
## fallen draws the next.
static func chance(h: Dictionary, y: int) -> float:
	if occupied(h) or int(h["homes"]) < _n("invasion", "min_homes"):
		return 0.0
	return minf(_f("invasion", "max"), _f("invasion", "yearly") + _f("invasion", "per_home") * float(h["homes"])) * (1.0 - _f("invasion", "deter") * strength(h)) * (_f("invasion", "again") if int(of(h)["lost"]) >= 0 and y - int(of(h)["lost"]) <= _n("outcome", "twice") else 1.0)


## The kingdom's year `y` (GameKingdom.on_years, after its towns' own). `first` is the first year of this stretch of time: what was told in
## it cannot come in it, so an action of many years brings one host at most, and never one the player has not heard of.
static func on_realm_year(d: GameDynasty, y: int, first: int, told: Array) -> void:
	var grown := d.heir.age - (d.world.year - float(y)) >= float(GameKingdom.ADULT)
	for h in GameKingdom.holdings(d).duplicate():
		if h.has("watch"):
			_after_year(d, h, y, grown, told)
	if not laws(d) or not grown or d.kingdom.has("fight") or GameCreative.safe(d):
		return
	var t := threat(d)
	if t.is_empty():
		if not d.has_pending_event():
			_roll(d, y, told)
		return
	if waiting(d) != "":
		if y > int(t["come"]) + _n("invasion", "wait") - 1 and not d.pending_event.has("riding"):   # nobody answered for a year
			d.pending_event = {}
			told.append(text("left_alone", {"town": GameKingdom.holding(d, str(t["id"]))["name"]}))
			told.append_array(_trust(d, y).map(func(l): return l["t"]))
		return
	if str(t["rival"]) != "" and not _hostile(d, str(t["rival"])):
		told.append(text("rival_down", {"house": GameRivals.house_name(d, str(t["rival"])), "town": GameKingdom.holding(d, str(t["id"]))["name"]}))
		_put_threat(d, "", "", "", 0, -1, -1, last(d))
		return
	if int(t["year"]) >= first or d.has_pending_event() or not GameMartial.siege(d).is_empty():
		return
	if GameEvents.begin(d, str(data()["event"]), "kingdom"):
		var h := GameKingdom.holding(d, str(t["id"]))
		if not bool(GameFarTravel.is_far_town(str(h["id"]))) and str(h["kind"]) == "town":
			d.pending_event["place"] = h["id"]
		d.pending_event["town"] = h["name"]
		d.pending_event["foe"] = host(d)
		_put_threat(d, str(t["id"]), str(t["foe"]), str(t["rival"]), int(t["force"]), int(t["year"]), y, y)
		told.append(text("comes", {"who": GameKingdom.sentence(host(d)), "town": h["name"]}))


## What a year does to a town that has fallen: those who fled come home once it is calm, and an occupied one is a year nearer its loss.
static func _after_year(d: GameDynasty, h: Dictionary, y: int, grown: bool, told: Array) -> void:
	var w := of(h)
	if not occupied(h):
		if int(w["n"]) == 0 and int(w["year"]) >= 0 and int(w["year"]) < y:   # (whom it hired once is nothing to keep)
			_write(h, {"hired": 0, "year": -1})
		if int(w["gone"]) > 0 and int(h["order"]) >= _n("outcome", "return_order"):
			h["homes"] = int(h["homes"]) + 1
			_write(h, {"gone": int(w["gone"]) - 1})
			if int(of(h)["gone"]) == 0:
				told.append(text("home_again", {"town": h["name"]}))
		return
	if y <= int(w["taken"]) or str((d.kingdom.get("fight", {}) as Dictionary).get("id", "")) == str(h["id"]):   # (nor is it lost while the heir is fighting for it)
		return
	if not grown:
		_write(h, {"taken": int(w["taken"]) + 1})
		return
	var left := years_left(h, y)
	if left <= 0:
		GameKingdom._leave(d, str(h["id"]))
		told.append(text("gone", {"town": h["name"], "house": d.dynasty_name}))
	else:
		told.append(text("taken_year_one" if left == 1 else "taken_year", {"town": h["name"], "who": holder(d, h), "n": GameText.num(left)}))


## The years left to win an occupied town back.
static func years_left(h: Dictionary, y: int) -> int:
	return int(of(h)["taken"]) + _n("outcome", "win_back") - y


static func _hostile(d: GameDynasty, id: String) -> bool:
	return GameRaids.new_rules(d) and id in GameRivals.ids() and GameRivals.relation(d, id) <= int(GameRivals.setting("raid_below")) and not GameMatches.is_kin_house(d, id)


static func _roll(d: GameDynasty, y: int, told: Array) -> void:
	if last(d) >= 0 and y + 1 - last(d) < _n("invasion", "rest"):
		return
	var pick := {}
	var best := 1.0
	var dice: RandomNumberGenerator = null
	for h in GameKingdom.holdings(d):
		var c := chance(h, y)
		if c <= 0.0 or y - int(h["since"]) < _n("invasion", "grace") or GameCrown.is_back(d, str(h["id"])):   # (no host against a town held back: one trouble at a time)
			continue
		var r := RandomNumberGenerator.new()
		r.seed = hash([d.seed_value, "invasion", h["id"], y])
		var x := r.randf() / c   # under 1: a host sets out; the surest of them is the one that does
		if x < best:
			best = x
			pick = h
			dice = r
	if pick.is_empty():
		return
	var foe := _kind(d, pick, dice)
	var rival := ""
	if bool(data()["foes"][foe].get("rival", false)):
		var ids := GameRivals.ids().filter(func(i): return _hostile(d, str(i)))
		rival = str(ids[dice.randi() % ids.size()])
	var span: Array = data()["foes"][foe]["force"]
	_put_threat(d, str(pick["id"]), foe, rival, dice.randi_range(int(span[0]), int(span[1])), y, -1, last(d))
	told.append(text("threat", {"who": GameKingdom.sentence(host(d)), "town": pick["name"]}))


## Which kind of host it is: by weight, the land round the town and the era; a rival house only while one is hostile and has not already set
## out against the home.
static func _kind(d: GameDynasty, h: Dictionary, r: RandomNumberGenerator) -> String:
	var land: Array = GameWorld.place(str(h["arch"])).get("biomes", []) if not h.has("site") else ["ruins"]   # (a settlement stands among old stones)
	var ids: Array = []
	var weights: Array = []
	var total := 0.0
	for id in data()["foes"]:
		var k: Dictionary = data()["foes"][id]
		if bool(k.get("rival", false)):
			if not GameRivals.threat(d).is_empty() or not GameRivals.ids().any(func(i): return _hostile(d, str(i))):
				continue
		elif creature(d, str(id)) == "":
			continue
		var w := float(k["weight"]) + (_land_weight() if (k.get("land", []) as Array).any(func(b): return b in land) else 0.0)
		ids.append(str(id))
		weights.append(w)
		total += w
	if ids.is_empty():
		return "bandits"
	var x := r.randf() * total
	for i in ids.size():
		x -= float(weights[i])
		if x < 0.0:
			return ids[i]
	return ids.back()


static func _land_weight() -> float:
	return float(data()["land_weight"])


## The creature a kind of host is made of in this era, "" when none of its own is alive in it.
static func creature(d: GameDynasty, foe: String) -> String:
	var era := d.era_gen()
	for id in data()["foes"].get(foe, data()["foes"]["bandits"])["foes"]:
		var c := GameCombat.creature_def(str(id))
		if int(c.get("min_gen", 1)) <= era and era <= int(c.get("max_gen", 1 << 30)):
			return str(id)
	return ""


## The creatures of a host, `n` of them (an era with none of its own lends one).
static func band(d: GameDynasty, foe: String, n: int) -> Array:
	var id := creature(d, foe)
	var out: Array = []
	for i in n:
		out.append(id if id != "" else GameSaga.era_foe(d))
	return out


# ---------------------------------------------------------------- the answer

## How the town of the waiting event stands, for the event's own page ("" for any other event).
static func event_line(d: GameDynasty) -> String:
	var id := waiting(d)
	if id == "":
		return ""
	var h := GameKingdom.holding(d, id)
	var share := float(stood(d, h)["share"])
	return text("event_line", {"town": h["name"], "word": word(share), "pct": _pct(share), "odds": _pct(threat_odds(d))})


## What a choice of the event says after its words: the odds, the ride or the price.
static func choice_note(d: GameDynasty, how: String) -> String:
	if waiting(d) == "":
		return ""
	var h := GameKingdom.holding(d, waiting(d))
	match how:
		"trust":
			return text("trust_note", {"pct": _pct(threat_odds(d))})
		"lead":
			return text("lead_note") if ride(d, h) <= 0.0 else text("lead_ride", {"time": ride_words(d, h)})
		"pay":
			var gold := price(d, h)
			return text("pay_note", {"gold": GameText.num(gold), "chest": GameText.num(mini(gold, int(h["chest"]))), "purse": GameText.num(maxi(0, gold - int(h["chest"]))), "heir": d.heir.name})
	return ""


static func choice_error(d: GameDynasty, how: String) -> String:
	if waiting(d) == "":
		return GameKingdom.text("busy")
	var h := GameKingdom.holding(d, waiting(d))
	return text("pay_short", {"gold": GameText.num(price(d, h))}) if how == "pay" and int(h["chest"]) + d.heir.gold < price(d, h) else ""


## Whether the heir stands in the town: the text game's place, or what the open world says (GameKingdom.note_at).
static func here(d: GameDynasty, id: String) -> bool:
	return GameKingdom.price_place(d) == id


## The years a ride to a town takes (by coach, GameTravelTime), 0 when the heir is there.
static func ride(d: GameDynasty, h: Dictionary) -> float:
	if here(d, str(h["id"])):
		return 0.0
	var a := GameWorldGen.anchor(d.world.location)
	var tiles := int(Vector2(int(h["x"]) - int(a.get("x", 0)), int(h["z"]) - int(a.get("z", 0))).length())
	return minf(float(data()["ride_max"]), GameTravelTime.days("coach", tiles) / GameTravelTime.days_per_year())


static func ride_words(d: GameDynasty, h: Dictionary) -> String:
	return GameTravelTime.words(ride(d, h) * GameTravelTime.days_per_year())


## What a host asks to go away: part of the chest, but never less than `pay_years` of the pay of a full watch, and more each time.
static func price(d: GameDynasty, h: Dictionary) -> int:
	var o: Dictionary = data()["outcome"]
	var least := maxf(float(o["pay_min"]), float(o["pay_years"]) * float(full(h, 1)) * float(grade(1)["pay"])) * pow(float(o["pay_step"]), float(of(h)["bought"]))
	return maxi(int(ceil(float(h["chest"]) * float(o["pay_share"]))), GameKingdom._gold(d, least))


## The event's answer (`defend_town` in an outcome): trust or pay settles it here, [{t, k}] for the event's page. A fight begins later
## (`begin_fight`, once the ride's time has passed).
static func answer(d: GameDynasty, how: String) -> Array:
	var id := waiting(d)
	if id == "":
		return []
	var h := GameKingdom.holding(d, id)
	match how:
		"trust":
			return _trust(d, GameKingdom._year(d))
		"pay":
			var gold := price(d, h)
			var chest := mini(gold, int(h["chest"]))
			h["chest"] = int(h["chest"]) - chest
			d.heir.gold -= gold - chest
			var by := _n("outcome", "pay_order")
			h["order"] = clampi(int(h["order"]) + by, 0, 100)
			_write(h, {"bought": mini(_n("outcome", "pay_top"), int(of(h)["bought"]) + 1)})
			var out := [{"t": text("paid", {"gold": GameText.num(gold), "who": host(d), "town": h["name"], "order": GameText.num(by)}), "k": "bad"}]
			return out + _settle(d, _n("outcome", "pay_feel"), {})
	return []


## The town is left to its watch: one roll, keyed on the town and the year the host was told of.
static func _trust(d: GameDynasty, y: int) -> Array:
	var t := threat(d)
	var h := GameKingdom.holding(d, str(t["id"]))
	var r := RandomNumberGenerator.new()
	r.seed = hash([d.seed_value, "invasion_held", t["id"], t["year"]])
	return _held(d, h, "held") if r.randf() < threat_odds(d) else _lost(d, h, y)


static func _held(d: GameDynasty, h: Dictionary, how: String) -> Array:
	var by := _n("outcome", "held_order")
	h["order"] = clampi(int(h["order"]) + by, 0, 100)
	_write(h, {"bought": 0})
	if how == "led":
		GameCrown.note_led(d)
	var out := [{"t": text(how, {"town": h["name"], "heir": d.heir.name, "who": GameKingdom.sentence(host(d)), "order": GameText.num(by)}), "k": "good"}]
	return out + _settle(d, int(GameRivals.setting("raid_held_feel")), {"kind": "town", "held": true, "led": how == "led"})


static func _lost(d: GameDynasty, h: Dictionary, y: int) -> Array:
	var o: Dictionary = data()["outcome"]
	var w := of(h)
	var t := threat(d)
	var gold := int(ceil(float(h["chest"]) * float(o["lost_chest"])))
	var homes := clampi(int(ceil(float(h["homes"]) * float(o["lost_homes"]))), 0, maxi(0, int(h["homes"]) - 1))
	var watch := ceili(float(w["n"]) * float(o["lost_watch"]))
	h["chest"] = int(h["chest"]) - gold
	h["homes"] = int(h["homes"]) - homes
	h["order"] = clampi(int(h["order"]) + int(o["lost_order"]), 0, 100)
	var twice := int(w["lost"]) >= 0 and y - int(w["lost"]) <= int(o["twice"])
	_write(h, {"lost": y, "gone": (int(w["gone"]) + homes) if str(h["kind"]) == "town" else 0})   # (a settlement's homes fill by its own settlers)
	_lose(h, watch)
	var out := [{"t": text("lost", {"who": GameKingdom.sentence(host(d)), "town": h["name"], "gold": GameText.num(gold), "homes": GameText.num(homes), "order": GameText.num(int(o["lost_order"]))}), "k": "bad"}]
	if watch > 0:
		out.append({"t": text("lost_watch", {"n": GameText.num(watch)}), "k": "bad"})
	if twice:
		_lose(h, int(of(h)["n"]))
		_write(h, {"taken": y, "foe": t["foe"], "rival": t["rival"], "tried": -1})
		out.append({"t": text("taken", {"town": h["name"], "who": host(d), "n": GameText.num(int(o["win_back"]))}), "k": "bad"})
	else:
		out.append({"t": text("lost_warn", {"town": h["name"], "n": GameText.num(int(o["twice"]))}), "k": "bad"})
	return out + _settle(d, int(GameRivals.setting("raid_taken_feel")), {"kind": "town", "held": false})


## The host is gone: the next cannot come for `rest` years. A rival house takes it as it takes a raid on the home. `end` is what the open
## world shows (GameDynasty.raid_end).
static func _settle(d: GameDynasty, feel: int, end: Dictionary) -> Array:
	var t := threat(d)
	_put_threat(d, "", "", "", 0, -1, -1, last(d))
	d.raid_end = end
	return GameRivals.shift(d, str(t["rival"]), feel) if str(t["rival"]) != "" else []


# ---------------------------------------------------------------- the fights

## The heir has come to the town and leads its defence (GameEvents, after the ride): the foes' names, [] when no fight began.
static func begin_fight(d: GameDynasty) -> Array:
	var t := threat(d)
	if t.is_empty() or d.state != "life" or d.battle != null:
		return []
	var h := GameKingdom.holding(d, str(t["id"]))
	var n := clampi(roundi(float(t["force"]) / 100.0 * _f("lead", "foes") * (1.0 - _f("lead", "shrink") * strength(h))), 1, _n("lead", "foes_max"))
	n = maxi(1, n - GameLeague.riders(d, str(h["id"])).size())   # (each ally's riders take one of them on)
	if not _fight(d, h, band(d, str(t["foe"]), n), _f("lead", "level_mult"), "lead"):
		return []
	d.battle_kind = "event"
	if str(t["rival"]) != "":
		GameRivals.shift(d, str(t["rival"]), _n("lead", "feel"), "blood")
	return d.battle.enemies.map(func(e): return e["name"])


## The level of the host before a town as the heir would meet it by leading the defence: the middle of what the fight rolls
## (GameDynasty.start_encounter gives each foe a tenth more or less).
static func host_level(d: GameDynasty, h: Dictionary) -> int:
	var cfg: Dictionary = GameData.bal("hunt_rewards")["hunt"]
	var at := str(h.get("arch", ""))
	var danger := float(GameWorld.place(at if at in GameTown.towns() else "hearthmere").get("danger", 1.0))
	return maxi(1, int(round(float(d.heir.level) * (float(cfg["level_min"]) + float(cfg["level_max"])) * 0.5 * danger * _f("lead", "level_mult"))))


static func _fight(d: GameDynasty, h: Dictionary, foes: Array, level: float, why: String) -> bool:
	var at := str(h["arch"])
	if d.start_encounter(foes, at if at in GameTown.towns() else "hearthmere", level) == null:   # (as dangerous as a town, wherever the heir set out from)
		return false
	GameKingdom._put(d, "fight", {"id": h["id"], "for": why})
	return true


static func win_back_error(d: GameDynasty, id: String) -> String:
	var h := GameKingdom.holding(d, id)
	if h.is_empty() or not occupied(h) or GameKingdom._busy(d):
		return GameKingdom.text("busy")
	if GameKingdom.young_error(d) != "":
		return GameKingdom.young_error(d)
	return text("free_wait", {"heir": d.heir.name}) if int(of(h)["tried"]) == GameKingdom._year(d) else ""


## The heir rides to an occupied town and fights for it at its gates.
static func win_back(d: GameDynasty, id: String) -> Dictionary:
	var why := win_back_error(d, id)
	if why != "":
		return GameKingdom._no(why)
	var h := GameKingdom.holding(d, id)
	d._say(told_of(h, "freeing", {"heir": d.heir.name, "town": h["name"]}))
	var years := ride(d, h)
	if years > 0.0:
		d.pass_time(years)
	if d.state != "life" or not GameKingdom.holds(d, id):
		return GameKingdom._no(text("free_late", {"heir": d.heir.name}))
	_write(h, {"tried": GameKingdom._year(d)})
	if not _fight(d, h, band(d, str(of(h)["foe"]), _n("free", "foes")), _f("free", "level_mult"), "free"):
		return GameKingdom._no(GameKingdom.text("busy"))
	return {"ok": true, "message": told_of(h, "freeing", {"heir": d.heir.name, "town": h["name"]})}


## A fight for a town is over (GameKingdom.after_fight, which has let the note of it go).
static func after_fight(d: GameDynasty, f: Dictionary, result: String, msgs: Array) -> void:
	var h := GameKingdom.holding(d, str(f["id"]))
	if h.is_empty():
		return
	var out: Array = []
	var deed := "ran" if result == "fled" else ""   # (what the town will remember of it)
	if str(f["for"]) == "free":
		if occupied(h) and result == "victory":
			deed = "freed"
			var o := _n("outcome", "freed_order")
			_write(h, {"taken": -1, "lost": -1, "foe": "", "rival": "", "tried": -1})
			h["order"] = maxi(int(h["order"]), o)
			h["low"] = 0
			out.append(text("freed", {"town": h["name"], "house": d.dynasty_name, "order": GameText.num(int(h["order"]))}))
		else:
			out.append(text("freed_not", {"heir": d.heir.name, "town": h["name"]}))
	elif str(threat(d).get("id", "")) == str(f["id"]):
		if result == "victory":
			deed = "host"
			out = _held(d, h, "led").map(func(l): return l["t"])
		else:
			out = [text("led_not", {"heir": d.heir.name})] + _trust(d, GameKingdom._year(d)).map(func(l): return l["t"])
	for line in out:
		msgs.append(line)
		d._say(line)
	if deed != "":
		GameTownMemory.tell(d, msgs, str(f["id"]), deed)


## A town leaves the house (GameKingdom._leave): no host is after it for the family's sake.
static func on_leave(d: GameDynasty, id: String) -> void:
	if str((d.kingdom.get("threat", {}) as Dictionary).get("id", "")) == id:
		_put_threat(d, "", "", "", 0, -1, -1, last(d))
	if GameKingdom.holdings(d).is_empty():
		GameKingdom._put(d, "threat", {})


## The new laws are adopted (GameKingdom.adopt): the same years of peace as after an invasion, for a house that had no Watch.
static func on_adopt(d: GameDynasty, from: int) -> void:
	if from >= LAWS:
		return
	_put_threat(d, "", "", "", 0, -1, -1, maxi(0, GameKingdom._year(d)))


# ---------------------------------------------------------------- what is said and seen of it

## The key and list a townsman's greeting is taken from instead of the usual ones, "" for the usual (GameKingdom.say).
static func talk(d: GameDynasty, h: Dictionary) -> Array:
	if str(threat(d).get("id", "")) == str(h["id"]):
		return data()["talk_threat"]
	return data()["talk_scarred"] if scarred(d, h) else []


## Whether a town shows the marks of having fallen: until the year after.
static func scarred(d: GameDynasty, h: Dictionary) -> bool:
	return h.has("watch") and int(h["watch"]["lost"]) >= 0 and GameKingdom._year(d) <= int(h["watch"]["lost"])


static func threatened(d: GameDynasty, id: String) -> bool:
	return not d.kingdom.is_empty() and str((d.kingdom.get("threat", {}) as Dictionary).get("id", "")) == id and id != ""


## The colour the watch wears: the field of the house's crest, or the banner's plain one (KingdomArt flies the same).
static func color(d: GameDynasty) -> String:
	var c := GameBloodline.crest_of(d)
	var plain := str(GameKingdom.data()["banner"]["plain"])
	return plain if c.is_empty() else str(GameBloodline.field(str(c["field"])).get("color", plain))


## The line the world map's card adds for a town, "" for none.
static func map_note(d: GameDynasty, h: Dictionary) -> String:
	if occupied(h):
		return text("map_taken", {"who": holder(d, h), "n": GameText.num(years_left(h, GameKingdom._year(d)))})
	if threatened(d, str(h["id"])):
		return told_of(h, "map_waiting" if waiting(d) != "" else "map_threat", {"who": GameKingdom.sentence(host(d))})
	return ""


# ---------------------------------------------------------------- loading

static func load_part(saved: Dictionary, h: Dictionary) -> void:
	var v := GameLoad.dict(saved.get("watch"))
	if v.is_empty():
		return
	var n := GameLoad.whole(v.get("n"), 0, 0, _n("watch", "max"))
	var w := {"n": n, "grade": GameLoad.whole(v.get("grade"), 0, 0, data()["grades"].size() - 1) if n > 0 else 0, "paid": GameLoad.whole(v.get("paid"), 0, 0, 99) if n > 0 else 0,
		"captain": GameLoad.whole(v.get("captain"), -1, -1) if n >= _n("watch", "captain_min") else -1, "hired": GameLoad.whole(v.get("hired"), 0, 0, _n("watch", "hire_year")), "year": GameLoad.whole(v.get("year"), -1, -1),
		"lost": GameLoad.whole(v.get("lost"), -1, -1), "taken": GameLoad.whole(v.get("taken"), -1, -1), "tried": GameLoad.whole(v.get("tried"), -1, -1), "gone": GameLoad.whole(v.get("gone"), 0, 0, 200) if not h.has("site") else 0, "bought": GameLoad.whole(v.get("bought"), 0, 0, _n("outcome", "pay_top"))}
	if int(w["taken"]) >= 0:
		w.merge(_load_foe(v))
	_write(h, w)


static func _load_foe(v: Dictionary) -> Dictionary:
	var foe := GameLoad.text(v.get("foe"))
	var rival := GameLoad.text(v.get("rival"))
	if not data()["foes"].has(foe) or bool(data()["foes"][foe].get("rival", false)) != (rival in GameRivals.ids()):
		return {"foe": "bandits", "rival": ""}
	return {"foe": foe, "rival": rival if bool(data()["foes"][foe].get("rival", false)) else ""}


## The saved threat (GameKingdom.load_state, once the holdings are known): of a town held and free, or only the year of the last.
static func load_threat(v: Variant, held: Array) -> Dictionary:
	var t := GameLoad.dict(v)
	if t.is_empty() or held.is_empty():
		return {}
	var last_year := GameLoad.whole(t.get("last"), -1, -1)
	var id := GameLoad.text(t.get("id"))
	if not held.any(func(h): return h["id"] == id and not occupied(h)):
		return {} if last_year < 0 else {"id": "", "foe": "", "rival": "", "force": 0, "year": -1, "come": -1, "last": last_year}
	var f := _load_foe(t)
	return {"id": id, "foe": f["foe"], "rival": f["rival"], "force": GameLoad.whole(t.get("force"), 100, 50, 200), "year": GameLoad.whole(t.get("year"), 0, 0), "come": GameLoad.whole(t.get("come"), -1, -1), "last": last_year}


## The saved fight for a town, {} when it is none of these.
static func load_fight(v: Dictionary, held: Array) -> Dictionary:
	var why := GameLoad.text(v.get("for"))
	var id := GameLoad.text(v.get("id"))
	return {"id": id, "for": why} if why in ["lead", "free"] and held.any(func(h): return h["id"] == id) else {}


## Years a damaged save puts in the future would shut something for ever: they are brought back to `now` (GameDynasty.from_dict).
static func mend_years(d: GameDynasty) -> void:
	var now := maxi(0, GameKingdom._year(d))
	for h in GameKingdom.holdings(d):
		if h.has("watch"):
			var to := {}
			for k in ["year", "lost", "taken", "tried"]:
				to[k] = mini(int(h["watch"][k]), now)
			_write(h, to)
	var t: Dictionary = d.kingdom.get("threat", {})
	for k in ["year", "come", "last"]:
		if t.has(k):
			t[k] = mini(int(t[k]), now)
	GameLeague.mend_years(d, now)


static func validate() -> Array:
	var bad: Array = []
	var d := data()
	for k in ["grades", "watch", "defence", "invasion", "outcome", "lead", "free", "ride_max", "land_weight", "foes", "event", "field", "drawn", "text", "talk_threat", "talk_scarred"]:
		if not d.has(k):
			bad.append("watch.json has no %s" % k)
	if not bad.is_empty():
		return bad
	var was := {"pay": 0.0, "counts": 0.0}
	for g in d["grades"]:
		if float(g["pay"]) <= float(was["pay"]) or float(g["counts"]) <= float(was["counts"]):
			bad.append("watch.json: grade '%s' must cost and count more than the one below it" % g["id"])
		if not GameData.classes.has(str(g["class"])):
			bad.append("watch.json: grade '%s' has the unknown class '%s'" % [g["id"], g["class"]])
		was = g
	if d["grades"].size() < 2:
		bad.append("watch.json: there must be two grades at least")
	var w: Dictionary = d["watch"]
	if int(w["max"]) < 1 or int(w["max"]) > 30 or int(w["hire_year"]) < 1 or int(w["train_years"]) < 1 or float(w["leave"]) <= 0.0 or float(w["leave"]) > 1.0 or float(w["captain"]) <= 0.0:
		bad.append("watch.json: watch needs a size up to 30, hiring and training of 1 or more, a leave share and a captain's pay")
	bad.append_array(GameDefence.rule_errors(d["defence"], "watch.json: defence"))
	var r: Dictionary = d["defence"]
	if float(r["guards_max"]) <= 0.0 or float(r["guards_max"]) >= 1.0:
		bad.append("watch.json: defence.guards_max must be above 0 and under 1, or a watch alone could never be beaten")
	for k in ["full_base", "homes_per_guard", "folk_homes"]:
		if float(r[k]) <= 0.0:
			bad.append("watch.json: defence.%s must be above 0" % k)
	var i: Dictionary = d["invasion"]
	if float(i["yearly"]) < 0.0 or float(i["max"]) > 0.5 or float(i["max"]) < float(i["yearly"]) or float(i["deter"]) < 0.0 or float(i["deter"]) > 1.0:
		bad.append("watch.json: invasion needs a yearly chance from 0 to max, max at most 0.5, deter from 0 to 1")
	if int(i["rest"]) < 2 or int(i["grace"]) < 0 or int(i["min_homes"]) < 2 or int(i["wait"]) < 1 or float(i["again"]) < 1.0 or float(i["again"]) * float(i["max"]) > 0.5:
		bad.append("watch.json: invasion.rest must be 2 or more, min_homes 2 or more, wait 1 or more, and again 1 or more (again x max at most 0.5)")
	var o: Dictionary = d["outcome"]
	if float(o["beat_max"]) <= 0.0 or float(o["beat_max"]) >= 1.0:
		bad.append("watch.json: outcome.beat_max must be above 0 and under 1")
	for k in ["lost_chest", "lost_homes", "lost_watch", "pay_share"]:
		if float(o[k]) < 0.0 or float(o[k]) > 0.5:
			bad.append("watch.json: outcome.%s must be from 0 to 0.5" % k)
	if int(o["win_back"]) < 2 or int(o["twice"]) < int(i["rest"]):
		bad.append("watch.json: a town needs years to be won back (win_back), and `twice` no shorter than invasion.rest")
	if float(o["pay_years"]) < 1.0 or float(o["pay_step"]) < 1.0 or float(o["pay_min"]) <= 0.0:
		bad.append("watch.json: paying a host off must cost at least a year of a watch, and no less the next time")
	for id in d["foes"]:
		var k: Dictionary = d["foes"][id]
		if float(k["weight"]) <= 0.0 or int(k["force"][0]) < 50 or int(k["force"][1]) < int(k["force"][0]) or int(k["force"][1]) > 200:
			bad.append("watch.json: the host '%s' needs a weight and a force from 50 to 200" % id)
		for c in k["foes"]:
			var def := GameCombat.creature_def(str(c))
			if def.is_empty() or def.get("boss", false):
				bad.append("watch.json: the host '%s' has the unknown or legendary creature '%s'" % [id, c])
	for id in ["bandits", "rivals"]:
		if not d["foes"].has(id):
			bad.append("watch.json: foes needs '%s'" % id)
	var ev := GameEvents.event_def(str(d["event"]))
	if ev.is_empty() or not bool(ev.get("kingdom", false)):
		bad.append("watch.json: the event '%s' must be in events.json and marked kingdom" % d["event"])
	elif ev["choices"].size() != HOWS.size() or str(GameEvents.outcome_for(ev["choices"][0], "always").get("defend_town", "")) != "trust":
		bad.append("events.json: the first choice of '%s' must be to trust the watch" % d["event"])
	bad.append_array(GameTownGuard.errors(d))
	return bad
