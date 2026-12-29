## Errands of the notice boards: quests that are carried out rather than fought (the objective types deliver, escort, gather and rescue).
##   deliver  a parcel goes into the pack and is handed over at the board of another town, which pays;
##   escort   a traveller goes with the heir to another town, whose board pays. The road is watched: once on the way the two are set on, and
##            a fight lost or fled from while the traveller is by shakes them; shaken `nerve` times, they are lost;
##   gather   so many of a material in the house's stores, handed over at the board that asked;
##   rescue   someone held near a place of the wilds or a dungeon: a fight won there frees them, and the giver's board pays.
## Each has a time limit (`due`, a year of the calendar), and fails when it runs out, or the traveller or the parcel is lost. As with every quest
## of the house, an heir's death passes it on: the next heir has `grace_years` more, keeps the parcel with the pack, and meets the traveller again
## in the town they set out from.
## Used by GameQuests alone, which ends every quest through GameQuests.close; the open world's side (the traveller walking behind the
## heir, the ambush on the road, the captive in the camp) is GameQuestRoad. The words are data/quests/notices.json `text`. Only the fights
## draw the dynasty's dice, and the autopilot never takes an errand: a seeded life is unchanged.
## Run: godot --headless --path . -s res://tests/test_game_errands.gd
class_name GameErrands
extends RefCounted

const KINDS := ["deliver", "escort", "gather", "rescue"]
const FULL_NERVE := 2                # fights lost or fled from before a traveller is lost


static func is_errand(q: Dictionary) -> bool:
	return GameQuests.kind(q) in KINDS or q.has("npc")   # (what a townsperson asks has a time limit, whatever its kind)


static func text(key: String, vals: Dictionary = {}) -> String:
	return GameNotices.text(key, vals)


## A line about a quest: in the words for one a townsperson asked, where those have their own.
static func _line(q: Dictionary, key: String, vals: Dictionary) -> String:
	return GameNpcQuests.text(key, vals) if q.has("npc") and GameNpcQuests.data()["text"].has(key) else text(key, vals)


## The words a line may use for a quest: {heir, title, who, place (where it is paid), giver, item, at (where it is to be done)}.
static func _vals(d: GameDynasty, q: Dictionary) -> Dictionary:
	var o: Dictionary = q["objective"]
	return {"heir": d.heir.name, "title": str(q["name"]), "who": who_name(q), "place": GameQuests.place_name(GameQuests.pay_town(q)), "giver": GameQuests.place_name(str(q["giver"])),
		"at": GameQuests.place_name(str(o.get("target", ""))) if o.get("target") is String else "", "item": GameItems.item_name(str(o["item"])).to_lower() if o.has("item") else "",
		"material": GameMaterials.name_of(str(o["material"])).to_lower() if o.has("material") else "", "count": GameQuests.goal(q), "asker": GameNpcQuests.asker(d, q) if q.has("npc") else "", "town": GameQuests.place_name(str(q["giver"]))}


static func who_name(q: Dictionary) -> String:
	return str((q.get("who", {}) as Dictionary).get("name", ""))


## Whether a board the heir reads as a town of the far world, or as a settlement of the house's, leaves this one out: its roads run between the four towns
## of the text game, so there only hunts and materials are asked for.
static func out_of_reach(d: GameDynasty, q: Dictionary) -> bool:
	return d.world.standing_in() and not GameFarTravel.is_far_town(str(q["giver"])) and GameQuests.kind(q) in ["deliver", "escort", "rescue"]


# ---------------------------------------------------------------- taken up

## Taking an errand up: its time starts, the parcel is handed over, the traveller joins. Returns the lines to tell.
static func begin(d: GameDynasty, q: Dictionary, e: Dictionary) -> Array:
	if not is_errand(q):
		return []
	var o: Dictionary = q["objective"]
	e["due"] = d.world.year + float(o["years"])
	match GameQuests.kind(q):
		"deliver":
			return [d.give_item(str(o["item"]))]
		"escort":
			e["nerve"] = FULL_NERVE
			e["met"] = 0
			return [text("joins", _vals(d, q))]
		"gather":
			e["progress"] = mini(GameQuests.goal(q), GameCraft.have(d, str(o["material"])))
			if int(e["progress"]) >= GameQuests.goal(q):
				e["told"] = true
				return [_line(q, "have_already", _vals(d, q))]
	return []


