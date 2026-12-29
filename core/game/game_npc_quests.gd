## Quests the people of a town ask of the heir themselves, face to face in the open world (core, no UI; data/quests/people.json). They are the
## notice boards' made quests (GameNotices) with one more part in the id, who asks:
##   "made:<town>:<gen>:<turn>:<slot>:<type>:<target>:<n>:<person>"   (the person's own id, its ":" written "~")
## so GameQuests.def builds one from the id alone, and accepting, the carry limit, time limits (GameErrands), the log, saves, failing and paying
## are GameQuests' own. What is different: they never hang on a board, the one who asks is the one who gives and pays (GameQuests.accept_block and
## turn_in take whom the heir is speaking to), and that person alone is the witness GameTownMemory keeps. If they can no longer be found (a
## town laid out anew), the board of their town pays.
## WHO: every turn of the board `givers` people of each of the four towns: residents who are about by day (no work, the fields, the streets) and
## at most `keepers` behind a counter, by dice keyed on the seed, town, generation and turn. Never one of the heir's family, a gate guard or a
## creature; one who has been let down (GameTownMemory "short"), who sleeps, who is running from an alarm, or whose quest the heir is not yet
## of a level for says nothing and has no sign. A heir who already carries all they may is still asked, and told why not. The people of a far town
## ask too while the heir is by it, for what its own roads lead to (GameFarLife). The house's settlements have none.
## KINDS: visit (something lost near a place, found on arriving there), deliver, gather, kill and rescue. An escort ends in another town, away from
## whoever asked, so nobody asks for one.
## Only the open world asks (GameSandbox.use, greeting); the text game, the autopilot and replays never do, and no die of the dynasty's is drawn.
## Run: godot --headless --path . -s res://tests/test_game_npc_quests.gd
class_name GameNpcQuests
extends RefCounted

const PATH := "res://data/quests/people.json"
const TYPES := ["visit", "deliver", "gather", "kill", "rescue"]
const FIRST_SLOT := 10               # (the boards' own slots are below it)
const OFFER := "offer"
const DOING := "doing"
const DONE := "done"
const TEXTS := ["asker", "asker_none", "asker_away", "poster", "task", "limit", "reward", "accept", "quest_done", "quest_done_board", "go_back", "ask_them", "gives_up", "rotted", "have_already", "late", "found", "keep_keepsake",
	"state_visit", "state_kill", "board_by", "board_done", "board_pays"]
const CHOICES := ["quest_take", "quest_later", "quest_give", "quest_drop", "quest_drop_yes", "quest_keep", "quest_wares"]

static var _cache: Dictionary = {}
static var _ids: Dictionary = {}     # town -> {key (what it was worked out for), ids}
static var _people: Dictionary = {}  # a person's id -> {b (their building), i (which of its people)}, or {} for nobody


## The towns were laid out again (GameVillagers.reset_layout): other people live there.
static func reset_layout() -> void:
	_ids = {}
	_people = {}


static func data() -> Dictionary:
	if _cache.is_empty():
		_cache = GameData.load_json(PATH)
	return _cache


static func setting(key: String) -> float:
	return float(data()["settings"][key])


static func text(key: String, vals: Dictionary = {}) -> String:
	return GameText.cap_first(GameText.fill(str(data()["text"][key]), vals))


static func choice(id: String) -> String:
	return str(data()["choices"][id])


static func _h(parts: Array) -> int:
	return absi(hash(parts))


static func is_keepsake(item: String) -> bool:
	return data()["keepsakes"].any(func(k): return str(k["item"]) == item)


# ---------------------------------------------------------------- the quest an id names

## Who asked, by a quest's id; "" for any other quest.
static func npc_of(id: String) -> String:
	if not GameNotices.is_made(id) or id.count(":") != 8:
		return ""
	return id.get_slice(":", 8).replace("~", ":")


