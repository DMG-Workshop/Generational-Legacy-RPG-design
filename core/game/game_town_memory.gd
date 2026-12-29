## What the people of a town remember of the family's deeds, and how they treat the heir for it (core, no UI; rules and words in
## data/world/town_memory.json). It is no second standing beside GameFactions' ranks and GameKingdom's regard: it is a short list of single
## deeds in each town, each with who was there (GameVillagers' ids, the same person every day), read when somebody speaks or sets a price.
##   - NOTED (`note`) where the game already settles a thing: the heir's fight with a creature the town was running from or its guards were
##     after (`met`, `after_fight`), one fled from before the guards were hurt by it (`beaten`), notices done and given up (GameQuests), works,
##     gifts, a town's call answered or not, the bank's book. Nothing else is guessed at.
##   - KNOWN (`known`): in full by those who were there, at a share by the rest of the town once word has reached them, some days on.
##   - It FADES over the years, and at a succession only the strong ones pass on, weakened (`on_succession`). A good deed, or gold given to
##     somebody let down (`amends`), takes away from what is held against the family.
## Saved as `GameDynasty.town_memory` {town: [deed]}, only once there is one; a deed is {k kind, w what, who [ids], y year, d day, g generation,
## by, f (she), left percent, n times, t (thanked for)}. No die of the dynasty's is drawn (keyed hashes). A house that has never walked the
## open world keeps none (`awake`), so the text game, the autopilot and the replays are as they were.
class_name GameTownMemory
extends RefCounted

const PATH := "res://data/world/town_memory.json"
const WHATS := ["creature", "quest", "work", "place", "none"]
## The kinds the code notes.
const KINDS := ["beast", "fell", "host", "freed", "fought", "farm", "quest", "work", "road", "gave", "cured", "paid", "fled", "ran", "dropped", "refused", "broke", "debt", "profited", "fest"]
## What an ally's or a neighbour's call for help came to (GameLeague), as a deed.
const LEAGUE := {"helped": "gave", "ask_won": "fought", "ask_fled": "ran", "refused": "refused", "unanswered": "refused"}
const TEXTS := ["noted_good", "noted_bad", "evened", "gift_gold", "gift_item", "gift_note", "gift_gold_note", "ask", "amends", "amends_done", "amends_even", "amends_poor", "amends_note", "right", "there", "told",
	"town_head", "town_line", "town_good", "town_bad", "reply_none", "reply", "today", "yesterday", "days", "year", "years", "lately", "long", "abandon", "father", "mother", "forebear"]
const WORDS := ["heir", "house", "town", "what", "by", "kin", "gold", "item", "gift", "deed", "deeds", "when", "pct", "n"]

static var _cache: Dictionary = {}


static func data() -> Dictionary:
	if _cache.is_empty():
		_cache = GameData.load_json(PATH)
	return _cache


static func _s(key: String) -> float:
	return float(data()["settings"][key])


static func text(key: String, vals: Dictionary = {}) -> String:
	return GameText.fill(str(data()["text"][key]), vals)


static func kind(id: String) -> Dictionary:
	return data()["kinds"].get(id, {})


static func _h(parts: Array) -> int:
	return absi(hash(parts))


## Whether the house is one the towns can know: its heirs have walked the open world.
static func awake(d: GameDynasty) -> bool:
	return d.walked or not d.sandbox_at.is_empty() or not d.town_memory.is_empty()


static func deeds(d: GameDynasty, place: String) -> Array:
	return d.town_memory.get(place, [])


static func town_name(d: GameDynasty, place: String) -> String:
	var h := GameKingdom.holding(d, place)
	return str(h["name"]) if not h.is_empty() else GameTalk.town_name(place)


# ---------------------------------------------------------------- noting a deed

