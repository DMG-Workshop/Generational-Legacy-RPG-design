## Replay files: a run's seed, who founded it and the commands given, saved small and played back exactly.
## Everything random comes from the dynasty's seeded dice, so the same start and the same commands end the
## same way; a replay also carries a fingerprint of the dynasty every few commands and at the end, so playing
## it back proves it and, when a game version has changed what a command does, says where it first went
## different. Uses: a player's bug report (a line of text), the balance harness, a regression that cannot rot,
## and proof that a new view or renderer leaves the game alone. Logic only (no UI).
##
## A replay is {format, version, start, commands, checks, end}:
##   start: {seed, name, class, bloodline, race, sex, hard?, subclass?, creative?, mods?}   how the dynasty was founded; `hard` (the
##          house's hard-mode options exactly as GameHardMode keeps them) is written only when a house was founded with one,
##          `subclass` (the id of the calling the founder chose) only when one was chosen, `creative` (the creative switches
##          exactly as GameCreative keeps them, never beside `hard`) only for a creative house, and `mods` ([{id, version}],
##          GameMods.stamp) only when mods were in play; a replay plays only with the same mods
##   commands: [{op, ...}]                                            see OPS
##   checks: [[index, fingerprint]]                                   after command `index` (0 based)
##   end: fingerprint after the last command
## As text it is "GLRP1:" + base64 of the gzipped JSON, one line to paste.
##
## Commands are checked against the game's own rules before they run (the right state, a known kind or stat,
## a stat that exists), so a damaged or hand-made replay is turned away with a reason, never run into a crash.
class_name GameReplay
extends RefCounted

const FORMAT := "GLRP1"
const PREFIX := "GLRP1:"
const MAX_BYTES := 8 * 1024 * 1024     # the most a replay may unpack to
const MAX_COMMANDS := 200000

## Every op, with the fields it takes. Life ops need the heir living and between fights with no event waiting;
## fight ops need a battle; the rest are named where they differ.
##   rest, work, explore, buy_potion, found_family {mate?}, retire    a life action
##   train {stat}, travel {to}, hunt {kind}, legend                   as the screens call them
##   resolve {choice}                                                 answer the waiting event
##   clock {seconds}                                                  the world clock is fed (GameClock)
##   turn                                                             one battle turn on the autopilot's tactics
##   act {act, kind?, id?, target?}                                   the heir's own battle command
##   finish                                                           settle a won, lost or fled fight
##   choose_heir {index}                                              pick the next heir
##   bot_step, bot_fight, choose_best                                 the autopilot's own decision, whole
##   raise {foe}, release {id}                                        a necromancer raises one of a won fight's slain (the foe's index in the fight, as GameRaiseDead.offer lays them out) or lets a servant go
##   disarm {place, trap}                                             try a dungeon trap the heir can notice (GameDungeons.disarm; where the heir stands is not replayed)
##   undead_toll, undead_wait                                         pay a town gate's fee for the dead waiting outside, or send them out again (GameUndeadWelcome)
##   cast {spell} or cast {spell, use, space, x, z, dx, dz, depth}    the heir casts outside a fight: a heal, a cure or a blessing (GameCasting.self_cast), or a use at a spot (GameFieldSpells.apply)
##   pair {id, mate}, name_line {id, name}                            choose the two kept creatures that breed (mate 0: the ranch's pick), or name a bloodline
##   mend {item, home?}                                               have a worn weapon or armour mended at the town's forge, or (home) the family's own (GameWear.repair)
##   gem {work, shop, gem?, item?}                                    gem work (GameGems): set or take a gem and a piece, cut a raw stone (gem: its material), join three gems
##   kin {do, who?, what?}                                            who inherits (GameHeirship.command): `who` a child's id or a branch's place in the list
##   fest {place, act, choice?}                                       a turn at a town's festival (GameFestival.act): one of its acts or "family", and the move, dish, tale or ware chosen (where the heir stands is not replayed)
##   under {do, band?, key?, who?, id?}                               in the underworld (GameUnderworld.command): `do` "take" (gather a thing, look at a landmark, rest at the fire, take the hoard: `band` and its `key`), "dig" (cut a tile of rock: `band` and `key` "x,z") or "folk" (an answer `id` to one of its people, `who`); where the heir stands is not replayed
const OPS := ["rest", "work", "explore", "buy_potion", "found_family", "retire", "train", "travel", "hunt", "legend",
	"resolve", "clock", "turn", "act", "finish", "choose_heir", "bot_step", "bot_fight", "choose_best", "raise", "release", "undead_toll", "undead_wait", "pair", "name_line", "disarm", "mend", "cast", "gem", "kin", "fest", "under"]
