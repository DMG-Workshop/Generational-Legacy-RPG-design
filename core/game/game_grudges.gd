## Heirs passed over (roadmap item 27). When the player chooses an heir on the succession screen, the children not chosen
## may hold it against the house: each is kept in `GameDynasty.rivals` with a grudge, stronger the more they outshone the
## one chosen. For `rival_gens` generations a rival may make trouble as the years pass: take gold, spoil a potion or
## waylay the heir. A grudge is let go by making peace for gold (the hall's Grudges list).
##
## It reaches the game only through `note_passed_over`, which the succession screen calls, so the autopilot and the
## tests, which choose an heir with GameDynasty.choose_heir alone, never have a rival and never meet one. Every roll is
## on dice keyed on the dynasty seed, the rival and the year (never the dynasty's own), and a house with no rival
## returns before any of it. The rivals are saved only once there is one. Data and text: data/game/family_hall.json.
class_name GameGrudges
extends RefCounted


## Whether a candidate is a child of the house, not an adopted companion or a distant cousin: only a child can resent being passed over.
static func is_child(c: GameHeir) -> bool:
	if c.companion_id != "":
		return false
	return c.parent_names.is_empty() or not str(c.parent_names[0]).begins_with("(")


## The yearly chance a rival makes trouble, from how far they outshone `rival_to_beat` (a GameHall.score): `grudge_base` at
## least, more for each point of gap, never above `grudge_max`.
static func grudge_for(c: GameHeir, rival_to_beat: float) -> float:
	var gap := maxf(0.0, GameHall.score(c) - rival_to_beat)
	return clampf(GameHall.setting("grudge_base") + GameHall.setting("grudge_gap_scale") * gap, 0.0, GameHall.setting("grudge_max"))


static func risk_text(c: GameHeir, best_other_score: float) -> String:
	var g := grudge_for(c, best_other_score)
	var top := GameHall.setting("grudge_max")
	if g < GameHall.setting("grudge_base") + (top - GameHall.setting("grudge_base")) * 0.34:
		return GameHall.text("risk_low")
	if g < GameHall.setting("grudge_base") + (top - GameHall.setting("grudge_base")) * 0.67:
		return GameHall.text("risk_mid")
	return GameHall.text("risk_high")


## The player has chosen candidate `chosen`: every other child of the house is passed over and kept as a rival (at most `rival_max`,
## the most aggrieved first, and the ones from generations past `rival_gens` ago are let go). Call before GameDynasty.choose_heir.
static func note_passed_over(d: GameDynasty, chosen: int) -> Array:
	var out: Array = []
	if d.state != "succession" or chosen < 0 or chosen >= d.candidates.size():
		return out
	var kept := GameHall.score(d.candidates[chosen])
	var fresh: Array = []
	for i in d.candidates.size():
		var c: GameHeir = d.candidates[i]
		if i == chosen or not is_child(c):
			continue
		fresh.append({"name": c.full_name(), "race_id": c.race_id, "class_id": c.class_id, "gen": d.gen + 1, "grudge": snappedf(grudge_for(c, kept), 0.001)})
	var all: Array = active(d, d.gen + 1)
	all.append_array(fresh)
	all.sort_custom(func(a, b): return float(a["grudge"]) > float(b["grudge"]))
	d.rivals = all.slice(0, int(GameHall.setting("rival_max")))
	for r in fresh:
		if d.rivals.has(r):
			out.append(GameHall.text("passed_over", {"name": r["name"]}))
	for line in out:
		d._say(line)
	return out


## The rivals whose grudge is still held at generation `gen`: those passed over fewer than `rival_gens` generations ago.
static func active(d: GameDynasty, gen: int = -1) -> Array:
	var now := d.gen if gen < 0 else gen
	var out: Array = []
	for r in d.rivals:
		if now - int(r["gen"]) < int(GameHall.setting("rival_gens")):
			out.append(r)
	return out


