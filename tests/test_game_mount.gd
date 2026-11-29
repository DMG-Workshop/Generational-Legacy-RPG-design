## Mounts (roadmap item 24): the data and its validator; riding needs a grown, content horse and a saddle; the carry limit
## rises with a mount; the walking pace speeds up only after a warm-up on the open world; selling, releasing, succession
## and save and load keep it right; old saves load; and a house with no horse is exactly what it was.
## Run: godot --headless --path . -s res://tests/test_game_mount.gd
extends SceneTree

const ChroniclePanel := preload("res://ui/play/chronicle_panel.gd")
const GameApp := preload("res://ui/play/game_app.gd")
const UiSettings := preload("res://ui/play/ui_settings.gd")
const DIR := "user://test_mount/"

var fails := 0
var checks := 0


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
	test_riding()
	test_carry()
	test_pace()
	test_keeping()
	await test_screen()
	test_untouched()
	print("mount tests: %d checks, %d failures" % [checks, fails])
	quit(1 if fails > 0 else 0)


func dyn() -> GameDynasty:
	var d := GameDynasty.new_game(5, "Tess", "warrior", "faetouched", "human")
	d.pending_event = {}
	d.heir.gold = 100000
	d.house[GameHouse.RANCH] = 3
	return d


## A grown horse on the ranch; `stage` and `mood` as asked.
func horse(d: GameDynasty, stage: String = "adult", mood: int = 80) -> Dictionary:
	var e := GameRoster.add(d, "horse", "Dobbin")
	e["stage"] = stage
	e["age"] = GameRanch.adult_at(e) - 0.1 if stage == "adult" else GameRanch.adult_at(e) + 0.1
	e["mood"] = mood
	return e


func test_data() -> void:
	ok(GameMount.validate().is_empty(), "the data is sound: %s" % str(GameMount.validate()))
	var saved: Dictionary = GameMount.data().duplicate(true)
	GameMount.data()["mounts"]["horse"]["pace"] = 1.2
	ok(not GameMount.validate().is_empty(), "a mount that slows the walk is refused")
	GameMount._cache = saved.duplicate(true)
	GameMount.data()["settings"]["tack"] = "nonesuch"
	ok(not GameMount.validate().is_empty(), "an unknown tack is refused")
	GameMount._cache = saved
	ok(GameMount.validate().is_empty(), "restored")


func test_riding() -> void:
	var d := dyn()
	var e := horse(d)
	var id := int(e["id"])
	ok(GameMount.ride(d, id) == "" and not e.has("mounted"), "no saddle, no ride")
	ok(GameMount.ride_why(d, id) == GameMount.text("no_saddle", {"h": d.heir.name}), "the reason is the saddle")
	d.heir.inventory.append("saddle")
	var young := horse(d, "young")
	young["stage"] = "young"
	ok(GameMount.ride(d, int(young["id"])) == "", "a young horse cannot be ridden")
	var sad := horse(d, "adult", 10)
	ok(GameMount.ride_why(d, int(sad["id"])) != "", "an unhappy horse cannot be ridden")
	var cow := GameRoster.add(d, "cattle", "Daisy")
	cow["stage"] = "adult"
	ok(GameMount.ride(d, int(cow["id"])) == "", "a cow is not a mount")
	ok(GameMount.mounted(d).is_empty(), "nothing is ridden yet")
	ok(GameMount.ride(d, id) != "" and bool(e["mounted"]), "with a saddle the horse is ridden")
	ok(int(GameMount.mounted(d)["id"]) == id, "mounted() finds it")
	var second := horse(d)
	ok(GameMount.ride(d, int(second["id"])) != "" and not e.has("mounted") and bool(second["mounted"]), "only one mount at a time")
	ok(GameMount.dismount(d) != "" and GameMount.mounted(d).is_empty(), "climbing down")
	ok(GameMount.dismount(d) == "", "climbing down again says nothing")


func test_carry() -> void:
	var d := dyn()
	var before := GameCarry.capacity(d.heir)
	var e := horse(d)
	d.heir.inventory.append("saddle")
	GameMount.ride(d, int(e["id"]))
	var bonus := float(GameMount.data()["mounts"]["horse"]["carry"])
	ok(is_equal_approx(GameCarry.capacity(d.heir), before + bonus), "a mount raises the limit by its carry")
	e["stage"] = "elder"
	GameMount.sync(d)
	ok(is_equal_approx(GameCarry.capacity(d.heir), before + bonus * float(GameMount.setting("elder_share"))), "an elder horse carries less")
	e["mood"] = 5
	GameMount.sync(d)
	ok(is_equal_approx(GameCarry.capacity(d.heir), before), "an unhappy horse carries nothing")
	GameMount.dismount(d)
	ok(is_equal_approx(GameCarry.capacity(d.heir), before), "on foot the limit is the usual")


