## Digging the rock walls of the underworld (data/world/under_dig.json). The Dig action below cuts the tile the heir faces (`dig`), with the rules
## of a mine: the effort is GameMine's for the land's rock against the heir's Strength, the Smithy's picks and the callings' perks count, a strike
## gives its ore, and the roof may fall. Dug rock is floor of its land for good, for the whole house.
##
## The plan of the underworld (GameUnderLand) never changes: what is dug is laid over its cells (`cells` for a block, `kind_at` for a tile), and
## everything that shows or walks the ground reads those. Rock that a dug tile lays bare gets a cell of its own, so there is always a wall round
## what is open. Seams of ore (`seam_at`) and hollows (`pocket_at`) are hashes of the seed, so a player sees in the rock where to dig.
##
## Saved in `GameDynasty.under["dug"]` {band: [z * width + x, in the order dug]}, only once something is dug, at most `cap` a band: at the cap
## digging is refused rather than the oldest forgotten, for a tunnel that closed could wall somebody in and would give its ore again. What is read
## from a save is laid over the plan only where it could have been dug, from open ground outward, so a damaged record can open nothing.
class_name GameUnderDig
extends RefCounted

const PATH := "res://data/world/under_dig.json"
const Land := preload("res://core/game/game_under_land.gd")

static var _cache: Dictionary = {}
static var _over: Dictionary = {}    # "dynasty|band" -> {n, last, blocks: {Vector2i: {"x,z": kind}}}: the dug record, worked out
static var _seams: Dictionary = {}   # "seed|band" -> {Vector2i: [ore, middle, radius] or []}


static func data() -> Dictionary:
	if _cache.is_empty():
		_cache = GameData.load_json(PATH)
	return _cache


static func setting(key: String) -> Variant:
	return data()["settings"][key]


static func text(key: String, vals: Dictionary = {}) -> String:
	return GameText.fill(str(data()["text"][key]), vals)


static func reset() -> void:
	_cache = {}
	_over = {}
	_seams = {}


# ---------------------------------------------------------------- what is dug

static func list(d: GameDynasty, band: String) -> Array:
	return (d.under.get("dug", {}) as Dictionary).get(band, [])


static func _num(band: String, t: Vector2i) -> int:
	return t.y * Land.size(band).x + t.x


static func _tile(band: String, n: int) -> Vector2i:
	var w := Land.size(band).x
	return Vector2i(n % w, n / w)


## What the dug tiles change of the plan, by block; {} while nothing is dug. Only the tiles dug since the last call are worked out.
static func _laid(d: GameDynasty, band: String) -> Dictionary:
	var all := list(d, band)
	if all.is_empty():
		return {}
	var id := "%d|%s" % [d.get_instance_id(), band]
	var o: Dictionary = _over.get(id, {})
	if o.is_empty() or int(o["n"]) > all.size() or int(all[int(o["n"]) - 1]) != int(o["last"]):
		if _over.size() > 8:
			_over = {}
		o = {"n": 0, "last": -1, "blocks": {}}
		_over[id] = o
	while int(o["n"]) < all.size():
		var n := int(all[int(o["n"])])
		o["n"] = int(o["n"]) + 1
		o["last"] = n
		var t := _tile(band, n)
		if _ground_why(d.seed_value, band, t) == "" and _beside_open(o["blocks"], d.seed_value, band, t):
			_lay(o["blocks"], d.seed_value, band, t)
	return o["blocks"]


static func _put(blocks: Dictionary, t: Vector2i, kind: String) -> void:
	var b := Land.block_at(t.x, t.y)
	if not blocks.has(b):
		blocks[b] = {}
	blocks[b][GameInterior.key(t.x, t.y)] = kind


static func _read(blocks: Dictionary, sv: int, band: String, t: Vector2i) -> String:
	var b := Land.block_at(t.x, t.y)
	var k := GameInterior.key(t.x, t.y)
	if blocks.has(b) and blocks[b].has(k):
		return str(blocks[b][k])
	return str(Land.block_cells(sv, band, b).get(k, ""))


