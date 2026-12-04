## Creative mode: a sandbox way to play, chosen when founding a house. Five switches kept on the dynasty as `creative`
## ({free_building: true, no_time: true, safe_house: true, peaceful: true, god_tools: true}, a key only for a switch that is
## on, the whole thing saved only when one is), set once at the founding exactly like GameHardMode's options. Each switch
## changes nothing for a house that did not turn it on, so ordinary play, the autopilot, the golden digests, replays and
## balance are untouched:
##   free_building  GameBuild.cost_of, GameRepair.cost and GameHouse.cost answer zero.
##   no_time        GameDynasty._pass_years skips the heir's ageing, the party's year (wages, ageing), sickness and the
##                  death roll; can_found_family does not wait for an age the heir never reaches. The line passes on when
##                  the player passes the torch (pass_torch).
##   safe_house     GameRaids.on_years and GameMartial.on_years (sieges) do nothing.
##   peaceful       GameSandbox._contact, _realm_contact and _landmark_approach start no fight.
##   god_tools      the tools below (the God Tools panel, ui/play/creative_panel.gd).
## A creative house cannot also be a hard-mode or challenge house, and keeps no challenge best score. The tools draw no dice
## of the dynasty's except spawning into a fight, which is a fight like any other. Rules and text are in data/game/creative.json.
class_name GameCreative
extends RefCounted

const FREE_BUILDING := "free_building"
const NO_TIME := "no_time"
const SAFE_HOUSE := "safe_house"
const PEACEFUL := "peaceful"
const GOD_TOOLS := "god_tools"
const SWITCHES := [FREE_BUILDING, NO_TIME, SAFE_HOUSE, PEACEFUL, GOD_TOOLS]

static var _cache: Dictionary = {}


static func data() -> Dictionary:
	if _cache.is_empty():
		_cache = GameData.load_json("res://data/game/creative.json")
	return _cache


static func setting(key: String) -> Variant:
	return data()["settings"][key]


static func text(key: String, vals: Dictionary = {}) -> String:
	return str(data()["text"][key]).format(vals)


static func switch_name(key: String) -> String:
	return str(data()["switches"][key]["name"])


static func switch_about(key: String) -> String:
	return str(data()["switches"][key]["about"])


# ---------------------------------------------------------------- what a dynasty was founded with

static func _on(d: GameDynasty, key: String) -> bool:
	return d != null and typeof(d.creative.get(key)) == TYPE_BOOL and bool(d.creative[key])


static func any(d: GameDynasty) -> bool:
	return d != null and not d.creative.is_empty()


static func free_building(d: GameDynasty) -> bool:
	return _on(d, FREE_BUILDING)


static func ageless(d: GameDynasty) -> bool:
	return _on(d, NO_TIME)


static func safe(d: GameDynasty) -> bool:
	return _on(d, SAFE_HOUSE)


static func peaceful(d: GameDynasty) -> bool:
	return _on(d, PEACEFUL)


static func god(d: GameDynasty) -> bool:
	return _on(d, GOD_TOOLS)


# ---------------------------------------------------------------- the founding

## Every switch on: the "Creative" preset.
static func preset() -> Dictionary:
	var out := {}
	for k in SWITCHES:
		out[k] = true
	return out


## What a founder's choices come to, as the dynasty keeps them: {ok, text, creative}. Only known switches, each true or false.
static func choices(opts: Variant) -> Dictionary:
	if typeof(opts) != TYPE_DICTIONARY:
		return {"ok": false, "text": text("bad_value", {"key": "creative"}), "creative": {}}
	var out := {}
	for k in opts:
		if str(k) not in SWITCHES:
			return {"ok": false, "text": text("unknown_switch", {"key": str(k)}), "creative": {}}
		if typeof(opts[k]) != TYPE_BOOL:
			return {"ok": false, "text": text("bad_value", {"key": str(k)}), "creative": {}}
		if opts[k]:
			out[str(k)] = true
	return {"ok": true, "text": "", "creative": out}


## Why these switches cannot go with the founding's other choices ("" when they can): never with hard mode or a challenge.
static func conflict(hard: Dictionary, legacy: Dictionary = {}) -> String:
	if not hard.is_empty():
		return text("with_hard")
	if typeof(legacy.get("challenge")) == TYPE_DICTIONARY and not (legacy["challenge"] as Dictionary).is_empty():
		return text("with_challenge")
	return ""