## Notes a deed in a town, with who was there (ids), and says so in the journal (`quiet`: the caller does): the line, or "" for a house no town knows.
static func note(d: GameDynasty, place: String, k: String, what: String = "", who: Array = [], quiet: bool = false) -> String:
	var def := kind(k)
	if place == "" or def.is_empty() or d.heir == null or not awake(d):
		return ""
	var list: Array = deeds(d, place).duplicate()
	var lines: Array = []
	if bool(def["good"]):
		lines = _mend(d, place, list, int(def["mend"]))
	var year := snappedf(d.world.year, 0.01)
	var e := {}
	for o in list:
		if o["k"] == k and o["w"] == what and int(o["g"]) == d.gen and year - float(o["y"]) < _s("merge_years"):
			e = o
	if e.is_empty():
		e = {"k": k, "w": what, "who": [], "y": year, "d": GameDay.day_number(d), "g": d.gen, "by": str(d.heir.name).left(40), "f": d.heir.sex == GameSex.FEMALE, "left": 100, "n": 1, "t": false}
		list.append(e)
	else:   # (more of the same)
		e["n"] = mini(int(_s("merge_most")), int(e["n"]) + 1)
		e["y"] = year
		e["left"] = 100
	for id in who:
		if (e["who"] as Array).size() < int(_s("who")) and str(id) not in e["who"]:
			e["who"].append(str(id))
	d.town_memory[place] = list
	prune(d)
	lines.push_front(text("noted_good" if bool(def["good"]) else "noted_bad", {"town": town_name(d, place), "deed": card(d, e)}))
	var line := " ".join(lines)
	if not quiet:
		d._say(line)
	return line


## Adds the line of a deed to a list of messages, when there is one.
static func tell(d: GameDynasty, msgs: Array, place: String, k: String, what: String = "", who: Array = []) -> void:
	var line := note(d, place, k, what, who)
	if line != "":
		msgs.append(line)


## Takes `by` percent off everything held against the family in a town's list, and what is even with it out of it: a line for each.
static func _mend(d: GameDynasty, place: String, list: Array, by: int) -> Array:
	var lines: Array = []
	for o in list.duplicate():
		if not bool(kind(o["k"])["good"]) and by > 0:
			o["left"] = int(o["left"]) - by
			if int(o["left"]) <= 0:
				list.erase(o)
				lines.append(text("evened", {"town": town_name(d, place), "deed": card(d, o)}))
	return lines


## Lets go of what has faded, and of the least of each town's (and of the least town) past what is kept.
static func prune(d: GameDynasty) -> void:
	var worth := {}
	for place in d.town_memory.keys():
		var list: Array = (d.town_memory[place] as Array).filter(func(e): return absf(weight(d, e)) >= _s("drop"))
		while list.size() > int(_s("deeds")):
			var least: Dictionary = list[0]
			for e in list:
				if absf(weight(d, e)) < absf(weight(d, least)):
					least = e
			list.erase(least)
		if list.is_empty():
			d.town_memory.erase(place)
			continue
		d.town_memory[place] = list
		worth[place] = list.reduce(func(sum, e): return sum + absf(weight(d, e)), 0.0)
	while d.town_memory.size() > int(_s("towns")):
		var least := ""
		for place in worth:
			if least == "" or float(worth[place]) < float(worth[least]):
				least = place
		d.town_memory.erase(least)
		worth.erase(least)


## The new heir takes over: what was strong passes on, weakened, and its years begin again; the rest goes with the old one.
static func on_succession(d: GameDynasty) -> void:
	for place in d.town_memory:
		var list: Array = (d.town_memory[place] as Array).filter(func(e): return bool(kind(e["k"])["strong"]) and absf(weight(d, e)) >= _s("drop"))
		for e in list:
			e["left"] = int(roundf(absf(weight(d, e)) / absf(_full(e)) * _s("heir_share")))
			e["y"] = snappedf(d.world.year, 0.01)
		d.town_memory[place] = list
	d.town_met = {}
	d.town_left = {}
	prune(d)


# ---------------------------------------------------------------- the fights by a town

## The heir has met creatures a town was afraid of or its guards were after (GameTownAlarm.taken, whose state of the town is read): who was
## there, and whether any of them is already hurt. `after_fight` says what came of it.
static func met(d: GameDynasty, gone: Array) -> void:
	var al := d.town_alarm
	for a in gone:
		var f: Dictionary = al["foes"].get(int(a["uid"]), {})
		var there := _there(al, int(a["uid"]), str(a["id"])) if str(f.get("state", "seen")) not in ["driven", "heir"] else []
		if there.is_empty():
			continue
		var hurt: Array = (al["hurt"] as Dictionary).keys().filter(func(id): return GameTownAlarm.hurt(d, id))
		d.town_met = {"place": str(al["town"].get("id", "")), "what": str(a["id"]), "who": there, "hurt": hurt}
		return


