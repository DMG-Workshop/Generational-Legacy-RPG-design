## The heir sets on a monster of the open world (core, no UI): by a double click, the thing menu's Attack, a tap, or Use beside one. Whatever the
## creature is doing (idling, running, held by a town's guards, prowling at a ruin), in reach of it the ordinary fight begins; further off the
## heir goes after it (`GameSandbox.prey`, followed by `tick` as it moves) until they reach it, another walk is chosen, it is gone, or
## `attack_seconds` have passed. What is attacked is what `GameSandbox.name_at` named:
##   a creature of `GameSandbox.creatures` (`uid`): GameSandbox.begin_fight, the fight that contact starts;
##   one living at a landmark (`site`): that landmark's own fight (GameSandbox.begin_landmark_fight), never an ambush, for the heir saw them;
##   a raider (kind "raider"): they are fought all together, by their event's own choice, so reaching one opens the event at once.
##   what lives where the heir is when that is not the open world (`below`: a dungeon, a cave or mine, a realm's floor, the underworld):
##   the fight its own contact starts (`_begin_below`). Those places plan no walk but the underworld's, so elsewhere the heir must step up.
## A house founded peaceful is never set on, but may set on something itself, by Use too. Runtime only; draws no dice before the fight does.
class_name GameAttack
extends RefCounted

const KINDS := ["creature", "raider", "beast"]   # (a "beast": one of the underworld's that can be tamed; only a hostile one has a `uid`)


static func can(named: Dictionary) -> bool:
	return str(named.get("kind", "")) in KINDS and named.has("uid")


## Where the thing named is now: {x, z}, or {} when it is gone.
static func _find(sb: GameSandbox, named: Dictionary) -> Dictionary:
	var among: Array = sb.creatures if sb.space == "world" else sb.denizens
	if str(named["kind"]) == "raider":
		among = GameHomeGuard.raiders(sb)
	elif str(named.get("site", "")).begins_with(GameWorldLegends.PREFIX):
		among = GameWorldLegends.agents(sb)
	elif str(named.get("site", "")).begins_with(GameFarmland.PREFIX):
		var farm := GameFarmland.get_farm(sb.d, str(named["site"]))
		among = [] if farm.is_empty() else GameFarmland.raiders_at(sb.d, farm)
	elif named.has("site"):
		among = GameWildsFights.dwellers(sb.d, GameWildsSites.get_landmark(sb.d, str(named["site"])), GameDay.hour(sb.d))
	for a in among:
		if str(a["uid"]) == str(named["uid"]) and str(a.get("mode", "")) != "dead":
			return a
	return {}


static func _say(sb: GameSandbox, key: String, named: Dictionary) -> String:
	return sb._text(key, {"heir": sb.d.heir.name, "foe": str(named["name"])})


## Attacks what was named, or goes after it: {ok, text, fight (whether it has begun, or a raid's event is asked for)}.
static func attack(sb: GameSandbox, named: Dictionary) -> Dictionary:
	sb.prey = {}
	if not can(named) or sb.d.battle != null or sb.d.state != "life" or sb.storey() > 0:
		return {"ok": false, "text": sb._text("attack_not_here"), "fight": false}
	var a := _find(sb, named)
	if a.is_empty():
		return {"ok": false, "text": _say(sb, "attack_gone", named), "fight": false}
	if _reached(sb, a):
		return _strike(sb, named, a)
	var why := _go(sb, a)
	if why != "":
		return {"ok": false, "text": _say(sb, why, named), "fight": false}
	sb.prey = {"named": named, "to": _tile(a), "until": sb.tick + int(float(GameSandbox.setting("attack_seconds")) / float(GameSandbox.setting("tick_seconds")))}
	return {"ok": true, "text": _say(sb, "attack_after", named), "fight": false}


## Whether the heir is close enough to strike it.
static func _reached(sb: GameSandbox, a: Dictionary) -> bool:
	if sb.space == "world":
		return sb.reaches_heir(a, float(GameSandbox.setting("contact_range")))
	return Vector2(float(a["x"]), float(a["z"])).distance_to(sb.heir_point()) <= float(GameSandbox.setting("attack_reach_below"))


static func _tile(a: Dictionary) -> Vector2i:
	return Vector2i(floori(float(a["x"])), floori(float(a["z"])))


