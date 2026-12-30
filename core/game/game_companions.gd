## Companions in the open world (roadmap item 52), built on the party rules (GameParty). A hired companion is given an
## order: follow (keep close to the heir), stay (hold where they stand), gather (work the nodes round where they stand,
## into the family's stores) or guard (hold a post and go out to meet a threat that comes near it). The order is saved on
## the party member, only once it is not follow (`GameParty` keeps it, an unknown one loads as follow); where they stand
## is not saved, a sandbox puts them beside the heir (`agents_for`). `step_all` is one state machine over their agents,
## moving them by the router and ground rules creatures use (GameBehaviour, GamePath). Gathering takes a node's material
## (shared by the companion's class, data/companions/world.json `classes`) into `GameDynasty.stores` and marks the node
## in `GameDynasty.gathered` (saved only when not empty) until `regrow_years` of the world's calendar have passed.
## A guard that sees a threat near its post goes out to meet it and says so (an `alert` event); at the threat it fights it
## (an `engage` event, settled by `duel`: a win drives the creature off, a loss leaves the guard hurt and resting for a while).
## Three more orders are jobs, mine, build and tend (GameCompanionJobs): their fruit comes with the years, here they are only seen at them.
## Nothing here is random, and the autopilot (which never steps companions or gives orders) is unaffected.
class_name GameCompanions
extends RefCounted

const PATH := "res://data/companions/world.json"
const FOLLOW := "follow"
const ORDERS := ["follow", "stay", "gather", "guard", "watch", "mine", "build", "tend"]   # (the last three are jobs: GameCompanionJobs)
const GOLDEN := 2.399963   # radians: spreads followers round the heir

static var _cache: Dictionary = {}


static func data() -> Dictionary:
	if _cache.is_empty():
		_cache = GameData.load_json(PATH)
	return _cache


static func setting(key: String) -> Variant:
	return data()["settings"][key]


static func text(key: String, vals: Dictionary = {}) -> String:
	return str(data()["text"][key]).format(vals)


# ---------------------------------------------------------------- orders

## A companion's order: follow unless one was given.
static func order_of(d: GameDynasty, id: String) -> String:
	var m := d.party.member(id)
	var o := str(m.get("order", FOLLOW)) if not m.is_empty() else FOLLOW
	return o if ORDERS.has(o) else FOLLOW


static func order_name(order: String) -> String:
	return str(data()["orders"].get(order, order))


## Why a companion cannot be given an order, or "" when they can (`set_order` asks it first; the orders ring greys what it refuses).
static func why_not(d: GameDynasty, id: String, order: String) -> String:
	if not d.party.has_member(id):
		return text("not_in_party", {"id": id})
	if not ORDERS.has(order):
		return text("unknown_order", {"order": order})
	return ""


## What an order means, in a line (for a job, what this companion will bring with it; "" for `id` is everyone).
static func order_tip(d: GameDynasty, id: String, order: String) -> String:
	var tip := str((data().get("tips", {}) as Dictionary).get(order, ""))
	var promise := GameCompanionJobs.promise(d, id, order) if id != "" else ""
	return tip if promise == "" else promise


## Gives an order to a companion in the party: {ok, text}. Follow clears it (a party member saves no order then).
static func set_order(d: GameDynasty, id: String, order: String) -> Dictionary:
	var why := why_not(d, id, order)
	if why != "":
		return {"ok": false, "text": why}
	var m := d.party.member(id)
	if order == FOLLOW:
		m.erase("order")
	else:
		m["order"] = order
	var said := text("set", {"name": str(m["name"]), "order": order_name(order).to_lower()})
	var promise := GameCompanionJobs.promise(d, id, order)   # a job says what it will bring
	return {"ok": true, "text": said if promise == "" else "%s %s" % [said, promise]}


static func describe(d: GameDynasty) -> String:
	if d.party.members.is_empty():
		return text("summary_none")
	var lines: Array = []
	for m in d.party.members:
		lines.append(text("line", {"name": str(m["name"]), "order": order_name(order_of(d, str(m["id"])))}))
	return "\n".join(lines)


## A saved order, checked: a known one other than follow, or "" (nothing to keep).
static func load_order(v: Variant) -> String:
	if typeof(v) == TYPE_STRING and ORDERS.has(str(v)) and str(v) != FOLLOW:
		return str(v)
	return ""


## How much better or worse a companion's class is at a kind of work: `gather`, `guard` or a job (1 when not listed).
static func class_mult(id: String, kind: String) -> float:
	var cls := str(GameParty.def(id).get("class", ""))
	var table: Dictionary = data()["classes"]
	var entry: Dictionary = table.get(cls, table["default"])
	return float(entry.get(kind, 1.0))


# ---------------------------------------------------------------- gathered nodes

static func node_key(x: int, z: int) -> String:
	return "%d,%d" % [x, z]


## Whether a node was gathered less than `regrow_years` ago, or is a felled tree not yet grown back (GameWoods).
static func depleted(d: GameDynasty, x: int, z: int) -> bool:
	if GameWoods.is_down(d, x, z):
		return true   # a felled tree (a stump or a sapling) has nothing to gather until it stands again
	var k := node_key(x, z)
	if not d.gathered.has(k):
		return false
	return float(d.world.year) - float(d.gathered[k]) < float(setting("regrow_years")) / GameWeatherFx.regrow_mult(d, x, z)   # rain brings the herbs back sooner


## The saved gathered nodes, checked: "x,z" keys with a finite number for the year, else dropped.
static func load_gathered(v: Variant) -> Dictionary:
	var out := {}
	if typeof(v) != TYPE_DICTIONARY:
		return out
	var re := RegEx.new()
	re.compile("^-?\\d+,-?\\d+$")
	for k in v:
		if re.search(str(k)) != null and typeof(v[k]) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(v[k])):
			out[str(k)] = float(v[k])
	return out


