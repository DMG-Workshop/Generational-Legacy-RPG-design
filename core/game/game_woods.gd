## Trees, their woods and cutting them down (data/world/woods.json, checked by tools/check_data.gd). A tree of the open world is still
## the oak_tree or yew_tree node GameWorldGen places (so where trees stand, the land and its water, never moved); its **species** is the
## row its biome's or area's `trees` table in wilds.json picks (GameWilds.tree_species, a keyed hash of the seed and tile), which is also
## the look the tile view draws. Felling one (`chop`) takes world-clock seconds by the species' hardness against the heir's Strength and
## the best axe carried (an item with an `axe` block), gives logs of its wood (a material) into the family's stores and leaves a stump
## that grows into a sapling and then the tree again on the world calendar. `GameDynasty.felled` ({"x,z": world year}, saved only when not
## empty, loaded clean by `load_felled`) is the overlay every reader of a node applies (GamePath's block, GameCompanions.depleted, the
## views through `look_of`): GameWorldGen.node_at itself is untouched and pure. Woods also make better crafted pieces (`craft_bonus`) and
## sturdier built ones (`sturdy`, through `pay` and `GameDynasty.timber`, the wood each built piece was paid in when it was not the
## listed one), and saw into planks at a carpenter's (`saw`). No die of the dynasty's is drawn here; the autopilot never chops.
class_name GameWoods
extends RefCounted

const PATH := "res://data/world/woods.json"

static var _cache: Dictionary = {}
static var _by_wood: Dictionary = {}


static func data() -> Dictionary:
	if _cache.is_empty():
		_cache = GameData.load_json(PATH)
		_by_wood = {}
		for id in _cache.get("species", {}):
			_by_wood[str(_cache["species"][id]["wood"])] = str(id)
	return _cache


static func setting(key: String) -> Variant:
	return data()["settings"][key]


static func text(key: String, vals: Dictionary = {}) -> String:
	return str(data()["text"][key]).format(vals)


# ---------------------------------------------------------------- species and woods

static func species_ids() -> Array:
	var ids: Array = data()["species"].keys()
	ids.sort()
	return ids


static func species(id: String) -> Dictionary:
	return data()["species"].get(id, {})


## The species whose logs a material is, "" for a material that is no species' wood.
static func of_wood(material: String) -> String:
	data()
	return str(_by_wood.get(material, ""))


## Whether a material is a log of some wood (the `wood` tag).
static func is_wood(material: String) -> bool:
	return "wood" in GameMaterials.tags_of(material)


## Whether a material is planks (the `timber` tag).
static func is_planks(material: String) -> bool:
	return "timber" in GameMaterials.tags_of(material)


## What a building's wood can be paid in: logs of any wood, or planks.
static func is_timber(material: String) -> bool:
	return is_wood(material) or is_planks(material)


static func glyph_of(sp: String) -> String:
	return str(species(sp).get("glyph", sp))


static func name_of(sp: String) -> String:
	return str(species(sp).get("name", sp))


## The species an old tree of a node kind is when no table names one ("" for a node that is not a tree).
static func slot_default(kind: String) -> String:
	return str(data()["slots"].get(kind, ""))


static func is_tree_node(kind: String) -> bool:
	return data()["slots"].has(kind)


## The species of the tree on a tile, "" for no tree there (whether or not it is standing). `t` may be the tile already made.
static func species_at(d: GameDynasty, x: int, z: int, t: Dictionary = {}) -> String:
	if t.is_empty():
		t = GameWorldGen.tile(d, x, z)
	var node: Dictionary = t.get("node", {})
	if node.is_empty() or bool(t.get("water", false)) or not is_tree_node(str(node.get("kind", ""))):
		return ""
	return GameWilds.tree_species(d.seed_value, t)


# ---------------------------------------------------------------- felled trees: stump, sapling, tree again

static func key(x: int, z: int) -> String:
	return "%d,%d" % [x, z]


