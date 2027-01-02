## The move that is a creature's own (data/combat/signatures.json): one for every wild creature and every legend, no two alike; the Blind
## Wyrm has three. In play only in a fight with `GameBattle.variety` on, for a foe that was taught it (`teach`) as it was made: the open world's fights
## (GameVariety.dress, dress_boss) and the hunts and hunt-board legends a player starts (`dress_hunt`). The autopilot's fights never are.
## A move with a `wind` line is announced the round before, and that line says what answers it:
##   breaks  the party takes that share of the foe's full health before it comes, and the foe loses its turn and is left open
##   still   only those who did not Defend are found; when everyone did, the foe is left open
##   held    a foe that cannot act the round its move is due (stunned, asleep, slowed) loses the thread of it
## State is in the foe's `v.sig` (saved with the fight): moves, n (the next), wind_t, next (the round it may come again), hp (at the announcement), used {id: times}. Read
## with casts: a save may turn ints to floats. Which round it begins is a keyed hash, never the dynasty's dice; blows and chances use the fight's.
## Run: godot --headless --path . -s res://tests/test_game_signature.gd
class_name GameSignature
extends RefCounted

const PATH := "res://data/combat/signatures.json"
## What makes a move do something, and what makes two moves different.
const EFFECTS := ["mult", "hits", "random", "all", "aim", "drain", "prey", "mp", "status", "self", "pack", "heal", "grow", "strip", "summon", "charm", "spend", "hide", "pack_hits", "necks", "still"]
const RULES := ["name", "wind", "strike", "every", "below", "uses", "opening", "breaks", "from", "until"]
const AIMS := ["any", "hurt", "hale", "heir", "ally"]

static var _cache: Dictionary = {}


static func data() -> Dictionary:
	if _cache.is_empty():
		var v: Variant = GameData.load_json(PATH)
		_cache = v if typeof(v) == TYPE_DICTIONARY else {}
	return _cache


static func setting(key: String) -> float:
	return float(data()["settings"][key])


static func move(id: String) -> Dictionary:
	return data()["moves"].get(id, {})


## The moves of a creature, [] for one that has none (the farm's animals).
static func of(creature: String) -> Array:
	return data()["of"].get(creature, [])


# ---------------------------------------------------------------- before the fight

## Gives a foe its creature's own move. Nothing for a weak foe that would sooner run, or a creature without one.
static func teach(d: GameDynasty, foe: Dictionary, key: Variant) -> void:
	var ids := of(str(foe["id"]))
	if ids.is_empty() or bool(foe.get("fearful", false)):
		return
	var v := GameVariety._v(foe)
	v["sig"] = {"moves": ids.duplicate(), "n": 0, "wind_t": -1, "next": 0 if GameVariety.is_great(foe) else GameVariety.keyed(d.seed_value, "signature", [key, str(foe["id"])]).randi() % 2, "hp": 0, "used": {}, "last": -1}
	for id in ids:
		var m := move(str(id))
		if m.has("summon"):
			var share := float((GameVariety.setting("kin") as Dictionary)["level"])
			v["sig"]["kin"] = GameVariety.kin(d, str(m["summon"]), maxi(1, int(round(float(foe["level"]) * share))))
	foe["v"] = v


## A hunt, or a hunt-board legend, that a player starts: every foe has its own move, and a wild one the pattern of its kind, if any.
static func dress_hunt(d: GameDynasty, b: GameBattle) -> void:
	var key := hash([d.rng.state, d.gen])   # (looked at, not drawn from)
	for n in b.enemies.size():
		var foe: Dictionary = b.enemies[n]
		if not bool(foe.get("boss", false)):
			GameVariety._pattern_for(d, foe, GameVariety.keyed(d.seed_value, "pattern", [key, n, str(foe["id"])]))
		teach(d, foe, [key, n])
		GameFoeMind.give(foe)
	b.variety = true


# ---------------------------------------------------------------- in the fight

## Whether a move announced in an earlier round is still to come.
static func due(b: GameBattle, i: int) -> bool:
	var s: Dictionary = GameVariety._v(b.enemies[i]).get("sig", {})
	return not s.is_empty() and int(s["wind_t"]) >= 0 and int(s["wind_t"]) < b.turn


