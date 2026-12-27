## The interface skin (docs/ART_DIRECTION.md; data/ui/skin.json): parchment panels with ink lines and gold studs, crimson ribbon
## titles, segmented bars, inset slots, a wooden frame and header, all made in code at one pixel size and drawn at whole multiples
## with no smoothing. It skins the panes over the open world on a desktop-sized window and every window that covers the screen, on every
## device (`active`: a parchment scroll, `window_box`). Every texture is built once and kept in `_memo`: a
## texture made while drawing and let go is freed before the frame shows, and draws white. Rendering only: no dynasty access.
extends RefCounted

const UiSettings := preload("res://ui/play/ui_settings.gd")
const PATH := "res://data/ui/skin.json"
const PIECES := ["panel", "frame", "ribbon", "inset", "bar", "header", "plate", "badge", "button", "tab", "scroll", "window"]
const HUD_KEYS := ["slot_px", "glyph_pixels", "gap", "badge_size", "dim_alpha", "wash", "header_tile", "bar_y", "plate_text", "stick_rest_alpha", "stick_held_alpha"]
const PALETTE_KEYS := ["ink", "brown", "parch", "parch_hi", "parch_lo", "wood", "wood_hi", "wood_lo", "gold", "gold_dk", "gold_hi",
		"crimson", "crimson_hi", "crimson_dk", "slot_bg", "slot_lo", "track", "bar_text", "ink_dim", "ink_good", "ink_bad", "ink_blue",
		"ink_good_cb", "ink_bad_cb", "wood_text", "wood_dim", "wood_good", "wood_bad", "wood_blue", "wood_accent", "wood_good_cb",
		"wood_bad_cb", "slot_dim", "slot_good", "slot_bad"]
const TRIPLES := ["hp", "mp", "carry"]
const BUTTON_FACES := ["parch", "wood"]
const BUTTON_STATES := ["normal", "hover", "pressed", "disabled", "on"]
const TAB_STATES := ["normal", "hover", "on", "disabled"]

static var _cache: Dictionary = {}
static var _memo := {}   # every texture and box made, kept alive


static func data() -> Dictionary:
	if _cache.is_empty():
		var parsed: Variant = GameData.read(PATH)
		if typeof(parsed) == TYPE_DICTIONARY:
			_cache = parsed
	return _cache


static var _options := {}
static var _options_of := ""   # the file, its revision and the frame `_options` was read in


## One of the player's yes or no options (UiSettings.access_on), read from the settings file at most once a frame: the skin asks for
## it with every colour, and a window of a hundred controls would read the file a thousand times.
static func option(key: String) -> bool:
	var now := "%s|%d|%d" % [UiSettings.path, UiSettings.revision, Engine.get_process_frames()]
	if now != _options_of:
		_options_of = now
		_options = {}
	if not _options.has(key):
		_options[key] = UiSettings.access_on(key)
	return _options[key]


## The palette the accessibility options pick: the high-contrast one or the standard one.
static func variant() -> String:
	return "high_contrast" if option("high_contrast") else "standard"


static func pal(key: String) -> Color:
	return Color(str(data()["variants"][variant()][key]))


static func triple(key: String) -> Array:
	return (data()["variants"][variant()][key] as Array).map(func(c): return Color(str(c)))


static func piece(name: String) -> Dictionary:
	return data()["pieces"][name]


const PLAIN_META := "skin_plain_words"   # a control whose words stay in the engine's font, which is narrower than the pixel one
const SCROLL_META := "scroll_window"   # a window that is a parchment scroll over the screen (Kit.scroll_sheet)


## Whether the skin is used for what is drawn under `host`: a window that is a scroll over the screen (any device), or a panel opened as
## a pane (the meta `pane`) on a window that is wide and has a mouse.
static func active(host: Control) -> bool:
	if host == null:
		return false
	return host.has_meta(SCROLL_META) or (host.has_meta("pane") and not UiSettings.compact(host) and not UiSettings.touch())


## Whether the pieces over the open world (action bar, header, rings, thumb buttons, the stick, thing menu) and the battle screen wear the
## skin: on every device and window size, like the full-screen screens (`screen_active`). They are not panes, so this does not ask for the
## pane meta.
static func hud_active(n: Control) -> bool:
	return screen_active(n)


## A number of the `hud` block of the data.
static func hud(key: String) -> float:
	return float(data()["hud"][key])


## The pane or scroll window a control is in, or null.
static func pane_of(n: Node) -> Control:
	var p := n
	while p != null:
		if p is Control and (p.has_meta("pane") or p.has_meta(SCROLL_META)):
			return p
		p = p.get_parent()
	return null


## Whether `n` is in a pane that is skinned.
static func in_skin(n: Node) -> bool:
	return active(pane_of(n))


## The size of one pixel of the skin's art in UI units: the data's, or the next size up that makes a whole number of screen pixels
## at the player's UI scale (1.25 turns 2 into 4, never into 2.5).
static func pixel() -> int:
	var base := int(data().get("pixel", 2))
	var sc := UiSettings.get_scale()
	for s in range(base, base + 5):
		var screen := float(s) * sc
		if absf(screen - roundf(screen)) < 0.001:
			return s
	return base


## Whether one UI unit is a whole number of screen pixels at the player's text size, so words can be drawn unsmoothed.
static func whole_pixels() -> bool:
	return is_equal_approx(UiSettings.get_scale(), roundf(UiSettings.get_scale()))


## False where the art is drawn at double size (UI scales with a quarter in them: every phone at 125%): detail set close to words then
## lies under them, so it is left out.
static func fine() -> bool:
	return pixel() <= 2


## Words drawn at a part of a pixel lose whole rows with the skin's nearest filter: they are smoothed instead.
static func smooth(n: Control) -> void:
	if not whole_pixels() and n.texture_filter == CanvasItem.TEXTURE_FILTER_PARENT_NODE:
		n.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR


## The face a pane has: "parch" or "wood".
static func face_for(key: String) -> String:
	var f: Dictionary = data().get("faces", {})
	return str(f.get(key.get_slice(":", 0), f.get("default", "parch")))


# ---------------------------------------------------------------- contrast

static func luminance(c: Color) -> float:
	var ch: Array = []
	for v in [c.r, c.g, c.b]:
		ch.append(v / 12.92 if v <= 0.03928 else pow((v + 0.055) / 1.055, 2.4))
	return 0.2126 * ch[0] + 0.7152 * ch[1] + 0.0722 * ch[2]


static func contrast(a: Color, b: Color) -> float:
	var x := luminance(a)
	var y := luminance(b)
	return (maxf(x, y) + 0.05) / (minf(x, y) + 0.05)


## What stands in on `face` ("parch" or "wood") for a colour the dark overlay look uses: the palette colour the data names, or, for a
## colour it does not know, that colour made darker (on parchment) or lighter (on wood) until it can be read.
static func on_face(c: Color, face: String = "parch") -> Color:
	var m: Dictionary = data().get("text_maps", {}).get(face, {})
	var hex := "#" + c.to_html(false)
	if m.has(hex):
		return pal(str(m[hex]))
	var bg := pal("parch" if face == "parch" else ("slot_bg" if face == "slot" else "wood"))
	var need := 7.0 if option("high_contrast") else 4.5
	var out := c
	for i in 16:
		if contrast(out, bg) >= need:
			break
		out = out.darkened(0.12) if face == "parch" else out.lightened(0.12)
	return out


# ---------------------------------------------------------------- pixel art made in code (one logical pixel is `pixel()` UI units)

static func _img(w: int, h: int, c: Color) -> Image:
	var i := Image.create(w, h, false, Image.FORMAT_RGBA8)
	i.fill(c)
	return i


static func _rect(i: Image, x: int, y: int, w: int, h: int, c: Color) -> void:
	i.fill_rect(Rect2i(x, y, w, h), c)


static func _ring(i: Image, inset: int, c: Color) -> void:
	var w := i.get_width()
	var h := i.get_height()
	_rect(i, inset, inset, w - inset * 2, 1, c)
	_rect(i, inset, h - 1 - inset, w - inset * 2, 1, c)
	_rect(i, inset, inset, 1, h - inset * 2, c)
	_rect(i, w - 1 - inset, inset, 1, h - inset * 2, c)


static func _keep(k: String, v: Variant) -> Variant:
	_memo[k] = v
	return v


## The picture of `i` at the pixel size, whole multiples, no smoothing.
static func _tex(i: Image) -> ImageTexture:
	var s := pixel()
	var big := i.duplicate() as Image
	big.resize(i.get_width() * s, i.get_height() * s, Image.INTERPOLATE_NEAREST)
	return ImageTexture.create_from_image(big)


static func _logical(px: int) -> int:
	return maxi(1, ceili(float(px) / float(pixel())))


static func _key(kind: String, extra: String) -> String:
	return "%s|%s|%d|%s" % [kind, variant(), pixel(), extra]


## The two colours of the paper's grain, light and dark; `strength` 1 is the palette's own, less is fainter (small print is read on it). The white
## paper of high contrast has none.
static func _grain(strength: float) -> Array:
	if option("high_contrast"):
		return [pal("parch"), pal("parch")]
	return [pal("parch").lerp(pal("parch_hi"), strength), pal("parch").lerp(pal("parch_lo"), strength)]


## A panel: parchment with fibres, an inner bevel, a brown and an ink border and a gold stud in each corner.
static func panel_tex(w: int, h: int, studs: bool = true) -> ImageTexture:
	var k := _key("panel", "%d,%d,%s" % [w, h, studs])
	if _memo.has(k):
		return _memo[k]
	var p := piece("panel")
	var lw := maxi(_logical(w), 2 * int(p["margin"]) + 2)
	var lh := maxi(_logical(h), 2 * int(p["margin"]) + 2)
	var i := _img(lw, lh, pal("parch"))
	var r := CosmeticRng.keyed("skin_panel_%d_%d" % [lw, lh])
	var rate := float(p["speck"])
	var grain := _grain(1.0 if fine() else float(piece("window")["speck_strength"]))
	for y in lh:
		for x in lw:
			var q := r.randf()
			if q < rate:
				i.set_pixel(x, y, grain[0])
			elif q < rate * 2.0:
				i.set_pixel(x, y, grain[1])
	var b := int(p["bevel"])
	_rect(i, b, b, lw - 2 * b, 1, pal("parch_hi"))
	_rect(i, b, b, 1, lh - 2 * b, pal("parch_hi"))
	_rect(i, b, lh - 1 - b, lw - 2 * b, 1, pal("parch_lo"))
	_rect(i, lw - 1 - b, b, 1, lh - 2 * b, pal("parch_lo"))
	_ring(i, 1, pal("brown"))
	_ring(i, 0, pal("ink"))
	var st := int(p["stud"])
	var at := int(p["stud_at"])
	for pt in ([Vector2i(at, at), Vector2i(lw - at - st, at), Vector2i(at, lh - at - st), Vector2i(lw - at - st, lh - at - st)] if studs else []):
		_rect(i, pt.x, pt.y, st, st, pal("ink"))
		_rect(i, pt.x + 1, pt.y + 1, st - 2, st - 2, pal("gold"))
		i.set_pixel(pt.x + st - 2, pt.y + st - 2, pal("gold_dk"))
	return _keep(k, _tex(i))


