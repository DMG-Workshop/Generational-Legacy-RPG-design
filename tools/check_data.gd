## One command that checks all the game's data: every JSON file under data/ parses, every system's own
## validator reports nothing (rounds, ages, feats, events, skills, diseases, combat, skill trees, sprites,
## scenery), the battle events list is sound, and the text catalog and its uses in the code agree.
## Run: godot --headless --path . -s res://tools/check_data.gd   (exit 1 and the problems, one per line, if any)
## tests/test_game_data.gd runs the same check, so CI runs it on every pull request.
extends SceneTree

const SpriteArt := preload("res://ui/play/sprite_art.gd")
const SpriteMotion := preload("res://ui/play/sprite_motion.gd")
const Glide := preload("res://ui/play/glide.gd")
const BattleFx := preload("res://ui/play/battle_fx.gd")
const BattleMoves := preload("res://ui/play/battle_moves.gd")
const HitFx := preload("res://ui/play/hit_fx.gd")
const SceneryArt := preload("res://ui/play/scenery_art.gd")
const GraphicsSettings := preload("res://ui/play/graphics_settings.gd")
const WorldInput := preload("res://ui/play/world_input.gd")
const Sound := preload("res://ui/play/sound.gd")
const Rumble := preload("res://ui/play/rumble.gd")
const PaneKit := preload("res://ui/play/pane_kit.gd")
const MenuKit := preload("res://ui/play/menu_kit.gd")
const UiSkin := preload("res://ui/play/ui_skin.gd")
const ItemIcon := preload("res://ui/play/item_icon.gd")
const RadialMenu := preload("res://ui/play/radial_menu.gd")
const ActionSlot := preload("res://ui/play/action_slot.gd")
const BattleSpeed := preload("res://ui/play/battle_speed.gd")
const AllyOrders := preload("res://ui/play/ally_orders.gd")
const World3DView := preload("res://ui/play/world3d_view.gd")
const World3DDungeon := preload("res://ui/play/world3d_dungeon.gd")
const World3DMine := preload("res://ui/play/world3d_mine.gd")
const WorldMap3D := preload("res://ui/play/world_map3d.gd")
const BattleStage3D := preload("res://ui/play/battle_stage3d.gd")
const Backdrop3D := preload("res://ui/play/backdrop3d.gd")
const CODE := ["res://core/game/"]


func _init() -> void:
	var found := problems()
	for p in found:
		print(p)
	print("%d data problem%s" % [found.size(), "" if found.size() == 1 else "s"])
	quit(1 if found.size() > 0 else 0)


## Set by GameMods when it checks a set of mods (in the game or tools/mod_check.gd): the text catalog's scan of the
## source code is left out (an exported game has no source to read, and a mod's new lines are asked for by its data).
static var for_mods := false


## Every problem in the data with the mods in play, as GameMods asks before a set of mods is played.
static func mod_problems() -> Array:
	for_mods = true
	var out := problems()
	for_mods = false
	return out


