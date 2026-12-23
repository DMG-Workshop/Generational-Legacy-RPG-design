## Spells outside a fight (GameFieldSpells, data/world/field_spells.json, ui/play/spell_panel.gd): healing anywhere, and the uses fighting spells
## have by their tags: light, a camp fire, a tree or an outcrop cleared, ice over a little water, a locked door broken, wild creatures kept off,
## hidden things sensed. Every caster class has some; each costs mana, a refusal costs none and says why; what lasts is saved, ends, and goes with
## its heir; a replay's `cast` does the same; no die of the dynasty's is drawn. Then the panel by mouse, key, gamepad and touch.
## Run: godot --headless --path . -s res://tests/test_game_field_spells.gd
extends SceneTree

const GameApp := preload("res://ui/play/game_app.gd")
const SpellPanel := preload("res://ui/play/spell_panel.gd")
const RadialMenu := preload("res://ui/play/radial_menu.gd")
const UiSettings := preload("res://ui/play/ui_settings.gd")
const RoadsideArt := preload("res://ui/play/roadside_art.gd")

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
	test_classes()
	test_heal_anywhere()
	test_light()
	test_fire()
	test_burn_and_break()
	test_ice()
	test_repel()
	test_sense()
	test_save()
	test_replay()
	test_mana()
	await test_panel()
	await test_pad()
	await test_touch()
	print("field spell tests: %d checks, %d failures" % [checks, fails])
	quit(1 if fails > 0 else 0)


func _frames(n: int) -> void:
	for _i in n:
		await process_frame


func _dyn(class_id: String = "mage", level: int = 80) -> GameDynasty:
	var d := GameDynasty.new_game(7, "Tess", class_id, "faetouched", "human")
	d.pending_event = {}
	d.heir.level = level
	d.heir.learn_spells()
	d.heir.hp = d.heir.max_hp()
	d.heir.mp = d.heir.max_mp()
	return d


func _hour(d: GameDynasty, h: float) -> void:
	var span := float(GameDay.setting("day_seconds"))
	d.world_seconds = span * 3.0 + fposmod(h / 24.0 - float(GameDay.setting("start_phase")), 1.0) * span


## A sandbox with the heir in the wilds, on the first tile outward from their start that `want` (func(Vector2i) -> bool) takes.
func _at(d: GameDynasty, want: Callable) -> GameSandbox:
	var s := GameSandbox.start(d)
	var from := s.heir
	var ground := GamePath.world_ground(d)
	for r in range(30, 700, 3):
		for i in 48:
			var a := TAU * float(i) / 48.0
			var t := from + Vector2i(roundi(cos(a) * float(r)), roundi(sin(a) * float(r)))
			if not GameWorldGen.in_world(t.x, t.y) or not GamePath.passable(ground, Vector3i(t.x, -1, t.y), {"water": false, "ignore_blocks": false}):
				continue
			if want.call(t):
				s.heir = t
				s.creatures = []
				return s
	ok(false, "(no such spot found)")
	return s


func _open(d: GameDynasty) -> GameSandbox:
	return _at(d, func(t: Vector2i): return not GameSandbox.in_town(t.x, t.y) and not GameCamp.near_place(Vector2(t)))


func _in_barrow(d: GameDynasty) -> GameSandbox:
	var s := GameSandbox.start(d)
	var door: Dictionary = GameSpaces.space("world/hollow_barrow")["door"]
	s.heir = Vector2i(int(door["x"]), int(door["z"]))
	s.use()
	s.denizens.clear()
	return s


func test_data() -> void:
	ok(GameFieldSpells.validate().is_empty(), "the data is valid: %s" % str(GameFieldSpells.validate()))
	var u := GameFieldSpells.use_def("burn")
	var was: Variant = u["match"]
	u["match"] = [{"element": "cheese"}]
	ok(not GameFieldSpells.validate().is_empty(), "a match that fits no spell is caught")
	u["match"] = [{"id": "fireball"}]
	ok(not GameFieldSpells.validate().is_empty(), "and one that names a spell instead of a tag")
	u["match"] = was
	u["cost"] = 0.5
	ok(not GameFieldSpells.validate().is_empty(), "a use for less than the spell's own mana is caught")
	u["cost"] = 1.0
	ok(GameFieldSpells.validate().is_empty(), "(restored)")
	ok(GameFieldSpells.uses_of(GameCombat.spell("fireball")) == ["light", "kindle", "burn"], "fire lights, warms and clears")
	ok(GameFieldSpells.uses_of(GameCombat.spell("mana_tap")).is_empty(), "a spell that costs nothing has no use")
	ok(GameFieldSpells.uses_of({"mp": 5, "element": "frost", "school": "new"}) == ["freeze"], "a new spell has its uses by its tags")


