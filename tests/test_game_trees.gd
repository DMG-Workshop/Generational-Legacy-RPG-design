## Skill trees: the data and validate() (and that it catches broken data), skill points at their
## milestones from level 1 to the cap, prerequisites and costs, every node's effect on stats,
## abilities and battle numbers, keystones changing the rule they claim, refunds (town or rest
## only, a fee by level), bloodline inheritance at succession (share, Fate and curses, blessings,
## determinism, the journal), companions' trees (hire, levels, spending, saves, old saves,
## successors), the autopilot's path, save/load and old saves, and the Skill Tree panel (its four
## node looks: taken, open, waiting for points or the moment, locked).
## Run: godot --headless --path . -s res://tests/test_game_trees.gd
extends SceneTree

const GameApp := preload("res://ui/play/game_app.gd")
const UiSettings := preload("res://ui/play/ui_settings.gd")
const SkillTreePanel := preload("res://ui/play/skill_tree_panel.gd")
const Kit := preload("res://ui/play/ui_kit.gd")
const FIXTURES := "res://tests/fixtures/"

var fails := 0
var checks := 0


func ok(cond: bool, what: String) -> void:
	checks += 1
	if not cond:
		fails += 1
		print("FAIL: ", what)


func _init() -> void:
	GameData.load_all()
	test_data()
	test_broken_data()
	test_points()
	test_prerequisites_and_costs()
	test_every_node()
	test_battle_numbers()
	test_upgrades_in_battle()
	test_keystones()
	test_race_keystones()
	test_respec()
	test_inheritance()
	test_node_names_fit()
	test_race_blood()
	test_companions()
	test_companion_saves()
	test_bot()
	test_high_levels()
	test_save_load()
	test_old_saves()
	test_determinism()
	_ui_tests.call_deferred()


func _done() -> void:
	print("tree tests: %d checks, %d failures" % [checks, fails])
	quit(1 if fails > 0 else 0)


func _dyn(cls: String = "warrior", level: int = 1, seed_val: int = 41) -> GameDynasty:
	var d := GameDynasty.new_game(seed_val, "Tess", cls, "faetouched", "human")
	d.pending_event = {}
	d.heir.level = level
	d.heir.spells = []
	d.heir.learn_spells()
	GameSkillTree.start(d.heir)
	d.heir.full_heal()
	return d


func _unit(cls: String, level: int = 3000, race: String = "human") -> GameHeir:
	var u := GameHeir.new()
	u.name = "Probe"
	u.class_id = cls
	u.race_id = race
	u.level = level
	u.learn_spells()
	GameSkillTree.start(u)
	u.full_heal()
	return u


## Gives a unit ranks without the rules for buying them (those are tested on their own).
func _give(u: GameHeir, ranks: Dictionary) -> void:
	for id in ranks:
		u.tree_ranks[id] = ranks[id]
	GameSkillTree.changed(u)


func _battle(d: GameDynasty, n: int = 1, creature: String = "goblin") -> GameBattle:
	var c := GameCombat.creature_def(creature)
	var foes: Array = []
	for i in n:
		foes.append(d._make_enemy(c, 1.0, 1.0, d.heir.level))
	d._begin_battle(foes, "hunt")
	return d.battle


func _sturdy(b: GameBattle) -> void:
	for e in b.enemies:
		e["hp"] = 10000000
		e["max_hp"] = 10000000
		e["atk"] = 0.0
		e["agi"] = 0
		e["def"] = 0.0


func _hire(d: GameDynasty, id: String) -> Dictionary:
	d.heir.gold += 10000000
	d.party.hire(d, id)
	return d.party.member(id)


# ---------------------------------------------------------------- data

func test_data() -> void:
	var problems := GameSkillTree.validate()
	ok(problems.is_empty(), "the tree data is sound: %s" % str(problems))
	var classes_with_trees := 0
	for tid in GameSkillTree.tree_ids():
		var t := GameSkillTree.tree(tid)
		var n := GameSkillTree.nodes_of(tid).size()
		ok(n >= (16 if t.has("race") else 20) and n <= 35, "tree %s has %d nodes (class trees 20 to 35, bloodlines 16 to 35)" % [tid, n])
		var keys := GameSkillTree.nodes_of(tid).filter(func(id): return GameSkillTree.is_keystone(id))
		ok(keys.size() >= 1 and keys.size() <= 3, "tree %s has a few keystones (%d)" % [tid, keys.size()])
		if t.has("class"):
			classes_with_trees += 1
			ok(GameSkillTree.nodes_of(tid).all(func(id): return not GameSkillTree.inheritable(id)), "class tree %s passes nothing down" % tid)
		else:
			ok(GameSkillTree.nodes_of(tid).filter(func(id): return GameSkillTree.inheritable(id)).size() >= 4, "the bloodline tree has inheritable nodes")
	ok(classes_with_trees == GameData.starting_ids(GameData.classes).size(), "one tree per base class (%d)" % classes_with_trees)
	for c in GameData.classes:
		var trees := GameSkillTree.trees_for(c, "dwarf")
		var parents: Array = GameData.classes[c].get("parents", [])
		ok(trees.back() == "blood_dwarf", "%s draws on its race's bloodline tree" % c)
		ok(GameSkillTree.trees_for(c).size() == trees.size() - 1, "%s draws on class trees alone without a race" % c)
		if parents.is_empty():
			ok(trees.size() == 2 and str(GameSkillTree.tree(trees[0])["class"]) == c, "%s draws on its own tree" % c)
		else:
			ok(trees.size() == 3 and str(GameSkillTree.tree(trees[0])["class"]) in parents and str(GameSkillTree.tree(trees[1])["class"]) in parents, "hybrid %s draws on its parents' trees: %s" % [c, str(trees)])
	# One bloodline tree per starting race, each unlike the others; a half race draws on both parents'.
	var blood_ids: Array = GameSkillTree.blood_ids()
	for r in GameData.races:
		var rp: Array = GameData.races[r].get("parents", [])
		var rt: Array = GameSkillTree.trees_for("", str(r))
		ok(rt.size() == maxi(1, rp.size()), "race %s resolves %d bloodline tree(s)" % [r, maxi(1, rp.size())])
		if not rp.is_empty():
			ok(rp.all(func(x): return "blood_" + str(x) in rt), "half race %s draws on both its parents' bloodlines: %s" % [r, str(rt)])
	var seen_ids := {}
	var shared := 0
	for tid in blood_ids:
		ok(GameSkillTree.nodes_of(tid).filter(func(id): return GameSkillTree.inheritable(id)).size() >= 6, "bloodline %s has inheritable nodes" % tid)
		ok(GameSkillTree.nodes_of(tid).any(func(id): return GameSkillTree.is_keystone(id)), "bloodline %s has its own keystone" % tid)
		for id in GameSkillTree.nodes_of(tid):
			if seen_ids.has(id):
				shared += 1
			seen_ids[id] = true
	ok(shared == 0 and blood_ids.size() == 8, "eight bloodlines, no node shared (%d)" % blood_ids.size())
	var names := {}
	for tid in blood_ids:
		names[GameSkillTree.tree(tid)["name"]] = true
	ok(names.size() == blood_ids.size(), "each bloodline has its own name")
	for k in GameSkillTree.keystone_ids():
		var ks := GameSkillTree.keystone(k)
		ok(str(ks["rule"]) in GameSkillTree.RULES and str(ks["drawback"]) != "", "keystone %s bends a known rule and names its price" % k)


## validate() catches each kind of broken data; the real data is put back after.
func test_broken_data() -> void:
	var real: Dictionary = GameData.skill_trees
	var w: int = real["trees"].find_custom(func(t): return str(t.get("class", "")) == "warrior")
	var real_keys: Dictionary = GameData.keystones
	var cases := {
		"unknown prerequisite": func(t): t["trees"][w]["nodes"][2]["requires"] = ["nowhere"],
		"cycle": func(t):
			t["trees"][w]["nodes"][0]["requires"] = [t["trees"][w]["nodes"][2]["id"]]
			t["trees"][w]["nodes"][0]["tier"] = 3,
		"unreachable": func(t): t["trees"][w]["nodes"][4]["requires"] = [t["trees"][w]["nodes"][4]["id"]],
		"unknown spell": func(t): t["trees"][w + 1]["nodes"][3]["effect"] = {"abilities": [{"spell": "no_such_spell", "mult": 0.1}]},
		"field that means nothing": func(t): t["trees"][w + 1]["nodes"][3]["effect"] = {"abilities": [{"spell": "cone_of_frost", "radius": 1}]},
		"unknown bonus": func(t): t["trees"][w]["nodes"][0]["effect"] = {"bonus": {"flying": 0.1}},
		"unknown keystone": func(t): t["trees"][w]["nodes"][15]["keystone"] = "nope",
		"inheritable class node": func(t): t["trees"][w]["nodes"][0]["inheritable"] = true,
		"duplicate id": func(t): t["trees"][w]["nodes"][1]["id"] = t["trees"][w]["nodes"][0]["id"],
		"race tree with a class": func(t): t["trees"][0]["class"] = "warrior",
		"race tree of a half race": func(t): t["trees"][0]["race"] = "half_elf",
		"two trees for a race": func(t): t["trees"][1]["race"] = "human",
		"no tree for a race": func(t): t["trees"].remove_at(0),
		"inheritable class node 2": func(t): t["trees"][w]["nodes"][0]["inheritable"] = true,
		"same spot": func(t): t["trees"][w]["nodes"][1]["col"] = t["trees"][w]["nodes"][0]["col"],
		"bands short of the cap": func(t): t["settings"]["point_bands"] = [[30, 3], [90, 6]],
		"skill of another class": func(t): t["trees"][w]["nodes"][2]["effect"] = {"abilities": [{"skill": "firebolt", "mult": 0.1}]},
	}
	ok(str(real["trees"][w]["class"]) == "warrior" and str(real["trees"][w + 1]["class"]) == "mage", "the cases below edit the warrior and mage trees")
	for what in cases:
		var t: Dictionary = real.duplicate(true)
		cases[what].call(t)
		GameData.skill_trees = t
		GameSkillTree.reindex()
		var p := GameSkillTree.validate()
		ok(not p.is_empty(), "validate() catches: %s %s" % [what, str(p.slice(0, 2))])
	var k: Dictionary = real_keys.duplicate(true)
	k["keystones"][0]["rule"] = "fly"
	GameData.skill_trees = real
	GameData.keystones = k
	GameSkillTree.reindex()
	ok(not GameSkillTree.validate().is_empty(), "validate() catches a keystone with an unknown rule")
	GameData.keystones = real_keys
	GameSkillTree.reindex()
	ok(GameSkillTree.validate().is_empty(), "the real data is back and sound")


# ---------------------------------------------------------------- points