## Who a creature has stirred, one who ran and one who went for it by turns.
static func _there(al: Dictionary, uid: int, id: String) -> Array:
	var ran: Array = []
	var went: Array = []
	for r in (al["who"] as Dictionary).values():
		if GameFamilyHome.is_kin(r):
			continue
		if r["role"] == "folk" and str(r.get("foe", "")) == id:
			ran.append(r["id"])
		elif r["role"] == "guard" and int(r.get("uid", -1)) == uid:
			went.append(r["id"])
	var out: Array = []
	for i in maxi(ran.size(), went.size()):
		out.append_array(ran.slice(i, i + 1) + went.slice(i, i + 1))
	return out


## A fight is over (GameDynasty.finish_battle). Nothing for one no town was in.
static func after_fight(d: GameDynasty, result: String, msgs: Array) -> void:
	if d.town_met.is_empty():
		return
	var m := d.town_met
	d.town_met = {}
	if result == "victory":
		tell(d, msgs, m["place"], "beast", m["what"], m["who"])
	elif result == "defeat" and d.state != "life":
		tell(d, msgs, m["place"], "fell", m["what"], m["who"])
	elif result == "fled":
		if (m["hurt"] as Array).is_empty():   # (nobody is hurt yet: it is held against the heir if the guards are, that day)
			d.town_left = {"place": m["place"], "what": m["what"], "who": m["who"], "day": GameDay.day_number(d)}
		else:
			tell(d, msgs, m["place"], "fled", m["what"], m["hurt"] + m["who"])


## The guards of a town have been beaten back by a creature (GameTownAlarm): the line, when the heir had run from it that day; else "".
static func beaten(d: GameDynasty, place: String, what: String, who: Array) -> String:
	var l := d.town_left
	if l.is_empty() or l["place"] != place or l["what"] != what or int(l["day"]) != GameDay.day_number(d):
		return ""
	d.town_left = {}
	return note(d, place, "fled", what, who + (l["who"] as Array))


# ---------------------------------------------------------------- the notices, and the bank

## Those who asked on the board: two people of the town's houses, always the same ones for a notice. What somebody asked in person is theirs alone.
static func askers(place: String, quest: String) -> Array:
	var npc := GameNpcQuests.npc_of(quest)
	if npc != "":
		return [npc]
	var homes := GameTown.buildings(place).filter(func(b): return str(b["kind"]) == "house")
	var out: Array = []
	for i in mini(2, homes.size()):
		for r in GameVillagers.residents(homes[_h(["asker", place, quest, i]) % homes.size()]):
			if str(r["creature"]) == "" and str(r["id"]) not in out:
				out.append(str(r["id"]))
				break
	return out


static func keeper_id(place: String, service: String) -> String:
	for b in GameTown.buildings(place):
		if str(b["kind"]) == service:
			return "%s:person" % b["id"]
	return ""


## The bank's book is closed on a loan, paid in time or not: known in the towns that have a bank, by the banker first.
static func bank(d: GameDynasty, k: String, msgs: Array) -> void:
	for place in GameTown.towns():
		var id := keeper_id(str(place), "bank")
		if id != "":
			tell(d, msgs, str(place), k, "", [id])


# ---------------------------------------------------------------- what is left of it, and who knows

static func _full(e: Dictionary) -> float:
	var def := kind(e["k"])
	return float(def["weight"]) * (1.0 if bool(def["good"]) else -1.0) * (1.0 + _s("merge_more") * float(int(e["n"]) - 1))


## What a deed weighs now for somebody who was there: above 0 a good one, below 0 a bad one, 0 when it has faded.
static func weight(d: GameDynasty, e: Dictionary) -> float:
	var since := maxf(0.0, d.world.year - float(e["y"]))
	return _full(e) * float(e["left"]) / 100.0 * clampf(1.0 - since / float(kind(e["k"])["years"]), 0.0, 1.0)