const ACTS := ["attack", "defend", "potion", "flee", "ability"]
const KINDS := ["skill", "spell", "feat", "vial"]

var start: Dictionary = {}
var commands: Array = []
var checks: Array = []
var check_every: int = 25
var dynasty: GameDynasty = null     # the dynasty being recorded (recording only)


# ---------------------------------------------------------------- recording

## Founds a dynasty and starts a replay of it. `check_every` sets how often a fingerprint is kept (1 finds
## a divergence to the exact command).
## `p_hard` founds the house with hard-mode options (GameHardMode.choices decides what they are). Options the game
## would refuse found a plain house, as GameDynasty.new_game does, and the replay then says nothing about them.
## The autopilot is given none by default, so its replays do not change.
static func begin(p_seed: int, founder_name: String, class_id: String, bloodline_id: String, race_id: String = "human",
		p_sex: String = GameSex.MALE, p_check_every: int = 25, p_hard: Dictionary = {}, p_subclass: String = "", p_creative: Dictionary = {}) -> GameReplay:
	var r := GameReplay.new()
	r.check_every = maxi(1, p_check_every)
	r.start = {"seed": p_seed, "name": founder_name, "class": class_id, "bloodline": bloodline_id, "race": race_id, "sex": p_sex,
		"family_gen": GameKin.FAMILY_GEN, "gear_gen": GameWear.GEAR_GEN}
	if GameSubclass.has(p_subclass):
		r.start["subclass"] = p_subclass
	if not GameMods.stamp().is_empty():   # a run made with mods says which: the same commands play otherwise on other data
		r.start["mods"] = GameMods.stamp()
	if not p_hard.is_empty():
		var c := GameHardMode.choices(p_hard)
		if c["ok"] and not (c["hard"] as Dictionary).is_empty():
			r.start["hard"] = (c["hard"] as Dictionary).duplicate(true)
	if not p_creative.is_empty() and not r.start.has("hard"):   # never both: a creative house is never a hard-mode one
		var cc := GameCreative.choices(p_creative)
		if cc["ok"] and not (cc["creative"] as Dictionary).is_empty():
			r.start["creative"] = (cc["creative"] as Dictionary).duplicate(true)
	r.dynasty = found(r.start)
	return r


## Gives `cmd` to the dynasty and keeps it if it ran. Returns {ok, error}.
func do(cmd: Dictionary) -> Dictionary:
	var res := apply(dynasty, cmd)
	if res["ok"]:
		commands.append(cmd.duplicate(true))
		if commands.size() % check_every == 0:
			checks.append([commands.size() - 1, fingerprint(dynasty)])
	return res


## The autopilot lives on from here for up to `max_commands` commands, recording each decision, until the
## line ends or the heir dies with no successor to choose.
func bot_on(max_commands: int) -> void:
	var n := 0
	while n < max_commands and dynasty.state != "ended":
		n += 1
		var res: Dictionary
		if dynasty.state == "succession":
			res = do({"op": "choose_best"})
		elif dynasty.state == "life":
			if dynasty.battle != null:
				res = do({"op": "bot_fight"})
			elif dynasty.heir.age >= minf(dynasty.heir.lifespan, dynasty.heir.compute_lifespan(false)) * 0.9 and dynasty.can_retire():
				res = do({"op": "retire"})
			else:
				res = do({"op": "bot_step"})
		else:
			break
		if not res["ok"]:
			break