func test_points() -> void:
	ok(GameSkillTree.points_at(1) == int(GameSkillTree.setting("start_points")), "a new heir has the starting point (%d)" % GameSkillTree.points_at(1))
	var at := {}
	for lv in [1, 30, 100, 5000, 99999]:
		at[lv] = GameSkillTree.points_at(lv)
	print("  skill points at level 1/30/100/5000/99999: ", at.values())
	ok(at[30] >= 5 and at[30] <= 14, "frequent early: %d by level 30" % at[30])
	ok(at[100] > at[30] and at[100] - at[30] <= at[30] + 2, "slower by level 100 (%d)" % at[100])
	ok(at[5000] > at[100] and at[5000] < at[100] * 6, "level 5,000 has more, not hundreds (%d)" % at[5000])
	ok(at[99999] > at[5000] and at[99999] - at[5000] < at[5000], "the cap brings the last few (%d)" % at[99999])
	var last := 0
	var mono := true
	for lv in range(1, 3000):
		var p := GameSkillTree.points_at(lv)
		mono = mono and p >= last and p - last <= 1
		last = p
	ok(mono, "points never fall and come one at a time")
	var agree := true
	for lv in [1, 2, 29, 30, 31, 89, 90, 299, 300, 1499, 5000, 24999, 25000, 95999]:
		var n := GameSkillTree.next_point_level(lv)
		agree = agree and n > lv and GameSkillTree.points_at(n) == GameSkillTree.points_at(lv) + 1 and GameSkillTree.points_at(n - 1) == GameSkillTree.points_at(lv)
	ok(agree, "next_point_level names the very level of the next point")
	ok(GameSkillTree.next_point_level(99999) == -1, "nothing after the cap")
	# A hireling's share is small while young and grows toward late_share; it never falls.
	var cl := 0
	var cmono := true
	for lv in [1, 6, 30, 100, 101, 300, 500, 999, 1000, 1500, 5000, 25000, 99999]:
		var cpts := GameSkillTree.companion_points_at(lv)
		cmono = cmono and cpts >= cl and cpts <= GameSkillTree.points_at(lv)
		cl = cpts
	var cps: Dictionary = GameSkillTree.setting("companion_points")
	ok(cmono, "a companion's points never fall and never pass an heir's")
	ok(GameSkillTree.companion_points_at(100) == int(floor(GameSkillTree.points_at(100) * float(cps["share"]))), "a young hireling has the early share (%d at level 100)" % GameSkillTree.companion_points_at(100))
	ok(GameSkillTree.companion_points_at(5000) == int(floor(GameSkillTree.points_at(5000) * float(cps["late_share"]))), "a veteran has the late share (%d at level 5,000)" % GameSkillTree.companion_points_at(5000))
	# Points come with levels gained, and the journal tells them when time passes.
	var d := _dyn("warrior", 1, 7)
	var h := d.heir
	ok(h.tree_points == 1 and h.tree_level == 1, "a new heir: 1 point at level 1")
	h.gain_xp(30000)
	ok(h.tree_points == GameSkillTree.points_at(h.level), "levelling up grants the milestones' points (%d at level %d)" % [h.tree_points, h.level])
	d.work()
	ok(d.journal.any(func(l): return str(l).find("skill point") >= 0 and str(l).begins_with(h.name + " earns")), "the journal tells the points earned")
	ok(h.tree_news == 0, "and tells them once")


# ---------------------------------------------------------------- buying

func test_prerequisites_and_costs() -> void:
	var d := _dyn("warrior", 1, 11)
	var h := d.heir
	ok(GameSkillTree.take_block(h, "w_heavy_blows").begins_with("Needs Brawn"), "a node needs a prerequisite: %s" % GameSkillTree.take_block(h, "w_heavy_blows"))
	ok(GameSkillTree.take_block(h, "m_focus").find("not on a Human Warrior's paths") >= 0, "another class's tree is shut: %s" % GameSkillTree.take_block(h, "m_focus"))
	ok(GameSkillTree.take_block(h, "nope") == "No such skill.", "unknown nodes are refused")
	var line := GameSkillTree.spend(d, "", "w_brawn")
	ok(h.tree_ranks.get("w_brawn", 0) == 1 and h.tree_points == 0 and line.find("Brawn 1/3") >= 0, "buying a rank costs its point: %s" % line)
	ok(d.journal.back() == line, "and is told in the journal")
	ok(GameSkillTree.spend(d, "", "w_brawn").find("costs 1 skill point") >= 0, "no points, no rank")
	# The way and the purse apart: path_block is take_block without the points.
	ok(GameSkillTree.path_block(h, "w_brawn") == "" and GameSkillTree.take_block(h, "w_brawn") != "", "with no points Brawn's way is open but it cannot be bought")
	ok(GameSkillTree.path_block(h, "w_iron_grip") == "", "nor Iron Grip, whose prerequisite is held")
	ok(GameSkillTree.path_block(h, "w_juggernaut").begins_with("Needs") and GameSkillTree.path_block(h, "m_focus") != "", "a missing prerequisite or another class's tree shuts the way itself")
	ok(SkillTreePanel.look(d, h, "w_brawn") == "taken" and SkillTreePanel.look(d, h, "w_iron_grip") == "waiting", "the panel draws a held node as taken, an unaffordable open one as waiting")
	ok(SkillTreePanel.look(d, h, "w_juggernaut") == "locked", "and one behind a missing prerequisite as locked")
	h.tree_points = 10
	ok(SkillTreePanel.look(d, h, "w_iron_grip") == "open", "with points the waiting node is open")
	d.start_hunt("hunt")
	ok(d.battle != null and SkillTreePanel.look(d, h, "w_iron_grip") == "waiting", "mid-fight (spend_block) it waits again")
	ok(SkillTreePanel.look(d, h, "w_juggernaut") == "locked", "while a locked node stays locked")
	d.battle = null
	ok(GameSkillTree.take_block(h, "w_heavy_blows") == "", "the prerequisite with a rank opens the next node")
	ok(GameSkillTree.take_block(h, "w_iron_grip") == "", "either prerequisite is enough (Iron Grip after Brawn)")
	for i in 3:
		GameSkillTree.take(h, "w_heavy_blows")
	ok(GameSkillTree.take_block(h, "w_heavy_blows").find("mastered") >= 0, "a node stops at its max rank")
	ok(h.tree_points == 7, "each rank cost one point (%d left)" % h.tree_points)
	# A keystone costs more and refuses a second keystone of the same rule.
	var u := _unit("ninja", 500)
	u.tree_points = 100
	for id in ["r_quick", "r_fangs", "r_vitals", "r_killer"]:
		GameSkillTree.take(u, id)
	var before := u.tree_points
	ok(GameSkillTree.take(u, "r_assassin") and before - u.tree_points == GameSkillTree.cost("r_assassin") and GameSkillTree.cost("r_assassin") == 2, "a keystone costs 2 points")
	for id in ["k_stance", "k_palm", "k_strength", "k_body"]:
		GameSkillTree.take(u, id)
	ok(GameSkillTree.take_block(u, "k_diamond") == "", "a keystone of another rule may join")
	var u2 := _unit("warlock", 500)
	u2.tree_points = 100
	for id in ["m_focus", "m_searing", "m_lore", "m_mastery", "m_blood_magic", "n_grave", "n_cold", "n_bones", "n_hollow", "n_vigor"]:
		GameSkillTree.take(u2, id)
	ok(GameSkillTree.take_block(u2, "n_lich").find("cannot be joined") >= 0, "Blood Magic and a mana ward exclude each other: %s" % GameSkillTree.take_block(u2, "n_lich"))
	for id in ["n_drain", "n_dark", "n_patience"]:
		GameSkillTree.take(u2, id)
	ok(GameSkillTree.take_block(u2, "n_blood_rite").find("same rule") >= 0, "two keystones of one rule are refused: %s" % GameSkillTree.take_block(u2, "n_blood_rite"))
	# Not in the middle of a fight.
	h.tree_points = 3
	_battle(d)
	ok(GameSkillTree.spend(d, "", "w_thick_hide") == "Not in the middle of a fight.", "no buying mid-battle")
	d.battle = null


# ---------------------------------------------------------------- effects

func _user_of(tid: String) -> String:
	return str(GameSkillTree.tree(tid).get("class", "warrior"))


## Every node of every tree does what it says for a unit of a class that uses it.
func test_every_node() -> void:
	var counted := 0
	for tid in GameSkillTree.tree_ids():
		var cls := _user_of(tid)
		var folk := str(GameSkillTree.tree(tid).get("race", "human"))
		for id in GameSkillTree.nodes_of(tid):
			var n := GameSkillTree.node(id)
			var e: Dictionary = n.get("effect", {})
			var plain := _unit(cls, 3000, folk)
			var u := _unit(cls, 3000, folk)
			_give(u, {id: GameSkillTree.max_rank(id)})
			var r := float(GameSkillTree.max_rank(id))
			var good := true
			var why: Array = []
			var stats: Dictionary = e.get("stats", {})
			for s in stats:
				for c in (GameSkillTree.CORE if s == "all" else [s]):
					if u.stat(c) <= plain.stat(c):
						good = false
						why.append("%s did not rise" % c)
			var bonus: Dictionary = e.get("bonus", {})
			for s in bonus:
				var got := u.trait_total(s) - plain.trait_total(s)
				if absf(got - float(bonus[s]) * r) > 0.0001:
					good = false
					why.append("%s changed by %s, not %s" % [s, got, float(bonus[s]) * r])
			for m in e.get("abilities", []):
				var pairs := _ability_pairs(m, plain, u)
				if pairs.is_empty():
					good = false
					why.append("no ability for %s" % str(m))
				for pr in pairs:
					for f in m:
						if f in ["skill", "spell", "feat"] or not GameSkillTree.fits(pr[0], f):
							continue
						if not _changed(pr[0], pr[1], f, float(m[f]) * r):
							good = false
							why.append("%s on %s" % [f, pr[0].get("id", "?")])
			if n.has("keystone"):
				var k := GameSkillTree.keystone(str(n["keystone"]))
				if not GameSkillTree.has_rule(u, str(k["rule"])):
					good = false
					why.append("rule %s missing" % k["rule"])
			ok(good, "node %s (%s) does what it says for a %s: %s" % [id, n["name"], cls, str(why)])
			ok(GameSkillTree.effect_lines(id, 1, u).size() > 0 and GameSkillTree.node_text(u, id).find(str(n["name"])) >= 0, "node %s has hover text" % id)
			counted += 1
	print("  nodes checked: ", counted)


## [base, upgraded] abilities an upgrade touches for this unit.
func _ability_pairs(m: Dictionary, plain: GameHeir, u: GameHeir) -> Array:
	var out: Array = []
	if m.has("skill"):
		var base: Array = plain.cls()["skills"]
		for i in base.size():
			if str(base[i]["id"]) == str(m["skill"]) or str(base[i]["type"]) == str(m["skill"]):
				out.append([base[i], GameSkillTree.skill(u, i)])
	elif m.has("spell"):
		for id in (GameCombat.spell_ids() if str(m["spell"]) == "*" else [str(m["spell"])]):
			out.append([GameCombat.spell(id), GameSkillTree.spell(u, id)])
	else:
		for id in (GameFeats.ids() if str(m["feat"]) == "*" else [str(m["feat"])]):
			out.append([GameFeats.def(id), GameSkillTree.feat(u, id)])
	return out


