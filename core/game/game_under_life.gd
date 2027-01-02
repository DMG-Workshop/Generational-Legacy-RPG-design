## The creatures of the underworld (data/world/underworld.json `lands`: `posts`, `foes`, `danger`, `floor`; `boss`). Every cavern has posts
## where one creature lives (GameUnderLand's spots of the kind "post", and a few halfway along a passage); a post near the heir has its
## creature as an agent of GameSandbox.denizens, kept on the ground by GameBehaviour as everywhere, and one far off is let go. What is at a
## post is a hash of the seed, the post and the `foe_years` it is in; a killed one stays away until those are past (GameUnderworld.mark).
## Levels: the heir's level times a ratio and the land's danger, and never under the land's `floor`: the top band is fair for a heir in the
## middle of their life and stays a danger to a young one, the Deep is a real fight for anybody.
## At the bottom of the Deep lies the boss, and under it others (`bosses`), champions (GameDynasty.start_champion) that come back after `boss_years`. Fights are the open world's.
class_name GameUnderLife
extends RefCounted


static func _setting(key: String) -> float:
	return float(GameUnderLand.setting(key))


## The creature at a post now.
static func creature_at(d: GameDynasty, band: String, s: Dictionary) -> String:
	var lay := GameUnderLand.layout(d.seed_value, band)
	var ld := GameUnderLand.land(str(lay["caverns"][int(s["cavern"])]["land"]))
	return GameUnderLand._pick(ld["foes"], GameUnderLand.u([d.seed_value, "under_foe", band, s["key"], floori(d.world.year / _setting("foe_years"))]))


## The level of a creature of a land for a heir of `heir_level`; `roll` is 0 to 1.
static func level_of(land: Dictionary, heir_level: int, roll: float) -> int:
	var ratio: Array = GameUnderLand.setting("ratio")
	return maxi(int(land["floor"]), roundi(float(heir_level) * float(land["danger"]) * lerpf(float(ratio[0]), float(ratio[1]), roll)))


static func boss_level(d: GameDynasty, creature: String = "blind_wyrm") -> int:
	return level_of(GameUnderLand.boss(creature), d.heir.level, 1.0)


## How strong a band's creatures are for the heir now, in words of the open world's level bands.
static func ask_line(d: GameDynasty, band: String) -> String:
	var lo := 9999
	var hi := 0
	for c in GameUnderLand.layout(d.seed_value, band)["caverns"]:
		var ld := GameUnderLand.land(str(c["land"]))
		if (ld["foes"] as Array).is_empty():
			continue
		lo = mini(lo, level_of(ld, d.heir.level, 0.0))
		hi = maxi(hi, level_of(ld, d.heir.level, 1.0))
	return "level %s to %s" % [GameText.num(lo), GameText.num(hi)]


## Brings the creatures of the posts near the heir and lets the far ones go. `first`: the heir has just come to this ground.
static func refresh(sb: GameSandbox, first: bool = false) -> void:
	var d := sb.d
	var band := GameUnderworld.band(sb)
	var me := sb.heir_point()
	var there := {}
	var kept: Array = []
	for a in sb.denizens:
		if Vector2(float(a["x"]), float(a["z"])).distance_to(me) <= _setting("spawn_out"):
			kept.append(a)
			there[str(a["key"])] = true
	sb.denizens = kept
	GameUnderMount.refresh(sb, there, first)   # (the beasts that graze there, and harm nobody)
	var lay := GameUnderLand.layout(d.seed_value, band)
	for s in lay["spots"]:
		var boss: bool = str(s["kind"]) == "boss"
		if (str(s["kind"]) != "post" and not boss) or there.has(str(s["key"])):
			continue
		var at := Vector2(s["at"]) + Vector2(0.5, 0.5)
		var dist := at.distance_to(me)
		if dist > _setting("spawn_in") or (dist < 9.0 and not first and not boss) or GameUnderworld.marked(d, "k", band, str(s["key"])):
			continue
		if not GameInterior.passable(sb.interior, s["at"].x, s["at"].y):
			continue
		var id := str(s["id"]) if boss else creature_at(d, band, s)
		var a := GameBehaviour.new_agent(sb.next_uid, id, at.x, at.y)
		sb.next_uid += 1
		a["key"] = str(s["key"])
		a["room"] = "floor"
		a["boss"] = boss
		a["level"] = boss_level(d, id) if boss else level_of(GameUnderLand.land(str(lay["caverns"][int(s["cavern"])]["land"])), d.heir.level, GameUnderLand.u([d.seed_value, "under_level", band, s["key"]]))
		sb.denizens.append(a)


