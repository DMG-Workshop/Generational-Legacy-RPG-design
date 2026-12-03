## The look of every move in a fight (ui/play/battle_moves.gd, data in data/art/moves.json, effects in
## data/art/effects.json, poses in ui/play/figure_pose.gd): every feat, spell and class skill has a style of its
## own, found from the name its cast carries; every weapon kind its blow; every creature its attack; every status
## what shows when it takes hold. Every style plays, none with reduced motion; a beam stretches to its target;
## the validator catches each kind of break; and a fight played through the battle screen with the moves on ends
## as the same fight played bare.
## Run: godot --headless --path . -s res://tests/test_game_moves.gd
extends SceneTree

const Scen := preload("res://tests/round_scenarios.gd")
const GameApp := preload("res://ui/play/game_app.gd")
const UiSettings := preload("res://ui/play/ui_settings.gd")
const TouchHint := preload("res://ui/play/touch_hint.gd")
const BattleFx := preload("res://ui/play/battle_fx.gd")
const BattleMoves := preload("res://ui/play/battle_moves.gd")
const FigurePose := preload("res://ui/play/figure_pose.gd")
const DIR := "user://test_moves/"

var fails := 0
var checks := 0
var app: Node


func ok(cond: bool, what: String) -> void:
	checks += 1
	if not cond:
		fails += 1
		print("FAIL: ", what)


func _init() -> void:
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _run() -> void:
	GameData.load_all()
	DirAccess.make_dir_recursive_absolute(DIR)
	GameDynasty.save_path = DIR + "save.json"
	UiSettings.path = DIR + "settings.cfg"
	UiSettings.scale = 1.0
	UiSettings.force_mobile = 0
	UiSettings.force_touch = 0
	TouchHint.finger = false
	UiSettings.set_access("reduced_motion", false)
	test_data()
	test_every_move_has_its_look()
	test_suited()
	test_effects_and_poses()
	await test_play()
	test_validator()
	await test_battle_screen()
	UiSettings.set_access("reduced_motion", false)
	for f in DirAccess.get_files_at(DIR):
		DirAccess.remove_absolute(DIR + f)
	print("moves tests: %d checks, %d failures" % [checks, fails])
	quit(1 if fails > 0 else 0)


func test_data() -> void:
	BattleMoves.reset()
	BattleFx.reset()
	ok(BattleFx.validate().is_empty(), "effects.json is sound: %s" % str(BattleFx.validate().slice(0, 3)))
	ok(BattleMoves.validate().is_empty(), "moves.json is sound: %s" % str(BattleMoves.validate().slice(0, 3)))


func test_every_move_has_its_look() -> void:
	var all := BattleMoves.known_abilities()
	ok(all.size() >= 200, "the feats, spells and class skills are all known (%d)" % all.size())
	var missing: Array = []
	var wrong: Array = []
	for id in all:
		var st := BattleMoves.ability_style(str(id))
		if st == "" or BattleMoves.style(st).is_empty():
			missing.append(id)
		# a cast names its move by name: the name must find a move that looks the same
		if BattleMoves.ability_style(BattleMoves.ability_id(str(all[id]))) != st:
			wrong.append(id)
	ok(missing.is_empty(), "every move has a style: %s" % str(missing.slice(0, 5)))
	ok(wrong.is_empty(), "every move is found by its name: %s" % str(wrong.slice(0, 5)))
	for kind in JSON.parse_string(FileAccess.get_file_as_string("res://data/feats/feats.json"))["weapon_kinds"]:
		ok(not BattleMoves.style(BattleMoves.weapon_style(str(kind))).is_empty(), "the %s has a blow of its own" % kind)
	ok(not BattleMoves.style(BattleMoves.weapon_style("")).is_empty(), "so has a bare hand")
	for c in GameData.creatures:
		ok(not BattleMoves.style(BattleMoves.foe_style(str(c["id"]))).is_empty(), "the %s has an attack of its own" % c["id"])