static func _lay(blocks: Dictionary, sv: int, band: String, t: Vector2i) -> void:
	var land := land_at(sv, band, t)
	_put(blocks, t, Land.FLOOR + land)
	for dz in [-1, 0, 1]:
		for dx in [-1, 0, 1]:
			var q := t + Vector2i(dx, dz)
			if _read(blocks, sv, band, q) == "":
				_put(blocks, q, "ub_rock:" + land_at(sv, band, q))


static func _beside_open(blocks: Dictionary, sv: int, band: String, t: Vector2i) -> bool:
	for s in Land.SIDES:
		if Land.walkable(_read(blocks, sv, band, t + s)):
			return true
	return false


## The cells of a block as the house has made them (GameUnderLand.block_cells while nothing there is dug; never change what is returned).
static func cells(d: GameDynasty, band: String, b: Vector2i) -> Dictionary:
	var own := Land.block_cells(d.seed_value, band, b)
	var over: Dictionary = _laid(d, band).get(b, {})
	if over.is_empty():
		return own
	var out := own.duplicate()
	out.merge(over, true)
	return out


## The kind of one tile, "" for rock nobody has seen.
static func kind_at(d: GameDynasty, band: String, x: int, z: int) -> String:
	return _read(_laid(d, band), d.seed_value, band, Vector2i(x, z))


# ---------------------------------------------------------------- the rock

## The land of a rock tile: its cell's, or deeper in the rock its nearest cavern's.
static func land_at(sv: int, band: String, t: Vector2i) -> String:
	var kind := str(Land.block_cells(sv, band, Land.block_at(t.x, t.y)).get(GameInterior.key(t.x, t.y), ""))
	if kind != "":
		return Land.land_of(kind)
	var lay := Land.layout(sv, band)
	return str(lay["caverns"][Land.cavern_at(lay, t.x, t.y)]["land"])


## "" when the plan lets a tile be dug, else the text that says why not. What is dug already is not asked here.
static func _ground_why(sv: int, band: String, t: Vector2i) -> String:
	var sz := Land.size(band)
	var edge := int(setting("edge"))
	if t.x < edge or t.y < edge or t.x >= sz.x - edge or t.y >= sz.y - edge:
		return "edge"
	var kind := str(Land.block_cells(sv, band, Land.block_at(t.x, t.y)).get(GameInterior.key(t.x, t.y), ""))
	if kind != "" and Land.thing_of(kind) != "rock":
		return "not_rock"
	var lay := Land.layout(sv, band)
	var c: Dictionary = lay["caverns"][Land.cavern_at(lay, t.x, t.y)]
	if str(c["settled"]) != "":
		return "settled"
	if bool(c["lair"]) or not data()["lands"].has(str(c["land"])) or (kind != "" and not data()["lands"].has(Land.land_of(kind))):
		return "root"
	for s in Land.SIDES:
		var at_side := str(Land.block_cells(sv, band, Land.block_at(t.x + s.x, t.y + s.y)).get(GameInterior.key(t.x + s.x, t.y + s.y), ""))
		var by := Land.thing_of(at_side)
		if by in ["water", "lava"]:
			return "wet" if by == "water" else "hot"
		if by == "house":
			return "settled"
		var o: Dictionary = lay["caverns"][Land.cavern_at(lay, t.x + s.x, t.y + s.y)]
		if Land.walkable(at_side) and (bool(o["lair"]) or not data()["lands"].has(Land.land_of(at_side))):
			return "root"   # (no way round into the lair's own passage)
	return ""


