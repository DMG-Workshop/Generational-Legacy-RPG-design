## The two bands under the Deep on the sandbox screen, played with the real keys (Input's key events, the screen's own `_process`), in 2.5D and from
## above: from the wyrm's lair through the gap, the three fires lit between bursts of the cracks, the Banked Door, the First Dark and its Sleeper
## fought on the map, its hoard, and back up by the stair and the Watch's hoist to the open sky; what comes at the heir on the way is fought. Then
## the pictures of the cracks (the ground is made once: a burst makes nothing anew), somebody drawn by a picture of their own, a phone's screen,
## the map of four bands, and how long a block of ground takes beside one of the Deep's.
## Run: godot --headless --path . -s res://tests/test_game_under_below_screen.gd
extends SceneTree

const SandboxScreen := preload("res://ui/play/sandbox_screen.gd")
const GraphicsSettings := preload("res://ui/play/graphics_settings.gd")
const UiSettings := preload("res://ui/play/ui_settings.gd")
const WorldInput := preload("res://ui/play/world_input.gd")
const L := preload("res://core/game/game_under_land.gd")
const U := preload("res://core/game/game_underworld.gd")
const H := preload("res://core/game/game_under_heat.gd")
const KEYS := {KEY_W: Vector2(0, -1), KEY_S: Vector2(0, 1), KEY_A: Vector2(-1, 0), KEY_D: Vector2(1, 0)}

var fails := 0
var checks := 0
var app: Node
var screen: Control
var d: GameDynasty
var held: Array = []
var fights := 0
var steps := 0
var waits := 0


class FakeSound extends Node:
	func cue(_id: String, _volume := 1.0) -> void:
		pass

	func play_event(_ev: Dictionary) -> void:
		pass


class FakeApp extends Node:
	var dynasty: GameDynasty
	var sound := FakeSound.new()

	func show_state() -> void:
		pass

	func autosave() -> void:
		pass


func ok(cond: bool, what: String) -> void:
	checks += 1
	if not cond:
		fails += 1
		print("FAIL: ", what)


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	GameData.load_all()
	WorldInput.install()
	root.size = Vector2i(1280, 720)
	for view in ["25d", "top"]:
		await test_descent(view)
	test_cracks()
	for view in ["25d", "top"]:
		await test_burst_makes_nothing(view)
	await test_blocks()
	await test_phone_and_map()
	GraphicsSettings.set_world_view("25d")
	print("under below screen tests: %d checks, %d failures" % [checks, fails])
	quit(1 if fails > 0 else 0)


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _open(view: String, seed_value: int = 21) -> void:
	GraphicsSettings.set_world_view(view)
	d = GameDynasty.new_game(seed_value, "Tess", "warrior", "faetouched", "human")
	d.pending_event = {}
	d.heir.gold = 5000
	app = FakeApp.new()
	app.dynasty = d
	app.add_child(app.sound)
	root.add_child(app)
	screen = SandboxScreen.new()
	screen.app = app
	app.add_child(screen)
	screen.size = Vector2(root.size)
	await _frames(2)
	screen.sb.creatures.clear()
	screen.set_process(false)   # (its frames are the ones this test gives it, so every run is the same)


func _close() -> void:
	app.queue_free()
	await _frames(2)


func _cell(band: String, t: Vector2i) -> String:
	return str(L.block_cells(d.seed_value, band, L.block_at(t.x, t.y)).get(GameInterior.key(t.x, t.y), ""))


func _beside(band: String, at: Vector2i) -> Vector2i:
	for a in L.SIDES:
		if L.walkable(_cell(band, at + a)):
			return at + a
	return at


func _panel(file: String) -> Control:
	for c in screen.get_children():
		if c.get_script() != null and str(c.get_script().resource_path).ends_with(file) and not c.is_queued_for_deletion():
			return c
	return null


# ---------------------------------------------------------------- the keys

func _key(code: Key, pressed: bool) -> void:
	var ev := InputEventKey.new()
	ev.keycode = code
	ev.physical_keycode = code
	ev.pressed = pressed
	Input.parse_input_event(ev)
	Input.flush_buffered_events()


func _hold(keys: Array) -> void:
	for k in held.filter(func(x): return x not in keys):
		_key(k, false)
	for k in keys.filter(func(x): return x not in held):
		_key(k, true)
	held = keys


## One press of a key, seen by the screen in the frame it comes; a fight that has begun is fought first.
func _press(code: Key) -> void:
	_hold([])
	while d.battle != null and U.here(screen.sb):
		await _fight()
	_key(code, true)
	screen._process(0.02)
	await _frames(1)
	_key(code, false)
	screen._process(0.02)
	await _frames(3)


