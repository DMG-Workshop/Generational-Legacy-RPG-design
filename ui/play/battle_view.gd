## Side-view battle rendering. All rules live in GameBattle; this only draws and forwards input.
## Every combatant stands where the battle placed it (paces, see GameCombat); an area ability is
## shown on the field, with every foe it would catch outlined, before it is cast. With companions the
## player decides for each member of the party in turn (GameRound); the party strip shows who is
## asked and what is queued, and Fight! plays the whole round. A solo hunt has no strip: its one
## command is played at once, as ever.
extends Control

const LessonOffer := preload("res://ui/play/lesson_offer.gd")
const Kit := preload("res://ui/play/ui_kit.gd")
const TouchHint := preload("res://ui/play/touch_hint.gd")
const UiSettings := preload("res://ui/play/ui_settings.gd")
const Rumble := preload("res://ui/play/rumble.gd")
const SpriteArt := preload("res://ui/play/sprite_art.gd")
const SceneryArt := preload("res://ui/play/scenery_art.gd")
const FigurePose := preload("res://ui/play/figure_pose.gd")
const BattleFx := preload("res://ui/play/battle_fx.gd")
const PartyStrip := preload("res://ui/play/party_strip.gd")
const Sound := preload("res://ui/play/sound.gd")
const BattleSkin := preload("res://ui/play/battle_skin.gd")
const HitFx := preload("res://ui/play/hit_fx.gd")
const BattleSpeed := preload("res://ui/play/battle_speed.gd")
const AllyOrders := preload("res://ui/play/ally_orders.gd")
const TutorialTip := preload("res://ui/play/tutorial_tip.gd")
const DamageNumber := preload("res://ui/play/damage_number.gd")
const LootPop := preload("res://ui/play/loot_pop.gd")
const UiSkin := preload("res://ui/play/ui_skin.gd")
const BossCard := preload("res://ui/play/boss_card.gd")
const BattleMoves := preload("res://ui/play/battle_moves.gd")
const BattleStage3D := preload("res://ui/play/battle_stage3d.gd")
const WorldInput := preload("res://ui/play/world_input.gd")
const AREA := Color("#ff9a3c")
const MIN_COMMAND_FONT := 11   # the smallest a command shrinks to before its text is clipped

## Pixels of room kept above a figure for its breathing (FigurePose lifts the sprite one art pixel).
const BREATH_ROOM := 4.0

var app: Node
var d: GameDynasty
var b: GameBattle
var arena: Control
var scenery: TextureRect = null   # the land the fight is in (SceneryArt), under everything in the arena
var stage: Control = null         # the land in 2.5D (BattleStage3D) in the scenery's place, only with the World view set to 2.5D
var land := ""                    # the land of the far world the fight is in (BattleStage3D.land_at), "" for the family's place
var field: Control             # draws the area being aimed, under the figures
var hero_node: Control
var hero_pose: Control = null   # the hero's FigurePose, when drawn from a sprite
var hero_hp: ProgressBar
var hero_mp: ProgressBar
var hero_label: Label
var hero_info: Label           # the heir's HP and MP in numbers, as companions show theirs
var hero_chips: HBoxContainer
var enemy_nodes: Array = []    # [{root, body, hp, sel, mark, chips, w, h}]
var ally_nodes: Array = []     # [{root, body, hp, mp, info, ko, down, chips}] - companions, same order as b.allies
var log_label: RichTextLabel
var hint: Label
var command_box: HBoxContainer
var target: int = 0
var busy: bool = false
var result_shown: bool = false
var aiming: Dictionary = {}    # {by, ab, cmd, aim, skill, spell, feat (slot or -1), item} while the player picks where an ability lands
var aim_at: int = -1
var shown: Dictionary = {}     # {ab, at}: the area drawn on the field
var spell_list: Control = null
var skill_list: Control = null  # every class skill: the open ones to use, the rest by the level that opens them
var poison_list: Control = null # the toxins and vials in the pack
var feat_list: Control = null
var aim_info: Label = null      # the aim panel's "catches N foes" line
var floats: Dictionary = {}     # ref -> status words floated this action, so they stack instead of overlap
var _nums: Dictionary = {}      # ref -> damage numbers floated this action, so a flurry fans out (HitFx look only)
var _fx_seq := 0                # counts the blows shown: the key of a shake's lean (CosmeticRng, never the game's dice)
var _last_shake := 0.0          # the shake the last blow gave, which a kill carries on at least as hard
var _loot_pack: Array = []        # the pack as the bodies were found, to see what the search added
var result_overlay: Control = null   # the result panel's dimmed layer, where found loot flies
var auto: bool = false          # the heir fights on their own (GameTactics), one action every AUTO_PACE
var auto_button: Button
var speed_button: Button        # the screen's speed: 1x, 2x, 4x (BattleSpeed)
var skip_button: Button         # Skip animations: each round shows its result and the log only
var forward_button: Button = null   # the auto-battle panel's Fast-forward
var orders: Control = null      # the companions' one-tap orders (AllyOrders), only with companions
var orders_button: Button = null   # on a short screen: opens the orders over the arena
var orders_open := false
var result_scroll: ScrollContainer = null   # the result panel's story, capped to the window
var result_panel: Control = null
var _auto_waiting: bool = false # an auto action is due once AUTO_PACE has passed
var cmd_w := 600.0              # the command panel's width: narrower on a narrow screen
var figure_scale := 1.0         # figures shrink to fit a short arena (a phone, large text)
var bottom: HBoxContainer       # the log and the command panel
var cmd_panel: PanelContainer
var cmd_round: GameRound = null # the command round: whose move is asked, what is queued (null while auto-battle fights)
var active_by: int = -1         # the member whose command is being chosen: -1 the heir, else a companion's index
var skinned := false            # the interface skin (BattleSkin): parchment, a ribbon, buttons of the one family
var log_lines: Array = []       # the log as said, so the newest line can be lit when the skin is on
var strip: PartyStrip = null    # one chip per member, only with companions
var top_bar: HBoxContainer      # the title (or, on a short screen, the strip) and the Auto-battle button
var title_label: Label
var title_box: Control          # the label, or on a small screen the ribbon it lies on
var root_box: VBoxContainer
var _held_waiting := false      # a held party's pass is due once held_pass_seconds have gone
var _guard_until := 0           # msec: a finger's taps on a panel that has just been rebuilt are ignored until then

func _ready() -> void:
	BattleSpeed.active = true
	if not WorldInput.installed():
		WorldInput.install()   # the app installs them at start; a screen made on its own installs them itself
	d = app.dynasty
	b = d.battle
	skinned = BattleSkin.on(self)
	if skinned:
		BattleSkin.watch(self)
	_size_commands()
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(margin)
	var root := VBoxContainer.new()
	margin.add_child(root)
	root_box = root
	_fit_gaps()

	top_bar = HBoxContainer.new()
	top_bar.add_theme_constant_override("separation", 12)
	top_bar.set_meta(BattleSkin.BUTTONS_META, true)
	root.add_child(top_bar)
	title_label = Kit.label("Battle: %s" % _foe_list(), 22, Kit.ACCENT)
	title_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	title_label.clip_text = true
	title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_box = title_label
	if skinned and BattleSkin.small(self):   # over the map a phone's fight is played on, gold words alone do not read: they lie on a ribbon
		title_box = BattleSkin.ribbon(title_label, 18)
		title_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top_bar.add_child(title_box)
	_build_speed_controls()
	auto = GameTactics.auto_from_start(d)
	auto_button = Kit.button("", func(): set_auto(not auto), Vector2(float(UiSettings.setting("party_auto_w")) if _party() else 190.0, 34))
	auto_button.add_theme_font_size_override("font_size", 15)
	top_bar.add_child(auto_button)
	if GameCreative.god(d):   # a creative house with God Tools: kill every foe and win, through the usual end of a fight
		var god := Kit.button(GameCreative.text("fight_button"), func(): _do(func(): GameCreative.defeat_foes(d)), Vector2(0, 34))
		god.name = "GodWin"
		god.tooltip_text = GameCreative.text("fight_tip")
		god.add_theme_font_size_override("font_size", 15)
		top_bar.add_child(god)
	_show_auto()
	if _party():
		strip = PartyStrip.new()
		strip.skinned = skinned
		strip.chip_pressed.connect(_on_chip)
		orders = AllyOrders.new()
		orders.ordered.connect(_order)
		orders.focus_pressed.connect(_focus)
		orders.all_auto_pressed.connect(_all_auto)
		orders_button = Kit.button("Orders", func(): _toggle_orders(), Vector2(0, 34))
		orders_button.name = "OrdersButton"
		orders_button.add_theme_font_size_override("font_size", 15)
		top_bar.add_child(orders_button)
		top_bar.move_child(orders_button, auto_button.get_index())
		_place_strip()
	if not auto:
		cmd_round = d.battle_round()
		if cmd_round != null:
			cmd_round.ask_reactions = true   # this screen answers "Cover this ally?" mid-round

	var ap := Kit.panel(Color("#191726"))
	ap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	ap.clip_contents = true
	if skinned:
		BattleSkin.frame(ap, BattleSkin.small(self))
	root.add_child(ap)
	arena = Control.new()
	arena.clip_contents = true
	ap.add_child(arena)
	_build_scenery()
	field = Control.new()
	field.mouse_filter = Control.MOUSE_FILTER_IGNORE
	field.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	field.draw.connect(_draw_field)
	arena.add_child(field)
	arena.resized.connect(_layout)

	bottom = HBoxContainer.new()
	bottom.add_theme_constant_override("separation", 10)
	root.add_child(bottom)
	var lp := Kit.panel(Color("#1a1828"))
	lp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if skinned:
		BattleSkin.parchment(lp, BattleSkin.small(self))
	bottom.add_child(lp)
	log_label = Kit.rich()
	if skinned:
		log_label.set_meta("skin_done", true)   # its lines are put on parchment by BattleSkin.log_bb
		log_label.add_theme_color_override("default_color", UiSkin.pal("ink"))
	lp.add_child(log_label)
	cmd_panel = Kit.panel()
	if skinned:
		BattleSkin.parchment(cmd_panel, BattleSkin.small(self))
	bottom.add_child(cmd_panel)
	var cv := VBoxContainer.new()
	cmd_panel.add_child(cv)
	hint = Kit.label("", 14, Kit.dim())
	hint.clip_text = true
	if skinned and not _short():   # the panel's title: a ribbon with the move being asked
		cv.add_child(BattleSkin.ribbon(hint, 14, 2, BattleSkin.small(self)))
	else:
		cv.add_child(hint)
	command_box = HBoxContainer.new()
	command_box.add_theme_constant_override("separation", 8)
	command_box.minimum_size_changed.connect(_hold_bottom)
	cv.add_child(command_box)
	_fit_bottom()
	SpriteArt.begin_batch()   # the whole party and every foe go to the graphics card together
	_build_actors()
	SpriteArt.end_batch()
	_build_commands()
	target = b.first_target()
	_update_view()
	call_deferred("_layout")
	var pad := _pad()
	if pad != null and pad.has_signal("changed"):
		pad.changed.connect(_pad_changed)
		_pad_changed()
	if b.resumed:   # loaded from a save made mid-fight: the last of its log, and it plays on
		for line in b.log.slice(maxi(0, b.log.size() - 8)):
			_say(line)
		_say("The battle goes on.")
		if b.is_over():   # saved after the last blow, before its result was shown
			call_deferred("_show_result")
		return
	BossCard.intro(self)   # a legend's title card
	_say("A battle begins!")
	if not b.allies.is_empty():
		var party: Array = b.allies.map(func(a): return a.name)
		_say("%s fight%s beside %s." % [GameParty.names_text(party), "s" if party.size() == 1 else "", d.heir.name])
		if not auto:
			_round_hint()


## Told once on this device, the first time a party's strip is shown: how a party battle is played.
func _round_hint() -> void:
	if bool(UiSettings.stored("round_hint", false)):
		return
	UiSettings.store("round_hint", true)
	_say("Pick a move for each of your party, then %s Fight! to play the round. %s a name to change a choice; Auto lets that member fight on their own." % [Kit.click(), Kit.click().capitalize()])


## "Dire Wolf x3, Elite Dire Wolf" - the same foe is counted, not repeated.
func _foe_list() -> String:
	var order: Array = []
	var count := {}
	for e in b.enemies:
		if not count.has(e["name"]):
			order.append(e["name"])
		count[e["name"]] = int(count.get(e["name"], 0)) + 1
	return ", ".join(order.map(func(n): return n if count[n] == 1 else "%s x%d" % [n, count[n]]))


func _say(text: String) -> void:
	var line := GameText.group_numbers(text)
	if not skinned:
		log_label.append_text(line + "\n")
		return
	log_lines.append(line)   # on parchment the newest line is lit, so the log is written again with it moved
	log_label.clear()
	for k in log_lines.size():
		log_label.append_text(BattleSkin.log_bb(str(log_lines[k]), k == log_lines.size() - 1) + "\n")


## The command panel's width for the room the screen has.
## The commands under the arena change height as each party member's are drawn; the bottom keeps the tallest height it has had
## in this layout, so the arena above does not jump from member to member (roadmap item 5).
var _bottom_hold := 0.0


func _hold_bottom() -> void:
	if not is_instance_valid(bottom) or not is_instance_valid(command_box):
		return
	var h := command_box.get_combined_minimum_size().y
	if h > _bottom_hold:
		_bottom_hold = h
		bottom.custom_minimum_size.y = maxf(170.0 if not _short() else 0.0, _bottom_hold)


func _size_commands() -> void:
	var room := UiSettings.room(self)
	cmd_w = clampf(room.x - 420.0, 480.0, 600.0)
	if room.y < float(UiSettings.setting("short_height")):   # four or five columns of commands
		cmd_w = clampf(room.x - 330.0, 480.0, 760.0)
	if _party():   # and a column for Auto and Back
		cmd_w += float(UiSettings.setting("party_cmd_extra_w"))


func _fit_bottom() -> void:
	_bottom_hold = 0.0   # a new layout (size, text size) measures again
	bottom.custom_minimum_size = Vector2(0, 170 if not _short() else 0)
	cmd_panel.custom_minimum_size = Vector2(cmd_w, 0)
	hint.custom_minimum_size = Vector2(cmd_w - 40.0, 0)


## The screen's margins and the gaps between its rows: the usual 14 and 8, but at the largest text sizes on a short
## screen (a phone at 175% or 200%) the tight gap, so the arena keeps the height they would take.
func _fit_gaps() -> void:
	if root_box == null:
		return
	var tight := _short() and UiSettings.get_scale() >= float(UiSettings.setting("big_text_from"))
	var edge := int(UiSettings.setting("battle_tight_gap")) if tight else 14
	for side in ["left", "right", "top", "bottom"]:
		(root_box.get_parent() as MarginContainer).add_theme_constant_override("margin_" + side, edge)
	root_box.add_theme_constant_override("separation", int(UiSettings.setting("battle_tight_gap")) if tight else 8)
	var pad := _pad()
	if pad != null and pad.used:   # the strip of button hints gets a row of its own under the commands
		(root_box.get_parent() as MarginContainer).add_theme_constant_override("margin_bottom", edge + int(GamePadHints.setting("fight_room_px")))


## The text size changed mid-fight: the commands are laid out again for the new room (the field
## follows on its own as the arena resizes). Open lists close, as they were placed for the old size.
func relayout() -> void:
	Kit.retap(self)   # buttons built once (Auto-battle, the result's) take the touch layout's height
	_fit_gaps()
	_size_commands()
	_fit_bottom()
	_place_strip()
	if result_shown or busy:
		return
	_close_spells()
	_close_skills()
	_close_feats()
	_close_poisons()
	_build_commands()


## Android's back button: drop an aim, else shut an open list, else take back the last member's
## choice. False when there is nothing to undo.
func back() -> bool:
	if result_shown or not _on_top():   # (with the menu open over the fight, Back closes the menu)
		return false
	if not aiming.is_empty():
		_cancel_aim()
	elif feat_list != null:
		_close_feats()
	elif spell_list != null:
		_close_spells()
	elif skill_list != null:
		_close_skills()
	elif poison_list != null:
		_close_poisons()
	elif _can_undo():
		_undo()
	else:
		return false
	return true


func _exit_tree() -> void:
	BattleSpeed.active = false


## The screen's speed and Skip, side by side before Auto-battle. Look only: they change how long the screen takes.
func _build_speed_controls() -> void:
	speed_button = Kit.button("", _cycle_speed, Vector2(0, 34))
	skip_button = Kit.button("", _toggle_skip, Vector2(0, 34))
	for btn in [speed_button, skip_button]:
		btn.add_theme_font_size_override("font_size", 15)
		top_bar.add_child(btn)
	speed_button.name = "SpeedButton"
	skip_button.name = "SkipButton"
	_show_speed()


func _show_speed() -> void:
	if speed_button == null:
		return
	var compact := UiSettings.compact(self) or UiSettings.touch()   # the short words where the room is tight
	var n := BattleSpeed.chosen()
	speed_button.text = BattleSpeed.text("speed_compact" if compact else "speed", {"n": n})
	speed_button.add_theme_color_override("font_color", _ink(Kit.good() if n > 1 else Kit.TEXT))
	speed_button.tooltip_text = BattleSpeed.text("speed_tip", {"key": OS.get_keycode_string(BattleSpeed.key("speed"))})
	var on := UiSettings.battle_skip()
	skip_button.text = BattleSpeed.text(("skip_compact_" if compact else "skip_") + ("on" if on else "off"))
	skip_button.add_theme_color_override("font_color", _ink(Kit.good() if on else Kit.TEXT))
	skip_button.tooltip_text = BattleSpeed.text("skip_tip", {"key": OS.get_keycode_string(BattleSpeed.key("skip"))})
	if forward_button != null and is_instance_valid(forward_button):
		_show_forward()


func _cycle_speed() -> void:
	BattleSpeed.cycle()
	_show_speed()


func _toggle_skip() -> void:
	UiSettings.set_battle_skip(not UiSettings.battle_skip())
	_show_speed()


## Auto-battle's fast-forward: the top speed, or back to 1x when it is already there.
func _forward() -> void:
	var s := BattleSpeed.steps()
	BattleSpeed.set_speed(1 if BattleSpeed.chosen() == s[-1] else int(s[-1]))
	_show_speed()