## [stump years, sapling years] of a species.
static func regrow(sp: String) -> Array:
	var r: Array = species(sp).get("regrow", [2, 3])
	return [float(r[0]), float(r[1])]


## How a felled tile stands: "stump", "sapling", or "" (no tree was felled there, or it has grown back). Something built over a stump
## keeps it a stump: no tree grows through a floor.
static func stage(d: GameDynasty, x: int, z: int) -> String:
	if d.felled.is_empty():
		return ""
	var k := key(x, z)
	if not d.felled.has(k):
		return ""
	if GameBuild.kind_at(d, x, GameBuild.SURFACE, z) != "":
		return "stump"
	var r := regrow(species_at(d, x, z))
	var age := float(d.world.year) - float(d.felled[k])
	if age < r[0]:
		return "stump"
	if age < r[0] + r[1]:
		return "sapling"
	return ""


## Whole years until the next stage (a stump becomes a sapling, a sapling a tree), at least 1; 0 when there is nothing growing.
static func years_left(d: GameDynasty, x: int, z: int) -> int:
	var st := stage(d, x, z)
	if st == "":
		return 0
	var r := regrow(species_at(d, x, z))
	var age := float(d.world.year) - float(d.felled[key(x, z)])
	var until: float = r[0] if st == "stump" else r[0] + r[1]
	return maxi(1, int(ceil(until - age)))


## Whether the tree of a tile is down (a stump or a sapling): it blocks no one, cannot be gathered and is not drawn as a tree.
static func is_down(d: GameDynasty, x: int, z: int) -> bool:
	return not d.felled.is_empty() and stage(d, x, z) != ""


## The glyph a tile's node is drawn with, "" for none, for both views (the tile view's things layer and the 2.5D view's node cards):
## nothing where something is built or on water, `stump` or `sapling` for a felled tree, nothing for a node gathered and not grown back,
## else the node's own look (a tree's species' glyph, GameWilds.node_look).
static func look_of(d: GameDynasty, x: int, z: int, t: Dictionary = {}) -> String:
	if GameBuild.kind_at(d, x, GameBuild.SURFACE, z) != "":
		return ""
	if t.is_empty():
		t = GameWorldGen.tile(d, x, z)
	var node: Dictionary = t.get("node", {})
	if node.is_empty() or bool(t.get("water", false)):
		return ""
	var st := stage(d, x, z)
	if st != "":
		return st if is_tree_node(str(node.get("kind", ""))) else ""   # (an outcrop broken by a spell leaves bare ground, GameFieldSpells)
	if GameCompanions.depleted(d, x, z):
		return ""
	return GameWilds.node_look(d.seed_value, t)


## The felled tiles within `r` of a tile (for the screen to redraw when a stump or sapling grows on).
static func tiles_near(d: GameDynasty, x: int, z: int, r: int) -> Array:
	var out: Array = []
	for k in d.felled:
		var p := str(k).split(",")
		var c := Vector2i(int(p[0]), int(p[1]))
		if absi(c.x - x) <= r and absi(c.y - z) <= r:
			out.append(c)
	return out


## A number that changes when what stands on the felled tiles does (GamePath.ground_stamp adds it only when something is felled).
static func stamp(d: GameDynasty) -> int:
	var stages: Array = []
	var ks: Array = d.felled.keys()
	ks.sort()
	for k in ks:
		var p := str(k).split(",")
		stages.append("%s=%s" % [k, stage(d, int(p[0]), int(p[1]))])
	return hash(stages)


## The longest any species takes to grow back, in years.
static func longest_regrow() -> float:
	var most := 0.0
	for id in species_ids():
		var r := regrow(str(id))
		most = maxf(most, r[0] + r[1])
	return most


