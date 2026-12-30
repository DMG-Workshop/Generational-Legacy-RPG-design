## Creative mode: a sandbox way to play, chosen when founding a house. Five switches kept on the dynasty as `creative`
## ({free_building: true, no_time: true, safe_house: true, peaceful: true, god_tools: true}, a key only for a switch that is
## on, the whole thing saved only when one is), set once at the founding exactly like GameHardMode's options. Each switch
## changes nothing for a house that did not turn it on, so ordinary play, the autopilot, the golden digests, replays and
## balance are untouched:
##   free_building  GameBuild.cost_of, GameRepair.cost and GameHouse.cost answer zero.
##   no_time        GameDynasty._pass_years skips the heir's ageing, the party's year (wages, ageing), sickness and the
##                  death roll; can_found_family does not wait for an age the heir never reaches. The line passes on when
##                  the player passes the torch (pass_torch).
##   safe_house     GameRaids.on_years and GameMartial.on_years (sieges) do nothing.
##   peaceful       GameSandbox._contact, _realm_contact and _landmark_approach start no fight.
##   god_tools      the tools below (the God Tools panel, ui/play/creative_panel.gd).
## A creative house cannot also be a hard-mode or challenge house, and keeps no challenge best score. The tools draw no dice
## of the dynasty's except spawning into a fight, which is a fight like any other. Rules and text are in data/game/creative.json.
class_name GameCreative
extends RefCounted

const FREE_BUILDING := "free_building"
const NO_TIME := "no_time"
const SAFE_HOUSE := "safe_house"
const PEACEFUL := "peaceful"
const GOD_TOOLS := "god_tools"
const SWITCHES := [FREE_BUILDING, NO_TIME, SAFE_HOUSE, PEACEFUL, GOD_TOOLS]

static var _cache: Dictionary = {}


static func data() -> Dictionary:
	if _cache.is_empty():
		_cache = GameData.load_json("res://data/game/creative.json")
	return _cache


static func setting(key: String) -> Variant:
	return data()["settings"][key]


static func text(key: String, vals: Dictionary = {}) -> String:
	return GameText.fill(str(data()["text"][key]), vals)


static func switch_name(key: String) -> String:
	return str(data()["switches"][key]["name"])


static func switch_about(key: String) -> String:
	return str(data()["switches"][key]["about"])


# ---------------------------------------------------------------- what a dynasty was founded with

static func _on(d: GameDynasty, key: String) -> bool:
	return d != null and typeof(d.creative.get(key)) == TYPE_BOOL and bool(d.creative[key])


static func any(d: GameDynasty) -> bool:
	return d != null and not d.creative.is_empty()


static func free_building(d: GameDynasty) -> bool:
	return _on(d, FREE_BUILDING)


static func ageless(d: GameDynasty) -> bool:
	return _on(d, NO_TIME)


static func safe(d: GameDynasty) -> bool:
	return _on(d, SAFE_HOUSE)


static func peaceful(d: GameDynasty) -> bool:
	return _on(d, PEACEFUL)


static func god(d: GameDynasty) -> bool:
	return _on(d, GOD_TOOLS)


# ---------------------------------------------------------------- the founding

## Every switch on: the "Creative" preset.
static func preset() -> Dictionary:
	var out := {}
	for k in SWITCHES:
		out[k] = true
	return out


## What a founder's choices come to, as the dynasty keeps them: {ok, text, creative}. Only known switches, each true or false.
static func choices(opts: Variant) -> Dictionary:
	if typeof(opts) != TYPE_DICTIONARY:
		return {"ok": false, "text": text("bad_value", {"key": "creative"}), "creative": {}}
	var out := {}
	for k in opts:
		if str(k) not in SWITCHES:
			return {"ok": false, "text": text("unknown_switch", {"key": str(k)}), "creative": {}}
		if typeof(opts[k]) != TYPE_BOOL:
			return {"ok": false, "text": text("bad_value", {"key": str(k)}), "creative": {}}
		if opts[k]:
			out[str(k)] = true
	return {"ok": true, "text": "", "creative": out}


## Why these switches cannot go with the founding's other choices ("" when they can): never with hard mode or a challenge.
static func conflict(hard: Dictionary, legacy: Dictionary = {}) -> String:
	if not hard.is_empty():
		return text("with_hard")
	if typeof(legacy.get("challenge")) == TYPE_DICTIONARY and not (legacy["challenge"] as Dictionary).is_empty():
		return text("with_challenge")
	return ""


## Founds the dynasty with these switches. Returns {ok, text}. Refused once switches are set, for a hard-mode or challenge
## house, and for a house that already lives.
static func found(d: GameDynasty, opts: Dictionary) -> Dictionary:
	if any(d):
		return {"ok": false, "text": text("already_set")}
	var c := choices(opts)
	if not c["ok"]:
		return {"ok": false, "text": c["text"]}
	if (c["creative"] as Dictionary).is_empty():
		return {"ok": true, "text": ""}
	if GameHardMode.any(d):
		return {"ok": false, "text": text("with_hard")}
	if d.saga.has("challenge"):
		return {"ok": false, "text": text("with_challenge")}
	if not GameHardMode.is_fresh(d):
		return {"ok": false, "text": text("too_late")}
	d.creative = c["creative"]
	d._say(text("founded", {"house": d.dynasty_name, "summary": summary(d.creative)}))
	return {"ok": true, "text": ""}


# ---------------------------------------------------------------- what the screens say

static func lines(d: GameDynasty) -> Array:
	var out: Array = []
	for k in SWITCHES:
		if _on(d, k):
			out.append(str(data()["switches"][k]["active"]))
	return out


## A founder's choices in a few words: "off", "all switches", or the names of those on.
static func summary(opts: Dictionary) -> String:
	var c := choices(opts)
	var on: Dictionary = c["creative"]
	if on.is_empty():
		return text("off")
	if on.size() == SWITCHES.size():
		return text("all")
	var parts: Array = []
	for k in SWITCHES:
		if on.has(k):
			parts.append(switch_name(k).to_lower())
	return GameMessages.text("life", "list_comma").join(parts)


