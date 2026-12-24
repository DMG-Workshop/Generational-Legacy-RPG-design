## The button hints a gamepad player sees on screen (data/ui/pad_hints.json): what each button does in the context the pad is in now, with the
## names that suit the pad that is plugged in (Cross for a PlayStation pad, A for an Xbox one). Pure: no UI, no state, nothing saved.
class_name GamePadHints
extends RefCounted

const PATH := "res://data/ui/pad_hints.json"
const CONTEXTS := ["world", "ring", "ring_actions", "ring_actions_turn", "ring_orders", "ring_build", "panel", "pack", "battle", "battle_party", "battle_ally"]
const BATTLE_TEXT := {"target": ["{name}", "{prev}", "{next}"], "aim": ["{ability}", "{prev}", "{next}", "{ok}", "{verb}"], "ally": ["{ability}", "{prev}", "{next}", "{ok}"]}   # the fight's lines and what each must name

static var _cache: Dictionary = {}


static func data() -> Dictionary:
	if _cache.is_empty():
		_cache = GameData.load_json(PATH)
	return _cache


static func setting(key: String) -> Variant:
	return data()["settings"][key]


## The style of the pad called `joy_name` (what Input.get_joy_name gives): the first style with a word in the name, else the default.
static func style_of(joy_name: String) -> String:
	var n := joy_name.to_lower()
	for s in (data()["styles"] as Dictionary):
		for w in data()["styles"][s]["words"]:
			if str(w) in n:
				return str(s)
	return str(setting("default_style"))


## What a button is called in a style ("" for a button the style does not name).
static func glyph(button: String, style: String) -> String:
	var st: Dictionary = data()["styles"].get(style, data()["styles"][str(setting("default_style"))])
	return str(st["names"].get(button, ""))


## The hints of a context: [{button, glyph, label}] in the order the data gives them. Two hints with the same label are shown once
## (the ring's Open is on A and on the button that opened it).
static func hints(context: String, style: String) -> Array:
	var out: Array = []
	var seen := {}
	for h in data()["contexts"].get(context, []):
		var label := str(h["label"])
		if seen.has(label):
			continue
		seen[label] = true
		out.append({"button": str(h["button"]), "glyph": glyph(str(h["button"]), style), "label": label})
	return out


## A fight's line over its commands ("target", "aim" or "ally"), filled in.
static func battle_text(key: String, vals: Dictionary) -> String:
	return str(data()["battle_text"][key]).format(vals)


## The hints as one line of text: "A Press   B Back   Menu Menu".
static func line(context: String, style: String) -> String:
	var parts: Array = []
	for h in hints(context, style):
		parts.append("%s %s" % [h["glyph"], h["label"]])
	return "   ".join(parts)


static func validate() -> Array:
	var bad: Array = []
	var dat := data()
	for k in ["settings", "styles", "contexts"]:
		if not dat.has(k):
			return ["pad_hints.json: needs %s" % k]
	if not dat["styles"].has(str(dat["settings"].get("default_style", ""))):
		bad.append("pad_hints.json: settings.default_style is not a style")
	for s in dat["styles"]:
		for need in ["a", "b", "x", "y", "start", "back", "trigger_left", "move", "stick"]:
			if str(dat["styles"][s]["names"].get(need, "")) == "":
				bad.append("pad_hints.json: style '%s' has no name for '%s'" % [s, need])
	for c in CONTEXTS:
		if not dat["contexts"].has(c) or (dat["contexts"][c] as Array).is_empty():
			bad.append("pad_hints.json: context '%s' is missing or empty" % c)
	for k in ["fight_room_px", "fight_outline_px"]:
		if float(dat["settings"].get(k, 0)) <= 0.0:
			bad.append("pad_hints.json: settings.%s must be above 0" % k)
	for k in BATTLE_TEXT:
		for hole in BATTLE_TEXT[k]:
			if not str((dat.get("battle_text", {}) as Dictionary).get(k, "")).contains(hole):
				bad.append("pad_hints.json: battle_text.%s is missing or does not say %s" % [k, hole])
	var actions: Dictionary = GameData.load_json("res://data/ui/input.json")["actions"]
	for c in dat["contexts"]:
		if c not in CONTEXTS:
			bad.append("pad_hints.json: '%s' is not a context the game uses" % c)
		for h in dat["contexts"][c]:
			var b := str(h.get("button", ""))
			if str(h.get("label", "")) == "" or str(dat["styles"][str(dat["settings"]["default_style"])]["names"].get(b, "")) == "":
				bad.append("pad_hints.json: %s has a hint with no label or an unnamed button '%s'" % [c, b])
			if h.has("action"):
				var a: Dictionary = actions.get(str(h["action"]), {})
				if a.is_empty() or (b not in a.get("pad_buttons", []) and not (a.get("pad_axes", []) as Array).any(func(ax): return str(ax[0]) == b)):
					bad.append("pad_hints.json: %s says %s does '%s', but input.json does not bind it" % [c, b, h["action"]])
	return bad