## Plans the way to a creature, or to a tile beside it when its own cannot be stood on. "" or the text that says why there is none.
static func _go(sb: GameSandbox, a: Dictionary) -> String:
	if sb.space != "world" and not GameUnderworld.here(sb):
		return "attack_closer"
	var to := _tile(a)
	if to != sb.heir and bool(sb.set_route(to)["ok"]):
		return ""
	if bool(sb.route_beside(to)["ok"]):
		return ""
	for id in GameWalls.walled() if GameWalls.shut_now(sb.d) else []:
		if GameWalls.inside(str(id), to) != GameWalls.inside(str(id), sb.heir):
			return "attack_shut"
	return "attack_no_way"


static func _strike(sb: GameSandbox, named: Dictionary, a: Dictionary) -> Dictionary:
	sb.cancel_walk()
	var text := _say(sb, "attack_on", named)
	var on := false
	if str(named["kind"]) == "raider":
		if str(sb.standoff.get("phase", "")) in ["march", "clash"]:
			GameStandoff._phase(sb.standoff, "ask")   # (the event opens over the map: riding out is one of its answers)
		on = str(sb.standoff.get("phase", "")) == "ask"
		if not on:
			text = GameHomeGuard.about(sb)
	elif named.has("site"):
		var hid := sb.sneaking   # (they would have set on the heir themselves had they noticed)
		if str(named["site"]).begins_with(GameWorldLegends.PREFIX):
			on = bool(GameWorldLegends.wake(sb, str(named["site"]))["ok"])
		elif str(named["site"]).begins_with(GameFarmland.PREFIX):
			on = bool(GameFarmland.drive(sb, str(named["site"]))["ok"])
		else:
			on = strike_dwellers(sb, GameWildsSites.get_landmark(sb.d, str(named["site"])), text)
		if on and hid:
			GameSneak.surprise(sb, sb.d.battle, range(sb.d.battle.enemies.size()))
	elif sb.space != "world":
		on = _begin_below(sb, a)
	else:
		on = sb.begin_fight(sb.creatures.find(a), text)
	return {"ok": on, "text": text, "fight": on}


## The fight with one of `denizens`, as the place's own contact begins it.
static func _begin_below(sb: GameSandbox, a: Dictionary) -> bool:
	if GameUnderworld.here(sb):
		return GameUnderLife.begin(sb, a)
	if GameDelve.in_mine(sb):
		return GameDelve.begin(sb, a)
	if sb.realm_here() != "":
		return sb.begin_realm_fight(sb.denizens.find(a))
	return GameDungeons.is_dungeon(sb.space) and sb.begin_dungeon_fight(sb.denizens.find(a))


## What stands at a point where the heir is, away from the open world: one of `denizens`, as GameSandbox.name_at names things ({} for none).
static func name_below(sb: GameSandbox, fx: float, fz: float) -> Dictionary:
	var best := {}
	var near := float(GameSandbox.setting("name_reach"))
	for a in sb.denizens:
		var dist := Vector2(float(a["x"]), float(a["z"])).distance_to(Vector2(fx, fz))
		if dist <= near and str(a["mode"]) != "dead":
			near = dist
			best = _named_below(sb, a)
	return best


static func _named_below(sb: GameSandbox, a: Dictionary) -> Dictionary:
	var id := str(a["id"])
	var out := {"kind": "creature", "name": str(GameCombat.creature_def(id).get("name", id)), "id": id, "below": true}
	if GameUnderworld.here(sb):
		if bool(a.get("boss", false)):
			out["name"] = str(GameUnderLand.data()["boss"]["name"])
		elif GameMount.tameable(id):
			out["kind"] = "beast"
	if a.has("level"):
		out["level"] = int(a["level"])
		out["con"] = sb.con(int(a["level"]))
	if out["kind"] == "creature" or bool(GameBehaviour.params(id)["hostile"]):
		out["uid"] = a["uid"]
	return out


## Starts the fight of those who live at a landmark, seen and met beside it.
static func strike_dwellers(sb: GameSandbox, lm: Dictionary, text: String) -> bool:
	var b := GameWildsFights.block(lm)
	if b.is_empty():
		return false
	var plan := GameWildsFights.plan_for(sb.d, lm, str(b["triggers"][0]))
	if plan.is_empty():
		return false
	plan["ambush"] = false
	sb.armed[str(lm["id"])] = maxf(1.0, float(b["range"]))
	sb.log.append({"kind": "site", "text": text})
	return sb.begin_landmark_fight(lm, plan)


