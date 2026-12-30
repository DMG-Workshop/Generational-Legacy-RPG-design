## The creatures' own life as the open world shows it (GameBeastLife; colours and sizes in data/creatures/life.json `look`): z's over one
## asleep, two crossed claws over one in a brawl and a flash across one just struck, a gold crest over the leader of a pack, a drop of sweat by
## one that has lost heart, and a puff of dust where one fell. Each is a shape of its own on a dark edge, so colour is never the only cue. How a
## creature stands (low, large, leaning into a blow) the screen draws itself. Drawing only, for both views: it reads, never writes.
extends RefCounted

const UiSettings := preload("res://ui/play/ui_settings.gd")
const EDGE := Color(0.08, 0.06, 0.06, 0.9)


static func color(key: String) -> Color:
	var c: Array = GameBeastLife.data()["look"][key]
	return Color(float(c[0]), float(c[1]), float(c[2]))


## Draws the marks. `spot(x, z, tall, creature)` gives the screen point `tall` tiles over the ground, `drawn(uid, x, z)` where a creature is
## drawn just now, `tall_of(id)` how tall its kind is; `lift` is how many pixels its level tag takes over its head.
static func paint(c: Control, sb: GameSandbox, cell: float, spot: Callable, drawn: Callable, tall_of: Callable, lift: float) -> void:
	var flash := int(GameBeastLife.data()["look"]["flash_ticks"])
	var me := sb.heir_point()
	var r := clampf(cell * 0.25, 7.0, 16.0)
	var guarded: Dictionary = sb.d.town_alarm.get("foes", {})
	var noticed := {}
	for n in GameSneak.marks(sb):
		noticed[n["uid"]] = true
	for m in GameBeastLife.marks(sb):
		if not GameWeatherFx.seen_by_heir(sb.d, me, m["x"], m["z"]):
			continue
		var sign := str(m["sign"])
		if sign == "fallen":
			_dust(c, spot.call(m["x"], m["z"], 0.0, true), cell, float(m["struck"]) / float(GameBeastLife.data()["look"]["fallen_ticks"]))
			continue
		var at: Vector2 = drawn.call(m["uid"], m["x"], m["z"])
		var tall := float(tall_of.call(str(m["id"]))) * float(m["scale"]) * float(m["low"])
		var head: Vector2 = spot.call(at.x, at.y, tall, true)
		var over := head - Vector2(0, lift + r + 4.0)
		match sign:
			"leader":
				if not noticed.has(m["uid"]) and not guarded.has(m["uid"]):   # (its ! or ? stands there now)
					_crest(c, over, r)
			"sleep":
				_z(c, over + Vector2(r * (1.7 if m["leader"] else 0.4), 0), r)   # (beside a leader's crest)
			"brawl":
				_claws(c, over - Vector2(0, r * 0.4), r * 1.15)
				if int(m["struck"]) < flash and UiSettings.motion_time(1.0) > 0.0:
					_blow(c, head.lerp(spot.call(at.x, at.y, 0.0, true), 0.5), cell)
			"shaken":
				_sweat(c, head + Vector2(r * 1.8, r * 0.6), r * 0.8)


## Three points on a band: the crest of a leader.
static func _crest(c: Control, p: Vector2, r: float) -> void:
	var pts := PackedVector2Array([Vector2(-1.1, -0.7), Vector2(-0.5, 0.0), Vector2(0.0, -1.0), Vector2(0.5, 0.0), Vector2(1.1, -0.7), Vector2(0.85, 0.8), Vector2(-0.85, 0.8)])
	for i in pts.size():
		pts[i] = p + pts[i] * r
	c.draw_colored_polygon(pts, color("leader"))
	pts.append(pts[0])
	c.draw_polyline(pts, EDGE, 2.0)


## Three z's, each larger and further up; they drift where motion is allowed.
static func _z(c: Control, p: Vector2, r: float) -> void:
	var t := UiSettings.motion_time(1.0) * fposmod(float(Time.get_ticks_msec()) / 2400.0, 1.0)
	for k in 3:
		var s := r * (0.42 + 0.2 * k)
		var o := p + Vector2(r * (0.95 * k - 0.2 + 0.25 * sin((t + 0.33 * k) * TAU)), r * (0.7 - 1.15 * k))
		var line := PackedVector2Array([o + Vector2(-s, -s), o + Vector2(s, -s), o + Vector2(-s, s), o + Vector2(s, s)])
		c.draw_polyline(line, EDGE, maxf(4.0, s * 0.75))
		c.draw_polyline(line, color("sleep"), maxf(1.8, s * 0.34))


## Two claws crossed.
static func _claws(c: Control, p: Vector2, r: float) -> void:
	for pass_ in 2:
		for side in [-1.0, 1.0]:
			var line := PackedVector2Array()
			for i in 6:
				var k := float(i) / 5.0
				line.append(p + Vector2(side * lerpf(-r, r * 0.9, k), lerpf(-r, r * 0.8, k) - sin(k * PI) * r * 0.3))
			if pass_ == 0:
				c.draw_polyline(line, EDGE, maxf(5.0, r * 0.62))
			else:
				c.draw_polyline(line, color("brawl"), maxf(2.2, r * 0.3))


## A blow across the one struck.
static func _blow(c: Control, mid: Vector2, cell: float) -> void:
	for k in 2:
		var d := Vector2(cell * 0.38, -cell * 0.3).rotated(0.35 * k)
		var o := Vector2(0, cell * 0.22 * k)
		c.draw_line(mid - d + o, mid + d + o, EDGE, maxf(4.0, cell * 0.12))
		c.draw_line(mid - d + o, mid + d + o, Color(1.0, 0.96, 0.8), maxf(2.0, cell * 0.06))


static func _sweat(c: Control, p: Vector2, r: float) -> void:
	for k in 2:
		var o := p + Vector2(r * 0.9 * k, r * 0.9 * k)
		var pts := PackedVector2Array([o + Vector2(0, -r), o + Vector2(r * 0.5, r * 0.1), o + Vector2(0, r * 0.6), o + Vector2(-r * 0.5, r * 0.1)])
		c.draw_colored_polygon(pts, color("shaken"))
		pts.append(pts[0])
		c.draw_polyline(pts, EDGE, 1.5)


## Dust where one fell, `k` (0 to 1) of its time gone.
static func _dust(c: Control, p: Vector2, cell: float, k: float) -> void:
	for i in 5:
		var way := Vector2.from_angle(PI + PI * float(i) / 4.0)
		c.draw_circle(p + way * Vector2(1.0, 0.6) * cell * (0.25 + 0.5 * k), cell * 0.16 * (1.0 - 0.5 * k), Color(0.86, 0.82, 0.74, 0.8 * (1.0 - k)))