## The quest of a nine-part id (GameNotices._build), {} for one that does not hold together.
static func build(id: String, p: PackedStringArray) -> Dictionary:
	var npc := npc_of(id)
	var town := p[1]
	if p[5] not in TYPES or not GameNotices._whole(p[4], FIRST_SLOT) or not npc.begins_with(town + "/") or npc.trim_prefix(town).count(":") != 1 or npc.ends_with(":") or npc.length() > 60:
		return {}
	var q := {}
	if p[5] == "visit":
		if not GameNotices.keeps(town) or not GameNotices._whole(p[2], 1) or not GameNotices._whole(p[3], 0) or not GameNotices._whole(p[7], 1) or int(p[7]) > (data()["keepsakes"] as Array).size() or p[6] not in GameNotices.prisons(town):
			return {}
		q = {"giver": town, "made": "visit", "repeatable": true, "requires": {"min_gen": 1, "flags": [], "not_flags": []},
			"objective": {"type": "visit", "target": p[6], "item": str(data()["keepsakes"][int(p[7]) - 1]["item"]), "years": GameNotices.limit(town, p[6])},
			"reward": GameNotices._errand_pay("visit", GameNotices.way_years(town, p[6]), GameAges.era_of(int(p[2])))}
	else:
		q = GameNotices._made(":".join(p.slice(0, 8)), p.slice(0, 8))
		if q.is_empty():
			return {}
	var o: Dictionary = q["objective"]
	q["id"] = id
	q["npc"] = npc
	q["poster"] = text("poster")
	q["requires"]["min_level"] = int(data()["levels"][p[5]])
	if p[5] == "kill":
		o["years"] = int(setting("kill_years"))
	var vals := {"town": GameQuests.place_name(town), "to": GameQuests.place_name(p[6]), "place": GameQuests.place_name(p[6]), "count": GameQuests.goal(q)}
	if o.has("item"):
		vals["item"] = GameItems.item_name(str(o["item"])).to_lower()
	if o.has("material"):
		vals["material"] = GameMaterials.name_of(str(o["material"])).to_lower()
		vals["units"] = str(data()["units"][str(o["material"])])
	if p[5] == "kill":
		vals["many"] = str(GameNotices._row("bounties", "creature", p[6])["many"])
	if q.has("who"):
		vals["who"] = str(q["who"]["name"])
		vals["role"] = str(q["who"]["role"])
	for k in vals.keys():
		vals[GameText.cap_first(str(k))] = GameText.cap_first(str(vals[k]))
	o["label"] = GameText.fill(str(data()["labels"][p[5]]), vals)
	q["key"] = GameText.fill(str(data()["keys"][p[5]]), vals)
	q["to"] = vals["to"]
	var fit: Array = data()["words"][p[5]]
	var w: Dictionary = fit[_h([id, "words"]) / 7 % fit.size()]
	for k in ["name", "text", "outcome"]:
		q[k] = GameText.cap_first(GameText.fill(str(w[k]), vals))
	return q


# ---------------------------------------------------------------- who asks

static func _key(d: GameDynasty, town: String) -> Array:
	return [d.seed_value, d.town_gen, d.gen, GameNotices.turn(d), town]


## The quests asked in a town this turn, whether or not they have been taken up. (A town of the far world has its people while the heir is by it.)
static func ids(d: GameDynasty, town: String) -> Array:
	if GameData.quests.is_empty() or not GameNotices.keeps(town) or (GameFarTravel.is_far_town(town) and GameTown.far_buildings(town).is_empty()):
		return []
	var key := _key(d, town)
	if (_ids.get(town, {}) as Dictionary).get("key", []) != key:
		if _ids.size() >= 32:
			_ids = {}
		_ids[town] = {"key": key, "ids": _ask(d, town)}
	return _ids[town]["ids"]


## Those of a town who may ask: [{id, keeper}], in the order this turn's hash puts them.
static func askers(d: GameDynasty, town: String) -> Array:
	var out: Array = []
	for b in GameTown.buildings(town):
		if str(b["kind"]) in ["family", "board"] or b.has("people"):
			continue
		var who := GameVillagers.residents(b)
		for i in who.size():
			var keeper: bool = str(who[i]["service"]) != ""
			if str(who[i]["creature"]) == "" and (keeper or str(GameVillagers.job_of(b, i).get("work", "")) in ["", "field", "patrol"]):   # (one who works indoors at a trade is seen by nobody all day)
				out.append({"id": str(who[i]["id"]), "keeper": keeper, "h": _h(_key(d, town) + ["asker", who[i]["id"]])})
	out.sort_custom(func(p, q): return p["h"] < q["h"] or (p["h"] == q["h"] and p["id"] < q["id"]))
	return out


