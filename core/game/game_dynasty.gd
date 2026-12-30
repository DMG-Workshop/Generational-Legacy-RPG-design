## The whole dynasty simulation: one living heir, the lineage behind them, legacy echoes,
## heirlooms, fate. All rules live here; the UI only calls methods and renders results.
class_name GameDynasty
extends RefCounted

static var save_path: String = "user://dynasty_save.json"
const JOURNAL_SAVED := 120   # journal lines a save keeps; the Chronicle shows the same span

const TRAIN_STAT := 1.5             # what a training adds to the stat trained
var seed_value: int = 0
var world_gen: int = 0          # how the home map is made (GameWorldGen.use_world): 0 the authored map, as in every save before it; new games get GameWorldGen.WORLD_GEN; saved only when above 0
var traffic_gen: int = 0            # the open world's road traffic rules (GameTraffic.GEN: the house's built roads are walked quicker, its caravans can be rescued): 0 in saves from before; saved only when above 0
var family_gen: int = 0             # the family's newer rules (GameKin.FAMILY_GEN says what each brings): 0 in saves from before; saved only when above 0
var far_gen: int = 0                # how the far land is made (GameFarLand, GameWorldGen.use_far): 0 as in every save before it; new games get GameFarLand.CURRENT (broader continents, land bridges); saved only when above 0
var gear_gen: int = 0               # whether the house's gear wears (GameWear.GEAR_GEN): 0 in saves from before, whose gear stays in full condition; saved only when above 0
var town_gen: int = 0               # how the towns are laid out (GameTownPlan): 0 the authored towns (saves from before), 1 the first plans per seed, 2 the plans of new games since, 3 (GameTownPlan.CURRENT) those plans and walkable far roads (GameFarPlaces.ROADS_GEN); saved only when above 0
var kingdom_gen: int = 0            # the rules of the house's kingdom (GameKingdom.CURRENT): written with its first town, never by a new game; saved only when above 0
var rng := RandomNumberGenerator.new()
var dynasty_name: String = ""
var gen: int = 1
var heir: GameHeir
var state: String = "life"     # "life", "succession", or "ended" once the last generation's heir dies
var history: Array = []         # the founder and the latest dead heirs in full; older ones live in `ages`
var echoes: Array = []          # [{kind,key,text,strength,gen}]
var heirlooms: Array = []       # [{name, boss, gen}]
var clock_carry: float = 0.0    # years the world clock has been fed but not yet lived through (see GameClock); saved only when above 0
var world_seconds: float = 0.0  # seconds the world clock has run, the day follows from it (see GameDay); saved only when above 0
var map_pin: Dictionary = {}    # the place or point the family has pinned on the world map: {place: id} or {x, z, name} (see GameTravel); saved only when set
var far_known: Array = []       # the far places the family has walked into or paid to chart: [{id, type, name, x, z, v, arch?}] (see GameFarTravel); saved only once there is one
var map_pins: Array = []        # the family's own named pins on the world map: [{id, x, z, name, note}] (see GameMapPins); saved only once there is one
var boat: Dictionary = {}       # the family's boat: {kind, name, aboard} once one is bought or built (see GameBoat); saved only when owned
var ferry: Array = []           # the ferry landings (town ids) the family has sailed on from, the last where it goes back to (see GameBoat); saved only once there is one
var airship: Dictionary = {}    # the family's airship: {kind, name, moored: town id} once one is bought or built (see GameAirship); saved only when owned
var house_titles: Array = []    # ids of the house titles the dynasty has earned (see GameTitles); saved only once there is one
var achievements: Dictionary = {}   # milestones the house has reached, id -> {gen, year, heir} (see GameAchievements); saved only once there is one
var house_goals: Dictionary = {}    # the goal the house chases and the ones it has reached (see GameHouseGoals); saved only when not empty
var letters: Array = []             # letters from the dead, one per trigger (see GameLetters); saved only when not empty
var rival_log: Dictionary = {}      # meetings with the rival houses and notices won from them (see GameRivals); saved only when not empty
var hard: Dictionary = {}       # hard-mode options chosen at the founding (see GameHardMode); saved only when one is on
var creative: Dictionary = {}   # creative-mode switches chosen at the founding (see GameCreative); saved only when one is on
var world_event: Dictionary = {}    # the war, famine or golden age running now, or the rest after one (see GameWorldEvents); saved only when not empty
var trials: Dictionary = {}     # the family's trial state: quest steps done, legacy gains, the trial under way, tries and waits (see GameTrials); saved only when not empty
var homecoming: Dictionary = {}   # when the heir was last at home with their family (see GameFamilyHome.note); saved only when not empty
var smoke: Dictionary = {}      # the smoke pot's cloud now burning on the open world: {x, z, until (world_seconds)} (see GameSmoke); saved only while it burns
var field_spells: Dictionary = {}   # what the heir's spells still do on the way: a light, a ward on wild creatures, a lit fire (see GameFieldSpells); saved only while something lasts
var last_xp_line := ""          # the line a won fight of the open world left about its xp and band (runtime only; the sandbox's journal takes it)
var drops: Array = []           # loot lying on the open world's ground (see GameDrops); saved only while some lies
var house: Dictionary = {}      # the family house: track -> level bought (see GameHouse); the dynasty keeps it across heirs
var mods: Array = []            # the mods this house was last saved with, as GameMods.stamp() gives them ([] with none; never written then)
var saga: Dictionary = {}       # the advisor, last words, nemesis, quest, prophecy, towns, plague, war, office, god, Legacy Arts (see GameSaga, GameLife, GameArts); saved only when not empty
var world_legends: Dictionary = {}   # the legends of the wide world the family has heard of and slain (see GameWorldLegends); saved only when not empty
var festival: Dictionary = {}   # what the heir did at today's festival, the festivals the family has won and the word of the next (see GameFestival); saved only when not empty
var farmland: Dictionary = {}   # the farms of the towns the house owns, and the raids it drove off (see GameFarmland); saved only when not empty
var kingdom: Dictionary = {}    # the towns the house holds and those it courts (see GameKingdom); saved only when not empty
var far_at: String = ""         # where the heir is out in the far world: a far town of the house's, or GameKingdom.OUT (runtime only; see GameKingdom.note_at)
var bloodline: Dictionary = {}  # motto, crest, traditions, marriage ties, kin, hidden heirs, a regent, debts and oaths (see GameBloodline); saved only when not empty
var rivals: Array = []          # heirs passed over who hold a grudge, [{name, race_id, class_id, gen, grudge}] (see GameGrudges); saved only when not empty
var slain_bosses: Dictionary = {}
var pending_archetype: String = ""
var candidates: Array = []      # Array[GameHeir] during succession
var last_death: Dictionary = {}
var journal: Array = []
var battle: GameBattle = null
var next_id: int = 1
var killer_id: String = ""
var killer_info: Dictionary = {}   # the foe that struck the last heir down: {id, name, level, con}; not saved (the death summary reads it when it is there)
var total_hunts: int = 0
var roster: Array = []          # eggs and young the family keeps (see GameRoster); saved only when not empty
var undead: Array = []          # the dead a necromancer raised to serve the house, [{id, species, name, until, auto?}] (see GameRaiseDead); saved only when not empty
var undead_along: bool = false  # the heir is on the open world off the ground of the town that turned the dead away, so they are with the heir (runtime only; see GameDeadWalk.note)
var raise_offer: Array = []     # the slain foes of the last won fight a necromancer heir may raise (runtime only; see GameRaiseDead.offer)
var mine: Dictionary = {}       # the ground dug at each site, its strain and its gateways (see GameMine); saved only when not empty
var under: Dictionary = {}      # the underworld: where the heir stands in it, what of it is seen, found, killed and gathered, its errands (see GameUnderworld); saved only when not empty
var damage: Dictionary = {}     # damaged built pieces, {"x,y,z": level} (see GameRepair); saved only when not empty
var built: Dictionary = {}      # the pieces the family has built, {"x,y,z": kind} (see GameBuild); saved only when not empty
var shop_sold: Dictionary = {}  # what the family has bought off the shelves this season, {"place|shop": {period: "year|season", keys: [..]}} (see GameShops.sold_out); saved only when set
var gates: Dictionary = {}      # the waygates: runes learned, slots repaired (gate:slot -> world year), gates found, guards posted (see GameGates); saved only when set
var wilds: Dictionary = {}      # the landmarks of the wilds found and used, {found: [ids], used: {id: {gen, n}}} (see GameWildsSites); saved only when set
var fishing: Dictionary = {}    # the angler's record book {caught: {fish item: {n, best}}, points} (see GameFishing); saved only once something is caught
var fishing_casts := 0          # casts made this run, for the keyed dice (never saved)
var sandbox_at: Dictionary = {} # where the heir last stood in the open world, {x, z, gen, place} (see GameSandbox); saved only when set
var felled: Dictionary = {}     # trees cut down, {"x,z": world year} (see GameWoods: a stump, then a sapling, then the tree again); saved only when not empty
var timber: Dictionary = {}     # the wood each built piece was paid in when it was not its listed one, {"x,y,z": material} (see GameWoods.pay); saved only when not empty
var gathered: Dictionary = {}   # nodes companions have gathered, {"x,z": world year} (see GameCompanions); saved only when not empty
var delve_gen: int = 0          # how this world's dungeon floors and caves are laid out (GameDungeonPlan.CURRENT for a new game, 0 for saves from before: the authored floor plans and the old caves); saved only when above 0
var dungeon_marks: Dictionary = {}   # what the heir has opened, sprung, used or killed in the dungeons, {"kind:place:key": world year} (see GameDungeons); saved only when not empty
var noticed_traps: Dictionary = {}   # the traps seen on this dungeon visit, {"place:id": true} (GameDungeons.notice); runtime, never saved
var raid_end: Dictionary = {}      # runtime only: how the last raid left to the home's defence came out ({kind, held}; GameRaids.defend), for the open world to show
var beast_finds: Dictionary = {}   # runtime only: what creatures that fell to each other have left today {day, n} (GameBeastLife)
var town_alarm: Dictionary = {}    # runtime only: the guards and people of a town whom a hostile creature has stirred, and what they will say of it (GameTownAlarm)
var wicket: Dictionary = {}    # the town whose watch lets the family through its shut gates tonight: {place, at} (GameWalls.note_wicket)
var town_memory: Dictionary = {}   # what the people of the towns remember of the family's deeds, {town: [deed]} (GameTownMemory); saved only when not empty
var town_met: Dictionary = {}      # runtime only: the creature of a town's alarm the heir is fighting, and who was there (GameTownMemory.met)
var town_left: Dictionary = {}     # runtime only: the same of one they ran from, until the day is over (GameTownMemory.beaten)
var walked := false                # runtime only: the heir is or has been in the open world since the game was loaded (GameSandbox.start)
var last_result: String = ""    # runtime only: how the last battle ended (victory, fled, defeat), for the sandbox
var stores: Dictionary = {}     # materials and essences the family has gathered, and how many pieces it has made (see GameCraft); saved only when not empty
var world: GameWorld
var rule_state: Dictionary = {}   # what mod rules remember: {once: [rule ids]} (see GameRules); saved as "rules" only once a once-rule fired
var flags: Dictionary = {}      # story flags set by quests and events (flag -> generation set); never cleared
var quests := GameQuests.new()
var party := GameParty.new()
var pending_event: Dictionary = {}   # an event waiting for the player's choice (see GameEvents)
var shop_state: Dictionary = {}      # owned by GameItems: temple services used by the living heir
var blessing: Dictionary = {}        # a spell a shop laid on the party for the next fight, {spell, fights, years, year, gen, level} (see GameCasting); saved only when set
var casts_used: Dictionary = {}      # the days a shop has cast each spell, {"place|shop|service": "year|day"} (see GameCasting); saved only when set
var ages := GameAges.new()           # per-Age summaries of older heirs, and the saga's greatest
var auto_battle: bool = false        # the player's choice: hunts fight themselves (see GameTactics.auto_turn)
var loot: Dictionary = {}            # the dead of the last victory, until searched or left (see GamePlague)
var auto_party: Dictionary = {}      # the player's Auto switches for party command rounds: {heir?, companion_default?} (see GameRound)
var command_round: GameRound = null  # the battle's command round, made on first use (see battle_round)