# ---------------------------------------------------------------- agents

## Sends a companion to a place with an order: the same agents back with theirs given the order and a post at (x, z), its work forgotten,
## so a `stay` holds that place and a `guard` guards it (the order itself is the party member's, see `set_order`). The old agents are not
## changed; an id with no agent gives them back as they are.
static func place(agents: Array, id: String, order: String, x: float, z: float) -> Array:
	var out: Array = []
	for a in agents:
		var b: Dictionary = (a as Dictionary).duplicate(true)
		if str(b["id"]) == id and ORDERS.has(order):
			b["order"] = order
			b["post_x"] = x
			b["post_z"] = z
			b["plan"] = []
			b["target"] = {}
			b["work"] = 0
			b["haul"] = false
			b["alerted"] = false
			b["scanned"] = -1000000
		out.append(b)
	return out


## A companion in the open world: where they are, their post (where they stand when given an order) and what they are doing.
static func new_agent(uid: int, id: String, x: float, z: float) -> Dictionary:
	return {"uid": uid, "id": id, "x": x, "z": z, "post_x": x, "post_z": z, "order": FOLLOW, "mode": "hold", "plan": [], "target": {},
		"work": 0, "scanned": -1000000, "alerted": false, "rest_until": 0, "load": {}, "haul": false}


static func _pos(a: Dictionary) -> Vector2:
	return Vector2(float(a["x"]), float(a["z"]))


static func _post(a: Dictionary) -> Vector2:
	return Vector2(float(a["post_x"]), float(a["post_z"]))


## One agent for every companion in the party, beside the heir, each on ground a walker can stand on (`free_spot`; `walkable`
## is the ground's test, the open world's `walker_ok` when not given).
static func agents_for(d: GameDynasty, hx: float, hz: float, walkable: Variant = null) -> Array:
	var w: Callable = walkable if walkable is Callable else walker_ok(GamePath.world_ground(d))
	var out: Array = []
	for m in d.party.members:
		out.append(_beside(out.size(), str(m["id"]), hx, hz, w))
	return out


## A new agent for something that is not a party member, beside the heir at ring place `index` on ground `walkable` allows.
static func seat(index: int, id: String, hx: float, hz: float, walkable: Callable) -> Dictionary:
	return _beside(index, id, hx, hz, walkable)


static func _beside(index: int, id: String, hx: float, hz: float, walkable: Callable) -> Dictionary:
	var at := free_spot(walkable, Vector2(hx, hz), _ring(Vector2(hx, hz), index))
	return new_agent(index, id, at.x, at.y)


## The spot round the heir a companion keeps to: on a ring of `follow_min`, spread by their place in the party.
static func _ring(heir: Vector2, index: int) -> Vector2:
	var ang := float(index) * GOLDEN
	return heir + Vector2(cos(ang), sin(ang)) * float(setting("follow_min"))


## Whether a walker can stand at a point of the open world: the heir's own rules (GamePath.passable for a walker: not water,
## a town building, a wall, a shut gate, a tree, a rock or a built solid piece).
static func walker_ok(ground: Dictionary) -> Callable:
	var mover: Dictionary = GamePath.data()["movers"]["walker"]
	return func(x: float, z: float) -> bool: return GamePath.passable(ground, Vector3i(floori(x), GamePath.SURFACE, floori(z)), mover)


## Where to put a companion who wants to be at `want`: `want` itself when its tile can be stood on and is reached from `center`'s tile
## (a walk of at most `place_radius` tiles over standable ground, no corner cut, so never the far side of a wall); else the middle of
## the reached tile nearest `want` (the first found on a tie: a fixed order, no dice); else `fallback` (the heir's own place), or
## `center` when none is given.
static func free_spot(walkable: Callable, center: Vector2, want: Vector2, fallback: Variant = null) -> Vector2:
	var c := Vector2i(floori(center.x), floori(center.y))
	var wt := Vector2i(floori(want.x), floori(want.y))
	var r := int(setting("place_radius"))
	var ok := func(t: Vector2i) -> bool: return bool(walkable.call(float(t.x) + 0.5, float(t.y) + 0.5))
	var seen := {c: true}
	var queue: Array = [c]
	var best := Vector2i.ZERO
	var best_d := INF
	var head := 0
	while head < queue.size():
		var t: Vector2i = queue[head]
		head += 1
		if t != c or ok.call(c):
			if t == wt:
				return want
			var dt := Vector2(float(t.x) + 0.5, float(t.y) + 0.5).distance_squared_to(want)
			if dt < best_d:
				best_d = dt
				best = t
		for dir in GamePath.DIRS8:
			var n: Vector2i = t + dir
			if seen.has(n) or absi(n.x - c.x) > r or absi(n.y - c.y) > r:
				continue
			if not ok.call(n):
				continue
			if dir.x != 0 and dir.y != 0 and not (ok.call(Vector2i(t.x + dir.x, t.y)) and ok.call(Vector2i(t.x, t.y + dir.y))):
				continue   # no cutting a corner
			seen[n] = true
			queue.append(n)
	if best_d < INF:
		return Vector2(float(best.x) + 0.5, float(best.y) + 0.5)
	return fallback if fallback is Vector2 else center


## Agents for the party as it is now: those who left are dropped and new ones stand beside the heir. The rest are kept as they are.
static func reconcile(d: GameDynasty, agents: Array, hx: float, hz: float, walkable: Variant = null) -> Array:
	var out: Array = []
	for a in agents:
		if d.party.has_member(str(a["id"])):
			out.append(a)
	var have := {}
	for a in out:
		have[str(a["id"])] = true
	var w: Variant = walkable
	for m in d.party.members:
		if not have.has(str(m["id"])):
			if not (w is Callable):
				w = walker_ok(GamePath.world_ground(d))
			out.append(_beside(out.size(), str(m["id"]), hx, hz, w))
	return out