func test_classes() -> void:
	for id in GameData.classes:
		var h := _dyn(str(id), 30).heir
		if h.spells.is_empty():
			continue
		var uses := {}
		for sp in h.spells:
			for use in GameFieldSpells.uses_of(GameCombat.spell(str(sp))):
				uses[use] = true
		ok(uses.size() >= 1, "a level-30 %s has a use for a fighting spell: %s" % [id, str(uses.keys())])


func test_heal_anywhere() -> void:
	var d := _dyn("cleric")
	d.party.members.append({"id": "bren_cask", "name": "Bren", "hp": 1, "mp": 0, "level": 40, "gen": 1, "due": 0.0, "battles": 0, "hired_gen": 1, "diseases": []})
	d.party.history["bren_cask"] = {"name": "Bren", "status": "serving", "gen": 1, "first_gen": 1, "battles": 0, "fallen": [], "line": 0, "past": [], "born": d.world.year - 30.0, "rolled": d.world.year}
	var s := GameSandbox.start(d)
	var dice := d.rng.state
	var cost := GameCombat.ability_cost(GameCombat.spell("mass_heal"), d.heir.level)
	for where in ["town", "wilds", "indoors"]:
		if where == "wilds":
			s = _open(d)
		elif where == "indoors":
			s.space = "world/kingshold/forge"
		d.heir.hp = 1
		d.party.member("bren_cask")["hp"] = 1
		d.heir.mp = d.heir.max_mp()
		var r := s.cast("mass_heal")
		ok(bool(r["ok"]) and d.heir.hp > 1 and int(d.party.member("bren_cask")["hp"]) > 1 and d.heir.mp == d.heir.max_mp() - cost, "%s: the heir and the companion are mended for %d mana: %s" % [where, cost, r["text"]])
	ok(d.rng.state == dice, "no die was drawn")
	d.start_hunt("hunt")
	ok(not bool(s.cast("mass_heal")["ok"]) and not bool(s.cast("radiant_burst", "light")["ok"]), "never in a fight")


func test_light() -> void:
	var d := _dyn("cleric")
	_hour(d, 12.0)
	var s := _open(d)
	d.world.weather_id = "clear"
	d.heir.mp = d.heir.max_mp()
	var mp := d.heir.mp
	var no := s.cast("radiant_burst", "light")
	ok(GameDay.sight_mult(d) >= 1.0 and not bool(no["ok"]) and d.heir.mp == mp and str(no["text"]).contains("light enough"), "on a clear day it is refused, free: %s" % no["text"])
	d.world.weather_id = "fog"
	_hour(d, 1.0)
	var sight := GameSight.mult(d)
	ok(bool(s.cast("radiant_burst", "light")["ok"]) and d.heir.mp < mp and GameFieldSpells.active(d, "light"), "at night it is lit")
	ok(GameSight.mult(d) > sight or sight >= 1.25, "and the heir sees farther through the weather")
	ok(RoadsideArt.glow_sources(s).size() == 1, "and it shines round the heir")
	mp = d.heir.mp
	var again := s.cast("radiant_burst", "light")
	ok(not bool(again["ok"]) and d.heir.mp == mp and str(again["text"]).contains("left"), "a second is refused while it burns: %s" % again["text"])
	d.world_seconds += float(GameFieldSpells.use_def("light")["seconds"]) + 1.0
	s.step()
	ok(d.field_spells.is_empty() and s.log.any(func(l): return str(l["text"]).contains("light fades")) and GameSight.mult(d) == sight, "it ends, and says so")
	# in a dungeon
	var e := _dyn("cleric")
	var b := _in_barrow(e)
	var h := b.heir
	var far := GameDungeonArt.darkness(b.space, h.x, h.y - 6, h.x, h.y, [{"x": -99, "z": -99, "r": 1.0}])
	ok(bool(b.cast("radiant_burst", "light")["ok"]), "it is lit in a dungeon")
	ok(GameDungeonArt.darkness(b.space, h.x, h.y - 6, h.x, h.y, [{"x": -99, "z": -99, "r": 1.0}], GameFieldSpells.light_tiles(e)) < far, "whose dark draws back")
	ok(GameFieldSpells.notice_tiles(e) == 1, "and traps are noticed farther off")
	e.gen += 1
	ok(not GameFieldSpells.active(e, "light"), "it ends with its heir")


