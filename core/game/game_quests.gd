## Side quests offered on town notice boards, driven by the dynasty's story flags.
## Unfinished quests are family obligations: they carry over to the next heir.
## Quest content lives in data/quests/quests.json; objectives are kill / visit / flag. The boards' made notices are GameNotices, and the
## errands (deliver / escort / gather / rescue) GameErrands. Every quest leaves the house's log through `close`, whether it is
## paid, failed, given up or lapsed.
class_name GameQuests
extends RefCounted

## How a quest leaves the log (`close`).
const PAID := "paid"
const FAILED := "failed"             # its time ran out, or whom or what it was about is lost
const GIVEN_UP := "given_up"
const LAPSED := "lapsed"             # its quarry died out before the next heir could take it up

var active: Array = []        # [{"id", "progress", "gen": generation taken up, "by": heir who took it}]
var done: Array = []          # quest ids the family has completed
var record: Dictionary = {}   # quest id -> {"times": int, "gen": generation of the last turn-in}; the made notices (GameNotices) by type
var taken: Array = []         # made notices of the boards' present turn already ended (saved only when there are any)


# ---------------------------------------------------------------- data

static func def(id: String) -> Dictionary:
	GameData.load_all()
	if GameNotices.is_made(id):
		return GameNotices.def(id)
	for q in GameData.quests:
		if q["id"] == id:
			return q
	return GameNotices.written_def(id)


static func kind(q: Dictionary) -> String:
	return str(q.get("objective", {}).get("type", ""))


## Creature ids a kill objective accepts (one id or a list in the data).
static func targets(q: Dictionary) -> Array:
	var t: Variant = q.get("objective", {}).get("target", [])
	return (t as Array) if t is Array else [str(t)]


static func goal(q: Dictionary) -> int:
	if kind(q) in ["kill", "gather"]:
		return maxi(1, int(q["objective"].get("count", 1)))
	return 1


## The town whose board pays for a quest: where it was taken up, or for a parcel or a traveller, where they were brought. (What a townsperson asked
## is paid in their own town, by them: GameNpcQuests.)
static func pay_town(q: Dictionary) -> String:
	return str(q["objective"]["target"]) if kind(q) in ["deliver", "escort"] and not q.has("npc") else str(q["giver"])


static func place_name(id: String) -> String:
	return GameFarLife.name_of(id) if id.begins_with("far:") else str(GameWorld.place(id).get("name", id))


static func _creature(id: String) -> Dictionary:
	for c in GameData.creatures:
		if c["id"] == id:
			return c
	return {}


## A creature can still be met in this generation: in its era of the Age, and a legend not yet slain.
static func roams(d: GameDynasty, creature_id: String) -> bool:
	var c := _creature(creature_id)
	var era := d.era_gen()
	if c.is_empty() or era < int(c["min_gen"]) or era > int(c["max_gen"]):
		return false
	return not (c.get("boss", false) and d.slain_bosses.has(creature_id))


## A kill quest is only worth posting while something it asks for still roams.
static func achievable(d: GameDynasty, q: Dictionary) -> bool:
	if kind(q) != "kill":
		return true
	return targets(q).any(func(t): return roams(d, t))


static func objective_text(q: Dictionary) -> String:
	var o: Dictionary = q.get("objective", {})
	if o.has("label"):
		return str(o["label"]).format({"count": goal(q)})
	match kind(q):
		"kill":
			var names: Array = targets(q).map(func(t): return str(_creature(t).get("name", t)))
			var where := GameMessages.text("life", "in_place", {"place": place_name(str(o["place"]))}) if o.has("place") else ""
			return GameMessages.text("life", "slay", {"names": GameMessages.text("life", "list_or").join(names), "goal": int(goal(q)), "where": where})
		"visit":
			return GameMessages.text("life", "reach_place", {"place": place_name(str(o.get("target", "")))})
		"flag":
			return GameMessages.text("life", "see_it_done", {"flag": str(o.get("flag", "")).capitalize()})
	return ""


static func reward_gold(d: GameDynasty, q: Dictionary) -> int:
	var base := float(q.get("reward", {}).get("gold", 0))
	return int(round(base * GameData.enemy_scale(d.gen) * float(GameData.bal("quest_gold_mult")) * GameFactions.quest_mult(d, q, "gold")))


