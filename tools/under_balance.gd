## The underworld's balance run: the autopilot plays heirs of some classes up to some levels (real lives, tools/ally_balance.gd's houses), and each
## then fights what lives in each land of the underworld (GameUnderLife: its creatures by their weights, at the levels they have for that heir),
## alone and by twos, and the great beasts, rested before each fight and with the companions the house has. Nothing of the game is changed.
## Run: godot --headless --path . -s res://tools/under_balance.gd -- [classes=warrior,ranger,mage,cleric] [levels=10,16,24,32] [seeds=1-3]
##        [trials=6] [houses=<a directory to keep the played houses in>]
## It prints for each land and heir's level the share of fights won and of the heir's health lost in them.
extends "res://tools/ally_balance.gd"


func _init() -> void:
	_levels = [10, 16, 24, 32]
	_trials = 6
	GameData.load_all()
	_classes = ["warrior", "ranger", "mage", "cleric"]
	_seeds = Balance.seed_range(1, 3)
	if not _read_args():
		quit(2)
		return
	_run()
	quit(0)


func _run() -> void:
	var rows := {}   # "land|foes|level" -> [fights, won, health lost]
	var lands: Dictionary = GameUnderLand.data()["lands"]
	var many := {}
	for cls in _classes:
		for level in _levels:
			for sv in _seeds:
				var text := _kept_house(str(cls), int(sv), int(level))
				if text == "":
					continue
				many[level] = int(many.get(level, 0)) + 1
				for land in lands:
					if (lands[land]["foes"] as Array).is_empty():
						continue
					for foes in [1, 2]:
						for t in _trials:
							_add(rows, "%s|%d|%d" % [land, foes, level], _fight_there(text, lands[land], foes, 1000003 * int(sv) + 7919 * t + int(level)))
				for boss in GameUnderLand.bosses():
					for t in _trials:
						_add(rows, "%s|1|%d" % [boss, level], _fight_there(text, {"boss": str(boss)}, 1, 1000003 * int(sv) + 7919 * t + int(level)))
	print("houses at each level: ", many)
	print("won %, health lost %")
	print("%-14s foes %s" % ["land", "".join(_levels.map(func(l): return "%16s" % ("level %d" % l)))])
	for land in lands.keys() + GameUnderLand.bosses():
		for foes in [1, 2]:
			if not _levels.any(func(l): return rows.has("%s|%d|%d" % [land, foes, l])):
				continue
			var line := "%-14s %4d " % [land, foes]
			for l in _levels:
				var r: Array = rows.get("%s|%d|%d" % [land, foes, l], [0, 0, 0.0])
				line += "%16s" % ("-" if int(r[0]) == 0 else "%.0f%%, %.0f%%" % [100.0 * r[1] / r[0], 100.0 * r[2] / r[0]])
			print(line)


func _add(rows: Dictionary, key: String, f: Array) -> void:
	var r: Array = rows.get(key, [0, 0, 0.0])
	rows[key] = [r[0] + 1, r[1] + f[0], r[2] + f[1]]


func _fight_there(text: String, land: Dictionary, n: int, dice: int) -> Array:
	var d := _load(text)
	d.heir.full_heal()
	d.party.rest(d)
	d.rng.seed = dice
	var b: GameBattle
	if land.has("boss"):
		var boss: Dictionary = GameUnderLand.boss(str(land["boss"]))
		b = d.start_champion(str(boss["creature"]), GameUnderLife.boss_level(d, str(boss["creature"])), {"rank": "lesser", "legend": "", "name": str(boss["name"]), "key": "under:%s" % ("wyrm" if boss == GameUnderLand.data()["boss"] else str(boss["creature"])), "roll": dice})
	else:
		var ids: Array = []
		var levels: Array = []
		for i in n:
			ids.append(GameUnderLand._pick(land["foes"], GameUnderLand.u([dice, "foe", i])))
			levels.append(GameUnderLife.level_of(land, d.heir.level, GameUnderLand.u([dice, "level", i])))
		b = d.start_encounter(ids, "", 1.0, levels, ids.map(func(id): return ["under", "underground", str(id)]))
	var hp0 := float(d.heir.hp)
	var guard := 0
	while not b.is_over() and guard < 300:
		guard += 1
		GameTactics.auto_turn(b)
	return [1 if b.result == "victory" else 0, clampf((hp0 - float(maxi(0, d.heir.hp))) / hp0, 0.0, 1.0)]
