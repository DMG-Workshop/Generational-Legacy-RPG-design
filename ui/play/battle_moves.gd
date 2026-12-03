## How each move looks in a fight: which pose the figure strikes, whether it steps in, and which effects of
## data/art/effects.json play where (data/art/moves.json). A feat, spell or class skill is known from the name
## its `cast` event carries; a plain blow from the weapon the striker holds (or none); a foe's blow from the
## creature; a status from its id. Every one has a style of its own in the data, and the validator holds the
## data to that. Rendering only: it reads the typed events and the figures, never a rule or a die, so a
## fight's events and log are the same with or without it, and with reduced motion only the poses' state is kept.
extends RefCounted

const PATH := "res://data/art/moves.json"
const BattleFx := preload("res://ui/play/battle_fx.gd")
const AT := ["caster", "target", "above", "paths", "path_back", "beam", "party"]
const POSES := ["attack", "cast", "guard", "heavy", "thrust", "shoot", "kick", "flurry", "spin", "shout", "channel", "vanish", "leap"]
const ELEMENT_FX := ["_bolt", "_burst"]   # the spell element's own bolt and burst (data/art/effects.json "elements")

static var _data: Dictionary = {}
static var _loaded := false
static var _names: Dictionary = {}   # lower-case name -> ability id


static func data() -> Dictionary:
	if not _loaded:
		_loaded = true
		var v = JSON.parse_string(FileAccess.get_file_as_string(PATH)) if FileAccess.file_exists(PATH) else null
		_data = v if typeof(v) == TYPE_DICTIONARY else {}
	return _data


static func reset() -> void:
	_loaded = false
	_data = {}
	_names = {}


static func _json(path: String) -> Dictionary:
	var v = JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null
	return v if typeof(v) == TYPE_DICTIONARY else {}


## Every move a fight can name, as {id: name}: the feats, the spells, each class's skills and the dragon's breath.
static func known_abilities() -> Dictionary:
	var out := {}
	var feats: Variant = _json("res://data/feats/feats.json").get("feats", {})
	for f in (feats.values() if typeof(feats) == TYPE_DICTIONARY else feats if typeof(feats) == TYPE_ARRAY else []):
		if typeof(f) == TYPE_DICTIONARY:
			out[str(f.get("id", ""))] = str(f.get("name", ""))
	for s in _json("res://data/spells/spells.json").get("spells", []):
		if typeof(s) == TYPE_DICTIONARY:
			out[str(s.get("id", ""))] = str(s.get("name", ""))
	for c in _json("res://data/classes/classes.json").get("classes", []):
		if typeof(c) == TYPE_DICTIONARY:
			for k in c.get("skills", []):
				if typeof(k) == TYPE_DICTIONARY:
					out[str(k.get("id", ""))] = str(k.get("name", ""))
	out["dragons_breath"] = GameMessages.text("life", "ability_dragons_breath")
	out.erase("")
	return out


## The id of the move a `cast` event names ("" when none is known).
static func ability_id(name: String) -> String:
	if _names.is_empty():
		var all := known_abilities()
		for id in all:
			_names[str(all[id]).to_lower()] = id
	return str(_names.get(name.to_lower(), ""))


static func _table(key: String) -> Dictionary:
	var t: Variant = data().get(key, {})
	return t if typeof(t) == TYPE_DICTIONARY else {}


## The style a move, weapon kind or creature shows ("" when the data has none).
static func ability_style(id: String) -> String:
	return str(_table("abilities").get(id, ""))


static func weapon_style(kind: String) -> String:
	var w := _table("weapons")
	return str(w.get(kind, w.get("", "")))


static func foe_style(creature_id: String) -> String:
	var f := _table("foes")
	return str(f.get(creature_id, f.get("default", "")))


static func style(name: String) -> Dictionary:
	var s: Variant = _table("styles").get(name, {})
	return s if typeof(s) == TYPE_DICTIONARY else {}


