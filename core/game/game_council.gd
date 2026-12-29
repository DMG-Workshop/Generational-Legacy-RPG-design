## The council of advisors (roadmap item 130; data/ui/council.json): a tutorial in the old Civilization style. Four advisors, each with a
## domain, speak up when something new becomes possible or goes wrong; which piece of counsel applies is read from the dynasty, as
## GameTutorial reads its tips, so nothing is scripted and an old save works. The screen shows the first that applies and the player has
## not dismissed (`current`), and the Advisors panel asks each advisor for their best advice now (`advice`). An heir who stepped down
## (GameLife) takes the seat their calling suits while they live (`voice`). No UI and no state of its own: what was dismissed is the
## screen's to keep (in user://settings.cfg), so nothing here touches a save, a die or the autopilot.
class_name GameCouncil
extends RefCounted

const PATH := "res://data/ui/council.json"
const PREDICATES := ["wounded", "can_found_family", "debt_overdue", "claim_waiting", "family_matter", "war_open", "no_war_side", "plague_here",
	"injured", "strained", "heirloom_stolen", "nemesis_open", "legend_here", "idle_gold", "no_house", "no_ambition", "hunted",
	"no_motto", "second_generation", "can_make_art", "can_mentor", "old", "no_advisor", "town_angry", "town_trusts",
	"town_threatened", "town_taken", "town_held_back", "ally_asks", "ally_ready", "crown_ready"]

static var _cache: Dictionary = {}


static func data() -> Dictionary:
	if _cache.is_empty():
		_cache = GameData.load_json(PATH)
	return _cache


static func text(key: String, vals: Dictionary = {}) -> String:
	return str(data()["text"][key]).format(vals)


static func setting(key: String) -> Variant:
	return data()["settings"][key]


static func advisors() -> Array:
	return data()["advisors"]


static func advisor(id: String) -> Dictionary:
	for a in advisors():
		if str(a["id"]) == id:
			return a
	return {}


## Who speaks for `id` now: {id, title, name, race, class, color, domain, seated}. A stepped-down heir whose calling suits the seat
## sits in it while they live; otherwise the advisor of the data.
static func voice(d: GameDynasty, id: String) -> Dictionary:
	var a := advisor(id).duplicate()
	a["seated"] = false
	var old: Dictionary = d.saga.get("advisor", {}) if d != null else {}
	if not old.is_empty() and seat_of(str(old.get("class_id", ""))) == id:
		a["name"] = str(old["name"])
		a["race"] = str(old.get("race_id", a["race"]))
		a["class"] = str(old["class_id"])
		a["seated"] = true
	return a


## The seat a calling suits (the Steward for one the data does not name).
static func seat_of(class_id: String) -> String:
	return str(data()["seats"].get(class_id, "steward"))


## One question about the dynasty, by the names counsel uses. An unknown name is false (and fails the data check).
static func holds(d: GameDynasty, p: String) -> bool:
	var h := d.heir
	if h == null or d.state != "life":
		return false
	match p:
		"wounded":
			return float(h.hp) < float(setting("wounded_below")) * float(h.max_hp())
		"can_found_family":
			return d.can_found_family()
		"debt_overdue":
			return GameDebts.owed(d) > 0 and d.world.year > float(GameDebts.debt(d).get("due", 1 << 30))
		"claim_waiting":
			return not GameKin.claims(d).is_empty()
		"family_matter":
			return not GameFamilyDrama.matter(d).is_empty() or not GameHeirship.dispute(d).is_empty()
		"war_open":
			return GameSaga.war_open(d)
		"no_war_side":
			return not d.saga.has("war")
		"plague_here":
			return GameSaga.plague(d).has(d.world.location)
		"injured":
			return not (h.life.get("injuries", []) as Array).is_empty()
		"strained":
			return float(h.life.get("strain", 0.0)) >= float(GameLife.setting("strain_shaken"))
		"heirloom_stolen":
			return not GameSaga.stolen(d).is_empty()
		"nemesis_open":
			return d.saga.has("nemesis")
		"legend_here":
			return not d.available_boss().is_empty()
		"idle_gold":
			return h.gold >= int(setting("idle_gold"))
		"no_house":
			return d.house.values().all(func(v): return int(v) <= 0)
		"no_ambition":
			return not h.life.has("ambition")
		"hunted":
			return d.total_hunts > 0 or h.battles_won > 0
		"no_motto":
			return GameBloodline.motto_of(d).is_empty()
		"second_generation":
			return d.gen >= 2
		"can_make_art":
			return h.known_feats.any(func(f): return GameArts.invent_error(d, str(f)) == "")
		"can_mentor":
			for i in h.children.size():
				if GameLife.mentor_error(d, i) == "":
					return true
			return false
		"old":
			return h.age >= h.lifespan * float(setting("old_share")) and d.can_retire()
		"no_advisor":
			return not d.saga.has("advisor")
		"town_angry":
			return GameKingdom.holdings(d).any(func(t): return GameKingdom.warning(t) != "")
		"town_threatened":
			return not GameWatch.threat(d).is_empty()
		"town_taken":
			return GameKingdom.holdings(d).any(func(t): return GameWatch.occupied(t))
		"town_held_back":
			return not GameCrown.back(d).is_empty()
		"crown_ready":
			return not GameKingdom.holdings(d).is_empty() and GameCrown.raise_error(d) == ""
		"ally_asks":
			return GameLeague.waiting(d) != ""
		"ally_ready":
			return GameLeague.pacts(d).any(func(t): return GameLeague.send_error(d, str(t["id"])) == "")
		"town_trusts":
			return GameKingdom.courted(d).any(func(t): return GameKingdom.trusted(d, str(t["id"])))
	return false