## Founds the dynasty with these switches. Returns {ok, text}. Refused once switches are set, for a hard-mode or challenge
## house, and for a house that already lives.
static func found(d: GameDynasty, opts: Dictionary) -> Dictionary:
	if any(d):
		return {"ok": false, "text": text("already_set")}
	var c := choices(opts)
	if not c["ok"]:
		return {"ok": false, "text": c["text"]}
	if (c["creative"] as Dictionary).is_empty():
		return {"ok": true, "text": ""}
	if GameHardMode.any(d):
		return {"ok": false, "text": text("with_hard")}
	if d.saga.has("challenge"):
		return {"ok": false, "text": text("with_challenge")}
	if not GameHardMode.is_fresh(d):
		return {"ok": false, "text": text("too_late")}
	d.creative = c["creative"]
	d._say(text("founded", {"house": d.dynasty_name, "summary": summary(d.creative)}))
	return {"ok": true, "text": ""}


# ---------------------------------------------------------------- what the screens say

static func lines(d: GameDynasty) -> Array:
	var out: Array = []
	for k in SWITCHES:
		if _on(d, k):
			out.append(str(data()["switches"][k]["active"]))
	return out


## A founder's choices in a few words: "off", "all switches", or the names of those on.
static func summary(opts: Dictionary) -> String:
	var c := choices(opts)
	var on: Dictionary = c["creative"]
	if on.is_empty():
		return text("off")
	if on.size() == SWITCHES.size():
		return text("all")
	var parts: Array = []
	for k in SWITCHES:
		if on.has(k):
			parts.append(switch_name(k).to_lower())
	return GameMessages.text("life", "list_comma").join(parts)


# ---------------------------------------------------------------- saving

## The saved switches made safe: only the known ones, only when on, of the right kind.
static func load_state(v: Variant) -> Dictionary:
	var out := {}
	if typeof(v) != TYPE_DICTIONARY:
		return out
	for k in SWITCHES:
		if typeof(v.get(k)) == TYPE_BOOL and v[k]:
			out[k] = true
	return out


# ---------------------------------------------------------------- the god tools

## Why the god tools cannot be used now ("" when they can). `fight_ok` lets a tool that does not touch a fight work during one.
static func tool_error(d: GameDynasty, fight_ok: bool = false) -> String:
	if not any(d):
		return text("not_creative")
	if not god(d):
		return text("no_god_tools")
	if d.state != "life" or d.heir == null:
		return text("not_living")
	if d.battle != null and not fight_ok:
		return text("in_fight")
	return ""


static func _no(why: String) -> Dictionary:
	return {"ok": false, "message": why}


static func _yes(d: GameDynasty, line: String) -> Dictionary:
	d._say(line)
	return {"ok": true, "message": line}


static func gold_steps() -> Array:
	return (setting("gold_steps") as Array).map(func(n): return int(n))


static func give_gold(d: GameDynasty, amount: int) -> Dictionary:
	var why := tool_error(d)
	if why != "":
		return _no(why)
	if amount not in gold_steps():
		return _no(text("bad_amount"))
	d.heir.gold += amount
	return _yes(d, text("gave_gold", {"gold": GameText.num(amount), "heir": d.heir.name}))


## The items the tools can give, by name, those whose name or id holds `query`: {items: [{id, name}], page, pages}.
static func item_list(query: String = "", page: int = 0) -> Dictionary:
	var q := query.strip_edges().to_lower()
	var all: Array = []
	for id in GameData.items:
		var nm := str(GameData.items[id].get("name", id))
		if q == "" or q in nm.to_lower() or q in str(id).to_lower():
			all.append({"id": str(id), "name": nm})
	all.sort_custom(func(a, b): return a["name"] < b["name"] if a["name"] != b["name"] else a["id"] < b["id"])
	return _paged(all, page)


static func _paged(all: Array, page: int) -> Dictionary:
	var per := maxi(1, int(setting("item_page")))
	var pages := maxi(1, int(ceil(float(all.size()) / float(per))))
	var p := clampi(page, 0, pages - 1)
	return {"items": all.slice(p * per, p * per + per), "page": p, "pages": pages, "total": all.size()}


static func give_item(d: GameDynasty, id: String) -> Dictionary:
	var why := tool_error(d)
	if why != "":
		return _no(why)
	if not GameData.items.has(id):
		return _no(text("bad_item", {"id": id}))
	d.give_item(id)
	return _yes(d, text("gave_item", {"item": str(GameData.items[id].get("name", id)), "heir": d.heir.name}))