static func new_game(p_seed: int, founder_name: String, class_id: String, bloodline_id: String, race_id: String = "human", p_sex: String = GameSex.MALE, p_subclass: String = "", p_hard: Dictionary = {}, p_creative: Dictionary = {}) -> GameDynasty:
	GameData.load_all()
	GameSettle.let_go()   # (what another family raised does not stand in this one's world)
	var d := GameDynasty.new()
	d.seed_value = p_seed
	d.rng.seed = p_seed
	d.world_gen = GameWorldGen.WORLD_GEN   # (a new game's home map is laid out from its seed; old saves keep the authored one)
	d.far_gen = GameFarLand.CURRENT   # (and its far land has broader continents and land bridges; old saves keep theirs)
	GameWorldGen.sync(d)
	d.town_gen = GameTownPlan.CURRENT   # a new game lays its towns out from its seed
	d.family_gen = GameKin.FAMILY_GEN
	d.traffic_gen = GameTraffic.GEN
	d.gear_gen = GameWear.GEAR_GEN
	GameTownPlan.use(p_seed, d.town_gen)
	var h := GameHeir.new()
	h.id = d._take_id()
	h.name = founder_name if founder_name != "" else GameInheritance.random_name(d.rng)
	h.surname = GameData.names["surnames"][d.rng.randi() % GameData.names["surnames"].size()]
	d.dynasty_name = h.surname
	h.class_id = class_id
	h.race_id = race_id
	h.sex = p_sex if GameSex.valid(p_sex) else GameSex.MALE
	h.traits = [bloodline_id]
	GameSubclass.found(h, p_subclass)   # none unless one was chosen at the founding
	var others := GameData.traits_in(["bloodline"]).filter(func(t): return t != bloodline_id)
	h.dormant = [others[d.rng.randi() % others.size()]]
	d.world = GameWorld.create(d.rng)
	d._setup_new_heir(h)
	h.gold = int(GameData.bal("founder_gold"))
	d.heir = h
	d._say(GameMessages.text("life", "dynasty_begins", {"dynasty": d.dynasty_name, "heir": h.name, "race": h.race()["name"], "cls": h.cls()["name"]}))
	d._coming_of_age()
	if not p_hard.is_empty():   # hard-mode options are chosen here or never (choices the rules refuse found a plain house)
		GameHardMode.found(d, p_hard)
	if not p_creative.is_empty():   # creative switches likewise, here or never (refused beside hard mode: see GameCreative.found)
		GameCreative.found(d, p_creative)
	d.delve_gen = GameDungeonPlan.CURRENT   # a new world's dungeons and caves are laid out by its seed
	GameDungeonPlan.use_world(d)
	return d


func _take_id() -> int:
	next_id += 1
	return next_id - 1


func _say(text: String) -> void:
	journal.append(text)
	if journal.size() > 300:
		journal = journal.slice(journal.size() - 300)


func _setup_new_heir(h: GameHeir) -> void:
	h.gen = gen
	h.age = h.adult_age()
	h.hazard_age = h.age
	h.level = 1
	h.xp = 0
	h.spells = []
	h.spell_news = []
	h.learn_spells()
	GameFeats.start(h)
	GameSkillTree.start(h)
	h.training = {"str": 0.0, "mag": 0.0, "agi": 0.0, "vit": 0.0}
	h.milestones_done = []
	h.battles_won = 0
	h.clean_streak = 0
	h.kills = {}
	h.children = []
	h.spouse = null
	h.family_founded = false
	h.extra_life_used = false
	h.potions = int(GameData.bal("start_potions"))
	h.heirloom_bonus = heirloom_bonus()
	h.lifespan = h.compute_lifespan()
	h.full_heal()


# ---------------------------------------------------------------- echoes / heirlooms

func heirloom_bonus() -> float:
	return GameHeirlooms.total_bonus(self)   # each heirloom's base and its levels (item 18); with no levels, exactly count times heirloom_bonus


func echo_total(kind: String, key: String = "") -> float:
	var t := 0.0
	for e in echoes:
		if e["kind"] == kind and (key == "" or e["key"] == key):
			t += float(e["strength"])
	return t


func slayer_map() -> Dictionary:
	var m := {}
	for e in echoes:
		if e["kind"] == "slayer":
			m[e["key"]] = float(m.get(e["key"], 0.0)) + float(e["strength"])
	return m


func _add_echo(kind: String, key: String, text: String, strength: float) -> void:
	for e in echoes:
		if e["kind"] == kind and e["key"] == key:
			e["strength"] = snappedf(minf(1.0, float(e["strength"]) + strength), GameFate.STEP)  # echoes compound
			e["text"] = text
			e["gen"] = gen
			return
	echoes.append({"kind": kind, "key": key, "text": text, "strength": snappedf(strength, GameFate.STEP), "gen": gen})


func _decay_echoes() -> void:
	var decay := float(GameData.bal("echo_decay"))
	for e in echoes:
		e["strength"] = snappedf(float(e["strength"]) * decay, GameFate.STEP)
	echoes = echoes.filter(func(e): return float(e["strength"]) >= float(GameData.bal("echo_min_strength")))


func describe_echo(e: Dictionary) -> String:
	var pct := int(round(float(e["strength"]) * 100.0))
	match e["kind"]:
		"slayer":
			return GameMessages.text("life", "echo_damage_vs", {"text": e["text"], "pct": int(pct), "foe": _creature_name(e["key"])})
		"glory":
			return GameMessages.text("life", "echo_gold", {"text": e["text"], "pct": int(pct)})
		"infamy":
			return GameMessages.text("life", "echo_shop", {"text": e["text"], "pct": int(pct)})
	return e["text"]


func _creature_name(id: String) -> String:
	for c in GameData.creatures:
		if c["id"] == id:
			return c["name"]
	return id


# ---------------------------------------------------------------- traits & fate

func _add_trait(h: GameHeir, id: String) -> bool:
	if id in h.traits:
		return false
	h.traits.append(id)
	h.dormant.erase(id)
	h.lifespan = h.compute_lifespan()
	return true


## "A bad omen at Coming of Age: you lose 40 gold and are Cursed." - with no gold, the loss is left out.
func _setback_text(what: String, label: String, loss: int, extra: String) -> String:
	if loss > 0 and extra != "":
		return GameMessages.text("life", "setback_loss_extra", {"what": what, "label": label, "loss": GameText.num(loss), "extra": extra})
	if loss > 0:
		return GameMessages.text("life", "setback_loss", {"what": what, "label": label, "loss": GameText.num(loss)})
	if extra != "":
		return GameMessages.text("life", "setback_extra", {"what": what, "label": label, "extra": extra})
	return GameMessages.text("life", "setback_none", {"what": what, "label": label})


## The name of a setback's severity, as the fate line shows it.
func _severity_text(sev: String) -> String:
	match sev:
		"minor":
			return GameMessages.text("life", "sev_minor")
		"moderate":
			return GameMessages.text("life", "sev_moderate")
		"major":
			return GameMessages.text("life", "sev_major")
		"critical":
			return GameMessages.text("life", "sev_critical")
	return sev


## How a death's cause reads in the message; a cause the catalog does not name is shown as it is.
func _cause_text(cause: String) -> String:
	if cause == "slain in battle":
		return GameMessages.text("life", "cause_slain")
	return cause


func _check_milestone(milestone: String) -> void:
	if milestone in heir.milestones_done:
		return
	heir.milestones_done.append(milestone)
	var label: String = GameFate.milestone_label(milestone)
	if not GameFate.roll_failure(heir.fate_value, rng):
		_say(GameMessages.text("life", "milestone_passed", {"label": label}))
		return
	var sev := GameFate.roll_severity(heir.fate_value, rng)
	var msgs: Array = []
	match sev:
		"minor":
			var loss := int(float(heir.gold) * 0.2)
			heir.gold -= loss
			msgs.append(_setback_text(GameMessages.text("life", "what_minor"), label, loss, ""))
		"moderate":
			var loss := int(float(heir.gold) * 0.4)
			heir.gold -= loss
			if rng.randf() < float(GameData.bal("moderate_curse_chance")):
				_add_trait(heir, "cursed")
				msgs.append(_setback_text(GameMessages.text("life", "what_omen"), label, loss, GameMessages.text("life", "omen_cursed")))
			else:
				msgs.append(_setback_text(GameMessages.text("life", "what_omen"), label, loss, ""))
		"major":
			var loss := int(float(heir.gold) * 0.7)
			heir.gold -= loss
			var curse := ""
			if rng.randf() < float(GameData.bal("major_curse_chance")):
				curse = _random_new_curse(heir)
			msgs.append(_setback_text(GameMessages.text("life", "what_major"), label, loss, GameMessages.text("life", "gain_trait", {"trait": GameData.trait_name(curse)}) if curse != "" else ""))
			_add_echo("infamy", "major", GameMessages.text("life", "echo_whispered", {"name": heir.name}), 0.3)
		"critical":
			var curse := _random_new_curse(heir)
			_add_trait(heir, "scarred")
			var had_gold := heir.gold > 0
			heir.gold = int(float(heir.gold) * 0.2)
			heir.age += 5.0
			heir.hp = 1
			var hurt: Array = [GameMessages.text("life", "hurt_gravely"), GameMessages.text("life", "hurt_age")]
			if had_gold:
				hurt.append(GameMessages.text("life", "hurt_wealth"))
			if curse != "":
				hurt.append(GameMessages.text("life", "gain_trait", {"trait": GameData.trait_name(curse)}))
			msgs.append(GameMessages.text("life", "disaster", {"label": label, "hurt": GameMessages.text("life", "list_comma").join(hurt.slice(0, -1)), "last": hurt[-1]}))
			_add_echo("infamy", "critical", GameMessages.text("life", "echo_ruin", {"name": heir.name}), 0.5)
	pending_archetype = GameFate.roll_archetype(rng)
	msgs.append(GameMessages.text("life", "fate_next", {"sev": _severity_text(sev), "archetype": GameFate.archetype_name(pending_archetype)}))
	for m in msgs:
		_say(m)
	heir.hp = clampi(heir.hp, 1, heir.max_hp())


func _random_new_curse(h: GameHeir) -> String:
	var pool := GameData.traits_in(["curse"]).filter(func(t): return t not in h.traits)
	if pool.is_empty():
		return ""
	var id: String = pool[rng.randi() % pool.size()]
	_add_trait(h, id)
	return id


func _coming_of_age() -> void:
	heir.fate_value = GameFate.roll_fate_value(rng, heir.fate_modifier_total())
	_say(GameMessages.text("life", "comes_of_age", {"name": heir.name, "fate": int(int(round(heir.fate_value * 100.0)))}))
	_check_milestone("coming_of_age")


# ---------------------------------------------------------------- actions

func years_for(action: String) -> int:
	if action == "event":   # a fight an event led to; exploring already took its year
		return int(GameData.bal("event_fight_years"))
	if action == "map_fight":   # a fight on the open world's map (`map_fight`): the walk there already ran on the clock
		return int(GameData.bal("map_fight_years"))
	return int(GameData.bal("years_per_action").get(action, 3))


func potion_price() -> int:
	var p := float(GameData.bal("potion_cost")) * GameData.enemy_scale(gen) * (1.0 + echo_total("infamy")) * (1.0 - GameItems.persuasion(self)) * GameWorldEvents.mult(self, "price_mult")
	return maxi(1, int(round(p)))


## The generation within the current Age (1..age_length): what every content window is read against.
func era_gen() -> int:
	return GameAges.era_of(gen)


func age_number() -> int:
	return GameAges.age_of(gen)


## Every heir who has died, kept in full or folded into an Age summary.
func ancestor_count() -> int:
	return history.size() + ages.folded_heirs()


## Legends stirring in this generation (not yet slain this Age), wherever their lair is. Those of the wide world (`far`, GameWorldLegends) are
## not among them: they are met only out in the open world.
func stirring_legends() -> Array:
	var era := era_gen()
	return GameData.creatures.filter(func(c): return c.get("boss", false) and not c.get("far", false) and c["min_gen"] <= era and era <= c["max_gen"] and not slain_bosses.has(c["id"]))


