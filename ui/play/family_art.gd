## The heir's family drawn in the open world (GameFamilyHome): their first names over their heads in the family's own colour, by which they are
## told from the townspeople, and themselves in the rooms of the house. The figures are the family's own (SpriteArt.figure), as on the life
## screen; the open world's screen walks and stands them like any villager.
extends RefCounted

const SpriteArt := preload("res://ui/play/sprite_art.gd")
const SIZE := 13


## Makes the family's figures before they are drawn, once the heir is near enough to the house to see one of them.
static func warm(d: GameDynasty, at: Vector2i, space: String) -> void:
	if not GameFamilyHome.near(d, at, space):
		return
	for p in GameFamilyHome.people(d):
		SpriteArt.figure(p["look"])
		SpriteArt.figure_frames(p["look"])


## The names over those of the family who are drawn (`heads`: a person's id -> where the top of their head is on the screen), for a heir at
## `at` on the screen, `cell` pixels to the tile. One who is speaking has their bubble there instead; names that would touch are stacked.
static func paint_names(c: Control, d: GameDynasty, heads: Dictionary, bubbles: Dictionary, at: Vector2, cell: float) -> void:
	for row in names(d, heads, bubbles, at, cell):
		var font := ThemeDB.fallback_font
		var foot: Vector2 = (row["box"] as Rect2).position + Vector2(0.0, font.get_ascent(SIZE))
		c.draw_string_outline(font, foot, row["text"], HORIZONTAL_ALIGNMENT_LEFT, -1, SIZE, 5, Color(0.08, 0.06, 0.1, 0.9))
		c.draw_string(font, foot, row["text"], HORIZONTAL_ALIGNMENT_LEFT, -1, SIZE, Color.html(str(GameFamilyHome.data()["color"])))


## What paint_names writes: [{id, text, box}].
static func names(d: GameDynasty, heads: Dictionary, bubbles: Dictionary, at: Vector2, cell: float) -> Array:
	var out: Array = []
	var ids := heads.keys().filter(func(id): return str(id).begins_with(GameFamilyHome.ID) and not bubbles.has(id) and (heads[id] as Vector2).distance_to(at) <= GameFamilyHome.setting("label_tiles") * cell)
	if ids.is_empty():
		return out
	ids.sort_custom(func(a, b): return heads[a].y > heads[b].y)
	var font := ThemeDB.fallback_font
	for id in ids:
		var p := GameFamilyHome.person(d, id)
		if p.is_empty():
			continue
		var sz := font.get_string_size(p["name"], HORIZONTAL_ALIGNMENT_LEFT, -1, SIZE)
		var box := Rect2((heads[id] as Vector2) - Vector2(sz.x * 0.5, sz.y + 1.0), sz)
		for _k in ids.size():
			for o in out:
				if (o["box"] as Rect2).intersects(box):
					box.position.y = (o["box"] as Rect2).position.y - sz.y
		out.append({"id": id, "text": p["name"], "box": box})
	return out
