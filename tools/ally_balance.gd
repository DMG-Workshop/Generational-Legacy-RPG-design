## The allies balance run: how much do kept creatures (GameCreatureAllies, data/creatures/allies.json) and a necromancer's
## raised dead (GameRaiseDead, data/creatures/raised.json) change a fight? The autopilot plays a heir of each class up to a
## level (a real life, so gear, skills and potions are what the bot would have), the house is saved there, and then the same
## hunts (the same foes: every trial of every setup restarts from the same saved house and the same dice) are fought by the
## autopilot with no allies, with 1 or 2 kept creatures and with 1, 2 or 3 raised dead. Nothing of the game is changed.
##
## Run: godot --headless --path . -s res://tools/ally_balance.gd -- [classes=all] [levels=6,14,26] [seeds=1-3] [trials=12]
##        [hunts=hunt,hunt_hard] [kept=wolf,ogre] [dead=goblin,ogre,drake] [setups=none,k1,k2,d1,d2,d3]
##   classes  class ids, or "all" (the eight starting classes, the necromancer among them) (default all)
##   levels   the heir's level the house is saved at (default 6,14,26)
##   seeds    house seeds per class and level (default 1-3); each is a different life, so different gear and skills
##   trials   fights per house, setup and hunt kind: each with its own dice, shared by every setup (default 12)
##   hunts    "hunt" (a plain hunt) and "hunt_hard" (double rewards, harder foes)
##   kept     species of the kept creatures, in order (the first is the one kept alone); dead  species of the raised dead
##   setups   none: the heir alone. The autopilot hires companions, so the house's own are sent home in every setup but own (e.g.
##            own alone, or own+k2: the creatures beside the hirelings the house really has); dc (the dead the class may hold, joined to others with +, e.g. k2+dc); k1 k2 (kept creatures sent along, level 1), g1 g2 (the same grown to the top level); d1 d2 d3 (raised dead standing). Raised dead are given to any class,
##            as `cap` only limits how many the necromancer can raise, so every class can be compared at the same strength
##            c1 c2 (hired companions, the yardstick: a hireling is built as a kept creature is, at companion_power)
##   set      try other numbers without touching the data: a comma list of file.key=value, file a (allies.json) or r
##            (raised.json), e.g. set=a.power=0.8,a.foe_hp=0.3,r.power=0.6; a.draws.mage=0.1 sets a class's own number
##   houses   a directory to keep the played houses in and take them from again: the lives are most of the time, and a change to
##            allies or fights is best compared on the very same houses. Delete it when the lives themselves should be played anew
##   csv      a file to write one line per house, setup and hunt kind to (class, level, seed, hunt, setup, fights, wins, health lost,
##            allies down, allies, rounds), to join the runs of several processes or work out other figures
##   necro    "own" (default): d1 d2 d3 are run for the necromancer classes only, since only they can have the dead; "all": every class
##
## It prints, for each setup, the win share (a fight ends "victory"), the share of the heir's health lost in a won fight
## (damage taken, which shows help well before wins do), how many of the allies were knocked down per fight, and the
## change against "none" on the very same fights with its standard error, worked out over the houses (the fights of one house are
## alike, so the houses are the sample, not the fights: more seeds narrow it, more trials hardly do). Compare before and after a change on the same arguments: the figures follow
## from the seeds. Slow: about 2 s per house and a few seconds per 100 fights; split classes over several processes.
extends SceneTree

const Balance := preload("res://tools/balance.gd")

var _classes: Array = []
var _levels: Array = [6, 14, 26]
var _seeds: Array = []
var _trials := 12
var _hunts: Array = ["hunt", "hunt_hard"]
var _kept: Array = ["wolf", "ogre"]
var _dead: Array = ["goblin", "ogre", "drake"]
var _setups: Array = ["none", "k1", "k2", "d1", "d2", "d3"]
var _necro_all := false
var _csv := ""
var _houses := ""
var _by_house := {}   # "class|level|hunt|setup" -> {seed: [fights, wins, hp lost]}
var _sets: Array = []   # [["a"|"r", key, value]]


func _init() -> void:
	GameData.load_all()
	_classes = GameData.starting_ids(GameData.classes)
	_seeds = Balance.seed_range(1, 3)
	if not _read_args():
		quit(2)
		return
	_run()
	quit(0)


