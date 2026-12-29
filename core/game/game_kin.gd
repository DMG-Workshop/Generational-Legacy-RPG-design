## Kin (roadmap items 71-75; data/dynasty/bloodline.json): the people of the blood who are not the heir.
##   - Siblings (71): the children not chosen live on. As the succession screen names the heir (`note_siblings`, after
##     GameGrudges.note_passed_over) each is given a way, on dice keyed on the seed and the child: a helper sends gifts, a wanderer
##     leaves and may come home with something, and the rest stay rivals with their grudge (GameGrudges, unchanged).
##   - Hidden heirs (72): an heir may leave a child no one speaks of (rolled by the same call). Generations later the claimant
##     arrives; accepted, they stand among the next heirs to choose; denied, they hold a grudge.
##   - Fostering (73): the living heir takes in a child of no blood (`foster`): no bloodline traits, the family's training.
##   - Twins (74): some children are born twins, a pure function of the seed and the two children (`twin_of`); naming one heir
##     asks whether the other stays close (a twin who sends more) or leaves (a rival at the strongest grudge).
##   - Regency (75): an heir who dies young leaves young children, and a regent (the other parent, else a sibling) rules for a few
##     years holding the purse, keeping a cut and now and then the whole of it (`begin_regency`, called by the succession screen).
## Nothing here is reached by GameDynasty.choose_heir or the autopilot; every roll is on keyed dice.
class_name GameKin
extends RefCounted

const ROLES := ["helper", "twin", "wanderer", "returned"]

## The newest of the family's rules (GameDynasty.family_gen), which every new house gets: 1 twins share their blood, a death is grieved and
## a dead heir's gear is recorded; 2 the whole house defends against raids and rival houses may raid (GameRaids.RULES_GEN);
## 3 feuds, matches and what is between brothers and sisters (GameFamilyDrama.RULES_GEN).
const FAMILY_GEN := 3


## A saved family_gen made safe: anything else is 0, the rules the save was made with.
static func load_family_gen(v: Variant) -> int:
	return clampi(int(v), 0, FAMILY_GEN) if GameLoad.is_num(v) else 0


# ---------------------------------------------------------------- twins (74)

## Whether `c` was taken in rather than born to the house.
static func is_fostered(c: GameHeir) -> bool:
	return not c.parent_names.is_empty() and str(c.parent_names[0]).begins_with("(fostered")


## The twin pairs among `parent`'s children, in birth order: [[i, j]] of indices into parent.children. Pure.
static func twins(d: GameDynasty, parent: GameHeir) -> Array:
	return _pairs(d, parent.children) if parent != null else []


## The elder twin of `c`, a child about to be added to `parent`'s, or null when `c` is no one's younger twin.
static func born_twin_of(d: GameDynasty, parent: GameHeir, c: GameHeir) -> GameHeir:
	var kids: Array = parent.children + [c]
	for p in _pairs(d, kids):
		if p[1] == kids.size() - 1:
			return kids[p[0]]
	return null


static func _pairs(d: GameDynasty, kids: Array) -> Array:
	var out: Array = []
	var i := 0
	while i < kids.size() - 1:
		var a: GameHeir = kids[i]
		var b: GameHeir = kids[i + 1]
		if not is_fostered(a) and not is_fostered(b) and GameBloodline.dice(d, ["twin", a.id, b.id]).randf() < float(GameBloodline.setting("twin_chance")):
			out.append([i, i + 1])
			i += 2
		else:
			i += 1
	return out


## The twin of `c` among `parent`'s children, or null.
static func twin_of(d: GameDynasty, parent: GameHeir, c: GameHeir) -> GameHeir:
	if parent == null:
		return null
	for p in twins(d, parent):
		var a: GameHeir = parent.children[p[0]]
		var b: GameHeir = parent.children[p[1]]
		if a == c:
			return b
		if b == c:
			return a
	return null


