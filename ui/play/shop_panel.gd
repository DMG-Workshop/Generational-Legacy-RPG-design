## Town shops: forge, store and temple; the heir's gear and pack.
extends Control

const Kit := preload("res://ui/play/ui_kit.gd")
const PanelSkin := preload("res://ui/play/panel_skin.gd")
const ItemIcon := preload("res://ui/play/item_icon.gd")
const UiSettings := preload("res://ui/play/ui_settings.gd")

const TAB_NAMES := {"forge": "Forge", "store": "Store", "temple": "Temple", "black_market": "Black Market", "gear": "Gear"}
const TAB_NOTES := {
	"forge": "Weapons and armor, hammered out to order.",
	"store": "Rings, charms, remedies and curiosities.",
	"temple": "Blessed trinkets, cures, and the priests' services.",
	"black_market": "Cheap, quiet, no questions. Each deal stains the house's name.",
	"gear": "What the heir wears and carries. Gear passes to the next heir.",
}
const TIER_COLORS := ["#e8e4f0", "#e8e4f0", "#7fb7ff", "#c58fe8", "#ffd75e"]
const SLOT_HEADERS := {"weapon": "Weapons", "armor": "Armor", "trinket": "Trinkets", "remedy": "Remedies", "toxin": "Toxins", "vial": "Plague Vials"}
const LEFT_W := 370
const COMPACT_LEFT_W := 230

var dynasty: GameDynasty
var on_change: Callable   # call after anything that changes the dynasty; the life screen refreshes
var start_tab := ""       # the tab to open on, when the town has it (a shopkeeper sends the heir to their own)
var gear_only := false    # just the Gear tab: opened from the life screen anywhere, shop or not

var tab: String = ""
var gold_label: Label
var price_label: Label
var note: Label
var tab_scroll: ScrollContainer
var tabs: HFlowContainer
var tab_note: Label
var scroll: ScrollContainer
var rows: VBoxContainer
var side: VBoxContainer
var gem_pick: String = ""       # the piece chosen for gem work (GameGems)
var ench_pick: String = ""      # the made piece chosen on an enchanting shop's tab (GameEnchant)
var confirm_sell: String = ""   # a unique item waiting for a second click before it is sold
var confirm_drop: String = ""   # a piece of gear waiting for a second click before it is left behind
var left_w := LEFT_W
var compact := false            # a narrow screen: no side panel, the heir's numbers in one line
var stats_line: Label


func _ready() -> void:
	var v := Kit.overlay(self, "Gear of %s" % dynasty.heir.name if gear_only else "Shops of %s" % dynasty.world.here()["name"])
	compact = Kit.overlay_room(self) < 1170.0   # rows at full width plus the side panel
	if compact:
		left_w = COMPACT_LEFT_W
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 18)
	v.add_child(top)
	gold_label = Kit.label("", 20, Kit.ACCENT)
	top.add_child(gold_label)
	price_label = Kit.label("", 14, Kit.dim())
	price_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(price_label)
	note = Kit.label("", 14, Kit.TEXT)
	note.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	note.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART   # a bargain's reveal runs long
	note.max_lines_visible = 2
	note.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	note.custom_minimum_size = Vector2(100, 0)
	top.add_child(note)

	var tab_row := HBoxContainer.new()
	tab_row.add_theme_constant_override("separation", 8)
	v.add_child(tab_row)
	tabs = HFlowContainer.new()   # a big town has many shops: the tabs wrap
	tabs.add_theme_constant_override("h_separation", 8)
	tabs.add_theme_constant_override("v_separation", 4)
	tabs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tab_scroll = ScrollContainer.new()   # many tabs wrap in a box of two rows that scrolls, so a big town never pushes the page off the screen
	tab_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	tab_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tab_scroll.custom_minimum_size = Vector2(120, 42)
	tab_scroll.add_child(tabs)
	tab_row.add_child(tab_scroll)
	tab_note = Kit.label("", 14, Kit.dim())
	tab_note.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	tab_note.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tab_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tab_note.custom_minimum_size.x = 120
	tab_row.add_child(tab_note)
	stats_line = Kit.label("", 13, Kit.TEXT)
	stats_line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	stats_line.visible = compact
	v.add_child(stats_line)

	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 12)
	v.add_child(body)
	scroll = ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body.add_child(scroll)
	rows = VBoxContainer.new()
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rows.add_theme_constant_override("separation", 6)
	scroll.add_child(rows)
	var sp := PanelSkin.row(self)
	sp.custom_minimum_size = Vector2(300, 0)
	sp.visible = not compact
	body.add_child(sp)
	var side_scroll := ScrollContainer.new()   # a short screen scrolls the worn list and stats
	side_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sp.add_child(side_scroll)
	side = VBoxContainer.new()
	side.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	side.add_theme_constant_override("separation", 4)
	side_scroll.add_child(side)

	var shops := _shops()
	tab = shops[0] if not shops.is_empty() and not gear_only else "gear"
	if start_tab != "" and start_tab in shops and not gear_only and not GameShops.is_shop(start_tab):
		tab = start_tab
	_rebuild()


## Every shop of the town: the six old services, then the new shops. Opened by a shopkeeper of a new shop, just that shop.
func _shops() -> Array:
	if start_tab != "" and GameShops.is_shop(start_tab) and dynasty.world.has_service(start_tab) and not gear_only:
		return [start_tab]
	var all: Array = GameItems.shops_here(dynasty)
	all.append_array(GameShops.here(dynasty))
	return all


func _tab_name(t: String) -> String:
	return GameShops.tab_of(t) if GameShops.is_shop(t) else str(TAB_NAMES[t])


func _tab_note(t: String) -> String:
	if not GameShops.is_shop(t):
		return str(TAB_NOTES[t])
	var goods := {"item": [], "material": []}
	for e in GameShops.stock(dynasty, t):
		if goods.has(str(e["kind"])):
			(goods[str(e["kind"])] as Array).append(str(e["id"]))
	var farms := GameFarmland.shop_note(dynasty, goods["item"], goods["material"])   # what the town's farms make of the prices here
	return str(GameShops.def(t)["note"]) if farms == "" else "%s %s" % [GameShops.def(t)["note"], farms]


func _show(t: String) -> void:
	tab = t
	confirm_sell = ""
	scroll.scroll_vertical = 0
	_rebuild()