## A wooden frame (the minimap's): ink outside, then planks, a lit edge and a gold stud in each corner.
static func frame_tex(w: int, h: int) -> ImageTexture:
	var k := _key("frame", "%d,%d" % [w, h])
	if _memo.has(k):
		return _memo[k]
	var m := int(piece("frame")["margin"])
	var lw := maxi(_logical(w), 2 * m + 2)
	var lh := maxi(_logical(h), 2 * m + 2)
	var i := _img(lw, lh, pal("wood"))
	_ring(i, 0, pal("ink"))
	_ring(i, 1, pal("wood_lo"))
	_ring(i, 2, pal("wood_hi"))
	_ring(i, 3, pal("wood"))
	_ring(i, 4, pal("wood_lo"))
	for pt in [Vector2i(1, 1), Vector2i(lw - 3, 1), Vector2i(1, lh - 3), Vector2i(lw - 3, lh - 3)]:
		_rect(i, pt.x, pt.y, 2, 2, pal("gold"))
	return _keep(k, _tex(i))


## A ribbon title: crimson with a lit top edge, a shaded bottom edge, an ink outline and gold stitching.
static func ribbon_tex(w: int, h: int) -> ImageTexture:
	var k := _key("ribbon", "%d,%d" % [w, h])
	if _memo.has(k):
		return _memo[k]
	var p := piece("ribbon")
	var lw := maxi(_logical(w), 2 * int(p["margin"]) + 2)
	var lh := maxi(_logical(h), 2 * int(p["margin"]) + 2)
	var i := _img(lw, lh, pal("crimson"))
	_rect(i, 1, 1, lw - 2, 1, pal("crimson_hi"))
	_rect(i, 1, lh - 2, lw - 2, 1, pal("crimson_dk"))
	var at := int(p["stitch_at"])
	for x in range(at, lw - at if fine() else 0, int(p["stitch_every"])):   # (at double size the stitches would run through the words)
		i.set_pixel(x, at, pal("gold"))
		i.set_pixel(x, lh - 1 - at, pal("gold"))
	_ring(i, 0, pal("ink"))
	return _keep(k, _tex(i))


## An inset box, as in an inventory: dark inside, a dark edge top and left, a light edge bottom and right. Lit: a gold frame.
static func inset_tex(w: int, h: int, lit: bool = false) -> ImageTexture:
	var k := _key("inset", "%d,%d,%s" % [w, h, lit])
	if _memo.has(k):
		return _memo[k]
	var m := int(piece("inset")["margin"])
	var lw := maxi(_logical(w), 2 * m + 1)
	var lh := maxi(_logical(h), 2 * m + 1)
	var i := _img(lw, lh, pal("slot_bg"))
	_rect(i, 0, 0, lw, 1, pal("ink"))
	_rect(i, 0, 0, 1, lh, pal("ink"))
	_rect(i, 0, lh - 1, lw, 1, pal("slot_lo"))
	_rect(i, lw - 1, 0, 1, lh, pal("slot_lo"))
	_rect(i, 1, 1, lw - 2, 1, pal("wood_lo"))
	_rect(i, 1, 1, 1, lh - 2, pal("wood_lo"))
	if lit:
		_ring(i, 0, pal("gold"))
		_ring(i, 1, pal("gold_dk"))
	return _keep(k, _tex(i))


## A segmented bar: an ink frame, a dark track and a fill with a lit top and a shaded bottom, ticked every few pixels.
## `colors` is the name of a palette triple (light, mid, shade): "hp", "mp" or "carry".
static func bar_tex(w: int, h: int, frac: float, colors: String) -> ImageTexture:
	var pct := int(clampf(frac, 0.0, 1.0) * 100.0)
	var k := _key("bar", "%d,%d,%d,%s" % [w, h, pct, colors])
	if _memo.has(k):
		return _memo[k]
	var p := piece("bar")
	var c := triple(colors)
	var lw := maxi(_logical(w), 8)
	var lh := maxi(_logical(h), 6)
	var i := _img(lw, lh, pal("ink"))
	_rect(i, 1, 1, lw - 2, lh - 2, pal("track"))
	var fw := int(float(lw - 4) * float(pct) / 100.0)
	if fw > 0:
		_rect(i, 2, 2, fw, lh - 4, c[1])
		_rect(i, 2, 2, fw, 1, c[0])
		_rect(i, 2, lh - 3, fw, 1, c[2])
		for x in range(int(p["segment_at"]), fw + 2, int(p["segment_every"])):
			_rect(i, x, 3, 1, lh - 6, c[2])
	return _keep(k, _tex(i))


## The header: wooden planks with seams and grain, an ink edge and a gold line under it.
static func header_tex(w: int, h: int) -> ImageTexture:
	var k := _key("header", "%d,%d" % [w, h])
	if _memo.has(k):
		return _memo[k]
	var p := piece("header")
	var lw := _logical(w)
	var lh := maxi(_logical(h), 4)
	var i := _img(lw, lh, pal("wood"))
	var r := CosmeticRng.keyed("skin_header")
	var rate := float(p["speck"])
	for y in lh:
		for x in lw:
			var q := r.randf()
			if q < rate:
				i.set_pixel(x, y, pal("wood_hi"))
			elif q < rate * 2.0:
				i.set_pixel(x, y, pal("wood_lo"))
	for x in range(0, lw, int(p["plank"])):
		_rect(i, x, 0, 1, lh, pal("wood_lo"))
	_rect(i, 0, 0, lw, 1, pal("wood_hi"))
	_rect(i, 0, lh - 3, lw, 1, pal("gold_dk"))
	_rect(i, 0, lh - 2, lw, 1, pal("gold"))
	_rect(i, 0, lh - 1, lw, 1, pal("ink"))
	return _keep(k, _tex(i))


## A small parchment plate (a ring item, a thing menu's choice, a name tag): ink outline, a brown or, lit, gold line inside it, a bevel.
static func plate_tex(w: int, h: int, lit: bool = false) -> ImageTexture:
	var k := _key("plate", "%d,%d,%s" % [w, h, lit])
	if _memo.has(k):
		return _memo[k]
	var m := int(piece("plate")["margin"])
	var lw := maxi(_logical(w), 2 * m + 1)
	var lh := maxi(_logical(h), 2 * m + 1)
	var i := _img(lw, lh, pal("parch_hi") if lit else pal("parch"))
	_rect(i, 2, 2, lw - 4, 1, pal("parch_hi"))
	_rect(i, 2, 2, 1, lh - 4, pal("parch_hi"))
	_rect(i, 2, lh - 3, lw - 4, 1, pal("parch_lo"))
	_rect(i, lw - 3, 2, 1, lh - 4, pal("parch_lo"))
	_ring(i, 1, pal("gold") if lit else pal("brown"))
	_ring(i, 0, pal("ink"))
	if lit:
		_rect(i, 2, 2, lw - 4, 1, pal("gold_dk"))   # (the lit line is doubled: gold outside, its shade inside)
		_rect(i, 2, lh - 3, lw - 4, 1, pal("gold_dk"))
		_rect(i, 2, 2, 1, lh - 4, pal("gold_dk"))
		_rect(i, lw - 3, 2, 1, lh - 4, pal("gold_dk"))
	return _keep(k, _tex(i))


## A scroll (every tooltip, and the bubble of a held finger): a parchment sheet hung between two rolls, each a lit cylinder with a wooden
## knob at either end. Outside the sheet and the knobs nothing is drawn.
static func scroll_tex(w: int, h: int) -> ImageTexture:
	var k := _key("scroll", "%d,%d" % [w, h])
	if _memo.has(k):
		return _memo[k]
	var p := piece("scroll")
	var roll := int(p["roll"])
	var knob := int(p["knob"])
	var lw := maxi(_logical(w), 2 * int(p["margin"]) + 1)
	var lh := maxi(_logical(h), 2 * int(p["margin"]) + 1)
	var i := _img(lw, lh, Color(0, 0, 0, 0))
	var side := knob + 1   # the sheet is a little narrower than its rolls
	_rect(i, side, 1, lw - side * 2, lh - 2, pal("ink"))
	_rect(i, side + 1, 1, lw - side * 2 - 2, lh - 2, pal("parch_lo"))
	_rect(i, side + 2, 1, lw - side * 2 - 4, lh - 2, pal("parch"))
	for top in [0, lh - roll]:
		_rect(i, knob, top, lw - knob * 2, roll, pal("ink"))
		_rect(i, knob + 1, top + 1, lw - knob * 2 - 2, roll - 2, pal("parch"))
		_rect(i, knob + 1, top + 1, lw - knob * 2 - 2, 1, pal("parch_hi"))
		_rect(i, knob + 1, top + roll - 2, lw - knob * 2 - 2, 1, pal("parch_lo"))
		for x in [0, lw - knob - 1]:   # the knobs, a pixel shorter than the roll at either edge
			_rect(i, x, top + 1, knob + 1, roll - 2, pal("ink"))
			_rect(i, x + 1, top + 2, knob - 1, roll - 4, pal("wood"))
			_rect(i, x + 1, top + 2, knob - 1, 1, pal("wood_hi"))
	_rect(i, side + 1, roll, lw - side * 2 - 2, 1, pal("parch_lo"))   # the shade under the upper roll
	return _keep(k, _tex(i))


## A window's scroll, `roll` logical pixels to a roll (thin on a small window): the sheet with the fibres of a panel, a brown and an ink
## edge, and at either end a rounded roll with a turned wooden knob and a gold band. Drawn as a nine patch (`window_box`), so one picture
## serves a window of any size.
static func window_tex(roll: int) -> ImageTexture:
	var k := _key("window", str(roll))
	if _memo.has(k):
		return _memo[k]
	var p := piece("window")
	var knob := window_knob(roll)
	var side := knob + 1
	var tile := int(p["tile"])
	var lw := 2 * (side + int(p["edge"])) + tile
	var lh := 2 * (roll + 1) + tile
	var i := _img(lw, lh, Color(0, 0, 0, 0))
	_rect(i, side, 1, lw - side * 2, lh - 2, pal("ink"))
	_rect(i, side + 1, 1, lw - side * 2 - 2, lh - 2, pal("brown"))
	_rect(i, side + 2, 1, lw - side * 2 - 4, lh - 2, pal("parch"))
	var r := CosmeticRng.keyed("skin_window")
	var rate := float(p["speck"])
	var grain := _grain(float(p["speck_strength"]))
	for y in tile:
		for x in range(side + 2, lw - side - 2):
			var q := r.randf()
			if q < rate:
				i.set_pixel(x, roll + 1 + y, grain[0])
			elif q < rate * 2.0:
				i.set_pixel(x, roll + 1 + y, grain[1])
	_rect(i, side + 1, roll, lw - side * 2 - 2, 1, pal("brown"))   # the shade the upper roll throws on the sheet
	for top in [0, lh - roll]:
		_rect(i, knob, top, lw - knob * 2, roll, pal("ink"))
		for y in range(1, roll - 1):   # a cylinder lit from above: bright, plain, shaded, dark
			var at := float(y) / float(maxi(1, roll - 1))
			var c := pal("parch_hi") if at < 0.35 else (pal("parch") if at < 0.6 else pal("parch_lo"))
			if roll >= 7 and y == roll - 2:
				c = pal("brown")
			_rect(i, knob + 1, top + y, lw - knob * 2 - 2, 1, c)
		for x in [0, lw - knob - 1]:   # the knobs, a pixel shorter than the roll at either edge
			var h := maxi(3, roll - 2)
			_rect(i, x, top + 1, knob + 1, h, pal("ink"))
			if h > 2:
				_rect(i, x + 1, top + 2, knob - 1, h - 2, pal("wood"))
				_rect(i, x + 1, top + 2, knob - 1, 1, pal("wood_hi"))
				if h > 4:
					_rect(i, x + 1, top + h - 1, knob - 1, 1, pal("wood_lo"))
		for x in [knob + 1, lw - knob - 2]:   # a gold band where the paper meets the knob
			_rect(i, x, top + 1, 1, maxi(1, roll - 2), pal("gold"))
	return _keep(k, _tex(i))


