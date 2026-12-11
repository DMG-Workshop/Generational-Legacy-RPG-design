## Trials (roadmap item 67, docs/TRIALS.md): timed tests in each realm, each run by a trial-master creature and reached through
## a small quest. Passing one gives the heir one lasting gain of its focus (Body, Will, Lore, Mastery, Spirit, Wild, Pact).
## Content is in data/world/trials.json. Where a realm's trials stand is a pure function of the world seed (`placed`). THE
## QUEST: each trial has steps (visit a place, offer gold, reach a level) the family does in order with `do_step`; the trial
## starts only once they are all done, and it is the quest's last step: the gain is given when the trial is passed. THE
## MASTER: a creature of data/creatures speaks the trial's lines (opening, a line for each stage, success, failure) and
## judges it; a trial marked `fight` is won by beating the master through the dynasty's own battle path (`begin_master`,
## `settle_master`). THE TIME: a trial runs on the world clock in world hours (GameDay's day is 24 hours); `wait` feeds
## GameClock. THE CHECK: a seeded roll on dice keyed on the world seed, the trial, the heir and the try, never the
## dynasty's. Failing costs health or gold, never a life, and a retry waits `retry_hours`. Gains are stat bonuses read
## through `bonus` (capped per focus and stat) and Lore unlocks a spell or feat the class suits. `Spirit` gains marked
## `legacy` pass to heirs. The autopilot (GameBot) never calls any of this, so seeded lives are unchanged.
## Saved: `GameHeir.trials_done` (ids; "id:fb" for a Lore trial that gave its fallback) and `GameDynasty.trials`
## ({steps, legacy, active, tries, retry}), each only once something is done, and both cleaned on load.
class_name GameTrials
extends RefCounted

const PATH := "res://data/world/trials.json"
const STEP_KINDS := ["visit", "offering", "level"]
const RISK_KINDS := ["hurt", "cost"]
const TEXT_KEYS := ["no_trial", "not_placed", "realm_closed", "done_already", "one_at_a_time", "low_level", "wrong_class", "needs_trial", "quest_open",
	"retry_wait", "retry_wait_one", "started", "left", "not_ready", "not_ready_one", "no_active", "step_blocked", "need_place", "need_gold", "need_level", "no_step", "quest_done", "passed", "failed",
	"hurt", "hurt_none", "cost", "gain_stat", "gain_capped", "gain_unlock", "gain_legacy", "drawback", "fight_first", "fight_begins", "fight_not_run", "no_fight", "stage", "preview_stat", "preview_lore", "site_hint", "site_speak", "site_speak_passed",
	"title_goal", "title_held", "companion_fight", "companion_absent", "companion_down", "companion_goes", "companion_gone", "companion_hurt", "companion_shaken"]

static var _cache: Dictionary = {}
static var _index: Dictionary = {}


static func data() -> Dictionary:
	if _cache.is_empty():
		_cache = GameData.load_json(PATH)
		_index = {}
		for realm in _cache["realms"]:
			for t in _cache["realms"][realm]["trials"]:
				t["realm"] = realm
				_index[str(t["id"])] = t
	return _cache


static func setting(key: String) -> Variant:
	return data()["settings"][key]


static func text(key: String, vals: Dictionary = {}) -> String:
	return str(data()["text"][key]).format(vals)


static func realm_ids() -> Array:
	var out: Array = data()["realms"].keys()
	out.sort()
	return out


static func ids() -> Array:
	data()
	var out: Array = _index.keys()
	out.sort()
	return out


static func has(id: String) -> bool:
	data()
	return _index.has(id)


static func trial(id: String) -> Dictionary:
	data()
	return _index.get(id, {})


static func pool(realm: String) -> Array:
	return data()["realms"].get(realm, {}).get("trials", [])


static func focus_name(focus: String) -> String:
	return str(data()["focuses"].get(focus, {}).get("name", focus))


static func focus_cap(focus: String) -> Dictionary:
	return data()["focuses"].get(focus, {}).get("cap", {})


# ---------------------------------------------------------------- a realm's title

## The title a realm's trials give the heir who has passed every one standing there: {id, name, about} from the realm's `title`, or {}.
static func realm_title(realm: String) -> Dictionary:
	var t: Variant = data()["realms"].get(realm, {}).get("title", {})
	return t if typeof(t) == TYPE_DICTIONARY else {}


## The realms' titles as GameTitles reads them (personal titles, earned by the condition `trials_realm`), in the order of `realm_ids`.
static func realm_titles() -> Array:
	var out: Array = []
	for realm in realm_ids():
		var t := realm_title(str(realm))
		if pool(str(realm)).is_empty() or str(t.get("id", "")) == "":
			continue
		out.append({"id": str(t["id"]), "name": str(t.get("name", "")), "about": str(t.get("about", "")), "kind": "personal", "when": {"trials_realm": str(realm)}})
	return out


## How far the heir is through the trials standing in a realm: [passed, standing].
static func realm_progress(d: GameDynasty, realm: String) -> Array:
	var placed_here := placed(d.seed_value, realm)
	return [placed_here.filter(func(p): return done(d.heir, str(p["id"]))).size(), placed_here.size()]


## Whether the heir has passed every trial standing in a realm of this world (false where none stands).
static func realm_passed(d: GameDynasty, realm: String) -> bool:
	var pr := realm_progress(d, realm)
	return int(pr[1]) > 0 and int(pr[0]) == int(pr[1])


## Gives the realm's title once the heir has passed every trial standing there and does not hold it yet: the line to tell, or "".
## Kept with the heir's titles (GameHeir.titles), so it saves, loads and is worn as any personal title is.
static func _award_title(d: GameDynasty, realm: String) -> String:
	var t := realm_title(realm)
	var id := str(t.get("id", ""))
	if id == "" or id in d.heir.titles or not realm_passed(d, realm):
		return ""
	d.heir.titles.append(id)
	return GameMessages.text("life", "earns_title", {"name": d.heir.name, "title": str(t.get("name", id))})