## The legend that can be challenged here: it must be stirring and this must be its lair.
func available_boss() -> Dictionary:
	for c in stirring_legends():
		if c.get("lair", world.location) == world.location:
			return c
	return {}


# ---------------------------------------------------------------- flags, items, events

func set_flag(flag: String, out: Variant = null) -> void:
	if not flags.has(flag):
		flags[flag] = gen
		quests.on_flag(self, flag, out)


func give_item(id: String) -> String:
	heir.inventory.append(id)
	return GameMessages.text("life", "received_item", {"name": heir.name, "item": GameItems.item_def(id).get("name", id)})


func has_pending_event() -> bool:
	return not pending_event.is_empty()


func explore() -> Array:
	return GameEvents.explore(self)


func resolve_event(choice: int) -> Array:
	return GameEvents.resolve(self, choice)


# ---------------------------------------------------------------- travel & maps

func travel(to: String) -> Array:
	var link: Dictionary = {}
	for r in world.roads(world.location, flags):
		if r["to"] == to:
			link = r
	if link.is_empty():
		return [GameMessages.text("life", "no_open_road", {"here": world.here()["name"], "there": GameWorld.place(to).get("name", to)})]
	var years := GameFrontier.travel_years(self, world.location, to, world.travel_years(link))   # the house's own road or chart (only once it has any)
	var dest: Dictionary = GameWorld.place(to)
	var msgs: Array = []
	var slow := "" if float(world.weather().get("travel", 1.0)) <= 1.0 else GameMessages.text("life", "slowed", {"weather": world.weather()["name"].to_lower()})
	var first := to not in world.visited
	world.visit(to)
	msgs.append(GameMessages.text("life", "travels", {"name": heir.name, "dest": dest["name"], "span": _span_text(years), "slow": slow}))
	if first:
		msgs.append(GameMessages.text("life", "no_one_walked", {"house": dynasty_name, "dest": dest["name"], "description": dest.get("description", "")}))
	GameErrands.on_road(self)   # a traveller who goes along may be set on (nothing with none)
	quests.on_arrive(self, to, msgs)
	msgs = _pass_years(years, msgs)
	if state == "life":
		GameUndeadWelcome.on_arrive(self, to, msgs)   # a town's guards turn the dead away or ask a toll (nothing for a house with none)
		if quests.active.is_empty() or not GameErrands.road_fight(self, msgs):
			msgs.append_array(GameEvents.on_arrive(self, to))
	GameRules.fire(self, "arrive", msgs)   # a mod's rules on arriving (nothing at all with none)
	return msgs


func map_price(m: Dictionary) -> int:
	return maxi(1, int(round(float(m["price"]) * GameData.enemy_scale(gen))))


func buy_map(map_id: String) -> String:
	for m in world.maps_for_sale():
		if m["id"] == map_id:
			var price := map_price(m)
			if heir.gold < price:
				return GameMessages.text("life", "not_enough_gold", {"needed": GameText.num(price)})
			heir.gold -= price
			var n := world.chart(m["reveals"])
			return GameMessages.text("life", "bought_map", {"item": m["name"], "price": GameText.num(price), "places": GameMessages.text("life", "places_one" if n == 1 else "places_many", {"n": int(n)})})
	return GameMessages.text("life", "map_not_sold")


static func _span_text(years: float) -> String:
	var seasons := int(round(years * 4.0))
	if seasons < 4:
		return GameMessages.text("life", "seasons_one" if seasons == 1 else "seasons_many", {"n": int(seasons)})
	return GameMessages.text("life", "years_fmt", {"years": ("%.1f" % [years])})


func can_found_family() -> bool:
	return not heir.family_founded and (heir.age >= heir.family_min_age() or GameCreative.ageless(self))   # a heir whose time stands still never reaches the age


func can_retire() -> bool:
	return heir.family_founded or heir.age >= heir.midlife_age()


## Dresses the heir (by -1) or a companion (their place in the party) in a shirt colour from
## data/art/shirts.json; "" gives back the one picked for them. Only the look changes: nothing is rolled.
func set_shirt(by: int, shirt_id: String) -> void:
	if by < 0:
		heir.shirt = shirt_id
	elif by < party.members.size():
		if shirt_id == "":
			party.members[by].erase("shirt")
		else:
			party.members[by]["shirt"] = shirt_id


## The shirt colour chosen for the heir (by -1) or a companion; "" when none is.
func shirt_of(by: int) -> String:
	if by < 0:
		return heir.shirt
	if by < party.members.size():
		var v = party.members[by].get("shirt", "")
		return str(v) if typeof(v) == TYPE_STRING else ""
	return ""


func buy_potion() -> String:
	var price := potion_price()
	if heir.gold < price:
		return GameMessages.text("life", "not_enough_gold", {"needed": GameText.num(price)})
	heir.gold -= price
	heir.potions += 1
	return GameMessages.text("life", "bought_potion", {"price": GameText.num(price)})


func rest() -> Array:
	return rest_for(float(years_for("rest")))


## Rests for `years` (the text game's rest is a year): the heir is healed, the party rests, a sickness may be caught or
## cured, and that much time passes. A bedroom the family built (GameBuild room types) rests for less.
func rest_for(years: float) -> Array:
	years = _sane_years(years)
	heir.full_heal()
	party.rest(self)
	var msgs: Array = [GameMessages.text("life", "rests", {"name": heir.name})]
	GameDisease.on_rest(self, msgs)
	msgs = _pass_years(years, msgs)
	heir.downtime = state == "life"   # until the next action that takes time (see GameFeats)
	return msgs


func work() -> Array:
	var amount := float(GameData.bal("work_gold")) * GameData.enemy_scale(gen) * rng.randf_range(0.8, 1.2)
	amount *= 1.0 + heir.trait_total("work_gold") + heir.trait_total("theft") * 0.5 + echo_total("glory")
	amount *= GameWorldEvents.mult(self, "work_gold_mult")
	amount *= GameSubclass.perk(heir, "work_mult")
	var g := maxi(1, int(round(amount)))
	heir.gold += g
	return _finish_time("work", [GameMessages.text("life", "works_odd_jobs", {"name": heir.name, "gold": GameText.num(g)})])


## The experience an ordinary training brings the heir now.
func train_xp() -> float:
	return float(GameData.bal("train_xp")) * GameData.xp_level_scale(heir.level) * GameHouse.train_xp_mult(self) * GameFactions.town_mult(self, "train") * GameSubclass.perk(heir, "train_mult")


func train(stat: String) -> Array:
	heir.training[stat] += TRAIN_STAT
	var msgs: Array = [GameMessages.text("life", "trains", {"name": heir.name, "stat": stat.to_upper()})]
	var lv := heir.gain_xp(int(round(train_xp())))
	if lv > 0:
		msgs.append(GameMessages.text("life", "level_up_now", {"level": GameText.num(heir.level)}))
	return _finish_time("train", msgs)


## The mates the heir can marry: opposite-sex candidates, drawn from their own seeded dice (not the main
## dice), so looking at them changes nothing. Ids are placeholders until one is chosen.
func mate_candidates() -> Array:
	var r := RandomNumberGenerator.new()
	r.seed = hash([seed_value, heir.id, gen, "mates"])
	var out: Array = []
	for i in int(GameData.bal("mate_candidate_count")):
		out.append(_make_mate(r, -(i + 1)))
	return out


func _make_mate(r: RandomNumberGenerator, id: int) -> GameHeir:
	var sp := GameHeir.new()
	sp.id = id
	sp.sex = GameSex.opposite(heir.sex)   # mates are always the opposite sex
	sp.name = GameInheritance.random_name(r)
	sp.surname = GameData.names["surnames"][r.randi() % GameData.names["surnames"].size()]
	var class_ids := GameData.starting_ids(GameData.classes)
	sp.class_id = class_ids[r.randi() % class_ids.size()]
	var race_ids := GameData.starting_ids(GameData.races)
	sp.race_id = heir.race_id if r.randf() < float(GameData.bal("spouse_same_race_chance")) else race_ids[r.randi() % race_ids.size()]
	var pool := GameData.traits_in(["bloodline", "blessing"]).filter(func(t): return t not in heir.traits)
	if r.randf() < float(GameData.bal("spouse_trait_chance")) and not pool.is_empty():
		sp.traits.append(pool[r.randi() % pool.size()])
	if r.randf() < float(GameData.bal("spouse_trait_chance")) * 0.4 and not pool.is_empty():
		sp.dormant.append(pool[r.randi() % pool.size()])
	sp.lifespan = sp.compute_lifespan()
	return sp


## Founds the family. `mate` picks one of mate_candidates(); -1 keeps the old random spouse.
func found_family(mate: int = -1) -> Array:
	var msgs: Array = []
	if not can_found_family():
		return [GameMessages.text("life", "cannot_found")]
	var mates := mate_candidates()
	var sp: GameHeir
	if mate >= 0 and mate < mates.size():
		sp = mates[mate]
		sp.id = _take_id()
	else:
		sp = GameHeir.new()
		sp.id = _take_id()
		sp.sex = GameSex.opposite(heir.sex)   # mates are always the opposite sex
		sp.name = GameInheritance.random_name(rng)
		sp.surname = GameData.names["surnames"][rng.randi() % GameData.names["surnames"].size()]
		var class_ids := GameData.starting_ids(GameData.classes)
		sp.class_id = class_ids[rng.randi() % class_ids.size()]
		var race_ids := GameData.starting_ids(GameData.races)
		sp.race_id = heir.race_id if rng.randf() < float(GameData.bal("spouse_same_race_chance")) else race_ids[rng.randi() % race_ids.size()]
		var pool := GameData.traits_in(["bloodline", "blessing"]).filter(func(t): return t not in heir.traits)
		if rng.randf() < float(GameData.bal("spouse_trait_chance")) and not pool.is_empty():
			sp.traits.append(pool[rng.randi() % pool.size()])
		if rng.randf() < float(GameData.bal("spouse_trait_chance")) * 0.4 and not pool.is_empty():
			sp.dormant.append(pool[rng.randi() % pool.size()])
		sp.lifespan = sp.compute_lifespan()
	heir.spouse = sp
	var counts: Array = heir.race().get("children", [GameData.bal("child_count_min"), GameData.bal("child_count_max")])
	var n := rng.randi_range(int(counts[0]), int(counts[1]))
	for i in n:
		var res := GameInheritance.inherit([heir, sp], rng)
		var c := GameHeir.new()
		c.id = _take_id()
		c.sex = GameSex.roll(seed_value, c.id)
		c.name = GameInheritance.random_name(rng)
		c.surname = dynasty_name
		c.race_id = _child_race(heir.race_id, sp.race_id)
		c.class_id = _child_class(heir.class_id, sp.class_id)
		c.traits = res["traits"]
		c.dormant = res["dormant"]
		var elder := GameKin.born_twin_of(self, heir, c) if family_gen > 0 else null
		if elder != null:   # twins share their blood: the younger takes the elder's (the same dice are rolled either way)
			c.traits = elder.traits.duplicate()
			c.dormant = elder.dormant.duplicate()
		c.parent_names = [heir.name, sp.name]
		c.fate_value = GameFate.roll_fate_value(rng, c.fate_modifier_total())
		c.lifespan = c.compute_lifespan()
		heir.children.append(c)
		if elder == null:
			for ev in res["events"]:
				msgs.append(GameMessages.text("life", "child_event", {"name": c.name, "event": ev}))
		else:
			msgs.append(GameBloodline.text("twin_born", {"name": c.name, "twin": elder.name}))
		msgs.append_array(GameDisease.on_birth(self, c))
	heir.family_founded = true
	msgs.push_front(GameMessages.text("life", "marries", {"heir": heir.name, "spouse": sp.name, "race": sp.race()["name"], "cls": sp.cls()["name"], "children": GameMessages.text("life", "child_born_one" if n == 1 else "children_born", {"n": int(n)})}))
	_say(msgs[0])
	for i in range(1, msgs.size()):
		_say(msgs[i])
	_check_milestone("family_founded")
	return _finish_time("family", [])


