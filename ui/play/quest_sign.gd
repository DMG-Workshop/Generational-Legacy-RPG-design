## The sign over somebody of a town who has a quest for the heir (GameNpcQuests.signs), and their words with the thing it is about in bold.
## The sign is a small parchment scroll between two gold rolls, hung over the head and bobbing: with a ! for one who has a quest, and
## a tick for one whose quest is done and who waits for the heir. Neither is the red diamond or the
## round yellow ? of a creature that notices the heir (SneakArt). The mark tells the two apart, never the colour alone. Drawing only, for both views, over
## those who are drawn (`heads`), so nobody under a whole roof, asleep or away has one.
extends RefCounted

const Kit := preload("res://ui/play/ui_kit.gd")
const UiSettings := preload("res://ui/play/ui_settings.gd")
const INK := Color(0.13, 0.08, 0.05)
const PARCH := Color(0.96, 0.89, 0.71)
const PARCH_LO := Color(0.86, 0.74, 0.52)
const GOLD := Color(0.95, 0.74, 0.24)
const GOLD_LO := Color(0.66, 0.45, 0.12)
const TICK := Color(0.10, 0.42, 0.20)
const MARK := Color(0.55, 0.30, 0.04)

static var _bold: FontVariation


## Draws the signs of those who are drawn and near enough. `heads` maps a person's id to where the top of their head is on the screen, `tops`
## to the top of the bubble of one who is speaking (the sign stands on it), `at` is the heir's own point and `cell` a tile's pixels.
static func paint(c: Control, signs: Dictionary, heads: Dictionary, tops: Dictionary, at: Vector2, cell: float) -> void:
	for s in placed(signs, heads, tops, at, cell):
		_scroll(c, s["at"], s["r"], str(s["sign"]))


## Where they go: [{id, sign, at (the middle), r (half its height)}].
static func placed(signs: Dictionary, heads: Dictionary, tops: Dictionary, at: Vector2, cell: float) -> Array:
	var out: Array = []
	var far := GameNpcQuests.setting("sign_tiles") * cell
	var r := clampf(cell * 0.42, 11.0, 26.0)
	for id in signs:
		if not heads.has(id):
			continue
		var head: Vector2 = heads[id]
		if head.distance_to(at) > far:
			continue
		var foot: float = float(tops[id]) if tops.has(id) else head.y
		out.append({"id": id, "sign": signs[id], "at": Vector2(head.x, foot - r - 7.0 - bob(id)), "r": r})
	return out


## How far a sign has risen just now: a slow bob, none with reduced motion.
static func bob(id: String) -> float:
	if UiSettings.motion_time(1.0) <= 0.0:
		return 0.0
	return (sin(float(Time.get_ticks_msec()) / 1000.0 * 2.6 + float(absi(hash(id)) % 7)) + 1.0) * 2.0


static func _scroll(c: Control, mid: Vector2, r: float, sign: String) -> void:
	var w := r * 0.78
	var roll := r * 0.24
	var edge := maxf(2.0, r * 0.13)
	var sheet := Rect2(mid + Vector2(-w, -r + roll), Vector2(w * 2.0, (r - roll) * 2.0))
	c.draw_rect(sheet.grow(edge), INK)
	for y in [-1.0, 1.0]:   # the rolls' dark edge first, so that the sheet lies over it
		c.draw_rect(Rect2(mid + Vector2(-w - roll, y * (r - roll) - roll), Vector2((w + roll) * 2.0, roll * 2.0)).grow(edge), INK)
	c.draw_rect(sheet, PARCH)
	c.draw_rect(Rect2(sheet.position, Vector2(r * 0.16, sheet.size.y)), PARCH_LO)
	for y in [-1.0, 1.0]:
		var bar := Rect2(mid + Vector2(-w - roll, y * (r - roll) - roll), Vector2((w + roll) * 2.0, roll * 2.0))
		c.draw_rect(bar, GOLD)
		c.draw_rect(Rect2(bar.position + Vector2(0, bar.size.y * 0.6), Vector2(bar.size.x, bar.size.y * 0.4)), GOLD_LO)
	if sign == GameNpcQuests.DONE:
		var pts := PackedVector2Array([mid + Vector2(-0.44, 0.02) * r, mid + Vector2(-0.12, 0.36) * r, mid + Vector2(0.48, -0.36) * r])
		c.draw_polyline(pts, TICK, maxf(3.0, r * 0.27), true)
	else:
		var half := r * 0.14
		c.draw_colored_polygon(PackedVector2Array([mid + Vector2(-half * 1.25, -r * 0.55), mid + Vector2(half * 1.25, -r * 0.55), mid + Vector2(half * 0.7, r * 0.14), mid + Vector2(-half * 0.7, r * 0.14)]), MARK)
		c.draw_circle(mid + Vector2(0, r * 0.41), half * 1.15, MARK)


# ---------------------------------------------------------------- the words

## The engine's font, heavier.
static func bold() -> Font:
	if _bold == null:
		_bold = FontVariation.new()
		_bold.base_font = ThemeDB.fallback_font
		_bold.variation_embolden = 0.9
	return _bold


## A line for a bubble with `key`, which stands at `at`, in bold: one paragraph `width` wide.
static func paragraph(text: String, key: String, at: int, width: float, size: int) -> TextParagraph:
	var p := TextParagraph.new()
	p.width = width
	p.break_flags = TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND
	var plain := ThemeDB.fallback_font
	if at > 0:
		p.add_string(text.substr(0, at), plain, size)
	p.add_string(key, bold(), size)
	if at + key.length() < text.length():
		p.add_string(text.substr(at + key.length()), plain, size)
	return p


## The same as BBCode for a RichTextLabel, whatever the names in it hold.
static func bb(text: String, key: String, at: int) -> String:
	if key == "" or at < 0:
		return plain_bb(text)
	return plain_bb(text.substr(0, at)) + "[b]" + plain_bb(key) + "[/b]" + plain_bb(text.substr(at + key.length()))


static func plain_bb(text: String) -> String:
	return text.replace("[", "[lb]")


## A label for such words: it wraps, grows with them and takes no touch or wheel from the list it lies in.
static func label(size: int) -> RichTextLabel:
	var r := Kit.rich()
	r.scroll_active = false
	r.scroll_following = false
	r.fit_content = true
	r.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.add_theme_font_size_override("normal_font_size", size)
	r.add_theme_font_size_override("bold_font_size", size)
	r.add_theme_font_override("normal_font", ThemeDB.fallback_font)
	r.add_theme_font_override("bold_font", bold())
	return r
