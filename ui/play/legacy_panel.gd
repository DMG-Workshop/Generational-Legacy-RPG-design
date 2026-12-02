## The house's legacy (roadmap items 125, 126, 128, 129): the challenge it was founded under and its score, the ghost house living
## beside it (a friend's replay pasted from the clipboard, compared generation by generation), a Photo button and the endings of
## the Ages passed. It draws what GameLegacyPlay reads and calls its actions; it computes nothing. The life screen's Legacy button.
extends Control

const Kit := preload("res://ui/play/ui_kit.gd")
const Clipboard := preload("res://ui/play/clipboard.gd")
const PhotoPanel := preload("res://ui/play/photo_panel.gd")

var dynasty: GameDynasty
var on_change: Callable
var _body: VBoxContainer


func _ready() -> void:
	var v := Kit.overlay(self, GameLegacyPlay.text("panel_title", {"house": dynasty.dynasty_name}))
	set_meta("modal", true)
	var scroll := ScrollContainer.new()
	scroll.name = "LegacyScroll"
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(scroll)
	_body = VBoxContainer.new()
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.add_theme_constant_override("separation", 8)
	scroll.add_child(_body)
	_build()


func _build() -> void:
	Kit.clear(_body)
	var d := dynasty
	var T := GameLegacyPlay.text
	# 125 the challenge
	_heading(T.call("challenge_heading", {}), T.call("challenge_about", {}))
	var c := GameLegacyPlay.challenge_of(d)
	if c.is_empty():
		_line(T.call("challenge_none", {}), true)
		_line(T.call("challenge_about", {}), true)
	else:
		_line(T.call("challenge_is", {"name": c["name"], "id": c["id"], "seed": str(c["seed"])}))
		for id in c["rules"]:
			var r: Dictionary = GameLegacyPlay.rules()[id]
			_line(T.call("challenge_rule", {"name": r["name"], "say": r["say"]}), true)
		var s := GameLegacyPlay.score_parts(d)
		_line(T.call("challenge_score", {"score": GameText.num(int(s["score"])), "gens": GameText.num(int(s["gens"])), "legends": GameText.num(int(s["legends"])), "gold": GameText.num(int(s["gold"])), "deaths": GameText.num(int(s["deaths"]))}))
		var b := GameLegacyPlay.best(str(c["id"]))
		_line(T.call("challenge_best", {"best": GameText.num(b)}) if b >= 0 else T.call("challenge_best_none", {}), true)
	# 126 the ghost house
	_heading(T.call("ghost_heading", {}))
	_line(T.call("ghost_about", {}), true)
	var g := GameLegacyPlay.ghost(d)
	if not bool(g["ok"]):
		_line(T.call("ghost_none", {}), true)
	else:
		_line(T.call("ghost_house", {"house": g["house"], "gens": GameText.num((g["rows"] as Array).size())}))
		if bool(g.get("diverged", false)):
			_line(T.call("ghost_diverged", {"n": GameText.num(int(g["played"]))}), true)
		var rows := VBoxContainer.new()
		rows.name = "GhostRows"
		_body.add_child(rows)
		for e in GameLegacyPlay.compare(d):
			var l := Kit.label(T.call("ghost_row", {"gen": GameText.num(int(e["gen"])), "mine": GameLegacyPlay.side_line(e["mine"]), "theirs": GameLegacyPlay.side_line(e["theirs"])}), 14, Kit.TEXT)
			l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			rows.add_child(l)
	_button(T.call("ghost_import", {}), func(): _act(GameLegacyPlay.set_ghost(d, Clipboard.get_text())), "", "GhostImport")
	if d.saga.has("ghost"):
		_button(T.call("ghost_clear", {}), func(): GameLegacyPlay.clear_ghost(d); _act({"ok": true}), "", "GhostClear")
	# 128 photo mode
	_button(T.call("photo_button", {}), _photo, "", "Photo")
	# 129 the Ages' endings
	_heading(T.call("age_heading", {}))
	var ends := GameLegacyPlay.age_endings(d)
	if ends.is_empty():
		_line(T.call("age_none", {}), true)
	for e in ends:
		_body.add_child(_wrapped(Kit.label(str(e["title"]), 16, Kit.ACCENT)))
		for line in e["lines"]:
			_line(str(line), true)
	_body.add_child(Kit.button(T.call("close", {}), func(): queue_free(), Vector2(0, 48)))


func _photo() -> void:
	var p: Control = PhotoPanel.new()
	p.dynasty = dynasty
	add_child(p)


func _act(res: Dictionary) -> void:
	if on_change.is_valid():
		on_change.call()
	if not is_inside_tree() or is_queued_for_deletion():
		return
	_build()
	if str(res.get("message", "")) != "":
		_body.add_child(_wrapped(Kit.label(str(res["message"]), 14, Kit.TEXT if bool(res.get("ok", false)) else Kit.bad())))


func _button(t: String, f: Callable, why: String, node_name: String = "") -> void:
	var b := Kit.button(t, f, Vector2(0, 44))
	if node_name != "":
		b.name = node_name
	b.disabled = why != ""
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body.add_child(b)
	if why != "":
		_body.add_child(_wrapped(Kit.label(why, 13, Kit.dim())))


func _heading(t: String, tip: String = "") -> void:
	var l := Kit.label(t, 18, Kit.ACCENT)
	if tip != "":
		l.tooltip_text = tip
		l.mouse_filter = Control.MOUSE_FILTER_STOP
	_body.add_child(l)


func _line(t: String, dim: bool = false) -> void:
	_body.add_child(_wrapped(Kit.label(t, 15, Kit.dim() if dim else Kit.TEXT)))


func _wrapped(l: Label) -> Label:
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l
