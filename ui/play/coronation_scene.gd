## The coronation (GameFamilyScenes.coronation): the picture of the family round the throne of the capital's hall (PhotoArt.throne) and a few
## lines under it, shown once over the Kingdom panel when a crown is raised. It decides nothing and changes nothing.
extends Control

const Kit := preload("res://ui/play/ui_kit.gd")
const PhotoArt := preload("res://ui/play/photo_art.gd")

var dynasty: GameDynasty


func _ready() -> void:
	var c := GameFamilyScenes.coronation(dynasty)
	if c.is_empty():
		queue_free()
		return
	var v := Kit.overlay(self, str(c["title"]))
	set_meta("modal", true)
	var scroll := ScrollContainer.new()
	scroll.name = "CoronationScroll"
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(scroll)
	var body := VBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 10)
	scroll.add_child(body)
	var picture := TextureRect.new()
	picture.name = "Picture"
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	picture.custom_minimum_size = Vector2(0, 360)
	picture.texture = ImageTexture.create_from_image(PhotoArt.throne(dynasty, c))
	body.add_child(picture)
	for line in c["lines"]:
		var l := Kit.label(str(line), 16)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		body.add_child(l)
	var b := Kit.button(GameCrown.text("scene_close"), func(): queue_free(), Vector2(0, 48))
	b.name = "CloseCoronation"
	body.add_child(b)
	b.grab_focus.call_deferred()