func test_fire() -> void:
	var d := _dyn("mage")
	_hour(d, 1.0)
	var town := GameSandbox.start(d)
	ok(str(town.cast("fireball", "kindle")["text"]).contains("Too near"), "no fire in a town")
	var s := _open(d)
	var mp := d.heir.mp
	var r := s.cast("fireball", "kindle")
	ok(bool(r["ok"]) and GameCamp.active(s) and s.camp.has("spell"), "a camp fire with no tent: %s" % r["text"])
	ok(mp - d.heir.mp == 2 * GameCombat.ability_cost(GameCombat.spell("fireball"), d.heir.level), "for twice the spell's mana")
	ok(GameCamp.covers(s, s.heir_point().x + 2.0, s.heir_point().y), "it keeps the dark off")
	d.heir.hp = 1
	mp = d.heir.mp
	ok(not bool(GameCamp.rest(s)["ok"]) and d.heir.mp == mp and d.heir.hp == 1, "no one rests at it, so it gives no mana back")
	GameCraft.add_material(d, "meat", 9)
	GameCraft.add_material(d, "herb", 9)
	ok(not bool(s.cast("fireball", "kindle")["ok"]), "one fire at a time")
	# a save and a load
	s.remember()
	var back := GameDynasty.from_dict(JSON.parse_string(JSON.stringify(d.to_dict())))
	var t := GameSandbox.start(back)
	ok(GameCamp.active(t) and t.camp.has("spell") and int(t.camp["cooks"]) == 1 and int(t.camp["rests"]) == 0, "it still burns after a load")
	ok(bool(GameCamp.cook(t)["ok"]) and not bool(GameCamp.cook(t)["ok"]), "it cooks one meal")
	t.remember()
	var third := GameSandbox.start(GameDynasty.from_dict(JSON.parse_string(JSON.stringify(back.to_dict()))))
	ok(GameCamp.active(third) and int(third.camp["cooks"]) == 0, "and a load does not give the meal back")
	back.world_seconds += float(GameFieldSpells.use_def("kindle")["seconds"]) + 1.0
	t.step()
	t.remember()
	ok(not GameCamp.active(t) and back.field_spells.is_empty(), "it burns out, and nothing of it is left to save")
	ok(bool(GameCamp.strike(s)["ok"]) and not str(s.log.back()["text"]).contains("tent"), "struck, no tent is rolled up: %s" % s.log.back()["text"])
	s.remember()
	ok(not GameSandbox.start(d).camp.has("spell"), "and it does not come back")