## Whether word of a deed has reached somebody who was not there.
static func heard(d: GameDynasty, place: String, e: Dictionary, id: String) -> bool:
	if d.world.year - float(e["y"]) >= 1.0 or int(e["g"]) != d.gen:
		return true
	return GameDay.day_number(d) - int(e["d"]) >= 1 + _h([d.seed_value, "word", place, e["k"], e["w"], int(e["d"]), id]) % int(_s("spread_days"))


## What somebody of a town knows of the family's deeds there, the weightiest first: [{e, w (what it weighs for them), first (they were there)}].
static func known(d: GameDynasty, place: String, id: String) -> Array:
	var out: Array = []
	for e in deeds(d, place):
		var first: bool = id in e["who"]
		var w := weight(d, e) * (1.0 if first else _s("hearsay"))
		if w != 0.0 and (first or heard(d, place, e, id)):
			out.append({"e": e, "w": w, "first": first})
	out.sort_custom(func(p, q): return absf(p["w"]) > absf(q["w"]) or (absf(p["w"]) == absf(q["w"]) and str(p["e"]["k"]) + str(p["e"]["w"]) < str(q["e"]["k"]) + str(q["e"]["w"])))
	return out


## How somebody takes the heir: {tier ("thanks", "cool", "short" or ""), top (the deed they think of, as in `known`)}; {} for nothing known.
static func mind(d: GameDynasty, place: String, id: String) -> Dictionary:
	if not d.town_memory.has(place):
		return {}
	var list := known(d, place, id)
	if list.is_empty():
		return {}
	var sum := 0.0
	for k in list:
		sum += float(k["w"])
	var tier := "thanks" if sum >= _s("thanks") else ("short" if sum <= -_s("short") else ("cool" if sum <= -_s("cool") else ""))
	for k in list:
		if (float(k["w"]) > 0.0) == (sum > 0.0):
			return {"tier": tier, "top": k}
	return {"tier": "", "top": list[0]}


static func _mind_of(d: GameDynasty, who: Dictionary) -> Dictionary:
	if d.town_memory.is_empty() or str(who.get("creature", "")) != "" or bool(who.get("asleep", false)) or GameFamilyHome.is_kin(who):   # (the heir's own family neither thank them nor want amends)
		return {}
	return mind(d, str(who.get("place", "")), str(who.get("id", "")))


# ---------------------------------------------------------------- the words

## Whether a deed is about something one of the townspeople asked in person (GameNpcQuests).
static func _asked(e: Dictionary) -> bool:
	return str(kind(e["k"])["what"]) == "quest" and GameNpcQuests.npc_of(str(e["w"])) != ""


static func _what(d: GameDynasty, e: Dictionary) -> String:
	var w := str(e["w"])
	match str(kind(e["k"])["what"]):
		"creature":
			return str(GameCombat.creature_def(w).get("name", w)).to_lower()
		"quest":
			return str(GameQuests.def(w).get("name", w))
		"work":   # (a town's own work, or a defence the house paid for)
			var def: Dictionary = GameWorks.def(w)
			return str(def["name"]).to_lower() if not def.is_empty() else str(GameFrontier.data()["disasters"]["defences"].get(w, {}).get("name", w)).to_lower()
		"place":
			return town_name(d, w)
	return ""


## Whose deed it was, to the heir of today: their father or mother, or a forebear.
static func _kin(d: GameDynasty, e: Dictionary) -> String:
	if d.gen - int(e["g"]) == 1 and str(e["by"]) in d.heir.parent_names:
		return text("mother" if bool(e["f"]) else "father")
	return text("forebear")


static func _vals(d: GameDynasty, place: String, e: Dictionary) -> Dictionary:
	return {"heir": d.heir.name, "house": d.dynasty_name, "town": town_name(d, place), "what": _what(d, e), "by": e["by"], "kin": _kin(d, e)}


static func _line(d: GameDynasty, place: String, e: Dictionary, group: String, h: int) -> String:
	var lines: Array = kind(e["k"]).get(group, [])
	return "" if lines.is_empty() else GameText.cap_first(GameText.fill(str(lines[h % lines.size()]), _vals(d, place, e)))