func test_suited() -> void:
	var looks := {}
	for id in BattleMoves.known_abilities():
		looks[BattleMoves.ability_style(str(id))] = true
	ok(looks.size() >= 100, "the moves look different from each other (%d looks for %d moves)" % [looks.size(), BattleMoves.known_abilities().size()])
	ok(BattleMoves.weapon_style("bow") != BattleMoves.weapon_style("blade") and BattleMoves.weapon_style("blunt") != BattleMoves.weapon_style("blade"), "a bow, a blade and a hammer each strike their own way")
	ok(_has_fx(BattleMoves.weapon_style("bow"), "arrow") and _pose(BattleMoves.weapon_style("bow")) == "shoot", "a bow looses an arrow")
	ok(_has_fx(BattleMoves.weapon_style("blunt"), "smash") and _pose(BattleMoves.weapon_style("blunt")) == "heavy", "a hammer comes down hard")
	ok(_has_fx(BattleMoves.foe_style("drake"), "breath") and _has_fx(BattleMoves.foe_style("wolf"), "bite") and _has_fx(BattleMoves.foe_style("ogre"), "smash"), "a drake breathes fire, a wolf bites, an ogre slams")
	ok(_has_fx(BattleMoves.ability_style("chain_lightning"), "chain") and _has_fx(BattleMoves.ability_style("meteor"), "rain"), "chain lightning arcs, a meteor falls from above")
	ok(_has_fx(BattleMoves.ability_style("rain_of_arrows"), "volley") and _has_fx(BattleMoves.ability_style("aimed_shot"), "arrow"), "arrows rain on a volley and fly on an aimed shot")
	ok(_has_fx(BattleMoves.ability_style("whirlwind"), "whirl") and _pose(BattleMoves.ability_style("whirlwind")) == "spin", "a whirlwind spins")
	ok(_has_fx(BattleMoves.ability_style("war_cry"), "shout") and _pose(BattleMoves.ability_style("war_cry")) == "shout", "a war cry is shouted")
	ok(_has_fx(BattleMoves.ability_style("life_leech"), "wisp") and _at(BattleMoves.ability_style("life_leech"), "path_back"), "a drain flows back to the caster")
	ok(_has_fx(BattleMoves.ability_style("dragon_kick"), "smash") and _pose(BattleMoves.ability_style("dragon_kick")) == "kick", "a kick is a kick")
	ok(_at(BattleMoves.ability_style("mass_heal"), "party") and _at(BattleMoves.ability_style("hold_the_line"), "party"), "what the whole party is given shows on each of them")
	ok(_has_fx(BattleMoves.ability_style("bone_cage"), "cage") and _has_fx(BattleMoves.ability_style("entangle"), "roots"), "a cage of bone, a snare of roots")
	ok(_repeats(BattleMoves.ability_style("flurry")) >= 3 and _repeats(BattleMoves.ability_style("hundred_hands")) >= 3, "blow on blow for the moves that strike several times")
	ok(BattleMoves.step_fx({"fx": "_bolt"}, "fire") == "orb" and BattleMoves.step_fx({"fx": "_bolt"}, "frost") == "shard" and BattleMoves.step_fx({"fx": "_burst"}, "") == "pulse", "a spell's bolt and burst follow its element")
	ok(BattleMoves.step_tint({"tint": "element"}, "fire").to_html(false) == GameCombat.element_color("fire").trim_prefix("#"), "and take its colour")
	for id in ["burn", "poison", "bleed", "stun", "freeze"]:
		ok(not BattleMoves.status_look(id).is_empty(), "%s shows when it takes hold" % id)
	ok(BattleMoves.status_look("burn")["fx"] == "flames" and BattleMoves.status_look("bleed")["fx"] == "drip", "a burn flames, a bleed drips")


func _steps(style: String) -> Array:
	return BattleMoves.style(style).get("steps", [])


func _has_fx(style: String, fx: String) -> bool:
	return _steps(style).any(func(s): return str(s.get("fx", "")) == fx)


func _at(style: String, at: String) -> bool:
	return _steps(style).any(func(s): return str(s.get("at", "")) == at)