## The materials the tools can give, by name: {items: [{id, name}], page, pages}.
static func material_list(page: int = 0) -> Dictionary:
	var all: Array = []
	for id in GameMaterials.ids():
		all.append({"id": str(id), "name": GameMaterials.name_of(str(id))})
	all.sort_custom(func(a, b): return a["name"] < b["name"] if a["name"] != b["name"] else a["id"] < b["id"])
	return _paged(all, page)


static func give_material(d: GameDynasty, id: String) -> Dictionary:
	var why := tool_error(d)
	if why != "":
		return _no(why)
	if not GameMaterials.has(id):
		return _no(text("bad_material", {"id": id}))
	var n := int(setting("material_step"))
	GameCraft.add_material(d, id, n)
	return _yes(d, text("gave_material", {"n": GameText.num(n), "material": GameMaterials.name_of(id).to_lower()}))


static func hours() -> Array:
	return setting("hours")


## Moves the world's clock forward to the next time it is `hour` (0 to 24): the day's seconds only, no years pass.
static func set_hour(d: GameDynasty, hour: float) -> Dictionary:
	var why := tool_error(d)
	if why != "":
		return _no(why)
	if not is_finite(hour) or hour < 0.0 or hour >= 24.0:
		return _no(text("bad_hour"))
	var span := float(GameDay.setting("day_seconds"))
	var ahead := fposmod(hour / 24.0 - GameDay.phase(d), 1.0)
	d.world_seconds = maxf(0.0, d.world_seconds + ahead * span)
	var nm := ""
	for h in hours():
		if is_equal_approx(float(h["hour"]), hour):
			nm = str(h["name"])
	return _yes(d, text("set_hour", {"name": nm if nm != "" else GameDay.time_text(d)}))


static func weathers() -> Array:
	return GameData.world["weather"].map(func(w): return str(w["id"]))


static func set_weather(d: GameDynasty, id: String) -> Dictionary:
	var why := tool_error(d)
	if why != "":
		return _no(why)
	if id not in weathers():
		return _no(text("bad_weather", {"id": id}))
	d.world.weather_id = id
	return _yes(d, text("set_weather", {"weather": str(d.world.weather().get("name", id)).to_lower()}))


static func level_steps() -> Array:
	return (setting("level_steps") as Array).map(func(n): return int(n))


static func level_up(d: GameDynasty, n: int) -> Dictionary:
	var why := tool_error(d)
	if why != "":
		return _no(why)
	if n not in level_steps():
		return _no(text("bad_amount"))
	var h := d.heir
	if h.level >= int(GameData.bal("level_cap")):
		return _no(text("at_cap", {"heir": h.name}))
	for i in n:
		if h.level >= int(GameData.bal("level_cap")):
			break
		h.xp = h.xp_to_next()
		h.gain_xp(0)
	return _yes(d, text("levelled", {"heir": h.name, "level": GameText.num(h.level)}))


static func heal_all(d: GameDynasty) -> Dictionary:
	var why := tool_error(d)
	if why != "":
		return _no(why)
	for e in d.heir.diseases.duplicate():
		GameDisease.cure(d.heir, str(e["id"]))
	d.heir.full_heal()
	for m in d.party.members:
		m["diseases"] = []
	d.party.rest(d)
	return _yes(d, text("healed"))


## The creatures the tools can call up: the wild ones (no farm animal, no legend), by name.
static func creature_list(page: int = 0) -> Dictionary:
	var all: Array = []
	for c in GameData.creatures:
		if bool(c.get("farm", false)) or bool(c.get("boss", false)):
			continue
		all.append({"id": str(c["id"]), "name": str(c["name"])})
	all.sort_custom(func(a, b): return a["name"] < b["name"])
	return _paged(all, page)


static func _creature(id: String) -> Dictionary:
	for c in GameData.creatures:
		if str(c["id"]) == id and not bool(c.get("farm", false)) and not bool(c.get("boss", false)):
			return c
	return {}


