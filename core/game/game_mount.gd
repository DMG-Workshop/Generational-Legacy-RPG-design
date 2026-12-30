## Mounts (roadmap item 24; data/creatures/mount.json). A grown creature of a mount species on the family's ranch can be ridden
## (its roster entry carries `mounted`, saved only when true). A mount raises the most the heir can carry and, once they have
## walked a good stretch of the open world without stopping, shortens the time a step takes; riding trains it (`trained`, 0 to 1,
## saved on the entry), which moves both toward the species' trained numbers. A flying mount crosses water, trees and rocks
## (`fly_ok`). Wild mount species can be tamed in the open world (`tame`, dice keyed on the seed, the creature and the try, never
## the dynasty's), and the shops whose stock has a `mounts` row sell them grown (`buy`). Nothing here touches a battle: the carry
## bonus sits on `GameHeir.mount_carry` (runtime, worked out again by `sync`), the pace is read by `GameSandbox.step_pace`, and
## the autopilot has no mount, so its results and the golden digests do not move.
class_name GameMount
extends RefCounted

const PATH := "res://data/creatures/mount.json"

static var _cache: Dictionary = {}


static func data() -> Dictionary:
	if _cache.is_empty():
		_cache = GameData.load_json(PATH)
	return _cache


static func setting(key: String) -> Variant:
	return data()["settings"][key]


static func text(key: String, vals: Dictionary = {}) -> String:
	return GameText.fill(str(data()["text"][key]), vals)


static func is_mount(species: String) -> bool:
	return data()["mounts"].has(species)


## "" when this creature can be ridden, else the reason it cannot.
static func why_not(e: Dictionary) -> String:
	var name := str(e.get("name", ""))
	if not is_mount(str(e.get("species", ""))):
		return text("not_a_mount", {"name": name})
	if str(e.get("stage")) not in setting("stages"):
		return text("too_young", {"name": name})
	if int(e.get("mood", 0)) < int(GameRanch.data()["work"]["min_mood"]):
		return text("unhappy", {"name": name})
	return ""


## The kept creature the heir has saddled, whether or not it can be ridden where they are, or {}.
static func saddled(d: GameDynasty) -> Dictionary:
	for e in d.roster:
		if bool(e.get("mounted", false)) and why_not(e) == "":
			return e
	return {}


## The kept creature the heir rides, or {}. A beast of the deep is ridden only while the heir is below (GameUnderMount); any other stays the
## heir's mount while it waits outside a door or above the underworld (`riding` says whether it is under them).
static func mounted(d: GameDynasty) -> Dictionary:
	var e := saddled(d)
	return {} if not e.is_empty() and GameUnderMount.only_below(str(e["species"])) and not GameUnderMount.heir_below(d) else e


## The mount under the heir on the ground they walk now: on the open world's ground floor, or one that comes below in the underworld; else {}.
static func riding(sb: GameSandbox) -> Dictionary:
	if GameUnderworld.here(sb):
		var e := mounted(sb.d)
		return e if not e.is_empty() and GameUnderMount.comes(str(e["species"])) else {}
	return mounted(sb.d) if sb.space == "world" and sb.storey() == 0 else {}


## The share of a mount's gifts this creature gives (an elder less).
static func share(e: Dictionary) -> float:
	return float(setting("elder_share")) if str(e.get("stage")) == "elder" else 1.0


## How trained a kept creature is, 0 to 1.
static func trained(e: Dictionary) -> float:
	return clampf(float(e.get("trained", 0.0)), 0.0, 1.0)


## A mount's number for its training: from the species' untrained `key` toward its `trained_<key>`.
static func _by_training(e: Dictionary, key: String) -> float:
	var m: Dictionary = data()["mounts"][str(e["species"])]
	return lerpf(float(m[key]), float(m.get("trained_" + key, m[key])), trained(e))


static func carry_bonus(d: GameDynasty) -> float:
	var e := mounted(d)
	if e.is_empty():
		return 0.0
	return _by_training(e, "carry") * share(e)


