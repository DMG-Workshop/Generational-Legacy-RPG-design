## Photo mode's picture (roadmap item 128), rendering only: the family who pose (GameLegacyPlay.photo_cast) drawn by SpriteArt on a
## backdrop from data/game/legacy_play.json, a caption in the data's small pixel font, made as an Image on the CPU (so it works
## headless) and saved as a PNG under user://photos. It reads the dynasty and changes nothing in it.
extends RefCounted

const SpriteArt := preload("res://ui/play/sprite_art.gd")


static func _c(v: Array) -> Color:
	return Color8(int(v[0]), int(v[1]), int(v[2]), int(v[3]) if v.size() > 3 else 255)


## The picture: the backdrop, the figures standing on its ground, the caption in a band at the foot.
static func compose(d: GameDynasty, backdrop_id: String, caption: String) -> Image:
	var p: Dictionary = GameLegacyPlay.data()["photo"]
	var bds := GameLegacyPlay.backdrops()
	var bd: Dictionary = bds.get(backdrop_id, bds.values()[0])
	var w := int(p["size"][0])
	var h := int(p["size"][1])
	var img := Image.create_empty(w, h, false, Image.FORMAT_RGBA8)
	var ground_y := int(float(h) * float(p["ground_from"]))
	var sky := _c(bd["sky"])
	var low := _c(bd["sky_low"])
	for y in ground_y:
		img.fill_rect(Rect2i(0, y, w, 1), sky.lerp(low, float(y) / maxf(1.0, float(ground_y - 1))))
	img.fill_rect(Rect2i(0, ground_y, w, h - ground_y), _c(bd["ground"]))
	img.fill_rect(Rect2i(0, ground_y, w, 1), _c(bd["accent"]))
	var scale := int(p["scale"])
	var gap := int(p["gap"])
	var figs: Array = []
	for u in GameLegacyPlay.photo_cast(d):
		var fi: Image = SpriteArt.hero_image(u.race_id, u.class_id, SpriteArt.shirt_color(u), SpriteArt.gear_of(u))
		if fi == null:
			continue
		var s := scale if u == d.heir or u == d.heir.spouse else maxi(1, scale - (1 if u in d.heir.children else 0))
		var big := fi.duplicate() as Image
		big.resize(fi.get_width() * s, fi.get_height() * s, Image.INTERPOLATE_NEAREST)
		figs.append(big)
	var total := 0
	for f in figs:
		total += (f as Image).get_width() + gap
	var x := maxi(0, (w - total + gap) / 2)
	for f in figs:
		var fimg: Image = f
		var fy := ground_y + 6 - fimg.get_height()
		img.blend_rect(fimg, Rect2i(0, 0, fimg.get_width(), fimg.get_height()), Vector2i(x, fy))
		x += fimg.get_width() + gap
	_caption(img, caption, p)
	return img


static func _caption(img: Image, caption: String, p: Dictionary) -> void:
	var t := caption.to_upper().strip_edges()
	if t == "":
		return
	var cs := int(p["caption_scale"])
	var fw := int(p["font_w"])
	var fh := int(p["font_h"])
	var adv := (fw + 1) * cs
	var most := maxi(1, (img.get_width() - 8) / adv)
	if t.length() > most:
		t = t.left(most)
	var band_h := fh * cs + 6
	var band := Image.create_empty(img.get_width(), band_h, false, Image.FORMAT_RGBA8)
	band.fill(_c(p["caption_band"]))
	img.blend_rect(band, Rect2i(0, 0, band.get_width(), band_h), Vector2i(0, img.get_height() - band_h))
	var col := _c(p["caption_color"])
	var font: Dictionary = p["font"]
	var x := (img.get_width() - t.length() * adv) / 2
	var y := img.get_height() - band_h + 3
	for ch in t:
		var rows: Array = font.get(ch, font["?"])
		for ry in fh:
			for rx in fw:
				if str(rows[ry])[rx] == "1":
					img.fill_rect(Rect2i(x + rx * cs, y + ry * cs, cs, cs), col)
		x += adv


## Saves the picture under the data's folder; returns the path, or "" if it could not be written.
static func save(d: GameDynasty, img: Image, folder: String = "") -> String:
	var dir := folder if folder != "" else str(GameLegacyPlay.data()["photo"]["folder"])
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
	var base := "%s/house_%s_gen%d_year%d" % [dir, d.dynasty_name.to_lower().replace(" ", "_"), d.gen, int(d.world.year)]
	var path := base + ".png"
	var n := 2
	while FileAccess.file_exists(path):
		path = "%s_%d.png" % [base, n]
		n += 1
	return path if img.save_png(path) == OK else ""