func _show_forward() -> void:
	var n := BattleSpeed.chosen()
	var top: int = BattleSpeed.steps()[-1]
	forward_button.text = BattleSpeed.text("forward", {"n": top})
	forward_button.add_theme_color_override("font_color", _ink(Kit.good() if n == top and n > 1 else Kit.TEXT))
	forward_button.tooltip_text = BattleSpeed.text("forward_tip", {"n": top})


func _unhandled_input(ev: InputEvent) -> void:
	if ev is InputEventKey and ev.pressed and not ev.echo and not ev.ctrl_pressed and not ev.alt_pressed and not ev.meta_pressed and not result_shown:
		if ev.keycode == BattleSpeed.key("skip"):
			_toggle_skip()
			get_viewport().set_input_as_handled()
			return
		if ev.keycode == BattleSpeed.key("speed"):
			_cycle_speed()
			get_viewport().set_input_as_handled()
			return
	if ev.is_action_pressed("ui_cancel"):
		if back():
			get_viewport().set_input_as_handled()
		return
	var step := int(ev.is_action_pressed("battle_target_next")) - int(ev.is_action_pressed("battle_target_prev"))
	if step != 0 and _can_pick():
		_step_target(step)
		get_viewport().set_input_as_handled()
	elif ev.is_action_pressed("battle_focus") and _can_pick() and strip != null and aiming.is_empty():
		_focus()
		get_viewport().set_input_as_handled()


# ---------------------------------------------------------------- the target by gamepad and keyboard

## The app's PadFocus, or null (the stand-in app of a fight on the map passes on the real one's).
func _pad() -> Node:
	var host: Node = app.app if "app" in app and app.app != null else app
	return host.get("pad") as Node


## Whether nothing (the menu, a report, a lesson) lies over the fight.
func _on_top() -> bool:
	var pad := _pad()
	if pad == null:
		return not _held()
	return pad.layer() == pad_layer() and not _held()


## Whether a foe (or whom to heal) can be picked now: the player is giving commands and sees the field.
func _can_pick() -> bool:
	return cmd_round != null and not busy and not auto and not result_shown and not b.is_over() and not cmd_round.asking() \
		and spell_list == null and skill_list == null and poison_list == null and _on_top()


## The part of this screen the pad's focus belongs in (PadFocus.layer): a panel that waits for an answer, the result, an open
## list, else the whole screen.
func pad_layer() -> Control:
	for i in range(get_child_count() - 1, -1, -1):
		var c := get_child(i)
		if c is Control and c.has_meta("modal") and not c.is_queued_for_deletion():
			return c
	for c in [result_overlay, spell_list, skill_list, poison_list, feat_list]:
		if c != null and is_instance_valid(c):
			return c
	return self


## Where the pad's focus starts: on the first thing an open list offers (its Close stands far off at the right, so the way down
## from it is spelled out), else on the commands (null while a round plays: there are none).
func pad_start() -> Control:
	var on := pad_layer()
	if on in [spell_list, skill_list, poison_list, feat_list]:
		var buttons := on.find_children("*", "Button", true, false).filter(func(x): return x.is_visible_in_tree())
		if buttons.size() < 2:
			return on
		buttons[0].focus_neighbor_bottom = buttons[0].get_path_to(buttons[1])   # (the first is Close)
		buttons[1].focus_neighbor_top = buttons[1].get_path_to(buttons[0])
		return on.find_children("*", "ScrollContainer", true, false)[0]
	if on != self:
		return on
	return command_box if command_box != null and command_box.get_child_count() > 0 else null


## What the pad's buttons do now, for the strip of hints (data/ui/pad_hints.json).
func pad_context() -> String:
	if not _can_pick():
		return "panel"
	if str(aiming.get("aim", "")) == "ally":
		return "battle_ally"
	return "battle" if strip == null else "battle_party"


## The living foes as they stand on the screen, left to right and then top to bottom.
func _foe_order() -> Array:
	var order := b.living_enemies()
	order.sort_custom(func(p, q):
		var a := b.enemy_point(p)
		var c := b.enemy_point(q)
		if not is_equal_approx(a.x, c.x):
			return a.x < c.x
		return a.y < c.y if not is_equal_approx(a.y, c.y) else p < q)
	return order


## The next (1) or previous (-1) living foe becomes the target, or where an area is aimed; round and round. While a heal
## asks whom, the focus goes along the party's names instead, and A or Enter picks the one it is on.
func _step_target(step: int) -> void:
	if str(aiming.get("aim", "")) == "ally":
		_step_ally(step)
		return
	var order := _foe_order()
	if order.is_empty():
		return
	var at := order.find(target if aiming.is_empty() else aim_at)
	_pick_foe(order[posmod(at + step, order.size())] if at >= 0 else order[0 if step > 0 else -1])


func _step_ally(step: int) -> void:
	var names: Array = strip.chips.keys().filter(func(by): return b.unit(by).hp > 0).map(func(by): return strip.chips[by]["btn"])
	if names.is_empty():
		return
	var at := names.find(get_viewport().gui_get_focus_owner())
	(names[posmod(at + step, names.size())] if at >= 0 else names[0 if step > 0 else -1]).grab_focus()


## The foe picked, by a click, a pad or a key: the target, or where the area being aimed lands.
func _pick_foe(idx: int) -> void:
	if aiming.is_empty():
		target = idx
		_update_marks()
		_sync_orders()
		_say_target()
	else:
		aim_at = idx
		_show_area(aiming["ab"], aim_at)
		_build_commands()


## The target has fallen: the living foe that stood nearest to it is next (the first one when there was none).
func _next_target() -> int:
	if target < 0 or target >= b.enemies.size():
		return b.first_target()
	if b.enemies[target]["hp"] > 0:
		return target
	var best := -1
	var from := b.enemy_point(target)
	for i in _foe_order():
		if best < 0 or b.enemy_point(i).distance_squared_to(from) < b.enemy_point(best).distance_squared_to(from) - 0.001:
			best = i
	return best


## The names of the buttons (or, with the arrow keys in use, the keys) that pick a target; {} for a mouse or a finger.
func _pick_names() -> Dictionary:
	var pad := _pad()
	if pad == null or not (pad.used or pad.on):
		return {}
	if pad.used:
		return {"prev": GamePadHints.glyph("left_shoulder", pad.style), "next": GamePadHints.glyph("right_shoulder", pad.style), "ok": GamePadHints.glyph("a", pad.style)}
	var name := func(action: String) -> String:
		var keys: Array = WorldInput.keys_of(action)
		return "" if keys.is_empty() else str(keys[0])
	return {"prev": name.call("battle_target_prev"), "next": name.call("battle_target_next"), "ok": "Enter"}


## The player took up or put down a pad (or the arrow keys): room for the strip of hints, the target's outline (thicker then:
## there is no cursor to show what is meant), and the words of how to pick.
func _pad_changed() -> void:
	_fit_gaps()
	for en in enemy_nodes:
		_outline(en["sel"])
	_say_target()


func _outline(sel: Panel) -> void:
	var on := not _pick_names().is_empty()
	var look := Kit.style(Color(Kit.ACCENT, 0.12) if on else Color(0, 0, 0, 0), 8, Kit.ACCENT)
	if on:
		look.set_border_width_all(int(GamePadHints.setting("fight_outline_px")))
	sel.add_theme_stylebox_override("panel", look)


## Words the line over the commands again: the target changed, or the player took up or put down a pad.
func _say_target() -> void:
	if not is_inside_tree() or cmd_round == null or busy or auto or result_shown or b.is_over() or cmd_round.asking():
		return
	if not aiming.is_empty():
		_aim_hint()
	elif not cmd_round.ready() and cmd_round.cursor != -2:
		hint.text = _command_hint(active_by, cmd_round.menu(active_by))


# ---------------------------------------------------------------- figures

func _chips() -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 3)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return h


func _build_actors() -> void:
	var cls := d.heir.cls()
	hero_node = Control.new()
	hero_node.size = Vector2(124, 220)
	var hero_tex := SpriteArt.figure(d.heir)
	var hero_body := ColorRect.new()
	hero_body.gui_input.connect(func(ev: InputEvent): _on_party_input(-1, ev))
	hero_node.add_child(hero_body)
	if hero_tex != null:   # the figure from data/art; the clear body under it takes the taps and the flashes
		hero_body.color = Color(0, 0, 0, 0)
		hero_body.size = Vector2(124, 144)
		hero_pose = _pose(hero_tex, hero_body.size, 1.0, 0)
		hero_body.add_child(hero_pose)
	else:   # no figure for this class: the old block
		hero_body.color = Color(cls["color"])
		hero_body.size = Vector2(80, 110)
		hero_body.position = Vector2(22, 34)
		var head := ColorRect.new()
		head.color = Color("#f0d9b5")
		head.size = Vector2(40, 40)
		head.position = Vector2(42, 0)
		hero_node.add_child(head)
	if _backdrop():
		hero_node.add_child(_plate(Vector2(-3, 144), Vector2(130, 57)))
	hero_label = Kit.label("%s  Lv%s" % [d.heir.name, GameText.num(d.heir.level)], 14)
	hero_label.position = Vector2(0, 146)
	hero_label.size = Vector2(124, 20)
	hero_label.clip_text = true
	hero_node.add_child(hero_label)
	hero_info = Kit.label("", 12, Kit.dim())
	hero_info.position = Vector2(0, 165)
	hero_node.add_child(hero_info)
	hero_hp = _thin_bar(Kit.good(), d.heir.max_hp(), d.heir.hp, Vector2(124, 9))
	hero_hp.position = Vector2(0, 184)
	hero_node.add_child(hero_hp)
	hero_mp = _thin_bar(Kit.MP_BLUE, maxf(1.0, d.heir.max_mp()), d.heir.mp, Vector2(124, 5), "mp")
	hero_mp.position = Vector2(0, 195)
	hero_node.add_child(hero_mp)
	hero_chips = _chips()
	hero_chips.position = Vector2(0, 203)
	hero_node.add_child(hero_chips)
	arena.add_child(hero_node)

	for a in b.allies:
		ally_nodes.append(_build_ally(a))

	_build_foes(0)