## The words for a candidate during succession ("" when none apply): twin, claimant, fostered, a regent needed.
static func candidate_note(d: GameDynasty, i: int) -> String:
	if i < 0 or i >= d.candidates.size():
		return ""
	var c: GameHeir = d.candidates[i]
	var bits: Array = []
	var t := twin_of(d, d.heir, c)
	if t != null:
		bits.append(GameBloodline.text("twin_mark", {"name": t.name}))
	if GameFamilyDrama.favoured(d) == c:
		bits.append(GameFamilyDrama.text("named_mark", {"name": d.heir.name}))
	if (not c.parent_names.is_empty() and str(c.parent_names[0]).begins_with("(claimant")) or is_fostered(c):
		bits.append(str(c.parent_names[0]).trim_prefix("(").trim_suffix(")"))
	var r := regency_for(d, c)
	if not r.is_empty():
		bits.append(GameBloodline.text("regency_offer", {"heir": c.name, "regent": r["name"], "years": GameText.num(int(r["years"]))}))
	return "; ".join(bits)


# ---------------------------------------------------------------- siblings (71) and hidden heirs (72)

## The way `c`, a child of the house, takes when candidate `chosen` is named instead: promised (their own wedding is near), disputes or kept (GameHeirship: a promise that is honoured), twin or parted (as
## the player says of a twin: `bond`), against, helper, wanderer, or "" (they stay a rival, as GameGrudges makes them). Keyed dice, so it can be
## asked before the choice (GameCrown.trial) and comes out the same.
static func way(d: GameDynasty, chosen: int, c: GameHeir, bond: bool = true) -> String:
	var heir_c: GameHeir = d.candidates[chosen]
	var takes := GameFamilyDrama.takes_it(d, c, heir_c)   # what was between them (GameFamilyDrama; "" for a house without it)
	if takes == "promised":
		return takes
	if GameHeirship.disputes(d, c, heir_c):   # they stay and say so (GameHeirship): neither gone nor a friend yet
		return "disputes"
	if not GameHeirship.pledge_of(d, c).is_empty():   # they have the heir's word, and it is kept (GameHeirship.on_succession)
		return "kept"
	if c == twin_of(d, d.heir, heir_c):
		return "twin" if bond else "parted"
	if takes != "":
		return takes
	var r := GameBloodline.dice(d, ["sibling", c.id]).randf()
	if r < float(GameBloodline.setting("helper_chance")):
		return "helper"
	return "wanderer" if r < float(GameBloodline.setting("helper_chance")) + float(GameBloodline.setting("wanderer_chance")) else ""


## A passed-over relative (an entry of `d.rivals`) lets their grudge go and stands by the house (GameCrown: a town held back, and mended).
static func stand_by(d: GameDynasty, rival: Dictionary) -> void:
	_drop_rival(d, str(rival["name"]))
	var kin := GameBloodline.list(d, "kin")
	kin.append({"name": rival["name"], "race_id": rival["race_id"], "class_id": rival["class_id"], "gen": rival["gen"], "role": "helper"})
	while kin.size() > int(GameBloodline.setting("kin_max")):
		kin.pop_front()


## The succession screen has named candidate `chosen` (call after GameGrudges.note_passed_over, before choose_heir). Each other
## child of the house is given a way; a twin stays close when `bond` (else leaves at the strongest grudge). The dead heir may have
## left a hidden child. Returns the lines told.
static func note_siblings(d: GameDynasty, chosen: int, bond: bool = true) -> Array:
	var out: Array = []
	if d.state != "succession" or chosen < 0 or chosen >= d.candidates.size():
		return out
	var heir_c: GameHeir = d.candidates[chosen]
	var kin := GameBloodline.list(d, "kin")
	for i in d.candidates.size():
		var c: GameHeir = d.candidates[i]
		if i == chosen or not GameGrudges.is_child(c) or is_fostered(c):
			continue
		var role := way(d, chosen, c, bond)
		match role:
			"promised", "disputes", "kept":
				_drop_rival(d, c.full_name())
				continue
			"parted":
				_set_grudge(d, c.full_name(), GameHall.setting("grudge_max"))
				out.append(GameBloodline.text("twin_parted", {"name": c.name}))
				continue
			"against":
				_set_grudge(d, c.full_name(), GameHall.setting("grudge_max"))
				out.append(GameFamilyDrama.text("sibling_against", {"name": c.name, "heir": heir_c.name}))
				continue
			"twin":
				out.append(GameBloodline.text("twin_bonded", {"name": c.name, "heir": heir_c.name}))
			"helper":
				if GameFamilyDrama.takes_it(d, c, heir_c) == "helper":
					out.append(GameFamilyDrama.text("sibling_stands", {"name": c.name, "heir": heir_c.name}))
				else:
					out.append(GameBloodline.text("kin_becomes_helper", {"name": c.name}))
			"wanderer":
				out.append(GameBloodline.text("kin_becomes_wanderer", {"name": c.name}))
		if role == "":
			continue   # stays a rival, as GameGrudges made them
		_drop_rival(d, c.full_name())
		kin.append({"name": c.full_name(), "race_id": c.race_id, "class_id": c.class_id, "gen": d.gen + 1, "role": role})
	while kin.size() > int(GameBloodline.setting("kin_max")):
		kin.pop_front()
	_roll_hidden(d, out)
	GameBloodline.tidy(d)
	for line in out:
		d._say(line)
	return out