func test_burn_and_break() -> void:
	var d := _dyn("mage")
	var tree := func(t: Vector2i): return GameFieldSpells._node_near(d, t.x, t.y, "burn", true) != GameWorldGen.NOWHERE
	var s := _at(d, tree)
	var at := GameFieldSpells._node_near(d, s.heir.x, s.heir.y, "burn", true)
	var stores := d.stores.duplicate(true)
	var r := s.cast("fireball", "burn")
	ok(bool(r["ok"]) and GameWoods.is_down(d, at.x, at.y) and at in s.dirty, "a tree is burned away: %s" % r["text"])
	ok(d.stores == stores, "and gives no wood")
	ok(GamePath.passable(GamePath.world_ground(d), Vector3i(at.x, -1, at.y), {"water": false, "ignore_blocks": false}), "the way is open")
	var rock := func(t: Vector2i): return GameFieldSpells._node_near(d, t.x, t.y, "break", false) != GameWorldGen.NOWHERE
	s = _at(d, rock)
	at = GameFieldSpells._node_near(d, s.heir.x, s.heir.y, "break", false)
	r = s.cast("chain_lightning", "break")
	ok(bool(r["ok"]) and d.stores == stores and GameWoods.look_of(d, at.x, at.y) == "", "an outcrop is broken, gives nothing and leaves bare ground: %s" % r["text"])
	ok(GamePath.passable(GamePath.world_ground(d), Vector3i(at.x, -1, at.y), {"water": false, "ignore_blocks": false}), "and that way is open")
	ok(GameWoods.hint(d, at.x, at.y).find("  ") < 0, "(no nameless stump is spoken of)")
	var back := GameDynasty.from_dict(JSON.parse_string(JSON.stringify(d.to_dict())))
	ok(back.felled.size() == d.felled.size() and GameWoods.is_down(back, at.x, at.y), "both are still gone after a load")
	# a locked door
	var e := _dyn("mage")
	var b := _in_barrow(e)
	var mp := e.heir.mp
	ok(not bool(b.cast("chain_lightning", "break")["ok"]) and e.heir.mp == mp, "with no locked door beside them nothing is broken or paid")
	var lk: Dictionary = GameDungeons.layout(b.space)["locks"][0]
	for a in GameInterior.AROUND:
		var c := Vector2i(int(lk["x"]), int(lk["z"])) + Vector2i(a)
		if absi(a.x) + absi(a.y) == 1 and GameInterior.passable(b.interior, c.x, c.y):
			b.heir = c
	var said := b.use()
	ok(not bool(said["ok"]) and str(said["text"]).contains("Chain Lightning"), "Use at the locked door says a spell could break it: %s" % said["text"])
	r = b.cast("chain_lightning", "break")
	ok(bool(r["ok"]) and GameDungeons.lock_open(e, b.space, str(lk["id"])) and GameInterior.passable(b.interior, int(lk["x"]), int(lk["z"])), "the door is broken open: %s" % r["text"])
	ok(mp - e.heir.mp == 3 * GameCombat.ability_cost(GameCombat.spell("chain_lightning"), e.heir.level), "for three times the spell's mana")


func test_ice() -> void:
	var d := _dyn("mage")
	var wet := func(t: Vector2i): return bool(GameFieldSpells.crossing(d, {"x": t.x, "z": t.y, "dx": 0, "dz": 0})["ok"])
	var s := _at(d, wet)
	var c := GameFieldSpells.crossing(d, GameFieldSpells.spot(s, Vector2i.ZERO))
	var from := s.heir
	var carry := d.clock_carry + d.world.year
	var r := s.cast("cone_of_frost", "freeze")
	ok(bool(r["ok"]) and s.heir == c["to"] and s.heir != from and int(c["tiles"]) <= 7, "over %d tiles of water: %s" % [int(c["tiles"]) - 1, r["text"]])
	ok(d.clock_carry + d.world.year > carry, "the walk over the ice takes its time")
	ok(GameWorldGen.is_water(GameWorldGen.body_at(d.seed_value, (from.x + s.heir.x) / 2, (from.y + s.heir.y) / 2)), "(there was water between)")
	var dry := _open(d)
	var ship: Dictionary = d.boat
	d.boat = {"aboard": true}
	if dry.aboard():
		ok(str(dry.cast("cone_of_frost", "freeze")["text"]).contains("aboard"), "aboard the boat it is refused")
	else:
		ok(false, "(the heir is aboard)")
	d.boat = ship
	var mp := d.heir.mp
	r = dry.cast("cone_of_frost", "freeze", Vector2i(1, 0))
	if GameFieldSpells.crossing(d, GameFieldSpells.spot(dry, Vector2i(1, 0)))["water"] == false:
		ok(not bool(r["ok"]) and d.heir.mp == mp and str(r["text"]).contains("no water"), "away from water: %s" % r["text"])
	var sea := {}
	for r2 in range(10, 900, 2):
		var t := from + Vector2i(r2, 0)
		var o := GameFieldSpells.crossing(d, {"x": t.x, "z": t.y, "dx": 0, "dz": 0})
		if not bool(o["ok"]) and bool(o["water"]):
			sea = {"space": "world", "x": t.x, "z": t.y, "dx": 0, "dz": 0, "depth": 0}
			break
	ok(not sea.is_empty() and GameFieldSpells.why_not(d, sea, "freeze").contains("too wide"), "wide water says so")