## The figures of the foes from index `from` on (a foe that joins a fight later is built when its event plays).
func _build_foes(from: int) -> void:
	var solo := from == 0 and b.enemies.size() == 1
	for i in range(from, b.enemies.size()):
		var e: Dictionary = b.enemies[i]
		var root := Control.new()
		var w := 170.0 if e["boss"] else (120.0 if solo else 88.0)
		var h := 190.0 if e["boss"] else (110.0 if solo else 76.0)
		root.size = Vector2(w, h + 50)
		var mark := Panel.new()
		mark.add_theme_stylebox_override("panel", Kit.style(Color(AREA, 0.12), 10, AREA))
		mark.size = Vector2(w + 18, h + 18)
		mark.position = Vector2(-9, -9)
		mark.visible = false
		mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
		root.add_child(mark)
		var sel := Panel.new()
		_outline(sel)
		sel.size = Vector2(w + 10, h + 10)
		sel.position = Vector2(-5, -5)
		sel.visible = false
		sel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		root.add_child(sel)
		var tex: Texture2D = SpriteArt.master(str(e.get("master_of", ""))) if e.has("master_of") else null   # a trial's master has a look of its own
		if tex == null:
			tex = SpriteArt.creature(str(e.get("id", "")))
		var body := ColorRect.new()
		body.color = Color(e["color"]) if tex == null else Color(0, 0, 0, 0)
		body.size = Vector2(w, h)
		body.mouse_filter = Control.MOUSE_FILTER_STOP
		var idx := i
		body.gui_input.connect(func(ev: InputEvent): _on_foe_input(idx, ev))
		TouchHint.on_hover(body, func(): _on_foe_hover(idx, true), func(): _on_foe_hover(idx, false))
		root.add_child(body)
		var pose: Control = null
		if tex != null:   # the creature from data/art, standing on the bottom of its box
			pose = _pose(tex, Vector2(w, h), -1.0, i + 1)
			body.add_child(pose)
			if int(e["hp"]) <= 0:
				pose.fall(true)
		else:   # no sprite: the old block with two eyes
			for ex in [0.28, 0.62]:
				var eye := ColorRect.new()
				eye.color = Color("#101010")
				eye.size = Vector2(w * 0.1, w * 0.1)
				eye.position = Vector2(w * ex, h * 0.22)
				eye.mouse_filter = Control.MOUSE_FILTER_IGNORE
				body.add_child(eye)
		var lv_text := "Lv %s" % GameText.num(int(e.get("level", 1)))
		# Late-generation levels are long: the text shrinks to stay inside the body. It is inked
		# against the body's colour, no outline: an outline smears once a full arena is shrunk to fit.
		var lv_size := 13
		var font := get_theme_default_font()
		while lv_size > 8 and font.get_string_size(lv_text, HORIZONTAL_ALIGNMENT_LEFT, -1, lv_size).x > w - 8.0:
			lv_size -= 1
		var pale := tex == null and Color(e["color"]).get_luminance() > 0.45
		var elite := str(e["name"]).begins_with("Elite") or e.has("elite")
		var lv := Kit.label(lv_text, lv_size, (Kit.ACCENT.darkened(0.6) if elite else Kit.BG) if pale else (Kit.ACCENT if elite else Kit.TEXT))
		if tex != null:   # over a sprite the level sits on a dark tag, so it reads on any colour
			lv.add_theme_stylebox_override("normal", _level_tag())
		lv.position = Vector2(4, h - 22)
		lv.mouse_filter = Control.MOUSE_FILTER_IGNORE
		body.add_child(lv)
		if _backdrop():
			var name_w := get_theme_default_font().get_string_size(str(e["name"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
			root.add_child(_plate(Vector2(-3, h + 1), Vector2(maxf(w, minf(name_w, w + 64.0)) + 6.0, 32)))
		var lbl := Kit.label(e["name"], 13, GamePlague.infected_color() if e.has("infected") else (Kit.ACCENT if e.has("elite") else Kit.TEXT))
		lbl.position = Vector2(0, h + 3)
		lbl.size = Vector2(w + 64, 18)
		lbl.clip_text = true
		lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		lbl.z_index = 1
		root.add_child(lbl)
		var hp := _thin_bar(Kit.bad(), e["max_hp"], e["hp"], Vector2(w, 8))
		hp.position = Vector2(0, h + 23)
		root.add_child(hp)
		var chips := _chips()
		chips.position = Vector2(0, h + 33)
		chips.z_index = 1
		root.add_child(chips)
		var flag := _flag("focus", AllyOrders.text("mark_focus"), Kit.ACCENT)   # the party's focus: set from the orders row
		flag["box"].position = Vector2(0, 2)
		root.add_child(flag["box"])
		arena.add_child(root)
		if bool(e.get("fled", false)):
			root.visible = false   # a fight reopened after a foe ran off: it is not on the field
		enemy_nodes.append({"root": root, "body": body, "pose": pose, "hp": hp, "sel": sel, "mark": mark, "chips": chips, "w": w, "h": h, "focus": flag})


## A companion: smaller figure in class colours with a race-tinted head, name, level and HP.
func _build_ally(a: GameHeir) -> Dictionary:
	var root := Control.new()
	root.size = Vector2(110, 172)
	var beast := a.has_meta("creature")   # a kept creature beside the party (GameCreatureAllies): its own sprite, turned to the foes
	var risen := a.has_meta("undead")   # a raised servant (GameRaiseDead): the foe's own sprite, turned and pale
	var tex := SpriteArt.creature_ally(str(a.get_meta("species", ""))) if beast else (SpriteArt.undead_ally(str(a.get_meta("species", ""))) if risen else SpriteArt.figure(a))
	var pose: Control = null
	var body := ColorRect.new()
	var by := ally_nodes.size()   # this companion's index: the figures are built in party order
	body.gui_input.connect(func(ev: InputEvent): _on_party_input(by, ev))
	root.add_child(body)
	if tex != null:   # the figure from data/art; the clear body under it takes the taps, flashes and the KO dimming
		body.color = Color(0, 0, 0, 0)
		body.size = Vector2(110, 100)
		pose = _pose(tex, body.size, 1.0, ally_nodes.size() + 5)
		body.add_child(pose)
		if a.hp <= 0:
			pose.fall(true)
	else:   # no figure for this class: the old block with a race-tinted head
		body.color = Color(a.cls()["color"])
		body.size = Vector2(58, 72)
		body.position = Vector2(26, 28)
		var head := ColorRect.new()
		head.color = Color(a.race().get("color", "#f0d9b5"))
		head.size = Vector2(30, 30)
		head.position = Vector2(40, 0)
		root.add_child(head)
	var ko := Kit.label("KO", 22, Kit.bad())
	ko.add_theme_color_override("font_outline_color", Color.BLACK)
	ko.add_theme_constant_override("outline_size", 6)
	ko.position = Vector2(38, 46)
	ko.visible = a.hp <= 0
	root.add_child(ko)
	if _backdrop():
		root.add_child(_plate(Vector2(-3, 101), Vector2(116, 54)))
	var nm := Kit.label(a.name, 13)
	nm.position = Vector2(0, 103)
	nm.size = Vector2(110, 18)
	nm.clip_text = true
	root.add_child(nm)
	var info := Kit.label("", 12, Kit.dim())
	info.position = Vector2(0, 120)
	root.add_child(info)
	var hp := _thin_bar(Kit.good(), a.max_hp(), a.hp, Vector2(110, 8))
	hp.position = Vector2(0, 139)
	root.add_child(hp)
	var mp := _thin_bar(Kit.MP_BLUE, maxf(1.0, a.max_mp()), a.mp, Vector2(110, 5), "mp")
	mp.position = Vector2(0, 149)
	mp.visible = not beast   # a creature casts nothing
	root.add_child(mp)
	var chips := _chips()
	chips.position = Vector2(0, 156)
	root.add_child(chips)
	var mark := _flag("", "", Kit.TEXT)   # what this companion will do this round
	mark["box"].position = Vector2(0, 2)
	root.add_child(mark["box"])
	if a.hp <= 0:
		body.modulate = Color(0.35, 0.35, 0.4)
	arena.add_child(root)
	return {"root": root, "body": body, "pose": pose, "hp": hp, "mp": mp, "info": info, "ko": ko, "down": a.hp <= 0, "chips": chips, "mark": mark}


## The land the fight is in (SceneryArt: the place's scene in its weather and season), filling the arena
## behind everything in it (cropped to the arena's shape in _layout), under a veil of the panel's colour so
## the fighters and their names stand out; a thicker veil with high contrast on. Nothing is drawn for a
## place without a scene. A fight in the far world is drawn in its own land (`land`), not the family's place. With the World view set to 2.5D the land is the 3D stage (BattleStage3D) instead, under a veil of its own.
func _build_scenery() -> void:
	if BattleStage3D.wanted():   # the World view is 2.5D: the land as a small 3D stage instead of the painted scene
		stage = BattleStage3D.new()
		stage.name = "Stage3D"
		stage.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		arena.add_child(stage)
		stage.setup(d, b, land)
		_veil(float(BattleStage3D.setting("veil_high_contrast" if UiSettings.high_contrast() else "veil")))
		return
	var tex := SceneryArt.for_world(d.world) if land == "" else SceneryArt.texture(land, d.world.weather_id, str(d.world.season().get("id", "")))
	var lair := GameVariety.arena_place(b)   # a legend is fought in its own lair
	if lair != "":
		tex = SceneryArt.texture(lair, d.world.weather_id, str(d.world.season().get("id", "")))
	if tex == null:
		return
	var shown := AtlasTexture.new()
	shown.atlas = tex
	shown.filter_clip = true
	shown.region = Rect2(Vector2.ZERO, Vector2(tex.get_width(), tex.get_height()))
	scenery = TextureRect.new()
	scenery.texture = shown
	scenery.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	scenery.stretch_mode = TextureRect.STRETCH_SCALE
	scenery.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	scenery.mouse_filter = Control.MOUSE_FILTER_IGNORE
	scenery.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	arena.add_child(scenery)
	_veil(SceneryArt.veil(UiSettings.high_contrast()))


## The veil of the panel's colour over the land, so the fighters and their names stand out.
func _veil(alpha: float) -> void:
	var veil := ColorRect.new()
	veil.color = Color(Kit.BG, alpha)
	veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	arena.add_child(veil)


## Whether the land is drawn behind the fight (painted or as the 2.5D stage): the figures' names then sit on plates.
func _backdrop() -> bool:
	return scenery != null or stage != null


## The dark plate under a figure's name and bars when scenery is drawn, so they read over any ground.
func _plate(at: Vector2, size: Vector2) -> Panel:
	var p := Panel.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(Kit.BG, 0.72)
	sb.set_corner_radius_all(4)
	p.add_theme_stylebox_override("panel", sb)
	p.position = at
	p.size = size
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.set_meta("plate", true)
	return p


## The dark tag a foe's level sits on when the foe is drawn from a sprite.
func _level_tag() -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(Kit.BG, 0.78)
	sb.set_corner_radius_all(3)
	sb.content_margin_left = 3
	sb.content_margin_right = 3
	return sb


## A bar exactly `size` tall (Kit bars pad to the stylebox margins).
func _thin_bar(color: Color, max_value: float, value: float, size: Vector2, kind: String = "hp") -> ProgressBar:
	var pb := Kit.bar(color, max_value, value, size)
	for k in ["background", "fill"]:
		(pb.get_theme_stylebox(k) as StyleBoxFlat).set_content_margin_all(0)
	if skinned:
		BattleSkin.thin_bar(pb, kind)
	return pb


# ---------------------------------------------------------------- the field

## Paces on the field to pixels in the arena: the rearmost companion at the left edge, the back
## row near the right, and every place in the formation inside the arena's height.
func _px(p: Vector2) -> Vector2:
	var f: Dictionary = GameCombat.formation()["field"]
	var x0 := GameCombat.heir_point().x
	var reach := float(f["spacing"]) * float(maxi(int(f["row_max"]["front"]), int(f["row_max"]["back"])) - 1) * 0.5
	for i in maxi(1, b.allies.size()):
		var a := GameCombat.ally_point(i)
		x0 = minf(x0, a.x)
		reach = maxf(reach, absf(a.y))
	reach += 1.3
	var x1 := float(f["rows"]["back"])
	var sz := arena.size
	return Vector2(sz.x * (0.06 + (p.x - x0) / maxf(1.0, x1 - x0) * 0.8), sz.y * (0.5 + p.y / (2.0 * reach)))


## Top-left corner that puts `node` around `center`, kept inside the arena.
func _spot(node: Control, center: Vector2, anchor_y: float) -> Vector2:
	var sz := node.size * node.scale
	var pos := center - Vector2(sz.x * 0.5, anchor_y * node.scale.y)
	pos.x = clampf(pos.x, 0.0, maxf(0.0, arena.size.x - sz.x))
	# A standing figure's breath lifts its sprite a few pixels, so none is placed flush with the arena's top: the lift
	# would be cut off by the arena's clip at the top of each breath.
	var top := minf(BREATH_ROOM * node.scale.y, maxf(0.0, arena.size.y - sz.y))
	pos.y = clampf(pos.y, top, maxf(top, arena.size.y - sz.y))
	return pos


func _foe_spot(i: int) -> Vector2:
	var en: Dictionary = enemy_nodes[i]
	return _spot(en["root"], _px(b.enemy_point(i)), float(en["h"]) * 0.5 + 10.0)


func _layout() -> void:
	if arena == null or hero_node == null:
		return
	# The field is drawn for an arena about 460 tall; a shorter one shrinks the figures to match.
	figure_scale = clampf(arena.size.y / 460.0, float(UiSettings.setting("figure_min_scale")), 1.0)   # (a phone at 200% text leaves the arena very little height)
	for n in [hero_node] + ally_nodes.map(func(a): return a["root"]) + enemy_nodes.map(func(e): return e["root"]):
		(n as Control).scale = Vector2(figure_scale, figure_scale)
	hero_node.position = _spot(hero_node, _px(b.unit_point(-1)), 90.0)
	for i in ally_nodes.size():
		ally_nodes[i]["root"].position = _spot(ally_nodes[i]["root"], _px(b.unit_point(i)), 64.0)
	for i in enemy_nodes.size():
		enemy_nodes[i]["root"].position = _foe_spot(i)
	if scenery != null:   # the scene stretched over the arena, cropped to its shape so nothing sticks out
		var land := (scenery.texture as AtlasTexture).atlas
		(scenery.texture as AtlasTexture).region = SceneryArt.crop(Vector2(land.get_width(), land.get_height()), arena.size)
	field.queue_redraw()


## The area being aimed, drawn on the ground in paces mapped to the screen, over any ground a feat
## has fouled.
func _draw_field() -> void:
	if not b.is_over():
		_draw_ground()
	if shown.is_empty() or b.is_over():
		return
	var ab: Dictionary = shown["ab"]
	var at := b._valid_target(int(shown["at"]))
	if at < 0:
		return
	var origin := b.cast_point(int(shown["by"]))
	var aim := b.enemy_point(at)
	var t: Dictionary = ab.get("target", {})
	var pts := PackedVector2Array()
	match GameCombat.shape(ab):
		"burst":
			var r := float(t.get("radius", 3.0))
			var centre := origin if GameCombat.around_self(ab) else aim
			for k in 40:
				pts.append(_px(centre + Vector2.from_angle(TAU * float(k) / 40.0) * r))
		"cone":
			var reach := float(t.get("range", 16.0))
			var half := deg_to_rad(float(t.get("angle", 60.0)) * 0.5)
			var dir := (aim - origin).angle()
			pts.append(_px(origin))
			for k in 25:
				pts.append(_px(origin + Vector2.from_angle(dir - half + 2.0 * half * float(k) / 24.0) * reach))
		"line":
			var along := (aim - origin).normalized()
			var side := Vector2(-along.y, along.x) * float(t.get("width", 3.0)) * 0.5
			var end := origin + along * float(t.get("length", 18.0))
			pts = PackedVector2Array([_px(origin + side), _px(end + side), _px(end - side), _px(origin - side)])
	if pts.size() >= 3:
		field.draw_colored_polygon(pts, Color(AREA, 0.13))
		var ring := pts.duplicate()
		ring.append(pts[0])
		field.draw_polyline(ring, Color(AREA, 0.7), 2.0)


## Caltrops, a mire: each field's reach, with its name and the rounds it still holds at its near edge.
func _draw_ground() -> void:
	var font := field.get_theme_default_font()
	for f in b.fields:
		var c := Vector2(float(f["x"]), float(f["y"]))
		var r := float(f["radius"])
		var col := Color(str(f["color"]))
		var pts := PackedVector2Array()
		for k in 36:
			pts.append(_px(c + Vector2.from_angle(TAU * float(k) / 36.0) * r))
		field.draw_colored_polygon(pts, Color(col, 0.16))
		var ring := pts.duplicate()
		ring.append(pts[0])
		field.draw_polyline(ring, Color(col, 0.6), 1.5)
		var edge := _px(c - Vector2(r, 0))
		field.draw_string(font, edge + Vector2(8, 4), "%s %d" % [f["name"], b.field_turns_left(f)], HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(col, 0.95))


func _show_area(ab: Dictionary, at: int) -> void:
	shown = {} if ab.is_empty() or not GameCombat.aims_at_foe(ab) else {"ab": ab, "at": at, "by": active_by}
	_update_marks()
	field.queue_redraw()


# ---------------------------------------------------------------- input

func _on_foe_input(idx: int, ev: InputEvent) -> void:
	if not (ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT) or b.enemies[idx]["hp"] <= 0 or busy:
		return
	if aiming.is_empty():
		_pick_foe(idx)
		if ev.double_click and cmd_round != null and not auto and strip != null:   # a double tap is the party's Focus
			_focus()
	elif str(aiming.get("aim", "")) == "ally":
		return   # a heal asks whom among the party, not which foe
	elif idx == aim_at:
		_confirm_aim()
	else:
		_pick_foe(idx)


func _on_foe_hover(idx: int, inside: bool) -> void:
	if aiming.is_empty() or busy or b.enemies[idx]["hp"] <= 0 or str(aiming.get("aim", "")) == "ally":
		return
	var at := idx if inside else aim_at
	_show_area(aiming["ab"], at)
	if is_instance_valid(aim_info):
		aim_info.text = _aim_text(aiming["ab"], at, at != aim_at)


## An area ability waits for the player to pick where it lands; single strikes go to the target.
## Aiming starts on the target if the area reaches it, else on the first foe it does reach; a
## plague vial starts where its burst catches the most foes. `cmd` is what it queues (made from the
## other arguments when not given): the active member's, with the foe set when it is confirmed.
func _begin_aim(ab: Dictionary, skill: int, spell: String, feat: int = -1, item: String = "", cmd: Dictionary = {}) -> void:
	var by := active_by
	if cmd.is_empty():
		cmd = _ability_cmd(by, skill, spell, feat, item)
	aiming = {"by": by, "ab": ab, "cmd": cmd, "aim": "area", "skill": skill, "spell": spell, "feat": feat, "item": item}
	aim_at = b._valid_target(target)
	if item != "":
		aim_at = GamePlague.best_aim(b, ab, aim_at)
	if aim_at not in b.aoe_targets(ab, by, aim_at):
		for i in b.living_enemies():
			if i in b.aoe_targets(ab, by, i):
				aim_at = i
				break
	_show_area(ab, aim_at)
	_build_commands()


## A single heal asks whom among the party: a name on the strip, a figure, or the most hurt.
func _begin_ally_aim(row: Dictionary) -> void:
	aiming = {"by": active_by, "ab": row["ab"], "cmd": (row["cmd"] as Dictionary).duplicate(true), "aim": "ally", "skill": -1, "spell": "", "feat": -1, "item": ""}
	_build_commands()


func _cancel_aim() -> void:
	aiming = {}
	_show_area({}, -1)
	_build_commands()


func _confirm_aim() -> void:
	if _guarded() or aiming.is_empty() or str(aiming["aim"]) == "ally" or b.aoe_targets(aiming["ab"], int(aiming["by"]), aim_at).is_empty():
		return
	var plan := aiming
	var at := aim_at
	aiming = {}
	_show_area({}, -1)
	if float(plan["ab"].get("mult", 0.0)) > 0.0:
		target = at
	var cmd: Dictionary = (plan["cmd"] as Dictionary).duplicate(true)
	if cmd_round.aim_of(cmd, int(plan["by"])) == "area":   # aimed at a foe; an around-self burst is not
		cmd["target"] = "enemy:%d" % at
	_submit(int(plan["by"]), cmd)


## The heal goes to `by` (a name or figure that was picked), or "" for the most hurt at their turn.
func _confirm_ally(by: int, most_hurt: bool = false) -> void:
	if _guarded() or aiming.is_empty() or str(aiming["aim"]) != "ally" or (not most_hurt and b.unit(by).hp <= 0):
		return
	var plan := aiming
	aiming = {}
	var cmd: Dictionary = (plan["cmd"] as Dictionary).duplicate(true)
	cmd["target"] = "" if most_hurt else GameBattle.ref_of(by)
	var owner := get_viewport().gui_get_focus_owner()
	if owner != null and strip != null and strip.is_ancestor_of(owner):
		owner.release_focus()   # a pad picked the name: its focus goes back to the commands
	_submit(int(plan["by"]), cmd)


## The command for an ability named the old way: a skill's index, a spell's id, a feat's slot, a vial.
func _ability_cmd(by: int, skill: int, spell: String, feat: int, item: String) -> Dictionary:
	var id := spell
	var kind := "spell"
	if item != "":
		kind = "vial"
		id = item
	elif feat >= 0:
		kind = "feat"
		id = str(b.unit_feats(by)[feat]) if feat < b.unit_feats(by).size() else ""
	elif skill >= 0:
		kind = "skill"
		var skills: Array = GameSkillTree.skills(b.unit(by))
		id = str(skills[skill]["id"]) if skill < skills.size() else ""
	return {"act": "ability", "kind": kind, "id": id, "target": ""}


## A command button was pressed: the row says what it is, what it costs and how it is aimed.
## Area abilities wait to be aimed; a foe aim takes the highlighted foe; a heal asks whom.
func _choose(row: Dictionary) -> void:
	if busy or cmd_round == null or b.is_over() or _guarded():
		return
	var cmd: Dictionary = (row["cmd"] as Dictionary).duplicate(true)
	var ab: Dictionary = row["ab"]
	if not ab.is_empty() and GameCombat.is_aoe(ab):
		var keys := _ability_keys(active_by, cmd)
		_begin_aim(ab, int(keys[0]), str(keys[1]), int(keys[2]), str(keys[3]), cmd)
		return
	match str(row["aim"]):
		"foe":
			cmd["target"] = "enemy:%d" % b._valid_target(target)
		"ally":
			if cmd_round.members().size() > 1:
				_begin_ally_aim(row)
				return
	_submit(active_by, cmd)


## The old-style handles of an ability command: [skill index, spell id, feat slot, vial id].
func _ability_keys(by: int, cmd: Dictionary) -> Array:
	var id := str(cmd.get("id", ""))
	match str(cmd.get("kind", "")):
		"vial":
			return [-1, "", -1, id]
		"feat":
			return [-1, "", b.unit_feats(by).find(id), ""]
		"skill":
			var skills: Array = GameSkillTree.skills(b.unit(by))
			for i in skills.size():
				if str(skills[i].get("id", "")) == id:
					return [i, "", -1, ""]
			return [-1, "", -1, ""]
	return [-1, id, -1, ""]


## Queues the member's command. A refused one says why and nothing changes; once the round is
## ready and only one member took orders, it plays at once (a solo hunt, as ever).
func _submit(by: int, cmd: Dictionary) -> void:
	if busy or cmd_round == null or cmd_round.asking():   # a question is open: the round is mid-play
		return
	_close_spells()
	_close_skills()
	_close_feats()
	var why := cmd_round.queue(by, cmd)
	if why != "":
		_build_commands()
		hint.text = why
		return
	if cmd_round.ready() and cmd_round.auto_commits():
		_commit()
	else:
		_build_commands()


## A foe is about to strike a hurt member and the round waits: one button for each member on manual
## control who can step in front, and one to let the blow land. Auto waits until it is answered.
func _build_reaction() -> void:
	var r := cmd_round.reaction_view()
	auto_button.disabled = true
	aiming = {}
	_show_area({}, -1)
	var tag := "%s (%s/%s)" % [r["for_name"], GameText.num(int(r["hp"])), GameText.num(int(r["max_hp"]))]
	hint.text = "Cover %s?" % r["for_name"]
	for text in ["%s swings at %s. Who steps in?" % [r["foe_name"], tag], "%s is about to be hit. Cover?" % tag]:
		if _fits(text, 14, cmd_w - 40.0):
			hint.text = text
			break
	var col := VBoxContainer.new()
	for k in (r["by"] as Array).size():
		var by := int(r["by"][k])
		var name: String = r["names"][k]
		var btn := Kit.button("%s covers" % name, func(): _answer(by))
		btn.set_meta("compact", name)
		btn.tooltip_text = "%s steps in front of the blow aimed at %s and takes it instead." % [name, r["for_name"]]
		col.add_child(btn)
	var no := Kit.button("Let it land", func(): _answer(-2))
	no.set_meta("compact", "No")
	no.tooltip_text = "Nobody steps in; you are not asked about %s again this round." % r["for_name"]
	col.add_child(no)
	_lay_out_commands([col])


## The answer to the question: the blow lands on whoever was chosen, and the round plays on from there.
func _answer(by: int) -> void:
	if busy or cmd_round == null or not cmd_round.asking() or _guarded():
		return
	_do(func(): cmd_round.answer(by), b.events.size())


## Fight! (or Flee!), or the only command a solo hunt needs: the round plays out.
func _commit() -> void:
	if busy or cmd_round == null or not cmd_round.ready() or _guarded():
		return
	_do(func(): cmd_round.resolve())


func _can_undo() -> bool:
	return cmd_round != null and not busy and not auto and not result_shown and bool(cmd_round.view()["can_back"])


## The last member to choose is asked again.
func _undo() -> void:
	if busy or cmd_round == null or _guarded():
		return
	aiming = {}
	_show_area({}, -1)
	_close_spells()
	_close_skills()
	_close_feats()
	cmd_round.back()
	_build_commands()


func _repeat() -> void:
	if busy or cmd_round == null or _guarded():
		return
	var res := cmd_round.repeat_last()
	_build_commands()
	var fallback: Array = (res["fallback"] as Array).map(func(by): return b.unit(by).name)
	if not fallback.is_empty():
		hint.text = "%s fight%s on their own this round." % [GameParty.names_text(fallback), "s" if fallback.size() == 1 else ""]


## The Cover button: the next member for this one to cover (none after the last). It is a standing
## reaction, so it stays set from round to round.
func _cycle_cover(by: int) -> void:
	if busy or cmd_round == null or _guarded():
		return
	cmd_round.set_cover(by, cmd_round.next_cover(by))
	_build_commands()


func _set_member_auto(by: int) -> void:
	if busy or cmd_round == null or _guarded():
		return
	cmd_round.set_auto(by, true)
	_build_commands()


## A tap on a party chip: it picks the heal's target while one is asked; otherwise it asks that
## member (a queued one to change their mind, an Auto one to take over). Held and fallen members
## cannot be asked.
func _on_chip(by: int) -> void:
	if busy or cmd_round == null or auto or result_shown or cmd_round.asking():
		return
	if str(aiming.get("aim", "")) == "ally":
		_confirm_ally(by)
		return
	if cmd_round.state_of(by) != "ready":
		return
	if bool(cmd_round.auto.get(by, false)):
		cmd_round.set_auto(by, false)
	elif not cmd_round.focus(by):
		return
	aiming = {}
	_show_area({}, -1)
	_close_spells()
	_close_skills()
	_close_feats()
	_build_commands()


func _on_party_input(by: int, ev: InputEvent) -> void:
	if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT and not busy and str(aiming.get("aim", "")) == "ally":
		_confirm_ally(by)


# ---------------------------------------------------------------- commands

## A finger's double tap lands twice on whatever is under it: a panel rebuilt by the first tap must not
## act on the second, or it would pick for the next member, or confirm what was never reviewed.
## Taps are ignored for tap_guard_ms after the commands or a list change (mouse clicks are not held up).
func _arm_guard() -> void:
	_guard_until = Time.get_ticks_msec() + int(UiSettings.setting("tap_guard_ms"))


func _guarded() -> bool:
	return TouchHint.finger and Time.get_ticks_msec() < _guard_until


## The fight has companions: each member's command is asked in turn.
func _party() -> bool:
	return not b.allies.is_empty()


func _build_commands() -> void:
	Kit.clear(command_box)
	aim_info = null
	_arm_guard()
	auto_button.disabled = false
	if auto and not b.is_over():
		_build_auto_commands()
		return
	if cmd_round == null or b.is_over():
		return
	_sync_strip()
	if cmd_round.asking():
		_build_reaction()
		return
	if not aiming.is_empty():
		_build_aim_commands()
		return
	if cmd_round.ready():
		if _only_held_left():
			_pass_held()
		else:
			_build_confirm()
		return
	if cmd_round.cursor == -2:
		return
	active_by = cmd_round.cursor
	var by := active_by
	var u := b.unit(by)
	var rows: Array = cmd_round.menu(by)
	hint.text = _command_hint(by, rows)
	var cols := 4.0 if _party() else 3.0
	var col1 := VBoxContainer.new()
	var col2 := VBoxContainer.new()
	var col3 := VBoxContainer.new()
	col1.add_child(_basic_button("Attack", _basic(rows, "attack")))
	col1.add_child(_basic_button("Defend", _basic(rows, "defend")))
	var feats := _group(rows, "feat")
	var ready := feats.filter(func(r): return r["enabled"]).size()
	var fb := Kit.button("Feats (%d ready)" % ready if not feats.is_empty() else "Feats", func(): _open_feats())
	if not feats.is_empty():
		fb.set_meta("compact", "Feats (%d)" % ready)
	fb.disabled = feats.is_empty()
	fb.tooltip_text = "%s's readied feats: no MP, a cooldown each." % u.name if not feats.is_empty() else "%s has no feats readied." % u.name
	col1.add_child(fb)
	# One button per skill open from level 1; every later class skill is in the Skills list.
	var skills := _group(rows, "skill")
	var later: Array = []
	for row in skills:
		if not row["first"]:
			later.append(row)
			continue
		var s: Dictionary = row["ab"]
		var one := "%s (%s)" % [s["name"], row["cost"]]
		var two := _short() or not _fits(one, 14, (cmd_w - 40.0) / cols - 20.0)
		var btn := _small_button("%s\n%s" % [s["name"], row["cost"]] if two else one, func(): _choose(row))
		if two:   # the cost under the name: a narrow column cannot hold both on one line
			btn.add_theme_font_size_override("font_size", 13)
			btn.add_theme_constant_override("line_spacing", -2)
		btn.disabled = not row["enabled"]
		btn.tooltip_text = "%s  -  %s\n%s" % [s["name"], GameCombat.shape_text(s), GameCombat.describe(s)]
		if btn.disabled:
			btn.tooltip_text += "\n" + str(row["why"])
		TouchHint.on_hover(btn, func(): _show_area(s, target), func(): _show_area({}, -1))
		col2.add_child(btn)
	if not later.is_empty():
		var usable := later.filter(func(r): return r["enabled"]).size()
		var kb := _small_button("Skills (%d ready)" % usable, func(): _open_skills())
		kb.set_meta("compact", "Skills (%d)" % usable)
		var nxt := GameSkills.next_unlock(u)
		kb.tooltip_text = "%s's later class skills%s." % [u.name, "" if nxt.is_empty() else "; next: %s at level %s" % [nxt["name"], GameText.num(int(nxt["level"]))]]
		col2.add_child(kb)
	var kit := GamePlague.toxins_carried(d.heir).size() + GamePlague.vials_carried(d.heir).size()
	if by < 0 and (kit > 0 or not b.coating.is_empty()):   # the pack is the heir's
		var n := 0
		for id in d.heir.inventory:
			if GameItems.kind_of(id) in ["toxin", "vial"]:
				n += 1
		var pb := _small_button("Poisons (%d)" % n, func(): _open_poisons())
		pb.disabled = n == 0
		pb.tooltip_text = "Coat the blade with a toxin (no turn) or throw a plague vial."
		col2.add_child(pb)
	var spells := _group(rows, "spell")
	if not GameCombat.class_spell_plan(u.class_id).is_empty() or not spells.is_empty():
		var sb := Kit.button("Spells (%d)" % spells.size(), func(): _open_spells())
		sb.disabled = spells.is_empty()
		sb.tooltip_text = "The spells %s knows." % u.name if not spells.is_empty() else "%s has learned no spells yet." % u.name
		col3.add_child(sb)
	var potion := _basic(rows, "potion")
	var pot := Kit.button("Potion (%s)" % GameText.num(int(str(potion["cost"]).get_slice(" ", 0))), func(): _choose(potion))
	pot.disabled = not potion["enabled"]
	if pot.disabled:
		pot.tooltip_text = str(potion["why"])
	col3.add_child(pot)
	col3.add_child(_basic_button("Flee", _basic(rows, "flee")))
	_lay_out_commands([col1, col2, col3], _round_buttons(by))


func _group(rows: Array, group: String) -> Array:
	return rows.filter(func(r): return r["group"] == group)


## The menu row of a basic command: "attack", "defend", "potion" or "flee".
func _basic(rows: Array, act: String) -> Dictionary:
	for r in rows:
		if r["group"] == "basic" and r["cmd"]["act"] == act:
			return r
	return {}


func _basic_button(text: String, row: Dictionary) -> Button:
	var btn := Kit.button(text, func(): _choose(row))
	btn.disabled = not bool(row["enabled"])
	if btn.disabled:
		btn.tooltip_text = str(row["why"])
	return btn


## "Bren Cask (2 of 4)  (tap an enemy to target it)": whose move is asked, as much as the panel's
## width holds. A solo hunt keeps its plain "Commands".
func _command_hint(by: int, rows: Array) -> String:
	var tail := "(%s an enemy to target it)" % Kit.click()
	var names := _pick_names()
	if not names.is_empty() and target >= 0 and target < b.enemies.size():
		names["name"] = str(b.enemies[target]["name"])
		tail = GamePadHints.battle_text("target", names)
	if strip == null:
		return "Commands  " + tail
	var flee := _basic(rows, "flee")
	if not flee.is_empty() and not flee["enabled"]:   # a greyed Flee says why
		tail = "(Flee: %s)" % str(flee["why"]).trim_suffix(".")
	var manual: Array = cmd_round.members().filter(func(m): return cmd_round.state_of(m) == "ready" and not bool(cmd_round.auto.get(m, false)))
	var pos := manual.filter(func(m): return m <= by).size()
	var head := b.unit(by).name
	if manual.size() > 1:
		head = "%s (%d of %d)" % [head, pos, manual.size()]
	for text in ["%s  %s" % [head, tail], head]:
		if _fits(text, 14, cmd_w - 40.0):
			return text
	return head


## Auto for the active member, their standing Cover, and Back (or, before anything is chosen, Repeat):
## the round controls a party gets beside the commands. A short screen deals them two to a column.
func _round_buttons(by: int) -> Array:
	if strip == null:
		return []
	var out: Array = []
	var ab := Kit.button("Auto", func(): _set_member_auto(by))
	ab.tooltip_text = "%s %s their name to take over again." % [GameSkills.style_text(b.unit(by)), Kit.click().capitalize()]
	out.append(ab)
	var cref := str(cmd_round.covers.get(by, ""))
	var cname := "none" if cref == "" else b.unit(GameRound._party_index(cref)).name
	var cb := Kit.button("Cover: %s" % cname, func(): _cycle_cover(by))
	cb.set_meta("compact", "Cover")
	cb.tooltip_text = "%s steps in front of this member when a foe swings at them below %d%% health, once a round. %s again for the next member." % [b.unit(by).name, int(round(float(GameRound.setting("cover_below")) * 100.0)), Kit.click().capitalize()]
	out.append(cb)
	var v := cmd_round.view()
	if v["can_back"]:
		var back_b := Kit.button("Back", func(): _undo())
		back_b.tooltip_text = "Take back the last choice; that member is asked again."
		out.append(back_b)
	elif v["can_repeat"]:
		var rep := Kit.button("Repeat", func(): _repeat())
		rep.tooltip_text = "Do what each of you chose by hand last round, aimed at the foes still standing."
		out.append(rep)
	return out


## Nobody is left to ask and someone is held (the rest are Auto): there is nothing to decide.
func _only_held_left() -> bool:
	return cmd_round.manual_count() == 0 and cmd_round.members().any(func(x): return cmd_round.state_of(x) == "held")


## Nothing to ask, someone held: the round passes after a moment.
func _pass_held() -> void:
	var names: Array = cmd_round.members().filter(func(m): return cmd_round.state_of(m) == "held").map(func(m): return b.unit(m).name)
	hint.text = "%s cannot act this turn." % GameParty.names_text(names)
	if _held_waiting:
		return
	_held_waiting = true
	await get_tree().create_timer(BattleSpeed.pause(float(UiSettings.setting("held_pass_seconds")))).timeout
	_held_waiting = false
	if is_inside_tree() and not busy and not result_shown and not b.is_over() and not auto and cmd_round != null and _only_held_left():
		_commit()


## Everyone has a choice (or is Auto or held): Fight!, or Flee! when one member's escape covers the
## party. Back takes the last choice back; the chips still change anyone's.
func _build_confirm() -> void:
	var v := cmd_round.view()
	var fleeing: bool = v["flee"]
	hint.text = "The party flees." if fleeing else ("Everyone is ready." if int(v["manual_count"]) > 0 else "Everyone fights on their own.")
	var autos: Array = (v["members"] as Array).filter(func(m): return m["decision"] == "auto" and not bool(m.get("beast", false))).map(func(m): return str(m["name"]))
	if not autos.is_empty() and not fleeing:   # Auto is turned off from the chip: say so
		var cue := "%s is Auto: %s the name to take over." % [GameParty.names_text(autos), Kit.click()]
		if autos.size() > 1:
			cue = cue.replace(" is Auto", " are Auto")
		hint.text = "%s  %s" % [hint.text, cue] if _fits("%s  %s" % [hint.text, cue], 14, cmd_w - 40.0) else cue
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	command_box.add_child(row)
	var go := Kit.button("Flee!" if fleeing else "Fight!", func(): _commit(), Vector2(float(UiSettings.setting("confirm_button_w")), float(UiSettings.setting("party_chip_h"))))
	go.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	go.add_theme_color_override("font_color", _ink(Kit.ACCENT))
	go.tooltip_text = "Play the round: the party acts in order, then the foes."
	row.add_child(go)
	if v["can_back"]:
		var back_b := Kit.button("Back", func(): _undo(), Vector2(110, float(UiSettings.setting("party_chip_h"))))
		back_b.tooltip_text = "Take back the last choice; that member is asked again."
		row.add_child(back_b)


func _fits(text: String, font_size: int, width: float) -> bool:
	return ThemeDB.fallback_font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x <= width


func _short() -> bool:
	return UiSettings.room(self).y < float(UiSettings.setting("short_height"))


## Three columns of commands; a short screen deals them into two rows instead, so the field keeps
## its height. The order (attacks, skills, spells and escape) reads the same either way. A party's
## round controls (`extra`: Auto, Cover, and Back or Repeat) stand in columns of their own, last,
## dealt two to a column on a short screen like the commands, so the fit below sizes them with the rest.
func _lay_out_commands(cols: Array, extra: Array = []) -> void:
	var per := 2 if _short() else 0
	if per > 0:
		var all: Array = []
		for c in cols:
			for btn in (c as Control).get_children():
				c.remove_child(btn)
				all.append(btn)
			(c as Node).free()
		cols = []
		for k in all.size():
			if k % per == 0:
				cols.append(VBoxContainer.new())
			cols.back().add_child(all[k])
	for k in extra.size():
		if k == 0 or (per > 0 and k % per == 0):
			cols.append(VBoxContainer.new())
		cols.back().add_child(extra[k])
	for c in cols:
		c.add_theme_constant_override("separation", 6)
		c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		command_box.add_child(c)
	_fit_commands.call_deferred()


## The columns share the command panel's width, and a narrow window or a big text size leaves some
## too little: clipped, "Skills (3 ready)" reads "Skills (3 re". Once laid out, if the text does
## not all fit, the commands that have a compact wording take it, then every command's font
## shrinks a point at a time (down to MIN_COMMAND_FONT); then each column is kept as wide as its
## widest text needs, the spare room shared out as before.
func _fit_commands() -> void:
	if not is_inside_tree():   # the view can be gone before the deferred call runs
		return
	await get_tree().process_frame
	if not is_inside_tree():
		return
	await get_tree().process_frame
	if not is_inside_tree() or not is_instance_valid(command_box):
		return
	var cols: Array = command_box.get_children().filter(func(c): return c is Container and is_instance_valid(c))
	if cols.is_empty():
		return
	var buttons: Array = []
	for c in cols:
		buttons.append_array((c as Node).get_children().filter(func(x): return x is Button))
	var base := {}
	for btn in buttons:
		(btn as Button).clip_text = true
		base[btn] = (btn as Button).get_theme_font_size("font_size")
	var room := command_box.size.x - float(command_box.get_theme_constant("separation")) * float(cols.size() - 1)
	if room <= 0.0:
		return
	var shrink := 0
	var compact := false
	while true:
		var total := 0.0
		for c in cols:
			total += _column_need(c)
		if total <= room or shrink > 16:
			break
		if not compact:
			compact = true
			for btn in buttons:
				if (btn as Button).has_meta("compact"):
					(btn as Button).text = str((btn as Button).get_meta("compact"))
			continue
		shrink += 1
		for btn in buttons:
			(btn as Button).add_theme_font_size_override("font_size", maxi(MIN_COMMAND_FONT, int(base[btn]) - shrink))
	for c in cols:
		(c as Control).custom_minimum_size.x = _column_need(c)


## The width a column of commands needs to show every text whole.
func _column_need(col: Node) -> float:
	var need := 0.0
	for btn in col.get_children():
		if btn is Button:
			var widest := 0.0
			for line in (btn as Button).text.split("\n"):
				widest = maxf(widest, (btn as Button).get_theme_font("font").get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, (btn as Button).get_theme_font_size("font_size")).x)
			need = maxf(need, widest + (btn as Button).get_theme_stylebox("normal").get_minimum_size().x + 2.0)
	return need


# ---------------------------------------------------------------- auto-battle

## Switches auto-battle on or off, for this fight and the hunts after it. Off hands the next
## command back to the player at once; on lets the heir fight from their next turn.
func set_auto(on: bool) -> void:
	if cmd_round != null and cmd_round.asking():   # a question is open: it is answered first
		return
	auto = on
	d.auto_battle = on
	_show_auto()
	if result_shown:
		return
	if not on:   # taking over: a fresh round, nothing queued
		cmd_round = d.battle_round()
		if cmd_round != null:
			cmd_round.ask_reactions = true
			cmd_round.begin_round()
	_sync_strip()
	if busy:
		Kit.clear(command_box)
		hint.text = ""
		if auto:
			_auto_panel()
		return
	aiming = {}
	_show_area({}, -1)
	_build_commands()


## The strip follows the round (and is out of the way while auto-battle fights); on a short screen it
## stands where the title was, else in a row of its own under the top bar.
func _place_strip() -> void:
	if strip == null:
		return
	# On a short screen the strip stands in the top bar, if the bar has the width for it beside the buttons.
	var in_bar := _short() and UiSettings.room(self).x >= float(UiSettings.setting("strip_in_bar_min_w"))
	var want: Node = top_bar if in_bar else root_box
	if strip.get_parent() != want:
		if strip.get_parent() != null:
			strip.get_parent().remove_child(strip)
		want.add_child(strip)
		want.move_child(strip, 1)   # under the top bar, or between the title and the Auto-battle button
	strip.visible = not auto
	title_box.visible = not (in_bar and strip.visible)
	_place_orders(_short())


func _sync_strip() -> void:
	if strip == null:
		return
	_place_strip()
	if cmd_round != null and not auto:
		var v := cmd_round.view()
		strip.refresh(v, int(v["cursor"]))
	_sync_orders()


# ---------------------------------------------------------------- the companions' orders

## The orders stand in a row under the party strip, or on a short screen open over the bottom of the arena from a button.
func _place_orders(short_screen: bool) -> void:
	if orders == null:
		return
	if short_screen and arena == null:   # the arena is not built yet: it is placed when the strip first refreshes
		return
	var inline := not short_screen
	orders.named = not inline
	var want: Node = root_box if inline else arena
	if orders.get_parent() != want:
		if orders.get_parent() != null:
			orders.get_parent().remove_child(orders)
		want.add_child(orders)
		if inline:
			root_box.move_child(orders, strip.get_index() + 1)
		else:
			orders.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
			orders.z_index = 6
			orders.grow_vertical = Control.GROW_DIRECTION_BEGIN
	orders_button.visible = short_screen and not auto and not result_shown
	orders.visible = not auto and (inline or orders_open)


func _toggle_orders() -> void:
	orders_open = not orders_open
	_sync_orders()


## The row follows the round: lit where a member has an order, off while the round plays or a question waits, gone in
## auto-battle. Also puts each ally's order on their figure and the focus on its foe.
func _sync_orders() -> void:
	if orders == null or cmd_round == null:
		return
	_place_orders(_short())
	var shown := not auto and not b.is_over() and not result_shown
	if not shown:
		orders.visible = false
		orders_button.visible = false
		_hide_marks()
		return
	orders.ink = _ink(Kit.TEXT)
	orders.lit = _ink(Kit.good())
	var rows := GamePartyOrders.rows(cmd_round)
	var beasts := GamePartyOrders.beast_rows(cmd_round)   # the kept creatures' standing orders (attack, guard, hold: never Skill or Auto)
	if not beasts.is_empty():
		rows.append_array(beasts)
		rows.sort_custom(func(p, q): return int(p["by"]) < int(q["by"]))
	var pin := cmd_round.pin_ref()
	var at := "" if target < 0 or target >= b.enemies.size() or b.enemies[target]["hp"] <= 0 else str(b.enemies[target]["name"])
	orders.refresh(rows, {"enabled": not busy and not cmd_round.asking(),
		"pin_name": "" if pin == "" else str(b.enemies[int(pin.get_slice(":", 1))]["name"]), "target_name": at, "all_auto": GamePartyOrders.all_auto(cmd_round)})
	orders_button.text = "Orders" if not orders_open else "Hide orders"
	_show_marks(rows)


func _hide_marks() -> void:
	for an in ally_nodes:
		an["mark"]["box"].visible = false
	for en in enemy_nodes:
		en["focus"]["box"].visible = false


## Each ally's order, in words and a small icon, over their figure; the focused foe's flag.
func _show_marks(rows: Array) -> void:
	for row in rows:
		var by := int(row["by"])
		if by < 0 or by >= ally_nodes.size():
			continue
		var m: Dictionary = ally_nodes[by]["mark"]
		var words := AllyOrders.mark_text(str(row["mark"]))
		m["box"].visible = words != "" and not b.is_over()
		m["label"].text = words
		m["icon"].texture = AllyOrders.icon(AllyOrders.mark_glyph(str(row["mark"])))
		m["icon"].visible = m["icon"].texture != null
	var pin := cmd_round.pin_ref() if cmd_round != null else ""
	for i in enemy_nodes.size():
		var fm: Dictionary = enemy_nodes[i]["focus"]
		fm["box"].visible = pin == "enemy:%d" % i and b.enemies[i]["hp"] > 0 and not b.is_over()


## A small flag of an icon and words, outlined so it reads on any ground; hidden until it has something to say.
func _flag(glyph: String, words: String, color: Color) -> Dictionary:
	var box := HBoxContainer.new()
	box.add_theme_constant_override("separation", 2)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.z_index = 2
	box.visible = false
	var icon := TextureRect.new()
	icon.texture = AllyOrders.icon(glyph)
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.modulate = color
	icon.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	box.add_child(icon)
	var l := Kit.label(words, 12, color)
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	l.add_theme_constant_override("outline_size", 4)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(l)
	return {"box": box, "icon": icon, "label": l}


## A button of the row: one order for one companion. It queues the same command the long way round would.
func _order(by: int, kind: String) -> void:
	if busy or cmd_round == null or auto or result_shown or cmd_round.asking() or _guarded():
		return
	if cmd_round.beast(by):   # a kept creature: its standing order, not a command of this round
		var bwhy := GamePartyOrders.give_beast(d, cmd_round, by, kind)
		if bwhy != "":
			hint.text = bwhy
		_sync_strip()
		return
	if kind == "auto":
		_set_member_auto(by)
		return
	aiming = {}
	_show_area({}, -1)
	_close_spells()
	_close_skills()
	_close_feats()
	var foe := "" if target < 0 or target >= b.enemies.size() or b.enemies[target]["hp"] <= 0 else "enemy:%d" % target
	var why := GamePartyOrders.give(cmd_round, by, kind, foe)
	if why != "":
		_build_commands()
		hint.text = why
	elif cmd_round.ready() and cmd_round.auto_commits():
		_commit()
	else:
		_build_commands()


## Focus: the foe picked is the one every companion on Auto or Attack goes for, until it falls; again to let go.
func _focus() -> void:
	if busy or cmd_round == null or auto or result_shown or cmd_round.asking() or _guarded():
		return
	var ref := "enemy:%d" % target
	if cmd_round.pin_ref() == ref:
		cmd_round.set_pin("")
	else:
		var why := cmd_round.set_pin(ref)
		if why != "":
			hint.text = why
	_sync_orders()


func _all_auto() -> void:
	if busy or cmd_round == null or auto or result_shown or cmd_round.asking() or _guarded():
		return
	GamePartyOrders.set_all_auto(cmd_round, not GamePartyOrders.all_auto(cmd_round))
	_build_commands()


## A kit colour made to read on a skinned button's parchment (the colour itself on the older look).
func _ink(c: Color) -> Color:
	return Kit.ink(c) if skinned else c


func _show_auto() -> void:
	auto_button.text = "Auto-battle: %s" % ("ON" if auto else "OFF")
	auto_button.add_theme_color_override("font_color", _ink(Kit.good() if auto else Kit.TEXT))
	auto_button.tooltip_text = ("%s fights on their own, choosing as the autopilot would. " + Kit.click().capitalize() + " to take over." if auto
		else "Let %s fight on their own, now and in the hunts that follow.") % d.heir.name


func _build_auto_commands() -> void:
	_auto_panel()
	if not _auto_waiting:
		_auto_waiting = true
		get_tree().create_timer(BattleSpeed.pause(BattleSpeed.wait("auto_pace"))).timeout.connect(_auto_step)


## What the command panel shows while the heir fights on their own.
func _auto_panel() -> void:
	Kit.clear(command_box)
	_close_spells()
	_close_skills()
	_close_feats()
	_close_poisons()
	hint.text = "Auto-battle: %s fights on their own." % d.heir.name
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	command_box.add_child(v)
	var l := Kit.label("Every choice is the one the autopilot would make: %s Switch auto-battle off to give the orders yourself." % GameSkills.style_text(d.heir), 14, Kit.TEXT)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(cmd_w - 40.0, 0)
	v.add_child(l)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	v.add_child(row)
	row.add_child(Kit.button("Take over", func(): set_auto(false), Vector2(180, 38)))
	forward_button = Kit.button("", _forward, Vector2(170, 38))
	forward_button.name = "FastForward"
	row.add_child(forward_button)
	_show_forward()
	if d.battle_kind in ["hunt", "hunt_hard"]:   # a run of hunts: this fight finishes, no next one starts
		var stop := Kit.button("Stopping after this fight" if app.hunt_stopped else "Stop after this fight", _stop_after_fight, Vector2(220, 38))
		stop.name = "StopAfterFight"
		stop.disabled = app.hunt_stopped
		stop.tooltip_text = "Let this fight play out on its own, then stop hunting."
		row.add_child(stop)


func _auto_step() -> void:
	_auto_waiting = false
	if _held() and auto and not busy and not result_shown and not b.is_over() and is_inside_tree():
		_auto_waiting = true   # a lesson (or another panel that waits for an answer) is open over the fight: it waits too
		get_tree().create_timer(BattleSpeed.pause(BattleSpeed.wait("auto_pace"))).timeout.connect(_auto_step)
		return
	if not auto or busy or result_shown or b.is_over() or not is_inside_tree():
		return
	_do(func(): GameTactics.auto_turn(b))


## Whether a panel that waits for an answer (a lesson, marked "modal") is open over the fight: auto-battle holds its next turn.
func _held() -> bool:
	for c in get_children():
		if c.has_meta("modal") and not c.is_queued_for_deletion():
			return true
	return false


func _small_button(text: String, cb: Callable) -> Button:
	var btn := Kit.button(text, cb)
	btn.add_theme_font_size_override("font_size", 14)
	btn.clip_text = true
	btn.custom_minimum_size = Vector2(0, UiSettings.tap_h(38))
	return btn


func _aim_verb() -> String:
	return "throw" if str(aiming.get("item", "")) != "" else ("cast" if str(aiming["spell"]) != "" else "strike")


## The line over the commands while an ability is aimed: how to aim it with what is in the player's hand.
func _aim_hint() -> void:
	var ab: Dictionary = aiming["ab"]
	var ally := str(aiming["aim"]) == "ally"
	var names := _pick_names()
	if not names.is_empty() and (ally or not GameCombat.around_self(ab)):
		names.merge({"ability": ab["name"], "verb": _aim_verb()})
		hint.text = GamePadHints.battle_text("ally" if ally else "aim", names)
	elif ally:
		hint.text = "%s: heal whom? %s a name or a figure." % [ab["name"], Kit.click().capitalize()]
	elif GameCombat.around_self(ab):
		hint.text = "%s strikes all around %s, wherever it is aimed." % [ab["name"], b.unit(int(aiming["by"])).name]
	else:
		hint.text = "%s: %s a foe to aim, %s it again to %s." % [ab["name"], Kit.click(), Kit.click(), _aim_verb()]


func _build_aim_commands() -> void:
	var ab: Dictionary = aiming["ab"]
	var by := int(aiming["by"])
	var ally := str(aiming["aim"]) == "ally"
	var verb := _aim_verb()
	_aim_hint()
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 4)
	command_box.add_child(v)
	var effect := GameFeats.describe(str(ab["feat"])) if ab.has("feat") else GameCombat.describe(ab)
	var what := Kit.label("%s  -  %s" % [GameCombat.shape_text(ab), effect], 13, Kit.TEXT)
	what.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	what.custom_minimum_size = Vector2(cmd_w - 220.0, 0)
	v.add_child(what)
	aim_info = Kit.label("The one you pick, or whoever is most hurt." if ally else _aim_text(ab, aim_at, false), 14, AREA)
	aim_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	aim_info.custom_minimum_size = Vector2(cmd_w - 220.0, 0)
	v.add_child(aim_info)
	var side := VBoxContainer.new()
	side.add_theme_constant_override("separation", 6)
	side.custom_minimum_size = Vector2(150, 0)
	command_box.add_child(side)
	var go := Kit.button("Most hurt" if ally else (verb.capitalize() if verb != "strike" else "Use"), func(): _confirm_ally(by, true) if ally else _confirm_aim())
	go.disabled = not ally and b.aoe_targets(ab, by, aim_at).is_empty()
	side.add_child(go)
	side.add_child(Kit.button("Cancel", func(): _cancel_aim()))


## "Aimed at Dire Wolf: catches 3 foes, about 420 damage." (or "Over ..." while hovering).
func _aim_text(ab: Dictionary, at: int, hovering: bool) -> String:
	at = b._valid_target(at)
	if at < 0:
		return ""
	var by := int(aiming.get("by", active_by))
	var caught := b.aoe_targets(ab, by, at)
	var n := caught.size()
	if n == 0:
		if GameCombat.around_self(ab):
			return "No foe stands within reach of %s." % b.unit(by).name
		return "Toward %s it reaches no foe." % b.enemies[at]["name"]
	var foes := "%d foe%s" % [n, "" if n == 1 else "s"]
	var whom := str(b.enemies[at]["name"]) + ("" if at in caught else " (beyond reach)")
	var text := ("Over %s: would catch %s" if hovering else "Aimed at %s: catches %s") % [whom, foes]
	if GameCombat.around_self(ab):
		text = "Around %s: catches %s" % [b.unit(by).name, foes]
	var dmg := b.estimate(by, ab, at)
	if dmg >= 1.0:
		text += ", about %s damage%s" % [GameText.num(int(round(dmg))), " in all" if n > 1 else ""]
	return text + "."


# ---------------------------------------------------------------- spell list

## A list over the field (the spellbook, the readied feats): a click outside it or on Close shuts
## it. Returns [the list's root, the box its rows go in].
func _list_panel(title: String, close: Callable) -> Array:
	_arm_guard()
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.z_index = 5
	add_child(root)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.45)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.gui_input.connect(func(ev: InputEvent):
		if ev is InputEventMouseButton and ev.pressed:
			close.call())
	root.add_child(dim)
	var p := PanelContainer.new()
	var room := size if size.x > 0.0 else UiSettings.room(self)
	p.size = Vector2(minf(980.0, room.x - 24.0), minf(470.0, room.y - 24.0))
	p.position = Vector2((room.x - p.size.x) * 0.5, clampf(48.0, 12.0, room.y - p.size.y - 12.0))
	root.add_child(p)
	Kit.scroll_sheet(root, p, Vector2(12, 12))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	p.add_child(v)
	var top := HBoxContainer.new()
	v.add_child(top)
	top.add_child(Kit.scroll_title(root, title))
	top.add_child(Kit.button("Close", close, Vector2(100, 34)))
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(scroll)
	var rows := VBoxContainer.new()
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rows.add_theme_constant_override("separation", 4)
	scroll.add_child(rows)
	return [root, rows]