## A view for `step_all`: the heir's place, the threats near ({x, z} each), the ground (`ground`, GamePath.world_ground unless one is
## given, and `walkable`, the heir's own rules for where a walker can stand: `walker_ok`) and, if given, a router (GamePath.router) to
## get round walls and water. `stats` (a GamePath cache) counts the followers' routes found and reused.
static func view(d: GameDynasty, hx: float, hz: float, threats: Array = [], router: Variant = null, ground: Variant = null, stats: Dictionary = {}) -> Dictionary:
	var v := GameBehaviour.world_view(d, threats, false)
	var g: Dictionary = ground if ground is Dictionary else GamePath.world_ground(d)
	v["ground"] = g
	v["walkable"] = walker_ok(g)
	v["night"] = GameDay.is_night(d)   # (the creatures' view above is told it is day: it only seeds their sight, which the sandbox's own view sets)
	v["heir"] = {"x": hx, "z": hz}
	v["threats"] = threats
	v["stats"] = stats
	if router is Callable:
		v["router"] = router
	return v


## What an event tells the player.
static func event_text(e: Dictionary) -> String:
	var name := str(e.get("name", e.get("id", "")))
	match str(e.get("type", "")):
		"gathered":
			return text("gathered", {"name": name, "n": int(e["n"]), "material": GameMaterials.name_of(str(e["material"])).to_lower()})
		"alert":
			return text("alert", {"name": name})
		"regrouped":
			return text("regrouped", {"name": name})
		"delivered":
			return text("delivered", {"name": name, "what": str(e["what"])})
		"engage":
			return ""   # told by what the fight comes to (guard_won, guard_hurt), not on its own
		"nothing":
			return text("nothing", {"name": name})
	return ""


# ---------------------------------------------------------------- a guard's fight

## A guard meets a threat: the companion (as a fighter, at their own level and hp) fights one foe of that creature at
## `guard_foe_level_mult` times their level, played to the end by GameTactics on dice of their own (keyed on the seed, the
## companion, the creature and the tick, so the dynasty's dice are not touched). A win drives the creature off and brings the
## family `guard_gold_share` of its gold; a loss leaves the guard hurt (never dead: 1 hp at least). A guard hurt below
## `guard_min_hp_frac` of their health will not take it on (`refused`). Their hp is kept on the party member. Returns {} when
## there is no such companion or creature (`harder`: a deeper floor's creature, GameDungeonFloors.level_mult), else {ok, won, refused, foe, gold, hp_before, hp_after}.
static func duel(d: GameDynasty, id: String, creature_id: String, tick: int, harder: float = 1.0) -> Dictionary:
	var m := d.party.member(id)
	if m.is_empty():
		return {}
	var foe := d.foe_for(creature_id, maxi(1, int(round(float(m["level"]) * float(setting("guard_foe_level_mult")) * harder))))
	if foe.is_empty():
		return {}
	var body := d.party._body(d, m)
	body.hp = clampi(int(m["hp"]), 1, body.max_hp())
	var out := {"ok": true, "won": false, "refused": false, "foe": str(foe["name"]), "gold": 0, "hp_before": body.hp, "hp_after": body.hp}
	if float(body.hp) < float(body.max_hp()) * float(setting("guard_min_hp_frac")):
		out["refused"] = true
		return out
	var r := RandomNumberGenerator.new()
	r.seed = hash([d.seed_value, "guard", id, creature_id, tick])
	var b := GameBattle.new(body, [foe], r)
	var guard := 0
	while not b.is_over() and guard < 300:
		guard += 1
		GameTactics.auto_turn(b)
	out["won"] = b.result == "victory"
	m["hp"] = maxi(1, body.hp)
	out["hp_after"] = int(m["hp"])
	if out["won"]:
		out["gold"] = int(round(float(foe["gold"]) * float(setting("guard_gold_share"))))
		d.heir.gold += int(out["gold"])
	return out


# ---------------------------------------------------------------- the step

## One tick for every companion. Returns {agents: the new agents (the old ones are not changed), events: [{type, id, name, ...}]}.
## Gathering takes materials into the dynasty's stores and marks the node; nothing else here changes it.
static func step_all(d: GameDynasty, agents: Array, view: Dictionary, tick: int) -> Dictionary:
	var out: Array = []
	var events: Array = []
	var claimed := {}
	for a in agents:
		if not (a["target"] as Dictionary).is_empty():
			claimed[node_key(int(a["target"]["x"]), int(a["target"]["z"]))] = true
	for i in agents.size():
		var a: Dictionary = (agents[i] as Dictionary).duplicate(true)
		if a.has("aboard") or a.has("held"):   # in the family's boat with the heir (GameBoat.muster moves them), or out meeting a raid (GameHomeGuard): nothing of their own
			out.append(a)
			continue
		var order := order_of(d, str(a["id"]))
		if order != str(a["order"]):   # a new order: forget the old work and take the place they stand as their post
			_deposit(d, a, events)   # what they carry goes to the stores, not lost
			a["haul"] = false
			a["order"] = order
			a["plan"] = []
			a["target"] = {}
			a["work"] = 0
			a["alerted"] = false
			a["scanned"] = -1000000
			a.erase("unreached")
			a["post_x"] = a["x"]
			a["post_z"] = a["z"]
		var before := events.size()
		var v := _ride(d, a, view, i, events)   # a companion on a mount: faster, carries more, a flier's ground
		_unstick(a, v)
		var was := _pos(a)
		match order:
			"stay":
				_stay(a, v)
			"guard":
				_guard(a, v, events, tick)
			"watch":
				if bool(v.get("night", false)):
					_guard(a, v, events, tick, float(setting("watch_reach_mult")))   # a guard that sees further in the dark
				else:
					_stay(a, v)   # by day the watch rests at its post
			"gather":
				if bool(v.get("indoors", false)):
					_follow(a, v, i, events)   # a dungeon has no nodes to work: they keep close
				else:
					_gather(d, a, v, tick, claimed, events)
			"mine", "build", "tend":
				if bool(v.get("indoors", false)):
					_follow(a, v, i, events)
				else:
					GameCompanionJobs.step(d, a, v, tick, claimed)
			_:
				_follow(a, v, i, events)
		if a.has("steed"):
			GameMount.train_rider(d, str(a["id"]), _pos(a).distance_to(was))
		for j in range(before, events.size()):
			events[j]["name"] = str(d.party.member(str(a["id"])).get("name", a["id"]))
		out.append(a)
	return {"agents": out, "events": events}


