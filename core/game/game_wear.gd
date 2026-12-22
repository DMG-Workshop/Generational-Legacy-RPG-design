## Gear wear and repair (roadmap item 44; data/items/wear.json, checked by tools/check_data.gd). The weapon and the armour the heir wears
## wear a little in every fight (`after_battle`, called by GameDynasty.finish_battle); badly worn they give only a share of their bonuses
## (GameHeir.trait_total asks `share_of`) until a forge mends them for gold: a town's, or the family's own. Nothing ever breaks or
## vanishes, and a unique piece (an heirloom) is mended for whatever gold there is. The wear is GameHeir.gear_wear ({item id: points},
## whole numbers, saved only when there is any; two copies of one id share it); it passes to the next heir with the gear. No dice.
## Only a house founded under these rules (GameDynasty.gear_gen above 0) wears its gear: in a save from before, everything stays in full
## condition, so old saves, old replays and the seeded digests play as they did.
class_name GameWear
extends RefCounted

const PATH := "res://data/items/wear.json"

## The newest of the gear's rules (GameDynasty.gear_gen), which every new house gets.
const GEAR_GEN := 1

static var _cache: Dictionary = {}


static func data() -> Dictionary:
	if _cache.is_empty():
		_cache = GameData.load_json(PATH)
	return _cache


static func setting(key: String) -> Variant:
	return data()["settings"][key]


static func text(key: String, vals: Dictionary = {}) -> String:
	return str(data()["text"][key]).format(vals)


## A saved gear_gen made safe: anything else is 0, the rules the save was made with.
static func load_gear_gen(v: Variant) -> int:
	return GameLoad.whole(v, 0, 0, GEAR_GEN)


static func full() -> int:
	return int(setting("full"))


# ---------------------------------------------------------------- condition

## Whether this is a thing that wears (a weapon or armour; trinkets do not).
static func wears(id: String) -> bool:
	return id != "" and GameItems.slot_of(id) in setting("slots")


## The points of wear on a piece, 0 (as new) to `full`.
static func wear_of(h: GameHeir, id: String) -> int:
	return clampi(int(h.gear_wear.get(id, 0)), 0, full())


## The band (`bands` of the data) a wear falls in.
static func band_of(wear: int) -> Dictionary:
	var out: Dictionary = data()["bands"][0]
	for b in data()["bands"]:
		if float(wear) >= float(b["from"]) * float(full()):
			out = b
	return out


## The condition of a piece as a percentage: 100 as new, 0 worn out.
static func condition(h: GameHeir, id: String) -> int:
	return int(ceil(100.0 * float(full() - wear_of(h, id)) / float(full())))


## The share of its bonuses a piece gives now: exactly 1 until it is badly worn.
static func share_of(h: GameHeir, id: String) -> float:
	return float(band_of(wear_of(h, id))["share"]) if h.gear_wear.has(id) else 1.0


static func is_bad(h: GameHeir, id: String) -> bool:
	return share_of(h, id) < 1.0


## What an item's details say of its condition ("" for what does not wear, and in a house from before these rules).
static func line(d: GameDynasty, id: String) -> String:
	if d == null or d.gear_gen <= 0 or not wears(id) or not _held(d.heir, id):
		return ""
	var out := text("condition", {"pct": condition(d.heir, id), "band": band_of(wear_of(d.heir, id))["name"]})
	return out if not is_bad(d.heir, id) else out + " " + text("weaker", {"share": _share_text(d.heir, id)})


## "72%, sound" for a row that has little room ("17%, badly worn: gives 80% of its bonuses"), "" as for `line`.
static func short(d: GameDynasty, id: String) -> String:
	if line(d, id) == "":
		return ""
	return text("condition_bad" if is_bad(d.heir, id) else "condition_short", {"pct": condition(d.heir, id), "band": band_of(wear_of(d.heir, id))["name"], "share": _share_text(d.heir, id)})


## The warning the screens show while something worn is badly worn, "" when nothing is.
static func note(d: GameDynasty) -> String:
	if d.heir.gear_wear.is_empty():
		return ""
	var bad: Array = []
	for slot in setting("slots"):
		var id := GameItems.equipped(d.heir, str(slot))
		if id != "" and is_bad(d.heir, id):
			bad.append(id)
	if bad.is_empty():
		return ""
	if bad.size() > 1:
		return text("warn_two", {"first": GameItems.item_name(bad[0]), "second": GameItems.item_name(bad[1])})
	return text("warn", {"name": GameItems.item_name(bad[0]), "band": band_of(wear_of(d.heir, bad[0]))["name"]})


static func _share_text(h: GameHeir, id: String) -> String:
	return str(int(round(share_of(h, id) * 100.0)))


static func _held(h: GameHeir, id: String) -> bool:
	return GameItems.owns(h, id) or GameBags.where(h, id) != null