## The replay as a dictionary, with the end fingerprint taken now.
func to_dict() -> Dictionary:
	return {"format": FORMAT, "version": GameSaveVersion.CURRENT, "start": start.duplicate(true), "commands": commands.duplicate(true),
		"checks": checks.duplicate(true), "end": fingerprint(dynasty) if dynasty != null else ""}


func to_text() -> String:
	var json := JSON.stringify(to_dict())
	return PREFIX + Marshalls.raw_to_base64(json.to_utf8_buffer().compress(FileAccess.COMPRESSION_GZIP))


# ---------------------------------------------------------------- reading

## Reads a replay block. Returns {ok, error, replay}: `replay` is the checked dictionary. Spaces and line breaks
## are ignored. Anything not ours, damaged, from a newer game or the wrong shape is turned away with a reason.
static func from_text(text: String) -> Dictionary:
	var t := text
	for ws in [" ", "\n", "\r", "\t"]:
		t = t.replace(ws, "")
	if not t.begins_with(PREFIX):
		return _bad(GameMessages.text("life", "replay_not_replay"))
	var body := t.substr(PREFIX.length())
	var shape := RegEx.create_from_string("^[A-Za-z0-9+/]+={0,2}$")
	if body.length() % 4 != 0 or shape.search(body) == null:
		return _bad(GameMessages.text("life", "replay_unreadable"))
	var packed := Marshalls.base64_to_raw(body)
	if packed.is_empty():
		return _bad(GameMessages.text("life", "replay_unreadable"))
	if packed.size() < 18 or packed[0] != 0x1f or packed[1] != 0x8b:   # checked first so the engine never logs a decode error
		return _bad(GameMessages.text("life", "replay_unreadable"))
	var raw := packed.decompress_dynamic(MAX_BYTES, FileAccess.COMPRESSION_GZIP)
	if raw.is_empty():
		return _bad(GameMessages.text("life", "replay_incomplete"))
	var parsed: Variant = JSON.parse_string(raw.get_string_from_utf8())
	return check(parsed)


## Checks the shape of a replay dictionary (what is there and of which kind), not whether it plays.
static func check(v: Variant) -> Dictionary:
	if typeof(v) != TYPE_DICTIONARY:
		return _bad(GameMessages.text("life", "replay_nothing"))
	var d: Dictionary = v
	if str(d.get("format", "")) != FORMAT:
		return _bad(GameMessages.text("life", "replay_wrong_kind"))
	var ver: Variant = d.get("version", null)
	if typeof(ver) != TYPE_INT and typeof(ver) != TYPE_FLOAT:
		return _bad(GameMessages.text("life", "replay_no_game"))
	if int(ver) > GameSaveVersion.CURRENT:
		return _bad(GameMessages.text("life", "replay_newer"))
	var s: Variant = d.get("start", null)
	if typeof(s) != TYPE_DICTIONARY:
		return _bad(GameMessages.text("life", "replay_no_start"))
	for k in ["seed", "name", "class", "bloodline", "race", "sex"]:
		if not s.has(k):
			return _bad(GameMessages.text("life", "replay_start_lacks", {"key": k}))
	if typeof(s["seed"]) != TYPE_INT and typeof(s["seed"]) != TYPE_FLOAT:
		return _bad(GameMessages.text("life", "replay_seed"))
	for k in ["name", "class", "bloodline", "race", "sex"]:
		if typeof(s[k]) != TYPE_STRING:
			return _bad(GameMessages.text("life", "replay_start_not_text", {"key": k}))
	if not GameData.classes.has(s["class"]) or not GameData.races.has(s["race"]) or not GameData.traits.has(s["bloodline"]):
		return _bad(GameMessages.text("life", "replay_unknown_start"))
	if s.has("subclass") and (typeof(s["subclass"]) != TYPE_STRING or not GameSubclass.has(str(s["subclass"]))):
		return _bad(GameMessages.text("life", "replay_unknown_start"))
	var mods_line := GameMods.differs(GameMods.load_stamp(s.get("mods", [])))
	if mods_line != "":
		return _bad(GameMods.text("replay_differs", {"line": mods_line}))
	if s.has("hard"):
		var why := _hard_problem(s["hard"])
		if why != "":
			return _bad(why)
	if s.has("creative"):
		var why := _creative_problem(s["creative"])
		if why == "" and s.has("hard"):
			why = "The replay's founding is not allowed: " + GameCreative.text("with_hard")
		if why != "":
			return _bad(why)
	var cmds: Variant = d.get("commands", null)
	if typeof(cmds) != TYPE_ARRAY or (cmds as Array).size() > MAX_COMMANDS:
		return _bad(GameMessages.text("life", "replay_commands"))
	for c in cmds:
		if typeof(c) != TYPE_DICTIONARY or typeof(c.get("op", null)) != TYPE_STRING:
			return _bad(GameMessages.text("life", "replay_bad_command"))
	var cks: Variant = d.get("checks", [])
	if typeof(cks) != TYPE_ARRAY:
		return _bad(GameMessages.text("life", "replay_checks"))
	for c in cks:
		if typeof(c) != TYPE_ARRAY or c.size() != 2 or typeof(c[0]) != TYPE_FLOAT and typeof(c[0]) != TYPE_INT or typeof(c[1]) != TYPE_STRING:
			return _bad(GameMessages.text("life", "replay_checks"))
	if typeof(d.get("end", "")) != TYPE_STRING:
		return _bad(GameMessages.text("life", "replay_end"))
	return {"ok": true, "error": "", "replay": d}