static func reward_xp(d: GameDynasty, q: Dictionary) -> int:
	var base := float(q.get("reward", {}).get("xp", 0))
	return int(round(base * GameData.xp_level_scale(d.heir.level) * float(GameData.bal("quest_xp_mult")) * GameFactions.quest_mult(d, q, "xp")))


## "66 gold, 35 XP, Prayer Beads" at the current generation and heir level.
static func reward_text(d: GameDynasty, q: Dictionary) -> String:
	var parts: Array = []
	var g := reward_gold(d, q)
	var x := reward_xp(d, q)
	if g > 0:
		parts.append(GameMessages.text("life", "gold_amount", {"amount": GameText.num(g)}))
	if x > 0:
		parts.append(GameMessages.text("life", "quest_xp", {"amount": GameText.num(x)}))
	for it in q.get("reward", {}).get("items", []):
		parts.append(str(GameItems.item_def(it).get("name", it)))
	if q.get("reward", {}).has("echo"):
		parts.append("renown")
	return GameMessages.text("life", "list_comma").join(parts) if not parts.is_empty() else GameMessages.text("life", "thanks")


# ---------------------------------------------------------------- the house's log

func entry(id: String) -> Dictionary:
	for e in active:
		if e["id"] == id:
			return e
	return {}


func is_active(id: String) -> bool:
	return not entry(id).is_empty()


func is_complete(e: Dictionary) -> bool:
	return int(e["progress"]) >= goal(def(e["id"]))


func times_done(id: String) -> int:
	return int(record.get(id, {}).get("times", 0))


func total_done() -> int:
	var n := 0
	for id in record:
		n += int(record[id]["times"])
	return n


## Posted on its board this generation: era of the Age, story flags, cooldown, and quarry still
## about. A notice done once goes up again in a later Age, unless its deed is "lasting".
## Heir level is not checked here (the board shows those notices as out of reach).
func is_posted(d: GameDynasty, q: Dictionary) -> bool:
	var id: String = q["id"]
	if GameErrands.out_of_reach(d, q):
		return false
	if q.has("made"):
		return not is_active(id) and id not in taken and id in (GameNpcQuests.ids(d, str(q["giver"])) if q.has("npc") else GameNotices.ids(d, str(q["giver"])))
	var req: Dictionary = q.get("requires", {})
	var era := d.era_gen()
	if is_active(id) or era < int(req.get("min_gen", 1)):
		return false
	if req.has("max_gen") and era > int(req["max_gen"]):
		return false
	for f in req.get("flags", []):
		if not d.flags.has(f):
			return false
	for f in req.get("not_flags", []):
		if d.flags.has(f):
			return false
	if record.has(id):
		var last := int(record[id]["gen"])
		if not q.get("repeatable", false):
			if q.get("lasting", false) or GameAges.age_of(last) >= d.age_number():
				return false
		elif d.gen < last + int(q.get("cooldown", 1)):
			return false
	return achievable(d, q)


## Notices on `town`'s board right now: the written ones, then those made to order (GameNotices).
func postings(d: GameDynasty, town: String) -> Array:
	return written(d, town) + GameNotices.posted(d, town)


## The written ones alone (quests.json): what the autopilot reads, and what counts as news on the board.
func written(d: GameDynasty, town: String) -> Array:
	return (GameData.quests + GameNotices.written()).filter(func(q): return q["giver"] == town and is_posted(d, q))


## Why the heir cannot take up quest `id` here and now, or "" if they can. `from` is the townsperson the heir is speaking to, who alone gives what they ask.
func accept_block(d: GameDynasty, id: String, from: String = "") -> String:
	var q := def(id)
	if q.is_empty():
		return GameMessages.text("life", "no_such_notice")
	if is_active(id):
		return GameMessages.text("life", "already_taken")
	if q.has("npc"):
		if from != str(q["npc"]):
			return GameNpcQuests.line(d, q, "ask_them")
	elif d.world.board_town() != q["giver"] or not d.world.has_service("board"):
		return GameMessages.text("life", "notice_hangs", {"place": place_name(q["giver"])})
	if not is_posted(d, q):
		return GameMessages.text("life", "not_posted")
	var max_active := int(GameData.bal("quest_max_active"))
	if active.size() >= max_active:
		return GameMessages.text("life", "carries", {"max": int(max_active)})
	var lv := int(q.get("requires", {}).get("min_level", 1))
	if d.heir.level < lv:
		return GameMessages.text("life", "needs_level", {"level": int(lv)})
	return ""


