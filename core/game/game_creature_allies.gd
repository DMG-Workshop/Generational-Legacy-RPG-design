## Kept creatures that fight beside the party (roadmap items 55 and 56: "young going out with the party", "party beasts";
## data/creatures/allies.json). The player sends a grown creature of the ranch along (`follows` on its roster entry, saved only
## when true); every fight the party fights (`GameDynasty._begin_battle`: hunts, the open world's contact, landmarks and
## dungeons, legends, events) then has it as one more ally after the companions. It is a fighting body like a hireling's
## (`unit`): an untrained heir's stats at the heir's level, times `power` and its stage's share, shaped by the creature's own
## data against `reference`, carrying meta `creature` (its roster id) and `species`. It is never commanded: at its turn
## `choose` picks its blow by the style its behaviour tags give it (`style_of`), and GameRound keeps it on Auto. One that falls
## is not killed: `after_battle` marks it hurt (`rest_until`, a world year, saved only once set) and it sits out every fight until
## that year. Nothing here draws a die: in a fight its blows and the blows it takes use the fight's own dice, as a companion's do.
## Beyond the fights: a creature that follows also walks behind the heir in the open world (`reconcile_walkers`/`step_walkers`, runtime
## only, GameCompanions' own follow rules so they cross rivers as companions do; the screens draw them) and in dungeons, caves, mines,
## realms and buildings (`step_floor`; a kind too big for a building, `too_big`, waits by its door); it earns experience from the
## fights it joins and grows in level (`level_of`, `ally_xp` saved only when above 0); and it may be given a standing order (`order_of`,
## `set_order`: attack, guard or hold back, saved only when set), never an Auto switch: with no order it fights by its own nature.
## With no creature following (every house until the player sends one, and every autopilot) nothing joins, so every fight,
## the golden digests and the autopilot's results are exactly as before.
class_name GameCreatureAllies
extends RefCounted

const PATH := "res://data/creatures/allies.json"
const TARGETS := ["focus", "weakest", "strongest", "threat"]
const ORDER_IDS := ["attack", "guard", "hold"]
const SHAPE := {"str": "atk", "vit": "defense", "agi": "agi", "hp": "hp"}
## The keys of `text` and the blanks each must fill (validate checks them).
const TEXT := {
	"going": ["n", "cap"], "follow_on": [], "follow_off": [], "follows": ["style"], "resting": ["years"], "resting_one": [],
	"stays": ["why"], "joined": ["name"], "left": ["name"], "falls": ["name", "years"], "falls_one": ["name"],
	"too_young": ["name"], "farm": ["name"], "unhappy": ["name"], "ridden": ["name"], "lent": ["name", "c"], "away": ["name"],
	"full": ["cap"], "not_in_life": [], "in_fight": [], "own_mind": ["name"], "chip_full": [], "chip_short": [], "chip_tiny": [], "chip_tip": [],
	"level": ["n"], "level_top": ["n"], "level_xp": ["n", "xp", "next"], "grows": ["name", "n"], "order_own": [], "order_attack": [], "order_guard": [],
	"order_hold": [], "order_set": ["name", "order"], "order_line": ["order"], "order_tip_own": ["style"], "order_tip_attack": [], "order_tip_guard": [],
	"order_tip_hold": [], "order_not_creature": [], "orders": [], "waits_outside": ["name"],
}

static var _cache: Dictionary = {}


static func data() -> Dictionary:
	if _cache.is_empty():
		_cache = GameData.load_json(PATH)
	return _cache


static func setting(key: String) -> Variant:
	return data()["settings"][key]


static func text(key: String, vals: Dictionary = {}) -> String:
	return str(data()["text"][key]).format(vals)


## How many creatures may go into fights at once.
static func cap(_d: GameDynasty = null) -> int:
	return int(setting("max_following"))


## The share of the foes' blows each standing creature draws off a heir of this class (`draws`), over what any ally draws
## (balance companion_heir_target_chance); 0 for a class not named there.
static func draws(class_id: String) -> float:
	return float((setting("draws") as Dictionary).get(class_id, 0.0))


## The kept creatures the player has sent along, in roster order (whether or not they can fight just now).
static func following(d: GameDynasty) -> Array:
	return d.roster.filter(func(e): return bool(e.get("follows", false)))


