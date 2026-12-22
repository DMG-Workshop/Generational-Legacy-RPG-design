## The workshop (roadmap item 44): compose a piece from a form, a material gathered and up to three essences, and break
## up gear in the pack for materials and essences. Nothing here computes a result: GameCraft does it all; this draws the
## choices and the preview and calls GameCraft.craft and GameCraft.salvage.
extends Control

const Kit := preload("res://ui/play/ui_kit.gd")
const UiSettings := preload("res://ui/play/ui_settings.gd")
const PanelSkin := preload("res://ui/play/panel_skin.gd")
const ItemIcon := preload("res://ui/play/item_icon.gd")
const WIDE := 760.0

var dynasty: GameDynasty
var on_change: Callable
var forge := ""   # "" at a town's forge, "home" at the family's own (GameCraft.plan)
var form_id: String = "sword"
var mat_id: String = ""
var picks: Array = ["", "", ""]   # an essence (an affix id) for each slot, "" for none
var confirm_salvage: String = ""   # a fine piece waiting for a second tap before it is broken up
var _body: VBoxContainer
var _column := WIDE
var note: Label
var _tabs: TabContainer   # the sections as wooden tabs, in the skinned pane look only
var _tab := 0


func _ready() -> void:
	var v := Kit.overlay(self, "The workshop")
	set_meta("modal", true)
	_column = minf(WIDE, Kit.overlay_room(self) - 16.0)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(scroll)
	var center := CenterContainer.new()
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(center)
	_body = VBoxContainer.new()
	_body.custom_minimum_size = Vector2(_column, 0)
	_body.add_theme_constant_override("separation", 8)
	center.add_child(_body)
	_build()


