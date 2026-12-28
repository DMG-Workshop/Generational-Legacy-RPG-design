## The notices of what the game is made with, word for word: the Godot Engine's licence and the parts it holds, as the engine tells them, and
## the pixel font's (assets/fonts). Opened from About. Rendering only; nothing here is typed in by hand, so it is right for the engine in use.
extends Control

const Kit := preload("res://ui/play/ui_kit.gd")
const FONT := "res://assets/fonts/LICENSE-Silkscreen.txt"


func _ready() -> void:
	set_meta("modal", true)
	z_index = 23
	var v := Kit.overlay(self, "Licences")
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(scroll)
	var body := VBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 8)
	scroll.add_child(body)
	for part in parts():
		body.add_child(Kit.label(str(part[0]), 17, Kit.ACCENT))
		var l := Kit.label(str(part[1]), 13, Kit.TEXT)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		body.add_child(l)


## [[heading, words]]: the engine, the font, the parts of the engine with who made them, and the licences those name.
static func parts() -> Array:
	var out: Array = [["Godot Engine", Engine.get_license_text().strip_edges()], ["Silkscreen (pixel font)", FileAccess.get_file_as_string(FONT).strip_edges()]]
	var made := PackedStringArray()
	for c in Engine.get_copyright_info():
		for p in c["parts"]:
			made.append("%s: (c) %s. %s" % [c["name"], ", ".join(PackedStringArray(p["copyright"])), p["license"]])
	out.append(["What the engine is made with", "\n".join(made)])
	var texts := Engine.get_license_info()
	for k in texts:
		out.append([str(k), str(texts[k]).strip_edges()])
	return out