## The carry a creature would give when ridden (the Creatures tab's Ride button).
static func carry_of(e: Dictionary) -> int:
	return int(round(_by_training(e, "carry") * share(e)))


## Whether this species flies when ridden.
static func flies(species: String) -> bool:
	return is_mount(species) and bool(data()["mounts"][species].get("fly", false))


## Whether the heir is in the air: riding a flying mount on the open world's ground floor.
static func flying(sb: GameSandbox) -> bool:
	if sb.space != "world" or sb.storey() > 0:
		return false
	var e := mounted(sb.d)
	return not e.is_empty() and flies(str(e["species"]))


## Whether a flying mount can go over a tile: anything but a building, a town wall, a dungeon's or a gate's stones, a shut gate or
## a solid built piece (water, trees and rocks are flown over).
static func fly_ok(d: GameDynasty, x: int, z: int) -> bool:
	if not GameWorldGen.in_world(x, z):
		return false
	var b := GameBuild.kind_at(d, x, GameBuild.SURFACE, z)
	if b != "" and bool(GamePath.data()["built"].get(b, {}).get("solid", false)):
		return false
	if GameTown.blocks(x, z) or GameWalls.blocks(x, z) or GameDungeonArt.blocks(x, z) or GameGates.blocks(d, x, z):
		return false
	return not GameWalls.bars(d, x, z)


## One step ridden: the mount learns a little (`train_per_step`, times the heir's `train_mult`). Returns true when it changed.
static func train_step(d: GameDynasty) -> bool:
	var e := mounted(d)
	if e.is_empty() or trained(e) >= 1.0:
		return false
	e["trained"] = minf(1.0, trained(e) + float(setting("train_per_step")) * GameSubclass.perk(d.heir, "train_mult"))
	sync(d)
	return true


## Works the heir's carry bonus out again. Called wherever the roster or the heir changes.
static func sync(d: GameDynasty) -> void:
	if d.heir != null:
		d.heir.mount_carry = carry_bonus(d)


## "" when the heir can ride this creature now, else why not.
static func ride_why(d: GameDynasty, id: int) -> String:
	var e := GameRanch.find(d, id)
	if e.is_empty() or d.state != "life" or d.heir == null:
		return text("not_in_life")
	var why := why_not(e)
	if why == "":
		why = GameUnderMount.ride_why(d, e)
	if why != "":
		return why
	if saddles(d) < 1 + _lent_other(d, e):   # a saddle for the heir besides one for each companion riding another mount
		return text("no_saddle", {"h": d.heir.name})
	return ""


## Gets into the saddle. Returns the line told, or "" when it cannot be done (`ride_why` says why).
static func ride(d: GameDynasty, id: int) -> String:
	if ride_why(d, id) != "":
		return ""
	var e := GameRanch.find(d, id)
	for o in d.roster:
		o.erase("mounted")
	e["mounted"] = true
	e.erase("rider")   # taken back from a companion who rode it
	sync(d)
	var line := text("ridden", {"h": d.heir.name, "name": str(e["name"]), "species": str(GameCombat.creature_def(str(e["species"])).get("name", e["species"])).to_lower()})
	d._say(line)
	return line


## Climbs down. Returns the line told, or "" when no one was riding.
static func dismount(d: GameDynasty) -> String:
	var e := saddled(d)
	for o in d.roster:
		o.erase("mounted")
	sync(d)
	if e.is_empty():
		return ""
	var line := text("dismounted", {"h": d.heir.name, "name": str(e["name"])})
	d._say(line)
	return line


## The times the usual step takes with the heir mounted: 1 on foot, indoors, upstairs, in a dungeon or before the walk has warmed up.
static func pace(sb: GameSandbox) -> float:
	if sb.stride < int(setting("warmup_steps")):
		return 1.0
	var e := riding(sb)
	if e.is_empty():
		return 1.0
	return lerpf(1.0, _by_training(e, "pace"), share(e))