## What shows when a status takes hold: {fx, tint, at} or {}.
static func status_look(id: String) -> Dictionary:
	var s: Variant = _table("statuses").get(id, {})
	return s if typeof(s) == TYPE_DICTIONARY else {}


## The effect a step shows: its own, or for "_bolt"/"_burst" the element's (the plain pulse and orb with none).
static func step_fx(step: Dictionary, element: String) -> String:
	var fx := str(step.get("fx", ""))
	if fx in ELEMENT_FX:
		var table: Dictionary = BattleFx.data().get("elements", {})
		var row: Variant = table.get(element, table.get("none", {}))
		return str((row as Dictionary).get(fx.trim_prefix("_"), "")) if typeof(row) == TYPE_DICTIONARY else ""
	return fx


## A step's colour: its own, or for "element" the spell's (else the style's own colour, else the neutral tint).
static func step_tint(step: Dictionary, element: String, style_tint: String = "") -> Color:
	var t := str(step.get("tint", "element"))
	if t == "element":
		t = GameCombat.element_color(element) if element != "" else (style_tint if style_tint != "" else str(BattleFx.data().get("neutral_tint", "#e8e4f4")))
	return Color.html(t) if Color.html_is_valid(t) else Color.WHITE


## Plays a style. `caster` is the striker's point, `targets` the points struck, `party` the points of the
## heir and companions standing; `px` units to the art pixel; `foe` turns it to face left. Returns the effect
## nodes made (none with reduced motion). Positions are in `parent`'s units.
static func play(parent: Control, style_name: String, element: String, caster: Vector2, targets: Array, party: Array, px: float, foe: bool = false, above: float = 0.0) -> Array:
	var made: Array = []
	var s := style(style_name)
	var travel := float(BattleFx.data().get("travel_seconds", 0.2))
	for step in s.get("steps", []):
		if typeof(step) != TYPE_DICTIONARY:
			continue
		var fx := step_fx(step, element)
		var tint := step_tint(step, element, str(s.get("tint", "")))
		var delay := float(step.get("delay", 0.0)) + (travel if bool(step.get("after_travel", false)) else 0.0)
		var at := str(step.get("at", "target"))
		var points: Array = []
		match at:
			"caster":
				points = [[caster, Vector2.INF, false]]
			"party":
				for p in (party if not party.is_empty() else [caster]):
					points.append([p, Vector2.INF, false])
			"paths":
				for t in (targets if not targets.is_empty() else [caster]):
					points.append([caster, t, false])
			"path_back":
				for t in targets.slice(0, 1):
					points.append([t, caster, false])
			"beam":
				for t in targets:
					points.append([caster, t, true])
			"above":
				for t in (targets if not targets.is_empty() else [caster]):
					points.append([t + Vector2(0, -above), Vector2.INF, false])
			_:
				for t in (targets if not targets.is_empty() else [caster]):
					points.append([t, Vector2.INF, false])
		var times := maxi(1, int(step.get("repeat", 1)))
		var gap := float(step.get("gap", 0.08))
		for k in times:
			for pt in points:
				var flip := foe != (k % 2 == 1)   # a repeated blow comes from the other side each time
				var node := BattleFx.play_effect(parent, fx, tint, pt[0], px, pt[1], flip, delay + gap * float(k), pt[2])
				if node != null:
					made.append(node)
	return made


# ---------------------------------------------------------------- the data's checks