## "" when this kept creature can fight at all, else why not (its stage, a farm animal, unhappy, carrying a rider, away in
## another realm). A creature resting from its wounds can still fight once rested: see `resting`.
static func why_not(d: GameDynasty, e: Dictionary) -> String:
	var name := str(e.get("name", ""))
	var sp := str(e.get("species", ""))
	if GameFarm.is_farm(sp):
		return text("farm", {"name": name})
	if GameCombat.creature_def(sp).is_empty() or not (data()["stages"] as Dictionary).has(str(e.get("stage", ""))):
		return text("too_young", {"name": name})
	if int(e.get("mood", 0)) < int(setting("min_mood")):
		return text("unhappy", {"name": name})
	if bool(e.get("mounted", false)):
		return text("ridden", {"name": name})
	var rider := GameMount.rider_of(d, e)
	if rider != "":
		return text("lent", {"name": name, "c": str(d.party.member(rider).get("name", rider))})
	if GameRealms.where(e) != GameRealms.home():
		return text("away", {"name": name})
	return ""


## "" when the player may send kept creature `id` along now (or, with `on` false, keep it at home), else why not.
static func follow_why(d: GameDynasty, id: int, on: bool = true) -> String:
	var e := GameRanch.find(d, id)
	if e.is_empty() or d.state != "life" or d.heir == null:
		return text("not_in_life")
	if d.battle != null:
		return text("in_fight")
	if not on:
		return ""
	if bool(e.get("follows", false)):
		return ""
	var why := why_not(d, e)
	if why != "":
		return why
	if following(d).size() >= cap(d):
		return text("full", {"cap": cap(d)})
	return ""


## Sends kept creature `id` along into fights (or, with `on` false, keeps it at home). Returns the line told, or "" when
## it was refused (follow_why says why) or nothing changed.
static func set_follow(d: GameDynasty, id: int, on: bool) -> String:
	var e := GameRanch.find(d, id)
	if follow_why(d, id, on) != "" or bool(e.get("follows", false)) == on:
		return ""
	if on:
		e["follows"] = true
	else:
		e.erase("follows")
	var line := text("joined" if on else "left", {"name": str(e.get("name", ""))})
	d._say(line)
	return line


## ---------------------------------------------------------------- levels

## A kept creature's experience: the fights it has joined, in points (0 for one that never fought).
static func xp_of(e: Dictionary) -> int:
	return maxi(0, int(e.get("ally_xp", 0)))


static func max_level() -> int:
	return maxi(1, int(setting("max_level")))


## Its level: 1 until it has `xp_per_level` points, then one more for each that many, up to `max_level`.
static func level_of(e: Dictionary) -> int:
	return clampi(1 + xp_of(e) / maxi(1, int(setting("xp_per_level"))), 1, max_level())


## The points that make the top level (experience stops there).
static func xp_cap() -> int:
	return (max_level() - 1) * maxi(1, int(setting("xp_per_level")))


## What level `level` adds to its power: 1 at level 1, `growth` more for each level above.
static func growth_mult(level: int) -> float:
	return 1.0 + float(setting("growth")) * float(maxi(1, level) - 1)


## "Lv 3" for the chronicle and the battle: what it has grown to, and for one still growing what the next level takes.
static func level_text(e: Dictionary) -> String:
	var lv := level_of(e)
	if lv >= max_level():
		return text("level_top", {"n": lv})
	var step := maxi(1, int(setting("xp_per_level")))
	return text("level_xp", {"n": lv, "xp": xp_of(e) % step, "next": step})


## Adds the experience of one fight to every kept creature that joined it (`b.allies`) and tells of each that rose a level. A creature
## that fell still earned it (it fought). Draws no dice.
static func earn(d: GameDynasty, b: GameBattle) -> Array:
	var msgs: Array = []
	var gain := int(setting("xp_win")) if b.result == "victory" else int(setting("xp_other"))
	if gain <= 0:
		return msgs
	for u in b.allies:
		if not is_creature(u):
			continue
		var e := GameRanch.find(d, int(u.get_meta("creature")))
		if e.is_empty():
			continue
		var before := level_of(e)
		e["ally_xp"] = mini(xp_of(e) + gain, xp_cap())
		if level_of(e) > before:
			msgs.append(text("grows", {"name": str(e.get("name", "")), "n": level_of(e)}))
	return msgs