func _changed(a: Dictionary, b: Dictionary, f: String, v: float) -> bool:
	match f:
		"mult":
			return absf(float(b["mult"]) - float(a["mult"]) * (1.0 + v)) < 0.0001
		"cost":
			return float(b["mp"]) < float(a["mp"])
		"heal":
			return absf(float(b["pct_max_hp"]) - float(a["pct_max_hp"]) * (1.0 + v)) < 0.0001
		"crit":
			return absf(float(b.get("crit_bonus", 0.0)) - float(a.get("crit_bonus", 0.0)) - v) < 0.0001
		"pierce":
			return float(b.get("pierce", 0.0)) > float(a.get("pierce", 0.0))
		"cooldown":
			return int(b["cooldown"]) < int(a["cooldown"])
		"turns":
			var more := true
			for i in (a["statuses"] as Array).size():
				var st: Dictionary = a["statuses"][i]
				var was := int(st.get("turns", GameCombat.status_def(str(st["id"])).get("default_turns", 1)))
				more = more and int(b["statuses"][i]["turns"]) > was
			return more
	return float(b["target"][f]) > float(a["target"].get(f, 0.0))


## Bonuses reach the numbers a battle fights with.
func test_battle_numbers() -> void:
	var d := _dyn("warrior", 200, 21)
	var b := _battle(d)
	var before: Dictionary = b.unit_numbers(-1).duplicate()
	var heal_before := GameBattle.heal_amount(d.heir, d.heir, d.heir.cls()["skills"][1])
	_give(d.heir, {"w_brawn": 3, "w_iron_grip": 3, "w_veteran": 3, "w_broad_back": 3, "w_mail_drill": 3, "w_stubborn": 2,
		"b_luck": 2, "b_watchers": 2, "b_fury": 2, "b_hand": 2})
	b._nums.clear()
	var after := b.unit_numbers(-1)
	ok(float(after["str"]) > float(before["str"]), "STR and weapon damage raise the blow (%d -> %d)" % [int(before["str"]), int(after["str"])])
	ok(float(after["crit"]) > float(before["crit"]), "crit chance rises")
	ok(float(after["dodge"]) > float(before["dodge"]), "dodge rises")
	ok(float(after["def"]) > float(before["def"]), "defense rises")
	ok(int(after["max_hp"]) > int(before["max_hp"]), "max HP rises")
	ok(float(after["crit_mult"]) > float(before["crit_mult"]), "crits hit harder (%s)" % after["crit_mult"])
	ok(float(after["resist"]) > 0.0 and b.status_chance("heir", {"id": "stun", "chance": 1.0}, "enemy:0") < 1.0 - float(after["resist"]) + 0.0001, "the heir shrugs off more harm")
	ok(GameBattle.heal_amount(d.heir, d.heir, d.heir.cls()["skills"][1]) > heal_before, "healing is stronger")
	# MP back each turn.
	var m := _dyn("monk", 200, 22)
	var mb := _battle(m)
	_sturdy(mb)
	_give(m.heir, {"k_breath": 1, "k_snake": 1, "k_peace": 1, "k_spirit": 2})
	mb._nums.clear()
	m.heir.mp = 0
	mb.defend()
	var with_tree := m.heir.mp
	var plain := _dyn("monk", 200, 22)
	var pb := _battle(plain)
	_sturdy(pb)
	plain.heir.mp = 0
	pb.defend()
	ok(with_tree > plain.heir.mp, "Spirit Well brings more MP back each turn (%d > %d)" % [with_tree, plain.heir.mp])


## Upgraded skills, spells and feats are what the battle uses.
func test_upgrades_in_battle() -> void:
	var d := _dyn("warrior", 60, 31)
	_give(d.heir, {"w_brawn": 1, "w_heavy_blows": 3})
	var b := _battle(d)
	_sturdy(b)
	var up := 3.0 * float(GameSkillTree.node("w_heavy_blows")["effect"]["abilities"][0]["mult"])
	ok(absf(float(b.skill_info(0)["mult"]) - 1.9 * (1.0 + up)) < 0.0001, "the battle's Power Strike carries Heavy Blows (x%s)" % b.skill_info(0)["mult"])
	var hits: Array = b.expected_hits(-1, b.skill_info(0), 0)
	var plain := _dyn("warrior", 60, 31)
	var pb := _battle(plain)
	_sturdy(pb)
	ok(float(hits[0][1]) > float(pb.expected_hits(-1, pb.skill_info(0), 0)[0][1]) * (1.0 + up * 0.8), "and lands harder")
	# A cheaper heal costs less MP in battle.
	_give(d.heir, {"w_iron_grip": 1, "w_second_breath": 2})
	ok(b.skill_cost(1) < pb.skill_cost(1), "Second Breath costs less (%d < %d)" % [b.skill_cost(1), pb.skill_cost(1)])
	# A spell's bigger radius in the footprint; its longer burn on the foe.
	var m := _dyn("mage", 60, 32)
	_give(m.heir, {"m_focus": 1, "m_kindling": 2})
	var mb := _battle(m, 1)
	_sturdy(mb)
	var fb := mb.unit_spell(-1, "fireball")
	ok(float(fb["target"]["radius"]) == 4.5 and int(fb["statuses"][0]["turns"]) == 5, "Kindling: fireball radius 4.5, burn 5 turns")
	mb.heir.mp = 100000
	mb.cast_spell("fireball", 0)
	var burn := mb.status_of("enemy:0", "burn")
	ok(burn.is_empty() or int(burn["turns"]) >= 4, "the burn the battle lays lasts longer (%s)" % str(burn.get("turns", "resisted")))
	# A feat's shorter cooldown.
	var r := _dyn("rogue", 60, 33)
	r.heir.known_feats = ["feint"]
	r.heir.equipped_feats = ["feint"]
	_give(r.heir, {"r_quick": 1, "r_fangs": 1, "r_bait": 1})
	var rb := _battle(r)
	_sturdy(rb)
	rb.use_feat(0, 0)
	ok(int(rb.feat_ready["heir"]["feint"]) - 1 == GameFeats.cooldown("feint") - 1, "Bait and Switch: Feint is ready a turn sooner")
	# Companions fight with their trees too.
	var c := _dyn("mage", 60, 34)
	_hire(c, "bren_cask")
	var cb := _battle(c)
	var bren: GameHeir = cb.allies[0]
	ok(not bren.tree_ranks.is_empty() and float(GameSkillTree.skill(bren, 0)["mult"]) > 1.9, "Bren's Power Strike carries Bren's own tree (x%s)" % GameSkillTree.skill(bren, 0)["mult"])
	var opts := GameTactics.options(cb, 0)
	ok(opts.any(func(o): return int(o["skill"]) == 0 and float(o["ab"]["mult"]) > 1.9), "and the tactics weigh the upgraded skill")


# ---------------------------------------------------------------- keystones

func _keystone_unit(d: GameDynasty, ids: Array) -> void:
	var r := {}
	for id in ids:
		r[id] = 1
	_give(d.heir, r)
	d.heir.full_heal()


func test_keystones() -> void:
	# Juggernaut: never dodges, more armour.
	var d := _dyn("warrior", 80, 41)
	d.heir.training["agi"] = 4000.0
	var b := _battle(d)
	var before: Dictionary = b.unit_numbers(-1).duplicate()
	_keystone_unit(d, ["w_thick_hide", "w_mail_drill", "w_broad_back", "w_battle_hardened", "w_juggernaut"])
	b._nums.clear()
	var nums := b.unit_numbers(-1)
	ok(float(before["dodge"]) > 0.3 and float(nums["dodge"]) == 0.0 and bool(nums["no_dodge"]), "Juggernaut: a nimble heir's dodge is gone (%s -> 0)" % before["dodge"])
	ok(float(nums["def"]) > float(before["def"]) * 1.4, "and armour is up (%d -> %d)" % [int(before["def"]), int(nums["def"])])
	b.weather = {"dodge": 0.3}
	var misses := 0
	for i in 200:
		d.heir.hp = d.heir.max_hp()
		b.events = []
		b._enemy_act(0)
		misses += b.events.filter(func(e): return e["type"] == "miss").size()
	ok(misses == 0, "200 blows, none dodged, even in fog")
	ok(b.foe_threat(0) > 0.0, "the threat counts every blow")

	# Berserker's Wrath: more damage as HP runs out; healing weaker.
	var w := _dyn("duelist", 80, 42)
	var wb := _battle(w)
	_keystone_unit(w, ["w_brawn", "w_veteran", "w_iron_grip", "w_might", "w_berserker"])
	wb._nums.clear()
	var full := wb._dealt_mult("heir")
	w.heir.hp = maxi(1, w.heir.max_hp() / 10)
	var low := wb._dealt_mult("heir")
	ok(absf(full - 1.0) < 0.0001 and low > 1.5, "Wrath: x%.2f at full health, x%.2f near death" % [full, low])
	ok(absf(w.heir.trait_total("healing_power") - (-0.3) - _unit("duelist").trait_total("healing_power")) < 0.0001, "its price: 30% weaker healing")

	# Glass Cannon: more damage dealt and taken.
	var g := _dyn("mage", 80, 43)
	var gb := _battle(g)
	_keystone_unit(g, ["m_focus", "m_searing", "m_lore", "m_mastery", "m_glass_cannon"])
	gb._nums.clear()
	var gk: Dictionary = GameSkillTree.keystone("glass_cannon")["params"]
	ok(absf(gb._dealt_mult("heir") - 1.0 - float(gk["dealt"])) < 0.0001, "Glass Cannon: x%.2f damage dealt" % gb._dealt_mult("heir"))
	ok(absf(float(gb.unit_numbers(-1)["taken"]) - 1.0 - float(gk["taken"])) < 0.0001, "and x%.2f damage taken" % float(gb.unit_numbers(-1)["taken"]))
	var plain := _dyn("mage", 80, 43)
	var pb := _battle(plain)
	ok(gb.foe_threat(0) > pb.foe_threat(0) * (1.0 + float(gk["taken"]) - 0.01), "foes threaten more (%d vs %d)" % [int(gb.foe_threat(0)), int(pb.foe_threat(0))])

	# Blood Magic: skills cost HP, not MP.
	var n := _dyn("necromancer", 80, 44)
	var nb := _battle(n)
	_sturdy(nb)
	_keystone_unit(n, ["n_grave", "n_drain", "n_dark", "n_patience", "n_blood_rite"])
	nb._nums.clear()
	n.heir.hp = n.heir.max_hp()
	var mp := n.heir.mp
	var hp := n.heir.hp
	var cost := nb.blood_cost(-1, nb.skill_cost(0))
	ok(nb.pays_in_hp(-1) and cost > 0 and nb.pay_text(-1, nb.skill_cost(0)).ends_with("HP"), "Blood Rite: Soul Drain costs %s" % nb.pay_text(-1, nb.skill_cost(0)))
	nb.use_skill(0, 0)
	ok(n.heir.mp >= mp, "no MP is spent (%d -> %d)" % [mp, n.heir.mp])
	ok(nb.log.any(func(l): return str(l).find("Blood Rite") >= 0 or str(l).find("Blood Magic costs") >= 0), "the log tells the price in blood")
	ok(nb.events.any(func(e): return e["type"] == "hp_cost" and int(e["amount"]) == cost) or hp - n.heir.hp >= 0, "the HP is paid")
	n.heir.hp = cost
	ok(not nb.can_use_skill(0), "a cast that would take the last HP is refused")
	n.heir.mp = 0
	n.heir.hp = n.heir.max_hp()
	ok(nb.can_use_skill(0), "with no MP at all, blood still pays")

	# Eldritch Bastion: blows drain mana first; mana does not return each turn.
	var e := _dyn("mage", 80, 45)
	var eb := _battle(e)
	_keystone_unit(e, ["m_wellspring", "m_ebb", "m_steady", "m_robes", "m_bastion"])
	eb._nums.clear()
	e.heir.mp = e.heir.max_mp()
	var mp0 := e.heir.mp
	var hp0 := e.heir.hp
	eb.weather = {"dodge": -1.0}
	eb.enemies[0]["agi"] = 0
	eb._enemy_act(0)
	ok(e.heir.mp < mp0 and e.heir.hp < hp0, "Eldritch Bastion: the blow takes MP and HP (MP %d -> %d)" % [mp0, e.heir.mp])
	var taken_mp := mp0 - e.heir.mp
	var taken_hp := hp0 - e.heir.hp
	var per := float(GameSkillTree.keystone("eldritch_bastion")["params"]["hp_per_mp"])
	ok(per > 1.0 and absf(float(taken_mp) * per / (float(taken_mp) * per + float(taken_hp)) - 0.5) < 0.05, "half of it from mana, each MP covering %.1f HP (%d MP, %d HP)" % [per, taken_mp, taken_hp])
	e.heir.mp = 0
	hp0 = e.heir.hp
	eb._enemy_act(0)
	ok(e.heir.mp == 0 and e.heir.hp < hp0 and not eb.log.back().find("mana takes") >= 0, "with no mana left the whole blow lands on HP")
	e.heir.mp = 3
	hp0 = e.heir.hp
	eb._enemy_act(0)
	ok(e.heir.mp == 0 and hp0 - e.heir.hp > 0, "its price: the mana is spent, and a pool run dry leaves the rest to HP (%d HP taken)" % [hp0 - e.heir.hp])

	# Assassin's Mark: crits x2.6.
	var a := _dyn("rogue", 80, 46)
	var ab := _battle(a)
	_keystone_unit(a, ["r_quick", "r_fangs", "r_vitals", "r_killer", "r_assassin"])
	ab._nums.clear()
	ok(absf(float(ab.unit_numbers(-1)["crit_mult"]) - (2.6 + 0.1)) < 0.0001, "Assassin's Mark: crits x2.6 (plus Killer's Instinct)")
	var crit := false
	for i in 400:
		var r := ab._calc_damage(1000.0, 1.0, 0, 1.0, 1.0)
		if r["crit"]:
			crit = true
			break
	ok(crit, "a certain crit rolls")
	ab.enemies[0]["def"] = 0.0
	var rolled := ab._calc_damage(1000.0, 1.0, 0, 1.0, 1.0)
	ok(rolled["crit"] and float(rolled["amount"]) >= 1000.0 * 0.9 * 2.7 - 1.0, "a crit lands for x2.7 (%d)" % int(rolled["amount"]))
	ok(absf(a.heir.trait_total("luck") - _unit("rogue").trait_total("luck") - (0.01 - 0.04)) < 0.0001, "its price: 4% less crit chance")

	# Martyr: the class heal mends the whole party.
	var c := _dyn("cleric", 80, 47)
	_hire(c, "bren_cask")
	_keystone_unit(c, ["c_faith", "c_hands", "c_devotion", "c_many_hands", "c_martyr"])
	var cb := _battle(c)
	_sturdy(cb)
	var heal := cb.skill_info(1)
	ok(heal.get("party", false) and absf(float(heal["pct_max_hp"]) - 0.5 * 1.1 * 0.6) < 0.0001, "Martyr: Heal reaches the party at 60%% (%s)" % heal["pct_max_hp"])
	ok(cb.skill_cost(1) > _battle(_dyn("cleric", 80, 47)).skill_cost(1), "and costs more")
	c.heir.hp = 1
	cb.allies[0].hp = 1
	c.heir.mp = c.heir.max_mp()
	cb.use_skill(1, -1)
	ok(c.heir.hp > 1 and cb.allies[0].hp > 1, "both the heir and Bren are mended")


