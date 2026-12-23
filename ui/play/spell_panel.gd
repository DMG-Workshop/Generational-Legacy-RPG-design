## The heir's spells outside a fight, over the map: the world waits while it is open. Each thing a spell does here is a key with its price in mana; what
## cannot be done now stands under them with the reason in words, and the spells that are only for a fight are named last. Nothing here
## computes a result: GameFieldSpells.rows has the rows, GameSandbox.cast casts. Its words are in data/world/field_spells.json.
extends Control

const Kit := preload("res://ui/play/ui_kit.gd")
const PanelSkin := preload("res://ui/play/panel_skin.gd")
const WIDE := 560.0

var sandbox: GameSandbox
var facing := Vector2i(0, 1)       # the way the heir faces: what ice is aimed at
var on_cast: Callable              # func(result): called after every try, for the screen to tell it
var _body: VBoxContainer
var _column := WIDE


func _ready() -> void:
	var v := Kit.overlay(self, GameFieldSpells.text("title"))
	set_meta("modal", true)
	_column = minf(WIDE, Kit.overlay_room(self) - 16.0)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	v.add_child(scroll)
	_body = VBoxContainer.new()
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.custom_minimum_size = Vector2(_column, 0)
	_body.add_theme_constant_override("separation", 8)
	scroll.add_child(_body)
	_build()


func _words(text: String, size_px: int, color: Color, id: String) -> void:
	var l := PanelSkin.label(self, text, size_px, color)
	l.name = id
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.add_child(l)


func _build(said: String = "") -> void:
	Kit.clear(_body)
	var h := sandbox.d.heir
	var got := GameFieldSpells.rows(sandbox, facing)
	_words(GameFieldSpells.text("mana", {"mp": h.mp, "max": h.max_mp()}), 16, Kit.TEXT, "Mana")
	if said != "":
		_words(said, 15, Kit.ACCENT, "Said")
	if h.spells.is_empty():
		_words(GameFieldSpells.text("none", {"h": h.name}), 15, Kit.dim(), "None")
	for r in got["rows"]:
		if bool(r["can"]):
			var b := PanelSkin.button(self, _row_text(r), _cast.bind(r), Vector2(_column, 48))
			b.name = "Cast_%s_%s" % [r["spell"], r["use"]]
			_body.add_child(b)
	for r in got["rows"]:
		if not bool(r["can"]):   # (the reason is text, not a tooltip: a touch or gamepad player sees it)
			_words("%s  %s" % [_row_text(r), r["why"]], 14, Kit.dim(), "Shut_%s_%s" % [r["spell"], r["use"]])
	if not (got["fight_only"] as Array).is_empty():
		_words(GameFieldSpells.text("fight_only", {"spells": ", ".join(got["fight_only"])}), 14, Kit.dim(), "FightOnly")
	var close := PanelSkin.button(self, GameFieldSpells.text("close"), func(): queue_free(), Vector2(_column, 48))
	close.name = "Close"
	_body.add_child(close)


static func _row_text(r: Dictionary) -> String:
	return GameFieldSpells.text("row", {"spell": r["name"], "use": r["what"], "cost": r["cost"]})


## Casts a row. The panel closes on a cast, so what it did can be seen; it stays for a refusal, and for a heal, which may be wanted again.
func _cast(r: Dictionary) -> void:
	var out := sandbox.cast(str(r["spell"]), str(r["use"]), facing)
	if on_cast.is_valid():
		on_cast.call(out)
	if bool(out["ok"]) and str(r["kind"]) != "healing":
		queue_free()
	else:
		_build(str(out["text"]))