func _rebuild() -> void:
	var h := dynasty.heir
	gold_label.text = "Gold %s" % GameText.num(h.gold)
	price_label.text = _price_text()
	Kit.clear(tabs)
	tabs.visible = not gear_only
	for t in ([] if gear_only else _shops()) + ["gear"]:
		var tt: String = t
		var b := Kit.button(_tab_name(tt), func(): _show(tt), Vector2(110 if not compact else 92, 34))
		b.toggle_mode = true
		b.button_pressed = tt == tab
		PanelSkin.tab_button(self, b)
		tabs.add_child(b)
	tab_note.text = _tab_note(tab)
	tab_scroll.custom_minimum_size.y = 42.0 if tabs.get_child_count() <= 5 else 88.0
	tab_scroll.visible = not gear_only
	var keep := scroll.scroll_vertical
	Kit.clear(rows)
	match tab:
		"gear":
			_build_gear()
		"temple":
			_build_temple()
			_build_cures()
			_build_wares("temple")
		"store":
			_build_potions()
			_build_wares(tab)
		_:
			if GameShops.is_shop(tab):
				_build_shop(tab)
			else:
				if tab == "forge":
					_build_mend()
				_build_wares(tab)
				if tab == "forge":
					_build_gems("forge")
	_build_side()
	_restore_scroll.call_deferred(keep)


func _restore_scroll(v: int) -> void:
	if is_inside_tree():
		await get_tree().process_frame
		scroll.scroll_vertical = v


func _price_text() -> String:
	if _shops().is_empty():
		return "no merchants in %s" % dynasty.world.here()["name"]
	var parts: Array = ["shop tier %d" % GameItems.shop_tier(dynasty)]
	var persuasion := GameItems.persuasion(dynasty)
	if persuasion > 0.0:
		parts.append("persuasion -%d%%" % int(round(persuasion * 100.0)))
	elif persuasion < 0.0:
		parts.append("wary merchants +%d%%" % int(round(-persuasion * 100.0)))
	var infamy := dynasty.echo_total("infamy")
	if infamy > 0.0:
		parts.append("infamy +%d%%" % int(round(infamy * 100.0)))
	return "  -  ".join(parts)


## Act on the dynasty, record the result and refresh everything that shows it.
func _act(msg: String) -> void:
	confirm_sell = ""
	confirm_drop = ""
	dynasty._say(msg)
	note.text = msg
	note.tooltip_text = msg
	if on_change.is_valid():
		on_change.call()
	if is_inside_tree():
		_rebuild()


## Unique gear asks for a second click: it can never be bought back.
func _sell(id: String) -> void:
	if GameItems.item_def(id).get("unique", false) and confirm_sell != id:
		confirm_sell = id
		_rebuild()
		return
	confirm_sell = ""
	_act(GameItems.sell(dynasty, id))


func _drop(id: String) -> void:
	if GameItems.stack_max(id) <= 0 and confirm_drop != id:
		confirm_drop = id
		_rebuild()
		return
	confirm_drop = ""
	_act(GameCarry.drop(dynasty, id))


# ---------------------------------------------------------------- tabs

func _build_wares(service: String) -> void:
	var h := dynasty.heir
	var stock := GameItems.stock(dynasty, service)
	if service == "temple":
		rows.add_child(_section("Wares"))
	if stock.is_empty():
		rows.add_child(Kit.label("Nothing on the shelves.", 15, Kit.dim()))
	var kinds := {}
	for id in stock:
		kinds[GameItems.kind_of(id)] = true
	var last_slot := ""
	for id in stock:
		var iid: String = id
		if kinds.size() > 1 and GameItems.kind_of(iid) != last_slot:
			last_slot = GameItems.kind_of(iid)
			rows.add_child(_section(SLOT_HEADERS.get(last_slot, last_slot.capitalize())))
		var cost := GameItems.price(dynasty, iid)
		var stack := GameItems.stack_max(iid)
		var owned := GameItems.owns(h, iid) if stack <= 0 else GameItems.count(h, iid) >= stack
		var b := Kit.button(("Owned" if stack <= 0 else "Full") if owned else "Buy", func(): _act(GameItems.buy(dynasty, iid)), Vector2(96, 34))
		b.disabled = owned or h.gold < cost
		if not owned and h.gold < cost:
			b.tooltip_text = "You need %s more gold." % GameText.num(cost - h.gold)
		rows.add_child(_item_row(iid, "%sg" % GameText.num(cost), [b], "", Kit.ACCENT if owned else _afford(cost)))


## The forge's mending (GameWear): a row for each worn weapon or piece of armour the heir has, its condition and the price. Nothing at all
## while there is nothing to mend.
func _build_mend() -> void:
	var pieces := GameWear.worn_pieces(dynasty)
	if pieces.is_empty():
		return
	rows.add_child(_section(GameWear.text("mend_head")))
	for id in pieces:
		var iid: String = id
		var cost := GameWear.cost(dynasty, iid)
		var why := GameWear.why_not(dynasty, iid)
		var b := Kit.button(GameWear.text("btn_mend"), func(): _act(str(GameWear.repair(dynasty, iid)["text"])), Vector2(96, 34))
		b.name = "Mend"
		b.disabled = why != ""
		b.tooltip_text = why
		var sub := GameWear.text("heirloom") if GameWear.is_heirloom(iid) else GameWear.text("mend_note")
		rows.add_child(_service_row(GameItems.item_name(iid), sub, GameWear.line(dynasty, iid), "%sg" % GameText.num(cost), Kit.bad() if GameWear.is_bad(dynasty.heir, iid) else Kit.TEXT, sub, b, _afford(cost)))


