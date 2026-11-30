## Smoke play: the autopilot lives a seeded life through the real screens (title, life, battle, the family's panels, the open world, the death
## panel, succession), building each screen as a player would meet it, and fails when a screen is not reached or a script error is printed.
## Godot exits 0 after a script error, so a caller must also look for 'SCRIPT ERROR' in the output (the weekly workflow does).
## Run: godot --headless --path . -s res://tools/smoke_play.gd -- [seed=7] [gens=3] [class=warrior] [race=human]
## Exit 0 and "smoke play: OK" on success; exit 1 and what went wrong otherwise.
extends SceneTree

const GameApp := preload("res://ui/play/game_app.gd")
const UiSettings := preload("res://ui/play/ui_settings.gd")
const ShopPanel := preload("res://ui/play/shop_panel.gd")
const ChroniclePanel := preload("res://ui/play/chronicle_panel.gd")
const HousePanel := preload("res://ui/play/house_panel.gd")
const MapPanel := preload("res://ui/play/map_panel.gd")
const SkillTreePanel := preload("res://ui/play/skill_tree_panel.gd")
const TrialsPanel := preload("res://ui/play/trials_panel.gd")
const LooksPanel := preload("res://ui/play/looks_panel.gd")
const CraftPanel := preload("res://ui/play/craft_panel.gd")
const TavernPanel := preload("res://ui/play/tavern_panel.gd")
const BoardPanel := preload("res://ui/play/board_panel.gd")
const HeirloomPanel := preload("res://ui/play/heirloom_panel.gd")
const PANELS := {"shop": ShopPanel, "chronicle": ChroniclePanel, "house": HousePanel, "map": MapPanel, "skills": SkillTreePanel,
	"trials": TrialsPanel, "looks": LooksPanel, "craft": CraftPanel, "tavern": TavernPanel, "board": BoardPanel, "heirlooms": HeirloomPanel}
const MAX_STEPS := 4000

var app: Node
var seen := {}      # screen name -> times built
var problems: Array = []


func _init() -> void:
	_run.call_deferred()


func _arg(key: String, default: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with(key + "="):
			return a.substr(key.length() + 1)
	return default


func _frames(n: int = 2) -> void:
	for i in n:
		await process_frame


func _note() -> void:
	var name := "none"
	if app.current != null:
		name = app.current.get_script().resource_path.get_file().get_basename()
	seen[name] = int(seen.get(name, 0)) + 1


## Builds the screen the dynasty is at and lets a few frames run, as a player would see it.
func _show() -> void:
	app.show_state()
	await _frames(2)
	_note()


func _panel(id: String) -> void:
	var p: Control = PANELS[id].new()
	if "dynasty" in p:
		p.dynasty = app.dynasty
	if "on_change" in p:
		p.on_change = func(): pass
	if "on_travel" in p:
		p.on_travel = func(_to): pass
	app.current.add_child(p)
	await _frames(2)
	seen["panel:" + id] = int(seen.get("panel:" + id, 0)) + 1
	p.queue_free()
	await _frames(1)


func _fail(what: String) -> void:
	problems.append(what)
	print("PROBLEM: ", what)


func _run() -> void:
	GameData.load_all()
	var seed_value := int(_arg("seed", "7"))
	var gens := int(_arg("gens", "3"))
	var tmp := "user://smoke_play/"
	DirAccess.make_dir_recursive_absolute(tmp)
	GameDynasty.save_path = tmp + "save.json"
	UiSettings.path = tmp + "settings.cfg"
	UiSettings.set_access("reduced_motion", true)
	app = GameApp.new()
	root.add_child(app)
	await _frames(3)
	app.closed_badly = false
	app.show_title()
	await _frames(2)
	_note()
	app.new_game("Tess", _arg("class", "warrior"), "faetouched", seed_value, _arg("race", "human"))
	var d: GameDynasty = app.dynasty
	await _show()
	var steps := 0
	var started := d.gen
	while d.state != "ended" and d.gen - started < gens and steps < MAX_STEPS:
		steps += 1
		d = app.dynasty
		if d.battle != null:
			await _show()   # the battle screen
			GameBot.fight(d)
			await _show()
		elif d.state == "life":
			if d.heir.age >= minf(d.heir.lifespan, d.heir.compute_lifespan(false)) * 0.9 and d.can_retire():
				d.retire()
			elif steps % 4 == 0 and not d.has_pending_event() and float(d.heir.hp) > 0.8 * float(d.heir.max_hp()):
				d.start_hunt("hunt")   # a fight the player would watch: the battle screen is built, then the autopilot plays it out
				await _show()
				GameBot.fight(d)
				await _show()   # the result
			else:
				GameBot.step(d)
			if steps % 6 == 0:
				await _show()
			if steps % 40 == 1:   # the family's panels, one at a time, and the open world
				for id in PANELS:
					await _panel(id)
				app.open_menu()
				await _frames(2)
				seen["menu"] = int(seen.get("menu", 0)) + 1
				app.go_back()
				await _frames(1)
				app.show_sandbox()
				await _frames(6)
				_note()
				app.show_state()
				await _frames(2)
		elif d.state == "succession":
			await _show()   # the death panel first, when the death has one
			if app.current != null and "on_carry" in app.current and app.current.on_carry.is_valid():
				app.current.on_carry.call()
				await _frames(2)
				_note()
			GameBot.choose_best(d)
			await _show()
		else:
			break
		if app.current == null:
			_fail("no screen is up at step %d" % steps)
			break
	d.save_to_disk()
	var loaded := GameDynasty.load_from_disk()
	if loaded == null or loaded.gen != d.gen:
		_fail("the saved house does not load back")
	for need in ["title_screen", "life_screen", "battle_view", "sandbox_screen", "succession_screen"]:
		if not seen.has(need):
			_fail("the %s was never reached" % need)
	if d.gen - started < gens and d.state != "ended":
		_fail("only %d of %d generations played in %d steps" % [d.gen - started, gens, steps])
	for id in PANELS:
		if not seen.has("panel:" + id):
			_fail("panel %s never opened" % id)
	print("smoke play: seed %d, %d steps, generation %d, screens %s" % [seed_value, steps, d.gen, str(seen)])
	for f in DirAccess.get_files_at(tmp):
		DirAccess.remove_absolute(tmp + f)
	if problems.is_empty():
		print("smoke play: OK")
		quit(0)
	else:
		print("smoke play: FAILED (%d problems)" % problems.size())
		quit(1)
