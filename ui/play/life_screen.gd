## The between-battles hub: stats, family, journal and the action menu.
extends Control

const LessonOffer := preload("res://ui/play/lesson_offer.gd")
const LessonPanel := preload("res://ui/play/lesson_panel.gd")
const Kit := preload("res://ui/play/ui_kit.gd")
const UiSettings := preload("res://ui/play/ui_settings.gd")
const Chronicle := preload("res://ui/play/chronicle_panel.gd")
const MapPanel := preload("res://ui/play/map_panel.gd")
const ShopPanel := preload("res://ui/play/shop_panel.gd")
const TavernPanel := preload("res://ui/play/tavern_panel.gd")
const BoardPanel := preload("res://ui/play/board_panel.gd")
const EventPanel := preload("res://ui/play/event_panel.gd")
const FeatsPanel := preload("res://ui/play/feats_panel.gd")
const SkillTreePanel := preload("res://ui/play/skill_tree_panel.gd")
const MatePanel := preload("res://ui/play/mate_panel.gd")
const HousePanel := preload("res://ui/play/house_panel.gd")
const HallPanel := preload("res://ui/play/hall_panel.gd")
const BloodlinePanel := preload("res://ui/play/bloodline_panel.gd")
const LifePanel := preload("res://ui/play/life_panel.gd")
const CouncilPanel := preload("res://ui/play/council_panel.gd")
const SagaPanel := preload("res://ui/play/saga_panel.gd")
const WarPanel := preload("res://ui/play/war_panel.gd")
const CreativePanel := preload("res://ui/play/creative_panel.gd")
const LegacyPanel := preload("res://ui/play/legacy_panel.gd")
const PhotoPanel := preload("res://ui/play/photo_panel.gd")
const AgeEndPanel := preload("res://ui/play/age_end_panel.gd")
const FrontierPanel := preload("res://ui/play/frontier_panel.gd")
const BeastsPanel := preload("res://ui/play/beasts_panel.gd")
const EstatePanel := preload("res://ui/play/estate_panel.gd")
const KingdomPanel := preload("res://ui/play/kingdom_panel.gd")
const LooksPanel := preload("res://ui/play/looks_panel.gd")
const LootPanel := preload("res://ui/play/loot_panel.gd")
const Cooldown := preload("res://ui/play/autopilot_cooldown.gd")
const TutorialTip := preload("res://ui/play/tutorial_tip.gd")
const SkinScreen := preload("res://ui/play/skin_screen.gd")
const UiSkin := preload("res://ui/play/ui_skin.gd")
const Backdrop3D := preload("res://ui/play/backdrop3d.gd")

const COLUMN_W := 300
const COLUMN_TEXT_W := 250   # leaves room for the scroll bar and the parchment panel's margins
const COOL_FONT := 13   # the autopilot buttons: "Auto: 10 gens (5:00)" needs 132 of 130 px at 14, so 13
const COMPACT_COLUMN_W := 270   # a narrow screen keeps one side column, holding both

var app: Node
var d: GameDynasty
var left: VBoxContainer
var right: VBoxContainer
var journal: RichTextLabel
var actions: GridContainer
var actions_scroll: ScrollContainer
var header: Label
var where: Label
var column_w := COLUMN_W
var compact := false
var big_text := false     # 175% or 200% text size
var mid_w := 0.0          # the width the middle column has, for what must wrap inside it
var tip := {}             # the tutorial tip being shown (see GameTutorial), {} for none
var tip_slot: VBoxContainer   # holds the tip strip, above the actions
var counsel: Dictionary = {}   # what the council says now, when the tutorial has nothing (GameCouncil)
var cool_buttons := {}   # autopilot id -> its button, rebuilt with the actions
var cool_timer: Timer     # ticks the countdown text once a second while a cooldown runs
var backdrop: Control     # the 2.5D diorama of the heir's place (Backdrop3D), null with the World view from above
var place_window: Control # the framed window beside the journal the diorama shows in