func _open_spells() -> void:
	if busy or spell_list != null:
		return
	var by := active_by
	var u := b.unit(by)
	var made := _list_panel("Spells  -  %s has %s / %s MP" % [u.name, GameText.num(u.mp), GameText.num(u.max_mp())], _close_spells)
	spell_list = made[0]
	var rows: VBoxContainer = made[1]
	var spells := _group(cmd_round.menu(by), "spell")
	var groups: Dictionary = GameData.combat["spells"].get("groups", {})
	for g in groups:
		var in_group: Array = spells.filter(func(r): return GameCombat.spell(str(r["cmd"]["id"])).get("group", "") == g)
		if in_group.is_empty():
			continue
		rows.add_child(Kit.label(str(groups[g]), 15, Kit.dim()))
		for row in in_group:
			rows.add_child(_spell_row(row))
	var next := _next_spell(by)
	if next != "":
		rows.add_child(Kit.label(next, 13, Kit.dim()))


## Why a row cannot be used, in the list's words: "(not enough MP)", else the reason as given.
func _why_note(row: Dictionary, by: int) -> String:
	if row["enabled"]:
		return ""
	if str(row["why"]) in ["Not enough MP.", "Too hurt."]:
		return "  (not enough %s)" % ("HP" if b.pays_in_hp(by) else "MP")
	return "  (%s)" % str(row["why"]).trim_suffix(".").to_lower()