## Every problem in the data, each starting with the part it belongs to.
static func problems() -> Array:
	GameData.load_all()
	var out: Array = []
	_parse(out)
	for pair in [["rounds", GameRound.validate()], ["ages", GameAges.validate()], ["feats", GameFeats.validate()],
			["events", GameEvents.validate()], ["skills", GameSkills.validate()], ["diseases", GameDisease.validate()],
			["combat", GameCombat.validate()], ["skill trees", GameSkillTree.validate()], ["sprites", SpriteArt.validate()], ["titles", GameTitles.validate()], ["achievements", GameAchievements.validate()], ["factions", GameFactions.validate()], ["heirlooms", GameHeirlooms.validate()], ["world events", GameWorldEvents.validate()], ["hard mode", GameHardMode.validate()],
			["scenery", SceneryArt.validate()], ["own moves", GameSignature.validate()], ["minds", GameFoeMind.validate()], ["creatures' life", GameBeastLife.validate()], ["land houses", LandHouseArt.validate()], ["shops", GameShops.validate()], ["farmland", GameFarmland.validate()], ["who inherits", GameHeirship.validate()], ["festivals", GameFestival.validate()], ["festival art", FestivalArt.validate()], ["treasures", GameRelics.validate()], ["dungeon floors", GameDungeonFloors.validate()], ["far dungeons", GameFarDungeons.validate()], ["world legends", GameWorldLegends.validate()], ["far life", GameFarLife.validate()], ["underworld", GameUnderworld.validate()], ["underworld land", GameUnderLand.validate()], ["underworld life", GameUnderLife.validate()], ["underworld folk", GameUnderFolk.validate()], ["underworld annex", GameUnderAnnex.validate()], ["underworld ways cut later", GameUnderCut.validate()], ["underworld heat", GameUnderHeat.validate()], ["underworld errands", GameUnderTales.validate()], ["underworld art", UnderArt.validate()], ["underworld digging", GameUnderDig.validate()], ["underworld mounts", GameUnderMount.validate()], ["trials", GameTrials.validate()], ["enchanting", GameEnchant.validate()], ["casting", GameCasting.validate()], ["field spells", GameFieldSpells.validate()], ["battle events", _event_list()], ["birth", GameBirth.validate()], ["finding", GameFinding.validate()], ["ranch", GameRanch.validate()], ["breeding rules", GameBreeding.validate()], ["realms", GameRealms.validate()], ["creature allies", GameCreatureAllies.validate()], ["raised dead", GameRaiseDead.validate()], ["undead welcome", GameUndeadWelcome.validate()], ["sea life", GameSeaLife.validate()], ["dead walk", GameDeadWalk.validate()], ["subclasses", GameSubclass.validate()], ["farm", GameFarm.validate()], ["raids", GameRaids.validate()], ["materials", GameMaterials.validate()], ["loot", GameLoot.validate()], ["carry", GameCarry.validate()], ["craft", GameCraft.validate()], ["mining", GameMine.validate()], ["mines and caves", GameDelve.validate()], ["worldgen", GameWorldGen.validate()], ["far places", GameFarPlaces.validate()], ["far travel", GameFarTravel.validate()], ["map windows", GameMapWindow.validate()], ["relief", GameRelief.validate()], ["towns", GameTown.validate()], ["buildings", BuildingArt.validate()], ["spawn", GameSpawn.validate()], ["wilds", GameWilds.validate()], ["wilds trade", GameWildsTrade.validate()], ["wilds loot", GameWildsLoot.validate()], ["behaviour", GameBehaviour.validate()], ["pathing", GamePath.validate()], ["graphics", GraphicsSettings.validate()], ["world input", WorldInput.validate()], ["camera", GameCamera.validate()], ["locales", GameLocale.validate()], ["spaces", GameSpaces.validate()], ["people", GamePeople.validate()], ["forage", GameForage.validate()], ["woods", GameWoods.validate()], ["world map", GameWorldMap.validate()], ["gates", GameGates.validate()], ["error reports", GameReport.validate()], ["companions in the world", GameCompanions.validate()], ["building", GameBuild.validate()], ["rooms", GameRooms.validate()], ["far_folk", GameFarFolk.validate()], ["tile view", TileView.validate()], ["open world crowd", GameSandbox.validate()], ["animation", SpriteMotion.validate()], ["battle effects", BattleFx.validate()], ["battle moves", BattleMoves.validate()], ["elites", GameVariety.validate()], ["ground and light", GroundArt.validate()], ["seasons and shadows", SeasonLook.validate()], ["reveal", GameReveal.validate()], ["villagers", GameVillagers.validate()], ["day cycle", GameDay.validate()], ["night life", GameNightLife.validate()], ["weather effects", GameWeatherFx.validate()], ["sight", GameSight.validate()], ["sound", Sound.validate()], ["rumble", Rumble.validate()], ["panes", PaneKit.validate()], ["skin", UiSkin.validate()], ["item icons", ItemIcon.validate()], ["panel ring", RadialMenu.validate()], ["action bar", ActionSlot.validate()], ["text", [] if for_mods else _text()], ["walking feel", Glide.validate()], ["2.5D world view", World3DView.validate()], ["2.5D dungeons", World3DDungeon.validate()], ["2.5D mines", World3DMine.validate()], ["2.5D world map", WorldMap3D.validate()], ["2.5D battle stage", BattleStage3D.validate()], ["2.5D backdrops", Backdrop3D.validate()], ["hit effects", HitFx.validate()], ["menus", MenuKit.validate()], ["goals", GameGoal.validate()], ["notices", GameNotices.validate()], ["people's quests", GameNpcQuests.validate()], ["roads", GameRoads.validate()], ["camp", GameCamp.validate()], ["traffic", GameTraffic.validate()], ["fishing", GameFishing.validate()], ["mounts", GameMount.validate()], ["family hall", GameHall.validate()], ["map view", GameMapView.validate()], ["map pins", GameMapPins.validate()], ["gate trips", GameGateTrips.validate()], ["inventory", GameInventory.validate()], ["pad hints", GamePadHints.validate()], ["realm life", GameRealmLife.validate()], ["town life", GameTownLife.validate()], ["house goals", GameHouseGoals.validate()], ["letters", GameLetters.validate()], ["rivals", GameRivals.validate()], ["product", GameProduct.validate()], ["bloodline", GameBloodline.validate()], ["family drama", GameFamilyDrama.validate()], ["family at home", GameFamilyHome.validate()], ["life", GameLife.validate()], ["saga", GameSaga.validate()], ["surfaces", GameSurfaces.validate()], ["martial", GameMartial.validate()], ["frontier", GameFrontier.validate()], ["beasts", GameBeasts.validate()], ["estate", GameEstate.validate()], ["council", GameCouncil.validate()], ["lessons", GameLessons.validate()], ["rules", GameRules.validate()], ["airships", GameAirship.validate()], ["boats", GameBoat.validate()], ["balance ranges", ranges()], ["wild fights", GameWildsFights.validate()], ["travel", GameTravel.validate()], ["travel time", GameTravelTime.validate()], ["walks from the map", GameWalkTrip.validate()], ["talk", GameTalk.validate()], ["dungeon art", GameDungeonArt.validate()], ["legacy play", GameLegacyPlay.validate()], ["death", GameDeath.validate()], ["creative", GameCreative.validate()], ["walls", GameWalls.validate()], ["town alarms", GameTownAlarm.validate()], ["town memory", GameTownMemory.validate()], ["town plans", GameTownPlan.validate()], ["dungeons", GameDungeons.validate()], ["dungeon plans", GameDungeonPlan.validate()], ["reach", GameReach.validate()], ["levels", GameLevels.validate()], ["drops", GameDrops.validate()], ["dungeon loot", GameDungeonLoot.validate()], ["smoke", GameSmoke.validate()], ["sneaking", GameSneak.validate()], ["bags", GameBags.validate()], ["repair", GameRepair.validate()], ["dungeon entrances", DungeonEntranceArt.validate()], ["gates art", GateArt.validate()], ["wall art", WallArt.validate()], ["ally orders", AllyOrders.validate()], ["battle speed", BattleSpeed.validate()], ["gear wear", GameWear.validate()], ["gems", GameGems.validate()], ["companion jobs", GameCompanionJobs.validate()], ["kingdom", GameKingdom.validate()], ["watch", GameWatch.validate()], ["works", GameWorks.validate()], ["league", GameLeague.validate()], ["crown", GameCrown.validate()], ["settlements", GameSettle.validate()], ["settlement people", GameSettleFolk.validate()]]:
		for p in pair[1]:
			out.append("%s: %s" % [pair[0], p])
	return out