# ---------------------------------------------------------------- saving

## The saved switches made safe: only the known ones, only when on, of the right kind.
static func load_state(v: Variant) -> Dictionary:
	var out := {}
	if typeof(v) != TYPE_DICTIONARY:
		return out
	for k in SWITCHES:
		if typeof(v.get(k)) == TYPE_BOOL and v[k]:
			out[k] = true
	if out.has(GOD_TOOLS):   # the god tools' own switches, only beside the god tools
		for k in TOGGLES:
			if typeof(v.get(k)) == TYPE_BOOL and v[k]:
				out[k] = true
	return out


# ---------------------------------------------------------------- the god tools

## The god tools' own switches, set from the God Tools (not at the founding): kept in `creative` beside the founding switches,
## only while on and only for a house with the god tools.
const UNKILLABLE := "unkillable"
const FROZEN_XP := "frozen_xp"
const TOGGLES := [UNKILLABLE, FROZEN_XP]


## The peaceful wilds, on or off while the house lives: the one founding switch the god tools can turn.
static func set_peaceful(d: GameDynasty, on: bool) -> Dictionary:
	return _toggle(d, PEACEFUL, on)


## Lays the god tools' switches on the living heir (GameHeir.unkillable, xp_frozen; runtime). Called on load, at a succession,
## as a fight begins and when a switch is flipped. Writes false for every other house.
static func sync(d: GameDynasty) -> void:
	if d == null or d.heir == null:
		return
	d.heir.unkillable = god(d) and _on(d, UNKILLABLE)
	d.heir.xp_frozen = god(d) and _on(d, FROZEN_XP)


## Why the god tools cannot be used now ("" when they can). `fight_ok` lets a tool that does not need the fight to be over work
## during one.
static func tool_error(d: GameDynasty, fight_ok: bool = false) -> String:
	if not any(d):
		return text("not_creative")
	if not god(d):
		return text("no_god_tools")
	if d.state != "life" or d.heir == null:
		return text("not_living")
	if d.battle != null and not fight_ok:
		return text("in_fight")
	return ""


## As tool_error, and no event may be waiting either.
static func _quiet_error(d: GameDynasty) -> String:
	var why := tool_error(d)
	if why == "" and d.has_pending_event():
		why = text("event_waiting")
	return why


static func _no(why: String) -> Dictionary:
	return {"ok": false, "message": why}


static func _yes(d: GameDynasty, line: String) -> Dictionary:
	d._say(line)
	return {"ok": true, "message": line}


static func _ints(key: String) -> Array:
	return (setting(key) as Array).map(func(n): return int(n))


static func gold_steps() -> Array:
	return _ints("gold_steps")


static func level_steps() -> Array:
	return _ints("level_steps")


static func xp_steps() -> Array:
	return _ints("xp_steps")


static func life_steps() -> Array:
	return _ints("life_steps")


## Whether `n` is a whole amount from 1 to the setting `cap_key`.
static func _amount_ok(n: int, cap_key: String) -> bool:
	return n >= 1 and n <= int(setting(cap_key))


# -- gold, items, potions, the stores

static func give_gold(d: GameDynasty, amount: int) -> Dictionary:
	var why := tool_error(d, true)
	if why != "":
		return _no(why)
	if not _amount_ok(amount, "max_gold"):
		return _no(text("bad_amount", {"max": GameText.num(int(setting("max_gold")))}))
	d.heir.gold += amount
	return _yes(d, text("gave_gold", {"gold": GameText.num(amount), "heir": d.heir.name}))


## The items the tools can give, by name, those whose name or id holds `query`: {items: [{id, name}], page, pages, total}.
static func item_list(query: String = "", page: int = 0) -> Dictionary:
	var q := query.strip_edges().to_lower()
	var all: Array = []
	for id in GameData.items:
		var nm := str(GameData.items[id].get("name", id))
		if q == "" or q in nm.to_lower() or q in str(id).to_lower():
			all.append({"id": str(id), "name": nm})
	return _paged(_by_name(all), page)


static func _by_name(all: Array) -> Array:
	all.sort_custom(func(a, b): return a["name"] < b["name"] if a["name"] != b["name"] else a["id"] < b["id"])
	return all


static func _paged(all: Array, page: int) -> Dictionary:
	var per := maxi(1, int(setting("item_page")))
	var pages := maxi(1, int(ceil(float(all.size()) / float(per))))
	var p := clampi(page, 0, pages - 1)
	return {"items": all.slice(p * per, p * per + per), "page": p, "pages": pages, "total": all.size()}


static func give_item(d: GameDynasty, id: String) -> Dictionary:
	var why := tool_error(d, true)
	if why != "":
		return _no(why)
	if not GameData.items.has(id):
		return _no(text("bad_item", {"id": id}))
	d.give_item(id)
	return _yes(d, text("gave_item", {"item": str(GameData.items[id].get("name", id)), "heir": d.heir.name}))


static func give_potions(d: GameDynasty, n: int) -> Dictionary:
	var why := tool_error(d, true)
	if why != "":
		return _no(why)
	if not _amount_ok(n, "max_count"):
		return _no(text("bad_amount", {"max": GameText.num(int(setting("max_count")))}))
	d.heir.potions += n
	return _yes(d, text("gave_potions", {"n": GameText.num(n), "heir": d.heir.name}))


## The materials the tools can give, by name: {items: [{id, name}], page, pages, total}.
static func material_list(page: int = 0) -> Dictionary:
	var all: Array = []
	for id in GameMaterials.ids():
		all.append({"id": str(id), "name": GameMaterials.name_of(str(id))})
	return _paged(_by_name(all), page)


const DEFAULT_COUNT := -2147483648   # "no amount given" for give_material; any other number, a negative one too, is checked as an amount


