## The fingers on the sandbox screen (ui/play/touch_controls.gd): a finger landing in the left part of the view becomes the
## stick, drawn where it landed, and pushes by how far it has moved (nothing inside the dead zone, a full push at the
## radius, never more); fingers elsewhere, or a second finger, are spares; two spares pinch the zoom within its limits; a
## released finger is forgotten and its index can be used again; and the data the stick needs is valid.
## Run: godot --headless --path . -s res://tests/test_game_touch_controls.gd
extends SceneTree

const TouchControls := preload("res://ui/play/touch_controls.gd")
const WorldInput := preload("res://ui/play/world_input.gd")

var fails := 0
var checks := 0
var area := Vector2(800, 600)


func ok(cond: bool, what: String) -> void:
	checks += 1
	if not cond:
		fails += 1
		print("FAIL: ", what)


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	GameData.load_all()
	test_data()
	test_stick()
	test_spares()
	test_pinch()
	test_home()
	print("touch controls tests: %d checks, %d failures" % [checks, fails])
	quit(1 if fails > 0 else 0)


func test_data() -> void:
	var share := WorldInput.setting("stick_zone_share")
	ok(share > 0.0 and share < 1.0, "the stick zone is part of the view, not none or all of it")
	ok(WorldInput.validate().is_empty(), "the input data is valid (%s)" % str(WorldInput.validate()))


func test_stick() -> void:
	var t := TouchControls.new()
	ok(not t.steering() and t.move() == Vector2.ZERO, "no finger, no push")
	t.touch(0, Vector2(100, 300), true, area)
	ok(t.steering() and t.origin == Vector2(100, 300), "a finger in the left part steers, from where it landed")
	ok(t.move() == Vector2.ZERO, "a finger that has not moved pushes nothing")
	var radius := WorldInput.setting("touch_stick_radius_px")
	t.drag(0, Vector2(100 + radius, 300))
	ok(t.move().x > 0.99 and absf(t.move().y) < 0.01, "a finger a radius to the right is a full push to the right")
	t.drag(0, Vector2(100 + radius * 0.5, 300))
	ok(t.move().x > 0.0 and t.move().x < 1.0, "half a radius is a push between none and full")
	t.drag(0, Vector2(100 + radius * 0.05, 300))
	ok(t.move() == Vector2.ZERO, "a finger inside the dead zone pushes nothing")
	t.drag(0, Vector2(100 + radius * 6.0, 300))
	ok(t.move().length() <= 1.0001, "a finger far beyond the radius is never more than a full push")
	ok(t.knob().distance_to(t.origin) <= radius + 0.001, "the knob stays within the stick's radius")
	t.drag(0, Vector2(100, 300 - radius))
	ok(t.move().y < -0.99, "a finger a radius up is a full push up")
	t.touch(0, Vector2(100, 300), false, area)
	ok(not t.steering() and t.move() == Vector2.ZERO, "lifting the finger stops the push")
	t.touch(0, Vector2(120, 320), true, area)
	ok(t.steering() and t.origin == Vector2(120, 320), "the same finger index can steer again")


func test_spares() -> void:
	var t := TouchControls.new()
	t.touch(3, Vector2(700, 300), true, area)
	ok(not t.steering() and t.fingers() == 1, "a first finger on the right is a spare, not the stick")
	t.touch(0, Vector2(100, 300), true, area)
	ok(t.steering() and t.fingers() == 2, "a finger on the left still steers with a spare down")
	t.touch(1, Vector2(150, 350), true, area)
	ok(t.stick == 0 and t.fingers() == 3, "a second finger on the left does not take the stick over")
	t.touch(0, Vector2(100, 300), false, area)
	ok(not t.steering() and t.fingers() == 2, "lifting the steering finger leaves the spares")
	t.touch(3, Vector2(700, 300), false, area)
	t.touch(1, Vector2(150, 350), false, area)
	ok(t.fingers() == 0, "every finger lifted leaves none")
	t.drag(9, Vector2(5, 5))
	ok(t.fingers() == 0, "a drag from an unknown finger changes nothing")


func test_pinch() -> void:
	var t := TouchControls.new()
	ok(t.pinch(1.0) == 1.0, "no fingers, no pinch")
	t.touch(1, Vector2(500, 300), true, area)
	ok(t.pinch(1.0) == 1.0, "one spare finger does not pinch")
	t.touch(2, Vector2(600, 300), true, area)
	ok(is_equal_approx(t.pinch(1.0), 1.0), "two fingers just down have not moved apart yet")
	t.drag(2, Vector2(700, 300))
	var wider := t.pinch(1.0)
	ok(wider > 1.0, "fingers moving apart zoom in")
	ok(is_equal_approx(wider, WorldInput.pinch_zoom(1.0, 100.0, 200.0)), "by the amount the data says")
	t.drag(2, Vector2(520, 300))
	ok(t.pinch(1.0) < 1.0, "fingers moving together zoom out")
	t.drag(2, Vector2(5000, 300))
	ok(t.pinch(1.0) <= WorldInput.setting("zoom_max") and t.pinch(1.0) >= WorldInput.setting("zoom_min"), "a pinch never goes past the zoom limits")
	t.touch(2, Vector2(520, 300), false, area)
	ok(t.pinch(1.0) == 1.0, "lifting one finger ends the pinch")


## The resting thumb stick of a phone layout (roadmap item 34).
func test_home() -> void:
	var home := TouchControls.home_for(area)
	ok(home.x > 0.0 and home.x < area.x * WorldInput.setting("stick_zone_share") and home.y > area.y * 0.5 and home.y < area.y, "the resting stick is in the lower left of the view: %s" % str(home))
	var tiny := TouchControls.home_for(Vector2(120, 100))
	ok(tiny.x >= 0.0 and tiny.x <= 120.0 and tiny.y >= 0.0 and tiny.y <= 100.0, "and never off even a tiny view")
	var plain := TouchControls.new()
	plain.touch(0, home + Vector2(20, 10), true, area)
	ok(plain.steering() and plain.origin == home + Vector2(20, 10), "with no resting stick (a mouse layout) a finger steers from where it landed, as before")
	var h := TouchControls.new()
	h.home = home
	h.touch(0, home + Vector2(25, -15), true, area)
	ok(h.steering() and h.origin == home, "a finger on the resting stick steers from its middle")
	h.drag(0, home + Vector2(WorldInput.setting("touch_stick_radius_px"), 0))
	ok(h.move().x > 0.99, "pushed a radius right from the middle it is a full push right, not a push from where it landed")
	ok(h.knob().distance_to(home) <= WorldInput.setting("touch_stick_radius_px") + 0.001, "and the knob stays within the radius of the base")
	var away := TouchControls.new()
	away.home = home
	var far_in_zone := Vector2(area.x * 0.4, 40)
	away.touch(0, far_in_zone, true, area)
	ok(away.steering() and away.origin == far_in_zone, "a finger elsewhere in the left part still steers from where it landed")
	var right := TouchControls.new()
	right.home = home
	right.touch(0, Vector2(area.x * 0.9, area.y * 0.5), true, area)
	ok(not right.steering() and right.fingers() == 1, "and one on the right is a spare")
	var second := TouchControls.new()
	second.home = home
	second.touch(0, Vector2(area.x * 0.4, 40), true, area)
	second.touch(1, home, true, area)
	ok(second.stick == 0 and second.fingers() == 2, "a second finger on the base does not take the stick from the first")
	ok(WorldInput.validate().is_empty(), "the input data with the stick's home is sound (%s)" % str(WorldInput.validate()))