## The open realms' titles as the Trials panel shows them: {realm, realm_name, title, passed, total, held, text}.
static func title_rows(d: GameDynasty) -> Array:
	var out: Array = []
	for realm in realm_ids():
		var t := realm_title(str(realm))
		if t.is_empty() or not GameRealms.gate_open(d, str(realm)):
			continue
		var pr := realm_progress(d, str(realm))
		if int(pr[1]) == 0:
			continue
		var held := str(t["id"]) in d.heir.titles
		var vals := {"realm": GameRealms.name_of(str(realm)), "title": str(t["name"]), "passed": int(pr[0]), "total": int(pr[1]), "name": d.heir.name}
		out.append({"realm": str(realm), "realm_name": vals["realm"], "title": str(t["name"]), "passed": int(pr[0]), "total": int(pr[1]), "held": held,
			"text": text("title_held" if held else "title_goal", vals)})
	return out


# ---------------------------------------------------------------- placement

## The trials standing in a realm of the world with this seed: [{id, realm, x, z}]. A pure function of the seed and the realm.
static func placed(seed_value: int, realm: String) -> Array:
	var all := pool(realm)
	var out: Array = []
	if all.is_empty():
		return out
	var r := RandomNumberGenerator.new()
	r.seed = hash([seed_value, "trials", realm])
	var order: Array = all.map(func(t): return str(t["id"]))
	for i in range(order.size() - 1, 0, -1):
		var j := r.randi_range(0, i)
		var tmp = order[i]
		order[i] = order[j]
		order[j] = tmp
	var n := clampi(r.randi_range(int(setting("place_min")), int(setting("place_max"))), 1, order.size())
	var area := int(setting("area"))
	for i in n:
		out.append({"id": order[i], "realm": realm, "x": r.randi_range(0, area - 1), "z": r.randi_range(0, area - 1)})
	return out


## Every placed trial of every realm.
static func placed_all(seed_value: int) -> Array:
	var out: Array = []
	for realm in realm_ids():
		out.append_array(placed(seed_value, realm))
	return out


static func is_placed(d: GameDynasty, id: String) -> bool:
	var t := trial(id)
	if t.is_empty():
		return false
	return placed(d.seed_value, str(t["realm"])).any(func(p): return p["id"] == id)


# ---------------------------------------------------------------- state

static func _st(d: GameDynasty) -> Dictionary:
	return d.trials


static func hours_now(d: GameDynasty) -> float:
	return GameDay.seconds(d) / float(GameDay.setting("day_seconds")) * 24.0


static func done(h: GameHeir, id: String) -> bool:
	return h.trials_done.has(id) or h.trials_done.has(id + ":fb")


static func active(d: GameDynasty) -> Dictionary:
	return _st(d).get("active", {})


static func quest_steps_done(d: GameDynasty, id: String) -> int:
	return int(_st(d).get("steps", {}).get(id, 0))


static func quest_complete(d: GameDynasty, id: String) -> bool:
	return quest_steps_done(d, id) >= (trial(id).get("quest", {}).get("steps", []) as Array).size()


## The step the family is on, or {} when the way in is done.
static func next_step(d: GameDynasty, id: String) -> Dictionary:
	var steps: Array = trial(id).get("quest", {}).get("steps", [])
	var n := quest_steps_done(d, id)
	return steps[n] if n < steps.size() else {}


static func offering_cost(d: GameDynasty, step: Dictionary) -> int:
	return int(round(float(step.get("gold", 0)) * GameData.enemy_scale(d.gen)))


# ---------------------------------------------------------------- what a screen shows

## What passing a trial would give, as words (nothing is applied): "max hp +6%", "a spell or feat your calling can use", with the
## Pact's price and a Spirit gain's passing to heirs.
static func gain_preview(id: String) -> String:
	var t := trial(id)
	if t.is_empty():
		return ""
	var gain: Dictionary = t["gain"]
	var line := ""
	if gain.has("lore"):
		line = text("preview_lore")
	else:
		line = text("preview_stat", {"stat": str(gain["stat"]).replace("_", " "), "value": _percent(float(gain["value"]))})
		if bool(gain.get("legacy", false)):
			line += text("gain_legacy")
	if t.has("drawback"):
		line += text("drawback", {"stat": str(t["drawback"]["stat"]).replace("_", " "), "value": _percent(float(t["drawback"]["value"]))})
	return line


## One trial as a screen draws it: {id, name, focus, focus_name, realm, level, length, master, fight, gain, chance, steps_done,
## steps_total, step_text, step_why, why, status}. `status` is passed, active, way (the way in is not done yet: `step_text` is the next
## step and `step_why` why it cannot be done now, "" when it can), ready (it can be begun) or shut (it cannot: `why`). `chance` is
## the percent chance of passing, -1 for a trial won by a fight. Reads only; no dice.
static func describe(d: GameDynasty, id: String) -> Dictionary:
	var t := trial(id)
	if t.is_empty():
		return {}
	var steps: Array = t["quest"]["steps"]
	var out := {"id": id, "name": str(t["name"]), "focus": str(t["focus"]), "focus_name": focus_name(str(t["focus"])), "realm": str(t["realm"]),
		"level": int(t["gate"].get("level", 1)), "length": int(t["length"]), "master": str(t["master"]["name"]), "master_id": str(t["master"]["id"]), "fight": bool(t.get("fight", false)),
		"gain": gain_preview(id), "chance": -1, "steps_done": quest_steps_done(d, id), "steps_total": steps.size(), "step_text": "", "step_why": "", "why": "", "status": ""}
	var heard := heard_in(d, id)
	out["heard"] = "" if heard == "" else str(GameWorldGen.anchor(heard).get("name", heard))
	if not out["fight"]:
		out["chance"] = int(round(chance(d.heir, id) * 100.0))
	out["with"] = str(helper(d).get("name", "")) if str(active(d).get("id", "")) == id else ""
	if done(d.heir, id):
		out["status"] = "passed"
	elif str(active(d).get("id", "")) == id:
		out["status"] = "active"
	elif not quest_complete(d, id):
		out["status"] = "way"
		out["step_text"] = str(next_step(d, id).get("text", ""))
		out["step_why"] = step_block(d, id)
	else:
		out["why"] = start_block(d, id)
		out["status"] = "ready" if out["why"] == "" else "shut"
	return out