## Why a replay's founding hard-mode options cannot stand, or "" when they can. An entry must be exactly what
## GameHardMode keeps for a house (only the options that are on, a cap from its list), so a damaged or hand-made
## entry is refused with the reason rather than founding a house the game never could. An empty entry is no options.
static func _hard_problem(h: Variant) -> String:
	if typeof(h) != TYPE_DICTIONARY:
		return "The replay's hard-mode options are damaged: they are not a list of options."
	var c := GameHardMode.choices(h)
	if not c["ok"]:
		return "The replay's hard-mode options are not allowed: " + str(c["text"])
	var kept: Dictionary = c["hard"]
	if kept.size() != (h as Dictionary).size():
		return "The replay's hard-mode options are not written as a house keeps them: only options that are on are written."
	for k in kept:
		if h[k] != kept[k]:
			return "The replay's hard-mode options are not written as a house keeps them: '%s' is not as kept." % str(k)
	return ""


## Why a replay's creative switches cannot stand, or "" when they can: exactly what GameCreative keeps (only switches that are on).
static func _creative_problem(c: Variant) -> String:
	if typeof(c) != TYPE_DICTIONARY:
		return "The replay's creative switches are damaged: they are not a list of switches."
	var k := GameCreative.choices(c)
	if not k["ok"]:
		return "The replay's creative switches are not allowed: " + str(k["text"])
	if (k["creative"] as Dictionary).size() != (c as Dictionary).size():
		return "The replay's creative switches are not written as a house keeps them: only switches that are on are written."
	return ""


static func _bad(why: String) -> Dictionary:
	return {"ok": false, "error": why, "replay": {}}


# ---------------------------------------------------------------- playing