## Followers that are not party members (kept creatures walking behind the heir, GameCreatureAllies.step_walkers): each agent keeps
## close as a companion on `follow` does (the same ring, catch-up, routes and river crossings), `first_index` the ring place of the first
## so they do not stack on the companions. Returns the new agents (the old ones are not changed); nothing is said, nothing saved.
static func walk_behind(agents: Array, view: Dictionary, first_index: int) -> Array:
	var out: Array = []
	var ignored: Array = []
	for i in agents.size():
		var a: Dictionary = (agents[i] as Dictionary).duplicate(true)
		if a.has("held"):   # out meeting a raid (GameHomeGuard)
			out.append(a)
			continue
		_unstick(a, view)
		_follow(a, view, first_index + i, ignored)
		out.append(a)
	return out


## One tick's walk to the middle of `tile` by the view's ground (a follower stepping aside, GameCreatureAllies.step_floor).
static func step_to(a: Dictionary, tile: Vector2i, view: Dictionary) -> void:
	_go(a, _mid(tile), view)
	a["post_x"] = a["x"]
	a["post_z"] = a["z"]


## Sets what a companion's mount gives them this tick on the agent (`steed`, only while they ride: GameMount.steed_of) and returns the
## view they move by: a flier's crosses water and trees (GameMount.fly_ok) with no router. One who was flying and is on foot again
## over ground they cannot stand on is set down beside the heir (a `regrouped` event). Indoors no one rides; in the underworld those whose mount comes below do.
static func _ride(d: GameDynasty, a: Dictionary, view: Dictionary, index: int, events: Array) -> Dictionary:
	var steed: Dictionary = {} if bool(view.get("indoors", false)) and not bool(view.get("below", false)) else GameMount.steed_of(d, str(a["id"]))
	var flew := bool((a.get("steed", {}) as Dictionary).get("fly", false))
	if steed.is_empty():
		a.erase("steed")
	else:
		a["steed"] = steed
	if bool(steed.get("fly", false)):
		var v := view.duplicate()
		v["walkable"] = func(x: float, z: float) -> bool: return GameMount.fly_ok(d, int(floor(x)), int(floor(z)))
		v.erase("router")
		return v
	if flew and view.has("heir") and view.get("walkable", null) is Callable and not (view["walkable"] as Callable).call(float(a["x"]), float(a["z"])):
		var heir := Vector2(float(view["heir"]["x"]), float(view["heir"]["z"]))
		var at := free_spot(view["walkable"], heir, _ring(heir, index), heir)
		a["x"] = at.x
		a["z"] = at.y
		a["post_x"] = a["x"]
		a["post_z"] = a["z"]
		events.append({"type": "regrouped", "id": a["id"]})
	return view


## A companion found on ground they cannot stand on (a gate shut on them, a piece built where they stand, a flight ended over water) is
## moved to the nearest tile they can stand on (`free_spot`), the heir's place if there is none near; the post they stood on moves with them.
static func _unstick(a: Dictionary, view: Dictionary) -> void:
	var w: Variant = view.get("walkable", null)
	if not (w is Callable) or not (w as Callable).is_valid():
		return
	var heir: Variant = null
	if view.has("heir"):
		heir = Vector2(float(view["heir"]["x"]), float(view["heir"]["z"]))
	var pos := _pos(a)
	if not (w as Callable).call(pos.x, pos.y):
		var at := free_spot(w, pos, pos, heir)
		a["x"] = at.x
		a["z"] = at.y
		a["route"] = []
		if _post(a).distance_to(pos) <= 0.75:   # one moved off their post takes it with them (a post out on open water stays where it was set)
			a["post_x"] = at.x
			a["post_z"] = at.y


## Whether the straight way from one point to another is all ground that can be stood on (looked at every quarter tile; a long way is
## not looked at: false).
static func _clear(view: Dictionary, from: Vector2, to: Vector2) -> bool:
	var w: Variant = view.get("walkable", null)
	if not (w is Callable) or not (w as Callable).is_valid():
		return true
	var dist := from.distance_to(to)
	if dist > float(setting("follow_catchup")):
		return false
	var n := maxi(1, ceili(dist / 0.25))
	for i in range(1, n + 1):
		var p := from.lerp(to, float(i) / float(n))
		if not (w as Callable).call(p.x, p.y):
			return false
	return true


## One step straight at a point, held to the ground that can be stood on.
static func _step(a: Dictionary, aim: Vector2, view: Dictionary) -> void:
	var pos := _pos(a)
	var to := aim - pos
	var dist := to.length()
	if dist < 0.0001:
		return
	var step := minf(float(setting("speed")) * float((a.get("steed", {}) as Dictionary).get("speed", 1.0)), dist)
	var next: Vector2 = GameBehaviour._move(pos, to / dist, step, false, view.get("walkable", null))
	a["x"] = next.x
	a["z"] = next.y


