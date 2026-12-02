## Daily and weekly challenges (roadmap item 125), over the title screen's founding form: Today's and This week's challenge, each a
## seed and a few rules from the day or week number (GameLegacyPlay.challenge), its best score on this device, and a Begin button
## that founds the house with the form's founder, class, race and bloodline (on_begin, the title's _begin_challenge).
extends Control

const Kit := preload("res://ui/play/ui_kit.gd")

var on_begin: Callable   # takes the challenge dictionary
var day: int = -1        # tests fix it; -1 is today


func _ready() -> void:
	var v := Kit.overlay(self, GameLegacyPlay.text("challenge_panel_title"))
	set_meta("modal", true)
	var scroll := ScrollContainer.new()
	scroll.name = "ChallengeScroll"
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(scroll)
	var body := VBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 8)
	scroll.add_child(body)
	var about := Kit.label(GameLegacyPlay.text("challenge_about"), 14, Kit.dim())
	about.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(about)
	var today := day if day >= 0 else GameLegacyPlay.today()
	for kind in GameLegacyPlay.KINDS:
		var c := GameLegacyPlay.challenge(kind, GameLegacyPlay.period_of(kind, today))
		var head := Kit.label("%s (%s)" % [c["name"], c["id"]], 18, Kit.ACCENT)
		head.tooltip_text = GameLegacyPlay.text("challenge_about")
		head.mouse_filter = Control.MOUSE_FILTER_STOP
		body.add_child(head)
		for id in c["rules"]:
			var r: Dictionary = GameLegacyPlay.rules()[id]
			var l := Kit.label(GameLegacyPlay.text("challenge_rule", {"name": r["name"], "say": r["say"]}), 14, Kit.TEXT)
			l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			body.add_child(l)
		var b := GameLegacyPlay.best(str(c["id"]))
		body.add_child(Kit.label(GameLegacyPlay.text("challenge_best", {"best": GameText.num(b)}) if b >= 0 else GameLegacyPlay.text("challenge_best_none"), 13, Kit.dim()))
		var go := Kit.button(GameLegacyPlay.text("challenge_begin", {"name": c["name"]}), func():
			if on_begin.is_valid():
				on_begin.call(c)
			queue_free(), Vector2(0, 44))
		go.name = "Begin_" + kind
		body.add_child(go)
	body.add_child(Kit.button(GameLegacyPlay.text("close"), func(): queue_free(), Vector2(0, 44)))