## The move announced last round comes, or is lost. True when the turn went on it.
static func resolve(b: GameBattle, i: int) -> bool:
	var e: Dictionary = b.enemies[i]
	var v := GameVariety._v(e)
	var s: Dictionary = v["sig"]
	var id := _now(s)
	var m := move(id)
	var late := int(s["wind_t"]) < b.turn - 1
	var lost := int(s["hp"]) - int(e["hp"])
	s["wind_t"] = -1
	s["last"] = b.turn
	v["guard"] = 1.0
	_used(s, id)
	if m.is_empty():
		return false
	if late:   # held when it should have come
		_tell(b, i, m, "lost")
		b._say(_fill(str(data()["text"]["lost"]), e, m))
		return false
	if m.has("breaks") and float(lost) >= float(m["breaks"]) * float(e["max_hp"]):
		_tell(b, i, m, "broken")
		b._say(_fill(str(data()["text"]["broken"]), e, m))
		b.apply_status(b.enemy_ref(i), "vulnerable", setting("open"), 2)
		return true
	_strike(b, i, m)
	return true


## Begins the foe's own move when its time has come: announced for the next round (false: it strikes as usual now), or done at once (true).
static func begin(b: GameBattle, i: int) -> bool:
	var e: Dictionary = b.enemies[i]
	var s: Dictionary = GameVariety._v(e).get("sig", {})
	if s.is_empty() or int(s["wind_t"]) >= 0 or int(s["last"]) == b.turn:
		return false
	for _n in (s["moves"] as Array).size():
		if _can(b, e, s, move(_now(s)), _now(s)):
			break
		if not _spent(s, move(_now(s)), _now(s)) and _its_part(e, move(_now(s))):
			return false   # its time will come; the others wait for it
		s["n"] = int(s["n"]) + 1
	var id := _now(s)
	var m := move(id)
	if m.is_empty() or not _can(b, e, s, m, id):
		return false
	if not m.has("wind"):
		s["last"] = b.turn
		s["next"] = b.turn + int(m.get("every", 1))
		_used(s, id)
		_strike(b, i, m)
		return true
	s["wind_t"] = b.turn
	s["next"] = b.turn + int(m.get("every", 1))
	s["hp"] = int(e["hp"])
	b.events.append({"type": "wind_up", "index": i, "pattern": "signature"})
	_tell(b, i, m, "wind")
	b._say(_fill(str(m["wind"]), e, m))
	if m.has("hide"):   # out of reach until it comes: this turn is spent going
		var v := GameVariety._v(e)
		v["guard"] = float(m["hide"])
		v["guard_t"] = b.turn
		return true
	return false


## The move announced is kept back a round (GameFoeMind.holds): it comes the next time, and what the party has taken off it still counts.
static func keep(b: GameBattle, i: int) -> void:
	var v := GameVariety._v(b.enemies[i])
	v["sig"]["wind_t"] = b.turn
	_tell(b, i, move(_now(v["sig"])), "wind")


static func _now(s: Dictionary) -> String:
	var ids: Array = s["moves"]
	return str(ids[int(s["n"]) % ids.size()])


static func _used(s: Dictionary, id: String) -> void:
	s["used"][id] = int(s["used"].get(id, 0)) + 1
	s["n"] = int(s["n"]) + 1


static func _spent(s: Dictionary, m: Dictionary, id: String) -> bool:
	return m.is_empty() or (m.has("uses") and int(s["used"].get(id, 0)) >= int(m["uses"]))


## Whether a move belongs to the part of the fight the foe's health has come to (`from` and `until`; any move without them does).
static func _its_part(e: Dictionary, m: Dictionary) -> bool:
	var share := float(e["hp"]) / maxf(1.0, float(e["max_hp"]))
	return share <= float(m.get("from", 1.0)) and share > float(m.get("until", 0.0))


static func _can(b: GameBattle, e: Dictionary, s: Dictionary, m: Dictionary, id: String) -> bool:
	if _spent(s, m, id) or not _its_part(e, m):
		return false
	if bool(m.get("opening", false)):
		return true
	if m.has("below"):
		return float(e["hp"]) < float(m["below"]) * float(e["max_hp"])
	return b.turn >= int(s["next"])


