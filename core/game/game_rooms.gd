## What the rooms a family builds are for (data/world/rooms.json): a training hall, a library, a kitchen, a shrine, an infirmary, a
## strongroom and a dining hall, on top of the forge, the kennel and the bedroom (GameBuild.room_types, GameSandbox.use). A room is only
## what stands in it, so nothing of it is saved. `options` lists what can be done in one, each with why not; `act` does it. The rules are
## those the game has already (training, blessings, prayer, cures, the vault, the children's table), on easier terms: the family paid for
## the room. No die is drawn here but those of the years that pass; the autopilot builds nothing, so it uses none of this.
class_name GameRooms
extends RefCounted

const PATH := "res://data/world/rooms.json"
const KINDS := ["train", "cook", "pray", "heal", "vault", "feast"]
const STATS := ["str", "vit", "agi", "mag"]

static var _cache: Dictionary = {}


static func data() -> Dictionary:
	if _cache.is_empty():
		_cache = GameData.load_json(PATH)
	return _cache


static func text(key: String, vals: Dictionary = {}) -> String:
	return GameText.fill(str(data()["text"][key]), vals)


## What a kind of room does ({} for one with no row: the forge, the kennel and the bedroom have their own).
static func def(id: String) -> Dictionary:
	return data()["rooms"].get(id, {})


## How many rooms of a kind the family has built.
static func count(d: GameDynasty, id: String) -> int:
	if d.built.is_empty():
		return 0
	var n := 0
	for r in GameBuild.rooms_all(d):
		if str(GameBuild.room_type(d, r).get("id", "")) == id:
			n += 1
	return n


static func has(d: GameDynasty, id: String) -> bool:
	return count(d, id) > 0


## A room's share of a number the rules already have (GameSaga.mult asks): "loss_mult", what thieves and sieges take, is less with a
## strongroom. Exactly 1.0 otherwise.
static func mult(d: GameDynasty, key: String) -> float:
	if key != "loss_mult" or d.built.is_empty():
		return 1.0
	return float(def("strongroom")["loss_mult"]) if has(d, "strongroom") else 1.0


static func _years(n: float) -> String:
	return text("years_1" if n >= 1.0 else "years_half")


static func _material(m: String) -> String:
	return GameMaterials.name_of(m).to_lower()


## The first thing of `takes` the stores are short of, as a sentence, or "".
static func _short(d: GameDynasty, takes: Dictionary) -> String:
	for m in takes:
		var have := GameCraft.have(d, str(m))
		if have < int(takes[m]):
			return text("short", {"name": _material(str(m)), "need": int(takes[m]), "have": have})
	return ""


static func _takes_note(d: GameDynasty, takes: Dictionary) -> String:
	var parts: Array = []
	for m in takes:
		parts.append(text("takes_have", {"n": int(takes[m]), "name": _material(str(m)), "have": GameCraft.have(d, str(m))}))
	return text("takes_note", {"list": ", ".join(parts)})


static func _spend(d: GameDynasty, takes: Dictionary) -> void:
	for m in takes:
		GameCraft.add_material(d, str(m), -int(takes[m]))


static func _busy(d: GameDynasty) -> bool:
	return d.state != "life" or d.battle != null


# ---------------------------------------------------------------- what can be done

## What is said on using the room: its lead, and in the strongroom what the vault holds.
static func lead(d: GameDynasty, id: String) -> String:
	var r := def(id)
	if str(r.get("kind", "")) == "vault":
		return "%s %s" % [r["lead"], text("vault_holds", {"gold": GameText.num(GameEstate.vault(d)), "heir": d.heir.name, "purse": GameText.num(d.heir.gold)})]
	return str(r.get("lead", ""))