## How far a window's knobs stand out past its sheet, in logical pixels, for rolls of `roll`.
static func window_knob(roll: int) -> int:
	return clampi(roll - int(piece("window")["knob_less"]), 2, int(piece("window")["knob_max"]))


## A small ink badge for light text (a key, the gold in the header): ink with a wooden line inside it, a gold one when lit.
static func badge_tex(w: int, h: int, lit: bool = false) -> ImageTexture:
	var k := _key("badge", "%d,%d,%s" % [w, h, lit])
	if _memo.has(k):
		return _memo[k]
	var m := int(piece("badge")["margin"])
	var lw := maxi(_logical(w), 2 * m + 1)
	var lh := maxi(_logical(h), 2 * m + 1)
	var i := _img(lw, lh, pal("ink"))
	_ring(i, 1, pal("gold_dk") if lit else pal("wood_hi"))
	return _keep(k, _tex(i))


## The button family (one piece, `button`, in two faces; docs/ART_DIRECTION.md): a key with a lit top and left, a shaded bottom and
## right, an ink outline and a stud in each corner. `face` "parch" is a parchment key for a button on parchment; "wood" is a wooden
## plank for a button on wood or the night sky. `state`: "normal"; "hover" (a gold frame); "pressed" (sunk and shaded, in the gold
## frame); "disabled" (flat and dull, no studs on parchment); "on" (chosen: crimson inside the gold frame).
static func button_tex(w: int, h: int, state: String, face: String = "parch") -> ImageTexture:
	var k := _key("button", "%s,%s,%d,%d" % [face, state, w, h])
	if _memo.has(k):
		return _memo[k]
	var p := piece("button")
	var m := int(p["margin"])
	var lw := maxi(_logical(w), 2 * m + 2)
	var lh := maxi(_logical(h), 2 * m + 2)
	var wood := face == "wood"
	var fill := pal("wood") if wood else pal("parch_hi")
	var lit := pal("wood_hi") if wood else pal("parch_hi")
	var shade := pal("wood_lo") if wood else pal("parch_lo")
	var stud := pal("gold")
	var stud_lo := pal("gold_dk")
	var outline := pal("ink")
	var frame := false
	match state:
		"hover":
			frame = true
			if wood:
				fill = pal("wood_hi")
				lit = pal("wood_hi").lightened(0.15)
			stud = pal("gold_hi")
		"pressed":
			frame = true
			fill = pal("wood_lo") if wood else pal("parch_lo")
			lit = fill if wood else pal("parch_lo")
			shade = pal("wood_lo").darkened(0.3) if wood else pal("parch_hi")
		"disabled":
			fill = pal("wood_lo") if wood else pal("parch")
			lit = fill
			shade = fill
			stud = pal("wood_hi")
			stud_lo = pal("wood_hi")
			if not wood:
				outline = pal("brown")
		"on":
			frame = true
			fill = pal("crimson")
			lit = pal("crimson_hi")
			shade = pal("crimson_dk")
	var i := _img(lw, lh, fill)
	_rect(i, 1, 1, lw - 2, 1, lit)
	_rect(i, 1, 1, 1, lh - 2, lit)
	_rect(i, 1, lh - 2, lw - 2, 1, shade)
	_rect(i, lw - 2, 1, 1, lh - 2, shade)
	_ring(i, 0, outline)
	if frame:
		_ring(i, 1, pal("gold"))
		_ring(i, 2, pal("gold_dk"))
	if not (state == "disabled" and not wood):
		var fs: Dictionary = p["faces"][face if p["faces"].has(face) else "parch"]
		var st := int(fs["stud"])
		var at := int(fs["stud_at"])
		for pt in [Vector2i(at, at), Vector2i(lw - at - st, at), Vector2i(at, lh - at - st), Vector2i(lw - at - st, lh - at - st)]:
			_rect(i, pt.x, pt.y, st, st, stud)
			if st > 1:
				i.set_pixel(pt.x + st - 1, pt.y + st - 1, stud_lo)
	return _keep(k, _tex(i))


## The ring a button shows while the keyboard or a pad is on it: gold, two pixels thick, nothing inside, over an ink line.
static func button_focus_tex(w: int, h: int) -> ImageTexture:
	var k := _key("focus", "%d,%d" % [w, h])
	if _memo.has(k):
		return _memo[k]
	var m := int(piece("button")["focus"]["margin"])
	var lw := maxi(_logical(w), 2 * m + 1)
	var lh := maxi(_logical(h), 2 * m + 1)
	var i := _img(lw, lh, Color(0, 0, 0, 0))
	_ring(i, 0, pal("ink"))
	_ring(i, 1, pal("gold_hi"))
	_ring(i, 2, pal("gold_hi"))
	return _keep(k, _tex(i))


## A wooden tab: ink outline, planks, a lit top edge. `state`: "normal", "hover" or "on" (the open one: lighter wood, a gold frame);
## "disabled" looks as "normal". ("off" is an older name for "normal".)
static func tab_tex(w: int, h: int, state: String) -> ImageTexture:
	var st := "normal" if state in ["off", "disabled"] else state
	var k := _key("tab", "%d,%d,%s" % [w, h, st])
	if _memo.has(k):
		return _memo[k]
	var m := int(piece("tab")["margin"])
	var lw := maxi(_logical(w), 2 * m + 1)
	var lh := maxi(_logical(h), 2 * m + 1)
	var i := _img(lw, lh, pal("wood") if st == "normal" else pal("wood_hi"))
	_rect(i, 1, 1, lw - 2, 1, pal("wood_hi") if st == "normal" else pal("gold_hi"))
	_rect(i, 1, lh - 2, lw - 2, 1, pal("wood_lo"))
	if st == "on":
		_ring(i, 1, pal("gold"))
		_rect(i, 2, 2, lw - 4, 1, pal("gold_hi"))
	_ring(i, 0, pal("ink"))
	return _keep(k, _tex(i))


## A one-colour 8 by 8 picture from rows of "#" and ".", white so it can be tinted when drawn.
static func icon_tex(name: String) -> ImageTexture:
	var k := "icon|" + name
	if _memo.has(k):
		return _memo[k]
	var rows: Array = data()["icons"][name]
	var i := _img(8, 8, Color(0, 0, 0, 0))
	for y in mini(rows.size(), 8):
		for x in mini(str(rows[y]).length(), 8):
			if str(rows[y])[x] == "#":
				i.set_pixel(x, y, Color.WHITE)
	return _keep(k, ImageTexture.create_from_image(i))


# ---------------------------------------------------------------- styleboxes (nine patches of the textures above, tiled, never stretched)

static func _nine(kind: String, tex: ImageTexture, margin: int, content: Array, extra: String = "") -> StyleBoxTexture:
	var k := _key("box_" + kind, extra)
	if _memo.has(k):
		return _memo[k]
	var s := pixel()
	var sb := StyleBoxTexture.new()
	sb.texture = tex
	sb.set_texture_margin_all(margin * s)
	sb.axis_stretch_horizontal = StyleBoxTexture.AXIS_STRETCH_MODE_TILE
	sb.axis_stretch_vertical = StyleBoxTexture.AXIS_STRETCH_MODE_TILE
	sb.content_margin_left = float(content[0] * s)
	sb.content_margin_right = float(content[0] * s)
	sb.content_margin_top = float(content[1] * s)
	sb.content_margin_bottom = float(content[1] * s)
	return _keep(k, sb)


static func panel_box() -> StyleBoxTexture:
	var p := piece("panel")
	var b: Array = p["base"]
	return _nine("panel", panel_tex(int(b[0]) * pixel(), int(b[1]) * pixel()), int(p["margin"]), [p["content"], p["content"]])


## A card on a sheet of parchment (a chronicle section, an heir of the family tree): the panel without its corner studs, which would lie
## under the words of so small a box.
static func card_box() -> StyleBoxTexture:
	var p := piece("panel")
	var b: Array = p["base"]
	return _nine("panel", panel_tex(int(b[0]) * pixel(), int(b[1]) * pixel(), false), int(p["margin"]), [p["content"], p["content"]], "card")


static func frame_box() -> StyleBoxTexture:
	var p := piece("frame")
	var b: Array = p["base"]
	return _nine("frame", frame_tex(int(b[0]) * pixel(), int(b[1]) * pixel()), int(p["margin"]), [p["content"], p["content"]])


static func ribbon_box() -> StyleBoxTexture:
	var p := piece("ribbon")
	var b: Array = p["base"]
	return _nine("ribbon", ribbon_tex(int(b[0]) * pixel(), int(b[1]) * pixel()), int(p["margin"]), p["content"])


static func inset_box(lit: bool = false) -> StyleBoxTexture:
	var p := piece("inset")
	var b: Array = p["base"]
	return _nine("inset", inset_tex(int(b[0]) * pixel(), int(b[1]) * pixel(), lit), int(p["margin"]), [p["content"], p["content"]], str(lit))


static func plate_box(lit: bool = false) -> StyleBoxTexture:
	var p := piece("plate")
	var b: Array = p["base"]
	return _nine("plate", plate_tex(int(b[0]) * pixel(), int(b[1]) * pixel(), lit), int(p["margin"]), p["content"], str(lit))


static func scroll_box() -> StyleBoxTexture:
	var p := piece("scroll")
	var b: Array = p["base"]
	return _nine("scroll", scroll_tex(int(b[0]) * pixel(), int(b[1]) * pixel()), int(p["margin"]), p["content"])


