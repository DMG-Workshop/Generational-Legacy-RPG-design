## Shown when an heir dies, before the succession screen: who died and how, what killed them, what the life came to, what the heir
## leaves the family and what carries over, and one button that carries on into the succession (GameDeath works the words out; this
## only draws them). Nothing here changes the dynasty: the rules of death and succession are the game's own and have already run.
extends Control

const Kit := preload("res://ui/play/ui_kit.gd")
const SkinScreen := preload("res://ui/play/skin_screen.gd")

var app: Node
var d: GameDynasty
var summary: Dictionary = {}
var carry_button: Button
var on_carry: Callable   # what the button does (the app's: go on to the succession or the ending)


func _ready() -> void:
	d = app.dynasty
	summary = GameDeath.summary(d)
	SkinScreen.apply(self)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 24)
	add_child(margin)
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 10)
	margin.add_child(root)
	var head := Kit.label(str(summary["title"]), 34, Kit.ACCENT)
	head.name = "Title"
	root.add_child(SkinScreen.ribbon(_wrapped(head), 30))
	root.add_child(_wrapped(Kit.label(str(summary["who"]), 16, Kit.dim())))
	root.add_child(_wrapped(Kit.label(str(summary["how"]), 18)))
	var killer := _wrapped(Kit.label(str(summary["killer"]), 18, Kit.bad()))
	killer.name = "Killer"
	root.add_child(killer)
	# The sections scroll when a short screen or a big text size cannot show them whole; the button stays below.
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root.add_child(scroll)
	var body := VBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 8)
	scroll.add_child(body)
	for sec in summary["sections"]:
		var p := Kit.panel()
		p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		body.add_child(p)
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 4)
		p.add_child(v)
		v.add_child(_wrapped(Kit.label(str(sec["head"]), 18, Kit.ACCENT)))
		for line in sec["lines"]:
			v.add_child(_wrapped(Kit.label(str(line), 15)))
	if bool(summary["ends"]):
		body.add_child(_wrapped(Kit.label(GameDeath.text("ended"), 16, Kit.bad())))
	if not bool(summary["ends"]):
		_choices(body)
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 10)
	root.add_child(foot)
	carry_button = Kit.button(str(summary["carry_on"]), _carry, Vector2(0, 46))
	carry_button.name = "CarryOn"
	carry_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	carry_button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	carry_button.clip_text = true
	foot.add_child(carry_button)


## The choices a death leaves the player (GameLife, GameSaga): last words, and swearing the killer the house's nemesis.
func _choices(body: VBoxContainer) -> void:
	var box := VBoxContainer.new()
	box.name = "DeathChoices"
	box.add_theme_constant_override("separation", 6)
	body.add_child(box)
	_fill_choices(box)


func _fill_choices(box: VBoxContainer) -> void:
	Kit.clear(box)
	box.add_child(_wrapped(Kit.label(GameLife.text("words_heading"), 18, Kit.ACCENT)))
	var chosen := str(d.saga.get("last_words", ""))
	for w in GameLife.data()["last_words"]:
		var id := str(w["id"])
		var b := Kit.button(GameLife.text("words_pick", {"name": w["name"], "say": w["say"]}), func():
			GameLife.choose_words(d, id)
			_fill_choices(box), Vector2(0, 44))
		b.name = "Words_" + id
		b.disabled = chosen != ""
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		if chosen == id:
			b.text = "> " + b.text
		box.add_child(b)
	if GameSaga.can_name_nemesis(d):
		var n := Kit.button(GameSaga.text("nemesis_name", {"foe": d._creature_name(d.killer_id)}), func():
			GameSaga.name_nemesis(d)
			_fill_choices(box), Vector2(0, 44))
		n.name = "Nemesis"
		n.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		box.add_child(n)
	elif d.saga.has("nemesis"):
		box.add_child(_wrapped(Kit.label(GameSaga.text("nemesis_line", {"name": d.saga["nemesis"]["name"], "gen": GameText.num(int(d.saga["nemesis"]["since"])), "pct": GameText.num(int(round(GameSaga.nemesis_mult(d) * 100.0)))}), 15)))


func _carry() -> void:
	if on_carry.is_valid():
		on_carry.call()


func _wrapped(l: Label) -> Label:
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l