func _spell_row(spell: Dictionary) -> Control:
	var sp: Dictionary = spell["ab"]
	var by := active_by
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	var btn := Kit.button("%s  (%s)" % [sp["name"], spell["cost"]], func(): _pick(spell), Vector2(260, 34))
	btn.add_theme_font_size_override("font_size", 15)
	btn.clip_text = true
	btn.disabled = not spell["enabled"]
	btn.tooltip_text = str(sp.get("text", ""))
	TouchHint.on_hover(btn, func(): _show_area(sp, target), func(): _show_area({}, -1))
	row.add_child(btn)
	var el := str(sp.get("element", ""))
	var shape := Kit.label(GameCombat.shape_text(sp), 14, Color(GameCombat.element_color(el)) if el != "" else Kit.TEXT)
	shape.custom_minimum_size = Vector2(96, 0)
	row.add_child(shape)
	var what := Kit.label(GameCombat.describe(sp) + _why_note(spell, by), 13, Kit.TEXT if spell["enabled"] else Kit.dim())
	what.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if UiSettings.compact(self):   # a narrow list wraps rather than hide the end of the effect
		what.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	else:
		what.clip_text = true
		what.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	what.tooltip_text = what.text
	what.mouse_filter = Control.MOUSE_FILTER_PASS
	row.add_child(what)
	return row


## A row of a list (a spell, a later skill, a feat) was chosen: the list shuts, the command is made.
func _pick(row: Dictionary) -> void:
	if _guarded():
		return
	_close_spells()
	_close_skills()
	_close_feats()
	_choose(row)


## "Next: Haste at level 32." for the class's next spell, if any.
func _next_spell(by: int) -> String:
	var u := b.unit(by)
	for p in GameCombat.class_spell_plan(u.class_id):
		if p[0] not in b.unit_spells(by):
			return "Next: %s at level %s." % [GameCombat.spell(p[0])["name"], GameText.num(int(p[1]))]
	return ""


func _close_spells() -> void:
	if spell_list != null:
		spell_list.queue_free()
		spell_list = null
	_show_area({}, -1)


# ---------------------------------------------------------------- class skill list

## Every class skill past the first ones: those the heir's level has opened, to use, then the
## rest dimmed with the level that opens each.
func _open_skills() -> void:
	if busy or skill_list != null:
		return
	var by := active_by
	var u := b.unit(by)
	var made := _list_panel("Class skills  -  %s has %s / %s MP" % [u.name, GameText.num(u.mp), GameText.num(u.max_mp())], _close_skills)
	skill_list = made[0]
	var rows: VBoxContainer = made[1]
	var locked: Array = []
	for row in _group(cmd_round.menu(by), "skill"):
		if row["first"]:
			continue
		if u.level >= int(row["level"]):
			rows.add_child(_skill_row(row))
		else:
			locked.append(row)
	if not locked.is_empty():
		rows.add_child(Kit.label("Opened by level", 15, Kit.dim()))
	for row in locked:
		var s: Dictionary = row["ab"]
		var l := Kit.label("Level %s: %s  -  %s" % [GameText.num(int(row["level"])), s["name"], GameCombat.describe(s)], 13, Kit.dim())
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		rows.add_child(l)


