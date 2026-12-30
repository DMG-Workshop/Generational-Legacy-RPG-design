## The balance of the creatures' own moves (GameSignature, data/combat/signatures.json): heirs the autopilot played up to some levels
## (tools/ally_balance.gd's houses) fight each creature of the wild at their own level, alone and by twos, and each legend at a level of
## its own, with the moves and without them, on the same dice. The autopilot answers no warning, so a player who does loses less.
## Run: godot --headless --path . -s res://tools/signature_balance.gd -- [classes=warrior,ranger,mage,cleric] [levels=10,16,24,32] [seeds=1-3]
##        [trials=1] [houses=<a directory to keep the played houses in>]
## With MIND=1 in the environment it is their minds (GameFoeMind) that are there or not, the moves being there both times; the last column is
## then in how many fights a mind said something.
## It prints for each creature: fights, won % without and with its move, the heir's health lost % without and with it, rounds a fight, and in how many its move was seen (announced or done).
extends "res://tools/ally_balance.gd"


func _init() -> void:
	_levels = [10, 16, 24, 32]
	_trials = 1
	GameData.load_all()
	_classes = ["warrior", "ranger", "mage", "cleric"]
	_seeds = Balance.seed_range(1, 3)
	if not _read_args():
		quit(2)
		return
	_run()
	quit(0)


func _run() -> void:
	var rows := {}
	for cls in _classes:
		for level in _levels:
			for sv in _seeds:
				var text := _kept_house(str(cls), int(sv), int(level))
				if text == "":
					continue
				for c in GameData.creatures:
					var id := str(c["id"])
					if GameSignature.of(id).is_empty():
						continue
					var great := bool(c.get("boss", false)) or id == "blind_wyrm"
					for n in [1] if great else [1, 2]:
						for t in _trials:
							for own in [false, true]:
								var r := _one(text, id, n, 1000003 * int(sv) + 7919 * t + int(level) + n, own, great)
								for key in ["%s|%d" % [id, n], "all legends|1" if great else "all wild|%d" % n]:
									var row: Array = rows.get(key, [0, 0, 0, 0.0, 0.0, 0.0, 0.0, 0])
									row[0] += 0 if own else 1
									row[2 if own else 1] += r[0]
									row[4 if own else 3] += r[1]
									row[6 if own else 5] += r[2]
									row[7] += r[3]
									rows[key] = row
	print("%-22s fights   won %% (without, with)   health lost %%   rounds     its move seen %%" % "")
	for key in rows:
		var r: Array = rows[key]
		var n := float(r[0])
		print("%-22s %5d %8.0f %5.0f %13.0f %5.0f %9.1f %5.1f %5.0f" % [key, r[0], 100.0 * r[1] / n, 100.0 * r[2] / n, 100.0 * r[3] / n, 100.0 * r[4] / n, r[5] / n, r[6] / n, 100.0 * r[7] / n])


func _one(text: String, id: String, n: int, dice: int, own: bool, great: bool) -> Array:
	var d := _load(text)
	d.heir.full_heal()
	d.party.rest(d)
	d.rng.seed = dice
	var b: GameBattle
	if id == "blind_wyrm":
		var boss: Dictionary = GameUnderLand.data()["boss"]
		b = d.start_champion(id, GameUnderLife.boss_level(d), {"rank": "lesser", "legend": "", "name": str(boss["name"]), "key": "under:wyrm", "roll": dice})
	elif great:
		var foe := d._make_enemy(GameCombat.creature_def(id), 1.0, 1.0, maxi(1, d.heir.level - 6))
		GameVariety.dress_boss(d, foe)
		b = d._begin_battle([foe], "legend")
		b.variety = true
	else:
		var ids: Array = []
		var levels: Array = []
		for i in n:
			ids.append(id)
			levels.append(d.heir.level)
		b = d.start_encounter(ids, "", 1.0, levels, ids.map(func(_x): return ["balance", dice]))
	if not own:
		for e in b.enemies:
			e.get("v", {}).erase("mind" if OS.get_environment("MIND") == "1" else "sig")
	var hp0 := float(d.heir.hp)
	var guard := 0
	var seen := 0
	while not b.is_over() and guard < 200:
		guard += 1
		GameTactics.auto_turn(b)
		if OS.get_environment("MIND") == "1":
			for e in b.enemies:
				var m: Dictionary = e.get("v", {}).get("mind", {})
				if not m.is_empty() and (int(m["stage"]) > 0 or int(m["held"]) > 0 or not m["used"].is_empty() or not m["told"].is_empty()):
					seen = 1
		elif b.events.any(func(ev): return str(ev["type"]) == "signature"):
			seen = 1
	return [1 if b.result == "victory" else 0, clampf((hp0 - float(maxi(0, d.heir.hp))) / hp0, 0.0, 1.0), float(guard), seen]