## The key that walks toward a side of the map as the view stands, or the two together.
func _keys_for(way: Vector2i) -> Array:
	for a in KEYS:
		for b in KEYS:
			var mv: Vector2 = (KEYS[a] as Vector2) if a == b else (KEYS[a] as Vector2) + (KEYS[b] as Vector2)
			mv = mv.normalized()
			if screen.in_3d():
				mv = screen.view3d.screen_to_world(mv)
			if screen.step_for(mv) == way:
				return [a] if a == b else [a, b]
	return []


## How many steps every tile is from a goal, by ground that can be walked; round the cracks where there is a way round.
func _far(band: String, goal: Vector2i, from: Vector2i) -> Dictionary:
	for cracks in [false, true]:
		var far := {goal: 0}
		var queue: Array = [goal]
		var i := 0
		while i < queue.size():
			var c: Vector2i = queue[i]
			i += 1
			for a in L.SIDES:
				var k := _cell(band, c + a)
				if not far.has(c + a) and L.walkable(k) and (cracks or not H.is_vent(k)):
					far[c + a] = int(far[c]) + 1
					queue.append(c + a)
		if far.has(from):
			return far
	return {}


## Walks there with the keys held, a fight on the way fought out, waiting at a crack until it is dark. Whether the heir came there.
func _walk(band: String, goal: Vector2i) -> bool:
	var far := _far(band, goal, screen.sb.heir)
	var tries := 0
	while screen.sb.heir != goal and tries < 4000 and U.band(screen.sb) == band and d.state == "life":
		tries += 1
		if d.battle != null:
			_hold([])
			await _fight()
			if not far.has(screen.sb.heir):
				far = _far(band, goal, screen.sb.heir)
			continue
		d.pending_event = {}
		var at: Vector2i = screen.sb.heir
		if not far.has(at):
			far = _far(band, goal, at)
			if not far.has(at):
				return false
		var to := at
		for a in L.SIDES:
			if far.has(at + a) and int(far[at + a]) < int(far[to]):
				to = at + a
		if H.is_vent(_cell(band, to)) and not H.is_vent(_cell(band, at)):   # (as a player would: across when it has just gone dark)
			var t := H.turn(float(screen.sb.tick), H.phase(d.seed_value, band, to.x, to.y))
			if t > 0.3:
				_hold([])
				waits += 1
				screen._process(0.05)
				continue
		_hold(_keys_for(to - at))
		for i in 30:
			screen._process(0.04)
			if screen.sb.heir != at or d.battle != null:
				break
		if screen.sb.heir != at:
			steps += 1
		if steps % 20 == 0:
			await _frames(1)
	_hold([])
	await _frames(1)
	return screen.sb.heir == goal


## The fight over the map, to its end.
func _fight() -> void:
	screen._process(0.02)
	await _frames(2)
	if screen._fight == null:
		ok(false, "a fight is played over the map")
		d.battle = null
		return
	fights += 1
	var b := d.battle
	d.heir.unkillable = true   # (this is a walk through the place, not a measure of it)
	for i in 200:
		if b.result != "":
			break
		d.heir.hp = d.heir.max_hp()
		if i >= 60:   # (a beast that drinks life can outlast an heir who only strikes)
			for e in b.enemies:
				e["hp"] = mini(int(e["hp"]), 50)
		b.attack(b.enemies.find(b.enemies.filter(func(e): return int(e["hp"]) > 0)[0]))
	d.heir.unkillable = false
	ok(b.result == "victory", "the fight is won (%s: %s)" % [b.result, str(b.enemies.map(func(e): return [e["id"], e["level"], e["hp"], e["max_hp"]])) + str(b.log.slice(-6))])
	screen._fight._show_result()
	await _frames(2)
	screen._fight.app.show_state()
	d.pending_event = {}
	await _frames(2)
	ok(screen._fight == null and U.here(screen.sb), "and the map goes on where it was")


func _spot(band: String, kind: String, id: String) -> Vector2i:
	return L.spot(d.seed_value, band, kind, id)["at"]


# ---------------------------------------------------------------- the descent

