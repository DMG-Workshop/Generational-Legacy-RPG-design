## The open world's camera state (runtime only, never saved but for the zoom and the 2.5D view's turn, which live in settings.cfg): where the view
## is centred, how fast it is moving, the look-ahead, the player's own look offset (the numpad), and the eased zoom. The
## arithmetic is GameCamera's (core, tested without a screen); the numbers are the `camera` block of data/world/sandbox.json.
## sandbox_screen.gd calls `update` once a frame and draws and hit-tests from `centre`.
extends RefCounted

const UiSettings := preload("res://ui/play/ui_settings.gd")
const WorldInput := preload("res://ui/play/world_input.gd")
const ZOOM_KEY := "world_zoom"
const TURN_KEY := "world_turn"

var pos := Vector2.ZERO        # the follow's position, in tiles (a tile's top-left is its whole number)
var vel := Vector2.ZERO
var ahead := Vector2.ZERO      # the look-ahead now (eased)
var look := Vector2.ZERO       # where the player has asked to look from the heir (numpad), as set
var look_shown := Vector2.ZERO # the same, eased
var centre := Vector2.ZERO     # what is drawn: pos + ahead + look, held inside the world and on the pixel grid
var started := false
var space_key := ""
var walk_left := 0.0           # seconds the look-ahead still holds after the heir's last step
var zoom_goal := -1.0          # the zoom being eased to; -1 when none is
var stored_zoom := -1.0        # the zoom last written to settings.cfg
var snapped_last := false      # the last update put the view on the heir instead of sliding (a test and the screen read it)
var turns := 0                 # the 2.5D view's quarter turns from its own yaw (any whole number: it turns on the way it was asked; see turn_by)
var _bounds_key := ""
var _bounds := Rect2()


## The point of the heir the camera follows: the middle of their tile.
static func target_of(heir: Vector2i) -> Vector2:
	return Vector2(heir) + Vector2(0.5, 0.5)


## The view's centre less the heir's tile corner, as drawn. A heir who has been put somewhere new since the last frame (a gate,
## a door, a test) is where the next frame will put the view, so that is what is answered: clicks never aim at a stale view.
func offset_for(heir: Vector2i, key: String) -> Vector2:
	var target := target_of(heir)
	if not started or key != space_key or (pos - target).length() > float(GameCamera.setting("snap_tiles")):
		return target - Vector2(heir) + look
	return centre - Vector2(heir)


## Puts the view on `target` at once: no glide, no look-ahead, no look offset.
func snap_to(target: Vector2) -> void:
	pos = target
	vel = Vector2.ZERO
	ahead = Vector2.ZERO
	started = true
	walk_left = 0.0


## One frame. `target` is where the heir is (target_of), `key` names the space (the open world or an interior's id), so a
## change of space puts the view on them; `half` is half the view in tiles, `bounds` the tiles of the space and `cell`/`area`
## the pixel size of a tile and of the map area. Returns the centre to draw from.
func update(dt: float, target: Vector2, facing: Vector2i, stepped: bool, key: String, half: Vector2, bounds: Rect2, cell: float, area: Vector2) -> Vector2:
	var c: Dictionary = GameCamera.data()
	dt = minf(dt, float(c["max_dt"]))
	snapped_last = false
	if not started or key != space_key:
		snap_to(target)
		look = Vector2.ZERO
		look_shown = Vector2.ZERO
		space_key = key
		snapped_last = true
	else:
		if stepped:
			walk_left = float(c["walk_hold_seconds"])
		else:
			walk_left = maxf(0.0, walk_left - dt)
		var r := GameCamera.follow(pos, vel, target, dt, WorldInput.camera_follow_seconds(), float(c["dead_zone"]), float(c["snap_tiles"]))
		pos = r["pos"]
		vel = r["vel"]
		if bool(r["snapped"]):
			ahead = Vector2.ZERO
			look_shown = look
			snapped_last = true
	var glide := UiSettings.motion_time(float(c["look_ahead_seconds"]))
	var goal := GameCamera.ahead_goal(facing, walk_left > 0.0, float(c["look_ahead"]))
	ahead = GameCamera.ease_vec(ahead, goal if glide > 0.0 else Vector2.ZERO, dt, glide)   # locked to the heir with reduced motion: no look-ahead either
	look_shown = GameCamera.ease_vec(look_shown, look, dt, glide)
	var margin := float(c["edge_margin"]) if key == "world" else float(c["interior_margin"])
	var want := GameCamera.clamp_centre(pos + ahead + look_shown, half, bounds, margin)
	centre = GameCamera.snap_to_pixels(want, cell, area)
	return centre