## One of those living at a landmark whom the heir has walked right up to ({} for none): they do not stand and be looked at.
static func dweller_met(sb: GameSandbox, lm: Dictionary) -> Dictionary:
	var close := GameSneak.scale(sb, float(GameSandbox.setting("contact_range")))   # (nearer still for a heir who sneaks)
	for a in GameWildsFights.dwellers(sb.d, lm, GameDay.hour(sb.d)):
		if sb.reaches_heir(a, close) and not GameCamp.shields(sb, a) and not GameFieldSpells.wards(sb.d, a):
			return a
	return {}


## The hostile creature beside the heir that Use would attack, as `name_at` names it, or {}. (One that can be tamed is left to Use's taming
## below, and in a house founded peaceful a door comes first: nothing there presses the heir.)
static func beside(sb: GameSandbox) -> Dictionary:
	if sb.d.battle != null or sb.d.state != "life":
		return {}
	if sb.space != "world":
		if _something_to_use(sb):
			return {}
		for a in sb.denizens:
			if str(a["mode"]) != "dead" and bool(GameBehaviour.params(str(a["id"]))["hostile"]) and _reached(sb, a) and not (GameUnderworld.here(sb) and GameMount.tameable(str(a["id"]))):
				return _named_below(sb, a)
		return {}
	if GameCreative.peaceful(sb.d):
		if sb.door_here() != "":
			return {}
		for lm in GameWildsSites.within(sb.d, sb.heir_point().x, sb.heir_point().y, 8.0):   # (elsewhere these fight when walked up to: `dweller_met`)
			var met := dweller_met(sb, lm)
			if not met.is_empty():
				return {"kind": "creature", "name": str(GameCombat.creature_def(str(met["id"])).get("name", met["id"])), "id": str(met["id"]), "uid": met["uid"], "site": str(lm["id"])}
	for a in sb.creatures:
		var p := GameBehaviour.params(str(a["id"]))
		if str(a["mode"]) != "dead" and bool(p["hostile"]) and sb.reaches_heir(a, float(GameSandbox.setting("contact_range"))):
			return {"kind": "creature", "name": str(GameCombat.creature_def(str(a["id"])).get("name", a["id"])), "id": str(a["id"]), "uid": a["uid"]}
	return {}


## Whether Use has something else to do below, which it does whoever is near: a way out the heir stands on (a stair, the way in, a way of
## the underworld), a chest, a captive, a trap to disarm, somebody to speak to.
static func _something_to_use(sb: GameSandbox) -> bool:
	if GameUnderworld.here(sb):
		return not GameUnderworld.usable(sb).is_empty()
	if GameDelve.in_mine(sb):
		return (sb.delve_y == 0 and sb.heir == sb.delve_at) or not GameDelve.chest_near(sb).is_empty()
	if sb.heir == GameInterior.entry():
		return true
	return GameDungeons.is_dungeon(sb.space) and (GameDungeonFloors.hint(sb.space, sb.heir) != "" or not GameDungeons.thing_near(sb.space, sb.heir.x, sb.heir.y, sb.d).is_empty() \
		or not GameDungeons.disarm_target(sb.d, sb.space, sb.heir.x, sb.heir.y).is_empty())


## A tick of going after something (GameSandbox.step). Whether the fight began.
static func tick(sb: GameSandbox) -> bool:
	if sb.prey.is_empty():
		return false
	var prey := sb.prey
	var named: Dictionary = prey["named"]
	var a := _find(sb, named)
	if a.is_empty() or sb.tick >= int(prey["until"]):
		sb.cancel_walk()
		sb.log.append({"kind": "fight", "text": _say(sb, "attack_gone" if a.is_empty() else "attack_lost", named)})
		return false
	if _reached(sb, a):
		return bool(_strike(sb, named, a)["fight"])
	var to := _tile(a)
	if sb.route.is_empty() or (to != prey["to"] and sb.tick % 2 == 0):   # it has moved, or the way was blocked: a new way
		var why := _go(sb, a)
		if why != "":
			sb.cancel_walk()
			sb.log.append({"kind": "fight", "text": _say(sb, why, named)})
			return false
		prey["to"] = to
		sb.prey = prey   # (a new route forgets what was hunted)
	return false
