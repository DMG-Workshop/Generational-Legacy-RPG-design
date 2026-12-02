## New Game+ (roadmap item 127), over the ending screen: the old house's heirlooms and the last heir's bloodline traits, one button
## each; a choice founds a new dynasty in this slot through GameApp.new_game with GameLegacyPlay.ng_founding's legacy.
extends Control

const Kit := preload("res://ui/play/ui_kit.gd")

var dynasty: GameDynasty
var on_change: Callable
var on_choose: Callable   # takes the founding dictionary (GameLegacyPlay.ng_founding)


func _ready() -> void:
	var v := Kit.overlay(self, GameLegacyPlay.text("ng_heading"))
	set_meta("modal", true)
	var scroll := ScrollContainer.new()
	scroll.name = "NgScroll"
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(scroll)
	var body := VBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 8)
	scroll.add_child(body)
	var about := Kit.label(GameLegacyPlay.text("ng_about", {"house": dynasty.dynasty_name, "heir": dynasty.heir.name}), 15, Kit.TEXT)
	about.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	about.tooltip_text = GameLegacyPlay.text("ng_heading")
	about.mouse_filter = Control.MOUSE_FILTER_STOP
	body.add_child(about)
	var choices := GameLegacyPlay.ng_choices(dynasty)
	if choices.is_empty():
		var none := Kit.label(GameLegacyPlay.text("ng_none"), 14, Kit.dim())
		none.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		body.add_child(none)
	for i in choices.size():
		var ch: Dictionary = choices[i]
		var b := Kit.button(GameLegacyPlay.text("ng_relic" if ch["kind"] == "relic" else "ng_trait", {"name": ch["name"]}), func():
			if on_choose.is_valid():
				on_choose.call(GameLegacyPlay.ng_founding(dynasty, ch)), Vector2(0, 44))
		b.name = "Keep%d" % i
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		body.add_child(b)
	body.add_child(Kit.button(GameLegacyPlay.text("close"), func(): queue_free(), Vector2(0, 44)))