## The pace of the mount the heir rides once warmed up (1 on foot): what a long walk ordered from the map pays its days by (GameWalkTrip).
static func ride_pace(d: GameDynasty) -> float:
	var e := mounted(d)
	if e.is_empty():
		return 1.0
	return lerpf(1.0, _by_training(e, "pace"), share(e))


# ---------------------------------------------------------------- companions

## The saddles in the heir's pack: one for each rider, the heir and every companion riding.
static func saddles(d: GameDynasty) -> int:
	return d.heir.inventory.count(str(setting("tack"))) if d.heir != null else 0


## The kept creature companion `cid` rides (its entry's `rider`), or {}: a companion who has left the party rides nothing, and a
## mount the heir has taken back is the heir's. A beast of the deep counts only while the heir is below.
static func ridden_by(d: GameDynasty, cid: String) -> Dictionary:
	var e := _lent_to(d, cid)
	return {} if not e.is_empty() and GameUnderMount.only_below(str(e["species"])) and not GameUnderMount.heir_below(d) else e


## The mount companion `cid` was given, wherever it waits, or {}.
static func _lent_to(d: GameDynasty, cid: String) -> Dictionary:
	if cid == "" or not d.party.has_member(cid):
		return {}
	for e in d.roster:
		if str(e.get("rider", "")) == cid and not bool(e.get("mounted", false)) and why_not(e) == "":
			return e
	return {}


## How many companions ride a mount other than `but` (an entry, or {}).
static func _lent_other(d: GameDynasty, but: Dictionary) -> int:
	var n := 0
	for m in d.party.members:
		var e := _lent_to(d, str(m["id"]))
		if not e.is_empty() and e != but:
			n += 1
	return n


## The companion who rides this creature, or "".
static func rider_of(d: GameDynasty, e: Dictionary) -> String:
	var cid := str(e.get("rider", ""))
	var own := _lent_to(d, cid)
	return cid if not own.is_empty() and own == e else ""


## "" when companion `cid` can ride kept creature `id` now, else why not. A companion takes one mount; giving them another
## takes back the first, so they need no second saddle.
static func lend_why(d: GameDynasty, id: int, cid: String) -> String:
	var e := GameRanch.find(d, id)
	if e.is_empty() or d.state != "life" or d.heir == null:
		return text("not_in_life")
	if not d.party.has_member(cid):
		return text("no_companion")
	var why := why_not(e)
	if why != "":
		return why
	why = GameUnderMount.ride_why(d, e)
	if why != "":
		return why
	if bool(e.get("mounted", false)):
		return text("heir_rides", {"h": d.heir.name, "name": str(e.get("name", ""))})
	var now := _lent_to(d, cid)
	var need := (0 if saddled(d).is_empty() else 1) + _lent_other(d, now) + 1
	var other := rider_of(d, e)
	if other != "" and other != cid:
		need -= 1   # the one riding it now gives up their saddle
	if saddles(d) < need:
		return text("no_saddle_spare", {"h": d.heir.name})
	return ""


## Gives companion `cid` kept creature `id` to ride. Returns the line told, or "" when it cannot be done (`lend_why` says why).
static func lend(d: GameDynasty, id: int, cid: String) -> String:
	if lend_why(d, id, cid) != "":
		return ""
	var e := GameRanch.find(d, id)
	for o in d.roster:
		if str(o.get("rider", "")) == cid:
			o.erase("rider")
	e["rider"] = cid
	var line := text("lent", {"c": str(d.party.member(cid).get("name", cid)), "name": str(e["name"]), "species": _species_name(str(e["species"]))})
	d._say(line)
	return line


## Companion `cid` climbs down. Returns the line told, or "" when they rode nothing.
static func unlend(d: GameDynasty, cid: String) -> String:
	var e := _lent_to(d, cid)
	for o in d.roster:
		if str(o.get("rider", "")) == cid:
			o.erase("rider")
	if e.is_empty():
		return ""
	var line := text("unlent", {"c": str(d.party.member(cid).get("name", cid)), "name": str(e["name"])})
	d._say(line)
	return line


