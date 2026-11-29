## The heirs a death leaves, side by side: a row for each thing that matters and a column for each candidate, with the
## leader of each row marked, and a line under each heir saying how likely they are to hold a grudge if passed over.
## It draws GameHall.compare; choosing is still done on the succession screen's cards.
extends Control

const Kit := preload("res://ui/play/ui_kit.gd")

var dynasty: GameDynasty
var on_change: Callable


func _ready() -> void:
	var v := Kit.overlay(self, GameHall.text("compare_title"))
	set_meta("modal", true)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(scroll)
	var cmp := GameHall.compare(dynasty.candidates)
	var names: Array = cmp["names"]
	var grid := GridContainer.new()
	grid.name = "CompareGrid"
	grid.columns = names.size() + 1
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 16)
	grid.add_theme_constant_override("v_separation", 8)
	scroll.add_child(grid)
	grid.add_child(Control.new())
	for n in names:
		grid.add_child(_cell(str(n), Kit.ACCENT, 18))
	for row in cmp["rows"]:
		grid.add_child(_cell(str(row["label"]), Kit.dim(), 14))
		for i in names.size():
			var best: bool = bool(row["best"][i])
			grid.add_child(_cell(str(row["values"][i]) + ("  (%s)" % GameHall.text("compare_best") if best else ""), Kit.good() if best else Kit.TEXT, 15))
	grid.add_child(_cell("If passed over", Kit.dim(), 14))
	for i in names.size():
		grid.add_child(_cell(str(cmp["risk"][i]), Kit.bad() if str(cmp["risk"][i]) == GameHall.text("risk_high") else Kit.dim(), 14))


func _cell(t: String, color: Color, size: int) -> Label:
	var l := Kit.label(t, size, color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = 110
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return l