static func give_material(d: GameDynasty, id: String, n: int = DEFAULT_COUNT) -> Dictionary:
	var why := tool_error(d, true)
	if why != "":
		return _no(why)
	if not GameMaterials.has(id):
		return _no(text("bad_material", {"id": id}))
	if n == DEFAULT_COUNT:
		n = int(setting("material_step"))
	if not _amount_ok(n, "max_count"):
		return _no(text("bad_amount", {"max": GameText.num(int(setting("max_count")))}))
	GameCraft.add_material(d, id, n)
	return _yes(d, text("gave_material", {"n": GameText.num(n), "material": GameMaterials.name_of(id).to_lower()}))


static func _affixes() -> Dictionary:
	return GameLoot.data()["_affix"]


## The essences (affixes kept in a bottle) the tools can give: {items: [{id, name}], page, pages, total}.
static func essence_list(page: int = 0) -> Dictionary:
	var all: Array = []
	for id in _affixes():
		all.append({"id": str(id), "name": GameCraft._affix_label(str(id))})
	return _paged(_by_name(all), page)


static func give_essence(d: GameDynasty, id: String, n: int = 1) -> Dictionary:
	var why := tool_error(d, true)
	if why != "":
		return _no(why)
	if not _affixes().has(id):
		return _no(text("bad_essence", {"id": id}))
	if not _amount_ok(n, "max_count"):
		return _no(text("bad_amount", {"max": GameText.num(int(setting("max_count")))}))
	GameCraft.add_essence(d, id, n)
	return _yes(d, text("gave_essence", {"n": GameText.num(n), "essence": GameCraft._affix_label(id)}))


# -- the heir's life

static func extend_life(d: GameDynasty, years: int) -> Dictionary:
	var why := tool_error(d)
	if why != "":
		return _no(why)
	if not _amount_ok(years, "max_years"):
		return _no(text("bad_amount", {"max": GameText.num(int(setting("max_years")))}))
	d.heir.life_bonus += float(years)   # kept with the heir, so the span survives a save and any recomputing
	d.heir.lifespan += float(years)
	return _yes(d, text("life_longer", {"heir": d.heir.name, "n": GameText.num(years), "span": GameText.num(int(d.heir.lifespan))}))


## Takes years off the heir's span, never closer than `min_years_left` to their age (and never into a death).
static func reduce_life(d: GameDynasty, years: int) -> Dictionary:
	var why := tool_error(d)
	if why != "":
		return _no(why)
	if not _amount_ok(years, "max_years"):
		return _no(text("bad_amount", {"max": GameText.num(int(setting("max_years")))}))
	var floor_span := d.heir.age + float(setting("min_years_left"))
	if d.heir.lifespan <= floor_span:
		return _no(text("life_floor", {"heir": d.heir.name}))
	var to := maxf(floor_span, d.heir.lifespan - float(years))
	d.heir.life_bonus += to - d.heir.lifespan
	d.heir.lifespan = to
	return _yes(d, text("life_shorter", {"heir": d.heir.name, "span": GameText.num(int(d.heir.lifespan))}))


## Sets the heir's age, from their coming of age to `min_years_left` short of their span. No death roll is made for the years.
static func set_age(d: GameDynasty, age: int) -> Dictionary:
	var why := tool_error(d)
	if why != "":
		return _no(why)
	var low := int(ceil(d.heir.adult_age()))
	var high := int(floor(d.heir.lifespan - float(setting("min_years_left"))))
	if age < low or age > high:
		return _no(text("bad_age", {"low": GameText.num(low), "high": GameText.num(high)}))
	d.heir.age = float(age)
	d.heir.hazard_age = float(age)
	return _yes(d, text("aged", {"heir": d.heir.name, "age": GameText.num(age)}))


static func heal_all(d: GameDynasty) -> Dictionary:
	var why := tool_error(d, true)
	if why != "":
		return _no(why)
	for e in d.heir.diseases.duplicate():
		GameDisease.cure(d.heir, str(e["id"]))
	d.heir.full_heal()
	for m in d.party.members:
		m["diseases"] = []
	d.party.rest(d)
	return _yes(d, text("healed"))


static func full_mana(d: GameDynasty) -> Dictionary:
	var why := tool_error(d, true)
	if why != "":
		return _no(why)
	d.heir.mp = d.heir.max_mp()
	return _yes(d, text("mana", {"heir": d.heir.name}))


static func _toggle(d: GameDynasty, key: String, on: bool) -> Dictionary:
	var why := tool_error(d, true)
	if why != "":
		return _no(why)
	if on:
		d.creative[key] = true
	else:
		d.creative.erase(key)
	sync(d)
	return _yes(d, text(key + ("_on" if on else "_off"), {"heir": d.heir.name}))


## In fights the heir's health never falls below 1 while this is on.
static func set_unkillable(d: GameDynasty, on: bool) -> Dictionary:
	return _toggle(d, UNKILLABLE, on)


static func unkillable(d: GameDynasty) -> bool:
	return god(d) and _on(d, UNKILLABLE)


## The heir's experience stays where it is while this is on (the god tools' own XP and levels still work).
static func set_frozen_xp(d: GameDynasty, on: bool) -> Dictionary:
	return _toggle(d, FROZEN_XP, on)


static func frozen_xp(d: GameDynasty) -> bool:
	return god(d) and _on(d, FROZEN_XP)


# -- experience

## Runs `f` with the heir's experience thawed: the god tools' own gifts land even while it is frozen.
static func _thawed(d: GameDynasty, f: Callable) -> Variant:
	d.heir.xp_frozen = false
	var out: Variant = f.call()
	sync(d)
	return out


static func give_xp(d: GameDynasty, n: int) -> Dictionary:
	var why := tool_error(d)
	if why != "":
		return _no(why)
	if not _amount_ok(n, "max_xp"):
		return _no(text("bad_amount", {"max": GameText.num(int(setting("max_xp")))}))
	var h := d.heir
	var got: int = _thawed(d, func(): return h.gain_xp(n))
	return _yes(d, text("gave_xp", {"n": GameText.num(n), "heir": h.name, "level": GameText.num(h.level), "up": GameText.num(got)}))


static func _cap() -> int:
	return int(GameData.bal("level_cap"))