## What riding gives companion `cid` in the open world, or in the underworld on a mount that comes below: {speed (times their walking speed),
## load (more units they carry), fly}, or {} on foot. An elder gives `elder_share` of it, as to the heir.
static func steed_of(d: GameDynasty, cid: String) -> Dictionary:
	var e := ridden_by(d, cid)
	if e.is_empty() or (GameUnderMount.heir_below(d) and not GameUnderMount.comes(str(e["species"]))):
		return {}
	return {"speed": 1.0 / lerpf(1.0, _by_training(e, "pace"), share(e)), "load": int(round(float(carry_of(e)) * float(setting("companion_load_share")))),
		"fly": flies(str(e["species"]))}


## A companion rode `tiles`: their mount learns as it does under the heir (`train_per_step` a tile; a companion has no perk).
static func train_rider(d: GameDynasty, cid: String, tiles: float) -> void:
	var e := ridden_by(d, cid)
	if e.is_empty() or tiles <= 0.0 or trained(e) >= 1.0:
		return
	e["trained"] = minf(1.0, trained(e) + float(setting("train_per_step")) * tiles)


# ---------------------------------------------------------------- taming

## Whether a species can be tamed in the wild.
static func tameable(species: String) -> bool:
	return is_mount(species) and data()["mounts"][species].has("tame")


## The wild creature of `species` nearest the heir in the open world or the underworld, or {}.
static func _nearest(sb: GameSandbox, species: String) -> Dictionary:
	var best := {}
	var bd := INF
	for a in sb.denizens if GameUnderworld.here(sb) else sb.creatures:
		if str(a["id"]) != species:
			continue
		var dist := Vector2(float(a["x"]), float(a["z"])).distance_to(Vector2(sb.heir) + Vector2(0.5, 0.5))
		if dist < bd:
			bd = dist
			best = a
	return best


## The chance of taming this creature on a try (0 to 1).
static func tame_chance(d: GameDynasty, a: Dictionary) -> float:
	var t: Dictionary = data()["mounts"][str(a["id"])]["tame"]
	var lv := maxf(1.0, float(a.get("level", d.heir.level)))
	var lc: Array = setting("level_clamp")
	var ratio := clampf(float(d.heir.level) / lv, float(lc[0]), float(lc[1]))
	return clampf(float(t["chance"]) * ratio * GameSubclass.perk(d.heir, "tame_mult"), 0.0, 1.0)


## "" when the heir can try to tame the nearest wild `species` now, else why not.
static func tame_why(sb: GameSandbox, species: String) -> String:
	var d := sb.d
	var sp := _species_name(species)
	if not tameable(species):
		return text("cannot_tame", {"species": sp})
	if (sb.space != "world" and not GameUnderworld.here(sb)) or sb.storey() > 0 or d.battle != null or d.state != "life":
		return text("tame_not_here")
	var a := _nearest(sb, species)
	if a.is_empty() or Vector2(float(a["x"]), float(a["z"])).distance_to(Vector2(sb.heir) + Vector2(0.5, 0.5)) > float(setting("tame_reach")):
		return text("tame_far", {"species": sp})
	if int(a.get("tame_tries", 0)) >= int(setting("tame_tries")):
		return text("tame_wary", {"species": sp})
	if GameRoster.full(d):
		return text("tame_full")
	if GameCraft.have(d, str(setting("bait"))) < 1:
		return text("tame_no_bait", {"h": d.heir.name, "bait": GameMaterials.name_of(str(setting("bait"))).to_lower(), "species": sp})
	return ""