func _ready() -> void:
	d = app.dynasty
	if LessonOffer.enabled and not UiSettings.intro_seen() and d.gen == 1:
		_intro.call_deferred()   # the story so far, once for the install (the lesson offers wait for the next life screen)
	else:
		LessonOffer.offer.call_deferred(self, "life")   # the text game and the open world, and how to go between them (GameLessons)
	SkinScreen.apply(self)
	compact = UiSettings.compact(self)
	big_text = UiSettings.get_scale() >= float(UiSettings.setting("big_text_from"))
	if compact:
		column_w = COMPACT_COLUMN_W
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 14)
	add_child(margin)
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 10)
	margin.add_child(root)

	header = Kit.label("", 22, Kit.ACCENT)
	header.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	header.mouse_filter = Control.MOUSE_FILTER_PASS
	root.add_child(SkinScreen.ribbon(header))
	where = Kit.label("", 15, Kit.dim())
	where.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	where.mouse_filter = Control.MOUSE_FILTER_PASS
	root.add_child(where)

	var cols := HBoxContainer.new()
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cols.add_theme_constant_override("separation", 10)
	root.add_child(cols)

	left = _column(cols)

	var mid := VBoxContainer.new()
	mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mid.add_theme_constant_override("separation", 8)
	cols.add_child(mid)
	var jp := Kit.panel(Color("#1a1828"))
	SkinScreen.well(jp)
	jp.size_flags_vertical = Control.SIZE_EXPAND_FILL
	mid_w = UiSettings.room(self).x - 28.0 - (column_w + 10.0) * (1.0 if compact else 2.0)
	backdrop = Backdrop3D.attach(self, "life", d)   # with the World view at 2.5D: the heir's place, in a window beside the journal
	var lf: Dictionary = Backdrop3D.setting("life") if backdrop != null else {}
	if backdrop != null and mid_w >= float(lf["min_mid"]):
		var row := HBoxContainer.new()   # the window, then the journal: the journal keeps its height and its own dark well
		row.size_flags_vertical = Control.SIZE_EXPAND_FILL
		row.add_theme_constant_override("separation", 8)
		mid.add_child(row)
		place_window = Panel.new()
		place_window.name = "PlaceWindow"
		place_window.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var frame_box := StyleBoxFlat.new()
		frame_box.draw_center = false
		frame_box.set_border_width_all(3)
		frame_box.border_color = Backdrop3D._rgb(lf["frame_color"])
		place_window.add_theme_stylebox_override("panel", frame_box)
		place_window.custom_minimum_size.x = clampf(mid_w * float(lf["window_share"]), float(lf["window_min"]), float(lf["window_max"]))
		row.add_child(place_window)
		jp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(jp)
		backdrop.set_frame(place_window)
	elif backdrop != null:   # no room for a window: nothing to show the diorama in
		backdrop.queue_free()
		backdrop = null
		mid.add_child(jp)
	else:
		mid.add_child(jp)
	journal = Kit.rich()
	jp.add_child(journal)
	tip_slot = VBoxContainer.new()
	if big_text:   # at 175% and 200% the middle column is too narrow for the tip: it spans the screen under the place line
		root.add_child(tip_slot)
		root.move_child(tip_slot, where.get_index() + 1)
	else:
		mid.add_child(tip_slot)
	# The actions scroll when a short screen (a phone, large text) cannot show every row.
	actions_scroll = ScrollContainer.new()
	actions_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	mid.add_child(actions_scroll)
	actions = GridContainer.new()
	actions.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mid_w = UiSettings.room(self).x - 28.0 - (column_w + 10.0) * (1.0 if compact else 2.0)
	# Four columns of 150, else three or two of 140: a big text size leaves a phone little width.
	actions.columns = 4 if mid_w >= 4.0 * 150.0 + 3.0 * 8.0 else (3 if mid_w >= 3.0 * 140.0 + 2.0 * 8.0 else 2)
	actions.add_theme_constant_override("h_separation", 8)
	actions.add_theme_constant_override("v_separation", 8)
	actions_scroll.add_child(actions)
	mid.resized.connect(_fit_actions)

	right = left if compact else _column(cols)
	cool_timer = Timer.new()
	cool_timer.wait_time = 1.0
	cool_timer.timeout.connect(tick_cooldowns)
	add_child(cool_timer)
	_refresh()
	if d.has_pending_event():
		_open.call_deferred(EventPanel, false)
	elif not d.loot.is_empty():   # closed on a result screen before searching the dead
		_open.call_deferred(LootPanel, false)
	_age_ending.call_deferred()   # an Age's ending not yet seen (roadmap 129); nothing for a house in its first Age