## ---------------------------------------------------------------- orders

## The standing order of a kept creature: attack, guard or hold, or "" for its own nature (the default, nothing saved).
static func order_of(e: Dictionary) -> String:
	var o := str(e.get("order", ""))
	return o if o in ORDER_IDS and (data()["orders"] as Dictionary).has(o) else ""


## The words for an order ("" is its own way).
static func order_name(order: String) -> String:
	return text("order_" + (order if order != "" else "own"))


## The tooltip for an order.
static func order_tip(e: Dictionary, order: String) -> String:
	if order == "":
		return text("order_tip_own", {"style": text("style_" + style_of(str(e.get("species", ""))))})
	return text("order_tip_" + order)


## Gives kept creature `id` an order ("" for its own way), live in a fight that is going on too. Returns the line told, "" when refused
## (not a creature that follows, or not a known order) or nothing changed. Never an Auto switch: there is none. No dice.
static func set_order(d: GameDynasty, id: int, order: String) -> String:
	var e := GameRanch.find(d, id)
	if e.is_empty() or not bool(e.get("follows", false)) or (order != "" and order not in ORDER_IDS):
		return ""
	if order_of(e) == order:
		return ""
	if order == "":
		e.erase("order")
	else:
		e["order"] = order
	if d.battle != null:
		for u in d.battle.allies:
			if is_creature(u) and int(u.get_meta("creature")) == id:
				u.set_meta("order", order)
	var line := text("order_set", {"name": str(e.get("name", "")), "order": order_name(order)})
	d._say(line)
	return line


## ---------------------------------------------------------------- walking behind the heir

## The creatures that walk behind the heir: those that would join a fight now (`fighters`), at most `cap`.
static func walkers(d: GameDynasty) -> Array:
	return fighters(d)


## The walkers' agents (GameCompanions' shape, plus `cid`, the roster id, and `species`): the ones in `agents` still walking are kept
## as they are, the others dropped, and new ones are put beside the heir on ground `walkable` allows (the open world's when not given).
## Runtime only; with nobody following it is [] and costs nothing.
static func reconcile_walkers(d: GameDynasty, agents: Array, hx: float, hz: float, walkable: Variant = null) -> Array:
	var want := walkers(d)
	if want.is_empty():
		return []
	var have := {}
	for a in agents:
		have[int(a["cid"])] = a
	var w: Variant = walkable
	var first := d.party.members.size()
	var out: Array = []
	for e in want:
		var cid := int(e.get("id", 0))
		if have.has(cid):
			out.append(have[cid])
			continue
		if not (w is Callable):
			w = GameCompanions.walker_ok(GamePath.world_ground(d))
		out.append(_walker(GameCompanions.seat(first + out.size(), "kept:%d" % cid, hx, hz, w), cid, str(e.get("species", ""))))
	return out


static func _walker(a: Dictionary, cid: int, species: String) -> Dictionary:
	a["uid"] = 1000000 + cid
	a["cid"] = cid
	a["species"] = species
	return a


## One tick for the walkers: each keeps close to the heir as a companion on `follow` does, by `view` (GameCompanions.view). Returns
## the new agents.
static func step_walkers(d: GameDynasty, agents: Array, view: Dictionary) -> Array:
	if agents.is_empty():
		return agents
	return GameCompanions.walk_behind(agents, view, d.party.members.size())


## Whether a kind is too big to come into a town building or the family's house: its size (ranch.json `size_of`) is one of allies.json's
## `too_big_indoors`. Dungeons, caves, mines and realms are roomy enough for every kind.
static func too_big(species: String) -> bool:
	return GameRanch.size_name(species) in (setting("too_big_indoors") as Array)


static func _tile(a: Dictionary) -> Vector2i:
	return Vector2i(floori(float(a["x"])), floori(float(a["z"])))