static func level_up(d: GameDynasty, n: int) -> Dictionary:
	var why := tool_error(d)
	if why != "":
		return _no(why)
	if n < 1 or n > _cap():
		return _no(text("bad_amount", {"max": GameText.num(_cap())}))
	var h := d.heir
	if h.level >= _cap():
		return _no(text("at_cap", {"heir": h.name}))
	_raise(d, mini(_cap(), h.level + n))
	return _yes(d, text("levelled", {"heir": h.name, "level": GameText.num(h.level)}))


static func _raise(d: GameDynasty, to: int) -> void:
	var h := d.heir
	_thawed(d, func():
		while h.level < to:
			h.xp = h.xp_to_next()
			h.gain_xp(0)
		return null)


## Sets the heir's level: up as if earned (points, spells and skills follow), or down (what was learned is kept).
static func set_level(d: GameDynasty, n: int) -> Dictionary:
	var why := tool_error(d)
	if why != "":
		return _no(why)
	if n < 1 or n > _cap():
		return _no(text("bad_level", {"max": GameText.num(_cap())}))
	var h := d.heir
	if n > h.level:
		_raise(d, n)
	elif n < h.level:
		h.level = n
		h.xp = 0
		h.hp = mini(h.hp, h.max_hp())
		h.mp = mini(h.mp, h.max_mp())
		return _yes(d, text("levelled_down", {"heir": h.name, "level": GameText.num(h.level)}))
	else:
		return _yes(d, text("levelled_same", {"heir": h.name, "level": GameText.num(h.level)}))
	return _yes(d, text("levelled", {"heir": h.name, "level": GameText.num(h.level)}))


# -- learning

static func feat_list(page: int = 0) -> Dictionary:
	var all: Array = []
	for id in GameFeats.ids():
		all.append({"id": str(id), "name": GameFeats.feat_name(str(id))})
	return _paged(_by_name(all), page)


static func learn_feat(d: GameDynasty, id: String) -> Dictionary:
	var why := tool_error(d)
	if why != "":
		return _no(why)
	if GameFeats.def(id).is_empty():
		return _no(text("bad_feat", {"id": id}))
	if id in d.heir.known_feats:
		return _no(text("knows", {"heir": d.heir.name, "what": GameFeats.feat_name(id)}))
	d.heir.known_feats.append(id)
	return _yes(d, text("learned", {"heir": d.heir.name, "what": GameFeats.feat_name(id)}))


static func give_feat_points(d: GameDynasty, n: int) -> Dictionary:
	var why := tool_error(d)
	if why != "":
		return _no(why)
	if not _amount_ok(n, "max_points"):
		return _no(text("bad_amount", {"max": GameText.num(int(setting("max_points")))}))
	GameFeats.sync(d.heir)
	d.heir.feat_points += n
	return _yes(d, text("feat_points", {"heir": d.heir.name, "n": GameText.num(n)}))


static func spell_list(page: int = 0) -> Dictionary:
	var all: Array = []
	for s in GameData.combat["spells"]["spells"]:
		all.append({"id": str(s["id"]), "name": str(s.get("name", s["id"]))})
	return _paged(_by_name(all), page)


static func learn_spell(d: GameDynasty, id: String) -> Dictionary:
	var why := tool_error(d)
	if why != "":
		return _no(why)
	var sp := GameCombat.spell(id)
	if sp.is_empty():
		return _no(text("bad_spell", {"id": id}))
	if id in d.heir.spells:
		return _no(text("knows", {"heir": d.heir.name, "what": str(sp.get("name", id))}))
	d.heir.spells.append(id)
	return _yes(d, text("learned", {"heir": d.heir.name, "what": str(sp.get("name", id))}))


static func give_skill_points(d: GameDynasty, n: int) -> Dictionary:
	var why := tool_error(d)
	if why != "":
		return _no(why)
	if not _amount_ok(n, "max_points"):
		return _no(text("bad_amount", {"max": GameText.num(int(setting("max_points")))}))
	GameSkillTree.sync(d.heir)
	d.heir.tree_points += n
	return _yes(d, text("skill_points", {"heir": d.heir.name, "n": GameText.num(n)}))


## The skill-tree nodes of the heir's own trees, by name.
static func skill_list(d: GameDynasty, page: int = 0) -> Dictionary:
	var all: Array = []
	if d != null and d.heir != null:
		for t in GameSkillTree.trees_of(d.heir):
			for id in GameSkillTree.nodes_of(str(t)):
				all.append({"id": str(id), "name": GameSkillTree.node_name(str(id))})
	return _paged(_by_name(all), page)


## A free rank of a node of the heir's own skill trees (carried as if in the blood), up to its highest rank.
static func learn_skill(d: GameDynasty, id: String) -> Dictionary:
	var why := tool_error(d)
	if why != "":
		return _no(why)
	var h := d.heir
	if not GameSkillTree.usable(h, id):
		return _no(text("bad_skill", {"id": id, "heir": h.name}))
	if GameSkillTree.rank(h, id) >= GameSkillTree.max_rank(id):
		return _no(text("skill_full", {"what": GameSkillTree.node_name(id)}))
	h.tree_free[id] = int(h.tree_free.get(id, 0)) + 1
	GameSkillTree.changed(h)
	return _yes(d, text("learned", {"heir": h.name, "what": GameSkillTree.node_name(id)}))


static func trait_list(page: int = 0) -> Dictionary:
	var all: Array = []
	for id in GameData.traits:
		all.append({"id": str(id), "name": GameData.trait_name(str(id))})
	return _paged(_by_name(all), page)


## Gives the heir a trait (a blessing, a bloodline, even a curse), as the house's own events do.
static func add_trait(d: GameDynasty, id: String) -> Dictionary:
	var why := tool_error(d)
	if why != "":
		return _no(why)
	var h := d.heir
	if not GameData.traits.has(id):
		return _no(text("bad_trait", {"id": id}))
	if id in h.traits:
		return _no(text("knows", {"heir": h.name, "what": GameData.trait_name(id)}))
	d._add_trait(h, id)
	h.refresh_derived()   # the span follows the trait, with the god tools' own years (GameHeir.life_bonus) on top
	return _yes(d, text("trait_given", {"heir": h.name, "what": GameData.trait_name(id)}))


