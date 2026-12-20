## The council's lessons (data/ui/lessons.json): short how-to guides, each told by one of the council's advisors (GameCouncil), offered
## the first time the player meets what it teaches (a `trigger`: the open world, the action bar, the Menu, a fight, the life screen, the
## notice board, mounts, building, digging, the world map, a family) and readable any time from the How to play index. No UI, no dice and
## nothing saved: which lessons were offered or read, and whether the advisors offer them at all, are the screen's to keep in
## user://settings.cfg (UiSettings.lessons_*), so an old save and the autopilot are untouched.
class_name GameLessons
extends RefCounted

## The moments a lesson may be offered at, by the names the data uses. A screen calls `LessonOffer.offer(host, trigger)` at each.
const TRIGGERS := ["open_world", "action_bar", "menu", "battle", "life", "board", "mount", "build", "mine", "world_map", "family", "intro"]

static var _cache: Dictionary = {}


static func data() -> Dictionary:
	if _cache.is_empty():
		_cache = GameData.load_json("res://data/ui/lessons.json")
	return _cache


static func text(key: String, vals: Dictionary = {}) -> String:
	return str(data()["text"].get(key, key)).format(vals)


## Every lesson, in the order of the index.
static func lessons() -> Array:
	return data().get("lessons", [])


static func lesson(id: String) -> Dictionary:
	for l in lessons():
		if str(l["id"]) == id:
			return l
	return {}


## The lesson to offer at `trigger`, or {} when every lesson of it is in `seen` (read, or turned down for good).
static func for_trigger(trigger: String, seen: Array) -> Dictionary:
	for l in lessons():
		if str(l["trigger"]) == trigger and str(l["id"]) not in seen and not bool(l.get("intro", false)):
			return l   # the intro is shown by the life screen itself, never asked for with a card
	return {}


## The story's opening lesson (`intro: true`), or {}.
static func intro() -> Dictionary:
	for l in lessons():
		if bool(l.get("intro", false)):
			return l
	return {}


## Who tells a lesson: {name, title, race, class, color} of its advisor (GameCouncil's council, never a stepped-down heir: a lesson is
## the same in every house).
static func teller(l: Dictionary) -> Dictionary:
	return GameCouncil.advisor(str(l.get("advisor", "")))


static func validate() -> Array:
	var bad: Array = []
	var dat: Dictionary = GameData.load_json("res://data/ui/lessons.json")
	if dat.is_empty() or not dat.has("lessons") or not dat.has("text") or not dat.has("settings"):
		return ["lessons.json: needs settings, text and lessons"]
	var page_max := int(dat["settings"].get("page_max", 0))
	var ask_max := int(dat["settings"].get("ask_max", 0))
	if page_max < 80 or ask_max < 20:
		bad.append("lessons.json: settings.page_max must be at least 80 and ask_max at least 20")
	for k in ["offer_head", "show", "later", "never", "index_title", "index_note", "next", "back", "done", "page", "on", "off", "reset", "read", "button", "button_tip"]:
		if not dat["text"].has(k):
			bad.append("lessons.json: text.%s is missing" % k)
	var ids := {}
	var used := {}
	for l in dat["lessons"]:
		var id := str(l.get("id", ""))
		if id == "" or ids.has(id):
			bad.append("lessons.json: a lesson needs an id of its own ('%s')" % id)
		ids[id] = true
		if str(l.get("trigger", "")) not in TRIGGERS:
			bad.append("lessons.json: %s has an unknown trigger '%s'" % [id, l.get("trigger", "")])
		used[str(l.get("trigger", ""))] = true
		if GameCouncil.advisor(str(l.get("advisor", ""))).is_empty():
			bad.append("lessons.json: %s is told by an unknown advisor '%s'" % [id, l.get("advisor", "")])
		if str(l.get("title", "")) == "":
			bad.append("lessons.json: %s needs a title" % id)
		var ask := str(l.get("ask", ""))
		if ask == "" or ask.length() > ask_max:
			bad.append("lessons.json: %s needs an ask of 1 to %d characters" % [id, ask_max])
		var pages: Variant = l.get("pages", [])
		if typeof(pages) != TYPE_ARRAY or (pages as Array).is_empty():
			bad.append("lessons.json: %s needs pages" % id)
			continue
		for p in pages:
			if str(p) == "" or GameText.fill_keys(str(p)).length() > page_max:   # as read, its {key_<action>} a key
				bad.append("lessons.json: a page of %s must be 1 to %d characters" % [id, page_max])
	for t in TRIGGERS:
		if t != "intro" and not used.has(t):
			bad.append("lessons.json: no lesson is offered at '%s'" % t)
	return bad
