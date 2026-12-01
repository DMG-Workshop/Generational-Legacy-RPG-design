## The Saga panel (roadmap items 88-97): the nemesis, the Long Blade, a stolen heirloom, the oracle, the ruins of the old seat, the towns,
## plague, war, offices and the patron god. It draws what GameSaga reads and calls its actions; it computes nothing. A fight it starts
## goes to the battle screen through on_change. A button that cannot be used now is disabled, with its reason as text under it.
extends Control

const Kit := preload("res://ui/play/ui_kit.gd")

var dynasty: GameDynasty
var on_change: Callable
var _body: VBoxContainer


func _ready() -> void:
	var v := Kit.overlay(self, GameSaga.text("panel_title", {"house": dynasty.dynasty_name}))
	set_meta("modal", true)
	var scroll := ScrollContainer.new()
	scroll.name = "SagaScroll"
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
	if d.state != "life":
		_body.add_child(Kit.button("Close", func(): queue_free(), Vector2(0, 48)))
		return
	# 88 nemesis
	_heading(GameSaga.text("nemesis_heading"), GameSaga.text("nemesis_heading_tip"))
	var n: Dictionary = d.saga.get("nemesis", {})
	if n.is_empty():
		_line(GameSaga.text("nemesis_none"), true)
	else:
		_line(GameSaga.text("nemesis_line", {"name": n["name"], "gen": GameText.num(int(n["since"])), "pct": GameText.num(int(round(GameSaga.nemesis_mult(d) * 100.0)))}))
		_button(GameSaga.text("nemesis_face", {"name": n["name"]}), func(): _act(GameSaga.face_nemesis(d)), "", "FaceNemesis", GameSaga.text("nemesis_tip"))
	# 89 the Long Blade
	_heading(GameSaga.text("quest_heading"))
	_line(GameSaga.quest_line(d))
	if not d.saga.has("quest"):
		_button(GameSaga.text("quest_start"), func(): _act(GameSaga.start_quest(d)), "", "StartQuest", GameSaga.text("quest_tip"))
	elif int(d.saga["quest"]["stage"]) < GameSaga.quest_stages().size():
		_button(GameSaga.text("quest_do"), func(): _act(GameSaga.finish_stage(d)), GameSaga.stage_error(d), "FinishStage")
	# 90 a stolen heirloom
	_heading(GameSaga.text("heirloom_heading"))
	var st := GameSaga.stolen(d)
	if st.is_empty():
		_line(GameSaga.text("heirloom_none"), true)
	else:
		_line(GameSaga.text("heirloom_line", {"name": st["heirloom"].get("name", "?"), "gen": GameText.num(int(st["gen"])), "place": GameSaga._place_name(str(st["place"]))}))
		_button(GameSaga.text("heirloom_recover", {"name": st["heirloom"].get("name", "?")}), func(): _act(GameSaga.recover(d)), GameSaga.recover_error(d))
	# 91 prophecy
	_heading(GameSaga.text("prophecy_heading"))
	var p: Dictionary = d.saga.get("prophecy", {})
	if not p.is_empty() and int(p["gen"]) == d.gen:
		_line(GameSaga.text("prophecy_line", {"words": p["words"]}))
	else:
		_line(GameSaga.text("prophecy_none", {"heir": d.heir.name, "gold": GameText.num(int(GameSaga.setting("prophecy_cost")))}), true)
		_button(GameSaga.text("prophecy_consult"), func(): _act(GameSaga.consult(d)), GameSaga.prophecy_error(d), "Oracle")
	# 92 ruins
	_heading(GameSaga.text("ruins_heading"))
	if GameSaga.ruins_open(d):
		var r := GameSaga.ruins_state(d)
		_line(GameSaga.text("ruins_line", {"n": GameText.num(int(r["n"])), "max": GameText.num(int(GameSaga.setting("ruins_reclaim")))}))
	_button(GameSaga.text("ruins_explore"), func(): _act(GameSaga.explore(d)), GameSaga.explore_error(d), "Ruins")
	# 93 towns
	_heading(GameSaga.text("towns_heading"))
	for l in GameSaga.town_lines(d):
		_line(l)
	for l in GameSaga.hold_lines(d):
		_line(l, true)
	_button(GameSaga.text("invest", {"town": GameSaga._place_name(d.world.location), "gold": GameText.num(int(GameSaga.setting("invest_gold")))}), func(): _act(GameSaga.invest(d)), GameSaga.invest_error(d), "Invest")
	# 94 plague
	_heading(GameSaga.text("plague_heading"))
	var pl := GameSaga.plague(d)
	if pl.is_empty():
		_line(GameSaga.text("plague_none"), true)
	for t in pl:
		var town := str(t)
		_line(GameSaga.text("plague_line", {"town": GameSaga._place_name(town), "years": GameText.num(int(pl[t]))}))
		if d.world.location == town:
			_button(GameSaga.text("cure", {"town": GameSaga._place_name(town), "gold": GameText.num(int(GameSaga.setting("cure_gold"))), "potions": GameText.num(int(GameSaga.setting("cure_potions")))}), func(): _act(GameSaga.cure(d, town)), GameSaga.cure_error(d, town))
			_button(GameSaga.text("profit", {"town": GameSaga._place_name(town)}), func(): _act(GameSaga.profit(d, town)), "")
	# 95 war
	_heading(GameSaga.text("war_heading"))
	var w: Dictionary = d.saga.get("war", {})
	if not w.is_empty():
		_line(GameSaga.text("war_line", {"side": GameSaga._side(str(w["side"]))["name"], "points": GameText.num(int(w["points"]))}))
		_button(GameSaga.text("war_fight", {"side": GameSaga._side(str(w["side"]))["name"]}), func(): _act(GameSaga.fight_for_side(d)), "" if GameSaga.war_open(d) else GameSaga.text("busy"), "WarFight")
	elif GameSaga.war_open(d):
		for side in GameSaga.data()["war_sides"]:
			var sid := str(side["id"])
			_button(GameSaga.text("war_join", {"side": side["name"]}), func(): _act(GameSaga.join_war(d, sid)), "")
	else:
		_line(GameSaga.text("war_none"), true)
	# 96 offices
	_heading(GameSaga.text("offices_heading"))
	_line(GameSaga.office_line(d), not d.saga.has("office"))
	if d.saga.has("office"):
		var row := _flow("Taxes")
		row.add_child(Kit.button(GameSaga.text("tax_set_low"), func(): GameSaga.set_tax(d, "low"); _act({"ok": true}), Vector2(0, 44)))
		row.add_child(Kit.button(GameSaga.text("tax_set_high"), func(): GameSaga.set_tax(d, "high"); _act({"ok": true}), Vector2(0, 44)))
	else:
		for o in GameSaga.data()["offices"]:
			var oid := str(o["id"])
			_button(GameSaga.text("office_stand", {"office": GameSaga.office_name(oid, d.world.location), "gold": GameText.num(int(GameSaga.setting("campaign_gold")))}), func(): _act(GameSaga.stand(d, oid)), GameSaga.stand_error(d, oid))
	# 97 a patron god
	_heading(GameSaga.text("god_heading"))
	_line(GameSaga.god_line(d), not d.saga.has("god"))
	if d.saga.has("god"):
		_button(GameSaga.text("pray_rival"), func(): _act(GameSaga.pray_rival(d)), "" if d.world.has_service("temple") else GameLife.text("treat_temple"))
	else:
		var gods := _flow("Gods")
		for g in GameSaga.data()["gods"]:
			var gid := str(g["id"])
			var b := Kit.button(GameSaga.text("god_pick", {"name": g["name"], "say": g["say"]}), func(): _act(GameSaga.choose_god(d, gid)), Vector2(0, 44))
			b.tooltip_text = str(g["say"])
			gods.add_child(b)
	_body.add_child(Kit.button("Close", func(): queue_free(), Vector2(0, 48)))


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
