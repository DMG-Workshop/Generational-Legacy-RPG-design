## What the open world shows of being noticed (GameSneak; colours in data/world/sneak.json `look`): a ! on a red plate over a creature that
## has just noticed the heir, a ? on a pale round one over a creature that looks for them, the word on the heir's own state over their head
## (an eye shut, half open or open, and the word, so colour is never the only cue), and, while they sneak, a thin ring round each creature
## that has not noticed them: how near it would, longer the way it looks. Drawing only, for both views: it reads, never writes.
extends RefCounted

const Kit := preload("res://ui/play/ui_kit.gd")
const SpriteArt := preload("res://ui/play/sprite_art.gd")
const EDGE := Color(0.08, 0.06, 0.06, 0.9)
const PALE := Color(1.0, 0.97, 0.88)
const RING_POINTS := 28


static func color(key: String) -> Color:
	var c: Array = GameSneak.data()["look"][key]
	return Color(float(c[0]), float(c[1]), float(c[2]))


## Draws all of it. `spot(x, z, tall, creature)` gives the screen point `tall` tiles over the ground at a point (tiles), `drawn(uid, x, z)` where
## a creature is drawn just now, `heir_at` the heir's own point; `lift` is how many pixels a creature's level tag takes over its head.
static func paint(c: Control, sb: GameSandbox, cell: float, spot: Callable, drawn: Callable, heir_at: Vector2, lift: float, font_size: int) -> void:
	var me := sb.heir_point()
	for r in GameSneak.rings(sb):
		if GameWeatherFx.seen_by_heir(sb.d, me, r["x"], r["z"]):
			_ring(c, r, drawn.call(r["uid"], r["x"], r["z"]), spot, cell)
	var guarded: Dictionary = sb.d.town_alarm.get("foes", {})
	for m in GameSneak.marks(sb):
		if guarded.has(m["uid"]) or not GameWeatherFx.seen_by_heir(sb.d, me, m["x"], m["z"]):
			continue   # (a town's guards are after it: it has their mark)
		var at: Vector2 = drawn.call(m["uid"], m["x"], m["z"])
		_mark(c, (spot.call(at.x, at.y, _tall(str(m["id"])), true) as Vector2) - Vector2(0, lift), str(m["sign"]), clampf(cell * 0.34, 9.0, 22.0))
	var word := GameSneak.shown(sb)
	if word != "":
		_state(c, spot.call(heir_at.x, heir_at.y, float(GameSandbox.data()["view"]["figure_tiles"]) * GameVillagers.scale_of(sb.d.heir.race_id), false), GameSneak.state(sb), word, font_size)


## How tall a kind of creature is drawn, in tiles.
static func _tall(id: String) -> float:
	var view: Dictionary = GameSandbox.data()["view"]
	var tex: Texture2D = SpriteArt.creature(id)
	if tex == null:
		return float(view["figure_tiles"])
	return minf(float(tex.get_width()) * float(view["creature_pixel"]) / 16.0, float(view["creature_max_tiles"])) * float(tex.get_height()) / float(tex.get_width())


static func _ring(c: Control, r: Dictionary, at: Vector2, spot: Callable, cell: float) -> void:
	var pts := PackedVector2Array()
	for i in RING_POINTS + 1:
		var a := TAU * float(i) / float(RING_POINTS)
		var far := float(r["front"]) if absf(angle_difference(float(r["way"]), a)) <= float(r["half"]) else float(r["back"])
		var p := at + Vector2.from_angle(a) * far
		pts.append(spot.call(p.x, p.y, 0.0, true))
	c.draw_polyline(pts, Color(EDGE, 0.35), maxf(3.0, cell * 0.1))
	c.draw_polyline(pts, Color(color("ring"), 0.6), maxf(1.5, cell * 0.05))


## A ! or a ? whose plate stands just over `p`, `r` half its height.
static func _mark(c: Control, p: Vector2, sign: String, r: float) -> void:
	var mid := p - Vector2(0, r + 5.0)
	var ink := PALE
	if sign == "!":
		var plate := PackedVector2Array([Vector2(0, -r * 1.25), Vector2(r * 0.95, 0), Vector2(0, r * 1.25), Vector2(-r * 0.95, 0)])
		for i in plate.size():
			plate[i] += mid
		c.draw_colored_polygon(plate, color("alert"))
		plate.append(plate[0])
		c.draw_polyline(plate, EDGE, 2.0)
	else:
		ink = EDGE
		c.draw_circle(mid, r, EDGE)
		c.draw_circle(mid, r - 2.0, color("search"))
	var font := ThemeDB.fallback_font
	var fs := maxi(10, int(r * 1.7))
	var w := font.get_string_size(sign, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var foot := mid + Vector2(-w * 0.5, font.get_ascent(fs) * 0.5 - font.get_descent(fs) * 0.4)
	c.draw_string_outline(font, foot, sign, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 3, ink)
	c.draw_string(font, foot, sign, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, ink)


## The heir's state on a dark chip over `p`: an eye and the word.
static func _state(c: Control, p: Vector2, state: String, word: String, fs: int) -> void:
	var font := ThemeDB.fallback_font
	var ink := color({"seen": "alert", "sought": "search"}.get(state, "unseen")).lightened(0.35 if state == "seen" else 0.0)
	var sz := font.get_string_size(word, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
	var eye := float(fs) * 1.1
	var box := Rect2(p + Vector2(-(sz.x + eye + 12.0) * 0.5, -sz.y - 8.0), Vector2(sz.x + eye + 12.0, sz.y + 4.0))
	c.draw_rect(box, Color(0.04, 0.04, 0.07, 0.78))
	c.draw_rect(box, Color(ink, 0.8), false, 1.0)
	c.draw_string(font, box.position + Vector2(eye + 8.0, 2.0 + font.get_ascent(fs)), word, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, ink)
	var mid := box.position + Vector2(4.0 + eye * 0.5, box.size.y * 0.5)
	var open := {"seen": 0.34, "sought": 0.17}.get(state, 0.0) as float
	var lower := PackedVector2Array()
	var upper := PackedVector2Array()
	for i in 9:
		var k := float(i) / 8.0
		var bow := sin(k * PI) * eye
		lower.append(mid + Vector2((k - 0.5) * eye, bow * (open if open > 0.0 else 0.22)))
		upper.append(mid + Vector2((k - 0.5) * eye, -bow * open))
	c.draw_polyline(lower, ink, 1.5)
	if open > 0.0:
		c.draw_polyline(upper, ink, 1.5)
		c.draw_circle(mid, eye * open * 0.55, ink)
	else:   # shut: lashes
		for k in [-0.28, 0.0, 0.28]:
			var from := mid + Vector2(k * eye, eye * (0.22 - 0.3 * absf(k)))
			c.draw_line(from, from + Vector2(k * eye * 0.4, eye * 0.18), ink, 1.5)
