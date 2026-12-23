## What the roadside looks like over the open world, drawn by the sandbox screen like the villagers are: the caravans' wagons and traders, the camp's
## tent and fire, and the name tag of a signpost the heir has come near (data/world/roads.json, data/world/camp.json). Rendering only: it reads
## GameRoads, GameCaravans and GameCamp and changes nothing. The wagon, tent and fire are the wilds' own 8 by 8 glyphs (wilds.json), made into
## textures here; movement (the trader's stride, the fire's flicker) takes its time from WorldLook.clock(), which stands still with reduced motion.
class_name RoadsideArt
extends RefCounted

const Kit := preload("res://ui/play/ui_kit.gd")
const SpriteArt := preload("res://ui/play/sprite_art.gd")

static var _textures: Dictionary = {}


## A glyph (wilds or roads) as a texture, made once.
static func glyph_texture(id: String) -> Texture2D:
	if _textures.has(id):
		return _textures[id]
	var g: Dictionary = TileView.all_glyphs().get(id, {})
	if g.is_empty():
		return null
	var px := 16
	var img := Image.create(px, px, false, Image.FORMAT_RGBA8)
	TileView._paint_glyph(img, 0, px, g)
	var tex := ImageTexture.create_from_image(img)
	_textures[id] = tex
	return tex


static func _at(origin: Vector2, area: Vector2, centre: Vector2, cell: float, p: Vector2) -> Vector2:
	return origin + (p - centre) * cell + area * 0.5


## The coat of a caravan's driver: a merchant's brown, the house's own blue.
static func coat(st: Dictionary) -> Color:
	return Color(0.24, 0.36, 0.66) if st.has("family") else Color(0.55, 0.3, 0.22)


## What marks the house's own wagon in the 2.5D view, beside the wagon and driver every caravan has: its banner, and a guard when one was hired.
static func family_props(st: Dictionary, key: String, dir: float, pd: Dictionary, tint: Color) -> Array:
	var out: Array = [{"key": key + "_banner", "kind": "caravan", "tex": glyph_texture("banner"), "x": float(st["x"]) - 0.75 * dir, "z": float(st["z"]) + 0.12, "h": float(pd["wagon"]) * 1.15, "flip": dir < 0.0, "tint": tint}]
	if bool(st["cv"]["guard"]):
		out.append({"key": key + "_guard", "kind": "caravan", "tex": SpriteArt.hero("human", "warrior", coat(st)), "x": float(st["x"]) - 1.5 * dir, "z": float(st["z"]) + 0.1, "h": float(pd["trader"]), "flip": dir < 0.0, "tint": tint})
	return out