## Plays a checked replay from its start. Returns {ok, error, dynasty, played, diverged_at}: `ok` is true when
## every command ran and every fingerprint, the end one included, matched. `diverged_at` is the index of the
## first command after which a fingerprint differed (-1 if none); when checks are sparse the real divergence
## is at or before it, after the previous check. `error` says what went wrong.
static func play(rep: Dictionary, stop_at: int = -1) -> Dictionary:
	var out := {"ok": false, "error": "", "dynasty": null, "played": 0, "diverged_at": -1}
	var shape := check(rep)
	if not shape["ok"]:
		out["error"] = shape["error"]
		return out
	var d := found(rep["start"])
	if d == null:
		out["error"] = GameMessages.text("life", "replay_no_founding")
		return out
	out["dynasty"] = d
	var want: Dictionary = {}
	for c in rep.get("checks", []):
		want[int(c[0])] = str(c[1])
	var cmds: Array = rep["commands"]
	var last := cmds.size() if stop_at < 0 else mini(stop_at, cmds.size())
	for i in last:
		var res := apply(d, cmds[i])
		if not res["ok"]:
			out["error"] = "Command %d (%s) could not run: %s" % [i, str(cmds[i].get("op", "?")), res["error"]]
			out["played"] = i
			return out
		out["played"] = i + 1
		if want.has(i) and fingerprint(d) != want[i]:
			out["diverged_at"] = i
			out["error"] = GameMessages.text("life", "replay_went_differently", {"i": int(i), "op": str(cmds[i].get("op", "?"))})
			return out
	if stop_at < 0 and str(rep.get("end", "")) != "" and fingerprint(d) != str(rep["end"]):
		out["diverged_at"] = cmds.size() - 1
		out["error"] = GameMessages.text("life", "replay_ended_differently")
		return out
	out["ok"] = true
	return out


# ---------------------------------------------------------------- the commands

static func found(s: Dictionary) -> GameDynasty:
	var hard: Dictionary = s["hard"] if typeof(s.get("hard")) == TYPE_DICTIONARY else {}
	var creative: Dictionary = s["creative"] if typeof(s.get("creative")) == TYPE_DICTIONARY else {}
	var d := GameDynasty.new_game(int(s["seed"]), str(s["name"]), str(s["class"]), str(s["bloodline"]), str(s["race"]), str(s["sex"]), str(s["subclass"]) if typeof(s.get("subclass")) == TYPE_STRING else "", hard, creative)
	d.family_gen = GameKin.load_family_gen(s.get("family_gen"))   # a replay recorded before these rules plays without them
	d.gear_gen = GameWear.load_gear_gen(s.get("gear_gen"))   # likewise
	return d


## A short fingerprint of everything a run has made so far: the dynasty as it would be saved (a fight in
## progress included) and the state of its dice. Not `family_gen` or `gear_gen` (the replay's start says them), `traffic_gen` (GameTraffic), `delve_gen`, `town_gen`, `world_gen` nor `far_gen` (how the dungeons, the towns, the
## home map and the far land are laid out, GameDungeonPlan, GameTownPlan, GameWorldGen.use_world and use_far): every house founded now has
## them, no command reads them, and replays recorded before them must still match.
static func fingerprint(d: GameDynasty) -> String:
	var saved := d.to_save()
	saved.erase("family_gen")
	saved.erase("traffic_gen")   # (only the open world's walk and its caravans read it: no command does)
	saved.erase("gear_gen")
	saved.erase("delve_gen")
	saved.erase("town_gen")
	saved.erase("world_gen")
	saved.erase("far_gen")
	saved.erase("kingdom_gen")
	return (JSON.stringify(saved, "", true) + "|" + str(d.rng.state)).sha256_text().substr(0, 16)


static func _no(why: String) -> Dictionary:
	return {"ok": false, "error": why}