## A step toward a point: straight when the way is clear, else (open ground in the view, on foot or a ground mount) along a way kept on
## the agent (`_walk_to`, which finds a river's crossing), else by the view's router. True when the way is cut by water with no crossing
## within reach (`_walk_to`): the caller decides what they do then.
static func _go(a: Dictionary, aim: Vector2, view: Dictionary) -> bool:
	var pos := _pos(a)
	if _clear(view, pos, aim):
		_step(a, aim, view)
		return false
	if _routes(a, view):
		return _walk_to(a, aim, Vector2i(floori(aim.x), floori(aim.y)), view)
	var wp: Vector2 = GameBehaviour._route(view, pos, aim)
	var to := wp - pos
	var dist := to.length()
	if dist < 0.0001:
		return false
	var step := minf(float(setting("speed")) * float((a.get("steed", {}) as Dictionary).get("speed", 1.0)), dist)
	var next: Vector2 = GameBehaviour._move(pos, to / dist, step, false, view.get("walkable", null))
	a["x"] = next.x
	a["z"] = next.y
	return false


static func _follow(a: Dictionary, view: Dictionary, index: int, events: Array) -> void:
	var heir := Vector2(float(view["heir"]["x"]), float(view["heir"]["z"]))
	var pos := _pos(a)
	var ring := _ring(heir, index)
	var dist := pos.distance_to(heir)
	if dist > float(setting("follow_catchup")):
		_regroup(a, view, heir, ring, events)
	elif dist > float(setting("follow_max")) or (a["mode"] == "trail" and dist > float(setting("follow_min"))):
		a["mode"] = "trail"
		if _trail(a, ring, heir, view):
			_regroup(a, view, heir, ring, events)   # water between them and no crossing within reach: as one left far behind
	else:
		a["mode"] = "hold"
		a.erase("route")
	a["post_x"] = a["x"]
	a["post_z"] = a["z"]


## A companion catching up: put beside the heir at `ring` (on ground they can stand on, `free_spot`), with a `regrouped` event.
static func _regroup(a: Dictionary, view: Dictionary, heir: Vector2, ring: Vector2, events: Array) -> void:
	var at := ring
	if view.get("walkable", null) is Callable:
		at = free_spot(view["walkable"], heir, ring, heir)   # never into a building, a wall, a tree or water
	a["x"] = at.x
	a["z"] = at.y
	a["mode"] = "hold"
	a["route"] = []
	events.append({"type": "regrouped", "id": a["id"]})


## Whether a companion finds their own way over the view's ground: on foot or a ground mount, on open ground or on the floor of an
## interior (`view.ground` is then the floor's: GameSandbox.floor_ground), not flying.
static func _routes(a: Dictionary, view: Dictionary) -> bool:
	return view.get("ground", null) is Dictionary and not bool((a.get("steed", {}) as Dictionary).get("fly", false)) and view.get("walkable", null) is Callable


## A follower catching up: straight at their spot by the heir when the way is clear, else along a way to the heir's tile (`_walk_to`).
## The router is not asked: the heir moves every tick, so a step found for one (from, to) is never asked for again. True when water cuts
## them off from the heir with no crossing within reach (`_walk_to`).
static func _trail(a: Dictionary, aim: Vector2, heir: Vector2, view: Dictionary) -> bool:
	if not _routes(a, view):
		return _go(a, aim, view)
	if _clear(view, _pos(a), aim):
		_step(a, aim, view)
		return false
	return _walk_to(a, aim, Vector2i(floori(heir.x), floori(heir.y)), view, float(setting("follow_catchup")) - 1.0)   # (a way over that strays further is a catch-up)


