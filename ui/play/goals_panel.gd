## The house's goals, letters and rivals (see GameHouseGoals, GameLetters, GameRivals). The top is the goal the house is chasing (its
## progress, what each stage pays, the race with a rival house) or, with none, the goals it may pick; under it the letters the dead have
## left, and the rival houses. Nothing here computes a result: the core does it all.
extends Control

const Kit := preload("res://ui/play/ui_kit.gd")
const PanelSkin := preload("res://ui/play/panel_skin.gd")

var dynasty: GameDynasty
var on_change: Callable
var _body: VBoxContainer
var _line := ""            # what the last action told
var _ask_drop := false     # giving up a goal asks twice


func _ready() -> void:
	var v := Kit.overlay(self, "Goals, letters and rivals")
	set_meta("modal", true)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(scroll)
	_body = VBoxContainer.new()
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.add_theme_constant_override("separation", 10)
	scroll.add_child(_body)
	_build()


func _build() -> void:
	Kit.clear(_body)
	var d := dynasty
	_body.add_child(_wrapped("The house chases one goal at a time, across its heirs, and is paid for the steps on the way. Ancestors write when the house does something worth a letter. Other houses race you for legends, towns and guilds.", 15, Kit.dim()))
	if _line != "":
		_body.add_child(_wrapped(_line, 15, Kit.ACCENT))
	_body.add_child(Kit.label("The house's goal", 19, Kit.ACCENT))
	if GameHouseGoals.active_id(d) != "":
		_body.add_child(_active())
	else:
		_body.add_child(_wrapped(GameHouseGoals.text("no_goal"), 15, Kit.dim()))
		for g in GameHouseGoals.pickable(d):
			_body.add_child(_offer(g))
	for id in GameHouseGoals.done(d):
		var row := _wrapped("%s. %s" % [GameHouseGoals.name_of(str(id)), GameHouseGoals.done_line(d, str(id))], 14, Kit.good())
		row.name = "Done_%s" % id
		_body.add_child(row)
	_body.add_child(Kit.label("Letters from the dead", 19, Kit.ACCENT))
	if d.letters.is_empty():
		_body.add_child(_wrapped("No letters yet. When the house reaches a milestone or a goal, an ancestor may write.", 15, Kit.dim()))
	for l in GameLetters.newest_first(d):
		_body.add_child(_letter(l))
	_body.add_child(Kit.label("Rival houses", 19, Kit.ACCENT))
	var rivals := GameRivals.ids()
	if rivals.is_empty():
		_body.add_child(_wrapped(GameRivals.text("no_rivals"), 15, Kit.dim()))
	for id in rivals:
		_body.add_child(_rival(str(id)))
	if GameRivals.beaten_notices(d) > 0:
		_body.add_child(_wrapped(GameRivals.text("quest_count", {"n": GameText.num(GameRivals.beaten_notices(d))}), 14, Kit.good()))
	_body.add_child(PanelSkin.button(self, "Close", func(): queue_free(), Vector2(0, 48)))


func _box() -> VBoxContainer:
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 4)
	return box


func _framed(box: Control) -> Control:
	if not PanelSkin.on(self):
		return box
	var slot := PanelSkin.row(self)
	slot.add_child(box)
	return slot


func _reward_line(g: Dictionary, i: int) -> String:
	var s: Dictionary = g["stages"][i]
	return GameHouseGoals.gift_text(GameHouseGoals.worth(dynasty, s["reward"]))


func _offer(g: Dictionary) -> Control:
	var d := dynasty
	var box := _box()
	box.name = "Offer_%s" % g["id"]
	box.add_child(PanelSkin.label(self, str(g["name"]), 18, Kit.TEXT))
	box.add_child(_wrapped(str(g["about"]), 14, Kit.dim()))
	var stages: Array = g["stages"]
	box.add_child(_wrapped("Reward: %s" % _reward_line(g, stages.size() - 1), 14, Kit.good()))
	var c := GameHouseGoals.contest(d, g)
	if str(c["state"]) != "none":
		box.add_child(_wrapped(str(c["text"]), 13, Kit.dim()))
	var id := str(g["id"])
	box.add_child(PanelSkin.button(self, "Set as the house's goal", func(): _pick(id), Vector2(0, 48)))
	return _framed(box)