# -- monsters

## The wild creatures the tools can call up (no farm animal, no legend, none of the sea, which only swim), by name.
static func creature_list(page: int = 0) -> Dictionary:
	var all: Array = []
	for c in GameData.creatures:
		if not bool(c.get("farm", false)) and not bool(c.get("boss", false)) and not bool(c.get("sea", false)) and not bool(c.get("deep", false)) and not bool(c.get("under", false)):
			all.append({"id": str(c["id"]), "name": str(c["name"])})
	return _paged(_by_name(all), page)


## The legends (creatures with `boss`), by name.
static func legend_list(page: int = 0) -> Dictionary:
	var all: Array = []
	for c in GameData.creatures:
		if bool(c.get("boss", false)):
			all.append({"id": str(c["id"]), "name": str(c["name"])})
	return _paged(_by_name(all), page)


static func _creature(id: String, boss: bool) -> Dictionary:
	for c in GameData.creatures:
		if str(c["id"]) == id and not bool(c.get("farm", false)) and not bool(c.get("sea", false)) and not bool(c.get("deep", false)) and not bool(c.get("under", false)) and bool(c.get("boss", false)) == boss:
			return c
	return {}


## Calls up a creature. With the open world's sandbox (on its ground floor, outdoors) it appears on free ground within
## `spawn_range` of the heir as a creature of the world; anywhere else it comes straight into a fight (start_encounter).
static func spawn(d: GameDynasty, id: String, sb: GameSandbox = null) -> Dictionary:
	var why := tool_error(d)
	if why != "":
		return _no(why)
	var c := _creature(id, false)
	if c.is_empty():
		return _no(text("bad_creature", {"id": id}))
	var nm := str(c["name"]).to_lower()
	if _outdoors(sb) and GameBehaviour.data()["creatures"].has(id):
		var t := _free_near(sb)
		if t == GameWorldGen.NOWHERE:
			return _no(text("spawn_no_room"))
		var agent := GameBehaviour.new_agent(sb.next_uid, id, float(t.x) + 0.5, float(t.y) + 0.5)
		agent["level"] = maxi(1, d.heir.level)
		sb.creatures.append(agent)
		sb.next_uid += 1
		return _yes(d, text("spawned", {"creature": nm, "heir": d.heir.name}))
	if d.has_pending_event():
		return _no(text("event_waiting"))
	if d.start_encounter([id]) == null:
		return _no(text("bad_creature", {"id": id}))
	return _yes(d, text("spawn_fight", {"creature": nm, "heir": d.heir.name}))


static func _outdoors(sb: GameSandbox) -> bool:
	return sb != null and sb.space == "world" and sb.heir_y == GameBuild.SURFACE


## A tile a ground creature can stand on within `spawn_range` of the heir, nearest that distance first, searched in a fixed order (no dice).
static func _free_near(sb: GameSandbox) -> Vector2i:
	var ground := GamePath.world_ground(sb.d)
	var want := float(setting("spawn_range"))
	var reach := int(setting("spawn_search"))
	var best := GameWorldGen.NOWHERE
	var best_d := INF
	var taken := {}
	for a in sb.creatures:
		taken[Vector2i(floori(float(a["x"])), floori(float(a["z"])))] = true
	for dz in range(-reach, reach + 1):
		for dx in range(-reach, reach + 1):
			var t := sb.heir + Vector2i(dx, dz)
			var far := Vector2(dx, dz).length()
			if far < 2.0 or taken.has(t) or not GameWorldGen.in_world(t.x, t.y):
				continue
			if not GamePath.passable(ground, Vector3i(t.x, -1, t.y), {"water": false, "ignore_blocks": false}):
				continue
			var score := absf(far - want)
			if score < best_d:
				best_d = score
				best = t
	return best


## Starts a fight with any legend, stirring or not, slain or not, in its own form (a legend's fight, as start_legend_at makes it).
static func boss(d: GameDynasty, id: String) -> Dictionary:
	var why := _quiet_error(d)
	if why != "":
		return _no(why)
	var c := _creature(id, true)
	if c.is_empty():
		return _no(text("bad_legend", {"id": id}))
	d._begin_battle([d._make_enemy(c, 1.0, 1.0, int(c.get("min_level", 1)))], "legend")
	return _yes(d, text("legend", {"creature": str(c["name"]), "heir": d.heir.name}))


## Wins the fight now on: every foe still standing falls, and the fight is settled as a victory (its rewards as ever).
static func win_fight(d: GameDynasty) -> Dictionary:
	var down := defeat_foes(d)
	if not bool(down["ok"]):
		return down
	var msgs := d.finish_battle()
	var line := text("won", {"heir": d.heir.name})
	d._say(line)
	return {"ok": true, "message": line, "lines": msgs}


## Every foe of the fight now on falls and the fight is won, but not yet settled: the battle screen calls this
## through its own action path, so its victory, loot and result come next as after any win (`win_fight` settles too).
static func defeat_foes(d: GameDynasty) -> Dictionary:
	var why := tool_error(d, true)
	if why != "":
		return _no(why)
	if d.battle == null or d.battle.is_over():
		return _no(text("no_fight"))
	var b := d.battle
	for e in b.enemies:
		if int(e["hp"]) > 0:
			e["hp"] = 0
	b.reaction = {}
	b._won()
	return {"ok": true, "message": text("won", {"heir": d.heir.name})}


## Kills every monster: the fight now on is won, or in the open world every creature round the heir is gone.
static func kill_all(d: GameDynasty, sb: GameSandbox = null) -> Dictionary:
	var why := tool_error(d, true)
	if why != "":
		return _no(why)
	if d.battle != null:
		return win_fight(d)
	if sb == null or sb.space != "world":
		return _no(text("nothing_to_kill"))
	var n := sb.creatures.size()
	sb.creatures = []
	return _yes(d, text("killed_one") if n == 1 else text("killed", {"n": GameText.num(n)}))