## A deed in a few words ("Tess drove off a dire wolf that came for the townspeople").
static func card(d: GameDynasty, e: Dictionary) -> String:
	return GameText.fill(str(kind(e["k"])["asked_card" if _asked(e) else "card"]), {"by": e["by"], "what": _what(d, e)})


static func when(d: GameDynasty, e: Dictionary) -> String:
	if int(e["g"]) != d.gen:
		return text("long", {"by": e["by"]})
	var years := int(d.world.year - float(e["y"]))
	if years >= 1:
		return text("year") if years == 1 else text("years", {"n": GameText.num(years)})
	var days := GameDay.day_number(d) - int(e["d"])
	return text("lately") if days < 0 or int(e["n"]) > 1 else ([text("today"), text("yesterday")][days] if days < 2 else text("days", {"n": GameText.num(days)}))


## What somebody says of a deed when the heir talks to them, `h` choosing: {text, short (they say no more than that)}; {} when they say nothing of it.
static func say(d: GameDynasty, who: Dictionary, h: int) -> Dictionary:
	var m := _mind_of(d, who)
	if m.is_empty() or m["tier"] == "":
		return {}
	var top: Dictionary = m["top"]
	if m["tier"] != "short" and not bool(top["first"]) and h % 100 >= int(_s("say_heard")):
		return {}
	var e: Dictionary = top["e"]
	var group := "kin" if int(e["g"]) != d.gen else ("first" if bool(top["first"]) else "heard")
	if group == "first" and _asked(e):   # (what they asked for themselves, not on the board)
		group = "asked"
	if group == "first" and GameTownAlarm.is_guard(who) and kind(e["k"]).has("guard"):
		group = "guard"
	var line := _line(d, str(who["place"]), e, group, h / 100)
	if m["tier"] == "short" and h / 7 % 2 == 0:
		line += " " + text("right")
	return {"text": line, "short": m["tier"] == "short"}


## What somebody who has cause to calls out as the heir passes (GameTalk.greeting), or "".
static func call_line(d: GameDynasty, who: Dictionary, day: int) -> String:
	var m := _mind_of(d, who)
	if m.is_empty() or m["tier"] == "" or (int(m["top"]["e"]["g"]) != d.gen and not kind(m["top"]["e"]["k"]).has("late")):
		return ""
	var h := _h([d.seed_value, "memory call", str(who["id"]), day])
	if not bool(m["top"]["first"]) and h % 100 >= int(_s("say_heard")):
		return ""
	return _line(d, str(who["place"]), m["top"]["e"], "asked_call" if _asked(m["top"]["e"]) and bool(m["top"]["first"]) else "call", h / 100)


## How likely somebody is to call out: more, for one who was there and still thinks of it; else `percent` as it was.
static func call_percent(d: GameDynasty, who: Dictionary, percent: int) -> int:
	var m := _mind_of(d, who)
	return percent if m.is_empty() or m["tier"] == "" or not bool(m["top"]["first"]) else maxi(percent, int(_s("call_percent")))


## A shopkeeper's word, for the heir at the counter (GamePeople.talk): "" when they have none.
static func keeper_line(d: GameDynasty, place: String, service: String) -> String:
	if not d.town_memory.has(place):
		return ""
	var id := keeper_id(place, service)
	return "" if id == "" else str(say(d, {"id": id, "place": place}, _h([d.seed_value, "keeper", id, GameDay.day_number(d)])).get("text", ""))


# ---------------------------------------------------------------- thanks, and putting it right

## Somebody who was there, and has not yet thanked the heir for it, gives them something small: what they say ("" for nothing). Once for a deed.
static func thank(d: GameDynasty, who: Dictionary) -> String:
	var m := _mind_of(d, who)
	if m.is_empty() or m["tier"] != "thanks" or not bool(m["top"]["first"]) or GameTownAlarm.busy(d, str(who["id"])):
		return ""
	var e: Dictionary = m["top"]["e"]
	if bool(e["t"]) or int(e["g"]) != d.gen:
		return ""
	e["t"] = true
	var h := _h([d.seed_value, "gift", str(who["id"]), e["k"], int(e["d"])])
	var vals := {"town": town_name(d, str(who["place"])), "heir": d.heir.name}
	if h % 100 < int(_s("gift_item_percent")):
		var items: Array = data()["settings"]["gift_items"]
		var id := str(items[h / 100 % items.size()])
		GameQuests._reward_item(d, id)
		var named := GameText.a_an(GameItems.item_name(id).to_lower()) if not GameItems.item_name(id).to_lower().ends_with("s") else "some " + GameItems.item_name(id).to_lower()
		d._say(text("gift_note", vals.merged({"gift": named})))
		return text("gift_item", {"item": named})
	var gold := maxi(1, int(roundf(_s("gift_gold") * GameData.enemy_scale(d.gen))))
	d.heir.gold += gold
	d._say(text("gift_note", vals.merged({"gift": text("gift_gold_note", {"gold": GameText.num(gold)})})))
	return text("gift_gold", {"gold": GameText.num(gold)})