## A fixed-width side panel that scrolls when a long life fills it.
func _column(cols: HBoxContainer) -> VBoxContainer:
	var p := Kit.panel()
	p.custom_minimum_size = Vector2(column_w, 0)
	cols.add_child(p)
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	p.add_child(sc)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 5)
	sc.add_child(v)
	return v


func _refresh() -> void:
	var h := d.heir
	header.text = "House %s  -  Generation %s  -  Age %s  -  %s the %s %s" % [d.dynasty_name, GameText.num(d.gen), GameText.num(d.age_number()), h.name, h.race()["name"], h.cls()["name"]]
	var place := d.world.here()
	where.text = "%s (%s)  -  %s  -  %s: %s" % [place["name"], place["type"], d.world.date_text(), d.world.weather()["name"], d.world.weather().get("text", "")]
	if GameWorldEvents.active(d) != "":   # a war, a famine or a golden age is named beside the weather while it runs
		where.text += "  -  " + GameWorldEvents.describe(d)
	if GameCreative.any(d):
		header.text += GameCreative.text("mark")   # the house is marked as creative
	header.tooltip_text = header.text
	where.tooltip_text = where.text
	Kit.clear(left)
	Kit.clear(right)
	_build_left()
	if compact:
		left.add_child(HSeparator.new())
	_build_right()
	tip = GameTutorial.current(d) if UiSettings.tutorial_on() else {}
	counsel = GameCouncil.current(d, UiSettings.council_seen()) if tip.is_empty() and UiSettings.council_on() else {}
	_build_tip()
	_build_actions()
	_fit_actions.call_deferred()
	journal.text = "\n".join(d.journal.slice(maxi(0, d.journal.size() - 60)).map(_colorize))
	if backdrop != null:
		backdrop.refresh()   # the place may have changed (travel), or the light (time passed)


## The tutorial's tip for what to do next, above the actions it points at (see GameTutorial).
func _build_tip() -> void:
	Kit.clear(tip_slot)
	if not tip.is_empty():
		tip_slot.add_child(TutorialTip.make(tip, UiSettings.room(self).x - 28.0 if big_text else mid_w, _skip_tips))
	elif not counsel.is_empty():   # once the first heir's tips are done, the council speaks up (GameCouncil)
		var id := str(counsel["id"])
		tip_slot.add_child(TutorialTip.make({"text": counsel["line"]}, UiSettings.room(self).x - 28.0 if big_text else mid_w,
			func(): UiSettings.council_dismiss(id); _refresh(), GameCouncil.text("got_it"), "CouncilTip"))


## The world's intro (GameLessons.intro) over the first life screen, once: Next walks the pages, Skip leaves at once, and either way it is
## not shown again (UiSettings.intro_seen; How to play reads it any time).
func _intro() -> void:
	if not is_inside_tree():
		return
	UiSettings.set_intro_seen(true)
	var l := GameLessons.intro()
	if l.is_empty():
		return
	var p: Control = LessonPanel.new()
	p.lesson_id = str(l["id"])
	p.set_meta("modal", true)
	p.set_meta("pane", "lesson_panel")
	add_child(p)


func _skip_tips() -> void:
	UiSettings.set_tutorial(false)
	_refresh()


func _colorize(line: String) -> String:
	if line.begins_with("Victory") or line.begins_with("Level up") or line.begins_with("Milestone") or line.begins_with("Heirloom") or line.begins_with("Legend"):
		return "[color=#%s]%s[/color]" % [Kit.good().to_html(false), line]
	if " dies" in line or "slain" in line or "DISASTER" in line or "failure" in line or "Fate (" in line:
		return "[color=#%s]%s[/color]" % [Kit.bad().to_html(false), line]
	if line.begins_with("Generation") or line.begins_with("Age ") or "dynasty begins" in line:
		return "[color=#e0b341][b]%s[/b][/color]" % line
	return line