## One tick for the walkers on an interior's floor. `view` is GameCompanions.view with the floor's `ground` and `walkable`; `room` says the
## rest: `heir` (their tile), `from` (the tile they came from: a creature in their way steps aside to that side first), `others` (tiles
## the companions stand on), `keep_clear` (Callable(Vector2i) -> bool: a door, a ladder, the way out, a place beside a chest or a person,
## where no creature comes to rest) and `building` (the kinds too big stay out). Those not yet on this floor are put on the nearest free
## tile to the heir, one tile each; with no room by the heir (the foot of a shaft one tile wide) they come in once there is. They follow by
## GameCompanions.walk_behind, and one at rest where it would be in the way walks to the nearest free tile. Runtime only, no dice.
## The raised dead come in by the same rules (GameDeadWalk.step_floor): `who` is then their entries, `tag` the agents' key for an entry's id.
static func step_floor(d: GameDynasty, agents: Array, view: Dictionary, room: Dictionary, who: Variant = null, tag: String = "cid") -> Array:
	var want: Array = who if who is Array else walkers(d)
	if want.is_empty():
		return []
	var walkable: Callable = view["walkable"]
	var heir: Vector2i = room["heir"]
	var taken := {heir: true}
	for t in room["others"]:
		taken[t] = true
	var spots := taken.duplicate()
	var have := {}
	for a in agents:
		have[int(a[tag])] = a
		spots[_tile(a)] = true
	var walking: Array = []
	for e in want:
		var cid := int(e.get("id", 0))
		var sp := str(e.get("species", ""))
		if bool(room["building"]) and too_big(sp):
			continue
		if have.has(cid):
			walking.append(have[cid])
			continue
		var at: Variant = _free_tile(walkable, heir, room["from"], spots, room["keep_clear"], 1)
		if at == null:
			continue   # no room beside the heir yet
		spots[at] = true
		var fresh := _walker(GameCompanions.new_agent(0, "kept:%d" % cid, float(at.x) + 0.5, float(at.y) + 0.5), cid, sp)
		if tag != "cid":
			fresh.erase("cid")
			fresh[tag] = cid
		walking.append(fresh)
	var out := GameCompanions.walk_behind(walking, view, int(room.get("first", d.party.members.size())))
	for i in out.size():
		settle(out[i], walking[i], taken, room["from"], room["keep_clear"], walkable, view)
	return out


## Keeps a follower that has just taken its tick (`was` before it) off the tiles others stand on (`taken`, to which its own is added) and those to
## `keep_clear` once it is at rest: it walks to the nearest free tile, the side of `from` first.
static func settle(a: Dictionary, was: Dictionary, taken: Dictionary, from: Vector2i, keep_clear: Callable, walkable: Callable, view: Dictionary) -> void:
	var t := _tile(a)
	if str(a["mode"]) == "trail" and float(a["x"]) == float(was["x"]) and float(a["z"]) == float(was["z"]):
		a["mode"] = "hold"   # come as close as it goes: at rest
	if str(a["mode"]) != "hold":
		a.erase("aside")   # walking after the heir
	elif taken.has(t) or keep_clear.call(t):
		a["aside"] = _free_tile(walkable, t, from, taken, keep_clear)
	if a.get("aside") is Vector2i:   # (kept until the middle of the tile, not only its edge)
		GameCompanions.step_to(a, a["aside"], view)
		if Vector2(float(a["x"]), float(a["z"])).distance_to(Vector2(a["aside"]) + Vector2(0.5, 0.5)) < 0.01:
			a.erase("aside")
	taken[a["aside"] if a.get("aside") is Vector2i else _tile(a)] = true