## The saved felled trees, checked: "x,z" keys with a finite year no later than now (a later one is held at now); a tree that has
## surely grown back (older than the longest regrowth, nothing built over it) is dropped.
static func load_felled(v: Variant, year: float, built: Dictionary = {}) -> Dictionary:
	var out := {}
	if typeof(v) != TYPE_DICTIONARY:
		return out
	var re := RegEx.new()
	re.compile("^-?\\d+,-?\\d+$")
	var most := longest_regrow()
	for k in v:
		if re.search(str(k)) == null or typeof(v[k]) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(v[k])):
			continue
		var p := str(k).split(",")
		if not GameWorldGen.in_world(int(p[0]), int(p[1])):
			continue
		var y := minf(float(v[k]), year)
		if year - y >= most and not built.has(GameBuild.key(int(p[0]), GameBuild.SURFACE, int(p[1]))):
			continue
		out[str(k)] = y
	return out


# ---------------------------------------------------------------- axes

## An item's axe block: {tier, speed}, or {} for an item that is no axe.
static func axe_of(id: String) -> Dictionary:
	var a: Variant = GameItems.item_def(id).get("axe", null)
	if typeof(a) != TYPE_DICTIONARY:
		return {}
	return {"tier": int(a.get("tier", 0)), "speed": float(a.get("speed", 1.0))}


## The best axe the heir carries, in the pack or a bag: {id, tier, speed}; bare hands ({id: "", tier 0, `bare_speed`}) with none.
static func best_axe(h: GameHeir) -> Dictionary:
	var best := {"id": "", "tier": 0, "speed": float(setting("bare_speed"))}
	var ids: Array = h.inventory.duplicate()
	for bag in h.bags:
		ids.append_array(h.bags[bag])
	for id in ids:
		var a := axe_of(str(id))
		if a.is_empty():
			continue
		if int(a["tier"]) > int(best["tier"]) or (int(a["tier"]) == int(best["tier"]) and float(a["speed"]) > float(best["speed"])):
			best = {"id": str(id), "tier": int(a["tier"]), "speed": float(a["speed"])}
	return best


static func axe_name(tier: int) -> String:
	return str(data()["axes"].get(str(tier), data()["axes"]["0"]))


## The world-clock seconds a heir takes to fell a species with an axe ({tier, speed}).
static func seconds(d: GameDynasty, sp: String, axe: Dictionary) -> float:
	var strength := maxf(0.0, d.heir.stat("str"))
	var s := float(setting("base_seconds")) * float(species(sp).get("hardness", 1)) / (float(axe["speed"]) * (1.0 + strength * float(setting("per_strength"))))
	return snappedf(maxf(float(setting("min_seconds")), s), 0.1)


# ---------------------------------------------------------------- chopping

## The nearest standing tree within `reach` of a tile, {x, z, species}, or {} for none (nearest first, ties by x then z).
static func nearest(d: GameDynasty, x: int, z: int) -> Dictionary:
	var reach := float(setting("reach"))
	var r := int(ceil(reach))
	var best := {}
	var best_d := INF
	for dx in range(-r, r + 1):
		for dz in range(-r, r + 1):
			var dist := Vector2(dx, dz).length()
			if dist > reach or dist > best_d:
				continue
			var tx := x + dx
			var tz := z + dz
			if not GameWorldGen.in_world(tx, tz) or is_down(d, tx, tz) or GameBuild.kind_at(d, tx, GameBuild.SURFACE, tz) != "":
				continue
			var sp := species_at(d, tx, tz)
			if sp == "":
				continue
			if dist < best_d or (dist == best_d and (tx < int(best["x"]) or (tx == int(best["x"]) and tz < int(best["z"])))):
				best_d = dist
				best = {"x": tx, "z": tz, "species": sp}
	return best