func _build_left() -> void:
	var h := d.heir
	left.add_child(Kit.label(h.full_name(), 22, Kit.ACCENT))
	var worn_title := GameTitles.worn(d)
	if worn_title != "":   # the title the player chose to wear (the Titles tab of the Chronicle)
		left.add_child(Kit.label(str(GameTitles.def(worn_title)["name"]), 16, Kit.dim()))
	var arch := ""
	if h.archetype != "":
		arch = "  -  %s" % GameFate.archetype_name(h.archetype)
	left.add_child(Kit.label("Level %s %s %s%s%s" % [GameText.num(h.level), h.race()["name"], h.cls()["name"], (" (%s)" % GameSubclass.name_of(h.subclass)) if h.subclass != "" else "", arch], 15, Kit.dim()))
	left.add_child(Kit.label("Age %d / ~%d%s" % [int(h.age), int(h.lifespan), "  (living on borrowed time)" if h.age > h.lifespan else ""], 15))
	left.add_child(Kit.label("Fate Value: %d%%" % int(round(h.fate_value * 100.0)), 15, Kit.bad() if h.fate_value > 0.2 else Kit.TEXT))
	_stat("hp", "HP %s / %s" % [GameText.num(h.hp), GameText.num(h.max_hp())], Kit.good(), h.max_hp(), h.hp, Vector2(200, 16))
	_stat("mp", "MP %s / %s" % [GameText.num(h.mp), GameText.num(h.max_mp())], Kit.MP_BLUE, maxf(1.0, h.max_mp()), h.mp, Vector2(200, 16))
	_stat("xp", "XP %s / %s" % [GameText.num(h.xp), GameText.num(h.xp_to_next())], Kit.ACCENT, h.xp_to_next(), h.xp, Vector2(200, 10))
	left.add_child(Kit.label("STR\u00a0%s   MAG\u00a0%s   AGI\u00a0%s   VIT\u00a0%s" % [GameText.num(int(h.stat("str"))), GameText.num(int(h.stat("mag"))), GameText.num(int(h.stat("agi"))), GameText.num(int(h.stat("vit")))], 15))
	left.add_child(Kit.label("Gold %s    Potions %d" % [GameText.num(h.gold), h.potions], 16, Kit.ACCENT))
	_afflictions(h)
	left.add_child(HSeparator.new())
	left.add_child(Kit.label("Traits (%s for details)" % Kit.hover(), 15, Kit.dim()))
	for id in h.all_traits():
		var l := Kit.label(GameData.trait_name(id), 15, Kit.trait_color(id))
		l.tooltip_text = Kit.trait_tooltip(id)
		l.mouse_filter = Control.MOUSE_FILTER_STOP
		left.add_child(l)
	if h.all_traits().is_empty():
		left.add_child(Kit.label("none", 14, Kit.dim()))
	if not h.dormant.is_empty():
		left.add_child(Kit.label("Carried dormant (may pass on):", 14, Kit.dim()))
		for id in h.dormant:
			var l := Kit.label("  " + GameData.trait_name(id), 14, Kit.dim())
			l.tooltip_text = Kit.trait_tooltip(id)
			l.mouse_filter = Control.MOUSE_FILTER_STOP
			left.add_child(l)
	_fit_column(left)


## A stat with its bar: in the skin one segmented bar with its picture and its words over it (the label stays, hidden, as in the
## status pane); otherwise the words above a plain bar.
func _stat(kind: String, text: String, color: Color, top: float, value: float, size: Vector2) -> void:
	var l := Kit.label(text, 14)
	left.add_child(l)
	var b := Kit.bar(color, top, value, size)
	if UiSkin.screen_active(b):
		b.set_meta("skin_bar_kind", kind)
	left.add_child(b)
	if b.has_meta("skin_bar"):
		l.visible = false
		UiSkin.bar_text(b, text)


## Sicknesses: the stage, what it takes away and how long until it worsens.
func _afflictions(h: GameHeir) -> void:
	if h.diseases.is_empty():
		return
	left.add_child(HSeparator.new())
	left.add_child(Kit.label("Afflictions (cures at temples)", 15, Kit.bad()))
	for e in h.diseases:
		var info := GameDisease.describe_entry(e)
		var l := Kit.label("%s: %s (%d/%d)" % [info["name"], info["stage_name"], info["stage"], info["stages"]], 15, Kit.bad())
		l.tooltip_text = "%s\n%s" % [info["name"], info["description"]]
		l.mouse_filter = Control.MOUSE_FILTER_STOP
		left.add_child(l)
		left.add_child(Kit.label("  %s\n  %s" % [info["effects"], info["outlook"]], 13, Kit.dim()))