## The free tile nearest `start` over the floor (never `start` itself; four ways, at most the companions' `place_radius` away): one nobody
## has `taken` and that need not be kept clear, else any nobody has taken; null when there is none. The side of `from` is looked at
## first, so of two as near the one behind the heir is chosen, and the south last (one there is drawn over the heir). With `apart` one at
## least that many tiles clear of everyone goes before a nearer one, so the big ones do not come in on top of each other (but never one past a door or the like, in the next room, before a nearer one).
static func _free_tile(walkable: Callable, start: Vector2i, from: Vector2i, taken: Dictionary, keep_clear: Callable, apart: int = 0) -> Variant:
	var ways: Array = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, -1), Vector2i(0, 1)]
	var back := from - start
	var toward := func(w: Vector2i) -> bool: return w.x * back.x + w.y * back.y > 0
	var dirs: Array = ways.filter(toward) + ways.filter(func(w: Vector2i) -> bool: return not toward.call(w))
	var r := int(GameCompanions.setting("place_radius"))
	var seen := {start: false}   # tile -> whether the way there goes over one to keep clear
	var queue: Array = [start]
	var close: Variant = null
	var spare: Variant = null
	while not queue.is_empty():
		var t: Vector2i = queue.pop_front()
		if t != start and not taken.has(t):
			if not keep_clear.call(t):
				if apart == 0 or not seen[t] and taken.keys().all(func(o: Vector2i) -> bool: return maxi(absi(o.x - t.x), absi(o.y - t.y)) > apart):
					return t
				if close == null:
					close = t
			if spare == null:
				spare = t
		for dir in dirs:
			var n: Vector2i = t + dir
			if not seen.has(n) and absi(n.x - start.x) <= r and absi(n.y - start.y) <= r and walkable.call(float(n.x) + 0.5, float(n.y) + 0.5):
				seen[n] = seen[t] or (t != start and keep_clear.call(t))
				queue.append(n)
	return close if close != null else spare


## The walkers too big for the building the heir goes into, beside its door at (hx, hz) on the open world: they wait there until the heir
## comes out (GameSandbox.kept_waiting).
static func wait_outside(d: GameDynasty, hx: float, hz: float) -> Array:
	return reconcile_walkers(d, [], hx, hz).filter(func(a: Dictionary) -> bool: return too_big(str(a["species"])))


## Years still to rest before a creature hurt in a fight can fight again (0 when it can).
static func rest_left(d: GameDynasty, e: Dictionary) -> float:
	return maxf(0.0, float(e.get("rest_until", 0.0)) - float(d.world.year))


static func resting(d: GameDynasty, e: Dictionary) -> bool:
	return rest_left(d, e) > 0.0


## The creatures that join a fight that begins now: those sent along that can fight and are not resting, at most `cap`.
static func fighters(d: GameDynasty) -> Array:
	var out: Array = []
	for e in d.roster:
		if out.size() >= cap(d):
			break
		if bool(e.get("follows", false)) and why_not(d, e) == "" and not resting(d, e):
			out.append(e)
	return out


## The fighting bodies of the creatures that join a fight now ([] when none follow: the fight is exactly as before).
static func battle_units(d: GameDynasty) -> Array:
	var out: Array = []
	for e in fighters(d):
		out.append(unit(d, e))
	return out


## The share of a fighter's numbers its stage gives (an elder less).
static func stage_share(e: Dictionary) -> float:
	return float((data()["stages"] as Dictionary).get(str(e.get("stage", "")), 0.0))


## How a species' own numbers shape its body: {str, vit, agi, hp}, each a multiplier from its creature data against
## `reference`, moved `shape_weight` of the way and held between shape_min and shape_max.
static func shape_of(species: String) -> Dictionary:
	var c := GameCombat.creature_def(species)
	var ref: Dictionary = setting("reference")
	var w := float(setting("shape_weight"))
	var out := {}
	for s in SHAPE:
		var ratio := float(c.get(SHAPE[s], ref[SHAPE[s]])) / maxf(0.001, float(ref[SHAPE[s]]))
		out[s] = clampf(1.0 + w * (ratio - 1.0), float(setting("shape_min")), float(setting("shape_max")))
	return out


## An untrained body of `cls` and `race` (allies.json's class and race when "") at `level`.
static func _plain(gen: int, level: int, cls: String = "", race: String = "") -> GameHeir:
	var u := GameHeir.new()
	u.class_id = cls if cls != "" else str(setting("class"))
	u.race_id = race if race != "" else str(setting("race"))
	u.gen = gen
	u.level = maxi(1, level)
	return u


