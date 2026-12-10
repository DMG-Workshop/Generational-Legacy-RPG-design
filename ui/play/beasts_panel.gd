## The Beasts panel (roadmap items 116-119): the kept creatures' temperaments, shows and races, the heir's bonded familiar and the season's
## migrations. It draws what GameBeasts reads and calls its actions; it computes nothing. A hunt it starts goes to the battle screen through
## on_change. A button that cannot be used now is disabled, with its reason as text under it.
extends Control

const LessonOffer := preload("res://ui/play/lesson_offer.gd")
const Kit := preload("res://ui/play/ui_kit.gd")

var dynasty: GameDynasty
var on_change: Callable
var _body: VBoxContainer


func _ready() -> void:
	LessonOffer.offer.call_deferred(get_parent(), "mount")
	var v := Kit.overlay(self, GameBeasts.text("panel_title", {"house": dynasty.dynasty_name}))
	set_meta("modal", true)
	var scroll := ScrollContainer.new()
	scroll.name = "BeastsScroll"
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
	# 116 temperaments
	_heading(GameBeasts.text("temper_heading"), GameBeasts.text("temper_tip"))
	if d.roster.is_empty():
		_line(GameBeasts.text("none_kept"), true)
	for e in d.roster:
		var id := int(e["id"])
		var vals := {"name": str(e["name"]), "species": GameBeasts._species(e)}
		if GameBeasts.studied(d, e):
			var t := GameBeasts.temper_def(d, e)
			vals.merge({"temper": t["name"], "about": t["about"]})
			_line(GameBeasts.text("temper_known", vals))
		else:
			_line(GameBeasts.text("temper_unknown", vals), true)
			_button(GameBeasts.text("study", vals), func(): _act(GameBeasts.study(d, id)), GameBeasts.study_error(d, e), "Study%d" % id)
	# 117 shows and races
	_heading(GameBeasts.text("show_heading"))
	_line(GameBeasts.text("show_about", {"fee": GameText.num(GameBeasts.show_fee(d))}), true)
	for e in d.roster:
		if not GameBeasts._grown(e, "shows"):
			continue
		var id2 := int(e["id"])
		for kind in GameBeasts.data()["shows"]["kinds"]:
			var k := str(kind)
			_button(GameBeasts.text("show_enter", {"name": str(e["name"]), "kind": GameBeasts.data()["shows"]["kinds"][k]["name"], "fee": GameText.num(GameBeasts.show_fee(d))}),
				func(): _act(GameBeasts.enter(d, id2, k)), GameBeasts.show_error(d, e, k), "%s%d" % [k.capitalize(), id2])
	var fame := GameBeasts._part(d, "fame")
	for line in fame:
		_line(GameBeasts.text("fame_line", {"line": str(line), "fame": GameText.num(int(fame[line])),
			"pct": GameText.num(int(round(float(GameBeasts.setting("shows", "fame_value")) * float(fame[line]) * 100.0)))}))
	# 118 the familiar
	_heading(GameBeasts.text("familiar_heading"))
	_line(GameBeasts.text("familiar_about"), true)
	var fam := GameBeasts.familiar(d)
	if fam.is_empty():
		_line(GameBeasts.text("familiar_none", {"heir": d.heir.name}))
	else:
		_line(GameBeasts.text("familiar_is", {"name": str(fam["name"]), "heir": d.heir.name, "pct": GameBeasts._pct(), "stat": GameBeasts._stat_name(GameBeasts.boon_stat(d, fam))}))
		_button(GameBeasts.text("unbond"), func(): _act(GameBeasts.unbond(d)), "", "Unbond")
	for e in d.roster:
		if not GameBeasts._grown(e, "familiar") or (not fam.is_empty() and int(e["id"]) == int(fam["id"])):
			continue
		var id3 := int(e["id"])
		_button(GameBeasts.text("bond", {"name": str(e["name"])}), func(): _act(GameBeasts.bond(d, id3)), GameBeasts.bond_error(d, e), "Bond%d" % id3)
	var rv := GameBeasts.revenge(d)
	for k in rv:
		_line(GameBeasts.text("revenge_mark", {"foe": d._creature_name(str(k)).to_lower(), "gold": GameText.num(GameBeasts.revenge_gold(d))}))
	# 119 migrations
	_heading(GameBeasts.text("migration_heading"))
	_line(GameBeasts.text("migration_about"), true)
	var season := str(d.world.season()["name"])
	var list := GameBeasts.migrations(d)
	if list.is_empty():
		_line(GameBeasts.text("migration_none", {"season": season.to_lower()}), true)
	for i in list.size():
		var m: Dictionary = list[i]
		var mi := i
		var place := str(GameWorld.place(str(m["place"])).get("name", m["place"]))
		var creature := d._creature_name(str(m["creature"]))
		_line(GameBeasts.text("migration_line", {"season": season, "kind": GameBeasts.text("migration_rare" if bool(m["rare"]) else "migration_herd").capitalize(), "creature": creature.to_lower(), "place": place}))
		_button(GameBeasts.text("migration_hunt", {"creature": creature.to_lower(), "place": place}), func(): _act(GameBeasts.hunt(d, mi)), GameBeasts.hunt_error(d, m), "Migration%d" % i)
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
	elif str(res.get("message", "")) != "":
		_body.add_child(_wrapped(Kit.label(str(res["message"]), 14, Kit.good())))


func _button(t: String, f: Callable, why: String, node_name: String = "") -> void:
	var b := Kit.button(t, f, Vector2(0, 44))
	if node_name != "":
		b.name = node_name
	b.disabled = why != ""
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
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


func _wrapped(l: Label) -> Label:
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l