func test_descent(view: String) -> void:
	await _open(view)
	fights = 0
	steps = 0
	waits = 0
	d.heir.level = 95
	d.heir.hp = d.heir.max_hp()
	U.set_down(screen.sb, "deep", Vector2i(U.cavern(screen.sb)["c"]) if U.band(screen.sb) == "deep" else _beside("deep", _spot("deep", "thing", "wyrm_hoard")))
	await _frames(3)
	screen._process(0.02)
	ok(await _walk("deep", _beside("deep", _spot("deep", "boss", "blind_wyrm"))) or U.found(d, "boss"), "%s: across the lair to the wyrm" % view)
	if d.battle == null and not U.found(d, "boss"):
		await _press(KEY_E)
	if d.battle != null:
		await _fight()
	ok(U.found(d, "boss"), "%s: the wyrm is slain" % view)
	ok(await _walk("deep", _spot("deep", "way", "gap")), "%s: to the gap" % view)
	await _press(KEY_E)
	ok(U.band(screen.sb) == "kindled", "%s: E climbs down into the Kindled Deep" % view)
	for f in ["glass_fire", "ash_fire", "deep_fire"]:
		ok(await _walk("kindled", _beside("kindled", _spot("kindled", "mark", f))), "%s: to the %s" % [view, f])
		if d.battle != null:
			await _fight()
		await _press(KEY_E)
		ok(U.found(d, "m:" + f), "%s: E lights it" % view)
	ok(await _walk("kindled", _spot("kindled", "way", "banked")), "%s: to the Banked Door" % view)
	await _press(KEY_E)
	ok(U.band(screen.sb) == "first", "%s: E goes down into the First Dark" % view)
	ok(await _walk("first", _beside("first", _spot("first", "folk", "first_voice"))), "%s: to the voice" % view)
	if d.battle != null:
		await _fight()
	await _press(KEY_E)
	var p := _panel("under_panel.gd")
	ok(p != null and p.find_child("Do_take_voice_names", true, false) != null, "%s: E speaks with it, and it has an errand" % view)
	if p != null:
		p.find_child("Do_take_voice_names", true, false).grab_focus()
		await _press(KEY_ENTER)
		ok(GameUnderFolk.state(d, "voice_names") == "taken", "%s: Enter takes it" % view)
		for b in p.find_children("*", "Button", true, false):
			if (b as Button).text == U.text("leave"):
				b.grab_focus()
		await _press(KEY_ENTER)
		ok(_panel("under_panel.gd") == null, "%s: and Enter on the last key leaves" % view)
	ok(await _walk("first", _beside("first", _spot("first", "boss", "first_sleeper"))) or U.found(d, "sleeper"), "%s: to the Sleeper" % view)
	if d.battle == null and not U.found(d, "sleeper"):
		await _press(KEY_E)
	if d.battle != null:
		ok(str(d.battle.enemies[0]["id"]) == "first_sleeper", "%s: who wakes" % view)
		await _fight()
	ok(U.found(d, "sleeper"), "%s: and is laid to rest" % view)
	ok(await _walk("first", _beside("first", _spot("first", "thing", "sleeper_hoard"))), "%s: to what the Ages left" % view)
	await _press(KEY_E)
	ok("first_ember" in d.heir.inventory, "%s: E takes it" % view)
	ok(await _walk("first", _spot("first", "way", "banked_up")), "%s: back to the stair" % view)
	await _press(KEY_E)
	ok(U.band(screen.sb) == "kindled", "%s: up" % view)
	ok(await _walk("kindled", _spot("kindled", "way", "hoist")), "%s: to the hoist" % view)
	await _press(KEY_E)
	ok(screen.sb.space == "world" and screen.sb.town_id() == "ironford", "%s: and out under the sky at Ironford (%s, %s, %s)" % [view, screen.sb.space, screen.sb.town_id(), screen.last_line])
	ok(not screen.sb.log.is_empty() and d.state == "life", "%s: alive" % view)
	print("  %s: %d steps by the keys, %d fights, %d short waits before a crack" % [view, steps, fights, waits])
	await _close()


# ---------------------------------------------------------------- the pictures

func test_cracks() -> void:
	for n in 8:
		var ground := UnderArt.crack_alpha(n / 8.0, false)
		var flame := UnderArt.crack_alpha(n / 8.0, true)
		ok(ground < 0.38 and flame > 0.395 and flame < 0.78 and roundi(roundf(ground * 255.0) / 255.0 / 0.38 * 8.0) == n and roundi((roundf(flame * 255.0) / 255.0 - 0.4) / 0.38 * 8.0) == n, "the turn %d of 8 comes through a colour's alpha" % n)
	ok(float(UnderArt.setting("rock_light")) >= 0.79, "no shade is taken for a crack")
	ok(UnderArt.rect("vent_kindle").size == Vector2(16, 16) and UnderArt.rect("vent_flame").size.y > 16.0, "a crack and its flame have pictures")


