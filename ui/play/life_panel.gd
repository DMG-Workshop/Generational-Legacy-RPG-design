## The Life panel (roadmap items 81-87 and 99): the heir's injuries and strain, an ambition, a hobby, mentoring a child, stepping down as an
## advisor, and the house's Legacy Arts. It draws what GameLife and GameArts read and calls their actions; it computes nothing. A button
## that cannot be used now is disabled, with its reason as text under it.
extends Control

const Kit := preload("res://ui/play/ui_kit.gd")

var dynasty: GameDynasty
var on_change: Callable
var _body: VBoxContainer
var _surface := 0


func _ready() -> void:
	var v := Kit.overlay(self, GameLife.text("panel_title", {"heir": dynasty.heir.name}))
	set_meta("modal", true)
	var scroll := ScrollContainer.new()
	scroll.name = "LifeScroll"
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
	var h := d.heir
	if d.state != "life" or h == null:
		_body.add_child(Kit.button("Close", func(): queue_free(), Vector2(0, 48)))
		return
	_heading(GameLife.text("injuries_heading"), GameLife.text("injuries_tip"))
	var inj := GameLife.injury_lines(h)
	if inj.is_empty():
		_line(GameLife.text("injuries_none"), true)
	for e in inj:
		_line(str(e["line"]))
		if int(e["cost"]) > 0:
			var id := str(e["id"])
			_button(GameLife.text("treat", {"gold": GameText.num(int(e["cost"]))}), func(): _act(GameLife.treat(d, id)), GameLife.treat_error(d, id))
	_heading(GameLife.text("strain_heading"))
	_line(GameLife.strain_line(h), not h.life.has("strain"))
	if h.life.has("strain"):
		_button(GameLife.text("counsel", {"gold": GameText.num(int(GameLife.setting("counsel_cost")))}), func(): _act(GameLife.counsel(d)), GameLife.counsel_error(d), "", GameLife.text("counsel_tip"))
	if GameLife.grief_line(h) != "":
		_line(GameLife.grief_line(h))
	_heading(GameLife.text("ambition_heading"))
	var amb := GameLife.ambition_state(d)
	if amb.is_empty():
		_line(GameLife.text("ambition_offer", {"heir": h.name, "words": GameLife.ambition_offer(d)["words"]}))
		_button(GameLife.text("ambition_take"), func(): _act(GameLife.take_ambition(d)), "", "TakeAmbition", GameLife.text("ambition_tip"))
	else:
		_line(GameLife.text("ambition_open", {"words": amb["words"], "now": GameText.num(int(amb.get("now", amb.get("n", 0)))), "n": GameText.num(int(amb.get("n", 0)))}))
	_heading(GameLife.text("hobby_heading"))
	var hb := GameLife.hobby(h)
	if hb.is_empty():
		_line(GameLife.text("hobby_none"), true)
	else:
		var def: Dictionary = GameLife._find("hobbies", str(hb["id"]))
		_line(GameLife.text("hobby_line", {"name": def["name"], "n": GameText.num(int(hb["skill"])), "max": GameText.num(int(GameLife.setting("hobby_max")))}))
		_button(GameLife.text("hobby_practice", {"name": def["name"]}), func(): _act(GameLife.practise(d)), "", "Practise")
	var flow := _flow("Hobbies")
	for e in GameLife.data()["hobbies"]:
		if not hb.is_empty() and str(hb["id"]) == str(e["id"]):
			continue
		var id := str(e["id"])
		var b := Kit.button(GameLife.text("hobby_pick", {"name": e["name"]}), func(): _act(GameLife.choose_hobby(d, id)), Vector2(0, 44))
		b.tooltip_text = str(e["say"]).capitalize()
		flow.add_child(b)
	_heading(GameLife.text("mentor_heading"))
	if h.children.is_empty() or h.age < h.midlife_age():
		_line(GameLife.text("mentor_none", {"heir": h.name, "age": GameText.num(int(h.midlife_age()))}), true)
	else:
		for i in h.children.size():
			var idx := i
			_button(GameLife.text("mentor_child", {"name": h.children[i].name}), func(): _act(GameLife.mentor(d, idx)), GameLife.mentor_error(d, i))
	_heading(GameLife.text("advisor_heading"))
	_line(GameLife.advisor_line(d), not d.saga.has("advisor"))
	_line(GameLife.text("step_down_why", {"heir": h.name}), true)
	_button(GameLife.text("step_down"), func(): _act(GameLife.step_down(d)), "" if d.can_retire() else GameLife.text("cannot_step_down"), "StepDown")
	_arts()
	_body.add_child(Kit.button("Close", func(): queue_free(), Vector2(0, 48)))