## The caravan's wagon and the trader walking ahead of it, its feet at the road's point.
static func paint_caravan(c: Control, st: Dictionary, origin: Vector2, area: Vector2, centre: Vector2, cell: float, dim: Color) -> void:
	var feet := _at(origin, area, centre, cell, Vector2(float(st["x"]), float(st["z"]))) + Vector2(0, cell * 0.3)
	var tex := glyph_texture("wagon")
	var dir := float(st.get("dx", 0))
	var t := WorldLook.clock()
	var pace := 0.0 if bool(st.get("still", false)) else 1.0   # (a wagon that stands neither rocks nor strides)
	var bob := absf(sin(t * 6.0 + float(int(st["index"])))) * cell * 0.04 * pace
	c.draw_set_transform(feet, 0.0, Vector2(1.0, 0.4))
	c.draw_circle(Vector2.ZERO, cell * 0.8, Color(0, 0, 0, 0.3))
	c.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if tex != null:
		var box := Vector2(cell * 1.6, cell * 1.6)
		var at := feet - Vector2(box.x * 0.5, box.y * 0.92 + bob)
		if dir < 0.0:
			c.draw_set_transform(at + Vector2(box.x, 0.0), 0.0, Vector2(-1.0, 1.0))
			c.draw_texture_rect(tex, Rect2(Vector2.ZERO, box), false, dim)
			c.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		else:
			c.draw_texture_rect(tex, Rect2(at, box), false, dim)
	var lead := feet + Vector2(cell * 1.15 * (1.0 if dir >= 0.0 else -1.0), 0.0)
	if st.has("family"):   # the house's own: its banner on the wagon, and the guard it hired walking behind
		var flag := glyph_texture("banner")
		if flag != null:
			c.draw_texture_rect(flag, Rect2(feet + Vector2(-cell * (0.75 * (1.0 if dir >= 0.0 else -1.0) + 0.6), -cell * 1.7), Vector2(cell, cell) * 1.2), false, dim)
		if bool(st["cv"]["guard"]):
			var by := feet - Vector2(cell * 1.45 * (1.0 if dir >= 0.0 else -1.0), 0.0)
			var gtex: Texture2D = SpriteArt.hero("human", "warrior", coat(st))
			if gtex != null:
				var gh := cell * 1.5
				var gw := gh * float(gtex.get_width()) / float(gtex.get_height())
				c.draw_texture_rect(gtex, Rect2(by - Vector2(gw * 0.5, gh), Vector2(gw, gh)), false, dim)
	var stride := sin(t * 7.0 + float(int(st["index"]))) * cell * 0.04 * pace
	var cloth := coat(st) * dim
	var skin := Color(0.88, 0.7, 0.55) * dim
	c.draw_rect(Rect2(lead + Vector2(-cell * 0.12, -cell * 0.5 - absf(stride)), Vector2(cell * 0.24, cell * 0.36)), cloth)
	c.draw_circle(lead + Vector2(0, -cell * 0.6 - absf(stride)), cell * 0.1, skin)
	c.draw_rect(Rect2(lead + Vector2(-cell * 0.16, -cell * 0.74 - absf(stride)), Vector2(cell * 0.32, cell * 0.07)), Color(0.35, 0.25, 0.15) * dim)
	c.draw_line(lead + Vector2(stride, -cell * 0.14), lead + Vector2(stride, 0), Color(0.2, 0.15, 0.1) * dim, maxf(1.5, cell * 0.06))


## The camp's tent (to the north-west of the fire) and the fire itself, which flickers.
static func paint_camp(c: Control, sb: GameSandbox, origin: Vector2, area: Vector2, centre: Vector2, cell: float, dim: Color) -> void:
	var p := GameCamp.point(sb)
	var fire := _at(origin, area, centre, cell, p) + Vector2(0, cell * 0.35)
	var tent := glyph_texture("tent_green")
	if tent != null and not sb.camp.has("spell"):   # (a fire lit by a spell has no tent)
		var tb := Vector2(cell * 1.5, cell * 1.5)
		c.draw_texture_rect(tent, Rect2(fire + Vector2(-cell * 1.35, -tb.y * 0.95), tb), false, dim)
	var flame := glyph_texture("campfire")
	if flame != null:
		var flick := 1.0 + sin(WorldLook.clock() * 9.0) * 0.06
		var fb := Vector2(cell * 0.9, cell * 0.9) * flick
		c.draw_texture_rect(flame, Rect2(fire - Vector2(fb.x * 0.5, fb.y * 0.9), fb), false)


## The sources of light a camp gives at night (WorldLook.glow_sources' shape).
static func glow_sources(sb: GameSandbox, heir_off: Vector2 = Vector2.ZERO) -> Array:
	var out: Array = []
	if sb == null:
		return out
	var specs: Dictionary = GroundArt.light_data()["glow"]
	if GameCamp.active(sb):
		out.append({"pos": GameCamp.point(sb), "spec": specs["glyphs"]["campfire"]})
	if sb.storey() == 0 and GameFieldSpells.active(sb.d, "light"):   # the light a spell gives goes with the heir
		out.append({"pos": sb.heir_point() + heir_off, "spec": specs["spells"]["light"]})
	return out


## The tags of the signposts within `tag_range` tiles of the heir: the places they name and how far, over the post, fading in as the heir comes near.
static func paint_tags(c: Control, d: GameDynasty, heir: Vector2, origin: Vector2, area: Vector2, centre: Vector2, cell: float, zoom: float) -> void:
	var fs := tag_font_size(zoom)
	for t in tags_near(d, heir):
		paint_tag(c, t["view"], _at(origin, area, centre, cell, t["pos"]) + Vector2(0, -cell * 0.55), float(t["alpha"]), fs)


