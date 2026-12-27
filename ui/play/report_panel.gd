## Report a problem: says what an error report holds and that the game sends it nowhere, takes a note, and makes the
## report (GameReport) to copy or to save as a file. Opened from the menu. Rendering only: the report is built by
## GameReport from the house being played (or none, at the title), the device facts, the error log and what the error file holds
## (GameErrorFile: this run, and the one before when it closed badly), which is shown here first: a report carries the lines shown.
extends Control

const Kit := preload("res://ui/play/ui_kit.gd")
const UiSettings := preload("res://ui/play/ui_settings.gd")
const SkinScreen := preload("res://ui/play/skin_screen.gd")
const Clipboard := preload("res://ui/play/clipboard.gd")
const FilePicker := preload("res://ui/play/file_picker.gd")
const ReportEnv := preload("res://ui/play/report_env.gd")

const FILTER := "*.glreport ; Generations error report"

var app: Node
var note_box: LineEdit
var said: Label
var crash := {}   # the error file's lines the report will carry (GameReport.crash_part), read when the panel opens and shown on it


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	set_meta("back_close", func(): queue_free())
	z_index = 100   # above the menu, battle or panel it was opened from
	SkinScreen.apply(self, false)   # dressed like the menu it is opened from
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.7)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var scroll := ScrollContainer.new()
	scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	var center := CenterContainer.new()
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.add_child(center)
	var p := PanelContainer.new()
	p.custom_minimum_size = Vector2(minf(560.0, UiSettings.room(self).x - 24.0), 0)
	center.add_child(p)
	Kit.scroll_sheet(self, p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	p.add_child(v)
	var top := HBoxContainer.new()
	v.add_child(top)
	top.add_child(Kit.scroll_title(self, "Report a problem"))
	top.add_child(Kit.button("Back", func(): queue_free(), Vector2(100, 34)))
	var never := Kit.label(GameReport.text("never_sent"), 15, Kit.TEXT)
	never.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(never)
	v.add_child(Kit.label("A report holds:", 15, Kit.ACCENT))
	for line in GameReport.holds():
		var l := Kit.label("- " + str(line), 14, Kit.dim())
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		v.add_child(l)
	var log_line := "The error log is on: %d remembered." % GameErrorLog.recent().size() if GameErrorLog.installed() else "The error log is off (Options > General > Problems)."
	var ll := Kit.label(log_line, 14, Kit.dim())
	ll.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(ll)
	crash = GameReport.crash_part(GameErrorFile.last_run() if app.closed_badly else [], GameErrorFile.this_run())
	_show_crash(v)
	v.add_child(Kit.label("What went wrong?", 15, Kit.ACCENT))
	note_box = LineEdit.new()
	note_box.placeholder_text = "A few words (optional)"
	note_box.max_length = int(GameReport.setting("max_note_chars"))
	note_box.custom_minimum_size = Vector2(0, UiSettings.tap_h(40))
	v.add_child(note_box)
	v.add_child(Kit.button("Copy report", func(): _copy(), Vector2(0, 40)))
	v.add_child(Kit.button("Save report to a file", func(): _save(), Vector2(0, 40)))
	said = Kit.label("", 14, Kit.good())
	said.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(said)


## The lines of the error file the report will carry. Each can hold the focus, so a pad or the keyboard can read down a long list.
func _show_crash(v: VBoxContainer) -> void:
	if app.closed_badly and (crash["last"] as Array).is_empty():
		v.add_child(_small(GameReport.text("crash_last_none")))
	if (crash["now"] as Array).is_empty():
		v.add_child(_small(GameReport.text("crash_none")))
	for part in ["last", "now"]:
		if (crash[part] as Array).is_empty():
			continue
		var head := Kit.label(GameReport.text("crash_" + part), 15, Kit.ACCENT)
		head.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		v.add_child(head)
		var box := VBoxContainer.new()
		box.name = "Crash_" + part
		box.add_theme_constant_override("separation", 2)
		v.add_child(box)
		for line in crash[part]:
			var l := _small(str(line))
			l.focus_mode = Control.FOCUS_ALL
			box.add_child(l)


func _small(text: String) -> Label:
	var l := Kit.label(text, 14, Kit.dim())
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l


## The report as text: the house being played as it is now (none at the title), the device, the errors, the note and the lines shown.
func make() -> String:
	var d: GameDynasty = app.dynasty if app.menu_mode() != "title" else null
	return GameReport.to_text(GameReport.build(d, ReportEnv.facts(get_window()), GameErrorLog.recent(), note_box.text, crash))


func _copy() -> void:
	Clipboard.set_text(make())
	said.text = "Report copied. Paste it into a message to whoever is helping you."


func _save() -> void:
	var text := make()
	FilePicker.save("Save the report to a file", "problem." + GameReport.FILE_EXT, func(path: String):
		if path == "":
			said.text = "Nothing was saved."
			return
		var f := FileAccess.open(path, FileAccess.WRITE)
		if f == null:
			said.text = "The file could not be written to %s. Copy report works too." % path
			return
		f.store_string(text)
		f.close()
		said.text = "Saved to %s." % path, FILTER)
