## Photo mode (roadmap item 128): the living heir, spouse, children and companions posed on a backdrop with a caption, shown here
## and saved as a PNG to user://photos (PhotoArt). Opened from the life screen's Photo button, the Legacy panel and the Family Hall.
## It changes nothing in the dynasty.
extends Control

const Kit := preload("res://ui/play/ui_kit.gd")
const PhotoArt := preload("res://ui/play/photo_art.gd")

var dynasty: GameDynasty
var on_change: Callable
var backdrop: String = ""
var caption: String = ""
var image: Image
var last_path: String = ""
var folder: String = ""   # tests point it elsewhere; "" is the data's folder
var _body: VBoxContainer
var _picture: TextureRect
var _note: Label


func _ready() -> void:
	var v := Kit.overlay(self, GameLegacyPlay.text("photo_title", {"house": dynasty.dynasty_name}))
	set_meta("modal", true)
	if backdrop == "":
		backdrop = str(GameLegacyPlay.backdrops().keys()[0])
	if caption == "":
		caption = GameLegacyPlay.default_caption(dynasty)
	var scroll := ScrollContainer.new()
	scroll.name = "PhotoScroll"
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(scroll)
	_body = VBoxContainer.new()
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.add_theme_constant_override("separation", 8)
	scroll.add_child(_body)
	var head := Kit.label(GameLegacyPlay.text("photo_who", {"names": ", ".join(GameLegacyPlay.photo_cast(dynasty).map(func(u): return u.name))}), 15, Kit.TEXT)
	head.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	head.tooltip_text = GameLegacyPlay.text("photo_title", {"house": dynasty.dynasty_name})
	head.mouse_filter = Control.MOUSE_FILTER_STOP
	_body.add_child(head)
	_picture = TextureRect.new()
	_picture.name = "Picture"
	_picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_picture.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_picture.custom_minimum_size = Vector2(0, 220)
	_body.add_child(_picture)
	var row := HFlowContainer.new()
	row.name = "Backdrops"
	row.add_theme_constant_override("h_separation", 8)
	row.add_theme_constant_override("v_separation", 8)
	_body.add_child(row)
	for id in GameLegacyPlay.backdrops():
		var bid := str(id)
		var b := Kit.button(str(GameLegacyPlay.backdrops()[bid]["name"]), func(): backdrop = bid; redraw(), Vector2(0, 40))
		b.name = "Backdrop_" + bid
		row.add_child(b)
	var edit := LineEdit.new()
	edit.name = "Caption"
	edit.text = caption
	edit.custom_minimum_size.y = 40
	edit.text_changed.connect(func(t: String): caption = t; redraw())
	_body.add_child(edit)
	var save := Kit.button(GameLegacyPlay.text("photo_save"), save_photo, Vector2(0, 44))
	save.name = "SavePhoto"
	_body.add_child(save)
	_note = Kit.label("", 14, Kit.dim())
	_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body.add_child(_note)
	_body.add_child(Kit.button(GameLegacyPlay.text("close"), func(): queue_free(), Vector2(0, 44)))
	redraw()


func redraw() -> void:
	image = PhotoArt.compose(dynasty, backdrop, caption)
	if _picture != null:
		_picture.texture = ImageTexture.create_from_image(image)


func save_photo() -> String:
	if image == null:
		redraw()
	last_path = PhotoArt.save(dynasty, image, folder)
	if _note != null:
		_note.text = GameLegacyPlay.text("photo_saved", {"path": last_path}) if last_path != "" else GameLegacyPlay.text("photo_failed")
	return last_path