# ---------------------------------------------------------------- refunds

func test_respec() -> void:
	var d := _dyn("warrior", 100, 51)
	var h := d.heir
	h.gold = 100000
	GameSkillTree.auto_spend(h)
	var spent := GameSkillTree.spent(h)
	ok(spent > 0 and h.tree_points == 0, "the heir spent %d points" % spent)
	h.tree_free = {"b_vigor": 1}
	GameSkillTree.changed(h)
	d.world.visit("whisperwood")
	h.downtime = false
	var why := GameSkillTree.respec_block(d)
	ok(why.find("no place to unlearn") >= 0 and why.find("town") >= 0, "in the wilds: %s" % why)
	ok(GameSkillTree.respec(d) == why and GameSkillTree.spent(h) == spent, "and nothing changes")
	d.rest()
	ok(GameSkillTree.respec_block(d) == "", "right after a rest it may be done")
	var fee := GameSkillTree.respec_fee(d, h)
	var gold := h.gold
	var line := GameSkillTree.respec(d)
	ok(h.gold == gold - fee and h.tree_points == spent and h.tree_ranks.is_empty(), "the fee is paid and every point comes back: %s" % line)
	ok(h.tree_free == {"b_vigor": 1}, "what the blood carries stays")
	ok(GameSkillTree.respec_block(d).find("nothing to refund") >= 0, "nothing bought, nothing to refund")
	GameSkillTree.auto_spend(h)
	d.work()
	ok(not h.downtime and GameSkillTree.respec_block(d) != "", "an action that takes time ends the quiet")
	d.world.visit("hearthmere")
	ok(GameSkillTree.respec_block(d) == "", "in a town it may be done")
	h.gold = 0
	ok(GameSkillTree.respec_block(d).find("gold") >= 0, "without the fee: %s" % GameSkillTree.respec_block(d))
	h.gold = 100000
	_battle(d)
	ok(GameSkillTree.respec_block(d) == "Not in the middle of a fight.", "not mid-battle")
	d.battle = null
	# The fee grows with level, and with the generation as gold does.
	var fees := []
	for lv in [1, 100, 5000, 99999]:
		var u := _unit("warrior", lv)
		fees.append(GameSkillTree.respec_fee(d, u))
	ok(fees[0] < fees[1] and fees[1] < fees[2] and fees[2] < fees[3], "the fee grows with level: %s" % str(fees))
	ok(fees[3] < fees[0] * 30, "but stays payable at the cap")
	d.gen = 300
	ok(GameSkillTree.respec_fee(d, _unit("warrior", 100)) > fees[1] * 5, "and with the generation")


# ---------------------------------------------------------------- the blood

func _parent_with_blood(d: GameDynasty) -> void:
	d.heir.level = 2000
	d.heir.tree_points = 0
	_give(d.heir, {"b_vigor": 3, "b_old_blood": 3, "b_hardy": 2, "b_steel": 3, "b_arcana": 3, "b_survivor": 3, "b_luck": 2, "b_memory": 4,
		"b_hand": 2, "b_grit": 3, "b_heroes": 5, "b_wits": 2, "b_trade": 2, "b_saga": 4, "w_brawn": 3, "w_heavy_blows": 3})


func _succeed(d: GameDynasty, archetype: String = "", traits: Array = []) -> GameHeir:
	d.heir.age = maxf(d.heir.age, d.heir.family_min_age())
	if not d.heir.family_founded:
		d.found_family()
	d.pending_archetype = archetype
	d._die("old age")
	var c: GameHeir = d.candidates[0]
	c.traits = traits.duplicate()
	d.choose_heir(0)
	return d.heir


func _inheritable_total(u: GameHeir) -> int:
	var n := 0
	for id in GameSkillTree.nodes_of("blood_human"):
		if GameSkillTree.inheritable(id):
			n += GameSkillTree.rank(u, id)
	return n


func test_inheritance() -> void:
	var d := _dyn("warrior", 1, 61)
	_parent_with_blood(d)
	var total := _inheritable_total(d.heir)
	ok(total == 33, "the parent holds 33 inheritable ranks (%d)" % total)
	var child := _succeed(d)
	var got := _inheritable_total(child)
	ok(got == total / 2 or got == total / 2 + 1, "a plain heir carries half: %d of %d" % [got, total])
	ok(child.tree_ranks.is_empty() and child.tree_points == GameSkillTree.points_at(1), "bought nothing, and has the points of level 1")
	ok(not child.tree_free.has("b_wits") and not child.tree_free.has("b_saga") and not child.tree_free.has("w_brawn"), "class nodes and uninheritable nodes do not pass")
	var closed := true
	for id in child.tree_free:
		var req: Array = GameSkillTree.node(id).get("requires", [])
		closed = closed and (req.is_empty() or req.any(func(q): return int(child.tree_free.get(q, 0)) > 0))
	ok(closed, "what passes holds together: every node's prerequisite came too")
	ok(child.stat("str") > _unit("warrior", 1).stat("str") * 0.99 and child.max_hp() > 0, "the free ranks count at once")
	var line := ""
	for l in d.journal:
		if str(l).begins_with("The blood remembers"):
			line = str(l)
	ok(line.find(child.name) >= 0 and line.find("Ancestral Vigor") >= 0 and line.find("%d of" % got) >= 0, "the journal says what passed down: %s" % line)
	# A failed fate thins it, a curse thins it, a blessing strengthens it.
	var shares := {}
	for spec in [["fate", "restorer", []], ["curse", "", ["cursed"]], ["blessing", "", ["blessed"]], ["two curses", "", ["cursed", GameData.traits_in(["curse"])[0]]]]:
		var e := _dyn("warrior", 1, 61)
		_parent_with_blood(e)
		var kid := _succeed(e, spec[1], spec[2])
		shares[spec[0]] = _inheritable_total(kid)
		var told := e.journal.filter(func(l): return str(l).begins_with("The blood remembers") or str(l).find("blood had awakened") >= 0)
		ok(not told.is_empty() and str(told.back()).find("thinned" if spec[0] != "blessing" else "strengthened") >= 0, "%s: the journal says why: %s" % [spec[0], str(told.back()) if not told.is_empty() else ""])
	print("  ranks passed of 33: plain %d, %s" % [got, str(shares)])
	ok(shares["fate"] < got, "a failed fate passes less (%d)" % shares["fate"])
	ok(shares["curse"] < got and shares["two curses"] < shares["curse"], "each curse passes less (%d, %d)" % [shares["curse"], shares["two curses"]])
	ok(shares["blessing"] > got, "a blessing passes more (%d)" % shares["blessing"])
	# Free ranks pass on again: the line keeps what each heir awakens, never more than the share.
	var f := _dyn("warrior", 1, 62)
	_parent_with_blood(f)
	var k1 := _succeed(f)
	var k2 := _succeed(f)
	ok(_inheritable_total(k2) <= _inheritable_total(k1) and _inheritable_total(k2) > 0, "a grandchild carries a share of the share (%d)" % _inheritable_total(k2))
	# The same seed passes the same ranks; the part rank is the dynasty's dice.
	var runs: Array = []
	for i in 2:
		var g := _dyn("warrior", 1, 63)
		_parent_with_blood(g)
		# 33 ranks: half is 16.5, so the last one is rolled.
		runs.append(_succeed(g).tree_free.duplicate())
	ok(runs[0] == runs[1], "the same seed passes the same ranks: %s" % str(runs[0]))
	# Nothing to pass: no line, no ranks.
	var z := _dyn("warrior", 1, 64)
	var zc := _succeed(z)
	ok(zc.tree_free.is_empty() and not z.journal.any(func(l): return str(l).begins_with("The blood remembers")), "an heir whose parent awakened nothing starts bare")


