## The jobs a companion can be given beside the older orders (roadmap item 52): mine (ore for the family's stores), build (materials
## saved on what the family builds, and damaged pieces mended) and tend (the kept animals: better spirits, more earned, more young).
## A job is an order like any other (GameCompanions.ORDERS, saved on the party member). **What it brings comes with the years**, in the text
## game and the open world alike (`on_years`, from GameDynasty._pass_years, once for each whole year the world clock crosses), and goes
## through the code that was already there: GameCraft's stores, GameMine's ore bands, GameRepair, GameBuild and GameRanch. In the open
## world `step` walks the companion between places of their work near their post and has them busy there; that walking earns nothing.
## How well each does it is `skill`: their class and race (data/companions/world.json `classes`, `races`), their own gifts, and what old age
## has taken. No dice of the dynasty's are drawn, nothing of its own is saved, and with nobody on a job every rule here is exactly nothing.
class_name GameCompanionJobs
extends RefCounted

const JOBS := ["mine", "build", "tend"]
const MOST_YEARS := 100   # the most years of work one passing of time can bring


static func setting(key: String) -> float:
	return float(GameCompanions.data()["jobs"][key])


## How good a companion is at a job: 1 for a plain hand, at most `skill_max`.
static func skill(d: GameDynasty, id: String, job: String) -> float:
	var c := GameParty.def(id)
	var races: Dictionary = GameCompanions.data()["races"]
	var race: Dictionary = races.get(str(c.get("race", "")), races["default"])
	var gifts := 1.0 + float((c.get("bonus", {}) as Dictionary).get("all_stats", 0.0))
	return clampf(GameCompanions.class_mult(id, job) * float(race.get(job, 1.0)) * gifts * (1.0 - d.party.decline(d, id)), 0.0, setting("skill_max"))


## The ids of the companions on a job.
static func on_job(d: GameDynasty, job: String) -> Array:
	var out: Array = []
	for m in d.party.members:
		if str(m.get("order", "")) == job:
			out.append(str(m["id"]))
	return out


# ---------------------------------------------------------------- what a job is worth

## Ore a miner brings home in a year (a heir whose people haul more has it here too, as gathering does).
static func ore_a_year(d: GameDynasty, id: String) -> int:
	return maxi(1, int(round(setting("ore_per_year") * skill(d, id, "mine") * GameSubclass.perk(d.heir, "haul_mult"))))


## How deep the miners work: `mine_depth`, or as deep as the family itself has dug, up to `mine_depth_max`.
static func mine_depth(d: GameDynasty) -> int:
	return clampi(GameMine.deepest(d, GameWorldGen.MINE_SITE), int(setting("mine_depth")), int(setting("mine_depth_max")))


## Damaged pieces a builder can mend in a year.
static func mends_a_year(d: GameDynasty, id: String) -> int:
	return maxi(1, int(round(setting("mends_per_year") * skill(d, id, "build"))))


## The best builder at work and the chance they save a unit of material on a piece: {id, chance}, or {} with none.
static func builder(d: GameDynasty) -> Dictionary:
	var out := {}
	for id in on_job(d, "build"):
		var c := minf(setting("save_max"), setting("save_chance") * skill(d, id, "build"))
		if out.is_empty() or c > float(out["chance"]):
			out = {"id": id, "chance": c}
	return out


## A piece was just built and paid for (GameBuild.place, `cost` {material: n} as paid): with a builder at work one unit of the material it
## took most of may be saved and goes back to the stores. Keyed on the seed, the place and the piece, so building it again there gives the
## same. A unit saved is never more than pulling the piece down loses (`validate`). Returns {n, text}, n 0 for none.
static func save_on(d: GameDynasty, place: String, kind: String, cost: Dictionary) -> Dictionary:
	var none := {"n": 0, "text": ""}
	if cost.is_empty():
		return none
	var b := builder(d)
	if b.is_empty() or float(absi(hash([d.seed_value, "builder", place, kind])) % 1000003) / 1000003.0 >= float(b["chance"]):
		return none
	var mats := cost.keys()
	mats.sort()
	var pick := ""
	for m in mats:
		if pick == "" or int(cost[m]) > int(cost[pick]):
			pick = str(m)
	GameCraft.add_material(d, pick, 1)
	return {"n": 1, "text": GameCompanions.text("build_saved", {"name": str(d.party.member(str(b["id"]))["name"]), "material": GameMaterials.name_of(pick).to_lower()})}


## How much care the kept animals get: the tenders' skill together, at most `care_max`; 0 with none.
static func care(d: GameDynasty) -> float:
	var n := 0.0
	for id in on_job(d, "tend"):
		n += skill(d, id, "tend")
	return minf(setting("care_max"), n)