## A tick below: the creatures near act, the party follows, and a hunter that reaches the heir starts a fight.
static func tick(sb: GameSandbox) -> void:
	var d := sb.d
	if d.battle != null or d.state != "life":
		return
	if not sb.denizens.is_empty():
		var cells := sb.interior
		var walk := func(x: float, z: float) -> bool: return GameInterior.passable(cells, floori(x), floori(z))
		var calm := GameCreative.peaceful(d)   # (nothing there hunts the heir, but it is there to be met)
		var view := {"targets": [] if calm else [{"x": sb.heir_point().x, "z": sb.heir_point().y}], "night": false, "walkable": walk}
		var moved := GameBehaviour.step_all(sb.denizens, view, d.seed_value, sb.tick)
		for i in moved.size():
			if not walk.call(float(moved[i]["x"]), float(moved[i]["z"])):
				moved[i]["x"] = sb.denizens[i]["x"]   # (a flier does not go through a wall)
				moved[i]["z"] = sb.denizens[i]["z"]
			if bool(moved[i]["boss"]) and str(moved[i]["mode"]) == "chase" and str(sb.denizens[i]["mode"]) != "chase":
				sb.log.append({"kind": "fight", "text": _word(d, str(moved[i]["id"]), "wakes")})
		sb.denizens = moved
	GameUnderHeat.tick(sb)
	sb._dungeon_companions()
	contact(sb)


## A great beast's own words ("wakes", "dead", "say"), or those of the Blind Wyrm.
static func _word(d: GameDynasty, creature: String, key: String) -> String:
	var b := GameUnderLand.boss(creature)
	return GameText.fill(str(b.get(key, GameUnderLand.data()["text"]["boss_" + key])), {"h": d.heir.name, "name": str(b["name"])})


## A creature hunting the heir that has reached them fights them, with the others hunting close by; the boss fights alone.
static func contact(sb: GameSandbox) -> bool:
	var d := sb.d
	if GameCreative.peaceful(d) or GameFieldSpells.active(d, "repel"):
		return false
	var me := sb.heir_point()
	var first := {}
	for a in sb.denizens:
		if str(a["mode"]) == "chase" and Vector2(float(a["x"]), float(a["z"])).distance_to(me) <= _setting("contact_range"):
			first = a
			break
	return not first.is_empty() and begin(sb, first)


## Begins the fight with one of the creatures below, whatever it was doing.
static func begin(sb: GameSandbox, first: Dictionary) -> bool:
	var d := sb.d
	var band := GameUnderworld.band(sb)
	var me := sb.heir_point()
	var gone: Array = [first]
	var fight: GameBattle = null
	if bool(first["boss"]):
		var b: Dictionary = GameUnderLand.boss(str(first["id"]))
		fight = d.start_champion(str(b["creature"]), int(first["level"]), {"rank": "lesser", "legend": "", "name": str(b["name"]), "key": "under:%s" % b["creature"], "roll": absi(hash([d.seed_value, "under_boss"] if b == GameUnderLand.data()["boss"] else [d.seed_value, "under_boss", str(b["creature"])]))})
	else:
		for a in sb.denizens:
			if gone.size() < int(_setting("contact_max")) and a != first and not bool(a["boss"]) and str(a["mode"]) == "chase" and Vector2(float(a["x"]), float(a["z"])).distance_to(me) <= _setting("contact_join"):
				gone.append(a)
		fight = d.start_encounter(gone.map(func(a): return str(a["id"])), "", 1.0, gone.map(func(a): return int(a["level"])), gone.map(func(a): return ["under", band, str(a["key"])]))
	if fight == null:
		return false
	d.mark_map_fight()   # a fight on the map: its own years (GameDynasty.map_fight)
	d.sandbox_escape = {"x": sb.outside.x, "z": sb.outside.y, "space": sb.space}
	for a in gone:
		sb.denizens.erase(a)
	sb.fight_foes = gone
	var names: Array = fight.enemies.map(func(e): return str(e["name"]))
	sb.log.append({"kind": "fight", "text": sb._text("contact", {"foes": GameMessages.text("life", "list_comma").join(names), "heir": d.heir.name})})
	return true