func accept(d: GameDynasty, id: String, from: String = "") -> Array:
	var why := accept_block(d, id, from)
	if why != "":
		return [why]
	var q := def(id)
	var e := {"id": id, "progress": 0, "gen": d.gen, "by": d.heir.name}
	active.append(e)
	var msgs: Array = [GameNpcQuests.line(d, q, "accept") if q.has("npc") else GameMessages.text("life", "takes_notice", {"name": d.heir.name, "title": q["name"], "objective": objective_text(q)})]
	# A deed the house has already done counts at once.
	var o: Dictionary = q["objective"]
	if (kind(q) == "flag" and d.flags.has(o.get("flag", ""))) or (kind(q) == "visit" and d.world.location == o.get("target", "")):
		e["progress"] = 1
		msgs.append(GameMessages.text("life", "already_done"))
	msgs.append_array(GameErrands.begin(d, q, e))
	GameFarLife.chart(d, q)
	for m in msgs:
		d._say(m)
	return msgs


## The one way a quest leaves the house's log. `how` is PAID, FAILED, GIVEN_UP or LAPSED. A failed one goes up again only as one that had been done
## would, and a made notice not at all.
func close(d: GameDynasty, e: Dictionary, how: String) -> void:
	var id := str(e["id"])
	var q := def(id)
	active.erase(e)
	GameErrands.clear_up(d, q, e, how)
	if how == PAID:
		var key := GameNotices.log_key(id)
		record[key] = {"times": times_done(key) + 1, "gen": d.gen}
		if key not in done:
			done.append(key)
	elif how == FAILED and not GameNotices.is_made(id):
		record[id] = {"times": times_done(id), "gen": d.gen}
	if how != GIVEN_UP or GameErrands.is_errand(q):   # (a hunt given up may be taken up again; someone else has gone on the errand)
		GameNotices.note_taken(d, id)


func abandon(d: GameDynasty, id: String) -> Array:
	var e := entry(id)
	if e.is_empty():
		return [GameMessages.text("life", "no_such_obligation")]
	var q := def(id)
	close(d, e, GIVEN_UP)
	var msg := GameNpcQuests.line(d, q, "gives_up") if q.has("npc") else GameMessages.text("life", "gives_up", {"name": d.heir.name, "title": q.get("name", id), "place": place_name(q.get("giver", ""))})
	d._say(msg)
	var msgs: Array = [msg]
	if not is_complete(e):
		GameTownMemory.tell(d, msgs, str(q.get("giver", "")), "dropped", id, GameTownMemory.askers(str(q.get("giver", "")), id))   # (a house no town knows: nothing)
	return msgs


## `to` is the townsperson the heir is speaking to: they pay for what they asked, and the town's board only when they can no longer be found.
func turn_in(d: GameDynasty, id: String, to: String = "") -> Array:
	var e := entry(id)
	if e.is_empty():
		return [GameMessages.text("life", "no_such_obligation")]
	var q := def(id)
	GameErrands.settle(d)
	if not is_complete(e):
		return [GameMessages.text("life", "not_finished", {"title": q["name"]})]
	if q.has("npc") and GameNpcQuests.found_still(d, q):
		if to != str(q["npc"]):
			return [GameNpcQuests.line(d, q, "go_back")]
		if kind(q) == "visit" and GameBags.where(d.heir, str(q["objective"]["item"])) == null:   # (the thing found has been lost again)
			var lost: Array = []
			GameErrands._fail(d, q, e, "parcel_gone", lost)
			for m in lost:
				d._say(m)
			return lost
	elif d.world.board_town() != pay_town(q):
		return [GameMessages.text("life", "paid_at_board", {"title": q["name"], "place": place_name(pay_town(q))})]
	close(d, e, PAID)
	var r: Dictionary = q.get("reward", {})
	var gold := reward_gold(d, q)
	var xp := reward_xp(d, q)
	d.heir.gold += gold
	var msgs: Array = [GameMessages.text("life", "quest_complete", {"title": q["name"], "gold": GameText.num(gold), "xp": GameText.num(xp)})]
	if q.has("outcome"):
		msgs.append(str(q["outcome"]))
	if d.heir.gain_xp(xp) > 0:
		msgs.append(GameMessages.text("life", "level_up_named", {"name": d.heir.name, "level": GameText.num(d.heir.level)}))
	for it in r.get("items", []):
		msgs.append(_reward_item(d, str(it)))
	var echo: Dictionary = r.get("echo", {})
	if not echo.is_empty():
		var text := str(echo.get("text", "{heir} answered the board")).format({"heir": d.heir.name})
		d._add_echo("glory", "quest_" + id, text, float(echo.get("strength", 0.05)))
		msgs.append(GameMessages.text("life", "tale_spreads", {"text": text}))
	for m in msgs:
		d._say(m)
	GameTownMemory.tell(d, msgs, str(q["giver"]), "quest", id, GameTownMemory.askers(str(q["giver"]), id))   # (the town remembers it, once the open world has been walked)
	# Flags last, so any quest they complete reports after this one.
	for f in r.get("flags", []):
		d.set_flag(str(f))
	return msgs