## A creature's fighting body at the heir's level, unhurt: `power` of an untrained `cls`/`race` body's stats (allies.json's
## when ""), each of str, vit, agi and hp shaped by the creature's own data (shape_of). A kept creature's (unit) and a raised
## dead foe's (GameRaiseDead.unit) are both built here; neither carries any meta yet.
static func body(d: GameDynasty, sp: String, nm: String, power: float, cls: String = "", race: String = "") -> GameHeir:
	var level := maxi(1, d.heir.level if d.heir != null else 1)
	var u := _plain(d.gen, level, cls, race)
	var shape := shape_of(sp)
	var bonus := {"all_stats": power - 1.0, "str": float(shape["str"]) - 1.0, "vit": float(shape["vit"]) - 1.0,
		"agi": float(shape["agi"]) - 1.0, "hp": 0.0}
	u.archetype_bonus = bonus
	# As a hireling's: VIT feeds health too, so set the health bonus that gives exactly the share wanted at any level.
	var plain_hp := float(_plain(d.gen, level, cls, race).max_hp())
	var mult := 1.0 + u.trait_total("max_hp")
	bonus["hp"] = mult * (power * float(shape["hp"]) * plain_hp / float(u.max_hp()) - 1.0)
	u.name = nm if nm != "" else str(GameCombat.creature_def(sp).get("name", sp))
	u.lifespan = u.compute_lifespan()
	u.full_heal()
	return u


## A kept creature's fighting body at the heir's level, unhurt (built afresh for every fight: a creature that stood at the
## end of one is whole for the next). Meta `creature` is its roster id and `species` its kind.
static func unit(d: GameDynasty, e: Dictionary) -> GameHeir:
	var sp := str(e.get("species", ""))
	var u := body(d, sp, str(e.get("name", "")), float(setting("power")) * stage_share(e) * growth_mult(level_of(e)))
	u.set_meta("creature", int(e.get("id", 0)))
	u.set_meta("species", sp)
	u.set_meta("ally_level", level_of(e))
	u.set_meta("order", order_of(e))
	return u


static func is_creature(u: GameHeir) -> bool:
	return u != null and u.has_meta("creature")


## The style a species fights by: the first of `style_tags` it has (its behaviour tags, "pack" for a swarming kind), else
## the default.
static func style_of(species: String) -> String:
	var tags := GameBehaviour.tags_of(species)
	for row in data()["style_tags"]:
		if str(row["tag"]) in tags:
			return str(row["style"])
	return str(setting("default_style"))


## What a creature ally does at its turn: brace when hurt below its style's `defend_below`, else strike the foe its style
## goes for (the party's focus first, when the player set one), with its own element. Draws no dice.
static func choose(b: GameBattle, ai: int) -> Dictionary:
	var u := b.unit(ai)
	var sp := str(u.get_meta("species", ""))
	var oid := str(u.get_meta("order", ""))
	var st: Dictionary = data()["orders"][oid] if oid != "" and (data()["orders"] as Dictionary).has(oid) else data()["styles"].get(style_of(sp), {})
	var share := float(u.hp) / maxf(1.0, float(b.unit_numbers(ai)["max_hp"]))
	if share < float(st.get("defend_below", 0.0)):
		return {"act": "defend"}
	return {"act": "attack", "target": _target(b, str(st.get("target", "focus"))),
		"element": str(GameCombat.creature_def(sp).get("element", ""))}


static func _target(b: GameBattle, how: String) -> int:
	var living := b.living_enemies()
	if how == "focus" or living.is_empty() or (b.pin >= 0 and b.pin in living):
		return b.press_target("auto")
	var best := -1
	var best_v := 0.0
	for i in living:
		var v: float
		match how:
			"weakest":
				v = -float(b.enemies[i]["hp"])
			"strongest":
				v = float(b.enemies[i]["atk"])
			_:
				v = b.foe_threat(i)
		if best < 0 or v > best_v:
			best = i
			best_v = v
	return best


## After a fight (the end of GameDynasty.finish_battle, once the fight's own years have passed): a creature that fell is hurt
## and rests `rest_years` from now, so it sits out at least the next fight. Returns the lines to tell. No dice.
static func after_battle(d: GameDynasty, b: GameBattle) -> Array:
	var msgs: Array = earn(d, b)
	for u in b.allies:
		if not is_creature(u) or u.hp > 0:
			continue
		var e := GameRanch.find(d, int(u.get_meta("creature")))
		if e.is_empty():
			continue
		var years := float(setting("rest_years"))
		e["rest_until"] = float(d.world.year) + years
		var shown := GameRanch.years_text(years)
		msgs.append(text("falls_one" if shown == "1" else "falls", {"name": str(e.get("name", "")), "years": shown}))
	return msgs