static func _tell(b: GameBattle, i: int, m: Dictionary, step: String) -> void:
	b.events.append({"type": "signature", "index": i, "name": str(m["name"]), "step": step})


static func _fill(line: String, e: Dictionary, m: Dictionary, who: String = "") -> String:
	return line.format({"name": e["name"], "move": m["name"], "who": who})


## Who is up: -1 the heir, else a companion's place.
static func _party(b: GameBattle) -> Array:
	return ([-1] if b.heir.hp > 0 else []) + b.conscious_allies()


static func _share(b: GameBattle, who: int) -> float:
	return float(b.unit(who).hp) / maxf(1.0, float(b.unit_numbers(who)["max_hp"]))


## Whom a move for one is meant for. A taunt draws it as it draws any blow.
static func _aim(b: GameBattle, i: int, aim: String) -> int:
	if b._taunting() > -2 or aim == "any":
		return b._enemy_target(i)
	var up := _party(b)
	if aim == "heir" or up.size() <= 1:
		return -1
	if aim == "ally":
		return int(b.conscious_allies()[b.rng.randi() % b.conscious_allies().size()])
	up.sort_custom(func(x, y): return _share(b, x) < _share(b, y))
	return int(up.front()) if aim == "hurt" else int(up.back())


static func _guarding(b: GameBattle, who: int) -> bool:
	return b.defending if who < 0 else b.braced.has(b.ref_of(who))


static func _strike(b: GameBattle, i: int, m: Dictionary) -> void:
	var e: Dictionary = b.enemies[i]
	var ref := b.enemy_ref(i)
	_tell(b, i, m, "strike")
	var victims: Array = []
	if m.has("still"):
		victims = _party(b).filter(func(w): return not _guarding(b, w))
		if victims.is_empty():
			b._say(_fill(str(data()["text"]["unfound"]), e, m))
			b.apply_status(ref, "vulnerable", setting("open"), 2)
			return
	elif bool(m.get("all", false)):
		victims = _party(b)
	elif m.has("mult") or m.has("status") or m.has("mp") or m.has("strip"):
		victims = [b._cover_for(i, _aim(b, i, str(m.get("aim", "any"))))]
	var charmed := -1
	if m.has("charm") and not b.conscious_allies().is_empty():   # one of the party turns on the heir: the blow is dealt as the foe's
		charmed = int(b.conscious_allies()[b.rng.randi() % b.conscious_allies().size()])
		victims = [-1]
	b._say(_fill(str(data()["text"]["charmed"]) if charmed >= 0 else str(m["strike"]), e, m, b.unit(charmed).name if charmed >= 0 else (b.unit(int(victims[0])).name if victims.size() == 1 else "")))
	if charmed >= 0:
		_blow(b, i, -1, float(m["charm"]), m)
	else:
		var hits := int(m.get("hits", 1))
		if m.has("pack_hits"):
			hits = clampi(b.living_enemies().size(), 1, int(m["pack_hits"]))
		if m.has("necks"):   # more of them the less of it is left
			hits += int(floor((1.0 - float(e["hp"]) / maxf(1.0, float(e["max_hp"]))) * float(m["necks"])))
		for w in victims:
			for _n in hits:
				if b.heir.hp <= 0 or b.result != "":
					return
				var who := int(w)
				if bool(m.get("random", false)):
					var up := _party(b)
					who = int(up[b.rng.randi() % up.size()])
				if b.unit(who).hp > 0:
					_touch(b, i, who, m)
	if b.heir.hp <= 0 or int(e["hp"]) <= 0:
		return
	for st in m.get("self", []):
		b.try_status(ref, st, ref, float(e["atk"]))
	for st in m.get("pack", []):
		for j in b.living_enemies():
			b.try_status(b.enemy_ref(j), st, ref, float(e["atk"]))
	if m.has("grow"):
		e["atk"] = float(e["atk"]) * (1.0 + float(m["grow"]))
	if m.has("heal"):
		_heal(b, i, int(round(float(m["heal"]) * float(e["max_hp"]))))
	if m.has("summon"):
		var kin: Dictionary = (GameVariety._v(e)["sig"] as Dictionary).get("kin", {})
		if not kin.is_empty():
			GameVariety._spawn(b, kin.duplicate(true), i)
	if m.has("spend"):   # it burns itself out
		b._lose_hp(ref, int(e["hp"]))