const _RANK := {"active": 0, "ready": 1, "way": 2, "shut": 3, "passed": 4}


## The trials of this world that stand in a realm whose gate is open, as `describe` gives them: the one under way first, then those that
## can be begun, those with a way in to do, those that cannot be begun, and the passed; by level within each.
static func listing(d: GameDynasty) -> Array:
	var out: Array = []
	for p in placed_all(d.seed_value):
		if GameRealms.gate_open(d, str(p["realm"])):
			out.append(describe(d, str(p["id"])))
	out.sort_custom(func(a, b):
		if _RANK[a["status"]] != _RANK[b["status"]]:
			return _RANK[a["status"]] < _RANK[b["status"]]
		if a["level"] != b["level"]:
			return a["level"] < b["level"]
		return str(a["id"]) < str(b["id"]))
	return out


## Lets the world hours of the trial under way go by (the hours that are left, and a little over so the last one is not lost to rounding).
## Returns the clock's messages; none when no trial is under way.
static func wait_out(d: GameDynasty) -> Array:
	if active(d).is_empty():
		return []
	return wait(d, remaining(d) + 0.01)


# ---------------------------------------------------------------- sites in the open world

## The sites of the open world's trials the family has found (as the world map marks them), each with the creature that runs it:
## {id, name, focus_name, master, master_id, x, z, passed}. A pure function of the seed and what the family has done.
static func sites(d: GameDynasty) -> Array:
	var out: Array = []
	for m in GameWorldMap.trial_markers(d):
		if bool(m.get("rumour", false)):   # only heard of: no site to use until it is found
			continue
		var s: Dictionary = (m as Dictionary).duplicate()
		s["master_id"] = str(trial(str(m["id"]))["master"]["id"])
		out.append(s)
	return out


## The found site within `site_reach` tiles of a tile (the nearest), or {}.
static func site_near(d: GameDynasty, x: int, z: int) -> Dictionary:
	var reach := float(setting("site_reach"))
	var best := {}
	var best_dist := reach + 0.001
	for s in sites(d):
		var dist := Vector2(float(int(s["x"]) - x), float(int(s["z"]) - z)).length()
		if dist <= reach and dist < best_dist:
			best = s
			best_dist = dist
	return best


## The line the place line adds beside a site.
static func site_hint(d: GameDynasty, x: int, z: int) -> String:
	var s := site_near(d, x, z)
	return "" if s.is_empty() else text("site_hint", {"trial": str(s["name"]), "master": str(s["master"])})


## What Use does at a site: the master speaks (the trial's opening line, or its success line once passed) and the Trials panel opens, where the way in,
## the hours and the trial itself are done. Changes nothing itself: {ok, text, open: "trials", trial}.
static func site_use(d: GameDynasty, id: String) -> Dictionary:
	var t := trial(id)
	if t.is_empty():
		return {"ok": false, "text": text("no_trial")}
	var passed := done(d.heir, id)
	var vals := {"master": str(t["master"]["name"]), "trial": str(t["name"]), "name": d.heir.name, "line": str(t["lines"]["success" if passed else "opening"])}
	return {"ok": true, "text": GameText.cap_first(text("site_speak_passed" if passed else "site_speak", vals)), "open": "trials", "trial": id}


# ---------------------------------------------------------------- hearsay

## Whether the family has found a trial's site (the first step of its way in is done, or it is passed).
static func found(d: GameDynasty, id: String) -> bool:
	return quest_steps_done(d, id) >= 1 or done(d.heir, id)


## The town where the family heard of a trial, or "" (heard of only until it is found).
static func heard_in(d: GameDynasty, id: String) -> String:
	return "" if found(d, id) else str(_st(d).get("heard", {}).get(id, ""))


## The trial of the open world that townsfolk of `place` speak of on `day`: {id, name, master, x, z} of one the family has not found, picked by a
## hash of the seed, the town and the day, or {} when every one is found. Pure: nothing is drawn from the dynasty's dice.
static func rumour(d: GameDynasty, place: String, day: int) -> Dictionary:
	var open: Array = placed(d.seed_value, "material").filter(func(p): return not found(d, str(p["id"])))
	if open.is_empty():
		return {}
	var p: Dictionary = open[abs(hash([d.seed_value, "trial_rumour", place, day])) % open.size()]
	var t := trial(str(p["id"]))
	var tile := GameWorldMap.trial_tile(d, p)
	return {"id": str(p["id"]), "name": str(t["name"]), "master": str(t["master"]["name"]), "x": tile.x, "z": tile.y}


## Notes that the family heard of a trial in `place` (the first town to speak of it is kept). Hearing is not finding: the way in is untouched.
static func hear(d: GameDynasty, id: String, place: String) -> void:
	if not has(id) or found(d, id) or place == "":
		return
	if not d.trials.has("heard"):
		d.trials["heard"] = {}
	if not d.trials["heard"].has(id):
		d.trials["heard"][id] = place


# ---------------------------------------------------------------- the quest