## Calls up a creature. With the open world's sandbox (on its ground floor, outdoors) it appears on free ground within
## `spawn_range` of the heir as a creature of the world; anywhere else it comes straight into a fight (start_encounter).
static func spawn(d: GameDynasty, id: String, sb: GameSandbox = null) -> Dictionary:
	var why := tool_error(d)
	if why != "":
		return _no(why)
	var c := _creature(id)
	if c.is_empty():
		return _no(text("bad_creature", {"id": id}))
	var nm := str(c["name"]).to_lower()
	if sb != null and sb.space == "world" and sb.heir_y == GameBuild.SURFACE and GameBehaviour.data()["creatures"].has(id):
		var t := _free_near(sb)
		if t == Vector2i(-1, -1):
			return _no(text("spawn_no_room"))
		var agent := GameBehaviour.new_agent(sb.next_uid, id, float(t.x) + 0.5, float(t.y) + 0.5)
		agent["level"] = maxi(1, d.heir.level)
		sb.creatures.append(agent)
		sb.next_uid += 1
		return _yes(d, text("spawned", {"creature": nm, "heir": d.heir.name}))
	if d.has_pending_event():
		return _no(text("event_waiting"))
	if d.start_encounter([id]) == null:
		return _no(text("bad_creature", {"id": id}))
	return _yes(d, text("spawn_fight", {"creature": nm, "heir": d.heir.name}))


## A tile a ground creature can stand on within `spawn_range` of the heir, nearest first and searched in a fixed order (no dice).
static func _free_near(sb: GameSandbox) -> Vector2i:
	var ground := GamePath.world_ground(sb.d)
	var want := float(setting("spawn_range"))
	var reach := int(setting("spawn_search"))
	var best := Vector2i(-1, -1)
	var best_d := INF
	var taken := {}
	for a in sb.creatures:
		taken[Vector2i(floori(float(a["x"])), floori(float(a["z"])))] = true
	for dz in range(-reach, reach + 1):
		for dx in range(-reach, reach + 1):
			var t := sb.heir + Vector2i(dx, dz)
			var far := Vector2(dx, dz).length()
			if far < 2.0 or taken.has(t) or not GameWorldGen.in_bounds(t.x, t.y):
				continue
			if not GamePath.passable(ground, Vector3i(t.x, -1, t.y), {"water": false, "ignore_blocks": false}):
				continue
			var score := absf(far - want)
			if score < best_d:
				best_d = score
				best = t
	return best


static func towns() -> Array:
	return GameTravel.towns()


## Puts the heir at a town's gate at once: no fare, no time. With the open world's sandbox it is the booking's arrival
## (GameTravel.arrival_tile, _arrive), else the family's place becomes the town and the open world starts at its gate.
static func teleport(d: GameDynasty, id: String, sb: GameSandbox = null) -> Dictionary:
	var why := tool_error(d)
	if why != "":
		return _no(why)
	if not GameTravel.is_town(id):
		return _no(text("bad_town", {"id": id}))
	if d.has_pending_event():
		return _no(text("event_waiting"))
	var line := text("teleported", {"heir": d.heir.name, "town": GameTravel.name_of(id)})
	if sb != null:
		if sb.space != "world" or sb.heir_y != GameBuild.SURFACE:
			return _no(text("indoors"))
		var to := GameTravel.arrival_tile(sb.heir, id)
		sb.cancel_walk()
		sb.heir = to
		sb.creatures = []
		sb.armed = {}
		sb.companions = GameCompanions.agents_for(d, float(to.x) + 0.5, float(to.y) + 0.5)
		sb._arrive()
		sb.refresh()
		sb.remember()
		sb.log.append({"kind": "travel", "text": line})
	else:
		var from := Vector2i(-1, -1)
		if not d.sandbox_at.is_empty():
			from = Vector2i(int(d.sandbox_at["x"]), int(d.sandbox_at["z"]))
		if from == Vector2i(-1, -1):
			from = GameTravel.anchor_tile(str(d.world.location))
		var to := GameTravel.arrival_tile(from, id)
		var first: bool = id not in d.world.visited
		d.world.visit(id)
		var msgs: Array = []
		if first:
			var dest := GameWorld.place(id)
			msgs.append(GameMessages.text("life", "no_one_walked", {"house": d.dynasty_name, "dest": dest["name"], "description": dest.get("description", "")}))
		d.quests.on_arrive(d, id, msgs)
		for m in msgs:
			d._say(str(m))
		d.sandbox_at = {"x": to.x, "z": to.y, "gen": d.gen, "place": id}
	if GameTravel.pin_place(d) == id:
		GameTravel.clear_pin(d)
	return _yes(d, line)