## Gem work (GameGems): a piece is chosen, then its gems are taken out or those of the pack set in it. A gem-cutter or jeweller also cuts raw
## stones and joins gems. A forge shows nothing while the heir carries no gem and has none set.
func _build_gems(shop: String) -> void:
	var h := dynasty.heir
	var cutter := GameGems.is_cutter(shop)
	var stones := GameGems.carried(dynasty)
	if not cutter and stones.is_empty() and h.gems.is_empty():
		return
	rows.add_child(_section(GameGems.text("head")))
	rows.add_child(_wrap(Kit.label(GameGems.text("about"), 14, Kit.dim())))
	if cutter:
		_build_cutting(shop, stones)
	var pcs := GameGems.pieces(dynasty)
	if pcs.is_empty():
		rows.add_child(Kit.label(GameGems.text("no_gear", {"h": h.name}), 15, Kit.dim()))
		return
	if gem_pick not in pcs:
		gem_pick = str(pcs[0])
	for p in pcs:
		var pid: String = p
		var chosen := pid == gem_pick
		var pb := Kit.button(GameGems.text("btn_chosen" if chosen else "btn_choose"), func(): gem_pick = pid; _rebuild(), Vector2(96, 34))
		pb.name = "GemPick"
		pb.disabled = chosen
		rows.add_child(_service_row(GameItems.item_name(pid), GameGems.text("worn" if pid in h.equipment.values() else "carried"), GameGems.line(h, pid), "", Kit.ACCENT if chosen else Kit.TEXT, "", pb))
		if chosen:
			for g in GameGems.in_piece(h, pid):
				_gem_row(str(g), "btn_take", "GemTake", GameGems.fee(dynasty, str(g), "take_share"), GameGems.why_not_take(dynasty, shop, pid, str(g)), func(): _act(str(GameGems.take_out(dynasty, shop, pid, str(g))["text"])))
			if stones.is_empty():
				rows.add_child(Kit.label(GameGems.text("no_gems", {"h": h.name}), 14, Kit.dim()))
			for g in stones:
				_gem_row(str(g), "btn_set", "GemSet", GameGems.fee(dynasty, str(g), "set_share"), GameGems.why_not_set(dynasty, shop, pid, str(g)), func(): _act(str(GameGems.set_gem(dynasty, shop, pid, str(g))["text"])))


func _build_cutting(shop: String, stones: Array) -> void:
	for m in GameGems.raw(dynasty):
		var mat: String = m
		var item := str(GameGems.kind(mat)["item"])
		_gem_row(item, "btn_cut", "GemCut", GameGems.cut_fee(dynasty, mat), GameGems.why_not_cut(dynasty, shop, mat), func(): _act(str(GameGems.cut(dynasty, shop, mat)["text"])),
			"%s: %s" % [GameGems.text("cut_head"), GameMaterials.name_of(mat)], GameGems.text("cut_note", {"n": GameCraft.have(dynasty, mat)}))
	for g in stones:
		var gid: String = g
		var made := GameGems.next_id(gid)
		var held := dynasty.heir.inventory.count(gid)
		if made == "" or held < 2:
			continue
		_gem_row(gid, "btn_combine", "GemJoin", GameGems.fee(dynasty, made, "combine_share"), GameGems.why_not_combine(dynasty, shop, gid), func(): _act(str(GameGems.combine(dynasty, shop, gid)["text"])),
			"%s: %s" % [GameGems.text("combine_head"), GameItems.item_name(gid)], GameGems.text("combine_note", {"n": int(GameGems.setting("combine")), "have": held, "next": GameItems.item_name(made)}))


func _gem_row(gem: String, btn: String, id: String, cost: int, why: String, on: Callable, title: String = "", sub: String = "") -> void:
	var b := Kit.button(GameGems.text(btn), on, Vector2(96, 34))
	b.name = id
	b.disabled = why != ""
	b.tooltip_text = why
	var n := dynasty.heir.inventory.count(gem)
	var head := title if title != "" else GameItems.item_name(gem) + ("  x%d" % n if n > 1 and id == "GemSet" else "")
	rows.add_child(_service_row(head, sub if sub != "" else why, GameItems.describe_effects(GameGems.effects(gem)), "%sg" % GameText.num(cost), ItemIcon.color_of(gem), "", b, _afford(cost)))


## One of the new shops: what is on its shelves today, its services, and what it buys from the pack and the stores.
func _build_shop(shop: String) -> void:
	var h := dynasty.heir
	var sdef := GameShops.def(shop)
	rows.add_child(_section("%s - %s" % [GameShops.name_of(shop), "open until %02d:00" % int(sdef["hours"][1])]))
	if not GameShops.is_open(dynasty, shop):   # the shop keeps its hours (GameShops.shut_line): nothing to buy or sell until it opens
		rows.add_child(Kit.label(GameShops.text("shut_tab", {"opens": GameShops.opens_text(shop), "closes": GameShops.closes_text(shop)}), 15, Kit.dim()))
		return
	var soon := GameShops.closing_soon(dynasty, shop)
	if soon != "":
		rows.add_child(Kit.label(soon, 14, Kit.dim()))
	var shelf := GameShops.stock(dynasty, shop)
	if shelf.is_empty():
		rows.add_child(Kit.label(GameShops.text("no_stock", {"shop": GameShops.name_of(shop)}), 15, Kit.dim()))
	for e in shelf:
		var ent: Dictionary = e
		var key := str(ent["key"])
		var cost := GameShops.price(dynasty, shop, ent)
		match str(ent["kind"]):
			"item":
				var iid := str(ent["id"])
				var stack := GameItems.stack_max(iid)
				var owned := GameItems.owns(h, iid) if stack <= 0 else GameItems.count(h, iid) >= stack
				var b := Kit.button(("Owned" if stack <= 0 else "Full") if owned else "Buy", func(): _act(GameShops.buy(dynasty, shop, key)), Vector2(96, 34))
				b.disabled = owned or h.gold < cost
				if not owned and h.gold < cost:
					b.tooltip_text = "You need %s more gold." % GameText.num(cost - h.gold)
				rows.add_child(_item_row(iid, "%sg" % GameText.num(cost), [b], "", Kit.ACCENT if owned else _afford(cost)))
			_:
				var b2 := Kit.button("Buy", func(): _act(GameShops.buy(dynasty, shop, key)), Vector2(96, 34))
				var why := GameFarm.why_not_buy(dynasty, str(ent["id"])) if str(ent["kind"]) == "animal" else (GameMount.buy_why(dynasty, str(ent["id"]), cost) if str(ent["kind"]) == "mount" else "")
				b2.disabled = h.gold < cost or why != ""
				if why != "":
					b2.tooltip_text = why
				var what := "Raw material for crafting" if str(ent["kind"]) == "material" else ("Grown and broken to the saddle; kept at the family's ranch" if str(ent["kind"]) == "mount" else "Kept at the family's ranch")
				rows.add_child(_service_row(GameShops.entry_name(ent).capitalize() if str(ent["kind"]) == "material" else GameShops.entry_name(ent), what, "", "%sg" % GameText.num(cost), Kit.TEXT, "", b2, _afford(cost)))
	if not GameCasting.rows(shop).is_empty():
		_build_casting(shop)
	if not GameEnchant.row(shop).is_empty():
		_build_enchant(shop)
	if GameGems.is_cutter(shop):
		_build_gems(shop)
	if shop in GameWoods.setting("saw_shops"):
		_build_saw()
	if not GameAirship.row(shop).is_empty():
		_build_airship()
	if not GameBoat.row(shop).is_empty():
		_build_boat()
	for sv in sdef.get("services", []):
		if str(sv.get("kind", "")) != "":
			continue   # casting and enchanting have their own sections above
		var sid := str(sv["id"])
		var sc := GameShops.service_price(dynasty, sv)
		var sb := Kit.button("Pay", func(): _act(GameShops.serve(dynasty, shop, sid)), Vector2(96, 34))
		sb.disabled = h.gold < sc
		rows.add_child(_service_row(str(sv["name"]), str(sv["desc"]), "", "%sg" % GameText.num(sc), Kit.TEXT, "", sb, _afford(sc)))
	var sell_items := GameShops.sellable(dynasty, shop)
	var sell_mats := GameShops.sellable_materials(dynasty, shop)
	rows.add_child(_section("Sell to %s" % GameShops.name_of(shop)))
	if sell_items.is_empty() and sell_mats.is_empty():
		rows.add_child(Kit.label("Nothing in the pack or the stores that this shop buys.", 14, Kit.dim()))
	for id in sell_items:
		var iid2: String = id
		var bsell := Kit.button("Sell", func(): _act(GameShops.sell(dynasty, shop, iid2)), Vector2(96, 34))
		rows.add_child(_item_row(iid2, "sells %sg" % GameText.num(GameShops.sell_price(dynasty, shop, iid2)), [bsell]))
	for m in sell_mats:
		var mid := str(m["id"])
		var mb := Kit.button("Sell all", func(): _act(GameShops.sell_material(dynasty, shop, mid, 9999)), Vector2(96, 34))
		rows.add_child(_service_row("%s x%d" % [GameMaterials.name_of(mid), int(m["have"])], "From the family's stores.", "", "%sg each" % GameText.num(int(m["price"])), Kit.TEXT, "", mb))