## The scroll of a whole window as a nine patch. `reach`: how far (UI units) its rolls and knobs may be drawn outside the panel it is put
## on, into the gap round it; `inner`: the panel's content margins. The rolls are as thick as the two leave room for (`roll_min` to
## `roll_max`), so a window gains the scroll without its contents losing room. With no reach (a menu in a scrolling list, which would cut
## it off) the content margins grow to clear the rolls. `ghost` is the same shape in shadow.
static func window_box(reach: Vector2, inner: Vector2, ghost: bool = false) -> StyleBoxTexture:
	var k := _key("box_window", "%s,%s,%s" % [reach, inner, ghost])
	if _memo.has(k):
		return _memo[k]
	var p := piece("window")
	var s := pixel()
	var roll := clampi(int((reach.y + inner.y - 2.0) / float(s)), int(p["roll_min"]), int(p["roll_max"]))
	var side := window_knob(roll) + 1 + int(p["edge"])
	var sb := StyleBoxTexture.new()
	sb.texture = window_tex(roll)
	sb.texture_margin_left = side * s
	sb.texture_margin_right = side * s
	sb.texture_margin_top = (roll + 1) * s
	sb.texture_margin_bottom = (roll + 1) * s
	sb.axis_stretch_horizontal = StyleBoxTexture.AXIS_STRETCH_MODE_TILE
	sb.axis_stretch_vertical = StyleBoxTexture.AXIS_STRETCH_MODE_TILE
	var out := Vector2(minf(reach.x, float(side * s)), minf(reach.y, float(roll * s)))
	sb.expand_margin_left = out.x
	sb.expand_margin_right = out.x
	sb.expand_margin_top = out.y
	sb.expand_margin_bottom = out.y
	var clear := Vector2(float(side * s) - out.x + 2.0, float(roll * s) - out.y + 2.0)   # the words clear the edge and the rolls
	sb.content_margin_left = maxf(inner.x, clear.x)
	sb.content_margin_right = maxf(inner.x, clear.x)
	sb.content_margin_top = maxf(inner.y, clear.y)
	sb.content_margin_bottom = maxf(inner.y, clear.y)
	if ghost:
		sb.modulate_color = Color(0, 0, 0, float(data()["shadow"]["alpha"]))
	return _keep(k, sb)


static func badge_box(lit: bool = false) -> StyleBoxTexture:
	var p := piece("badge")
	var b: Array = p["base"]
	return _nine("badge", badge_tex(int(b[0]) * pixel(), int(b[1]) * pixel(), lit), int(p["margin"]), p["content"], str(lit))


## The header's wooden strip: a row of planks `h` tall, tiled across (a tile holds `header_tile` planks, so the seams stay even).
static func header_strip(h: float) -> TextureRect:
	var r := TextureRect.new()
	r.texture = header_tex(int(piece("header")["plank"]) * int(hud("header_tile")) * pixel(), int(h))
	r.stretch_mode = TextureRect.STRETCH_TILE
	r.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	r.offset_bottom = h
	r.set_meta("skin_done", true)
	return r


## A popup menu (the thing menu) as a parchment sheet whose pointed-at choice is a lit plate.
static func dress_popup(m: PopupMenu) -> void:
	m.add_theme_stylebox_override("panel", panel_box())
	m.add_theme_stylebox_override("hover", plate_box(true))
	var sep := StyleBoxFlat.new()
	sep.bg_color = pal("brown")
	sep.content_margin_top = 1.0
	sep.content_margin_bottom = 1.0
	m.add_theme_stylebox_override("separator", sep)
	m.add_theme_color_override("font_color", pal("ink"))
	m.add_theme_color_override("font_hover_color", pal("ink"))
	m.add_theme_color_override("font_disabled_color", pal("crimson_dk"))
	m.add_theme_color_override("font_separator_color", pal("ink"))
	m.add_theme_constant_override("v_separation", 8)
	m.add_theme_constant_override("outline_size", 0)


## A button's picture as a nine patch: `state` as in `button_tex`, `face` "parch" (the default) or "wood".
static func button_box(state: String, face: String = "parch") -> StyleBoxTexture:
	var p := piece("button")
	var b: Array = p["base"]
	return _nine("button", button_tex(int(b[0]) * pixel(), int(b[1]) * pixel(), state, face), int(p["margin"]), p["content"], face + "," + state)


static func tab_box(state: String) -> StyleBoxTexture:
	var p := piece("tab")
	var b: Array = p["base"]
	var st := "normal" if state in ["off", "disabled"] else state
	return _nine("tab", tab_tex(int(b[0]) * pixel(), int(b[1]) * pixel(), st), int(p["margin"]), p["content"], st)


## The ring the keyboard's or a pad's focus draws round a button of either face: gold over ink, never only a colour change.
static func button_focus() -> StyleBoxTexture:
	var p: Dictionary = piece("button")["focus"]
	var b: Array = p["base"]
	var sb := _nine("focus", button_focus_tex(int(b[0]) * pixel(), int(b[1]) * pixel()), int(p["margin"]), [0, 0])
	if sb.draw_center:   # (new: setting a shared box again would lay out every button that wears it)
		sb.draw_center = false
		sb.set_expand_margin_all(float(int(p["expand"]) * pixel()))
	return sb


## The colour of a button's text: `face` "parch" or "wood", `state` as in `button_tex` (from the data's `button.text`).
static func button_text(face: String, state: String) -> Color:
	return pal(str(piece("button")["text"][face][state][0]))


## The colour of a tab's text: "normal", "hover", "on" or "disabled".
static func tab_text(state: String) -> Color:
	return pal(str(piece("tab")["text"]["normal" if state == "off" else state][0]))


## The face of a pane: parchment, or wood.
static func face_box(face: String) -> StyleBoxTexture:
	return frame_box() if face == "wood" else panel_box()


# ---------------------------------------------------------------- dressing controls

## A label's text drawn light over an ink outline (on a bar or a slot).
static func outline(c: Control, size: int = 3) -> void:
	c.add_theme_color_override("font_outline_color", pal("ink"))
	c.add_theme_constant_override("outline_size", size)


## The title in a ribbon.
static func dress_title(l: Label) -> void:
	var t: Dictionary = data()["title"]
	l.add_theme_font_size_override("font_size", int(t["size"]))
	l.add_theme_color_override("font_color", pal(str(t["text"])))
	l.add_theme_color_override("font_outline_color", pal(str(t["outline"])))
	l.add_theme_constant_override("outline_size", int(t["outline_size"]))
	dress_font(l, "title", int(t["size"]))
	l.set_meta("skin_done", true)


## A button as a slot: dark inside, gold when pointed at (`face` "slot", the default: what a kit button under a pane becomes), or
## a key of the button family: `face` "parch" (a parchment key, ink text) or "wood" (a wooden plank, light text). The family's keys
## show gold when pointed at, crimson when chosen (the meta `skin_on`; see `mark_on`), and a gold ring while focused. A text colour a
## wood button already carries is read as the kit's light-on-dark one and put on wood. The tests and `ui/play/skin_screen.gd`,
## `battle_skin.gd` and `panel_skin.gd` call this.
static func dress_button(b: Button, face: String = "slot") -> void:
	b.begin_bulk_theme_override()   # one change of theme, not sixteen: each would lay the button out again
	_dress_button(b, face)
	b.end_bulk_theme_override()


static func _dress_button(b: Button, face: String) -> void:
	if face != "parch" and face != "wood":
		b.add_theme_stylebox_override("normal", inset_box(false))
		b.add_theme_stylebox_override("hover", inset_box(true))
		b.add_theme_stylebox_override("pressed", inset_box(true))
		b.add_theme_stylebox_override("disabled", inset_box(false))
		b.add_theme_color_override("font_color", pal("parch_hi"))
		b.add_theme_color_override("font_hover_color", pal("gold_hi"))
		b.add_theme_color_override("font_pressed_color", pal("gold_hi"))
		b.add_theme_color_override("font_disabled_color", pal("slot_dim"))   # (quiet but readable on the slot)
		dress_font(b, "button")
		b.set_meta("skin_done", true)
		return
	var on := bool(b.get_meta("skin_on", false))
	b.set_meta("skin_button_face", face)
	b.add_theme_stylebox_override("normal", button_box("on" if on else "normal", face))
	b.add_theme_stylebox_override("hover", button_box("on" if on else "hover", face))
	b.add_theme_stylebox_override("pressed", button_box("pressed", face))
	b.add_theme_stylebox_override("hover_pressed", button_box("pressed", face))
	b.add_theme_stylebox_override("disabled", button_box("disabled", face))
	b.add_theme_stylebox_override("focus", button_focus())
	var base := button_text(face, "on" if on else "normal")
	if face == "wood" and not on and not b.has_meta("skin_font") and b.has_theme_color_override("font_color"):
		base = on_face(b.get_theme_color("font_color"), "wood")
	b.set_meta("skin_font", true)
	var hover := button_text(face, "on" if on else "hover")
	b.add_theme_color_override("font_color", base)
	b.add_theme_color_override("font_hover_color", hover)
	b.add_theme_color_override("font_focus_color", hover)
	b.add_theme_color_override("font_pressed_color", button_text(face, "pressed"))
	b.add_theme_color_override("font_hover_pressed_color", button_text(face, "pressed"))
	b.add_theme_color_override("font_disabled_color", button_text(face, "disabled"))
	dress_font(b, "button")
	b.set_meta("skin_done", true)
	b.set_meta("skin_screen_done", true)


## The shadow that falls down and to the right of a pane, behind its face.
static func shadow(host: Control) -> Panel:
	var s := Panel.new()   # (not a ColorRect: a ColorRect child of a pane means the whole window is dimmed)
	var o: Array = data()["shadow"]["offset"]
	var flat := StyleBoxFlat.new()
	flat.bg_color = Color(0, 0, 0, float(data()["shadow"]["alpha"]))
	s.add_theme_stylebox_override("panel", flat)
	s.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	s.offset_left = float(o[0])
	s.offset_top = float(o[1])
	s.offset_right = float(o[0])
	s.offset_bottom = float(o[1])
	s.mouse_filter = Control.MOUSE_FILTER_IGNORE
	s.set_meta("skin_done", true)
	return s


## The box between `n` and `host` whose face its words lie on: "slot" for an inset row, "own" for a box that chose its own colours (a dark
## picture frame, a button, a coloured card), "" for none (the window's own face).
static func box_of(n: Node, host: Node) -> String:
	var p := n.get_parent()
	while p != null and p != host:
		if p is BaseButton:
			return "own"
		if p.has_meta("skin_face"):
			return ""
		if p is PanelContainer and p.has_theme_stylebox_override("panel"):
			var sb: StyleBox = p.get_theme_stylebox("panel")
			if sb is StyleBoxTexture:
				return "slot" if p.has_meta("skin_slot") else "own"
			if sb is StyleBoxFlat and (sb as StyleBoxFlat).bg_color.a > 0.3 and luminance((sb as StyleBoxFlat).bg_color) < 0.2:
				return "own"
		p = p.get_parent()
	return ""


## Whether `n` sits in a box with a face of its own between it and `host`.
static func in_dark_box(n: Node, host: Node) -> bool:
	return box_of(n, host) != ""


## Keeps a label's colour readable on `face`, now and whenever the panel sets another one.
static func _keep_read(n: Control, key: String, face: String) -> void:
	if not n.has_theme_color_override(key):
		return
	var c := n.get_theme_color(key)
	var want := on_face(c, face)
	if not want.is_equal_approx(c):
		n.add_theme_color_override(key, want)