## A step along a way to `goal` kept on the agent (`route`, tiles, runtime only): found once (GamePath.find for a walker, at most
## `follow_nodes` cells; a goal it cannot reach gives the way to the nearest cell) and walked while the goal stays within `follow_repath`
## tiles of where it ends; found again only when the goal has gone further, the next tile is blocked or they are off the way (not beside
## it, nor on a clear straight line to it, as when cutting across). A later tile in a straight line is cut across to; at the end of the
## way it is straight at `aim`. `view.stats` counts ways found and reused.
## **Water:** when the search does not reach the goal and stops on a bank (within `cross_bank` tiles of water) with water the first thing
## in the way on the straight line on to the goal (GamePath.water_between: not a wall or a shut gate), the way goes along the
## bank to the nearest crossing, a ford or a bridge, and over it (GamePath.find_across: `cross_reach` tiles along the bank, `cross_nodes`
## cells, `cross_tries` crossings, each `cross_apart` tiles from the last; `view.stats.cross_found`). With none that leads to the goal,
## and the goal itself ground they can stand on (not a heir flying over a lake), it returns true: the way is cut, the caller decides
## (`cross_none`). It is false otherwise. With `keep` (a follower's: within `follow_catchup` of the heir) the way over never goes further
## than that from the goal: one that would is no crossing within reach.
static func _walk_to(a: Dictionary, aim: Vector2, goal: Vector2i, view: Dictionary, keep: float = -1.0) -> bool:
	var pos := _pos(a)
	var ground: Dictionary = view["ground"]
	var stats: Dictionary = view.get("stats", {})
	var here := Vector2i(floori(pos.x), floori(pos.y))
	var route: Array = a.get("route", [])
	var at := route.find(here)
	if at >= 0:
		route = route.slice(at + 1)
	var w: Callable = view["walkable"]
	var stale := route.is_empty()
	if not stale:
		var end: Vector2i = a.get("route_goal", Vector2i(-1000000, -1000000))
		var nx: Vector2i = route[0]
		stale = maxi(absi(end.x - goal.x), absi(end.y - goal.y)) > int(setting("follow_repath")) or (maxi(absi(nx.x - here.x), absi(nx.y - here.y)) > 1 and not _clear(view, pos, _mid(nx))) or not w.call(float(nx.x) + 0.5, float(nx.y) + 0.5)
	if stale:
		var cut: Variant = a.get("cut", null)   # [from, goal, ticks] of the last way found cut: not looked for again while neither has moved, for `rescan_ticks`
		if cut is Array and cut[0] == here and maxi(absi((cut[1] as Vector2i).x - goal.x), absi((cut[1] as Vector2i).y - goal.y)) <= int(setting("follow_repath")) and int(cut[2]) > 0:
			cut[2] = int(cut[2]) - 1
			a["route"] = []
			return true
		a.erase("cut")
		var g3 := Vector3i(goal.x, GamePath.SURFACE, goal.y)
		var r := GamePath.find(ground, Vector3i(here.x, GamePath.SURFACE, here.y), g3, "walker", int(setting("follow_nodes")))
		if not stats.is_empty():
			stats["follow_found"] = int(stats.get("follow_found", 0)) + 1
		var path: Array = r["path"]
		if not bool(r["found"]):
			var bank := int(setting("cross_bank"))
			var from: Vector3i = path[0]   # along the bank from where they stand when it is on the bank, else from where the search stopped
			if not GamePath.near_water(ground, from, bank):
				from = path.back()
			if GamePath.near_water(ground, from, bank) and GamePath.water_between(ground, path.back(), g3, GamePath.data()["movers"]["walker"]):
				var x := GamePath.find_across(ground, from, g3, "walker", int(setting("cross_nodes")), int(setting("cross_reach")), bank, int(setting("follow_nodes")), int(setting("cross_tries")), int(setting("cross_apart")), keep)
				var over: Array = []
				if bool(x["found"]):
					over = _no_loops((path.slice(0, path.find(from)) + (x["path"] as Array)) if from != path[0] else (x["path"] as Array))
					for c: Vector3i in over:
						if keep >= 0.0 and Vector2(c.x - goal.x, c.z - goal.y).length() > keep:
							over = []   # (the way to where the bank was taken from strays too far)
							break
				if not over.is_empty():
					path = over
					if not stats.is_empty():
						stats["cross_found"] = int(stats.get("cross_found", 0)) + 1
				elif w.call(float(goal.x) + 0.5, float(goal.y) + 0.5):
					a["route"] = []
					a["cut"] = [here, goal, int(setting("rescan_ticks"))]
					if not stats.is_empty():
						stats["cross_none"] = int(stats.get("cross_none", 0)) + 1
					return true   # water between them and the goal, and no crossing within reach
		route = []
		for c in path.slice(1):
			route.append(Vector2i((c as Vector3i).x, (c as Vector3i).z))
		a["route_goal"] = goal
	elif not stats.is_empty():
		stats["follow_reused"] = int(stats.get("follow_reused", 0)) + 1
	while route.size() > 1 and _clear(view, pos, _mid(route[1])):
		route.pop_front()   # a later tile of the way is in a straight line: cut across to it
	a["route"] = route
	if route.is_empty() or (route.size() == 1 and _clear(view, pos, aim)):
		_step(a, aim, view)
		return false
	_step(a, _mid(route[0]), view)
	return false


## A way with any loop in it cut out (a cell met again goes back to where it was first met), so each cell is on it once.
static func _no_loops(path: Array) -> Array:
	var at := {}
	var out: Array = []
	for c in path:
		if at.has(c):
			var k: int = at[c]
			for j in range(k + 1, out.size()):
				at.erase(out[j])
			out.resize(k + 1)
		else:
			at[c] = out.size()
			out.append(c)
	return out


static func _mid(t: Vector2i) -> Vector2:
	return Vector2(float(t.x) + 0.5, float(t.y) + 0.5)


static func _stay(a: Dictionary, view: Dictionary) -> void:
	var pos := _pos(a)
	var post := _post(a)
	if pos.distance_to(post) > float(setting("stay_radius")):
		a["mode"] = "return"
		_go(a, post, view)
	else:
		a["mode"] = "hold"


static func _guard(a: Dictionary, view: Dictionary, events: Array, tick: int = 0, reach_mult: float = 1.0) -> void:
	var post := _post(a)
	if tick < int(a.get("rest_until", 0)):
		# hurt in a fight: back to the post and out of it until rested
		a["alerted"] = false
		if _pos(a).distance_to(post) > 0.75:
			a["mode"] = "return"
			_go(a, post, view)
		else:
			a["mode"] = "hold"
		return
	var reach := float(setting("guard_radius")) * class_mult(str(a["id"]), "guard") * reach_mult
	var best := Vector2.ZERO
	var best_d := INF
	for t in view.get("threats", []):
		var tp := Vector2(float(t["x"]), float(t["z"]))
		var dp := tp.distance_to(post)
		if dp <= reach and dp < best_d:
			best_d = dp
			best = tp
	if best_d < INF:
		if not bool(a["alerted"]):
			a["alerted"] = true
			events.append({"type": "alert", "id": a["id"]})
		a["mode"] = "intercept"
		var pos := _pos(a)
		if pos.distance_to(best) > float(setting("guard_engage")):
			_go(a, best, view)
			var moved := _pos(a)
			if moved.distance_to(post) > reach:   # never drawn beyond the post's reach
				var held := post + (moved - post).normalized() * reach
				var w: Variant = view.get("walkable", null)
				if w is Callable and not (w as Callable).call(held.x, held.y):
					held = pos   # and never held onto ground they cannot stand on
				a["x"] = held.x
				a["z"] = held.y
		else:
			events.append({"type": "engage", "id": a["id"], "x": best.x, "z": best.y})   # at the threat: the sandbox settles the fight (duel)
		return
	a["alerted"] = false
	if _pos(a).distance_to(post) > 0.75:
		a["mode"] = "return"
		_go(a, post, view)
	else:
		a["mode"] = "hold"