## Time passes: for each whole year the world clock crossed, each rival who still holds a grudge may make trouble (once a year
## each, and at most `trouble_cap_per_call` in one call). `year_end` is the world's year now (a parameter so a test can set it).
## Returns at once with no dice for a house with no rival.
static func on_years(d: GameDynasty, years: float, msgs: Array, year_end: float = -1.0) -> void:
	if d.rivals.is_empty() or years <= 0.0 or d.state != "life" or d.heir == null:
		return
	var end := d.world.year if year_end < 0.0 else year_end
	var done := 0
	for y in range(int(floor(end - years)) + 1, int(floor(end)) + 1):
		for r in active(d):
			if done >= int(GameHall.setting("trouble_cap_per_call")):
				return
			var dice := RandomNumberGenerator.new()
			dice.seed = hash([d.seed_value, "rival", str(r["name"]), y])
			if dice.randf() >= float(r["grudge"]):
				continue
			var line := _trouble(d, r, dice)
			if line != "":
				msgs.append(line)
				d._say(line)
				done += 1


## One piece of trouble from `r`, picked by weight from what the heir has to lose; "" when there is nothing to take.
static func _trouble(d: GameDynasty, r: Dictionary, dice: RandomNumberGenerator) -> String:
	var kinds: Array = []
	var total := 0.0
	for k in GameHall.data()["trouble"]:
		if _can_take(d, k):
			kinds.append(k)
			total += float(k["weight"])
	if kinds.is_empty():
		return ""
	var roll := dice.randf() * total
	var pick: Dictionary = kinds[kinds.size() - 1]
	for k in kinds:
		roll -= float(k["weight"])
		if roll < 0.0:
			pick = k
			break
	var h := d.heir
	var n := 0
	match str(pick["takes"]):
		"gold":
			n = mini(h.gold, maxi(int(pick["min"]), int(float(h.gold) * float(pick["share"]))))
			h.gold -= n
		"potion":
			n = 1
			h.potions -= 1
		"hp":
			n = mini(h.hp - 1, maxi(int(pick["min"]), int(float(h.max_hp()) * float(pick["share"]))))
			h.hp -= n
	return GameHall.text("trouble_" + str(pick["id"]), {"name": r["name"], "n": GameText.num(n), "heir": h.name})


static func _can_take(d: GameDynasty, k: Dictionary) -> bool:
	match str(k["takes"]):
		"gold":
			return d.heir.gold > 0
		"potion":
			return d.heir.potions > 0
		"hp":
			return d.heir.hp > 1
	return false


## What making peace with rival `i` costs now: a share of the heir's gold, at least `peace_cost_min`.
static func peace_cost(d: GameDynasty) -> int:
	return maxi(int(GameHall.setting("peace_cost_min")), int(float(d.heir.gold) * GameHall.setting("peace_cost_share")))


## Why peace cannot be made with rival `i` now, "" when it can.
static func peace_error(d: GameDynasty, i: int) -> String:
	if i < 0 or i >= d.rivals.size():
		return GameHall.text("peace_none")
	if d.heir.gold < peace_cost(d):
		return GameHall.text("peace_cannot", {"gold": GameText.num(peace_cost(d))})
	return ""


## Pays to let a grudge go. Returns {ok, message}.
static func make_peace(d: GameDynasty, i: int) -> Dictionary:
	var why := peace_error(d, i)
	if why != "":
		return {"ok": false, "message": why}
	var name := str(d.rivals[i]["name"])
	d.heir.gold -= peace_cost(d)
	d.rivals.remove_at(i)
	var line := GameHall.text("peace_made", {"heir": d.heir.name, "name": name})
	d._say(line)
	return {"ok": true, "message": line}


## The saved rivals made safe: only well-formed entries, at most `rival_max`, a grudge within 0 to grudge_max.
static func load_list(v: Variant) -> Array:
	var out: Array = []
	if typeof(v) != TYPE_ARRAY:
		return out
	for r in v:
		if typeof(r) != TYPE_DICTIONARY or typeof(r.get("name")) != TYPE_STRING:
			continue
		var g: Variant = r.get("grudge", 0.0)
		var gen: Variant = r.get("gen", 1)
		if typeof(g) not in [TYPE_INT, TYPE_FLOAT] or typeof(gen) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(g)) or not is_finite(float(gen)):
			continue
		out.append({"name": str(r["name"]), "race_id": str(r.get("race_id", "human")), "class_id": str(r.get("class_id", "warrior")),
			"gen": maxi(1, int(gen)), "grudge": clampf(float(g), 0.0, GameHall.setting("grudge_max"))})
		if out.size() >= int(GameHall.setting("rival_max")):
			break
	return out