func test_repel() -> void:
	var d := _dyn("cleric")
	var town := GameSandbox.start(d)
	ok(str(town.cast("ward", "repel")["text"]).contains("town"), "in a town there is nothing to keep off")
	var s := _open(d)
	var wolf := func(level: int) -> Dictionary:
		var a := GameBehaviour.new_agent(900, "wolf", s.heir_point().x + 0.6, s.heir_point().y)
		a["level"] = level
		a["mode"] = "chase"
		return a
	ok(bool(s.cast("ward", "repel")["ok"]), "the ward is laid")
	s.creatures = [wolf.call(d.heir.level + 3)]
	ok(not s._contact() and d.battle == null, "a wolf beside the heir starts no fight")
	s.step()
	ok(s.creatures.size() >= 1 and str(s.creatures[0]["mode"]) == "flee" and d.battle == null, "it turns away")
	s.creatures = [wolf.call(d.heir.level + 4)]
	ok(s._contact() and d.battle != null, "one far above the heir does not heed it")
	d.battle = null
	d.world_seconds += float(GameFieldSpells.use_def("repel")["seconds"]) + 1.0
	s.creatures = [wolf.call(1)]
	ok(s._contact(), "and when it has ended every wolf bites again")


func test_sense() -> void:
	var d := _dyn("mage")
	var s := _in_barrow(d)
	var tr: Dictionary = GameDungeons.layout(s.space)["traps"][0]
	d.noticed_traps = {}
	s.heir = Vector2i(int(tr["x"]) - 3, int(tr["z"]))
	ok(not GameDungeons.trap_shown(d, s.space, str(tr["id"])), "(a hidden trap)")
	var r := s.cast("expose_weakness", "sense")
	ok(bool(r["ok"]) and GameDungeons.trap_noticed(d, s.space, str(tr["id"])) and GameDungeons.would_notice(d, s.space, str(tr["id"])), "it is felt, shown and can be disarmed: %s" % r["text"])
	var back := GameDynasty.from_dict(JSON.parse_string(JSON.stringify(d.to_dict())))
	ok(GameDungeons.trap_noticed(back, s.space, str(tr["id"])), "and still is after a load")
	s.heir = Vector2i(int(tr["x"]), int(tr["z"])) + Vector2i(1, 0)
	ok(bool(s.disarm(str(tr["id"]))["ok"]) and not GameDungeons.trap_noticed(d, s.space, str(tr["id"])), "tried once, it is spent")
	d.wilds = {}
	var hid := func(t: Vector2i): return GameWildsSites.within(d, float(t.x), float(t.y), 20.0).size() > 0
	var w := _at(d, hid)
	d.wilds = {}
	d.heir.mp = d.heir.max_mp()
	r = w.cast("expose_weakness", "sense")
	ok(bool(r["ok"]) and (d.wilds["found"] as Array).size() > 0 and str(r["text"]).contains("landmarks"), "outside, a landmark is put on the map: %s" % r["text"])
	var veins := GameFieldSpells.apply(d, "expose_weakness", "sense", {"space": GameDelve.space_id(w.heir, 14), "x": w.heir.x, "z": w.heir.y, "dx": 0, "dz": 0, "depth": 14})
	ok(bool(veins["ok"]), "in a mine it feels the rock: %s" % veins["text"])