## Tries to tame the nearest wild `species`: one bait is eaten, then a roll on dice keyed on the seed, the creature and the try.
## On success the creature leaves the open world and joins the roster grown, untrained. {ok, tamed, text}.
static func tame(sb: GameSandbox, species: String) -> Dictionary:
	var why := tame_why(sb, species)
	if why != "":
		return {"ok": false, "tamed": false, "text": why}
	var d := sb.d
	var a := _nearest(sb, species)
	var bait := str(setting("bait"))
	GameCraft.add_material(d, bait, -1)
	var tries := int(a.get("tame_tries", 0))
	var r := RandomNumberGenerator.new()
	var below := GameUnderworld.here(sb)
	r.seed = GameUnderMount.tame_dice(sb, a, tries) if below else hash([d.seed_value, "tame", int(a.get("uid", 0)), tries])
	var sp := _species_name(species)
	var bait_name := GameMaterials.name_of(bait).to_lower()
	if r.randf() < tame_chance(d, a):
		var nr := RandomNumberGenerator.new()
		nr.seed = hash([d.seed_value, "tame_name", int(a.get("uid", 0)), d.roster.size()])
		var e := GameRoster.add(d, species, GameInheritance.random_name(nr))
		e["age"] = GameRanch.egg_years(e) + float(GameRanch.size_of(species)["young"])
		e["stage"] = GameRanch.stage_at(e, float(e["age"]))
		e["tamed"] = true
		if below:
			GameUnderMount.taken(sb, a)
		else:
			sb.creatures.erase(a)
		var line := text("tamed", {"h": d.heir.name, "species": sp, "bait": bait_name, "name": str(e["name"])})
		d._say(line)
		return {"ok": true, "tamed": true, "text": line}
	a["tame_tries"] = tries + 1
	var left := int(setting("tame_tries")) - tries - 1
	return {"ok": true, "tamed": false, "text": text("tame_failed" if left > 0 else "tame_failed_last", {"species": sp, "bait": bait_name, "left": left})}


static func _species_name(species: String) -> String:
	return str(GameCombat.creature_def(species).get("name", species)).to_lower()


# ---------------------------------------------------------------- bought

## What a grown, half-trained mount of this species costs before the shop's prices (0: not sold).
static func base_price(species: String) -> int:
	return int(data()["mounts"].get(species, {}).get("sold", 0)) if is_mount(species) else 0


static func price(d: GameDynasty, species: String) -> int:
	return maxi(1, int(round(float(base_price(species)) * GameItems.price_mult(d))))


## "" when the heir can buy a grown mount of this species for `cost`, else why not.
static func buy_why(d: GameDynasty, species: String, cost: int) -> String:
	if d.state != "life" or d.heir == null:
		return text("not_in_life")
	if base_price(species) <= 0 or cost < 1:   # a price below one would pay the heir to take a mount
		return text("cannot_tame", {"species": _species_name(species)})
	if GameRoster.full(d):
		return text("tame_full")
	if d.heir.gold < cost:
		return text("buy_not_enough", {"h": d.heir.name, "gold": GameText.num(cost), "species": _species_name(species)})
	return ""


## Buys a grown mount broken to the saddle. Returns the line told, or the reason it cannot be done.
static func buy(d: GameDynasty, species: String, cost: int) -> String:
	var why := buy_why(d, species, cost)
	if why != "":
		return why
	var r := RandomNumberGenerator.new()
	r.seed = hash([d.seed_value, "mount_name", species, d.gen, d.roster.size()])
	var e := GameRoster.add(d, species, GameInheritance.random_name(r))
	e["age"] = GameRanch.egg_years(e) + float(GameRanch.size_of(species)["young"])
	e["stage"] = GameRanch.stage_at(e, float(e["age"]))
	e["trained"] = float(setting("sold_trained"))
	d.heir.gold -= cost
	var line := text("bought", {"h": d.heir.name, "name": str(e["name"]), "species": _species_name(species), "gold": GameText.num(cost)})
	d._say(line)
	return line