## The move reaches one of the party: a blow if it has one, and what goes with it if that blow was not dodged.
static func _touch(b: GameBattle, i: int, who: int, m: Dictionary) -> void:
	var e: Dictionary = b.enemies[i]
	var ref := b.ref_of(who)
	if float(m.get("mult", 0.0)) > 0.0:
		var mult := float(m["mult"])
		if m.has("prey") and _share(b, who) < 0.5:
			mult *= float(m["prey"])
		if not _blow(b, i, who, mult, m):
			return
	if b.unit(who).hp <= 0:
		return
	if m.has("strip"):
		var had := 0
		for st in b.status_list(ref).duplicate():
			if not bool(GameCombat.status_def(str(st["id"])).get("harmful", false)):
				b.remove_status(ref, str(st["id"]))
				had += 1
		if had > 0:
			_heal(b, i, int(round(float(m["strip"]) * float(had) * float(e["max_hp"]))))
	if m.has("mp"):
		var u := b.unit(who)
		var took := mini(u.mp, int(round(float(m["mp"]) * float(b.unit_numbers(who)["max_mp"]))))
		if took > 0:
			u.mp -= took
			b._say(str(data()["text"]["mana"]).format({"who": u.name, "n": took}))
	for st in m.get("status", []):
		b.try_status(ref, st, b.enemy_ref(i), float(e["atk"]))


## One blow of the foe at `mult` of an ordinary one. True when it landed.
static func _blow(b: GameBattle, i: int, who: int, mult: float, m: Dictionary) -> bool:
	var v := GameVariety._v(b.enemies[i])
	v["now"] = mult
	v["own"] = true   # (its own move is named on the screen, so it is not also called a heavy blow)
	v.erase("dealt")
	b._enemy_strike(i, who)
	v.erase("own")
	var dealt := int(v.get("dealt", -1))
	v.erase("dealt")
	if m.has("drain") and dealt > 0:
		_heal(b, i, int(round(float(dealt) * float(m["drain"]))))
	return dealt >= 0


static func _heal(b: GameBattle, i: int, n: int) -> void:
	var e: Dictionary = b.enemies[i]
	var gain := mini(int(e["max_hp"]) - int(e["hp"]), n)
	if gain > 0 and int(e["hp"]) > 0:
		e["hp"] = int(e["hp"]) + gain
		b._say(GameMessages.line("mends", {"name": e["name"], "n": gain}))


# ---------------------------------------------------------------- the data's own check

## What a move does, without its words, its numbers or when it comes: two creatures with the same are too alike.
static func shape(m: Dictionary) -> String:
	var out: Array = []
	for k in EFFECTS:
		if not m.has(k):
			continue
		match k:
			"status", "self", "pack":
				out.append("%s:%s" % [k, ",".join((m[k] as Array).map(func(st): return str(st["id"])))])
			"aim", "summon":
				out.append("%s:%s" % [k, m[k]])
			_:
				out.append(k)
	for k in ["wind", "breaks", "below", "opening"]:
		if m.has(k):
			out.append(k)
	return "|".join(out)