## The bounds of a space in tiles (cached by its key): the world's square, or the box round an interior's cells.
func bounds_for(key: String, cells: Dictionary) -> Rect2:
	if key == _bounds_key:
		return _bounds
	_bounds_key = key
	if key == "world":
		_bounds = Rect2(GameWorldGen.bounds())
		return _bounds
	if GameUnderworld.is_under(key):   # (its cells are only the ground round the heir)
		_bounds = Rect2(Vector2.ZERO, Vector2(GameUnderLand.size(GameUnderLand.band_of(key))))
		return _bounds
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for k in cells:
		var t := Vector2(GameInterior._parse(k))
		lo = Vector2(minf(lo.x, t.x), minf(lo.y, t.y))
		hi = Vector2(maxf(hi.x, t.x + 1.0), maxf(hi.y, t.y + 1.0))
	_bounds = Rect2(lo, hi - lo) if lo.x < INF else Rect2(0, 0, 1, 1)
	return _bounds


# ---------------------------------------------------------------- zoom

## Asks for `steps` clicks of zoom from the zoom being eased to (or the current one).
func zoom_by(zoom: float, steps: int) -> void:
	zoom_goal = WorldInput.zoom_after(zoom_goal if zoom_goal > 0.0 else zoom, steps)


## The zoom after a frame of easing toward the goal (the current one when there is none).
func zoom_step(zoom: float, dt: float) -> float:
	if zoom_goal <= 0.0:
		return zoom
	var z := GameCamera.ease_float(zoom, zoom_goal, minf(dt, float(GameCamera.setting("max_dt"))), UiSettings.motion_time(GameCamera.setting("zoom_seconds")))
	if is_equal_approx(z, zoom_goal):
		z = zoom_goal
		zoom_goal = -1.0
	return z


## The zoom kept in settings.cfg, held between the limits; `fallback` when there is none or the value is not a number.
static func saved_zoom(fallback: float) -> float:
	var v: Variant = UiSettings.stored(ZOOM_KEY, null)
	if typeof(v) != TYPE_FLOAT and typeof(v) != TYPE_INT:
		return fallback
	var z := float(v)
	if is_nan(z) or is_inf(z):
		return fallback
	return clampf(z, WorldInput.setting("zoom_min"), WorldInput.setting("zoom_max"))


## Writes the zoom to settings.cfg once it has settled (not while it eases or a pinch is on), and only when it changed.
func remember_zoom(zoom: float, settled: bool) -> void:
	if not settled or zoom_goal > 0.0 or is_equal_approx(zoom, stored_zoom):
		return
	stored_zoom = zoom
	UiSettings.store(ZOOM_KEY, snappedf(zoom, 0.001))


# ---------------------------------------------------------------- the 2.5D view's turn

## Turns the 2.5D view on by `steps` quarter turns (1: the camera one place round to the right) and keeps it in settings.cfg.
func turn_by(steps: int) -> void:
	turns += steps
	UiSettings.store(TURN_KEY, posmod(turns, 4))


## Turns it back to its own yaw, the shorter way round.
func turn_back() -> void:
	var q := posmod(turns, 4)
	if q != 0:
		turn_by(-q if q <= 2 else 1)


## The turn kept in settings.cfg (0 to 3); 0 when there is none or the value is no quarter turn.
static func saved_turn() -> int:
	var v: Variant = UiSettings.stored(TURN_KEY, 0)
	if (typeof(v) != TYPE_INT and typeof(v) != TYPE_FLOAT) or is_nan(float(v)) or float(v) != floorf(float(v)) or float(v) < 0.0 or float(v) > 3.0:
		return 0
	return int(v)
