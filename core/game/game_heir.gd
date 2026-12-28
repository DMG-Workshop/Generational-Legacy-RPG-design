## One member of the dynasty: stats, traits, family. Pure data + derived stats.
class_name GameHeir
extends RefCounted

const STATS := ["str", "mag", "agi", "vit"]

var id: int = 0
var sex: String = ""          # GameSex.MALE or FEMALE; "" only on a save from before sexes existed
var name: String = ""
var surname: String = ""
var class_id: String = "warrior"
var race_id: String = "human"
var gen: int = 1
var age: float = 16.0
var hazard_age: float = 16.0   # age up to which old-age death has already been rolled
var lifespan: float = 62.0
var level: int = 1
var xp: int = 0
var hp: int = 1
var mp: int = 0
var gold: int = 0
var potions: int = 0
var traits: Array = []       # expressed trait ids
var dormant: Array = []      # carried but not expressed
var fate_value: float = 0.1
var milestones_done: Array = []
var archetype: String = ""
var archetype_bonus: Dictionary = {}
var training: Dictionary = {"str": 0.0, "mag": 0.0, "agi": 0.0, "vit": 0.0}
var family_founded: bool = false
var extra_life_used: bool = false
var battles_won: int = 0
var clean_streak: int = 0   # clean wins in a row (little HP lost); a costly win, defeat or flight ends it
var kills: Dictionary = {}
var parent_names: Array = []
var companion_id: String = ""   # the party member this heir was adopted from (see GameDynasty._adoptees); "" otherwise
var shirt: String = ""          # the shirt colour chosen for this figure (data/art/shirts.json); "" for the one picked for them
var subclass: String = ""          # the id of this heir's subclass (see GameSubclass); "" for none, saved only when there is one
var subclass_founded: bool = false  # chosen at the founding or born to it: its perks are stronger
var titles: Array = []          # ids of the personal titles this heir has earned (see GameTitles); saved only once there is one
var boons: Array = []           # ids of the factions that have honoured this heir with their gift (see GameFactions); saved only once there is one
var trials_done: Array = []      # ids of the trials this heir has passed (see GameTrials); saved only once there is one
var title_worn: String = ""     # the title worn after the name, from these or the house's; "" for none
var children: Array = []     # Array[GameHeir], born to this heir
var spouse: GameHeir = null
var heirloom_bonus: float = 0.0
var life: Dictionary = {}       # lasting injuries, strain, an ambition, a hobby, years mentored (see GameLife); saved only when not empty
var ageing: bool = false        # the house lives by the full ageing curve (GameMartial; synced by GameArts.sync); runtime, never saved
var mastery: Dictionary = {}    # the house's weapon mastery, {kind: points} (GameMartial; synced by GameArts.sync); runtime, never saved
var familiar: Dictionary = {}   # the bonded familiar's boon, {stat: mult} (GameBeasts; synced by GameArts.sync); runtime, never saved
var arts: Dictionary = {}       # the house's Legacy Arts this heir fights with, {feat: {name, rank, surface}} (see GameArts.sync); runtime, never saved
var life_bonus: float = 0.0    # years a creative house's god tools added to (or took from) this heir's span (GameCreative); saved only when not 0
var unkillable: bool = false   # a creative house's god tools keep this heir from falling in a fight (GameCreative.sync); runtime, never saved
var xp_frozen: bool = false    # a creative house's god tools hold this heir's experience still (GameCreative.sync); runtime, never saved
var mount_carry: float = 0.0   # what the ridden mount adds to the carry limit (see GameMount.sync); runtime, never saved
var equipment: Dictionary = {"weapon": "", "armor": "", "trinket": ""}   # slot -> item id
var inventory: Array = []    # item ids carried but not worn
var gems: Dictionary = {}        # the gems set in gear ({item id: [gem ids]}), see GameGems; saved only when there are any
var gear_wear: Dictionary = {}   # how worn each weapon or armour is ({item id: points}), see GameWear; empty while everything is as new, saved only when not
var bags: Dictionary = {}    # what each bag holds ({bag instance id: [item ids]}), see GameBags; empty without bags
var spells: Array = []       # spell ids known (see GameCombat)
var spell_news: Array = []   # spells learned since the dynasty last announced them
var skill_news: Array = []   # class skill ids opened since the dynasty last announced them (see GameSkills)
var diseases: Array = []     # [{id, stage, years_in_stage, source}]: see GameDisease
var tainted_gear: Array = [] # bargain gear still hiding a sickness until it is first worn
var disease_level: int = 1   # level up to which the level-milestone sickness rolls are done
var known_feats: Array = []     # feat ids learned (see GameFeats)
var equipped_feats: Array = []  # feat ids readied for battle, in slot order
var feat_points: int = 0        # feat points not yet spent
var feat_level: int = 0         # level up to which the milestone feat points are granted
var feat_news: Array = []       # feat milestones reached that the journal has yet to tell
var downtime: bool = false      # rested, and nothing has taken time since: feats may be changed
var tree_ranks: Dictionary = {}  # skill tree node id -> ranks bought (see GameSkillTree)
var tree_free: Dictionary = {}   # node id -> ranks carried in the blood, free
var tree_points: int = 0         # skill points not yet spent
var tree_level: int = 0          # level up to which skill points are granted
var tree_news: int = 0           # skill points earned that the journal has yet to tell
var tree_version: int = 0        # not saved: bumps on every change, so cached effects are worked out again
var tree_fx: Dictionary = {}
var tree_fx_v: int = -1
var tree_fx_e: int = -1