func _skill_row(skill: Dictionary) -> Control:
	var s: Dictionary = skill["ab"]
	var by := active_by
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	var used := str(skill["why"]) == "Used this battle."
	var btn := Kit.button("%s  (%s)" % [s["name"], "used" if used else skill["cost"]], func(): _pick(skill), Vector2(260, 34))
	btn.add_theme_font_size_override("font_size", 15)
	btn.clip_text = true
	btn.disabled = not skill["enabled"]
	btn.tooltip_text = GameCombat.describe(s)
	TouchHint.on_hover(btn, func(): _show_area(s, target), func(): _show_area({}, -1))
	row.add_child(btn)
	var el := str(s.get("element", ""))
	var shape := Kit.label(GameCombat.shape_text(s), 14, Color(GameCombat.element_color(el)) if el != "" else Kit.TEXT)
	shape.custom_minimum_size = Vector2(96, 0)
	row.add_child(shape)
	var note := "" if skill["enabled"] else ("  (once a battle)" if used else _why_note(skill, by))
	var what := Kit.label(GameCombat.describe(s) + note, 13, Kit.TEXT if skill["enabled"] else Kit.dim())
	what.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if UiSettings.compact(self):   # a narrow list wraps rather than hide the end of the effect
		what.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	else:
		what.clip_text = true
		what.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	what.tooltip_text = what.text
	what.mouse_filter = Control.MOUSE_FILTER_PASS
	row.add_child(what)
	return row


func _close_skills() -> void:
	if skill_list != null:
		skill_list.queue_free()
		skill_list = null
	_show_area({}, -1)


# ---------------------------------------------------------------- toxins and vials

## The toxins and plague vials in the pack: a toxin goes on the blade at once and costs no turn;
## a vial is aimed like an area spell.
func _open_poisons() -> void:
	if busy or poison_list != null:
		return
	var made := _list_panel("Poisons  -  from the black market", _close_poisons)
	poison_list = made[0]
	var rows: VBoxContainer = made[1]
	var tox := GamePlague.toxins_carried(d.heir)
	if not tox.is_empty() or not b.coating.is_empty():
		rows.add_child(Kit.label("Toxins: coat the blade, no turn spent. The next %d blade blows carry it; pure spells do not." % int(GamePlague.setting("coat_hits")), 15, Kit.dim()))
	if not b.coating.is_empty():
		rows.add_child(Kit.label("The blade is coated with %s: %d blow%s left." % [GameItems.item_name(str(b.coating["item"])), int(b.coating["hits"]), "" if int(b.coating["hits"]) == 1 else "s"], 14, Kit.good()))
	for id in tox:
		var t: Dictionary = GameItems.item_def(id)["toxin"]
		var what := "Venom %d%% of max HP a turn for %d turns%s. Handling it: %d%% risk of %s." % [int(round(float(t["poison_pct"]) * 100.0)), int(t["turns"]),
			", and weakens %d%%" % int(round(float(t["weaken"]) * 100.0)) if t.has("weaken") else "", int(round(float(t["backfire"]["chance"]) * 100.0)), GameDisease.disease_name(str(t["backfire"]["disease"]))]
		var item: String = id
		rows.add_child(_poison_row("Coat: %s (%d)" % [GameItems.item_name(id), GameItems.count(d.heir, id)], what, b.can_coat(id), func(): _coat(item)))
	var vials := GamePlague.vials_carried(d.heir)
	if not vials.is_empty():
		rows.add_child(Kit.label("Plague vials: thrown like an area spell, a turn spent.", 15, Kit.dim()))
	for id in vials:
		var ab := GamePlague.vial_ability(id)
		var v: Dictionary = GameItems.item_def(id)["vial"]
		var what := "%s  -  %s. The thrower: %d%% risk of %s." % [GameCombat.shape_text(ab), GameCombat.describe(ab), int(round(float(v["splash"]) * 100.0)), GameDisease.disease_name(str(v["disease"]))]
		var item: String = id
		var row := _poison_row("Throw: %s (%d)" % [GameItems.item_name(id), GameItems.count(d.heir, id)], what, bool(_vial_row(item).get("enabled", false)), func(): _throw(item))
		TouchHint.on_hover(row.get_child(0), func(): _show_area(ab, target), func(): _show_area({}, -1))
		rows.add_child(row)


func _poison_row(title: String, what: String, enabled: bool, cb: Callable) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	var btn := Kit.button(title, cb, Vector2(300, 34))
	btn.add_theme_font_size_override("font_size", 15)
	btn.clip_text = true
	btn.disabled = not enabled
	row.add_child(btn)
	var l := Kit.label(what, 13, Kit.TEXT if enabled else Kit.dim())
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(l)
	return row


func _close_poisons() -> void:
	if poison_list != null:
		poison_list.queue_free()
		poison_list = null
	_show_area({}, -1)


func _coat(item: String) -> void:
	_close_poisons()
	_do(func(): cmd_round.coat(item))


## The menu row of a plague vial the heir carries ({} when there is none).
func _vial_row(item: String) -> Dictionary:
	for row in _group(cmd_round.menu(-1), "item"):
		if str(row["cmd"]["id"]) == item:
			return row
	return {}


func _throw(item: String) -> void:
	_close_poisons()
	var row := _vial_row(item)
	if not row.is_empty() and row["enabled"]:
		_choose(row)


# ---------------------------------------------------------------- feat list

## The readied feats in a panel over the party's side of the field, so the foes stay in sight:
## hovering a feat outlines the foes it would catch. The rest of the screen keeps working.
func _open_feats() -> void:
	if busy or b.unit_feats(active_by).is_empty():
		return
	if feat_list != null:
		_close_feats()
		return
	_arm_guard()
	var p := PanelContainer.new()
	p.z_index = 5
	var room := _feat_list_room()
	p.position = room.position
	p.custom_minimum_size = Vector2(room.size.x, 0)
	add_child(p)
	Kit.scroll_sheet(p, p)
	var inside := room.size.x - p.get_theme_stylebox("panel").get_minimum_size().x
	feat_list = p
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	p.add_child(v)
	var top := HBoxContainer.new()
	v.add_child(top)
	var u := b.unit(active_by)
	top.add_child(Kit.scroll_title(p, "Feats  -  no MP, each waits out its cooldown" if not _party() else "%s's feats  -  no MP, a cooldown each" % u.name, 18))   # (a long name is cut, not run past the Close button)
	top.add_child(Kit.button("Close", _close_feats, Vector2(90, 32)))
	var scroll := ScrollContainer.new()   # a short arena cannot show four readied feats whole
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 6)
	scroll.add_child(list)
	for row in _group(cmd_round.menu(active_by), "feat"):
		list.add_child(_feat_row(row, inside + 6.0))
	var rec := int(GameFeats.setting("recovery_turns"))
	var note := "Feats are learned and readied in a town or right after a rest."
	if rec > 0:
		note = "After any feat %s catches breath for %s before the next. %s" % [u.name, "a turn" if rec == 1 else "%d turns" % rec, note]
	var foot := Kit.label(note, 13, Kit.dim())
	foot.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	foot.custom_minimum_size = Vector2(inside - 4.0, 0)
	v.add_child(foot)
	_fit_feat_list.call_deferred(scroll, room.size.y)


## The feat rows scroll if the list would run past the bottom of the field.
func _fit_feat_list(scroll: ScrollContainer, room_h: float) -> void:
	if not is_instance_valid(scroll) or not is_inside_tree():
		return
	await get_tree().process_frame
	if not is_instance_valid(scroll) or feat_list == null:
		return
	var rows_h := (scroll.get_child(0) as Control).get_combined_minimum_size().y
	scroll.custom_minimum_size.y = 0
	var rest := feat_list.get_combined_minimum_size().y
	scroll.custom_minimum_size.y = minf(rows_h, maxf(60.0, room_h - rest))


## Where the feat list goes: the top left of the field, up to the nearest foe still standing.
func _feat_list_room() -> Rect2:
	var area := Rect2(arena.get_global_position() - get_global_position(), arena.size)
	var right := area.end.x - 8.0
	for i in b.living_enemies():
		right = minf(right, enemy_nodes[i]["root"].position.x + area.position.x - 14.0)
	var w := clampf(right - area.position.x - 8.0, minf(520.0, area.size.x - 16.0), 780.0)
	# On a short screen it may run down over the log and commands until it is closed.
	return Rect2(area.position + Vector2(8, 8), Vector2(w, maxf(area.size.y, size.y - area.position.y) - 16.0))


## A readied feat: its button, whether it is ready (or why not), its area and what it does.
func _feat_row(feat: Dictionary, width: float) -> Control:
	var id := str(feat["cmd"]["id"])
	var ab: Dictionary = feat["ab"]
	var kind := GameFeats.kind_info(str(ab.get("kind", "")))
	var block := str(feat["why"])
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	var btn := Kit.button(str(ab["name"]), func(): _pick(feat), Vector2(170, 34))
	btn.add_theme_font_size_override("font_size", 15)
	btn.clip_text = true
	btn.disabled = not feat["enabled"]
	btn.tooltip_text = str(ab.get("description", ""))
	btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	TouchHint.on_hover(btn, func(): _show_area(ab, target), func(): _show_area({}, -1))
	row.add_child(btn)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 0)
	row.add_child(v)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 12)
	v.add_child(top)
	top.add_child(Kit.label(GameFeats.shape_text(id), 14, Color(kind.get("color", "#ffffff"))))
	top.add_child(Kit.label("Ready" if block == "" else block, 14, Kit.good() if block == "" else Kit.bad()))
	var what := Kit.label(GameFeats.describe(id), 13, Kit.TEXT if block == "" else Kit.dim())
	what.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	what.custom_minimum_size = Vector2(width - 214.0, 0)
	v.add_child(what)
	return row


func _close_feats() -> void:
	if feat_list != null:
		feat_list.queue_free()
		feat_list = null
	_show_area({}, -1)


# ---------------------------------------------------------------- playing a turn

## Plays `action` and shows what it did: the new log lines and the events from `from_event` on (an answer
## to a question picks the round up where the shown events stopped).
func _do(action: Callable, from_event: int = 0) -> void:
	if busy or b.is_over():
		return
	busy = true
	_close_spells()
	_close_skills()
	_close_feats()
	_close_poisons()
	Kit.clear(command_box)
	hint.text = ""
	if auto:
		_auto_panel()
	_sync_orders()
	var log_start := b.log.size()
	action.call()
	for i in range(log_start, b.log.size()):
		_say(b.log[i])
	await _play_events(b.events.slice(from_event))
	busy = false
	target = _next_target()
	_update_view()
	if b.is_over():
		_show_result()
		return
	if auto and b.heir_skip:   # a status cost the heir this turn: the round goes on without them
		hint.text = "%s cannot act this turn." % d.heir.name
		Kit.clear(command_box)
		await get_tree().create_timer(BattleSpeed.pause(float(UiSettings.setting("held_pass_seconds")))).timeout
		_do(func(): b.pass_turn())
		return
	if cmd_round != null and cmd_round.number != b.turn:   # the turn moved on outside a round (a coat, a direct call)
		cmd_round.begin_round()
	_build_commands()


## Next event of the same area cast, past deaths and statuses: if there is one, they land together.
func _lands_with_next(events: Array, i: int) -> bool:
	var cast := int(events[i].get("cast", 0))
	if cast == 0 or events[i]["type"] not in ["damage", "miss"]:
		return false
	for j in range(i + 1, events.size()):
		var t: String = events[j]["type"]
		if t in ["death", "status"]:
			continue
		return t in ["damage", "miss"] and int(events[j].get("cast", 0)) == cast
	return false


func _play_events(events: Array) -> void:
	floats = {}
	_nums = {}
	if strip != null:
		strip.mark_acting(-3)
	await _play_all(events)
	if strip != null:
		strip.mark_acting(-3)   # the foes' dimming ends with the round


func _play_all(events: Array) -> void:
	var last_crit := false
	for i in events.size():
		if BattleSpeed.skip():   # Skip: the rest of the round is shown as its result, with none of the motion
			_settle(events.slice(i))
			return
		var ev: Dictionary = events[i]
		_play_one(ev)
		_refresh_chips()
		_update_marks()
		if ev["type"] == "death":   # a foe falls: the figures freeze for a beat (never in auto-battle, which must not be slower)
			await HitFx.freeze(get_tree(), arena, HitFx.stop_seconds(last_crit, auto))
		elif ev["type"] == "damage":
			last_crit = bool(ev.get("crit", false))
		if ev["type"] in ["death", "status", "round", "act", "foes"] or _lands_with_next(events, i):   # the round's markers take no time
			continue
		await get_tree().create_timer(BattleSpeed.pause(BattleSpeed.wait("cast" if ev["type"] == "cast" else "event"))).timeout


## Skip animations: what `events` leave on the screen, put there at once. Only the standing of the figures is
## kept (who has fallen, run off or stepped up) and the bars and chips are set to the true values; no number, effect,
## sound or motion. The battle itself is not touched: it has long since played them.
func _settle(events: Array) -> void:
	for ev in events:
		match str(ev["type"]):
			"death":
				var en: Dictionary = enemy_nodes[int(ev["index"])]
				en["mark"].visible = false
				if en["pose"] != null:
					en["pose"].fall(true)
				en["root"].modulate.a = 0.0
			"ko":
				_knock_out(int(ev["ally"]), true)
			"foe_flee":
				var i := int(ev["index"])
				if i >= 0 and i < enemy_nodes.size():
					enemy_nodes[i]["mark"].visible = false
					enemy_nodes[i]["sel"].visible = false
					enemy_nodes[i]["root"].visible = false
			"advance":
				for k in ev["indices"]:
					enemy_nodes[int(k)]["root"].position = _foe_spot(int(k))
			"field", "field_end":
				field.queue_redraw()
	if d.heir.hp <= 0 and hero_pose != null:
		hero_pose.fall(true)
	_update_view()
	if strip != null:
		strip.mark_acting(-3)