## Numbers that cannot be right: a value that is not a number at all (NaN, infinity), and the balance values, creature
## and class stats, item prices and weights, feat and spell costs, status lengths and chances that fall outside what
## the game can play (a negative price, a creature with no HP, a chance of 2). Reads the data as the mods patch it.
## `rows` is a list of tables and `field` a key of each; a missing field is the business of its own system's check.
static func ranges() -> Array:
	GameData.load_all()
	var out: Array = []
	_finite(GameData.balance, "balance", out)
	for rel in _data_files("res://data/"):
		_finite(GameData.read(rel), rel.trim_prefix("res://data/"), out)
	var bal: Dictionary = GameData.balance
	for k in bal:
		if typeof(bal[k]) in [TYPE_INT, TYPE_FLOAT]:
			_in(out, "balance " + str(k), bal[k], 0.0, INF)
			var name := str(k)
			if name.contains("chance") or name.contains("frac") or name.ends_with("_pct"):
				_in(out, "balance " + name, bal[k], 0.0, 1.0)
	for k in ["min_lifespan", "max_lifespan", "xp_base", "xp_exponent", "save_slots", "potion_heal_pct", "mate_candidate_count", "child_count_min", "child_count_max", "elder_fraction", "party_max_size"]:
		if bal.has(k):
			_in(out, "balance " + k, bal[k], 0.0, INF, true)
	for pair in [["min_lifespan", "max_lifespan"], ["fate_min", "fate_max"], ["child_count_min", "child_count_max"]]:
		if bal.has(pair[0]) and bal.has(pair[1]) and _num(bal[pair[0]]) and _num(bal[pair[1]]) and float(bal[pair[0]]) > float(bal[pair[1]]):
			out.append("balance %s (%s) is more than %s (%s)" % [pair[0], bal[pair[0]], pair[1], bal[pair[1]]])
	for k in bal.get("years_per_action", {}):
		_in(out, "balance years_per_action %s" % k, bal["years_per_action"][k], 0.0, INF, true)
	for k in bal.get("hunt_rewards", {}):
		var h: Dictionary = bal["hunt_rewards"][k]
		for f in ["scale", "reward", "min", "max", "level_min", "level_max"]:
			if h.has(f):
				_in(out, "balance hunt_rewards %s %s" % [k, f], h[f], 0.0, INF, true)
		if h.has("elite_chance"):
			_in(out, "balance hunt_rewards %s elite_chance" % k, h["elite_chance"], 0.0, 1.0)
	for c in GameData.creatures:
		var w := "creature %s" % c.get("id", "?")
		_in(out, w + " hp", c.get("hp", 1), 0.0, INF, true)
		for f in ["atk", "defense", "agi", "xp", "gold"]:
			if c.has(f):
				_in(out, "%s %s" % [w, f], c[f], 0.0, INF)
		for f in ["min_gen", "max_gen"]:
			if c.has(f):
				_in(out, "%s %s" % [w, f], c[f], 1.0, INF)
		if c.has("min_gen") and c.has("max_gen") and _num(c["min_gen"]) and _num(c["max_gen"]) and float(c["min_gen"]) > float(c["max_gen"]):
			out.append("%s: min_gen %s is after max_gen %s" % [w, c["min_gen"], c["max_gen"]])
		for st in c.get("inflicts", []):
			_in(out, w + " inflicts chance", st.get("chance", 0.0), 0.0, 1.0)
			_in(out, w + " inflicts turns", st.get("turns", 1), 1.0, INF)
	for id in GameData.classes:
		var cl: Dictionary = GameData.classes[id]
		_in(out, "class %s base hp" % id, cl.get("base", {}).get("hp", 1), 0.0, INF, true)
		for group in ["base", "growth"]:
			for stat in cl.get(group, {}):
				_in(out, "class %s %s %s" % [id, group, stat], cl[group][stat], 0.0, INF)
		for sk in cl.get("skills", []):
			_ability_range(out, "class %s skill %s" % [id, sk.get("id", "?")], sk)
	for iid in GameData.items:
		var it: Dictionary = GameData.items[iid]
		var w := "item %s" % it.get("id", "?")
		for f in ["price", "weight"]:
			if it.has(f):
				_in(out, "%s %s" % [w, f], it[f], 0.0, INF)
		for f in ["tier", "stack"]:
			if it.has(f):
				_in(out, "%s %s" % [w, f], it[f], 1.0, INF)
	for f in GameData.feats.get("feats", []):
		_ability_range(out, "feat %s" % f.get("id", "?"), f)
	var spells: Variant = GameData.read("res://data/spells/spells.json")
	if typeof(spells) == TYPE_DICTIONARY:
		for sp in spells.get("spells", []):
			_ability_range(out, "spell %s" % sp.get("id", "?"), sp)
	var statuses: Variant = GameData.read("res://data/combat/statuses.json")
	if typeof(statuses) == TYPE_DICTIONARY:
		for st in statuses.get("statuses", []):
			var w := "status %s" % st.get("id", "?")
			if st.has("default_turns"):
				_in(out, w + " default_turns", st["default_turns"], 1.0, INF)
			if st.has("default_potency"):
				_in(out, w + " default_potency", st["default_potency"], 0.0, INF)
	var ages: Variant = GameData.read("res://data/ages/ages.json")
	if typeof(ages) == TYPE_DICTIONARY:
		for k in ages.get("settings", {}):
			_in(out, "ages " + str(k), ages["settings"][k], 0.0, INF, k in ["max_generations", "age_length"])
	return out