## The nodes within `gather_radius` of a post that can be gathered now, nearest first: [{x, z, material, amount}].
static func scan(d: GameDynasty, post: Vector2, claimed: Dictionary = {}) -> Array:
	var found: Array = []
	var r := int(setting("gather_radius"))
	for dx in range(-r, r + 1):
		for dz in range(-r, r + 1):
			if dx * dx + dz * dz > r * r:
				continue
			var x := int(floor(post.x)) + dx
			var z := int(floor(post.y)) + dz
			if not GameWorldGen.in_world(x, z) or claimed.has(node_key(x, z)) or depleted(d, x, z):
				continue
			var t := GameWorldGen.tile(d, x, z)
			var n: Dictionary = t["node"]
			if n.is_empty() and not t["water"]:
				n = GameNightLife.glow_node(d, x, z)   # a glowcap, in the dark
			if t["water"] or n.is_empty() or str(n["material"]) == "":
				continue
			found.append({"x": x, "z": z, "material": str(n["material"]), "amount": int(n["amount"]), "dist": Vector2(x, z).distance_to(post)})
	found.sort_custom(func(p: Dictionary, q: Dictionary) -> bool:
		if p["dist"] != q["dist"]:
			return p["dist"] < q["dist"]
		return p["x"] < q["x"] or (p["x"] == q["x"] and p["z"] < q["z"]))
	return found


static func _gather(d: GameDynasty, a: Dictionary, view: Dictionary, tick: int, claimed: Dictionary, events: Array) -> void:
	var pos := _pos(a)
	var post := _post(a)
	if bool(a.get("haul", false)):
		_haul(d, a, view, events)
		return
	var target: Dictionary = a["target"]
	if not target.is_empty():
		var tx := int(target["x"])
		var tz := int(target["z"])
		if depleted(d, tx, tz):   # someone else got it
			a["target"] = {}
			a["work"] = 0
			target = {}
		else:
			var aim := Vector2(float(tx) + 0.5, float(tz) + 0.5)
			var side := _side_of(view, Vector2i(tx, tz), pos)   # a tree or a rock is worked from beside it, not stood in
			if int(a["work"]) <= 0 and pos.distance_to(aim) > float(setting("gather_reach")) and pos.distance_to(side) > 0.05:
				a["mode"] = "walk"
				if _go(a, side, view):   # across water with no crossing within reach: left for the next (and not planned again)
					var cut: Dictionary = a.get("unreached", {})
					cut[node_key(tx, tz)] = true
					a["unreached"] = cut
					claimed.erase(node_key(tx, tz))
					a["target"] = {}
				return
			if int(a["work"]) <= 0:
				a["work"] = int(setting("gather_ticks"))
			a["mode"] = "work"
			a["work"] = int(a["work"]) - 1
			if int(a["work"]) > 0:
				return
			var n := maxi(1, int(round(float(target["amount"]) * class_mult(str(a["id"]), "gather") * GameSubclass.perk(d.heir, "haul_mult"))))
			var load: Dictionary = a["load"]
			load[str(target["material"])] = int(load.get(str(target["material"]), 0)) + n   # carried, not yet in the stores
			a["load"] = load
			if _load_n(a) >= int(setting("carry_capacity")) + int((a.get("steed", {}) as Dictionary).get("load", 0)):   # a mount carries more
				a["haul"] = true
			d.gathered[node_key(tx, tz)] = float(d.world.year)
			events.append({"type": "gathered", "id": a["id"], "material": target["material"], "n": n, "x": tx, "z": tz})
			a["target"] = {}
			return
	# no target: the next of the plan, or look again
	var plan: Array = a["plan"]
	while not plan.is_empty():
		var nxt: Dictionary = plan.pop_front()
		var k := node_key(int(nxt["x"]), int(nxt["z"]))
		if not depleted(d, int(nxt["x"]), int(nxt["z"])) and not claimed.has(k) and not (a.get("unreached", {}) as Dictionary).has(k):
			a["target"] = nxt
			claimed[k] = true
			a["work"] = 0
			a["plan"] = plan
			a["mode"] = "walk"
			return
	a["plan"] = plan
	if tick - int(a["scanned"]) >= int(setting("rescan_ticks")):
		a["scanned"] = tick
		var found := scan(d, post, claimed)
		var cut: Dictionary = a.get("unreached", {})
		found = found.filter(func(n: Dictionary) -> bool: return not cut.has(node_key(int(n["x"]), int(n["z"]))))
		a["plan"] = found.slice(0, int(setting("plan_size"))).map(func(n: Dictionary) -> Dictionary: return {"x": n["x"], "z": n["z"], "material": n["material"], "amount": n["amount"]})
		if (a["plan"] as Array).is_empty():
			if a["mode"] != "idle":
				events.append({"type": "nothing", "id": a["id"]})
			a["mode"] = "idle"
			if _load_n(a) > 0:
				a["haul"] = true   # nothing left to gather: take what they have to the heir
		return
	if _pos(a).distance_to(post) > float(setting("stay_radius")):
		_go(a, post, view)
	a["mode"] = "idle"


## Where to stand to work a node: its own tile when it can be stood on, else the middle of the side tile nearest `from` that can
## (one beside it first, then one at a corner; a fixed order on a tie), else its own tile.
static func _side_of(view: Dictionary, t: Vector2i, from: Vector2) -> Vector2:
	var mid := _mid(t)
	var w: Variant = view.get("walkable", null)
	if not (w is Callable) or (w as Callable).call(mid.x, mid.y):
		return mid
	for dirs in [GamePath.DIRS8.slice(0, 4), GamePath.DIRS8.slice(4)]:
		var best := Vector2.ZERO
		var best_d := INF
		for dir in dirs:
			var p := _mid(t + (dir as Vector2i))
			if (w as Callable).call(p.x, p.y) and p.distance_squared_to(from) < best_d:
				best_d = p.distance_squared_to(from)
				best = p
		if best_d < INF:
			return best
	return mid


## How many units a companion carries.
static func _load_n(a: Dictionary) -> int:
	var n := 0
	for m in a.get("load", {}):
		n += int(a["load"][m])
	return n