## Why the heir cannot fell the tree at (x, z), or "".
static func why_not(d: GameDynasty, x: int, z: int) -> String:
	var sp := species_at(d, x, z)
	if sp == "" or GameBuild.kind_at(d, x, GameBuild.SURFACE, z) != "":
		return text("no_tree")
	if is_down(d, x, z):
		return text("felled_already")
	if int(species(sp)["axe"]) > int(best_axe(d.heir)["tier"]):
		return text("needs_axe", {"tree": the_tree(sp), "axe": axe_name(int(species(sp)["axe"]))})
	return ""


static func the_tree(sp: String) -> String:
	return "The " + name_of(sp).to_lower()


static func a_tree(sp: String) -> String:
	var n := name_of(sp).to_lower()
	return ("An " if n.left(1) in ["a", "e", "i", "o", "u"] else "A ") + n


## How many logs a felled tree gives: a roll in the species' `yield` keyed on the seed, the tile and the year (never the dynasty's dice),
## times the calling's `gather_mult` (1 with none).
static func logs(d: GameDynasty, sp: String, x: int, z: int) -> int:
	var y: Array = species(sp)["yield"]
	var r := RandomNumberGenerator.new()
	r.seed = hash([d.seed_value, "chop", x, z, int(d.world.year)])
	var n := r.randi_range(int(y[0]), int(y[1]))
	return maxi(1, int(round(float(n) * GameSubclass.perk(d.heir, "gather_mult"))))


## Fells the tree at (x, z): {ok, text, ...}. The heir spends the seconds it takes on the world clock (GameClock.feed, so the day moves
## on and years may pass: `lines` are what passing them said), the logs go to the stores and the tile becomes a stump. The caller (the
## sandbox) says whether the heir may chop where they stand; this only asks about the tree and the axe.
static func chop(d: GameDynasty, x: int, z: int) -> Dictionary:
	var why := why_not(d, x, z)
	if why != "":
		return {"ok": false, "text": why}
	var sp := species_at(d, x, z)
	var axe := best_axe(d.heir)
	var secs := seconds(d, sp, axe)
	var n := logs(d, sp, x, z)
	var wood := str(species(sp)["wood"])
	GameCraft.add_material(d, wood, n)
	d.felled[key(x, z)] = float(d.world.year)
	d.gathered.erase(GameCompanions.node_key(x, z))
	var line := text("chopped", {"heir": d.heir.name, "tree": a_tree(sp).to_lower(), "seconds": secs, "n": n, "wood": GameMaterials.name_of(wood).to_lower(), "s": "" if n == 1 else "s"})
	d._say(line)
	var lines: Array = GameClock.feed(d, secs)
	return {"ok": true, "text": line, "x": x, "z": z, "species": sp, "material": wood, "n": n, "seconds": secs, "axe": str(axe["id"]), "lines": lines}


## The line for the place where the heir stands: the nearest standing tree in reach named with its wood and what fells it
## ("A yew — fine bow wood. Needs an iron axe."), else a stump or sapling beside them and when it grows on; "" for neither.
static func hint(d: GameDynasty, x: int, z: int) -> String:
	var t := nearest(d, x, z)
	if not t.is_empty():
		var sp := str(t["species"])
		var line := text("hint", {"tree_a": a_tree(sp), "note": str(species(sp)["note"])})
		var axe := best_axe(d.heir)
		var need := int(species(sp)["axe"])
		if need > int(axe["tier"]):
			return "%s %s" % [line, text("hint_axe", {"axe": axe_name(need)})]
		var secs := seconds(d, sp, axe)
		if str(axe["id"]) == "":
			return "%s %s" % [line, text("hint_bare", {"seconds": secs})]
		return "%s %s" % [line, text("hint_ready", {"axe": "your " + GameItems.item_def(str(axe["id"])).get("name", "axe").to_lower(), "seconds": secs})]
	for dx in [0, 1, -1]:
		for dz in [0, 1, -1]:
			var st := stage(d, x + dx, z + dz)
			if st == "" or GameBuild.kind_at(d, x + dx, GameBuild.SURFACE, z + dz) != "" or species_at(d, x + dx, z + dz) == "":
				continue
			var n := years_left(d, x + dx, z + dz)
			return text(st, {"tree": name_of(species_at(d, x + dx, z + dz)).to_lower(), "years": n, "s": "" if n == 1 else "s"})
	return ""


