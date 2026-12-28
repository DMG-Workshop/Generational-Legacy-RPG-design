## Controller rumble (data/ui/rumble.json, checked by tools/check_data.gd). `cue` is asked by Sound for every sound it is given (also with
## sound off) and shakes the pad for those the data names; `feel` is for moments with no sound of their own. Only the pad that was touched
## last shakes: PadFocus sets `device`, and a key, click or touch puts it back to -1. How strong is the player's, in settings.cfg, never the
## save. A weaker shake never cuts a stronger one short. View side only; `log` says what was started (the tests read it).
extends RefCounted

const UiSettings := preload("res://ui/play/ui_settings.gd")
const PATH := "res://data/ui/rumble.json"
const KEY := "rumble"
const LOG_KEEP := 40
const FEELS := ["heavy", "kill", "dig", "fell", "bite", "test"]   # what the code asks for by name

static var _cache: Dictionary = {}
static var device := -1
static var log: Array = []
static var _until := 0.0    # when the shake under way ends (seconds)
static var _force := 0.0    # and how strong it is


static func data() -> Dictionary:
	if _cache.is_empty():
		_cache = GameData.load_json(PATH)
	return _cache


static func text(key: String) -> String:
	return str(data()["text"][key])


static func _step(id: String) -> Dictionary:
	for s in data()["strengths"]:
		if str(s["id"]) == id:
			return s
	return {}


## The strength in use: the stored one if the game knows it, else the default.
static func strength() -> String:
	var v: Variant = UiSettings.stored(KEY, "")
	return str(v) if typeof(v) == TYPE_STRING and not _step(str(v)).is_empty() else str(data()["default"])


static func set_strength(id: String) -> bool:
	return not _step(id).is_empty() and UiSettings.store(KEY, id)


static func cue(name: String) -> bool:
	return _start(name, data()["cues"].get(name, {}))


static func feel(name: String) -> bool:
	return _start(name, data()["feels"].get(name, {}))


static func _start(name: String, def: Dictionary) -> bool:
	if def.is_empty() or device < 0:
		return false
	var scale := float(_step(strength())["scale"])
	if scale <= 0.0:
		return false
	var weak := float(def["weak"]) * scale
	var strong := float(def["strong"]) * scale
	var now := Time.get_ticks_msec() / 1000.0
	if now < _until and maxf(weak, strong) < _force:
		return false
	_force = maxf(weak, strong)
	_until = now + float(def["seconds"])
	log.append(name)
	if log.size() > LOG_KEEP:
		log = log.slice(LOG_KEEP / 2)
	Input.start_joy_vibration(device, weak, strong, float(def["seconds"]))
	return true


## The pad that is in use, -1 when the keyboard, mouse or a finger took over (what still shakes stops).
static func use(pad: int) -> void:
	if pad == device:
		return
	if device >= 0:
		Input.stop_joy_vibration(device)
	device = pad
	_until = 0.0


static func validate() -> Array:
	var bad: Array = []
	var d := data()
	for k in ["max_seconds", "default", "strengths", "cues", "feels", "text"]:
		if not d.has(k):
			return ["rumble.json: %s is missing" % k]
	if _step(str(d["default"])).is_empty() or _step("off").is_empty():
		bad.append("rumble.json: the default must be a strength, and one must be 'off'")
	for s in d["strengths"]:
		if str(s.get("name", "")) == "" or not GameLoad.is_num(s.get("scale")) or float(s["scale"]) < 0.0 or float(s["scale"]) > 1.0 or (str(s["id"]) == "off") != (float(s["scale"]) == 0.0):
			bad.append("rumble.json: strength '%s' needs a name and a scale of 0 to 1, 0 only for off" % s.get("id", ""))
	var sounds: Dictionary = GameData.load_json("res://data/ui/sound.json").get("cues", {})
	for n in d["cues"]:
		if not sounds.has(n):
			bad.append("rumble.json: '%s' is no sound of sound.json" % n)
	for n in FEELS:
		if not d["feels"].has(n):
			bad.append("rumble.json: the feel '%s' is missing" % n)
	for part in ["cues", "feels"]:
		for n in d[part]:
			var r: Dictionary = d[part][n]
			for k in ["weak", "strong", "seconds"]:
				if not GameLoad.is_num(r.get(k)) or float(r[k]) < 0.0 or float(r[k]) > (1.0 if k != "seconds" else float(d["max_seconds"])):
					bad.append("rumble.json: %s.%s: %s is missing or out of range" % [part, n, k])
			if float(r.get("weak", 0)) + float(r.get("strong", 0)) <= 0.0 or float(r.get("seconds", 0)) <= 0.0:
				bad.append("rumble.json: %s.%s shakes nothing" % [part, n])
	for k in ["title", "about"]:
		if str(d["text"].get(k, "")) == "":
			bad.append("rumble.json: text.%s is missing" % k)
	return bad
