## The closing scene of an Age (roadmap item 129): the lines GameLegacyPlay.age_ending chose from how the house stood. The life
## screen opens it once per Age passed; showing it marks the Age seen (GameLegacyPlay.mark_seen, the only writer of saga.age_seen).
extends Control

const Kit := preload("res://ui/play/ui_kit.gd")

var dynasty: GameDynasty
var on_change: Callable
var age: int = 0


func _ready() -> void:
	var e := GameLegacyPlay.age_ending(dynasty, age)
	var v := Kit.overlay(self, str(e.get("title", GameLegacyPlay.text("age_heading"))))
	set_meta("modal", true)
	var scroll := ScrollContainer.new()
	scroll.name = "AgeScroll"
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(scroll)
	var body := VBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 10)
	scroll.add_child(body)
	var head := Kit.label(str(e.get("title", GameLegacyPlay.text("age_heading"))), 20, Kit.ACCENT)
	head.tooltip_text = GameLegacyPlay.text("age_heading")
	head.mouse_filter = Control.MOUSE_FILTER_STOP
	body.add_child(head)
	for line in e.get("lines", []):
		var l := Kit.label(str(line), 16, Kit.TEXT)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		body.add_child(l)
	body.add_child(Kit.button(GameLegacyPlay.text("age_close"), func(): queue_free(), Vector2(0, 44)))
	if not e.is_empty():
		GameLegacyPlay.mark_seen(dynasty, age)
		if on_change.is_valid():
			on_change.call_deferred()