# ---------------------------------------------------------------- crafting with a wood

## The quality a wood adds to a piece made of it: its species' `craft_quality`, plus `prefer_quality` (craft.json) when the form's
## `prefers` tags (loot.json) meet the wood's. 0 for a material that is no species' wood, so nothing else changes.
static func craft_bonus(material: String, form_id: String) -> int:
	var sp := of_wood(material)
	if sp == "":
		return 0
	var bonus := int(species(sp).get("craft_quality", 0))
	var form: Dictionary = GameLoot.data()["_form"].get(form_id, {})
	for t in form.get("prefers", []):
		if str(t) in GameMaterials.tags_of(material):
			bonus += int(GameCraft.setting("prefer_quality"))
			break
	return bonus


## The forms whose `prefers` meet a wood's tags (what it is best for), sorted.
static func best_forms(material: String) -> Array:
	var out: Array = []
	for f in GameLoot.data()["forms"]:
		for t in f.get("prefers", []):
			if str(t) in GameMaterials.tags_of(material):
				out.append(str(f["id"]))
				break
	out.sort()
	return out


# ---------------------------------------------------------------- building with a wood

## The extra damage levels a built piece paid in a material takes before it is wrecked (a species' `sturdy`, or the planks' own).
static func sturdy(material: String) -> int:
	if data()["planks"].has(material):
		return int(data()["planks"][material].get("sturdy", 0))
	var sp := of_wood(material)
	return int(species(sp).get("sturdy", 0)) if sp != "" else 0


## The timber that could pay for a listed wood, in the order the stores are drawn on when the player names none: the listed wood
## itself, then planks (lowest first), then logs (lowest tier first, then by id).
static func sources(listed: String) -> Array:
	var planks: Array = []
	var woods: Array = []
	for m in GameMaterials.ids():
		if str(m) == listed:
			continue
		if is_planks(str(m)):
			planks.append(str(m))
		elif is_wood(str(m)):
			woods.append(str(m))
	var by_tier := func(a, b): return GameMaterials.tier_of(a) < GameMaterials.tier_of(b) or (GameMaterials.tier_of(a) == GameMaterials.tier_of(b) and a < b)
	planks.sort_custom(by_tier)
	woods.sort_custom(by_tier)
	return [listed] + planks + woods


## How a cost would be paid: a listed wood (any material of the `wood` or `timber` tag) may be paid in any wood or planks; `prefer`
## names the one to use ("" draws on the stores in `sources` order). {ok, cost: {material: n} as paid, wood: the timber used or "",
## listed: the listed wood or ""}; not ok, {material, need, have} of what is short. Nothing is spent.
static func pay(d: GameDynasty, cost: Dictionary, prefer: String = "") -> Dictionary:
	var out := {}
	var listed := ""
	var need := 0
	for m in cost:
		if listed == "" and is_timber(str(m)):
			listed = str(m)
			need = int(cost[m])
		else:
			out[str(m)] = int(cost[m])
	if listed == "":
		return {"ok": true, "cost": out, "wood": "", "listed": ""}
	var order: Array = [prefer] if prefer != "" and is_timber(prefer) else sources(listed)
	for m in order:
		if GameCraft.have(d, str(m)) - int(out.get(str(m), 0)) >= need:
			out[str(m)] = int(out.get(str(m), 0)) + need
			return {"ok": true, "cost": out, "wood": str(m), "listed": listed}
	var miss := str(order[0])
	return {"ok": false, "material": miss, "need": need, "have": GameCraft.have(d, miss), "listed": listed}