## The shipwright's airships (GameAirship): each hull to buy for gold or to build from the stores and a fee, each key shut with the reason
## as text under it; once the family owns one, where it is moored.
func _build_airship() -> void:
	rows.add_child(_section(GameAirship.text("shop_title")))
	rows.add_child(_wrap(Kit.label(GameAirship.text("shop_note"), 14, Kit.dim())))
	if GameAirship.owned(dynasty):
		var kind := str(dynasty.airship["kind"])
		rows.add_child(_wrap(Kit.label(GameAirship.text("owned_line", {"hull": GameAirship.hull_name(kind), "ship": GameAirship.ship_name(dynasty), "town": GameTravel.name_of(GameAirship.moored(dynasty))}), 15, Kit.good())))
		return
	for hl in GameAirship.hulls():
		var kind := str(hl["id"])
		var cost := GameAirship.price(dynasty, kind)
		var bb := Kit.button(GameAirship.text("btn_buy"), func(): _act(str(GameAirship.buy(dynasty, kind)["text"])), Vector2(96, 34))
		bb.name = "BuyAirship_" + kind
		var why_buy := GameAirship.refusal(dynasty, kind, false)
		bb.disabled = why_buy != ""
		rows.add_child(_service_row(GameAirship.hull_name(kind).capitalize(), GameAirship.text("row_buy", {"hull": GameAirship.hull_name(kind), "about": str(hl["about"]), "gold": GameText.num(cost), "speed": GameText.num(GameAirship.tiles_per_day(kind)), "upkeep": GameText.num(GameAirship.upkeep(dynasty, kind))}), "", "%sg" % GameText.num(cost), Kit.TEXT, "", bb, _afford(cost)))
		if why_buy != "":
			rows.add_child(_wrap(Kit.label(why_buy, 13, Kit.dim())))
		var fee := GameAirship.build_fee(dynasty, kind)
		var bd := Kit.button(GameAirship.text("btn_build"), func(): _act(str(GameAirship.build(dynasty, kind)["text"])), Vector2(96, 34))
		bd.name = "BuildAirship_" + kind
		var why_build := GameAirship.refusal(dynasty, kind, true)
		bd.disabled = why_build != ""
		rows.add_child(_service_row(GameAirship.hull_name(kind).capitalize(), GameAirship.text("row_build", {"hull": GameAirship.hull_name(kind), "need": GameAirship.need_text(kind), "gold": GameText.num(fee)}), "", "%sg" % GameText.num(fee), Kit.TEXT, "", bd, _afford(fee)))
		if why_build != "":
			rows.add_child(_wrap(Kit.label(why_build, 13, Kit.dim())))


## The shipwright's boats (GameBoat): each hull to buy for gold or to build from the stores and a fee, each key shut with the reason as text
## under it; once the family owns one, her name.
func _build_boat() -> void:
	rows.add_child(_section(GameBoat.text("shop_title")))
	rows.add_child(_wrap(Kit.label(GameBoat.text("shop_note"), 14, Kit.dim())))
	if GameBoat.owned(dynasty):
		var kind := GameBoat.kind_of(dynasty)
		rows.add_child(_wrap(Kit.label(GameBoat.text("owned_line", {"hull": GameBoat.hull_name(kind), "ship": GameBoat.ship_name(dynasty)}), 15, Kit.good())))
		return
	for hl in GameBoat.hulls():
		var kind := str(hl["id"])
		var cost := GameBoat.price(dynasty, kind)
		var bb := Kit.button(GameBoat.text("btn_buy"), func(): _act(str(GameBoat.buy(dynasty, kind)["text"])), Vector2(96, 34))
		bb.name = "BuyBoat_" + kind
		var why_buy := GameBoat.refusal(dynasty, kind, false)
		bb.disabled = why_buy != ""
		rows.add_child(_service_row(GameBoat.hull_name(kind).capitalize(), GameBoat.text("row_buy", {"hull": GameBoat.hull_name(kind), "about": str(hl["about"]), "gold": GameText.num(cost), "speed": GameText.num(GameBoat.tiles_per_day(kind))}), "", "%sg" % GameText.num(cost), Kit.TEXT, "", bb, _afford(cost)))
		if why_buy != "":
			rows.add_child(_wrap(Kit.label(why_buy, 13, Kit.dim())))
		var fee := GameBoat.build_fee(dynasty, kind)
		var bd := Kit.button(GameBoat.text("btn_build"), func(): _act(str(GameBoat.build(dynasty, kind)["text"])), Vector2(96, 34))
		bd.name = "BuildBoat_" + kind
		var why_build := GameBoat.refusal(dynasty, kind, true)
		bd.disabled = why_build != ""
		rows.add_child(_service_row(GameBoat.hull_name(kind).capitalize(), GameBoat.text("row_build", {"hull": GameBoat.hull_name(kind), "need": GameBoat.need_text(kind), "gold": GameText.num(fee)}), "", "%sg" % GameText.num(fee), Kit.TEXT, "", bd, _afford(fee)))
		if why_build != "":
			rows.add_child(_wrap(Kit.label(why_build, 13, Kit.dim())))