static func _seam(sv: int, band: String, g: Vector2i) -> Array:
	var id := "%d|%s" % [sv, band]
	if not _seams.has(id):
		_seams = {id: {}}
	var kept: Dictionary = _seams[id]
	if not kept.has(g):
		var n := float(setting("seam_block"))
		var key := [sv, "under_seam", band, g.x, g.y]
		var mid := Vector2((float(g.x) + 0.2 + 0.6 * Land.u(key + ["x"])) * n, (float(g.y) + 0.2 + 0.6 * Land.u(key + ["z"])) * n)
		var lay := Land.layout(sv, band)
		var l: Dictionary = data()["lands"].get(str(lay["caverns"][Land.cavern_at(lay, floori(mid.x), floori(mid.y))]["land"]), {})
		if l.is_empty() or Land.u(key + ["here"]) >= float(l["chance"]):
			kept[g] = []
		else:
			var r: Array = setting("seam_radius")
			kept[g] = [Land._pick(l["ores"], Land.u(key + ["ore"])), mid, lerpf(float(r[0]), float(r[1]), Land.u(key + ["r"]))]
	return kept[g]


## The ore in a tile of rock, "" for bare rock. Only rock that can be dug has any. (Dug tiles are not looked at here.)
static func seam_at(sv: int, band: String, x: int, z: int) -> String:
	var n := int(setting("seam_block"))
	var g := Vector2i(floori(float(x) / n), floori(float(z) / n))
	var p := Vector2(float(x) + 0.5, float(z) + 0.5)
	var best := ""
	var best_d := 1.0
	for dz in [-1, 0, 1]:
		for dx in [-1, 0, 1]:
			var v := _seam(sv, band, g + Vector2i(dx, dz))
			if v.is_empty():
				continue
			var dd := p.distance_to(v[1]) / float(v[2])
			if dd <= best_d:
				best_d = dd
				best = str(v[0])
	return "" if best == "" or _ground_why(sv, band, Vector2i(x, z)) != "" else best


## The hollow a tile belongs to: {at (its middle), tiles, key}, or {}. It lies whole in rock nobody can see, and in rock that can be dug.
static func pocket_at(sv: int, band: String, t: Vector2i) -> Dictionary:
	var n := int(setting("pocket_block"))
	var g := Vector2i(floori(float(t.x) / n), floori(float(t.y) / n))
	var key := [sv, "under_pocket", band, g.x, g.y]
	var mid := g * n + Vector2i(1 + int(Land.u(key + ["x"]) * (n - 2)), 1 + int(Land.u(key + ["z"]) * (n - 2)))
	if maxi(absi(mid.x - t.x), absi(mid.y - t.y)) > 1 or Land.u(key + ["here"]) >= float(setting("pocket_chance")):
		return {}
	var tiles: Array = []
	for dz in [-1, 0, 1]:
		for dx in [-1, 0, 1]:
			var q := mid + Vector2i(dx, dz)
			if Land.block_cells(sv, band, Land.block_at(q.x, q.y)).has(GameInterior.key(q.x, q.y)) or _ground_why(sv, band, q) != "":
				return {}
			tiles.append(q)
	return {"at": mid, "tiles": tiles, "key": key}


# ---------------------------------------------------------------- digging

## "" when a tile can be dug now, else why not, in words.
static func why_not(d: GameDynasty, band: String, t: Vector2i) -> String:
	var g := _ground_why(d.seed_value, band, t)
	if g != "":
		return text(g)
	if Land.walkable(kind_at(d, band, t.x, t.y)):
		return text("already")
	if not _beside_open(_laid(d, band), d.seed_value, band, t):
		return text("closed")
	if list(d, band).size() >= int(setting("cap")):
		return text("cap", {"n": GameText.num(int(setting("cap"))), "band": GameUnderworld.band_name(band)})
	return ""


static func _layer(land: String) -> Dictionary:
	for l in GameMine.data()["layers"]:
		if str(l["id"]) == str(data()["lands"][land]["layer"]):
			return l
	return GameMine.layer_at(0)


## The effort of a cut (GameMine.effort's sum): the land's rock against the heir's Strength and calling.
static func effort(d: GameDynasty, land: String) -> int:
	return maxi(1, ceili(float(_layer(land)["hardness"]) / (1.0 + d.heir.stat("str") * GameSubclass.perk(d.heir, "dig_mult") * float(GameMine.setting("effort_per_strength")))))