static func amends_gold(d: GameDynasty) -> int:
	return maxi(1, int(roundf(_s("amends_gold") * GameData.enemy_scale(d.gen))))


## What the heir may ask of somebody who knows a deed of the family's: what is said of the house, and how to put a thing right: [{id, label}].
static func talk_choices(d: GameDynasty, who: Dictionary) -> Array:
	var m := _mind_of(d, who)
	if m.is_empty():
		return []
	var out: Array = [{"id": "memory_ask", "label": text("ask")}]
	if m["tier"] in ["cool", "short"]:
		out.append({"id": "memory_amends", "label": text("amends", {"gold": GameText.num(amends_gold(d))})})
	return out


## The answer to one of them: {ok, text, bare}.
static func talk_reply(d: GameDynasty, who: Dictionary, choice: String) -> Dictionary:
	var said := ""
	if choice == "memory_amends":
		said = amends(d, who)
	else:
		var list := known(d, str(who["place"]), str(who["id"])).slice(0, 3).map(func(k): return "%s, %s" % [card(d, k["e"]), when(d, k["e"])])
		said = text("reply", {"deeds": "; ".join(list)}) if not list.is_empty() else text("reply_none")
	return {"ok": true, "text": GameTalk.text("format.say", {"job": str(who["job"]), "text": said}), "bare": said}


## Gold given to put things right with a town, by way of somebody the family let down: what they say to it.
static func amends(d: GameDynasty, who: Dictionary) -> String:
	var gold := amends_gold(d)
	var place := str(who["place"])
	if d.heir.gold < gold:
		return text("amends_poor", {"gold": GameText.num(gold)})
	d.heir.gold -= gold
	d._say(text("amends_note", {"heir": d.heir.name, "gold": GameText.num(gold), "town": town_name(d, place)}))
	var list: Array = deeds(d, place)
	for line in _mend(d, place, list, int(_s("amends_mend"))):
		d._say(line)
	prune(d)
	return text("amends_done" if deeds(d, place).any(func(e): return not bool(kind(e["k"])["good"])) else "amends_even", {"heir": d.heir.name})


# ---------------------------------------------------------------- prices

## How many percent less the shops of a town ask of the heir (below 0: more), as word of the family's deeds there goes round.
static func price_percent(d: GameDynasty, place: String) -> int:
	var sum := 0.0
	for e in deeds(d, place):
		var gone := 1.0
		if d.world.year - float(e["y"]) < 1.0 and int(e["g"]) == d.gen:
			gone = clampf(float(GameDay.day_number(d) - int(e["d"])) / _s("spread_days"), 0.0, 1.0)
		sum += weight(d, e) * _s("hearsay") * gone
	return clampi(roundi(sum * _s("price_per")), -int(_s("price_most")), int(_s("price_most")))


## What that does to a price here (GameItems.price_mult): 1.0 exactly with nothing remembered.
static func price_mult(d: GameDynasty) -> float:
	return 1.0 if d.town_memory.is_empty() else 1.0 - float(price_percent(d, GameKingdom.price_place(d))) / 100.0


# ---------------------------------------------------------------- what the screens show

## What somebody remembers, for the talk panel: a line for each of the weightiest two, [] for nothing.
static func person_lines(d: GameDynasty, who: Dictionary) -> Array:
	if _mind_of(d, who).is_empty():
		return []
	return known(d, str(who["place"]), str(who["id"])).slice(0, 2).map(func(k): return text("there" if bool(k["first"]) else "told", {"deed": card(d, k["e"]), "when": when(d, k["e"])}))