## The signposts' tags that show (the view from above and the 2.5D view alike): the posts within `tag_range` tiles of the heir, with
## the posts that stand within `tag_merge` tiles of a nearer one folded into that one's tag (a town with several roads has a post by
## each, a few tiles apart, and a tag apiece drew them on top of one another). Each is {post (the nearest post of the group,
## GameRoads.posts' entry), pos (that post's middle, in tiles), alpha (fading in as the heir comes near), view (the post as the tag
## shows it: its own lines, or for a group the places of all its posts, the nearest `lines_max` of them, nearest first)}.
static func tags_near(d: GameDynasty, heir: Vector2) -> Array:
	var reach := GameRoads.setting("tag_range")
	var view := Rect2i(floori(heir.x - reach), floori(heir.y - reach), ceili(reach * 2.0) + 1, ceili(reach * 2.0) + 1)
	var found: Array = []
	for p in GameRoads.posts_in(d, view):
		var pos := Vector2(float(p["x"]) + 0.5, float(p["z"]) + 0.5)
		var dist := pos.distance_to(heir)
		if dist <= reach:
			found.append({"post": p, "pos": pos, "dist": dist})
	found.sort_custom(func(a, b): return float(a["dist"]) < float(b["dist"]) or (float(a["dist"]) == float(b["dist"]) and str(a["post"]["id"]) < str(b["post"]["id"])))
	var merge := GameRoads.setting("tag_merge")
	var out: Array = []
	var members: Array = []   # per tag, the posts folded into it
	for f in found:
		var into := -1
		for i in out.size():
			if (f["pos"] as Vector2).distance_to(out[i]["pos"]) < merge:
				into = i
				break
		if into >= 0:
			members[into].append(f["post"])
			continue
		out.append({"post": f["post"], "pos": f["pos"], "alpha": clampf((reach - float(f["dist"])) / (reach * 0.35), 0.0, 1.0)})
		members.append([f["post"]])
	for i in out.size():
		out[i]["view"] = _folded(out[i]["post"], members[i])
	return out


## A post as its tag shows it: itself when it stands alone; else the same post with the places of every post folded into it, each place
## once (the nearest to the main post's spot first) and no more than `lines_max`.
static func _folded(post: Dictionary, group: Array) -> Dictionary:
	if group.size() < 2:
		return post
	var seen := {}
	var all: Array = []
	for g in group:
		for l in g["lines"]:
			if not seen.has(str(l["id"])):
				seen[str(l["id"])] = true
				all.append(l)
	all.sort_custom(func(a, b): return int(a["n"]) < int(b["n"]))
	var shown: Dictionary = post.duplicate()
	shown["lines"] = all.slice(0, int(GameRoads.setting("lines_max")))
	return shown


## The tags' font size at a zoom.
static func tag_font_size(zoom: float) -> int:
	return clampi(int(round(12.0 * maxf(zoom, 0.8))), 10, 16)


## One signpost's tag (the place it stands at, or "Signpost" at a crossing, over the places it names and how far) with its bottom
## middle at `top`, a screen point over the post.
static func paint_tag(c: Control, p: Dictionary, top: Vector2, alpha: float, fs: int) -> void:
	var font := ThemeDB.fallback_font
	var lines := GameRoads.line_texts(p, true)
	var title := str(p["here"]) if str(p["kind"]) != "cross" else GameRoads.text("sign_name")
	var width := font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var h := font.get_string_size("Ag", HORIZONTAL_ALIGNMENT_LEFT, -1, fs).y
	for l in lines:
		width = maxf(width, font.get_string_size(str(l), HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x)
	var box := Rect2(top + Vector2(-width * 0.5 - 5.0, -h * float(lines.size() + 1) - 6.0), Vector2(width + 10.0, h * float(lines.size() + 1) + 4.0))
	c.draw_rect(box, Color(0.05, 0.04, 0.08, 0.78 * alpha))
	c.draw_string(font, box.position + Vector2(5.0, h - 1.0), title, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(Kit.ACCENT.r, Kit.ACCENT.g, Kit.ACCENT.b, alpha))
	for i in lines.size():
		c.draw_string(font, box.position + Vector2(5.0, h * float(i + 2) - 1.0), str(lines[i]), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0.92, 0.9, 0.96, alpha))