## Fills the open world round the heir with its creatures again, at once (the breather after a fight is set aside).
static func respawn(d: GameDynasty, sb: GameSandbox = null) -> Dictionary:
	var why := tool_error(d)
	if why != "":
		return _no(why)
	if sb == null or sb.space != "world":
		return _no(text("no_world"))
	var before := sb.creatures.size()
	sb.rest_until = 0.0
	var cap := int(GameSandbox.setting("max_creatures"))
	for i in cap:
		sb.refresh()
	if sb.creatures.size() < cap:   # the world's thinning set aside: any tile round the heir that would spawn a creature does
		_fill(sb, cap)
	var came := sb.creatures.size() - before
	return _yes(d, text("respawned_one") if came == 1 else text("respawned", {"n": GameText.num(came)}))


## Puts creatures on the tiles round the heir that spawn one (GameSpawn.spawn_at, keyed on the seed and tile, never the dynasty's
## dice), nearest first, until there are `cap`; never in a town, a smoke cloud or on a creature.
static func _fill(sb: GameSandbox, cap: int) -> void:
	var d := sb.d
	var night := GameDay.is_night(d)
	var radius := int(GameSandbox.setting("radius"))
	var taken := {}
	for a in sb.creatures:
		taken[Vector2i(floori(float(a["x"])), floori(float(a["z"])))] = true
	var spots: Array = []
	for dz in range(-radius, radius + 1):
		for dx in range(-radius, radius + 1):
			var t := sb.heir + Vector2i(dx, dz)
			if Vector2(dx, dz).length() < 2.0 or taken.has(t) or not GameWorldGen.in_world(t.x, t.y) or GameSandbox.in_town(t.x, t.y):
				continue
			if GameSmoke.covers(d, float(t.x) + 0.5, float(t.y) + 0.5):
				continue
			var id := GameSpawn.spawn_at(d, t.x, -1, t.y, 0, night)
			if id != "":
				spots.append([Vector2(dx, dz).length(), t, id])
	spots.sort_custom(func(p, q): return p[0] < q[0] if p[0] != q[0] else (p[1].x < q[1].x if p[1].x != q[1].x else p[1].y < q[1].y))
	for s in spots:
		if sb.creatures.size() >= cap:
			break
		var t: Vector2i = s[1]
		var agent := GameBehaviour.new_agent(sb.next_uid, str(s[2]), float(t.x) + 0.5, float(t.y) + 0.5)
		agent["level"] = GameLevels.level_for(d, t.x, t.y)
		GameBeastLife.born(sb, agent)
		sb.creatures.append(agent)
		sb.next_uid += 1


# -- the world

static func hours() -> Array:
	return setting("hours")


## Moves the world's clock forward to the next time it is `hour` (0 to under 24): the day's seconds only, no years pass.
static func set_hour(d: GameDynasty, hour: float) -> Dictionary:
	var why := tool_error(d)
	if why != "":
		return _no(why)
	if not is_finite(hour) or hour < 0.0 or hour >= 24.0:
		return _no(text("bad_hour"))
	var span := float(GameDay.setting("day_seconds"))
	var ahead := fposmod(hour / 24.0 - GameDay.phase(d), 1.0)
	# a hundredth of a game minute past the hour, so float rounding never shows the minute before it (22 read as 21:59)
	d.world_seconds = maxf(0.0, d.world_seconds + ahead * span + span / 144000.0)
	var nm := ""
	for h in hours():
		if is_equal_approx(float(h["hour"]), hour):
			nm = str(h["name"])
	return _yes(d, text("set_hour", {"name": nm if nm != "" else GameDay.time_text(d)}))


static func weathers() -> Array:
	return GameData.world["weather"].map(func(w): return str(w["id"]))


static func set_weather(d: GameDynasty, id: String) -> Dictionary:
	var why := tool_error(d)
	if why != "":
		return _no(why)
	if id not in weathers():
		return _no(text("bad_weather", {"id": id}))
	d.world.weather_id = id
	return _yes(d, text("set_weather", {"weather": str(d.world.weather().get("name", id)).to_lower()}))


## Every place of the world becomes known, as a bought map makes it (charted), so the map and the roads show them all.
static func reveal(d: GameDynasty) -> Dictionary:
	var why := tool_error(d)
	if why != "":
		return _no(why)
	var n := d.world.chart(GameData.world["locations"].map(func(l): return str(l["id"])))
	return _yes(d, text("revealed", {"n": GameText.num(n)}))


static func towns() -> Array:
	return GameTravel.towns()


## Puts the heir at a town's gate at once: no fare, no time. With the open world's sandbox it is the booking's arrival
## (GameTravel.arrival_tile, _arrive), else the family's place becomes the town and the open world starts at its gate.
static func teleport(d: GameDynasty, id: String, sb: GameSandbox = null) -> Dictionary:
	var why := _quiet_error(d)
	if why != "":
		return _no(why)
	if not GameTravel.is_town(id):
		return _no(text("bad_town", {"id": id}))
	var line := text("teleported", {"heir": d.heir.name, "town": GameTravel.name_of(id)})
	if sb != null:
		if not _outdoors(sb):
			return _no(text("indoors"))
		var to := GameTravel.arrival_tile(sb.heir, id)
		sb.cancel_walk()
		sb.heir = to
		sb.creatures = []
		sb.armed = {}
		sb.companions = GameCompanions.agents_for(d, float(to.x) + 0.5, float(to.y) + 0.5)
		sb._arrive()
		sb.refresh()
		sb.remember()
		sb.log.append({"kind": "travel", "text": line})
	else:
		var from := GameWorldGen.NOWHERE
		if not d.sandbox_at.is_empty():
			from = Vector2i(int(d.sandbox_at["x"]), int(d.sandbox_at["z"]))
		if from == GameWorldGen.NOWHERE:
			from = GameTravel.anchor_tile(str(d.world.location))
		var to := GameTravel.arrival_tile(from, id)
		var first: bool = id not in d.world.visited
		d.world.visit(id)
		var msgs: Array = []
		if first:
			var dest := GameWorld.place(id)
			msgs.append(GameMessages.text("life", "no_one_walked", {"house": d.dynasty_name, "dest": dest["name"], "description": dest.get("description", "")}))
		d.quests.on_arrive(d, id, msgs)
		for m in msgs:
			d._say(str(m))
		d.sandbox_at = {"x": to.x, "z": to.y, "gen": d.gen, "place": id}
		d.under.erase("at")   # (and up out of the underworld, if they were in it)
	if GameTravel.pin_place(d) == id:
		GameTravel.clear_pin(d)
	return _yes(d, line)