## The cost-like numbers an ability (a feat, spell or class skill) carries.
static func _ability_range(out: Array, what: String, a: Dictionary) -> void:
	for f in ["mp", "cost", "cooldown", "mult", "pierce", "drain", "crit_bonus", "hp_cost", "pct_max_hp"]:
		if a.has(f) and typeof(a[f]) != TYPE_DICTIONARY:
			_in(out, "%s %s" % [what, f], a[f], 0.0, INF)
	for f in ["pierce", "drain", "pct_max_hp"]:
		if a.has(f):
			_in(out, "%s %s" % [what, f], a[f], 0.0, 1.0)
	if a.has("hits"):
		_in(out, what + " hits", a["hits"], 1.0, INF)
	if a.has("level"):
		_in(out, what + " level", a["level"], 1.0, INF)


static func _num(v: Variant) -> bool:
	return typeof(v) in [TYPE_INT, TYPE_FLOAT]


## `v` is a finite number from `lo` to `hi` (above `lo`, when `above`).
static func _in(out: Array, what: String, v: Variant, lo: float, hi: float, above := false) -> void:
	if not _num(v):
		out.append("%s must be a number, not %s" % [what, str(v)])
		return
	var f := float(v)
	if is_nan(f) or is_inf(f):
		out.append("%s is not a finite number" % what)
	elif f < lo or f > hi or (above and f <= lo):
		out.append("%s is %s, outside what it can be (%s%s to %s)" % [what, str(v), "above " if above else "", str(lo), str(hi)])


