## What moves and burns in the family's settlements (GameSettle; rendering only): the fire on the green of a camp, the settlers' cart in the
## year they came, and the smoke over each home with people in it. The buildings themselves are GameTown's, drawn as any town's; the lanes
## are drawn with the ground. With no settlement in view nothing is drawn, asked or made.
extends RefCounted

const SpriteArt := preload("res://ui/play/sprite_art.gd")
const World3DView := preload("res://ui/play/world3d_view.gd")
const PUFFS := 3

static var _puff: Texture2D = null


## What is to be drawn in `view` at the world's hour: [{what "fire", "cart" or "smoke", x, z, depth, ...}].
static func items_in(d: GameDynasty, view: Rect2i) -> Array:
	var out: Array = []
	if d.kingdom.is_empty():
		return out
	var hour := GameDay.hour(d)
	var y := GameKingdom._year(d)
	for h in GameSettle.all(d):
		if not view.grow(24).has_point(Vector2i(int(h["x"]), int(h["z"]))):
			continue
		var s: Dictionary = h["site"]
		var gx := int(s["green"][0])
		var gz := int(s["green"][1])
		if str(GameSettle.tier(int(h["homes"]))["name"]) == str(GameSettle.data()["tiers"][0]["name"]):
			out.append({"what": "fire", "x": gx, "z": gz, "depth": float(gz) + 0.8, "lit": GameDay.is_night(d) or hour < 9.0})
		var ch: Array = GameSettle.data()["cart_hours"]
		if int(s["came"]) == y and not GameWatch.occupied(h) and hour >= float(ch[0]) and hour < float(ch[1]):
			out.append({"what": "cart", "x": float(gx) + 1.6, "z": float(gz) + 0.9, "dx": -1.0, "still": true, "index": 0, "depth": float(gz) + 1.3})
		var sh: Array = GameSettle.data()["smoke_hours"]
		if hour < float(sh[0]) or hour >= float(sh[1]):
			continue
		for b in GameTown.buildings(str(h["id"])):
			if not bool(b["dark"]) and str(b["kind"]) == "house":
				out.append({"what": "smoke", "x": float(int(b["x"]) + int(b["w"])) - 0.6, "z": float(int(b["z"])) + 0.3, "depth": float(int(b["z"]) + int(b["h"])) + 0.01, "id": str(b["id"])})
	return out


static func paint(c: Control, it: Dictionary, origin: Vector2, area: Vector2, centre: Vector2, cell: float, dim: Color) -> void:
	match str(it["what"]):
		"fire":
			TownLifeArt.paint_fire(c, it, origin, area, centre, cell, dim)
		"cart":
			RoadsideArt.paint_caravan(c, it, origin, area, centre, cell, dim)
		"smoke":
			var foot := origin + (Vector2(float(it["x"]), float(it["z"])) - centre) * cell + area * 0.5
			for p in _puffs(it):
				c.draw_circle(foot + Vector2(float(p["dx"]), -float(p["up"])) * cell, float(p["r"]) * cell, Color(0.86 * dim.r, 0.86 * dim.g, 0.88 * dim.b, float(p["a"])))


## The puffs over a chimney now: each rises, widens, leans with the wind and thins. Still with reduced motion.
static func _puffs(it: Dictionary) -> Array:
	var out: Array = []
	var seed_at := float(absi(hash(str(it["id"]))) % 100) / 100.0
	var t := WorldLook.clock() * 0.16 + seed_at
	for i in PUFFS:
		var f := fposmod(t + float(i) / float(PUFFS), 1.0)
		out.append({"up": 0.1 + f * 1.7, "dx": f * f * 0.7 + sin((f + seed_at) * TAU) * 0.08, "r": 0.14 + f * 0.2, "a": 0.55 * (1.0 - f)})
	return out


## The same in 2.5D, as the view's props.
static func props(d: GameDynasty, view: Rect2i, tint: Color) -> Array:
	var out: Array = []
	var pd: Dictionary = World3DView.setting("props")
	for it in items_in(d, view):
		var key := "settle_%s_%d_%d" % [it["what"], floori(float(it["x"])), floori(float(it["z"]))]
		match str(it["what"]):
			"fire":
				out.append({"key": key, "kind": "fire", "tex": RoadsideArt.glyph_texture("campfire"), "x": float(it["x"]) + 0.5, "z": float(it["z"]) + 0.5, "h": float(pd["fire"]) * 1.2})
			"cart":
				out.append({"key": key, "kind": "caravan", "tex": RoadsideArt.glyph_texture("wagon"), "x": float(it["x"]), "z": float(it["z"]), "h": float(pd["wagon"]), "flip": true, "tint": tint})
				out.append({"key": key + "_driver", "kind": "caravan", "tex": SpriteArt.hero("human", "rogue", RoadsideArt.coat(it)), "x": float(it["x"]) - 1.15, "z": float(it["z"]) + 0.1, "h": float(pd["trader"]), "flip": true, "tint": tint})
			"smoke":
				var n := 0
				for p in _puffs(it):
					out.append({"key": "%s_%d" % [key, n], "kind": "smoke", "tex": puff(), "x": float(it["x"]) - 0.1 + float(p["dx"]), "z": float(it["z"]) + 1.4, "y": 4.3 + float(p["up"]), "h": float(p["r"]) * 2.4 * (1.0 - float(n) * 0.05), "tint": tint})
					n += 1
	return out


## The night's light of the fires, as WorldLook.glow_sources has it.
static func glows(d: GameDynasty, view: Rect2i) -> Array:
	var spec: Dictionary = GroundArt.light_data()["glow"]["glyphs"]["campfire"]
	return items_in(d, view).filter(func(it): return str(it["what"]) == "fire").map(func(it): return {"pos": Vector2(float(it["x"]) + 0.5, float(it["z"]) + 0.5), "spec": spec})


static func puff() -> Texture2D:
	if _puff == null:
		var img := Image.create_empty(8, 8, false, Image.FORMAT_RGBA8)
		for y in 8:
			for x in 8:
				var r := Vector2(float(x) - 3.5, float(y) - 3.5).length()
				if r < 3.9:
					img.set_pixel(x, y, Color(0.92, 0.92, 0.94) if r < 2.6 and y < 5 else Color(0.76, 0.76, 0.8))
		_puff = ImageTexture.create_from_image(img)
	return _puff
