## Marriage politics (roadmap item 70; data/dynasty/bloodline.json). Some of the mates GameDynasty.mate_candidates offers come
## from a house: a family of one of the factions, or one of the rival houses (GameRivals). Which, and whether that family is in
## debt, is a pure function of the seed, the heir and the candidate's place in the list, so the list itself is unchanged.
## Marrying one (the mate panel calls `note_match` after GameDynasty.found_family) binds the houses: a faction's standing rises
## for a few generations (GameFactions.reasons asks `faction_points`), a rival house sets the feud aside and pays a dowry, and a
## family in debt brings its debt (GameDebts). The autopilot marries the old random spouse and never meets any of it.
class_name GameMatches
extends RefCounted


## The house mate candidate `i` comes from: {} for none, else {kind: "faction"|"rival", id, name, debt}. Pure.
static func house_of(d: GameDynasty, i: int) -> Dictionary:
	if d.heir == null:
		return {}
	var r := GameBloodline.dice(d, ["match", d.heir.id, d.gen, i])
	if r.randf() >= float(GameBloodline.setting("match_house_chance")) + GameEstate.prestige(d):   # decor's prestige (exactly 0 with none)
		return {}
	var debt := 0
	if r.randf() < float(GameBloodline.setting("match_debt_chance")):
		debt = GameBloodline.span(r, "match_debt_gold")
	var rivals := GameRivals.ids()
	if not rivals.is_empty() and r.randf() < float(GameBloodline.setting("match_rival_share")):
		var id := str(rivals[r.randi() % rivals.size()])
		return {"kind": "rival", "id": id, "name": GameRivals.house_name(d, id), "debt": debt, "dowry": GameBloodline.span(r, "dowry_gold")}
	var facs := GameFactions.ids()
	facs.sort()
	if facs.is_empty():
		return {}
	var f := str(facs[r.randi() % facs.size()])
	return {"kind": "faction", "id": f, "name": GameFactions.name_of(f), "debt": debt, "dowry": 0}


## The words the mate list shows under a candidate from a house ("" for none).
static func house_line(d: GameDynasty, i: int) -> String:
	var h := house_of(d, i)
	if h.is_empty():
		return ""
	var s := GameBloodline.text("match_faction", {"faction": h["name"]}) if h["kind"] == "faction" else GameBloodline.text("match_rival", {"house": h["name"]})
	if int(h["debt"]) > 0:
		s += "; " + GameBloodline.text("match_debt")
	return s


## The heir has just married candidate `i` (call after found_family): binds the houses. Returns the lines told.
static func note_match(d: GameDynasty, i: int) -> Array:
	var out: Array = []
	var h := house_of(d, i)
	if h.is_empty() or d.heir == null or d.heir.spouse == null:
		return out
	var peace := GameFamilyDrama.on_tie(d, str(h["id"])) if h["kind"] == "rival" else ""   # a feud with that house is over
	if peace != "":
		out.append(peace)
	add_tie(d, str(h["kind"]), str(h["id"]))
	if h["kind"] == "faction":
		out.append(GameBloodline.text("match_made_faction", {"faction": h["name"], "points": GameText.num(int(GameBloodline.setting("match_faction_points")))}))
	else:
		d.heir.gold += int(h["dowry"])
		out.append(GameBloodline.text("match_made_rival", {"house": h["name"], "gold": GameText.num(int(h["dowry"]))}))
	if int(h["debt"]) > 0:
		GameDebts.add_debt(d, int(h["debt"]))
		out.append(GameBloodline.text("match_made_debt", {"gold": GameText.num(int(h["debt"]))}))
	for line in out:
		d._say(line)
	return out


## Remembers a marriage into a house, or (`broken`) a promise of one broken with a faction's family.
static func add_tie(d: GameDynasty, kind: String, id: String, broken: bool = false) -> void:
	var ties := GameBloodline.list(d, "ties")
	var t := {"kind": kind, "id": id, "gen": d.gen}
	if broken:
		t["broken"] = true
	ties.append(t)
	while ties.size() > int(GameBloodline.setting("ties_max")):
		ties.pop_front()


## What the marriages add to a faction's standing: full for a tie made this generation, fading to nothing over
## `match_memory_gens` generations.
static func faction_points(d: GameDynasty, faction_id: String) -> float:
	var p := 0.0
	for t in d.bloodline.get("ties", []):
		if str(t.get("kind", "")) == "faction" and str(t.get("id", "")) == faction_id:
			p += _weight(d, t) * float(GameBloodline.setting("match_faction_points")) * (-1.0 if t.get("broken", false) else 1.0)
	return p


static func _weight(d: GameDynasty, t: Dictionary) -> float:
	var ago := d.gen - int(t.get("gen", d.gen))
	var mem := float(GameBloodline.setting("match_memory_gens"))
	return clampf(1.0 - float(ago) / mem, 0.0, 1.0)


## Whether rival house `id` is bound to this one by a marriage still remembered.
static func is_kin_house(d: GameDynasty, id: String) -> bool:
	for t in d.bloodline.get("ties", []):
		if str(t.get("kind", "")) == "rival" and str(t.get("id", "")) == id and _weight(d, t) > 0.0:
			return true
	return false


## The ties as lines for the panel, newest first.
static func lines(d: GameDynasty) -> Array:
	var out: Array = []
	var ties: Array = d.bloodline.get("ties", [])
	for i in range(ties.size() - 1, -1, -1):
		var t: Dictionary = ties[i]
		var gen := GameText.num(int(t["gen"]))
		if str(t["kind"]) == "faction":
			var pts := int(round(_weight(d, t) * float(GameBloodline.setting("match_faction_points"))))
			if t.get("broken", false):
				if pts > 0:
					out.append(GameFamilyDrama.text("tie_broken", {"faction": GameFactions.name_of(str(t["id"])), "gen": gen, "points": GameText.signed(-pts)}))
			elif pts > 0:
				out.append(GameBloodline.text("tie_faction", {"faction": GameFactions.name_of(str(t["id"])), "gen": gen, "points": GameText.num(pts)}))
			else:
				out.append(GameBloodline.text("tie_faded", {"faction": GameFactions.name_of(str(t["id"])), "gen": gen}))
		else:
			out.append(GameBloodline.text("tie_rival", {"house": GameRivals.house_name(d, str(t["id"])), "gen": gen}))
	return out


static func load_into(v: Dictionary, out: Dictionary) -> void:
	var ties: Array = []
	if typeof(v.get("ties")) == TYPE_ARRAY:
		for t in v["ties"]:
			if typeof(t) != TYPE_DICTIONARY:
				continue
			var kind := str(t.get("kind", ""))
			var id := str(t.get("id", ""))
			if (kind == "faction" and GameFactions.has(id)) or (kind == "rival" and id in GameRivals.ids()):
				ties.append({"kind": kind, "id": id, "gen": maxi(1, GameBloodline._int(t.get("gen"), 1))})
				if kind == "faction" and GameLoad.flag(t.get("broken")):
					ties.back()["broken"] = true
	if not ties.is_empty():
		out["ties"] = ties.slice(maxi(0, ties.size() - int(GameBloodline.setting("ties_max"))))