## Why the next step cannot be done now, or "".
static func step_block(d: GameDynasty, id: String) -> String:
	if not has(id):
		return text("no_trial")
	var s := next_step(d, id)
	if s.is_empty():
		return text("no_step")
	match str(s["kind"]):
		"visit":
			if d.world.location != str(s["place"]):
				return text("need_place", {"place": GameQuests.place_name(str(s["place"]))})
		"offering":
			if d.heir.gold < offering_cost(d, s):
				return text("need_gold", {"gold": offering_cost(d, s)})
		"level":
			if d.heir.level < int(s["level"]):
				return text("need_level", {"level": int(s["level"])})
	return ""


## Does the next step of a trial's quest. Returns the line to tell: the step's own, the master's when it is the last, or why not.
static func do_step(d: GameDynasty, id: String) -> String:
	var why := step_block(d, id)
	if why != "":
		return text("step_blocked", {"why": why})
	var s := next_step(d, id)
	if str(s["kind"]) == "offering":
		d.heir.gold -= offering_cost(d, s)
	if not d.trials.has("steps"):
		d.trials["steps"] = {}
	d.trials["steps"][id] = quest_steps_done(d, id) + 1
	var line := str(s.get("done", ""))
	if quest_complete(d, id):
		line += " " + text("quest_done", {"trial": str(trial(id)["name"])})
		d.set_flag("trial_%s_way" % id)
	d._say(line)
	return line


# ---------------------------------------------------------------- starting

## Why a trial cannot be started now, or "".
static func start_block(d: GameDynasty, id: String) -> String:
	var t := trial(id)
	if t.is_empty():
		return text("no_trial")
	if not is_placed(d, id):
		return text("not_placed")
	if not GameRealms.gate_open(d, str(t["realm"])):
		return text("realm_closed")
	if done(d.heir, id):
		return text("done_already", {"name": d.heir.name})
	if not active(d).is_empty():
		return text("one_at_a_time", {"name": d.heir.name})
	var g: Dictionary = t["gate"]
	if d.heir.level < int(g.get("level", 1)):
		return text("low_level", {"level": int(g.get("level", 1))})
	if g.has("classes") and d.heir.class_id not in g["classes"]:
		return text("wrong_class")
	if g.has("trial") and not done(d.heir, str(g["trial"])):
		return text("needs_trial", {"trial": str(trial(str(g["trial"])).get("name", g["trial"]))})
	var wait: float = float(_st(d).get("retry", {}).get(id, 0.0)) - hours_now(d)
	if wait > 0.0:
		var hours := int(ceil(wait))
		return text("retry_wait_one") if hours == 1 else text("retry_wait", {"hours": hours})
	if not quest_complete(d, id):
		return GameText.cap_first(text("quest_open", {"master": str(t["master"]["name"]), "step": str(next_step(d, id).get("text", ""))}))
	return ""


## Why a companion cannot go into a trial with the heir, or "" (no companion, "", always can). A trial won by a fight brings the whole
## party into the fight as any battle does, so no one is chosen for it.
static func companion_block(d: GameDynasty, id: String, companion: String) -> String:
	if companion == "":
		return ""
	if bool(trial(id).get("fight", false)):
		return text("companion_fight")
	var m := d.party.member(companion)
	if m.is_empty():
		return text("companion_absent")
	if int(m.get("hp", 0)) <= 0:
		return text("companion_down", {"companion": str(m["name"])})
	return ""


## The party members who may go into a trial with the heir: [{id, name, why}] (`why` "" when they can).
static func companions(d: GameDynasty, id: String) -> Array:
	var out: Array = []
	if bool(trial(id).get("fight", false)):
		return out
	for m in d.party.members:
		out.append({"id": str(m["id"]), "name": str(m["name"]), "why": companion_block(d, id, str(m["id"]))})
	return out


## The companion with the heir in the trial under way, as a party member, or {} (gone alone, or they left the party or fell since).
static func helper(d: GameDynasty) -> Dictionary:
	var cid := str(active(d).get("with", ""))
	if cid == "":
		return {}
	var m := d.party.member(cid)
	return m if not m.is_empty() and int(m.get("hp", 0)) > 0 else {}


## Begins a trial, alone or with a companion of the party (`companion`, a member id). Returns the master's opening line, or why not.
static func start(d: GameDynasty, id: String, companion: String = "") -> String:
	var why := start_block(d, id)
	if why == "":
		why = companion_block(d, id, companion)
	if why != "":
		return why
	var t := trial(id)
	d.trials["active"] = {"id": id, "start": hours_now(d)}
	var line := "%s %s" % [text("started", {"name": d.heir.name, "trial": str(t["name"])}), str(t["lines"]["opening"])]
	if companion != "":
		d.trials["active"]["with"] = companion
		line = "%s %s" % [line, text("companion_goes", {"companion": str(d.party.member(companion)["name"]), "name": d.heir.name})]
	d._say(line)
	return line


## World hours spent in the trial now under way.
static func spent(d: GameDynasty) -> float:
	var a := active(d)
	return 0.0 if a.is_empty() else maxf(0.0, hours_now(d) - float(a["start"]))


static func remaining(d: GameDynasty) -> float:
	var a := active(d)
	return 0.0 if a.is_empty() else maxf(0.0, float(trial(str(a["id"]))["length"]) - spent(d))


## The master's line for the stage the trial is in.
static func stage_line(d: GameDynasty) -> String:
	var a := active(d)
	if a.is_empty():
		return ""
	var t := trial(str(a["id"]))
	var stages: Array = t["lines"]["stages"]
	var i := clampi(int(floor(spent(d) / float(t["length"]) * float(stages.size()))), 0, stages.size() - 1)
	return text("stage", {"n": i + 1, "total": stages.size(), "line": str(stages[i])})