## Makes one control read on the pane's face: labels get the colours of the skin, a kit button becomes a slot (in a scroll window a
## parchment key), a kit panel an inset slot; in a scroll window also text boxes, dropdowns, tick boxes and rules.
static func dress(n: Node, host: Control, face: String) -> void:
	if n is Label or n is RichTextLabel:
		smooth(n)
	if not (n is Control) or n.has_meta("skin_done"):
		return
	if (n as Control).theme_type_variation == &"TooltipLabel":   # (a tooltip is a child of what it tells of, but lies on its own scroll: Kit.tooltip_theme)
		return
	if n is Label or n is RichTextLabel:
		n.set_meta("skin_done", true)
		var on := box_of(n, host)
		if on == "own":
			return
		if on == "slot":
			face = "slot"
		var key := "font_color" if n is Label else "default_color"
		n.begin_bulk_theme_override()
		if not n.has_theme_color_override(key):
			n.add_theme_color_override(key, pal({"parch": "ink", "slot": "parch_hi"}.get(face, "wood_text")))
		_keep_read(n, key, face)
		n.theme_changed.connect(func(): _keep_read(n, key, face))   # (a colour the panel gives it later is put on the face too)
		if face == "wood" and n is Label:
			outline(n)
		if n is Label:
			dress_heading(n)
		n.end_bulk_theme_override()
		if n is RichTextLabel:   # BBCode colours in its text are made to read too, whenever the text is set
			(n as RichTextLabel).draw.connect(func(): _retint_bb.call_deferred(n, face))
	elif n is PanelContainer and n.has_meta("kit_panel") and not n.has_meta("skin_face") and face == "parch":
		_dress_box(n)
	elif n is Button and n.has_meta("tap_base") and not n.has_meta("skin_keep"):
		dress_button(n, "parch" if host.has_meta(SCROLL_META) else "slot")
	elif host.has_meta(SCROLL_META) or face == "parch":
		if n is CheckBox or n is CheckButton:
			for k in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
				n.add_theme_color_override(k, pal("ink"))
			n.add_theme_color_override("font_disabled_color", pal("ink_dim"))
			n.set_meta("skin_done", true)
		elif n is OptionButton:
			dress_button(n, "parch")
			dress_popup((n as OptionButton).get_popup())
		elif n is LineEdit:
			dress_field(n)
			n.set_meta("skin_done", true)
		elif n is HSeparator:
			n.add_theme_stylebox_override("separator", rule_box())


## A dark kit panel under a pane or a scroll window: an inset slot with the kit's margins, so its light words keep a dark box to lie on.
static func _dress_box(p: PanelContainer) -> void:
	var sb: StyleBox = p.get_theme_stylebox("panel")
	if not (sb is StyleBoxFlat) or luminance((sb as StyleBoxFlat).bg_color) >= 0.2:
		return
	p.add_theme_stylebox_override("panel", slot_box(sb))
	p.set_meta("skin_slot", true)
	p.set_meta("skin_done", true)


## An inset slot with the content margins of `like`, at least clear of the slot's edge.
static func slot_box(like: StyleBox) -> StyleBoxTexture:
	var out: StyleBoxTexture = inset_box(false).duplicate()
	var least := float(2 * pixel() + 2)
	for side in ["left", "right", "top", "bottom"]:
		out.set("content_margin_" + side, maxf(float(like.get("content_margin_" + side)), least))
	return out


## The `[color=#rrggbb]` tags in a rich label's text, put on the pane's face. Only text not yet seen is looked at, and a colour already
## made to read is left, so this settles after one pass.
static func _retint_bb(n: RichTextLabel, face: String) -> void:
	if not is_instance_valid(n) or n.text == str(n.get_meta("skin_bb", "")):
		return
	var re := RegEx.new()
	re.compile("\\[color=#([0-9a-fA-F]{6})\\]")
	var out := ""
	var at := 0
	for m in re.search_all(n.text):
		out += n.text.substr(at, m.get_start() - at) + "[color=#%s]" % on_face(Color("#" + m.get_string(1)), face).to_html(false)
		at = m.get_end()
	out += n.text.substr(at)
	n.set_meta("skin_bb", out)
	if out != n.text:
		n.text = out


## Dresses everything that is added under a pane, as it is added (panels build and rebuild their contents after the pane is made),
## and what is there already. Stops when the pane leaves the tree.
static func watch(host: Control, face: String) -> void:
	var tree := host.get_tree()
	if tree == null:
		return
	var cb := func(n: Node):
		if host.is_ancestor_of(n):
			dress(n, host, face)
	tree.node_added.connect(cb)
	host.tree_exiting.connect(func():
		if tree.node_added.is_connected(cb):
			tree.node_added.disconnect(cb))
	var todo: Array = host.get_children()
	while not todo.is_empty():
		var n: Node = todo.pop_back()
		dress(n, host, face)
		todo.append_array(n.get_children())


## Makes a ProgressBar draw as a segmented bar of the skin: the bar keeps its value and range, the skin draws over it.
static func dress_bar(pb: ProgressBar, kind: String) -> void:
	pb.add_theme_stylebox_override("background", StyleBoxEmpty.new())
	pb.add_theme_stylebox_override("fill", StyleBoxEmpty.new())
	pb.custom_minimum_size.y = float(int(piece("bar")["height"]) * pixel())
	var v: Control = load("res://ui/play/skin_bar.gd").new()   # loaded, not preloaded: the bar script preloads this one
	v.pb = pb
	v.kind = kind
	pb.add_child(v)
	pb.value_changed.connect(func(_x): v.queue_redraw())
	pb.set_meta("skin_bar", v)


## A slim segmented bar for a plate (no picture, no words): the bar keeps its value and range, the skin draws over it at its own size.
static func dress_thin_bar(pb: ProgressBar, kind: String) -> void:
	pb.add_theme_stylebox_override("background", StyleBoxEmpty.new())
	pb.add_theme_stylebox_override("fill", StyleBoxEmpty.new())
	var v: Control = load("res://ui/play/skin_bar.gd").new()
	v.pb = pb
	v.kind = kind
	v.thin = true
	pb.add_child(v)
	pb.value_changed.connect(func(_x): v.queue_redraw())
	pb.changed.connect(func(): v.queue_redraw())
	pb.set_meta("skin_bar", v)


## Sets the words a skinned bar shows over its fill, and the kind of fill ("load_bad" for a burdened pack).
static func bar_text(pb: ProgressBar, text: String, kind: String = "") -> void:
	if not pb.has_meta("skin_bar"):   # (get_meta with a null default still errors in Godot 4 when the key is missing)
		return
	var v: Variant = pb.get_meta("skin_bar")
	if v == null or not is_instance_valid(v):
		return
	v.text = text
	if kind != "":
		v.kind = kind
	v.queue_redraw()


## The walk stick of a touch screen, drawn on `c`: a wooden ring round a wash of parchment and a parchment knob with an ink rim at `knob`, faint
## at rest and plainer while a thumb steers (docs/MOBILE.md). See-through both ways, so the ground under it is not hidden.
static func draw_stick(c: CanvasItem, middle: Vector2, knob: Vector2, radius: float, held: bool) -> void:
	var a := hud("stick_held_alpha" if held else "stick_rest_alpha")
	var px := 2.0   # (a ring in the world, not a piece of a panel: as thick whatever the text size)
	c.draw_circle(middle, radius, Color(pal("parch"), a * 0.25))
	for ring in [[radius, "ink", px * 3.0], [radius, "wood_hi", px]]:   # wood between two ink lines, so it shows over grass, snow and water alike
		c.draw_arc(middle, ring[0], 0.0, TAU, 48, Color(pal(ring[1]), a), ring[2])
	var r := radius * 0.35
	c.draw_circle(knob, r, Color(pal("ink"), a))
	c.draw_circle(knob, r - px, Color(pal("gold") if held else pal("parch"), a))
	c.draw_arc(knob, r * 0.6, 0.0, TAU, 32, Color(pal("brown"), a), px)


# ---------------------------------------------------------------- the full-screen text screens (ui/play/skin_screen.gd)

static func screens() -> Dictionary:
	return data().get("screens", {})


## Whether a full-screen text screen (title, life, succession, ending, menu, controls) wears the skin: on every device and window size
## (it was made to fit a phone), unless the data switches it off. `host` only says there is a screen.
static func screen_active(host: Node) -> bool:
	return host != null and not data().is_empty() and not GameData.mobile.is_empty() and bool(screens().get("enabled", false))   # (the text scale reads the mobile data)


static func night(key: String) -> Color:
	return Color(str(screens()["night"][variant()][key]))


## A text field: light parchment inside, a dark edge top and left, a shaded one bottom and right.
static func field_tex(w: int, h: int) -> ImageTexture:
	var k := _key("field", "%d,%d" % [w, h])
	if _memo.has(k):
		return _memo[k]
	var m := int(screens()["field"]["margin"])
	var lw := maxi(_logical(w), 2 * m + 1)
	var lh := maxi(_logical(h), 2 * m + 1)
	var i := _img(lw, lh, pal("parch_hi"))
	_ring(i, 0, pal("ink"))
	_rect(i, 1, 1, lw - 2, 1, pal("brown"))
	_rect(i, 1, 1, 1, lh - 2, pal("brown"))
	_rect(i, 1, lh - 2, lw - 2, 1, pal("parch_lo"))
	_rect(i, lw - 2, 1, 1, lh - 2, pal("parch_lo"))
	return _keep(k, _tex(i))


## The dark well a journal reads in: an inset like the slot's, but deeper, so coloured news reads on it.
static func well_tex(w: int, h: int) -> ImageTexture:
	var k := _key("well", "%d,%d" % [w, h])
	if _memo.has(k):
		return _memo[k]
	var m := int(piece("inset")["margin"])
	var lw := maxi(_logical(w), 2 * m + 1)
	var lh := maxi(_logical(h), 2 * m + 1)
	var i := _img(lw, lh, night("well"))
	_rect(i, 0, 0, lw, 1, pal("ink"))
	_rect(i, 0, 0, 1, lh, pal("ink"))
	_rect(i, 0, lh - 1, lw, 1, pal("slot_lo"))
	_rect(i, lw - 1, 0, 1, lh, pal("slot_lo"))
	_rect(i, 1, lh - 2, lw - 2, 1, pal("brown"))
	_rect(i, lw - 2, 1, 1, lh - 2, pal("brown"))
	return _keep(k, _tex(i))


## The night sky: bands of colour from the top to the bottom (stretched over the screen, so each band is a wide stripe).
static func sky_tex() -> ImageTexture:
	var k := _key("sky", "")
	if _memo.has(k):
		return _memo[k]
	var n := int(screens()["sky"]["bands"])
	var i := _img(4, n, night("top"))
	for y in n:
		_rect(i, 0, y, 4, 1, night("top").lerp(night("bottom"), float(y) / float(maxi(1, n - 1))))
	return _keep(k, ImageTexture.create_from_image(i))


## A tile of stars (drawn tiled over the sky): single pixels and a few small crosses.
static func stars_tex() -> ImageTexture:
	var k := _key("stars", "")
	if _memo.has(k):
		return _memo[k]
	var sp: Dictionary = screens()["sky"]
	var t: Array = sp["tile"]
	var i := _img(int(t[0]), int(t[1]), Color(0, 0, 0, 0))
	var r := CosmeticRng.keyed("skin_stars")
	for n in int(sp["stars"]):
		var x := 2 + r.randi() % (int(t[0]) - 4)
		var y := 2 + r.randi() % (int(t[1]) - 4)
		if n % 4 == 0:
			i.set_pixel(x, y, night("star"))
			for o in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				i.set_pixel(x + o.x, y + o.y, night("star_dim"))
		else:
			i.set_pixel(x, y, night("star") if n % 2 == 0 else night("star_dim"))
	return _keep(k, _tex(i))


