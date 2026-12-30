## The God Tools of a creative house (see GameCreative): gold, potions, any item (searched and paged), materials and essences for
## the stores; the heir's span, age, health and mana, and a switch that keeps them from falling; experience, levels and a switch
## that freezes it; feats, spells, skills, points and traits; monsters killed, respawned, called up, a legend's fight and a fight
## won; the hour, the weather, the whole map, teleporting, the family house's levels and passing the torch; and a console where
## the same tools are typed (GameCreative.run_command). It draws what GameCreative lists and calls its tools; it computes nothing.
## Opened from the life screen's God Tools button and, in the open world, from the pause screen's Panels (then `sandbox` is the
## open world's, so creatures appear, vanish and come back round the heir and a teleport moves the heir on the map). A button
## that cannot be used now is disabled, with its reason as text under it.
extends Control

const Kit := preload("res://ui/play/ui_kit.gd")

var dynasty: GameDynasty
var on_change: Callable
var sandbox: GameSandbox = null   # the open world's, when opened over the map
var query := ""
var pages: Dictionary = {}        # list name -> the page shown
var console_out := ""             # what the console last said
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
	var h := d.heir
	var why := GameCreative.tool_error(d)   # a fight on
	var waiting := why if why != "" else (GameCreative.text("event_waiting") if d.has_pending_event() else "")
	# gold and potions
	_heading(GameCreative.text("gold_heading"), GameCreative.text("button_tip"))
	_steps("Gold", GameCreative.gold_steps(), func(n): return GameCreative.text("gold_button", {"gold": GameText.num(n)}), func(n): return GameCreative.give_gold(d, n), "")
	_heading(GameCreative.text("potion_heading"))
	_steps("Potions", GameCreative._ints("potion_steps"), func(n): return GameCreative.text("potion_button_one") if n == 1 else GameCreative.text("potion_button", {"n": GameText.num(n)}), func(n): return GameCreative.give_potions(d, n), "")
	# items
	_heading(GameCreative.text("item_heading"))
	var search := LineEdit.new()
	search.name = "ItemSearch"
	search.placeholder_text = GameCreative.text("item_search")
	search.text = query
	search.custom_minimum_size.y = 40
	search.text_changed.connect(func(t: String):
		query = t
		pages["items"] = 0
		_build_items())
	_body.add_child(search)
	_items = VBoxContainer.new()
	_items.name = "Items"
	_items.add_theme_constant_override("separation", 6)
	_body.add_child(_items)
	_build_items()
	# the stores
	_heading(GameCreative.text("material_heading"))
	var step := GameText.num(int(GameCreative.setting("material_step")))
	_list("Materials", GameCreative.material_list(_page("materials")), "materials", func(m): return GameCreative.text("material_give", {"n": step, "material": str(m["name"]).to_lower()}), func(m): return GameCreative.give_material(d, str(m["id"])), "")
	_heading(GameCreative.text("essence_heading"))
	_list("Essences", GameCreative.essence_list(_page("essences")), "essences", func(m): return GameCreative.text("essence_give", {"essence": str(m["name"])}), func(m): return GameCreative.give_essence(d, str(m["id"])), "")
	# the heir's life
	_heading(GameCreative.text("life_heading"))
	_line(GameCreative.text("life_now", {"heir": h.name, "age": GameText.num(int(h.age)), "span": GameText.num(int(h.lifespan))}))
	_steps("LifePlus", GameCreative.life_steps(), func(n): return GameCreative.text("life_plus", {"n": GameText.num(n)}), func(n): return GameCreative.extend_life(d, n), why)
	_steps("LifeMinus", GameCreative.life_steps(), func(n): return GameCreative.text("life_minus", {"n": GameText.num(n)}), func(n): return GameCreative.reduce_life(d, n), why)
	_button(GameCreative.text("heal_button"), func(): _act(GameCreative.heal_all(d)), "", "Heal")
	_button(GameCreative.text("mana_button"), func(): _act(GameCreative.full_mana(d)), "", "Mana")
	var deathless := GameCreative.unkillable(d)
	_button(GameCreative.text("unkillable_button_off" if deathless else "unkillable_button_on"), func(): _act(GameCreative.set_unkillable(d, not deathless)), "", "Unkillable")
	var calm := GameCreative.peaceful(d)
	_line(GameCreative.text("peaceful_now_on" if calm else "peaceful_now_off"))
	_button(GameCreative.text("peaceful_button_off" if calm else "peaceful_button_on"), func(): _act(GameCreative.set_peaceful(d, not calm)), "", "Peaceful")
	# experience
	_heading(GameCreative.text("xp_heading"))
	_line(GameCreative.text("level_now", {"heir": h.name, "level": GameText.num(h.level)}))
	_steps("Xp", GameCreative.xp_steps(), func(n): return GameCreative.text("xp_button", {"n": GameText.num(n)}), func(n): return GameCreative.give_xp(d, n), why)
	var capped := why if why != "" else (GameCreative.text("at_cap", {"heir": h.name}) if h.level >= int(GameData.bal("level_cap")) else "")
	_steps("Levels", GameCreative.level_steps(), func(n): return GameCreative.text("level_button" if n == 1 else "level_buttons", {"n": GameText.num(n)}), func(n): return GameCreative.level_up(d, n), capped)
	var frozen := GameCreative.frozen_xp(d)
	_button(GameCreative.text("freeze_button_off" if frozen else "freeze_button_on"), func(): _act(GameCreative.set_frozen_xp(d, not frozen)), "", "FreezeXp")
	# learning
	_heading(GameCreative.text("learn_heading"))
	_list("Feats", GameCreative.feat_list(_page("feats")), "feats", func(m): return GameCreative.text("feat_button", {"what": str(m["name"])}), func(m): return GameCreative.learn_feat(d, str(m["id"])), why)
	_steps("FeatPoints", GameCreative._ints("point_steps"), func(n): return GameCreative.text("featpoint_button", {"n": GameText.num(n)}), func(n): return GameCreative.give_feat_points(d, n), why)
	_list("Spells", GameCreative.spell_list(_page("spells")), "spells", func(m): return GameCreative.text("spell_button", {"what": str(m["name"])}), func(m): return GameCreative.learn_spell(d, str(m["id"])), why)
	_list("Skills", GameCreative.skill_list(d, _page("skills")), "skills", func(m): return GameCreative.text("skill_button", {"what": str(m["name"])}), func(m): return GameCreative.learn_skill(d, str(m["id"])), why)
	_steps("SkillPoints", GameCreative._ints("point_steps"), func(n): return GameCreative.text("skillpoint_button", {"n": GameText.num(n)}), func(n): return GameCreative.give_skill_points(d, n), why)
	_list("Traits", GameCreative.trait_list(_page("traits")), "traits", func(m): return GameCreative.text("trait_button", {"what": str(m["name"])}), func(m): return GameCreative.add_trait(d, str(m["id"])), why)
	# monsters
	_heading(GameCreative.text("monster_heading"))
	var in_world := sandbox != null and sandbox.space == "world"
	var kill_why := "" if d.battle != null or in_world else GameCreative.text("nothing_to_kill")
	_button(GameCreative.text("kill_button"), func(): _act(GameCreative.kill_all(d, sandbox)), kill_why, "KillAll")
	_button(GameCreative.text("respawn_button"), func(): _act(GameCreative.respawn(d, sandbox)), why if why != "" else ("" if in_world else GameCreative.text("no_world")), "Respawn")
	_button(GameCreative.text("win_button"), func(): _act(GameCreative.win_fight(d)), "" if d.battle != null else GameCreative.text("no_fight"), "Win")
	_line(GameCreative.text("spawn_about_world" if in_world else "spawn_about_fight"), true)
	_list("Creatures", GameCreative.creature_list(_page("creatures")), "creatures", func(m): return GameCreative.text("spawn_button", {"creature": str(m["name"])}), func(m): return GameCreative.spawn(d, str(m["id"]), sandbox), why if why != "" else ("" if in_world else waiting))
	_heading(GameCreative.text("legend_heading"))
	_list("Legends", GameCreative.legend_list(_page("legends")), "legends", func(m): return GameCreative.text("legend_button", {"creature": str(m["name"])}), func(m): return GameCreative.boss(d, str(m["id"])), waiting)
	# the hour and the weather
	_heading(GameCreative.text("time_heading"))
	_line(GameCreative.text("time_now", {"time": GameDay.time_text(d)}))
	var row := _flow("Hours")
	for hr in GameCreative.hours():
		var at := float(hr["hour"])
		row.add_child(_small(str(hr["name"]), func(): _act(GameCreative.set_hour(d, at)), why))
	_why(why)
	_heading(GameCreative.text("weather_heading"))
	_line(GameCreative.text("weather_now", {"weather": str(d.world.weather().get("name", d.world.weather_id)).to_lower()}))
	row = _flow("Weather")
	for w in GameData.world["weather"]:
		var wid := str(w["id"])
		var b := _small(str(w["name"]), func(): _act(GameCreative.set_weather(d, wid)), why)
		b.disabled = b.disabled or wid == d.world.weather_id
		row.add_child(b)
	_why(why)
	# the map and teleporting
	_heading(GameCreative.text("reveal_heading"))
	_button(GameCreative.text("reveal_button"), func(): _act(GameCreative.reveal(d)), why, "Reveal")
	_heading(GameCreative.text("teleport_heading"))
	var tp_why := waiting
	if tp_why == "" and sandbox != null and not GameCreative._outdoors(sandbox):
		tp_why = GameCreative.text("indoors")
	row = _flow("Towns")
	for t in GameCreative.towns():
		var tid := str(t)
		row.add_child(_small(GameCreative.text("teleport_button", {"town": GameTravel.name_of(tid)}), func(): _act(GameCreative.teleport(d, tid, sandbox)), tp_why))
	_why(tp_why)
	# the family house
	_heading(GameCreative.text("house_heading"))
	row = _flow("House")
	for tr in GameHouse.TRACKS:
		var track := str(tr)
		var b := _small(GameCreative.text("house_button", {"track": GameHouse.track_name(track), "level": GameText.num(GameHouse.level(d, track))}), func(): _act(GameCreative.house_level(d, track)), why)
		b.disabled = b.disabled or GameHouse.level(d, track) >= GameHouse.max_level()
		row.add_child(b)
	_why(why)
	# pass the torch
	_heading(GameCreative.text("torch_heading"))
	_line(GameCreative.text("torch_about", {"heir": h.name}), true)
	_button(GameCreative.text("torch_button"), func(): _act(GameCreative.pass_torch(d)), waiting, "Torch")
	# the console
	_heading(GameCreative.text("console_heading"))
	var crow := HBoxContainer.new()
	crow.add_theme_constant_override("separation", 8)
	_body.add_child(crow)
	var field := LineEdit.new()
	field.name = "Console"
	field.placeholder_text = GameCreative.text("console_hint")
	field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	field.custom_minimum_size.y = 40
	crow.add_child(field)
	field.text_submitted.connect(func(t: String): run(t))
	var go := Kit.button(GameCreative.text("console_run"), func(): run(field.text), Vector2(0, 40))
	go.name = "ConsoleRun"
	crow.add_child(go)
	if console_out != "":
		var out := _wrapped(Kit.label(console_out, 14, Kit.TEXT if _said_ok else Kit.bad()))
		out.name = "ConsoleOut"
		_body.add_child(out)
	_close()