## The whole years an unfinished errand has left (0 in its last), -1 for a quest with no limit.
static func years_left(d: GameDynasty, e: Dictionary) -> int:
	return maxi(0, int(floor(float(e["due"]) - d.world.year))) if e.has("due") else -1


static func _open(d: GameDynasty, kind: String = "") -> Array:
	return d.quests.active.filter(func(e):
		var q := GameQuests.def(str(e["id"]))
		return is_errand(q) and (kind == "" or GameQuests.kind(q) == kind) and not d.quests.is_complete(e))


## The travellers going with the heir now: the entries of the escorts under way whose traveller is not waiting in the town they set out from.
static func escorts(d: GameDynasty) -> Array:
	return [] if d.quests.active.is_empty() else _open(d, "escort").filter(func(e): return not e.has("waits"))


static func _finish(d: GameDynasty, q: Dictionary, e: Dictionary, line: String, out: Variant) -> void:
	e["progress"] = GameQuests.goal(q)
	_tell(d, text(line, _vals(d, q)), out)
	d.quests._complete_note(d, q, out)


static func _fail(d: GameDynasty, q: Dictionary, e: Dictionary, line: String, out: Variant) -> void:
	var said := _line(q, line, _vals(d, q))
	d.quests.close(d, e, GameQuests.FAILED)
	_tell(d, said, out)
	var town := str(q["giver"])   # (the town holds it against the heir as one given up; a house no town knows: nothing)
	var held := GameTownMemory.note(d, town, "dropped", str(q["id"]), GameTownMemory.askers(town, str(q["id"])), true)
	if held != "":
		_tell(d, held, out)


## Said at once, or added to `out` when the caller journals its own lines first.
static func _tell(d: GameDynasty, line: String, out: Variant) -> void:
	if out is Array:
		out.append(line)
	else:
		d._say(line)


# ---------------------------------------------------------------- on the way

## The heir has come to a place (after GameQuests' own visits): a parcel is handed over, a traveller is home, one who waited joins again.
static func on_arrive(d: GameDynasty, place: String, out: Variant = null) -> void:
	for e in _open(d):
		var q := GameQuests.def(str(e["id"]))
		var o: Dictionary = q["objective"]
		match GameQuests.kind(q):
			"deliver":
				if str(o["target"]) != place:
					continue
				if GameBags.where(d.heir, str(o["item"])) == null:
					_fail(d, q, e, "parcel_gone", out)
					continue
				GameBags._remove(d.heir, str(o["item"]))
				_finish(d, q, e, "handed_over", out)
			"escort":
				if e.has("waits"):
					if place == str(q["giver"]):
						e.erase("waits")
						_tell(d, text("joins_again", _vals(d, q)), out)
				elif place == str(o["target"]) and not e.has("road"):
					_finish(d, q, e, "brought", out)
			"rescue":
				if place == str(o["target"]) and not e.has("told"):
					e["told"] = true
					_tell(d, text("held_here", _vals(d, q)), out)


## Setting out on a road of the text game: a traveller who goes along may be set on (`road`), and is not safe at the other end before that fight
## is over. Asked before on_arrive.
static func on_road(d: GameDynasty) -> void:
	for e in escorts(d):
		if ambush_due(e):
			e["road"] = true


## Whether an ambush is still to come for a traveller: one, and a second after a fight that went badly. Some roads are quiet (by the notice's id).
static func ambush_due(e: Dictionary) -> bool:
	var met := int(e.get("met", 0))
	if met == 0:
		return keyed(str(e["id"]), "quiet") >= float(GameNotices.setting("quiet_share"))
	return met < FULL_NERVE and int(e.get("nerve", FULL_NERVE)) < FULL_NERVE


## A number from 0 to 1 that a notice always has under a name.
static func keyed(id: String, what: String) -> float:
	return float(absi(hash([id, what])) % 10007) / 10007.0