## Cuts one tile (GameUnderworld.command's `dig`; the ore goes to the stores). {ok, lines, tiles (now open), effort, ore, qty}.
static func cut(d: GameDynasty, band: String, t: Vector2i) -> Dictionary:
	var why := why_not(d, band, t)
	if why != "":
		return {"ok": false, "lines": [why]}
	var sv := d.seed_value
	var land := land_at(sv, band, t)
	var key := [sv, "under_dig", band, t.x, t.y]
	var hollow := pocket_at(sv, band, t)
	var ore := seam_at(sv, band, t.x, t.y)
	var qty := 0
	if ore == "" and Land.u(key + ["stone"]) < float(setting("stone_chance")):   # a block worth carrying home, the rest is rubble
		GameCraft.add_material(d, "stone", 1)
	if ore != "":
		var lo := int(GameMine.setting("yield_min"))
		qty = lo + int(Land.u(key + ["qty"]) * float(int(GameMine.setting("yield_max")) - lo + 1)) + GameMine.tool_bonus(d)
		qty = maxi(1, roundi(float(qty) * GameSubclass.perk(d.heir, "ore_mult")))
		GameCraft.add_material(d, ore, qty)
	var tiles: Array = [t]
	if not hollow.is_empty():   # outward from the tile that broke in, so each touches one that is open
		var left: Array = (hollow["tiles"] as Array).filter(func(q): return q != t and not Land.walkable(kind_at(d, band, q.x, q.y)))
		var at := 0
		while at < tiles.size():
			for s in Land.SIDES:
				if tiles[at] + s in left:
					left.erase(tiles[at] + s)
					tiles.append(tiles[at] + s)
			at += 1
		tiles = tiles.slice(0, int(setting("cap")) - list(d, band).size())
	var dug: Dictionary = d.under.get("dug", {})
	var all: Array = dug.get(band, [])
	var first_in := not (hollow.get("tiles", []) as Array).any(func(q): return q != t and _num(band, q) in all)
	for q in tiles:
		all.append(_num(band, q))
	dug[band] = all
	d.under["dug"] = dug
	var cost := effort(d, land)
	var lines: Array = [text("dug", {"h": d.heir.name, "ore": text("ore", {"n": GameText.num(qty), "material": GameMaterials.name_of(ore).to_lower()}) if ore != "" else ""})]
	if not hollow.is_empty() and first_in:
		lines.append_array(_open_pocket(d, band, hollow))
	var fall := _roof(d, band, key)
	if fall != "":
		lines.append(fall)
	return {"ok": true, "lines": lines, "tiles": tiles, "effort": cost, "ore": ore, "qty": qty}


static func _open_pocket(d: GameDynasty, band: String, hollow: Dictionary) -> Array:
	var rows: Array = data()["pockets"][band]
	var r := RandomNumberGenerator.new()
	r.seed = hash((hollow["key"] as Array) + ["find"])
	var total := 0.0
	for row in rows:
		total += float(row["weight"])
	var left := r.randf() * total
	var got: Dictionary = rows.back()
	for row in rows:
		left -= float(row["weight"])
		if left < 0.0:
			got = row
			break
	var parts: Array = []
	if got.has("gold"):
		var gold := GameUnderworld.gold_of(d, float(r.randi_range(int(got["gold"][0]), int(got["gold"][1]))))
		d.heir.gold += gold
		parts.append(text("list_gold", {"n": GameText.num(gold)}))
	for m in got.get("materials", {}):
		GameCraft.add_material(d, str(m), int(got["materials"][m]))
		parts.append(text("list_material", {"n": GameText.num(int(got["materials"][m])), "material": GameMaterials.name_of(str(m)).to_lower()}))
	var lines: Array = [text("pocket", {"h": d.heir.name, "text": str(got["text"]), "list": GameMessages.text("life", "list_comma").join(parts)})]
	d._say(lines[0])
	if got.has("item_boost"):
		lines.append(GameLoot._give(d, GameLoot.roll_item(r, d.gen, float(got["item_boost"]) * GameSubclass.perk(d.heir, "rarity_mult"))))
	return lines