## What a town remembers, for its card: a heading, the weightiest three deeds and what its shops make of them: [{text, tone (1 good, -1 bad, 0)}].
static func town_lines(d: GameDynasty, place: String) -> Array:
	var list: Array = deeds(d, place).filter(func(e): return weight(d, e) != 0.0)
	if list.is_empty():
		return []
	list.sort_custom(func(p, q): return absf(weight(d, p)) > absf(weight(d, q)) or (absf(weight(d, p)) == absf(weight(d, q)) and str(p["k"]) + str(p["w"]) < str(q["k"]) + str(q["w"])))
	var out: Array = [{"text": text("town_head", {"town": town_name(d, place)}), "tone": 0}]
	for e in list.slice(0, 3):
		out.append({"text": GameText.cap_first(text("town_line", {"deed": card(d, e), "when": when(d, e)})), "tone": 1 if bool(kind(e["k"])["good"]) else -1})
	var pct := price_percent(d, place)
	if pct != 0:
		out.append({"text": text("town_good" if pct > 0 else "town_bad", {"pct": absi(pct)}), "tone": signi(pct)})
	return out


## What the board says before a notice is given up ("" for a house no town knows).
static func abandon_line(d: GameDynasty, quest: String) -> String:
	return text("abandon", {"town": town_name(d, str(GameQuests.def(quest).get("giver", "")))}) if awake(d) else ""


# ---------------------------------------------------------------- loading and the data

## A saved memory read clean: only well-formed deeds of known kinds, within the caps.
static func load_state(v: Variant) -> Dictionary:
	var out := {}
	var raw := GameLoad.dict(v)
	for place in raw:
		if typeof(place) != TYPE_STRING or place == "" or out.size() >= int(_s("towns")):
			continue
		var list: Array = []
		for e in GameLoad.dicts(raw[place]):
			var k := GameLoad.text(e.get("k"))
			var w := GameLoad.text(e.get("w"))
			if list.size() >= int(_s("deeds")) or k not in KINDS or not _named(k, w):
				continue
			list.append({"k": k, "w": w, "who": GameLoad.strs(e.get("who")).slice(0, int(_s("who"))), "y": GameLoad.num(e.get("y")), "d": GameLoad.whole(e.get("d")), "g": GameLoad.whole(e.get("g"), 1, 1),
				"by": GameLoad.text(e.get("by")).left(40), "f": GameLoad.flag(e.get("f")), "left": GameLoad.whole(e.get("left"), 100, 1, 100), "n": GameLoad.whole(e.get("n"), 1, 1, int(_s("merge_most"))), "t": GameLoad.flag(e.get("t"))})
		if not list.is_empty():
			out[place] = list
	return out


## Whether what a deed names is a thing the game has.
static func _named(k: String, w: String) -> bool:
	match str(kind(k)["what"]):
		"creature":
			return not GameCombat.creature_def(w).is_empty()
		"quest":
			return not GameQuests.def(w).is_empty()
		"work":
			return not GameWorks.def(w).is_empty() or GameFrontier.data()["disasters"]["defences"].has(w)
		"place":
			return w != ""
	return w == ""