## A strip of hills along the bottom that tiles sideways: heights are sums of waves whose periods divide the tile.
static func hills_tex() -> ImageTexture:
	var k := _key("hills", "")
	if _memo.has(k):
		return _memo[k]
	var sp: Dictionary = screens()["sky"]
	var w := int(sp["hill_tile"])
	var h := int(sp["hill_height"])
	var i := _img(w, h, Color(0, 0, 0, 0))
	for x in w:
		var a := TAU * float(x) / float(w)
		var top := float(h) * 0.55 - sin(a) * float(h) * 0.22 - sin(a * 3.0 + 1.0) * float(h) * 0.1
		for y in range(maxi(0, int(top)), h):
			i.set_pixel(x, y, night("hill_hi") if y == int(top) else night("hill"))
	return _keep(k, _tex(i))


static func field_box() -> StyleBoxTexture:
	var p: Dictionary = screens()["field"]
	var b: Array = p["base"]
	return _nine("sfield", field_tex(int(b[0]) * pixel(), int(b[1]) * pixel()), int(p["margin"]), p["content"])


static func well_box() -> StyleBoxTexture:
	var p := piece("inset")
	var b: Array = p["base"]
	return _nine("swell", well_tex(int(b[0]) * pixel(), int(b[1]) * pixel()), int(p["margin"]), [p["content"], p["content"]])


## A rule between sections on parchment: a brown line.
static func rule_box() -> StyleBoxLine:
	var k := _key("rule", "")
	if _memo.has(k):
		return _memo[k]
	var l := StyleBoxLine.new()
	l.color = pal("brown")
	l.thickness = pixel()
	return _keep(k, l)


## Marks a button of the family as chosen (crimson, gold text) or not, on the face it wears (wood if it has none yet). Does nothing
## where the screens are not skinned.
static func mark_on(b: Button, on: bool) -> void:
	if not screen_active(b):
		return
	b.set_meta("skin_on", on)
	dress_button(b, str(b.get_meta("skin_button_face", "wood")))


## A text box of a full-screen screen: light parchment, ink text.
static func dress_field(e: LineEdit) -> void:
	for st in ["normal", "focus", "read_only"]:
		e.add_theme_stylebox_override(st, field_box())
	e.add_theme_color_override("font_color", pal("ink"))
	e.add_theme_color_override("font_placeholder_color", pal("ink_dim"))
	e.add_theme_color_override("caret_color", pal("ink"))
	e.add_theme_color_override("selection_color", pal("gold"))
	e.add_theme_color_override("font_selected_color", pal("ink"))
	e.add_theme_color_override("font_uneditable_color", pal("ink_dim"))
	e.set_meta("skin_screen_done", true)


# ---------------------------------------------------------------- the pixel font (data "font")

const FONT_ROLES := ["title", "bar", "plate", "badge", "button", "tab", "heading", "body"]
const FONT_FACES := ["regular", "bold"]

static var _font_memo := {}


## The "font" block of the data (empty without one).
static func font_block() -> Dictionary:
	var f: Variant = data().get("font", {})
	return f if typeof(f) == TYPE_DICTIONARY else {}


## Whether the pixel font is in use at all: switched on in the data, and not turned off by the Plain font option.
static func font_on() -> bool:
	return bool(font_block().get("enabled", false)) and not option("plain_font")


## One of the font files ("regular" or "bold"), loaded once; null when the data names none or the file is missing.
static func font_file(face: String) -> Font:
	if _font_memo.has(face):
		return _font_memo[face]
	var path := str(font_block().get(face, ""))
	var f: Font = null
	if path != "" and ResourceLoader.exists(path):
		var r: Variant = load(path)
		if r is FontFile:
			f = r
			# square pixels whatever the import settings (the .import files are not kept in the repository)
			(f as FontFile).antialiasing = TextServer.FONT_ANTIALIASING_NONE
			(f as FontFile).hinting = TextServer.HINTING_NONE
			(f as FontFile).subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_DISABLED
		elif r is Font:
			f = r
	_font_memo[face] = f
	return f


static func font_role(role: String) -> Dictionary:
	var r: Variant = font_block().get("roles", {}).get(role, {})
	return r if typeof(r) == TYPE_DICTIONARY else {}


## The face a role is drawn in: its own, or the high-contrast one when that palette is on.
static func font_face(role: String) -> String:
	var face := str(font_role(role).get("face", "regular"))
	if option("high_contrast") and str(font_block().get("high_contrast_face", "")) in FONT_FACES:
		face = str(font_block()["high_contrast_face"])
	return face


## Whether a logical size is crisp at a text size (`scale`, the player's by default): one pixel of the font is then a whole number of
## screen pixels.
static func font_crisp(logical: int, scale: float = -1.0) -> bool:
	var sc := UiSettings.get_scale() if scale <= 0.0 else scale
	var n := float(logical) * sc / float(maxi(1, int(font_block().get("native", 8))))
	return logical > 0 and roundf(n) >= 1.0 and absf(n - roundf(n)) < 0.001


## The size the pixel font is drawn at for text that asks for `want` in `role`: the crisp size nearest the want, or 0 where the font is
## not to be used (the Plain font option, a role that keeps the engine's font, a missing file, or no crisp size near enough).
static func font_size_for(role: String, want: int, scale: float = -1.0) -> int:
	var spec := font_role(role)
	if want <= 0 or not font_on() or not bool(spec.get("use", false)) or font_file(font_face(role)) == null:
		return 0
	var sc := UiSettings.get_scale() if scale <= 0.0 else scale
	var fb := font_block()
	var best := 0
	for l in range(maxi(1, ceili(float(want) * float(fb.get("min_ratio", 0.7)))), floori(float(want) * float(fb.get("max_ratio", 1.4))) + 1):
		if not font_crisp(l, sc) or float(l) * sc < float(spec.get("min_px", 0)):
			continue
		var d := absi(l - want)
		var bd := absi(best - want)
		if best == 0 or d < bd or (d == bd and bool(spec.get("round_up", false))):
			best = l
	return best


## The pixel font for a role, or null where the engine's stays (see font_size_for for the size to go with it).
static func font_for(role: String) -> Font:
	return font_file(font_face(role)) if font_on() and bool(font_role(role).get("use", false)) else null


## Font and size for text drawn by hand (draw_string): the pixel font at its crisp size, or `fallback` at `want`.
static func pick(role: String, want: int, fallback: Font) -> Array:
	var s := font_size_for(role, want)
	return [font_for(role), s] if s > 0 else [fallback, want]


## Puts a control's text in the pixel font at the crisp size nearest the one it asks for (`want`; its own font size by default), or
## leaves it in the engine's font (and takes back a pixel font it was given before) where there is none. A button or label whose room
## turns out too narrow for the words in the pixel font (wider than the engine's) goes back to the engine's font (`_refit`). Returns
## whether it is pixel text.
static func dress_font(c: Control, role: String, want: int = 0) -> bool:
	if want <= 0:
		want = c.get_theme_font_size("font_size")
	var text: String = c.get("text") if (c is Button or c is Label) else ""
	var s := font_size_for(role, want)
	if s <= 0 or c.has_meta(PLAIN_META) or (c.has_meta("skin_unfit") and str(c.get_meta("skin_unfit")) == text):
		_take_back(c)
		return false
	if not c.has_meta("skin_pixel_font"):
		c.set_meta("skin_orig_size", c.get_theme_font_size("font_size") if c.has_theme_font_size_override("font_size") else -1)
	c.add_theme_font_override("font", font_for(role))
	c.add_theme_font_size_override("font_size", s)
	c.set_meta("skin_set_size", s)
	var spec := font_role(role)
	if spec.has("outline") and (c is Label or c is Button or c is TabContainer):
		c.add_theme_constant_override("outline_size", int(spec["outline"]))
	c.set_meta("skin_pixel_font", true)
	c.set_meta("skin_role", role)
	if not c.has_meta("skin_refit"):
		c.set_meta("skin_refit", true)
		if c is Button:
			c.resized.connect(func(): _refit.call_deferred(c))
		c.draw.connect(func(): _refit.call_deferred(c))   # (a size or a text set after the layout is looked at when it is first drawn)
	return true


## Gives a control back the engine's font and the size it had.
static func _take_back(c: Control) -> void:
	if not c.has_meta("skin_pixel_font"):
		return
	c.remove_theme_font_override("font")
	var o := int(c.get_meta("skin_orig_size", -1))
	if c.get_theme_font_size("font_size") == int(c.get_meta("skin_set_size", -1)):   # (a size the caller set since stays)
		if o > 0:
			c.add_theme_font_size_override("font_size", o)
		else:
			c.remove_theme_font_size_override("font_size")
	c.remove_meta("skin_pixel_font")


## A control that is clipped in the pixel font (its words are wider than its room) is put back in the engine's font, which is
## narrower. It stays so while its text is the same.
static func _refit(who: Variant) -> void:   # (untyped: a control freed between the call and the end of the frame cannot be passed as one)
	if not is_instance_valid(who):
		return
	var c: Control = who
	if not c.has_meta("skin_pixel_font") or c.size.x <= 1.0:
		return
	if c.get_theme_font_size("font_size") != int(c.get_meta("skin_set_size", -1)):   # a size set since: crisp again
		c.set_meta("skin_orig_size", c.get_theme_font_size("font_size"))   # (the caller's size is what a fallback goes back to)
		dress_font(c, str(c.get_meta("skin_role")))
		return
	if not (c is Button or c is Label):
		return
	if c is Label and (c as Label).get_line_count() > 1:   # it wraps: a paragraph, not a heading
		c.set_meta("skin_unfit", str(c.get("text")))
		_take_back(c)
		return
	var text := str(c.get("text"))
	var room := c.size.x
	if c is Button:
		room -= c.get_theme_stylebox("normal").get_minimum_size().x
		if (c as Button).icon != null:
			room -= (c as Button).icon.get_width() + 4.0
	var f: Font = c.get_theme_font("font")
	if f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, c.get_theme_font_size("font_size")).x > room + 0.5:
		c.set_meta("skin_unfit", text)
		_take_back(c)


## A label that is a heading (large and on one line) in the heading face; body text stays as it is.
static func dress_heading(l: Label) -> void:
	if l.autowrap_mode == TextServer.AUTOWRAP_OFF and l.get_theme_font_size("font_size") >= int(font_block().get("heading_min", 99)):
		dress_font(l, "heading")


# ---------------------------------------------------------------- the check

static func _color_ok(v: Variant) -> bool:
	return typeof(v) == TYPE_STRING and Color.html_is_valid(str(v))