func full_name() -> String:
	return GameMessages.text("life", "full_name", {"given": name, "surname": surname})


func cls() -> Dictionary:
	return GameData.classes[class_id]


func race() -> Dictionary:
	return GameData.races[race_id]


func racial_traits() -> Array:
	return race().get("traits", [])


## Expressed traits plus the innate traits of the heir's race.
func all_traits() -> Array:
	return traits + racial_traits()


func adult_age() -> float:
	return float(race()["start_age"])


func family_min_age() -> float:
	return adult_age() + float(GameData.bal("family_after_years"))


func midlife_age() -> float:
	return lifespan * float(GameData.bal("midlife_fraction"))


## Sum of an effect stat across expressed traits, racial traits, equipped gear and sickness.
func trait_total(stat: String) -> float:
	var total := 0.0
	for id in all_traits():
		for e in GameData.trait_def(id).get("effects", []):
			if e["stat"] == stat:
				total += float(e["value"])
	for slot in equipment:
		if equipment[slot] != "":
			for e in GameItems.item_def(equipment[slot]).get("effects", []):
				if e["stat"] == stat:
					var v := float(e["value"])
					total += v if gear_wear.is_empty() or v <= 0.0 else v * GameWear.share_of(self, equipment[slot])   # badly worn gear gives less (GameWear)
	if not gems.is_empty():   # what is set in it (GameGems)
		total += GameGems.bonus(self, stat)
	if not diseases.is_empty():
		total += GameDisease.effect_total(self, stat)
	total += GameSkillTree.bonus(self, stat)
	if not trials_done.is_empty():   # a heir who has passed no trial adds nothing, so every seeded life is what it was
		total += GameTrials.bonus(self, stat)
	return total


func fate_modifier_total() -> float:
	var total := 0.0
	for id in all_traits():
		total += float(GameData.trait_def(id).get("fate_modifier", 0.0))
	return total


## Expected lifespan (the median age of death). Without divine traits it is the "natural" span.
func compute_lifespan(include_divine: bool = true) -> float:
	var span: float = float(race()["lifespan"])
	var mod := 1.0
	var aging := 1.0
	for id in all_traits():
		if not include_divine and GameData.trait_def(id).get("category", "") == "divine":
			continue
		for e in GameData.trait_def(id).get("effects", []):
			if e["stat"] == "lifespan_modifier":
				mod = max(mod, float(e["value"]))
			elif e["stat"] == "aging_rate":
				aging = min(aging, float(e["value"]))
	span = span * mod / aging
	span += float(archetype_bonus.get("lifespan", 0.0))
	return clampf(span, float(GameData.bal("min_lifespan")), float(GameData.bal("max_lifespan"))) + life_bonus   # life_bonus is 0 but in a creative house