## Runs one command on `d` after checking the game allows it. Returns {ok, error}; nothing runs on a refusal.
static func apply(d: GameDynasty, cmd: Dictionary) -> Dictionary:
	var op := str(cmd.get("op", ""))
	if op not in OPS:
		return _no(GameMessages.text("life", "replay_not_a_command", {"op": op}))
	var fight := d.battle != null
	var living := d.state == "life"
	match op:
		"choose_heir", "choose_best":
			if d.state != "succession":
				return _no(GameMessages.text("life", "no_heir_now"))
			if op == "choose_heir":
				if not _int(cmd.get("index")) or int(cmd["index"]) < 0 or int(cmd["index"]) >= d.candidates.size():
					return _no(GameMessages.text("life", "not_candidate"))
				d.choose_heir(int(cmd["index"]))
			else:
				GameBot.choose_best(d)
			return {"ok": true, "error": ""}
		"turn", "act", "finish", "bot_fight":
			if not living or not fight:
				return _no(GameMessages.text("life", "no_fight"))
			if op == "finish":
				if not d.battle.is_over():
					return _no(GameMessages.text("life", "fight_not_over"))
				d.finish_battle()
			elif op == "bot_fight":
				GameBot.fight(d)
			else:
				if d.battle.is_over():
					return _no(GameMessages.text("life", "fight_is_over"))
				if op == "turn":
					GameTactics.auto_turn(d.battle)
				else:
					var why := _act(d.battle, cmd)
					if why != "":
						return _no(why)
			return {"ok": true, "error": ""}
	# life ops
	if not living or fight:
		return _no(GameMessages.text("life", "cannot_now"))
	if op == "resolve":
		if not d.has_pending_event():
			return _no(GameMessages.text("life", "no_event"))
		if not _int(cmd.get("choice")) or int(cmd["choice"]) < 0:
			return _no(GameMessages.text("life", "not_a_choice"))
		d.resolve_event(int(cmd["choice"]))
		return {"ok": true, "error": ""}
	if op == "bot_step":
		GameBot.step(d)
		return {"ok": true, "error": ""}
	if d.has_pending_event():
		return _no(GameMessages.text("life", "event_waiting"))
	match op:
		"rest":
			d.rest()
		"work":
			d.work()
		"explore":
			d.explore()
		"buy_potion":
			d.buy_potion()
		"retire":
			if not d.can_retire():
				return _no(GameMessages.text("life", "too_soon_retire_replay"))
			d.retire()
		"found_family":
			if not d.can_found_family():
				return _no(GameMessages.text("life", "cannot_found_yet"))
			d.found_family(int(cmd["mate"]) if _int(cmd.get("mate")) else -1)
		"train":
			if typeof(cmd.get("stat")) != TYPE_STRING or not d.heir.training.has(cmd["stat"]):
				return _no(GameMessages.text("life", "not_a_stat"))
			d.train(cmd["stat"])
		"travel":
			if typeof(cmd.get("to")) != TYPE_STRING or str(cmd["to"]) == "":
				return _no(GameMessages.text("life", "nowhere_travel"))
			d.travel(cmd["to"])
		"hunt":
			if typeof(cmd.get("kind")) != TYPE_STRING or not GameData.bal("hunt_rewards").has(cmd["kind"]):
				return _no(GameMessages.text("life", "not_a_hunt"))
			d.start_hunt(cmd["kind"])
		"legend":
			if d.start_legend() == null:
				return _no(GameMessages.text("life", "no_legend"))
		"raise":
			if not _int(cmd.get("foe")):
				return _no(GameMessages.text("life", "not_a_choice"))
			var why_raise := GameRaiseDead.raise_why(d, int(cmd["foe"]))
			if why_raise != "":
				return _no(why_raise)
			GameRaiseDead.raise(d, int(cmd["foe"]))
		"release":
			if not _int(cmd.get("id")) or GameRaiseDead.find(d, int(cmd["id"])).is_empty():
				return _no(GameMessages.text("life", "not_a_choice"))
			GameRaiseDead.release(d, int(cmd["id"]))
		"disarm":
			if typeof(cmd.get("place")) != TYPE_STRING or typeof(cmd.get("trap")) != TYPE_STRING:
				return _no(GameMessages.text("life", "not_a_choice"))
			GameDungeonPlan.use_world(d)
			if GameFarDungeons.is_far(str(cmd["place"])):   # (its floors come of the far land's places)
				GameTownPlan.use(d.seed_value, d.town_gen)
				GameWorldGen.sync(d)
			var space := GameDungeonFloors.space_of_key(str(cmd["place"]), str(cmd["trap"]))   # (a trap of a lower floor says so)
			if not GameDungeons.is_dungeon(space) or not GameDungeons.would_notice(d, space, str(cmd["trap"])):
				return _no(GameDungeons.text("no_trap"))
			if bool(GameDungeons.disarm(d, space, str(cmd["trap"]), GameCasting.ward_up(d)).get("warded", false)):
				GameCasting.spend_ward(d)
		"cast":
			var why_cast := _cast(d, cmd)
			if why_cast != "":
				return _no(why_cast)
		"mend":
			if typeof(cmd.get("item")) != TYPE_STRING:
				return _no(GameMessages.text("life", "not_a_choice"))
			var at := "home" if typeof(cmd.get("home")) == TYPE_BOOL and cmd["home"] else ""
			if at == "home" and not GameWear.has_home_forge(d):
				return _no(GameWear.text("no_forge"))
			var why_mend := GameWear.why_not(d, str(cmd["item"]), at)
			if why_mend != "":
				return _no(why_mend)
			GameWear.repair(d, str(cmd["item"]), at)
		"gem":
			for k in ["work", "shop", "gem"]:
				if typeof(cmd.get(k)) != TYPE_STRING:
					return _no(GameMessages.text("life", "not_a_choice"))
			var done := {}
			match str(cmd["work"]):
				"set":
					done = GameGems.set_gem(d, cmd["shop"], str(cmd.get("item", "")), cmd["gem"])
				"take":
					done = GameGems.take_out(d, cmd["shop"], str(cmd.get("item", "")), cmd["gem"])
				"cut":
					done = GameGems.cut(d, cmd["shop"], cmd["gem"])
				"join":
					done = GameGems.combine(d, cmd["shop"], cmd["gem"])
				_:
					return _no(GameMessages.text("life", "not_a_choice"))
			if not done["ok"]:
				return _no(str(done["text"]))
		"kin":
			if typeof(cmd.get("do")) != TYPE_STRING or cmd["do"] not in GameHeirship.COMMANDS or cmd.has("who") and not _int(cmd["who"]) or cmd.has("what") and typeof(cmd["what"]) != TYPE_STRING:
				return _no(GameMessages.text("life", "not_a_choice"))
			var settled := GameHeirship.command(d, str(cmd["do"]), int(cmd.get("who", -1)), str(cmd.get("what", "")))
			if not bool(settled["ok"]):
				return _no(str(settled["message"]))
		"undead_toll":
			var why_pay := GameUndeadWelcome.pay_why(d)
			if why_pay != "":
				return _no(why_pay)
			GameUndeadWelcome.pay(d)
		"undead_wait":
			var why_wait := GameUndeadWelcome.wait_why(d)
			if why_wait != "":
				return _no(why_wait)
			GameUndeadWelcome.leave_outside(d)
		"pair":
			if not _int(cmd.get("id")) or not _int(cmd.get("mate")) or not GameBreeding.set_mate(d, int(cmd["id"]), int(cmd["mate"])):
				return _no(GameMessages.text("life", "not_a_choice"))
		"name_line":
			if not _int(cmd.get("id")) or typeof(cmd.get("name")) != TYPE_STRING or not GameBreeding.set_line_name(d, int(cmd["id"]), str(cmd["name"])):
				return _no(GameMessages.text("life", "not_a_choice"))
		"fest":
			for k in ["place", "act", "choice"]:
				if typeof(cmd.get(k, "")) != TYPE_STRING:
					return _no(GameMessages.text("life", "cannot_now"))
			var turn := GameFestival.act(d, str(cmd.get("place", "")), str(cmd.get("act", "")), str(cmd.get("choice", "")))
			if not bool(turn["ok"]):
				return _no(str(turn["text"]))
		"under":
			for k in ["do", "band", "key", "who", "id"]:
				if typeof(cmd.get(k, "")) != TYPE_STRING:
					return _no(GameMessages.text("life", "cannot_now"))
			var below := GameUnderworld.command(d, cmd)
			if not bool(below["ok"]):
				return _no(" ".join(below["lines"]))
		"clock":
			if (typeof(cmd.get("seconds")) != TYPE_FLOAT and typeof(cmd.get("seconds")) != TYPE_INT) or not is_finite(float(cmd["seconds"])) or float(cmd["seconds"]) <= 0.0:
				return _no(GameMessages.text("life", "not_a_time"))
			GameClock.feed(d, float(cmd["seconds"]))
	return {"ok": true, "error": ""}