## A wrapped line; `slot` when it stands in a slot row (its ink is made for the slot's brown, and it fills the row rather than a column).
func _wrap(text: String, size: int = 15, color: Color = Kit.dim(), slot: bool = false) -> Label:
	var l := PanelSkin.label(self, text, size, color) if slot else Kit.label(text, size, color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(0.0 if PanelSkin.on(self) else _column, 0)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return l


## The width a key asks for: the column in the old look, the row's own in the skinned one.
func _kw() -> float:
	return 0.0 if PanelSkin.on(self) else _column


## Where a section goes: a tab page when skinned (the open tab is kept over a rebuild), else the body as it was.
func _page(title: String) -> Control:
	if not PanelSkin.on(self):
		return _body
	var m := MarginContainer.new()
	m.name = title
	m.add_theme_constant_override("margin_top", 8)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	m.add_child(v)
	_tabs.add_child(m)
	return v


## A slot row to put a section's lines in: the container itself when not skinned.
func _slot(target: Control) -> Control:
	if not PanelSkin.on(self):
		return target
	var r := PanelSkin.row(self)
	target.add_child(r)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	r.add_child(v)
	return v


## A row (a container of lines) added to a page, as an inset slot when skinned.
func _put(target: Control, row: Control) -> void:
	if PanelSkin.on(self):
		var r := PanelSkin.row(self)
		r.add_child(row)
		target.add_child(r)
	else:
		target.add_child(row)


## A key, with the price (a coin and the gold) before it when skinned; `fee` is -1 for none.
func _key(box: Control, b: Button, fee: int) -> void:
	if PanelSkin.on(self) and fee >= 0:
		var line := HBoxContainer.new()
		line.add_theme_constant_override("separation", 10)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		line.add_child(PanelSkin.cost(self, fee, dynasty.heir.gold >= fee, 17))
		line.add_child(b)
		box.add_child(line)
	else:
		box.add_child(b)


func _build() -> void:
	_tabs = null
	for c in _body.get_children():
		_body.remove_child(c)
		c.queue_free()
	var d := dynasty
	var top := _slot(_body)
	top.add_child(_wrap("In the stores: %s." % GameCraft.describe(d), 15, Kit.dim(), true))
	var forge_line := "There is a forge here." if d.world.has_service("forge") else GameCraft.text("no_forge")
	if forge == "home":
		forge_line = "This is the family's own forge: the fee is %d%% of a town forge's." % int(round(float(GameCraft.setting("home_fee_mult")) * 100.0))
	top.add_child(_wrap("Gold: %s. %s" % [GameText.num(d.heir.gold), forge_line], 15, Kit.dim(), true))
	note = _wrap("", 15, Kit.TEXT)
	_body.add_child(note)
	if PanelSkin.on(self):
		_tabs = TabContainer.new()
		_tabs.name = "Sections"
		PanelSkin.tabs(self, _tabs)
		_body.add_child(_tabs)
	_build_make()
	_build_brew()
	_build_works()
	_build_salvage()
	_build_mend()
	if _tabs != null:
		_tabs.current_tab = clampi(_tab, 0, _tabs.get_tab_count() - 1)
		_tabs.tab_changed.connect(func(i: int): _tab = i)   # (connected last: adding the pages would reset it)
	_body.add_child(PanelSkin.button(self, "Close", func(): queue_free(), Vector2(_column, 48)))


# ---------------------------------------------------------------- make

func _forms() -> Array:
	var out: Array = GameLoot.data()["forms"].duplicate()
	out.sort_custom(func(a, b): return str(a["slot"]) + str(a["name"]) < str(b["slot"]) + str(b["name"]))
	return out


func _fix_choices() -> void:
	if not GameLoot.data()["_form"].has(form_id):
		form_id = str(_forms()[0]["id"])
	var mats := GameCraft.materials_for(form_id)
	if mat_id not in mats:
		mat_id = ""
		for m in mats:
			if GameCraft.have(dynasty, str(m)) > 0:
				mat_id = str(m)
				break
		if mat_id == "" and not mats.is_empty():
			mat_id = str(mats[0])
	var allowed := GameCraft.essences_for(form_id, mat_id)
	for i in picks.size():
		if picks[i] != "" and (picks[i] not in allowed or GameCraft.essence_have(dynasty, picks[i]) < 1 or picks.find(picks[i]) != i):
			picks[i] = ""


func _build_make() -> void:
	_fix_choices()
	var page := _page("Make")
	page.add_child(PanelSkin.heading(self, "Make a piece"))
	var box := _slot(page)
	var form_pick := OptionButton.new()
	form_pick.name = "FormPick"
	var forms := _forms()
	for i in forms.size():
		form_pick.add_item("%s (%s)" % [forms[i]["name"], forms[i]["slot"]], i)
		if str(forms[i]["id"]) == form_id:
			form_pick.select(i)
	form_pick.item_selected.connect(func(i: int): form_id = str(forms[i]["id"]); _build())
	box.add_child(_pair("Form", form_pick))
	var mats := GameCraft.materials_for(form_id)
	var mat_pick := OptionButton.new()
	mat_pick.name = "MaterialPick"
	for i in mats.size():
		var m := str(mats[i])
		var label := "%s (tier %d), %d in the stores" % [GameMaterials.name_of(m), GameMaterials.tier_of(m), GameCraft.have(dynasty, m)]
		var bonus := GameWoods.craft_bonus(m, form_id)   # a fine wood makes a better piece (and a bow wants a springy one)
		if bonus > 0:
			label += ", +%d quality" % bonus
		if GameWoods.is_timber(m):
			mat_pick.add_icon_item(ItemIcon.material_texture(m), label, i)   # logs and planks show their wood
		else:
			mat_pick.add_item(label, i)
		if m == mat_id:
			mat_pick.select(i)
	mat_pick.item_selected.connect(func(i: int): mat_id = str(mats[i]); _build())
	box.add_child(_pair("Material", mat_pick))
	var allowed := GameCraft.essences_for(form_id, mat_id)
	var owned: Array = allowed.filter(func(a): return GameCraft.essence_have(dynasty, str(a)) > 0)
	for slot in int(GameCraft.setting("max_essences")):
		var s: int = slot
		var pick := OptionButton.new()
		pick.name = "EssencePick%d" % s
		pick.add_item("No essence", 0)
		var at := 0
		for i in owned.size():
			var a := str(owned[i])
			if a in picks and picks.find(a) != s:
				continue
			pick.add_item("%s (%d)" % [GameLoot.data()["_affix"][a]["name"], GameCraft.essence_have(dynasty, a)], i + 1)
			pick.set_item_metadata(pick.item_count - 1, a)
			if picks[s] == a:
				at = pick.item_count - 1
		pick.select(at)
		pick.item_selected.connect(func(i: int): picks[s] = str(pick.get_item_metadata(i)) if i > 0 else ""; _build())
		box.add_child(_pair("Essence %d" % (s + 1), pick))
	var chosen: Array = picks.filter(func(x): return x != "")
	var p := GameCraft.plan(dynasty, form_id, mat_id, chosen, forge)
	box.add_child(_wrap(_preview(p), 15, Kit.TEXT, true))
	var make := PanelSkin.button(self, "Make it", func(): _make(chosen), Vector2(_kw(), 48))
	make.name = "MakeButton"
	make.disabled = not p["ok"]
	_key(box, make, int(p["fee"]) if p.has("fee") else -1)
	if not p["ok"]:
		var reason := _wrap(str(p["why"]), 15, Kit.dim(), true)
		reason.name = "MakeReason"
		box.add_child(reason)


func _pair(title: String, pick: OptionButton) -> Control:
	var row := HBoxContainer.new()
	var t := PanelSkin.label(self, title, 15, Kit.dim())
	t.custom_minimum_size = Vector2(90, 0)
	row.add_child(t)
	pick.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pick.custom_minimum_size = Vector2(0, UiSettings.tap_h(38))
	pick.clip_text = true
	PanelSkin.option(self, pick)
	row.add_child(pick)
	return row


func _preview(p: Dictionary) -> String:
	if not p.has("item"):
		return str(p.get("why", ""))
	var item: Dictionary = p["item"]
	return "%s: %s. Weighs %.1f. Costs %d %s and %s gold at the forge. Quality %d." % [item["name"], GameItems.describe_effects(item["effects"]), float(item["weight"]), int(p["units"]), GameMaterials.name_of(mat_id).to_lower(), GameText.num(int(p["fee"])), int(p["quality"])]


func _make(chosen: Array) -> void:
	_say(GameCraft.craft(dynasty, form_id, mat_id, chosen, forge))
	picks = ["", "", ""]


# ---------------------------------------------------------------- brew

func _build_brew() -> void:
	var page := _page("Brew")
	page.add_child(PanelSkin.heading(self, "Brew at the forge"))
	for id in GameCraft.brews() + GameCraft.calling_brews(dynasty.heir):
		var bid: String = id
		var p := GameCraft.brew_plan(dynasty, bid, forge)
		var parts: Array = []
		for m in p["cost"]:
			parts.append("%d %s" % [int(p["cost"][m]), GameMaterials.name_of(str(m)).to_lower()])
		var row := VBoxContainer.new()
		row.add_theme_constant_override("separation", 2)
		row.add_child(_wrap("%s: %d from %s and %s gold." % [str(p["name"]).capitalize(), int(p["makes"]), ", ".join(parts), GameText.num(int(p["fee"]))], 15, Kit.TEXT, true))
		var b := PanelSkin.button(self, "Brew", func(): _say(GameCraft.brew(dynasty, bid, forge)), Vector2(_kw(), 44))
		b.name = "Brew"
		b.disabled = not p["ok"]
		_key(row, b, int(p["fee"]))
		if not p["ok"]:
			row.add_child(_wrap(str(p["why"]), 14, Kit.dim(), true))
		_put(page, row)


# ---------------------------------------------------------------- the calling's works

## What the heir's subclass makes (GameSubclass.works): one row each, with its cost and what it does. Nothing here for no calling.
func _build_works() -> void:
	var calling := dynasty.heir.subclass
	if calling == "":
		return
	var page := _page("Works")
	page.add_child(PanelSkin.heading(self, GameSubclass.text("works_head", {"name": GameSubclass.name_of(calling)})))
	for id in GameSubclass.works(calling):
		var wid: String = id
		var p := GameSubclass.work_plan(dynasty, wid, forge)
		var row := VBoxContainer.new()
		row.add_theme_constant_override("separation", 2)
		row.add_child(_wrap(GameSubclass.work_line(dynasty, wid, forge), 15, Kit.TEXT, true))
		var b := PanelSkin.button(self, GameSubclass.text("works_make"), func(): _say(GameSubclass.make(dynasty, wid, forge)), Vector2(_kw(), 44))
		b.name = "Work"
		b.disabled = not p["ok"]
		_key(row, b, int(p["fee"]) if p.has("fee") else -1)
		if not p["ok"]:
			row.add_child(_wrap(str(p["why"]), 14, Kit.dim(), true))
		_put(page, row)


# ---------------------------------------------------------------- salvage

func _build_salvage() -> void:
	var page := _page("Break up")
	page.add_child(PanelSkin.heading(self, "Break up gear from the pack"))
	var listed := {}
	for id in dynasty.heir.inventory:
		var iid: String = id
		if listed.has(iid) or GameCraft.salvage_yield(iid, dynasty.heir).is_empty():
			continue
		listed[iid] = true
		var y := GameCraft.salvage_yield(iid, dynasty.heir)
		var parts: Array = []
		for m in y["materials"]:
			parts.append("%d %s" % [int(y["materials"][m]), GameMaterials.name_of(str(m)).to_lower()])
		for a in y["essences"]:
			parts.append("1 essence of %s" % GameCraft._affix_label(str(a)))
		var row := VBoxContainer.new()
		row.add_theme_constant_override("separation", 2)
		row.add_child(_wrap("%s (x%d): gives %s." % [GameItems.item_name(iid), dynasty.heir.inventory.count(iid), ", ".join(parts)], 15, Kit.TEXT, true))
		var b := PanelSkin.button(self, "Break up", func(): _salvage(iid), Vector2(_kw(), 44))
		b.name = "Salvage"
		if confirm_salvage == iid:
			b.text = "Sure?"
		row.add_child(b)
		_put(page, row)
	if listed.is_empty():
		page.add_child(_wrap("Nothing in the pack to break up."))


## A plain piece breaks up at once; anything worth more than a plain piece asks a second time.
func _salvage(id: String) -> void:
	var def := GameItems.item_def(id)
	var careful: bool = def.get("unique", false) or str(def.get("rarity", "common")) not in ["common", "fine"] or int(def.get("tier", 1)) >= 3
	if careful and confirm_salvage != id:
		confirm_salvage = id
		_build()
		return
	confirm_salvage = ""
	_say(GameCraft.salvage(dynasty, id))


# ---------------------------------------------------------------- mend

## Worn weapons and armour mended (GameWear): one row each with its condition and the price here. No page in a house whose gear does not wear.
func _build_mend() -> void:
	if dynasty.gear_gen <= 0:
		return
	var page := _page("Mend")
	page.add_child(PanelSkin.heading(self, GameWear.text("mend_head")))
	page.add_child(_wrap(GameWear.text("mend_note")))
	var pieces := GameWear.worn_pieces(dynasty)
	if pieces.is_empty():
		page.add_child(_wrap(GameWear.text("mend_none", {"h": dynasty.heir.name})))
	for id in pieces:
		var iid: String = id
		var cost := GameWear.cost(dynasty, iid, forge)
		var row := VBoxContainer.new()
		row.add_theme_constant_override("separation", 2)
		row.add_child(_wrap("%s: %s" % [GameItems.item_name(iid), GameWear.line(dynasty, iid)], 15, Kit.TEXT, true))
		if GameWear.is_heirloom(iid):
			row.add_child(_wrap(GameWear.text("heirloom"), 14, Kit.dim(), true))
		var b := PanelSkin.button(self, GameWear.text("btn_mend") if PanelSkin.on(self) else "%s (%s gold)" % [GameWear.text("btn_mend"), GameText.num(cost)], func(): _say(str(GameWear.repair(dynasty, iid, forge)["text"])), Vector2(_kw(), 44))
		b.name = "Mend"
		var why := GameWear.why_not(dynasty, iid, forge)
		b.disabled = why != ""
		_key(row, b, cost)
		if why != "":
			row.add_child(_wrap(why, 14, Kit.dim(), true))
		_put(page, row)


func _say(msg: String) -> void:
	confirm_salvage = ""
	dynasty._say(msg)
	if on_change.is_valid():
		on_change.call()
	_build()
	note.text = msg