## What is wrong with the skin's data, one line each. With no argument it checks data/ui/skin.json; a dictionary is checked instead
## (the tests use it to break the data).
static func validate(dat: Dictionary = {}) -> Array:
	var d: Dictionary = dat if not dat.is_empty() else data()
	var bad: Array = []
	if d.is_empty():
		return ["skin.json: missing or not an object"]
	for k in ["pixel", "shadow", "faces", "title", "pieces", "hud", "icons", "bars", "variants", "text_maps", "contrast", "font"]:
		if not d.has(k):
			bad.append("skin.json: %s is missing" % k)
	if not bad.is_empty():
		return bad
	if typeof(d["pixel"]) not in [TYPE_INT, TYPE_FLOAT] or float(d["pixel"]) < 1.0 or float(d["pixel"]) != floorf(float(d["pixel"])):
		bad.append("skin.json: pixel must be a whole number, at least 1")
	var sh: Variant = d["shadow"]
	if typeof(sh) != TYPE_DICTIONARY or typeof(sh.get("offset")) != TYPE_ARRAY or (sh["offset"] as Array).size() != 2 or not (float(sh.get("alpha", -1.0)) >= 0.0 and float(sh.get("alpha", -1.0)) <= 1.0):
		bad.append("skin.json: shadow needs an offset [x, y] and an alpha from 0 to 1")
	for name in PIECES:
		if typeof(d["pieces"]) != TYPE_DICTIONARY or not (d["pieces"] as Dictionary).has(name) or typeof(d["pieces"][name]) != TYPE_DICTIONARY:
			bad.append("skin.json: pieces.%s is missing" % name)
	if not bad.is_empty():
		return bad
	for name in ["panel", "frame", "ribbon", "inset", "plate", "badge", "scroll"]:
		var pc: Dictionary = d["pieces"][name]
		var b: Variant = pc.get("base")
		if typeof(b) != TYPE_ARRAY or (b as Array).size() != 2 or float(b[0]) != floorf(float(b[0])) or float(b[1]) != floorf(float(b[1])):
			bad.append("skin.json: pieces.%s.base must be [width, height] in whole pixels" % name)
		elif float(pc.get("margin", 0)) * 2.0 + 1.0 > minf(float(b[0]), float(b[1])):
			bad.append("skin.json: pieces.%s.margin leaves no middle in its base" % name)
	var sc: Dictionary = d["pieces"]["scroll"]
	if int(sc.get("roll", 0)) < 5 or int(sc.get("knob", 0)) < 2 or int(sc.get("margin", 0)) <= maxi(int(sc.get("roll", 0)), int(sc.get("knob", 0)) + 2):
		bad.append("skin.json: pieces.scroll needs a roll of 5 or more, a knob of 2 or more, and a margin that holds both")
	if typeof(sc.get("content")) != TYPE_ARRAY or (sc["content"] as Array).size() != 2 or int(sc["content"][0]) < int(sc.get("knob", 0)) + 3 or int(sc["content"][1]) <= int(sc.get("roll", 0)):
		bad.append("skin.json: pieces.scroll.content must keep the words inside the sheet and between the rolls")
	var win: Dictionary = d["pieces"]["window"]
	for f in ["tile", "edge", "roll_min", "roll_max", "knob_less", "knob_max", "speck", "speck_strength"]:
		if typeof(win.get(f)) not in [TYPE_INT, TYPE_FLOAT] or float(win.get(f, -1)) < 0.0:
			bad.append("skin.json: pieces.window.%s must be a number, 0 or more" % f)
	if int(win.get("roll_min", 0)) < 4 or int(win.get("roll_max", 0)) < int(win.get("roll_min", 0)) or int(win.get("tile", 0)) < 8 or int(win.get("edge", 0)) < 2 or int(win.get("knob_max", 0)) < 2:
		bad.append("skin.json: pieces.window needs a roll_min of 4 or more, a roll_max no smaller, a tile of 8 or more, an edge and a knob_max of 2 or more")
	for k in d["faces"]:
		if str(d["faces"][k]) not in ["parch", "wood"]:
			bad.append("skin.json: faces.%s must be parch or wood" % k)
	if typeof(d["hud"]) != TYPE_DICTIONARY:
		bad.append("skin.json: hud must be an object")
	else:
		for f in HUD_KEYS:
			if not (d["hud"] as Dictionary).has(f) or typeof(d["hud"][f]) not in [TYPE_INT, TYPE_FLOAT] or float(d["hud"][f]) <= 0.0:
				bad.append("skin.json: hud.%s must be a number above 0" % f)
		if bad.is_empty() and (int(d["hud"]["slot_px"]) % int(d["pixel"]) != 0 or int(d["hud"]["slot_px"]) < 9 * int(d["pixel"])):
			bad.append("skin.json: hud.slot_px must be a whole multiple of the pixel, wide enough for a slot's frame and its picture")
	bad.append_array(_validate_buttons(d))
	for k in ["bar"]:
		for f in ["height", "segment_every", "segment_at", "icon_scale", "text_size"]:
			if not (d["pieces"][k] as Dictionary).has(f) or float(d["pieces"][k][f]) < 1.0:
				bad.append("skin.json: pieces.%s.%s must be at least 1" % [k, f])
	for name in d["icons"]:
		var rows: Variant = d["icons"][name]
		if typeof(rows) != TYPE_ARRAY or (rows as Array).size() != 8:
			bad.append("skin.json: icon %s must be 8 rows" % name)
		else:
			for r in rows:
				if str(r).length() != 8:
					bad.append("skin.json: icon %s has a row that is not 8 wide" % name)
					break
	for name in d["bars"]:
		var spec: Variant = d["bars"][name]
		if typeof(spec) != TYPE_DICTIONARY or not d["icons"].has(str(spec.get("icon", ""))) or str(spec.get("colors", "")) not in TRIPLES:
			bad.append("skin.json: bars.%s needs an icon that exists and colors of hp, mp or carry" % name)
	if not (d["variants"] as Dictionary).has("standard") or not (d["variants"] as Dictionary).has("high_contrast"):
		bad.append("skin.json: variants needs standard and high_contrast")
		return bad
	for vn in d["variants"]:
		var v: Dictionary = d["variants"][vn]
		for k in PALETTE_KEYS:
			if not v.has(k) or not _color_ok(v[k]):
				bad.append("skin.json: %s.%s is missing or not a colour" % [vn, k])
		for k in TRIPLES:
			var t: Variant = v.get(k)
			if typeof(t) != TYPE_ARRAY or (t as Array).size() != 3 or not (t as Array).all(func(c): return _color_ok(c)):
				bad.append("skin.json: %s.%s must be three colours (light, mid, shade)" % [vn, k])
	if not bad.is_empty():
		return bad
	for face in d["text_maps"]:
		for hex in d["text_maps"][face]:
			if not Color.html_is_valid(str(hex)):
				bad.append("skin.json: text_maps.%s key %s is not a colour" % [face, hex])
			for vn in d["variants"]:
				if not (d["variants"][vn] as Dictionary).has(str(d["text_maps"][face][hex])):
					bad.append("skin.json: text_maps.%s.%s names %s, which %s lacks" % [face, hex, d["text_maps"][face][hex], vn])
	for pair in d["contrast"]:
		if typeof(pair) != TYPE_DICTIONARY or not pair.has("fg") or not pair.has("bg") or not pair.has("min") or not pair.has("min_hc"):
			bad.append("skin.json: a contrast pair needs fg, bg, min and min_hc")
			continue
		for vn in d["variants"]:
			var v: Dictionary = d["variants"][vn]
			if not v.has(str(pair["fg"])) or not v.has(str(pair["bg"])):
				bad.append("skin.json: contrast pair %s on %s names a colour %s lacks" % [pair["fg"], pair["bg"], vn])
				continue
			var need := float(pair["min_hc"] if vn == "high_contrast" else pair["min"])
			var got := contrast(Color(str(v[str(pair["fg"])])), Color(str(v[str(pair["bg"])])))
			if got < need:
				bad.append("skin.json: %s on %s (%s) is %.1f to 1 in %s, needs %.1f" % [pair["fg"], pair["bg"], pair.get("why", ""), got, vn, need])
	bad.append_array(_validate_screens(d))
	bad.append_array(_validate_tree(d))
	bad.append_array(_validate_font(d))
	return bad


## The skill tree's node tints (`tree`): whole colour triples, and ink and the ribbon's light words still readable on the tinted cards.
static func _validate_tree(d: Dictionary) -> Array:
	var bad: Array = []
	var t: Variant = d.get("tree")
	if typeof(t) != TYPE_DICTIONARY:
		return ["skin.json: tree is missing"]
	for k in ["mastered", "taken", "locked", "keystone_locked"]:
		var c: Variant = (t as Dictionary).get(k)
		if typeof(c) != TYPE_ARRAY or (c as Array).size() != 3 or not (c as Array).all(func(x): return typeof(x) in [TYPE_INT, TYPE_FLOAT] and float(x) >= 0.0 and float(x) <= 1.0):
			bad.append("skin.json: tree.%s must be three numbers from 0 to 1" % k)
	if not bad.is_empty():
		return bad
	for vn in d["variants"]:
		var v: Dictionary = d["variants"][vn]
		var hc: bool = vn == "high_contrast"
		for k in ["mastered", "taken", "locked"]:
			var tint := Color(float(t[k][0]), float(t[k][1]), float(t[k][2]))
			var face := Color(str(v["parch"])) * tint
			var got := contrast(Color(str(v["ink"])), face)
			if got < (7.0 if hc else 4.5):
				bad.append("skin.json: ink on a %s skill card is %.1f to 1 in %s" % [k, got, vn])
		var kt := Color(float(t["keystone_locked"][0]), float(t["keystone_locked"][1]), float(t["keystone_locked"][2]))
		var rib := Color(str(v["crimson"])) * kt
		for fg in ["parch_hi", "gold_hi"]:
			var got2 := contrast(Color(str(v[fg])), rib)
			if got2 < (7.0 if hc else 4.5):
				bad.append("skin.json: %s on a locked keystone card is %.1f to 1 in %s" % [fg, got2, vn])
	return bad