## Puts what a companion carries into the family's stores and tells the caller (a `delivered` event).
static func _deposit(d: GameDynasty, a: Dictionary, events: Array) -> void:
	if _load_n(a) <= 0:
		return
	var parts: Array = []
	for m in (a["load"] as Dictionary).keys():
		var n := int(a["load"][m])
		GameCraft.add_material(d, str(m), n)
		parts.append("%d %s" % [n, GameMaterials.name_of(str(m)).to_lower()])
	events.append({"type": "delivered", "id": a["id"], "what": ", ".join(parts)})
	a["load"] = {}


## Takes the load to the heir (the stores go where the heir is): walks to them and hands it over within `deliver_reach`, then
## goes back to work. With no heir in the view it is handed over where they stand. Cut off from the heir by water with no crossing
## within reach (`_go`), they catch up beside the heir as a follower does (`_regroup`) and hand it over there.
static func _haul(d: GameDynasty, a: Dictionary, view: Dictionary, events: Array) -> void:
	var heir: Dictionary = view.get("heir", {})
	if heir.is_empty() or _pos(a).distance_to(Vector2(float(heir["x"]), float(heir["z"]))) <= float(setting("deliver_reach")):
		_deposit(d, a, events)
		a["haul"] = false
		a["mode"] = "idle"
		a["plan"] = []
		a["scanned"] = -1000000   # look again for the next thing to gather
		return
	a["mode"] = "haul"
	var hp := Vector2(float(heir["x"]), float(heir["z"]))
	if _go(a, hp, view):
		_regroup(a, view, hp, _ring(hp, int(a.get("uid", 0))), events)
		a["mode"] = "haul"


# ---------------------------------------------------------------- the data

static func validate() -> Array:
	var bad: Array = []
	var dat: Dictionary = data()
	for k in ["settings", "classes", "orders", "text"]:
		if not dat.has(k):
			bad.append("companions/world.json: %s is missing" % k)
	if not bad.is_empty():
		return bad
	var s: Dictionary = dat["settings"]
	for k in ["speed", "follow_min", "follow_max", "follow_catchup", "stay_radius", "gather_radius", "gather_reach", "gather_ticks", "rescan_ticks", "plan_size", "regrow_years", "guard_radius", "guard_engage", "guard_foe_level_mult", "guard_gold_share", "guard_rest_ticks", "guard_min_hp_frac", "carry_capacity", "deliver_reach", "watch_reach_mult", "place_radius", "follow_nodes", "follow_repath", "cross_reach", "cross_nodes", "cross_bank", "cross_tries", "cross_apart"]:
		if not s.has(k):
			bad.append("companions/world.json: settings.%s is missing" % k)
	if not bad.is_empty():
		return bad
	for k in s:
		if float(s[k]) <= 0.0:
			bad.append("companions/world.json: settings.%s must be above 0" % k)
	if float(s["follow_min"]) >= float(s["follow_max"]) or float(s["follow_max"]) >= float(s["follow_catchup"]):
		bad.append("companions/world.json: follow_min < follow_max < follow_catchup is needed, or followers would never settle or never catch up")
	if float(s["guard_gold_share"]) > 1.0 or float(s["guard_min_hp_frac"]) > 1.0:
		bad.append("companions/world.json: guard_gold_share and guard_min_hp_frac are shares: at most 1")
	if int(s["carry_capacity"]) < 1 or float(s["watch_reach_mult"]) < 1.0:
		bad.append("companions/world.json: carry_capacity must be at least 1 and watch_reach_mult at least 1 (a watch sees no less far than a guard)")
	if float(s["gather_reach"]) >= float(s["gather_radius"]):
		bad.append("companions/world.json: gather_reach must be under gather_radius")
	if int(s["gather_ticks"]) < 1 or int(s["plan_size"]) < 1 or int(s["rescan_ticks"]) < 1:
		bad.append("companions/world.json: gather_ticks, plan_size and rescan_ticks must be at least 1")
	if int(s["place_radius"]) < 1 or int(s["follow_nodes"]) < 10 or int(s["follow_repath"]) < 1:
		bad.append("companions/world.json: place_radius and follow_repath must be at least 1 and follow_nodes at least 10")
	if int(s["cross_reach"]) < 1 or int(s["cross_nodes"]) < 10 or int(s["cross_bank"]) < 1 or int(s["cross_tries"]) < 1 or int(s["cross_apart"]) < 1:
		bad.append("companions/world.json: cross_reach, cross_bank, cross_tries and cross_apart must be at least 1 and cross_nodes at least 10")
	for o in ORDERS:
		if not dat["orders"].has(o):
			bad.append("companions/world.json: order '%s' has no name" % o)
		if str((dat.get("tips", {}) as Dictionary).get(o, "")) == "":
			bad.append("companions/world.json: tips.%s is missing (what the order means)" % o)
	for o in dat["orders"]:
		if not ORDERS.has(o):
			bad.append("companions/world.json: '%s' is not an order the code knows" % o)
	if not dat["classes"].has("default"):
		bad.append("companions/world.json: classes needs a 'default'")
	GameData.load_all()
	for c in dat["classes"]:
		if c != "default" and not GameData.classes.has(c):
			bad.append("companions/world.json: '%s' is not a class" % c)
		for k in ["gather", "guard"] + GameCompanionJobs.JOBS:
			if float(dat["classes"][c].get(k, 0.0)) <= 0.0:
				bad.append("companions/world.json: class '%s' needs a %s share above 0" % [c, k])
	for comp in GameData.companions:
		if str(comp["class"]) != "" and not dat["classes"].has(str(comp["class"])):
			bad.append("companions/world.json: companion '%s' is a %s, which has no work shares (it would use the default; list it)" % [comp["id"], comp["class"]])
	for k in ["set", "not_in_party", "unknown_order", "gathered", "alert", "regrouped", "nothing", "summary_none", "line"]:
		if not dat["text"].has(k):
			bad.append("companions/world.json: text.%s is missing" % k)
	return bad