## Every line in a side column wraps at the column's width: six-figure stats at level 5000,
## long names and long class titles must never push the other columns off-screen.
func _fit_column(col: VBoxContainer) -> void:
	for c in col.get_children():
		if c is Label:
			c.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			c.custom_minimum_size.x = COLUMN_TEXT_W - (COLUMN_W - column_w)


func _build_right() -> void:
	var h := d.heir
	right.add_child(Kit.label("Family", 20, Kit.ACCENT))
	if h.spouse != null:
		right.add_child(Kit.label("Spouse: %s (%s %s)%s" % [h.spouse.name, h.spouse.race()["name"], h.spouse.cls()["name"], _sick(h.spouse)], 15))
		for c in h.children:
			var traits_txt: String = ", ".join(c.traits.map(func(t): return GameData.trait_name(t)))
			right.add_child(Kit.label("%s (%s %s)  Fate %d%%\n   %s%s" % [c.name, c.race()["name"], c.cls()["name"], int(round(c.fate_value * 100.0)), traits_txt if traits_txt != "" else "no expressed traits", _sick(c)], 14))
	else:
		right.add_child(Kit.label("Unmarried. Without children, distant cousins inherit with weaker blood.", 14, Kit.dim()))
	_section("Gear", ShopPanel.summary_lines(d))
	var every: Array = GameSkills.list(h.class_id).map(func(s): return "Level %s  %s: %s" % [GameText.num(GameSkills.level_of(s)), s["name"], GameCombat.describe(s)])
	_section("Class skills", GameSkills.summary_lines(h), "\n".join(every))
	_section("Feats", FeatsPanel.summary_lines(d))
	_section("Skill trees", SkillTreePanel.summary_lines(d))
	_section("Companions", TavernPanel.summary_lines(d))
	_section("Quests", BoardPanel.summary_lines(d))
	right.add_child(HSeparator.new())
	right.add_child(Kit.label("Legacy", 20, Kit.ACCENT))
	right.add_child(Kit.label("Heirlooms: %d  (+%d%% power)" % [d.heirlooms.size(), int(round(d.heirloom_bonus() * 100.0))], 14))
	right.add_child(Kit.label("Ancestors: %s" % GameText.num(d.ancestor_count()), 14))
	if d.echoes.is_empty():
		right.add_child(Kit.label("No legacy echoes yet.", 14, Kit.dim()))
	for e in d.echoes:
		right.add_child(Kit.label(d.describe_echo(e), 13, Kit.dim()))
	_fit_column(right)


func _sick(m: GameHeir) -> String:
	return "" if m.diseases.is_empty() else "\n   sick: %s" % GameDisease.status_text(m)


func _section(title: String, lines: Array, tip: String = "") -> void:
	if lines.is_empty():
		return
	right.add_child(HSeparator.new())
	right.add_child(Kit.label(title, 20, Kit.ACCENT))
	for line in lines:
		var l := Kit.label(str(line), 13, Kit.TEXT)
		if tip != "":
			l.tooltip_text = tip
			l.mouse_filter = Control.MOUSE_FILTER_PASS
		right.add_child(l)