static func _ask(d: GameDynasty, town: String) -> Array:
	var r := RandomNumberGenerator.new()
	r.seed = hash(_key(d, town) + ["npc quests"])
	var types: Array = []   # (a kind as often as its weight says; a kind drawn is out)
	for t in TYPES:
		for _n in int(data()["weights"][t]):
			if not GameFarTravel.is_far_town(town) or GameFarLife.can_ask(town, t):
				types.append(t)
	var out: Array = []
	var keepers := int(setting("keepers"))
	for a in askers(d, town):
		if out.size() >= int(setting("givers")) or types.is_empty():
			break
		if a["keeper"]:
			if keepers <= 0:
				continue
			keepers -= 1
		var type: String = types[r.randi() % types.size()]
		types = types.filter(func(t): return t != type)
		var target := ""
		var n := 1
		match type:
			"visit", "rescue":
				var places := GameNotices.prisons(town)
				target = str(places[r.randi() % places.size()])
				n = 1 + r.randi() % ((data()["keepsakes"] if type == "visit" else GameNotices.data()["travellers"]) as Array).size()
			"deliver":
				var to := GameNotices.others(town)
				target = str(to[r.randi() % to.size()])
				n = 1 + r.randi() % (GameNotices.data()["parcels"] as Array).size()
			"gather":
				var rows := GameNotices.materials(d.era_gen())
				var row: Dictionary = rows[r.randi() % rows.size()]
				target = str(row["material"])
				n = int(row["count"])
			"kill":
				var rows := GameNotices.quarry(town, d.era_gen())
				var row: Dictionary = rows[r.randi() % rows.size()]
				target = str(row["creature"])
				n = int(row["count"])
		out.append(GameNotices.make_id(d, town, FIRST_SLOT + out.size(), type, target, n) + ":" + str(a["id"]).replace(":", "~"))
	return out


## Where somebody lives or works: {b, i}, {} when there is nobody of that id (any more).
static func find(npc: String) -> Dictionary:
	if not _people.has(npc):
		var got := {}
		if away(npc):
			return got
		for b in GameTown.buildings(npc.get_slice("/", 0)):
			if str(b["id"]) == npc.left(npc.rfind(":")):
				var who := GameVillagers.residents(b)
				for i in who.size():
					if str(who[i]["id"]) == npc:
						got = {"b": b, "i": i}
		_people[npc] = got
	return _people[npc]


## Whether somebody's town is one of the far world the heir is not by: who lives there is worked out when they come.
static func away(npc: String) -> bool:
	var town := npc.get_slice("/", 0)
	return GameFarTravel.is_far_town(town) and GameTown.far_buildings(town).is_empty()


## Whether whoever asked for a quest can still be found, to take it from the heir and pay.
static func found_still(_d: GameDynasty, q: Dictionary) -> bool:
	return away(str(q.get("npc", ""))) or not find(str(q.get("npc", ""))).is_empty()


## Where they are now (a tile): out of doors, else at their own door.
static func spot(d: GameDynasty, npc: String) -> Vector2i:
	var at := find(npc)
	if at.is_empty():
		return GameGoal.service_tile(npc.get_slice("/", 0), "board")
	var o := GameVillagers.seen_outside(d, at["b"], at["i"])
	return at["b"]["door"] if o.is_empty() else Vector2i(floori(float(o["x"])), floori(float(o["z"])))


## "the farmer"
static func asker(_d: GameDynasty, q: Dictionary) -> String:
	var at := find(str(q.get("npc", "")))
	if at.is_empty():
		return str(data()["text"]["asker_away" if away(str(q.get("npc", ""))) else "asker_none"])
	var job := GameVillagers.job_of(at["b"], at["i"])
	return str(data()["text"]["asker"]).format({"job": str(data()["jobs"].get(str(job.get("id", "")), str(job.get("name", "")))).to_lower()})


## One of the lines of `text` about a quest.
static func line(d: GameDynasty, q: Dictionary, key: String, more: Dictionary = {}) -> String:
	return text(key, {"heir": d.heir.name, "title": str(q["name"]), "asker": asker(d, q), "town": GameQuests.place_name(str(q["giver"])), "objective": GameQuests.objective_text(q)}.merged(more))