## Raises a track of the family house (hall, yard, ranch, smithy) by `n` levels, free, up to its top.
static func house_level(d: GameDynasty, track: String, n: int = 1) -> Dictionary:
	var why := tool_error(d)
	if why != "":
		return _no(why)
	if track not in GameHouse.TRACKS:
		return _no(text("bad_track", {"id": track, "tracks": ", ".join(GameHouse.TRACKS)}))
	if n < 1 or n > GameHouse.max_level():
		return _no(text("bad_amount", {"max": GameText.num(GameHouse.max_level())}))
	var lv := GameHouse.level(d, track)
	if lv >= GameHouse.max_level():
		return _no(text("track_top", {"track": GameHouse.track_name(track)}))
	d.house[track] = mini(GameHouse.max_level(), lv + n)
	return _yes(d, text("track_up", {"track": GameHouse.track_name(track), "level": GameText.num(GameHouse.level(d, track))}))


## The heir steps aside and the house chooses the next heir (the succession screen), whatever their age.
static func pass_torch(d: GameDynasty) -> Dictionary:
	var why := _quiet_error(d)
	if why != "":
		return _no(why)
	var line := text("torch", {"heir": d.heir.name, "house": d.dynasty_name})
	d._say(line)
	d._die("stepped down")
	return {"ok": true, "message": line}


# ---------------------------------------------------------------- the console

## Whether a typed word is a whole number that fits (a longer one would overflow, and the engine complains).
static func _whole(word: String) -> bool:
	return word.is_valid_int() and word.length() <= 18


## The console's commands, in the order `help` lists them (each with its line in creative.json `commands`).
const COMMANDS := ["help", "gold", "item", "potions", "material", "essence", "life", "age", "heal", "mana", "unkillable", "peaceful", "xp",
	"levelup", "level", "freeze_xp", "feat", "featpoints", "spell", "skill", "skillpoints", "trait", "kill_all", "respawn", "spawn",
	"boss", "win", "time", "weather", "reveal", "tp", "house", "torch"]


## Runs one typed command (`gold 500`, `tp kingshold`, `life +20`...) through the same tools: {ok, message}. An unknown command
## or a bad argument is refused with the reason; `help` lists them. `sb` is the open world's, when the console is over the map.
static func run_command(d: GameDynasty, line: String, sb: GameSandbox = null) -> Dictionary:
	var why := tool_error(d, true)
	if why != "":
		return _no(why)
	var words := Array(line.strip_edges().split(" ", false))
	if words.is_empty():
		return _no(text("cmd_empty"))
	var cmd := str(words[0]).to_lower()
	var args: Array = words.slice(1)
	if cmd not in COMMANDS:
		return _no(text("cmd_unknown", {"cmd": cmd}))
	var want: int = int(data()["commands"][cmd]["args"])
	var opt: int = int(data()["commands"][cmd].get("optional", 0))
	if args.size() < want or args.size() > want + opt:
		return _no(text("cmd_usage", {"usage": str(data()["commands"][cmd]["usage"])}))
	var a0 := str(args[0]) if args.size() > 0 else ""
	match cmd:
		"help":
			var parts: Array = []
			for c in COMMANDS:
				parts.append(str(data()["commands"][c]["usage"]))
			return {"ok": true, "message": text("cmd_help", {"list": "; ".join(parts)})}
		"gold", "potions", "xp", "levelup", "level", "featpoints", "skillpoints", "age":
			if not _whole(a0):
				return _no(text("cmd_number", {"arg": a0}))
			var n := int(a0)
			match cmd:
				"gold": return give_gold(d, n)
				"potions": return give_potions(d, n)
				"xp": return give_xp(d, n)
				"levelup": return level_up(d, n)
				"level": return set_level(d, n)
				"featpoints": return give_feat_points(d, n)
				"skillpoints": return give_skill_points(d, n)
				_: return set_age(d, n)
		"item": return give_item(d, a0)
		"material", "essence", "house":
			var n := DEFAULT_COUNT if cmd == "material" else 1
			if args.size() > 1:
				if not _whole(str(args[1])):
					return _no(text("cmd_number", {"arg": str(args[1])}))
				n = int(args[1])
			match cmd:
				"material": return give_material(d, a0, n)
				"essence": return give_essence(d, a0, n)
				_: return house_level(d, a0, n)
		"life":
			if not (a0.begins_with("+") or a0.begins_with("-")) or not _whole(a0.substr(1)):
				return _no(text("cmd_life"))
			var y := int(a0.substr(1))
			return extend_life(d, y) if a0.begins_with("+") else reduce_life(d, y)
		"heal": return heal_all(d)
		"mana": return full_mana(d)
		"unkillable", "freeze_xp", "peaceful":
			var on := not (unkillable(d) if cmd == "unkillable" else (peaceful(d) if cmd == "peaceful" else frozen_xp(d)))   # no word flips it
			if a0 != "":
				if a0.to_lower() not in ["on", "off"]:
					return _no(text("cmd_on_off"))
				on = a0.to_lower() == "on"
			if cmd == "peaceful":
				return set_peaceful(d, on)
			return set_unkillable(d, on) if cmd == "unkillable" else set_frozen_xp(d, on)
		"feat": return learn_feat(d, a0)
		"spell": return learn_spell(d, a0)
		"skill": return learn_skill(d, a0)
		"trait": return add_trait(d, a0)
		"kill_all": return kill_all(d, sb)
		"respawn": return respawn(d, sb)
		"spawn": return spawn(d, a0, sb)
		"boss": return boss(d, a0)
		"win": return win_fight(d)
		"time":
			if not a0.is_valid_float() or not is_finite(float(a0)):
				return _no(text("cmd_number", {"arg": a0}))
			return set_hour(d, float(a0))
		"weather": return set_weather(d, a0.to_lower())
		"reveal": return reveal(d)
		"tp": return teleport(d, a0.to_lower(), sb)
		"torch": return pass_torch(d)
	return _no(text("cmd_unknown", {"cmd": cmd}))