## The roof at a cut, as GameMine.hazard has it: a prop from the stores takes the weight, else the heir is hurt and never killed. The line, or "".
static func _roof(d: GameDynasty, band: String, key: Array) -> String:
	if Land.u(key + ["roof"]) >= float(setting("roof")[band]) * GameSubclass.perk(d.heir, "cave_mult"):
		return ""
	var mat := str(GameMine.setting("prop_material"))
	if GameCraft.have(d, mat) >= int(GameMine.setting("prop_cost")):
		GameCraft.add_material(d, mat, -int(GameMine.setting("prop_cost")))
		return GameMine.text("propped")
	var hurt := mini(maxi(1, roundi(float(d.heir.max_hp()) * float(GameMine.setting("hazard_hp_pct")))), maxi(0, d.heir.hp - 1))
	d.heir.hp -= hurt
	return GameMine.text("cave_in", {"h": d.heir.name, "n": hurt}) if hurt > 0 else GameMine.text("unharmed", {"h": d.heir.name})


## The Dig action below: the tile the heir faces (the four ways: of a slant, the side that is rock that can be dug). A rider gets down to dig.
## {ok, text, wait (seconds, as in a mine)}.
static func dig(sb: GameSandbox, dx: int, dz: int) -> Dictionary:
	var d := sb.d
	var band := GameUnderworld.band(sb)
	if dx == 0 and dz == 0:
		return {"ok": false, "text": text("face")}
	var to := sb.heir + (Vector2i(dx, 0) if dx != 0 else Vector2i(0, dz))
	if dx != 0 and dz != 0 and why_not(d, band, to) != "" and why_not(d, band, sb.heir + Vector2i(0, dz)) == "":
		to = sb.heir + Vector2i(0, dz)
	var r := GameUnderworld.command(d, {"do": "dig", "band": band, "key": GameInterior.key(to.x, to.y)})
	if not bool(r["ok"]):
		return {"ok": false, "text": " ".join(r["lines"])}
	sb.route = []
	sb.stride = 0
	var redraw := {}
	for t in r["tiles"]:
		for z in [-1, 0, 1]:
			for x in [-1, 0, 1]:
				var q: Vector2i = t + Vector2i(x, z)
				var kind := kind_at(d, band, q.x, q.y)
				if Land.thing_of(kind) in ["", "rock"] and _in_window(sb, q):
					sb.interior[GameInterior.key(q.x, q.y)] = kind
				redraw[Land.block_at(q.x, q.y)] = q
	for b in redraw:   # a tile of each block whose look has changed
		sb.dirty.append(redraw[b])
	for l in r["lines"]:
		sb.log.append({"kind": "mine", "text": str(l)})
	return {"ok": true, "text": " ".join(r["lines"]), "lines": r["lines"], "ore": r["ore"], "qty": r["qty"], "at": to,
		"wait": float(r["effort"]) * float(GameDelve.cfg("mines")["dig_seconds_per_effort"])}


static func _in_window(sb: GameSandbox, t: Vector2i) -> bool:
	var b := Land.block_at(t.x, t.y)
	return maxi(absi(b.x - sb.under_block.x), absi(b.y - sb.under_block.y)) <= int(Land.setting("radius_blocks"))


## The line that says ore shows in the rock beside the heir, or "".
static func hint(sb: GameSandbox) -> String:
	var band := GameUnderworld.band(sb)
	for s in Land.SIDES:
		var t: Vector2i = sb.heir + s
		if Land.thing_of(str(sb.interior.get(GameInterior.key(t.x, t.y), ""))) == "rock":
			var ore := seam_at(sb.d.seed_value, band, t.x, t.y)
			if ore != "":
				return text("seam", {"material": GameMaterials.name_of(ore)})
	return ""


# ---------------------------------------------------------------- saving, and the data