## The console's Run: the typed line goes to GameCreative.run_command and its answer is shown under the field.
func run(line: String) -> void:
	var res := GameCreative.run_command(dynasty, line, sandbox)
	console_out = str(res.get("message", ""))
	_act(res)


## The items found by the search, a page at a time. Rebuilt alone as the search changes, so the field keeps its focus.
func _build_items() -> void:
	if _items == null:
		return
	Kit.clear(_items)
	var d := dynasty
	var list := GameCreative.item_list(query, _page("items"))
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
		row.add_child(_small(GameCreative.text("item_give", {"item": str(it["name"])}), func(): _act(GameCreative.give_item(d, iid)), ""))
	_pager(list, func(p): pages["items"] = p; _build_items(), _items)


# ---------------------------------------------------------------- helpers

func _page(key: String) -> int:
	return int(pages.get(key, 0))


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


## A row of buttons, one for each amount in `steps`.
func _steps(node_name: String, steps: Array, label: Callable, act: Callable, why: String) -> void:
	var row := _flow(node_name)
	for s in steps:
		var n := int(s)
		row.add_child(_small(str(label.call(n)), func(): _act(act.call(n)), why))
	_why(why)


## A page of a list as a row of buttons, with Back and Next when there is more than one page.
func _list(node_name: String, list: Dictionary, key: String, label: Callable, act: Callable, why: String) -> void:
	var row := _flow(node_name)
	for m in list["items"]:
		var entry: Dictionary = m
		row.add_child(_small(str(label.call(entry)), func(): _act(act.call(entry)), why))
	_why(why)
	_pager(list, func(p): pages[key] = p; _build())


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
