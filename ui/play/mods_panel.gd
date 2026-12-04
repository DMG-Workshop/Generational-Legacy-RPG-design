## The Mods screen (title menu): every mod found in the mods folder with its name, version, author and what it
## is about; Turn on / Turn off and its place in the order (a later mod wins where two change one thing); why a
## mod cannot be played; why a set was turned off at the last start, with the problems the checks found; and the
## mods folder (opened on a computer) and importing a mod's .zip. Changes are kept in user://mods.cfg by GameMods
## and take effect at the next start, which a computer can do at once. It computes nothing: GameMods does.
## With `must_restart` (the start-up check turned a set off) it shows only that and the way to start again.
extends Control

const Kit := preload("res://ui/play/ui_kit.gd")
const FilePicker := preload("res://ui/play/file_picker.gd")

var app: Node
var must_restart := false
var _body: VBoxContainer
var _started: Array = []   # the ids in play when the screen opened, to tell whether a restart is needed
var message := ""


func _ready() -> void:
	var v := Kit.overlay(self, GameMods.text("title"))
	set_meta("modal", true)
	var scroll := ScrollContainer.new()
	scroll.name = "ModsScroll"
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(scroll)
	_body = VBoxContainer.new()
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.add_theme_constant_override("separation", 8)
	scroll.add_child(_body)
	_started = GameMods.active().map(func(m): return str(m["id"]))
	_build()


func _build() -> void:
	Kit.clear(_body)
	if must_restart:
		_heading(GameMods.text("refused_title"), GameMods.text("must_restart"))
		_line(GameMods.text("must_restart"))
		_refused()
		_restart_row()
		return
	_heading(GameMods.text("title"), GameMods.text("about"))
	_line(GameMods.text("about"), true)
	_line(GameMods.text("where", {"dir": ProjectSettings.globalize_path(GameMods.dir)}), true)
	if not str(GameMods.refused()["reason"]).is_empty():
		_refused()
		_button(GameMods.text("dismiss"), func(): GameMods.clear_refused(); _build(), "", "Dismiss")
	var found := GameMods.scan()
	if found.is_empty():
		_line(GameMods.text("none"), true)
	else:
		_line(GameMods.text("order"), true)
	var chosen := GameMods.chosen()
	var by_id := {}
	for m in found:
		by_id[m["id"]] = m
	# the chosen ones first, in their order, then the rest by folder
	var shown: Array = chosen.filter(func(id): return by_id.has(id)).map(func(id): return by_id[id])
	for m in found:
		if not chosen.has(m["id"]):
			shown.append(m)
	for m in shown:
		_mod_row(m, chosen, by_id)
	if message != "":
		_line(message)
	if _pending():
		_line(GameMods.text("pending") if GameMods.restart_possible() else GameMods.text("pending_phone"))
		_restart_row()
	var row := HFlowContainer.new()
	row.add_theme_constant_override("h_separation", 8)
	row.add_theme_constant_override("v_separation", 8)
	_body.add_child(row)
	if not OS.has_feature("mobile"):
		var b := Kit.button(GameMods.text("open_folder"), _open_folder, Vector2(0, 44))
		b.name = "OpenFolder"
		row.add_child(b)
	var imp := Kit.button(GameMods.text("import"), _import, Vector2(0, 44))
	imp.name = "Import"
	row.add_child(imp)
	_body.add_child(Kit.button(GameMods.text("close"), func(): queue_free(), Vector2(0, 48)))


func _mod_row(m: Dictionary, chosen: Array, by_id: Dictionary) -> void:
	var id := str(m["id"])
	var on := chosen.has(id)
	var name := str(m["name"]) if str(m["name"]) != "" else id
	var head := Kit.label("%s  (%s)" % [name, GameMods.text("on") if on else GameMods.text("off")], 17, Kit.ACCENT if on else Kit.TEXT)
	head.name = "Mod_" + id
	_body.add_child(head)
	_line(GameMods.text("by", {"version": m["version"], "author": m["author"] if str(m["author"]) != "" else "?"}), true)
	if str(m["description"]) != "":
		_line(str(m["description"]))
	var why := GameMods.why_off(m, chosen if on else chosen + [id], by_id)
	if why != "":
		_line(why, false, Kit.bad())
	var row := HFlowContainer.new()
	row.add_theme_constant_override("h_separation", 8)
	_body.add_child(row)
	var toggle := Kit.button(GameMods.text("turn_off") if on else GameMods.text("turn_on"), func(): GameMods.set_on(id, not on); _build(), Vector2(0, 44))
	toggle.name = "Toggle_" + id
	toggle.disabled = not on and not (m["problems"] as Array).is_empty()
	row.add_child(toggle)
	if on and chosen.size() > 1:
		var up := Kit.button(GameMods.text("earlier"), func(): GameMods.move(id, -1); _build(), Vector2(0, 44))
		up.disabled = chosen.find(id) == 0
		row.add_child(up)
		var down := Kit.button(GameMods.text("later"), func(): GameMods.move(id, 1); _build(), Vector2(0, 44))
		down.disabled = chosen.find(id) == chosen.size() - 1
		row.add_child(down)


func _refused() -> void:
	var r := GameMods.refused()
	if str(r["reason"]) == "":
		return
	_line(str(r["reason"]), false, Kit.bad())
	var probs: Array = r["problems"] if typeof(r["problems"]) == TYPE_ARRAY else []
	for p in probs.slice(0, 12):
		_line("- " + str(p), true)
	if probs.size() > 12:
		_line(GameMods.text("refused_more", {"n": GameText.num(probs.size() - 12)}), true)


## A computer restarts with one button; a phone is never quit from a button (iOS forbids it, Android leaves by
## Home or Back), so there the screen only says to close the game and open it again.
func _restart_row() -> void:
	if GameMods.restart_possible():
		_button(GameMods.text("restart"), func(): GameMods.restart(get_tree()), "", "Restart")
	else:
		var l := Kit.label(GameMods.text("pending_phone"), 15, Kit.ACCENT)
		l.name = "Restart"
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_body.add_child(l)


## Whether what the player has chosen differs from the mods in play since the start.
func _pending() -> bool:
	var found := {}
	for m in GameMods.scan():
		found[m["id"]] = m
	var want: Array = GameMods.chosen().filter(func(id): return found.has(id) and GameMods.why_off(found[id], GameMods.chosen(), found) == "")
	return JSON.stringify(want) != JSON.stringify(_started)


func _open_folder() -> void:
	DirAccess.make_dir_recursive_absolute(GameMods.dir)
	OS.shell_open(ProjectSettings.globalize_path(GameMods.dir))


func _import() -> void:
	FilePicker.open(GameMods.text("import"), func(path: String):
		if path == "":
			return
		message = str(GameMods.import_zip(path)["message"])
		if is_inside_tree():
			_build())


# ---------------------------------------------------------------- helpers

func _button(t: String, f: Callable, why: String, node_name: String = "") -> void:
	var b := Kit.button(t, f, Vector2(0, 44))
	if node_name != "":
		b.name = node_name
	b.disabled = why != ""
	_body.add_child(b)


func _heading(t: String, tip: String = "") -> void:
	var l := Kit.label(t, 18, Kit.ACCENT)
	if tip != "":
		l.tooltip_text = tip
		l.mouse_filter = Control.MOUSE_FILTER_STOP
	_body.add_child(l)


func _line(t: String, dim: bool = false, color: Variant = null) -> void:
	var l := Kit.label(t, 15, color if color != null else (Kit.dim() if dim else Kit.TEXT))
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body.add_child(l)