## Class base/growth plus the race's additive adjustments.
func base_of(s: String) -> float:
	return float(cls()["base"][s]) + float(race().get("base", {}).get(s, 0.0))


func growth_of(s: String) -> float:
	return float(cls()["growth"][s]) + float(race().get("growth", {}).get(s, 0.0))


func stat(s: String) -> float:
	var v: float = maxf(1.0, base_of(s) + growth_of(s) * float(level - 1))
	var tree := not tree_ranks.is_empty() or not tree_free.is_empty()
	v = (v + training[s] + (GameSkillTree.flat(self, s) if tree else 0.0)) * GameData.heir_scale(gen)
	v *= 1.0 + float(archetype_bonus.get("all_stats", 0.0))
	v *= 1.0 + float(archetype_bonus.get(s, 0.0))
	if not life.is_empty():   # injuries and strain (GameLife); exactly 1 with neither
		v *= GameLife.stat_mult(self, s)
	if ageing:   # the full ageing curve (GameMartial), for a house that lives by it
		v *= GameMartial.stat_mult(self, s)
	if not familiar.is_empty():   # a bonded familiar's boon (GameBeasts); exactly 1 without one
		v *= GameBeasts.familiar_mult(self, s)
	return v * (1.0 + GameSkillTree.pct(self, s)) if tree else v


## 1 in the first Age. Later, the share of a stat's heir_scale that counts where the stat meets a
## fixed measure: VIT feeds health that heir_scale multiplies again, MAG feeds mana spent on skills
## priced by level alone, AGI is weighed against fixed odds to dodge and crit. By the true
## generation alone a later Age's heir could not be hurt by its beasts, never ran dry and dodged
## half of every blow from birth. With it each Age plays as the first did, era by era.
func era_measure() -> float:
	var era := GameAges.era_of(gen)
	return 1.0 if era == gen else GameData.heir_scale(era) / GameData.heir_scale(gen)


func max_hp() -> int:
	var v: float = base_of("hp") + growth_of("hp") * float(level - 1) + stat("vit") * era_measure() * 2.0
	v *= GameData.heir_scale(gen)
	v *= 1.0 + trait_total("max_hp") + float(archetype_bonus.get("hp", 0.0)) + heirloom_bonus
	return maxi(10, int(round(v)))


func max_mp() -> int:
	var v: float = base_of("mp") + growth_of("mp") * float(level - 1) + stat("mag") * era_measure() * 0.5
	v *= 1.0 + trait_total("max_mp")
	return maxi(0, int(round(v)))


func attack_power() -> float:
	var p := (stat("str") * 1.6) * (1.0 + trait_total("melee_damage") + trait_total("strength") + heirloom_bonus) * GameSubclass.perk(self, "attack_mult")
	return p * GameMartial.mastery_mult(self) if not mastery.is_empty() else p   # the house's mastery of the weapon in hand (GameMartial)


func magic_power() -> float:
	var bonus := trait_total("element_power") + trait_total("divine_magic_power") + trait_total("dark_magic_power")
	return (stat("mag") * 1.6) * (1.0 + bonus + heirloom_bonus) * GameSubclass.perk(self, "spell_mult")


func defense() -> float:
	return stat("vit") * 0.8 * maxf(0.0, 1.0 + trait_total("defense")) * GameSubclass.perk(self, "defense_mult")


func dodge_chance() -> float:
	var agi := stat("agi") * era_measure()
	return clampf(agi / (agi + 60.0) * 0.5 + trait_total("reflexes"), 0.0, 0.6)


func crit_chance() -> float:
	var agi := stat("agi") * era_measure()
	return clampf(0.05 + trait_total("luck") + agi / (agi + 100.0) * 0.2, 0.0, 0.6)


