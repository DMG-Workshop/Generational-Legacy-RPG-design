## A raid on the family's ground, or a host before a town of the house's, as the open world shows it (GameHomeGuard, GameTownGuard): a mark over each raider (red, pointing down) and each guard
## out to meet them (blue, a small shield), told apart by shape as well as colour, the flash of a blow, and the raid's own event opened
## over the map once they have met. The same marks go over a town's guards out after a creature, and the creature (GameTownAlarm), with a "!" on a
## pale shield over a guard who has just seen it, the same with strokes of sound beside it as they call, and a bare "!" between two strokes over
## somebody who runs from it: told apart by shape, each light on a dark edge. The figures themselves are drawn by the screen like any creature's. Drawing only: it reads, never writes.
extends RefCounted

const EventPanel := preload("res://ui/play/event_panel.gd")
const SpriteArt := preload("res://ui/play/sprite_art.gd")
const UiSettings := preload("res://ui/play/ui_settings.gd")
const FOE := Color(0.93, 0.26, 0.2)
const GUARD := Color(0.38, 0.66, 0.98)
const EDGE := Color(0.08, 0.06, 0.06, 0.9)
const FLASH_TICKS := 2
const PALE := Color(1.0, 0.95, 0.72)
const BANG := Color(0.72, 0.1, 0.08)


## Draws the marks. `head` gives the screen point over someone's head: head.call(key, kind, x, z, tall) -> Vector2, `tall` their height
## in tiles. `lift` is how many pixels higher a raider's mark goes, where their level stands right over the head (the 2.5D view).
static func paint(c: Control, sb: GameSandbox, cell: float, head: Callable, lift: float = 0.0) -> void:
	for m in GameHomeGuard.marks(sb) + GameTownAlarm.marks(sb):
		var p: Vector2 = head.call(m["key"], m["kind"], m["x"], m["z"], _tall(m))
		var r := clampf(cell * 0.2, 5.0, 14.0)
		var foe: bool = m["foe"]
		if str(m.get("sign", "")) in ["alert", "call", "fright"]:
			_bang(c, p, str(m["sign"]), clampf(cell * 0.34, 9.0, 22.0))
			continue
		var pts := PackedVector2Array([Vector2(-r, -r), Vector2(r, -r), Vector2(0, r)] if foe else [Vector2(-r, -r), Vector2(r, -r), Vector2(r, 0.1 * r), Vector2(0, r), Vector2(-r, 0.1 * r)])
		for i in pts.size():
			pts[i] += p - Vector2(0, r + 3.0 + (lift if foe else 0.0))
		c.draw_colored_polygon(pts, FOE if foe else GUARD)
		pts.append(pts[0])
		c.draw_polyline(pts, EDGE, 1.5)
		if int(m["struck"]) < FLASH_TICKS and UiSettings.motion_time(1.0) > 0.0:   # the blow: two strokes across the one struck
			var mid := p + Vector2(0, cell * 0.6)
			for k in 2:
				var d := Vector2(cell * 0.38, -cell * 0.3).rotated(0.35 * k)
				var o := Vector2(0, cell * 0.22 * k)
				c.draw_line(mid - d + o, mid + d + o, EDGE, maxf(4.0, cell * 0.12))
				c.draw_line(mid - d + o, mid + d + o, Color(1.0, 0.96, 0.8), maxf(2.0, cell * 0.06))


## A "!" whose foot is just over the point `p` over a head, `r` half its height.
static func _bang(c: Control, p: Vector2, sign: String, r: float) -> void:
	var mid := p - Vector2(0, r + 5.0)
	var ink := BANG
	if sign == "fright":
		ink = PALE
	else:
		var plate := PackedVector2Array([Vector2(-r * 0.8, -r), Vector2(r * 0.8, -r), Vector2(r * 0.8, r * 0.35), Vector2(0, r * 1.15), Vector2(-r * 0.8, r * 0.35)])
		for i in plate.size():
			plate[i] += mid
		c.draw_colored_polygon(plate, PALE)
		plate.append(plate[0])
		c.draw_polyline(plate, EDGE, 2.0)
	var bar := PackedVector2Array([Vector2(-r * 0.2, -r * 0.8), Vector2(r * 0.2, -r * 0.8), Vector2(r * 0.1, r * 0.15), Vector2(-r * 0.1, r * 0.15)])
	for i in bar.size():
		bar[i] += mid
	if sign == "fright":   # (no plate behind it: a dark edge of its own)
		c.draw_polyline(bar + PackedVector2Array([bar[0]]), EDGE, 4.0)
		c.draw_circle(mid + Vector2(0, r * 0.5), r * 0.19 + 2.0, EDGE)
	c.draw_colored_polygon(bar, ink)
	c.draw_circle(mid + Vector2(0, r * 0.5), r * 0.19, ink)
	if sign == "alert":
		return
	for side in [-1.0, 1.0]:   # strokes beside it: of the shout, or of the fright
		for k in (2 if sign == "call" else 1):
			var from := mid + Vector2(side * r * 1.1, (-0.5 + 0.55 * k) * r)
			var to := from + Vector2(side * r * 0.6, (-0.3 + 0.45 * k) * r)
			c.draw_line(from, to, EDGE, 4.0)
			c.draw_line(from, to, PALE, 2.0)


## How tall a figure is drawn, in tiles (as the screen draws a creature or a person).
static func _tall(m: Dictionary) -> float:
	var view: Dictionary = GameSandbox.data()["view"]
	var tex: Texture2D = SpriteArt.creature(str(m["id"])) if m["kind"] == "creature" else null
	if tex == null:
		return float(view["figure_tiles"]) * float(m.get("scale", 1.0))
	return minf(float(tex.get_width()) * float(view["creature_pixel"]) / 16.0, float(view["creature_max_tiles"])) * float(tex.get_height()) / float(tex.get_width())


## Whether the raid's event is open over the map.
static func asking(screen: Control) -> bool:
	return screen.has_node("RaidEvent") and not screen.get_node("RaidEvent").is_queued_for_deletion()


## Opens the raid's event over the map when it asks to be settled (GameHomeGuard.ready). The panel is the life screen's own, so its
## choices, odds and outcomes are too; the world waits while it is up. True when it opened.
static func ask(screen: Control, sb: GameSandbox, on_change: Callable) -> bool:
	if asking(screen) or sb.d.battle != null or not (GameHomeGuard.ready(sb) or GameTownGuard.ready(sb)):
		return false
	var p := EventPanel.new()
	p.name = "RaidEvent"
	p.dynasty = sb.d
	p.on_change = on_change
	screen.add_child(p)
	return true