## Lets world hours pass on the world clock (the day, hunger and raids go on). Returns the clock's messages.
static func wait(d: GameDynasty, hours: float) -> Array:
	return GameClock.feed(d, maxf(0.0, hours) / 24.0 * float(GameDay.setting("day_seconds")))


## Leaves the trial under way; its progress is lost.
static func leave(d: GameDynasty) -> String:
	var a := active(d)
	if a.is_empty():
		return text("no_active")
	var line := text("left", {"name": d.heir.name, "trial": str(trial(str(a["id"]))["name"])})
	d.trials.erase("active")
	d._say(line)
	return line


# ---------------------------------------------------------------- resolution

## The chance the heir passes a trial's check: score / (score + difficulty), kept within the data's limits.
static func chance(h: GameHeir, id: String) -> float:
	var c: Dictionary = trial(id)["check"]
	var score := float(h.stat(str(c["stat"])))
	return clampf(score / (score + float(c["difficulty"])), float(setting("check_min")), float(setting("check_max")))


## The chance of passing with a companion: the heir's score plus `companion_share` of the companion's score in the same stat, kept within
## the same limits. With no companion (`companion` "" or not in the party) it is exactly `chance`.
static func chance_with(d: GameDynasty, id: String, companion: String) -> float:
	var m := d.party.member(companion) if companion != "" else {}
	if m.is_empty() or int(m.get("hp", 0)) <= 0:
		return chance(d.heir, id)
	var c: Dictionary = trial(id)["check"]
	var stat := str(c["stat"])
	var score := float(d.heir.stat(stat)) + float(setting("companion_share")) * float(d.party.unit(d, m).stat(stat))
	return clampf(score / (score + float(c["difficulty"])), float(setting("check_min")), float(setting("check_max")))


## The trial's own dice for this heir's try.
static func dice(d: GameDynasty, id: String) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = hash([d.seed_value, "trial", id, d.heir.id, int(_st(d).get("tries", {}).get(id, 0))])
	return r


## Finishes the trial under way once its hours are spent. A trial won by a fight waits for `settle_master`. Returns the lines.
static func finish(d: GameDynasty) -> Array:
	var a := active(d)
	if a.is_empty():
		return [text("no_active")]
	var id := str(a["id"])
	var t := trial(id)
	if remaining(d) > 0.0:
		var left := int(ceil(remaining(d)))
		return [text("not_ready_one", {"trial": str(t["name"])}) if left == 1 else text("not_ready", {"trial": str(t["name"]), "hours": left})]
	var won := false
	var pre: Array = []
	var help := helper(d)
	if str(a.get("with", "")) != "" and help.is_empty():   # the companion left the party or fell while the hours went by
		pre.append(text("companion_gone"))
	if bool(t.get("fight", false)):
		if not bool(a.get("won", false)):
			return [text("fight_first", {"master": GameText.cap_first(str(t["master"]["name"]))})]
		won = true
	else:
		won = dice(d, id).randf() < chance_with(d, id, str(help.get("id", "")))
	if not d.trials.has("tries"):
		d.trials["tries"] = {}
	d.trials["tries"][id] = int(d.trials["tries"].get(id, 0)) + 1
	d.trials.erase("active")
	var out: Array = pre
	if won:
		out.append("%s %s" % [str(t["lines"]["success"]), text("passed", {"name": d.heir.name, "trial": str(t["name"]), "gain": _give(d, id)})])
		d.set_flag("trial_" + id)
		var title_line := _award_title(d, str(t["realm"]))
		if title_line != "":
			out.append(title_line)
	else:
		out.append("%s %s" % [str(t["lines"]["failure"]), _setback(d, id, help)])
	for m in out:
		d._say(m)
	return out


## A failed trial's price: a hurt one hurts the heir (and the companion with them, by the same share of their own health; neither below 1),
## a cost is paid once by the heir.
static func _setback(d: GameDynasty, id: String, help: Dictionary = {}) -> String:
	var t := trial(id)
	var risk: Dictionary = t["risk"]
	var h := d.heir
	var parts: Array = []
	if str(risk["kind"]) == "hurt":
		var lost := mini(h.hp - 1, int(round(float(h.max_hp()) * float(risk["hp_pct"]))))
		lost = maxi(0, lost)
		h.hp -= lost
		parts.append(text("hurt", {"hp": lost}) if lost > 0 else text("hurt_none"))
		if not help.is_empty():
			var u := d.party.unit(d, help)
			var c_lost := maxi(0, mini(int(help["hp"]) - 1, int(round(float(u.max_hp()) * float(risk["hp_pct"])))))
			help["hp"] = int(help["hp"]) - c_lost
			parts.append(text("companion_hurt", {"companion": str(help["name"]), "hp": c_lost}) if c_lost > 0 else text("companion_shaken", {"companion": str(help["name"])}))
	var gold := mini(h.gold, int(risk.get("gold", 0)))
	if gold > 0:
		h.gold -= gold
		parts.append(text("cost", {"gold": gold}))
	if not d.trials.has("retry"):
		d.trials["retry"] = {}
	d.trials["retry"][id] = hours_now(d) + float(setting("retry_hours"))
	return text("failed", {"name": h.name, "trial": str(t["name"]), "setback": " ".join(parts)}).strip_edges()


static func _percent(v: float) -> String:
	var p := v * 100.0
	if is_equal_approx(p, round(p)):
		return "%+d%%" % int(round(p))
	return "%+.1f%%" % p   # a half-percent gain (4.5) reads as it is