## What the heir may do in a room of this kind: [{id, label, note, why}], `why` "" when it can be done now. Nothing changes.
static func options(d: GameDynasty, id: String) -> Array:
	var r := def(id)
	var out: Array = []
	match str(r.get("kind", "")):
		"train":
			for o in r["options"]:
				out.append({"id": str(o["id"]), "label": str(o["label"]), "note": text("train_note", {"years": _years(float(o["years"]))}), "why": ""})
		"cook":
			for o in r["options"]:
				var why := _short(d, o["takes"])
				var b := GameCasting.blessing(d)
				if why == "" and str(b.get("spell", "")) == str(o["spell"]) and int(b["fights"]) >= int(o["fights"]) and int(b.get("level", 1)) >= int(o["level"]):
					why = text("still_fed")
				var note := "%s %s" % [text("meal_note", {"effect": str(o["effect"]), "n": int(o["fights"])}), _takes_note(d, o["takes"])]
				out.append({"id": str(o["id"]), "label": str(o["label"]), "note": note, "why": why})
		"pray":
			out.append({"id": "pray", "label": str(r["label"]), "note": text("pray_note", {"gold": GameText.num(GameItems.prayer_price(d, float(r["fee_mult"])))}), "why": GameItems.pray_error(d, float(r["fee_mult"]))})
		"heal":
			for s in sick(d):
				var takes := {"herb": int(s["herbs"])}
				out.append({"id": "%d:%s" % [int(s["who"].id), s["sickness"]], "label": text("cure_label", {"who": s["who"].name, "sickness": GameDisease.disease_name(str(s["sickness"])).to_lower()}),
					"note": _takes_note(d, takes), "why": _short(d, takes)})
		"vault":
			for way in ["put", "take"]:
				var most := d.heir.gold if way == "put" else GameEstate.vault(d)
				for n in r["steps"]:
					var gold := int(n) if int(n) > 0 else most
					var why := "" if most > 0 and gold <= most else GameEstate.text("no_gold" if way == "put" else "vault_empty")
					out.append({"id": "%s:%d" % [way, int(n)], "label": text(way + "_all") if int(n) == 0 else text(way, {"gold": GameText.num(gold)}), "note": "", "why": why})
		"feast":
			out.append({"id": "feast", "label": str(r["label"]), "note": _takes_note(d, r["takes"]), "why": _short(d, r["takes"])})
	if _busy(d):
		for o in out:
			o["why"] = text("busy")
	return out


## The sick of the house, the heir first: [{who, sickness, herbs}].
static func sick(d: GameDynasty) -> Array:
	var r := def("infirmary")
	var out: Array = []
	for h in [d.heir] + GameDisease.household(d.heir):
		for e in h.diseases:
			var id := str(e["id"])
			out.append({"who": h, "sickness": id, "herbs": int(r["herbs"]) + int(r["herbs_per_stage"]) * int(e.get("stage", 0)) + (int(r["herbs_deadly"]) if GameDisease.is_lethal(id) else 0)})
	return out


# ---------------------------------------------------------------- doing it

static func _no(why: String) -> Dictionary:
	return {"ok": false, "text": why, "lines": [why], "years": 0.0}


static func _done(lines: Array, years: float = 0.0) -> Dictionary:
	return {"ok": true, "text": str(lines[0]), "lines": lines, "years": years}


## Does one of a room's `options`: {ok, text, lines, years}, `years` the time that went by (the screen may find the heir's life over).
static func act(d: GameDynasty, id: String, option: String) -> Dictionary:
	if not has(d, id):
		return _no(text("no_room"))
	var chosen: Dictionary = {}
	for o in options(d, id):
		if str(o["id"]) == option:
			chosen = o
	if chosen.is_empty():
		return _no(text("busy"))
	if str(chosen["why"]) != "":
		return _no(str(chosen["why"]))
	var r := def(id)
	match str(r["kind"]):
		"train":
			return _train(d, id, _option(r, option))
		"cook":
			return _cook(d, _option(r, option))
		"pray":
			var said := GameItems.pray(d, float(r["fee_mult"]))
			d._say(said)
			return _done([said])
		"heal":
			for s in sick(d):
				if option == "%d:%s" % [int(s["who"].id), s["sickness"]]:
					_spend(d, {"herb": int(s["herbs"])})
					GameDisease.cure(s["who"], str(s["sickness"]))
					var line := text("cured_self" if s["who"] == d.heir else "cured", {"heir": d.heir.name, "who": s["who"].name, "sickness": GameDisease.disease_name(str(s["sickness"])).to_lower()})
					d._say(line)
					return _done([line])
		"vault":
			var n := int(option.get_slice(":", 1))
			var put := option.begins_with("put")
			var got := GameEstate.deposit(d, n if n > 0 else d.heir.gold, true) if put else GameEstate.withdraw(d, n if n > 0 else GameEstate.vault(d), true)
			return _done([str(got["message"])]) if bool(got["ok"]) else _no(str(got["message"]))
		"feast":
			_spend(d, r["takes"])
			d.heir.full_heal()
			d.party.rest(d)
			var lines: Array = [text("feast", {"heir": d.heir.name})]
			if GameFamilyDrama.sit_error(d, true) == "":
				GameFamilyDrama.sit_together(d)
				lines.append(text("feast_children"))
			for l in lines:
				d._say(l)
			return _done(lines)
	return _no(text("busy"))


