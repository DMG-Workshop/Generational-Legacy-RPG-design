## The God Tools of a creative house (see GameCreative): gold, any item (searched and paged), materials for the stores, the
## hour and the weather, levels, healing everyone, calling up a creature, teleporting to a town and passing the torch. It draws
## what GameCreative lists and calls its tools; it computes nothing. Opened from the life screen's God Tools button and, in the
## open world, from the pause screen's Panels (then `sandbox` is the open world's, so a creature appears near the heir and a
## teleport moves the heir on the map). A button that cannot be used now is disabled, with its reason as text under it.
extends Control

const Kit := preload("res://ui/play/ui_kit.gd")

var dynasty: GameDynasty
var on_change: Callable
var sandbox: GameSandbox = null   # the open world's, when opened over the map
var query := ""
var item_page := 0
var material_page := 0
var creature_page := 0
var _body: VBoxContainer
var _items: VBoxContainer
var _said := ""
var _said_ok := true


func _ready() -> void:
	var v := Kit.overlay(self, GameCreative.text("tools_title", {"house": dynasty.dynasty_name}))
	set_meta("modal", true)
	var scroll := ScrollContainer.new()
	scroll.name = "CreativeScroll"
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(scroll)
	_body = VBoxContainer.new()
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.add_theme_constant_override("separation", 8)
	scroll.add_child(_body)
	_build()


func _build() -> void:
	Kit.clear(_body)
	var d := dynasty
	var shut := GameCreative.tool_error(d, true)   # not creative, no god tools, no living heir: nothing here can be used
	if shut != "":
		_heading(GameCreative.text("gold_heading"), GameCreative.text("button_tip"))
		_line(shut, true)
		_close()
		return
	if _said != "":
		_body.add_child(_wrapped(Kit.label(_said, 14, Kit.TEXT if _said_ok else Kit.bad())))
	var why := GameCreative.tool_error(d)   # a fight on
	var waiting := why if why != "" else (GameCreative.text("event_waiting") if d.has_pending_event() else "")
	# gold
	_heading(GameCreative.text("gold_heading"), GameCreative.text("button_tip"))
	var row := _flow("Gold")
	for g in GameCreative.gold_steps():
		var n := int(g)
		row.add_child(_small(GameCreative.text("gold_button", {"gold": GameText.num(n)}), func(): _act(GameCreative.give_gold(d, n)), why))
	_why(why)
	# items
	_heading(GameCreative.text("item_heading"))
	var search := LineEdit.new()
	search.name = "ItemSearch"
	search.placeholder_text = GameCreative.text("item_search")
	search.text = query
	search.custom_minimum_size.y = 40
	search.text_changed.connect(func(t: String):
		query = t
		item_page = 0
		_build_items())
	_body.add_child(search)
	_items = VBoxContainer.new()
	_items.name = "Items"
	_items.add_theme_constant_override("separation", 6)
	_body.add_child(_items)
	_build_items()
	# materials
	_heading(GameCreative.text("material_heading"))
	var mats := GameCreative.material_list(material_page)
	row = _flow("Materials")
	for m in mats["items"]:
		var mid := str(m["id"])
		row.add_child(_small(GameCreative.text("material_give", {"n": GameText.num(int(GameCreative.setting("material_step"))), "material": str(m["name"]).to_lower()}), func(): _act(GameCreative.give_material(d, mid)), why))
	_why(why)
	_pager(mats, func(p): material_page = p; _build())
	# the hour
	_heading(GameCreative.text("time_heading"))
	_line(GameCreative.text("time_now", {"time": GameDay.time_text(d)}))
	row = _flow("Hours")
	for h in GameCreative.hours():
		var hr := float(h["hour"])
		row.add_child(_small(str(h["name"]), func(): _act(GameCreative.set_hour(d, hr)), why))
	_why(why)
	# the weather
	_heading(GameCreative.text("weather_heading"))
	_line(GameCreative.text("weather_now", {"weather": str(d.world.weather().get("name", d.world.weather_id)).to_lower()}))
	row = _flow("Weather")
	for w in GameData.world["weather"]:
		var wid := str(w["id"])
		var b := _small(str(w["name"]), func(): _act(GameCreative.set_weather(d, wid)), why)
		b.disabled = b.disabled or wid == d.world.weather_id
		row.add_child(b)
	_why(why)
	# levels
	_heading(GameCreative.text("level_heading"))
	_line(GameCreative.text("level_now", {"heir": d.heir.name, "level": GameText.num(d.heir.level)}))
	var capped := why if why != "" else (GameCreative.text("at_cap", {"heir": d.heir.name}) if d.heir.level >= int(GameData.bal("level_cap")) else "")
	row = _flow("Levels")
	for l in GameCreative.level_steps():
		var n := int(l)
		row.add_child(_small(GameCreative.text("level_button" if n == 1 else "level_buttons", {"n": GameText.num(n)}), func(): _act(GameCreative.level_up(d, n)), capped))
	_why(capped)
	# healing
	_heading(GameCreative.text("heal_heading"))
	_button(GameCreative.text("heal_button"), func(): _act(GameCreative.heal_all(d)), why, "Heal")
	# creatures
	_heading(GameCreative.text("spawn_heading"))
	var in_world := sandbox != null and sandbox.space == "world"
	_line(GameCreative.text("spawn_about_world" if in_world else "spawn_about_fight"), true)
	var cl := GameCreative.creature_list(creature_page)
	row = _flow("Creatures")
	var spawn_why := why if why != "" else ("" if in_world else waiting)
	for c in cl["items"]:
		var cid := str(c["id"])
		row.add_child(_small(GameCreative.text("spawn_button", {"creature": str(c["name"])}), func(): _act(GameCreative.spawn(d, cid, sandbox)), spawn_why))
	_why(spawn_why)
	_pager(cl, func(p): creature_page = p; _build())
	# teleport
	_heading(GameCreative.text("teleport_heading"))
	var tp_why := waiting
	if tp_why == "" and sandbox != null and (sandbox.space != "world" or sandbox.heir_y != GameBuild.SURFACE):
		tp_why = GameCreative.text("indoors")
	row = _flow("Towns")
	for t in GameCreative.towns():
		var tid := str(t)
		row.add_child(_small(GameCreative.text("teleport_button", {"town": GameTravel.name_of(tid)}), func(): _act(GameCreative.teleport(d, tid, sandbox)), tp_why))
	_why(tp_why)
	# pass the torch
	_heading(GameCreative.text("torch_heading"))
	_line(GameCreative.text("torch_about", {"heir": d.heir.name}), true)
	_button(GameCreative.text("torch_button"), func(): _act(GameCreative.pass_torch(d)), waiting, "Torch")
	_close()