## The heir steps aside and the house chooses the next heir (the succession screen), whatever their age.
static func pass_torch(d: GameDynasty) -> Dictionary:
	var why := tool_error(d)
	if why != "":
		return _no(why)
	if d.has_pending_event():
		return _no(text("event_waiting"))
	var line := text("torch", {"heir": d.heir.name, "house": d.dynasty_name})
	d._say(line)
	d._die("stepped down")
	return {"ok": true, "message": line}


# ---------------------------------------------------------------- the data

static func validate() -> Array:
	var bad: Array = []
	var dat := data()
	for k in ["settings", "switches", "text"]:
		if typeof(dat.get(k)) != TYPE_DICTIONARY:
			bad.append("creative.json has no '%s'" % k)
	if not bad.is_empty():
		return bad
	var s: Dictionary = dat["settings"]
	for k in ["gold_steps", "level_steps"]:
		var list: Variant = s.get(k)
		if typeof(list) != TYPE_ARRAY or (list as Array).is_empty():
			bad.append("creative: '%s' must list at least one step" % k)
			continue
		for n in list:
			if typeof(n) not in [TYPE_INT, TYPE_FLOAT] or float(n) != floorf(float(n)) or int(n) < 1:
				bad.append("creative: a step of '%s' must be a whole number of at least 1 (%s)" % [k, str(n)])
	for k in ["material_step", "item_page", "spawn_range", "spawn_search"]:
		if typeof(s.get(k)) not in [TYPE_INT, TYPE_FLOAT] or float(s[k]) < 1.0:
			bad.append("creative: '%s' must be a number of at least 1" % k)
	if typeof(s.get("spawn_range")) in [TYPE_INT, TYPE_FLOAT] and typeof(s.get("spawn_search")) in [TYPE_INT, TYPE_FLOAT] and float(s["spawn_range"]) > float(s["spawn_search"]):
		bad.append("creative: spawn_range must be within spawn_search")
	var hs: Variant = s.get("hours")
	if typeof(hs) != TYPE_ARRAY or (hs as Array).is_empty():
		bad.append("creative: 'hours' must list at least one hour")
	else:
		for h in hs:
			if typeof(h) != TYPE_DICTIONARY or str(h.get("name", "")).strip_edges() == "" or typeof(h.get("hour")) not in [TYPE_INT, TYPE_FLOAT] or float(h["hour"]) < 0.0 or float(h["hour"]) >= 24.0:
				bad.append("creative: an hour needs a name and an hour from 0 to under 24 (%s)" % str(h))
	for k in SWITCHES:
		var o: Variant = dat["switches"].get(k)
		if typeof(o) != TYPE_DICTIONARY:
			bad.append("creative: the switch '%s' is missing" % k)
			continue
		for part in ["name", "about", "active"]:
			if str(o.get(part, "")).strip_edges() == "":
				bad.append("creative: the switch '%s' has no '%s'" % [k, part])
	for k in dat["switches"]:
		if str(k) not in SWITCHES:
			bad.append("creative: '%s' is not a switch the game has" % k)
	for k in ["button", "off", "all", "panel_title", "panel_note", "panel_tip", "preset", "clear", "on", "is_off", "close", "not_with_hard",
			"mark", "stats_head", "too_late", "already_set", "with_hard", "with_challenge", "unknown_switch", "bad_value", "founded",
			"not_creative", "no_god_tools", "not_living", "in_fight", "event_waiting", "bad_amount", "bad_item", "bad_material", "bad_hour",
			"bad_weather", "bad_creature", "bad_town", "at_cap", "indoors", "gave_gold", "gave_item", "gave_material", "set_hour", "set_weather",
			"levelled", "healed", "spawned", "spawn_fight", "spawn_no_room", "teleported", "torch", "tools_title", "gold_heading", "gold_button",
			"item_heading", "item_search", "item_give", "item_page", "item_none", "prev", "next", "material_heading", "material_give",
			"time_heading", "time_now", "weather_heading", "weather_now", "level_heading", "level_now", "level_button", "level_buttons",
			"heal_heading", "heal_button", "spawn_heading", "spawn_about_world", "spawn_about_fight", "spawn_button", "teleport_heading",
			"teleport_button", "torch_heading", "torch_about", "torch_button", "button_label", "button_tip", "close_button"]:
		if str(dat["text"].get(k, "")).strip_edges() == "":
			bad.append("creative: the text '%s' is missing" % k)
	return bad