func _arts() -> void:
	var d := dynasty
	var cfg := GameArts.cfg()
	_heading(GameArts.text("arts_heading"))
	var list := GameArts.arts(d)
	if list.is_empty():
		_line(GameArts.text("arts_none", {"level": GameText.num(int(cfg["min_level"])), "gold": GameText.num(int(cfg["invent_gold"]))}), true)
	var lines := GameArts.lines(d)
	for i in list.size():
		_line(lines[i])
		var idx := i
		_button(GameArts.text("art_improve", {"name": list[i]["name"], "gold": GameText.num(GameArts.improve_cost(list[i]))}), func(): _act(GameArts.improve(d, idx)), GameArts.improve_error(d, i))
	var surfaces: Array = cfg["surfaces"]
	var s := str(surfaces[_surface])
	var pick := Kit.button(GameArts.text("art_surface_pick", {"surface": GameSurfaces.surface(s)["name"] if s != "" else GameArts.text("art_surface_none")}), func():
		_surface = (_surface + 1) % surfaces.size()
		_build(), Vector2(0, 44))
	pick.name = "ArtSurface"
	pick.tooltip_text = GameArts.text("arts_heading")
	_body.add_child(pick)
	var feats := _flow("ArtFeats")
	var why := ""
	for f in d.heir.known_feats:
		var fid := str(f)
		var b := Kit.button(GameArts.text("art_invent", {"feat": GameFeats.feat_name(fid)}), func(): _act(GameArts.invent(d, fid, s)), Vector2(0, 44))
		var w := GameArts.invent_error(d, fid)
		b.disabled = w != ""
		if w != "":
			why = w
		feats.add_child(b)
	if why != "":
		_reason(why)


# ---------------------------------------------------------------- helpers

func _act(res: Dictionary) -> void:
	if on_change.is_valid():
		on_change.call()
	if not is_inside_tree() or is_queued_for_deletion():
		return
	_build()
	if not bool(res.get("ok", false)) and str(res.get("message", "")) != "":
		_body.add_child(_wrapped(Kit.label(str(res["message"]), 14, Kit.bad())))


func _button(t: String, f: Callable, why: String, node_name: String = "", tip: String = "") -> void:
	var b := Kit.button(t, f, Vector2(0, 44))
	if tip != "":
		b.tooltip_text = tip
	if node_name != "":
		b.name = node_name
	b.disabled = why != ""
	_body.add_child(b)
	if why != "":
		_reason(why)


func _heading(t: String, tip: String = "") -> void:
	var l := Kit.label(t, 18, Kit.ACCENT)
	if tip != "":
		l.tooltip_text = tip
		l.mouse_filter = Control.MOUSE_FILTER_STOP
	_body.add_child(l)


func _line(t: String, dim: bool = false) -> void:
	_body.add_child(_wrapped(Kit.label(t, 15, Kit.dim() if dim else Kit.TEXT)))


func _reason(t: String) -> void:
	_body.add_child(_wrapped(Kit.label(t, 13, Kit.dim())))


func _flow(node_name: String) -> HFlowContainer:
	var f := HFlowContainer.new()
	f.name = node_name
	f.add_theme_constant_override("h_separation", 8)
	f.add_theme_constant_override("v_separation", 8)
	_body.add_child(f)
	return f


func _wrapped(l: Label) -> Label:
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l