## The dug record as it loads: whole numbers of tiles inside the bands, each once, no more than the cap; {} for anything else. (Which of them
## could have been dug is looked at when they are laid over the plan: `_laid`.)
static func load_dug(v: Variant) -> Dictionary:
	var out := {}
	if typeof(v) != TYPE_DICTIONARY:
		return out
	for band in Land.bands():
		var src: Variant = v.get(band)
		if typeof(src) != TYPE_ARRAY:
			continue
		var sz := Land.size(band)
		var kept := {}
		for n in src:
			if GameUnderworld._whole(n) and float(n) == floorf(float(n)) and int(n) >= 0 and int(n) < sz.x * sz.y and kept.size() < int(setting("cap")):
				kept[int(n)] = true
		if not kept.is_empty():
			out[band] = kept.keys()
	return out


static func validate() -> Array:
	var bad: Array = []
	var dat := data()
	for k in ["settings", "lands", "ore_colors", "pockets", "text"]:
		if typeof(dat.get(k)) != TYPE_DICTIONARY:
			return ["under_dig.json: %s is missing" % k]
	var s: Dictionary = dat["settings"]
	for k in ["cap", "edge", "seam_block", "seam_radius", "pocket_block", "pocket_chance", "stone_chance", "roof"]:
		if not s.has(k):
			return ["under_dig.json: settings.%s is missing" % k]
	if int(s["cap"]) < 1 or int(s["cap"]) > 5000 or int(s["edge"]) < 2:
		bad.append("under_dig.json: cap is 1 to 5000 and edge at least 2")
	if float(s["seam_radius"][1]) >= float(s["seam_block"]) or float(s["seam_radius"][0]) <= 0.0 or int(s["pocket_block"]) < 5:
		bad.append("under_dig.json: a seam must be smaller than its block and a pocket's block at least 5")
	for k in ["stone_chance", "pocket_chance"]:
		if float(s[k]) < 0.0 or float(s[k]) > 1.0:
			bad.append("under_dig.json: %s is 0 to 1" % k)
	for band in Land.bands():
		if float(s["roof"].get(band, -1.0)) < 0.0 or float(s["roof"].get(band, -1.0)) > 0.2:
			bad.append("under_dig.json: the roof of %s falls with a chance of 0 to 0.2" % band)
		var rows: Array = dat["pockets"].get(band, [])
		if rows.is_empty():
			bad.append("under_dig.json: there are no pockets for %s" % band)
		for r in rows:
			if float(r.get("weight", 0.0)) <= 0.0 or str(r.get("text", "")) == "" or not (r.has("gold") or r.has("materials")):
				bad.append("under_dig.json: a pocket of %s needs a weight, a text and gold or materials" % band)
			for m in r.get("materials", {}):
				if not GameMaterials.has(str(m)):
					bad.append("under_dig.json: a pocket gives the unknown material %s" % m)
	for id in dat["lands"]:
		var l: Dictionary = dat["lands"][id]
		if Land.land(str(id)).is_empty():
			bad.append("under_dig.json: %s is no land of underworld.json" % id)
		if not GameMine.data()["layers"].any(func(y): return str(y["id"]) == str(l.get("layer", ""))):
			bad.append("under_dig.json: %s names no layer of mining.json" % id)
		if float(l.get("chance", -1.0)) < 0.0 or float(l.get("chance", 2.0)) > 1.0 or (l.get("ores", []) as Array).is_empty():
			bad.append("under_dig.json: %s needs a chance of 0 to 1 and ores" % id)
		for o in l.get("ores", []):
			if not GameMaterials.has(str(o["id"])) or not dat["ore_colors"].has(str(o["id"])) or float(o["weight"]) <= 0.0:
				bad.append("under_dig.json: the ore %s of %s needs to be a material with a colour and a weight" % [o["id"], id])
	for id in Land.data()["caverns"]:   # the lair stays shut: its rock is no land that is dug
		var c: Dictionary = Land.data()["caverns"][id]
		if bool(c.get("lair", false)) and dat["lands"].has(str(c["land"])):
			bad.append("under_dig.json: the rock of the lair %s must not be dug" % id)
	for k in ["dug", "ore", "pocket", "list_gold", "list_material", "seam", "face", "not_rock", "already", "closed", "edge", "root", "settled", "wet", "hot", "cap"]:
		if not dat["text"].has(k):
			bad.append("under_dig.json: text.%s is missing" % k)
	return bad