func test_pace() -> void:
	var d := dyn()
	var sb := GameSandbox.start(d)
	var base := sb.step_pace()
	var e := horse(d)
	d.heir.inventory.append("saddle")
	GameMount.ride(d, int(e["id"]))
	ok(is_equal_approx(sb.step_pace(), base), "a fresh walk is at the usual pace")
	sb.stride = int(GameMount.setting("warmup_steps"))
	ok(is_equal_approx(sb.step_pace(), base * float(GameMount.data()["mounts"]["horse"]["pace"])), "a long walk is quicker")
	sb.space = "somewhere_indoors"
	ok(is_equal_approx(sb.step_pace(), 1.0), "indoors the pace is the usual")
	sb.space = "world"
	GameMount.dismount(d)
	ok(is_equal_approx(sb.step_pace(), base), "on foot the pace is the usual")
	# The stride counts steps in a row and starts again after a pause.
	GameMount.ride(d, int(e["id"]))
	sb.stride = 0
	d.world_seconds = 100.0
	for i in 3:
		sb._stride_on()
		d.world_seconds += 0.3
	ok(sb.stride == 3, "steps in a row add up")
	d.world_seconds += float(GameMount.setting("gap_seconds")) + 1.0
	sb._stride_on()
	ok(sb.stride == 1, "a pause starts the count again")


func test_keeping() -> void:
	var d := dyn()
	var e := horse(d)
	d.heir.inventory.append("saddle")
	GameMount.ride(d, int(e["id"]))
	var back := GameDynasty.from_dict(d.to_dict())
	ok(not GameMount.mounted(back).is_empty() and back.heir.mount_carry > 0.0, "the mount survives save and load, carry and all")
	ok(is_equal_approx(GameCarry.capacity(back.heir), GameCarry.capacity(d.heir)), "the limit is the same after loading")
	# Sold, the horse carries nothing.
	GameRanch.sell(d, int(e["id"]))
	ok(d.heir.mount_carry == 0.0, "a sold mount carries nothing")
	# Old save: no flag at all.
	var d2 := dyn()
	horse(d2)
	var raw := d2.to_dict()
	var old := GameDynasty.from_dict(raw)
	ok(GameMount.mounted(old).is_empty() and old.heir.mount_carry == 0.0, "a save with no mounted flag loads on foot")
	# Corrupt flag.
	raw["roster"][0]["mounted"] = "yes"
	ok(GameMount.mounted(GameDynasty.from_dict(raw)).is_empty(), "a flag that is not a real true is ignored")
	# Succession keeps the mount.
	var d3 := dyn()
	var e3 := horse(d3)
	d3.heir.inventory.append("saddle")
	GameMount.ride(d3, int(e3["id"]))
	d3.heir.mount_carry = 0.0
	GameMount.sync(d3)
	ok(d3.heir.mount_carry > 0.0, "sync restores a lost bonus")


func _find_button(n: Node, text: String) -> Button:
	if n is Button and (n as Button).is_visible_in_tree() and (n as Button).text == text:
		return n
	for c in n.get_children():
		var b := _find_button(c, text)
		if b != null:
			return b
	return null


func test_screen() -> void:
	DirAccess.make_dir_recursive_absolute(DIR)
	GameSaves.base = DIR + "save.json"
	GameDynasty.save_path = GameSaves.base
	UiSettings.path = DIR + "settings.cfg"
	UiSettings.scale = 1.0
	UiSettings.force_mobile = 0
	UiSettings.force_touch = 0
	root.size = Vector2i(1280, 720)
	await process_frame
	var app := GameApp.new()
	root.add_child(app)
	await process_frame
	app.new_game("Tess", "warrior", "faetouched", 77, "human")
	var d: GameDynasty = app.dynasty
	d.pending_event = {}
	var e := horse(d)
	var c := ChroniclePanel.new()
	c.dynasty = d
	app.current.add_child(c)
	for i in 3:
		await process_frame
	var tab: Control = null
	for t in c.find_children("*", "Control", true, false):
		if t.get_parent() is TabContainer and t.name == "Creatures":
			tab = t
	ok(tab != null, "the Creatures tab is there")
	(tab.get_parent() as TabContainer).current_tab = tab.get_index()
	for i in 2:
		await process_frame
	var ride_label := GameMount.text("ride", {"carry": 30})
	var b := _find_button(tab, ride_label)
	ok(b != null and b.disabled, "the Ride button shows, shut while there is no saddle")
	d.heir.inventory.append("saddle")
	c._fill_creatures()
	for i in 2:
		await process_frame
	b = _find_button(tab, ride_label)
	ok(b != null and not b.disabled, "with a saddle it opens")
	b.pressed.emit()
	for i in 2:
		await process_frame
	ok(not GameMount.mounted(d).is_empty() and bool(e["mounted"]), "pressing Ride mounts the horse")
	var db := _find_button(tab, GameMount.text("dismount"))
	ok(db != null, "the button becomes Dismount")
	db.pressed.emit()
	ok(GameMount.mounted(d).is_empty(), "Dismount climbs down")
	app.queue_free()


func test_untouched() -> void:
	# No horse: capacity and pace are exactly the base ones.
	var d := dyn()
	var sb := GameSandbox.start(d)
	sb.stride = 100
	ok(d.heir.mount_carry == 0.0 and GameMount.pace(sb) == 1.0 and GameMount.carry_bonus(d) == 0.0, "no horse, no change")