static func validate() -> Array:
	var bad: Array = []
	var dat := data()
	for block in ["settings", "kinds", "text"]:
		if typeof(dat.get(block)) != TYPE_DICTIONARY:
			return ["town_memory.json: %s is missing" % block]
	var s: Dictionary = dat["settings"]
	for k in ["deeds", "who", "towns", "hearsay", "spread_days", "thanks", "cool", "short", "drop", "heir_share", "say_heard", "call_percent", "price_per", "price_most", "gift_gold", "gift_item_percent", "amends_gold", "amends_mend", "merge_years", "merge_most", "merge_more"]:
		if not GameLoad.is_num(s.get(k)) or float(s[k]) <= 0.0:
			bad.append("town_memory.json: settings.%s must be a number above 0" % k)
	if not bad.is_empty():
		return bad
	if int(s["deeds"]) > 16 or int(s["who"]) > 12 or int(s["towns"]) > 24:
		bad.append("town_memory.json: at most 16 deeds a town, 12 people a deed and 24 towns (the save stays small)")
	if float(s["hearsay"]) >= 1.0:
		bad.append("town_memory.json: hearsay is below 1 (those who were there remember it best)")
	if float(s["short"]) < float(s["cool"]):
		bad.append("town_memory.json: short is at least cool")
	for k in ["heir_share", "say_heard", "call_percent", "gift_item_percent", "amends_mend"]:
		if float(s[k]) > 100.0:
			bad.append("town_memory.json: settings.%s is a percentage" % k)
	if float(s["heir_share"]) >= 100.0:
		bad.append("town_memory.json: heir_share is below 100 (a memory passes on weakened)")
	if float(s["price_most"]) > 10.0:
		bad.append("town_memory.json: price_most is at most 10 percent")
	if typeof(s.get("gift_items")) != TYPE_ARRAY or (s["gift_items"] as Array).is_empty():
		bad.append("town_memory.json: settings.gift_items names at least one item")
	else:
		for id in s["gift_items"]:
			if GameItems.item_def(str(id)).is_empty():
				bad.append("town_memory.json: gift_items: '%s' is no item" % id)
	for k in KINDS:
		if not dat["kinds"].has(k):
			bad.append("town_memory.json: the kind '%s' is missing" % k)
	for k in dat["kinds"]:
		var e: Dictionary = dat["kinds"][k]
		if k not in KINDS:
			bad.append("town_memory.json: nothing notes a deed of the kind '%s'" % k)
		if typeof(e.get("good")) != TYPE_BOOL or typeof(e.get("strong")) != TYPE_BOOL or str(e.get("what", "")) not in WHATS or typeof(e.get("card")) != TYPE_STRING:
			bad.append("town_memory.json: %s needs good and strong (true or false), a known what and a card" % k)
			continue
		for n in ["weight", "years", "mend"]:
			if not GameLoad.is_num(e.get(n)) or float(e[n]) < (0.0 if n == "mend" else 0.1) or float(e[n]) > 100.0:
				bad.append("town_memory.json: %s.%s is a number up to 100, above 0" % [k, n])
		if not bool(e["good"]) and GameLoad.is_num(e.get("mend")) and float(e["mend"]) != 0.0:
			bad.append("town_memory.json: %s is no good deed, so it mends nothing" % k)
		var groups := ["call"]
		if bool(e["strong"]):
			groups.append("kin")
		if not e.has("late"):
			groups.append_array(["first", "heard"])
		if e.has("guard"):
			groups.append("guard")
		var all: Array = [str(e["card"])]
		if str(e["what"]) == "quest":   # (a quest may have been asked in person)
			groups.append_array(["asked", "asked_call"])
			all.append(str(e.get("asked_card", "")))
			if str(e.get("asked_card", "")) == "":
				bad.append("town_memory.json: %s needs an asked_card" % k)
		for g in groups:
			if typeof(e.get(g)) != TYPE_ARRAY or (e[g] as Array).size() < 2:
				bad.append("town_memory.json: %s.%s needs at least 2 lines" % [k, g])
			else:
				all.append_array(e[g])
		for line in all:
			for p in GameLocale.placeholders(str(line)):
				if str(p) not in ["heir", "house", "town", "what", "by", "kin"] or (str(p) == "what" and str(e["what"]) == "none"):
					bad.append("town_memory.json: %s uses {%s}, which it has not" % [k, p])
		for p in GameLocale.placeholders(str(e["card"])):
			if str(p) not in ["by", "what"]:
				bad.append("town_memory.json: the card of %s uses {%s}; it has only {by} and {what}" % [k, p])
	for k in TEXTS:
		if typeof(dat["text"].get(k)) != TYPE_STRING or str(dat["text"][k]).strip_edges() == "":
			bad.append("town_memory.json: text.%s is missing" % k)
			continue
		for p in GameLocale.placeholders(str(dat["text"][k])):
			if str(p) not in WORDS:
				bad.append("town_memory.json: text.%s uses the unknown word {%s}" % [k, p])
	for k in dat["text"]:
		if k not in TEXTS:
			bad.append("town_memory.json: text.%s is one nothing asks for" % k)
	return bad
