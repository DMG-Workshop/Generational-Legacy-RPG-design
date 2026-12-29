## The heir sets on a monster of the open world (core, no UI): by a double click, the thing menu's Attack, a tap, or Use beside one. Whatever the
## creature is doing (idling, running, held by a town's guards, prowling at a ruin), in reach of it the ordinary fight begins; further off the
## heir goes after it (`GameSandbox.prey`, followed by `tick` as it moves) until they reach it, another walk is chosen, it is gone, or
## `attack_seconds` have passed. What is attacked is what `GameSandbox.name_at` named:
##   a creature of `GameSandbox.creatures` (`uid`): GameSandbox.begin_fight, the fight that contact starts;
##   one living at a landmark (`site`): that landmark's own fight (GameSandbox.begin_landmark_fight), never an ambush, for the heir saw them;
##   a raider (kind "raider"): they are fought all together, by their event's own choice, so reaching one opens the event at once.
## A house founded peaceful is never set on, but may set on something itself. Runtime only; draws no dice before the fight does.
class_name GameAttack
extends RefCounted

const KINDS := ["creature", "raider"]


static func can(named: Dictionary) -> bool:
	return str(named.get("kind", "")) in KINDS and named.has("uid")


## Where the thing named is now: {x, z}, or {} when it is gone.
static func _find(sb: GameSandbox, named: Dictionary) -> Dictionary:
	var among: Array = sb.creatures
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
	if not can(named) or sb.d.battle != null or sb.d.state != "life" or sb.space != "world" or sb.storey() > 0:
		return {"ok": false, "text": sb._text("attack_not_here"), "fight": false}
	var a := _find(sb, named)
	if a.is_empty():
		return {"ok": false, "text": _say(sb, "attack_gone", named), "fight": false}
	if sb.reaches_heir(a, float(GameSandbox.setting("contact_range"))):
		return _strike(sb, named, a)
	var why := _go(sb, a)
	if why != "":
		return {"ok": false, "text": _say(sb, why, named), "fight": false}
	sb.prey = {"named": named, "to": _tile(a), "until": sb.tick + int(float(GameSandbox.setting("attack_seconds")) / float(GameSandbox.setting("tick_seconds")))}
	return {"ok": true, "text": _say(sb, "attack_after", named), "fight": false}


static func _tile(a: Dictionary) -> Vector2i:
	return Vector2i(floori(float(a["x"])), floori(float(a["z"])))


## Plans the way to a creature, or to a tile beside it when its own cannot be stood on. "" or the text that says why there is none.
static func _go(sb: GameSandbox, a: Dictionary) -> String:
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
	else:
		on = sb.begin_fight(sb.creatures.find(a), text)
	return {"ok": on, "text": text, "fight": on}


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


## The hostile creature beside the heir that Use would attack, as `name_at` names it, or {}.
static func beside(sb: GameSandbox) -> Dictionary:
	if GameCreative.peaceful(sb.d):
		return {}
	for a in sb.creatures:
		var p := GameBehaviour.params(str(a["id"]))
		if str(a["mode"]) != "dead" and bool(p["hostile"]) and sb.reaches_heir(a, float(GameSandbox.setting("contact_range"))):
			return {"kind": "creature", "name": str(GameCombat.creature_def(str(a["id"])).get("name", a["id"])), "id": str(a["id"]), "uid": a["uid"]}
	return {}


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
	if sb.reaches_heir(a, float(GameSandbox.setting("contact_range"))):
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