func xp_to_next() -> int:
	return int(float(GameData.bal("xp_base")) * pow(float(level), float(GameData.bal("xp_exponent"))))


func full_heal() -> void:
	hp = max_hp()
	mp = max_mp()


## Returns the number of levels gained.
func gain_xp(amount: int) -> int:
	if xp_frozen:
		return 0   # a creative house froze this heir's experience (never set for any other)
	var cap := int(GameData.bal("level_cap"))
	if level >= cap:
		xp = 0
		return 0
	var mult := maxf(0.1, 1.0 + float(archetype_bonus.get("xp", 0.0)) + trait_total("xp_gain"))
	xp += int(round(float(amount) * mult))
	var gained := 0
	var was := level
	while level < cap and xp >= xp_to_next():
		xp -= xp_to_next()
		level += 1
		gained += 1
		hp = mini(max_hp(), hp + int(float(max_hp()) * 0.25))
		mp = mini(max_mp(), mp + int(float(max_mp()) * 0.25))
	if level >= cap:
		xp = 0
	if gained > 0:
		spell_news.append_array(learn_spells())
		skill_news.append_array(GameSkills.between(class_id, was, level))
		GameFeats.sync(self)
		GameSkillTree.sync(self)
	return gained


## Learns every spell the class list allows at this level; returns the new ids.
func learn_spells() -> Array:
	var fresh: Array = []
	for id in GameCombat.class_spells(class_id, level):
		if id not in spells:
			spells.append(id)
			fresh.append(id)
	return fresh


## Chance of dying of old age while ageing from `from_age` to `to_age`. The lifespan is the
## median age of death, not a limit: the risk is slight in middle age and climbs steeply past it.
func old_age_death_chance(from_age: float, to_age: float) -> float:
	var k := float(GameData.bal("old_age_steepness"))
	var hazard := log(2.0) * (exp(k * (to_age / lifespan - 1.0)) - exp(k * (from_age / lifespan - 1.0)))
	return 1.0 - exp(-hazard)


func refresh_derived() -> void:
	lifespan = compute_lifespan()
	hp = clampi(hp, 1, max_hp())
	mp = clampi(mp, 0, max_mp())


func to_dict() -> Dictionary:
	var kids: Array = []
	for c in children:
		kids.append(c.to_dict())
	var out := {
		"id": id, "sex": sex, "name": name, "surname": surname, "class_id": class_id, "race_id": race_id, "gen": gen,
		"age": age, "hazard_age": hazard_age, "lifespan": lifespan, "level": level, "xp": xp, "hp": hp, "mp": mp,
		"gold": gold, "potions": potions, "traits": traits, "dormant": dormant,
		"fate_value": fate_value, "milestones_done": milestones_done, "archetype": archetype,
		"archetype_bonus": archetype_bonus, "training": training, "family_founded": family_founded,
		"extra_life_used": extra_life_used, "battles_won": battles_won, "clean_streak": clean_streak, "kills": kills,
		"parent_names": parent_names, "companion_id": companion_id, "heirloom_bonus": heirloom_bonus, "children": kids,
		"equipment": equipment, "inventory": inventory, "spells": spells, "spell_news": spell_news, "skill_news": skill_news,
		"diseases": diseases, "tainted_gear": tainted_gear, "disease_level": disease_level,
		"known_feats": known_feats, "equipped_feats": equipped_feats, "feat_points": feat_points,
		"feat_level": feat_level, "feat_news": feat_news, "downtime": downtime, "skill_tree": GameSkillTree.to_dict(self),
		"spouse": spouse.to_dict() if spouse != null else null,
	}
	var held := GameBags.to_dict(self)
	if not held.is_empty():   # only once something is in a bag
		out["bags"] = held
	if not gear_wear.is_empty():   # only once a piece has worn (GameWear)
		out["gear_wear"] = GameWear.to_dict(self)
	if not gems.is_empty():   # only once a gem is set (GameGems)
		out["gems"] = GameGems.to_dict(self)
	if shirt != "":   # only once chosen, so a save (and its golden digest) is unchanged until then
		out["shirt"] = shirt
	if not trials_done.is_empty():   # only once a trial is passed
		out["trials_done"] = trials_done
	if subclass != "":   # likewise only once there is one
		out["subclass"] = subclass
		out["subclass_founded"] = subclass_founded
	if not titles.is_empty():   # likewise only once earned
		out["titles"] = titles
	if life_bonus != 0.0:   # only for the heir of a creative house whose span the god tools changed
		out["life_bonus"] = life_bonus
	if not boons.is_empty():   # likewise only once taken
		out["boons"] = boons
	if title_worn != "":
		out["title_worn"] = title_worn
	if not life.is_empty():   # only once something of GameLife has happened to this heir
		out["life"] = life
	return out