func _build_actions() -> void:
	Kit.clear(actions)
	cool_buttons = {}
	var h := d.heir
	var boss := d.available_boss()
	_act("Hunt", func(): _hunt("hunt"))
	var hard := _act("Hard hunt", func(): _hunt("hunt_hard"))
	hard.tooltip_text = "Tougher monsters and more Elites, for double XP and gold.\nRisky: a defeat can cost %s their life (about %d%% of defeats)." % [h.name, int(round(float(GameData.bal("death_chance_on_defeat")) * 100.0))]
	var auto := _act("Auto-battle: %s" % ("ON" if d.auto_battle else "OFF"), func(): d.auto_battle = not d.auto_battle; app.autosave(); _refresh())
	if UiSkin.screen_active(auto):
		UiSkin.mark_on(auto, d.auto_battle)   # crimson while on
	else:
		auto.add_theme_color_override("font_color", Kit.good() if d.auto_battle else Kit.TEXT)
	auto.tooltip_text = "Hunts fight themselves, choosing as the autopilot would, and keep hunting until you press Stop or health runs low. Switch it off in battle to take over."
	var legend := _act("Fight %s" % boss.get("short", boss["name"]) if not boss.is_empty() else "No legend here", func(): _legend())
	legend.disabled = boss.is_empty()
	if not boss.is_empty():
		legend.tooltip_text = "%s, level %d. Slaying a legend grants a permanent heirloom and a legacy echo." % [boss["name"], int(boss["min_level"])]
	else:
		var rumors: Array = d.stirring_legends().map(func(c): return "%s (level %d) lairs in %s" % [c["name"], int(c.get("min_level", 1)), GameWorld.place(c.get("lair", "")).get("name", "somewhere")])
		legend.tooltip_text = "Legends are fought in their lairs.\n" + ("\n".join(rumors) if not rumors.is_empty() else "None stir in this generation.")
	_act("Travel / Map", func(): _map())
	_act("Explore", func(): _do(func(): return d.explore()))
	var w := d.world
	if w.has_service("forge") or w.has_service("store") or w.has_service("temple") or not GameShops.here(d).is_empty():
		var shops := _act("Shops", func(): _open(ShopPanel))
		var shut: Array = GameShops.here(d).filter(func(id): return not GameShops.is_open(d, str(id)))
		if not shut.is_empty():   # the shops keep their hours: say which are shut now and when they open
			shops.tooltip_text = "Shut now: %s." % ", ".join(shut.map(func(id): return "%s (opens %s)" % [GameShops.name_of(str(id)), GameShops.opens_text(str(id))]))
	if w.has_service("tavern"):
		_act("Tavern", func(): _open(TavernPanel))
	if w.has_service("board"):
		_act("Notice board", func(): _open(BoardPanel))
	var gear := _act("Gear", func(): _gear())
	gear.tooltip_text = "What %s wears and carries. Swap gear anywhere; selling needs a town shop." % h.name
	var feats := _act("Feats", func(): _open(FeatsPanel))
	var pts := GameFeats.points(h)
	feats.tooltip_text = "Learn and ready feats%s. Only in a town or right after a rest." % ("" if pts == 0 else " (%s point%s to spend)" % [GameText.num(pts), "" if pts == 1 else "s"])
	var sp := GameSkillTree.points(h)
	var trees := _act("Skill trees" if sp == 0 else "Skill trees (%s)" % GameText.num(sp), func(): _open(SkillTreePanel))
	trees.tooltip_text = "Spend skill points for %s and the companions. Unlearning needs a town or a rest." % h.name
	for s in ["str", "mag", "agi", "vit"]:
		var st: String = s
		_act("Train %s" % st.to_upper(), func(): _do(func(): return d.train(st)))
	_act("Work", func(): _do(func(): return d.work()))
	_act("Rest", func(): _do(func(): return d.rest()))
	var buy := _act("Potion (%sg)" % GameText.num(d.potion_price()), _say_buy)
	buy.tooltip_text = "Buy a healing potion for %s gold." % GameText.num(d.potion_price())
	buy.disabled = h.gold < d.potion_price()
	var fam := _act("Found family", func(): _open(MatePanel))
	fam.disabled = not d.can_found_family()
	fam.tooltip_text = "Requires age %d+ and no family yet. Children inherit traits from both parents." % int(h.family_min_age())
	var house := _act("House", func(): _open(HousePanel))
	_act("Walk the world", func(): app.show_sandbox())
	house.tooltip_text = "Build the House Hall (companion places) and the Training Yard (training XP) with the heir's gold."
	var hall := _act("Family Hall", func(): _open(HallPanel))
	hall.tooltip_text = "Portraits of the family, the heirlooms on the wall, grudges, and a timeline of the generations."
	var council := _act(GameCouncil.text("button"), func(): _open(CouncilPanel))
	council.tooltip_text = GameCouncil.text("button_tip")
	var life := _act("Life", func(): _open(LifePanel))
	life.tooltip_text = "Injuries and strain, an ambition, a hobby, mentoring, stepping down, and the house's Legacy Arts."
	var war := _act("War Room", func(): _open(WarPanel))
	war.tooltip_text = "Formations, scouting, cunning legends, duels, sieges, bounties, the arena, weapon mastery and the ageing curve."
	if GameCreative.any(d):   # only a creative house has the God Tools (shut, with the reason, when it was founded without them)
		var god := _act(GameCreative.text("button_label"), func(): _open(CreativePanel))
		god.name = "GodTools"
		god.disabled = not GameCreative.god(d)
		god.tooltip_text = GameCreative.text("button_tip") if GameCreative.god(d) else GameCreative.text("no_god_tools")
	var legacy := _act(GameLegacyPlay.text("legacy_button"), func(): _open(LegacyPanel))
	legacy.tooltip_text = "The house's challenge and its score, a friend's ghost house beside yours, and the endings of the Ages passed."
	var photo := _act(GameLegacyPlay.text("photo_button"), func(): _open(PhotoPanel))
	photo.tooltip_text = "Pose the heir, spouse, children and companions on a backdrop and save the picture."
	var frontier := _act("Frontier", func(): _open(FrontierPanel))
	frontier.tooltip_text = "A boat and the islands, the dwarves' deep hold, floods and fires and their defences, roads and bridges, and the house's chart."
	var beasts := _act("Beasts", func(): _open(BeastsPanel))
	beasts.tooltip_text = "Study the kept creatures' temperaments, enter them in shows and races, bond a familiar, and hunt the season's migrations."
	var estate := _act("Estate", func(): _open(EstatePanel))
	estate.tooltip_text = "Family businesses, caravans, servants, gardens, the vault, a will, the market ledger and house decoration."
	var kingdom := _act(GameKingdom.text("button"), func(): _open(KingdomPanel))
	kingdom.tooltip_text = GameKingdom.text("button_tip")
	var saga := _act("Saga", func(): _open(SagaPanel))
	saga.tooltip_text = "A nemesis, the Long Blade, the oracle, old ruins, towns, plague, war, offices and a patron god."
	var blood := _act("Bloodline", func(): _open(BloodlinePanel))
	blood.tooltip_text = "The house's motto, crest and traditions; feuds, matches and quarrels in the family; kin, claimants and fostering; marriage ties, debts and oaths."
	var looks := _act("Looks", func(): _open(LooksPanel))
	looks.tooltip_text = "Choose the shirt colours %s and the companions wear in battle." % h.name
	var ret := _act("Retire", func(): _do(func(): return d.retire()))
	ret.disabled = not d.can_retire()
	_auto_button("life", "Auto: this life", "Plays a whole life on autopilot.", 1)
	_auto_button("gens", "Auto: 10 gens", "Plays ten generations on autopilot.", 10)
	TutorialTip.mark(actions.get_children(), tip)
	tick_cooldowns()
	_act("Chronicle", func(): _chronicle())
	_act("Save", func(): d.save_to_disk(); d._say("Game saved."); _refresh())
	_act("Menu", func(): app.open_menu())