static func _drop_rival(d: GameDynasty, name: String) -> void:
	for i in range(d.rivals.size() - 1, -1, -1):
		if str(d.rivals[i]["name"]) == name:
			d.rivals.remove_at(i)


static func _set_grudge(d: GameDynasty, name: String, g: float) -> void:
	for r in d.rivals:
		if str(r["name"]) == name:
			r["grudge"] = g


## The dead heir (d.heir during succession) may have left a hidden child, who will come forward a few generations on.
static func _roll_hidden(d: GameDynasty, out: Array) -> void:
	var p := d.heir
	var r := GameBloodline.dice(d, ["hidden", p.id])
	if r.randf() >= float(GameBloodline.setting("hidden_chance")):
		return
	var hidden := GameBloodline.list(d, "hidden")
	if hidden.size() >= int(GameBloodline.setting("hidden_max")):
		return
	var ids := GameData.starting_ids(GameData.classes)
	hidden.append({"name": GameInheritance.random_name(r), "parent": p.name, "parent_id": p.id, "race_id": p.race_id,
		"class_id": str(ids[r.randi() % ids.size()]), "gen": d.gen, "appears": d.gen + GameBloodline.span(r, "hidden_after_gens"), "state": "waiting"})
	out.append(GameBloodline.text("hidden_rumour", {"name": p.name}))


## The claims waiting on the house's answer: [{index, line}] for the panel.
static func claims(d: GameDynasty) -> Array:
	var out: Array = []
	var hidden: Array = d.bloodline.get("hidden", [])
	for i in hidden.size():
		var h: Dictionary = hidden[i]
		if str(h["state"]) == "arrived":
			out.append({"index": i, "line": GameBloodline.text("hidden_claim", {"name": h["name"], "parent": h["parent"], "gen": GameText.num(int(h["gen"]))})})
	return out


## Answers claim `i`: accept (for gold) or deny. Returns {ok, message}.
static func answer_claim(d: GameDynasty, i: int, accept: bool) -> Dictionary:
	var hidden: Array = d.bloodline.get("hidden", [])
	if i < 0 or i >= hidden.size() or str(hidden[i]["state"]) != "arrived":
		return {"ok": false, "message": GameBloodline.text("hidden_none")}
	var h: Dictionary = hidden[i]
	var line := ""
	if accept:
		var cost := int(GameBloodline.setting("claim_accept_gold"))
		if d.heir.gold < cost:
			return {"ok": false, "message": GameBloodline.text("hidden_cannot", {"gold": GameText.num(cost)})}
		d.heir.gold -= cost
		h["state"] = "accepted"
		line = GameBloodline.text("hidden_accepted", {"name": h["name"]})
	else:
		hidden.remove_at(i)
		d.rivals.append({"name": "%s %s" % [h["name"], d.dynasty_name], "race_id": h["race_id"], "class_id": h["class_id"], "gen": d.gen, "grudge": GameHall.setting("grudge_max")})
		line = GameBloodline.text("hidden_denied", {"name": h["name"]})
	GameBloodline.tidy(d)
	d._say(line)
	return {"ok": true, "message": line}