static func _give(d: GameDynasty, id: String) -> String:
	var t := trial(id)
	var h := d.heir
	var gain: Dictionary = t["gain"]
	var line := ""
	if gain.has("lore"):
		var pick := _lore_pick(d, id)
		if pick.is_empty():
			h.trials_done.append(id + ":fb")
			line = _stat_line(h, t, gain["fallback"])
		else:
			h.trials_done.append(id)
			if str(pick["kind"]) == "spell":
				h.spells.append(str(pick["id"]))
				h.spell_news.append(str(pick["id"]))
				line = text("gain_unlock", {"what": str(GameCombat.spell(str(pick["id"])).get("name", pick["id"]))})
			else:
				h.known_feats.append(str(pick["id"]))
				line = text("gain_unlock", {"what": GameFeats.feat_name(str(pick["id"]))})
	else:
		h.trials_done.append(id)
		line = _stat_line(h, t, gain)
		if bool(gain.get("legacy", false)):
			if not d.trials.has("legacy"):
				d.trials["legacy"] = []
			if id not in d.trials["legacy"]:
				d.trials["legacy"].append(id)
			line += text("gain_legacy")
	if t.has("drawback"):
		line += text("drawback", {"stat": str(t["drawback"]["stat"]).replace("_", " "), "value": _percent(float(t["drawback"]["value"]))})
	h.hp = mini(h.hp, h.max_hp())
	return line


static func _stat_line(h: GameHeir, t: Dictionary, gain: Dictionary) -> String:
	var stat := str(gain["stat"])
	var cap := float(focus_cap(str(t["focus"])).get(stat, 0.0))
	var have := _focus_sum(h, str(t["focus"]), stat, str(t["id"]))
	if have >= cap - 0.000001:
		return text("gain_capped")
	return text("gain_stat", {"stat": stat.replace("_", " "), "value": _percent(minf(float(gain["value"]), cap - have))})


## The Lore unlock for this heir: the first of the trial's list that suits the class and is not known yet (picked on the trial's
## dice among them), or {} when none fits, or the focus has given its `unlocks` already: the fallback gain is given then.
static func _lore_pick(d: GameDynasty, id: String) -> Dictionary:
	var h := d.heir
	var t := trial(id)
	var cap := int(focus_cap("lore").get("unlocks", 0))
	var given := 0
	for e in h.trials_done:
		if trial(str(e)).get("focus", "") == "lore" and not str(e).ends_with(":fb"):
			given += 1
	if given >= cap:
		return {}
	var fits: Array = []
	for u in t["gain"]["lore"]:
		if str(u["kind"]) == "spell":
			var cls: Array = GameCombat.spell(str(u["id"])).get("learn", {}).get("classes", [])
			if h.class_id in cls and str(u["id"]) not in h.spells:
				fits.append(u)
		elif GameFeats.class_may(h.class_id, str(u["id"])) and str(u["id"]) not in h.known_feats:
			fits.append(u)
	if fits.is_empty():
		return {}
	return fits[dice(d, id).randi_range(0, fits.size() - 1)]


# ---------------------------------------------------------------- the master's fight

## Starts the fight with the master of the trial under way, once its hours are spent. Null when it is not a fight trial or not ready.
static func begin_master(d: GameDynasty) -> GameBattle:
	var a := active(d)
	if a.is_empty() or d.battle != null or remaining(d) > 0.0:
		return null
	var t := trial(str(a["id"]))
	if not bool(t.get("fight", false)):
		return null
	var foe := d.foe_for(str(t["master"]["id"]), maxi(1, int(round(float(d.heir.level) * float(setting("master_level_mult"))))))
	if foe.is_empty():
		return null
	foe["name"] = str(t["master"]["name"])
	foe["master_of"] = str(a["id"])   # the battle screen draws this trial's master look, not the plain creature
	a["fight"] = true
	d._say(GameText.cap_first(text("fight_begins", {"master": str(t["master"]["name"])})))
	return d._begin_battle([foe], "legend")   # no sickness is rolled on the dynasty's dice, as for a legend


## After `finish_battle`: a victory over the master wins the trial, anything else leaves it to be fought again. Returns the lines.
static func settle_master(d: GameDynasty) -> Array:
	var a := active(d)
	if a.is_empty() or not bool(a.get("fight", false)) or d.battle != null:
		return []
	a.erase("fight")
	if d.last_result != "victory":
		return []
	a["won"] = true
	return finish(d)


# ---------------------------------------------------------------- effects

## The sum of a stat's trial bonuses on a heir: each focus's gains capped, a Pact's drawback added whole.
static func bonus(h: GameHeir, stat: String) -> float:
	var by_focus := {}
	var total := 0.0
	for e in h.trials_done:
		var id := str(e).trim_suffix(":fb")
		var t := trial(id)
		if t.is_empty():
			continue
		var gain: Dictionary = t["gain"]
		if gain.has("lore"):
			if not str(e).ends_with(":fb"):
				continue
			gain = gain["fallback"]
		if str(gain["stat"]) == stat:
			by_focus[t["focus"]] = float(by_focus.get(t["focus"], 0.0)) + float(gain["value"])
		if t.has("drawback") and str(t["drawback"]["stat"]) == stat:
			total += float(t["drawback"]["value"])
	for focus in by_focus:
		total += minf(float(by_focus[focus]), float(focus_cap(str(focus)).get(stat, 0.0)))
	return total


static func _focus_sum(h: GameHeir, focus: String, stat: String, except_id: String) -> float:
	var s := 0.0
	for e in h.trials_done:
		var id := str(e).trim_suffix(":fb")
		var t := trial(id)
		if t.is_empty() or id == except_id or str(t["focus"]) != focus:
			continue
		var gain: Dictionary = t["gain"]
		if gain.has("lore"):
			if not str(e).ends_with(":fb"):
				continue
			gain = gain["fallback"]
		if str(gain["stat"]) == stat:
			s += float(gain["value"])
	return s