func _repeats(style: String) -> int:
	var n := 0
	for s in _steps(style):
		n = maxi(n, int(s.get("repeat", 1)))
	return n


func _pose(style: String) -> String:
	return str(BattleMoves.style(style).get("pose", ""))


func test_effects_and_poses() -> void:
	for shape in ["thrust", "claws", "bite", "streaks", "fan", "beam", "flames", "drops", "chevrons", "glyph", "bars", "spiral", "cross"]:
		var used := false
		for id in BattleFx.data()["effects"]:
			if str(BattleFx.data()["effects"][id]["shape"]) == shape:
				used = true
				var frames := BattleFx.images(str(id), Color.WHITE)
				ok(frames.size() == BattleFx.frame_count(str(id)) and frames.size() >= 2, "%s (%s) has its frames" % [id, shape])
				ok(frames[0].get_data() != frames[frames.size() - 1].get_data(), "%s moves from its first frame to its last" % id)
		ok(used, "the shape %s is used" % shape)
	for pose in BattleMoves.POSES:
		ok(FigurePose.MOVES.has(pose), "the figures can strike the pose %s" % pose)
	for name in FigurePose.MOVES:
		var last: Array = FigurePose.MOVES[name][FigurePose.MOVES[name].size() - 1]
		ok(name == "flee" or (int(last[0]) == 0 and int(last[1]) == 0), "the move %s ends where it stands" % name)


func test_play() -> void:
	var holder := Control.new()
	root.add_child(holder)
	await _frames(1)
	var silent: Array = []
	for name in BattleMoves.data()["styles"]:
		var made := BattleMoves.play(holder, str(name), "fire", Vector2(40, 60), [Vector2(200, 60), Vector2(240, 70)], [Vector2(40, 60), Vector2(20, 90)], 3.0, false, 20.0)
		if made.is_empty():
			silent.append(name)
	ok(silent.is_empty(), "every style shows its effects: %s" % str(silent.slice(0, 5)))
	var beam := BattleMoves.play(holder, "beam_spell", "frost", Vector2(0, 50), [Vector2(200, 50)], [], 3.0)
	ok(beam.any(func(n): return n.size.x >= 190.0), "a beam stretches all the way to its target")
	var foe := BattleMoves.play(holder, BattleMoves.foe_style("wolf"), "", Vector2(200, 50), [Vector2(0, 50)], [], 3.0, true)
	ok(not foe.is_empty(), "a foe's blow plays")
	var party := BattleMoves.play(holder, "heal_party", "", Vector2(0, 50), [], [Vector2(0, 50), Vector2(30, 80), Vector2(60, 90)], 3.0)
	ok(party.size() >= 4, "a blessing on the party shows on each of them (%d)" % party.size())
	var flurry := BattleMoves.play(holder, "multi_cut", "", Vector2(0, 50), [Vector2(100, 50)], [], 3.0)
	ok(flurry.size() == 3 and flurry[0].scale.x != flurry[1].scale.x, "a flurry strikes three times, from side to side")
	UiSettings.set_access("reduced_motion", true)
	ok(BattleMoves.play(holder, "ball", "fire", Vector2.ZERO, [Vector2(100, 0)], [], 3.0).is_empty(), "with reduced motion no effect is shown")
	UiSettings.set_access("reduced_motion", false)
	holder.queue_free()
	await _frames(1)