## What the care does, for GameRanch and GameBreeding: 1 (or 0 for `mood`) with nobody tending.
static func work_mult(d: GameDynasty) -> float:
	return 1.0 + setting("tend_work") * care(d)


static func fertility_mult(d: GameDynasty) -> float:
	return 1.0 + setting("tend_fertility") * care(d)


static func mood_gain(d: GameDynasty) -> float:
	return setting("tend_mood") * care(d)


static func neglect_mult(d: GameDynasty) -> float:
	return maxf(0.0, 1.0 - setting("tend_neglect_cut") * care(d))


## What the player is told to expect when the order is given ("" for an order that is not a job).
static func promise(d: GameDynasty, id: String, order: String) -> String:
	match order:
		"mine":
			return GameCompanions.text("mine_promise", {"n": ore_a_year(d, id)})
		"build":
			return GameCompanions.text("build_promise", {"n": mends_a_year(d, id), "pct": int(round(100.0 * minf(setting("save_max"), setting("save_chance") * skill(d, id, "build"))))})
		"tend":
			return GameCompanions.text("tend_none" if d.roster.is_empty() else "tend_promise", {"pct": int(round(100.0 * setting("tend_work") * minf(setting("care_max"), skill(d, id, "tend"))))})
	return ""


# ---------------------------------------------------------------- the years

## Time passes: each whole year the world clock crossed is a year's work, told in the journal and in `msgs`. `year_end` is the world's
## year now (a parameter so a test can set it).
static func on_years(d: GameDynasty, years: float, msgs: Array, year_end: float = -1.0) -> void:
	if years <= 0.0 or d.heir == null or not d.party.members.any(func(m: Dictionary) -> bool: return JOBS.has(str(m.get("order", "")))):
		return
	var end := d.world.year if year_end < 0.0 else year_end
	var last := int(floor(end))
	var n := mini(MOST_YEARS, last - int(floor(end - years)))
	if n <= 0:
		return
	var lines: Array = []
	for id in on_job(d, "mine"):
		lines.append(_mined(d, id, last, n))
	for id in on_job(d, "build"):
		lines.append(_mended(d, id, n))
	lines.append(_tended(d, n))
	for line in lines:
		if line != "":
			d._say(line)
			msgs.append(line)


## `n` years of a miner's ore, up to the year `last`: each unit from a depth of its own down to `mine_depth`, by the ore bands of the ground.
static func _mined(d: GameDynasty, id: String, last: int, n: int) -> String:
	var got := {}
	var depth := mine_depth(d)
	var top := GameMine.ore_from()
	var each := ore_a_year(d, id)
	for y in range(last - n + 1, last + 1):
		var r := RandomNumberGenerator.new()
		r.seed = hash([d.seed_value, "miner", id, y])
		for i in each:
			var ore := GameMine.common_ore(r.randi_range(top, maxi(top, depth)), r.randf())
			if ore != "":
				got[ore] = int(got.get(ore, 0)) + 1
	for m in got:
		GameCraft.add_material(d, str(m), int(got[m]))
	return "" if got.is_empty() else GameCompanions.text("mined", {"name": _name(d, id), "what": _list(got)})


## `n` years of a builder's mending, each piece at the family's own cost (GameRepair), as far as the stores and the purse go.
static func _mended(d: GameDynasty, id: String, n: int) -> String:
	if d.damage.is_empty():
		return ""
	var left := mends_a_year(d, id) * n
	var done := 0
	var gold := 0
	var used := {}
	var why := ""
	for k in GameRepair.damaged(d):
		if left <= 0:
			break
		var c: Vector3i = GameBuild.parse(str(k))
		var cost := GameRepair.cost(d, c.x, c.y, c.z)
		var r := GameRepair.repair(d, c.x, c.y, c.z)
		if not bool(r["ok"]):
			why = str(r["text"])
			continue
		left -= 1
		done += 1
		gold += int(cost["gold"])
		for m in cost["materials"]:
			used[str(m)] = int(used.get(str(m), 0)) + int(cost["materials"][m])
	if done <= 0:
		return "" if why == "" else GameCompanions.text("mend_blocked", {"name": _name(d, id), "why": why})
	var what := _list(used)
	if gold > 0:
		var coin := GameMessages.text("life", "gold_plain", {"n": gold})
		what = coin if what == "" else GameMessages.text("life", "list_comma").join([what, coin])
	var line := GameCompanions.text("mended_one" if done == 1 else "mended", {"name": _name(d, id), "n": done})
	return line if what == "" else "%s %s" % [line, GameCompanions.text("mended_cost", {"what": what})]