static func _int(v: Variant) -> bool:
	return typeof(v) == TYPE_INT or (typeof(v) == TYPE_FLOAT and is_finite(v) and v == floorf(v))


## The heir's own casting outside a fight ("" when it ran, else why it could not).
static func _cast(d: GameDynasty, cmd: Dictionary) -> String:
	if typeof(cmd.get("spell")) != TYPE_STRING or typeof(cmd.get("use", "")) != TYPE_STRING:
		return GameFieldSpells.text("unknown")
	if str(cmd.get("use", "")) == "":
		var r := GameCasting.self_cast(d, str(cmd["spell"]))
		return "" if r["ok"] else str(r["text"])
	if typeof(cmd.get("space")) != TYPE_STRING or ["x", "z", "dx", "dz", "depth"].any(func(k): return not _int(cmd.get(k)) or absf(float(cmd[k])) > 1.0e9):
		return GameFieldSpells.text("unknown")
	GameTownPlan.use(d.seed_value, d.town_gen)
	GameWorldGen.sync(d)
	GameDungeonPlan.use_world(d)
	var at := {"space": str(cmd["space"])}
	for k in ["x", "z", "dx", "dz", "depth"]:
		at[k] = int(cmd[k])
	if str(at["space"]) == "world" and not GameWorldGen.in_world(int(at["x"]), int(at["z"])):
		return GameFieldSpells.text("unknown")
	at["dx"] = signi(int(at["dx"]))
	at["dz"] = signi(int(at["dz"]))
	var out := GameFieldSpells.apply(d, str(cmd["spell"]), str(cmd["use"]), at)
	return "" if out["ok"] else str(out["text"])