static func _applies(d: GameDynasty, c: Dictionary) -> bool:
	return (c.get("when", []) as Array).all(func(p): return holds(d, str(p)))


static func _fill(d: GameDynasty, s: String) -> String:
	var nem: Dictionary = d.saga.get("nemesis", {})
	return s.format({"name": d.heir.name if d.heir != null else "", "nemesis": str(nem.get("name", ""))})


## The counsel to show now: the first that applies and is not in `seen` (the ids the player dismissed), as
## {id, advisor, title, name, color, race, class, seated, text, line}, or {}.
static func current(d: GameDynasty, seen: Array = []) -> Dictionary:
	for c in data()["counsel"]:
		if str(c["id"]) in seen or not _applies(d, c):
			continue
		return _speak(d, c)
	return {}


static func _speak(d: GameDynasty, c: Dictionary) -> Dictionary:
	var v := voice(d, str(c["advisor"]))
	var words := _fill(d, str(c["text"]))
	v["id"] = str(c["id"])
	v["advisor"] = str(c["advisor"])
	v["text"] = words
	v["line"] = text("speaks", {"title": GameText.cap_first(str(v["title"])), "name": v["name"], "text": words})
	return v


## What advisor `id` would say now, dismissed or not: their first counsel that applies, else their idle words.
static func advice(d: GameDynasty, id: String) -> Dictionary:
	for c in data()["counsel"]:
		if str(c["advisor"]) == id and _applies(d, c):
			return _speak(d, c)
	var v := voice(d, id)
	v["id"] = ""
	v["advisor"] = id
	v["text"] = str(data()["idle"].get(id, ""))
	v["line"] = text("speaks", {"title": GameText.cap_first(str(v["title"])), "name": v["name"], "text": v["text"]})
	return v


static func validate() -> Array:
	var out: Array = []
	var d := data()
	for k in ["advisors", "seats", "settings", "counsel", "idle", "text"]:
		if not d.has(k):
			out.append("council.json has no %s" % k)
	if not out.is_empty():
		return out
	var ids: Array = []
	for a in d["advisors"]:
		if str(a["id"]) in ids:
			out.append("advisor %s twice" % str(a["id"]))
		ids.append(str(a["id"]))
		if not GameData.races.has(str(a.get("race", ""))) or not GameData.classes.has(str(a.get("class", ""))) or not str(a.get("color", "")).begins_with("#"):
			out.append("advisor %s needs a known race, class and a colour" % str(a["id"]))
		if not d["idle"].has(a["id"]):
			out.append("advisor %s has no idle words" % str(a["id"]))
	for c in GameData.classes:
		if not d["seats"].has(c):
			out.append("calling %s has no seat on the council" % str(c))
	for c in d["seats"]:
		if str(d["seats"][c]) not in ids or not GameData.classes.has(c):
			out.append("seat %s -> %s: unknown calling or advisor" % [str(c), str(d["seats"][c])])
	var seen: Array = []
	for c in d["counsel"]:
		if str(c["id"]) in seen:
			out.append("counsel %s twice" % str(c["id"]))
		seen.append(str(c["id"]))
		if str(c.get("advisor", "")) not in ids:
			out.append("counsel %s: unknown advisor" % str(c["id"]))
		for p in c.get("when", []):
			if str(p) not in PREDICATES:
				out.append("counsel %s: unknown question %s" % [str(c["id"]), str(p)])
		if str(c.get("text", "")).length() > int(d["settings"]["text_max"]):
			out.append("counsel %s is longer than %d characters" % [str(c["id"]), int(d["settings"]["text_max"])])
	return out
