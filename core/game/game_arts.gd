## Legacy Arts (roadmap item 99; data/combat/surfaces.json `arts`). An heir of `min_level` may master a feat they know into an Art of
## the house, named for them, choosing the ground it leaves (a surface, GameSurfaces, or none). Later heirs learn the Art's feat as
## they take over, and any heir may improve an Art a rank at a time: each rank strikes harder. In battle an Art is the feat dressed
## (`dress`, asked by GameBattle.unit_feat): its name, its strength and its surface. The house's Arts are GameDynasty.saga `arts`;
## the heir's are copied onto GameHeir.arts (runtime, never saved) by `sync`, so a heir with none fights exactly as before.
class_name GameArts
extends RefCounted


static func cfg() -> Dictionary:
	return GameSurfaces.data()["arts"]


static func text(key: String, vals: Dictionary = {}) -> String:
	return GameSurfaces.text(key, vals)


static func arts(d: GameDynasty) -> Array:
	var v: Variant = d.saga.get("arts", [])
	return v if typeof(v) == TYPE_ARRAY else []


## Copies the house's Arts onto the living heir (runtime): {feat id: {name, rank, surface}}.
static func sync(d: GameDynasty) -> void:
	if d.heir == null:
		return
	var out := {}
	for a in arts(d):
		out[str(a["feat"])] = {"name": str(a["name"]), "rank": int(a["rank"]), "surface": str(a["surface"])}
	d.heir.arts = out
	d.heir.ageing = typeof(d.saga.get("ageing")) == TYPE_BOOL and bool(d.saga["ageing"])   # the ageing curve and weapon mastery ride along (GameMartial)
	d.heir.mastery = GameMartial.mastery(d).duplicate()
	GameBeasts.sync(d)   # and a bonded familiar's boon


## The feat as the heir's Art makes it, or the feat unchanged.
static func dress(u: GameHeir, id: String, ab: Dictionary) -> Dictionary:
	if u.arts.is_empty() or not u.arts.has(id):
		return ab
	var a: Dictionary = u.arts[id]
	var out := ab.duplicate(true)
	out["name"] = a["name"]
	if float(out.get("mult", 0.0)) > 0.0:
		out["mult"] = float(out["mult"]) * (1.0 + float(cfg()["power_per_rank"]) * float(a["rank"]))
	if str(a["surface"]) != "":
		out["surface"] = a["surface"]
	return out


## Why the heir cannot master `feat` now, "" when they can.
static func invent_error(d: GameDynasty, feat: String) -> String:
	var h := d.heir
	if d.state != "life" or h == null or d.battle != null:
		return GameSaga.text("busy")
	if h.level < int(cfg()["min_level"]):
		return text("art_level", {"level": GameText.num(int(cfg()["min_level"]))})
	if feat not in h.known_feats:
		return GameSaga.text("busy")
	for a in arts(d):
		if int(a["gen"]) == d.gen:
			return text("art_one", {"heir": h.name})
		if str(a["feat"]) == feat:
			return text("art_known")
	if arts(d).size() >= int(cfg()["max_arts"]):
		return text("art_full")
	if h.gold < int(cfg()["invent_gold"]):
		return text("art_gold", {"gold": GameText.num(int(cfg()["invent_gold"]))})
	return ""


static func invent(d: GameDynasty, feat: String, surface: String = "") -> Dictionary:
	var why := invent_error(d, feat)
	if why != "":
		return {"ok": false, "message": why}
	if surface not in cfg()["surfaces"]:
		surface = ""
	var h := d.heir
	h.gold -= int(cfg()["invent_gold"])
	var name := text("art_name", {"heir": h.name, "feat": GameFeats.feat_name(feat)})
	if typeof(d.saga.get("arts")) != TYPE_ARRAY:
		d.saga["arts"] = []
	(d.saga["arts"] as Array).append({"feat": feat, "name": name, "inventor": h.name, "gen": d.gen, "rank": 1, "surface": surface})
	sync(d)
	var line := text("art_invented", {"heir": h.name, "feat": GameFeats.feat_name(feat), "name": name})
	d._say(line)
	return {"ok": true, "message": line}


static func improve_cost(a: Dictionary) -> int:
	return int(cfg()["improve_gold"]) * int(a["rank"])


static func improve_error(d: GameDynasty, i: int) -> String:
	var list := arts(d)
	if i < 0 or i >= list.size() or d.state != "life" or d.battle != null:
		return GameSaga.text("busy")
	var a: Dictionary = list[i]
	if int(a["rank"]) >= int(cfg()["max_rank"]):
		return text("art_max", {"name": a["name"]})
	if d.heir.gold < improve_cost(a):
		return text("art_gold", {"gold": GameText.num(improve_cost(a))})
	return ""


static func improve(d: GameDynasty, i: int) -> Dictionary:
	var why := improve_error(d, i)
	if why != "":
		return {"ok": false, "message": why}
	var a: Dictionary = arts(d)[i]
	d.heir.gold -= improve_cost(a)
	a["rank"] = int(a["rank"]) + 1
	sync(d)
	var line := text("art_improved", {"heir": d.heir.name, "name": a["name"], "rank": GameText.num(int(a["rank"]))})
	d._say(line)
	return {"ok": true, "message": line}


static func lines(d: GameDynasty) -> Array:
	var out: Array = []
	for a in arts(d):
		var s := str(a["surface"])
		out.append(text("art_line", {"name": a["name"], "rank": GameText.num(int(a["rank"])), "inventor": a["inventor"], "gen": GameText.num(int(a["gen"])),
			"surface": text("art_surface", {"surface": GameSurfaces.surface(s)["name"]}) if s != "" else ""}))
	return out


## The new heir takes over: they learn the house's Arts they may use.
static func on_succession(d: GameDynasty, c: GameHeir, msgs: Array) -> void:
	for a in arts(d):
		var f := str(a["feat"])
		if f not in c.known_feats and GameFeats.class_may(c.class_id, f):
			c.known_feats.append(f)
			msgs.append(text("art_learned", {"heir": c.name, "name": a["name"]}))
	sync(d)


static func load_into(v: Dictionary, out: Dictionary) -> void:
	if typeof(v.get("arts")) != TYPE_ARRAY:
		return
	var list: Array = []
	for a in v["arts"]:
		if typeof(a) != TYPE_DICTIONARY or GameFeats.def(str(a.get("feat", ""))).is_empty() or typeof(a.get("name")) != TYPE_STRING:
			continue
		var s := str(a.get("surface", ""))
		list.append({"feat": str(a["feat"]), "name": str(a["name"]), "inventor": str(a.get("inventor", "")), "gen": GameSaga._i(a.get("gen"), 1),
			"rank": clampi(GameSaga._i(a.get("rank"), 1), 1, int(cfg()["max_rank"])), "surface": s if s in cfg()["surfaces"] else ""})
	if not list.is_empty():
		out["arts"] = list.slice(0, int(cfg()["max_arts"]))