# ---------------------------------------------------------------- how things stand with somebody

## What somebody has to do with the heir's quests now: {id, q, stage (OFFER, DOING or DONE)}, or {} for nothing. One quest at a time: what they
## have asked already comes before what they would ask.
static func standing(d: GameDynasty, npc: String) -> Dictionary:
	if not npc.contains("/") or d.heir == null or d.state != "life":
		return {}
	var mine := {}
	for e in d.quests.active:
		if npc_of(str(e["id"])) == npc:
			var done := d.quests.is_complete(e)
			if done or mine.is_empty():
				mine = {"id": str(e["id"]), "q": GameQuests.def(str(e["id"])), "stage": DONE if done else DOING}
	if not mine.is_empty():
		return mine
	for id in ids(d, npc.get_slice("/", 0)):
		if npc_of(id) == npc:
			var q := GameQuests.def(id)
			if d.heir.level >= int(q["requires"]["min_level"]) and d.quests.is_posted(d, q) and str(GameTownMemory.mind(d, str(q["giver"]), npc).get("tier", "")) != "short":
				return {"id": id, "q": q, "stage": OFFER}
	return {}


## The sign over somebody's head: OFFER, DONE or "" (what is still being done has none).
static func sign_of(d: GameDynasty, npc: String) -> String:
	var s := standing(d, npc)
	return "" if s.is_empty() or s["stage"] == DOING or GameTownAlarm.busy(d, npc) or not _up(d, npc) else str(s["stage"])


## Whether they are about: not in bed, nor gone from behind a counter that is shut.
static func _up(d: GameDynasty, npc: String) -> bool:
	var at := find(npc)
	if at.is_empty():
		return false
	var b: Dictionary = at["b"]
	if str(b["kind"]) != "house":
		return GameShops.open_at(str(b["kind"]), GameDay.hour(d))
	return not GameVillagers.seen_outside(d, b, at["i"]).is_empty() or not bool(GameVillagers.spot(b, at["i"], GameDay.hour(d), GameDay.is_night(d))["asleep"])


## Everyone of a town by a point who has a sign: {id: OFFER or DONE}. Cheap enough for every frame: a town by there is asked for its few givers.
static func signs(d: GameDynasty, x: float, z: float) -> Dictionary:
	var out := {}
	for town in GameNotices.towns() + GameTown.far_ids():
		var a := GameTown.middle(str(town))
		if absf(float(a.x) - x) > setting("sign_tiles") + 60.0 or absf(float(a.y) - z) > setting("sign_tiles") + 60.0:
			continue
		var who := {}
		for id in ids(d, str(town)):
			who[npc_of(id)] = true
		for e in d.quests.active:
			if npc_of(str(e["id"])).begins_with(str(town) + "/"):
				who[npc_of(str(e["id"]))] = true
		for npc in who:
			var s := sign_of(d, npc)
			if s != "":
				out[npc] = s
	return out


# ---------------------------------------------------------------- what they say

## What is said to the heir at a stage: {text, key (the words to draw bold), at (where in the text they stand)}.
static func call_of(d: GameDynasty, q: Dictionary, stage: String) -> Dictionary:
	var said := GameText.fill(str(data()["say"][stage][str(q["made"])]), {"heir": d.heir.name, "key": q["key"], "to": q["to"]})
	return {"text": said, "key": str(q["key"]), "at": said.rfind(str(q["key"]))}


static func _some(group: String, d: GameDynasty, q: Dictionary) -> String:
	var list: Array = data()["say"][group]
	return GameText.fill(str(list[_h([q["id"], group]) % list.size()]), {"heir": d.heir.name})


