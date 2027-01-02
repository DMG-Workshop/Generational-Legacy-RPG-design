## Shown when an heir dies: the family chooses who carries the legacy forward.
extends Control

const Kit := preload("res://ui/play/ui_kit.gd")
const UiSettings := preload("res://ui/play/ui_settings.gd")
const Chronicle := preload("res://ui/play/chronicle_panel.gd")
const TutorialTip := preload("res://ui/play/tutorial_tip.gd")
const SkinScreen := preload("res://ui/play/skin_screen.gd")
const HallPanel := preload("res://ui/play/hall_panel.gd")
const ComparePanel := preload("res://ui/play/compare_panel.gd")

var app: Node
var d: GameDynasty


func _ready() -> void:
	d = app.dynasty
	SkinScreen.apply(self)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 24)
	add_child(margin)
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 12)
	margin.add_child(root)

	# The heading, the tip and the cards scroll together when a short screen (a phone at a large text size)
	# cannot show them whole; the buttons below stay in reach.
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root.add_child(scroll)
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 12)
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.add_child(body)

	var dead := d.last_death
	var passed := Kit.label("%s has passed." % dead["name"], 34, Kit.ACCENT)
	passed.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(SkinScreen.ribbon(passed, 30))
	var cname: String = "%s %s" % [GameData.races[dead.get("race_id", "human")]["name"], GameData.classes[dead["class_id"]]["name"]]
	body.add_child(_wrapped(Kit.label("Generation %s  -  %s, level %s  -  died aged %d (%s)  -  %s, %s gold left" % [GameText.num(dead["gen"]), cname, GameText.num(dead["level"]), dead["age"], dead["cause"], "1 victory" if int(dead["battles_won"]) == 1 else "%s victories" % GameText.num(dead["battles_won"]), GameText.num(dead["gold"])], 16, Kit.dim())))
	if d.pending_archetype != "":
		var a := {"name": GameFate.archetype_name(d.pending_archetype), "desc": GameFate.archetype_desc(d.pending_archetype)}
		body.add_child(_wrapped(Kit.label("Fate has left its mark. The next heir will be %s: %s" % [GameText.a_an(str(a["name"])), a["desc"]], 16, Kit.bad())))
	var into := "generation %s" % GameText.num(d.gen + 1)
	if d.gen + 1 == GameHardMode.last_gen(d):
		into += ", the last of the saga"
	elif GameAges.era_of(d.gen + 1) == 1:
		into += ", the first of Age %s" % GameText.num(GameAges.age_of(d.gen + 1))
	body.add_child(_wrapped(Kit.label("Choose who carries the family name into %s. They inherit %d%% of the gold left and every potion; legacy echoes fade by 15%%." % [into, int(round(float(GameData.bal("gold_inherit_fraction")) * 100.0))], 16)))
	var tip := GameTutorial.current(d, "succession") if UiSettings.tutorial_on() else {}
	if not tip.is_empty():
		body.add_child(TutorialTip.make(tip, UiSettings.room(self).x - 48.0 - scroll.get_v_scroll_bar().get_combined_minimum_size().x, _skip_tip))

	var row := HBoxContainer.new()
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override("separation", 12)
	body.add_child(row)
	# Up to four children: cards share the width instead of running off-screen, leaving room for the
	# scrollbar. Their text wraps so a card never grows past its share.
	var gaps := 12.0 * float(d.candidates.size() - 1)
	var bar := scroll.get_v_scroll_bar().get_combined_minimum_size().x
	var card_w := minf(360.0, floorf((UiSettings.room(self).x - 48.0 - gaps - bar) / float(maxi(1, d.candidates.size()))))
	for i in d.candidates.size():
		row.add_child(_card(i, d.candidates[i], card_w))

	var foot := HFlowContainer.new()   # wraps to a second row when a big text size leaves no width for all four
	foot.add_theme_constant_override("h_separation", 10)
	foot.add_theme_constant_override("v_separation", 10)
	root.add_child(foot)
	foot.add_child(Kit.button("Chronicle", func():
		var c := Chronicle.new()
		c.dynasty = d
		add_child(c), Vector2(160, 40)))
	if d.candidates.size() > 1:
		foot.add_child(Kit.button("Compare heirs", func():
			var c := ComparePanel.new()
			c.dynasty = d
			add_child(c), Vector2(160, 40)))
	foot.add_child(Kit.button("Family Hall", func():
		var hp := HallPanel.new()
		hp.dynasty = d
		add_child(hp), Vector2(160, 40)))
	foot.add_child(Kit.button("Main menu", func(): app.leave_to_title(), Vector2(160, 40)))