## A reward the heir cannot carry (gear already owned, a full stack) is paid in gold, as events do:
## a notice taken again in a later Age must not fill the house's pack with copies.
static func _reward_item(d: GameDynasty, id: String) -> String:
	var h := d.heir
	var stack := GameItems.stack_max(id)
	var room: bool = GameItems.count(h, id) < stack if stack > 0 else not GameItems.owns(h, id)
	if room:
		return d.give_item(id)
	var g := maxi(1, int(round(float(GameItems.item_def(id).get("price", 0)) * GameData.enemy_scale(d.gen) * float(GameData.bal("event_duplicate_item_gold")))))
	h.gold += g
	return GameMessages.text("life", "already_has_item", {"name": h.name, "item": GameItems.item_name(id), "price": GameText.num(g)})


## The hooks below journal at once, or append to `out` when the caller journals its own lines
## first (a travel or battle line must come before the quest it finished).
func _complete_note(d: GameDynasty, q: Dictionary, out: Variant) -> void:
	var line := GameNpcQuests.line(d, q, "quest_done" if GameNpcQuests.found_still(d, q) else "quest_done_board") if q.has("npc") else GameMessages.text("life", "quest_done", {"title": q["name"], "place": place_name(pay_town(q))})
	if out is Array:
		out.append(line)
	else:
		d._say(line)


# ---------------------------------------------------------------- hooks from the dynasty

func on_kill(d: GameDynasty, creature_id: String, out: Variant = null) -> void:
	for e in active:
		var q := def(e["id"])
		if kind(q) != "kill" or creature_id not in targets(q) or is_complete(e):
			continue
		# An optional "place" means only kills made there count.
		if q["objective"].get("place", d.world.location) != d.world.location:
			continue
		e["progress"] = int(e["progress"]) + 1
		if is_complete(e):
			_complete_note(d, q, out)


func on_arrive(d: GameDynasty, place_id: String, out: Variant = null) -> void:
	for e in active:
		var q := def(e["id"])
		if kind(q) == "visit" and q["objective"].get("target", "") == place_id and not is_complete(e):
			e["progress"] = 1
			GameNpcQuests.found(d, q, out)   # (the thing somebody lost there; nothing for a notice)
			_complete_note(d, q, out)
	if not active.is_empty():
		GameErrands.on_arrive(d, place_id, out)


func on_flag(d: GameDynasty, flag: String, out: Variant = null) -> void:
	for e in active:
		var q := def(e["id"])
		if kind(q) == "flag" and q["objective"].get("flag", "") == flag and not is_complete(e):
			e["progress"] = 1
			_complete_note(d, q, out)


## A new heir takes up the house's open quests. Hunts whose quarry has died out lapse.
func on_succession(d: GameDynasty, msgs: Array) -> void:
	for e in active.duplicate():
		var q := def(e["id"])
		if not is_complete(e) and not achievable(d, q):
			close(d, e, LAPSED)
			msgs.append(GameNpcQuests.line(d, q, "rotted") if q.has("npc") else GameMessages.text("life", "rotted", {"title": q["name"], "place": place_name(q["giver"])}))
	GameErrands.on_succession(d, msgs)
	if active.is_empty():
		return
	var names: Array = active.map(func(e): return GameMessages.text("life", "notice_at", {"title": def(e["id"])["name"], "place": place_name(def(e["id"])["giver"])}))
	msgs.append(GameMessages.text("life", "inherits", {"name": d.heir.name, "names": GameMessages.text("life", "list_comma").join(names)}))