## What somebody with a quest for the heir says when the heir uses them, in GameTalk.talk's shape with `key` and `at` (call_of), `stage` and
## `lines` (the quest's own words, what is asked, the time and the pay: [{text, tone}]); {} for anyone else, a sleeper or one an alarm has stirred.
static func talk(d: GameDynasty, who: Dictionary) -> Dictionary:
	var npc := str(who.get("id", ""))
	if who.is_empty() or bool(who.get("asleep", false)) or str(who.get("creature", "")) != "" or str(who.get("gate", "")) != "" or GameFamilyHome.is_kin(who) or GameTownAlarm.busy(d, npc):
		return {}
	GameErrands.count_stores(d)
	var s := standing(d, npc)
	if s.is_empty():
		return {}
	var c := call_of(d, s["q"], s["stage"])
	return {"ok": true, "text": GameTalk.text("format.say", {"job": str(who["job"]), "text": c["text"]}), "bare": c["text"], "key": c["key"], "at": c["at"], "who": who, "stage": s["stage"],
		"choices": choices(d, who) + GameTalk.choices_of(who) + GameTownMemory.talk_choices(d, who), "lines": lines(d, who)}


## What the talk panel puts under the greeting: [{text, tone ("said", "plain", "pay" or "note")}].
static func lines(d: GameDynasty, who: Dictionary) -> Array:
	var s := standing(d, str(who.get("id", "")))
	if s.is_empty():
		return []
	var q: Dictionary = s["q"]
	var e := d.quests.entry(str(s["id"]))
	var out: Array = []
	if s["stage"] == OFFER:
		out.append({"text": str(q["text"]), "tone": "said"})
	if s["stage"] != DONE:
		out.append({"text": text("task", {"task": GameQuests.objective_text(q)}), "tone": "plain"})
		out.append({"text": text("limit", {"n": int(q["objective"]["years"])}) if e.is_empty() else "%s: %s." % [GameErrands.time_line(d, e), GameErrands.state_line(q, e)], "tone": "plain"})
	out.append({"text": text("reward", {"reward": GameQuests.reward_text(d, q)}), "tone": "pay"})
	if s["stage"] == OFFER:
		var why := d.quests.accept_block(d, str(s["id"]), str(q["npc"]))
		if why != "":
			out.append({"text": why, "tone": "note"})
	return out


## The heir's answers about the quest: [{id, label}]. `sure` when they have said once that they give it up.
static func choices(d: GameDynasty, who: Dictionary, sure: bool = false) -> Array:
	var s := standing(d, str(who.get("id", "")))
	if s.is_empty() or bool(who.get("asleep", false)):
		return []
	var out: Array = []
	match str(s["stage"]):
		OFFER:
			out = ["quest_take"] if d.quests.accept_block(d, str(s["id"]), str(s["q"]["npc"])) == "" else []
		DONE:
			out = ["quest_give"]
		DOING:
			out = ["quest_drop_yes", "quest_keep"] if sure else ["quest_drop"]
	return out.map(func(id): return {"id": id, "label": choice(id)})


## The answer to one of them: {ok, text, bare, key, at, changed (something to be kept), lines (what else is to be told)}.
static func reply(d: GameDynasty, who: Dictionary, id: String) -> Dictionary:
	var s := standing(d, str(who.get("id", "")))
	if s.is_empty():
		return {"ok": false, "text": "", "bare": ""}
	var q: Dictionary = s["q"]
	var npc := str(q["npc"])
	var said := {"text": "", "key": "", "at": -1}
	var told: Array = []
	var changed := false
	match id:
		"quest_take":
			if d.quests.accept_block(d, str(s["id"]), npc) != "":
				return {"ok": false, "text": "", "bare": ""}
			var town := str(q["giver"])
			if str(d.world.location) != town and not GameFarTravel.is_far_town(town):   # (met out in the town's fields: the heir has come to the town, and what waits for that is told)
				d.world.visit(town)
				d.quests.on_arrive(d, town)
			told = d.quests.accept(d, str(s["id"]), npc).slice(1)
			said["text"] = _some("taken", d, q)
			changed = true
		"quest_give":
			var before := d.quests.total_done()
			told = d.quests.turn_in(d, str(s["id"]), npc)
			changed = true
			if d.quests.total_done() > before:
				said["text"] = str(q["outcome"]) + " " + _some("thanks", d, q)
				told = told.filter(func(m): return m != q["outcome"])
			else:   # (what was found has been lost again: it has failed)
				said["text"] = _some("dropped", d, q)
		"quest_drop":
			said["text"] = _some("drop", d, q)
		"quest_keep":
			said = call_of(d, q, DOING)
		"quest_drop_yes":
			told = d.quests.abandon(d, str(s["id"])).slice(1)
			said["text"] = _some("dropped", d, q)
			changed = true
	return {"ok": said["text"] != "", "text": GameTalk.text("format.say", {"job": str(who["job"]), "text": said["text"]}), "bare": said["text"], "key": said["key"], "at": said["at"], "changed": changed, "lines": told}