## Every number anywhere in `v` is finite.
static func _finite(v: Variant, where: String, out: Array, depth := 0) -> void:
	if depth > 12:
		return
	match typeof(v):
		TYPE_FLOAT:
			if is_nan(v) or is_inf(v):
				out.append("%s holds a number that is not finite" % where)
		TYPE_DICTIONARY:
			for k in v:
				_finite(v[k], "%s.%s" % [where, k], out, depth + 1)
		TYPE_ARRAY:
			for i in (v as Array).size():
				_finite(v[i], "%s[%d]" % [where, i], out, depth + 1)


static func _data_files(root: String) -> Array:
	var out: Array = []
	for sub in DirAccess.get_directories_at(root):
		out.append_array(_data_files(root + sub + "/"))
	for f in DirAccess.get_files_at(root):
		if f.ends_with(".json"):
			out.append(root + f)
	return out


## Every .json under data/ is read and parsed.
static func _parse(out: Array) -> void:
	var todo: Array = ["res://data/"]
	while not todo.is_empty():
		var dir: String = todo.pop_back()
		for sub in DirAccess.get_directories_at(dir):
			todo.append(dir + sub + "/")
		for f in DirAccess.get_files_at(dir):
			if not f.ends_with(".json"):
				continue
			var text := FileAccess.get_file_as_string(dir + f)
			if text == "" or JSON.parse_string(text) == null:
				out.append("json: %s%s does not parse" % [dir, f])