# ---------------------------------------------------------------- the data

static func validate() -> Array:
	var bad: Array = []
	var dat := data()
	for k in ["settings", "switches", "text"]:
		if typeof(dat.get(k)) != TYPE_DICTIONARY:
			bad.append("creative.json has no '%s'" % k)
	if not bad.is_empty():
		return bad
	var s: Dictionary = dat["settings"]
	for k in ["gold_steps", "level_steps", "xp_steps", "life_steps", "potion_steps", "point_steps"]:
		var list: Variant = s.get(k)
		if typeof(list) != TYPE_ARRAY or (list as Array).is_empty():
			bad.append("creative: '%s' must list at least one step" % k)
			continue
		for n in list:
			if typeof(n) not in [TYPE_INT, TYPE_FLOAT] or float(n) != floorf(float(n)) or int(n) < 1:
				bad.append("creative: a step of '%s' must be a whole number of at least 1 (%s)" % [k, str(n)])
	for k in ["material_step", "item_page", "spawn_range", "spawn_search"]:
		if typeof(s.get(k)) not in [TYPE_INT, TYPE_FLOAT] or float(s[k]) < 1.0:
			bad.append("creative: '%s' must be a number of at least 1" % k)
	if typeof(s.get("spawn_range")) in [TYPE_INT, TYPE_FLOAT] and typeof(s.get("spawn_search")) in [TYPE_INT, TYPE_FLOAT] and float(s["spawn_range"]) > float(s["spawn_search"]):
		bad.append("creative: spawn_range must be within spawn_search")
	var hs: Variant = s.get("hours")
	if typeof(hs) != TYPE_ARRAY or (hs as Array).is_empty():
		bad.append("creative: 'hours' must list at least one hour")
	else:
		for h in hs:
			if typeof(h) != TYPE_DICTIONARY or str(h.get("name", "")).strip_edges() == "" or typeof(h.get("hour")) not in [TYPE_INT, TYPE_FLOAT] or float(h["hour"]) < 0.0 or float(h["hour"]) >= 24.0:
				bad.append("creative: an hour needs a name and an hour from 0 to under 24 (%s)" % str(h))
	for k in SWITCHES:
		var o: Variant = dat["switches"].get(k)
		if typeof(o) != TYPE_DICTIONARY:
			bad.append("creative: the switch '%s' is missing" % k)
			continue
		for part in ["name", "about", "active"]:
			if str(o.get(part, "")).strip_edges() == "":
				bad.append("creative: the switch '%s' has no '%s'" % [k, part])
	for k in dat["switches"]:
		if str(k) not in SWITCHES:
			bad.append("creative: '%s' is not a switch the game has" % k)
	for k in _text_keys():
		if str(dat["text"].get(k, "")).strip_edges() == "":
			bad.append("creative: the text '%s' is missing" % k)
	var cmds: Variant = dat.get("commands")
	if typeof(cmds) != TYPE_DICTIONARY:
		bad.append("creative.json has no 'commands'")
	else:
		for c in COMMANDS:
			var row: Variant = cmds.get(c)
			if typeof(row) != TYPE_DICTIONARY or typeof(row.get("args")) not in [TYPE_INT, TYPE_FLOAT] or int(row["args"]) < 0 or str(row.get("usage", "")).strip_edges() == "":
				bad.append("creative: the command '%s' needs args (0 or more) and a usage line" % c)
			elif typeof(row.get("optional", 0)) not in [TYPE_INT, TYPE_FLOAT] or int(row.get("optional", 0)) < 0:
				bad.append("creative: the command '%s' has a bad 'optional'" % c)
		for c in cmds:
			if str(c) not in COMMANDS:
				bad.append("creative: '%s' is not a command the console knows" % c)
	for k in ["max_gold", "max_count", "max_years", "max_xp", "max_points"]:
		if typeof(s.get(k)) not in [TYPE_INT, TYPE_FLOAT] or float(s[k]) < 1.0:
			bad.append("creative: '%s' must be a number of at least 1" % k)
	if typeof(s.get("min_years_left")) not in [TYPE_INT, TYPE_FLOAT] or float(s["min_years_left"]) < 1.0:
		bad.append("creative: 'min_years_left' must be at least 1 (a tool never ends a life)")
	return bad


## Every text key the game asks of creative.json: those its code names in a text("...") call and the screens in a
## GameCreative.text("...") call, and the god tools' switch lines, which are named by joining.
static func _text_keys() -> Array:
	var keys := {}
	var own := RegEx.new()
	own.compile("(?<![A-Za-z_.])text\\(\"([a-z_]+)\"")
	var theirs := RegEx.new()
	theirs.compile("GameCreative\\.text\\(\"([a-z_]+)\"")
	for m in own.search_all(FileAccess.get_file_as_string("res://core/game/game_creative.gd")):
		keys[m.get_string(1)] = true
	for f in ["res://ui/play/creative_panel.gd", "res://ui/play/creative_mode_panel.gd", "res://ui/play/life_screen.gd",
			"res://ui/play/title_screen.gd", "res://ui/play/sandbox_screen.gd"]:
		for m in theirs.search_all(FileAccess.get_file_as_string(f)):
			keys[m.get_string(1)] = true
	for k in TOGGLES:
		keys[k + "_on"] = true
		keys[k + "_off"] = true
	return keys.keys()