## What the Creatures tab says of a kept creature's going into fights: "" for one that cannot fight at all and is not sent.
static func status_line(d: GameDynasty, e: Dictionary) -> String:
	var why := why_not(d, e)
	if not bool(e.get("follows", false)):
		return ""
	if why != "":
		return text("stays", {"why": why})
	if resting(d, e):
		var shown := GameRanch.years_text(rest_left(d, e))
		return text("resting_one") if shown == "1" else text("resting", {"years": shown})
	var how := text("style_" + style_of(str(e.get("species", "")))) if order_of(e) == "" else order_name(order_of(e)).to_lower()
	return text("follows", {"style": how})


## A saved roster entry's `follows` and `rest_until` kept on the cleaned entry (GameRoster.load_list), only when set and sound.
static func load_entry(src: Dictionary, entry: Dictionary) -> void:
	if typeof(src.get("follows")) == TYPE_BOOL and bool(src["follows"]):
		entry["follows"] = true
	var r: Variant = src.get("rest_until")
	if typeof(r) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(r)) and float(r) > 0.0:
		entry["rest_until"] = minf(float(r), 1.0e7)
	var xp: Variant = src.get("ally_xp")
	if typeof(xp) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(xp)) and float(xp) >= 1.0:
		entry["ally_xp"] = mini(int(minf(float(xp), 1.0e6)), xp_cap())
	if typeof(src.get("order")) == TYPE_STRING and str(src["order"]) in ORDER_IDS and (data()["orders"] as Dictionary).has(str(src["order"])):
		entry["order"] = str(src["order"])