## Parents of two different classes may raise a hybrid; otherwise a child usually follows a parent.
func _child_class(parent_class: String, other_class: String) -> String:
	var hybrid := GameData.hybrid_of(GameData.classes, parent_class, other_class)
	if hybrid != "" and rng.randf() < float(GameData.bal("hybrid_class_chance")):
		return hybrid
	var r := rng.randf()
	if r < 0.55:
		return parent_class
	if other_class != "" and r < 0.8:
		return other_class
	var ids := GameData.starting_ids(GameData.classes)
	return ids[rng.randi() % ids.size()]


func _child_race(a: String, b: String) -> String:
	if a == b:
		return a
	var hybrid := GameData.hybrid_of(GameData.races, a, b)
	if hybrid != "" and rng.randf() < float(GameData.bal("hybrid_race_chance")):
		return hybrid
	return a if rng.randf() < 0.5 else b


## The battle's party command round (see GameRound), made when first asked for and dropped with the
## battle. Autopilots never ask for it.
func battle_round() -> GameRound:
	if battle == null:
		return null
	if command_round == null or command_round.b != battle:
		command_round = GameRound.open(battle, auto_party, party)
	return command_round


## Starts a hunt battle. kind: "hunt" or "hunt_hard".
## `tricks` (a hunt the player starts on a screen, never the autopilot or a replay): the foes have their own moves (GameSignature).
func start_hunt(kind: String, tricks: bool = false) -> GameBattle:
	var cfg: Dictionary = GameData.bal("hunt_rewards")[kind]
	# Each place breeds its own monsters; if none of them roam in this era, anything in the era will do (GameSpawn.hunt_pool).
	var pool := GameSpawn.hunt_pool(era_gen(), world.here().get("biomes", []))
	var danger := float(world.here().get("danger", 1.0))
	var n := rng.randi_range(int(cfg["min"]), int(cfg["max"]))
	var pack := GameCombat.roll_pack(self, kind, pool)   # sometimes a pack of weaker foes instead
	if not pack.is_empty():
		n = int(pack["size"])
	var foes: Array = []
	for i in n:
		# Monsters come in around the heir's level: usually a fair fight, sometimes a dangerous one.
		var lv_mult := rng.randf_range(float(cfg["level_min"]), float(cfg["level_max"])) * danger
		var elite := rng.randf() < float(cfg["elite_chance"]) * float(pack.get("elite", 1.0))
		if elite:
			lv_mult *= float(GameData.bal("elite_level_mult"))
		var kin: Dictionary = pack["creature"] if not pack.is_empty() else pool[rng.randi() % pool.size()]
		var foe := _make_enemy(kin, float(cfg["scale"]) * float(pack.get("power", 1.0)), float(cfg["reward"]) * float(pack.get("reward", 1.0)), maxi(1, int(round(float(heir.level) * lv_mult))))
		if elite:
			foe["name"] = GameMessages.text("life", "elite_name", {"name": foe["name"]})
		foes.append(foe)
	var fight := _begin_battle(foes, kind)
	if tricks:
		GameSignature.dress_hunt(self, fight)
	return fight


## Starts a fight with particular wild creatures that have caught the heir in the open world (GameSandbox): the hunt's
## rules (levels round the heir's, the hunt's scale and reward) for exactly these creatures, by id. Returns null when
## nothing known was given. Draws from the dynasty's dice like any hunt; the autopilot never calls it.
## `variety_keys` (one per creature: what it stands for, its tile or its place and room) turns on the open world's variety for
## this fight (GameVariety: elites, attack patterns), rolled on keyed hashes of the seed and never the dynasty's dice.
func start_encounter(ids: Array, place_id: String = "", level_mult: float = 1.0, levels: Array = [], variety_keys: Array = []) -> GameBattle:
	var cfg: Dictionary = GameData.bal("hunt_rewards")["hunt"]
	var danger := float((GameWorld.place(place_id) if place_id != "" else world.here()).get("danger", 1.0))
	var foes: Array = []
	for n in ids.size():
		var id = ids[n]
		var kin: Dictionary = {}
		for c in GameData.creatures:
			if c["id"] == id:
				kin = c
		if kin.is_empty():
			continue
		var lv_mult := rng.randf_range(float(cfg["level_min"]), float(cfg["level_max"])) * danger * level_mult
		var level := maxi(1, int(round(float(heir.level) * lv_mult)))
		var own := n < levels.size() and int(levels[n]) > 0   # the open world's creature has a level of its own (GameLevels)
		if own:
			level = int(levels[n])
		var foe := _make_enemy(kin, float(cfg["scale"]), float(cfg["reward"]), level)
		if own:
			GameLevels.dress(foe, heir.level)
		foes.append(foe)
	if foes.is_empty():
		return null
	if not variety_keys.is_empty():
		GameVariety.dress(self, foes, variety_keys)
	var fight := _begin_battle(foes, "hunt")
	fight.variety = not variety_keys.is_empty()
	GameSurfaces.on_start(fight)   # an open-world fight on wet, frozen, burning or hallowed ground (nothing for any other)
	return fight


## A wild creature built as a foe of `level` by the hunt's rules, or {} when the id is not a creature: no dice. What a guard
## companion fights (GameCompanions.duel).
func foe_for(creature_id: String, level: int) -> Dictionary:
	var cfg: Dictionary = GameData.bal("hunt_rewards")["hunt"]
	for c in GameData.creatures:
		if c["id"] == creature_id:
			return _make_enemy(c, float(cfg["scale"]), float(cfg["reward"]), maxi(1, level))
	return {}


## Starts the fight with a particular stirring legend in its own lair (the sandbox's dungeons), wherever the family's place is.
## Null when it is not stirring. Draws no dice, like start_legend.
## With `variety` (the open world's dungeon) the legend takes up its phases (GameVariety); without, it fights as it always did.
func start_legend_at(boss_id: String, variety: bool = false) -> GameBattle:
	for c in stirring_legends() + GameWorldLegends.awake(self):
		if str(c["id"]) == boss_id:
			var foe := _make_enemy(c, 1.0, 1.0, int(c.get("min_level", 1)))
			if variety:
				GameVariety.dress_boss(self, foe)
			var fight := _begin_battle([foe], "legend")
			fight.variety = variety
			return fight
	return null


## Starts the fight with a champion of the open world (a minor or lesser legend: GameWorldLegends) at `level`: an ordinary creature in all but its
## strength, which is its rank's. Null for no such creature. Draws no dice.
func start_champion(creature_id: String, level: int, lair: Dictionary) -> GameBattle:
	var c := GameCombat.creature_def(creature_id)
	if c.is_empty():
		return null
	var foe := _make_enemy(GameWorldLegends.champion_def(c, str(lair["rank"])), 1.0, 1.0, maxi(1, level))
	GameWorldLegends.dress(self, foe, lair)
	var fight := _begin_battle([foe] + GameFarDungeons.arm(self, foe, lair), "hunt")   # (the guardian of a far dungeon: harder, and not alone)
	fight.variety = true
	return fight


## `tricks`: as in start_hunt. The legend has the move that is its own; its phases stay the cunning legends' of the saga.
func start_legend(tricks: bool = false) -> GameBattle:
	var boss := available_boss()
	if boss.is_empty():
		return null
	if typeof(saga.get("cunning")) == TYPE_BOOL and saga["cunning"]:   # cunning legends: phases and tells (GameMartial, GameVariety)
		return start_legend_at(str(boss["id"]), true)
	var fight := _begin_battle([_make_enemy(boss, 1.0, 1.0, int(boss.get("min_level", 1)))], "legend")
	if tricks:
		GameSignature.dress_hunt(self, fight)
	return fight


var battle_kind: String = ""

## Whether the fight now on is one on the open world's map (GameSandbox marks it with `mark_map_fight` when it starts one): a won or lost map
## fight passes balance.json `map_fight_years` instead of its kind's years. Kept with a fight in progress in the save (`to_save`), else runtime.
var map_fight := false

## Runtime only, never saved: where the heir falls back to if they get away from the fight a creature in the open world began
## (GameSandbox._contact): {x, z}. Kept while that fight is fled from, dropped for any other end of it.
var sandbox_escape: Dictionary = {}


func _begin_battle(foes: Array, kind: String) -> GameBattle:
	loot = {}
	raise_offer = []
	GameCreative.sync(self)   # an unkillable heir of a creative house (nothing for any other house)
	if kind != "legend":
		GamePlague.mark_infected(self, foes)
	battle = GameBattle.new(heir, foes, rng)
	battle.slayer_bonus = slayer_map()
	battle.weather = world.weather().get("combat", {})
	battle.biomes = world.here().get("biomes", [])
	battle.add_allies(party.battle_allies(self) + GameCreatureAllies.battle_units(self) + GameRaiseDead.battle_units(self))   # kept creatures sent along come after the companions, raised dead after them (none: as before)
	battle.open_with_breath()
	GameCasting.on_battle(self, battle)   # a blessing a shop laid on the party is applied (none: nothing happens)
	GameMartial.on_battle(self, battle, kind)   # a formation, an ambush on a scouted hunt (only for a house that chose them)
	battle_kind = kind
	map_fight = false
	_say(GameMessages.text("life", "battle_begins", {"foes": GameMessages.text("life", "list_comma").join(foes.map(func(e): return e["name"]))}))
	return battle


## Starts a fight of the heir alone against one foe already made (GameHeirship: a duel to yielding). No dice.
func begin_duel(foe: Dictionary) -> GameBattle:
	loot = {}
	raise_offer = []
	GameCreative.sync(self)
	battle = GameBattle.new(heir, [foe], rng)
	battle.weather = world.weather().get("combat", {})
	battle.biomes = world.here().get("biomes", [])
	battle.open_with_breath()
	battle_kind = "event"
	map_fight = false
	return battle


## Enemies are built at `level`: hunts match the heir's level, legends have a fixed one.
func _make_enemy(c: Dictionary, power: float, reward: float, level: int) -> Dictionary:
	var s := GameData.enemy_scale(gen) * power * GameData.enemy_level_scale(level)
	var hp := maxi(1, int(round(float(c["hp"]) * s)))
	return {
		"id": c["id"], "name": c["name"], "level": level, "hp": hp, "max_hp": hp,
		"atk": float(c["atk"]) * s, "def": float(c["defense"]) * s, "agi": c["agi"],
		"color": c["color"], "element": c.get("element", ""), "tags": c.get("tags", []), "boss": c.get("boss", false),
		"xp": int(round(float(c["xp"]) * reward * GameData.xp_level_scale(level))),
		"gold": int(round(float(c["gold"]) * GameData.enemy_scale(gen) * reward)),
		"heirloom": c.get("heirloom", ""), "bonus": c.get("bonus", 0.0),
	}