func test_save() -> void:
	var d := _dyn("mage")
	ok(not d.to_dict().has("field_spells"), "nothing is written until something is cast")
	_hour(d, 1.0)
	var s := _open(d)
	s.cast("fireball", "light")
	s.cast("ward", "repel")
	var back := GameDynasty.from_dict(JSON.parse_string(JSON.stringify(d.to_dict())))
	ok(GameFieldSpells.left(back, "light") == GameFieldSpells.left(d, "light") and GameFieldSpells.active(back, "repel"), "the light and the ward go on after a load")
	ok(JSON.stringify(back.to_dict()["field_spells"]) == JSON.stringify(d.to_dict()["field_spells"]), "written the same way again")
	var now := 100.0
	for bad in [null, 5, [], {"light": 5}, {"light": {"until": "x", "gen": 1}}, {"light": {"until": INF, "gen": 1}}, {"light": {"until": 90, "gen": 1}}, {"light": {"until": 150, "gen": 2}}, {"fire": {"until": 150, "gen": 1}}, {"cheese": {"until": 150, "gen": 1}}]:
		ok(GameFieldSpells.load_state(bad, now, 1).is_empty(), "damaged, over or another heir's: dropped (%s)" % str(bad))
	ok(int(GameFieldSpells.load_state({"light": {"until": 1.0e9, "gen": 1}}, now, 1)["light"]["until"]) == 340, "a time too long is cut")


func test_replay() -> void:
	var r := GameReplay.begin(7, "Tess", "cleric", "faetouched", "human", GameSex.MALE, 1)
	var d := r.dynasty
	var s := _open(d)
	r = GameReplay.begin(7, "Tess", "cleric", "faetouched", "human", GameSex.MALE, 1)
	d = r.dynasty
	if d.has_pending_event():
		r.do({"op": "resolve", "choice": 0})
	ok(r.do({"op": "cast", "spell": "ward"})["ok"] and str(d.blessing["spell"]) == "ward", "a blessing is a command")
	for i in 3:
		r.do({"op": "rest"})
		if d.has_pending_event():
			r.do({"op": "resolve", "choice": 0})
	var cmd := {"op": "cast", "spell": "ward", "use": "repel", "space": "world", "x": s.heir.x, "z": s.heir.y, "dx": 0, "dz": 1, "depth": 0}
	var did := r.do(cmd)
	ok(did["ok"] and GameFieldSpells.active(d, "repel"), "and so is a use at a spot: %s" % did["error"])
	ok(not r.do(cmd)["ok"], "refused while it lasts")
	ok(not r.do({"op": "cast", "spell": "ward", "use": "repel", "space": "world", "x": "a"})["ok"] and not r.do({"op": "cast"})["ok"] and not r.do({"op": "cast", "spell": "fireball", "use": "burn", "space": "world", "x": 1, "z": 1, "dx": 0, "dz": 0, "depth": 0})["ok"], "a damaged one, or a spell not known, is turned away")
	var read := GameReplay.from_text(r.to_text())
	var res := GameReplay.play(read["replay"])
	ok(bool(res["ok"]), "the replay plays back exactly: %s" % res["error"])


func test_mana() -> void:
	var d := _dyn("mage")
	_hour(d, 1.0)
	var s := _open(d)
	s.cast("fireball", "light")
	var mp := d.heir.mp
	for i in 60:
		s.feed_clock(1.0)
	ok(d.heir.mp == mp, "a minute of waiting gives no mana back")
	d.heir.mp = 3
	var r := s.cast("fireball", "kindle")
	ok(not bool(r["ok"]) and d.heir.mp == 3 and str(r["text"]).contains("mana"), "too little mana: %s" % r["text"])
	var one := _dyn("mage", 1)
	var g := _open(one)
	_hour(one, 1.0)
	ok(bool(g.cast("fireball", "light")["ok"]), "a level-1 mage can light the way (%d of %d mana left)" % [one.heir.mp, one.heir.max_mp()])


# ---------------------------------------------------------------- the panel

func _app(class_id: String) -> Node:
	root.size = Vector2i(1280, 720)
	var app: Node = GameApp.new()
	root.add_child(app)
	await _frames(3)
	app.closed_badly = false
	app.new_game("Tess", class_id, "faetouched", 7)
	var d: GameDynasty = app.dynasty
	d.pending_event = {}
	d.heir.level = 40
	d.heir.learn_spells()
	d.heir.mp = d.heir.max_mp()
	d.heir.hp = 1
	await _frames(2)
	app.show_sandbox()
	await _frames(3)
	return app


func _panel(map: Node) -> Control:
	for c in map.get_children():
		if c.get_script() == SpellPanel and not c.is_queued_for_deletion():
			return c
	return null