## The carpenter's saw (GameWoods.saw): each wood in the stores, what it saws into and the fee, with a Saw all button.
func _build_saw() -> void:
	rows.add_child(_section("Saw logs into planks"))
	var woods := GameWoods.sawable(dynasty)
	if woods.is_empty():
		rows.add_child(Kit.label("No logs in the stores. Fell trees with an axe (key 0) and bring them here.", 14, Kit.dim()))
	for m in woods:
		var mid := str(m)
		var n := GameCraft.have(dynasty, mid)
		var plan := GameWoods.saw_plan(dynasty, mid, n)
		var b := Kit.button("Saw all", func(): _act(GameWoods.saw(dynasty, mid, n)), Vector2(96, 34))
		b.disabled = not bool(plan["ok"])
		if not bool(plan["ok"]):
			b.tooltip_text = str(plan["why"])
		var into := "%d %s" % [int(plan["planks"]), GameMaterials.name_of(str(plan["plank"])).to_lower()]
		rows.add_child(_service_row("%s logs x%d" % [GameMaterials.name_of(mid), n], "Sawn into %s." % into, "", "%sg" % GameText.num(int(plan["fee"])), Kit.TEXT, "", b, _afford(int(plan["fee"]))))


## A casting shop's section (GameCasting): the spells it will cast for the party, each with what it does, the price and a Cast button (disabled
## with the reason as text: no gold, nothing to mend, no sickness, on cooldown until tomorrow); the blessing now laid on the party is named.
func _build_casting(shop: String) -> void:
	var h := dynasty.heir
	rows.add_child(_section("Spells"))
	var bl := GameCasting.blessing(dynasty)
	if not bl.is_empty():
		rows.add_child(Kit.label("Laid on the party for the next fight: %s." % str(GameCasting.spell(str(bl["spell"])).get("name", bl["spell"])), 14, Kit.dim()))
	for sv in GameCasting.rows(shop):
		var sid := str(sv["id"])
		var plan := GameCasting.plan(dynasty, shop, sid)
		var cb := Kit.button("Cast", func(): _act(GameCasting.cast(dynasty, shop, sid)), Vector2(96, 34))
		cb.name = "CastSpell"
		cb.disabled = not bool(plan["ok"])
		if not bool(plan["ok"]):
			cb.tooltip_text = str(plan["why"])
		var sp := GameCasting.spell(str(sv["spell"]))
		rows.add_child(_service_row(str(sv["name"]), str(sp.get("text", sv["desc"])), GameCasting.kind_of(str(sv["spell"])).capitalize(), "%sg" % GameText.num(int(plan["price"])), Kit.TEXT, "", cb, _afford(int(plan["price"]))))

## An enchanting shop's section (GameEnchant): the made pieces the heir has, and for the one chosen the affixes that could be bound into it,
## each with the essences held, the fee and a button; an affix with no essence held can be bought outright. Every refusal is shown as text.
func _build_enchant(shop: String) -> void:
	var h := dynasty.heir
	rows.add_child(_section("Enchanting"))
	var pcs := GameEnchant.pieces(dynasty)
	if pcs.is_empty():
		rows.add_child(Kit.label("%s carries no made piece to enchant." % h.name, 15, Kit.dim()))
		return
	var known := false
	for p in pcs:
		if str(p["id"]) == ench_pick:
			known = true
	if not known:
		ench_pick = ""
	rows.add_child(Kit.label("Stores: %s." % GameCraft.describe(dynasty), 14, Kit.dim()))
	for p in pcs:
		var pid := str(p["id"])
		var why := GameEnchant.why_not_piece(dynasty, shop, pid)
		var fee := GameEnchant.price(dynasty, shop, pid)
		var chosen := pid == ench_pick
		var pb := Kit.button("Chosen" if chosen else "Choose", func(): ench_pick = pid; _rebuild(), Vector2(96, 34))
		pb.name = "EnchantPick"
		pb.disabled = why != "" or chosen
		if why != "":
			pb.tooltip_text = why
		var sub := ("worn. " if str(p["worn"]) != "" else "") + (why if why != "" else "Binds one more affix.")
		rows.add_child(_service_row(GameItems.item_name(pid), sub, GameLoot.rarity_name(pid), ("%sg" % GameText.num(fee)) if why == "" else "", Kit.TEXT, "", pb, _afford(fee)))
	if ench_pick == "":
		return
	for o in GameEnchant.options(dynasty, ench_pick):
		var aid := str(o["id"])
		var plan := GameEnchant.plan(dynasty, shop, ench_pick, aid)
		var eb := Kit.button("Enchant", func(): var pid2 := ench_pick; _act(GameEnchant.apply(dynasty, shop, pid2, aid)), Vector2(96, 34))
		eb.name = "EnchantApply"
		eb.disabled = not bool(plan["ok"])
		if not bool(plan["ok"]):
			eb.tooltip_text = str(plan["why"])
		var chance := float(plan["fail"])
		var effect := "%d essence%s held%s" % [int(o["have"]), "" if int(o["have"]) == 1 else "s", ("  -  %d%% to fail" % int(round(chance * 100.0))) if chance > 0.0 else ""]
		rows.add_child(_service_row(str(o["name"]), "Becomes %s." % str(plan["new_name"]) if str(plan["new_name"]) != "" else "", effect, "%sg" % GameText.num(int(plan["fee"])), Kit.TEXT, "", eb, _afford(int(plan["fee"]))))
		if int(o["have"]) < 1:
			var ep := GameEnchant.essence_price(dynasty, shop, aid)
			var bb := Kit.button("Buy essence", func(): _act(GameEnchant.buy_essence(dynasty, shop, aid)), Vector2(110, 34))
			bb.name = "EnchantBuyEssence"
			bb.disabled = h.gold < ep
			rows.add_child(_service_row("Essence of %s" % str(o["name"]).to_lower(), "Bought outright.", "", "%sg" % GameText.num(ep), Kit.TEXT, "", bb, _afford(ep)))