## The fight on the road of the text game, once the years of the journey have passed: true when one has begun.
static func road_fight(d: GameDynasty, msgs: Array) -> bool:
	for e in escorts(d):
		if not e.has("road") or d.state != "life" or d.battle != null or d.has_pending_event() or GameCreative.peaceful(d):
			continue
		var line := ambush(d, e)
		if line != "":
			msgs.append(line)
			return true
	var said: Array = []
	settle(d, said)
	for m in said:
		d._say(m)
		msgs.append(m)
	return false


## Starts the fight for a traveller: the line to tell, "" when none began.
static func ambush(d: GameDynasty, e: Dictionary) -> String:
	var q := GameQuests.def(str(e["id"]))
	if not fight(d, q, str(q["giver"]), int(e.get("met", 0))):
		return ""
	e["met"] = int(e.get("met", 0)) + 1
	e["road"] = true
	var line := text("ambush", _vals(d, q).merged({"foes": foe_names(d)}))
	d._say(line)
	return line


## A fight for an errand, with creatures of the era that hunt round a place, by the hunt's own rules.
static func fight(d: GameDynasty, q: Dictionary, place: String, n: int) -> bool:
	var r := RandomNumberGenerator.new()
	r.seed = hash([d.seed_value, "errand_fight", str(q["id"]), n])
	var pool: Array = GameSpawn.hunt_pool(d.era_gen(), GameFarLife.biomes(place) if place.begins_with("far:") else GameWorld.place(place).get("biomes", [])).map(func(c): return str(c["id"])).filter(func(id): return bool(GameBehaviour.params(id)["hostile"]))
	if pool.is_empty():
		return false
	var kind: String = pool[r.randi() % pool.size()]
	var ids: Array = []
	for i in (1 if d.heir.level < int(GameNotices.setting("pair_level")) else 2):
		ids.append(kind)
	return d.start_encounter(ids, place, float(GameNotices.setting("foe_level"))) != null


static func foe_names(d: GameDynasty) -> String:
	return GameMessages.text("life", "list_comma").join(d.battle.enemies.map(func(f): return str(f["name"])))


## A fight is over and the heir lives (GameDynasty.finish_battle): `kind` is the fight's (only hunts and meetings count, not trials or a legend),
## `on_map` whether it was one of the open world's map, where GameQuestRoad says who is freed.
static func after_battle(d: GameDynasty, result: String, kind: String, on_map: bool, out: Array) -> void:
	if d.quests.active.is_empty() or d.state != "life" or not kind.begins_with("hunt"):
		return
	for e in escorts(d):
		var q := GameQuests.def(str(e["id"]))
		if result != "victory":
			e["nerve"] = int(e.get("nerve", FULL_NERVE)) - 1
			if int(e["nerve"]) <= 0:
				_fail(d, q, e, "fell", out)
				continue
			_tell(d, text("shaken", _vals(d, q)), out)
		elif e.has("road"):
			_tell(d, text("unhurt", _vals(d, q)), out)
	if result == "victory" and not on_map:
		for e in _open(d, "rescue"):
			var q := GameQuests.def(str(e["id"]))
			if str(q["objective"]["target"]) == str(d.world.location):
				set_free(d, e, out)
	settle(d, out)


## Whoever was held is free: the errand is done, and the board that asked pays.
static func set_free(d: GameDynasty, e: Dictionary, out: Variant = null) -> void:
	_finish(d, GameQuests.def(str(e["id"])), e, "freed", out)


## Puts right what a fight or a load may have left open: a road whose fight is over is behind the heir (and the traveller home, when it led there), and
## what the stores hold is counted. Asked after a fight, on arriving and when a board is read.
static func settle(d: GameDynasty, out: Variant = null) -> void:
	if d.quests.active.is_empty():
		return
	if d.battle == null:
		for e in escorts(d):
			if e.has("road"):
				e.erase("road")
				if str(GameQuests.def(str(e["id"]))["objective"]["target"]) == str(d.world.location) and not d.world.standing_in():
					_finish(d, GameQuests.def(str(e["id"])), e, "brought", out)
	count_stores(d, out)