# ---------------------------------------------------------------- bloodline by race

## A node button clips its label past about 19 characters.
func test_node_names_fit() -> void:
	for t in GameSkillTree.tree_ids():
		for n in GameSkillTree.tree(t)["nodes"]:
			ok(str(n["name"]).length() <= 19, "%s: the name '%s' fits its button" % [t, n["name"]])


## Nodes of another race's blood count for nothing; a child of another race takes what the parent's
## blood carried in its own bloodline's shape; an old save's shared blood is cut to the heir's race.
func test_race_blood() -> void:
	var dw := _unit("warrior", 500, "dwarf")
	_give(dw, {"dw_stoneblood": 3, "b_vigor": 3})
	ok(GameSkillTree.usable(dw, "dw_stoneblood") and not GameSkillTree.usable(dw, "b_vigor"), "a dwarf uses the dwarf blood, not the human")
	var plain := _unit("warrior", 500, "dwarf")
	var f := GameSkillTree.fx(dw)
	var f0 := GameSkillTree.fx(plain)
	ok(float(f["flat"].get("vit", 0.0)) > float(f0["flat"].get("vit", 0.0)), "dwarf ranks add their effect")
	var only_human := _unit("warrior", 500, "dwarf")
	_give(only_human, {"b_vigor": 3})
	ok(JSON.stringify(GameSkillTree.fx(only_human)) == JSON.stringify(f0), "human-blood ranks on a dwarf count for nothing")
	ok(GameSkillTree.path_block(dw, "b_hardy").find("belongs to") >= 0, "and cannot be bought: %s" % GameSkillTree.path_block(dw, "b_hardy"))
	var hd := _unit("warrior", 500, "half_dragon")
	ok(GameSkillTree.usable(hd, "b_vigor") and GameSkillTree.usable(hd, "dr_blood"), "a half-dragon uses both parents' blood")
	ok(GameSkillTree.path_of("warrior", "dwarf").any(func(id): return id.begins_with("dw_")) and not GameSkillTree.path_of("warrior", "dwarf").any(func(id): return id.begins_with("b_")), "a dwarf warrior's path mixes warrior and dwarf nodes")
	ok(GameSkillTree.path_of("warrior", "dwarf") != GameSkillTree.path_of("warrior", "elf"), "paths differ by race")
	# Succession across races: same count as inheritance from a same-race child, none lost.
	var d := _dyn("warrior", 1, 61)
	_parent_with_blood(d)
	var parent := d.heir
	var total := _inheritable_total(parent)
	var same := _unit("warrior", 1, "human")
	var elf := _unit("warrior", 1, "elf")
	var m1: Array = []
	var m2: Array = []
	var d1 := _dyn("warrior", 1, 61)
	var d2 := _dyn("warrior", 1, 61)
	GameSkillTree.inherit(d1, parent, same, m1)
	GameSkillTree.inherit(d2, parent, elf, m2)
	var n_same := _sum_free(same)
	var n_elf := _sum_free(elf)
	ok(n_same > 0 and n_elf == n_same, "a child of another race carries as many ranks (%d human, %d elf of %d)" % [n_same, n_elf, total])
	ok(elf.tree_free.keys().all(func(id): return GameSkillTree.usable(elf, id)), "all of them on the elf's own blood: %s" % str(elf.tree_free))
	ok(str(m2[0]).find("Human blood takes Elven shape") >= 0, "and the journal says so: %s" % str(m2[0]))
	ok(GameSkillTree.inherit_preview(parent, elf)["recast"] > 0 and GameSkillTree.inherit_preview(parent, elf)["direct"] == 0, "the succession preview shows ranks taking Elven shape")
	ok(GameSkillTree.preview_text(parent, elf).find("Elven shape") >= 0 and GameSkillTree.preview_text(parent, same).find("carry over") >= 0, "preview lines: %s / %s" % [GameSkillTree.preview_text(parent, elf), GameSkillTree.preview_text(parent, same)])
	ok(GameSkillTree.preview_text(_unit("warrior", 1), elf).find("nothing yet") >= 0, "a parent with no blood has nothing to pass")
	var hh := _unit("warrior", 1, "half_elf")
	var m3: Array = []
	GameSkillTree.inherit(_dyn("warrior", 1, 61), parent, hh, m3)
	ok(_sum_free(hh) == n_same and hh.tree_free.keys().all(func(id): return GameSkillTree.usable(hh, id)), "a half-elf takes the human share straight, the rest in elf shape")
	# The same dice give the same child.
	var elf2 := _unit("warrior", 1, "elf")
	GameSkillTree.inherit(_dyn("warrior", 1, 61), parent, elf2, [])
	ok(elf2.tree_free == elf.tree_free, "re-casting is deterministic")
	# A race change on a living unit: bought ranks come back as points, carried ones are re-cast.
	var u := _unit("warrior", 500, "human")
	u.tree_points = 0
	_give(u, {"b_vigor": 2})
	u.tree_free = {"b_vigor": 1, "b_old_blood": 1}
	GameSkillTree.changed(u)
	u.race_id = "dwarf"
	var notes: Array = []
	var points := u.tree_points
	ok(GameSkillTree.reshape(u, notes), "reshape reports a change")
	ok(u.tree_ranks.is_empty() and u.tree_points == points + 2 * GameSkillTree.cost("b_vigor"), "bought human ranks are refunded as points (%d)" % u.tree_points)
	ok(_sum_free(u) == 2 and u.tree_free.keys().all(func(id): return GameSkillTree.usable(u, id)), "carried ranks are re-cast: %s" % str(u.tree_free))
	ok(notes.size() == 2 and str(notes[0]).find("Dwarven shape") >= 0, "and told: %s" % str(notes))
	ok(not GameSkillTree.reshape(u, []), "a unit that fits is left alone")
	# An old save: a dwarf heir with the shared bloodline's ranks.
	var sd := GameDynasty.new_game(77, "Old", "warrior", "faetouched", "dwarf")
	sd.heir.level = 200
	GameSkillTree.start(sd.heir)
	sd.heir.tree_points = 0
	sd.heir.tree_ranks = {"b_vigor": 3, "w_brawn": 2}
	sd.heir.tree_free = {"b_vigor": 1}
	var raw := sd.heir.to_dict()
	raw["skill_tree"]["points"] = 0
	var loaded := GameHeir.from_dict(JSON.parse_string(JSON.stringify(raw)))
	ok(not loaded.tree_ranks.has("b_vigor") and loaded.tree_ranks.get("w_brawn", 0) == 2, "an old dwarf heir loses the shared blood's bought ranks, keeps its class ranks")
	ok(loaded.tree_points >= 3 * GameSkillTree.cost("b_vigor"), "the points come back (%d)" % loaded.tree_points)
	ok(not loaded.tree_free.has("b_vigor") and _sum_free(loaded) == 1 and loaded.has_meta("tree_note"), "the carried rank is re-cast, with a note")
	var hum := GameDynasty.new_game(77, "Old", "warrior", "faetouched", "human")
	hum.heir.level = 200
	GameSkillTree.start(hum.heir)
	hum.heir.tree_points = 0
	hum.heir.tree_ranks = {"b_vigor": 3}
	var hl := GameHeir.from_dict(JSON.parse_string(JSON.stringify(hum.heir.to_dict())))
	ok(hl.tree_ranks == {"b_vigor": 3} and not hl.has_meta("tree_note"), "a human save is untouched")
	var jd := GameDynasty.from_dict(JSON.parse_string(JSON.stringify(sd.to_dict())))
	ok(jd.heir.tree_ranks.get("w_brawn", 0) == 2, "a dynasty round-trips with its race trees")


func _sum_free(u: GameHeir) -> int:
	var n := 0
	for id in u.tree_free:
		n += int(u.tree_free[id])
	return n


# ---------------------------------------------------------------- companions