func _play_one(ev: Dictionary) -> void:
	var by := int(ev.get("by", -1))
	if ev.get("heavy", false):
		BossCard.heavy(self, ev)   # a blow that was announced lands
	app.sound.event(ev)   # the event's cue, if the data gives it one
	if str(ev.get("side", "")) == "enemy" and ev["type"] in ["damage", "death"] and int(ev.get("index", -1)) in range(b.enemies.size()):
		app.sound.creature(str(b.enemies[int(ev["index"])]["id"]), ev["type"] == "death")   # the foe's cry
	match ev["type"]:
		"cast":
			var el := str(ev.get("element", ""))
			_float_text(_unit_node(by).position + Vector2(0, -30), str(ev["name"]), Color(GameCombat.element_color(el)) if el != "" else Kit.ACCENT, 20)
			var hits: Array = ev.get("targets", [])
			var move := BattleMoves.ability_style(BattleMoves.ability_id(str(ev["name"])))
			if move != "":   # the move's own look (data/art/moves.json)
				_show_move(move, el, by, hits.map(func(t): return _body("enemy", int(t))), false)
				for t in hits:
					if ev.get("aoe", false) and int(t) < enemy_nodes.size():
						_pulse(enemy_nodes[t]["mark"])
				return
			_lunge(_unit_node(by), 22.0)
			_move(_party_pose(by), "cast", Color(GameCombat.element_color(el)) if el != "" else Kit.ACCENT)
			_fx("cast", el, _body("player", by), _body("player", by))
			if not hits.is_empty() and int(hits[0]) < enemy_nodes.size():
				_fx("bolt", el, _body("player", by), _body("enemy", int(hits[0])), false, true)
			for t in hits:
				_fx("burst", el, _body("enemy", int(t)), _body("enemy", int(t)), false, false, float(data_fx("travel_seconds")))
				if ev.get("aoe", false):
					_pulse(enemy_nodes[t]["mark"])
		"damage":
			if ev["side"] == "enemy":
				var blow := _blow_style(by) if int(ev.get("cast", 0)) == 0 else ""
				_move(_foe_pose(ev["index"]), "hurt")
				if blow != "":   # the weapon in hand decides the blow's look
					_show_move(blow, "", by, [_body("enemy", ev["index"])], false)
					_fx("crit" if ev["crit"] else "hit", "", _body("enemy", ev["index"]), _body("enemy", ev["index"]), false, false, 0.16)
				elif int(ev.get("cast", 0)) == 0:
					_lunge(_unit_node(by), 22.0)
					_move(_party_pose(by), "attack")
					_fx("attack", "", _body("enemy", ev["index"]), _body("enemy", ev["index"]), false, false, 0.08)
					_fx("crit" if ev["crit"] else "hit", "", _body("enemy", ev["index"]), _body("enemy", ev["index"]), false, false, 0.12)
				var en: Dictionary = enemy_nodes[ev["index"]]
				_number(ev, en["root"].position + Vector2(en["w"] * 0.3, 6), false, int(b.enemies[ev["index"]]["max_hp"]), "enemy:%d" % int(ev["index"]))
				_feel(ev, int(b.enemies[ev["index"]]["max_hp"]), en["body"], 1.0)
				_flash(en["body"])
				en["hp"].value = maxf(float(b.enemies[ev["index"]]["hp"]), en["hp"].value - float(ev["amount"]))
			elif ev["side"] == "ally":
				_move(_party_pose(int(ev["ally"])), "hurt")
				_foe_blow(int(ev["index"]), _body("ally", ev["ally"]))
				_fx("hit", "", _body("ally", ev["ally"]), _body("ally", ev["ally"]), false, false, 0.16)
				var an: Dictionary = ally_nodes[ev["ally"]]
				_number(ev, an["root"].position + Vector2(34, -6), true, b.allies[ev["ally"]].max_hp(), "ally:%d" % int(ev["ally"]))
				_feel(ev, b.allies[ev["ally"]].max_hp(), an["body"], -1.0)
				_flash(an["body"])
				_step_ally_hp(ev["ally"], -int(ev["amount"]))
			else:
				_move(hero_pose, "hurt")
				_foe_blow(int(ev["index"]), _body("player", -1))
				_fx("hit", "", _body("player", -1), _body("player", -1), false, false, 0.16)
				_number(ev, hero_node.position + Vector2(40, 0), true, d.heir.max_hp(), "heir")
				_feel(ev, d.heir.max_hp(), hero_node.get_child(0), -1.0)
				_flash(hero_node.get_child(0))
				_step_heir_hp(-int(ev["amount"]))
		"heal":
			_fx("heal", "", _body("ally" if ev["side"] == "ally" else "player", int(ev.get("ally", -1))), _body("ally" if ev["side"] == "ally" else "player", int(ev.get("ally", -1))))
			if ev["side"] == "ally":
				_number(ev, ally_nodes[ev["ally"]]["root"].position + Vector2(30, -6), true, 0, "ally:%d" % int(ev["ally"]))
				_step_ally_hp(ev["ally"], int(ev["amount"]))
			else:
				_number(ev, hero_node.position + Vector2(40, 0), true, 0, "heir")
				_step_heir_hp(int(ev["amount"]))
		"tick":
			var def := GameCombat.status_def(str(ev["id"]))
			var heal: bool = ev.get("heal", false)
			var amt := int(ev["amount"])
			var txt := GameText.signed(amt) if heal else "-" + GameText.num(amt)
			if amt == 0 and int(ev.get("absorbed", 0)) > 0:
				txt = "absorbed"
			_float_text(_ref_node(ev["ref"]).position + Vector2(30, 0), txt, Kit.good() if heal else Color(def.get("color", "#ff9a3c")))
			_step_ref_hp(str(ev["ref"]), amt if heal else -amt)
		"status":
			var def := GameCombat.status_def(str(ev["id"]))
			if ev.get("applied", false):
				_status_look(str(ev["id"]), str(ev["ref"]))
				DamageNumber.status_pop(arena, _side_point(str(ev["ref"])), str(def.get("name", ev["id"])), Color(def.get("color", "#ffffff")), str(ev["ref"]))
			elif not ev.has("removed"):
				_float_text(_side_point(str(ev["ref"])), "resisted", Kit.dim(), 16)
		"skip":
			var def := GameCombat.status_def(str(ev["id"]))
			_float_text(_side_point(str(ev["ref"])), "%s - no turn" % def.get("name", ev["id"]), Color(def.get("color", "#ffffff")), 16)
		"mana":
			_float_text(_unit_node(by).position + Vector2(30, 0), "+%s MP" % GameText.num(int(ev["amount"])), Kit.MP_BLUE, 18)
		"field", "field_end":   # ground fouled by a feat, or come clear again
			field.queue_redraw()
		"hp_cost":   # a feat paid for in the user's own blood
			_float_text(_unit_node(by).position + Vector2(30, 10), "-%s HP" % GameText.num(int(ev["amount"])), Kit.bad(), 18)
			if by < 0:
				_step_heir_hp(-int(ev["amount"]))
			else:
				_step_ally_hp(by, -int(ev["amount"]))
		"miss":
			if ev["side"] == "enemy":   # a foe slipped the party's blow
				if int(ev.get("cast", 0)) == 0:
					_lunge(_unit_node(by), 22.0)
					_move(_party_pose(by), "attack")
				_move(_foe_pose(ev["index"]), "dodge")
				_fx("dodge", "", _body("enemy", ev["index"]), _body("enemy", ev["index"]))
				var en4: Dictionary = enemy_nodes[ev["index"]]
				_number(ev, en4["root"].position + Vector2(en4["w"] * 0.2, 6), false, 0, "enemy:%d" % int(ev["index"]))
				return
			_lunge(enemy_nodes[ev["index"]]["root"], -22.0)
			_move(_foe_pose(ev["index"]), "attack")
			_move(_party_pose(int(ev["ally"]) if ev["side"] == "ally" else -1), "dodge")
			_fx("dodge", "", _body("ally" if ev["side"] == "ally" else "player", int(ev.get("ally", -1))), _body("ally" if ev["side"] == "ally" else "player", int(ev.get("ally", -1))), true)
			if ev["side"] == "ally":
				_number(ev, ally_nodes[ev["ally"]]["root"].position + Vector2(24, -6), true, 0, "ally:%d" % int(ev["ally"]))
			else:
				_number(ev, hero_node.position + Vector2(30, 0), true, 0, "heir")
		"ko":
			_fx("defeat", "", _body("ally", ev["ally"]), _body("ally", ev["ally"]))
			_knock_out(ev["ally"])
			for en3 in enemy_nodes:   # the foes lose the toughness that companion's presence gave them
				en3["hp"].value *= float(ev.get("foe_scale", 1.0))
				en3["hp"].max_value *= float(ev.get("foe_scale", 1.0))
		"death":
			var en2: Dictionary = enemy_nodes[ev["index"]]
			en2["mark"].visible = false
			_fx("defeat", "", _body("enemy", ev["index"]), _body("enemy", ev["index"]))
			if en2["pose"] != null:
				en2["pose"].fall()
			HitFx.shake(arena, maxf(HitFx.shake_px(ev, 0, true), _last_shake), "kill%d" % _fx_seq)
			Rumble.feel("kill")
			HitFx.collapse(en2["root"], "foe%d:%d" % [int(ev["index"]), _fx_seq])
			var t := create_tween()
			t.tween_property(en2["root"], "modulate:a", 0.0, BattleSpeed.time(HitFx.num("collapse", "seconds")))
		"foe_flee":   # a weak foe loses heart: a puff of dust and it runs off the field (with reduced motion it is just gone)
			_flee_foe(int(ev["index"]))
		"advance":   # the back rank steps up into the fallen front rank's place
			for k in ev["indices"]:
				create_tween().tween_property(enemy_nodes[int(k)]["root"], "position", _foe_spot(int(k)), BattleSpeed.time(0.3))
		"defend":
			_move(_party_pose(by), "guard")
			_fx("guard", "", _body("player", by), _body("player", by))
			_float_text(_unit_node(by).position + Vector2(30, 0), "guard", Kit.MP_BLUE)
		"flee":   # the party runs: a puff of dust and the hero away
			_fx("flee", "", _body("player", -1), _body("player", -1))
			_move(hero_pose, "flee")
		"cover":   # a standing cover steps in front of a hurt member
			_float_text(_unit_node(int(ev["by"])).position + Vector2(30, 0), "covers", Kit.MP_BLUE)
		"act":   # a party member's move begins: their chip lights up
			if strip != null:
				strip.mark_acting(by)
		"foes":
			if strip != null:
				strip.mark_acting(-2)
		"wind_up", "guard_up", "summon", "phase", "signature":   # the open world's telegraphs, a foe that joins, a legend's phases
			BossCard.play(self, ev)
		"coat":
			_float_text(hero_node.position + Vector2(30, 70), "blade coated", GamePlague.toxin_color(), 18)
		"coat_end":
			_float_text(hero_node.position + Vector2(30, 0), "coating spent", Kit.dim(), 16)


## A fled foe leaves the field: it runs off to the right and fades, then is out of sight and out of the taps. Look only.
func _flee_foe(i: int) -> void:
	if i < 0 or i >= enemy_nodes.size():
		return
	var en: Dictionary = enemy_nodes[i]
	en["mark"].visible = false
	en["sel"].visible = false
	_float_text(en["root"].position + Vector2(en["w"] * 0.2, 6), "runs off", Kit.dim(), 16)
	en["hp"].value = 0
	var root: Control = en["root"]
	if UiSettings.reduced_motion():
		root.visible = false
		return
	_fx("flee", "", _body("enemy", i), _body("enemy", i))
	var t := BattleSpeed.tune(create_tween())
	t.set_parallel(true)
	t.tween_property(root, "position:x", root.position.x + 260.0, 0.55)
	t.tween_property(root, "modulate:a", 0.0, 0.55)
	t.chain().tween_callback(func(): root.visible = false)


## The number or word an event floats (HitFx.number: "12", "12!", "miss", "block", "+8"), fanned out when several land on one figure in one action.
func _number(ev: Dictionary, pos: Vector2, against_party: bool, max_hp: int, ref: String) -> void:
	var n := HitFx.number(ev, max_hp)
	if n.is_empty():
		return
	var k := int(_nums.get(ref, 0))
	_nums[ref] = k + 1
	DamageNumber.spawn(arena, pos + DamageNumber.stagger(k), str(n["text"]), DamageNumber.color_of(str(n["kind"]), against_party), int(n["size"]), str(n["kind"]), "%s:%d" % [ref, _fx_seq])


## How a blow feels on the screen: a small shake of the arena for a heavy hit or a crit and a knock-back nudge of the
## struck figure (`dir` +1 pushes it right, -1 left). Look only, off with reduced motion.
func _feel(ev: Dictionary, max_hp: int, body: Control, dir: float) -> void:
	_fx_seq += 1
	_last_shake = HitFx.shake_px(ev, max_hp, false)
	HitFx.shake(arena, _last_shake, "hit%d" % _fx_seq)
	if _last_shake > 0.0:
		Rumble.feel("heavy")
	HitFx.nudge(body, dir * HitFx.nudge_px(ev, max_hp))


func _unit_node(by: int) -> Control:
	return hero_node if by < 0 or by >= ally_nodes.size() else ally_nodes[by]["root"]


func _ref_node(ref: String) -> Control:
	var i := int(ref.get_slice(":", 1))
	match ref.get_slice(":", 0):
		"ally":
			return ally_nodes[i]["root"]
		"enemy":
			return enemy_nodes[i]["root"]
	return hero_node


## Where a status word floats up from: beside the figure, clear of the damage numbers; several
## words on one unit in the same action stack downwards.
func _side_point(ref: String) -> Vector2:
	var k := int(floats.get(ref, 0))
	floats[ref] = k + 1
	var i := int(ref.get_slice(":", 1))
	var p: Vector2
	match ref.get_slice(":", 0):
		"ally":
			p = ally_nodes[i]["root"].position + Vector2(88, 30)
		"enemy":
			p = enemy_nodes[i]["root"].position + Vector2(float(enemy_nodes[i]["w"]) + 6.0, float(enemy_nodes[i]["h"]) * 0.3)
		_:
			p = hero_node.position + Vector2(106, 50)
	return p + Vector2(0, 20.0 * float(k))


func _step_ref_hp(ref: String, delta: int) -> void:
	var i := int(ref.get_slice(":", 1))
	match ref.get_slice(":", 0):
		"ally":
			_step_ally_hp(i, delta)
		"enemy":
			var bar: ProgressBar = enemy_nodes[i]["hp"]
			bar.value = clampf(bar.value + float(delta), 0.0, bar.max_value)
		_:
			_step_heir_hp(delta)


func _step_heir_hp(delta: int) -> void:
	hero_hp.value = clampf(hero_hp.value + float(delta), 0.0, hero_hp.max_value)
	_heir_info(int(hero_hp.value))
	if strip != null:
		strip.set_hp(-1, hero_hp.value)
	if hero_hp.value <= 0.0 and hero_pose != null:   # the heir is down: the fight is lost
		hero_pose.fall()


func _heir_info(hp: int) -> void:
	hero_info.text = "HP %s  MP %s" % [GameText.num(hp), GameText.num(d.heir.mp)]


## Bars follow the blows one by one; _update_view snaps them to the true values afterwards.
func _step_ally_hp(i: int, delta: int) -> void:
	var an: Dictionary = ally_nodes[i]
	an["hp"].value = clampf(an["hp"].value + float(delta), 0.0, an["hp"].max_value)
	_ally_info(i, int(an["hp"].value))
	if strip != null:
		strip.set_hp(i, an["hp"].value)


## "Lv5,000  HP 1,888,159" under a companion; the eleven-digit HP of the last generations is set
## smaller so it stays clear of the next companion.
func _ally_info(i: int, hp: int) -> void:
	var l: Label = ally_nodes[i]["info"]
	var shown_level: int = int(b.allies[i].get_meta("ally_level", 1)) if b.allies[i].has_meta("creature") else b.allies[i].level   # a kept creature shows how far it has grown, not the heir's level
	l.text = "Lv%s  HP %s" % [GameText.num(shown_level), GameText.num(hp)]
	var wide := get_theme_font("font", "Label").get_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x > 140.0
	l.add_theme_font_size_override("font_size", 10 if wide else 12)


func _knock_out(i: int, quiet: bool = false) -> void:
	var an: Dictionary = ally_nodes[i]
	if an["down"]:
		return
	an["down"] = true
	an["ko"].visible = true
	if quiet:   # Skip: down at once, with no words or fade
		if an["pose"] != null:
			an["pose"].fall(true)
		an["body"].modulate = Color(0.35, 0.35, 0.4)
		return
	if an["pose"] != null:
		an["pose"].fall()
	_float_text(an["root"].position + Vector2(10, -6), "knocked out", Kit.bad())
	var t := create_tween()
	t.tween_property(an["body"], "modulate", Color(0.35, 0.35, 0.4), BattleSpeed.time(0.4))


## A figure drawn from a sprite, in a FigurePose holder that breathes and plays the moves. `n` spreads the
## figures' breathing beats so they do not bob together.
func _pose(tex: Texture2D, box: Vector2, faces: float, n: int) -> Control:
	var p: Control = FigurePose.new()
	p.setup(tex, box, faces, 0.55 + 0.07 * float(n % 5))
	return p


## The pose of the hero (-1) or a companion; null for a figure still drawn as a block.
func _party_pose(by: int) -> Control:
	if by < 0:
		return hero_pose
	return ally_nodes[by]["pose"] if by < ally_nodes.size() else null


func _foe_pose(i: int) -> Control:
	return enemy_nodes[i]["pose"] if i >= 0 and i < enemy_nodes.size() else null


## Plays a move on a figure's pose, if it has one.
func _move(pose: Control, move: String, tint: Color = Color(0, 0, 0, 0)) -> void:
	if pose != null:
		pose.play(move, tint)


## The clear body under a figure: the hero's (`by` below 0 or on the "player" side), a companion's or a foe's.
func _body(side: String, i: int) -> Control:
	match side:
		"enemy":
			return enemy_nodes[i]["body"] if i >= 0 and i < enemy_nodes.size() else null
		"ally":
			return ally_nodes[i]["body"] if i >= 0 and i < ally_nodes.size() else null
	if i >= 0 and i < ally_nodes.size():
		return ally_nodes[i]["body"]
	return hero_node.get_child(0) if hero_node != null and hero_node.get_child_count() > 0 else null


func data_fx(key: String) -> Variant:
	return BattleFx.data().get(key, 0.0)


## Shows an action's effect (BattleFx) over the figure `at_body`, or, with `path`, flying from `from_body` to it. A
## look only: it adds nodes to the arena and nothing to the battle. `flip` turns it to face left, as a foe's blow does.
func _fx(action: String, element: String, from_body: Control, at_body: Control, flip: bool = false, path: bool = false, delay: float = 0.0) -> void:
	if from_body == null or at_body == null or arena == null:
		return
	var px: float = float(hero_pose.px) if hero_pose != null else 3.0
	var at := arena.make_canvas_position_local(at_body.get_global_rect().get_center())
	var start := arena.make_canvas_position_local(from_body.get_global_rect().get_center())
	if path:
		BattleFx.play(arena, action, element, start, px, at, false, delay)
	else:
		BattleFx.play(arena, action, element, at if BattleFx.place(action) != "caster" else start, px, Vector2.INF, flip, delay)


## The style of a plain blow by `by` (the heir below 0, else a companion): the weapon kind in their hand, or no weapon.
func _blow_style(by: int) -> String:
	var u: Variant = d.heir if by < 0 else (b.allies[by] if by < b.allies.size() else null)
	if not (u is GameHeir) or GameBattle.beastly(u as GameHeir):   # (a kept creature or a raised servant lunges as a foe does, no weapon)
		return ""
	return BattleMoves.weapon_style(GameFeats.weapon_kind(GameFeats.held_weapon(u)))


## A foe's blow on a member's body, in the look of its kind (data/art/moves.json foes).
func _foe_blow(i: int, at_body: Control) -> void:
	var move := BattleMoves.foe_style(str(b.enemies[i]["id"])) if i >= 0 and i < b.enemies.size() else ""
	if move == "" or at_body == null:
		_lunge(enemy_nodes[i]["root"], -22.0)
		_move(_foe_pose(i), "attack")
		_fx("attack", "", at_body, at_body, true, false, 0.08)
		return
	var sty := BattleMoves.style(move)
	if bool(sty.get("lunge", true)):
		_lunge(enemy_nodes[i]["root"], -22.0)
	_move(_foe_pose(i), str(sty.get("pose", "attack")))
	BattleMoves.play(arena, move, str(b.enemies[i].get("element", "")), _centre(_body("enemy", i)), [_centre(at_body)], [], _art_px(), true, _above(at_body))


## Plays the move `move` (data/art/moves.json) for the member `by` on the bodies `at`: the pose, the step in
## and the effects. A look only: it adds nodes to the arena and nothing to the battle.
func _show_move(move: String, element: String, by: int, at: Array, _foe: bool) -> void:
	var sty := BattleMoves.style(move)
	if bool(sty.get("lunge", true)):
		_lunge(_unit_node(by), 22.0)
	var pose := str(sty.get("pose", "attack"))
	_move(_party_pose(by), pose, Color(GameCombat.element_color(element)) if element != "" and pose in ["cast", "channel"] else Color(0, 0, 0, 0))
	var caster := _body("player", by)
	if caster == null or arena == null:
		return
	var points: Array = []
	var top := 0.0
	for body in at:
		if body != null:
			points.append(_centre(body))
			top = maxf(top, _above(body))
	var party: Array = [_centre(_body("player", -1))] if _body("player", -1) != null else []
	for k in ally_nodes.size():
		if k < b.allies.size() and b.allies[k].hp > 0 and _body("ally", k) != null:
			party.append(_centre(_body("ally", k)))
	BattleMoves.play(arena, move, element, _centre(caster), points, party, _art_px(), false, top if top > 0.0 else _above(caster))


## What shows over a member or foe when a status takes hold of them.
func _status_look(id: String, ref: String) -> void:
	var look := BattleMoves.status_look(id)
	var i := int(ref.get_slice(":", 1))
	var body: Control = _body("enemy", i) if ref.begins_with("enemy") else (_body("ally", i) if ref.begins_with("ally") else _body("player", -1))
	if look.is_empty() or body == null or arena == null:
		return
	var at := _centre(body) - (Vector2(0, _above(body)) if str(look.get("at", "target")) == "above" else Vector2.ZERO)
	BattleFx.play_effect(arena, str(look["fx"]), Color.html(str(look["tint"])), at, _art_px(), Vector2.INF, false, 0.1)


func _centre(body: Control) -> Vector2:
	return arena.make_canvas_position_local(body.get_global_rect().get_center()) if body != null else Vector2.ZERO


## Half a body's height in the arena's units: how far above its middle "above" is.
func _above(body: Control) -> float:
	return body.get_global_rect().size.y * 0.5 / maxf(0.01, arena.get_global_transform().get_scale().y) if body != null else 0.0


func _art_px() -> float:
	return float(hero_pose.px) if hero_pose != null else 3.0


## A short step towards the other side and back, so it is clear who acted.
func _lunge(node: Control, dx: float) -> void:
	if UiSettings.reduced_motion():   # the step is motion only: who acted is still in the log
		return
	var home := node.position
	var t := BattleSpeed.tune(create_tween())
	t.tween_property(node, "position:x", home.x + dx, 0.1)
	t.tween_property(node, "position:x", home.x, 0.15)