## What `n` years of tending came to, one line for all who tend ("" with no animals). The good itself is done in GameRanch and GameBreeding.
static func _tended(d: GameDynasty, n: int) -> String:
	var who := on_job(d, "tend")
	if who.is_empty() or d.roster.is_empty():
		return ""
	var mult := work_mult(d)
	var more := int(round(float(GameRanch.yearly_work(d)["gold"]) * (1.0 - 1.0 / mult) * float(n)))
	var mood := 0
	for e in d.roster:
		mood += int(e.get("mood", 0))
	return GameCompanions.text("tended_gold" if more > 0 else "tended", {"name": GameParty.names_text(who.map(func(id: String) -> String: return _name(d, id))),
		"gold": GameText.num(more), "mood": GameRanch.mood_word(mood / d.roster.size())})


static func _name(d: GameDynasty, id: String) -> String:
	return str(d.party.member(id).get("name", id))


## "3 iron, 1 copper", the names in a fixed order.
static func _list(mats: Dictionary) -> String:
	var ks := mats.keys()
	ks.sort()
	return GameMessages.text("life", "list_comma").join(ks.map(func(m: Variant) -> String: return GameMessages.text("life", "stock_units", {"n": int(mats[m]), "name": GameMaterials.name_of(str(m)).to_lower()})))


# ---------------------------------------------------------------- at work in the open world

## One tick of a companion on a job: they walk between the places of their work near their post (`places`), as a gatherer does between
## nodes, and are busy at each for `job_ticks` (mode "work"). Nothing is taken or earned here. With no such place they keep to their post.
static func step(d: GameDynasty, a: Dictionary, view: Dictionary, tick: int, claimed: Dictionary) -> void:
	var target: Dictionary = a["target"]
	if not target.is_empty():
		var t := Vector2i(int(target["x"]), int(target["z"]))
		var side := GameCompanions._side_of(view, t, GameCompanions._pos(a))
		if int(a["work"]) <= 0:
			if GameCompanions._pos(a).distance_to(GameCompanions._mid(t)) > float(GameCompanions.setting("gather_reach")) and GameCompanions._pos(a).distance_to(side) > 0.05:
				a["mode"] = "walk"
				a["walked"] = int(a.get("walked", 0)) + 1
				if GameCompanions._go(a, side, view) or int(a["walked"]) > int(setting("walk_ticks")):   # cut off from it: on to the next
					a["target"] = {}
				return
			a["work"] = int(setting("job_ticks"))
		a["mode"] = "work"
		a["work"] = int(a["work"]) - 1
		if int(a["work"]) <= 0:
			a["target"] = {}
		return
	var plan: Array = a["plan"]
	while not plan.is_empty():
		var nxt: Dictionary = plan.pop_front()
		var k := GameCompanions.node_key(int(nxt["x"]), int(nxt["z"]))
		if not claimed.has(k):
			claimed[k] = true
			a["target"] = nxt
			a["work"] = 0
			a["walked"] = 0
			a["mode"] = "walk"
			return
	if tick - int(a["scanned"]) >= int(setting("rescan_ticks")):   # (looking takes a while, so not often: they go round the same places till then)
		a["scanned"] = tick
		a["spots"] = places(d, str(a["order"]), GameCompanions._post(a))
	a["plan"] = (a.get("spots", []) as Array).duplicate()
	if (a["plan"] as Array).any(func(s: Dictionary) -> bool: return not claimed.has(GameCompanions.node_key(int(s["x"]), int(s["z"])))):
		return
	if GameCompanions._pos(a).distance_to(GameCompanions._post(a)) > float(GameCompanions.setting("stay_radius")):
		GameCompanions._go(a, GameCompanions._post(a), view)
	a["mode"] = "idle"