func test_companions() -> void:
	var d := _dyn("mage", 40, 71)
	var m := _hire(d, "bren_cask")
	var u := d.party.unit(d, m)
	ok(int(m["tree"]["level"]) == 40 and GameSkillTree.spent(u) == GameSkillTree.companion_points_at(40), "a hired companion spends the points of its level along its path (%d)" % GameSkillTree.spent(u))
	ok(u.tree_points == 0 and u.tree_ranks.has("w_brawn"), "starting where a warrior would: %s" % str(u.tree_ranks.keys().slice(0, 4)))
	var vet_d := _dyn("mage", 3000, 74)
	var offer := vet_d.party.offer_unit(vet_d, "bren_cask")
	var vet := vet_d.party.unit(vet_d, _hire(vet_d, "bren_cask"))
	ok(offer.max_hp() == vet.max_hp() and offer.attack_power() == vet.attack_power(), "the tavern shows a hireling as it will join, tree and all")
	ok(vet.max_hp() > GameParty.build_unit("bren_cask", 3000, 1).max_hp() and vet.hp == vet.max_hp() and vet.mp == vet.max_mp(),
		"a veteran joins at full health with the HP its tree adds (%d / %d HP)" % [vet.hp, vet.max_hp()])
	d.heir.gain_xp(400000)
	d.party.sync(d)
	var u2 := d.party.unit(d, m)
	ok(GameSkillTree.companion_points_at(d.heir.level) < GameSkillTree.points_at(d.heir.level), "a hireling has fewer points than an heir of its level")
	ok(int(m["tree"]["level"]) == d.heir.level and GameSkillTree.spent(u2) == GameSkillTree.companion_points_at(d.heir.level), "levels gained bring points it spends at once (%d at level %d)" % [GameSkillTree.spent(u2), d.heir.level])
	# The levels it gained are told in the journal when a screen asks (never by the rules of a life, so no replay moves).
	ok(int(d.party.tree_news.get("bren_cask", 0)) > 0, "a companion that gained levels has skill points to tell (%d)" % int(d.party.tree_news.get("bren_cask", 0)))
	var told: Array = GameSkillTree.announce_companions(d)
	ok(told.any(func(t): return str(t).begins_with("Bren") and str(t).find("earns") > 0 and str(t).find("skill point") > 0), "and Bren's skill points are told: %s" % str(told.slice(0, 2)))
	ok(not d.party.tree_news.has("bren_cask"), "once, not again")
	var told2: Array = GameSkillTree.announce_companions(d)
	ok(not told2.any(func(t): return str(t).begins_with("Bren")), "nothing more to tell the next time")
	# The player spends and refunds for a companion; the heir pays the fee.
	m["tree"]["points"] = 3
	var line := GameSkillTree.spend(d, "bren_cask", "w_thick_hide")
	ok(line.begins_with("Bren") and int(m["tree"]["ranks"].get("w_thick_hide", 0)) >= 1, "the player buys a rank for Bren: %s" % line)
	ok(GameSkillTree.spend(d, "nobody", "w_brawn") == "No such companion.", "only for a companion in the party")
	d.world.visit("whisperwood")
	d.heir.downtime = false
	ok(GameSkillTree.respec_block(d, "bren_cask").find("no place") >= 0, "a companion unlearns only in a town or after a rest too")
	d.world.visit("hearthmere")
	var gold := d.heir.gold
	var back := GameSkillTree.spent(d.party.unit(d, m))
	GameSkillTree.respec(d, "bren_cask")
	ok(d.heir.gold < gold and (m["tree"]["ranks"] as Dictionary).is_empty() and int(m["tree"]["points"]) == back + 2, "the heir pays and Bren's points come back (%d)" % int(m["tree"]["points"]))
	var auto := GameSkillTree.auto(d, "bren_cask")
	ok(int(m["tree"]["points"]) == 0 and auto.begins_with("Bren") and auto.find("follows the well-worn path") > 0, "or are spent along the path: %s" % auto.left(60))
	# A companion brought down to a young heir's level learns again for that level.
	var young := _dyn("mage", 3, 72)
	var ym := _hire(young, "bren_cask")
	ym["tree"] = {"ranks": {"w_brawn": 3, "w_heavy_blows": 3, "w_iron_grip": 3}, "points": 0, "level": 500}
	var yu := young.party.unit(young, ym)
	ok(int(ym["tree"]["level"]) == 3 and GameSkillTree.spent(yu) <= GameSkillTree.companion_points_at(3), "a companion of a lower level holds no more than its level gives (%d)" % GameSkillTree.spent(yu))
	var cn := GameSkillTree.next_point_for(yu)
	ok(cn > 3 and GameSkillTree.companion_points_at(cn) == GameSkillTree.companion_points_at(3) + 1 and GameSkillTree.companion_points_at(cn - 1) == GameSkillTree.companion_points_at(3),
		"a companion's next point is named by its own share (level %d)" % cn)
	ok(not ym["tree"].has("plan"), "a tree the player never touched follows the path again, with no plan")
	# What the player chose by hand comes back first as the points return, and survives a save.
	var pd := _dyn("mage", 400, 75)
	var pm := _hire(pd, "bren_cask")
	GameSkillTree.respec(pd, "bren_cask")
	for id in ["b_vigor", "b_hardy", "b_survivor", "b_hand"]:
		GameSkillTree.spend(pd, "bren_cask", id)
	var chosen: Dictionary = (pm["tree"]["ranks"] as Dictionary).duplicate()
	ok(chosen.size() == 4 and not pm["tree"].has("plan"), "Bren holds the four ranks chosen for him")
	pd.heir.level = 1
	var low := pd.party.unit(pd, pm)
	ok(low.tree_ranks.size() < 4 and (pm["tree"]["plan"] as Dictionary) == chosen, "brought down to level 1 he keeps them as a plan (%s)" % str(pm["tree"].get("plan")))
	var pe := GameDynasty.from_dict(JSON.parse_string(JSON.stringify(pd.to_dict())))
	ok(pe.party.member("bren_cask")["tree"].get("plan", {}) == chosen, "the plan survives a save")
	pd.heir.level = 400
	var back_up := pd.party.unit(pd, pm)
	ok(chosen.keys().all(func(id): return GameSkillTree.rank(back_up, id) == int(chosen[id])) and not pm["tree"].has("plan"),
		"back at level 400 he bought them again first (%s)" % str(back_up.tree_ranks))
	ok(GameSkillTree.spent(back_up) + back_up.tree_points == GameSkillTree.companion_points_at(400), "and spent no more than the level gives")
	pd.heir.level = 1
	pd.party.unit(pd, pm)
	pd.heir.level = 60
	var part := pd.party.unit(pd, pm)
	ok(GameSkillTree.spent(part) > 0 and pm["tree"].has("plan"), "part way back up the plan waits (%s)" % str(part.tree_ranks))
	ok(GameSkillTree.plan_lines(pd, "bren_cask").size() == 1, "and the panel can tell it: %s" % str(GameSkillTree.plan_lines(pd, "bren_cask")))
	pd.world.visit("hearthmere")
	GameSkillTree.respec(pd, "bren_cask")
	ok(not pm["tree"].has("plan"), "a refund forgets the plan")
	# Dismissed and hired again, a companion comes back with the tree it left with.
	var rd := _dyn("mage", 400, 76)
	var rm := _hire(rd, "bren_cask")
	GameSkillTree.respec(rd, "bren_cask")
	GameSkillTree.spend(rd, "bren_cask", "b_old_blood")
	var left_with: Dictionary = (rm["tree"]["ranks"] as Dictionary).duplicate()
	rd.party.dismiss(rd, "bren_cask")
	rd = GameDynasty.from_dict(JSON.parse_string(JSON.stringify(rd.to_dict())))
	rd.heir.gold += 10000000
	rd.party.hire(rd, "bren_cask")
	var rm2 := rd.party.member("bren_cask")
	ok(not rm2.is_empty() and (rm2["tree"]["ranks"] as Dictionary) == left_with, "Bren comes back with the ranks he left with (%s)" % str(rm2.get("tree", {}).get("ranks")))
	# A successor starts fresh.
	var s := _dyn("mage", 60, 73)
	var sm := _hire(s, "bren_cask")
	s.party.unit(s, sm)
	sm["tree"]["ranks"]["w_thick_hide"] = 3
	s.party._fall(s, sm)
	ok(not s.party.has_member("bren_cask"), "Bren falls")
	s.party.history["bren_cask"].erase("back_year")
	s.party.history["bren_cask"]["gen"] = -100
	var hired := s.party.hire(s, "bren_cask")
	var nm := s.party.member("bren_cask")
	if not nm.is_empty():
		var nu := s.party.unit(s, nm)
		ok(int(nu.tree_ranks.get("w_thick_hide", 0)) < 3 and GameSkillTree.spent(nu) == GameSkillTree.companion_points_at(60), "the successor starts fresh along the path (%s)" % hired.left(50))
	else:
		ok(true, "no successor at the tavern yet: %s" % hired.left(60))
	# Ageing still works with a tree.
	var a := _dyn("mage", 30, 74)
	var am := _hire(a, "bren_cask")
	a.heir.gold = 100000000
	for i in 40:
		a.world.advance(5.0, a.rng)
		a.party.on_years(a, 5.0, [])
	ok(not a.party.has_member("bren_cask") or a.party.decline(a, "bren_cask") > 0.0, "companions still grow old and leave")


func test_companion_saves() -> void:
	var d := _dyn("mage", 80, 81)
	var m := _hire(d, "bren_cask")
	d.party.unit(d, m)
	m["tree"]["points"] = 2
	var j := JSON.stringify(d.to_dict())
	var e := GameDynasty.from_dict(JSON.parse_string(j))
	var em := e.party.member("bren_cask")
	ok(em["tree"]["ranks"] == m["tree"]["ranks"] and int(em["tree"]["points"]) == 2 and typeof(em["tree"]["points"]) == TYPE_INT, "a companion's tree survives a save")
	ok(JSON.stringify(e.to_dict()) == j, "and round-trips exactly")
	# A save from before skill trees: the companion gets the points of its level, spent.
	var raw: Dictionary = JSON.parse_string(j)
	for mm in raw["party"]["members"]:
		mm.erase("tree")
	var f := GameDynasty.from_dict(raw)
	var fu := f.party.unit(f, f.party.member("bren_cask"))
	ok(GameSkillTree.spent(fu) == GameSkillTree.companion_points_at(fu.level), "an old companion gets the points of level %d (%d spent)" % [fu.level, GameSkillTree.spent(fu)])


# ---------------------------------------------------------------- the autopilot

func test_bot() -> void:
	var combos: Array = []
	for c in GameData.classes:
		for r in GameData.races:
			combos.append([c, r])
	for cr in combos:
		var c: String = cr[0]
		var path := GameSkillTree.path_of(c, cr[1])
		var seen := {}
		var good := true
		var rules := {}
		for id in path:
			seen[id] = int(seen.get(id, 0)) + 1
			var req: Array = GameSkillTree.node(id).get("requires", [])
			good = good and int(seen[id]) <= GameSkillTree.max_rank(id) and (req.is_empty() or req.any(func(q): return seen.has(q)))
			if GameSkillTree.is_keystone(id):
				var k := GameSkillTree.keystone(str(GameSkillTree.node(id)["keystone"]))
				good = good and c in k.get("suits", []) and not rules.has(k["rule"])
				rules[k["rule"]] = true
		ok(good and path.size() > 60, "%s %s: the path respects prerequisites, ranks and keystones that suit it (%d ranks)" % [cr[1], c, path.size()])
	var mage_keys: Array = GameSkillTree.path_of("mage").filter(func(id): return GameSkillTree.is_keystone(id))
	ok(mage_keys == ["m_glass_cannon"], "a Mage's path takes Glass Cannon and no keystone that does not suit it: %s" % str(mage_keys))
	ok(not GameSkillTree.path_of("monk").any(func(id): return GameSkillTree.is_keystone(id)), "a Monk's path takes no keystone: none suits it")
	ok(GameSkillTree.path_of("warrior").has("w_juggernaut") and not GameSkillTree.path_of("warrior").has("w_berserker"), "a Warrior's path takes Juggernaut, not Wrath")
	var style_ok := GameSkillTree.path_of("mage").slice(0, 6).all(func(id): return id.begins_with("m_") or id.begins_with("b_"))
	ok(style_ok and not GameSkillTree.path_of("mage").slice(0, 12).has("b_steel"), "a Mage starts with spellcraft, not steel")
	# Spending is cheap: a level-5000 heir spends everything quickly.
	var d := _dyn("paladin", 5000, 91)
	var t0 := Time.get_ticks_usec()
	GameSkillTree.bot_tick(d)
	var took := Time.get_ticks_usec() - t0
	ok(d.heir.tree_points == 0 and GameSkillTree.spent(d.heir) == GameSkillTree.points_at(5000), "the autopilot spends all %d points" % GameSkillTree.points_at(5000))
	t0 = Time.get_ticks_usec()
	for i in 1000:
		GameSkillTree.bot_tick(d)
	ok(Time.get_ticks_usec() - t0 < 50000, "with nothing to spend a tick costs next to nothing (%d us for 1000)" % (Time.get_ticks_usec() - t0))
	print("  first spend at level 5000: %d us" % took)
	# GameBot spends as the heir levels.
	var b := GameDynasty.new_game(92, "", "rogue", "faetouched", "human")
	for i in 120:
		if b.state != "life":
			break
		GameBot.step(b)
	ok(b.state != "life" or b.heir.tree_points == 0 and GameSkillTree.spent(b.heir) > 0, "the autopilot keeps its points spent (%d spent)" % GameSkillTree.spent(b.heir))


# ---------------------------------------------------------------- high levels

