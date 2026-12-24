## A town of the house's that has fallen to a host (GameWatch, GameTownGuard.scars_in), rendering only: boards nailed over some of its doors
## and thin smoke over the roofs, until the year after. The pictures are made once, when the first town falls; with none nothing is made.
extends RefCounted

const UiSettings := preload("res://ui/play/ui_settings.gd")

static var _boards: Texture2D
static var _smoke: Texture2D


## Three planks across a doorway, 16 x 16.
static func boards() -> Texture2D:
	if _boards == null:
		var img := Image.create_empty(16, 16, false, Image.FORMAT_RGBA8)
		var ink := Color(0.13, 0.09, 0.08)
		var wood := [Color(0.63, 0.45, 0.27), Color(0.55, 0.38, 0.22), Color(0.68, 0.5, 0.31)]
		for i in 3:
			for x in 16:
				var y := 2 + i * 5 + [x / 6, 2 - x / 6, x / 9][i] as int
				for k in 4:
					if y + k < 16:
						img.set_pixel(x, y + k, ink if k == 0 or k == 3 or x == 0 or x == 15 else ((wood[i] as Color).lightened(0.12) if k == 1 else wood[i]))
			img.set_pixel(2, 4 + i * 5 if i != 1 else 10, Color(0.75, 0.75, 0.8))
		_boards = ImageTexture.create_from_image(img)
	return _boards


## A column of smoke, thinner toward its top, 16 x 32.
static func smoke() -> Texture2D:
	if _smoke == null:
		var img := Image.create_empty(16, 32, false, Image.FORMAT_RGBA8)
		for y in 32:
			var up := float(31 - y) / 31.0
			var mid := 7.5 + sin(up * 7.0) * 2.2 * up
			var r := 2.0 + 4.0 * up
			for x in 16:
				var off := absf(float(x) - mid) / r
				if off < 1.0:
					img.set_pixel(x, y, Color(0.3 + 0.35 * up, 0.29 + 0.35 * up, 0.31 + 0.35 * up, (1.0 - off * off) * 0.95 * (1.0 - up * 0.8)))
		_smoke = ImageTexture.create_from_image(img)
	return _smoke


## One building from above; `at` is the screen's corner of the tile before its door.
static func paint_scar(c: CanvasItem, b: Dictionary, at: Vector2, cell: float, dim: Color) -> void:
	c.draw_texture_rect(boards(), Rect2(at + Vector2(-cell * 0.3, -cell * 1.6), Vector2(cell * 1.6, cell * 1.5)), false, dim)
	c.draw_texture_rect(smoke(), Rect2(at + Vector2(cell * _side(b), -cell * 7.0 - _drift(b) * cell), Vector2(cell * 2.4, cell * 4.8)), false, dim)


static func _side(b: Dictionary) -> float:
	return -2.2 if absi(hash(str(b["id"]))) % 2 == 0 else 0.9


static func _drift(b: Dictionary) -> float:
	return 0.0 if UiSettings.reduced_motion() else 0.12 * sin(float(Time.get_ticks_msec()) / 1400.0 + float(int(b["x"])))


## The same for the 2.5D picture, as its props.
static func props(d: GameDynasty, view: Rect2i, tint: Color) -> Array:
	var out: Array = []
	for b in GameTownGuard.scars_in(d, view):
		var door: Vector2i = b["door"]
		out.append({"key": "scar_%s" % b["id"], "kind": "scar", "tex": boards(), "x": float(door.x) + 0.5, "z": float(door.y) + 0.06, "h": 1.6, "tint": tint})
		out.append({"key": "smoke_%s" % b["id"], "kind": "scar", "tex": smoke(), "x": float(door.x) + 1.3 + _side(b), "z": float(door.y) - 0.6, "y": 2.4, "h": 5.0, "tint": tint})
	return out