# ---------------------------------------------------------------- autopilot

## Town errands the autopilot runs between actions (no time passes): turn in what is done,
## then take up notices this heir will finish without changing its habits.
static func bot_tick(d: GameDynasty) -> void:
	if d.state != "life" or d.battle != null or not d.world.has_service("board"):
		return
	var qs := d.quests
	var town := d.world.location
	for e in qs.active.duplicate():
		if qs.is_complete(e) and def(e["id"])["giver"] == town:
			qs.turn_in(d, e["id"], GameNpcQuests.npc_of(str(e["id"])))   # (the autopilot takes nothing from a townsperson, but may find one's quest done)
	var trip := GameBot._legend_to_hunt(d)
	for q in qs.written(d, town):
		if not _bot_can_do(d, q, trip):
			continue
		if qs.active.size() >= int(GameData.bal("quest_max_active")):
			# The bot rarely goes back to another town's board; make room for this one.
			# Unfinished notices go first; a finished one only if the bot can never claim it.
			var stale: Array = qs.active.filter(func(e): return def(e["id"])["giver"] != town and not qs.is_complete(e))
			if stale.is_empty():
				stale = qs.active.filter(func(e): return not (def(e["id"])["giver"] in [town, GameData.world["start"]]))
			if stale.is_empty():
				return
			qs.abandon(d, stale[0]["id"])
		if qs.accept_block(d, q["id"]) == "":
			qs.accept(d, q["id"])


## The bot hunts where it stands, travels only to legends' lairs, and never chases flags.
## It never walks back to claim a reward, so errands that take it out of town must come
## from the town every new heir starts in.
static func _bot_can_do(d: GameDynasty, q: Dictionary, trip: Dictionary) -> bool:
	var o: Dictionary = q["objective"]
	var home: bool = q["giver"] == GameData.world["start"]
	match kind(q):
		"kill":
			if o.get("place", d.world.location) != d.world.location:
				return false
			var biomes: Array = d.world.here().get("biomes", [])
			for t in targets(q):
				if not roams(d, t):
					continue
				var c := _creature(t)
				if c.get("boss", false):
					var lair: String = c.get("lair", "")
					if home and d.heir.level >= int(c.get("min_level", 1)) and (lair == d.world.location or not d.world.route_to(lair, d.flags).is_empty()):
						return true
				elif trip.is_empty() and (c.get("biomes", []) as Array).any(func(b): return b in biomes):
					return true
		"visit":
			return home and not trip.is_empty() and o.get("target", "") in d.world.route_to(trip["lair"], d.flags)
		"flag":
			return d.flags.has(o.get("flag", ""))
	return false


# ---------------------------------------------------------------- save / load

func to_dict() -> Dictionary:
	var out := {"active": active, "done": done, "record": record}
	if not taken.is_empty():
		out["taken"] = taken
	return out


static func from_dict(v: Dictionary) -> GameQuests:
	var q := GameQuests.new()
	for e in GameLoad.dicts(v.get("active", [])):
		var id := str(e.get("id", ""))
		if def(id).is_empty():
			continue
		var clean := {"id": id, "progress": GameLoad.whole(e.get("progress", 0), 0, 0), "gen": GameLoad.whole(e.get("gen", 1), 1, 1), "by": str(e.get("by", ""))}
		GameErrands.load_entry(e, def(id), clean)
		q.active.append(clean)
	for id in GameLoad.arr(v.get("done", [])):
		if typeof(id) == TYPE_STRING:
			q.done.append(id)
	q.taken = GameNotices.load_taken(v.get("taken", []))
	var rec := GameLoad.dict(v.get("record", {}))
	for id in rec:
		var r := GameLoad.dict(rec[id])
		q.record[str(id)] = {"times": GameLoad.whole(r.get("times", 1), 1, 0), "gen": GameLoad.whole(r.get("gen", 0), 0, 0)}
	for id in q.done:
		if not q.record.has(id):
			q.record[id] = {"times": 1, "gen": 0}
	return q