## What is wrong with the button family's data: the `button` and `tab` pieces (a size that leaves a middle, a stud for each face, the
## focus ring) and the colour of the text of every state on each face, which must keep its contrast in both palettes.
static func _validate_buttons(d: Dictionary) -> Array:
	var bad: Array = []
	var pcs: Dictionary = d["pieces"]
	for name in ["button", "tab"]:
		var pc: Dictionary = pcs[name]
		var b: Variant = pc.get("base")
		if typeof(b) != TYPE_ARRAY or (b as Array).size() != 2 or float(b[0]) != floorf(float(b[0])) or float(b[1]) != floorf(float(b[1])):
			bad.append("skin.json: pieces.%s.base must be [width, height] in whole pixels" % name)
		elif float(pc.get("margin", 0)) * 2.0 + 2.0 > minf(float(b[0]), float(b[1])):
			bad.append("skin.json: pieces.%s.margin leaves no middle in its base" % name)
		if typeof(pc.get("content")) != TYPE_ARRAY or (pc["content"] as Array).size() != 2:
			bad.append("skin.json: pieces.%s.content must be [x, y]" % name)
	var btn: Dictionary = pcs["button"]
	var faces: Variant = btn.get("faces")
	if typeof(faces) != TYPE_DICTIONARY:
		return bad + ["skin.json: pieces.button.faces is missing"]
	for f in BUTTON_FACES:
		var fs: Variant = (faces as Dictionary).get(f)
		if typeof(fs) != TYPE_DICTIONARY or float(fs.get("stud", 0)) < 1.0 or float(fs.get("stud_at", 0)) < 1.0:
			bad.append("skin.json: pieces.button.faces.%s needs a stud and a stud_at of at least 1" % f)
		elif float(fs["stud_at"]) + float(fs["stud"]) > float(btn.get("margin", 0)):
			bad.append("skin.json: pieces.button.faces.%s puts its studs outside the margin" % f)
	var fc: Variant = btn.get("focus")
	var fb: Variant = fc.get("base") if typeof(fc) == TYPE_DICTIONARY else null
	if typeof(fb) != TYPE_ARRAY or (fb as Array).size() != 2 or float(fc.get("margin", 0)) * 2.0 + 1.0 > minf(float(fb[0]), float(fb[1])) or float(fc.get("expand", -1)) < 0.0:
		bad.append("skin.json: pieces.button.focus needs a base [w, h], a margin that leaves a middle and an expand")
	var texts: Array = []   # [label, text table, states]
	var bt: Variant = btn.get("text")
	for f in BUTTON_FACES:
		var tf: Variant = (bt as Dictionary).get(f) if typeof(bt) == TYPE_DICTIONARY else null
		if typeof(tf) != TYPE_DICTIONARY:
			bad.append("skin.json: pieces.button.text.%s is missing" % f)
		else:
			texts.append(["button " + f, tf, BUTTON_STATES])
	var tt: Variant = pcs["tab"].get("text")
	if typeof(tt) != TYPE_DICTIONARY:
		bad.append("skin.json: pieces.tab.text is missing")
	else:
		texts.append(["tab", tt, TAB_STATES])
	for t in texts:
		for st in t[2]:
			var e: Variant = (t[1] as Dictionary).get(st)
			if typeof(e) != TYPE_ARRAY or (e as Array).size() != 4:
				bad.append("skin.json: the text of a %s in state %s needs [fg, bg, min, min_hc]" % [t[0], st])
				continue
			for vn in d["variants"]:
				var v: Dictionary = d["variants"][vn]
				if not v.has(str(e[0])) or not v.has(str(e[1])):
					bad.append("skin.json: the text of a %s (%s) names a colour %s lacks" % [t[0], st, vn])
					continue
				var need := float(e[3] if vn == "high_contrast" else e[2])
				var got := contrast(Color(str(v[str(e[0])])), Color(str(v[str(e[1])])))
				if got < need:
					bad.append("skin.json: the text of a %s (%s), %s on %s, is %.1f to 1 in %s, needs %.1f" % [t[0], st, e[0], e[1], got, vn, need])
	return bad


## What is wrong with the pixel font's part of the data ("font"): the files, the size rules, the roles, and the contrast of text in
## the font (a pixel font's strokes are thin, so these figures are asked for on their own, in both palettes).
static func _validate_font(d: Dictionary) -> Array:
	var bad: Array = []
	var f: Variant = d.get("font")
	if typeof(f) != TYPE_DICTIONARY:
		return ["skin.json: font must be an object"]
	if typeof(f.get("enabled")) != TYPE_BOOL:
		bad.append("skin.json: font.enabled must be true or false")
	for k in ["regular", "bold", "licence"]:
		var path := str(f.get(k, ""))
		if path == "" or not path.begins_with("res://") or not (ResourceLoader.exists(path) if k != "licence" else FileAccess.file_exists(path)):
			bad.append("skin.json: font.%s must name a file that exists" % k)
	if str(f.get("regular", "")).get_extension().to_lower() not in ["ttf", "otf"] or str(f.get("bold", "")).get_extension().to_lower() not in ["ttf", "otf"]:
		bad.append("skin.json: font.regular and font.bold must be .ttf or .otf files")
	if typeof(f.get("licence")) == TYPE_STRING and FileAccess.file_exists(str(f["licence"])) and FileAccess.get_file_as_string(str(f["licence"])).length() < 200:
		bad.append("skin.json: font.licence is not a licence text")
	var nat: Variant = f.get("native")
	if typeof(nat) not in [TYPE_INT, TYPE_FLOAT] or float(nat) < 1.0 or float(nat) != floorf(float(nat)):
		bad.append("skin.json: font.native must be a whole number, at least 1 (the font's pixels to the em)")
	var lo: Variant = f.get("min_ratio")
	var hi: Variant = f.get("max_ratio")
	if typeof(lo) not in [TYPE_INT, TYPE_FLOAT] or typeof(hi) not in [TYPE_INT, TYPE_FLOAT] or not (float(lo) > 0.0 and float(lo) <= 1.0 and float(hi) >= 1.0 and float(hi) <= 2.0):
		bad.append("skin.json: font.min_ratio must be above 0 and at most 1, and font.max_ratio from 1 to 2")
	if typeof(f.get("heading_min")) not in [TYPE_INT, TYPE_FLOAT] or float(f.get("heading_min", 0)) < 1.0:
		bad.append("skin.json: font.heading_min must be a size, at least 1")
	if str(f.get("high_contrast_face", "")) not in FONT_FACES:
		bad.append("skin.json: font.high_contrast_face must be regular or bold")
	var roles: Variant = f.get("roles")
	if typeof(roles) != TYPE_DICTIONARY:
		bad.append("skin.json: font.roles must be an object")
	else:
		for r in FONT_ROLES:
			var spec: Variant = (roles as Dictionary).get(r)
			if typeof(spec) != TYPE_DICTIONARY or typeof(spec.get("use")) != TYPE_BOOL or str(spec.get("face", "")) not in FONT_FACES or typeof(spec.get("min_px")) not in [TYPE_INT, TYPE_FLOAT] or float(spec.get("min_px", -1)) < 1.0:
				bad.append("skin.json: font.roles.%s needs use (true or false), face (regular or bold) and min_px (at least 1)" % r)
		if typeof((roles as Dictionary).get("body")) == TYPE_DICTIONARY and bool(roles["body"].get("use", false)):
			bad.append("skin.json: font.roles.body must stay off: long text is read in the engine's font")
	for pair in f.get("contrast", []):
		if typeof(pair) != TYPE_DICTIONARY or not pair.has("fg") or not pair.has("bg") or not pair.has("min") or not pair.has("min_hc"):
			bad.append("skin.json: a font contrast pair needs fg, bg, min and min_hc")
			continue
		for vn in d["variants"]:
			var v: Dictionary = d["variants"][vn]
			if not v.has(str(pair["fg"])) or not v.has(str(pair["bg"])):
				bad.append("skin.json: font contrast pair %s on %s names a colour %s lacks" % [pair["fg"], pair["bg"], vn])
				continue
			var need := float(pair["min_hc"] if vn == "high_contrast" else pair["min"])
			var got := contrast(Color(str(v[str(pair["fg"])])), Color(str(v[str(pair["bg"])])))
			if got < need:
				bad.append("skin.json: font text %s on %s (%s) is %.1f to 1 in %s, needs %.1f" % [pair["fg"], pair["bg"], pair.get("why", ""), got, vn, need])
	if not (f.get("contrast", []) as Array).size() >= 1:
		bad.append("skin.json: font.contrast must list the pairs its text is held to")
	return bad


## What is wrong with the full-screen screens' part of the data ("screens").
static func _validate_screens(d: Dictionary) -> Array:
	var bad: Array = []
	var s: Variant = d.get("screens")
	if typeof(s) != TYPE_DICTIONARY:
		return ["skin.json: screens is missing"]
	for name in ["field"]:
		var pc: Variant = (s as Dictionary).get(name)
		var b: Variant = pc.get("base") if typeof(pc) == TYPE_DICTIONARY else null
		if typeof(b) != TYPE_ARRAY or (b as Array).size() != 2 or float(b[0]) != floorf(float(b[0])) or float(b[1]) != floorf(float(b[1])):
			bad.append("skin.json: screens.%s.base must be [width, height] in whole pixels" % name)
		elif float(pc.get("margin", 0)) * 2.0 + 1.0 > minf(float(b[0]), float(b[1])):
			bad.append("skin.json: screens.%s.margin leaves no middle in its base" % name)
	var sky: Variant = s.get("sky")
	if typeof(sky) != TYPE_DICTIONARY:
		bad.append("skin.json: screens.sky is missing")
		return bad
	for k in ["bands", "stars", "hill_tile", "hill_height"]:
		if float(sky.get(k, 0)) < 1.0 or float(sky.get(k, 0)) != floorf(float(sky.get(k, 0))):
			bad.append("skin.json: screens.sky.%s must be a whole number, at least 1" % k)
	if typeof(sky.get("tile")) != TYPE_ARRAY or (sky["tile"] as Array).size() != 2 or float(sky["tile"][0]) < 8 or float(sky["tile"][1]) < 8:
		bad.append("skin.json: screens.sky.tile must be [width, height], at least 8 by 8")
	var night_colours := ["top", "bottom", "star", "star_dim", "hill", "hill_hi", "well"]
	var nights: Variant = s.get("night", {})
	for vn in d["variants"]:
		var nv: Variant = (nights as Dictionary).get(vn) if typeof(nights) == TYPE_DICTIONARY else null
		if typeof(nv) != TYPE_DICTIONARY:
			bad.append("skin.json: screens.night.%s is missing" % vn)
			continue
		for k in night_colours:
			if not _color_ok(nv.get(k)):
				bad.append("skin.json: screens.night.%s.%s is missing or not a colour" % [vn, k])
	if not bad.is_empty():
		return bad
	for pair in s.get("contrast", []):
		for vn in d["variants"]:
			var v: Dictionary = d["variants"][vn]
			var nv2: Dictionary = s["night"][vn]
			if not v.has(str(pair.get("fg", ""))) or not nv2.has(str(pair.get("night", ""))):
				bad.append("skin.json: screens contrast pair %s on night %s names a colour %s lacks" % [pair.get("fg"), pair.get("night"), vn])
				continue
			var need := float(pair["min_hc"] if vn == "high_contrast" else pair["min"])
			var got := contrast(Color(str(v[str(pair["fg"])])), Color(str(nv2[str(pair["night"])])))
			if got < need:
				bad.append("skin.json: %s on night %s (%s) is %.1f to 1 in %s, needs %.1f" % [pair["fg"], pair["night"], pair.get("why", ""), got, vn, need])
	for pair in s.get("pairs", []):
		for vn in d["variants"]:
			var v2: Dictionary = d["variants"][vn]
			if not v2.has(str(pair.get("fg", ""))) or not v2.has(str(pair.get("bg", ""))):
				bad.append("skin.json: screens pair %s on %s names a colour %s lacks" % [pair.get("fg"), pair.get("bg"), vn])
				continue
			var need2 := float(pair["min_hc"] if vn == "high_contrast" else pair["min"])
			var got2 := contrast(Color(str(v2[str(pair["fg"])])), Color(str(v2[str(pair["bg"])])))
			if got2 < need2:
				bad.append("skin.json: %s on %s (%s) is %.1f to 1 in %s, needs %.1f" % [pair["fg"], pair["bg"], pair.get("why", ""), got2, vn, need2])
	return bad