func test_validator() -> void:
	var good := BattleMoves.data().duplicate(true)
	var breaks := {
		"an unknown effect": func(d): d["styles"]["blade"]["steps"][0]["fx"] = "nope",
		"a bad pose": func(d): d["styles"]["blade"]["pose"] = "dance",
		"a bad place": func(d): d["styles"]["blade"]["steps"][0]["at"] = "sky",
		"a bad colour": func(d): d["styles"]["blade"]["steps"][0]["tint"] = "blue-ish",
		"a move with no style": func(d): d["abilities"].erase("fireball"),
		"a style that does not exist": func(d): d["abilities"]["fireball"] = "nope",
		"a creature with no attack": func(d): d["foes"].erase("wolf"),
		"a weapon kind with no blow": func(d): d["weapons"].erase("bow"),
		"a status with no look": func(d): d["statuses"].erase("burn"),
		"a style nobody uses": func(d): d["styles"]["spare"] = d["styles"]["blade"],
		"a move that is not a move": func(d): d["abilities"]["not_a_move"] = "blade",
	}
	for what in breaks:
		var d := good.duplicate(true)
		breaks[what].call(d)
		BattleMoves._data = d
		BattleMoves._loaded = true
		ok(not BattleMoves.validate().is_empty(), "moves.json: %s is caught" % what)
	BattleMoves.reset()
	ok(BattleMoves.validate().is_empty(), "and the data as shipped is sound")


func _end(d: GameDynasty, b: GameBattle) -> Dictionary:
	var state := Scen.state_of(b)
	state.erase("rng")
	var flat := func(v: Variant) -> String: return JSON.stringify(JSON.parse_string(JSON.stringify(v)))
	var house: Dictionary = Scen.drop_sex(d.to_dict())
	# what the result screen itself hands out after a fight (an injury from a hard hunt, the saga's hooks) is
	# the screen's own rule, not the look of the moves, and the bare fight never asks for it
	house.erase("saga")
	if typeof(house.get("heir")) == TYPE_DICTIONARY:
		house["heir"].erase("life")
	return {"log": flat.call(b.log), "events": flat.call(b.events), "state": flat.call(state), "rng": str(b.rng.state), "dynasty": flat.call(house)}


## Fights played through the battle screen, where the moves show, end exactly as the same fights played bare.
func test_battle_screen() -> void:
	root.size = Vector2i(1280, 720)
	await _frames(2)
	app = GameApp.new()
	root.add_child(app)
	await _frames(2)
	app.new_game("Tess", "warrior", "faetouched", 77, "human")
	for c in [[8, "ranger", 2, "hunt"], [9, "mage", 1, "legend"], [7, "rogue", 2, "hunt"], [10, "druid", 1, "hunt"], [6, "cleric", 2, "hunt"]]:
		var tag := "%d %s x%d %s" % c
		var d := Scen.make(c[0], c[1], c[2], c[3])
		var b := d.battle
		var guard := 0
		while not b.is_over() and guard < Scen.GUARD:
			guard += 1
			GameTactics.auto_turn(b)
		d.finish_battle()
		var bare := _end(d, b)
		var d2 := Scen.make(c[0], c[1], c[2], c[3])
		app.dynasty = d2
		d2.auto_battle = false
		app.show_state()
		await _frames(4)
		var bv: Control = app.current
		var b2 := d2.battle
		var shown_fx := [0]
		bv.arena.child_entered_tree.connect(func(n): if n is TextureRect: shown_fx[0] += 1)
		guard = 0
		while not b2.is_over() and guard < Scen.GUARD:
			guard += 1
			await bv._do(func(): GameTactics.auto_turn(b2))
		await _frames(2)
		d2.finish_battle()
		var shown := _end(d2, b2)
		ok(shown_fx[0] > 0, "%s: the moves are shown (%d effects)" % [tag, shown_fx[0]])
		ok(shown["events"] == bare["events"], "%s: the same battle events with the moves shown" % tag)
		ok(shown["log"] == bare["log"] and shown["state"] == bare["state"] and shown["rng"] == bare["rng"] and shown["dynasty"] == bare["dynasty"], "%s: the same log, end, dice and dynasty" % tag)
		if OS.has_environment("MOVES_DEBUG"):
			for k in ["log", "state", "rng", "dynasty"]:
				if shown[k] != bare[k]:
					print("DIFF ", k, " ", _first_diff(shown[k], bare[k]))


func _first_diff(a: String, b: String) -> String:
	var i := 0
	while i < mini(a.length(), b.length()) and a[i] == b[i]:
		i += 1
	return "at %d: shown ...%s... bare ...%s..." % [i, a.substr(maxi(0, i - 80), 200), b.substr(maxi(0, i - 80), 200)]