# ---------------------------------------------------------------- wearing out

## A fight is over: what the heir wore in it wears a little, more in a defeat. The lines to tell (a piece just gone from sound to badly
## worn, or worn out). Nothing in a house from before these rules.
static func after_battle(d: GameDynasty, result: String) -> Array:
	var out: Array = []
	if d.gear_gen <= 0:
		return out
	var h := d.heir
	prune(h)
	var points := int(setting("per_fight")) + (int(setting("per_defeat")) if result == "defeat" else 0)
	for slot in setting("slots"):
		var id := GameItems.equipped(h, str(slot))
		if id == "" or not wears(id):
			continue
		var before := share_of(h, id)
		_set_wear(h, id, wear_of(h, id) + points)
		if share_of(h, id) < before and d.state == "life":
			out.append(text("got_bad", {"h": h.name, "name": GameItems.item_name(id), "band": band_of(wear_of(h, id))["name"], "share": _share_text(h, id)}))
	return out


## Sets a piece's wear; health and mana keep their share when its bonuses change with it (as when gear is changed).
static func _set_wear(h: GameHeir, id: String, points: int) -> void:
	var before := share_of(h, id)
	var keep := GameItems._vitals(h)
	if points <= 0:
		h.gear_wear.erase(id)
	else:
		h.gear_wear[id] = mini(points, full())
	if share_of(h, id) != before:
		GameItems._restore_vitals(h, keep)


## Forgets the wear of what the heir no longer has.
static func prune(h: GameHeir) -> void:
	for id in h.gear_wear.keys():
		if not _held(h, str(id)):
			h.gear_wear.erase(id)


## Forgets the wear of one id when no copy of it is left (sold, dropped), so one bought later is new.
static func forget(h: GameHeir, id: String) -> void:
	if h.gear_wear.has(id) and not _held(h, id):
		h.gear_wear.erase(id)


## A piece became another (an enchantment gave it a new id): the wear goes with it.
static func rename(h: GameHeir, old_id: String, new_id: String) -> void:
	if not h.gear_wear.has(old_id):
		return
	var w := wear_of(h, old_id)
	forget(h, old_id)
	h.gear_wear[new_id] = maxi(w, wear_of(h, new_id))


# ---------------------------------------------------------------- repair

## The pieces the heir has that could do with mending: what is worn first, then the pack ([ids], each once).
static func worn_pieces(d: GameDynasty) -> Array:
	var out: Array = []
	if d.gear_gen <= 0 or d.heir.gear_wear.is_empty():
		return out
	for slot in setting("slots"):
		var id := GameItems.equipped(d.heir, str(slot))
		if id != "" and wear_of(d.heir, id) > 0 and id not in out:
			out.append(id)
	for id in d.heir.inventory:
		if wear_of(d.heir, str(id)) > 0 and str(id) not in out:
			out.append(str(id))
	return out


static func is_heirloom(id: String) -> bool:
	return bool(GameItems.item_def(id).get("unique", false))


## The gold a forge asks to mend a piece now (0 when it is as new). `forge` is "" for a town's, "home" for the family's own (GameCraft.plan).
static func cost(d: GameDynasty, id: String, forge: String = "") -> int:
	var w := wear_of(d.heir, id)
	if w <= 0:
		return 0
	var def := GameItems.item_def(id)
	var value := maxf(float(def.get("price", 0)), float(setting("tier_value")) * float(def.get("tier", 1)))
	var fee := value * float(setting("repair_share")) * float(w) / float(full()) * GameItems.price_mult(d) * GameSubclass.perk(d.heir, "forge_fee_mult") * GameHouse.smithy_fee_mult(d)
	if forge == "home":
		fee *= float(GameCraft.setting("home_fee_mult"))
	var gold := maxi(1, int(round(fee)))
	return mini(gold, maxi(0, d.heir.gold)) if is_heirloom(id) else gold   # an heirloom is never turned away


## Why a piece cannot be mended here now, "" when it can.
static func why_not(d: GameDynasty, id: String, forge: String = "") -> String:
	var h := d.heir
	if d.state != "life" or d.battle != null:
		return text("not_now")
	if not GameItems.owns(h, id):
		return text("not_carried", {"h": h.name, "name": GameItems.item_name(id)})
	if wear_of(h, id) <= 0:
		return text("no_need", {"name": GameItems.item_name(id)})
	if forge != "home" and not d.world.has_service(str(setting("needs_service"))):
		return text("no_forge")
	if h.gold < cost(d, id, forge):
		return text("no_gold", {"name": GameItems.item_name(id), "need": GameText.num(cost(d, id, forge))})
	return ""