## Called by GameDynasty._die: an accepted claimant stands among the next heirs to choose. Keyed dice; nothing without one.
static func add_claimants(d: GameDynasty, cands: Array) -> void:
	if not GameBloodline.active(d):
		return
	for h in d.bloodline.get("hidden", []):
		if str(h["state"]) != "accepted":
			continue
		var r := GameBloodline.dice(d, ["claimant", str(h["name"]), int(h["gen"])])
		var res := GameInheritance.inherit([d.heir], r, float(GameData.bal("adopted_inherit_penalty")))
		var c := GameHeir.new()
		c.id = d._take_id()
		c.sex = GameSex.roll(d.seed_value, c.id)
		c.name = str(h["name"])
		c.surname = d.dynasty_name
		c.race_id = str(h["race_id"])
		c.class_id = str(h["class_id"])
		c.traits = res["traits"]
		c.dormant = res["dormant"]
		c.parent_names = [GameBloodline.text("hidden_candidate", {"parent": h["parent"]})]
		c.fate_value = GameFate.roll_fate_value(r, c.fate_modifier_total())
		c.lifespan = c.compute_lifespan()
		cands.append(c)


# ---------------------------------------------------------------- fostering (73)

static func fostered_count(h: GameHeir) -> int:
	var n := 0
	for c in h.children:
		if is_fostered(c):
			n += 1
	return n


## Why the heir cannot foster a child now, "" when they can.
static func foster_error(d: GameDynasty) -> String:
	var h := d.heir
	if d.state != "life" or h == null:
		return GameBloodline.text("foster_mourning")
	if h.age < h.family_min_age():
		return GameBloodline.text("foster_young", {"heir": h.name})
	if fostered_count(h) >= int(GameBloodline.setting("foster_max")):
		return GameBloodline.text("foster_full", {"heir": h.name})
	if h.gold < int(GameBloodline.setting("foster_cost")):
		return GameBloodline.text("foster_cost", {"cost": GameText.num(int(GameBloodline.setting("foster_cost")))})
	return ""


## Takes in a foundling: no bloodline traits, the family's training. Returns {ok, message}.
static func foster(d: GameDynasty) -> Dictionary:
	var why := foster_error(d)
	if why != "":
		return {"ok": false, "message": why}
	var h := d.heir
	h.gold -= int(GameBloodline.setting("foster_cost"))
	var r := GameBloodline.dice(d, ["foster", h.id, fostered_count(h)])
	var c := GameHeir.new()
	c.id = d._take_id()
	c.sex = GameSex.roll(d.seed_value, c.id)
	c.name = GameInheritance.random_name(r)
	c.surname = d.dynasty_name
	c.race_id = h.race_id
	var ids := GameData.starting_ids(GameData.classes)
	c.class_id = str(ids[r.randi() % ids.size()])
	for s in GameHeir.STATS:
		c.training[s] = float(GameBloodline.setting("foster_training"))
	c.parent_names = [GameBloodline.text("foster_parent", {"name": h.name})]
	c.fate_value = GameFate.roll_fate_value(r, c.fate_modifier_total())
	c.lifespan = c.compute_lifespan()
	h.children.append(c)
	GameFamilyDrama.note_children(d)
	var line := GameBloodline.text("foster_done", {"heir": h.name, "name": c.name})
	d._say(line)
	return {"ok": true, "message": line}


# ---------------------------------------------------------------- regency (75)

## The regency naming `c` would bring: {} when the dead heir lived long enough for their children to be grown, else {name, years}.
## The dead heir is d.heir during succession; pure.
static func regency_for(d: GameDynasty, c: GameHeir) -> Dictionary:
	var p := d.heir
	if d.state != "succession" or p == null or c == null or p.children.find(c) < 0:
		return {}
	var died := float(d.last_death.get("age", p.age))
	if died >= p.family_min_age() + float(GameBloodline.setting("regency_years")):
		return {}
	var name := ""
	if p.spouse != null:
		name = GameBloodline.text("regent_spouse", {"name": p.spouse.name, "heir": c.name})
	else:
		for k in d.bloodline.get("kin", []):
			if str(k["role"]) in ["helper", "returned", "twin"]:
				name = GameBloodline.text("regent_kin", {"parent": p.name, "name": str(k["name"]).get_slice(" ", 0)})
				break
	if name == "":
		return {}
	var r := GameBloodline.dice(d, ["regency", p.id, c.id])
	return {"name": name, "years": GameBloodline.span(r, "regent_years"), "usurp": r.randf() < float(GameBloodline.setting("regent_usurp_chance")),
		"cut": snappedf(r.randf_range(float(GameBloodline.setting("regent_cut")[0]), float(GameBloodline.setting("regent_cut")[1])), 0.01)}