## A new heir: Spirit gains marked `legacy` pass down; a trial under way is lost, and so are the waits. Does nothing for a house with no trials.
static func on_succession(d: GameDynasty, c: GameHeir) -> void:
	if d.trials.is_empty():
		return
	d.trials.erase("active")
	d.trials.erase("retry")
	c.trials_done = clean_done(d.trials.get("legacy", []))


# ---------------------------------------------------------------- save / load

## `v` (from a save, so anything) cleaned to known trial ids, once each ("id:fb" only for a Lore trial).
static func clean_done(v: Variant) -> Array:
	var out: Array = []
	if typeof(v) != TYPE_ARRAY:
		return out
	for e in v:
		if typeof(e) != TYPE_STRING or str(e) in out:
			continue
		var id := str(e).trim_suffix(":fb")
		if not has(id) or (str(e).ends_with(":fb") and not trial(id)["gain"].has("lore")):
			continue
		if done_in(out, id):
			continue
		out.append(str(e))
	return out


static func done_in(list: Array, id: String) -> bool:
	return list.has(id) or list.has(id + ":fb")


static func _num(v: Variant) -> bool:
	return typeof(v) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(v))


## After the party is loaded: a companion who is no longer in the party is not with the heir in the trial under way.
static func clean_with(d: GameDynasty) -> void:
	var a := active(d)
	if a.has("with") and not d.party.has_member(str(a["with"])):
		a.erase("with")


## The dynasty's saved trial state, checked: damaged ids and values are dropped. {} when nothing is left.
static func load_state(raw: Variant) -> Dictionary:
	var out := {}
	if typeof(raw) != TYPE_DICTIONARY:
		return out
	var steps := {}
	if typeof(raw.get("steps")) == TYPE_DICTIONARY:
		for id in raw["steps"]:
			if has(str(id)) and _num(raw["steps"][id]):
				var n := clampi(int(raw["steps"][id]), 0, (trial(str(id))["quest"]["steps"] as Array).size())
				if n > 0:
					steps[str(id)] = n
	if not steps.is_empty():
		out["steps"] = steps
	var legacy := clean_done(raw.get("legacy", [])).filter(func(e): return not str(e).ends_with(":fb"))
	if not legacy.is_empty():
		out["legacy"] = legacy
	var a: Variant = raw.get("active")
	if typeof(a) == TYPE_DICTIONARY and typeof(a.get("id")) == TYPE_STRING and has(str(a["id"])) and _num(a.get("start")):
		var act := {"id": str(a["id"]), "start": float(a["start"])}
		for k in ["fight", "won"]:
			if typeof(a.get(k)) == TYPE_BOOL and a[k]:
				act[k] = true
		if typeof(a.get("with")) == TYPE_STRING and str(a["with"]) != "" and not bool(trial(str(a["id"])).get("fight", false)):
			act["with"] = str(a["with"])
		out["active"] = act
	var heard := {}
	if typeof(raw.get("heard")) == TYPE_DICTIONARY:
		for id in raw["heard"]:
			var at: Variant = raw["heard"][id]
			if has(str(id)) and typeof(at) == TYPE_STRING and not GameWorldGen.anchor(str(at)).is_empty():
				heard[str(id)] = str(at)
	if not heard.is_empty():
		out["heard"] = heard
	for key in ["tries", "retry"]:
		var m := {}
		if typeof(raw.get(key)) == TYPE_DICTIONARY:
			for id in raw[key]:
				if has(str(id)) and _num(raw[key][id]) and float(raw[key][id]) > 0.0:
					m[str(id)] = int(raw[key][id]) if key == "tries" else float(raw[key][id])
		if not m.is_empty():
			out[key] = m
	return out


# ---------------------------------------------------------------- validation

static func validate() -> Array:
	var bad: Array = []
	var dat := data()
	for k in ["settings", "focuses", "text", "realms"]:
		if typeof(dat.get(k)) != TYPE_DICTIONARY:
			bad.append("trials.json has no '%s'" % k)
	if not bad.is_empty():
		return bad
	for k in TEXT_KEYS:
		if str(dat["text"].get(k, "")) == "":
			bad.append("trials: no text '%s'" % k)
	if int(setting("place_min")) < 1 or int(setting("place_min")) > int(setting("place_max")):
		bad.append("trials: place_min must be 1 or more and at most place_max")
	var share: Variant = dat["settings"].get("companion_share")
	if not _num(share) or float(share) <= 0.0 or float(share) > 1.0:
		bad.append("trials: settings.companion_share is above 0 and at most 1")
	if int(setting("area")) < 1 or float(setting("check_min")) <= 0.0 or float(setting("check_max")) > 1.0 or float(setting("check_min")) > float(setting("check_max")):
		bad.append("trials: area and the check limits are not sound")
	if float(setting("retry_hours")) < 0.0:
		bad.append("trials: retry_hours is negative")
	if float(setting("site_reach")) < 1.0:
		bad.append("trials: site_reach must be at least 1 tile")
	var seen := {}
	var seen_titles := {}
	var base_focuses := {}
	if dat["realms"].size() < 3:
		bad.append("trials: at least the base world and two realms need trials")
	for realm in dat["realms"]:
		if not GameRealms.has(str(realm)):
			bad.append("trials: '%s' is not a realm" % realm)
		var list: Array = pool(str(realm))
		if list.size() < int(setting("place_min")):
			bad.append("trials: realm '%s' has fewer trials than place_min" % realm)
		var rt := realm_title(str(realm))
		if not list.is_empty():
			if str(rt.get("id", "")).strip_edges() == "" or str(rt.get("name", "")).strip_edges() == "" or str(rt.get("about", "")).strip_edges() == "":
				bad.append("trials: realm '%s' has trials but no title (id, name, about) for passing them all" % realm)
			elif seen_titles.has(str(rt["id"])) or GameData.titles.get("titles", []).any(func(x): return str(x.get("id", "")) == str(rt["id"])):
				bad.append("trials: realm '%s' gives the title '%s', which another title has already" % [realm, rt["id"]])
			seen_titles[str(rt.get("id", ""))] = true
		for t in list:
			var id := str(t.get("id", ""))
			var w := "trial '%s'" % id
			if id == "" or seen.has(id):
				bad.append("trials: a trial has no id or repeats '%s'" % id)
			seen[id] = true
			if str(realm) == GameRealms.home():
				base_focuses[str(t.get("focus", ""))] = true
			bad.append_array(_check_trial(t, w))
	for f in dat["focuses"]:
		if not base_focuses.has(str(f)):
			bad.append("trials: the base world has no '%s' trial" % f)
	for realm in dat["realms"]:
		for t in pool(str(realm)):
			var g: Dictionary = t.get("gate", {})
			if g.has("trial") and not seen.has(str(g["trial"])):
				bad.append("trial '%s': gate names the unknown trial '%s'" % [t.get("id", ""), g["trial"]])
	return bad