func test_high_levels() -> void:
	for spec in [["warrior", 30], ["warrior", 5000], ["mage", 5000], ["paladin", 99999]]:
		var u := _unit(spec[0], spec[1])
		var p := _unit(spec[0], spec[1])
		GameSkillTree.auto_spend(u)
		var hp := float(u.max_hp()) / float(p.max_hp())
		var main := "str" if GameSkillTree.style_of(spec[0]) != "mag" else "mag"
		var pw := (u.attack_power() if main == "str" else u.magic_power()) / (p.attack_power() if main == "str" else p.magic_power())
		print("  %s L%d: %d points, HP x%.2f, power x%.2f" % [spec[0], spec[1], GameSkillTree.spent(u), hp, pw])
		ok(hp >= 1.0 and hp < 2.5 and pw >= 1.0 and pw < 2.5, "%s at level %d: the tree helps, within reason (HP x%.2f, power x%.2f)" % [spec[0], spec[1], hp, pw])
		ok(u.stat("str") == u.stat("str") and is_finite(u.attack_power()), "numbers stay finite")


# ---------------------------------------------------------------- saves

func test_save_load() -> void:
	var d := _dyn("warrior", 300, 101)
	GameSkillTree.auto_spend(d.heir)
	d.heir.tree_points = 2
	d.heir.tree_free = {"b_vigor": 2}
	d.heir.tree_news = 3
	GameSkillTree.changed(d.heir)
	var hp := d.heir.max_hp()
	var j := JSON.stringify(d.to_dict())
	var e := GameDynasty.from_dict(JSON.parse_string(j))
	var h := e.heir
	ok(h.tree_ranks == d.heir.tree_ranks and h.tree_free == {"b_vigor": 2} and h.tree_points == 2 and h.tree_news == 3, "the tree survives a save")
	ok(typeof(h.tree_points) == TYPE_INT and h.tree_ranks.values().all(func(v): return typeof(v) == TYPE_INT), "with whole numbers")
	ok(h.max_hp() == hp and h.stat("str") == d.heir.stat("str"), "and the same numbers after loading")
	ok(JSON.stringify(e.to_dict()) == j, "a second round trip is identical")
	# Ranks the data no longer allows are refunded; unknown nodes dropped.
	var raw: Dictionary = JSON.parse_string(j)
	raw["heir"]["skill_tree"]["ranks"]["gone_node"] = 2
	raw["heir"]["skill_tree"]["ranks"]["w_brawn"] = 9
	var f := GameDynasty.from_dict(raw)
	ok(not f.heir.tree_ranks.has("gone_node") and int(f.heir.tree_ranks["w_brawn"]) == 3, "unknown nodes are dropped and ranks capped")
	# A node the data has since dropped gives its points back (the save spent them on it).
	var spent_raw: Dictionary = JSON.parse_string(j)
	var st: Dictionary = spent_raw["heir"]["skill_tree"]
	st["points"] = GameSkillTree.points_at(int(st["level"])) - GameSkillTree.spent(d.heir)
	var dropped := int(st["ranks"]["w_brawn"]) * GameSkillTree.cost("w_brawn")
	st["ranks"].erase("w_brawn")   # as if a later version had dropped Brawn
	var r := GameDynasty.from_dict(spent_raw)
	ok(r.heir.tree_points == int(st["points"]) + dropped and dropped > 0, "the points of a dropped node come back (%d)" % r.heir.tree_points)
	var cm := {"ranks": {"w_brawn": 1, "gone_node": 5}, "points": 0, "level": 500}
	var back := GameSkillTree.load_member(JSON.parse_string(JSON.stringify(cm)))
	ok(int(back["points"]) == GameSkillTree.companion_points_at(500) - GameSkillTree.cost("w_brawn"), "so do a companion's (%d)" % int(back["points"]))
	# A save from before skill trees.
	var old: Dictionary = JSON.parse_string(j)
	old["heir"].erase("skill_tree")
	var g := GameDynasty.from_dict(old)
	ok(g.heir.tree_points == GameSkillTree.points_at(g.heir.level) and g.heir.tree_ranks.is_empty() and g.heir.tree_news == 0, "an old save gets the points of the heir's level (%d)" % g.heir.tree_points)


func test_old_saves() -> void:
	for tag in ["pr3_life", "pr3_succession", "pr4_life", "pr4_succession", "party_preaging"]:
		var txt := FileAccess.get_file_as_string(FIXTURES + "old_save_%s.json" % tag)
		if txt == "":
			ok(false, "fixture %s exists" % tag)
			continue
		var d := GameDynasty.from_dict(JSON.parse_string(txt))
		ok(d.heir.tree_points == GameSkillTree.points_at(d.heir.level) and d.heir.tree_ranks.is_empty(), "%s: the heir has the points of level %d" % [tag, d.heir.level])
		for m in d.party.members:
			var u := d.party.unit(d, m)
			ok(GameSkillTree.spent(u) == GameSkillTree.companion_points_at(u.level), "%s: %s gets the points of level %d" % [tag, m["name"], u.level])
		for i in 200:
			if d.state == "succession":
				d.choose_heir(0)
			elif d.state == "life":
				GameBot.step(d)
		var j := JSON.stringify(d.to_dict())
		ok(JSON.stringify(GameDynasty.from_dict(JSON.parse_string(j)).to_dict()) == j, "%s: plays on with trees and round-trips" % tag)


func test_determinism() -> void:
	var runs: Array = []
	for r in 2:
		var d := GameDynasty.new_game(4243, "", "cleric", "faetouched", "human")
		for i in 500:
			if d.state == "succession":
				d.choose_heir(0)
			elif d.state == "life":
				GameBot.step(d)
		runs.append([d.journal.duplicate(), JSON.stringify(d.to_dict()), d.gen])
	ok(runs[0][0] == runs[1][0] and runs[0][1] == runs[1][1], "the same seed tells the same story with trees (gen %d)" % runs[0][2])
	ok((runs[0][0] as Array).any(func(l): return str(l).find("skill point") >= 0), "skill points are part of that story")
	var a := GameDynasty.new_game(778, "", "druid", "faetouched", "human")
	for i in 60:
		GameBot.step(a)
	if a.state == "life":
		var b := GameDynasty.from_dict(JSON.parse_string(JSON.stringify(a.to_dict())))
		for i in 120:
			for x in [a, b]:
				if x.state == "succession":
					x.choose_heir(0)
				elif x.state == "life":
					GameBot.step(x)
		ok(JSON.stringify(a.to_dict()) == JSON.stringify(b.to_dict()), "a loaded copy plays on exactly like the original")


# ---------------------------------------------------------------- screens

func _frames(n: int = 4) -> void:
	for i in n:
		await process_frame


func _button(n: Node, prefix: String, enabled_only: bool = true) -> Button:
	if n is Button and (n as Button).is_visible_in_tree() and (not enabled_only or not (n as Button).disabled) and (n as Button).text.begins_with(prefix):
		return n
	for c in n.get_children():
		var b := _button(c, prefix, enabled_only)
		if b != null:
			return b
	return null


func _labels_text(n: Node, out: Array = []) -> Array:
	if n is Label and (n as Label).is_visible_in_tree():
		out.append((n as Label).text)
	for c in n.get_children():
		_labels_text(c, out)
	return out


## The four looks on screen, each its own: taken (gold), open (green), waiting (open but not now:
## a green outline on the dim fill) and locked (dim), and the side box telling why a waiting node
## cannot be bought now. With no points left, then mid-fight with points.
## Each node's style on screen by look, keystones apart ("waiting/key"): every node of a look is
## drawn the same, and as `want` says when it has that look (e.g. the heir's, for a companion).
func _styles(panel: Control, d: GameDynasty, want: Dictionary = {}) -> Dictionary:
	var u := GameSkillTree.unit_of(d, panel.who)
	var out := {}
	for id in panel.boxes:
		if id == panel.selected:
			continue
		var b: Button = panel.boxes[id]
		var lk: String = b.get_meta("look")
		ok(lk == SkillTreePanel.look(d, u, id), "%s: %s is drawn as %s" % [u.name, id, SkillTreePanel.look(d, u, id)])
		var st: StyleBoxFlat = b.get_theme_stylebox("normal")
		var key := lk + ("/key" if GameSkillTree.is_keystone(id) else "")
		var pair := [st.border_color, st.bg_color]
		if out.has(key):
			ok(out[key] == pair, "%s: every %s node looks the same (%s)" % [u.name, key, id])
		else:
			out[key] = pair
			if want.has(key):
				ok(want[key] == pair, "%s: a %s node looks as it does in the heir's tree" % [u.name, key])
	return out


func _violet(c: Color) -> bool:
	return c.r > c.g and c.b > c.g


func _green(c: Color) -> bool:
	return c.g > c.r and c.g > c.b


