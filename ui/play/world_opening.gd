## The loading screen of the open world (words in data/ui/menus.json `opening`): a scroll with a bar that stands over the screen before it while
## the world is made in small steps, so the window never stops answering. The towns are planned and the land round the heir is worked out on
## workers (GameTownPlan.start_homes, GameChunkStream), then the open world's screen is made under it and its first view drawn a share a frame
## (SandboxScreen.open_step). It makes nothing that would not be made anyway and changes no result: a world opened at once is the same world.
extends Control

const Kit := preload("res://ui/play/ui_kit.gd")
const UiSettings := preload("res://ui/play/ui_settings.gd")
const UiSkin := preload("res://ui/play/ui_skin.gd")
const SkinScreen := preload("res://ui/play/skin_screen.gd")
const MenuKit := preload("res://ui/play/menu_kit.gd")
const SHARE := {"shores": 0.0, "towns": 0.12, "land": 0.25, "people": 0.5, "view": 0.6}   # where on the bar each step begins

var app: Node
var screen: Control = null   # the open world's screen, once it is made
var step := "shores"
var bar: ProgressBar
var line: Label
var _jobs := {}              # the town plans on workers
var _begun := false
var _task := -1              # the shores and rivers on a worker: until it is done nothing else asks anything of the land
var _patience := 20.0        # seconds the land is waited for at most
var _heir := Vector2i.ZERO
var _was: Control = null     # the screen it stands over, held still


static func words() -> Dictionary:
	return MenuKit.data()["opening"]


func _ready() -> void:
	set_meta("modal", true)
	mouse_filter = Control.MOUSE_FILTER_STOP   # nothing under it is pressed
	z_index = 25
	SkinScreen.apply(self, false)
	var back := ColorRect.new()
	back.color = Kit.BG
	back.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(back)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	var p := PanelContainer.new()
	p.custom_minimum_size = Vector2(minf(440.0, UiSettings.room(self).x - 24.0), 0)
	center.add_child(p)
	Kit.scroll_sheet(self, p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	p.add_child(v)
	v.add_child(SkinScreen.ribbon(Kit.label(str(words()["title"]), 22, Kit.ACCENT)))
	line = Kit.label("", 16, Kit.TEXT)
	line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(line)
	bar = ProgressBar.new()
	bar.max_value = 1.0
	bar.step = 0.0
	bar.show_percentage = false
	bar.custom_minimum_size.y = 18
	v.add_child(bar)
	if UiSkin.screen_active(self):
		UiSkin.dress_bar(bar, "xp")
	_was = app.current
	if _was != null:
		_was.process_mode = Node.PROCESS_MODE_DISABLED
	_say("shores", 0.0)


## No key reaches the screens under it (Android's back button asks the app, which finds nothing to close).
func _input(event: InputEvent) -> void:
	if event is InputEventKey or event is InputEventJoypadButton or event is InputEventScreenTouch:
		get_viewport().set_input_as_handled()


func _exit_tree() -> void:
	_wait_shores()
	if _was != null and is_instance_valid(_was):
		_was.process_mode = Node.PROCESS_MODE_INHERIT


func _wait_shores() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1


func _say(id: String, share: float) -> void:
	step = id
	line.text = str(words()["steps"][id])
	var ends := 1.0
	for k in SHARE:
		if float(SHARE[k]) > float(SHARE[id]):
			ends = minf(ends, float(SHARE[k]))
	bar.value = maxf(bar.value, lerpf(float(SHARE[id]), ends, clampf(share, 0.0, 1.0)))


func _process(delta: float) -> void:
	if not _begun:
		_begun = true   # (the scroll is seen before the first step is taken)
		return
	var d: GameDynasty = app.dynasty
	match step:
		"shores":
			if _task < 0:
				GameTownPlan.use(d.seed_value, d.town_gen)
				GameWorldGen.sync(d)
				_task = WorkerThreadPool.add_task(GameWorldGen.prepare_threads, true, "shores and rivers")
			elif WorkerThreadPool.is_task_completed(_task):
				_wait_shores()
				_say("towns", 0.0)
		"towns":
			if not has_meta("towns"):
				var s := GameSandbox.new()   # (the land is begun beside the towns: where the heir was left, or round the town they are in)
				s.d = d
				var was := s._remembered()
				var town := GameWorldGen.anchor(d.world.location)
				_heir = was if was != GameWorldGen.NOWHERE else Vector2i(int(town.get("x", 0)), int(town.get("z", 0)))
				GameChunkStream.follow(d.seed_value, _heir.x, _heir.y)   # (before the plans: another seed's jobs are stopped here)
				_jobs = GameTownPlan.start_homes()
				set_meta("towns", _jobs.size())
				return
			GameChunkStream.follow(d.seed_value, _heir.x, _heir.y)
			var left := GameTownPlan.take_homes(_jobs, d.seed_value, d.town_gen)
			_say("towns", 1.0 - float(left) / maxf(1.0, float(get_meta("towns"))))
			if left == 0:
				GameSettle.sync(d)
				var s := GameSandbox.new()
				s.d = d
				_heir = s.stands_at()
				_say("land", 0.0)
		"land":
			GameChunkStream.follow(d.seed_value, _heir.x, _heir.y)
			var share := land_share(d.seed_value)
			_say("land", share)
			_patience -= delta
			if share >= 1.0 or _patience <= 0.0:   # (what is not there by then is worked out as it is drawn)
				_say("people", 0.0)
		"people":
			screen = app.SandboxScreen.new()
			screen.app = app
			screen.opening = true
			_was = null   # (it goes as the world's screen comes)
			app._swap(screen)
			_say("view", 0.0)
		"view":
			if app.current != screen:
				queue_free()
				return
			var share: float = screen.open_step()
			_say("view", share)
			if share >= 1.0:
				app.opening_world = null
				queue_free()


## How much of the land the first view stands on has been worked out, 0 to 1.
func land_share(seed_value: int) -> float:
	var r := int(words()["land_chunks"])
	var c := Vector2i(_heir.x >> GameWorldGen.SURF_SHIFT, _heir.y >> GameWorldGen.SURF_SHIFT)
	var have := 0
	for z in range(-r, r + 1):
		for x in range(-r, r + 1):
			if GameWorldGen.has_whole_chunk(seed_value, c.x + x, c.y + z):
				have += 1
	return float(have) / float((2 * r + 1) * (2 * r + 1))