func _flash(node: CanvasItem) -> void:
	node.modulate = Color.WHITE
	if UiSettings.reduced_motion():
		return
	var t := BattleSpeed.tune(create_tween())
	var bright := HitFx.num("flash", "bright")
	node.modulate = Color(bright, bright, bright)
	t.tween_property(node, "modulate", Color.WHITE, HitFx.num("flash", "seconds"))


## An area cast lights up every foe it catches for a moment.
func _pulse(mark: CanvasItem) -> void:
	mark.visible = true
	mark.modulate = Color(1, 1, 1, 1)
	var t := create_tween()
	t.tween_property(mark, "modulate:a", 0.0, BattleSpeed.time(0.6))
	t.tween_callback(func():
		mark.modulate = Color.WHITE
		_update_marks())


func _float_text(pos: Vector2, text: String, color: Color, size: int = 26) -> void:
	var l := Kit.label(text, size, color)
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	l.add_theme_constant_override("outline_size", 6)
	l.position = pos
	l.z_index = 3
	arena.add_child(l)
	var t := BattleSpeed.tune(create_tween())
	t.set_parallel(true)
	if not UiSettings.reduced_motion():   # with reduced motion the number stays put and fades
		l.pivot_offset = l.get_combined_minimum_size() * 0.5
		l.scale = Vector2(1.5, 1.5)   # it pops in, then rises on a small arc
		t.tween_property(l, "scale", Vector2.ONE, 0.15).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		t.tween_property(l, "position:y", pos.y - 50, 0.7).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		t.tween_property(l, "position:x", pos.x + float(posmod(text.hash(), 15) - 7), 0.7)
	t.tween_property(l, "modulate:a", 0.0, 0.7)
	t.chain().tween_callback(l.queue_free)


# ---------------------------------------------------------------- state

func _update_marks() -> void:
	var caught: Array = []
	if not shown.is_empty() and not b.is_over():
		caught = b.aoe_targets(shown["ab"], int(shown["by"]), int(shown["at"]))
	var aimed := aim_at if not aiming.is_empty() and str(aiming["aim"]) != "ally" else target
	for i in enemy_nodes.size():
		var alive: bool = b.enemies[i]["hp"] > 0 and not b.is_over()
		enemy_nodes[i]["sel"].visible = alive and i == aimed
		if not busy:
			enemy_nodes[i]["mark"].visible = alive and i in caught


## Status chips under every figure: tag and turns left, coloured by the status. Each row keeps to
## the room beside its figure (the heir's runs into the open middle of the field).
func _refresh_chips() -> void:
	_fill_chips(hero_chips, "heir", 280.0)
	if not b.coating.is_empty():
		var c := _chip("TOX %d" % int(b.coating["hits"]), GamePlague.toxin_color(), "%s on the blade: %d blow%s left" % [GameItems.item_name(str(b.coating["item"])), int(b.coating["hits"]), "" if int(b.coating["hits"]) == 1 else "s"])
		hero_chips.add_child(c)
		hero_chips.move_child(c, 0)
	for i in ally_nodes.size():
		_fill_chips(ally_nodes[i]["chips"], GameBattle.ref_of(i), 128.0)
	for i in enemy_nodes.size():
		_fill_chips(enemy_nodes[i]["chips"], GameBattle.enemy_ref(i), float(enemy_nodes[i]["w"]) + 52.0)


## Chips that would run past `room` pixels fold into a "+N" chip whose tooltip names them.
func _fill_chips(box: HBoxContainer, ref: String, room: float) -> void:
	Kit.clear(box)
	var list := b.status_list(ref)
	var font := get_theme_font("font", "Label")
	var gap := float(box.get_theme_constant("separation")) + 4.0   # and the outline
	var texts: Array = []
	var widths: Array = []
	var total := 0.0
	for inst in list:
		var def := GameCombat.status_def(inst["id"])
		var stacks := int(inst["stacks"])
		texts.append("%s%s %d" % [def.get("tag", inst["id"]), "x%d" % stacks if stacks > 1 else "", int(inst["turns"])])
		widths.append(font.get_string_size(texts[-1], HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x + gap)
		total += float(widths[-1])
	var fit := list.size()
	if total > room:
		var used := font.get_string_size("+%d" % list.size(), HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x + gap
		fit = 0
		while fit < list.size() and used + float(widths[fit]) <= room:
			used += float(widths[fit])
			fit += 1
	for k in fit:
		var def := GameCombat.status_def(list[k]["id"])
		box.add_child(_chip(texts[k], Color(def.get("color", "#ffffff")), _chip_tip(list[k])))
	if fit < list.size():
		box.add_child(_chip("+%d" % (list.size() - fit), Kit.dim(), "\n".join(PackedStringArray(list.slice(fit).map(func(inst): return _chip_tip(inst))))))


func _chip(text: String, color: Color, tip: String) -> Label:
	var l := Kit.label(text, 11, color)
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	l.add_theme_constant_override("outline_size", 3)
	l.tooltip_text = tip
	l.mouse_filter = Control.MOUSE_FILTER_PASS
	return l


func _chip_tip(inst: Dictionary) -> String:
	var def := GameCombat.status_def(inst["id"])
	return "%s: %d turn%s left" % [def.get("name", inst["id"]), int(inst["turns"]), "" if int(inst["turns"]) == 1 else "s"]


func _update_view() -> void:
	hero_hp.max_value = d.heir.max_hp()
	hero_hp.value = d.heir.hp
	hero_mp.max_value = maxf(1.0, d.heir.max_mp())
	hero_mp.value = d.heir.mp
	_heir_info(d.heir.hp)
	_update_marks()
	_refresh_chips()
	field.queue_redraw()
	for i in enemy_nodes.size():
		enemy_nodes[i]["hp"].max_value = b.enemies[i]["max_hp"]
		enemy_nodes[i]["hp"].value = b.enemies[i]["hp"]
	for i in ally_nodes.size():
		var a: GameHeir = b.allies[i]
		var an: Dictionary = ally_nodes[i]
		an["hp"].max_value = a.max_hp()
		an["hp"].value = a.hp
		an["mp"].max_value = maxf(1.0, a.max_mp())
		an["mp"].value = a.mp
		_ally_info(i, a.hp)
	_sync_strip()


func _show_result() -> void:
	if result_shown:
		return
	result_shown = true
	aiming = {}
	_sync_orders()
	_close_spells()
	_close_skills()
	_close_feats()
	_close_poisons()
	Kit.clear(command_box)
	hint.text = ""
	var pack_before: Array = d.heir.inventory.duplicate()
	var held_before := d.heirlooms.size()
	var msgs: Array = d.finish_battle()
	msgs.append_array(GameCraft.after_legend(d, b.result, b.enemies))   # and the parts of a slain legend
	msgs.append_array(GameLoot.after_legend(d, b.result, b.enemies))   # a slain legend leaves something made (the screens ask, the rules of a life do not)
	msgs.append_array(GameFinding.after_battle(d, b.result, b.enemies))   # a slain legend may have left its young (the screen asks, the rules do not)
	msgs.append_array(GameSaga.after_battle(d, b.result))   # a fight of the saga (a nemesis, a thief, a war, the ruins) has its outcome
	msgs.append_array(GameBeasts.after_battle(d, b.result, b.enemies))   # a migration hunt, a kind marked for revenge (a house with beasts state only)
	msgs.append_array(GameMartial.after_battle(d, b.result))   # a siege, a bounty, the arena; a victory teaches the house its weapon
	msgs.append_array(GameLife.after_battle(d, b.result))   # a hard fight may leave an injury or strain (the screen asks, the rules do not)
	hero_label.text = "%s  Lv%s" % [d.heir.name, GameText.num(d.heir.level)]
	app.autosave()
	app.sound.cue(Sound.result_cue(b.result))
	var overlay := ColorRect.new()
	overlay.z_index = 10   # above the enemy name labels, which sit at z 1
	overlay.color = Color(0, 0, 0, 0.7)
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(overlay)
	result_overlay = overlay
	LessonOffer.offer.call_deferred(self, "battle")   # the first fight over: the council offers how a battle goes (never over the commands)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.add_child(center)
	var p := Kit.panel(Color("#221f30"))
	Kit.scroll_sheet(overlay, p)
	p.custom_minimum_size = Vector2(560, 0)
	center.add_child(p)
	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 10)
	p.add_child(outer)
	var title: String = {"victory": "VICTORY", "defeat": "DEFEAT", "fled": "ESCAPED"}.get(b.result, "")
	var head := Kit.label(title, 36, Kit.good() if b.result == "victory" else (Kit.bad() if b.result == "defeat" else Kit.ACCENT))
	if UiSkin.active(overlay):   # a ribbon: gold for a win or an escape, the wood-face red for a defeat
		head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		head.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		outer.add_child(BattleSkin.ribbon(head, 32, 3))
		if b.result == "defeat":
			head.add_theme_color_override("font_color", Kit.on_wood(Kit.bad()))
	else:
		outer.add_child(head)
	# The story scrolls when a long fight (or a sick party) tells more than fits; the choice and
	# Continue stay below it, always on screen.
	result_scroll = ScrollContainer.new()
	result_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	outer.add_child(result_scroll)
	var pad := MarginContainer.new()
	pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pad.add_theme_constant_override("margin_right", 14)   # keeps the text clear of the scroll bar
	result_scroll.add_child(pad)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	pad.add_child(v)
	var foot := VBoxContainer.new()
	foot.add_theme_constant_override("separation", 8)
	outer.add_child(foot)
	result_panel = p
	BossCard.victory(v, GameVariety.victory_beat(d, b, held_before))   # a legend's fall and its heirloom, before the story
	for m in msgs:
		var l := Kit.label(m, 16)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		v.add_child(l)
	_pop_loot(LootPop.gained(pack_before, d.heir.inventory), foot)   # what a slain legend left, straight into the pack
	_loot_pack = d.heir.inventory.duplicate()
	_raise_choice(v, foot)   # a necromancer heir may raise one of the slain (nothing for any other heir)
	if d.loot.is_empty():
		_end_foot(foot)
	elif "ground_loot" in app and app.ground_loot:   # a fight on the open world: the spoils are left on the ground, not searched here
		var note := Kit.label(GameDrops.text("ground_note"), 15, Kit.dim())
		note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		foot.add_child(note)
		_end_foot(foot)
	elif auto:   # auto-battle settles the bodies as the autopilot would
		_loot_done(v, foot, null, GamePlague.bot_loot(d), "Auto-battle: ")
	else:
		_loot_choice(v, foot)
	_fit_result.call_deferred()


## A necromancer heir's choice after a won fight (GameRaiseDead): a Raise button for each kind of slain foe that can be raised
## while there is room, and a word on those that cannot. One raised, the choice is gone (one a fight). Nothing is drawn for a
## heir who is no necromancer.
func _raise_choice(v: VBoxContainer, foot: VBoxContainer) -> void:
	if d.raise_offer.is_empty():
		return
	var box := VBoxContainer.new()
	box.name = "RaiseDead"
	box.add_theme_constant_override("separation", 6)
	foot.add_child(box)
	var can := GameRaiseDead.choices(d)
	var room := d.undead.size() < GameRaiseDead.cap(d)
	var head := Kit.label(GameRaiseDead.text("offer_head" if room else "offer_full", {"h": d.heir.name, "n": d.undead.size(), "cap": GameRaiseDead.cap(d)}), 15, Kit.ACCENT if room else Kit.dim())
	head.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(head)
	if not room:
		return
	var why_lines: Array = []
	for row in d.raise_offer:
		if str(row["why"]) != "" and str(row["why"]) not in why_lines:
			why_lines.append(str(row["why"]))
	for w in why_lines:
		var wl := Kit.label(str(w), 13, Kit.dim())
		wl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		box.add_child(wl)
	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", 8)
	flow.add_theme_constant_override("v_separation", 6)
	box.add_child(flow)
	for row in can:
		var foe := int(row["foe"])
		var rb := Kit.button(GameRaiseDead.text("raise_button", {"foe": str(row["name"])}), func(): _raise(v, foot, box, foe), Vector2(0, 40))
		rb.name = "Raise_%d" % foe
		rb.tooltip_text = GameRaiseDead.text("raise_tip")
		flow.add_child(rb)


func _raise(v: VBoxContainer, foot: VBoxContainer, box: Control, foe: int) -> void:
	var line := GameRaiseDead.raise(d, foe)
	if line == "":
		return
	foot.remove_child(box)
	box.queue_free()
	var l := Kit.label(line, 16, Kit.good())
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(l)
	app.autosave()
	_fit_result.call_deferred()


## The dead of a won hunt: search them (extra gold, maybe a find, a chance of their sickness) or
## leave them. The victory's own gold is already counted.
func _loot_choice(v: VBoxContainer, foot: VBoxContainer) -> void:
	_loot_pack = d.heir.inventory.duplicate()
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	foot.add_child(box)
	var risk := Kit.label(GamePlague.risk_text(d), 15, Kit.bad() if GamePlague.risk(d) > 0.0 else Kit.dim())
	risk.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(risk)
	var tip := GameTutorial.current(d, "battle") if UiSettings.tutorial_on() else {}   # the guided start's word on searching the dead
	if not tip.is_empty():
		var hint := Kit.label(str(tip["text"]), 15, Kit.good())
		hint.name = "SearchTip"
		hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		box.add_child(hint)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	box.add_child(row)
	var search := Kit.button("Search the bodies", func(): _loot_done(v, foot, box, GameLoot.search_dead(d), ""), Vector2(0, 44))
	search.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	search.tooltip_text = "Extra gold and maybe something useful. Whatever sickness the dead carry, %s risks catching." % d.heir.name
	row.add_child(search)
	var leave := Kit.button("Leave them", func(): _loot_done(v, foot, box, GamePlague.leave(d), ""), Vector2(0, 44))
	leave.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(leave)
	TutorialTip.mark([search, leave], tip)


## Size the result's story to what it holds, but never past the window: beyond that it scrolls,
## showing its latest lines.
func _fit_result() -> void:
	if result_scroll == null or not is_instance_valid(result_scroll) or not is_inside_tree():
		return
	await get_tree().process_frame   # wrapped labels know their height once laid out at the panel's width
	if not is_instance_valid(result_scroll) or not is_inside_tree():   # the screen may have been closed meanwhile
		return
	var story := result_scroll.get_child(0) as Control
	result_scroll.custom_minimum_size.y = 0
	var rest := result_panel.get_combined_minimum_size().y
	var room := maxf(80.0, get_viewport_rect().size.y - 40.0 - rest)
	result_scroll.custom_minimum_size.y = minf(story.get_combined_minimum_size().y, room)
	await get_tree().process_frame
	if is_instance_valid(result_scroll) and is_inside_tree():
		result_scroll.scroll_vertical = int(result_scroll.get_v_scroll_bar().max_value)


## Shows the items a fight's end added to the pack as chips that fly out of the fallen foes (LootPop), above the choice or
## the Continue button. Look only: what was taken has already been decided by the rules.
func _pop_loot(ids: Array, foot: VBoxContainer) -> void:
	if ids.is_empty() or result_overlay == null or not is_instance_valid(result_overlay):
		return
	var origins: Array = []
	for en in enemy_nodes:
		origins.append(result_overlay.make_canvas_position_local((en["body"] as Control).get_global_rect().get_center()))
	var strip := LootPop.pop_out(result_overlay, foot.get_parent(), ids, origins)
	if strip != null:
		foot.get_parent().move_child(strip, foot.get_index())


func _loot_done(v: VBoxContainer, foot: VBoxContainer, box: Control, lines: Array, lead: String) -> void:
	if box != null:
		foot.remove_child(box)
		box.queue_free()
	_pop_loot(LootPop.gained(_loot_pack, d.heir.inventory), foot)   # whatever the search or the leaving put in the pack pops out of the dead
	for k in lines.size():
		var l := Kit.label((lead if k == 0 else "") + str(lines[k]), 16, Kit.bad() if " catches " in str(lines[k]) else Kit.TEXT)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		v.add_child(l)
	app.autosave()
	_end_foot(foot)
	_fit_result.call_deferred()


## The result's last word: Continue, and with auto-battle on, the next hunt. A healthy heir hunts
## again (the same kind) after "auto_hunt" "pause_s" unless the player presses Stop; a hurt one stops
## and says why.
func _end_foot(foot: VBoxContainer) -> void:
	var why := GameTactics.auto_hunt_stop(d) if auto else "off"
	if why == "" and app.hunt_stopped:
		why = "stopped"
	var say := ""
	match why:
		"":
			say = "Auto-battle: the next hunt starts in a moment."
		"stopped":
			say = "Auto-battle: hunting stopped."
		"low_hp":
			say = "Auto-battle stops hunting: %s is down to %d%% health. Rest or drink a potion." % [d.heir.name, int(100.0 * float(d.heir.hp) / float(d.heir.max_hp()))]
	if say != "":
		var l := Kit.label(say, 15, Kit.bad() if why == "low_hp" else Kit.ACCENT)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		foot.add_child(l)
	if why != "":
		foot.add_child(Kit.button("Continue", func(): app.show_state(), Vector2(0, 44)))
		return
	var stop := Kit.button("Stop", _stop_hunting, Vector2(0, 44))
	stop.tooltip_text = "Stop hunting and go back to %s's life." % d.heir.name
	foot.add_child(stop)
	get_tree().create_timer(BattleSpeed.pause(float(GameData.bal("auto_hunt")["pause_s"]))).timeout.connect(_next_hunt.bind(d.battle_kind))


## Stop pressed while auto-battle fights a hunt: this fight plays out, no next one starts.
func _stop_after_fight() -> void:
	app.hunt_stopped = true
	var stop := command_box.find_child("StopAfterFight", true, false) as Button
	if stop != null:
		stop.text = "Stopping after this fight"
		stop.disabled = true


## Stop pressed on the result screen: back to the heir's life, no next hunt.
func _stop_hunting() -> void:
	app.hunt_stopped = true
	app.show_state()


## Starts the next hunt of the run, unless the player stopped it or left this screen meanwhile.
func _next_hunt(kind: String) -> void:
	if not is_inside_tree() or app.current != self or app.hunt_stopped or GameTactics.auto_hunt_stop(d) != "":
		return
	d.start_hunt(kind, true)
	app.show_state()
