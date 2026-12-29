## What a town's calendar draws over the map (rendering only: GameTownLife says what is there and when): the feast fire of a festival, and the bunting strung
## across the square on a festival day. A market day's stalls are drawn as the day market's are (SkyLife.paint_stall). Nothing here draws a die; the flicker is a
## sine of the clock and holds still under the reduced-motion option.
class_name TownLifeArt
extends RefCounted

const UiSettings := preload("res://ui/play/ui_settings.gd")
const FLAG_COLORS := [Color(0.82, 0.25, 0.22), Color(0.95, 0.8, 0.3), Color(0.3, 0.55, 0.85), Color(0.35, 0.7, 0.4), Color(0.9, 0.9, 0.85)]


static func _to_screen(p: Vector2, origin: Vector2, area: Vector2, centre: Vector2, cell: float) -> Vector2:
	return origin + (p - centre) * cell + area * 0.5


## The feast fire: a ring of stones and logs, with flames when it is lit (and a few embers when it is not yet).
static func paint_fire(c: Control, f: Dictionary, origin: Vector2, area: Vector2, centre: Vector2, cell: float, dim: Color) -> void:
	var p := _to_screen(Vector2(float(f["x"]) + 0.5, float(f["z"]) + 0.5), origin, area, centre, cell)
	var t := 0.0 if UiSettings.reduced_motion() else float(Time.get_ticks_msec()) / 1000.0
	for i in 8:   # the ring of stones
		var a := TAU * float(i) / 8.0
		c.draw_circle(p + Vector2(cos(a) * cell * 0.4, sin(a) * cell * 0.22 + cell * 0.05), cell * 0.09, Color(0.5, 0.48, 0.45) * dim)
	c.draw_line(p + Vector2(-cell * 0.28, cell * 0.12), p + Vector2(cell * 0.28, -cell * 0.04), Color(0.4, 0.27, 0.15) * dim, maxf(2.0, cell * 0.1))
	c.draw_line(p + Vector2(-cell * 0.28, -cell * 0.04), p + Vector2(cell * 0.28, cell * 0.12), Color(0.35, 0.23, 0.13) * dim, maxf(2.0, cell * 0.1))
	if bool(f.get("lit", false)):
		var flick := 0.85 + 0.15 * sin(t * 9.0 + float(f["x"]))
		c.draw_circle(p + Vector2(0, -cell * 0.1), cell * 0.75 * flick, Color(1.0, 0.7, 0.3, 0.12))
		c.draw_colored_polygon(PackedVector2Array([p + Vector2(-cell * 0.24, cell * 0.08), p + Vector2(0, -cell * 0.7 * flick), p + Vector2(cell * 0.24, cell * 0.08)]), Color(0.95, 0.45, 0.15) * dim)
		c.draw_colored_polygon(PackedVector2Array([p + Vector2(-cell * 0.13, cell * 0.08), p + Vector2(0, -cell * 0.42 * flick), p + Vector2(cell * 0.13, cell * 0.08)]), Color(1.0, 0.85, 0.35) * dim)
	else:
		c.draw_circle(p + Vector2(-cell * 0.08, 0), cell * 0.05, Color(0.9, 0.4, 0.2) * dim)
		c.draw_circle(p + Vector2(cell * 0.1, cell * 0.02), cell * 0.04, Color(0.9, 0.5, 0.2) * dim)


## A string of pennants across the square: a line `half` tiles either side of (x, z) on the row, sagging a little, a flag each tile.
static func paint_bunting(c: Control, row: Dictionary, origin: Vector2, area: Vector2, centre: Vector2, cell: float, dim: Color) -> void:
	var half := int(row.get("half", 6))
	var flags: Array = row.get("flags", FLAG_COLORS)
	var lift := cell * 1.7
	var left := _to_screen(Vector2(float(row["x"] - half), float(row["z"]) + 0.5), origin, area, centre, cell) + Vector2(0, -lift)
	var right := _to_screen(Vector2(float(row["x"] + half), float(row["z"]) + 0.5), origin, area, centre, cell) + Vector2(0, -lift)
	var steps := half * 2
	var prev := left
	for i in range(1, steps + 1):
		var u := float(i) / float(steps)
		var at := left.lerp(right, u) + Vector2(0, sin(u * PI) * cell * 0.45)
		c.draw_line(prev, at, Color(0.3, 0.22, 0.14) * dim, maxf(1.0, cell * 0.04))
		var col: Color = flags[(i + int(row.get("shift", 0))) % flags.size()]
		c.draw_colored_polygon(PackedVector2Array([at, at + Vector2(-cell * 0.14, 0), at + Vector2(-cell * 0.07, cell * 0.3)]), col * dim)
		prev = at
	c.draw_line(left, left + Vector2(0, lift), Color(0.4, 0.28, 0.16) * dim, maxf(2.0, cell * 0.08))
	c.draw_line(right, right + Vector2(0, lift), Color(0.4, 0.28, 0.16) * dim, maxf(2.0, cell * 0.08))