static func _event_list() -> Array:
	var out: Array = []
	var spec := GameEventSpec.spec()
	if spec.is_empty():
		return ["the list is empty or unreadable"]
	for t in spec:
		var s: Dictionary = spec[t]
		if str(s.get("about", "")) == "":
			out.append("'%s' says nothing about itself" % t)
		for group in ["fields", "optional"]:
			for k in s.get(group, {}):
				if str(s[group][k]) not in ["int", "number", "bool", "string", "ints"]:
					out.append("'%s'.%s has the unknown kind '%s'" % [t, k, s[group][k]])
		for k in s.get("optional", {}):
			if s.get("fields", {}).has(k):
				out.append("'%s'.%s is both required and optional" % [t, k])
	return out


## The text catalogs: every key the code asks for exists in its catalog (battle through GameMessages.line, life
## through GameMessages.text("life", key, vars)), every key is asked for, and every line is text.
## The text between an open bracket at `at` and its matching close, string literals kept whole.
static func _arguments(src: String, at: int) -> String:
	var depth := 0
	var quoted := false
	for j in range(at, src.length()):
		var ch := src[j]
		if ch == "\"":
			quoted = not quoted
		elif not quoted:
			if ch == "(":
				depth += 1
			elif ch == ")":
				if depth == 0:
					return src.substr(at, j - at)
				depth -= 1
	return src.substr(at, mini(200, src.length() - at))


static func _text() -> Array:
	var out: Array = []
	var catalogs := {"battle": GameData.messages.get("lines", {}), "life": GameData.life.get("lines", {})}
	for c in catalogs:
		if catalogs[c].is_empty():
			return ["the %s catalog is empty or unreadable" % c]
	var literal := RegEx.create_from_string("\"(\\w+)\"")
	var brackets := RegEx.create_from_string("\\[[^\\]]*\\]")
	var used := {"battle": {}, "life": {}}
	for dir in CODE:
		for f in DirAccess.get_files_at(dir):
			if not f.ends_with(".gd"):
				continue
			var src := FileAccess.get_file_as_string(dir + f)
			for call in ["GameMessages.line(", "GameMessages.text("]:
				var at := 0
				while true:
					var i := src.find(call, at)
					if i < 0:
						break
					at = i + 1
					var eol := src.find("\n", i)
					var snippet := src.substr(i, eol - i if eol > 0 else src.length() - i)
					# the key is the first string literal (a conditional key has two); for text() the catalog comes first.
					# The arguments end at the call's closing bracket, and the vars (a dictionary) are not part of them.
					var head := _arguments(src, i + call.length())
					var at_vars := head.find("{")
					if at_vars >= 0:
						head = head.substr(0, at_vars)
					# a key is never inside brackets (an index such as o["potions"] or an array)
					head = brackets.sub(head, "", true)
					var names: Array = []
					for m in literal.search_all(head):
						names.append(m.get_string(1))
					var catalog := "battle"
					if call == "GameMessages.text(":
						catalog = str(names.pop_front()) if not names.is_empty() else ""
					if names.is_empty() or not catalogs.has(catalog):
						out.append("%s%s asks for a message by a key it does not spell out, or in a catalog the game does not have: %s" % [dir, f, snippet.strip_edges()])
						continue
					for k in names:
						used[catalog][k] = true
						if not catalogs[catalog].has(k):
							out.append("%s%s asks for the message '%s', which the %s catalog does not have" % [dir, f, k, catalog])
	for c in catalogs:
		for k in catalogs[c]:
			if not used[c].has(k):
				out.append("the message '%s' is in the %s catalog but nothing asks for it" % [k, c])
			if typeof(catalogs[c][k]) != TYPE_STRING or str(catalogs[c][k]).strip_edges() == "":
				out.append("the message '%s' is not text" % k)
	return out