static func validate() -> Array:
	var bad: Array = []
	var dat := data()
	for k in ["settings", "text", "moves", "of"]:
		if typeof(dat.get(k)) != TYPE_DICTIONARY:
			return ["signatures.json has no '%s'" % k]
	if float(dat["settings"].get("open", 0.0)) <= 0.0:
		bad.append("signatures: settings.open must be above 0")
	for k in ["lost", "broken", "unfound", "charmed", "mana"]:
		if str(dat["text"].get(k, "")) == "":
			bad.append("signatures: text.%s is missing" % k)
	var used := {}
	var names := {}
	var shapes := {}
	for id in dat["moves"]:
		var m: Dictionary = dat["moves"][id]
		var who := "signatures: move '%s'" % id
		for k in m:
			if k not in EFFECTS and k not in RULES:
				bad.append("%s has the unknown key '%s'" % [who, k])
		if str(m.get("name", "")) == "" or str(m.get("strike", "")) == "" or not str(m.get("strike", "")).contains("{name}"):
			bad.append("%s needs a name, and a strike line with {name}" % who)
		if names.has(m.get("name", "")):
			bad.append("%s has the name of '%s'" % [who, names[m["name"]]])
		names[m.get("name", "")] = id
		if not EFFECTS.any(func(k): return m.has(k)):
			bad.append("%s does nothing" % who)
		if not (m.has("below") or m.has("opening") or int(m.get("every", 0)) >= 3):
			bad.append("%s needs every >= 3, below or opening" % who)
		if (m.has("below") or m.has("opening")) and int(m.get("uses", 0)) < 1:
			bad.append("%s comes at a share of health or first, so it needs uses" % who)
		for k in ["breaks", "hide", "below", "still"]:
			if m.has(k) and k != "below" and not m.has("wind"):
				bad.append("%s has %s, so it must be announced (wind)" % [who, k])
			if m.has(k) and k != "still" and (float(m[k]) <= 0.0 or float(m[k]) >= 1.0):
				bad.append("%s: %s must be between 0 and 1" % [who, k])
		if float(m.get("mult", 0.0)) * float(m.get("hits", 1)) * float(m.get("prey", 1.0)) > (setting("most_warned") if m.has("wind") else setting("most_sudden")):
			bad.append("%s hits too hard for %s" % [who, "a move that is announced" if m.has("wind") else "one that is not announced"])
		if float(m.get("from", 1.0)) > 1.0 or float(m.get("until", 0.0)) < 0.0 or float(m.get("from", 1.0)) <= float(m.get("until", 0.0)):
			bad.append("%s has no part of the fight (from, until)" % who)
		if m.has("heal") and float(m["heal"]) > 0.4:
			bad.append("%s heals more than 0.4 of its health" % who)
		if str(m.get("aim", "any")) not in AIMS:
			bad.append("%s aims at '%s'" % [who, m["aim"]])
		if m.has("summon") and GameCombat.creature_def(str(m["summon"])).is_empty():
			bad.append("%s summons '%s', which is no creature" % [who, m["summon"]])
		if m.has("summon") and not m.has("uses"):
			bad.append("%s summons without an end (uses)" % who)
		for k in ["status", "self", "pack"]:
			for st in m.get(k, []):
				var def := GameCombat.status_def(str(st.get("id", "")))
				if def.is_empty() or bool(def.get("harmful", false)) != (k == "status"):
					bad.append("%s: %s names '%s', which is no such status" % [who, k, st.get("id", "")])
				elif bool(def.get("control", false)) and k == "status" and not m.has("wind"):
					bad.append("%s takes a turn (%s) without a warning" % [who, st["id"]])
		var sh := shape(m)
		if shapes.has(sh):
			bad.append("%s does just what '%s' does" % [who, shapes[sh]])
		shapes[sh] = id
	for c in GameData.creatures:
		var own := of(str(c["id"]))
		if own.is_empty() and not bool(c.get("farm", false)):
			bad.append("signatures: %s has no move of its own" % c["id"])
		for id in own:
			if move(str(id)).is_empty():
				bad.append("signatures: %s has the unknown move '%s'" % [c["id"], id])
			if used.has(id):
				bad.append("signatures: '%s' is the move of %s and of %s" % [id, used[id], c["id"]])
			used[id] = c["id"]
	for id in dat["of"]:
		if (dat["of"][id] as Array).size() > 1:   # (one that fights by parts has a move in every one of them, whatever its `uses`)
			for n in 20:
				if not (dat["of"][id] as Array).any(func(x): return not move(str(x)).has("uses") and _its_part({"hp": 20 - n, "max_hp": 20}, move(str(x)))):
					bad.append("signatures: %s has no move left at %d%% of its health" % [id, 100 - n * 5])
		if GameCombat.creature_def(str(id)).is_empty():
			bad.append("signatures: of names '%s', which is no creature" % id)
	for id in dat["moves"]:
		if not used.has(id):
			bad.append("signatures: nobody has the move '%s'" % id)
	return bad