## Where a job is done near a post, nearest first, at most `plan_size`: [{x, z}]. A miner's are the ore outcrops and the shafts the family
## has sunk, a builder's the pieces built (the damaged ones first), a tender's the troughs of the kennels, else any piece of the home.
static func places(d: GameDynasty, job: String, post: Vector2) -> Array:
	var found: Array = []
	var r := int(GameCompanions.setting("gather_radius"))
	if job == "mine":
		for n in GameCompanions.scan(d, post):
			if GameMine.is_ore(str(n["material"])):
				found.append({"x": n["x"], "z": n["z"], "rank": 0})
	var shafts: Dictionary = (d.mine.get(GameWorldGen.MINE_SITE, {}) as Dictionary).get("dug", {}) if job == "mine" else {}
	if shafts.is_empty() and (job == "mine" or d.built.is_empty()):
		return _nearest(found, post)
	for dx in range(-r, r + 1):
		for dz in range(-r, r + 1):
			if dx * dx + dz * dz > r * r:
				continue
			var x := floori(post.x) + dx
			var z := floori(post.y) + dz
			if job == "mine":
				if shafts.has(GameCompanions.node_key(x, z)) and GameMine.is_dug(d, GameWorldGen.MINE_SITE, x, 0, z):
					found.append({"x": x, "z": z, "rank": 0})
				continue
			var k := GameBuild.key(x, GameBuild.SURFACE, z)
			var kind := str(d.built.get(k, ""))
			if kind == "" or kind == "road":
				continue
			var first := kind == "trough" if job == "tend" else d.damage.has(k)
			found.append({"x": x, "z": z, "rank": 0 if first else 1})
	return _nearest(found, post)


static func _nearest(found: Array, post: Vector2) -> Array:
	for f in found:
		f["dist"] = Vector2(float(f["x"]) + 0.5, float(f["z"]) + 0.5).distance_squared_to(post)
	found.sort_custom(func(p: Dictionary, q: Dictionary) -> bool:
		if p["rank"] != q["rank"]:
			return p["rank"] < q["rank"]
		if p["dist"] != q["dist"]:
			return p["dist"] < q["dist"]
		return p["x"] < q["x"] or (p["x"] == q["x"] and p["z"] < q["z"]))
	return found.slice(0, int(GameCompanions.setting("plan_size"))).map(func(f: Dictionary) -> Dictionary: return {"x": f["x"], "z": f["z"]})


# ---------------------------------------------------------------- the data

static func validate() -> Array:
	var bad: Array = []
	var dat := GameCompanions.data()
	for k in ["jobs", "races"]:
		if typeof(dat.get(k)) != TYPE_DICTIONARY:
			bad.append("companions/world.json: %s is missing" % k)
	if not bad.is_empty():
		return bad
	for k in ["skill_max", "ore_per_year", "mine_depth", "mine_depth_max", "mends_per_year", "save_chance", "save_max", "tend_mood", "tend_neglect_cut", "tend_work", "tend_fertility", "care_max", "job_ticks", "walk_ticks", "rescan_ticks"]:
		if not GameLoad.is_num(dat["jobs"].get(k)) or float(dat["jobs"][k]) <= 0.0:
			bad.append("companions/world.json: jobs.%s must be a number above 0" % k)
	if not bad.is_empty():
		return bad
	if setting("save_chance") > setting("save_max") or setting("save_max") >= 1.0:
		bad.append("companions/world.json: jobs.save_chance may not pass save_max, and save_max must be under 1")
	if setting("tend_neglect_cut") * setting("care_max") >= 1.0:
		bad.append("companions/world.json: jobs.tend_neglect_cut times care_max must be under 1 (unfed animals still suffer)")
	if setting("mine_depth") < float(GameMine.ore_from()) or setting("mine_depth_max") < setting("mine_depth") or setting("mine_depth_max") > float(GameMine.setting("max_depth")):
		bad.append("companions/world.json: jobs.mine_depth must reach the first ore, and mine_depth_max lie between it and the bottom")
	if not dat["races"].has("default"):
		bad.append("companions/world.json: races needs a 'default'")
	for r in dat["races"]:
		if r != "default" and not GameData.races.has(r):
			bad.append("companions/world.json: '%s' is not a race" % r)
		for job in JOBS:
			if not GameLoad.is_num(dat["races"][r].get(job)) or float(dat["races"][r][job]) <= 0.0:
				bad.append("companions/world.json: race '%s' needs a %s share above 0" % [r, job])
	for comp in GameData.companions:
		if not dat["races"].has(str(comp["race"])):
			bad.append("companions/world.json: companion '%s' is a %s, which has no job shares" % [comp["id"], comp["race"]])
	for id in GameBuild.pieces():   # one unit saved must never make building and pulling down again a gain
		var p: Dictionary = GameBuild.pieces()[id]
		for m in p["cost"]:
			if 1 + int(floor(float(p["cost"][m]) * float(p["refund"]))) > int(p["cost"][m]):
				bad.append("companions/world.json: a builder's saving on a %s and its refund would give back more than it cost" % id)
	for k in ["mine_promise", "build_promise", "tend_promise", "tend_none", "mined", "mended", "mended_one", "mended_cost", "mend_blocked", "tended", "tended_gold", "build_saved"]:
		if not dat["text"].has(k):
			bad.append("companions/world.json: text.%s is missing" % k)
	return bad