## The store sells healing potions too (the same `GameDynasty.buy_potion` as the life screen's Potion button, at the same price).
func _build_potions() -> void:
	var h := dynasty.heir
	var price := dynasty.potion_price()
	rows.add_child(_section("Potions"))
	var b := Kit.button("Buy", func(): _act(dynasty.buy_potion()), Vector2(96, 34))
	b.name = "BuyPotion"
	b.disabled = h.gold < price
	rows.add_child(_service_row("Healing potion", "%s holds %d." % [h.name, h.potions], "Heals in a fight", "%sg" % GameText.num(price), Kit.TEXT, "Drunk in a fight to restore health.", b, _afford(price)))


func _build_temple() -> void:
	var h := dynasty.heir
	rows.add_child(_section("Services"))
	var curses := GameItems.curses_on(h)
	var cost := GameItems.cleanse_price(dynasty)
	if curses.is_empty():
		rows.add_child(_service_row("Cleansing", "No curse lies on %s." % h.name, "", "", Kit.TEXT, "", null))
	for t in curses:
		var tid: String = t
		var dormant := tid not in h.traits
		var b := Kit.button("Cleanse", func(): _act(GameItems.cleanse(dynasty, tid)), Vector2(96, 34))
		b.disabled = h.gold < cost
		var title := "%s%s" % [GameData.trait_name(tid), "  (dormant)" if dormant else ""]
		var what := "Gone for good; later children are spared."
		rows.add_child(_service_row(title, str(GameData.trait_def(tid).get("description", "")), what, "%sg" % GameText.num(cost), Kit.bad(), Kit.trait_tooltip(tid), b, _afford(cost)))
	var pcost := GameItems.prayer_price(dynasty)
	var pb := Kit.button("Pray", func(): _act(GameItems.pray(dynasty)), Vector2(96, 34))
	pb.disabled = not GameItems.can_pray(dynasty) or h.gold < pcost
	var floor_pct := int(round(float(GameData.bal("fate_min")) * 100.0))
	var drop := int(round(float(GameData.bal("prayer_fate_drop")) * 100.0))
	var fate_now := "Fate Value %d%%; prayer cannot take it below %d%%." % [int(round(h.fate_value * 100.0)), floor_pct]
	var effect := "-%d%% Fate Value" % drop
	if GameItems.trials_left(h) == 0:
		effect = "No trials left to face"
	elif not GameItems.can_pray(dynasty):
		effect = "Fate is as light as it gets"
	rows.add_child(_service_row("Prayer", fate_now, effect, "%sg" % GameText.num(pcost), Kit.TEXT, "A lower Fate Value makes failure at life's milestones less likely.", pb, _afford(pcost)))
	var c := GameItems.temple_uses(dynasty, "cleanse")
	var p := GameItems.temple_uses(dynasty, "prayer")
	rows.add_child(Kit.label("This life: %d cleansing%s, %d prayer%s. Each costs more than the last." % [c, "" if c == 1 else "s", p, "" if p == 1 else "s"], 13, Kit.dim()))


## The priests cure any sickness outright; the price grows with how far it has gone.
func _build_cures() -> void:
	var h := dynasty.heir
	rows.add_child(_section("Healing"))
	if h.diseases.is_empty():
		rows.add_child(_service_row("Cure", "%s is in good health." % h.name, "", "", Kit.TEXT, "", null))
	for e in h.diseases:
		var id: String = e["id"]
		var info := GameDisease.describe_entry(e)
		var cost := GameDisease.cure_price(dynasty, id)
		var b := Kit.button("Cure", func(): _act(GameDisease.temple_cure(dynasty, id)), Vector2(96, 34))
		b.disabled = h.gold < cost
		b.tooltip_text = "The priests cure it at once."
		var title := "%s: %s (stage %d of %d)" % [info["name"], info["stage_name"], info["stage"], info["stages"]]
		var outlook: String = info["outlook"]
		rows.add_child(_service_row(title, info["effects"], outlook.left(1).to_upper() + outlook.substr(1) + ".", "%sg" % GameText.num(cost), Kit.bad(), "%s\n%s" % [info["name"], info["description"]], b, _afford(cost)))
	for m in dynasty.party.members:
		var u := dynasty.party.sick_body(dynasty, m)
		for e in u.diseases:
			var mid: String = m["id"]
			var id: String = e["id"]
			var info := GameDisease.describe_entry(e)
			var cost := GameDisease.cure_price(dynasty, id, u)
			var b := Kit.button("Cure", func(): _act(GamePlague.cure_companion(dynasty, mid, id)), Vector2(96, 34))
			b.disabled = h.gold < cost
			b.tooltip_text = "The priests cure %s at once." % m["name"]
			var title := "%s: %s, %s (stage %d of %d)" % [m["name"], info["name"], info["stage_name"], info["stage"], info["stages"]]
			var outlook: String = info["outlook"]
			rows.add_child(_service_row(title, info["effects"], outlook.left(1).to_upper() + outlook.substr(1) + ".", "%sg" % GameText.num(cost), Kit.bad(), "%s\n%s" % [info["name"], info["description"]], b, _afford(cost)))