## Who of a town's people near the heir calls out about a quest, in GameTalk.greeting's shape (with `key` and `at`), or {}. `seen` maps a person's
## id to the day and stage they last did, `last_at` is the clock's seconds when anyone last did; the caller notes both.
static func greeting(d: GameDynasty, tile: Vector2i, seen: Dictionary, last_at: float) -> Dictionary:
	if GameDay.seconds(d) - last_at < setting("call_gap"):
		return {}
	var now := signs(d, float(tile.x), float(tile.y))
	for npc in now.keys():
		if seen.get(npc, "") == note_of(d, now[npc]):
			now.erase(npc)
	if now.is_empty():
		return {}
	var reach := setting("call_tiles")
	for w in GameTalk.nearby(d, float(tile.x) + 0.5, float(tile.y) + 0.5, GameDay.hour(d), reach, minf(reach, float(GameTalk.setting("reach_house")))):
		if now.has(str(w["id"])):
			var g := calls(d, w)
			if not g.is_empty():
				return g
	return {}


## Somebody's call about their quest: {who, text, line, offers, key, at, stage}, or {}.
static func calls(d: GameDynasty, who: Dictionary) -> Dictionary:
	var t := talk(d, who)
	if t.is_empty():
		return {}
	return {"who": who, "text": t["bare"], "line": GameTalk.text("format.call", {"job": str(who["job"]), "text": t["bare"]}) + " " + GameTalk.text("hint.talk"), "offers": true, "key": t["key"], "at": t["at"], "stage": t["stage"]}


## What is noted of a call, so that each is made once a day.
static func note_of(d: GameDynasty, stage: String) -> String:
	return "%d %s" % [GameDay.day_number(d), stage]


## Whoever keeps the shop the heir is in, as GameTalk.nearby names people ({} where nobody of a town with quests does, or the shop is shut).
static func keeper(d: GameDynasty, space: String) -> Dictionary:
	var sp := GameSpaces.space(space)
	var town := str(sp.get("place", ""))
	var service := str(sp.get("service", ""))
	if service == "" or not GameNotices.keeps(town) or GamePeople.in_space(space).is_empty() or (GameShops.is_shop(service) and not GameShops.is_open(d, service)):
		return {}
	var at := find(GameTownMemory.keeper_id(town, service))
	if at.is_empty():
		return {}
	var r: Dictionary = GameVillagers.residents(at["b"])[at["i"]]
	var c := GamePeople.cell_of(GamePeople.in_space(space)[0])
	return {"id": str(r["id"]), "job_id": service, "job": str(GameVillagers.job_of(at["b"], at["i"])["name"]), "work": service, "race": str(r["race"]), "class": str(r["class"]), "scale": float(r["scale"]), "creature": str(r["creature"]),
		"place": town, "gate": "", "x": float(c.x) + 0.5, "z": float(c.y) + 0.5, "asleep": false, "dist": 0.0, "where": "house"}


# ---------------------------------------------------------------- on the way

## The heir has come to the place where something was lost (GameQuests.on_arrive): it is in the pack.
static func found(d: GameDynasty, q: Dictionary, out: Variant) -> void:
	if not q.has("npc"):
		return
	d.give_item(str(q["objective"]["item"]))
	GameErrands._tell(d, line(d, q, "found", {"item": GameItems.item_name(str(q["objective"]["item"])).to_lower(), "place": GameQuests.place_name(str(q["objective"]["target"]))}), out)


# ---------------------------------------------------------------- the data