static func validate() -> Array:
	var bad: Array = []
	var dat := data()
	for k in ["settings", "stages", "styles", "style_tags", "text", "orders"]:
		if not dat.has(k):
			return ["allies.json: %s is missing" % k]
	var s: Dictionary = dat["settings"]
	for k in ["max_following", "min_mood", "power", "foe_hp", "draws", "rest_years", "class", "race", "reference", "shape_weight", "shape_min", "shape_max", "default_style", "xp_win", "xp_other", "xp_per_level", "max_level", "growth", "too_big_indoors"]:
		if not s.has(k):
			return ["allies.json: settings.%s is missing" % k]
	if int(s["max_following"]) < 1:
		bad.append("allies.json: max_following must be at least 1")
	if typeof(s["too_big_indoors"]) != TYPE_ARRAY:
		bad.append("allies.json: too_big_indoors must be a list of ranch.json's sizes")
	else:
		for size in s["too_big_indoors"]:
			if not (GameRanch.data()["sizes"] as Dictionary).has(str(size)):
				bad.append("allies.json: too_big_indoors names '%s', which is not a size of ranch.json" % size)
	if int(s["min_mood"]) < 0 or int(s["min_mood"]) > int(GameRanch.setting("mood_max")):
		bad.append("allies.json: min_mood is from 0 to the ranch's mood_max")
	if float(s["power"]) <= 0.0 or float(s["power"]) > 2.0:
		bad.append("allies.json: power must be above 0 and at most 2")
	if float(s["foe_hp"]) < 0.0 or float(s["foe_hp"]) > 2.0:
		bad.append("allies.json: foe_hp is from 0 to 2")
	for cid in s["draws"]:
		if not GameData.classes.has(str(cid)):
			bad.append("allies.json: draws names '%s', which is not a class" % cid)
		var off := float(s["draws"][cid])
		if off <= 0.0 or off * float(s["max_following"]) >= float(GameData.bal("companion_heir_target_chance")):
			bad.append("allies.json: draws.%s must be above 0, and max_following creatures must leave the heir some of the foes' blows" % cid)
	if float(s["rest_years"]) <= 0.0:
		bad.append("allies.json: rest_years must be above 0")
	if not GameData.classes.has(str(s["class"])):
		bad.append("allies.json: class '%s' is not a class" % s["class"])
	if not GameData.races.has(str(s["race"])):
		bad.append("allies.json: race '%s' is not a race" % s["race"])
	for f in SHAPE.values():
		if float((s["reference"] as Dictionary).get(f, 0.0)) <= 0.0:
			bad.append("allies.json: reference.%s must be above 0" % f)
	if float(s["shape_weight"]) < 0.0 or float(s["shape_weight"]) > 1.0:
		bad.append("allies.json: shape_weight is from 0 to 1")
	if float(s["shape_min"]) <= 0.0 or float(s["shape_min"]) > 1.0 or float(s["shape_max"]) < 1.0:
		bad.append("allies.json: shape_min must be above 0 and at most 1, shape_max at least 1")
	if int(s["xp_win"]) < 0 or int(s["xp_other"]) < 0 or int(s["xp_win"]) < int(s["xp_other"]):
		bad.append("allies.json: xp_win and xp_other must not be negative, and a win earns at least as much as any other end")
	if int(s["xp_per_level"]) < 1:
		bad.append("allies.json: xp_per_level must be at least 1")
	if int(s["max_level"]) < 1 or int(s["max_level"]) > 50:
		bad.append("allies.json: max_level is from 1 to 50")
	if float(s["growth"]) < 0.0 or float(s["power"]) * (1.0 + float(s["growth"]) * float(maxi(1, int(s["max_level"])) - 1)) > 2.0:
		bad.append("allies.json: growth must not be negative, and power grown to max_level must stay at most 2")
	if int(s["xp_win"]) > 0 and int(s["xp_per_level"]) > 0 and int(s["xp_per_level"]) > 100 * int(s["xp_win"]):
		bad.append("allies.json: a level should not take over a hundred won fights")
	for id in dat["orders"]:
		var orow: Dictionary = dat["orders"][id]
		if str(id) not in ORDER_IDS:
			bad.append("allies.json: order '%s' is not one the game knows (%s)" % [id, ", ".join(ORDER_IDS)])
		if str(orow.get("target", "")) not in TARGETS:
			bad.append("allies.json: order %s's target must be one of %s" % [id, ", ".join(TARGETS)])
		var odb := float(orow.get("defend_below", -1.0))
		if odb < 0.0 or odb >= 1.0:
			bad.append("allies.json: order %s's defend_below is from 0 to under 1" % id)
	for id in ORDER_IDS:
		if not dat["orders"].has(id):
			bad.append("allies.json: order %s is missing" % id)
	for st in dat["stages"]:
		if st not in GameRanch.STAGES:
			bad.append("allies.json: stage '%s' is not a stage" % st)
		elif st in ["egg", "young"]:
			bad.append("allies.json: an %s cannot fight" % st)
		var v := float(dat["stages"][st])
		if v <= 0.0 or v > 1.5:
			bad.append("allies.json: stage %s's share must be above 0 and at most 1.5" % st)
	if dat["stages"].is_empty():
		bad.append("allies.json: no stage can fight")
	for id in dat["styles"]:
		var row: Dictionary = dat["styles"][id]
		if str(row.get("target", "")) not in TARGETS:
			bad.append("allies.json: style %s's target must be one of %s" % [id, ", ".join(TARGETS)])
		var db := float(row.get("defend_below", -1.0))
		if db < 0.0 or db >= 1.0:
			bad.append("allies.json: style %s's defend_below is from 0 to under 1" % id)
		if not dat["text"].has("style_" + str(id)):
			bad.append("allies.json: text.style_%s is missing" % id)
	if not dat["styles"].has(str(s["default_style"])):
		bad.append("allies.json: default_style '%s' is not a style" % s["default_style"])
	var known_tags: Array = GameBehaviour.data()["order"].duplicate()
	known_tags.append("pack")
	for row in dat["style_tags"]:
		if typeof(row) != TYPE_DICTIONARY or str(row.get("tag", "")) not in known_tags:
			bad.append("allies.json: style_tags has an unknown behaviour tag: %s" % str(row))
		elif not dat["styles"].has(str(row.get("style", ""))):
			bad.append("allies.json: style_tags gives '%s' the unknown style '%s'" % [row["tag"], row.get("style", "")])
	for k in TEXT:
		if not dat["text"].has(k):
			bad.append("allies.json: text.%s is missing" % k)
			continue
		for blank in TEXT[k]:
			if not str(dat["text"][k]).contains("{%s}" % blank):
				bad.append("allies.json: text.%s must fill {%s}" % [k, blank])
	return bad