## Apply the outcome of a finished battle. Returns messages to show.
func finish_battle() -> Array:
	var b := battle
	battle = null
	command_round = null
	var msgs: Array = []
	if b == null:
		return msgs
	var on_map := map_fight
	last_result = str(b.result)
	if b.result == "victory":
		GameHeirship.yields(b)   # (kin who yielded in a duel are no kill; nothing at all for any other fight)
	if b.result != "fled":
		sandbox_escape = {}   # only a fight that was fled from sends the heir back clear of it
	var party_msgs := party.after_battle(self, b)
	party_msgs.append_array(GamePlague.after_battle(self, b))
	match b.result:
		"victory":
			var xp := 0
			var gold := 0
			var quest_msgs: Array = []
			var heirloom_gold := GameHeirlooms.effect(self, "hunt_gold")   # what the house held before this fight: a legend's own heirloom helps from the next
			var heirloom_xp := GameHeirlooms.effect(self, "hunt_xp")
			for e in b.enemies:
				if bool(e.get("fled", false)):
					continue   # a foe that ran off is no kill and pays nothing
				xp += int(e["xp"])
				gold += int(e["gold"])
				heir.kills[e["id"]] = int(heir.kills.get(e["id"], 0)) + 1
				quests.on_kill(self, e["id"], quest_msgs)
				if e["boss"] and not slain_bosses.has(e["id"]):
					slain_bosses[e["id"]] = gen
					# A legend risen again in a later Age leaves no second copy of its heirloom.
					if heirlooms.any(func(x): return x["name"] == e["heirloom"]):
						msgs.append(GameAges.text("heirloom_held", {"heirloom": e["heirloom"], "house": dynasty_name}))
					elif e["heirloom"] != "":
						heirlooms.append({"name": e["heirloom"], "boss": e["name"], "gen": gen})
						heir.heirloom_bonus = heirloom_bonus()
						msgs.append(GameMessages.text("life", "heirloom_claimed", {"heirloom": e["heirloom"], "pct": int(int(float(GameData.bal("heirloom_bonus")) * 100.0))}))
					_add_echo("slayer", e["id"], GameMessages.text("life", "echo_slew", {"name": heir.name, "foe": e["name"]}), 0.25)
					msgs.append(GameMessages.text("life", "legend_slain", {"name": heir.name, "foe": e["name"]}))
			gold = int(round(float(gold) * (1.0 + heir.trait_total("luck") + heir.trait_total("theft") * 0.3 + echo_total("glory")) * GameWorldEvents.mult(self, "hunt_gold_mult") * (1.0 + heirloom_gold) * GameSubclass.perk(heir, "hunt_gold_mult")))
			var xp_mult := GameWorldEvents.mult(self, "hunt_xp_mult") * (1.0 + heirloom_xp) * GameSubclass.perk(heir, "hunt_xp_mult")
			if xp_mult != 1.0:
				xp = int(round(float(xp) * xp_mult))
			heir.gold += gold
			heir.battles_won += 1
			# A win that left the heir barely scratched adds to the clean run; a costly one ends it.
			if float(heir.hp) >= float(GameData.bal("bot_hard_hunt")["clean_hp_frac"]) * float(heir.max_hp()):
				heir.clean_streak += 1
			else:
				heir.clean_streak = 0
			total_hunts += 1
			msgs.append(GameMessages.text("life", "victory", {"xp": GameText.num(xp), "gold": GameText.num(gold)}))
			last_xp_line = ""
			var cons: Array = []   # the bands of the foes a fight of the open world beat (explicit levels only: hunts have none)
			for e in b.enemies:
				if e.has("con") and not bool(e.get("fled", false)) and GameLevels.band_name(str(e["con"])) not in cons:
					cons.append(GameLevels.band_name(str(e["con"])))
			if not cons.is_empty():
				last_xp_line = GameMessages.text("life", "xp_con", {"xp": GameText.num(xp), "band": GameMessages.text("life", "list_comma").join(cons)})
				msgs.append(last_xp_line)
			if heir.gain_xp(xp) > 0:
				msgs.append(GameMessages.text("life", "level_up_named", {"name": heir.name, "level": GameText.num(heir.level)}))
			msgs.append_array(quest_msgs)
			msgs.append_array(party_msgs)
			for m in msgs:
				_say(m)
			_check_milestone("first_quest")
			msgs.append_array(_finish_time(_fight_time_kind(), []))
			if state == "life":
				loot = GamePlague.offer(self, b)
				raise_offer = GameRaiseDead.offer(self, b)   # a necromancer heir may raise one of the slain (nothing for any other heir; no dice)
		"fled":
			heir.clean_streak = 0
			msgs.append(GameMessages.text("life", "flees", {"name": heir.name}))
			msgs.append_array(party_msgs)
			for m in msgs:
				_say(m)
			msgs.append_array(_finish_time("rest", []))
		"defeat":
			heir.clean_streak = 0
			killer_id = ""
			killer_info = {}
			for e in b.enemies:
				if e["hp"] > 0:
					killer_id = e["id"]
					killer_info = {"id": str(e["id"]), "name": str(e.get("name", "")), "level": int(e.get("level", 0)), "con": str(e.get("con", ""))}
					break
			if GameHeirship.spares(b):   # a fight to yielding: the heir is hurt, never killed or robbed here (GameHeirship.after_fight tells the rest)
				GameHeirship.spare(self)
				msgs.append_array(party_msgs)
				for m in msgs:
					_say(m)
				msgs.append_array(_finish_time(_fight_time_kind(), []))
			elif heir.trait_total("extra_life") > 0.0 and not heir.extra_life_used:
				heir.extra_life_used = true
				heir.hp = heir.max_hp()
				msgs.append(GameMessages.text("life", "death_refuses", {"name": heir.name}))
				msgs.append_array(party_msgs)
				for m in msgs:
					_say(m)
				msgs.append_array(_finish_time(_fight_time_kind(), []))
			elif rng.randf() < float(GameData.bal("death_chance_on_defeat")):
				msgs.append(GameMessages.text("life", "slain_in_battle", {"name": heir.name}))
				msgs.append_array(party_msgs)
				for m in msgs:
					_say(m)
				msgs.append_array(_die("slain in battle"))
			else:
				var loss := int(float(heir.gold) * float(GameData.bal("defeat_gold_loss")))
				heir.gold -= loss
				heir.hp = 1
				heir.mp = 0
				heir.age += float(GameData.bal("defeat_years"))
				msgs.append(GameMessages.text("life", "dragged", {"name": heir.name, "loss": GameText.num(loss)}))
				msgs.append_array(party_msgs)
				for m in msgs:
					_say(m)
				msgs.append_array(_finish_time(_fight_time_kind(), []))
		_:
			msgs.append_array(party_msgs)
			for m in msgs:
				_say(m)
	if not b.allies.is_empty():   # a kept creature that fell rests from now, once the fight's own years have passed (nothing with none)
		for m in GameCreatureAllies.after_battle(self, b):
			_say(m)
			msgs.append(m)
		for m in GameRaiseDead.after_battle(self, b):   # a raised servant knocked down is destroyed for good
			_say(m)
			msgs.append(m)
	GameFamilyDrama.after_fight(self, str(b.result), msgs)   # a rival house's riders met in the lane (nothing at all for any other fight)
	GameHeirship.after_fight(self, b, msgs)   # a duel over who inherits, or the swords kin have hired (nothing at all for any other fight)
	GameTownMemory.after_fight(self, str(b.result), msgs)   # a creature a town was afraid of (nothing at all for any other fight)
	GameKingdom.after_fight(self, str(b.result), msgs)   # a service to a town the house courts (nothing at all for any other fight)
	GameGems.prune(heir)   # the gems of gear that is gone (nothing with none)
	for m in GameWear.after_battle(self, str(b.result)):   # the weapon and armour worn in it wear a little (nothing in a save from before)
		_say(m)
		msgs.append(m)
	var errand_msgs: Array = []
	GameErrands.after_battle(self, str(b.result), battle_kind, on_map, errand_msgs)   # a traveller on the road, a captive (nothing with none)
	for m in errand_msgs:
		_say(m)
		msgs.append(m)
	msgs.append_array(GameTrials.settle_master(self))   # a win over the master of a trial under way wins the trial (nothing at all with none)
	if b.result == "victory" or b.result == "defeat":   # a mod's rules on a won or lost fight, while the heir lives (nothing at all with none)
		GameRules.fire(self, "battle_won" if b.result == "victory" else "battle_lost", msgs)
	return msgs


## What the years of the fight just ended are counted as: a map fight's own, else the fight's kind.
func _fight_time_kind() -> String:
	var mf := map_fight
	map_fight = false
	return "map_fight" if mf else battle_kind


## Marks the fight now on as one on the open world's map (its years are `map_fight_years`). The sandbox calls it on every fight it starts.
func mark_map_fight() -> void:
	if battle != null:
		map_fight = true


func _finish_time(action: String, msgs: Array) -> Array:
	return _pass_years(float(years_for(action)), msgs)


## The one way time passes: `years` go by for the heir, the party and the world. Actions reach it through
## _finish_time with whole years; the world clock (GameClock) reaches it with the spans real time adds up to.
func pass_time(years: float, msgs: Array = []) -> Array:
	return _pass_years(_sane_years(years), msgs)


## Years of time that may pass: never negative (time does not run back), never NaN or infinite.
static func _sane_years(years: float) -> float:
	return maxf(0.0, years) if is_finite(years) else 0.0


## Time passes for the heir and the world: ageing, milestones, weather, death of old age.
func _pass_years(years: float, msgs: Array) -> Array:
	loot = {}   # moving on leaves the dead unsearched
	raise_offer = []   # and unraised
	for m in msgs:
		_say(m)
	if state != "life":
		return msgs
	if not heir.spell_news.is_empty():
		var learned := GameMessages.text("life", "learns_spell", {"name": heir.name, "spells": GameMessages.text("life", "list_and").join(heir.spell_news.map(func(id): return GameCombat.spell(id).get("name", id)))})
		heir.spell_news = []
		msgs.append(learned)
		_say(learned)
	GameSkills.on_years(self, msgs)
	GameFeats.on_years(self, msgs)
	GameSkillTree.on_years(self, msgs)
	var ageless: bool = GameCreative.ageless(self)   # a creative house whose time stands still (nothing changes for any other)
	if not ageless:
		heir.age += years
	world.advance(years, rng)
	GameWorldEvents.on_years(self, years, msgs)   # a war, a famine or a golden age may begin or end
	if not ageless:
		party.on_years(self, years, msgs)
	GameRanch.on_years(self, years, msgs)
	GameCompanionJobs.on_years(self, years, msgs)   # companions who mine, build or tend (nothing with none)
	GameRaiseDead.on_years(self, years, msgs)   # a raised body whose years are up crumbles (nothing with none)
	GameRivals.on_years(self, years)   # a rival house's feeling eases (nothing with none)
	GameRaids.on_years(self, years, msgs)   # a house with animals or a built house may be raided
	GameMount.sync(self)   # a horse grown old, unhappy or lost to a raid carries as it now is
	GameGrudges.on_years(self, years, msgs)   # a passed-over heir may make trouble (only once the player has passed one over)
	GameBloodline.on_years(self, years, msgs)   # kin, claimants, a regent, debts and avengers (only once the house has any)
	GameLife.on_years(self, years, msgs)   # strain eases, an ambition, the advisor (only once there is any)
	GameSaga.on_years(self, years, msgs)   # the nemesis, a theft, plague, war, office, the tithe (only once the saga has begun)
	GameBeasts.on_years(self, years, msgs)   # a familiar or studied creature gone from the roster is forgotten (only with a beasts state)
	GameMartial.on_years(self, years, msgs)   # a siege of a house built up (only once the saga has begun)
	GameFrontier.on_years(self, years, msgs)   # a flood, drought or wildfire; roads finished (only once the saga has begun)
	GameEstate.on_years(self, years, msgs)   # businesses, caravans, staff, gardens, the vault, prices (only once the estate is opened)
	GameErrands.on_years(self, msgs)   # an errand of the notice boards whose time has run out (nothing with none)
	GameFarmland.on_years(self, years, msgs)   # the farms the house owns pay (nothing with none)
	GameKingdom.on_years(self, years, msgs)   # the house's towns: dues, chests, order (nothing with none)
	GameRules.on_years(self, years, msgs)   # a mod's yearly rules (nothing at all with none)
	heir.mp = mini(heir.max_mp(), heir.mp + int(ceil(float(heir.max_mp()) * 0.1)))
	if heir.age >= heir.midlife_age():
		_check_milestone("midlife")
	if heir.age >= heir.lifespan * float(GameData.bal("elder_fraction")):
		_check_milestone("elder_years")
	if not town_memory.is_empty():
		GameTownMemory.prune(self)   # what has faded is let go
	if ageless:
		return msgs   # no sickness and no death roll: the line passes on only when the player passes the torch
	GameDisease.on_years(self, years, msgs)
	# Covers every year since the last roll, including years lost to defeats and disasters.
	var dies := rng.randf() < heir.old_age_death_chance(heir.hazard_age, heir.age)
	heir.hazard_age = heir.age
	if state == "life" and dies:
		var dm := _die("old age")
		for m in dm:
			msgs.append(m)
	return msgs


func retire() -> Array:
	if not can_retire():
		return [GameMessages.text("life", "too_soon_retire")]
	_say(GameMessages.text("life", "retires", {"name": heir.name}))
	return _die("old age")


# ---------------------------------------------------------------- death & succession

