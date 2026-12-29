## How often the inheritance is disputed (GameHeirship), measured over many generations the autopilot plays in houses that have begun
## family drama. Three ways of living: `careful` (the autopilot looks after its children and chooses the one named), `plain` (nobody is
## talked to, and the one with the best claim is chosen) and `careless` (nobody is talked to, and the last child is chosen whoever was
## named). Prints a line for each: successions with a choice, disputes, those of children, feuds, and the most gold one of them cost.
##   godot --headless --path . -s res://tools/heirship_rate.gd -- seeds=1-12 gens=8 mode=careful
extends SceneTree

const Drama := preload("res://core/game/game_family_drama.gd")


func _init() -> void:
	GameData.load_all()
	GameDynasty.save_path = "user://heirship_rate.json"
	var seeds := [1, 12]
	var gens := 8
	var modes := ["careful", "plain", "careless"]
	for a in OS.get_cmdline_user_args():
		var v := str(a).get_slice("=", 1)
		match str(a).get_slice("=", 0):
			"seeds":
				seeds = [int(v.get_slice("-", 0)), int(v.get_slice("-", v.count("-")))]
			"gens":
				gens = int(v)
			"mode":
				modes = [v]
	for m in modes:
		_measure(m, seeds, gens)
	GameBot.heeds_kin = true
	quit()


func _measure(mode: String, seeds: Array, gens: int) -> void:
	GameBot.heeds_kin = mode == "careful"
	var lives := 0
	var choices := 0
	var opened := 0
	var kids := 0
	var feuds := 0
	var branches := 0
	var ended := 0
	for s in range(int(seeds[0]), int(seeds[1]) + 1):
		var d := GameDynasty.new_game(s, "Tess", "warrior", "faetouched", ["human", "elf", "dwarf", "orc"][s % 4])
		for g in gens:
			GameBot.live_life(d, _begin)
			lives += 1
			if d.state != "succession":
				ended += 1
				break
			var pick := GameHeirship.bot_pick(d)
			if mode != "careful":
				for i in d.candidates.size():
					if mode == "careless" or GameHeirship.claim(d, d.candidates[i]) > GameHeirship.claim(d, d.candidates[pick]):
						pick = i
			if Drama.on(d) and GameHeirship.children(d).size() > 1:
				choices += 1
			d.choose_heir(pick)
			var q := GameHeirship.dispute(d)
			if not q.is_empty():
				opened += 1
				kids += int(bool(q["kid"]))
			branches = maxi(branches, GameHeirship.branches(d).size())
			feuds += GameHeirship.branches(d).filter(func(b): return b["mood"] == "feud" and int(b["gen"]) == d.gen - 1).size()
	print("%s: %d lives, %d successions with a choice, %d disputed (%.1f%%), %d for a child, %d feuds carried on, at most %d branches at once, %d lines ended" % [mode, lives, choices, opened, 100.0 * float(opened) / float(maxi(1, choices)), kids, feuds, branches, ended])


## The houses here live by family drama as if the player had chosen each marriage.
func _begin(d: GameDynasty) -> void:
	if d.heir.spouse != null:
		Drama.begin(d)
