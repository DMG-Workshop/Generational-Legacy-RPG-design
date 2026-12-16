## The Realms screen (roadmap item 58): the realms the house's gates open, each with how its time runs against home's, and every
## kept creature with the realm it lives in, its pace there and whether it has settled. Each creature has a Send button for every
## other open realm; one that cannot go is shut with GameRealms.why_not as text under it. Opened from the Chronicle's Creatures tab.
## It draws what GameRealms reads and calls GameRealms.move; it computes nothing and draws no dice.
extends Control

const Kit := preload("res://ui/play/ui_kit.gd")
const PanelSkin := preload("res://ui/play/panel_skin.gd")

var dynasty: GameDynasty
var on_change: Callable   # called after a creature is moved (the screen behind redraws)
var _body: VBoxContainer
var _said := ""           # what the last move told
var _said_ok := true


func _ready() -> void:
	var v := Kit.overlay(self, GameRealms.text("panel_title", {"house": dynasty.dynasty_name}))
	set_meta("modal", true)
	var scroll := ScrollContainer.new()
	scroll.name = "RealmsScroll"
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(scroll)
	_body = VBoxContainer.new()
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.add_theme_constant_override("separation", 8)
	scroll.add_child(_body)
	_build()


## Draws the screen afresh, so a move shows at once.
func _build() -> void:
	Kit.clear(_body)
	var d := dynasty
	if d.state != "life":
		_body.add_child(PanelSkin.button(self, "Close", func(): queue_free(), Vector2(0, 48)))
		return
	_line(GameRealms.text("panel_about"), 15, Kit.dim())
	if _said != "":
		var said := _line(_said, 15, Kit.good() if _said_ok else Kit.bad())
		said.name = "RealmsSaid"
	var open := GameRealms.open_realms(d)
	# the realms the gates open, each with its time
	_heading(GameRealms.text("realms_head"))
	if not GameRealms.linked():
		_line(GameRealms.text("not_linked"), 14, Kit.dim())
	for r in open:
		var rid := str(r)
		var box := VBoxContainer.new()
		box.name = "Realm_" + rid
		box.add_theme_constant_override("separation", 2)
		box.add_child(_wrapped(GameText.cap_first(GameRealms.name_of(rid)), 16, Kit.ACCENT))
		var flow := _wrapped(GameRealms.flow_line(rid), 14, Kit.TEXT)
		flow.name = "Flow"
		box.add_child(flow)
		var bits: Array = []
		if rid != GameRealms.home():
			bits.append(GameRealms.text("realm_settle", {"span": GameRealms.span(float(GameRealms.realm(rid).get("adapt_years", 0)))}))
		bits.append(GameRealms.text("realm_kept", {"n": GameText.num(d.roster.filter(func(e): return GameRealms.where(e) == rid).size())}))
		box.add_child(_wrapped(" ".join(bits), 14, Kit.dim()))
		_add(box)
	var shut := GameRealms.shut_count(d)
	if open.size() <= 1:
		_line(GameRealms.text("no_way"), 14, Kit.dim())
	elif shut > 0:
		_line(GameRealms.text("shut_one") if shut == 1 else GameRealms.text("shut_many", {"n": GameText.num(shut)}), 14, Kit.dim())
	# the kept creatures, where each lives, and the ways it can be sent
	_heading(GameRealms.text("kept_head"))
	if d.roster.is_empty():
		_line(GameRealms.text("none_kept"), 15, Kit.dim())
	for e in d.roster:
		_add(_creature(e, open))
	_body.add_child(PanelSkin.button(self, "Close", func(): queue_free(), Vector2(0, 48)))


func _creature(e: Dictionary, open: Array) -> Control:
	var d := dynasty
	var id := int(e["id"])
	var desc := GameRoster.describe(e, d)
	var box := VBoxContainer.new()
	box.name = "Creature%d" % id
	box.add_theme_constant_override("separation", 4)
	box.add_child(_wrapped("%s  (%s)" % [desc["name"], desc["stage"]], 16, Kit.ACCENT))
	var bits: Array = [GameRealms.where_line(e)]
	var of := GameRealms.describe(e)
	if of != "":
		bits.append(GameRealms.text("of_line", {"of": of}))
	var where := _wrapped(" ".join(bits), 14, Kit.TEXT)
	where.name = "Where"
	box.add_child(where)
	var here := GameRealms.where(e)
	if not GameRealms.settled(e):
		var un := _wrapped(GameRealms.text("unsettled", {"span": GameRealms.span(GameRealms.adapt_left(e))}), 14, Kit.bad())
		un.name = "Unsettled"
		box.add_child(un)
		if float(e.get("adapt", 0.0)) > 0.0:
			box.add_child(_wrapped(GameRealms.text("loses", {"span": GameRealms.span(float(e["adapt"]))}), 13, Kit.dim()))
	elif here != GameRealms.home():
		box.add_child(_wrapped(GameRealms.text("settled_away"), 14, Kit.good()))
	var row := HFlowContainer.new()
	row.add_theme_constant_override("h_separation", 8)
	row.add_theme_constant_override("v_separation", 6)
	var why_shown := ""
	for r in open:
		var to := str(r)
		if to == here:
			continue
		var why := GameRealms.why_not(d, id, to)
		var b := PanelSkin.button(self, GameRealms.text("send", {"realm": GameRealms.name_of(to)}), func(): _send(id, to), Vector2(0, 44))
		b.name = "Send_%d_%s" % [id, to]
		b.disabled = why != ""
		row.add_child(b)
		if why != "" and why_shown == "":
			why_shown = why
	if row.get_child_count() > 0:
		box.add_child(row)
	else:
		row.free()   # nowhere to send it
	if why_shown != "":
		var w := _wrapped(why_shown, 13, Kit.dim())
		w.name = "Why"
		box.add_child(w)
	return box


## Takes the creature across, tells the screen behind, and draws the screen again with what the move said.
func _send(id: int, to: String) -> void:
	var res := GameRealms.move(dynasty, id, to)
	_said = str(res.get("text", ""))
	_said_ok = bool(res.get("ok", false))
	if _said_ok and on_change.is_valid():
		on_change.call()
	if not is_inside_tree() or is_queued_for_deletion():
		return
	_build()


# ---------------------------------------------------------------- helpers

## A block of the screen: in an inset slot when the panel wears the skin, else as it is.
func _add(c: Control) -> void:
	if PanelSkin.on(self):
		var slot := PanelSkin.row(self)
		slot.add_child(c)
		_body.add_child(slot)
	else:
		_body.add_child(c)


func _heading(t: String) -> void:
	_body.add_child(Kit.label(t, 18, Kit.ACCENT))


func _line(t: String, size: int, color: Color) -> Label:
	var l := _wrapped(t, size, color)
	_body.add_child(l)
	return l


func _wrapped(t: String, size: int, color: Color) -> Label:
	var l := Kit.label(t, size, color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return l