static func _option(r: Dictionary, id: String) -> Dictionary:
	for o in r["options"]:
		if str(o["id"]) == id:
			return o
	return {}


## Training under the family's own roof: the share of an ordinary training those years are (GameDynasty.train), in the stat and in the
## experience, and the experience times the room's `bonus`.
static func _train(d: GameDynasty, id: String, o: Dictionary) -> Dictionary:
	var h := d.heir
	var years := float(o["years"])
	var share := years / float(d.years_for("train"))
	var stat := str(o["stat"])
	if stat != "":
		h.training[stat] += GameDynasty.TRAIN_STAT * share
	var lines: Array = [text("trained" if id == "training_hall" else "studied", {"heir": h.name, "stat": stat.to_upper(), "years": _years(years)})]
	var lv := h.gain_xp(int(round(d.train_xp() * share * float(o["bonus"]))))
	if lv > 0:
		lines.append(GameMessages.text("life", "level_up_now", {"level": GameText.num(h.level)}))
	return _done(d.pass_time(years, lines), years)


static func _cook(d: GameDynasty, o: Dictionary) -> Dictionary:
	_spend(d, o["takes"])
	var h := d.heir
	var before := h.hp
	h.hp = mini(h.max_hp(), h.hp + int(ceil(float(o["heal"]) * float(h.max_hp()))))
	d.blessing = {"spell": str(o["spell"]), "fights": int(o["fights"]), "years": float(o["years"]), "year": d.world.year, "gen": d.gen, "level": int(o["level"])}
	var line := text("cooked_heal" if h.hp > before else "cooked", {"heir": h.name, "meal": str(o["label"]).to_lower(), "heal": h.hp - before})
	d._say(line)
	return _done([line])


# ---------------------------------------------------------------- the guide

## Every kind of room that can be built, in the data's order: {id, name, about, size, built, needs: [{piece, label}]}.
static func guide(d: GameDynasty) -> Array:
	var have := {}
	if not d.built.is_empty():
		for r in GameBuild.rooms_all(d):
			var id := str(GameBuild.room_type(d, r).get("id", ""))
			have[id] = int(have.get(id, 0)) + 1
	var out: Array = []
	for t in GameBuild.data()["room_types"]:
		var needs: Array = []
		for p in t["needs"]:
			var piece: Dictionary = GameBuild.pieces()[p]
			var parts: Array = []
			for m in piece["cost"]:
				parts.append(text("cost_part", {"n": int(piece["cost"][m]), "name": _material(str(m))}))
			var n := int(t["needs"][p])
			needs.append({"piece": str(p), "label": text("piece" if n == 1 else "piece_n", {"n": n, "piece": str(piece["name"]), "cost": ", ".join(parts)})})
		out.append({"id": str(t["id"]), "name": str(t["name"]), "about": str(t.get("about", def(str(t["id"])).get("about", ""))),
			"size": text("guide_size", {"n": int(t["min_area"])}), "built": int(have.get(str(t["id"]), 0)), "needs": needs})
	return out


# ---------------------------------------------------------------- the data