## The wood a built piece was paid in when it was not its listed one (`GameDynasty.timber`), else "".
static func timber_of(d: GameDynasty, k: String) -> String:
	return str(d.timber.get(k, ""))


## A cost with its listed wood swapped for the wood the piece at `k` was paid in (for a refund or a repair).
static func as_paid(d: GameDynasty, k: String, cost: Dictionary) -> Dictionary:
	var used := timber_of(d, k)
	if used == "":
		return cost
	var out := {}
	var done := false
	for m in cost:
		if not done and is_timber(str(m)):
			out[used] = int(out.get(used, 0)) + int(cost[m])
			done = true
		else:
			out[str(m)] = int(out.get(str(m), 0)) + int(cost[m])
	return out


## The saved woods of built pieces, checked: a built piece's key and a timber material, else dropped.
static func load_timber(v: Variant, built: Dictionary) -> Dictionary:
	var out := {}
	if typeof(v) != TYPE_DICTIONARY:
		return out
	for k in v:
		if built.has(str(k)) and typeof(v[k]) == TYPE_STRING and GameMaterials.has(str(v[k])) and is_timber(str(v[k])):
			out[str(k)] = str(v[k])
	return out


## The timber the stores hold, [{id, n}] in `sources` order of plain oak (what the build bar offers).
static func held(d: GameDynasty) -> Array:
	var out: Array = []
	for m in sources("oak"):
		if GameCraft.have(d, str(m)) > 0:
			out.append({"id": str(m), "n": GameCraft.have(d, str(m))})
	return out


# ---------------------------------------------------------------- sawing

## The planks a wood saws into ("" for a material that is no species' wood).
static func planks_of(material: String) -> String:
	var sp := of_wood(material)
	return str(species(sp).get("planks", "")) if sp != "" else ""


## The sawing shop at the heir's place that is open now, or "".
static func saw_shop(d: GameDynasty) -> String:
	for id in setting("saw_shops"):
		if d.world.has_service(str(id)) and GameShops.is_open(d, str(id)):
			return str(id)
	return ""


## What sawing `n` logs of a wood would be: {ok, why, n, planks, plank, fee}. Nothing is spent.
static func saw_plan(d: GameDynasty, material: String, n: int) -> Dictionary:
	var plank := planks_of(material)
	var shop := ""
	for id in setting("saw_shops"):
		if d.world.has_service(str(id)):
			shop = str(id)
	var fee := 0
	if shop != "":
		fee = maxi(1, int(round(float(n) * float(setting("saw_fee")) * GameItems.price_mult(d))))
	var base := {"ok": false, "why": "", "n": n, "planks": n * int(setting("saw_yield")), "plank": plank, "fee": fee}
	if plank == "" or n < 1 or GameCraft.have(d, material) < n:
		base["why"] = text("saw_none", {"wood": GameMaterials.name_of(material).to_lower()})
	elif shop == "":
		base["why"] = text("saw_where")
	elif saw_shop(d) == "":
		base["why"] = text("saw_shut")
	elif d.heir.gold < fee:
		base["why"] = text("saw_gold", {"n": n, "fee": fee})
	else:
		base["ok"] = true
	return base


## Saws `n` logs into planks at the carpenter's: the logs and the fee are spent, the planks go to the stores. The line, or why not.
static func saw(d: GameDynasty, material: String, n: int) -> String:
	var p := saw_plan(d, material, n)
	if not bool(p["ok"]):
		return str(p["why"])
	GameCraft.add_material(d, material, -n)
	GameCraft.add_material(d, str(p["plank"]), int(p["planks"]))
	d.heir.gold -= int(p["fee"])
	var line := text("sawn", {"n": n, "wood": GameMaterials.name_of(material).to_lower(), "planks": int(p["planks"]), "plank_name": GameMaterials.name_of(str(p["plank"])).to_lower(), "fee": int(p["fee"])})
	d._say(line)
	return line