static func _check_trial(t: Dictionary, w: String) -> Array:
	var bad: Array = []
	var dat := data()
	for k in ["name", "focus", "length", "gate", "check", "risk", "gain", "master", "quest", "lines"]:
		if not t.has(k):
			bad.append("%s has no '%s'" % [w, k])
	if not bad.is_empty():
		return bad
	var focus := str(t["focus"])
	var cap: Dictionary = focus_cap(focus)
	if not dat["focuses"].has(focus):
		bad.append("%s has the unknown focus '%s'" % [w, focus])
	if str(t["name"]).strip_edges() == "" or float(t["length"]) <= 0.0:
		bad.append("%s needs a name and a length in hours" % w)
	if int(t["gate"].get("level", 0)) < 1:
		bad.append("%s: the gate needs a level of 1 or more" % w)
	for c in t["gate"].get("classes", []):
		if not GameData.classes.has(str(c)):
			bad.append("%s: gate class '%s' is unknown" % [w, c])
	if str(t["check"].get("stat", "")) not in GameHeir.STATS or float(t["check"].get("difficulty", 0)) <= 0.0:
		bad.append("%s: the check needs a stat and a difficulty" % w)
	if str(t["risk"].get("kind", "")) not in RISK_KINDS:
		bad.append("%s: risk kind must be one of %s" % [w, RISK_KINDS])
	if float(t["risk"].get("hp_pct", 0.0)) < 0.0 or float(t["risk"].get("hp_pct", 0.0)) >= 1.0:
		bad.append("%s: a risk must never kill (hp_pct 0 to under 1)" % w)
	var gains: Array = []
	var gain: Dictionary = t["gain"]
	if gain.has("lore"):
		if focus != "lore":
			bad.append("%s: only a Lore trial unlocks" % w)
		if (gain["lore"] as Array).is_empty() or not gain.has("fallback"):
			bad.append("%s: Lore needs a list and a fallback gain" % w)
		for u in gain["lore"]:
			if str(u.get("kind", "")) == "spell" and GameCombat.spell(str(u.get("id", ""))).is_empty():
				bad.append("%s: unknown spell '%s'" % [w, u.get("id", "")])
			elif str(u.get("kind", "")) == "feat" and GameFeats.def(str(u.get("id", ""))).is_empty():
				bad.append("%s: unknown feat '%s'" % [w, u.get("id", "")])
			elif str(u.get("kind", "")) not in ["spell", "feat"]:
				bad.append("%s: a Lore unlock is a spell or a feat" % w)
		if gain.has("fallback"):
			gains.append(gain["fallback"])
	else:
		gains.append(gain)
	for g in gains:
		if not cap.has(str(g.get("stat", ""))) or float(g.get("value", 0.0)) <= 0.0:
			bad.append("%s: a gain needs a positive value for a stat the focus caps (%s)" % [w, str(g.get("stat", ""))])
	if focus == "pact" and (not t.has("drawback") or float(t["drawback"].get("value", 0.0)) >= 0.0):
		bad.append("%s: a Pact must carry a drawback (a negative value)" % w)
	if bool(t.get("fight", false)) and focus not in ["mastery", "pact"]:
		bad.append("%s: only Mastery and Pact trials are won by a fight" % w)
	var m: Dictionary = t["master"]
	if not GameData.creatures.any(func(c): return c["id"] == m.get("id", "")) or str(m.get("name", "")).strip_edges() == "":
		bad.append("%s: the master needs a creature of the game and a name" % w)
	var lines: Dictionary = t["lines"]
	for k in ["opening", "success", "failure"]:
		if str(lines.get(k, "")).strip_edges() == "":
			bad.append("%s: the master has no '%s' line" % [w, k])
	if typeof(lines.get("stages")) != TYPE_ARRAY or (lines["stages"] as Array).is_empty() or (lines["stages"] as Array).any(func(s): return str(s).strip_edges() == ""):
		bad.append("%s: the master needs a line for each stage" % w)
	var steps: Array = t["quest"].get("steps", [])
	if steps.is_empty():
		bad.append("%s: the quest has no steps" % w)
	for s in steps:
		var k := str(s.get("kind", ""))
		if k not in STEP_KINDS or str(s.get("text", "")) == "" or str(s.get("done", "")) == "":
			bad.append("%s: a quest step needs a kind (%s), text and done line" % [w, STEP_KINDS])
		elif k == "visit" and GameWorld.place(str(s.get("place", ""))).is_empty():
			bad.append("%s: a quest step names the unknown place '%s'" % [w, s.get("place", "")])
		elif k == "offering" and int(s.get("gold", 0)) <= 0:
			bad.append("%s: an offering needs gold" % w)
		elif k == "level" and int(s.get("level", 0)) < 1:
			bad.append("%s: a level step needs a level" % w)
	return bad