## The action grid shows whole when there is room; on a short screen it scrolls and leaves the
## journal at least two fifths of the column.
func _fit_actions() -> void:
	if not is_instance_valid(actions_scroll) or not is_inside_tree():
		return
	var need := actions.get_combined_minimum_size().y
	var col := actions_scroll.get_parent() as Control
	# The actions get a share of what the column has left once the tip strip has its height; counting
	# the strip in the share would make the actions grow with it and squeeze the journal away.
	var room_h := col.size.y - (tip_slot.get_combined_minimum_size().y if tip_slot.get_parent() == col else 0.0)
	actions_scroll.custom_minimum_size.y = minf(need, maxf(120.0, room_h * 0.6))


func _act(text: String, cb: Callable) -> Button:
	var b := Kit.button(text, cb, Vector2(150 if actions.columns == 4 else 140, 40))
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.clip_text = true
	if text.length() > 15:
		b.add_theme_font_size_override("font_size", 14)
	b.tooltip_text = text
	actions.add_child(b)
	return b


func _say_buy() -> void:
	d._say(d.buy_potion())
	app.autosave()
	_refresh()


func _do(fn: Callable) -> void:
	fn.call()
	_changed()


## After anything changes the dynasty: save, then show whatever needs the player next.
func _changed() -> void:
	GameTitles.announce(d)   # a title earned by what was just done is told in the journal and saved
	app.autosave()
	if d.state != "life" or d.battle != null:
		app.show_state()
		return
	_refresh()
	_age_ending()
	if d.has_pending_event() and not _has_open(EventPanel):
		_open(EventPanel, false)   # an event and the loot stay full-screen: the life waits on them
	elif not d.loot.is_empty() and not _has_open(LootPanel) and not _has_open(EventPanel):
		_open(LootPanel, false)