## The heir's own battle command, through the battle's public methods as the screens call them. "" when it ran,
## else why it could not.
static func _act(b: GameBattle, cmd: Dictionary) -> String:
	var act := str(cmd.get("act", ""))
	if act not in ACTS:
		return GameMessages.text("life", "replay_not_battle_action", {"act": act})
	var target := -1
	var ref := str(cmd.get("target", ""))
	if ref.begins_with("enemy:"):
		target = int(ref.get_slice(":", 1))
		if target < 0 or target >= b.enemies.size():
			return GameMessages.text("life", "no_such_foe")
	match act:
		"attack":
			b.attack(target)
		"defend":
			b.defend()
		"potion":
			b.use_potion()
		"flee":
			b.flee()
		"ability":
			var kind := str(cmd.get("kind", ""))
			var id := str(cmd.get("id", ""))
			if kind not in KINDS:
				return GameMessages.text("life", "replay_not_ability", {"kind": kind})
			match kind:
				"skill":
					var skills: Array = GameSkillTree.skills(b.heir)
					for i in skills.size():
						if str(skills[i]["id"]) == id:
							b.use_skill(i, target)
							return ""
					return GameMessages.text("life", "replay_no_skill", {"id": id})
				"spell":
					if id not in b.heir.spells:
						return GameMessages.text("life", "replay_no_spell", {"id": id})
					b.cast_spell(id, target)
				"feat":
					var at := b.heir.equipped_feats.find(id)
					if at < 0:
						return GameMessages.text("life", "replay_feat_not_equipped", {"id": id})
					b.use_feat(at, target)
				"vial":
					if id not in b.heir.inventory:
						return GameMessages.text("life", "replay_no_vial", {"id": id})
					b.throw_vial(id, target)
	return ""
