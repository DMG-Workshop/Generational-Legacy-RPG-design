## Weddings and births as scenes (roadmap item 26). The marriage itself is GameDynasty.found_family, unchanged: it picks the
## spouse, rolls the children and costs nothing. Afterwards the family screen offers a short, optional moment: how the wedding
## is kept (a feast, vows at the shrine, a quiet vow), then one choice for each child born (teach them, shelter them from a
## curse, or let them grow), with the traits the child inherits shown and which parent they came from.
##
## A choice only works on what was already rolled, and its own chance is a roll on dice keyed on the dynasty seed, the child
## and the scene (never the dynasty's), so the dynasty's dice play exactly as if the scenes did not exist. The autopilot,
## the tests and the replays call found_family and never open a scene. Nothing is saved but its result: the child's traits.
## Rules and text: data/game/family_hall.json.
class_name GameFamilyScenes
extends RefCounted


## The wedding's choices, each {id, label, blurb, cost, why_not}: the gold it takes now and, when it cannot be had, why not.
static func wedding_options(d: GameDynasty) -> Array:
	var out: Array = []
	for o in GameHall.data()["wedding"]:
		var cost := wedding_cost(d, str(o["id"]))
		out.append({"id": str(o["id"]), "label": str(o["label"]), "blurb": str(o["blurb"]), "cost": cost,
			"why_not": GameHall.text("too_poor", {"gold": GameText.num(cost)}) if d.heir.gold < cost else ""})
	return out


static func wedding_cost(d: GameDynasty, id: String) -> int:
	var o := _find(GameHall.data()["wedding"], id)
	var kind := str(o.get("cost", ""))
	if kind == "":
		return 0
	return maxi(int(GameHall.setting(kind + "_cost_min")), int(float(d.heir.gold) * GameHall.setting(kind + "_cost_share")))


## Keeps the wedding: takes the gold and works the choice's effect on every child of the heir. Returns {ok, lines}.
static func keep_wedding(d: GameDynasty, id: String) -> Dictionary:
	var o := _find(GameHall.data()["wedding"], id)
	if o.is_empty() or d.heir == null or d.heir.spouse == null or d.heir.has_meta("wedding_kept"):
		return {"ok": false, "lines": []}
	var cost := wedding_cost(d, id)
	if d.heir.gold < cost:
		return {"ok": false, "lines": [GameHall.text("too_poor", {"gold": GameText.num(cost)})]}
	d.heir.gold -= cost
	d.heir.set_meta("wedding_kept", true)   # runtime only: a scene is kept once
	var lines: Array = [GameHall.text("result_" + id, {"n": GameText.num(cost)})]
	d._say(GameHall.text("journal_wedding", {"heir": d.heir.name, "label": str(o["label"]).to_lower()}))
	for c in d.heir.children:
		lines.append_array(_apply(d, c, o, "wedding"))
	return {"ok": true, "lines": lines}


## The coronation of a crowned house's heir (GameCrown.raise; ui/play/coronation_scene.gd): {title, caption, lines, cast}, the heir first and
## those who stand by the throne after: the spouse and the grown children at home. {} for a house with no crown. It changes nothing.
static func coronation(d: GameDynasty) -> Dictionary:
	if d.heir == null or not GameCrown.crowned(d):
		return {}
	var kin: Array = [d.heir.spouse] if d.heir.spouse != null else []
	kin += GameFamilyDrama.at_home(d).filter(func(c): return GameFamilyDrama.is_grown(d, c)).slice(0, 5)
	var vals := {"heir": d.heir.name, "name": GameCrown.name_of(d), "capital": GameCrown.town_name(d, GameCrown.capital(d)), "law": GameCrown.law(d)["name"], "names": GameSkillTree._and_list(kin.map(func(u): return u.name))}
	var lines: Array = [GameCrown.text("scene_line", vals)]
	if not kin.is_empty():
		lines.append(GameCrown.text("scene_kin_one" if kin.size() == 1 else "scene_kin", vals))
	lines.append(GameCrown.text("scene_law", vals))
	return {"title": GameCrown.text("scene_title", vals), "caption": GameCrown.text("scene_caption", vals), "lines": lines, "cast": [d.heir] + kin}