## After a fight below: the killed stay away for years and count for an errand; after a flight or a defeat the creatures are back at their
## posts and the heir in the middle of the nearest cavern clear of them.
static func after_fight(sb: GameSandbox, foes: Array) -> void:
	var d := sb.d
	var band := GameUnderworld.band(sb)
	if d.last_result == "victory":
		for a in foes:
			GameUnderworld.mark(d, "k", band, str(a["key"]))
			if bool(a["boss"]):
				sb.log.append({"kind": "quest", "text": _word(d, str(a["id"]), "dead")})
				if GameUnderworld.find(d, str(GameUnderLand.boss(str(a["id"])).get("found", "boss"))):
					d._say(_word(d, str(a["id"]), "say"))
			for l in GameUnderFolk.on_kill(d, str(a["id"])):
				sb.log.append({"kind": "quest", "text": str(l)})
		return
	for a in foes:
		a["x"] = float(a["home_x"])
		a["z"] = float(a["home_z"])
		a["mode"] = "idle"
		a["target"] = {}
		sb.denizens.append(a)
	if d.state != "life":
		return
	GameUnderworld.set_down(sb, band, clear_spot(sb))
	sb.log.append({"kind": "fight", "text": GameUnderworld.text("escaped", {"h": d.heir.name})})


## The middle of the nearest cavern, or the nearest way, at least ten tiles from every post that has a creature.
static func clear_spot(sb: GameSandbox) -> Vector2i:
	var d := sb.d
	var band := GameUnderworld.band(sb)
	var lay := GameUnderLand.layout(d.seed_value, band)
	var spots: Array = (lay["caverns"] as Array).map(func(c): return Vector2i(c["c"]))
	var posts: Array = []
	for s in lay["spots"]:
		if str(s["kind"]) == "way":
			spots.append(s["at"])
		elif str(s["kind"]) in ["post", "boss"] and not GameUnderworld.marked(d, "k", band, str(s["key"])):
			posts.append(s["at"])
	var best := sb.heir
	var best_d := INF
	for t in spots:
		var dist := Vector2(t - sb.heir).length()
		if dist < best_d and posts.all(func(p): return Vector2(p - t).length() >= 10.0):
			best_d = dist
			best = t
	return best


## How much stronger than a guard's usual foe a creature of the underworld is, for a companion who meets it alone (GameCompanions.duel).
static func duel_mult(d: GameDynasty, who: String, foe: Dictionary) -> float:
	return maxf(0.1, float(foe["level"]) / maxf(1.0, float(d.party.member(who).get("level", 1)) * float(GameCompanions.setting("guard_foe_level_mult"))))


static func validate() -> Array:
	var bad: Array = []
	var dat := GameUnderLand.data()
	for id in dat["lands"]:
		for f in dat["lands"][id]["foes"]:
			var c := GameCombat.creature_def(str(f["id"]))
			if c.is_empty() or bool(c.get("boss", false)) or bool(c.get("farm", false)):
				bad.append("underworld.json: %s of the land %s is no wild creature" % [f["id"], id])
	for id in GameUnderLand.bosses():
		var b := GameUnderLand.boss(str(id))
		if GameCombat.creature_def(str(id)).is_empty() or str(b.get("creature", "")) != str(id):
			bad.append("underworld.json: the boss %s is no creature" % id)
		for k in ["name", "danger", "floor"] + ([] if b == dat["boss"] else ["found", "wakes", "dead", "say"]):
			if not b.has(k):
				bad.append("under_below.json: the boss %s has no %s" % [id, k])
		if not dat["caverns"].values().any(func(c): return c.get("spots", []).any(func(s): return str(s["kind"]) == "boss" and str(s["id"]) == str(id))):
			bad.append("underworld.json: the boss %s lies nowhere" % id)
	return bad