## What the stores hold toward each material asked for: it goes down again when they are used for something else.
static func count_stores(d: GameDynasty, out: Variant = null) -> void:
	for e in d.quests.active:
		var q := GameQuests.def(str(e["id"]))
		if GameQuests.kind(q) != "gather":
			continue
		e["progress"] = mini(GameQuests.goal(q), GameCraft.have(d, str(q["objective"]["material"])))
		if d.quests.is_complete(e) and not e.has("told"):
			e["told"] = true
			d.quests._complete_note(d, q, out)


## Years have passed: an errand whose time has run out has failed.
static func on_years(d: GameDynasty, msgs: Array) -> void:
	if d.quests.active.is_empty():
		return
	for e in _open(d):
		if e.has("due") and not e.has("road") and d.world.year > float(e["due"]):
			var said: Array = []
			_fail(d, GameQuests.def(str(e["id"])), e, "late", said)
			for m in said:
				d._say(m)
				msgs.append(m)


## A new heir: more time, and the travellers go back to the town they set out from, where the heir finds them (at once, when it is the house's own).
static func on_succession(d: GameDynasty, msgs: Array) -> void:
	for e in _open(d):
		if e.has("due"):
			e["due"] = maxf(float(e["due"]), d.world.year) + float(GameNotices.setting("grace_years"))
		var q := GameQuests.def(str(e["id"]))
		if GameQuests.kind(q) == "escort":
			e.erase("road")
			if str(q["giver"]) != str(d.world.location):
				e["waits"] = true
				msgs.append(text("waits", _vals(d, q)))


## An errand has left the house's log (GameQuests.close): an undelivered parcel goes back, the materials asked for are handed over.
static func clear_up(d: GameDynasty, q: Dictionary, e: Dictionary, how: String) -> void:
	match GameQuests.kind(q):
		"deliver":
			if not d.quests.is_complete(e):
				GameBags._remove(d.heir, str(q["objective"]["item"]))
		"gather":
			if how == GameQuests.PAID:
				GameCraft.add_material(d, str(q["objective"]["material"]), -GameQuests.goal(q))
		"visit":
			if q.has("npc") and d.quests.is_complete(e):   # (the thing found goes back to whoever lost it, or is let go)
				GameBags._remove(d.heir, str(q["objective"]["item"]))


# ---------------------------------------------------------------- saving

## The fields of an errand's entry as they load, added to the clean entry `into`; nothing for any other quest.
static func load_entry(raw: Dictionary, q: Dictionary, into: Dictionary) -> void:
	if not is_errand(q):
		return
	if GameLoad.is_num(raw.get("due")):   # (without one it has no limit)
		into["due"] = float(raw["due"])
	if GameQuests.kind(q) == "escort":
		into["nerve"] = clampi(GameLoad.whole(raw.get("nerve", FULL_NERVE), FULL_NERVE, 1), 1, FULL_NERVE)
		into["met"] = clampi(GameLoad.whole(raw.get("met", 0), 0, 0), 0, FULL_NERVE)
	for k in ["waits", "road", "told"]:
		if typeof(raw.get(k)) == TYPE_BOOL and raw[k]:
			into[k] = true


# ---------------------------------------------------------------- telling

## The errand in a few words for the panels: "carry the chest of medicines to Ironford" or what is left of it.
static func state_line(q: Dictionary, e: Dictionary) -> String:
	var o: Dictionary = q["objective"]
	var v := {"who": who_name(q), "at": GameQuests.place_name(str(o.get("target", ""))), "giver": GameQuests.place_name(str(q["giver"])), "have": int(e["progress"]), "count": GameQuests.goal(q),
		"material": GameMaterials.name_of(str(o["material"])).to_lower() if o.has("material") else ""}
	return _line(q, "state_" + ("waits" if e.has("waits") else GameQuests.kind(q)), v)


## "3 years left", "less than a year left"; "" for a quest with no limit or one that is done.
static func time_line(d: GameDynasty, e: Dictionary) -> String:
	var n := years_left(d, e)
	if n < 0 or d.quests.is_complete(e):
		return ""
	return text("left_none") if n == 0 else (text("left_one") if n == 1 else text("left_many", {"n": n}))