static func validate() -> Array:
	var bad: Array = []
	var dat := data()
	for k in ["rooms", "text"]:
		if typeof(dat.get(k)) != TYPE_DICTIONARY:
			return ["rooms.json: %s is missing" % k]
	for t in GameBuild.data().get("room_types", []):
		if str(t.get("about", def(str(t["id"])).get("about", ""))) == "":
			bad.append("rooms.json: nothing says what a %s does" % t["id"])
	for id in dat["rooms"]:
		var r: Dictionary = dat["rooms"][id]
		if not GameBuild.data()["room_types"].any(func(t): return str(t["id"]) == str(id) and str(t.get("use", {}).get("kind", "")) == "room"):
			bad.append("rooms.json: '%s' is not a room type of building.json with the use 'room'" % id)
		for k in ["kind", "about", "lead"]:
			if str(r.get(k, "")) == "":
				bad.append("rooms.json: '%s' has no %s" % [id, k])
		if not str(r.get("kind", "")) in KINDS:
			bad.append("rooms.json: '%s' has a kind the game does not know" % id)
			continue
		bad.append_array(_validate_row(str(id), r))
	return bad


static func _validate_row(id: String, r: Dictionary) -> Array:
	var bad: Array = []
	var needs: Array = {"train": ["options"], "cook": ["options"], "pray": ["label", "fee_mult"], "heal": ["herbs", "herbs_per_stage", "herbs_deadly"],
		"vault": ["steps", "loss_mult"], "feast": ["label", "takes"]}[str(r["kind"])]
	for k in needs:
		if not r.has(k):
			return ["rooms.json: '%s' has no %s" % [id, k]]
	var seen := {}
	for o in r.get("options", []):
		for k in ["id", "label", "years"] + (["stat", "bonus"] if str(r["kind"]) == "train" else ["takes", "heal", "spell", "level", "fights", "effect"]):
			if not o.has(k):
				return ["rooms.json: an option of '%s' has no %s" % [id, k]]
		if seen.has(o["id"]):
			bad.append("rooms.json: '%s' lists the option '%s' twice" % [id, o["id"]])
		seen[o["id"]] = true
		if str(r["kind"]) == "train":
			if not (str(o["stat"]) == "" or str(o["stat"]) in STATS) or not float(o["years"]) in [0.5, 1.0] or float(o["bonus"]) < 1.0 or float(o["bonus"]) > 2.0:
				bad.append("rooms.json: '%s' trains a stat the game has (or none) for 0.5 or 1 year, with a bonus of 1 to 2" % id)
		else:
			bad.append_array(_validate_takes(id, o["takes"]))
			if GameCasting.kind_of(str(o["spell"])) != "blessing" or int(o["level"]) < 1 or int(o["fights"]) < 1 or float(o["years"]) <= 0.0 or float(o["heal"]) < 0.0 or float(o["heal"]) > 1.0:
				bad.append("rooms.json: the meal '%s' needs a blessing, a level and fights of 1 or more, years above 0 and a share to heal" % o["id"])
	match str(r["kind"]):
		"pray":
			if float(r["fee_mult"]) <= 0.0 or float(r["fee_mult"]) > 1.0:
				bad.append("rooms.json: '%s' fee_mult must be above 0 and at most 1" % id)
		"heal":
			if int(r["herbs"]) < 1 or int(r["herbs_per_stage"]) < 0 or int(r["herbs_deadly"]) < 0:
				bad.append("rooms.json: '%s' must take a herb or more" % id)
		"vault":
			if float(r["loss_mult"]) <= 0.0 or float(r["loss_mult"]) > 1.0 or (r["steps"] as Array).is_empty() or (r["steps"] as Array).any(func(n): return int(n) < 0):
				bad.append("rooms.json: '%s' needs steps of 0 or more and a loss_mult above 0 and at most 1" % id)
		"feast":
			bad.append_array(_validate_takes(id, r["takes"]))
	return bad


static func _validate_takes(id: String, takes: Dictionary) -> Array:
	var bad: Array = []
	if takes.is_empty():
		bad.append("rooms.json: '%s' takes nothing" % id)
	for m in takes:
		if not GameMaterials.has(str(m)) or int(takes[m]) < 1:
			bad.append("rooms.json: '%s' takes '%s', which is no material or less than one of it" % [id, m])
	return bad
