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


## The coronation (GameFamilyScenes.coronation): the hall of the capital, the house's banners between its pillars, the throne on its steps with
## the heir before it, crowned, and the family on either side.
static func throne(d: GameDynasty, scene: Dictionary) -> Image:
	var p: Dictionary = GameLegacyPlay.data()["photo"]
	var hall: Dictionary = GameCrown.data()["throne"]
	var w := int(p["size"][0])
	var h := int(p["size"][1])
	var ground_y := int(float(h) * 0.66)
	var img := Image.create_empty(w, h, false, Image.FORMAT_RGBA8)
	var gold := _c(hall["accent"])
	var ink := Color(0.12, 0.09, 0.14)
	var field := Color.html(GameWatch.color(d))
	var mid := w / 2
	for y in ground_y:
		img.fill_rect(Rect2i(0, y, w, 1), _c(hall["sky"]).lerp(_c(hall["sky_low"]), float(y) / float(ground_y - 1)))
	img.fill_rect(Rect2i(0, ground_y, w, h - ground_y), _c(hall["ground"]))
	img.fill_rect(Rect2i(0, ground_y, w, 1), gold)
	for side in [-1, 1]:
		for n in 2:   # a pillar, and the banner that hangs beside it
			var px: int = mid + side * (62 + n * 62)
			img.fill_rect(Rect2i(px - 6, 0, 12, ground_y), _c(hall["sky_low"]).lightened(0.14))
			img.fill_rect(Rect2i(px - 6, 0, 3, ground_y), _c(hall["sky_low"]).lightened(0.28))
			img.fill_rect(Rect2i(px - 8, ground_y - 5, 16, 5), _c(hall["sky_low"]).lightened(0.2))
			var bx: int = mid + side * (31 + n * 62)
			img.fill_rect(Rect2i(bx - 9, 5, 18, 2), gold)
			for y in range(7, 58):
				var cut := maxi(0, y - 49)   # the swallow tail
				img.fill_rect(Rect2i(bx - 8, y, 16, 1), field.darkened(0.12 if y % 12 < 6 else 0.0))
				if cut > 0:
					img.fill_rect(Rect2i(bx - mini(8, cut), y, mini(16, cut * 2), 1), img.get_pixel(bx - 12, y))
			for k in range(-4, 5):
				img.fill_rect(Rect2i(bx - 4 + absi(k), 26 + k, 2 * (4 - absi(k)) + 1, 1), gold if field.get_luminance() <= 0.55 else ink)
	img.fill_rect(Rect2i(mid - 16, ground_y, 32, h - ground_y), field.darkened(0.25))   # the carpet
	for k in [-16, 15]:
		img.fill_rect(Rect2i(mid + k, ground_y, 1, h - ground_y), gold)
	for n in 3:   # the steps
		img.fill_rect(Rect2i(mid - 30 + n * 5, ground_y + 6 - n * 5, 60 - n * 10, 5), _c(hall["sky_low"]).lightened(0.32 + 0.08 * n))
		img.fill_rect(Rect2i(mid - 30 + n * 5, ground_y + 10 - n * 5, 60 - n * 10, 1), ink)
	var foot := ground_y - 4
	img.fill_rect(Rect2i(mid - 17, foot - 62, 34, 62), ink)   # the throne's back, its cushion, its arms and its two finials
	img.fill_rect(Rect2i(mid - 16, foot - 61, 32, 61), gold)
	img.fill_rect(Rect2i(mid - 13, foot - 58, 26, 58), field)
	for side in [-1, 1]:
		img.fill_rect(Rect2i(mid + side * 16 - 3, foot - 68, 6, 7), gold)
		img.fill_rect(Rect2i(mid + side * 20 - 3, foot - 22, 6, 22), gold.darkened(0.2))
	var cast: Array = scene["cast"]
	for i in range(cast.size() - 1, -1, -1):   # the heir last, before them all
		var u: GameHeir = cast[i]
		var one: Image = SpriteArt.hero_image(u.race_id, u.class_id, SpriteArt.shirt_color(u), SpriteArt.gear_of(u))
		if one == null:
			continue
		var fig := one.get_region(one.get_used_rect())
		fig.resize(fig.get_width() * 2, fig.get_height() * 2, Image.INTERPOLATE_NEAREST)
		var place := 0 if i == 0 else (42 + 32 * ((i - 1) / 2)) * (1 if i % 2 == 1 else -1)
		var y := foot + 3 if i == 0 else ground_y + 14
		img.blend_rect(fig, Rect2i(0, 0, fig.get_width(), fig.get_height()), Vector2i(mid + place - fig.get_width() / 2, y - fig.get_height()))
		if i == 0:   # the crown
			var top := y - fig.get_height()
			img.fill_rect(Rect2i(mid - 7, top - 4, 14, 7), ink)
			img.fill_rect(Rect2i(mid - 6, top - 1, 12, 3), gold)
			for k in [-6, -1, 4]:
				img.fill_rect(Rect2i(mid + k, top - 5, 2, 5), gold)
	_caption(img, str(scene["caption"]), p)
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