func _card(i: int, c: GameHeir, width: float) -> Control:
	var p := Kit.panel()
	p.custom_minimum_size = Vector2(width, 0)
	p.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	p.add_child(v)
	v.add_child(_wrapped(Kit.label(c.full_name(), 24, Kit.ACCENT)))
	v.add_child(_wrapped(Kit.label("%s %s  -  %s" % [c.race()["name"], c.cls()["name"], " & ".join(c.parent_names)], 14, Kit.dim())))
	var note := GameKin.candidate_note(d, i)   # twin, claimant, fostered, a regent needed (GameKin)
	if note != "":
		var nl := _wrapped(Kit.label(note, 14, Kit.ACCENT))
		nl.name = "KinNote"
		v.add_child(nl)
	var leaves := GameEstate.will_note(d, i)   # what the will takes out of the house if this one is chosen
	if leaves != "":
		var wl := _wrapped(Kit.label(leaves, 14, Kit.bad()))
		wl.name = "WillNote"
		v.add_child(wl)
	for line in GameHeirship.foretell(d, i):   # who at home would dispute it (GameHeirship)
		var hl := _wrapped(Kit.label(str(line["text"]), 14, Kit.bad() if bool(line["bad"]) else Kit.dim()))
		hl.name = "Disputed" if bool(line["bad"]) else "Undisputed"
		v.add_child(hl)
	for line in GameCrown.foretell(d, i):   # what the governors of a crowned house would do, whoever would hold a town back first
		var gl := _wrapped(Kit.label(str(line["text"]), 14, Kit.bad() if bool(line["bad"]) else Kit.dim()))
		gl.name = "RealmBack" if bool(line["bad"]) else "RealmNote"
		v.add_child(gl)
	v.add_child(_wrapped(Kit.label("Fate Value: %d%% (lifetime chance of major failure)" % int(round(c.fate_value * 100.0)), 15, Kit.bad() if c.fate_value > 0.2 else Kit.TEXT)))
	v.add_child(_wrapped(Kit.label("Expected lifespan: ~%d years" % int(c.lifespan), 15)))
	v.add_child(_wrapped(Kit.label(GameSkillTree.preview_text(d.heir, c), 14, Kit.dim())))
	if not c.diseases.is_empty():
		v.add_child(_wrapped(Kit.label("Sick: %s" % GameDisease.status_text(c), 15, Kit.bad())))
	v.add_child(HSeparator.new())
	v.add_child(_wrapped(Kit.label("Expressed traits", 15, Kit.dim())))
	if c.traits.is_empty():
		v.add_child(Kit.label("none", 14, Kit.dim()))
	for id in c.traits:
		var l := _wrapped(Kit.label(GameData.trait_name(id), 16, Kit.trait_color(id)))
		l.tooltip_text = Kit.trait_tooltip(id)
		l.mouse_filter = Control.MOUSE_FILTER_STOP
		v.add_child(l)
	if not c.dormant.is_empty():
		v.add_child(_wrapped(Kit.label("Carried dormant", 15, Kit.dim())))
		for id in c.dormant:
			var l2 := _wrapped(Kit.label("  " + GameData.trait_name(id), 14, Kit.dim()))
			l2.tooltip_text = Kit.trait_tooltip(id)
			l2.mouse_filter = Control.MOUSE_FILTER_STOP
			v.add_child(l2)
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(spacer)
	var idx := i
	var pick := Kit.button("Choose %s" % c.name, func(): _choose(idx), Vector2(0, 46))
	pick.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	pick.clip_text = true
	v.add_child(pick)
	return p


func _wrapped(l: Label) -> Label:
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l


func _skip_tip() -> void:
	UiSettings.set_tutorial(false)
	var strip := find_child("TutorialTip", true, false)
	if strip != null:
		strip.queue_free()


func _choose(i: int) -> void:
	var c: GameHeir = d.candidates[i]
	var twin := GameKin.twin_of(d, d.heir, c)
	if twin != null and d.candidates.has(twin):   # naming a twin asks what becomes of the other (GameKin)
		_ask_twin(i, c, twin)
		return
	_finish(i, true)


func _ask_twin(i: int, c: GameHeir, twin: GameHeir) -> void:
	var ask := Control.new()
	ask.name = "TwinAsk"
	add_child(ask)
	var v := Kit.overlay(ask, GameBloodline.text("twin_title"))
	ask.set_meta("modal", true)
	v.add_child(_wrapped(Kit.label(GameBloodline.text("twin_choice", {"name": twin.name, "heir": c.name}), 16)))
	v.add_child(Kit.button(GameBloodline.text("twin_bond"), func(): _finish(i, true), Vector2(0, 48)))
	v.add_child(Kit.button(GameBloodline.text("twin_part"), func(): _finish(i, false), Vector2(0, 48)))


func _finish(i: int, bond: bool) -> void:
	if d.gen <= 1 and UiSettings.tutorial_on():
		UiSettings.set_tutorial(false)   # the first succession is the last thing the tips teach
	GameGrudges.note_passed_over(d, i)   # the children not chosen may hold it against the house
	GameKin.note_siblings(d, i, bond)   # some of them help, wander or stay close instead; a hidden child may be rumoured
	GameKin.note_regency(d, d.candidates[i])   # a child of an heir who died young is ruled for by a regent
	d.choose_heir(i)
	app.autosave()
	app.show_state()