## One child's choices, each {id, label, blurb}: only those the child can use (a hidden trait to wake, a curse to quiet).
static func child_options(c: GameHeir) -> Array:
	var out: Array = []
	for o in GameHall.data()["child"]:
		var needs := str(o.get("needs", ""))
		if needs == "dormant" and wakeable(c).is_empty():
			continue
		if needs == "curse" and curses(c).is_empty():
			continue
		out.append({"id": str(o["id"]), "label": str(o["label"]), "blurb": str(o["blurb"])})
	return out


## Works a choice for one child. Returns {ok, lines}.
static func choose_for_child(d: GameDynasty, c: GameHeir, id: String) -> Dictionary:
	var o := _find(GameHall.data()["child"], id)
	if o.is_empty() or c not in d.heir.children or c.has_meta("scene_done") or not child_options(c).any(func(x): return x["id"] == id):
		return {"ok": false, "lines": []}
	c.set_meta("scene_done", true)   # runtime only: a child's moment is had once
	return {"ok": true, "lines": _apply(d, c, o, "child")}


## The traits a child has and where each came from: [{id, name, hidden, line}]. A trait neither parent carries is "new in the blood".
static func child_traits(parent: GameHeir, c: GameHeir) -> Array:
	var out: Array = []
	for id in c.traits:
		out.append(_trait_row(parent, c, id, false))
	for id in c.dormant:
		out.append(_trait_row(parent, c, id, true))
	return out


static func _trait_row(parent: GameHeir, c: GameHeir, id: String, hidden: bool) -> Dictionary:
	var who: Array = []
	for p in [parent, parent.spouse]:
		if p != null and (id in p.traits or id in p.dormant):
			who.append(p.name)
	var name := GameData.trait_name(id)
	var line: String
	if who.is_empty():
		line = GameHall.text("trait_new", {"name": name})
	else:
		line = GameHall.text("trait_hidden" if hidden else "trait_shown", {"name": name, "who": " and ".join(who)})
	return {"id": id, "name": name, "hidden": hidden, "line": line}


## The hidden traits that could wake in this child: not already shown, not at odds with one that is, with room under the cap.
static func wakeable(c: GameHeir) -> Array:
	var out: Array = []
	if c.traits.size() >= int(GameData.bal("max_expressed_traits")):
		return out
	for id in c.dormant:
		if id in c.traits:
			continue
		var conflicts: Array = GameData.trait_def(id).get("conflicts", [])
		var clash := false
		for t in c.traits:
			if t in conflicts or id in GameData.trait_def(t).get("conflicts", []):
				clash = true
		if not clash:
			out.append(id)
	return out


## The curses the child shows.
static func curses(c: GameHeir) -> Array:
	return c.traits.filter(func(t): return str(GameData.trait_def(t).get("category", "")) == "curse")


static func _find(list: Array, id: String) -> Dictionary:
	for o in list:
		if str(o.get("id", "")) == id:
			return o
	return {}


## An effect on one child, rolled on its own keyed dice. Returns the lines to tell.
static func _apply(d: GameDynasty, c: GameHeir, o: Dictionary, scene: String) -> Array:
	var effect := str(o.get("effect", "none"))
	var lines: Array = []
	if effect == "none":
		if scene == "child":
			lines.append(GameHall.text("no_change", {"name": c.name}))
		return lines
	var dice := RandomNumberGenerator.new()
	dice.seed = hash([d.seed_value, "family_scene", scene, str(o["id"]), c.id])
	var chance := GameHall.setting(str(o["chance"]))
	var pool: Array = wakeable(c) if effect == "awaken" else curses(c)
	if pool.is_empty() or dice.randf() >= chance:
		if scene == "child":
			lines.append(GameHall.text("no_change", {"name": c.name}))
		return lines
	var id: String = pool[dice.randi() % pool.size()]
	if effect == "awaken":
		c.traits.append(id)
		c.dormant.erase(id)
		lines.append(GameHall.text("awoke", {"name": c.name, "trait": GameData.trait_name(id)}))
	else:
		c.traits.erase(id)
		if id not in c.dormant:
			c.dormant.append(id)
		lines.append(GameHall.text("calmed", {"name": c.name, "trait": GameData.trait_name(id)}))
	c.lifespan = c.compute_lifespan()
	for line in lines:
		d._say(line)
	return lines