## The closing scene of an Age passed that the player has not seen (GameLegacyPlay.pending_age, roadmap 129), once.
func _age_ending() -> void:
	var a := GameLegacyPlay.pending_age(d)
	if a > 0 and not _has_open(AgeEndPanel):
		var p: Control = AgeEndPanel.new()
		p.dynasty = d
		p.age = a
		add_child(p)


func _open(panel_script: Script, pane := true) -> void:
	var p: Control = panel_script.new()
	p.dynasty = d
	p.on_change = _changed
	if pane:
		_add_pane(p)
	else:
		add_child(p)


## Opens a panel as a pane (PaneKit), the same skinned window it is over the open world, so the family's screens look alike everywhere; a
## pane already open is raised instead of opening a second. On a phone or a narrow window PaneKit is not available and the panel is the
## full-screen overlay it always was.
func _add_pane(panel: Control) -> void:
	var key: String = panel.get_script().resource_path.get_file().get_basename()
	for c in get_children():
		if c.has_meta("pane") and str(c.get_meta("pane")) == key and not c.is_queued_for_deletion():
			c.move_to_front()
			panel.free()
			return
	panel.set_meta("pane", key)
	add_child(panel)


## The shop panel's Gear tab on its own, so gear can be changed in the wilds too.
func _gear() -> void:
	var p: Control = ShopPanel.new()
	p.gear_only = true
	p.dynasty = d
	p.on_change = _changed
	_add_pane(p)


func _has_open(panel_script: Script) -> bool:
	for c in get_children():
		if c.get_script() == panel_script:
			return true
	return false


func _hunt(kind: String) -> void:
	app.hunt_stopped = false   # a hunt begun by hand starts a fresh run
	d.start_hunt(kind, true)
	app.show_state()


func _legend() -> void:
	if d.start_legend(true) != null:
		app.show_state()


## An autopilot button; its cooldown text and state are kept by tick_cooldowns.
func _auto_button(id: String, text: String, what: String, generations: int) -> void:
	var b := _act(text, func(): _autopilot(id, generations))
	b.add_theme_font_size_override("font_size", COOL_FONT)   # the same size ready and counting down
	if not UiSkin.screen_active(b):
		b.add_theme_color_override("font_disabled_color", Kit.dim())   # the shared grey is too faint to read a countdown
	b.set_meta("cool_text", text)
	b.set_meta("cool_tip", what)
	cool_buttons[id] = b


## Updates the autopilot buttons' text, tooltip and disabled state in place; the timer stops once
## no cooldown is left.
func tick_cooldowns() -> void:
	for id in cool_buttons:
		var b: Button = cool_buttons[id]
		if not is_instance_valid(b):
			continue
		b.disabled = not Cooldown.is_ready(id)
		b.text = Cooldown.label(id, b.get_meta("cool_text"))
		b.tooltip_text = Cooldown.tip(id, b.get_meta("cool_tip"))
	if not is_instance_valid(cool_timer):
		return
	if Cooldown.any_active():
		if cool_timer.is_stopped() and cool_timer.is_inside_tree():
			cool_timer.start()
	else:
		cool_timer.stop()


## Only this button handler waits; GameBot (tests, the balance harness) never asks.
func _autopilot(id: String, generations: int) -> void:
	if not Cooldown.is_ready(id):
		tick_cooldowns()
		return
	if d.state != "life":   # nothing to play: no wait either
		return
	Cooldown.start(id)
	for i in generations:
		GameBot.live_life(d)
		if i < generations - 1:
			GameBot.choose_best(d)
	app.autosave()
	app.show_state()


func _map() -> void:
	var m := MapPanel.new()
	m.dynasty = d
	m.on_travel = func(to: String): _do(func(): return d.travel(to))
	m.on_change = _changed
	add_child(m)


func _chronicle() -> void:
	var c := Chronicle.new()
	c.dynasty = d
	c.on_change = _changed   # wearing a title changes the name shown here
	add_child(c)