func _die(cause: String) -> Array:
	var msgs: Array = []
	loot = {}   # the dead of the last fight are the fallen heir's, not the next one's
	var rec := {
		"gen": gen, "name": heir.full_name(), "class_id": heir.class_id, "race_id": heir.race_id,
		"traits": heir.traits.map(func(t): return GameData.trait_name(t)),
		"level": heir.level, "age": int(heir.age), "cause": cause, "gold": heir.gold,
		"battles_won": heir.battles_won, "kills": heir.kills.duplicate(),
		"parents": heir.parent_names.duplicate(), "archetype": heir.archetype,
		"children": heir.children.map(func(c): return c.name),
		"spouse": heir.spouse.name if heir.spouse != null else "",
	}
	if not heir.titles.is_empty():   # the heir's titles go into their record; a personal title ends with them
		rec["titles"] = heir.titles.duplicate()
	if family_gen > 0:   # what the heir carried goes into the family's record (GameHall)
		var gear := GameHall.carried(heir)
		if not gear.is_empty():
			rec["gear"] = gear
	history.append(rec)
	ages.on_death(self, rec)
	GameBloodline.on_death(self, rec, msgs)   # the motto and an oath are judged (only once the house has any of it)
	GameLife.on_death(self, msgs)   # an ambition met at the end
	GameSaga.on_death(self, rec, msgs)   # a prophecy is judged (only once the saga has begun)
	if cause != "stepped down":   # stepping down (GameLife) is told by GameLife.step_down
		msgs.append(GameMessages.text("life", "dies_old_age", {"name": heir.name, "age": int(heir.age)}) if cause == "old age" else GameMessages.text("life", "dies_cause", {"name": heir.name, "cause": _cause_text(cause), "age": int(heir.age)}))
	if cause == "slain in battle":
		if killer_id != "":
			_add_echo("slayer", killer_id, GameMessages.text("life", "echo_fell", {"name": heir.name, "foe": _creature_name(killer_id)}), 0.15)
	elif heir.level >= glory_level(heir):
		var strength := 0.1 * float(heir.level) / glory_level(heir)
		_add_echo("glory", "life", GameMessages.text("life", "echo_celebrated", {"name": heir.name}), clampf(strength, 0.0, 0.2))
	var line_ends := GameHardMode.line_ends(self, cause)
	if gen >= GameHardMode.last_gen(self) or line_ends:
		last_death = rec
		GameAges.end_saga(self, msgs)
		if line_ends:
			msgs.append(GameHardMode.line_ends_text(self))
		for m in msgs:
			_say(m)
		return msgs
	var kids: Array = heir.children
	if kids.is_empty():
		var adoptees := _adoptees()
		if adoptees.is_empty():
			msgs.append(GameMessages.text("life", "no_children_cousins", {"name": heir.name}))
			kids = _cousins()
		else:
			msgs.append(GameMessages.text("life", "no_children_adopted", {"name": heir.name}))
			kids = adoptees
			if kids.size() < 2:
				kids.append_array(_cousins(2 - kids.size()))
	candidates = kids
	if GameBloodline.active(self):   # an accepted claimant stands among them (GameKin); never otherwise
		candidates = GameFamilyDrama.candidates(self, kids).duplicate()   # (one wed away or gone has given up their claim)
		GameKin.add_claimants(self, candidates)
	state = "succession"
	last_death = rec
	for m in msgs:
		_say(m)
	return msgs


## Level needed for a "celebrated life"; longer-lived heirs must reach higher.
func glory_level(h: GameHeir) -> float:
	var span_ratio := maxf(1.0, h.lifespan / float(GameData.bal("glory_reference_lifespan")))
	return float(GameData.bal("glory_min_level")) * pow(span_ratio, 0.7)


## Companions of the house who can be adopted as heirs when there are no children: in party order, up to
## adoption_max. Each keeps their own race and class and takes the dynasty name; traits pass with the same
## penalty as a cousin's. Nothing leaves the party until one of them is chosen (see choose_heir).
func _adoptees() -> Array:
	var out: Array = []
	for m in party.members:
		if out.size() >= int(GameData.bal("adoption_max")):
			break
		var def_c := GameParty.def(str(m["id"]))
		var res := GameInheritance.inherit([heir], rng, float(GameData.bal("adopted_inherit_penalty")))
		var c := GameHeir.new()
		c.id = _take_id()
		c.sex = GameSex.roll(seed_value, c.id)
		c.name = str(m["name"]).split(" ")[0]
		c.surname = dynasty_name
		c.race_id = str(def_c.get("race", heir.race_id))
		c.class_id = str(def_c.get("class", heir.class_id))
		c.traits = res["traits"]
		c.dormant = res["dormant"]
		c.companion_id = str(m["id"])
		c.parent_names = ["(companion %s)" % heir.name]
		c.fate_value = GameFate.roll_fate_value(rng, c.fate_modifier_total())
		c.lifespan = c.compute_lifespan()
		out.append(c)
	return out


func _cousins(count: int = 2) -> Array:
	var out: Array = []
	for i in count:
		var res := GameInheritance.inherit([heir], rng, float(GameData.bal("adopted_inherit_penalty")))
		var c := GameHeir.new()
		c.id = _take_id()
		c.sex = GameSex.roll(seed_value, c.id)
		c.name = GameInheritance.random_name(rng)
		c.surname = dynasty_name
		c.race_id = heir.race_id
		c.class_id = _child_class(heir.class_id, "")
		c.traits = res["traits"]
		c.dormant = res["dormant"]
		c.parent_names = ["(distant cousin of %s)" % heir.name]
		c.fate_value = GameFate.roll_fate_value(rng, c.fate_modifier_total())
		c.lifespan = c.compute_lifespan()
		out.append(c)
	return out


## Pick the next heir from `candidates`. Applies fate archetype, gold inheritance, echo decay.
func choose_heir(index: int) -> Array:
	var msgs: Array = []
	if state != "succession" or index < 0 or index >= candidates.size():
		return msgs
	var parent := heir
	var c: GameHeir = candidates[index]
	GameHeirship.before_heir(self, index)   # who will not accept the choice (nothing for a house without family drama)
	var realm := GameCrown.before_heir(self, index)   # the governors of a crowned house kneel, go, or hold a town back
	gen += 1
	if era_gen() == 1:
		GameAges.begin_age(self, msgs)
	_decay_echoes()
	c.archetype = pending_archetype
	c.archetype_bonus = {}
	if pending_archetype != "":
		var a: Dictionary = GameFate.ARCHETYPES[pending_archetype]
		c.archetype_bonus = a["bonus"].duplicate()
		msgs.append(GameMessages.text("life", "archetype_is", {"name": c.name, "a_archetype": GameText.a_an(GameFate.archetype_name(pending_archetype)), "desc": GameFate.archetype_desc(pending_archetype)}))
		if pending_archetype == "rebel":
			var ids := GameData.starting_ids(GameData.classes).filter(func(x): return x != parent.class_id)
			c.class_id = ids[rng.randi() % ids.size()]
			msgs.append(GameMessages.text("life", "rejects_trade", {"name": c.name, "a_cls": GameText.a_an(str(c.cls()["name"]))}))
		if pending_archetype == "redeemer":
			for t in c.traits:
				if GameData.trait_def(t).get("category", "") == "curse":
					c.traits.erase(t)
					c.dormant.append(t)
					msgs.append(GameMessages.text("life", "shed_burden", {"name": c.name, "trait": GameData.trait_name(t)}))
					break
	pending_archetype = ""
	world.visit(GameData.world["start"])
	if c.companion_id != "":
		var m := party.member(c.companion_id)
		if not m.is_empty():
			party._part(self, m, "adopted")
			msgs.append(GameMessages.text("life", "leaves_company", {"name": c.name}))
		c.companion_id = ""
	_setup_new_heir(c)
	var born_to := GameSubclass.on_succession(self, parent, c)   # a child may be born to the parent's calling (own dice)
	if born_to != "":
		msgs.append(born_to)
	GameSkillTree.inherit(self, parent, c, msgs)
	# The heir inherits what the family has left: its gold and the items bought.
	c.gold = int(float(parent.gold) * float(GameData.bal("gold_inherit_fraction")))
	c.potions = maxi(c.potions, parent.potions)
	var bonus_gold: int = int(GameFate.ARCHETYPES.get(c.archetype, {}).get("gold", 0))
	if bonus_gold > 0:
		c.gold += int(float(bonus_gold) * GameData.enemy_scale(gen))
	# Gear and carried items pass down with the house.
	c.equipment = parent.equipment.duplicate()
	c.inventory = parent.inventory.duplicate()
	c.bags = parent.bags.duplicate(true)   # and what is in the bags
	c.gems = parent.gems.duplicate(true)   # and what is set in it
	c.gear_wear = parent.gear_wear.duplicate()   # as worn as it was left
	GameDisease.on_succession(self, parent, c, msgs)
	if family_gen > 0 and str(last_death.get("cause", "")) != "stepped down":   # the new heir mourns (before full_heal, so it shows in their health)
		GameLife.begin_grief(c, str(parent.name), msgs)
	c.refresh_derived()
	c.full_heal()
	heir = c
	GameBloodline.on_succession(self, parent, c, msgs)   # the motto's gift, traditions, a regent, the debt (only once the house has any)
	if not saga.is_empty():   # last words, a defied prophecy, the house's Legacy Arts (GameLife, GameSaga, GameArts)
		GameLife.on_succession(self, c, msgs)
		GameSaga.on_succession(self, c, msgs)
		GameMartial.on_succession(self)   # the house keeps half its weapon mastery
		GameFrontier.on_succession(self)   # the boat, the hold, the roads and the chart stay with the house
		GameBeasts.on_succession(self, msgs)   # the familiar grieves, or takes revenge on the heir's slayer
		GameEstate.on_succession(self, c, msgs)   # the will is read, the vault passes less its tax, the staff serve on
		GameArts.on_succession(self, c, msgs)
	GameTownMemory.on_succession(self)   # the towns remember the strongest of it (nothing with none)
	GameKingdom.on_succession(self, c, msgs)   # the house's towns pass whole (nothing with none)
	msgs.append_array(realm)
	GameMount.sync(self)   # the mount stays with the house
	GameCreative.sync(self)   # a creative house's god-tool switches ride with the new heir (nothing for any other house)
	GameTrials.on_succession(self, c)   # legacy gains pass down; a trial under way is lost
	party.on_succession(self, msgs)
	quests.on_succession(self, msgs)
	candidates = []
	state = "life"
	_say(GameMessages.text("life", "generation_takes_name", {"gen": GameText.num(gen), "name": c.full_name()}))
	if gen == GameHardMode.last_gen(self):
		msgs.append(GameAges.text("last_heir", {"heir": c.name, "house": dynasty_name}))
	for m in msgs:
		_say(m)
	# Re-roll nothing: fate value was rolled at birth. Run the first milestone.
	var inherited := c.gold
	_check_milestone("coming_of_age")
	# what was inherited, and what a coming-of-age setback took of it (the plain line, as ever, when it took nothing)
	if c.gold < inherited:
		_say(GameMessages.text("life", "inherited_gold_setback", {"gold": GameText.num(inherited), "loss": GameText.num(inherited - c.gold), "left": GameText.num(c.gold)}))
	else:
		_say(GameMessages.text("life", "inherited_gold", {"gold": GameText.num(c.gold)}))
	GameRules.fire(self, "succession", msgs)   # a mod's rules for a new heir (nothing at all with none)
	return msgs


# ---------------------------------------------------------------- save / load