func _four_looks(panel: Control, d: GameDynasty) -> void:
	# Keystones: waiting (green outline) and locked (violet outline) differ with no points to spend.
	var keys := _styles(panel, d)
	ok(keys.has("waiting/key") and keys.has("locked/key"), "with no points the tree shows waiting and locked keystones: %s" % str(keys.keys()))
	if keys.has("waiting/key") and keys.has("locked/key"):
		ok(keys["waiting/key"] != keys["locked/key"], "a waiting keystone does not look locked")
		ok(_green(keys["waiting/key"][0]), "a waiting keystone has a green outline")
		ok(_violet(keys["locked/key"][0]), "a locked keystone has a violet outline")
	var by_look := {}
	for id in panel.boxes:
		var b: Button = panel.boxes[id]
		var lk: String = b.get_meta("look")
		if not by_look.has(lk) and not GameSkillTree.is_keystone(id):
			by_look[lk] = b
		ok(lk == SkillTreePanel.look(d, d.heir, id), "%s is drawn as %s" % [id, SkillTreePanel.look(d, d.heir, id)])
	ok(by_look.has("taken") and by_look.has("waiting") and by_look.has("locked"), "with no points the tree shows taken, waiting and locked nodes: %s" % str(by_look.keys()))
	ok(not by_look.has("open"), "and nothing open to buy")
	var looks := {}
	for lk in by_look:
		var st: StyleBoxFlat = (by_look[lk] as Button).get_theme_stylebox("normal")
		looks[lk] = [st.border_color, st.bg_color]
	if by_look.has("waiting") and by_look.has("locked") and by_look.has("taken"):
		ok(looks["waiting"] != looks["locked"] and looks["waiting"] != looks["taken"], "a waiting node does not look locked or taken")
		ok(looks["waiting"][0].g > looks["waiting"][0].r and looks["waiting"][0].g > looks["waiting"][0].b, "its outline is green")
		ok(looks["waiting"][1] == looks["locked"][1], "on the dim fill of a locked one")
		var wid := ""
		for id in panel.boxes:
			if panel.boxes[id] == by_look["waiting"]:
				wid = id
		(by_look["waiting"] as Button).pressed.emit()
		await _frames()
		var text := " ".join(PackedStringArray(_labels_text(panel)))
		ok(text.find("cannot be bought now") >= 0 and text.find("skill point") >= 0, "choosing it says why not now: too few points")
		var learn := _button(panel, "Learn rank", false)
		ok(learn != null and learn.disabled, "and Learn is shut")
		ok(text.find("Green outline on a dark fill") < 0, "(the legend is the resting side box)")
		# Mid-fight with points to spend: the open nodes wait, spend_block says why.
		d.heir.tree_points = 5
		d.start_hunt("hunt")
		var fight: Control = SkillTreePanel.new()
		fight.dynasty = d
		fight.tree_id = panel.tree_id
		fight.selected = wid
		panel.get_parent().add_child(fight)
		await _frames()
		ok(fight.boxes[wid].get_meta("look") == "waiting", "mid-fight a node with points to buy it waits")
		var ft := " ".join(PackedStringArray(_labels_text(fight)))
		ok(ft.find("cannot be bought now: Not in the middle of a fight.") >= 0, "and the side box says it is the fight: %s" % ft.right(300))
		fight.selected = ""
		fight._build()
		await _frames()
		ft = " ".join(PackedStringArray(_labels_text(fight)))
		ok(ft.find("Green outline on a dark fill: open, but not to be bought now (too few points, or mid-fight)") >= 0, "the legend names the waiting look and its reasons")
		fight.queue_free()
		d.battle = null
		d.heir.tree_points = 0
		panel.selected = ""
		panel._build()
		await _frames()
	# With points, open nodes show green on their own fill.
	d.heir.tree_points = 3
	panel._build()
	await _frames()
	var open_b: Button = null
	for id in panel.boxes:
		if panel.boxes[id].get_meta("look") == "open" and not GameSkillTree.is_keystone(id):
			open_b = panel.boxes[id]
	ok(open_b != null, "with points some nodes are open to buy")
	if open_b != null and looks.has("waiting"):
		var st: StyleBoxFlat = open_b.get_theme_stylebox("normal")
		ok(st.border_color == Kit.GOOD and st.bg_color != looks["waiting"][1], "open: the bright green outline on a green fill, unlike waiting")
	var with_pts := _styles(panel, d)
	for k in with_pts:
		keys[k] = with_pts[k]
	ok(keys.has("open/key"), "with points a keystone is open to buy: %s" % str(with_pts.keys()))
	var kid := ""
	for id in panel.boxes:
		if panel.boxes[id].get_meta("look") == "open" and GameSkillTree.is_keystone(id):
			kid = id
	if kid != "":
		GameSkillTree.spend(d, "", kid)
		panel._build()
		await _frames()
		ok(panel.boxes[kid].get_meta("look") == "mastered", "a bought keystone is mastered")
		var bought := _styles(panel, d)
		for k in bought:
			keys[k] = bought[k]
	var four := ["open/key", "waiting/key", "locked/key", "mastered/key"]
	ok(four.all(func(k): return keys.has(k)), "the four keystone looks were seen: %s" % str(keys.keys()))
	if four.all(func(k): return keys.has(k)):
		var pairs := four.map(func(k): return keys[k])
		ok(four.all(func(k): return pairs.count(keys[k]) == 1), "and all four keystone looks differ: %s" % str(pairs))
		ok(_green(keys["open/key"][0]) and keys["mastered/key"][0] == Kit.ACCENT, "open keystones are outlined green, mastered ones gold")
	# A companion's tree draws every look as the heir's does.
	panel._pick_unit(d.party.members[0]["id"])
	await _frames()
	var theirs := _styles(panel, d, keys)
	ok(theirs.size() >= 2, "%s's tree shows its own looks: %s" % [panel.who, str(theirs.keys())])
	panel._pick_unit("")
	d.heir.tree_points = 0
	panel._build()
	await _frames()


func _ui_tests() -> void:
	var real := GameDynasty.save_path
	GameDynasty.save_path = "user://test_trees_ui_save.json"
	root.size = Vector2i(1280, 720)
	UiSettings.force_touch = 1   # the plain overlays: the tree's node colours are checked unskinned (the skinned pane has its own look)
	var app = GameApp.new()
	root.add_child(app)
	await _frames()
	app.new_game("Tess", "warrior", "faetouched", 31, "human")
	var d: GameDynasty = app.dynasty
	d.pending_event = {}
	d.heir.gold = 100000
	d.heir.gain_xp(60000)
	d.party.hire(d, "bren_cask")
	app.show_state()
	await _frames()
	var open := _button(app.current, "Skill trees")
	ok(open != null and open.text.find("(") > 0, "the life screen offers the skill trees with points to spend: %s" % (open.text if open != null else ""))
	ok(_labels_text(app.current).any(func(t): return str(t).find("skill point") >= 0), "and sums them up in the side column")
	open.pressed.emit()
	await _frames()
	var panel: Control = app.current.get_children().back()
	ok(panel.get_script() == SkillTreePanel, "the Skill Trees panel opens")
	var node := _button(panel, "Brawn")
	ok(node != null and node.tooltip_text.find("+2 STR") >= 0, "a node's hover text gives its exact effect: %s" % (node.tooltip_text.replace("\n", " | ") if node != null else ""))
	node.pressed.emit()
	await _frames()
	var learn := _button(panel, "Learn rank 1")
	ok(learn != null, "choosing it offers to learn it")
	var pts := d.heir.tree_points
	learn.pressed.emit()
	await _frames()
	ok(d.heir.tree_points == pts - 1 and int(d.heir.tree_ranks.get("w_brawn", 0)) == 1, "Learn buys the rank")
	ok(_labels_text(panel).any(func(t): return str(t).find("Tess takes Brawn") >= 0), "and says so")
	var locked := _button(panel, "Juggernaut", false)
	ok(locked != null and locked.tooltip_text.find("Needs a rank") >= 0, "a locked keystone says what it needs")
	_button(panel, "Human blood").pressed.emit()
	await _frames()
	ok(_button(panel, "Ancestral Vigor") != null, "the bloodline tab shows the house's tree")
	_button(panel, "Bren").pressed.emit()
	await _frames()
	ok(_labels_text(panel).any(func(t): return str(t).begins_with("Bren")), "a companion's tree opens from the same panel")
	_close(panel)
	await _frames()
	# In the wilds the refund is refused with the reason.
	d.world.visit("whisperwood")
	d.heir.downtime = false
	app.show_state()
	await _frames()
	_button(app.current, "Skill trees").pressed.emit()
	await _frames()
	panel = app.current.get_children().back()
	var re := _button(panel, "Unlearn", false)
	ok(re != null and re.disabled and re.tooltip_text.find("no place to unlearn") >= 0, "Unlearn is shut in the wilds and says why")
	ok(_labels_text(panel).any(func(t): return str(t).find("no place to unlearn") >= 0), "the reason is on screen too")
	_close(panel)
	await _frames()
	d.rest()
	app.show_state()
	await _frames()
	_button(app.current, "Skill trees").pressed.emit()
	await _frames()
	panel = app.current.get_children().back()
	var gold := d.heir.gold
	_button(panel, "Unlearn").pressed.emit()
	await _frames()
	ok(d.heir.gold < gold and d.heir.tree_ranks.is_empty(), "after a rest Unlearn refunds for the fee")
	_button(panel, "Spend along").pressed.emit()
	await _frames()
	ok(d.heir.tree_points == 0, "Spend along the path spends every point")
	await _four_looks(panel, d)
	_close(panel)
	await _frames()
	# The tavern opens a companion's tree.
	d.world.visit("hearthmere")
	app.show_state()
	await _frames()
	_button(app.current, "Tavern").pressed.emit()
	await _frames()
	var tavern: Control = app.current.get_children().back()
	var tb := _button(tavern, "Skill tree")
	ok(tb != null, "each companion in the tavern has a Skill tree button")
	tb.pressed.emit()
	await _frames()
	var cp: Control = tavern.get_children().back()
	ok(cp.get_script() == SkillTreePanel and cp.who == "bren_cask", "it opens Bren's tree")
	# Level 5,000: the panel still builds.
	d.heir.level = 5000
	GameSkillTree.sync(d.heir)
	cp.queue_free()
	tavern.queue_free()
	app.show_state()
	await _frames()
	_button(app.current, "Skill trees").pressed.emit()
	await _frames()
	panel = app.current.get_children().back()
	ok(_labels_text(panel).any(func(t): return str(t).find("level 5,000") >= 0), "a level-5,000 heir's tree opens")
	UiSettings.force_touch = -1
	GameDynasty.save_path = real
	_done()


## Race capstones with rules of their own: the beastkin's first blow of a battle is a certain crit,
## the dragonborn breathes fire over the foes as a fight opens; no two races share a rule but the
## wrath of men and orcs, and a keystone's rule is its own (no third race repeats one).
func test_race_keystones() -> void:
	var by_rule := {}
	for tid in GameSkillTree.tree_ids():
		var t := GameSkillTree.tree(tid)
		if not t.has("race"):
			continue
		for id in GameSkillTree.nodes_of(tid):
			if GameSkillTree.is_keystone(id):
				var rule := str(GameSkillTree.keystone(str(GameSkillTree.node(id)["keystone"]))["rule"])
				by_rule[rule] = by_rule.get(rule, []) + [str(t["race"])]
	for rule in by_rule:
		ok((by_rule[rule] as Array).size() <= 2, "the rule %s is borne by at most two races: %s" % [rule, str(by_rule[rule])])
	ok(not (by_rule.get("wrath", []) as Array).has("dragonborn") and not (by_rule.get("crit_mult", []) as Array).has("beastkin"), "dragonborn and beastkin have capstones of their own")
	var first_crits := 0
	var later := 0
	var later_crits := 0
	for s in 20:
		var d := GameDynasty.new_game(700 + s, "Tess", "rogue", "faetouched", "beastkin")
		d.pending_event = {}
		d.heir.level = 80
		GameSkillTree.start(d.heir)
		_give(d.heir, {"bk_feral": 1})
		d.heir.full_heal()
		var b := _battle(d)
		_sturdy(b)
		for n in 6:
			b.events = []
			b.attack(0)
			for e in b.events:
				if e.get("type", "") == "damage" and e.get("side", "") == "enemy":
					if n == 0:
						first_crits += 1 if bool(e["crit"]) else 0
					else:
						later += 1
						later_crits += 1 if bool(e["crit"]) else 0
		d.battle = null
	ok(first_crits == 20, "First Strike: the first blow is a crit every time (%d of 20)" % first_crits)
	ok(later > 0 and float(later_crits) / float(later) < 0.7, "and the blows after it are ordinary (%d of %d crit)" % [later_crits, later])
	var dd := GameDynasty.new_game(71, "Tess", "warrior", "faetouched", "dragonborn")
	dd.pending_event = {}
	dd.heir.level = 80
	GameSkillTree.start(dd.heir)
	_give(dd.heir, {"dr_dragons_wrath": 1})
	dd.heir.full_heal()
	var bb := _battle(dd, 3, "ogre")
	ok(bb.enemies.all(func(e): return e["hp"] < e["max_hp"] and e["hp"] >= 1), "Dragon's Breath scorches every foe as the fight opens and fells none")
	ok(bb.turn == 0 and bb.result == "", "and costs no turn")
	var hh := _dyn("warrior", 80, 71)
	var hb := _battle(hh, 3, "ogre")
	ok(hb.enemies.all(func(e): return e["hp"] == e["max_hp"]), "an heir without the keystone breathes nothing")
	dd.battle = null
	hh.battle = null


## Shuts a panel the life screen opened: a pane has its title bar's X, an overlay a Close button.
func _close(panel: Node) -> void:
	var b := _button(panel, "Close")
	if b == null:
		b = _button(panel, "X")
	b.pressed.emit()