static func validate() -> Array:
	var bad: Array = []
	var dat := data()
	for k in ["settings", "mounts", "text"]:
		if not dat.has(k):
			return ["mount.json: %s is missing" % k]
	var s: Dictionary = dat["settings"]
	for k in ["tack", "stages", "elder_share", "warmup_steps", "gap_seconds", "train_per_step", "tame_reach", "tame_tries", "bait", "level_clamp", "sold_trained", "land_radius", "companion_load_share"]:
		if not s.has(k):
			return ["mount.json: settings.%s is missing" % k]
	if GameItems.item_def(str(s["tack"])).is_empty():
		bad.append("mount.json: tack '%s' is not an item" % s["tack"])
	for st in s["stages"]:
		if st not in GameRanch.STAGES:
			bad.append("mount.json: stage '%s' is not a stage" % st)
	if float(s["elder_share"]) <= 0.0 or float(s["elder_share"]) > 1.0:
		bad.append("mount.json: elder_share must be above 0 and at most 1")
	if not GameMaterials.has(str(s["bait"])):
		bad.append("mount.json: the bait '%s' is not a material" % s["bait"])
	if float(s["train_per_step"]) <= 0.0 or int(s["tame_tries"]) < 1 or float(s["tame_reach"]) < 1.0:
		bad.append("mount.json: train_per_step must be above 0, tame_tries at least 1 and tame_reach at least 1")
	if float(s["sold_trained"]) < 0.0 or float(s["sold_trained"]) > 1.0:
		bad.append("mount.json: sold_trained is from 0 to 1")
	if int(s["warmup_steps"]) < 1 or float(s["gap_seconds"]) <= 0.0:
		bad.append("mount.json: warmup_steps must be at least 1 and gap_seconds above 0")
	for sp in dat["mounts"]:
		var m: Dictionary = dat["mounts"][sp]
		if GameCombat.creature_def(str(sp)).is_empty():
			bad.append("mount.json: '%s' is not a creature" % sp)
		if float(m.get("carry", 0.0)) <= 0.0:
			bad.append("mount.json: %s needs a positive carry" % sp)
		if float(m.get("pace", 0.0)) <= 0.0 or float(m.get("pace", 2.0)) >= 1.0:
			bad.append("mount.json: %s needs a pace above 0 and under 1 (a step takes less time)" % sp)
		if float(m.get("trained_carry", 0.0)) < float(m.get("carry", 0.0)):
			bad.append("mount.json: %s's trained_carry must be at least its carry" % sp)
		if float(m.get("trained_pace", 2.0)) > float(m.get("pace", 0.0)) or float(m.get("trained_pace", 0.0)) <= 0.0:
			bad.append("mount.json: %s's trained_pace must be above 0 and at most its pace" % sp)
		if GameBirth.born(str(sp)) == "none" or GameRanch.size_of(str(sp)).is_empty():
			bad.append("mount.json: %s must be a born creature the ranch can keep" % sp)
		if m.has("tame"):
			var ch := float((m["tame"] as Dictionary).get("chance", 0.0))
			if ch <= 0.0 or ch > 1.0:
				bad.append("mount.json: %s's tame chance must be above 0 and at most 1" % sp)
			if GameFarm.is_farm(str(sp)):
				bad.append("mount.json: %s is a farm animal, bought, not tamed" % sp)
		if not m.has("tame") and int(m.get("sold", 0)) <= 0 and GameFarm.price(str(sp)) <= 0:
			bad.append("mount.json: %s can be neither tamed nor bought" % sp)
		if typeof(m.get("fly", false)) != TYPE_BOOL:
			bad.append("mount.json: %s's fly is true or false" % sp)
	var lk: Dictionary = dat.get("look", {})
	for k in ["scale", "seat", "fly_lift"]:
		if float(lk.get(k, -1.0)) < 0.0:
			bad.append("mount.json: look.%s is missing or below 0" % k)
	for k in ["ridden", "dismounted", "no_saddle", "not_a_mount", "too_young", "unhappy", "not_in_life", "ride", "dismount", "riding", "tame", "cannot_tame", "tame_far", "tame_no_bait", "tame_wary", "tame_full", "tame_not_here", "tamed", "tame_failed", "tame_failed_last", "bought", "buy_not_enough", "sold_name", "trained", "flying", "no_land", "landed", "lent", "unlent", "lend", "unlend", "no_companion", "heir_rides", "no_saddle_spare", "lent_to"]:
		if not dat["text"].has(k):
			bad.append("mount.json: text.%s is missing" % k)
	return bad