static func validate() -> Array:
	var bad: Array = []
	GameData.load_all()
	var dat := data()
	for k in ["settings", "weights", "levels", "pay", "keepsakes", "keys", "units", "labels", "say", "words", "choices", "jobs", "text"]:
		if not dat.has(k):
			bad.append("people.json: %s is missing" % k)
	if not bad.is_empty():
		return bad
	for k in ["givers", "keepers", "kill_years", "sign_tiles", "call_tiles", "call_counter", "call_gap"]:
		if not GameLoad.is_num(dat["settings"].get(k)) or float(dat["settings"][k]) <= 0.0:
			bad.append("people.json: settings.%s must be a number above 0" % k)
	for k in ["gold", "gold_year", "xp", "xp_year"]:
		if not GameLoad.is_num(dat["pay"].get(k)) or float(dat["pay"][k]) <= 0.0:
			bad.append("people.json: pay.%s must be a number above 0" % k)
	if (dat["keepsakes"] as Array).is_empty():
		bad.append("people.json: at least one keepsake is needed")
	for k in dat["keepsakes"]:
		if str(GameItems.item_def(str(k.get("item", ""))).get("kind", "")) != "parcel":
			bad.append("people.json: the keepsake '%s' is no item of the kind parcel" % k.get("item", ""))
	for m in GameNotices.data()["materials"]:
		if str(dat["units"].get(str(m["material"]), "")) == "":
			bad.append("people.json: units has no word for %s" % m["material"])
	var per := {"visit": ["item", "place"], "deliver": ["item", "to"], "gather": ["material", "count", "units"], "kill": ["many", "count"], "rescue": ["who", "role", "place"]}
	for t in TYPES:
		if int(dat["weights"].get(t, 0)) < 1 or int(dat["levels"].get(t, 0)) < 1:
			bad.append("people.json: %s needs a weight and a level of 1 or more" % t)
		var known: Array = per[t] + ["town"]
		var all: Array = [["keys", dat["keys"].get(t, "")], ["labels", dat["labels"].get(t, "")]]
		for w in dat["words"].get(t, []):
			for k in ["name", "text", "outcome"]:
				all.append(["words", w.get(k, "")])
		if (dat["words"].get(t, []) as Array).size() < 2:
			bad.append("people.json: words.%s needs at least 2 wordings" % t)
		for row in all:
			if str(row[1]) == "":
				bad.append("people.json: %s of %s has an empty line" % [row[0], t])
			for p in GameLocale.placeholders(str(row[1])):
				if str(p).to_lower() not in known:
					bad.append("people.json: %s of %s uses {%s}, which it has not" % [row[0], t, p])
		for stage in [OFFER, DOING, DONE]:
			var l := str((dat["say"].get(stage, {}) as Dictionary).get(t, ""))
			if l.count("{key}") != 1:
				bad.append("people.json: say.%s.%s names the {key} once" % [stage, t])
			elif stage == OFFER and not (l.contains("{heir}") and l.ends_with("{key}!")):
				bad.append("people.json: say.offer.%s greets the {heir} by name and ends with the {key}" % t)
			for p in GameLocale.placeholders(l):
				if str(p) not in ["heir", "key"] and not (str(p) == "to" and t == "deliver"):
					bad.append("people.json: say.%s.%s uses the unknown word {%s}" % [stage, t, p])
	for g in ["taken", "thanks", "drop", "dropped"]:
		if (dat["say"].get(g, []) as Array).size() < 2:
			bad.append("people.json: say.%s needs at least 2 lines" % g)
	for k in CHOICES:
		if str(dat["choices"].get(k, "")) == "":
			bad.append("people.json: choices.%s is missing" % k)
	for k in TEXTS:
		if str(dat["text"].get(k, "")) == "":
			bad.append("people.json: text.%s is missing" % k)
	for k in dat["text"]:
		if k not in TEXTS:
			bad.append("people.json: text.%s is one nothing asks for" % k)
	if not GameNotices.data()["log"].has("visit"):
		bad.append("notices.json: log has no name for visit")
	if bad.is_empty():   # every keepsake and place, every parcel and town: each makes a whole quest with a name that fits its card
		for town in GameNotices.towns():
			for place in GameNotices.prisons(str(town)):
				for n in (dat["keepsakes"] as Array).size():
					var q := GameNotices.def("made:%s:1:0:%d:visit:%s:%d:%s/house0~0" % [town, FIRST_SLOT, place, n + 1, town])
					if q.is_empty() or str(q["name"]).length() > 42:
						bad.append("people.json: a keepsake lost at %s makes no quest, or one with too long a name" % place)
	return bad