func test_burst_makes_nothing(view: String) -> void:
	await _open(view)
	var at := _spot("kindled", "mark", "deep_fire")
	U.set_down(screen.sb, "kindled", _beside("kindled", at))
	screen.sb.denizens = []
	screen._process(0.0)
	await _frames(2)
	var art: Node = screen.view3d.room if screen.in_3d() else screen.under_flat
	var ids := {}
	for b in art.blocks:
		ids[b] = art.blocks[b]["mesh"].get_instance_id()
	var most := 0
	var least := 1 << 30
	for i in int(H.cfg("beat")):
		screen.sb.tick += 1
		screen.sb.denizens = []
		screen._sync_tiles()
		if view == "top":
			var n: int = art.standing(Rect2(Vector2(at) - Vector2(12, 12), Vector2(24, 24))).filter(func(it): return str(it[2][1]) == "vent_flame").size()
			most = maxi(most, n)
			least = mini(least, n)
	if view == "top":
		ok(most >= 8 and least < most, "top: the flames come and go (%d to %d near the fire)" % [least, most])
	ok(ids.keys().all(func(b): return art.blocks.has(b) and art.blocks[b]["mesh"].get_instance_id() == ids[b]), "%s: through a whole turn of the cracks no ground is made anew" % view)
	await _close()


## The same walk through each band: the longest and the average block, and the whole window of a new place.
func test_blocks() -> void:
	for view in ["25d", "top"]:
		var mean := {}
		for band in ["deep", "kindled", "first"]:
			await _open(view)
			var all := 0.0
			var n := 0
			for c in L.layout(d.seed_value, band)["caverns"]:
				U.set_down(screen.sb, band, Vector2i(c["c"]))
				screen.sb.denizens = []
				screen._process(0.0)
				await _frames(1)
				var art: Node = screen.view3d.room if screen.in_3d() else screen.under_flat
				for b in art.blocks.keys():
					if maxi(absi(b.x - L.block_at(screen.sb.heir.x, screen.sb.heir.y).x), absi(b.y - L.block_at(screen.sb.heir.x, screen.sb.heir.y).y)) <= 1:
						var t := Time.get_ticks_usec()
						art._drop(b)
						art._make(b)
						all += float(Time.get_ticks_usec() - t) / 1000.0
						n += 1
			mean[band] = all / n
			await _close()
		print("  %s: a block of ground takes %.1f ms in the Deep, %.1f in the Kindled Deep, %.1f in the First Dark" % [view, mean["deep"], mean["kindled"], mean["first"]])
		ok(maxf(mean["kindled"], mean["first"]) < mean["deep"] * 2.0 + 2.0, "%s: the new ground is made about as fast as the old" % view)


func test_phone_and_map() -> void:
	root.size = Vector2i(844, 390)
	UiSettings.set_touch_layout("on")
	await _open("25d")
	for band in L.bands():
		U.set_down(screen.sb, band, Vector2i(L.layout(d.seed_value, band)["caverns"][0]["c"]))
	for who in ["watch_keeper", "watch_hoister", "first_voice"]:
		var band := "first" if who == "first_voice" else "kindled"
		U.set_down(screen.sb, band, _beside(band, _spot(band, "folk", who)))
		screen.sb.denizens = []
		await _frames(3)
		screen._use()
		await _frames(4)
		var p := _panel("under_panel.gd")
		ok(p != null, "%s: the panel opens on a phone" % who)
		if p != null:
			for b in p.find_children("*", "Button", true, false):
				ok((b as Button).get_global_rect().end.x <= p.get_global_rect().end.x + 0.5, "%s: %s is on the phone's screen" % [who, b.text])
			p.queue_free()
			await _frames(2)
	screen._open_world_map()
	await _frames(5)
	var m := _panel("under_map_panel.gd")
	ok(m != null and L.bands().all(func(b): return m.find_child("Band_" + str(b), true, false) != null), "the map has all four bands")
	for b in m.find_children("Band_*", "Button", true, false):
		ok((b as Button).get_global_rect().end.x <= screen.get_global_rect().end.x + 0.5 and (b as Button).size.y >= 44.0, "the key %s is on the screen, a finger tall" % b.text)
	m.queue_free()
	await _frames(1)
	ok(UnderArt.map_marks(d, "kindled").any(func(x): return str(x["id"]) == "hoist"), "a way that has been found is on the map")
	await _close()
	UiSettings.set_touch_layout("auto")
	root.size = Vector2i(1280, 720)