## The items found by the search, a page at a time. Rebuilt alone as the search changes, so the field keeps its focus.
func _build_items() -> void:
	if _items == null:
		return
	Kit.clear(_items)
	var d := dynasty
	var why := GameCreative.tool_error(d)
	var list := GameCreative.item_list(query, item_page)
	if (list["items"] as Array).is_empty():
		_items.add_child(_wrapped(Kit.label(GameCreative.text("item_none"), 14, Kit.dim())))
		return
	var row := HFlowContainer.new()
	row.name = "ItemRow"
	row.add_theme_constant_override("h_separation", 8)
	row.add_theme_constant_override("v_separation", 8)
	_items.add_child(row)
	for it in list["items"]:
		var iid := str(it["id"])
		row.add_child(_small(GameCreative.text("item_give", {"item": str(it["name"])}), func(): _act(GameCreative.give_item(d, iid)), why))
	if why != "":
		_items.add_child(_wrapped(Kit.label(why, 13, Kit.dim())))
	_pager(list, func(p): item_page = p; _build_items(), _items)


# ---------------------------------------------------------------- helpers

func _act(res: Dictionary) -> void:
	_said = str(res.get("message", ""))
	_said_ok = bool(res.get("ok", false))
	if on_change.is_valid():
		on_change.call()
	if not is_inside_tree() or is_queued_for_deletion():
		return
	if dynasty.state != "life" or dynasty.battle != null:
		queue_free()   # the torch passed or a fight began: the screen behind takes over
		return
	_build()


func _close() -> void:
	_body.add_child(Kit.button(GameCreative.text("close_button"), func(): queue_free(), Vector2(0, 48)))


func _pager(list: Dictionary, go: Callable, into: Control = null) -> void:
	if int(list["pages"]) <= 1:
		return
	var host: Control = into if into != null else _body
	var row := HFlowContainer.new()
	row.add_theme_constant_override("h_separation", 8)
	host.add_child(row)
	var p := int(list["page"])
	var back := Kit.button(GameCreative.text("prev"), func(): go.call(p - 1), Vector2(0, 40))
	back.disabled = p <= 0
	row.add_child(back)
	row.add_child(Kit.label(GameCreative.text("item_page", {"page": GameText.num(p + 1), "pages": GameText.num(int(list["pages"]))}), 14, Kit.dim()))
	var on := Kit.button(GameCreative.text("next"), func(): go.call(p + 1), Vector2(0, 40))
	on.disabled = p >= int(list["pages"]) - 1
	row.add_child(on)


func _small(t: String, f: Callable, why: String) -> Button:
	var b := Kit.button(t, f, Vector2(0, 40))
	b.disabled = why != ""
	return b


func _why(why: String) -> void:
	if why != "":
		_reason(why)


func _button(t: String, f: Callable, why: String, node_name: String = "") -> void:
	var b := Kit.button(t, f, Vector2(0, 44))
	if node_name != "":
		b.name = node_name
	b.disabled = why != ""
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body.add_child(b)
	if why != "":
		_reason(why)


func _heading(t: String, tip: String = "") -> void:
	var l := Kit.label(t, 18, Kit.ACCENT)
	if tip != "":
		l.tooltip_text = tip
		l.mouse_filter = Control.MOUSE_FILTER_STOP
	_body.add_child(l)


func _line(t: String, dim: bool = false) -> void:
	_body.add_child(_wrapped(Kit.label(t, 15, Kit.dim() if dim else Kit.TEXT)))


func _reason(t: String) -> void:
	_body.add_child(_wrapped(Kit.label(t, 13, Kit.dim())))


func _flow(node_name: String) -> HFlowContainer:
	var f := HFlowContainer.new()
	f.name = node_name
	f.add_theme_constant_override("h_separation", 8)
	f.add_theme_constant_override("v_separation", 8)
	_body.add_child(f)
	return f


func _wrapped(l: Label) -> Label:
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l