## A saved heir read back. Every field goes through GameLoad, so a damaged value loads as the default rather than
## stopping the load; a class or race this game does not have (a removed mod's) loads as a known one.
static func from_dict(d: Dictionary) -> GameHeir:
	var h := GameHeir.new()
	var cap := int(GameData.bal("level_cap"))
	h.id = GameLoad.whole(d.get("id"), 0); h.sex = str(d.get("sex", "")) if GameSex.valid(d.get("sex", "")) else ""
	h.name = GameLoad.text(d.get("name")); h.surname = GameLoad.text(d.get("surname"))
	h.class_id = known_class(d.get("class_id"))
	h.race_id = known_race(d.get("race_id", "human"))
	h.gen = GameLoad.whole(d.get("gen"), 1, 1); h.age = GameLoad.num(d.get("age"), h.adult_age(), 0.0, 100000.0)
	h.lifespan = GameLoad.num(d.get("lifespan"), h.lifespan, 1.0, 100000.0)
	h.hazard_age = GameLoad.num(d.get("hazard_age", h.age), h.age, 0.0, 100000.0)
	h.level = GameLoad.whole(d.get("level"), 1, 1, cap); h.xp = GameLoad.whole(d.get("xp"), 0, 0)
	h.hp = GameLoad.whole(d.get("hp"), 1, 0); h.mp = GameLoad.whole(d.get("mp"), 0, 0)
	h.gold = GameLoad.whole(d.get("gold"), 0); h.potions = GameLoad.whole(d.get("potions"), 0, 0, 1000000)
	h.traits = GameLoad.strs(d.get("traits")); h.dormant = GameLoad.strs(d.get("dormant"))
	h.fate_value = snappedf(GameLoad.num(d.get("fate_value"), h.fate_value, -1000.0, 1000.0), GameFate.STEP)
	h.milestones_done = GameLoad.arr(d.get("milestones_done")).filter(func(m): return typeof(m) in [TYPE_STRING, TYPE_INT, TYPE_FLOAT])
	h.archetype = GameLoad.text(d.get("archetype")); h.archetype_bonus = GameLoad.nums(d.get("archetype_bonus"))
	var tr := GameLoad.nums(d.get("training"))
	for k in h.training:
		if tr.has(k):
			h.training[k] = tr[k]
	h.family_founded = GameLoad.flag(d.get("family_founded")); h.extra_life_used = GameLoad.flag(d.get("extra_life_used"))
	h.battles_won = GameLoad.whole(d.get("battles_won"), 0, 0)
	h.clean_streak = GameLoad.whole(d.get("clean_streak", 0), 0, 0)
	h.kills = {}
	var kills := GameLoad.dict(d.get("kills"))
	for k in kills:
		if GameLoad.is_num(kills[k]):
			h.kills[k] = GameLoad.whole(kills[k], 0, 0)
	h.parent_names = GameLoad.strs(d.get("parent_names"))
	h.companion_id = str(d.get("companion_id", "")) if typeof(d.get("companion_id", "")) == TYPE_STRING else ""
	h.shirt = str(d.get("shirt", "")) if typeof(d.get("shirt", "")) == TYPE_STRING else ""
	h.titles = GameTitles.clean_ids(d.get("titles", []))
	var lb: Variant = d.get("life_bonus", 0.0)
	h.life_bonus = clampf(float(lb), -10000.0, 10000.0) if typeof(lb) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(lb)) else 0.0
	h.boons = GameFactions.load_boons(d.get("boons", []))
	h.trials_done = GameTrials.clean_done(d.get("trials_done", []))
	if typeof(d.get("subclass")) == TYPE_STRING and GameSubclass.has(str(d["subclass"])):   # an id this game does not know is no subclass
		h.subclass = str(d["subclass"])
		h.subclass_founded = typeof(d.get("subclass_founded")) == TYPE_BOOL and d["subclass_founded"]
	h.title_worn = str(d.get("title_worn", "")) if GameTitles.known(d.get("title_worn", "")) else ""
	h.life = GameLife.load_life(d.get("life", {}))
	h.heirloom_bonus = GameLoad.num(d.get("heirloom_bonus"), 0.0, -1000.0, 1000.0)
	var gear := GameLoad.dict(d.get("equipment"), {"weapon": "", "armor": "", "trinket": ""})
	h.equipment = {}
	for slot in gear:
		h.equipment[slot] = GameLoad.text(gear[slot])
	for slot in ["weapon", "armor", "trinket"]:
		if not h.equipment.has(slot):
			h.equipment[slot] = ""
	h.inventory = GameLoad.strs(d.get("inventory", []))
	h.gear_wear = GameWear.load_state(d.get("gear_wear", {}))
	h.gems = GameGems.load_state(d.get("gems", {}))
	h.bags = GameBags.load_state(d.get("bags", {}), h.inventory)
	h.spells = GameLoad.arr(d.get("spells", [])).filter(func(id): return not GameCombat.spell(str(id)).is_empty())
	h.spell_news = GameLoad.arr(d.get("spell_news", [])).filter(func(id): return id in h.spells)
	h.diseases = GameDisease.load_list(d.get("diseases", []))
	h.tainted_gear = GameLoad.strs(d.get("tainted_gear", []))
	h.lifespan = h.compute_lifespan()
	# A save from an older, steeper XP curve can hold more XP than the next level now costs.
	while h.level < int(GameData.bal("level_cap")) and h.xp >= h.xp_to_next():
		h.xp -= h.xp_to_next()
		h.level += 1
	if not d.has("spells"):   # saves from before the spellbook: the heir knows what their level allows
		h.learn_spells()
	# Saves from before class skills opened by level: the journal tells once what this level has
	# already opened.
	var known := GameSkills.unlocked_ids(h.class_id, h.level)
	h.skill_news = GameLoad.arr(d["skill_news"]).filter(func(id): return id in known) if d.has("skill_news") else GameSkills.between(h.class_id, 1, h.level)
	h.disease_level = GameLoad.whole(d.get("disease_level", h.level), h.level, 0, cap)
	GameFeats.load_into(h, d)
	GameSkillTree.load_into(h, d.get("skill_tree"))
	# A save from before HP growth was lowered can hold more HP (or MP) than the body has now.
	h.hp = mini(h.hp, h.max_hp())
	h.mp = mini(h.mp, h.max_mp())
	for c in GameLoad.dicts(d.get("children")):
		h.children.append(GameHeir.from_dict(c))
	if typeof(d.get("spouse")) == TYPE_DICTIONARY:
		h.spouse = GameHeir.from_dict(d["spouse"])
	return h


## `id` when it names a class in the data, else the class a save falls back to (a removed mod's class): warrior, or
## the first class there is.
static func known_class(id: Variant) -> String:
	if typeof(id) == TYPE_STRING and GameData.classes.has(id):
		return id
	return "warrior" if GameData.classes.has("warrior") else str(GameData.classes.keys()[0])


## `id` when it names a race in the data, else human, or the first race there is.
static func known_race(id: Variant) -> String:
	if typeof(id) == TYPE_STRING and GameData.races.has(id):
		return id
	return "human" if GameData.races.has("human") else str(GameData.races.keys()[0])
