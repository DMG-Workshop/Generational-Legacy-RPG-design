## Overlay: the family's map of the world (fog of war), roads out of here, and maps for sale.
extends Control

const Kit := preload("res://ui/play/ui_kit.gd")
const UiSettings := preload("res://ui/play/ui_settings.gd")
const UiSkin := preload("res://ui/play/ui_skin.gd")

const BOX := Vector2(88, 28)
const SIDE_W := 300

var dynasty: GameDynasty
var on_travel: Callable   # called with the destination id; the life screen does the travelling
var on_change: Callable   # called after a purchase; the life screen saves and refreshes


## Places are laid out on the world grid, stretched to whatever room the panel leaves.
class MapCanvas extends Control:
	var world: GameWorld
	var flags: Dictionary = {}
	var grid := Vector2(1, 1)

	static func sealed(link: Dictionary, p_flags: Dictionary) -> bool:
		return link.has("requires_flag") and not p_flags.has(link["requires_flag"])

	## Names are drawn at 11px, smaller only when a long one would not fit inside its box.
	static func name_size(font: Font, text: String) -> int:
		var fs := 11
		while fs > 8 and font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > BOX.x - 6.0:
			fs -= 1
		return fs

	func _ready() -> void:
		for l in GameData.world["locations"]:
			var g := _cell(str(l["id"]))
			grid = Vector2(maxf(grid.x, g.x), maxf(grid.y, g.y))
		resized.connect(queue_redraw)

	## Where a place stands on the home map, in the map's squares (world.json's x and y on the authored map; a new game's own spot,
	## GameWorldGen.anchor, on a map laid out from its seed).
	static func _cell(id: String) -> Vector2:
		var a := GameWorldGen.anchor(id)
		var scale := float(GameWorldGen.setting("scale"))
		return Vector2((float(a.get("x", 0.0)) - scale * 0.5) / scale, (float(a.get("z", 0.0)) - scale * 0.5) / scale)

	func _pos(id: String) -> Vector2:
		var p := _cell(id)
		var half := BOX * 0.5 + Vector2(2, 2)
		var span := Vector2(maxf(0.0, size.x - half.x * 2.0), maxf(0.0, size.y - half.y * 2.0))
		return half + Vector2(p.x / maxf(grid.x, 1.0) * span.x, p.y / maxf(grid.y, 1.0) * span.y)

	## The map's colours: ink on a paper bed in a scroll window (gold paper for a town, a crimson ring where the heir is), light on dark
	## without the skin.
	static func colours(skinned: bool) -> Dictionary:
		if skinned:
			return {"road": UiSkin.pal("brown"), "sealed": UiSkin.pal("brown"), "wild": UiSkin.pal("parch_hi"), "town": UiSkin.pal("gold"), "seen": UiSkin.pal("slot_bg"),
				"rim": UiSkin.pal("ink"), "here": UiSkin.pal("crimson"), "ink": UiSkin.pal("ink"), "quiet": UiSkin.pal("wood_text"), "lair": UiSkin.pal("crimson")}
		return {"road": Color("#5a5470"), "sealed": Color("#3a2a3a"), "wild": Color("#4a4466"), "town": Color("#6a5a2a"), "seen": Color("#2e2a42"),
			"rim": Kit.dim(), "here": Kit.ACCENT, "ink": Kit.TEXT, "quiet": Kit.dim(), "lair": Kit.bad()}

	func _draw() -> void:
		var font := get_theme_default_font()
		var skinned := UiSkin.in_skin(self)
		var c := colours(skinned)
		if skinned:
			draw_rect(Rect2(Vector2.ZERO, size), UiSkin.pal("parch_lo"))
			draw_rect(Rect2(Vector2.ZERO, size).grow(-1.0), UiSkin.pal("ink"), false, 2.0)
		for l in GameData.world["locations"]:
			if world.knowledge(l["id"]) == "unknown":
				continue
			for link in l["links"]:
				if world.knowledge(link["to"]) == "unknown" or link["to"] < l["id"]:
					continue
				var shut := sealed(link, flags)
				if shut and skinned:   # (a closed road is a broken line: ink has no second strength to tell it by)
					draw_dashed_line(_pos(l["id"]), _pos(link["to"]), c["sealed"], 2.0, 6.0)
				else:
					draw_line(_pos(l["id"]), _pos(link["to"]), c["sealed"] if shut else c["road"], 2.0)
		for l in GameData.world["locations"]:
			var k := world.knowledge(l["id"])
			if k == "unknown":
				continue
			var p := _pos(l["id"])
			var here: bool = l["id"] == world.location
			var fill: Color = c["seen"]
			if k == "visited":
				fill = c["wild"] if l["type"] != "town" else c["town"]
			var r := Rect2(p - BOX * 0.5, BOX)
			draw_rect(r, fill)
			draw_rect(r, c["here"] if here else c["rim"], false, (3.0 if skinned else 2.0) if here else 1.0)
			var label: String = "?" if k == "seen" else str(l["name"])
			var col: Color = c["ink"] if k == "visited" else c["quiet"]
			draw_string(font, p + Vector2(-BOX.x * 0.5, 4), label, HORIZONTAL_ALIGNMENT_CENTER, BOX.x, name_size(font, label), col)
			if l.has("lair") and k != "seen":
				draw_circle(p + Vector2(40, -12), 4, c["lair"])


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	set_meta("back_close", func(): queue_free())
	var compact := UiSettings.compact(self)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.6)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var p := PanelContainer.new()
	p.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var gap := Kit.overlay_margin(self)
	p.offset_left = gap.x
	p.offset_right = -gap.x
	p.offset_top = gap.y
	p.offset_bottom = -gap.y
	add_child(p)
	Kit.scroll_sheet(self, p, gap)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	p.add_child(v)
	var w := dynasty.world
	var top := HBoxContainer.new()
	v.add_child(top)
	var title := Kit.scroll_title(self, "Map of House %s  -  %s  -  %s" % [dynasty.dynasty_name, w.date_text(), w.weather()["name"]])
	top.add_child(title)
	top.add_child(Kit.button("Close", func(): queue_free(), Vector2(100, 34)))

	var row := HBoxContainer.new()
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override("separation", 12)
	v.add_child(row)
	var canvas := MapCanvas.new()
	canvas.world = w
	canvas.flags = dynasty.flags
	var room := UiSettings.room(self)
	canvas.custom_minimum_size = Vector2(600, 420) if not compact else Vector2(minf(420.0, room.x - 340.0), minf(420.0, room.y - 120.0))
	canvas.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	canvas.size_flags_stretch_ratio = 1.6
	row.add_child(canvas)

	var side_scroll := ScrollContainer.new()
	side_scroll.custom_minimum_size = Vector2(SIDE_W if not compact else 260, 0)
	side_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	if compact:   # a narrow screen shares the spare width, so road names and travel times fit
		side_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(side_scroll)
	var side := VBoxContainer.new()
	side.add_theme_constant_override("separation", 6)
	side.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	side_scroll.add_child(side)
	var here := w.here()
	var where := Kit.label("%s (%s)\n%s" % [here["name"], here["type"], here.get("description", "")], 14)
	where.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	side.add_child(where)
	var sky := Kit.label(w.weather().get("text", ""), 13, Kit.dim())
	sky.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	side.add_child(sky)
	side.add_child(HSeparator.new())
	side.add_child(Kit.label("Roads from here", 16, Kit.ACCENT))
	for link in w.roads(w.location, dynasty.flags):
		var dest: Dictionary = GameWorld.place(link["to"])
		var known := w.knowledge(link["to"])
		var dest_name: String = dest["name"] if known != "seen" else "Unknown %s" % dest["type"]
		var to: String = link["to"]
		var b := Kit.button("%s  (%s)" % [dest_name, GameDynasty._span_text(w.travel_years(link))], func(): _go(to), Vector2(0, 34))
		b.clip_text = true
		b.tooltip_text = "Travel to %s." % (dest["name"] if known != "seen" else "the unknown %s" % dest["type"])
		side.add_child(b)
	for link in GameWorld.place(w.location).get("links", []):
		if link.has("requires_flag") and not dynasty.flags.has(link["requires_flag"]):
			var sealed := Kit.label("A road to %s is sealed." % ("somewhere" if w.knowledge(link["to"]) == "seen" else GameWorld.place(link["to"])["name"]), 13, Kit.dim())
			sealed.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			side.add_child(sealed)
	var maps := w.maps_for_sale()
	if not maps.is_empty():
		side.add_child(HSeparator.new())
		side.add_child(Kit.label("Maps for sale", 16, Kit.ACCENT))
		for m in maps:
			var mid: String = m["id"]
			var b2 := Kit.button("%s (%sg)" % [m["name"], GameText.num(dynasty.map_price(m))], func(): _buy(mid), Vector2(0, 34))
			b2.clip_text = true
			b2.tooltip_text = b2.text
			b2.disabled = dynasty.heir.gold < dynasty.map_price(m) or (m["reveals"] as Array).all(func(id): return w.knowledge(id) in ["visited", "charted"])
			side.add_child(b2)
	side.add_child(HSeparator.new())
	var legend := Kit.label("Gold box: town.  Red dot: a legend's lair.  ?: seen from the road, never walked.", 12, Kit.dim())
	legend.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	side.add_child(legend)


func _go(to: String) -> void:
	queue_free()
	on_travel.call(to)


func _buy(map_id: String) -> void:
	dynasty._say(dynasty.buy_map(map_id))
	if on_change.is_valid():
		on_change.call()
	var again: Control = get_script().new()
	again.dynasty = dynasty
	again.on_travel = on_travel
	again.on_change = on_change
	get_parent().add_child(again)
	queue_free()