func _named(p: Node, id: String) -> Node:
	for c in p.find_children("*", "", true, false):
		if str(c.name) == id:
			return c
	return null


func _key(code: int) -> InputEventKey:
	var e := InputEventKey.new()
	e.keycode = code
	e.physical_keycode = code
	e.pressed = true
	return e


func test_panel() -> void:
	var app: Node = await _app("cleric")
	var map: Node = app.current
	var d: GameDynasty = app.dynasty
	ok(not map.slots["cast"].dim, "in a town the Cast slot is lit for a cleric")
	map._unhandled_input(_key(KEY_5))
	await _frames(2)
	var p := _panel(map)
	ok(p != null and map._modal_open(), "the 5 key opens the spells and the world waits")
	ok(_named(p, "Cast_mass_heal_") is Button and _named(p, "Shut_ward_repel") is Label and (_named(p, "Shut_ward_repel") as Label).text.contains("town"), "a heal is a key; what cannot be cast here says why")
	ok(_named(p, "FightOnly") == null or (_named(p, "FightOnly") as Label).text.contains("fight"), "spells for a fight only are named")
	(_named(p, "Cast_mass_heal_") as Button).pressed.emit()
	await _frames(2)
	ok(d.heir.hp > 1 and _panel(map) == p and map.last_line.contains("Mass Heal"), "a press heals, says so and leaves the panel up: %s" % map.last_line)
	(_named(p, "Cast_ward_") as Button).pressed.emit()
	await _frames(2)
	ok(_panel(map) == null and str(d.blessing["spell"]) == "ward", "a blessing closes it")
	map._unhandled_input(_key(KEY_F4))
	await _frames(2)
	ok(_panel(map) != null, "F4 opens it")
	map._unhandled_input(_key(KEY_F4))
	await _frames(2)
	ok(_panel(map) == null, "and puts it away")
	ok(map.sb.thing_actions({"kind": "heir", "name": "Tess", "id": ""}).any(func(a): return str(a["id"]) == "cast"), "the heir's own menu has it")
	map._thing_act({"kind": "heir", "name": "Tess", "id": ""}, "cast", map.sb.heir)
	await _frames(2)
	ok(_panel(map) != null, "and it opens the panel")
	app.queue_free()
	await _frames(2)


func test_pad() -> void:
	var app: Node = await _app("cleric")
	var map: Node = app.current
	var ids: Array = RadialMenu.data()["items"].map(func(i): return str(i["id"]))
	map._open_from_ring("spells", true)
	await _frames(4)
	var p := _panel(map)
	var f := root.gui_get_focus_owner()
	ok("spells" in ids and p != null and f is Button and p.is_ancestor_of(f), "from the pad's ring the focus is on the first spell (%s)" % (str(f.name) if f != null else "nothing"))
	if f is Button:
		var mp: int = app.dynasty.heir.mp
		var name := str(f.name)
		for pressed in [true, false]:
			var e := InputEventJoypadButton.new()
			e.button_index = JOY_BUTTON_A
			e.pressed = pressed
			Input.parse_input_event(e)
			await _frames(2)
		ok(app.dynasty.heir.mp < mp, "A casts it (%s): %s" % [name, map.last_line])
	app.queue_free()
	await _frames(2)


func test_touch() -> void:
	UiSettings.force_touch = 1
	var app: Node = await _app("cleric")
	var map: Node = app.current
	ok(map.cast_button.visible, "a touch screen has its Cast button in the open world")
	map.cast_button.pressed.emit()
	await _frames(2)
	var p := _panel(map)
	var b := _named(p, "Cast_mass_heal_") as Button
	ok(b != null and b.size.y >= float(UiSettings.setting("touch_target_px")), "its keys are tall enough for a thumb: %s" % str(b.size))
	app.dynasty.field_spells = {"light": {"until": int(app.dynasty.world_seconds) + 100, "gen": 1}}
	map._refresh_status()
	ok(map.status.text.contains("Light 1:"), "what lasts leads on the status line: %s" % map.status.text)
	app.queue_free()
	UiSettings.force_touch = -1
	await _frames(2)