## The succession screen names `c` (before choose_heir): a regent is noted if one is needed, and takes the purse once the new
## heir is in place (on_succession). Returns the line told, or "".
static func note_regency(d: GameDynasty, c: GameHeir) -> String:
	var r := regency_for(d, c)
	if r.is_empty():
		return ""
	r["gold"] = -1   # filled in when the heir takes over
	d.bloodline["regent"] = r
	return GameBloodline.text("regency_offer", {"heir": c.name, "regent": r["name"], "years": GameText.num(int(r["years"]))})


static func regent(d: GameDynasty) -> Dictionary:
	var r: Variant = d.bloodline.get("regent", {})
	return r if typeof(r) == TYPE_DICTIONARY else {}


static func regency_line(d: GameDynasty) -> String:
	var r := regent(d)
	if r.is_empty() or int(r.get("gold", -1)) < 0:
		return GameBloodline.text("regency_none")
	return GameBloodline.text("regency_held", {"regent": r["name"], "years": GameText.num(int(r["years"])), "gold": GameText.num(int(r["gold"]))})


# ---------------------------------------------------------------- hooks

## The new heir takes over: a regent noted for them takes the purse; spent claims and old kin are let go.
static func on_succession(d: GameDynasty, c: GameHeir, msgs: Array) -> void:
	var r := regent(d)
	if not r.is_empty() and int(r.get("gold", -1)) < 0:
		r["gold"] = c.gold
		c.gold = 0
		msgs.append(GameBloodline.text("regency_begins", {"regent": r["name"], "heir": c.name, "years": GameText.num(int(r["years"]))}))
	var hidden: Array = d.bloodline.get("hidden", [])
	for i in range(hidden.size() - 1, -1, -1):
		if str(hidden[i]["state"]) == "accepted":
			hidden.remove_at(i)
	var kin: Array = d.bloodline.get("kin", [])
	for i in range(kin.size() - 1, -1, -1):
		if d.gen - int(kin[i]["gen"]) >= int(GameBloodline.setting("kin_gens")):
			kin.remove_at(i)


## One whole year `y` of the world: gifts from kin, a wanderer home, a hidden heir comes forward, the regency runs down.
static func on_year(d: GameDynasty, y: int, msgs: Array) -> void:
	var h := d.heir
	var gifts := 0
	for k in d.bloodline.get("kin", []):
		if gifts >= int(GameBloodline.setting("kin_gifts_per_call")):
			break
		var r := GameBloodline.dice(d, ["kin", str(k["name"]), y])
		var roll := r.randf()
		var who := str(k["name"]).get_slice(" ", 0)
		match str(k["role"]):
			"helper", "returned":
				if roll < float(GameBloodline.setting("helper_yearly")):
					var g := GameBloodline.span(r, "gift_gold")
					h.gold += g
					_tell(d, msgs, GameBloodline.text("kin_gift", {"name": who, "heir": h.name, "gold": GameText.num(g)}))
					gifts += 1
			"twin":
				if roll < float(GameBloodline.setting("twin_yearly")):
					var g := GameBloodline.span(r, "gift_gold")
					h.gold += g
					h.potions += 1
					_tell(d, msgs, GameBloodline.text("kin_twin_gift", {"name": who, "heir": h.name, "gold": GameText.num(g)}))
					gifts += 1
			"wanderer":
				if roll < float(GameBloodline.setting("wanderer_return_yearly")):
					var g := GameBloodline.span(r, "wanderer_gift_gold")
					h.gold += g
					k["role"] = "returned"
					_tell(d, msgs, GameBloodline.text("kin_return", {"name": who, "gold": GameText.num(g)}))
					gifts += 1
	for hd in d.bloodline.get("hidden", []):
		if str(hd["state"]) == "waiting" and d.gen >= int(hd["appears"]):
			hd["state"] = "arrived"
			_tell(d, msgs, GameBloodline.text("hidden_arrives", {"name": hd["name"], "parent": hd["parent"]}))
	var rg := regent(d)
	if not rg.is_empty() and int(rg.get("gold", -1)) >= 0:
		rg["years"] = int(rg["years"]) - 1
		if int(rg["years"]) <= 0:
			var gold := int(rg["gold"])
			if bool(rg.get("usurp", false)):
				_tell(d, msgs, GameBloodline.text("regency_usurps", {"regent": rg["name"], "heir": h.name, "gold": GameText.num(gold)}))
			else:
				var keep := int(float(gold) * float(rg.get("cut", 0.0)))
				h.gold += gold - keep
				_tell(d, msgs, GameBloodline.text("regency_ends", {"regent": rg["name"], "heir": h.name, "gold": GameText.num(gold), "cut": GameText.num(keep)}))
			d.bloodline.erase("regent")