func _build_gear() -> void:
	var h := dynasty.heir
	rows.add_child(_section("Worn"))
	for slot in GameItems.SLOTS:
		var s: String = slot
		var id := GameItems.equipped(h, s)
		var b := Kit.button("Take off", func(): _act(GameItems.unequip(dynasty, s)), Vector2(96, 34))
		b.disabled = id == ""
		if id == "":
			rows.add_child(_service_row(s.capitalize(), "Nothing worn.", "", "", Kit.dim(), "", b))
		else:
			rows.add_child(_item_row(id, "", [b], s.capitalize()))
	rows.add_child(_section("Pack"))
	if h.inventory.is_empty():
		rows.add_child(Kit.label("The pack is empty.", 15, Kit.dim()))
	var can_sell := not GameItems.shops_here(dynasty).is_empty()   # (the old shops buy gear; a new shop buys its own goods)
	var junk_hint := GameInventory.junk_hint(dynasty)
	if can_sell and junk_hint != "":   # spare gear no better than what is worn, sold in one go
		rows.add_child(Kit.button("Sell junk (%s)" % junk_hint, func(): _act(GameInventory.sell_junk(dynasty)), Vector2(0, 38)))
	var listed := {}
	for id in h.inventory:
		var iid: String = id
		if listed.has(iid):
			continue
		listed[iid] = true
		if GameItems.stack_max(iid) > 0:
			rows.add_child(_consumable_row(iid, can_sell))
			continue
		var eb := Kit.button("Equip", func(): _act(GameItems.equip(dynasty, iid)), Vector2(68, 34))
		eb.disabled = GameItems.slot_of(iid) not in GameItems.SLOTS
		var sb := Kit.button("Sell", func(): _sell(iid), Vector2(60, 34))
		sb.disabled = not can_sell
		if not can_sell:
			sb.tooltip_text = "No one in %s buys gear." % dynasty.world.here()["name"]
		if confirm_sell == iid:
			sb.text = "Sure?"
			sb.tooltip_text = "%s again to sell the %s. It cannot be bought back." % [Kit.click().capitalize(), GameItems.item_name(iid)]
		var db := Kit.button("Drop", func(): _drop(iid), Vector2(60, 34))
		if confirm_drop == iid:
			db.text = "Sure?"
			db.tooltip_text = "%s again to leave the %s behind. It cannot be picked up again." % [Kit.click().capitalize(), GameItems.item_name(iid)]
		else:
			db.tooltip_text = "Leave it behind to lighten the load."
		rows.add_child(_item_row(iid, "sells %sg" % GameText.num(GameItems.sell_price(dynasty, iid)), [eb, sb, db]))


## A stack of remedies, toxins or vials: one row with the count. Remedies are taken here;
## toxins and vials are for battle.
func _consumable_row(id: String, can_sell: bool) -> PanelContainer:
	var h := dynasty.heir
	var ub := Kit.button("Use", func(): _act(GameShops.use(dynasty, id) if GameShops.usable(id) else GameDisease.use_remedy(dynasty, id)), Vector2(60, 34))
	if GameShops.usable(id):
		ub.tooltip_text = GameItems.describe(id)
	elif GameDisease.remedy_power(id) > 0:
		var cures: String = ", ".join(GameDisease.treatable_by(id).map(func(x): return GameDisease.disease_name(x)))
		ub.disabled = GameDisease.remedy_target(h, id) == ""
		ub.tooltip_text = ("Nothing it treats ails %s. " % h.name if ub.disabled else "") + "Treats %s." % cures
	else:
		ub.disabled = true
		ub.tooltip_text = "Only in battle."
	var sb := Kit.button("Sell", func(): _act(GameItems.sell(dynasty, id)), Vector2(60, 34))
	sb.disabled = not can_sell
	if not can_sell:
		sb.tooltip_text = "No one in %s buys gear." % dynasty.world.here()["name"]
	var db := Kit.button("Drop", func(): _drop(id), Vector2(60, 34))
	db.tooltip_text = "Leave one behind to lighten the load."
	return _item_row(id, "sells %sg" % GameText.num(GameItems.sell_price(dynasty, id)), [ub, sb, db])


func _build_side() -> void:
	Kit.clear(side)
	var h := dynasty.heir
	stats_line.text = "%s: Attack %s  Magic %s  Defense %s  Dodge %d%%  Crit %d%%  HP %s / %s  MP %s / %s  Potions %d" % [h.name, GameText.num(int(h.attack_power())), GameText.num(int(h.magic_power())), GameText.num(int(h.defense())),
		int(round(h.dodge_chance() * 100.0)), int(round(h.crit_chance() * 100.0)), GameText.num(h.hp), GameText.num(h.max_hp()), GameText.num(h.mp), GameText.num(h.max_mp()), h.potions]
	side.add_child(Kit.label("Worn", 18, Kit.ACCENT))
	for slot in GameItems.SLOTS:
		var id := GameItems.equipped(h, slot)
		side.add_child(Kit.label("%s: %s" % [str(slot).capitalize(), GameItems.item_name(id) if id != "" else "-"], 14, Kit.TEXT if id != "" else Kit.dim()))
		if id != "":
			var e := _wrap(Kit.label("   " + GameItems.describe(id), 12, Kit.dim()))
			side.add_child(e)
			if GameWear.wear_of(h, id) > 0:
				side.add_child(_wrap(Kit.label("   " + GameWear.line(dynasty, id), 12, Kit.bad() if GameWear.is_bad(h, id) else Kit.dim())))
	side.add_child(HSeparator.new())
	side.add_child(Kit.label("%s, %s fighter" % [h.name, "a spell" if GameItems.fighting_style(h) == "magic" else "a weapon"], 15, Kit.ACCENT))
	side.add_child(Kit.label("Attack %s    Magic %s" % [GameText.num(int(h.attack_power())), GameText.num(int(h.magic_power()))], 14))
	side.add_child(Kit.label("Defense %s" % GameText.num(int(h.defense())), 14))
	side.add_child(Kit.label("Dodge %d%%    Crit %d%%" % [int(round(h.dodge_chance() * 100.0)), int(round(h.crit_chance() * 100.0))], 14))
	side.add_child(Kit.label("HP %s / %s" % [GameText.num(h.hp), GameText.num(h.max_hp())], 14))
	side.add_child(Kit.label("MP %s / %s" % [GameText.num(h.mp), GameText.num(h.max_mp())], 14))
	side.add_child(Kit.label("Potions %d    Pack %d item%s" % [h.potions, h.inventory.size(), "" if h.inventory.size() == 1 else "s"], 14))
	side.add_child(Kit.label("Carrying %s%s" % [GameCarry.summary(h), "  (over the limit)" if GameCarry.burdened(h) else ""], 14, Kit.bad() if GameCarry.burdened(h) else Kit.TEXT))
	if GameCarry.pace_note(h) != "":
		side.add_child(_wrap(Kit.label(GameCarry.pace_note(h), 12, Kit.bad())))
	if not h.diseases.is_empty():
		side.add_child(_wrap(Kit.label("Sick: %s" % GameDisease.status_text(h), 14, Kit.bad())))
	side.add_child(HSeparator.new())
	side.add_child(_wrap(Kit.label("Bought gear goes on at once if that slot is empty; otherwise it waits in the pack. Merchants buy back at a fraction of the price.", 12, Kit.dim())))
	PanelSkin.retint(self, side)