## The woods in the stores that can be sawn, sorted.
static func sawable(d: GameDynasty) -> Array:
	var out: Array = []
	for m in GameMaterials.ids():
		if planks_of(str(m)) != "" and GameCraft.have(d, str(m)) > 0:
			out.append(str(m))
	return out


# ---------------------------------------------------------------- the data

static func validate() -> Array:
	var bad: Array = []
	var dat := data()
	for k in ["settings", "slots", "axes", "planks", "species", "text"]:
		if not dat.has(k):
			bad.append("woods.json: %s is missing" % k)
	if not bad.is_empty():
		return bad
	var s: Dictionary = dat["settings"]
	for k in ["reach", "base_seconds", "min_seconds", "bare_speed", "per_strength", "saw_yield", "saw_fee", "saw_shops", "redraw_radius"]:
		if not s.has(k):
			bad.append("woods.json: settings.%s is missing" % k)
	if not bad.is_empty():
		return bad
	if float(s["reach"]) < 1.0 or float(s["base_seconds"]) <= 0.0 or float(s["min_seconds"]) <= 0.0 or float(s["bare_speed"]) <= 0.0 or float(s["per_strength"]) < 0.0:
		bad.append("woods.json: reach must be at least 1, base_seconds, min_seconds and bare_speed above 0, per_strength 0 or more")
	if int(s["saw_yield"]) < 1 or int(s["saw_fee"]) < 0 or int(s["redraw_radius"]) < 1:
		bad.append("woods.json: saw_yield and redraw_radius must be at least 1, saw_fee 0 or more")
	for id in s["saw_shops"]:
		if not GameShops.is_shop(str(id)):
			bad.append("woods.json: saw_shops names '%s', which is not a shop" % id)
	var nodes: Dictionary = GameWorldGen.data()["nodes"]
	for kind in dat["slots"]:
		if not nodes.has(kind):
			bad.append("woods.json: slots names the node '%s', which worldgen.json does not have" % kind)
		elif not bool(GamePath.data()["node_blocks"].get(kind, false)):
			bad.append("woods.json: the tree node '%s' must block a walker in pathing.json (felling it is what clears the way)" % kind)
		if not dat["species"].has(str(dat["slots"][kind])):
			bad.append("woods.json: slots gives '%s' the unknown species '%s'" % [kind, dat["slots"][kind]])
	var top := 0
	for t in dat["axes"]:
		top = maxi(top, int(t))
	for t in range(0, top + 1):
		if not dat["axes"].has(str(t)):
			bad.append("woods.json: axes has no name for tier %d" % t)
	var axe_tiers := {0: true}
	GameData.load_all()
	for iid in GameData.items:
		var it: Dictionary = GameData.items[iid]
		if it.has("axe"):
			var a: Variant = it["axe"]
			if typeof(a) != TYPE_DICTIONARY or int(a.get("tier", 0)) < 1 or int(a.get("tier", 0)) > top or float(a.get("speed", 0.0)) <= 0.0:
				bad.append("items.json: the axe '%s' needs a tier from 1 to %d and a speed above 0" % [iid, top])
			else:
				axe_tiers[int(a["tier"])] = true
			if str(it.get("slot", "")) != "":
				bad.append("items.json: the axe '%s' is carried, not worn (no slot)" % iid)
	for p in dat["planks"]:
		if not GameMaterials.has(str(p)) or not is_planks(str(p)):
			bad.append("woods.json: planks names '%s', which is not a material with the timber tag" % p)
		if int(dat["planks"][p].get("sturdy", -1)) < 0:
			bad.append("woods.json: planks '%s' needs a sturdy of 0 or more" % p)
	var woods := {}
	var glyphs: Dictionary = GameWilds.data()["glyphs"]
	var sand_glyphs: Dictionary = GameSandbox.data()["tiles"]["glyphs"]
	for id in dat["species"]:
		var sp: Dictionary = dat["species"][id]
		var where := "woods.json: species '%s'" % id
		for k in ["name", "wood", "glyph", "axe", "hardness", "yield", "regrow", "craft_quality", "sturdy", "planks", "note"]:
			if not sp.has(k):
				bad.append("%s has no %s" % [where, k])
		if not bad.is_empty():
			return bad
		var w := str(sp["wood"])
		if not GameMaterials.has(w) or not is_wood(w):
			bad.append("%s gives '%s', which is not a material with the wood tag" % [where, w])
		elif w != "oak" and w != "yew" and not bool(GameMaterials.get_material(w).get("trade", false)):
			bad.append("%s: its wood '%s' must be a trade material, so the loot generator leaves it out" % [where, w])
		if woods.has(w):
			bad.append("%s gives the same wood as '%s'" % [where, woods[w]])
		woods[w] = id
		if not glyphs.has(str(sp["glyph"])) and not sand_glyphs.has(str(sp["glyph"])):
			bad.append("%s is drawn with the unknown glyph '%s'" % [where, sp["glyph"]])
		if int(sp["axe"]) < 0 or int(sp["axe"]) > top or not axe_tiers.has(int(sp["axe"])):
			bad.append("%s needs an axe tier no item has (%d)" % [where, int(sp["axe"])])
		if float(sp["hardness"]) <= 0.0:
			bad.append("%s needs a hardness above 0" % where)
		var y: Variant = sp["yield"]
		if typeof(y) != TYPE_ARRAY or (y as Array).size() != 2 or int(y[0]) < 1 or int(y[1]) < int(y[0]):
			bad.append("%s needs a yield of [min, max] logs, min at least 1" % where)
		var r: Variant = sp["regrow"]
		if typeof(r) != TYPE_ARRAY or (r as Array).size() != 2 or float(r[0]) <= 0.0 or float(r[1]) <= 0.0:
			bad.append("%s needs regrow [stump years, sapling years], both above 0" % where)
		if int(sp["craft_quality"]) < 0 or int(sp["craft_quality"]) > 4 or int(sp["sturdy"]) < 0 or int(sp["sturdy"]) > 6:
			bad.append("%s needs a craft_quality of 0 to 4 and a sturdy of 0 to 6" % where)
		if not dat["planks"].has(str(sp["planks"])):
			bad.append("%s saws into '%s', which is not in planks" % [where, sp["planks"]])
		if str(sp["note"]) == "":
			bad.append("%s needs a note (what the wood is good for)" % where)
	for m in GameMaterials.ids():
		if is_wood(str(m)) and not woods.has(str(m)):
			bad.append("woods.json: the wood '%s' grows on no species" % m)
	# every species grows somewhere: some biome's or area's trees table names it
	var grows := {}
	var tables: Array = []
	for b in GameWilds.data()["ground"]:
		tables.append(GameWilds.data()["ground"][b].get("trees", {}))
	for a in GameWilds.data()["areas"]:
		tables.append(GameWilds.data()["areas"][a].get("trees", {}))
	for t in tables:
		for slot in t:
			for row in t[slot]:
				grows[str(row.get("species", ""))] = true
	for id in dat["species"]:
		if not grows.has(str(id)) and not (str(id) in dat["slots"].values()):
			bad.append("woods.json: the species '%s' grows in no biome or area (wilds.json trees)" % id)
	for k in ["no_tree", "indoors", "upstairs", "fight", "felled_already", "needs_axe", "chopped", "hint", "hint_axe", "hint_ready", "hint_bare", "stump", "sapling", "saw_where", "saw_shut", "saw_none", "saw_gold", "sawn", "timber_pick", "timber_auto"]:
		if str(dat["text"].get(k, "")) == "":
			bad.append("woods.json: text.%s is missing" % k)
	for k in ["stump", "sapling"]:
		if not glyphs.has(k):
			bad.append("wilds.json: the glyph '%s' (a felled tree) is missing" % k)
	return bad