func to_dict() -> Dictionary:
	var out := {
		"version": 1, "seed": seed_value, "rng_state": str(rng.state), "dynasty_name": dynasty_name,
		"gen": gen, "heir": heir.to_dict(), "state": state, "history": history, "echoes": echoes,
		"heirlooms": heirlooms, "slain_bosses": slain_bosses, "pending_archetype": pending_archetype,
		"candidates": candidates.map(func(c): return c.to_dict()), "last_death": last_death,
		"journal": journal.slice(maxi(0, journal.size() - JOURNAL_SAVED)), "next_id": next_id, "total_hunts": total_hunts,
		"killer_id": killer_id, "world": world.to_dict(), "flags": flags,
		"quests": quests.to_dict(), "party": party.to_dict(), "pending_event": pending_event,
		"shop_state": shop_state, "ages": ages.to_dict(), "auto_battle": auto_battle, "loot": loot,
	}
	if town_gen > 0:   # a game with planned towns (older saves have none: their towns are the authored ones)
		out["town_gen"] = town_gen
	if not wicket.is_empty():   # only by night, once the heir has been within a town's walls
		out["wicket"] = wicket
	if not roster.is_empty():   # only once something is found: older saves and fresh ones stay alike
		out["roster"] = roster
	if not undead.is_empty():   # only once a necromancer has raised one
		out["undead"] = undead
	if not stores.is_empty():   # likewise: only once something is gathered
		out["stores"] = stores
	if not mine.is_empty():   # and only once something is dug
		out["mine"] = mine
	if not built.is_empty():   # and only once something is built
		out["built"] = built
	if not under.is_empty():   # and only once the heir has been in the underworld
		out["under"] = under
	if not damage.is_empty():   # and only once something is damaged
		out["damage"] = damage
	if not felled.is_empty():   # and only once a tree is cut down
		out["felled"] = felled
	if not timber.is_empty():   # and only once a piece is built of another wood
		out["timber"] = timber
	if not gathered.is_empty():   # and only once a companion has gathered
		out["gathered"] = gathered
	if not sandbox_at.is_empty():   # and only once the heir has walked the open world
		out["sandbox_at"] = sandbox_at
	if not town_memory.is_empty():   # and only once a town has something to remember
		out["town_memory"] = town_memory
	if not shop_sold.is_empty():   # and only once something was bought off a shelf
		out["shop_sold"] = shop_sold
	if not GameFishing.to_save(self).is_empty():   # and only once something is caught
		out["fishing"] = GameFishing.to_save(self)
	if not blessing.is_empty():   # and only once a shop has blessed the party
		out["blessing"] = blessing
	if not rule_state.is_empty():   # and only once a mod's once-only rule has fired
		out["rules"] = rule_state
	if not casts_used.is_empty():   # and only once a shop has cast a spell
		out["casts_used"] = casts_used
	if not wilds.is_empty():   # and only once a landmark of the wilds is found
		out["wilds"] = wilds
	if not gates.is_empty():   # and only once something of the waygates is learned, found or repaired
		out["gates"] = gates
	if not dungeon_marks.is_empty():   # and only once something is opened, sprung, used or killed in a dungeon
		out["dungeon_marks"] = dungeon_marks
	if delve_gen > 0:   # a world laid out by GameDungeonPlan (every new game): saves without it keep the old floors
		out["delve_gen"] = delve_gen
	if not house.is_empty():   # only once something is bought: older saves and fresh ones stay alike
		out["house"] = house
	if not trials.is_empty():   # only once a trial step is done
		out["trials"] = trials
	if world_seconds > 0.0:   # likewise: only once the clock has run
		out["world_seconds"] = world_seconds
	if not drops.is_empty():   # only while loot lies on the ground
		out["drops"] = drops
	if not homecoming.is_empty():   # only once an heir with a family has been home
		out["homecoming"] = homecoming
	if GameSmoke.active(self):   # only while a smoke pot's cloud burns
		out["smoke"] = smoke
	if not GameFieldSpells.to_state(self).is_empty():   # only while a spell of the heir's lasts
		out["field_spells"] = GameFieldSpells.to_state(self)
	if clock_carry > 0.0:   # only once the clock holds time: older saves and fresh ones stay alike
		out["clock_carry"] = clock_carry
	if not map_pin.is_empty():   # only once a place is pinned
		out["map_pin"] = map_pin
	if not map_pins.is_empty():   # only once a pin is dropped
		out["map_pins"] = map_pins
	if not far_known.is_empty():   # only once a far place is visited or charted
		out["far_known"] = far_known
	if not airship.is_empty():   # only once the family owns an airship
		out["airship"] = airship
	if not boat.is_empty():   # only once the family owns a boat
		out["boat"] = GameBoat.to_state(boat)
	if not ferry.is_empty():   # only while there is a landing to go back to
		out["ferry"] = ferry
	if not house_titles.is_empty():   # only once earned
		out["house_titles"] = house_titles
	if not achievements.is_empty():   # only once reached
		out["achievements"] = achievements
	if not house_goals.is_empty():   # only once a goal is picked or reached
		out["house_goals"] = house_goals
	if not letters.is_empty():   # only once an ancestor has written
		out["letters"] = letters
	if not rival_log.is_empty():   # only once a rival is met or a notice won from one
		out["rival_log"] = rival_log
	if not world_event.is_empty():   # only while one runs or the world rests after one
		out["world_event"] = world_event
	if not auto_party.is_empty():   # only once the player has set a switch: older saves and fresh ones stay alike
		out["auto_party"] = auto_party
	if not hard.is_empty():   # only for a house founded with a hard-mode option
		out["hard"] = hard
	if world_gen > 0:
		out["world_gen"] = world_gen
	if family_gen > 0:
		out["family_gen"] = family_gen
	if traffic_gen > 0:
		out["traffic_gen"] = traffic_gen
	if gear_gen > 0:
		out["gear_gen"] = gear_gen
	if far_gen > 0:   # a game whose far land is of a later generation (every new one): saves without it keep the far land they had
		out["far_gen"] = far_gen
	if not creative.is_empty():   # only for a house founded in creative mode
		out["creative"] = creative
	if not rivals.is_empty():   # only once an heir has been passed over on the succession screen
		out["rivals"] = rivals
	if not bloodline.is_empty():   # only once the player has chosen something of the bloodline (GameBloodline)
		out["bloodline"] = bloodline
	if not saga.is_empty():   # only once the player has begun something of the saga (GameSaga, GameLife, GameArts)
		out["saga"] = saga
	if not world_legends.is_empty():   # only once one is heard of or slain (GameWorldLegends)
		out["world_legends"] = world_legends.duplicate(true)
	if not festival.is_empty():   # only once a festival was heard of or gone to (GameFestival)
		out["festival"] = festival.duplicate(true)
	if not farmland.is_empty():   # only once a farm is owned or saved (GameFarmland)
		out["farmland"] = farmland.duplicate(true)
	if not kingdom.is_empty():   # only once a town is courted or held (GameKingdom)
		out["kingdom"] = GameKingdom.saved(kingdom)
	if kingdom_gen > 0:   # only once the house has held a town
		out["kingdom_gen"] = kingdom_gen
	var stamp := GameMods.stamp()   # the mods in play now: a house saved with none writes nothing, as before
	if not stamp.is_empty():
		out["mods"] = stamp
	return out


## The saved world generation, checked: none (an old save) is 0, the authored map; a number is held from 0 to GameWorldGen.WORLD_GEN;
## anything else (corrupt) is 0, the authored map, as a corrupt town_gen is.
static func load_world_gen(v: Variant) -> int:
	return GameLoad.whole(v, 0, 0, GameWorldGen.WORLD_GEN)


## The saved town plans' generation, checked: none (an old save) or anything corrupt is 0, the authored towns; a number is held from 0 to
## GameTownPlan.CURRENT. A town_gen 1 save with a seeded home map (world_gen 1) was founded since #294, when the towns were laid out as
## generation 2 lays them (gates where the roads cross the wall): it is a generation 2 save. One with the authored home map was founded
## from #292 on, and keeps the first plans. A generation 2 save stays 2 (its far roads as they were); one of 3 stays 3 (GameFarPlaces.ROADS_GEN: its roads walkable, fewer square walls); new games are 4.
static func load_town_gen(v: Variant, world_gen_saved: int) -> int:
	var g := GameLoad.whole(v, 0, 0, GameTownPlan.CURRENT)
	if g == 1 and world_gen_saved >= 1:
		return 2
	return g