## Mends a piece: the gold is paid and it is as new. Returns {ok, text}.
static func repair(d: GameDynasty, id: String, forge: String = "") -> Dictionary:
	var why := why_not(d, id, forge)
	if why != "":
		return {"ok": false, "text": why}
	var gold := cost(d, id, forge)
	d.heir.gold -= gold
	_set_wear(d.heir, id, 0)
	return {"ok": true, "text": text("mended", {"h": d.heir.name, "name": GameItems.item_name(id), "gold": GameText.num(gold)})}


## Whether the family has a forge of its own built (a room to craft in, GameBuild).
static func has_home_forge(d: GameDynasty) -> bool:
	for room in GameBuild.rooms_all(d):
		var use: Variant = GameBuild.room_type(d, room).get("use")
		if typeof(use) == TYPE_DICTIONARY and str(use.get("kind", "")) == "craft":
			return true
	return false


## The autopilot has what it wears mended at a town's forge once it is badly worn, when that leaves it its reserve.
static func bot_tick(d: GameDynasty) -> void:
	if d.heir.gear_wear.is_empty() or not d.world.has_service(str(setting("needs_service"))):
		return
	for slot in setting("slots"):
		var id := GameItems.equipped(d.heir, str(slot))
		if id != "" and is_bad(d.heir, id) and d.heir.gold - cost(d, id) >= GameItems.bot_reserve(d) and why_not(d, id) == "":
			d._say(str(repair(d, id)["text"]))


# ---------------------------------------------------------------- saves and checks

## The wear as it is saved: its ids in a fixed order.
static func to_dict(h: GameHeir) -> Dictionary:
	var out := {}
	var ids := h.gear_wear.keys()
	ids.sort()
	for id in ids:
		out[id] = h.gear_wear[id]
	return out


## Saved wear made safe: only weapons and armour the game knows, whole points from 1 to `full`; anything else counts as in full condition.
static func load_state(v: Variant) -> Dictionary:
	var out := {}
	var raw := GameLoad.dict(v)
	for id in raw:
		var w := GameLoad.whole(raw[id], 0, 0, full())
		if w > 0 and wears(str(id)):
			out[str(id)] = w
	return out


static func validate() -> Array:
	var bad: Array = []
	var dat := data()
	if typeof(dat.get("settings")) != TYPE_DICTIONARY or typeof(dat.get("text")) != TYPE_DICTIONARY or typeof(dat.get("bands")) != TYPE_ARRAY or (dat.get("bands") as Array).is_empty():
		return ["wear.json: needs settings, bands and text"]
	var s: Dictionary = dat["settings"]
	for k in ["full", "per_fight", "per_defeat", "repair_share", "tier_value"]:
		if not GameLoad.is_num(s.get(k)) or float(s[k]) < 0.0:
			bad.append("wear.json: settings.%s must be a number, 0 or more" % k)
	if typeof(s.get("slots")) != TYPE_ARRAY or (s["slots"] as Array).is_empty() or (s["slots"] as Array).any(func(x): return str(x) not in GameItems.SLOTS):
		bad.append("wear.json: settings.slots must list worn slots")
	if not bad.is_empty():
		return bad
	if int(s["full"]) < 10:
		bad.append("wear.json: settings.full must be at least 10 (gear must not wear out in a few fights)")
	if float(s["repair_share"]) > 0.5:
		bad.append("wear.json: settings.repair_share must be at most 0.5 (mending is cheaper than buying)")
	GameData.load_all()
	if not GameData.world["locations"].any(func(l): return str(s.get("needs_service", "")) in l.get("services", [])):
		bad.append("wear.json: no place has the service '%s'" % str(s.get("needs_service", "")))
	var from := -1.0
	var share := 1.0
	for b in dat["bands"]:
		if typeof(b) != TYPE_DICTIONARY or str(b.get("name", "")) == "" or not GameLoad.is_num(b.get("from")) or not GameLoad.is_num(b.get("share")):
			bad.append("wear.json: every band needs a name, a from and a share")
			continue
		if float(b["from"]) <= from or float(b["from"]) > 1.0 or (from < 0.0 and float(b["from"]) != 0.0):
			bad.append("wear.json: the bands must rise from 0 to at most 1 (%s)" % b["name"])
		if float(b["share"]) > share or float(b["share"]) < 0.5 or (from < 0.0 and float(b["share"]) != 1.0):
			bad.append("wear.json: a band's share must fall from 1 and stay at 0.5 or more (%s)" % b["name"])
		from = float(b["from"])
		share = float(b["share"])
	for k in ["condition", "condition_short", "condition_bad", "weaker", "warn", "warn_two", "got_bad", "mend_head", "mend_none", "mend_note", "heirloom", "btn_mend", "mended", "not_carried", "no_need", "not_now", "no_forge", "no_gold"]:
		if str(dat["text"].get(k, "")).strip_edges() == "":
			bad.append("wear.json: text.%s is missing" % k)
	return bad