func _read_args() -> bool:
	for a in OS.get_cmdline_user_args():
		var kv: PackedStringArray = str(a).split("=", true, 1)
		var v := kv[1] if kv.size() > 1 else ""
		match kv[0]:
			"classes":
				if v != "all":
					_classes = Array(v.split(",", false))
			"levels":
				_levels = Array(v.split(",", false)).map(func(s): return int(s))
			"seeds":
				_seeds = Balance.parse_seeds(v)
			"trials":
				_trials = maxi(1, int(v))
			"hunts":
				_hunts = Array(v.split(",", false))
			"kept":
				_kept = Array(v.split(",", false))
			"dead":
				_dead = Array(v.split(",", false))
			"setups":
				_setups = Array(v.split(",", false))
			"set":
				for item in v.split(",", false):
					var p: PackedStringArray = item.split("=", true, 1)
					var fk: PackedStringArray = p[0].split(".", true, 1)
					if p.size() < 2 or fk.size() < 2 or not fk[0] in ["a", "r"]:
						print("bad set: ", item)
						return false
					_sets.append([fk[0], fk[1], float(p[1])])
			"houses":
				_houses = v
			"csv":
				_csv = v
			"necro":
				_necro_all = v == "all"
			_:
				print("unknown argument: ", a)
				return false
	for row in _sets:
		var tbl: Dictionary = GameCreatureAllies.data() if row[0] == "a" else GameRaiseDead.data()
		var deep: PackedStringArray = str(row[1]).split(".")
		if deep.size() == 2 and tbl["settings"].get(deep[0]) is Dictionary:
			tbl["settings"][deep[0]][deep[1]] = row[2]
			continue
		if not (tbl["settings"] as Dictionary).has(row[1]):
			print("no such setting: ", row)
			return false
		tbl["settings"][row[1]] = row[2]
	for c in _classes:
		if not GameData.classes.has(c):
			print("unknown class: ", c)
			return false
	return not _seeds.is_empty() and not _kept.is_empty() and not _dead.is_empty()


## The autopilot plays a `cls` heir (a fresh dynasty on `seed`, later heirs chosen when one dies) until the heir stands at
## `level`, healed and rested; returns the house as a saved dictionary (JSON text), or "" when no heir got there.
func _house(cls: String, seed: int, level: int) -> String:
	var d := GameDynasty.new_game(seed * 7 + level, "", cls, "faetouched", "human")
	var guard := 0
	while guard < 4000 and d.state != "ended":
		guard += 1
		if d.state == "succession":
			GameBot.choose_best(d)
			continue
		if d.state != "life":
			break
		if d.heir.level >= level and d.battle == null and not d.has_pending_event():
			if d.heir.class_id != cls:
				return ""
			d.heir.full_heal()
			return JSON.stringify(d.to_save())
		GameBot.step(d)
	return ""


## `_house`, kept in the `houses` directory when one was given (an empty file: no heir got there).
func _kept_house(cls: String, seed: int, level: int) -> String:
	if _houses == "":
		return _house(cls, seed, level)
	var path := "%s/%s_%d_%d.json" % [_houses, cls, level, seed]
	if FileAccess.file_exists(path):
		return FileAccess.get_file_as_string(path)
	var text := _house(cls, seed, level)
	DirAccess.make_dir_recursive_absolute(_houses)
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file != null:
		file.store_string(text)
	return text


func _load(text: String) -> GameDynasty:
	var d := GameDynasty.from_dict(JSON.parse_string(text))
	d.pending_event = {}
	return d


## Gives the house the allies of `setup`: parts joined with "+", each k<n> kept creatures (g<n>: fully grown ones), c<n> hired companions, d<n> raised
## dead, or dc, as many dead as the heir's class may hold (none for any class but the necromancers). The companions the house
## hired itself stay only when "own" is among the parts.
func _equip(d: GameDynasty, setup: String) -> void:
	var parts := setup.split("+", false)
	if not "own" in parts:
		d.party.members = []
	for part in parts:
		if part in ["none", "own"]:
			continue
		var kind := part.substr(0, 1)
		var n := GameRaiseDead.cap(d) if part == "dc" else (int(part.substr(1)) if part.length() > 1 else 0)
		if part == "dc":
			kind = "d"
		match kind:
			"k", "g":   # kept creatures: g are fully grown (GameCreatureAllies.xp_cap), k have never fought
				for i in n:
					var sp := str(_kept[i % _kept.size()])
					var e := GameRoster.add(d, sp, "Kept %d" % (i + 1))
					if e.is_empty():
						continue
					e["age"] = GameRanch.adult_at(e) + 0.5
					e["stage"] = "adult"
					e["mood"] = 100
					e["follows"] = true
					if kind == "g":
						e["ally_xp"] = GameCreatureAllies.xp_cap()
			"c":   # hired companions (the party tests' way: no tavern trip)
				for id in ["bren_cask", "hulda_stonebrow"].slice(0, n):
					if GameParty.def(id).is_empty():
						continue
					d.party.members.append({"id": id, "name": GameParty.def(id)["name"], "hp": 1, "mp": 0, "level": d.heir.level, "gen": 1,
						"due": 0.0, "battles": 0, "hired_gen": 1, "diseases": []})
					d.party.history[id] = {"name": GameParty.def(id)["name"], "status": "serving", "gen": 1, "first_gen": 1, "battles": 0,
						"fallen": [], "line": 0, "past": [], "born": d.world.year - 30.0, "rolled": d.world.year}
				d.party.rest(d)
			"d":
				for i in n:
					var sp := str(_dead[i % _dead.size()])
					d.undead.append({"id": d._take_id(), "species": sp, "name": "Risen %d" % (i + 1), "until": float(d.world.year) + 50.0})