static func from_dict(d: Dictionary) -> GameDynasty:
	GameData.load_all()
	var g := GameDynasty.new()
	g.seed_value = GameLoad.whole(d.get("seed"), 0, -9223372036854775807, 9223372036854775807) if typeof(d.get("seed")) == TYPE_INT else int(GameLoad.num(d.get("seed"), 0.0, -9.2e18, 9.2e18))
	g.rng.seed = g.seed_value
	g.world_gen = load_world_gen(d.get("world_gen"))
	g.town_gen = load_town_gen(d.get("town_gen"), g.world_gen)
	GameTownPlan.use(g.seed_value, g.town_gen)
	g.rng.state = int(GameLoad.text(d.get("rng_state"), "0"))
	g.family_gen = GameKin.load_family_gen(d.get("family_gen"))
	g.traffic_gen = GameTraffic.load_gen(d.get("traffic_gen"))
	g.gear_gen = GameWear.load_gear_gen(d.get("gear_gen"))
	g.far_gen = GameFarLand.load_gen(d.get("far_gen"))
	g.wicket = GameWalls.load_wicket(d.get("wicket"))
	GameWorldGen.sync(g)   # (before anything reads where the places are)
	g.dynasty_name = GameLoad.text(d.get("dynasty_name"))
	g.gen = GameLoad.whole(d.get("gen"), 1, 1, GameAges.max_generations())
	g.heir = GameHeir.from_dict(GameLoad.dict(d.get("heir")))
	g.heir.spell_news.append_array(g.heir.learn_spells())   # a spell list grown since the save
	g.state = _known_state(d.get("state"))
	g.history = GameLoad.dicts(_ints(GameLoad.arr(d.get("history")))).map(func(r): return clean_record(r))
	g.ages = GameAges.from_dict(d.get("ages"), g)
	g.echoes = []
	for e in GameLoad.dicts(d.get("echoes")):
		if typeof(e.get("kind")) != TYPE_STRING:   # an echo of no kind is no echo
			continue
		e["gen"] = GameLoad.whole(e.get("gen"), 1, 1)
		e["strength"] = snappedf(GameLoad.num(e.get("strength"), 0.0, -1000.0, 1000.0), GameFate.STEP)
		for k in ["key", "text"]:
			if typeof(e.get(k)) != TYPE_STRING:
				e[k] = ""
		g.echoes.append(e)
	g.heirlooms = GameHeirlooms.load_list(_ints(GameLoad.arr(d.get("heirlooms"))))
	g.slain_bosses = GameLoad.nums(_ints(GameLoad.dict(d.get("slain_bosses"))))
	GameAges.wake_legends(g)
	g.heir.heirloom_bonus = g.heirloom_bonus()
	g.pending_archetype = GameLoad.text(d.get("pending_archetype"))
	for c in GameLoad.dicts(d.get("candidates")):
		g.candidates.append(GameHeir.from_dict(c))
	g.last_death = clean_record(_ints(GameLoad.dict(d.get("last_death"))))
	g.journal = GameLoad.strs(d.get("journal"))
	g.next_id = GameLoad.whole(d.get("next_id"), 1, 0)
	g.total_hunts = GameLoad.whole(d.get("total_hunts"), 0, 0)
	g.killer_id = GameLoad.text(d.get("killer_id", ""))
	g.world = GameWorld.from_dict(d["world"]) if typeof(d.get("world")) == TYPE_DICTIONARY else GameWorld.create(g.rng)
	g.flags = _ints(GameLoad.dict(d.get("flags", {})))
	for k in g.flags:   # every flag is a generation or a count: a damaged one stays set, as 0
		if not GameLoad.is_num(g.flags[k]):
			g.flags[k] = 0
	g.quests = GameQuests.from_dict(GameLoad.dict(d.get("quests", {})))
	g.party = GameParty.from_dict(GameLoad.dict(d.get("party", {})), g)
	g.house = GameHouse.from_dict(d.get("house", {}))
	g.trials = GameTrials.load_state(d.get("trials", {}))
	GameTrials.clean_with(g)   # a companion who has left the party is not in the trial under way
	g.roster = GameRoster.load_list(d.get("roster", []))
	g.undead = GameRaiseDead.load_list(d.get("undead", []))
	g.stores = GameCraft.load_stores(d.get("stores", {}))
	g.mine = GameMine.load_state(d.get("mine", {}))
	g.under = GameUnderworld.load_state(d.get("under", {}))
	GameMount.sync(g)   # (after `under`: some mounts carry only below)
	g.built = GameBuild.load_state(d.get("built", {}))
	g.timber = GameWoods.load_timber(d.get("timber", {}), g.built)
	g.damage = GameRepair.load_state(d.get("damage", {}), g.built, g.timber)
	g.felled = GameWoods.load_felled(d.get("felled", {}), g.world.year, g.built)
	g.gathered = GameCompanions.load_gathered(d.get("gathered", {}))
	g.sandbox_at = GameSandbox.load_at(d.get("sandbox_at", {}))
	g.fishing = GameFishing.load_state(d.get("fishing", {}))
	g.wilds = GameWildsSites.load_state(d.get("wilds", {}))
	g.gates = GameGates.load_state(d.get("gates", {}))
	g.blessing = GameCasting.load_blessing(d.get("blessing", {}))
	g.rule_state = GameRules.load_state(d.get("rules", {}))
	g.casts_used = GameCasting.load_used(d.get("casts_used", {}))
	g.town_memory = GameTownMemory.load_state(d.get("town_memory", {}))
	g.shop_sold = GameShops.load_sold(d.get("shop_sold", {}))
	g.dungeon_marks = GameDungeons.load_marks(d.get("dungeon_marks", {}))
	g.delve_gen = GameDungeonPlan.load_gen(d.get("delve_gen", 0))
	g.house_titles = GameTitles.clean_ids(d.get("house_titles", []))
	g.achievements = GameAchievements.load_state(d.get("achievements", {}))
	g.house_goals = GameHouseGoals.load_state(d.get("house_goals", {}))
	g.letters = GameLetters.load_list(d.get("letters", []))
	g.rival_log = GameRivals.load_log(d.get("rival_log", {}))
	g.world_event = GameWorldEvents.load_state(d.get("world_event", {}))
	g.world_seconds = GameDay.load_seconds(d.get("world_seconds", 0.0))
	g.homecoming = GameFamilyHome.load_homecoming(d.get("homecoming", {}))
	g.smoke = GameSmoke.load_state(d.get("smoke", {}), g.world_seconds)
	g.field_spells = GameFieldSpells.load_state(d.get("field_spells", {}), g.world_seconds, g.gen)
	g.drops = GameDrops.load_list(d.get("drops", []))
	var carry = d.get("clock_carry", 0.0)
	g.clock_carry = maxf(0.0, float(carry)) if (typeof(carry) == TYPE_FLOAT or typeof(carry) == TYPE_INT) and is_finite(float(carry)) else 0.0
	g.map_pin = GameTravel.clean_pin(d.get("map_pin", {}))
	g.map_pins = GameMapPins.clean(d.get("map_pins", []))
	g.far_known = GameFarTravel.clean(d.get("far_known", []))
	g.airship = GameAirship.load_state(d.get("airship", {}))
	g.boat = GameBoat.load_state(d.get("boat", {}))
	g.ferry = GameBoat.load_trail(d.get("ferry", []))
	g.pending_event = _ints(GameLoad.dict(d.get("pending_event", {})))
	g.shop_state = _ints(GameLoad.dict(d.get("shop_state", {})))
	g.auto_battle = GameLoad.flag(d.get("auto_battle", false))
	var ap = d.get("auto_party", {})
	if typeof(ap) == TYPE_DICTIONARY:
		for k in ["heir", "companion_default"]:
			if typeof(ap.get(k)) == TYPE_BOOL:
				g.auto_party[k] = ap[k]
	g.loot = GamePlague.load_loot(d.get("loot", {})) if g.state == "life" else {}
	g.hard = GameHardMode.load_state(d.get("hard"))
	g.creative = GameCreative.load_state(d.get("creative")) if g.hard.is_empty() else {}   # never both (GameCreative.found)
	GameCreative.sync(g)
	g.rivals = GameGrudges.load_list(d.get("rivals", []))
	g.bloodline = GameBloodline.load_state(d.get("bloodline", {}))
	g.saga = GameSaga.load_state(d.get("saga", {}))
	g.world_legends = GameWorldLegends.load_state(d.get("world_legends"))
	g.festival = GameFestival.load_state(d.get("festival"))
	g.farmland = GameFarmland.load_state(d.get("farmland"))
	g.kingdom = GameKingdom.load_state(d.get("kingdom", {}))
	g.kingdom_gen = GameKingdom.load_gen(d.get("kingdom_gen"), g.kingdom)
	g.mods = GameMods.load_stamp(d.get("mods", []))
	GameArts.sync(g)
	var cause: Variant = g.last_death.get("cause", "")
	# no heir is chosen past the last generation, or after a death that ends the line
	if g.state == "succession" and (g.gen >= GameHardMode.last_gen(g) or GameHardMode.line_ends(g, cause if typeof(cause) == TYPE_STRING else "")):
		GameAges.end_saga(g, [])
	if g.state == "succession" and g.candidates.is_empty():   # a damaged save with no one to choose from: the heir lives on
		g.state = "life"
	_fill_sexes(g)
	GameDungeonPlan.use_world(g)   # the dungeons' floors of the world loaded (the authored ones for a save from before delve_gen)
	if typeof(d.get("battle")) == TYPE_STRING and g.state == "life":
		g._restore_battle(str(d["battle"]))
	if g.battle == null and g.kingdom.has("fight"):   # (the fight a town asked for did not come back with the save)
		g.kingdom.erase("fight")
	GameWatch.mend_years(g)
	GameCrown.settle(g, maxi(0, floori(g.world.year)))
	return g


## The dynasty as its save file holds it: to_dict() at this game's save version (GameSaveVersion), with the
## fight in progress when there is one. The fight is kept exactly, ints and floats as they were (Godot's own
## encoding in base64, values only), so after a load it plays on as if the game had never closed. to_dict()
## keeps the shape the golden digests were taken from and never holds the fight.
func to_save() -> Dictionary:
	var out := to_dict()
	out["version"] = GameSaveVersion.CURRENT
	if battle != null:
		var fight := {"kind": battle_kind, "battle": battle.to_dict()}
		if map_fight:
			fight["map"] = true
		if command_round != null and command_round.b == battle:
			fight["round"] = command_round.to_dict()
		out["battle"] = Marshalls.variant_to_base64(fight)
	return out


## Brings back a fight saved by to_save(): its companions rebuilt from the party, its round, its kind. A save
## that does not hold a whole fight (damaged, or its companions gone) loads without it, as before the fight.
func _restore_battle(text: String) -> void:
	var shape := RegEx.create_from_string("^[A-Za-z0-9+/]+={0,2}$")   # checked first so the engine never logs a decode error
	if text.length() % 4 != 0 or shape.search(text) == null:
		return
	var v = Marshalls.base64_to_variant(text, false)   # values only: a save can never carry an object in
	if typeof(v) != TYPE_DICTIONARY or typeof(v.get("battle")) != TYPE_DICTIONARY:
		return
	var saved: Dictionary = v["battle"]
	var allies: Array = []
	for a in GameLoad.arr(saved.get("allies", [])):
		if typeof(a) == TYPE_DICTIONARY and typeof(a.get("creature")) == TYPE_INT:   # a kept creature fighting beside the party
			var ke := GameRanch.find(self, int(a["creature"]))
			if ke.is_empty():
				return
			allies.append(GameCreatureAllies.unit(self, ke))
			continue
		if typeof(a) == TYPE_DICTIONARY and typeof(a.get("undead")) == TYPE_INT:   # a raised servant (GameRaiseDead)
			var ue := GameRaiseDead.find(self, int(a["undead"]))
			if ue.is_empty():
				return
			allies.append(GameRaiseDead.unit(self, ue))
			continue
		var m := party.member(str(a.get("id", ""))) if typeof(a) == TYPE_DICTIONARY else {}
		if m.is_empty():
			return
		allies.append(party.unit(self, m))
	var b := GameBattle.restore(saved, heir, rng, allies)
	if b == null:
		return
	battle = b
	battle_kind = str(v.get("kind", "hunt"))
	map_fight = typeof(v.get("map")) == TYPE_BOOL and bool(v["map"])   # (a save from before map fights had years of their own: the kind's)
	command_round = null
	if typeof(v.get("round")) == TYPE_DICTIONARY:
		command_round = GameRound.restore(v["round"], b, auto_party, party)


## The state a save says it is in, when it is one: else "life" for a living heir, the way a save always resumes.
static func _known_state(v: Variant) -> String:
	if typeof(v) == TYPE_STRING and v in ["life", "succession", "ended"]:
		return v
	return "life"


## A dead heir's record (history, last_death) as _die writes it, with any value of the wrong kind dropped (its
## readers fall back to their defaults) and the name kept as text, so a damaged record never stops a screen.
static func clean_record(r: Dictionary) -> Dictionary:
	for k in ["gen", "level", "age", "gold", "battles_won"]:
		if r.has(k) and not GameLoad.is_num(r[k]):
			r.erase(k)
		elif r.has(k):
			r[k] = GameLoad.whole(r[k])
	for k in ["class_id", "race_id", "cause", "archetype", "spouse"]:
		if r.has(k) and typeof(r[k]) != TYPE_STRING:
			r.erase(k)
	if r.has("name") and typeof(r["name"]) != TYPE_STRING:
		r["name"] = ""
	for k in ["traits", "parents", "children", "titles"]:
		if r.has(k):
			r[k] = GameLoad.strs(r[k])
	if r.has("kills"):
		var kills := {}
		var raw := GameLoad.dict(r["kills"])
		for id in raw:
			if GameLoad.is_num(raw[id]):
				kills[id] = GameLoad.whole(raw[id], 0, 0)
		r["kills"] = kills
	if r.has("gear"):
		var gear := GameHall.clean_carried(r["gear"])
		if gear.is_empty():
			r.erase("gear")
		else:
			r["gear"] = gear
	return r


## JSON parsing turns every number into a float; restore whole numbers to ints.
static func _ints(v: Variant) -> Variant:
	match typeof(v):
		TYPE_FLOAT:
			return int(v) if v == floorf(v) and absf(v) <= float(GameLoad.BIG) else v   # a huge number stays a float, never a wrapped int
		TYPE_ARRAY:
			return (v as Array).map(func(x): return _ints(x))
		TYPE_DICTIONARY:
			var out := {}
			for k in v:
				out[k] = _ints(v[k])
			return out
	return v


## Saves the dynasty, a fight in progress included: closing the game mid-fight neither loses the fight nor
## undoes it.
func save_to_disk() -> bool:
	if not GameSaves.write_atomic(save_path, JSON.stringify(to_save())):
		save_failures += 1
		return false
	GameHardMode.after_save(self, save_path)
	saves_made += 1
	return true


## Runtime only, never saved and never read by a rule: how many times the file was written, and how many writes failed. The
## "Saved" icon watches these. Writing a save draws no dice.
var saves_made := 0
var save_failures := 0


## True when the save file, or the ".bak" kept beside it, exists.
static func has_save() -> bool:
	return FileAccess.file_exists(save_path) or FileAccess.file_exists(save_path + ".bak")


## The saved dynasty, or null. A missing or damaged file falls back to the ".bak" the last save kept.
static func load_from_disk() -> GameDynasty:
	GameSettle.let_go()   # (what another family raised does not stand in this one's world; not in from_dict, which also makes copies of the house being played)
	var d := GameSaves.load_file(save_path)
	if d == null:
		d = GameSaves.load_file(save_path + ".bak")
	return d


## Saves from before sexes existed: each person without one is given the sex the game would have rolled, and
## a spouse without one is the opposite of the heir they married.
static func _fill_sexes(g: GameDynasty) -> void:
	_fill_sex(g.heir, g)
	for c in g.candidates:
		_fill_sex(c, g)


static func _fill_sex(h: GameHeir, g: GameDynasty) -> void:
	if h == null:
		return
	if not GameSex.valid(h.sex):
		h.sex = GameSex.roll(g.seed_value, h.id)
	if h.spouse != null and not GameSex.valid(h.spouse.sex):
		h.spouse.sex = GameSex.opposite(h.sex)
	for c in h.children:
		_fill_sex(c, g)