func _active() -> Control:
	var d := dynasty
	var g := GameHouseGoals.def(GameHouseGoals.active_id(d))
	var p := GameHouseGoals.progress(d)
	var box := _box()
	box.name = "Active"
	box.add_child(PanelSkin.label(self, str(g["name"]), 18, Kit.TEXT))
	box.add_child(_wrapped(str(g["about"]), 14, Kit.dim()))
	var pb := Kit.bar(Kit.ACCENT, 100, int(round(float(p["share"]) * 100.0)), Vector2(220, 14))
	pb.name = "Progress"
	box.add_child(pb)
	for n in p["needs"]:
		box.add_child(_wrapped(str(n["text"]), 14, Kit.good() if float(n["share"]) >= 1.0 else Kit.TEXT))
	var stages: Array = g["stages"]
	var claimed: Array = p["claimed"]
	for i in stages.size():
		var paid := i in claimed
		var mark := "Paid" if paid else ("Next" if i == claimed.size() else "Later")
		box.add_child(_wrapped("At %d%%: %s (%s)" % [int(round(float(stages[i]["at"]) * 100.0)), _reward_line(g, i), mark], 13, Kit.good() if paid else Kit.dim()))
	var c := GameHouseGoals.contest(d, g)
	if str(c["state"]) != "none":
		box.add_child(_wrapped(str(c["text"]), 13, Kit.bad() if str(c["state"]) == "taken" else Kit.ACCENT))
	if _ask_drop:
		box.add_child(PanelSkin.button(self, "Really give it up", func(): _drop(), Vector2(0, 48)))
		box.add_child(PanelSkin.button(self, "Keep chasing it", func(): _ask_drop = false; _build(), Vector2(0, 48)))
	else:
		var b := PanelSkin.button(self, "Give up this goal", func(): _ask_drop = true; _build(), Vector2(0, 48))
		b.name = "Drop"
		box.add_child(b)
	return _framed(box)


func _letter(l: Dictionary) -> Control:
	var box := _box()
	box.add_child(_wrapped("\"%s\"" % str(l["text"]), 15, Kit.TEXT))
	box.add_child(_wrapped(GameLetters.signature(l), 13, Kit.dim()))
	var key := str(l["key"])
	if bool(l.get("taken", false)):
		box.add_child(_wrapped("Gift taken.", 13, Kit.dim()))
	else:
		var b := PanelSkin.button(self, "Take the gift: %s" % GameLetters.gift_line(dynasty, l["gift"]), func(): _take(key), Vector2(0, 48))
		b.name = "Take_%s" % key.replace(":", "_")
		b.disabled = GameLetters.why_not(dynasty, l) != ""
		box.add_child(b)
	return _framed(box)


func _take(key: String) -> void:
	_line = str(GameLetters.take(dynasty, key)["text"])
	_changed()


func _rival(id: String) -> Control:
	var d := dynasty
	var box := _box()
	box.name = "Rival_%s" % id
	box.add_child(PanelSkin.label(self, GameRivals.house_name(d, id), 18, Kit.TEXT))
	var h := GameRivals.head(d, id)
	box.add_child(_wrapped("%s, who %s. They are %s." % [str(h["name"]), GameRivals.text("focus_" + GameRivals.focus(d, id)), GameRivals.text("ahead" if GameRivals.is_ahead(d, id) else "behind")], 14, Kit.dim()))
	var met := GameRivals.met_count(d, id)
	box.add_child(_wrapped(GameRivals.text("met", {"count": GameText.num(met)}) if met > 0 else GameRivals.text("none_met"), 13, Kit.dim()))
	for line in GameRivals.doings(d, id):
		box.add_child(_wrapped("They " + str(line) + ".", 13, Kit.TEXT))
	if GameRaids.new_rules(d):
		_feelings(box, id)
	return _framed(box)


## How a rival house feels about the family, whether it is on its way to raid the home, and a gift to mend things.
func _feelings(box: VBoxContainer, id: String) -> void:
	var d := dynasty
	var n := GameRivals.relation(d, id)
	var line := _wrapped(GameRivals.text("feel_line", {"word": GameRivals.relation_word(d, id), "n": GameText.signed(n) if n != 0 else "0", "reason": GameRivals.reason(d, id) if n < 0 else ""}).strip_edges(), 13,
		Kit.bad() if n <= int(GameRivals.setting("raid_below")) else Kit.TEXT)
	line.name = "Feeling"
	box.add_child(line)
	if str(GameRivals.threat(d).get("rival", "")) == id:
		var warn := _wrapped(GameRivals.text("threat_line"), 14, Kit.bad())
		warn.name = "Threat"
		box.add_child(warn)
	if n >= int(GameRivals.setting("gift_top")):
		return
	var why := GameRivals.gift_error(d, id)
	var b := PanelSkin.button(self, GameRivals.text("gift_button", {"gold": GameText.num(GameRivals.gift_cost(d))}), func(): _gift(id), Vector2(0, 48))
	b.name = "Gift_%s" % id
	b.disabled = why != ""
	box.add_child(b)
	if why != "":
		box.add_child(_wrapped(why, 13, Kit.dim()))


func _gift(id: String) -> void:
	_line = str(GameRivals.give_gift(dynasty, id)["text"])
	_changed()


func _pick(id: String) -> void:
	_ask_drop = false
	var r := GameHouseGoals.pick(dynasty, id)
	_line = str(r["text"])
	_changed()


func _drop() -> void:
	_ask_drop = false
	_line = str(GameHouseGoals.drop(dynasty)["text"])
	_changed()


func _changed() -> void:
	if on_change.is_valid():
		on_change.call()
	_build()


func _wrapped(text: String, size: int, color: Color) -> Label:
	var l := Kit.label(text, size, color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return l