## One fight from the saved house with these dice: [won 0/1, share of the heir's health lost, allies down, allies, rounds].
func _fight(text: String, setup: String, kind: String, dice: int) -> Array:
	var d := _load(text)
	_equip(d, setup)
	d.heir.full_heal()
	d.rng.seed = dice
	var b := d.start_hunt(kind)
	var allies := 0
	for u in b.allies:
		if GameCreatureAllies.is_creature(u) or GameRaiseDead.is_undead(u):
			allies += 1
	var hp0 := float(d.heir.hp)
	var guard := 0
	while not b.is_over() and guard < 300:   # (GameBot.fight, but the heir's health is read before the fight is settled)
		guard += 1
		GameTactics.auto_turn(b)
	var hp1 := float(maxi(0, d.heir.hp))
	d.finish_battle()
	var down := 0
	for u in b.allies:
		if (GameCreatureAllies.is_creature(u) or GameRaiseDead.is_undead(u)) and u.hp <= 0:
			down += 1
	return [1 if b.result == "victory" else 0, clampf((hp0 - hp1) / hp0, 0.0, 1.0), down, allies, b.turn]


func _run() -> void:
	var started := Time.get_ticks_msec()
	# rows[class][level][hunt][setup] = [fights, wins, hp lost, allies down, allies, rounds] summed over houses and trials
	var rows := {}
	var lines: PackedStringArray = ["class,level,seed,hunt,setup,fights,wins,hp_lost,down,allies,rounds"]
	print("Allies balance: classes %s, levels %s, seeds %s, %d fights per house/setup/hunt, kept %s, dead %s" % [
		",".join(_classes.map(func(c): return str(c))), str(_levels), str(_seeds), _trials, ",".join(_kept.map(func(c): return str(c))), ",".join(_dead.map(func(c): return str(c)))])
	for cls in _classes:
		var necro: bool = (GameRaiseDead.data()["classes"] as Dictionary).has(cls)
		for level in _levels:
			for seed in _seeds:
				var text := _kept_house(str(cls), int(seed), int(level))
				if text == "":
					print("  (no %s house at level %d on seed %d)" % [cls, level, seed])
					continue
				if necro:
					var nd := _load(text)
					print("  (%s house, level %d, seed %d: the dead it may hold: %d)" % [cls, level, seed, GameRaiseDead.cap(nd)])
				for kind in _hunts:
					for setup in _setups:
						if (setup.contains("d")) and not necro and not _necro_all:
							continue
						var key := "%s|%d|%s|%s" % [cls, level, kind, setup]
						var r: Array = rows.get(key, [0, 0, 0.0, 0, 0, 0])
						var own := [0, 0, 0.0, 0, 0, 0]   # this house's share of the row
						for t in _trials:
							var f := _fight(text, str(setup), str(kind), 1000003 * int(seed) + 7919 * t + int(level))
							r[0] += 1
							r[1] += int(f[0])
							r[2] += float(f[1])
							r[3] += int(f[2])
							r[4] += int(f[3])
							r[5] += int(f[4])
							for i in 6:
								own[i] += f[i - 1] if i > 0 else 1
						rows[key] = r
						if not _by_house.has(key):
							_by_house[key] = {}
						_by_house[key][int(seed)] = own
						lines.append("%s,%d,%d,%s,%s,%d,%d,%.4f,%d,%d,%d" % ([cls, level, seed, kind, setup] + own))
	if _csv != "":
		var file := FileAccess.open(_csv, FileAccess.WRITE)
		if file == null:
			print("cannot write ", _csv)
		else:
			file.store_string("\n".join(lines) + "\n")
	_report(rows)
	print("Took %.0f s." % ((Time.get_ticks_msec() - started) / 1000.0))