static func _tell(d: GameDynasty, msgs: Array, line: String) -> void:
	msgs.append(line)
	d._say(line)


## The kin as lines for the panel.
static func lines(d: GameDynasty) -> Array:
	var out: Array = []
	for k in d.bloodline.get("kin", []):
		var cls := str(GameData.classes.get(str(k["class_id"]), {}).get("name", k["class_id"]))
		out.append(GameBloodline.text("kin_" + str(k["role"]), {"name": k["name"], "cls": cls}))
	return out


# ---------------------------------------------------------------- saving

static func load_into(v: Dictionary, out: Dictionary) -> void:
	var kin: Array = []
	if typeof(v.get("kin")) == TYPE_ARRAY:
		for k in v["kin"]:
			if typeof(k) == TYPE_DICTIONARY and typeof(k.get("name")) == TYPE_STRING and str(k.get("role", "")) in ROLES:
				kin.append({"name": str(k["name"]), "race_id": str(k.get("race_id", "human")), "class_id": str(k.get("class_id", "warrior")),
					"gen": maxi(1, GameBloodline._int(k.get("gen"), 1)), "role": str(k["role"])})
	if not kin.is_empty():
		out["kin"] = kin.slice(maxi(0, kin.size() - int(GameBloodline.setting("kin_max"))))
	var hidden: Array = []
	if typeof(v.get("hidden")) == TYPE_ARRAY:
		for h in v["hidden"]:
			if typeof(h) == TYPE_DICTIONARY and typeof(h.get("name")) == TYPE_STRING and str(h.get("state", "")) in ["waiting", "arrived", "accepted"]:
				hidden.append({"name": str(h["name"]), "parent": str(h.get("parent", "")), "parent_id": GameBloodline._int(h.get("parent_id"), 0),
					"race_id": str(h.get("race_id", "human")) if GameData.races.has(str(h.get("race_id", ""))) else "human",
					"class_id": str(h.get("class_id", "warrior")) if GameData.classes.has(str(h.get("class_id", ""))) else "warrior",
					"gen": maxi(1, GameBloodline._int(h.get("gen"), 1)), "appears": maxi(1, GameBloodline._int(h.get("appears"), 1)), "state": str(h["state"])})
	if not hidden.is_empty():
		out["hidden"] = hidden.slice(0, int(GameBloodline.setting("hidden_max")))
	var r: Variant = v.get("regent")
	if typeof(r) == TYPE_DICTIONARY and typeof(r.get("name")) == TYPE_STRING:
		out["regent"] = {"name": str(r["name"]), "years": clampi(GameBloodline._int(r.get("years"), 1), 0, 100),
			"gold": maxi(-1, GameBloodline._int(r.get("gold"), -1)), "usurp": (typeof(r.get("usurp")) == TYPE_BOOL and r.get("usurp")), "cut": clampf(GameBloodline._num(r.get("cut"), 0.0), 0.0, 1.0)}