## Lines for the life screen's right-hand panel: what is worn, and how full the pack is.
static func summary_lines(d: GameDynasty) -> Array:
	var h := d.heir
	var worn: Array = []
	for slot in GameItems.SLOTS:
		if GameItems.equipped(h, slot) != "":
			worn.append(GameItems.item_name(GameItems.equipped(h, slot)))
	if worn.is_empty() and h.inventory.is_empty():
		return []
	var out: Array = [", ".join(worn) if not worn.is_empty() else "Nothing worn."]
	if not h.inventory.is_empty():
		out.append("Pack: %d item%s, carrying %s" % [h.inventory.size(), "" if h.inventory.size() == 1 else "s", GameCarry.summary(h)])
	return out


# ---------------------------------------------------------------- rows

func _section(text: String) -> Label:
	return Kit.label(text, 17, Kit.ACCENT)


func _wrap(l: Label) -> Label:
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(256, 0)
	return l


## One item: name and kind on the left, effects, a price and buttons on the right.
func _item_row(id: String, price_text: String, buttons: Array, slot_title: String = "", price_color: Color = Kit.ACCENT) -> PanelContainer:
	var def := GameItems.item_def(id)
	var tier := clampi(int(def.get("tier", 1)), 0, TIER_COLORS.size() - 1)
	var title := "%s: %s" % [slot_title, def.get("name", id)] if slot_title != "" else str(def.get("name", id))
	var stack := GameItems.stack_max(id)
	var have := GameItems.count(dynasty.heir, id)
	if stack > 0 and have > 0:
		title += "  x%d" % have
	var kind := GameItems.kind_of(id) + (", carry %d" % stack if stack > 0 else "")
	var sub := "Tier %d %s%s  -  %s" % [tier, kind, ", unique" if def.get("unique", false) else "", def.get("description", "")]
	var cond := GameWear.short(dynasty, id) if tab == "gear" or GameWear.wear_of(dynasty.heir, id) > 0 else ""   # ("" for what the heir does not have)
	if cond != "":
		sub = "%s  -  %s" % [cond.left(1).to_upper() + cond.substr(1), sub]
	var set_in := GameGems.line(dynasty.heir, id) if tab == "gear" else ""
	if set_in != "":
		sub = "%s  -  %s" % [set_in, sub]
	var effects := _effects_rich(def.get("effects", []))
	if (def.get("effects", []) as Array).is_empty() and def.has("note"):
		effects.text = GameItems.describe(id)
	return _row(title, Color(TIER_COLORS[tier]), sub, effects, price_text, buttons, "%s\n%s" % [def.get("name", id), def.get("description", "")], price_color)


func _service_row(title: String, sub: String, effect: String, price_text: String, color: Color, tip: String, button: Variant, price_color: Color = Kit.ACCENT) -> PanelContainer:
	var r := _style_rich(RichTextLabel.new())
	r.text = effect
	return _row(title, color, sub, r, price_text, [button] if button != null else [], tip, price_color)


## Prices the heir cannot pay show in red.
func _afford(cost: int) -> Color:
	return Kit.ACCENT if dynasty.heir.gold >= cost else Kit.bad()


func _row(title: String, color: Color, sub: String, middle: Control, price_text: String, buttons: Array, tip: String, price_color: Color = Kit.ACCENT) -> PanelContainer:
	var p := PanelSkin.row(self, Kit.PANEL)
	# A narrow room (a phone at 175% or 200% text) stacks the row: name and price on top, the effects under
	# them, the buttons in a wrapping line below. The wide layout is one line, as before.
	var narrow := Kit.overlay_room(self) < float(UiSettings.setting("narrow_rows_w"))
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 12)
	if narrow:
		var stack := VBoxContainer.new()
		stack.add_theme_constant_override("separation", 4)
		p.add_child(stack)
		stack.add_child(hb)
	else:
		p.add_child(hb)
	var left := VBoxContainer.new()
	left.add_theme_constant_override("separation", 0)
	left.custom_minimum_size = Vector2(0 if narrow else left_w, 0)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL if narrow else Control.SIZE_FILL
	left.mouse_filter = Control.MOUSE_FILTER_PASS
	left.tooltip_text = tip
	hb.add_child(left)
	var t := Kit.label(title, 16, color)
	t.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	t.custom_minimum_size = Vector2(0 if narrow else left_w, 0)
	left.add_child(t)
	if sub != "":
		var s := Kit.label(sub, 12, Kit.dim())
		s.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		s.custom_minimum_size = Vector2(0 if narrow else left_w, 0)
		left.add_child(s)
	middle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	middle.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if not narrow:
		hb.add_child(middle)
	var pr: Control
	if PanelSkin.on(self) and price_text != "":
		pr = PanelSkin.coin_text(self, price_text, price_color, 15)   # a gold coin beside the price
	else:
		var pl := Kit.label(price_text, 15, price_color)
		pl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		pr = pl
	pr.custom_minimum_size = Vector2(84, 0)
	pr.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hb.add_child(pr)
	var btn_parent: Control = hb
	if narrow:
		(hb.get_parent() as Container).add_child(middle)
		if not buttons.is_empty():
			var flow := HFlowContainer.new()
			flow.add_theme_constant_override("h_separation", 8)
			flow.add_theme_constant_override("v_separation", 6)
			hb.get_parent().add_child(flow)
			btn_parent = flow
	for b in buttons:
		(b as Control).size_flags_vertical = Control.SIZE_SHRINK_CENTER
		if PanelSkin.on(self) and b is Button:
			PanelSkin.dress_button(b)
		btn_parent.add_child(b)
	PanelSkin.retint(self, p)
	return p


## Effects as colored text: gains in green, drawbacks in red.
func _effects_rich(effects: Array) -> RichTextLabel:
	var parts: Array = []
	for e in effects:
		var col := Kit.good() if float(e["value"]) >= 0.0 else Kit.bad()
		parts.append("[color=#%s]%s[/color]" % [col.to_html(false), GameItems.effect_text(str(e["stat"]), float(e["value"]))])
	var r := _style_rich(RichTextLabel.new())
	r.text = ", ".join(parts) if not parts.is_empty() else Kit.quiet_bb("no effect")
	return r


func _style_rich(r: RichTextLabel) -> RichTextLabel:
	r.bbcode_enabled = true
	r.fit_content = true
	r.scroll_active = false
	r.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	r.custom_minimum_size = Vector2(160, 0)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.add_theme_font_size_override("normal_font_size", 14)
	r.add_theme_color_override("default_color", Kit.TEXT)
	return r