## The change of a setup against "none" in points, with the standard error over the houses (each house's own change on its own
## fights is one reading): "win +12.3 (se 2.1) pts, hp lost -8.0 (se 1.2) pts". `keys` are [setup key, none key] pairs.
func _change(keys: Array) -> String:
	var parts: PackedStringArray = []
	for col in [1, 2]:
		var diffs: Array = []
		for pair in keys:
			var a: Dictionary = _by_house.get(pair[0], {})
			var b: Dictionary = _by_house.get(pair[1], {})
			for seed in a:
				if b.has(seed):
					diffs.append(100.0 * (float(a[seed][col]) - float(b[seed][col])) / float(a[seed][0]))
		var n := diffs.size()
		var mean := 0.0
		for x in diffs:
			mean += float(x) / n
		var sq := 0.0
		for x in diffs:
			sq += (float(x) - mean) * (float(x) - mean)
		parts.append("%s %+5.1f (se %.1f) pts" % ["win" if col == 1 else "hp lost", mean, sqrt(sq / (n - 1) / n) if n > 1 else 0.0])
	return "  vs none: " + ", ".join(parts)


func _cell(r: Array) -> String:
	if r.is_empty() or int(r[0]) == 0:
		return "      -"
	var n := float(r[0])
	var down := "%4.2f" % (float(r[3]) / n) if int(r[4]) > 0 else "   -"
	return "win %5.1f%%  hp lost %5.1f%%  down %s  rounds %4.1f" % [100.0 * float(r[1]) / n, 100.0 * float(r[2]) / n, down, float(r[5]) / n]


func _report(rows: Dictionary) -> void:
	for kind in _hunts:
		print("")
		print("== %s ==" % kind)
		# per class and level
		for cls in _classes:
			for level in _levels:
				var base: Array = rows.get("%s|%d|%s|none" % [cls, level, kind], [])
				var any := false
				for s in _setups:
					if rows.has("%s|%d|%s|%s" % [cls, level, kind, s]):
						any = true
				if not any:
					continue
				print("%-12s level %-3d" % [cls, level])
				for s in _setups:
					var r: Array = rows.get("%s|%d|%s|%s" % [cls, level, kind, s], [])
					if r.is_empty():
						continue
					var d := ""
					if s != "none" and not base.is_empty():
						d = _change([["%s|%d|%s|%s" % [cls, level, kind, s], "%s|%d|%s|none" % [cls, level, kind]]])
					print("   %-5s %s%s" % [s, _cell(r), d])
		# all classes together, per setup and level, and the necromancer against the rest
		print("-- all classes, by level --")
		for level in _levels:
			for s in _setups:
				var sum := [0, 0, 0.0, 0, 0, 0]
				var keys: Array = []
				for cls in _classes:
					var r: Array = rows.get("%s|%d|%s|%s" % [cls, level, kind, s], [])
					var b: Array = rows.get("%s|%d|%s|none" % [cls, level, kind], [])
					if r.is_empty() or b.is_empty():
						continue
					keys.append(["%s|%d|%s|%s" % [cls, level, kind, s], "%s|%d|%s|none" % [cls, level, kind]])
					for i in 6:
						sum[i] += r[i]
				if int(sum[0]) == 0:
					continue
				var d := ""
				if s != "none":
					d = _change(keys)
				print("level %-3d %-5s %s%s" % [level, s, _cell(sum), d])
		print("-- every class: no allies -> 2 kept creatures (the necromancers: 2 kept + all the dead they may hold, k2+dc), win share / hp lost --")
		for level in _levels:
			var line := "level %-3d" % level
			for cls in _classes:
				var plain: Array = rows.get("%s|%d|%s|none" % [cls, level, kind], [])
				var best: Array = rows.get("%s|%d|%s|k2" % [cls, level, kind], [])
				var all: Array = rows.get("%s|%d|%s|k2+dc" % [cls, level, kind], [])
				if not all.is_empty():
					best = all
				if plain.is_empty() or best.is_empty():
					continue
				line += "\n   %-12s win %4.1f -> %4.1f%%  hp lost %4.1f -> %4.1f%%" % [cls, 100.0 * float(plain[1]) / float(plain[0]), 100.0 * float(best[1]) / float(best[0]),
					100.0 * float(plain[2]) / float(plain[0]), 100.0 * float(best[2]) / float(best[0])]
			print(line)