## Problems with moves.json, one readable line each; [] when it is sound.
static func validate() -> Array:
	var out: Array = []
	var d := data()
	if d.is_empty():
		return ["moves: data/art/moves.json is missing or unreadable"]
	var effects: Dictionary = BattleFx.data().get("effects", {})
	var styles := _table("styles")
	if styles.is_empty():
		return ["moves: styles must be a table"]
	var used := {}
	for name in styles:
		var s: Variant = styles[name]
		if typeof(s) != TYPE_DICTIONARY:
			out.append("moves: style %s must be a table" % name)
			continue
		if not POSES.has(str(s.get("pose", ""))):
			out.append("moves: style %s needs a pose, one of %s" % [name, ", ".join(POSES)])
		if typeof(s.get("lunge")) != TYPE_BOOL:
			out.append("moves: style %s needs lunge true or false" % name)
		var steps: Variant = s.get("steps", [])
		if typeof(steps) != TYPE_ARRAY or (steps as Array).is_empty():
			out.append("moves: style %s needs at least one step" % name)
			continue
		for st in steps:
			if typeof(st) != TYPE_DICTIONARY:
				out.append("moves: a step of %s must be a table" % name)
				continue
			var fx := str(st.get("fx", ""))
			if not ELEMENT_FX.has(fx) and not effects.has(fx):
				out.append("moves: style %s names the effect '%s', which does not exist" % [name, fx])
			if not AT.has(str(st.get("at", ""))):
				out.append("moves: a step of %s needs an 'at' of %s" % [name, ", ".join(AT)])
			var t := str(st.get("tint", ""))
			if t != "element" and not Color.html_is_valid(t):
				out.append("moves: a step of %s needs a tint that is a colour or 'element'" % name)
			if float(st.get("delay", 0.0)) < 0.0 or float(st.get("delay", 0.0)) > 1.0:
				out.append("moves: a step of %s waits from 0 to 1 second" % name)
			if int(st.get("repeat", 1)) < 1 or int(st.get("repeat", 1)) > 5:
				out.append("moves: a step of %s repeats from 1 to 5 times" % name)
	var lists := {"abilities": _table("abilities"), "weapons": _table("weapons"), "foes": _table("foes")}
	for key in lists:
		for k in lists[key]:
			var sn := str(lists[key][k])
			used[sn] = true
			if not styles.has(sn):
				out.append("moves: %s %s names the style '%s', which does not exist" % [key, k, sn])
	for id in known_abilities():
		if not lists["abilities"].has(id):
			out.append("moves: the move %s has no style in abilities" % id)
	for id in lists["abilities"]:
		if not known_abilities().has(id):
			out.append("moves: abilities lists %s, which is no feat, spell or class skill" % id)
	for kind in _json("res://data/feats/feats.json").get("weapon_kinds", {}):
		if not lists["weapons"].has(kind):
			out.append("moves: the weapon kind %s has no blow in weapons" % kind)
	if not lists["weapons"].has(""):
		out.append("moves: weapons needs a blow for no weapon ('')")
	if not lists["foes"].has("default"):
		out.append("moves: foes needs a default")
	for c in _json("res://data/creatures/creatures.json").get("creatures", []):
		if typeof(c) == TYPE_DICTIONARY and not lists["foes"].has(str(c.get("id", ""))):
			out.append("moves: the creature %s has no attack in foes" % c.get("id", "?"))
	for name in styles:
		if not used.has(name):
			out.append("moves: the style %s is used by nothing" % name)
	var st_table := _table("statuses")
	var ids: Array = []
	for src in [_json("res://data/combat/statuses.json").get("statuses", []), _json("res://data/feats/feats.json").get("statuses", [])]:
		for row in (src if typeof(src) == TYPE_ARRAY else []):
			if typeof(row) == TYPE_DICTIONARY and not ids.has(str(row.get("id", ""))):
				ids.append(str(row.get("id", "")))
	for id in ids:
		var row: Variant = st_table.get(id)
		if typeof(row) != TYPE_DICTIONARY:
			out.append("moves: the status %s has no look in statuses" % id)
			continue
		if not effects.has(str(row.get("fx", ""))):
			out.append("moves: status %s names the effect '%s', which does not exist" % [id, row.get("fx", "")])
		if not Color.html_is_valid(str(row.get("tint", ""))):
			out.append("moves: status %s needs a tint that is a colour" % id)
		if row.has("at") and not ["target", "above"].has(str(row["at"])):
			out.append("moves: status %s shows at the target or above it" % id)
	return out
