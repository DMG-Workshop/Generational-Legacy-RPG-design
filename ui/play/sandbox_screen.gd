## The open world as a screen (roadmap items 39 and 51): a top-down map of the generated ground round the heir, drawn from
## GameSandbox, with the world's input (ui/play/world_input.gd) and the day's light (GameDay). Nothing here works out a
## result: it reads GameSandbox and GameDay, calls them, and draws. While it is open the world clock runs (GameClock), the
## world's own time, so a fight, a succession or an ended saga hands the screen back to the app at once.
## Tap a tile to walk there (a route over the ground as it is now); the keys or the stick walk the heir one tile at a time.
extends Control

const LessonOffer := preload("res://ui/play/lesson_offer.gd")
const Kit := preload("res://ui/play/ui_kit.gd")
const SpriteArt := preload("res://ui/play/sprite_art.gd")
const WorldInput := preload("res://ui/play/world_input.gd")
const QuickRings := preload("res://ui/play/quick_rings.gd")
const RadialMenu := preload("res://ui/play/radial_menu.gd")
const ActionSlot := preload("res://ui/play/action_slot.gd")
const LoadingCover := preload("res://ui/play/loading_cover.gd")
const UiSettings := preload("res://ui/play/ui_settings.gd")
const Rumble := preload("res://ui/play/rumble.gd")
const UiSkin := preload("res://ui/play/ui_skin.gd")
const HeaderPlate := preload("res://ui/play/header_plate.gd")
const TouchControls := preload("res://ui/play/touch_controls.gd")
const TutorialTip := preload("res://ui/play/tutorial_tip.gd")
const CraftPanel := preload("res://ui/play/craft_panel.gd")
const ShopPanel := preload("res://ui/play/shop_panel.gd")
const TavernPanel := preload("res://ui/play/tavern_panel.gd")
const BoardPanel := preload("res://ui/play/board_panel.gd")
const WorldMapPanel := preload("res://ui/play/world_map_panel.gd")
const TrialsPanel := preload("res://ui/play/trials_panel.gd")
const MerchantPanel := preload("res://ui/play/merchant_panel.gd")
const GatePanel := preload("res://ui/play/gate_panel.gd")
const AirshipPanel := preload("res://ui/play/airship_panel.gd")
const BoatPanel := preload("res://ui/play/boat_panel.gd")
const RoomPanel := preload("res://ui/play/room_panel.gd")
const FarmPanel := preload("res://ui/play/farm_panel.gd")
const FestivalPanel := preload("res://ui/play/festival_panel.gd")
const UnderPanel := preload("res://ui/play/under_panel.gd")
const UnderMapPanel := preload("res://ui/play/under_map_panel.gd")
const UnderFlat := preload("res://ui/play/under_flat.gd")
const SpellPanel := preload("res://ui/play/spell_panel.gd")
const BoatArt := preload("res://ui/play/boat_art.gd")
const FishingPanel := preload("res://ui/play/fishing_panel.gd")
const TalkPanel := preload("res://ui/play/talk_panel.gd")
const QuestSign := preload("res://ui/play/quest_sign.gd")
const FamilyArt := preload("res://ui/play/family_art.gd")
const PaneKit := preload("res://ui/play/pane_kit.gd")
const GoalView := preload("res://ui/play/goal_view.gd")
const StatusPane := preload("res://ui/play/status_pane.gd")
const SoundScape := preload("res://ui/play/sound_scape.gd")
const MinimapPane := preload("res://ui/play/minimap_pane.gd")
const JournalPane := preload("res://ui/play/journal_pane.gd")
const FigurePane := preload("res://ui/play/figure_pane.gd")
const Toast := preload("res://ui/play/toast.gd")
const PausePanel := preload("res://ui/play/pause_panel.gd")
const PackPane := preload("res://ui/play/pack_pane.gd")
const HousePanel := preload("res://ui/play/house_panel.gd")
const KingdomPanel := preload("res://ui/play/kingdom_panel.gd")
const KingdomArt := preload("res://ui/play/kingdom_art.gd")
const SettleArt := preload("res://ui/play/settle_art.gd")
const WorksArt := preload("res://ui/play/works_art.gd")
const Chronicle := preload("res://ui/play/chronicle_panel.gd")
const SkillTreePanel := preload("res://ui/play/skill_tree_panel.gd")
const BattleView := preload("res://ui/play/battle_view.gd")
const BattleStage3D := preload("res://ui/play/battle_stage3d.gd")
const SceneryArt := preload("res://ui/play/scenery_art.gd")
const MapFight := preload("res://ui/play/map_fight.gd")
const DropArt := preload("res://ui/play/drop_art.gd")
const WatchArt := preload("res://ui/play/watch_art.gd")
const RaidArt := preload("res://ui/play/raid_art.gd")
const SneakArt := preload("res://ui/play/sneak_art.gd")
const BeastArt := preload("res://ui/play/beast_art.gd")
const SpriteMotion := preload("res://ui/play/sprite_motion.gd")
const Glide := preload("res://ui/play/glide.gd")
const SkyLife := preload("res://ui/play/sky_life.gd")
const MoveMarker := preload("res://ui/play/move_marker.gd")
const WorldCamera := preload("res://ui/play/world_camera.gd")
const World3DView := preload("res://ui/play/world3d_view.gd")
const GraphicsSettings := preload("res://ui/play/graphics_settings.gd")
const PLACE_SECONDS := 0.25   # how old the place line may grow while the heir stands (_place_now)
const BUBBLE_W := 200.0   # how wide a speech bubble's words run
const BAR := 56.0

## Someone near the heir took a step, for the sound to answer (drawing only; see Glide): `who` is how the screen names them, `kind` heir,
## companion, creature or villager, `ground` the kind of ground under them (a tile kind of the open world, or "floor" or "dungeon"), `foot`
## 0 or 1 in turn, `speed` their pace in tiles a second and `near` their distance from the heir in tiles.
signal footstep(who: String, kind: String, ground: String, foot: int, speed: float, near: float)

var _cast := Vector3.ZERO   # where shadows fall in the frame being drawn (SeasonLook.cast)
var app: Node
var glide := Glide.new()           # what is drawn gliding between tiles, bobbing and stepping (the look only)
var move_marker := MoveMarker.new()   # the mark where a click walks to
var heir_off := Vector2.ZERO       # where the heir is drawn less where they are, in tiles: the view follows it (the look only)
var running := false               # whether the run key is held
var _glide_place := ""
var sb: GameSandbox
var zoom := 1.0           # the view's zoom (WorldInput.zoom_after keeps it within the data's limits)
var camera := WorldCamera.new()   # follows the heir, eases the zoom, holds the view inside the world (never saved)
## The view's offset from the heir's tile corner, in tiles, as drawn (the follow's glide, the look-ahead and the numpad's look
## all in it: the view is centred on Vector2(sb.heir) + cam). Reading it gives the centre now; `cam = Vector2.ZERO` drops the
## player's look offset (the view eases back, it does not jump); `cam += v` moves the look by v.
var cam: Vector2:
	get:
		return camera.offset_for(sb.heir, sb.space) if sb != null else Vector2.ZERO
	set(v):
		if v == Vector2.ZERO:
			camera.look = Vector2.ZERO
		else:
			camera.look += v - cam
var facing_dir := Vector2i(0, 1)
var mode := "walk"          # "walk" (the heir moves) or "build" (the stick aims a piece and the bar places it)
var build_kind := "wall"    # the piece the Place button puts down
var _scales := {}           # companions: "id:level" -> their size against a human
var house_size := 3         # the index of the size of house the Raise house button builds (GameSandbox.house_sizes)
var house_preview := false  # whether the house's footprint is drawn (after the size button was pressed)
var house_button: Button
var _bar: HBoxContainer       # the top bar
var slots := {}              # the action bar's slots by id (a desktop window with a mouse; empty on a touch screen)
var slot_ids: Array = []     # the numbered ones, in order
var smoke_button: Button    # Smoke, on a touch screen's bar (null on a desktop bar, where the ninth slot is it)
var cast_button: Button     # Cast, shown when the heir knows a spell that does something outside a fight (GameFieldSpells.any)
var build_bar: HBoxContainer
var orders_panel: VBoxContainer
var fingers := TouchControls.new()   # the stick and the pinch of a touch screen
const TURNS := {"world_turn_left": -1, "world_turn_right": 1, "world_turn_reset": 0}   # the quarter turns of the 2.5D view each key asks for (0: as it was)
const TURN_PX := 52.0
var turn_button: Button = null       # Turn the 2.5D view, over the thumb's buttons
var sneak_button: Button = null      # Sneak (or Stand), beside Turn over the thumb's buttons
var _stick_click := -10              # the frame a click of the pad's left stick made the heir sneak: it is no climb down then
var actions: VBoxContainer           # Dig and Place under the thumb, shown only with a touch layout
var status: Label
var skinned := false        # the header, the action bar and the ring wear the skin (on every device)
var header_plate: Control   # the heir's name and gold in the header (skinned only)
var map: Control          # clips the tile view to the map area, under the bar and the overlay
var under_signs := {}           # who of the underworld has a sign over their head now, and which (_paint_signs_below)
var under_flat: Node2D = null   # the underworld's ground from above (under_flat.gd)
var tile_view: TileView   # the ground, as tile chunks
var _landed_seen := 0     # sb.landed when the tile view was last synced (a set-down since fills the view whole)
## The 2.5D view of the open world (World3DView), made when the Graphics setting "World view" is 2.5D and shown in place of the tile
## view on the open world's ground floor while walking; indoors, upstairs and while building the tile view is shown (batch 1).
var view3d: World3DView = null
static var _trips_warm := {}   # "seed|town" and "seed|town|building|i" -> true: the villagers' trips worked out ahead (_warm_trips)
var _frame_dt := 0.0
var _last_figures: Array = []   # what the 2.5D view was handed this frame (its level tags are drawn from it)
var glow_layer: Control   # over the map: the glow of hearths, forges and lit windows at night (WorldLook)
var sky_layer: Control    # over that: fog, rain, snow and the vignette (WorldLook)
var overlay: Control      # the route, buildings, creatures, heir, ghost and stick, over the tiles
var _figures := {}        # companion id and level -> their figure's texture (SpriteArt)
var _last_x := {}         # creature or companion -> where it was drawn last (the look only)
var _east := {}           # creature or companion -> whether it last moved east
var _last_z := {}         # the same as _last_x along the other axis, in the 2.5D view
var _ways := {}           # creature or companion -> the way it last went, for a turn of the 2.5D view while it stands
var _figures_quarter := 0 # the quarter turn of the view `_east` was worked out for
var _last_pos := {}       # key -> where it was drawn last, to tell whether it moves (the walk frames; the look only)
var _moved_at := {}       # key -> the second it last moved
var _fight: Control = null   # the battle screen, hosted over the map while a creature's fight is on
var _hidden_for_fight: Array = []   # the tip and panes hidden while that fight is on (shown again after)
var piece_button: Button
var level_button: Button
var timber_button: Button   # the build bar's wood: which wood or planks a piece's wood is paid in (GameSandbox.cycle_timber)
var last_line := "" : set = _set_line   # the latest news: a toast says it (the status strip keeps only the place)
var pause_closed_frame := -1   # the frame the pause screen was put away in: that frame's Escape does not open it again
var toast: Control        # the toast layer over everything (Toast)
var _walk_wait := 0.0
var _greet_wait := 0.0
var _hover := {}          # the raider under the pointer (GameHomeGuard.figures), named over it while it is there
var _pointer := Vector2(-1, -1)   # where the mouse last was over the map (this screen's own pixels)
var _name_tag := {}       # what a click just named: {text, point (tiles), until (msec)}; drawn over it for a moment
var _panes_due: Array = []   # panes still to be refreshed, one a frame (on the move)
var _pane_held := false   # the pane due has waited for the frame of a step to go by
var _frame_from := 0         # when this frame's work began (Time.get_ticks_usec)
var _place_at: Array = []    # where and when the place line was last worked out (_place_now), and what it said
var _place_said := ""
var _place_wait := 0.0
var _hud_wait := 0.0       # seconds to the next refresh of the panes that show the heir and the ground
var _use_when_there := false   # a double click on something out of reach: use it when the walk gets there
var _chop_when_there := GameWorldGen.NOWHERE   # a tree chosen to fell out of reach: fell it when the walk beside it ends
var _double := false      # the press now down was the second of a double click
var _bubbles := {}        # a person's id -> {text, until (msec)}: what they just said, over their head
var _bubble_pos := {}     # a person's id -> where their head was drawn last (screen)
var _bubble_top := {}     # a person's id -> the top of the bubble drawn over them (screen y): their quest sign stands on it
var _banners := {}        # place -> the colour of its gate guards and banners
var _tick_wait := 0.0
var _save_wait := 0.0
var selected_companion := ""   # the companion a click chose (a right click then sends them; the order keys give them an order)
var _radial: Control = null   # the panel ring while it is up
var _radial_down_ms := 0
var quick: Node   # the action ring: the bar's slots, the orders and the building tools by pad, finger or key (QuickRings)
var _walk_press := Vector2.ZERO   # where and when the walk button went down (a quick click opens a thing's menu, a held one walks)
var _walk_press_ms := 0
var _press := Vector2.ZERO
var _press_ms := 0


static func setting(key: String) -> Variant:
	return GameSandbox.data()["view"][key]


## The map tile under a point of the map area (its own top-left at 0,0), with the heir at the centre of the view.
static func tile_at(p: Vector2, area: Vector2, heir: Vector2i, cam_tiles: Vector2, cell: float) -> Vector2i:
	var t := (p - area * 0.5) / cell + Vector2(heir) + cam_tiles
	return Vector2i(floori(t.x), floori(t.y))


## The step (one of eight) that a move vector means: the dominant direction, zero when it is not moved.
static func step_for(move: Vector2) -> Vector2i:
	if move.length() < float(setting("move_threshold")):
		return Vector2i.ZERO
	return WorldInput.facing(move)


const HUD := [StatusPane, MinimapPane, JournalPane]   # the panes that stay up

var arriving: Control = null   # the loading screen while the view of a place far off is made (`_arrive`)
var _arrive_until := 0
var _stood := GameWorldGen.NOWHERE   # where the last frame had the heir on the open world
var opening := false   # set before it enters the tree by the loading screen: the first view is then made by `open_step`, not in `_ready`
var _figures_warm := false   # what `warm_step` makes: the figures' pictures are made, the ways of the people near are known
var _ways_warm := false
var _ways_share := 0.3
var _hud_left := -1    # how many of HUD are still to be opened by `open_step` (-1: not counted yet)


func _ready() -> void:
	if not WorldInput.installed():
		WorldInput.install()   # the app installs them at start; a screen made on its own installs them itself
	sb = GameSandbox.start(app.dynasty)
	glide.footstep.connect(_on_footstep)
	LessonOffer.offer.call_deferred(self, "open_world")   # the council's first lesson here: getting about (GameLessons)
	if UiSettings.tutorial_on():
		GameGoal.begin(app.dynasty)   # a brand new first heir: the guided start (its flag, a smoke pot)
	if not opening:
		_warm_figures()
	zoom = WorldCamera.saved_zoom(zoom)   # the zoom the player last chose (settings.cfg, never the save)
	camera.stored_zoom = zoom
	camera.turns = WorldCamera.saved_turn()   # and how far round they last turned the 2.5D view
	map = Control.new()
	map.clip_contents = true
	map.mouse_filter = Control.MOUSE_FILTER_IGNORE
	map.position = Vector2(0, BAR)
	map.size = Vector2(size.x, maxf(0.0, size.y - BAR))
	add_child(map)
	tile_view = TileView.new()
	tile_view.setup(app.dynasty)
	map.add_child(tile_view)
	under_flat = UnderFlat.new()
	under_flat.visible = false
	map.add_child(under_flat)
	overlay = Overlay.new()
	overlay.screen = self
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST   # pixel art stays crisp
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(overlay)
	glow_layer = WorldLook.make_layer(_paint_glow, true)   # the night's lights, added to the picture
	add_child(glow_layer)
	sky_layer = WorldLook.make_layer(_paint_sky, false)   # fog, rain, snow and the soft dark at the edge
	add_child(sky_layer)
	skinned = UiSkin.hud_active(self)
	if skinned:
		add_child(UiSkin.header_strip(BAR))   # the wooden strip the bar sits on
	var bar := HBoxContainer.new()
	_bar = bar
	bar.position = Vector2(8, UiSkin.hud("bar_y") if skinned else 4.0)
	bar.size = Vector2(maxf(0.0, size.x - 16.0), UiSkin.hud("slot_px") if skinned else BAR - 8.0)
	bar.add_theme_constant_override("separation", 6)
	add_child(bar)
	quick = QuickRings.attach(self)
	if UiSettings.touch():
		_old_buttons(bar)   # a touch screen keeps its text buttons
		quick.touch_bar(bar)
	else:
		_make_slots(bar)
	status = Kit.label("", 14, Kit.dim())
	status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	status.clip_text = true
	status.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS   # a line too long for the bar ends in "..." instead of being cut mid-word
	if skinned:
		status.add_theme_color_override("font_color", UiSkin.pal("wood_text"))
		UiSkin.outline(status)
		status.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		status.set_meta("skin_done", true)
	bar.add_child(status)
	if skinned and not UiSettings.compact(self) and not UiSettings.touch():   # (a small bar has no room to spare for it)
		header_plate = HeaderPlate.new()
		header_plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
		header_plate.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		bar.add_child(header_plate)
	# The build bar: the pieces the family may build, placing and taking down. Shown only in build mode.
	build_bar = HBoxContainer.new()
	build_bar.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	build_bar.offset_top = -BAR
	build_bar.add_theme_constant_override("separation", 6)
	add_child(build_bar)
	piece_button = Kit.button("", func(): _next_piece(), Vector2(136, BAR - 12))
	build_bar.add_child(piece_button)
	build_bar.add_child(Kit.button("Rooms", func(): _open_room(""), Vector2(80, BAR - 12)))
	_pick(build_kind)
	level_button = Kit.button("", func(): _next_level(), Vector2(104, BAR - 12))
	build_bar.add_child(level_button)
	_next_level(false)
	timber_button = Kit.button("", func(): _next_timber(), Vector2(136, BAR - 12))
	build_bar.add_child(timber_button)
	_next_timber(false)
	build_bar.add_child(Kit.button("Place", func(): _build(), Vector2(88, BAR - 12)))
	build_bar.add_child(Kit.button("Take down", func(): _remove(), Vector2(108, BAR - 12)))
	build_bar.add_child(Kit.button("Repair", func(): _repair(), Vector2(88, BAR - 12)))
	house_button = Kit.button("", func(): _next_house_size(), Vector2(128, BAR - 12))
	build_bar.add_child(house_button)
	_next_house_size(false)
	build_bar.add_child(Kit.button("Raise house", func(): _raise_house(), Vector2(128, BAR - 12)))
	for b in bar.get_children() + build_bar.get_children():
		_key(b)
	build_bar.visible = false
	# The orders panel: each companion in the party with the order they hold; a tap moves it to the next.
	orders_panel = VBoxContainer.new()
	orders_panel.position = Vector2(maxf(0.0, size.x - 280.0), BAR + 8.0)
	orders_panel.size = Vector2(272, 0)
	orders_panel.add_theme_constant_override("separation", 6)
	add_child(orders_panel)
	orders_panel.visible = false
	_refresh_orders()
	if UiSettings.touch():
		_make_action_buttons()
	_refresh_status()
	if not opening:
		_sync_tiles()
	tile_view.staged = true   # (what the screen shows is filled at once, the margin round it read ahead)
	tile_view.fill_budget = int(TileView.settings().get("fills_per_frame", 0))   # the first view is whole; after it new chunks come in a few a frame (no hitch crossing a chunk border)
	toast = Toast.attach(self)
	if opening:
		for layer in [map, overlay, glow_layer, sky_layer]:
			layer.visible = false   # (nothing is painted that is not seen)
	else:
		_open_hud.call_deferred()   # the panes that stay up (once the screen has its size)


## A frame of what the first view needs of its people, made while workers are still at the land: the figures' pictures, then the ways of those
## near (all of them in one frame is a second). Returns how far it is, 0 to 1.
func warm_step() -> float:
	if not _figures_warm:
		_figures_warm = true
		_warm_figures()
		return 0.3
	if sb.space != "world" or _ways_warm:
		return 1.0
	GameChunkStream.follow(app.dynasty.seed_value, sb.heir.x, sb.heir.y)   # (the land of the view goes on being worked out meanwhile)
	_ways_warm = _all_warm(float(setting("opening_ms")))
	_ways_share = lerpf(_ways_share, 0.95, 0.1)
	return 1.0 if _ways_warm else _ways_share


## A frame of opening the world behind the loading screen (WorldOpening): what the view shows first is made bit by bit, then each pane that stays
## up in a frame of its own. Nothing in the world moves meanwhile. Returns how far it has come, 1 when the world is there to be played.
func open_step() -> float:
	if not opening:
		return 1.0
	_frame_from = Time.get_ticks_usec()
	_frame_dt = 0.0
	var ms := float(setting("opening_ms"))
	if warm_step() < 1.0:   # (WorldOpening has it done before the land is there; asked for on its own, it comes first)
		return 0.02
	tile_view.opening_ms = ms
	if view3d != null:
		view3d.opening_ms = ms
	_sync_tiles()
	if view3d != null:
		view3d.opening_ms = ms   # (made just now)
		view3d.viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED   # (no picture of it is wanted yet)
	var share := _view_share()
	if share < 1.0:
		return share * 0.8
	if view3d != null:
		view3d.viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	map.visible = true   # (whole: its first picture is drawn while the scroll still stands before it)
	if _hud_left < 0:
		_hud_left = 0 if UiSettings.compact(self) or UiSettings.touch() else HUD.size()
	if _hud_left > 0:
		_hud_up(HUD[HUD.size() - _hud_left])
		_hud_left -= 1
		return 0.85 + 0.14 * (1.0 - float(_hud_left) / HUD.size())
	for layer in [overlay, glow_layer, sky_layer]:
		layer.visible = true
	tile_view.opening_ms = 0.0
	if view3d != null:
		view3d.opening_ms = 0.0
	opening = false
	return 1.0


## Whether the heir has been set down a long way from where the last frame had them (a flight, a waygate, a voyage), so nothing of the view is
## there yet. Only in the real game: a test or a tool has the new view whole at once.
func _far_off() -> bool:
	if sb.space != "world":
		return false
	var was := _stood
	_stood = sb.heir
	return was != GameWorldGen.NOWHERE and app.get("stage_opening") == true and GameFarPlaces.threaded() \
		and Vector2(was - sb.heir).length() > float(setting("arrive_tiles"))


## The view of the place the heir has come to is made behind a loading screen, a share a frame, once workers have its land; the world waits.
func _arrive() -> void:
	arriving = LoadingCover.hold(self, str(LoadingCover.words()["arrive"]), func():
		arriving = null
		tile_view.opening_ms = 0.0
		if view3d != null:
			view3d.opening_ms = 0.0
		_refresh_status(), _arrived)
	arriving.z_index = 25
	_arrive_until = Time.get_ticks_msec() + 15000


func _arrived() -> bool:
	GameChunkStream.follow(app.dynasty.seed_value, sb.heir.x, sb.heir.y)
	if Time.get_ticks_msec() < _arrive_until:   # (what is not there by then is worked out as it is drawn)
		for z in range(-1, 2):
			for x in range(-1, 2):
				if not GameWorldGen.has_whole_chunk(app.dynasty.seed_value, (sb.heir.x >> GameWorldGen.SURF_SHIFT) + x, (sb.heir.y >> GameWorldGen.SURF_SHIFT) + z):
					return false
	var ms := float(setting("opening_ms"))
	tile_view.opening_ms = ms
	if view3d != null:
		view3d.opening_ms = ms
	_sync_tiles()
	arriving.bar.value = maxf(arriving.bar.value, _view_share())
	return _view_share() >= 1.0


## How much of what the screen shows has been drawn, 0 to 1.
func _view_share() -> float:
	if in_3d():
		return view3d.screen_share()
	if sb.space == "world":
		return tile_view.screen_share(Vector2(sb.heir) + cam, Vector2(size.x, size.y - BAR) * 0.5 / _cell() + Vector2(1, 1))
	return 1.0


func _process(delta: float) -> void:
	if arriving != null:
		return
	if opening:
		return   # (behind its loading screen, which works on it with `open_step`: the world waits)
	var d: GameDynasty = app.dynasty
	_frame_dt = delta
	_frame_from = Time.get_ticks_usec()
	if _fight != null:
		return   # a fight is on over the map: it ends in _fight_over, even if the heir falls in it
	if d.state != "life":
		app.show_state()   # the clock (or the heir) has handed the screen over: a succession, the end
		return
	if d.battle != null and not RaidArt.asking(self):
		_open_fight()   # a creature has caught the heir: the fight is played over the map, which stays where it is
		return
	if _far_off():
		_arrive()
		return
	_hud_wait -= delta
	if _hud_wait <= 0.0:
		_hud_wait = 0.25
		GoalView.update(d, sb)   # the goal arrow's goals, and the guided start's tip and first foe
		GoalView.place_first_foe(d, sb)
		GoalView.sync_tip(self, d, BAR + 6.0)
		if _walk_wait > 0.0 and _panes_due.is_empty():
			_panes_due = _panes()   # (on the move: one a frame, so no frame has them all)
		else:
			_refresh_panes()
	elif not _panes_due.is_empty() and not _pane_held and not sb.route.is_empty() and _walk_wait <= delta:
		_pane_held = true   # (this frame takes a step, which is enough for it: the pane comes in the next, whatever that has to do)
	elif not _panes_due.is_empty():
		_pane_held = false
		var due: Variant = _panes_due.pop_front()
		if is_instance_valid(due) and not (due as Control).is_queued_for_deletion():
			_refresh_pane(due)
	if _modal_open() or _pad_in_panel():
		if in_3d() and _radial != null and (view3d.turning() or view3d.turns != camera.turns):
			_sync_tiles()   # the view turns under the action ring; nothing in the world moves
			overlay.queue_redraw()
		return   # the workshop is open, or a panel has the pad: the world waits
	var inp := WorldInput.read()
	if int(inp["zoom"]) != 0:
		camera.zoom_by(zoom, int(inp["zoom"]))   # eased in _update_camera
	running = bool(inp.get("run", false))
	sb.hurry = running
	var look: Vector2 = inp["look"]
	if look.length() > 0.0:
		if in_3d():
			look = view3d.as_turned(look)   # (the look goes the same way on the screen however the view is turned)
		cam += look * float(setting("cam_tiles_per_second")) * delta
	var mv: Vector2 = quick.still(inp["move"])
	if fingers.steering() and fingers.move().length() > 0.0:
		mv = fingers.move()   # a finger on the stick steers over the keys
	if in_3d() and bool(World3DView.setting("screen_relative_moves")):
		mv = view3d.screen_to_world(mv)   # 2.5D: up the screen is away from the camera, whichever way that is on the ground
	if mv.length() < 0.001 and mode == "walk" and _walk_held() and not UiSettings.touch():
		mv = _mouse_walk()   # holding the walk button walks toward the cursor
	if running and sb.sneaking and mode == "walk" and (step_for(mv) != Vector2i.ZERO or not sb.route.is_empty()):
		last_line = GameSneak.ran(sb)
	_walk_wait -= delta
	var stepped := false
	if step_for(mv) != Vector2i.ZERO:
		_use_when_there = false
		_chop_when_there = GameWorldGen.NOWHERE
		sb.cancel_walk()   # any key or stick ends a walk, whole (GameTravel's legs too)
		if mode == "build":
			facing_dir = step_for(mv)   # in build mode the stick aims the piece; the heir stays where they are
		elif _walk_wait <= 0.0:
			facing_dir = step_for(mv)
			sb.move(facing_dir.x, facing_dir.y)
			_walk_wait = Glide.step_seconds(running) * GameRoads.pace_for(sb) * sb.step_pace()   # snow slows the walk a little
			stepped = true
	elif mode == "walk" and not sb.route.is_empty() and _walk_wait <= 0.0 and not GameUnderHeat.holds(sb):
		sb.walk_one()
		_walk_wait = Glide.step_seconds(running) * GameRoads.pace_for(sb) * sb.step_pace()
		stepped = true
		if _use_when_there and sb.route.is_empty():   # a double click out of reach: they have arrived, so use it
			_use_when_there = false
			_use()
		if not GameWorldGen.is_nowhere(_chop_when_there) and sb.route.is_empty():   # beside the tree now: fell it
			var at := _chop_when_there
			_chop_when_there = GameWorldGen.NOWHERE
			_chop(at)
	elif _use_when_there and sb.route.is_empty():
		_use_when_there = false
	elif not GameWorldGen.is_nowhere(_chop_when_there) and sb.route.is_empty():
		_chop_when_there = GameWorldGen.NOWHERE
	if stepped:
		cam = Vector2.ZERO   # a step drops the look offset; the camera follows the heir on its own
	_greet_wait -= delta
	if (sb.space == "world" or not _bubble_pos.is_empty()) and mode == "walk" and (stepped or _greet_wait <= 0.0):   # (indoors only a keeper with a quest does)
		_greet_wait = 1.0
		var g := sb.greeting()   # someone in the town may call out (never in a fight or with a panel open: both return above)
		if not g.is_empty():
			_say(str(g["who"]["id"]), str(g["text"]), str(g.get("key", "")), int(g.get("at", -1)))
			last_line = str(g["line"])
		elif sb.space == "world":
			var rm := sb.rival_meeting()   # or a rival house crosses the heir's path in the town
			if not rm.is_empty():
				last_line = str(rm["line"])
			else:
				var word := sb.festival_news()   # or word comes of a festival near here
				if word != "":
					last_line = word
	if not sb.dirty.is_empty():
		for c in sb.dirty:
			_refresh_cell(int(c.x), int(c.y))   # a node gathered, a shaft dug: its tile looks different
		sb.dirty.clear()
	if sb.arrived != "":
		last_line = str(sb.log[sb.log.size() - 1]["text"])   # walked into a place: say so
		if GameTravel.is_town(sb.arrived):
			_save()   # every town visit is saved (no dice; the same write as the timed save)
		sb.arrived = ""
	_tick_wait -= delta
	while _tick_wait <= 0.0:
		sb.step(1)
		_tick_wait += float(GameSandbox.setting("tick_seconds"))
	for s in GameTownAlarm.take_shouts(app.dynasty):
		_say(str(s["id"]), str(s["text"]))   # a guard calls the others, or somebody cries out
	_hear_bell(GameTownAlarm.take_bell(app.dynasty))
	_hear_beast(GameBeastLife.take_cry(sb))
	_drop_news()
	if RaidArt.ask(self, sb, _raid_answered):
		return   # the raiders and the guards have met: the raid's event opens over the map
	var lines := sb.feed_clock(delta)   # the years of a step walked on the open world are paid by distance (GameSandbox.move); the day runs on
	for e in lines:
		last_line = str(e.get("text", e)) if e is Dictionary else str(e)
	_save_wait -= delta
	if _save_wait <= 0.0:
		_save()
		_save_wait = float(setting("save_seconds"))
	if inp["cancel"] and Engine.get_process_frames() != pause_closed_frame:
		_open_menu()
		return
	if inp["interact"]:
		_use()
	if inp["climb_up"]:
		_climb(-1)
	if inp["climb_down"] and Engine.get_process_frames() - _stick_click > 1:
		_climb(1)
	if inp["dig"]:
		_dig()
	if inp["build"]:
		_build()
	_glide_frame(delta)
	_refresh_status(true, stepped)
	_update_camera(delta, stepped)
	_sync_tiles()
	_frame_from = 0
	if sb.space == "world" and not in_3d():   # (the 2.5D view asks as it lists its figures)
		_warm_trips(Vector2(sb.heir) + cam, (Vector2(size.x, size.y - BAR) / (2.0 * _cell()) + Vector2(3, 3)).length())
	SpriteArt.begin_batch()
	_hover_raider()
	_warm_frames()   # a creature that has just come into the world: its frames are made before the draw, never in it
	SpriteArt.end_batch()
	overlay.queue_redraw()
	glow_layer.queue_redraw()
	sky_layer.queue_redraw()
	queue_redraw()


## The raid's event was answered or closed over the map: it is kept, and the map goes on from there.
func _raid_answered() -> void:
	_save()
	_refresh_status()


## A town's alarm bell, fainter the further off it is rung.
func _hear_bell(b: Dictionary) -> void:
	if b.is_empty() or not "sound" in app or app.sound == null or not app.sound.has_method("fx"):
		return
	var w: Dictionary = SoundScape.data()["world"]
	var far := Vector2(float(b["x"]), float(b["z"])).distance_to(sb.heir_point()) / float(GameTownAlarm.data()["view_tiles"])
	app.sound.fx(str(w["bell"]), 1.0, float(w["bell_far_db"]) * clampf(far, 0.0, 1.0))


## A creature struck by another in a brawl of their own (GameBeastLife), fainter the further off.
func _hear_beast(b: Dictionary) -> void:
	if b.is_empty() or not "sound" in app or app.sound == null or not app.sound.has_method("fx"):
		return
	var far := Vector2(float(b["x"]), float(b["z"])).distance_to(sb.heir_point()) / float(GameSandbox.setting("radius"))
	app.sound.fx(app.sound.creature_cue(str(b["id"])), 0.7 if bool(b["dying"]) else 1.0, float(SoundScape.data()["world"]["bell_far_db"]) * clampf(far, 0.0, 1.0))


## What the ground's loot just told (GameDrops via the sandbox): each line is a toast, and a pickup the soundscape does not hear
## by itself (it hears gold and the pack growing) gets the pickup cue.
func _drop_news() -> void:
	if sb.drop_news.is_empty():
		return
	for n in sb.drop_news:
		last_line = str(n["text"])
		if str(n["kind"]) in ["potion", "material", "essence", "egg"] and "sound" in app and app.sound != null and app.sound.has_method("cue"):
			app.sound.cue("pickup")
	sb.drop_news.clear()


## Moves the look of the walk on by `delta`: the heir's drawn place (the view follows it), the mark of a click, and a new place's
## figures start where they stand.
func _glide_frame(delta: float) -> void:
	var place := "%s|%d" % [sb.space, sb.storey()]
	if place != _glide_place:
		_glide_place = place
		glide.clear()
	glide.advance(delta)
	heir_off = glide.at("heir", Vector2(sb.heir), "heir") - Vector2(sb.heir)
	move_marker.update(sb.route.back() if not sb.route.is_empty() else null, sb.heir, sb.walk_goal != GameTravel.NONE, delta)


## A footstep of the glide, with the ground under it, for whoever listens to `footstep`.
func _on_footstep(key: String, kind: String, foot: int, tile: Vector2i, speed: float, near: float) -> void:
	footstep.emit(key, kind, _ground_at(tile), foot, speed, near)


## The kind of ground under a tile: the open world's own kind, or "floor" indoors and "dungeon" below.
func _ground_at(t: Vector2i) -> String:
	if GameDungeons.is_dungeon(sb.space) or GameUnderworld.here(sb):
		return "dungeon"
	if sb.space != "world" or sb.storey() > 0:
		return "floor"
	var d: GameDynasty = app.dynasty
	return TileView.kind_for(GameRelief.drawn(d.seed_value, t.x, t.y, GameWorldGen.tile(d, t.x, t.y)), GameBuild.kind_at(d, t.x, GameBuild.SURFACE, t.y))


## Where `key` is drawn, in tiles, given where it is.
func _gpos(key: String, kind: String, x: float, z: float) -> Vector2:
	return glide.at(key, Vector2(x, z), kind)


## How far (in pixels) `key` is lifted by its stride.
## The mount the heir rides here, as the screen draws it: {species, tex, w, h (tiles), seat, fly} or {} on foot (indoors and upstairs
## the heir is drawn on foot; in the underworld, on a mount that comes along).
func _riding() -> Dictionary:
	if sb != null and GameUnderworld.here(sb):
		return _ride_look(GameMount.riding(sb))
	if sb == null or sb.space != "world" or sb.storey() > 0:
		return {}
	var boat := BoatArt.under_heir(app.dynasty)   # aboard the family's boat: she is drawn under the heir, as a mount is
	if not boat.is_empty():
		return boat
	return _ride_look(GameMount.mounted(app.dynasty))


## Those who ride in the family's boat with the heir on a seat (GameBoat.muster; the rest are below, out of sight), as both views draw them
## beside the heir: [{key, tex, w, h (tiles), dx (tiles from the heir), flip, scale (the 2.5D view's scale for them)}]. She turns with the heir, and
## the seats with her.
func _crew() -> Array:
	var out: Array = []
	if not GameBoat.aboard(app.dynasty):
		return out
	var way := -1.0 if _face_x() >= 0 else 1.0   # (her bow is drawn to the left)
	for a in sb.followers() + sb.companions:   # (the creatures behind the people)
		if int(a.get("aboard", -1)) < 0:
			continue
		var kept: bool = a.has("species")   # (a kept creature or a raised dead)
		var tex: Texture2D = _kept_tex(a) if kept else _party_figure(str(a["id"]))
		if tex == null:
			continue
		var w := minf(float(tex.get_width()) * float(setting("creature_pixel")) / 16.0, float(GameBoat.setting("seat_tiles")))   # (lying down between the seats)
		var h := w * float(tex.get_height()) / float(tex.get_width())
		if not kept:
			h = float(setting("figure_tiles")) * _party_scale(str(a["id"]))
			w = h * float(tex.get_width()) / float(tex.get_height())
		out.append({"key": _kept_key(a) if kept else ("p%s" % a["id"]), "tex": tex, "w": w, "h": h, "dx": (float(a["x"]) - sb.heir_point().x) * way,
			"flip": (_face_x() >= 0) == kept, "scale": "creature_scale" if kept else "person_scale"})
	return out


## The look of a companion's mount, or {} (none, or not on the open world's ground floor nor one that comes into the underworld).
func _riding_of(cid: String) -> Dictionary:
	if sb != null and GameUnderworld.here(sb):
		var e := GameMount.ridden_by(app.dynasty, cid)
		return _ride_look(e) if GameUnderMount.comes(str(e.get("species", ""))) else {}
	if sb == null or sb.space != "world" or sb.storey() > 0:
		return {}
	return _ride_look(GameMount.ridden_by(app.dynasty, cid))


## How a ridden creature is drawn: {species, tex, w, h, seat, fly}, or {} for none.
func _ride_look(e: Dictionary) -> Dictionary:
	if e.is_empty():
		return {}
	var sp := str(e["species"])
	var tex: Texture2D = SpriteArt.creature(sp)
	if tex == null:
		return {}
	var lk: Dictionary = GameMount.data()["look"]
	var w := minf(tex.get_width() * float(setting("creature_pixel")) / 16.0, float(setting("creature_max_tiles"))) * float(lk["scale"])
	var h := w * float(tex.get_height()) / float(tex.get_width())
	return {"species": sp, "tex": tex, "w": w, "h": h, "seat": h * float(lk["seat"]), "fly": float(lk["fly_lift"]) if GameMount.flies(sp) else 0.0}


func _lift(key: String, cell: float) -> float:
	return glide.lift(key) * cell


func _gui_input(event: InputEvent) -> void:
	var area_size := Vector2(size.x, size.y - BAR)
	if event is InputEventMouseMotion:
		_pointer = (event as InputEventMouseMotion).position
	fingers.home = TouchControls.home_for(area_size) if UiSettings.touch() else Vector2.INF   # a phone layout has its stick at rest where the thumb is
	if event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		fingers.touch(st.index, st.position - Vector2(0, BAR), st.pressed, area_size)
		queue_redraw()
		return
	if event is InputEventScreenDrag:
		var sd := event as InputEventScreenDrag
		fingers.drag(sd.index, sd.position - Vector2(0, BAR))
		zoom = fingers.pinch(zoom)
		if fingers.pinching():
			camera.zoom_goal = -1.0   # the fingers set the zoom; no easing fights them
		queue_redraw()
		return
	if event is InputEventMouseButton and not UiSettings.touch():
		var e := event as InputEventMouseButton
		var area := Vector2(size.x, size.y - BAR)
		if e.button_index == WorldInput.mouse_button("select"):
			if e.pressed:
				_press = e.position
				_press_ms = Time.get_ticks_msec()
				_double = e.double_click
			elif WorldInput.is_tap(_press, e.position, float(Time.get_ticks_msec() - _press_ms) / 1000.0):
				if _double:
					_double_click(e.position - Vector2(0, BAR), area)
				else:
					_tap(e.position - Vector2(0, BAR), area)
		elif e.button_index == WorldInput.mouse_button("walk"):
			if e.pressed:
				_walk_press = e.position
				_walk_press_ms = Time.get_ticks_msec()
			else:
				# a quick click of the walk button on a thing opens what can be done with it (a held one has walked)
				var quick := WorldInput.is_tap(_walk_press, e.position, float(Time.get_ticks_msec() - _walk_press_ms) / 1000.0)
				_walk_press_ms = 0
				if quick:
					_thing_menu(e.position - Vector2(0, BAR), area, e.global_position)
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		var t := event as InputEventMouseButton   # touch emulated as a mouse: a tap, as before
		var tarea := Vector2(size.x, size.y - BAR)
		if t.pressed:
			_press = t.position
			_press_ms = Time.get_ticks_msec()
			_double = false
		elif WorldInput.is_tap(_press, t.position, float(Time.get_ticks_msec() - _press_ms) / 1000.0):
			_tap(t.position - Vector2(0, BAR), tarea)


## The buttons a tutorial tip may ring: the bar's slots, or its text buttons on a touch screen, and the thumb's big ones.
func tip_targets() -> Array:
	var out: Array = slots.values()
	if _bar != null and slots.is_empty():
		out.append_array(_bar.get_children().filter(func(c): return c is Button))
	if actions != null:
		out.append_array(actions.find_children("*", "Button", true, false))
	return out


## A text button over the world as a parchment key of the skin (what is no button, and without the skin all, stays as it is).
func _key(b: Node) -> void:
	if skinned and b is Button:
		b.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST if UiSkin.whole_pixels() else CanvasItem.TEXTURE_FILTER_LINEAR
		UiSkin.dress_button(b, "parch")


## What the toasts keep clear of on a small screen (Toast._place), as rects of this screen: the tutorial's tip (no area for none), the
## thumb's buttons, and the heir in the middle of the map (the choice ring up as well). {} where they lie over something else (a fight, a panel).
func toast_clear() -> Dictionary:
	if _fight != null or (_modal_open() and _radial == null):
		return {}
	var tip := get_node_or_null("TutorialTip") as Control
	var at := Vector2(size.x * 0.5, BAR + (size.y - BAR) * 0.5)
	return {
		"tip": tip.get_rect() if tip != null and tip.visible else Rect2(),
		"buttons": [actions, turn_button, sneak_button].filter(func(c): return c != null and c.visible).map(func(c): return (c as Control).get_rect()),
		"heir": Rect2(at - Vector2(28.0, 40.0), Vector2(56.0, 60.0)),
	}


## The text buttons of the bar, as a touch screen has them.
func _old_buttons(bar: HBoxContainer) -> void:
	bar.add_child(Kit.button("Menu", func(): _open_menu(), Vector2(88, BAR - 12)))
	bar.add_child(Kit.button("Dig", func(): _dig(), Vector2(72, BAR - 12)))
	bar.add_child(Kit.button("Forage", func(): _forage(), Vector2(88, BAR - 12)))
	bar.add_child(Kit.button("Chop", func(): _chop(), Vector2(72, BAR - 12)))
	bar.add_child(Kit.button("Build", func(): _set_mode("walk" if mode == "build" else "build"), Vector2(88, BAR - 12)))
	bar.add_child(Kit.button("Orders", func(): quick.open("orders"), Vector2(96, BAR - 12)))
	bar.add_child(Kit.button("Map", func(): _open_world_map(), Vector2(64, BAR - 12)))
	bar.add_child(Kit.button("Use", func(): _use(), Vector2(64, BAR - 12)))
	cast_button = Kit.button("Cast", func(): _open_cast(), Vector2(64, BAR - 12))
	cast_button.visible = false
	bar.add_child(cast_button)
	bar.add_child(Kit.button("Up", func(): _climb(-1), Vector2(64, BAR - 12)))
	bar.add_child(Kit.button("Down", func(): _climb(1), Vector2(72, BAR - 12)))
	smoke_button = Kit.button("Smoke", func(): _use_smoke(), Vector2(84, BAR - 12))
	bar.add_child(smoke_button)


## The action bar on a desktop window with a mouse: the Menu and the map, then eight numbered slots (data/ui/actionbar.json).
func _make_slots(bar: HBoxContainer) -> void:
	slots.clear()
	slot_ids.clear()
	for def in ActionSlot.data()["extras"]:
		var xid := str(def["id"])
		var extra: Control = ActionSlot.make(def, "", func(): _slot_do(xid), skinned)
		slots[xid] = extra
		bar.add_child(extra)
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(12, 0)
	bar.add_child(gap)
	var n := 0
	for def in ActionSlot.data()["slots"]:
		n += 1
		var sid := str(def["id"])
		var slot: Control = ActionSlot.make(def, str(n), func(): _slot_do(sid), skinned)
		slots[sid] = slot
		slot_ids.append(sid)
		bar.add_child(slot)


## What a slot does, from its click or its number key.
func _slot_do(id: String) -> void:
	LessonOffer.offer(self, "action_bar")   # the first slot used: the council offers the keys
	if mode == "build" and id not in ["build", "menu", "map"]:
		return   # the build bar has the controls while building
	match id:
		"menu":
			_open_menu()
		"map":
			_toggle_panel("map")
		"use":
			_use()
		"dig":
			_dig()
		"forage":
			_forage()
		"chop":
			_chop()
		"build":
			_set_mode("walk" if mode == "build" else "build")
			if mode == "build":
				LessonOffer.offer(self, "build")
		"cast":
			if _can_cast():
				_open_cast()
			else:
				last_line = ActionSlot.text("cast_none")
		"orders":
			_toggle_orders()
		"up":
			_climb(-1)
		"down":
			_climb(1)
		"smoke":
			_use_smoke()
	_refresh_slots()


## The data's entry for a numbered slot.
func _slot_def(id: String) -> Dictionary:
	for def in ActionSlot.data()["slots"]:
		if str(def["id"]) == id:
			return def
	return {}


## Breaks a smoke pot where the heir stands (GameSandbox.use_smoke): from the ninth slot, the touch bar's Smoke button and the pack.
func _use_smoke() -> Dictionary:
	var r: Dictionary = sb.use_smoke()
	last_line = str(r["text"])
	_refresh_status()
	return r


## Reads a surveyor's chart where the heir stands (GameSandbox.use_chart): from the pack's Use or a double click on it.
func _use_chart() -> String:
	var r: Dictionary = sb.use_chart()
	last_line = str(r["text"])
	_refresh_status()
	return last_line


## Pitches a camp where the heir stands, or strikes the one there (GameCamp.toggle): the Camp key, the pack's Use on the tent and the heir's menu.
func _camp() -> Dictionary:
	var r: Dictionary = GameCamp.toggle(sb)
	last_line = str(r["text"])
	_refresh_status()
	queue_redraw()
	return r


## The heir keeps low, or stands up again (GameSneak.toggle): the Sneak key, a click of the pad's left stick, the touch button.
func _sneak() -> void:
	last_line = str(GameSneak.toggle(sb)["text"])
	_refresh_status()


func _can_cast() -> bool:
	return GameFieldSpells.any(app.dynasty)


## Dims the slots that do not apply and lights the ones whose mode is on.
func _refresh_slots() -> void:
	if slots.is_empty():
		return
	if slots.has("cast"):
		slots["cast"].set_state(not _can_cast(), false)
	if slots.has("smoke"):   # dimmed when the heir has none; the tooltip counts them
		var pots := GameSmoke.count(app.dynasty.heir)
		slots["smoke"].set_state(pots <= 0, GameSmoke.active(app.dynasty))
		slots["smoke"].set_count(_slot_def("smoke"), str(slot_ids.find("smoke") + 1), pots)
	if slots.has("build"):
		slots["build"].set_state(false, mode == "build")
	if slots.has("orders") and orders_panel != null:
		slots["orders"].set_state(false, orders_panel.visible)


## Whether the walk button has been down long enough to walk: a quick click is for the menu of a thing, so it does not take a step.
func _walk_held() -> bool:
	return _walk_press_ms > 0 and Input.is_mouse_button_pressed(WorldInput.mouse_button("walk")) \
		and float(Time.get_ticks_msec() - _walk_press_ms) / 1000.0 >= WorldInput.setting("walk_hold_seconds")


## The popup of what can be done with the thing under a click of the walk button (GameSandbox.thing_actions): over bare ground
## nothing opens. Choosing walks there, goes and uses it, or opens the heir's character or pack, or gives a companion an order.
func _thing_menu(p: Vector2, area: Vector2, at: Vector2) -> void:
	if p.y < 0.0 or p.y > area.y or mode != "walk" or _modal_open():
		return
	var point := _point_at(p, area)
	var named := sb.name_at(point.x, point.y)
	var person := _runner_at(p, area)
	if not person.is_empty():
		named = _named_runner(person)
		point = _runner_point(person)
	var raider := _raider_at(p, area)
	if not raider.is_empty():
		named = GameHomeGuard.named(sb, raider)
		point = _raider_point(raider)
	if selected_companion != "" and _send_selected(named, point):
		return
	var acts := sb.thing_actions(named)
	if acts.is_empty():
		return
	var tile := _tile_under(p, area) if person.is_empty() else Vector2i(floori(float(person["x"])), floori(float(person["z"])))
	var menu := PopupMenu.new()
	menu.set_meta("modal", true)
	if skinned:
		UiSkin.dress_popup(menu)
	menu.add_item(str(named["name"]), 1000)
	menu.set_item_disabled(0, true)
	menu.add_separator()
	for i in acts.size():
		menu.add_item(str(acts[i]["label"]), i)
	menu.id_pressed.connect(func(i: int):
		if i < acts.size():
			_thing_act.call_deferred(named, str(acts[i]["id"]), tile))
	menu.popup_hide.connect(func(): menu.queue_free.call_deferred())
	add_child(menu)
	menu.popup(Rect2i(Vector2i(at), Vector2i.ZERO))


## Does one choice of the thing menu.
func _thing_act(named: Dictionary, action: String, tile: Vector2i) -> void:
	match action:
		"character":
			_open_figure()
		"pack":
			_open_pack("")
		"cast":
			_open_cast()
		"camp", "rest", "cook", "strike":
			last_line = str(GameCamp.act(sb, action)["text"])
		"tame":   # beside it: a try with a bait; further off, walk up to it first
			if GameMount.tame_why(sb, str(named.get("id", ""))) == GameMount.text("tame_far", {"species": GameMount._species_name(str(named.get("id", "")))}):
				var planned := sb.set_route(tile)
				last_line = GameMount.text("tame_far", {"species": GameMount._species_name(str(named.get("id", "")))}) if planned["ok"] else str(planned["why"])
				cam = Vector2.ZERO
			else:
				last_line = str(sb.tame(str(named.get("id", "")))["text"])
		"dismount":
			last_line = str(sb.dismount()["text"])
		"attack":
			_attack(named)
		"stand":
			_stand_with_guards()
		"chop":
			_chop_tree(named, tile)
		"fish":
			if GameFishing.spot(app.dynasty, sb.heir.x, sb.heir.y).is_empty():
				last_line = GameFishing.text("walk_bank")   # a click on far water: nothing to cast into from here
			else:
				_fish()
		"walk", "talk", "use":
			var planned := sb.set_route(tile)
			if planned["ok"]:
				_use_when_there = action != "walk"
				_walk_wait = 0.0
				last_line = str(named["name"])
			else:
				last_line = str(planned["why"])
			cam = Vector2.ZERO
		_:
			var r := sb.give_order(named, action)
			last_line = str(r["text"])
	_refresh_status()
	queue_redraw()


## The direction toward the cursor from the heir while the right button is held (a unit vector; zero close to the heir).
func _mouse_walk() -> Vector2:
	var area := Vector2(size.x, size.y - BAR)
	if in_3d():   # 2.5D: toward the ground under the cursor, from where the heir is drawn
		var off: Vector2 = view3d.pick_point(get_local_mouse_position() - Vector2(0, BAR)) - (Vector2(sb.heir) + heir_off + Vector2(0.5, 0.5))
		return Vector2.ZERO if off.length() < float(setting("walk_deadzone_cells")) else off.normalized()
	return walk_toward(get_local_mouse_position() - Vector2(0, BAR), area, cam, _cell(), float(setting("walk_deadzone_cells")))


## The direction from the heir to a point of the map area (the heir is at its centre, less the camera's shift): a unit vector, or zero
## within `dead` cells of the heir.
static func walk_toward(p: Vector2, area: Vector2, cam_tiles: Vector2, cell: float, dead: float) -> Vector2:
	var off := p - area * 0.5 + cam_tiles * -cell
	if off.length() < dead * cell:
		return Vector2.ZERO
	return off.normalized()


## The point of the open world under a screen position, in tiles (fractions kept). In 2.5D it is where the camera's ray through the point
## meets the ground (or the feet of the figure drawn there): World3DView.pick_point.
func _point_at(p: Vector2, area: Vector2) -> Vector2:
	if in_3d():
		return view3d.pick_point(p)
	return Vector2(sb.heir) + cam + (p - area * 0.5) / _cell()


## The tile under a point of the map area: `tile_at` from above, the tile of `_point_at` in 2.5D.
func _tile_under(p: Vector2, area: Vector2) -> Vector2i:
	if in_3d():
		var pt := _point_at(p, area)
		return Vector2i(floori(pt.x), floori(pt.y))
	return tile_at(p, area, sb.heir, cam, _cell())


## Whether the open world is drawn in 2.5D now: the setting is on and the view is up (the open world's ground floor, walking).
func in_3d() -> bool:
	return view3d != null and view3d.visible


## Whether the 2.5D view should show: the setting, in the open world (on the ground or a storey, walking or building), in an interior,
## a realm's arrival ground (batch 3, drawn as rooms), a dungeon (its theme, things and dark: world3d_dungeon.gd) and a mine or cave
## (rock blocks, floors and the lamp's dark: world3d_mine.gd).
func wants_3d() -> bool:
	return GraphicsSettings.world_view() == "25d" and sb != null


## Redraws a tile whose look changed, in whichever view is kept.
func _refresh_cell(x: int, z: int) -> void:
	if GameUnderworld.here(sb):
		under_flat.redraw(Vector2i(x, z))
		if view3d != null and view3d.room != null and view3d.room.has_method("redraw"):
			view3d.room.redraw(Vector2i(x, z))
		return
	tile_view.refresh_cell(x, z)
	if view3d != null:
		view3d.refresh_cell(x, z)


## A double click, with a mouse: use what is clicked. Beside the heir (or on them), Use at once; further off, walk there and use it
## when they arrive. Nothing is used on bare ground, where it only walks.
func _double_click(p: Vector2, area: Vector2) -> void:
	if p.y < 0.0 or p.y > area.y or mode != "walk":
		return
	var tile := _tile_under(p, area)
	var named := sb.name_at(_point_at(p, area).x, _point_at(p, area).y)
	var person := _runner_at(p, area)
	if not person.is_empty():
		named = _named_runner(person)
		tile = Vector2i(floori(float(person["x"])), floori(float(person["z"])))
	var raider := _raider_at(p, area)
	if not raider.is_empty():
		named = GameHomeGuard.named(sb, raider)
	if GameAttack.can(named):   # a creature or a raider: set on it, going after it first when it is out of reach
		_attack(named)
		return
	if named.is_empty():
		_tap(p, area)   # bare ground: a double click only walks there, like a click
		return
	if named["kind"] == "heir":
		_open_figure()   # a double click on yourself opens your character: the figure and what is worn
		return
	if named["kind"] == "tree":
		_chop_tree(named, Vector2i(floori(_point_at(p, area).x), floori(_point_at(p, area).y)))   # a double click on a tree fells it
		return
	if absi(tile.x - sb.heir.x) <= 1 and absi(tile.y - sb.heir.y) <= 1:
		_use()
		return
	var planned := sb.set_route(tile)
	if planned["ok"]:
		_use_when_there = true
		_walk_wait = 0.0
		last_line = str(named["name"])
	else:
		last_line = str(planned["why"])
	cam = Vector2.ZERO
	queue_redraw()


## The raider (GameHomeGuard.figures) whose picture is under a point of the map area, {} with none. In 2.5D the figure nearest the camera
## there is asked (World3DView.pick_figure, whichever way the view is turned); from above it is the box `_paint_standing` draws it in, the
## nearest the front first, unless somebody else is drawn in front of it there.
func _raider_at(p: Vector2, area: Vector2) -> Dictionary:
	if sb.standoff.is_empty() or p.y < 0.0 or p.y > area.y:
		return {}
	var best := {}
	if in_3d():
		var key := view3d.pick_figure(p)
		for a in GameHomeGuard.raiders(sb):
			if key == "c%s" % a["uid"]:
				best = a
		return best
	var cell := _cell()
	for a in GameHomeGuard.raiders(sb):
		if tile_view.covered(floori(float(a["x"])), floori(float(a["z"]))):
			continue
		var tex: Texture2D = SpriteArt.creature(str(a["id"]))
		var w := minf(tex.get_width() * float(setting("creature_pixel")) / 16.0, float(setting("creature_max_tiles"))) if tex != null else 0.6
		var h := w * float(tex.get_height()) / float(tex.get_width()) if tex != null else 0.6
		var feet := (_raider_point(a) - Vector2(sb.heir) - cam) * cell + area * 0.5 + Vector2(0.0, cell * 0.3)
		if Rect2(feet - Vector2(w * 0.5, h) * cell, Vector2(w, h) * cell).has_point(p) and (best.is_empty() or float(a["z"]) >= float(best["z"])):
			best = a
	if not best.is_empty():
		var pt := _point_at(p, area)
		var other := sb.name_at(pt.x, pt.y)
		if str(other.get("kind", "")) in ["heir", "companion"] and pt.y > float(best["z"]):
			return {}
	return best


## One of a town's people off their usual course (GameTownAlarm: a guard out after a creature, somebody running indoors) whose picture is under
## a point of the map area, {} with none: they move fast enough to be drawn some way behind where they are, so they are looked for where they
## are drawn, in either view and whichever way it is turned.
func _runner_at(p: Vector2, area: Vector2) -> Dictionary:
	if not GameTownAlarm.stirred(app.dynasty) or p.y < 0.0 or p.y > area.y or sb.space != "world" or sb.storey() > 0:
		return {}
	var key := view3d.pick_figure(p) if in_3d() else ""
	var cell := _cell()
	var best := {}
	for w in GameTownAlarm.runners(app.dynasty):
		if in_3d():
			if key == "v%s" % w["id"]:
				return w
			continue
		var tex := _villager_tex(w)
		if tex == null:
			continue
		var box := _figure_size(tex, cell) * float(w["scale"])
		var feet := (_runner_point(w) - Vector2(sb.heir) - cam) * cell + area * 0.5 + Vector2(0.0, cell * 0.3)
		if Rect2(feet - Vector2(box.x * 0.5, box.y), box).has_point(p) and (best.is_empty() or float(w["z"]) >= float(best["z"])):
			best = w
	return best


func _runner_point(w: Dictionary) -> Vector2:
	return _gpos("v%s" % w["id"], "villager", float(w["x"]), float(w["z"]))


## A runner as GameSandbox.name_at names a person.
func _named_runner(w: Dictionary) -> Dictionary:
	return {"kind": "person", "name": str(w["job"]), "id": ""}


## Where a raider is drawn, in tiles (it glides from tile to tile).
func _raider_point(a: Dictionary) -> Vector2:
	return _gpos("c%s" % a["uid"], "creature", float(a["x"]), float(a["z"]))


## Names a raider over its head, with its level, and says in the status line who they are and what can be done.
func _name_raider(a: Dictionary) -> void:
	_name_tag = {"text": _named_text(GameHomeGuard.named(sb, a)), "point": _raider_point(a), "raider": str(a["uid"]), "until": Time.get_ticks_msec() + int(float(setting("name_seconds")) * 1000.0)}
	last_line = GameHomeGuard.about(sb)
	_refresh_status()
	queue_redraw()


## Walks the heir up beside the guard nearest them, out to meet the raiders.
func _stand_with_guards() -> void:
	var at := GameHomeGuard.nearest_guard(sb)
	last_line = GameHomeGuard.about(sb)
	if not GameWorldGen.is_nowhere(at) and maxi(absi(at.x - sb.heir.x), absi(at.y - sb.heir.y)) > 1:
		var planned := sb.route_beside(at)
		if planned["ok"]:
			_walk_wait = 0.0
		else:
			last_line = str(planned["why"])
	cam = Vector2.ZERO
	_refresh_status()
	queue_redraw()


## Sets on a creature or a raider (GameAttack), or goes after it; the line says which, or why not.
func _attack(named: Dictionary) -> void:
	_use_when_there = false
	_chop_when_there = GameWorldGen.NOWHERE
	last_line = str(sb.attack(named)["text"])
	_walk_wait = 0.0
	cam = Vector2.ZERO
	_refresh_status()
	queue_redraw()


## The raider under the mouse while there are any (never on a touch screen, or with something over the map there).
func _hover_raider() -> void:
	_hover = {}
	if sb.standoff.is_empty() or UiSettings.touch() or mode != "walk":
		return
	var over := get_viewport().gui_get_hovered_control()
	if over == self or over == overlay or over == map:
		_hover = _raider_at(_pointer - Vector2(0, BAR), Vector2(size.x, size.y - BAR))


## The name over the raider under the pointer, and a named one's tag kept over them as they come on. `at` gives the screen point a tile's point is named at.
func _paint_raider_name(c: Control, at: Callable) -> void:
	if _name_tag.has("raider"):
		for a in GameHomeGuard.raiders(sb):
			if str(a["uid"]) == str(_name_tag["raider"]):
				_name_tag["point"] = _raider_point(a)
	if not _hover.is_empty() and str(_name_tag.get("raider", "")) != str(_hover["uid"]):
		_paint_tag_at(c, at.call(_raider_point(_hover)), _named_text(GameHomeGuard.named(sb, _hover)))


func _tap(p: Vector2, area: Vector2) -> void:
	if p.y < 0.0 or p.y > area.y:
		return
	_use_when_there = false
	var tile := _tile_under(p, area)
	var raider := _raider_at(p, area) if mode == "walk" else {}
	if not raider.is_empty():   # one of those come to raid: who they are, and in a line what the heir can do about them
		_name_raider(raider)
		if not UiSettings.touch():
			return
		_attack(GameHomeGuard.named(sb, raider))   # (a tap on a raider or a creature is an attack)
		return
	elif mode == "walk" and UiSettings.touch() and GameAttack.can(sb.name_at(_point_at(p, area).x, _point_at(p, area).y)):
		_attack(sb.name_at(_point_at(p, area).x, _point_at(p, area).y))
		return
	elif mode == "walk" and not UiSettings.touch():   # with a mouse, a click on a thing names it, over it, and goes no further
		var point := _point_at(p, area)
		var named := sb.name_at(point.x, point.y)
		var person := _runner_at(p, area)
		if not person.is_empty():
			named = _named_runner(person)
			point = _runner_point(person)
		if not named.is_empty():
			var hint := "  (%s)" % str(GameSandbox.data()["text"]["attack_hint"]) if GameAttack.can(named) and str(named["kind"]) != "raider" else ""
			_name_tag = {"text": _named_text(named) + hint, "point": point, "until": Time.get_ticks_msec() + int(float(setting("name_seconds")) * 1000.0)}
			last_line = str(named["name"])
			if str(named["kind"]) == "companion":
				last_line = _select(str(named["id"]), str(named["name"]))
			_refresh_status()
			queue_redraw()
			return
	var dx := tile.x - sb.heir.x
	var dz := tile.y - sb.heir.y
	if mode == "build":
		if absi(dx) <= 1 and absi(dz) <= 1 and (dx != 0 or dz != 0):
			facing_dir = Vector2i(dx, dz)   # a tap beside the heir aims the piece there
		_refresh_status()
		queue_redraw()
		return
	if absi(dx) <= 1 and absi(dz) <= 1 and (dx != 0 or dz != 0):
		sb.cancel_walk()
		var r := sb.move(dx, dz)
		if not r["ok"]:
			last_line = str(r["why"])
	elif tile != sb.heir:
		var planned := sb.set_route(tile)
		if not planned["ok"]:
			last_line = str(planned["why"])
		else:
			_walk_wait = 0.0
	cam = Vector2.ZERO
	_refresh_status()
	queue_redraw()


## Shows a panel over the map as a pane (on a window wide enough for one, see PaneKit): marked so `Kit.overlay` builds it as a window,
## and a panel of the same kind that is already open is raised instead of opened twice.
func _add_pane(panel: Control, suffix: String = "") -> void:
	var key: String = panel.get_script().resource_path.get_file().get_basename() + suffix
	for c in get_children():
		if c.has_meta("pane") and str(c.get_meta("pane")) == key and not c.is_queued_for_deletion():
			c.move_to_front()
			panel.free()
			return
	panel.set_meta("pane", key)
	add_child(panel)


## A click on a companion chooses them, or lets them go if they are the one chosen. The line to say.
func _select(id: String, nm: String) -> String:
	if selected_companion == id:
		selected_companion = ""
		return str(GameSandbox.data()["text"]["deselected"]).format({"name": nm})
	selected_companion = id
	return str(GameSandbox.data()["text"]["selected"]).format({"name": nm})


## A quick click of the walk button with a companion chosen sends them, as in a strategy game: on bare ground they hold that place, on a
## creature they guard it, on the heir they come back to follow. Anything else is the popup as usual. True when it sent them.
func _send_selected(named: Dictionary, point: Vector2) -> bool:
	if not sb.d.party.has_member(selected_companion):
		selected_companion = ""
		return false
	var spot := Vector2(floorf(point.x) + 0.5, floorf(point.y) + 0.5)
	var r: Dictionary
	if named.is_empty():
		r = sb.send_order(selected_companion, "stay", spot.x, spot.y)
	elif str(named["kind"]) in ["creature", "raider"]:
		r = sb.send_order(selected_companion, "guard", float(point.x), float(point.y))
	elif str(named["kind"]) == "heir":
		r = sb.send_order(selected_companion, GameCompanions.FOLLOW, 0.0, 0.0)
	else:
		return false
	last_line = str(r["text"])
	if r["ok"]:
		_save()
	_refresh_orders()
	_refresh_status()
	return true


## An order key: the chosen companion, or everyone in the party when none is chosen, takes the order.
func _order_key(order: String) -> void:
	if not sb.d.party.has_member(selected_companion):
		selected_companion = ""
	var lines := sb.order_party(order, selected_companion)
	last_line = " ".join(lines) if not lines.is_empty() else str(GameSandbox.data()["text"]["nobody"])
	if not lines.is_empty():
		_save()
	_refresh_orders()
	_refresh_status()


## The first key a panel answers to, as "  (C)" for a menu label, or "" with none.
func _key_hint(id: String) -> String:
	var keys: Array = WorldInput.keys_of("world_panel_" + id)
	return "  (%s)" % str(keys[0]) if not keys.is_empty() else ""


## The panel keys and the panel ring. A key opens its panel and the same key closes it; the ring key (Tab) opens a ring of the panels round
## the mouse for as long as it is held. Read here, not in `_process`, so they work with a panel open, when the world waits; a key a text
## field has taken never arrives.
func _unhandled_input(event: InputEvent) -> void:
	var by_pad := event is InputEventJoypadButton   # the pad's Select works the ring too; every other panel key is a key
	if _fight != null or not (event is InputEventKey or by_pad) or (event is InputEventKey and (event as InputEventKey).echo):
		return
	if event.is_action_pressed("world_radial"):
		get_viewport().set_input_as_handled()
		if _radial != null:
			_radial_close("")   # the ring left up by a tap: the key again puts it away
		else:
			_radial_open(by_pad)
		return
	if event.is_action_released("world_radial"):
		_radial_release()
		return
	if by_pad and event.is_action_pressed("world_climb_down") and sb.space == "world" and sb.storey() == 0 and mode == "walk" and pad_free() and not _modal_open():
		get_viewport().set_input_as_handled()   # (nothing to climb down to out here: the left stick's click keeps the heir low)
		_stick_click = Engine.get_process_frames()
		_sneak()
	if by_pad or not event.is_pressed():
		return
	if event.is_action_pressed("world_sneak") and not _modal_open() and mode == "walk":
		get_viewport().set_input_as_handled()
		_sneak()
		return
	for a in TURNS:
		if event.is_action_pressed(a) and not _modal_open():
			get_viewport().set_input_as_handled()
			turn_view(int(TURNS[a]))
			return
	if event.is_action_pressed("world_camp") and not _modal_open():
		get_viewport().set_input_as_handled()
		_camp()
	if event.is_action_pressed("world_chop") and not _modal_open() and mode == "walk":
		get_viewport().set_input_as_handled()
		_chop()
		return
	if event.is_action_pressed("world_fish") and not _modal_open() and mode == "walk":
		get_viewport().set_input_as_handled()
		_fish()
		return
	if event.is_action_pressed("world_goal") and not _modal_open():
		get_viewport().set_input_as_handled()
		_cycle_goal()
		return
	if not _modal_open():
		for o in GameCompanions.ORDERS:
			if event.is_action_pressed("world_order_" + str(o)):
				get_viewport().set_input_as_handled()
				_order_key(str(o))
				return
		for i in slot_ids.size():
			if event.is_action_pressed("world_slot_%d" % (i + 1)):
				get_viewport().set_input_as_handled()
				_slot_do(str(slot_ids[i]))
				return
	for id in _panel_ids():
		if event.is_action_pressed("world_panel_" + id):
			get_viewport().set_input_as_handled()
			_toggle_panel(id)
			return


## The panels the keys and the ring open, in the ring's order.
func _panel_ids() -> Array:
	return RadialMenu.data()["items"].map(func(it): return str(it["id"])) + ["status", "nearby"]


## A panel's key (or its place in the ring): open it, or close it if it is up.
func _toggle_panel(id: String) -> void:
	match id:
		"character":
			_toggle_pane("figure_pane", func(): _open_figure())
		"pack":
			_toggle_pane("pack_pane", func(): _open_pack(""))
		"house":
			_toggle_pane("house_panel", func(): _open_popup(HousePanel))
		"bloodline":
			_toggle_pane("bloodline_panel", func(): _open_popup(load("res://ui/play/bloodline_panel.gd")))
		"chronicle":
			_toggle_pane("chronicle_panel", func(): _open_popup(Chronicle))
		"skills":
			_toggle_pane("skill_tree_panel", func(): _open_popup(SkillTreePanel))
		"gear":
			_toggle_pane("shop_panel", func(): _open_gear())
		"spells":
			_toggle_pane("spell_panel", _open_cast)
		"trials":
			_toggle_pane("trials_panel", func(): _open_trials())
		"kingdom":
			_toggle_pane("kingdom_panel", func(): _open_kingdom())
		"status":
			_toggle_hud(StatusPane)
		"nearby":
			_toggle_hud(MinimapPane)
		"journal":
			_toggle_hud(JournalPane)
		"map":
			for c in get_children():
				if c.get_script() == WorldMapPanel and not c.is_queued_for_deletion():
					c.queue_free()
					return
			_open_world_map()


## The goal key: the goal shown is set aside and the next shown (GoalView.cycle); a line says which.
func _cycle_goal() -> void:
	if not UiSettings.goal_on():
		last_line = GameGoal.text("off")
		return
	var g := GoalView.cycle(app.dynasty, sb)
	last_line = GameGoal.text("cycled", {"label": g["label"]}) if not g.is_empty() else GameGoal.text("none")


func _toggle_pane(key: String, opener: Callable) -> void:
	for c in get_children():
		if c.has_meta("pane") and str(c.get_meta("pane")) == key and not c.is_queued_for_deletion():
			PaneKit.close(c)
			return
	opener.call()


func _radial_open(by_pad: bool = false) -> void:
	if UiSettings.touch() or (by_pad and not pad_free()):
		return
	_radial = RadialMenu.make(size * 0.5 if by_pad else get_local_mouse_position(), size)
	_radial.by_pad = by_pad
	_radial.set_meta("modal", true)   # the world waits while the ring is up
	_radial.chosen.connect(_radial_close)
	_radial_down_ms = Time.get_ticks_msec()
	add_child(_radial)


## The ring key was let go: choose what the mouse is toward, or (a quick tap with nothing chosen) leave the ring up for a click.
func _radial_release() -> void:
	if _radial == null or _radial.sticky:
		return
	var held := float(Time.get_ticks_msec() - _radial_down_ms) / 1000.0
	if _radial.picked() != "" or held >= RadialMenu.setting("tap_seconds"):
		_radial_close(_radial.picked())
	else:
		_radial.sticky = true
		_radial.queue_redraw()


func _radial_close(id: String) -> void:
	if _radial == null:
		return
	var ring := _radial
	_radial = null
	ring.queue_free()
	if id != "":
		_open_from_ring.call_deferred(id, ring.by_pad)


## A panel chosen on the ring; when the pad chose it, the pad is handed to the panel (the focus goes into it, the world waits).
func _open_from_ring(id: String, by_pad: bool) -> void:
	_toggle_panel(id)
	var pad: Variant = app.get("pad")
	if by_pad and pad != null and not pad_free():
		pad.set_on(true)


## Whether the pad belongs to the world: nothing is over the map but, perhaps, the panel ring (which reads the pad itself) and the
## panes that only show something (status, journal, nearby map). PadFocus keeps the focus asleep and the hints to "world" then.
func pad_free() -> bool:
	if _fight != null:
		return false
	for c in get_children():
		if c.is_queued_for_deletion() or c == _radial:
			continue
		if c.has_meta("modal"):
			return false
	var top: Variant = app.call("_top_closable", self) if app.has_method("_top_closable") else null
	return top == null


## The battle screen over the map, or null: the pad is its while it is up (PadFocus).
func pad_fight() -> Control:
	return _fight


func pad_ring_up() -> bool:
	return _radial != null and _radial.by_pad


## The back button, Escape and the pad's B: put away the panel ring if it is up, else let the app close a panel or open the pause screen.
func back() -> bool:
	if _radial != null:
		_radial_close("")
		pause_closed_frame = Engine.get_process_frames()   # (the B that closed it does not open the pause screen too)
		return true
	return _fight != null and _fight.back()   # (a fight over the map takes back its own steps first)


## The workshop over the map, at the family's forge: while it is open the world waits and the keys do nothing here.
func _open_workshop(forge: String, stand_in: String = "") -> void:
	var panel: Control = CraftPanel.new()
	panel.dynasty = app.dynasty
	panel.on_change = func(): _refresh_status()
	panel.forge = forge
	_stand_in_for(panel, stand_in)
	_add_pane(panel)


## A panel of a far town's service runs as the authored town that town is a copy of, for as long as it is open (GameWorld.stand_in).
func _stand_in_for(panel: Control, stand_in: String) -> void:
	if stand_in == "":
		return
	var world: GameWorld = app.dynasty.world
	world.stand_in(stand_in, GameWorks.stock_place(sb.space), GameFarLife.town_of_space(sb.space))   # (a settlement of the house's keeps shelves of its own)
	panel.tree_exited.connect(func(): world.stand_out())


## A town's service over the map, from the person who runs it (GamePeople): shop (on its tab), tavern or notice board. The world
## waits while it is open.
func _open_service(kind: String, tab: String, stand_in: String = "") -> void:
	var panel: Control
	match kind:
		"shop":
			panel = ShopPanel.new()
			panel.start_tab = tab
		"tavern":
			panel = TavernPanel.new()
		"board":
			panel = BoardPanel.new()
		_:
			return
	panel.dynasty = app.dynasty
	panel.on_change = func(): _refresh_status()
	panel.set_meta("modal", true)
	_stand_in_for(panel, stand_in)
	_add_pane(panel)


## The Trials panel over the map, from a trial's master at its site, its key (F3), the ring or the Menu: the world waits while it is open. A fight it starts (a master met in battle)
## is handed to the battle screen by the next frame, as any fight in the open world is.
func _open_trials() -> void:
	var panel: Control = TrialsPanel.new()
	panel.dynasty = app.dynasty
	panel.on_change = func(): _refresh_status()
	panel.set_meta("modal", true)
	_add_pane(panel)


## A waygate's panel over the map (GameGates): the world waits while it is open. A trip through it puts the heir in another place, so the view
## is centred on them again afterwards.
func _open_gate(id: String) -> void:
	var panel: Control = GatePanel.new()
	panel.dynasty = app.dynasty
	panel.sandbox = sb
	panel.gate = id
	panel.on_change = func():
		cam = Vector2.ZERO
		if sb.space != "world":
			_warm_figures()
		_refresh_status()
		queue_redraw()
	panel.set_meta("modal", true)
	_add_pane(panel)


## A town's mooring mast's panel over the map (GameAirship): the world waits while it is open. A flight puts the heir at another town's
## mast, so the view is centred on them again afterwards.
func _open_airship(town: String) -> void:
	var panel: Control = AirshipPanel.new()
	panel.dynasty = app.dynasty
	panel.sandbox = sb
	panel.town = town
	panel.on_change = func():
		cam = Vector2.ZERO
		_refresh_status()
		queue_redraw()
	panel.set_meta("modal", true)
	_add_pane(panel)


## The family's boat panel (GameBoat): board or step ashore, fish from here, sail a strait. The world waits while it is open; a move puts the
## heir somewhere else, so the view is centred on them again afterwards.
func _open_boat() -> void:
	var panel: Control = BoatPanel.new()
	panel.dynasty = app.dynasty
	panel.sandbox = sb
	panel.on_change = func():
		cam = Vector2.ZERO
		_refresh_status()
		_save()
		queue_redraw()
	panel.on_fish = func():
		var fr := sb.fish()
		if bool(fr["ok"]):
			_open_fishing(fr["spot"])
	panel.set_meta("modal", true)
	_add_pane(panel)


## A farm that feeds a town (GameFarmland): how it stands, and what the heir can do there.
func _open_farm(id: String) -> void:
	var panel: Control = FarmPanel.new()
	panel.dynasty = app.dynasty
	panel.farm = id
	panel.on_change = _family_done
	panel.set_meta("modal", true)
	_add_pane(panel)


## Somebody of the underworld (GameUnderFolk): what they say and what the heir can do with them.
func _open_under(folk: String) -> void:
	var panel: Control = UnderPanel.new()
	panel.dynasty = app.dynasty
	panel.folk = folk
	panel.on_change = _family_done
	panel.on_ride = func(who: String):   # the haul road: the heir is at its other end
		GameUnderTales.ride_to(sb, who)
		_family_done()
	panel.set_meta("modal", true)
	_add_pane(panel)


## A town's festival (GameFestival): what there is to do, or with `act` one stand of it; `told` is what using the feast fire came to.
func _open_festival(place: String, act: String, told: Array = []) -> void:
	var panel: Control = FestivalPanel.new()
	panel.dynasty = app.dynasty
	panel.place = place
	panel.act = act
	panel.told = told
	panel.on_change = _family_done
	panel.set_meta("modal", true)
	_add_pane(panel)


## What can be done in a room the family built (GameRooms), or with "" the guide to every kind of room, whose pieces go to the build bar.
func _open_room(id: String) -> void:
	var panel: Control = RoomPanel.new()
	panel.dynasty = app.dynasty
	panel.room = id
	panel.on_change = _family_done
	panel.on_pick = _pick
	panel.set_meta("modal", true)
	_add_pane(panel)


## A wilds trader's panel over the map (GameWildsTrade): the world waits while it is open.
func _open_merchant(lm: Dictionary) -> void:
	var panel: Control = MerchantPanel.new()
	panel.dynasty = app.dynasty
	panel.landmark = lm
	panel.on_change = func(): _refresh_status()
	panel.set_meta("modal", true)
	_add_pane(panel)


## The world map over the open world (GameWorldMap): the world waits while it is open.
func _open_world_map() -> void:
	if GameUnderworld.here(sb):   # below, the map of the underworld
		var below: Control = UnderMapPanel.new()
		below.dynasty = app.dynasty
		below.sb = sb
		below.set_meta("modal", true)
		_add_pane(below)
		return
	var panel: Control = WorldMapPanel.new()
	panel.dynasty = app.dynasty
	panel.sb = sb
	if sb.space == "world":
		panel.heir_tile = sb.heir   # (in the far world too: the map then looks round them, GameMapWindow)
	panel.on_line = func(line: String):   # a pin, a walk or a coach: the status line says so, and the view comes to the heir
		last_line = line
		cam = Vector2.ZERO
		_refresh_status()
	panel.on_change = func(): _save()   # the family's own pins are part of the save
	add_child(panel)


## Whether a modal panel (the workshop) is open over the map.
## A panel has the gamepad (PadFocus is on, which it only stays for a frame or two after the last panel closes): the stick, the d-pad and the buttons are its.
func _pad_in_panel() -> bool:
	var pad: Variant = app.get("pad")
	return pad != null and bool(pad.on)


func _modal_open() -> bool:
	for c in get_children():
		if c.has_meta("modal") and not c.is_queued_for_deletion():
			return true
	return false


## Plays the fight over the map: the battle screen runs under a stand-in app (MapFight) whose "done" gives the map back.
func _open_fight() -> void:
	var host := MapFight.new()
	host.dynasty = app.dynasty
	host.app = app
	host.sound = app.sound if "sound" in app else null
	host.on_done = _fight_over
	host.ground_loot = sb.space == "world" and sb.storey() == 0 and sb.fight_foes.is_empty()   # the open world's dead leave their spoils on the ground
	var bv: Control = BattleView.new()
	bv.app = host
	bv.land = BattleStage3D.land_at(app.dynasty, sb.heir.x, sb.heir.y, sb.space)   # in the far world, the land it is fought in
	if GameBoat.aboard(app.dynasty) or GameSeaLife.fought(app.dynasty.battle):
		bv.land = SceneryArt.far_key("sea")   # on the deck of the family's boat, open water behind it
	host.current = bv
	_fight = bv
	add_child(host)
	bv.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bv.offset_top = BAR   # under the map's own bar (its slots and status stay up): the fight's title row never sits over the bar's icons
	add_child(bv)
	_hud_for_fight(false)   # (the guided start's tip and the panes sit under the bar too: they would show through the fight's title row)


## Hides what sits over the map under its bar while a fight is played over it (the guided start's tip and the panes, which would show
## through the fight's title row and cover its title), and shows them again after.
func _hud_for_fight(on: bool) -> void:
	if not on:
		TutorialTip.ring(tip_targets(), {})   # (the bar stays up: no tip, no ring; GoalView.sync_tip puts it back)
		_hidden_for_fight = []
		for c in get_children():
			if c is Control and (c as Control).visible and (c.name == "TutorialTip" or c.has_meta("pane")) and not c.is_queued_for_deletion():
				(c as Control).visible = false
				_hidden_for_fight.append(c)
		return
	for c in _hidden_for_fight:
		if is_instance_valid(c):
			(c as Control).visible = true
	_hidden_for_fight = []


## The fight is over: the battle screen goes, the heir gets clear if they fled, and the map goes on (or the life's next screen
## comes, if the heir fell or the line ended).
func _fight_over() -> void:
	if app.dynasty.battle != null:
		return   # not over yet
	if _fight != null:
		var host: Node = _fight.app
		_fight.queue_free()
		_fight = null
		host.queue_free()
	_hud_for_fight(true)
	sb.after_fight()
	_refresh_status()
	queue_redraw()   # (a heir who fell or a line that ended is handed on by the next _process)


## The heir's spells and what each does here (SpellPanel): the Cast slot and button, its key, the panel ring and the heir's own menu.
func _open_cast() -> void:
	var panel: Control = SpellPanel.new()
	panel.sandbox = sb
	panel.facing = facing_dir
	panel.on_cast = func(r: Dictionary):
		last_line = str(r["text"])
		cam = Vector2.ZERO
		_refresh_status()
		_save()
		queue_redraw()
	panel.set_meta("modal", true)
	_add_pane(panel)


## The pause screen (the bar's Menu button, Escape, B): the world waits while it is up. Its Panels row is the list of the family's screens.
func _open_menu() -> void:
	open_pause()


func open_pause() -> Control:
	for c in get_children():
		if c is PausePanel and not c.is_queued_for_deletion():
			return c   # one is enough: Escape in the pause screen closes it (the app's back), it does not stack another
	var p: Control = PausePanel.new()
	p.app = app
	p.screen = self
	add_child(p)
	LessonOffer.offer.call_deferred(self, "menu")
	return p


## The family's screens as a popup over the world, which waits while one is open, so the player does not leave the map for the text
## game unless they ask ("The text screen" is the old Back). The pause screen's Panels row.
func _open_panels_menu() -> void:
	var menu := PopupMenu.new()
	menu.set_meta("modal", true)
	var rows: Array = [
		["Back to the map", Callable()],
		["The family house" + _key_hint("house"), func(): _toggle_panel("house")],
		["Chronicle" + _key_hint("chronicle"), func(): _toggle_panel("chronicle")],
		["Skill trees" + _key_hint("skills"), func(): _toggle_panel("skills")],
		["Character" + _key_hint("character"), func(): _toggle_panel("character")],
		["Pack" + _key_hint("pack"), func(): _toggle_panel("pack")],
		["Status" + _key_hint("status"), func(): _toggle_panel("status")],
		["Nearby map" + _key_hint("nearby"), func(): _toggle_panel("nearby")],
		["Journal" + _key_hint("journal"), func(): _toggle_panel("journal")],
		["Gear" + _key_hint("gear"), func(): _toggle_panel("gear")],
		["Trials" + _key_hint("trials"), func(): _toggle_panel("trials")],
		["Spells" + _key_hint("spells"), func(): _toggle_panel("spells")],
		[GameKingdom.text("button") + _key_hint("kingdom"), func(): _toggle_panel("kingdom")],
		["Bloodline", func(): _toggle_panel("bloodline")],
		["The text screen", func(): app.show_state()],
	]
	if GameCreative.god(app.dynasty):   # a creative house's God Tools, over the map (a creature called up appears near the heir)
		rows.insert(rows.size() - 1, [GameCreative.text("button_label"), func(): open_god_tools()])
	for i in rows.size():
		menu.add_item(str(rows[i][0]), i)
	menu.id_pressed.connect(func(i: int):
		var act: Callable = rows[i][1]
		if act.is_valid():
			act.call_deferred())
	menu.popup_hide.connect(func(): menu.queue_free.call_deferred())
	add_child(menu)
	menu.popup_centered()


## The panes that stay up while you play: status, the ground nearby and the journal (each one the player has not closed), in a window
## wide enough for panes and with a mouse.
func _open_hud() -> void:
	if not is_inside_tree() or UiSettings.compact(self) or UiSettings.touch():   # (another screen may have come in the same frame)
		return
	for script in HUD:
		_hud_up(script)


func _hud_up(script: Script) -> void:
	if PaneKit.wanted(script.resource_path.get_file().get_basename()):
		_open_hud_pane(script)


func _open_hud_pane(script: Script) -> void:
	var panel: Control = script.new()
	panel.dynasty = app.dynasty
	if "sb" in panel:
		panel.sb = sb
	if "view_way" in panel and in_3d():
		panel.view_way = view3d.looking()
	panel.set_meta("pane_hud", true)
	_add_pane(panel)


## The Menu's switch for a pane that stays up: open it, or close it (and have it stay closed).
func _toggle_hud(script: Script) -> void:
	var key: String = script.resource_path.get_file().get_basename()
	for c in get_children():
		if c.has_meta("pane") and str(c.get_meta("pane")) == key and not c.is_queued_for_deletion():
			PaneKit.close(c)
			return
	PaneKit.want(key)
	_open_hud_pane(script)


## The character pane: a double click on the heir, or the Menu. Not a modal: the world goes on while it is open.
func _open_figure() -> void:
	var panel: Control = FigurePane.new()
	panel.dynasty = app.dynasty
	panel.on_change = func(): _refresh_status()
	panel.on_pack = func(): _open_pack("")
	_add_pane(panel)


## The pack (bag "") or what a bag holds, as a pane (one for each bag).
func _open_pack(bag: String) -> void:
	var panel: Control = PackPane.new()
	panel.dynasty = app.dynasty
	panel.bag = bag
	panel.on_change = func(): _refresh_status()
	panel.on_smoke = func() -> String: return str(_use_smoke()["text"])
	panel.on_camp = func() -> String: return str(_camp()["text"])
	panel.on_fish = func() -> String: return _fish()
	panel.on_chart = func() -> String: return _use_chart()
	panel.on_open_bag = func(id: String): _open_pack(id)
	_add_pane(panel, "" if bag == "" else ":" + bag)


## What the panes that show the heir (and the world) draw is brought up to date a few times a second.
func _refresh_plate() -> void:
	if header_plate != null:
		header_plate.show_for(app.dynasty.heir.name, app.dynasty.heir.gold)


func _refresh_panes() -> void:
	_refresh_plate()
	if turn_button != null:
		turn_button.visible = wants_3d()
	_panes_due.clear()
	for c in _panes():
		_refresh_pane(c)


## The panes that show the heir and the ground, as they stand up.
func _panes() -> Array:
	return get_children().filter(func(c): return c.has_meta("pane") and not c.is_queued_for_deletion() and c.has_method("refresh"))


func _refresh_pane(c: Control) -> void:
	if "view_way" in c:
		c.view_way = view3d.looking() if in_3d() else Vector2.ZERO
	c.refresh()


## The place line as the strip shows it from frame to frame: worked out where the heir stands when they have come to a new tile (the frame
## after the step itself, which has enough to do), when something has been told, and every PLACE_SECONDS.
func _place_now(stepped: bool) -> String:
	var at := [sb.space, sb.storey(), sb.heir, sb.log.size()]
	_place_wait -= _frame_dt
	if at == _place_at and _place_wait > 0.0:
		return _place_said
	if stepped and _place_at.size() == 4 and _place_at[0] == at[0] and _place_at[1] == at[1]:
		return _place_said
	_place_at = at
	_place_wait = PLACE_SECONDS
	_place_said = sb.place_line()
	return _place_said


## One of the family's panels over the map, as a modal: the world waits while it is open.
func _open_popup(panel_script: Script) -> void:
	var panel: Control = panel_script.new()
	panel.dynasty = app.dynasty
	panel.on_change = func(): _refresh_status()
	panel.set_meta("modal", true)
	_add_pane(panel)


## The house's towns, told which town the heir stands in (GameSandbox.town_id: far or home) and which ruin they could raise (GameSettle).
func _open_kingdom(site: String = "") -> void:
	var panel: Control = KingdomPanel.new()
	panel.place = sb.town_id()
	panel.site = site if site != "" else GameSettle.offer_beside(sb)
	panel.sandbox = sb
	panel.dynasty = app.dynasty
	panel.on_change = func(): _refresh_status()
	panel.set_meta("modal", true)
	_add_pane(panel)


## The God Tools of a creative house (GameCreative) over the map, given the open world so its creatures and teleports act on it.
func open_god_tools() -> Control:
	var panel: Control = load("res://ui/play/creative_panel.gd").new()
	panel.dynasty = app.dynasty
	panel.sandbox = sb
	panel.on_change = func(): _refresh_status()
	panel.set_meta("modal", true)
	_add_pane(panel)
	return panel


## The shop panel's Gear tab on its own, over the map.
func _open_gear() -> void:
	var panel: Control = ShopPanel.new()
	panel.gear_only = true
	panel.dynasty = app.dynasty
	panel.on_change = func(): _refresh_status()
	panel.set_meta("modal", true)
	_add_pane(panel)


## The Use action: in by the door the heir stands at, or out by the entrance of the interior they are in.
func _use() -> void:
	var r := sb.use()
	if sb.space != "world":
		_warm_figures()   # inside: the figures of this building are made before they are drawn
	last_line = str(r["text"])
	cam = Vector2.ZERO
	if r.has("stage"):   # somebody with a quest for the heir (GameNpcQuests), the keeper of a shop before it opens too
		_say(str(r["who"]["id"]), str(r["bare"]), str(r["key"]), int(r["at"]))
		_open_talk(r)
	else:
		_open_used(r)
	_refresh_status()
	queue_redraw()


## Opens what using a thing or a person asks for.
func _open_used(r: Dictionary) -> void:
	if str(r.get("open", "")) == "workshop":
		_open_workshop(str(r.get("forge", "")), str(r.get("stand_in", "")))
	elif str(r.get("open", "")) in ["shop", "tavern", "board"]:
		_open_service(str(r["open"]), str(r.get("tab", "")), str(r.get("stand_in", "")))
	elif str(r.get("open", "")) == "merchant":
		_open_merchant(r["landmark"])
	elif str(r.get("open", "")) == "kingdom":
		_open_kingdom(str(r["landmark"]["id"]))
	elif str(r.get("open", "")) == "trials":
		_open_trials()
	elif str(r.get("open", "")) == "gate":
		_open_gate(str(r["gate"]))
	elif str(r.get("open", "")) == "airship":
		_open_airship(str(r["town"]))
	elif str(r.get("open", "")) == "boat":
		_open_boat()
	elif str(r.get("open", "")) == "farm":
		_open_farm(str(r["farm"]))
	elif str(r.get("open", "")) == "under":
		_open_under(str(r["folk"]))
	elif str(r.get("open", "")) == "festival":
		_open_festival(str(r["place"]), str(r["act"]), [str(r["text"])] if str(r["act"]) == "" else [])
	elif str(r.get("open", "")) == "room":
		_open_room(str(r["room"]))
	elif str(r.get("open", "")) == "fishing":
		_open_fishing(r["spot"])
	elif r.has("who") and not (r["who"] as Dictionary).is_empty():
		_say(str(r["who"]["id"]), str(r.get("bare", "")))   # a villager answered: their words show over their head
		if not (r["choices"] as Array).is_empty():
			_open_talk(r)


## Puts words over a person's head for a few seconds. `key`, standing at `at` in them, is drawn bold.
func _say(id: String, said: String, key: String = "", at: int = -1) -> void:
	_bubbles[id] = {"text": said, "until": Time.get_ticks_msec() + int(float(GameTalk.setting("bubble_seconds")) * 1000.0)}
	if key != "" and at >= 0:
		_bubbles[id]["rich"] = QuestSign.paragraph(said, key, at, BUBBLE_W, 13)


## A short conversation with a villager over the map: the world waits while it is open.
func _open_talk(r: Dictionary) -> void:
	var panel: Control = TalkPanel.new()
	panel.dynasty = app.dynasty
	panel.who = r["who"]
	panel.first = str(r.get("bare", ""))
	panel.key = str(r.get("key", ""))
	panel.key_at = int(r.get("at", -1))
	if str(r.get("open", "")) != "":   # (a keeper: the shop is one answer away, and a quest put off is not asked again there today)
		panel.on_wares = func(): _open_used(r); _refresh_status()
		panel.on_later = func(): sb.put_off[str(r["who"]["id"])] = GameDay.day_number(app.dynasty)
	panel.on_say = func(line: String): last_line = line
	panel.on_done = _family_done
	panel.set_meta("modal", true)
	_add_pane(panel)


## Something was done with one of the heir's family over the talk panel (a year of teaching, the house named to them ...): it is kept, as the
## life screen keeps it.
func _family_done() -> void:
	_save()
	if app.dynasty.state != "life" and is_instance_valid(app) and app.has_method("show_state"):   # (the year was the heir's last)
		app.show_state()
		return
	_refresh_status()
	queue_redraw()


## Up or down the stairs the heir stands at (`GameSandbox.climb`); the line says why not.
func _climb(dir: int) -> void:
	var r := sb.climb(dir)
	last_line = str(r["text"]) if r["ok"] else str(r["why"])
	_refresh_status()
	queue_redraw()


## Dig: in a mine or cave cuts the cell the heir faces; on the open world goes down the mine or cave mouth the heir stands on, or opens
## a mine there (GameSandbox.mine_action). The cut takes the time its effort says: the heir waits that long before the next step.
func _dig() -> void:
	LessonOffer.offer(self, "mine")
	var r := sb.mine_action(facing_dir.x, facing_dir.y)
	last_line = str(r.get("text", r.get("why", "")))
	if r["ok"]:
		_walk_wait = maxf(_walk_wait, float(r.get("wait", 0.0)))
		Rumble.feel("dig")
		_save()
	_refresh_status()
	queue_redraw()


## Fishing from the bank (GameSandbox.fish): the panel opens over the map when the heir has a rod and water within reach. The line to say.
func _fish() -> String:
	var r := sb.fish()
	last_line = str(r["text"])
	if r["ok"]:
		_open_fishing(r["spot"])
	_refresh_status()
	queue_redraw()
	return last_line


## The fishing panel over the map: the world waits while it is open. Catches change the pack and the stores, so the screen saves when it closes.
func _open_fishing(spot: Dictionary) -> void:
	var panel: Control = FishingPanel.new()
	panel.dynasty = app.dynasty
	panel.spot = spot
	panel.on_change = func():
		_refresh_status()
		_save()
	_add_pane(panel)


## Fells a tree (GameSandbox.chop): the one at `at` when it is in reach, else the nearest. The stump is redrawn on the next frame
## (the sandbox's dirty tiles), the line said, the stores saved.
func _chop(at: Vector2i = GameWorldGen.NOWHERE) -> Dictionary:
	var r := sb.chop(at)
	last_line = str(r["text"])
	if r["ok"]:
		Rumble.feel("fell")
		for e in r.get("lines", []):
			if e is Dictionary and str(e.get("text", "")) != "":
				last_line = "%s %s" % [last_line, str(e["text"])]
		if app.dynasty.state == "life":
			_save()
	_refresh_status()
	queue_redraw()
	return r


## The thing menu's or a double click's tree: felled at once when it is in reach, else the heir walks beside it first.
func _chop_tree(named: Dictionary, tile: Vector2i) -> void:
	if Vector2(tile - sb.heir).length() <= float(GameWoods.setting("reach")):
		_chop(tile)
		return
	var planned := sb.route_beside(tile)
	if planned["ok"]:
		_chop_when_there = tile
		_walk_wait = 0.0
		last_line = str(named["name"])
	else:
		last_line = str(planned["why"])
	cam = Vector2.ZERO
	queue_redraw()


func _forage() -> void:
	var r := sb.forage()
	last_line = str(r["text"])
	if r["ok"]:
		_save()
	_refresh_status()
	queue_redraw()


func _build() -> void:
	var r := sb.build(build_kind, facing_dir.x, facing_dir.y)
	last_line = str(r["text"])
	if r["ok"]:
		_refresh_cell(sb.heir.x + facing_dir.x, sb.heir.y + facing_dir.y)
		_save()
	_refresh_status()
	queue_redraw()


## The house button steps through the sizes of house on offer and shows where it would stand.
func _next_house_size(step: bool = true) -> void:
	var sizes: Array = sb.house_sizes()
	if step:
		house_size = (house_size + 1) % sizes.size()
		house_preview = true
	house_size = house_size % sizes.size()
	var sz: Array = sizes[house_size]
	house_button.text = "House: %d x %d" % [int(sz[0]), int(sz[1])]
	_refresh_status()
	queue_redraw()


## Raises the chosen house with its door on the tile the heir faces, in one go (or says what stops it).
func _raise_house() -> void:
	var sz: Array = sb.house_sizes()[house_size]
	var r := sb.build_house(int(sz[0]), int(sz[1]), facing_dir.x, facing_dir.y)
	last_line = str(r["text"])
	if r["ok"]:
		var rect: Rect2i = r["rect"]
		for x in range(rect.position.x - 1, rect.end.x + 1):
			for z in range(rect.position.y - 1, rect.end.y + 1):
				_refresh_cell(x, z)
		house_preview = false
		_save()
	_refresh_status()
	queue_redraw()


func _repair() -> void:
	var r := sb.repair_at(facing_dir.x, facing_dir.y)
	last_line = str(r["text"])
	if r["ok"]:
		_refresh_cell(sb.heir.x + facing_dir.x, sb.heir.y + facing_dir.y)
		_save()
	_refresh_status()
	queue_redraw()


func _remove() -> void:
	var r := sb.remove_at(facing_dir.x, facing_dir.y)
	last_line = str(r["text"])
	if r["ok"]:
		_refresh_cell(sb.heir.x + facing_dir.x, sb.heir.y + facing_dir.y)
		_save()
	_refresh_status()
	queue_redraw()


## The piece button steps through the pieces in the data's order (eight would not fit a phone's bar as eight buttons).
func _next_piece() -> void:
	var kinds: Array = sb.build_kinds()
	_pick(kinds[(kinds.find(build_kind) + 1) % kinds.size()])


## The level button steps the build level up a storey and back to the ground (stairs and upper floors).
func _next_level(step: bool = true) -> void:
	if step:
		sb.cycle_level()
	level_button.text = "Level: %s" % sb.level_name()
	_refresh_status()
	queue_redraw()


## The wood button steps through the woods and planks the stores hold, then back to drawing on the stores (GameWoods.pay).
func _next_timber(step: bool = true) -> void:
	if step:
		sb.cycle_timber()
	timber_button.text = sb.timber_line()
	_refresh_status()
	queue_redraw()


func _pick(kind: String) -> void:
	build_kind = kind
	house_preview = false
	if piece_button != null:
		piece_button.text = "Piece: %s" % GameBuild.pieces()[kind]["name"]
	_refresh_status()
	queue_redraw()


func _set_mode(m: String) -> void:
	mode = m
	build_bar.visible = m == "build"
	_refresh_status()
	queue_redraw()


func _toggle_orders() -> void:
	orders_panel.visible = not orders_panel.visible
	if orders_panel.visible:
		orders_panel.move_to_front()   # over the Nearby pane, which stands in the same corner
	_refresh_orders()


## One button per companion in the party: their name and the order they hold; a tap moves them to the next order.
func _refresh_orders() -> void:
	for c in orders_panel.get_children():
		c.queue_free()
	var d: GameDynasty = app.dynasty
	if d.party.members.is_empty():
		orders_panel.add_child(Kit.label(str(GameSandbox.data()["text"]["no_companions"]), 14, Kit.dim()))
		return
	for m in d.party.members:
		var id: String = str(m["id"])
		var label := "%s: %s" % [str(m["name"]), GameCompanions.order_name(GameCompanions.order_of(d, id))]
		var pts := GameSkillTree.points(d.party.unit(d, m))
		if pts > 0:   # skill points the player has yet to spend on this companion
			label += "  (%s skill point%s)" % [GameText.num(pts), "" if pts == 1 else "s"]
		var b := Kit.button(label, func(): _cycle(id), Vector2(272, 44))
		_key(b)
		orders_panel.add_child(b)


func _cycle(id: String) -> void:
	var r := sb.cycle_order(id)
	last_line = str(r["text"])
	if r["ok"]:
		_save()
	_refresh_orders()
	_refresh_status()


## Use, Dig and Place as big buttons at the right-hand thumb, for a touch layout (the top bar and the piece bar stay): Use, the verb of
## doors, gates, talk and shops, is the biggest; Dig and Place sit side by side under it. The stick rests at the left thumb (TouchControls).
func _make_action_buttons() -> void:
	var px := float(setting("action_button_px"))
	var small := float(setting("action_button_small_px"))
	actions = VBoxContainer.new()
	actions.name = "Actions"
	actions.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	actions.offset_left = -(small * 2.0 + 8.0) - 12.0
	actions.offset_right = -12.0
	actions.offset_top = -(px + small + 8.0) - BAR - 12.0
	actions.offset_bottom = -BAR - 12.0
	actions.add_theme_constant_override("separation", 8)
	add_child(actions)
	var use := Kit.button("Use", func(): _use(), Vector2(small * 2.0 + 8.0, px))
	use.name = "UseBig"
	actions.add_child(use)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	actions.add_child(row)
	turn_button = Kit.button("Turn", func(): turn_view(1), Vector2(small, UiSettings.tap_h(TURN_PX)))   # over the stack, at the edge: shown with the 2.5D view only
	turn_button.name = "TurnBig"
	turn_button.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	turn_button.offset_right = -12.0
	turn_button.offset_left = -12.0 - small
	turn_button.offset_bottom = actions.offset_top - 8.0
	turn_button.offset_top = turn_button.offset_bottom - turn_button.custom_minimum_size.y
	turn_button.visible = wants_3d()
	add_child(turn_button)
	sneak_button = Kit.button(GameSneak.text("button_on"), func(): _sneak(), Vector2(small, UiSettings.tap_h(TURN_PX)))   # beside it, in reach of the same thumb
	sneak_button.name = "SneakBig"
	sneak_button.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	sneak_button.offset_right = -20.0 - small
	sneak_button.offset_left = -20.0 - small * 2.0
	sneak_button.offset_bottom = actions.offset_top - 8.0
	sneak_button.offset_top = sneak_button.offset_bottom - sneak_button.custom_minimum_size.y
	add_child(sneak_button)
	var dig := Kit.button("Dig", func(): _dig(), Vector2(small, small))
	dig.name = "DigBig"
	row.add_child(dig)
	var place := Kit.button("Place", func(): _build(), Vector2(small, small))
	place.name = "PlaceBig"
	row.add_child(place)
	for b in [use, turn_button, sneak_button, dig, place]:
		_key(b)


## Writes where the heir stands onto the dynasty, then saves it.
func _save() -> void:
	sb.remember()
	app.dynasty.save_to_disk()


func _exit_tree() -> void:
	if sb != null:
		sb.remember()   # leaving the screen (Back, a fight, a succession) keeps where the heir was
		sb.d.far_at = ""   # (nor out in the far world: GameKingdom.note_at)
		sb.d.undead_along = false   # (off the open world the heir is in the town of the text game; opening it again notes it anew)


## The news line (`last_line`) is told as a toast.
func _set_line(v: String) -> void:
	last_line = v
	if toast != null and v != "":
		toast.say(v)


func _cell() -> float:
	return float(setting("cell_px")) * zoom


func _refresh_status(running_on: bool = false, stepped: bool = false) -> void:
	if not app.dynasty.party.tree_news.is_empty():   # a companion has earned skill points: the journal tells it (the pane shows it next refresh)
		GameSkillTree.announce_companions(app.dynasty)
	var d: GameDynasty = app.dynasty
	var line := ""   # the news is a toast now; the strip keeps the place and the build hint
	if mode == "build":
		var why := sb.build_check(build_kind, facing_dir.x, facing_dir.y)
		var piece := str(GameBuild.pieces()[build_kind]["name"])
		line = str(GameSandbox.data()["text"]["ready"]).format({"piece": piece}) if why == "" else why
	if not running_on:
		_place_at = []   # (asked for: as it is now)
	var room := _place_now(stepped)
	if sb.storey() > 0:
		line = room if line == "" else "%s %s" % [room, line]   # always say which storey the heir is on
	elif room != "" and mode != "build":
		line = room if line == "" else line
	if level_button != null:
		level_button.text = "Level: %s" % sb.level_name()
	if timber_button != null:
		timber_button.text = sb.timber_line()
	_refresh_slots()
	if cast_button != null:
		cast_button.visible = _can_cast()
	if smoke_button != null:
		smoke_button.text = "Smoke %d" % GameSmoke.count(d.heir) if GameSmoke.count(d.heir) > 0 else "Smoke"
		smoke_button.modulate = Color(1, 1, 1, 1.0 if GameSmoke.count(d.heir) > 0 else 0.45)
	if sneak_button != null:
		sneak_button.text = GameSneak.text("button_off" if sb.sneaking else "button_on")
		sneak_button.visible = sb.space == "world"
	var pin := _pin_line()
	if pin == "" and sb.space == "world" and not _pane_up(StatusPane):
		pin = GoalView.line(sb.heir)   # no status pane to say it (a touch screen, a narrow window): the goal leads the line
	var sky: Array = GameWeatherFx.notes(d, sb.heir) if sb.space == "world" else []   # what the night and the weather do, in words
	var town_note := GameTownLife.note(d, sb.heir) if sb.space == "world" else ""   # the town's market day or festival, near it
	if town_note != "":
		sky.append(town_note)
	if GameFieldSpells.note(d) != "":
		sky.append(GameFieldSpells.note(d))   # what the heir's spells still do
	if sb.space == "world" and sb.sneaking:
		sky.append(GameSneak.note(sb))
	if sb.space == "world" and GameSight.note(d) != "":
		sky.append(GameSight.note(d))   # a spyglass, a lantern or the Wayfinder's eye seeing through the weather
	var warns: Array = [GameCarry.pace_note(d.heir, true), GameWear.note(d)].filter(func(w): return w != "")   # why the walk is slow, and gear that wants a forge
	if not (UiSettings.touch() or UiSettings.compact(self)):
		sky.append_array(warns)
	var sky_line := " / ".join(sky)
	status.text = "%s  %s  %s" % [GameDay.time_text(d), GameDay.look(d)["weather"], line] if pin == "" else "%s  %s  %s  %s" % [GameDay.time_text(d), GameDay.look(d)["weather"], pin, line]
	if sky_line != "" and (UiSettings.touch() or UiSettings.compact(self) or not _pane_up(StatusPane)):
		status.text += "  " + sky_line   # no status pane to say it: the strip does
	if UiSettings.touch() or UiSettings.compact(self):
		# no status pane here: the heir's level and experience (and a smoke pot's time) lead the one status line
		var h := d.heir
		var lead := "Lv %s  XP %s/%s" % [GameText.num(h.level), GameText.num(h.xp), GameText.num(h.xp_to_next())]
		if GameSmoke.active(d):
			lead += "  " + GameSmoke.text("timer", {"time": GameSmoke.clock_text(GameSmoke.left(d))})
		for w in warns:
			lead += "  " + w
		status.text = "%s  %s" % [lead, status.text]
	_refresh_plate()


## The status line's word on the map pin: "Pin: Kingshold, 212 tiles NE". Where the status pane is up it says so itself, so the line
## does not (a desktop window); on a touch screen and a narrow window the line is where it shows.
func _pin_line() -> String:
	if sb.space != "world" or not GameTravel.has_pin(app.dynasty):
		return ""
	if _pane_up(StatusPane):
		return ""
	return GameTravel.pin_line(app.dynasty, sb.heir)


func _pane_up(script: Script) -> bool:
	for c in get_children():
		if c.get_script() == script and not c.is_queued_for_deletion():
			return true
	return false


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0))


## One frame of the camera: the zoom eases to where the wheel or keys asked, the view follows the heir (put on them at once after a
## change of space), and the zoom is remembered once it settles. Reduced motion: no easing.
func _update_camera(delta: float, stepped: bool) -> void:
	zoom = camera.zoom_step(zoom, delta)
	var area := Vector2(size.x, size.y - BAR)
	var cell := _cell()
	var key := sb.space
	camera.update(delta, WorldCamera.target_of(sb.heir) + heir_off, facing_dir, stepped, key, area * 0.5 / cell, camera.bounds_for(key, sb.interior), cell, area)
	camera.remember_zoom(zoom, not fingers.pinching())


## What this frame has taken so far (ms); 0 outside one.
func _spent() -> float:
	return float(Time.get_ticks_usec() - _frame_from) / 1000.0 if _frame_from > 0 else 0.0


## Keeps the tile chunks of the view and puts them where the view is (the heir at the middle, the camera's offset, the zoom, the light).
func _sync_tiles() -> void:
	var d: GameDynasty = app.dynasty
	var area := Vector2(size.x, size.y - BAR)
	var cell := _cell()
	if _sync_3d(area):
		return
	var centre := Vector2(sb.heir) + cam
	var light := clampf(float(GameDay.look(d)["light"]), float(setting("dim_floor")), 1.0)
	map.size = area
	var indoors := sb.space != "world"
	var below := GameUnderworld.here(sb)
	under_flat.visible = below
	tile_view.visible = not below
	if below:   # the underworld has a ground of its own
		under_flat.show_view(sb, area, centre, cell, Vector2(sb.heir) + heir_off + Vector2(0.5, 0.5), GameFieldSpells.light_tiles(d))
		return
	if not under_flat.blocks.is_empty():
		under_flat.clear()
	tile_view.set_interior(sb.space if indoors else "", sb.interior)
	if indoors:
		light = 1.0   # indoors it is always light
	tile_view.set_level(sb.build_level)
	var whole := sb.landed != _landed_seen   # the heir was set down somewhere new: the screen is drawn whole before its first frame there
	_landed_seen = sb.landed
	tile_view.spent_ms = _spent()
	tile_view.show_view(centre, area * 0.5 / cell + Vector2(1, 1), whole)
	tile_view.set_heir(float(sb.heir.x) + 0.5, float(sb.heir.y) + 0.5)   # the lids of the family's houses lift as they come near
	tile_view.place(Vector2.ZERO, area, centre, cell, light)
	var half := area / (2.0 * cell) + Vector2(4, 4)
	GateArt.warm(d, Rect2i(floori(centre.x - half.x), floori(centre.y - half.y), ceili(half.x * 2.0), ceili(half.y * 2.0)), sb.realm_here())   # the arches' pictures are made here, not while drawing


## The 2.5D view, when it is wanted (see `wants_3d`): made the first time, shown in place of the tile view and brought to this frame
## (the camera after where the heir is drawn, the figures, the markers). True when it is shown. When it is not wanted it is hidden, and
## let go once the setting is back to the view from above.
func _sync_3d(area: Vector2) -> bool:
	if not wants_3d():
		if view3d != null:
			if GraphicsSettings.world_view() != "25d":
				view3d.queue_free()
				view3d = null
			else:
				view3d.visible = false
			_turn_figures(0)
		tile_view.visible = true
		return false
	var d: GameDynasty = app.dynasty
	if view3d == null:
		view3d = World3DView.new()
		view3d.staged = true   # what the screen shows at once, the rest over the next frames
		view3d.setup(d)
		map.add_child(view3d)
	view3d.visible = true
	view3d.turn_to(camera.turns)
	tile_view.visible = false
	under_flat.visible = false
	map.size = area
	var indoors := sb.space != "world"
	view3d.set_room(sb.space if indoors else "", sb.interior)   # indoors (batch 3): the interior as a room, in full light
	var dungeon := indoors and GameDungeons.is_dungeon(sb.space)
	var mine := indoors and GameDelve.in_mine(sb)
	var look := GameDay.look(d) if not indoors else (_dungeon_look() if dungeon else INDOOR_LOOK)
	view3d.set_level(sb.build_level)   # a storey shown: the ground dimmed, that storey in full light, none over it
	view3d.set_heir(float(sb.heir.x) + heir_off.x + 0.5, float(sb.heir.y) + heir_off.y + 0.5)   # the roofs near the heir lift, the walls before them thin
	var sky: Node3D = view3d.sky
	if indoors:
		sky.extra_glows = []
		sky.cloud = {}
		sky.prints = []
	else:   # what the screen knows of the night's lights, the smoke, the snow's prints (batch 3)
		sky.extra_glows = RoadsideArt.glow_sources(sb, heir_off) + _festival_glows()
		var cloud: Variant = GameSmoke.centre(d)
		sky.cloud = {} if cloud == null or sb.storey() != 0 else {"pos": cloud, "radius": GameSmoke.radius(), "puffs": int(GameSmoke.data()["puffs"]), "fade": GameSmoke.left(d) / float(GameSmoke.data()["seconds"])}
		sky.prints = sb.prints
		sky.now = d.world_seconds
	view3d.spent_ms = _spent()
	view3d.sync(Vector2(sb.heir) + heir_off + Vector2(0.5, 0.5) + camera.look_shown, _cell(), area, _frame_dt, look)
	_turn_figures(view3d.quarter)
	if dungeon and view3d.room != null:   # the dark and what is seen follow the heir's tile, the lamp where the heir is drawn
		view3d.room.update(sb.heir, Vector2(sb.heir) + heir_off + Vector2(0.5, 0.5))
		_last_figures = _figures_3d_dungeon()
		view3d.set_figures(_last_figures)
		view3d.set_markers([])
		sky.set_props([])
		return true
	if GameUnderworld.here(sb) and view3d.room != null:
		view3d.room.light_extra = GameFieldSpells.light_tiles(d)
		if "beat" in view3d.room:
			view3d.room.beat = float(sb.tick)
		view3d.room.update(sb.interior, sb.heir, Vector2(sb.heir) + heir_off + Vector2(0.5, 0.5))
		_last_figures = _figures_3d_dungeon()
		view3d.set_figures(_last_figures)
		view3d.set_markers([])
		sky.set_props([])
		return true
	if mine and view3d.room != null:   # the dark follows the heir's tile, the lamp where the heir is drawn
		view3d.room.light_extra = GameFieldSpells.light_tiles(d)
		view3d.room.update(sb.heir, Vector2(sb.heir) + heir_off + Vector2(0.5, 0.5))
		_last_figures = _figures_3d_mine()
		view3d.set_figures(_last_figures)
		view3d.set_markers([])
		sky.set_props([])
		return true
	if indoors:
		_last_figures = _figures_3d_room()
		view3d.set_figures(_last_figures)
		view3d.set_markers([])
		sky.set_props(_room_props_3d())
		return true
	_last_figures = _figures_3d(look)
	view3d.set_figures(_last_figures)
	view3d.set_markers(_markers_3d())
	view3d.animate_drops(DropArt.clock(), d.world_seconds)   # they bob and blink as from above
	sky.set_props(_props_3d(look) if sb.storey() == 0 else [])
	return true


## The light indoors: always day, no weather (as from above, where an interior is drawn in full light).
const INDOOR_LOOK := {"phase": 0.5, "hour": 12.0, "sun": 1.0, "light": 1.0, "tint": [1.0, 1.0, 1.0], "fog": 0.0, "precip": "none", "weather": "clear", "night": false}


## The light in a dungeon: no sun or weather, the room's light dimmer than a town's interior (`look_light` in data/art/dungeon3d.json);
## the dark itself is the dungeon's own (world3d_dungeon.gd).
func _dungeon_look() -> Dictionary:
	var l := INDOOR_LOOK.duplicate()
	l["light"] = float(World3DView.Dungeon.setting("look_light"))
	return l


## The figures of a mine or cave in 2.5D: its creatures (on a cell drawn) and the heir, as `_paint_mine` draws them from above, each
## tinted by the dark of its cell (world3d_mine.gd's `tint_at`).
func _figures_3d_mine() -> Array:
	var d: GameDynasty = app.dynasty
	var room = view3d.room
	var fig_h := float(setting("figure_tiles")) * World3DView.figure_scale("person_scale")
	var out: Array = []
	_bubble_pos.clear()
	for a in sb.denizens:
		var cx := floori(float(a["x"]))
		var cz := floori(float(a["z"]))
		if not room.shows(cx, cz):
			continue
		var ctex: Texture2D = SpriteArt.creature(str(a["id"]))
		if ctex == null:
			continue
		var key := "c%s" % a["uid"]
		var gp := _gpos(key, "creature", float(a["x"]), float(a["z"]))
		var w := minf(ctex.get_width() * float(setting("creature_pixel")) / 16.0, float(setting("creature_max_tiles"))) * World3DView.figure_scale("creature_scale")
		out.append({"key": key, "tex": _shown(SpriteArt.creature_frames(str(a["id"])), ctex, key, Vector2(float(a["x"]), float(a["z"]))), "x": gp.x, "z": gp.y,
			"h": w * float(ctex.get_height()) / float(ctex.get_width()), "flip": _faces_right_3d(key, float(a["x"]), float(a["z"])), "tint": room.tint_at(cx, cz), "lift": _lift(key, 1.0), "creature": a})
	out.append_array(_kept_figures(func(t: Vector2i) -> Color: return room.tint_at(t.x, t.y), true))
	var tex: Texture2D = SpriteArt.figure(d.heir)
	if tex != null:
		var hp := Vector2(sb.heir) + heir_off + Vector2(0.5, 0.5)
		out.append({"key": "heir", "tex": _shown(SpriteArt.figure_frames(d.heir), tex, "heir", Vector2(sb.heir)), "x": hp.x, "z": hp.y,
			"h": fig_h * GameVillagers.scale_of(d.heir.race_id), "flip": _face_x() < 0, "tint": room.tint_at(sb.heir.x, sb.heir.y), "lift": _lift("heir", 1.0), "xray": true})
	return out


## The people who stand in the dungeon the heir is in, or near them in the underworld: [{id, race, class, color, x, z}].
func _people_below() -> Array:
	if not GameUnderworld.here(sb):
		return GameDungeons.people(sb.d, sb.space)
	var out: Array = []
	for s in GameUnderLand.layout(app.dynasty.seed_value, GameUnderworld.band(sb))["spots"]:
		if str(s["kind"]) == "folk" and Vector2(s["at"]).distance_to(Vector2(sb.heir)) < 40.0:
			out.append((GameUnderFolk.def(str(s["id"])) as Dictionary).merged({"id": str(s["id"]), "x": s["at"].x, "z": s["at"].y}))
	return out


## The picture of one of those people, their frames and how tall they are: a hero of their race and class, or the picture their `look` names.
func _below_tex(pr: Dictionary) -> Texture2D:
	return UnderArt.figure(str(pr["look"])) if pr.has("look") else SpriteArt.hero(str(pr["race"]), str(pr["class"]), Color.html(str(pr["color"])))


func _below_frames(pr: Dictionary) -> Dictionary:
	return {} if pr.has("look") else SpriteArt.hero_frames(str(pr["race"]), str(pr["class"]), Color.html(str(pr["color"])))


func _below_scale(pr: Dictionary) -> float:
	return float(setting("figure_look")) if pr.has("look") else GameVillagers.scale_of(str(pr["race"]))


## The figures of a dungeon in 2.5D: its creatures, its people, the party and the heir, as `_paint_dungeon` draws them from above,
## each tinted by the dark of its cell (world3d_dungeon.gd's `tint_at`) and none on a cell not drawn (a room not yet seen: `shows`).
func _figures_3d_dungeon() -> Array:
	var d: GameDynasty = app.dynasty
	var room = view3d.room
	var fig_h := float(setting("figure_tiles")) * World3DView.figure_scale("person_scale")
	var out: Array = []
	_bubble_pos.clear()
	for a in sb.denizens:
		var cx := floori(float(a["x"]))
		var cz := floori(float(a["z"]))
		if not room.shows(cx, cz):
			continue
		var ctex: Texture2D = SpriteArt.creature(str(a["id"]))
		if ctex == null:
			continue
		var key := "c%s" % a["uid"]
		var gp := _gpos(key, "creature", float(a["x"]), float(a["z"]))
		var w := minf(ctex.get_width() * float(setting("creature_pixel")) / 16.0, float(setting("creature_max_tiles"))) * World3DView.figure_scale("creature_scale") * _giant(str(a["id"]))
		out.append({"key": key, "tex": _shown(SpriteArt.creature_frames(str(a["id"])), ctex, key, Vector2(float(a["x"]), float(a["z"]))), "x": gp.x, "z": gp.y,
			"h": w * float(ctex.get_height()) / float(ctex.get_width()), "flip": _faces_right_3d(key, float(a["x"]), float(a["z"])), "tint": room.tint_at(cx, cz), "lift": _lift(key, 1.0), "creature": a})
	for pr in _people_below():
		var px := int(pr["x"])
		var pz := int(pr["z"])
		if not room.shows(px, pz):
			continue
		var ptex := _below_tex(pr)
		if ptex == null:
			continue
		var key := "d%s" % pr.get("id", "%s,%s" % [px, pz])
		out.append({"key": key, "tex": _shown(_below_frames(pr), ptex, key, Vector2(px, pz)), "x": float(px) + 0.5, "z": float(pz) + 0.5,
			"h": fig_h * _below_scale(pr), "flip": false, "tint": room.tint_at(px, pz)})
	for a in sb.companions:
		var ptex: Texture2D = _party_figure(str(a["id"]))
		if ptex == null:
			continue
		var key := "p%s" % a["id"]
		var gp := _gpos(key, "companion", float(a["x"]), float(a["z"]))
		var tint: Color = room.tint_at(floori(float(a["x"])), floori(float(a["z"])))
		var pup := _mount_below(out, "m" + key, _riding_of(str(a["id"])), gp, _faces_right_3d(key, float(a["x"]), float(a["z"])), tint, _lift(key, 1.0))
		out.append({"key": key, "tex": _shown(_party_frames(str(a["id"])), ptex, key, Vector2(float(a["x"]), float(a["z"]))), "x": gp.x, "z": gp.y,
			"h": fig_h * _party_scale(str(a["id"])), "flip": not _faces_right_3d(key, float(a["x"]), float(a["z"])), "tint": tint, "lift": _lift(key, 1.0) + pup, "xray": true})
	out.append_array(_kept_figures(func(t: Vector2i) -> Color: return room.tint_at(t.x, t.y), true))
	var tex: Texture2D = SpriteArt.figure(d.heir)
	if tex != null:
		var hp := Vector2(sb.heir) + heir_off + Vector2(0.5, 0.5)
		var up := _mount_below(out, "mount", _riding(), hp, _face_x() >= 0, room.tint_at(sb.heir.x, sb.heir.y), _lift("heir", 1.0))
		out.append({"key": "heir", "tex": _shown(SpriteArt.figure_frames(d.heir), tex, "heir", Vector2(sb.heir)), "x": hp.x, "z": hp.y,
			"h": fig_h * GameVillagers.scale_of(d.heir.race_id), "flip": _face_x() < 0, "tint": room.tint_at(sb.heir.x, sb.heir.y), "lift": _lift("heir", 1.0) + up, "xray": true})
	return out


## Puts a mount (`ride`: `_ride_look`, {} for none) under its rider at `at`, a hair behind them, among the 2.5D figures below. How far it lifts
## the rider (tiles).
func _mount_below(out: Array, key: String, ride: Dictionary, at: Vector2, right: bool, tint: Color, lift: float) -> float:
	if ride.is_empty():
		return 0.0
	var k := World3DView.figure_scale("creature_scale")
	var near := view3d.camera_side()
	out.append({"key": key, "tex": ride["tex"], "x": at.x - 0.02 * near.x, "z": at.y - 0.02 * near.y, "h": float(ride["h"]) * k, "flip": right, "tint": tint, "lift": lift, "xray": true})
	return float(ride["seat"]) * k


## A festival's feast fires as light sources (WorldLook.glow_sources' shape), for the 2.5D view's night.
func _festival_glows() -> Array:
	var out: Array = []
	var spec: Dictionary = GroundArt.light_data()["glow"]["glyphs"]["campfire"]
	for f in GameTownLife.fires_in(app.dynasty, view3d.visible_tiles) + GameTownGuard.fires_in(app.dynasty, view3d.visible_tiles):
		out.append({"pos": Vector2(float(int(f["x"])) + 0.5, float(int(f["z"])) + 0.5), "spec": spec})
	out.append_array(FestivalArt.glows(app.dynasty, view3d.visible_tiles))
	out.append_array(SettleArt.glows(app.dynasty, view3d.visible_tiles))   # (and a camp of the house's own)
	return out


## The pictures standing on the open world's ground in 2.5D (batch 3, in place of batch 1's boxes), as the view's props: the camp's
## tent and fire, each caravan's wagon and trader, the market stalls and their traders, a festival's fire, each trial site's ring of
## stones and its master, the waygates' arches and the dungeons' entrances, from the same pictures as from above.
func _props_3d(look: Dictionary) -> Array:
	var d: GameDynasty = app.dynasty
	var view: Rect2i = view3d.visible_tiles
	var pd: Dictionary = World3DView.setting("props")
	var tint := World3DView.figure_tint(Color.WHITE.darkened(float(setting("night_dim")) * (1.0 - float(look["light"]))), look)
	var out: Array = []
	if GameCamp.active(sb):
		var fp := GameCamp.point(sb)
		if not sb.camp.has("spell"):   # (a fire lit by a spell has no tent)
			var tent := fp + view3d.as_turned(Vector2(-0.9, -0.45))   # behind the fire, however the view is turned
			out.append({"key": "camp_tent", "kind": "camp", "tex": RoadsideArt.glyph_texture("tent_green"), "x": tent.x, "z": tent.y, "h": float(pd["tent"]), "tint": tint})
		out.append({"key": "camp_fire", "kind": "camp", "tex": RoadsideArt.glyph_texture("campfire"), "x": fp.x, "z": fp.y, "h": float(pd["fire"])})
	for st in GameTraffic.all_wagons_in(d, view):
		var dir := 1.0 if float(st.get("dx", 0)) >= 0.0 else -1.0
		var key := "caravan%s" % st["index"]
		out.append({"key": key, "kind": "caravan", "tex": RoadsideArt.glyph_texture("wagon"), "x": float(st["x"]), "z": float(st["z"]), "h": float(pd["wagon"]), "flip": dir < 0.0, "tint": tint})
		out.append({"key": key + "_trader", "kind": "caravan", "tex": SpriteArt.hero("human", "rogue", RoadsideArt.coat(st)), "x": float(st["x"]) + 1.15 * dir, "z": float(st["z"]) + 0.1, "h": float(pd["trader"]), "flip": dir < 0.0, "tint": tint})
		if st.has("family"):   # the house's own: its banner on the wagon, and the guard it hired behind
			out.append_array(RoadsideArt.family_props(st, key, dir, pd, tint))
	var i := 0
	var deep := float(pd["stall_deep"])   # the stall looks south, its trader beside it
	for stl in GameNightLife.stalls_in(d, view) + GameTownLife.stalls_in(d, view):
		var sx := float(int(stl["x"])) + 0.5
		var sz := float(int(stl["z"])) + 0.5
		out.append({"key": "stall%d" % i, "kind": "stall", "tex": World3DView.Art.stall_texture(), "x": sx, "z": sz + deep * 0.5, "h": float(pd["stall"]) * 0.8, "deep": deep, "tint": tint})
		out.append({"key": "stall%d_trader" % i, "kind": "stall", "tex": SpriteArt.hero("human", "rogue", Color(0.8, 0.55, 0.2)), "x": sx + 1.0, "z": sz + deep * 0.5, "h": float(pd["trader"]), "tint": tint})
		i += 1
	for f in GameTownLife.fires_in(d, view) + GameTownGuard.fires_in(d, view):
		out.append({"key": "fest%d_%d" % [int(f["x"]), int(f["z"])], "kind": "fire", "tex": RoadsideArt.glyph_texture("campfire"), "x": float(int(f["x"])) + 0.5, "z": float(int(f["z"])) + 0.5, "h": float(pd["fire"]) * 1.4})
	for t in GameTrials.sites(d):
		if not view.has_point(Vector2i(int(t["x"]), int(t["z"]))):
			continue
		var c := Vector2(float(int(t["x"])) + 0.5, float(int(t["z"])) + 0.5)
		var n := int(pd["stones"])
		for k in n:
			var a := TAU * float(k) / float(n)
			out.append({"key": "site%s_%d" % [t["id"], k], "kind": "site", "tex": RoadsideArt.glyph_texture("standing_stone"), "x": c.x + cos(a) * float(pd["ring"]), "z": c.y + sin(a) * float(pd["ring"]), "h": float(pd["stone"]), "tint": tint})
		var mtex: Texture2D = SpriteArt.master(str(t["id"]))
		if mtex == null:
			mtex = SpriteArt.creature(str(t["master_id"]))
		out.append({"key": "site%s_master" % t["id"], "kind": "site", "tex": mtex, "x": c.x, "z": c.y, "h": float(pd["master"]), "tint": tint})
	for g in GateArt.in_view(d, view):
		var gr: Rect2i = g["rect"]
		var gt: Texture2D = GateArt.texture_of(d, str(g["id"]))
		if gt != null:
			out.append({"key": "gate_%s" % g["id"], "kind": "gate", "tex": gt, "x": float(gr.position.x) + float(gr.size.x) * 0.5, "z": float(gr.end.y) - 0.6, "deep": float(pd["gate_deep"]),   # (its front just behind the middle of the passage, so who stands in it is seen)
				"h": float(gr.size.x) * float(gt.get_height()) / maxf(1.0, float(gt.get_width())), "tint": tint})
	for k in GameBoat.docks_in(d, view.grow(4)):   # the ferry's landing stages
		var kp := Vector2(k["water"]) + Vector2(k["water"] - k["shore"]) + Vector2(0.5, 0.5)   # (a tile further out than from above, clear of the bank's side)
		out.append({"key": "dock_%s" % k["id"], "kind": "dock", "tex": BoatArt.dock_texture(), "x": kp.x, "z": kp.y, "h": BoatArt.DOCK_H, "tint": tint})
	for m in GameAirship.masts_in(view.grow(6), d):   # the towns' mooring masts, and the family's airship at hers
		var ml := AirshipArt.at_mast(d, str(m["town"]))
		out.append({"key": "mast_%s" % m["town"], "kind": "airship", "tex": ml["tex"], "x": float(int(m["x"])) + 0.5, "z": float(int(m["z"])) + 0.9, "h": float(ml["prop_h"]), "tint": tint})
	out.append_array(World3DView.entrance_props(view, tint))
	out.append_array(WatchArt.props(d, view.grow(4), tint))   # boards and smoke in a town of the house's that has fallen
	out.append_array(KingdomArt.props(d, view.grow(4), tint))   # the family's banner on the gate towers of its towns (none without one)
	out.append_array(FestivalArt.props(d, view, tint))   # a festival's stands, tables, lanterns and bunting
	out.append_array(SettleArt.props(d, view, tint))   # the fire, cart and smoke of its settlements
	out.append_array(WorksArt.props(d, view, tint))   # and their wells, granaries and way-houses
	for p in out:
		if str(p["kind"]) == "caravan":   # (drawn going east, or flipped west: which of the two is left on the screen is the view's)
			p["flip"] = view3d.goes_left(Vector2(-1.0 if bool(p["flip"]) else 1.0, 0.0))
	return out


## Where the head of the keeper of the shop the heir is in is drawn, when they have a quest for the heir (their words and their sign go over it).
func _note_keeper(head: Vector2) -> void:
	var who := GameNpcQuests.keeper(app.dynasty, sb.space)
	if not who.is_empty() and (_bubbles.has(str(who["id"])) or GameNpcQuests.sign_of(app.dynasty, str(who["id"])) != ""):
		_bubble_pos[str(who["id"])] = head


## The figures of an interior or a realm's arrival ground in 2.5D (batch 3): the person who works there, the realm's wildlife, its
## warden and the party, and the heir, standing on the room's floor in full light, as `_paint_interior` draws them from above.
func _figures_3d_room() -> Array:
	var d: GameDynasty = app.dynasty
	var fig_h := float(setting("figure_tiles")) * World3DView.figure_scale("person_scale")
	var out: Array = []
	_bubble_pos.clear()
	var service: Dictionary = GameVillagers.data()["service"].get(str(GameSpaces.space(sb.space).get("layout", "")), {})
	for pr in GamePeople.in_space(sb.space):
		if service.is_empty():
			break
		var t := GamePeople.cell_of(pr)
		var tex: Texture2D = SpriteArt.hero(str(service["race"]), str(service["class"]), Color.html(str(service["color"])))
		if tex != null:
			out.append({"key": "person_%s" % pr.get("id", "%d,%d" % [t.x, t.y]), "tex": tex, "x": float(t.x) + 0.5, "z": float(t.y) + 0.5,
				"h": fig_h * GameVillagers.scale_of(str(service["race"])), "flip": false, "tint": Color.WHITE})
			_note_keeper(Vector2(0, BAR) + view3d.project(float(t.x) + 0.5, float(t.y) + 0.5, view3d.stand_y(float(t.x) + 0.5, float(t.y) + 0.5) + fig_h * GameVillagers.scale_of(str(service["race"]))))
	for k in GameFamilyHome.indoors(d) if sb.space == GameGoal.house_space() else []:   # the heir's family at home
		var ktex := _villager_tex(k)
		if ktex == null:
			continue
		var kh := fig_h * float(k["scale"])
		var lies: bool = k["asleep"]
		out.append({"key": "r%s" % k["id"], "tex": ktex if lies else _shown(_villager_frames(k), ktex, "v%s" % k["id"], Vector2(k["cell"])), "x": k["x"], "z": k["z"], "h": kh * (0.9 if lies else 1.0),
			"flip": not lies and _villager_flip(k, false), "tint": Color.WHITE, "lift": 0.05 if lies else 0.0, "lie": lies})
		_bubble_pos[str(k["id"])] = Vector2(0, BAR) + view3d.project(k["x"], k["z"], view3d.stand_y(k["x"], k["z"]) + (0.4 if lies else kh))
	var realm := sb.realm_here()
	if realm != "":
		for a in sb.denizens:
			var ctex: Texture2D = SpriteArt.creature(str(a["id"]))
			if ctex == null:
				continue
			var key := "c%s" % a["uid"]
			var gp := _gpos(key, "creature", float(a["x"]), float(a["z"]))
			var w := minf(ctex.get_width() * float(setting("creature_pixel")) / 16.0, float(setting("creature_max_tiles"))) * World3DView.figure_scale("creature_scale")
			out.append({"key": key, "tex": _shown(SpriteArt.creature_frames(str(a["id"])), ctex, key, Vector2(float(a["x"]), float(a["z"]))), "x": gp.x, "z": gp.y,
				"h": w * float(ctex.get_height()) / float(ctex.get_width()), "flip": _faces_right_3d(key, float(a["x"]), float(a["z"])), "tint": Color.WHITE, "lift": _lift(key, 1.0), "creature": a})
		for a in sb.companions:
			var ptex: Texture2D = _party_figure(str(a["id"]))
			if ptex == null:
				continue
			var key := "p%s" % a["id"]
			var gp := _gpos(key, "companion", float(a["x"]), float(a["z"]))
			out.append({"key": key, "tex": _shown(_party_frames(str(a["id"])), ptex, key, Vector2(float(a["x"]), float(a["z"]))), "x": gp.x, "z": gp.y,
				"h": fig_h * _party_scale(str(a["id"])), "flip": not _faces_right_3d(key, float(a["x"]), float(a["z"])), "tint": Color.WHITE, "lift": _lift(key, 1.0)})
		var w: Dictionary = GameRealmLife.warden(realm)
		var wc := GameRealmLife.warden_cell(realm)
		var wtex: Texture2D = SpriteArt.hero(str(w["race"]), str(w["class"]), Color.html(str(w["color"])))
		if wtex != null:
			out.append({"key": "warden", "tex": wtex, "x": float(wc.x) + 0.5, "z": float(wc.y) + 0.5, "h": fig_h * GameVillagers.scale_of(str(w["race"])), "flip": false, "tint": Color.WHITE})
	out.append_array(_kept_figures(func(_t: Vector2i) -> Color: return Color.WHITE))
	var tex: Texture2D = SpriteArt.figure(d.heir)
	if tex != null:
		var hp := Vector2(sb.heir) + heir_off + Vector2(0.5, 0.5)
		out.append({"key": "heir", "tex": _shown(SpriteArt.figure_frames(d.heir), tex, "heir", Vector2(sb.heir)), "x": hp.x, "z": hp.y,
			"h": fig_h * GameVillagers.scale_of(d.heir.race_id), "flip": _face_x() < 0, "tint": Color.WHITE, "lift": _lift("heir", 1.0), "xray": true})
	return out


## What stands in a realm's arrival ground besides the figures: the return gate's arch over the way in.
func _room_props_3d() -> Array:
	var realm := sb.realm_here()
	if realm == "":
		return []
	var arch: Texture2D = GateArt.arrival_arch(realm)
	if arch == null:
		return []
	var w := 3.0
	return [{"key": "return_gate", "kind": "gate", "tex": arch, "x": 0.5, "z": 0.95, "h": w * float(arch.get_height()) / maxf(1.0, float(arch.get_width()))}]


## The kept creatures sent along and the raised dead (GameSandbox.followers), as 2.5D figures (the same art and frames as a wild one): on the open world and
## on the floor of any interior they are in, tinted by `tint_of` their tile. `xray` in a dungeon or a mine, whose walls would hide them.
func _kept_figures(tint_of: Callable, xray: bool = false) -> Array:
	var out: Array = []
	for a in sb.followers():
		var tex := _kept_tex(a)
		if tex == null or a.has("aboard"):
			continue   # (one aboard the family's boat is drawn in her: _crew)
		var key := _kept_key(a)
		var gp := _gpos(key, "creature", float(a["x"]), float(a["z"]))
		var w := minf(tex.get_width() * float(setting("creature_pixel")) / 16.0, float(setting("creature_max_tiles"))) * World3DView.figure_scale("creature_scale")
		var f := {"key": key, "tex": _shown(_kept_frames(a), tex, key, Vector2(float(a["x"]), float(a["z"]))), "x": gp.x, "z": gp.y,
			"h": w * float(tex.get_height()) / float(tex.get_width()), "flip": _faces_right_3d(key, float(a["x"]), float(a["z"])), "tint": tint_of.call(Vector2i(floori(float(a["x"])), floori(float(a["z"])))), "lift": _lift(key, 1.0)}
		if xray:
			f["xray"] = true
		out.append(f)
	return out


## The figures of the open world for the 2.5D view, as World3DView.set_figures wants them: the heir, the companions, the creatures (and
## the landmarks' dwellers) and the villagers and gate guards out of doors, from the same SpriteArt pictures and frames as from above,
## at their glided places, facing the way they move, dimmed at night. The heads of those who speak are noted for their bubbles.
func _figures_3d(look: Dictionary) -> Array:
	var d: GameDynasty = app.dynasty
	var light := float(look["light"])
	var tint := World3DView.figure_tint(Color.WHITE.darkened(float(setting("night_dim")) * (1.0 - light)), look)
	var fig_h := float(setting("figure_tiles")) * World3DView.figure_scale("person_scale")
	var out: Array = []
	var near := view3d.camera_side() if view3d != null else Vector2i(1, 1)   # the way to the camera: what is in front of what
	_bubble_pos.clear()
	var tex: Texture2D = SpriteArt.figure(d.heir)
	if tex != null:
		var hp := Vector2(sb.heir) + heir_off + Vector2(0.5, 0.5)
		var ride := _riding()
		var up := 0.0
		if not ride.is_empty():   # the mount under the rider, set a hair behind them so the rider is drawn in front
			var k := World3DView.figure_scale("creature_scale")
			up = float(ride["seat"]) * k + float(ride["fly"])
			out.append({"key": "mount", "tex": ride["tex"], "x": hp.x - 0.02 * near.x, "z": hp.y - 0.02 * near.y, "h": float(ride["h"]) * k, "flip": _face_x() >= 0, "tint": tint,
				"lift": _lift("heir", 1.0) + float(ride["fly"]), "xray": not ride.has("front")})
			if ride.has("front"):   # the boat's near side, over the feet of those in her
				out.append({"key": "boat_front", "tex": ride["front"], "x": hp.x + 0.02 * near.x, "z": hp.y + 0.02 * near.y, "h": float(ride["h"]) * k, "flip": _face_x() >= 0, "tint": tint, "lift": _lift("heir", 1.0)})
		for m in _crew():   # those aboard the boat with the heir, on her seats (the boat's own scale, like her width)
			var right := World3DView.basis_of(float(World3DView.setting("yaw")) + (view3d.turned_deg if view3d != null else 0.0), 0.0).x   # (along the boat's picture, which faces the camera)
			var mp := hp + Vector2(right.x, right.z) * float(m["dx"]) * World3DView.figure_scale("creature_scale") - Vector2(0.01, 0.01) * Vector2(near)
			out.append({"key": m["key"], "tex": m["tex"], "x": mp.x, "z": mp.y, "h": float(m["h"]) * World3DView.figure_scale(m["scale"]), "flip": m["flip"], "tint": tint,
				"lift": _lift("heir", 1.0) + up + (view3d.stand_y(hp.x, hp.y) - view3d.stand_y(mp.x, mp.y) if view3d != null else 0.0)})   # (level with the heir, beside a bank too)
		out.append({"key": "heir", "tex": _shown(SpriteArt.figure_frames(d.heir), tex, "heir", Vector2(sb.heir)), "x": hp.x, "z": hp.y,
			"h": fig_h * GameVillagers.scale_of(d.heir.race_id) * _crouch(), "flip": _face_x() < 0, "tint": tint, "lift": _lift("heir", 1.0) + World3DView.storey_lift(sb.storey()) + up, "xray": true})
	for a in sb.companions:
		var ptex: Texture2D = _party_figure(str(a["id"]))
		if ptex == null or a.has("aboard"):   # (aboard the boat: `_crew`)
			continue
		var key := "p%s" % a["id"]
		var gp := _gpos(key, "companion", float(a["x"]), float(a["z"]))
		var pride := _riding_of(str(a["id"]))
		var pup := 0.0
		if not pride.is_empty():   # a companion's mount under them, as the heir's
			var k := World3DView.figure_scale("creature_scale")
			pup = float(pride["seat"]) * k + float(pride["fly"])
			out.append({"key": "m" + key, "tex": pride["tex"], "x": gp.x - 0.02 * near.x, "z": gp.y - 0.02 * near.y, "h": float(pride["h"]) * k, "flip": _faces_right_3d(key, float(a["x"]), float(a["z"])), "tint": tint,
				"lift": _lift(key, 1.0) + float(pride["fly"]), "xray": true})
		_busy(a)
		out.append({"key": key, "tex": _shown(_party_frames(str(a["id"])), ptex, key, Vector2(float(a["x"]), float(a["z"]))), "x": gp.x, "z": gp.y,
			"h": fig_h * _party_scale(str(a["id"])), "flip": not _faces_right_3d(key, float(a["x"]), float(a["z"])), "tint": tint, "lift": _lift(key, 1.0) + pup, "xray": true})
	out.append_array(_kept_figures(func(_t: Vector2i) -> Color: return tint))
	for a in sb.creatures + sb.landmark_dwellers() + GameHomeGuard.figures(sb):
		if not GameWeatherFx.seen_by_heir(d, sb.heir_point(), float(a["x"]), float(a["z"])):
			continue   # out in the fog past the heir's sight
		var ctex: Texture2D = SpriteArt.creature(str(a["id"]))
		if ctex == null:
			continue
		var key := "c%s" % a["uid"]
		var stands := GameBeastLife.stance(sb, a)
		var gp := _gpos(key, "creature", stands.x, stands.y)
		var w := minf(ctex.get_width() * float(setting("creature_pixel")) / 16.0, float(setting("creature_max_tiles"))) * World3DView.figure_scale("creature_scale") * float(a.get("scale", 1.0)) * GameBeastLife.size_of(a)
		var flip := _faces_right_3d(key, float(a["x"]), float(a["z"]))
		if _brawls(key, a):
			_east[key] = view3d.unturned(Vector2.from_angle(float(a["heading"]))).x > 0.0
			flip = _east[key]
		out.append({"key": key, "tex": _shown(SpriteArt.creature_frames(str(a["id"])), ctex, key, Vector2(float(a["x"]), float(a["z"]))), "x": gp.x, "z": gp.y,
			"h": w * float(ctex.get_height()) / float(ctex.get_width()), "low": GameBeastLife.low(a), "flip": flip, "tint": tint, "lift": _lift(key, 1.0), "creature": a})
	var centre := Vector2(sb.heir) + Vector2(0.5, 0.5)
	var wr := view3d.view_radius()
	if not opening:   # (`open_step` sees to them)
		_warm_trips(centre, wr)
	var live := DropArt.motion_on()
	for w in GameVillagers.walkers_near(d, centre.x, centre.y, wr, GameDay.hour(d)) + GameTownGuard.walkers(sb, centre.x, centre.y, wr) + GameQuestRoad.people(sb, centre.x, centre.y, wr):
		var vtex := _villager_tex(w)
		if vtex == null:
			continue
		var key := "v%s" % w["id"]
		var gp := _gpos(key, "villager", float(w["x"]), float(w["z"]))
		var vh := fig_h * float(w["scale"])
		var joy := FestivalArt.mirth(str(w.get("act", "")), str(w["id"]), d.world_seconds, live)
		out.append({"key": key, "tex": _shown(_villager_frames(w), vtex, key, Vector2(float(w["x"]), float(w["z"]))), "x": gp.x, "z": gp.y,
			"h": vh, "flip": _villager_flip(w, view3d.goes_left(Vector2(int(w["dx"]), 0))) != bool(joy["turn"]), "tint": tint, "lift": _lift(key, 1.0) + float(joy["lift"])})
		_bubble_pos[str(w["id"])] = Vector2(0, BAR) + view3d.project(gp.x, gp.y, view3d.stand_y(gp.x, gp.y) + vh)
	out.append_array(_residents_3d(tint, fig_h))
	return out


## Puts things to draw ([the row they stand in, ...]) in the order they are drawn, the furthest back first. Two in the same row keep the order they
## came in: left to the sort they changed places whenever anyone else came into view.
static func _by_row(items: Array) -> void:
	for i in items.size():
		(items[i] as Array).append(i)
	items.sort_custom(func(p, q): return p[0] < q[0] or (p[0] == q[0] and p.back() < q.back()))


## How tall the heir is drawn: a little less while they sneak.
func _crouch() -> float:
	return float(GameSneak.data()["look"]["crouch"]) if sb.sneaking else 1.0


## Whether a creature brawls with another (GameBeastLife): it faces its foe (the caller turns it) and is never still.
func _brawls(key: String, a: Dictionary) -> bool:
	if str(a.get("mode", "")) != "brawl":
		return false
	_moved_at[key] = float(Time.get_ticks_msec()) / 1000.0
	return true


## Where a creature is drawn just now, in tiles (SneakArt).
func _creature_at(uid: Variant, x: float, z: float) -> Vector2:
	return _gpos("c%s" % uid, "creature", x, z)


## The people inside the town buildings whose roofs are lifting (GameVillagers: those at home at this hour, where they stand, and by
## night lying in their beds), as the view from above draws them over a building's inside.
func _residents_3d(tint: Color, fig_h: float) -> Array:
	var d: GameDynasty = app.dynasty
	var out: Array = []
	var hour := GameDay.hour(d)
	var night := GameDay.is_night(d)
	var at := Vector2(sb.heir) + heir_off + Vector2(0.5, 0.5)
	var lie_lift := float(World3DView.setting("residents")["lie_lift"])
	var floor_lift := float(World3DView.setting("buildings")["floor_lift"])
	for found in GameTown.in_rect(view3d.visible_tiles):
		if view3d.building_alpha(found, at) >= 1.0:
			continue
		var b := GameFamilyHome.lived_in(d, found)
		var who: Array = GameVillagers.residents(b)
		for i in who.size():
			var r: Dictionary = who[i]
			if not GameVillagers.present(d, b, i, hour):
				continue
			var tex := _villager_tex(r)
			if tex == null:
				continue
			var sp: Dictionary = GameVillagers.spot(b, i, hour, night)
			var cellv: Vector2i = sp["cell"]
			var key := "r%s" % r["id"]
			var bx := float(int(b["x"]))
			var bz := float(int(b["z"]))
			if bool(sp["asleep"]):   # lying along the bed (two tiles long, a tile deep), head to the west
				out.append({"key": key, "tex": tex, "x": bx + float(cellv.x) + 1.0, "z": bz + float(cellv.y) + 0.5, "h": fig_h * 0.9 * float(r["scale"]),
					"flip": false, "tint": tint, "lift": lie_lift, "lie": true})
				if r.has("look"):
					_bubble_pos[str(r["id"])] = Vector2(0, BAR) + view3d.project(bx + float(cellv.x) + 1.0, bz + float(cellv.y) + 0.2, view3d.stand_y(bx + float(cellv.x) + 1.0, bz + float(cellv.y) + 0.5) + lie_lift)
			else:
				var fx := bx + float(cellv.x) + 0.5
				var fz := bz + float(cellv.y) + 0.85
				out.append({"key": key, "tex": _shown(_villager_frames(r), tex, "v%s" % r["id"], Vector2(b["x"], b["z"]) + Vector2(cellv)),
					"x": fx, "z": fz, "h": fig_h * float(r["scale"]), "flip": _villager_flip(r, false), "tint": tint, "lift": floor_lift})
				_bubble_pos[str(r["id"])] = Vector2(0, BAR) + view3d.project(fx, fz, view3d.stand_y(fx, fz) + fig_h * float(r["scale"]))
	return out


## The towns' walkers (GameVillagers.walkers_near) need the daily trip of every resident of a town (GameVillagers.trip_of, a way
## GamePath finds, worked out the first time it is asked and kept): asked all at once, the first time a town came within the walkers'
## `radius` of `centre`, they took seconds in one frame (2.6 s in the 2.5D view, which sees further than the view from above, at the
## family plot in the phone layout). So while a town is within `trip_warm_tiles` more than that, its trips are worked out one after
## another ahead of need, `trip_cells` cells of the way looked at a frame (one way can be hundreds). It only reads (no die, nothing saved), and once a town's trips are all known it costs nothing.
## A far town takes `trip_cells_far`, and those of its people not worked out yet are indoors (GameVillagers.not_yet).
## `cells` over 0 looks at that many instead. Returns whether there was anything left to work on.
func _warm_trips(centre: Vector2, radius: float, cells: int = 0) -> bool:
	var d: GameDynasty = app.dynasty
	var reach := radius + float(GameTown.setting("max_reach")) + float(setting("trip_warm_tiles"))
	for place in GameTown.towns() + GameTown.far_ids():
		var far := GameFarTravel.is_far_town(str(place))   # (a town of the far world may be come to with no warning, so its ways are looked for faster)
		if Vector2(GameTown.middle(str(place))).distance_to(centre) > reach:
			continue
		var feast := GameFestivalWalk.today(d, str(place))   # (a festival's day is another day out: GameFestivalWalk)
		var tk := "%d|%s" % [d.seed_value, place] + ("|%d" % GameVillagers.forgets if far else "") + ("|feast%d|%d" % [GameDay.day_number(d), GameFestivalWalk.resets] if feast else "")   # (a far town let go is worked out again)
		if _trips_warm.has(tk):
			continue
		if feast and GameFestivalWalk.prepare(d, str(place)):
			return true
		var homes := GameTown.buildings(str(place))
		if far:   # (those who live by the heir first)
			homes = homes.duplicate()
			homes.sort_custom(func(p, q): return Vector2(p["door"]).distance_squared_to(centre) < Vector2(q["door"]).distance_squared_to(centre))
		for b in homes:
			if str(b["kind"]) in ["family", "board"] or not GameFestivalWalk.out_of(d, b):
				continue
			for i in GameVillagers.residents(b).size():
				var key := "%s|%s|%d" % [tk, b["id"], i]
				if _trips_warm.has(key):
					continue
				if GameVillagers.trip_ahead(d, b, i, cells if cells > 0 else int(setting("trip_cells_far" if far else "trip_cells"))):
					_trips_warm[key] = true
				return true
		_trips_warm[tk] = true   # every trip of this town is known
	return false


## Works on the trips of the people the first view may show for `ms`: true once they are all known.
func _all_warm(ms: float) -> bool:
	var until := Time.get_ticks_usec() + int(ms * 1000.0)
	var half := (Vector2(size.x, size.y - BAR) / (2.0 * _cell()) + Vector2(3, 3)).length()
	while Time.get_ticks_usec() < until:
		if not _warm_trips(Vector2(sb.heir) + cam, half + 16.0 - float(setting("trip_warm_tiles")), 200):   # (the towns the first view can show; those further off on the way, as ever)
			return true
	return false


## The loot lying where the dead fell in sight, for the 2.5D view to draw as small models by its shape, in its rarity's colour, a beam
## over the rare (the camp, caravans, stalls, trial sites, waygates and entrances are the view's props since batch 3: `_props_3d`).
func _markers_3d() -> Array:
	var out: Array = []
	for p in _drops_3d():
		out.append({"kind": "drop", "x": float(p["x"]), "z": float(p["z"]), "shape": GameDrops.shape_of(p), "color": DropArt.color_of(p), "beam": GameDrops.beams(p),
			"uid": int(p["uid"]), "until": float(p["until"])})
	return out


## The drops lying within the 2.5D view's tiles.
func _drops_3d() -> Array:
	var view: Rect2i = view3d.visible_tiles
	return GameDrops.lying(app.dynasty).filter(func(p): return view.has_point(Vector2i(floori(float(p["x"])), floori(float(p["z"])))))


## Where each drop's rarity word goes over the 2.5D view, as from above (only once a tile is `label_min_cell` pixels wide), and how much
## of it shows (blinking with its drop, DropArt.blink_alpha, at `seconds` of DropArt.clock, below 0 now, with the view's `motion`):
## [{drop, at (in the screen's map, so with `origin`), alpha}]. The word stays still while its drop bobs, as from above.
func drop_tags_3d(seconds: float = -1.0) -> Array:
	var v := view3d
	var out: Array = []
	if v == null or sb.space != "world" or v.px_per_unit < float(GameDrops.setting("label_min_cell")):
		return out
	var t := DropArt.clock() if seconds < 0.0 else seconds
	var live := v.motion
	var now: float = app.dynasty.world_seconds
	for p in _drops_3d():
		var x := float(p["x"])
		var z := float(p["z"])
		out.append({"drop": p, "at": Vector2(0, BAR) + v.project(x, z, v.stand_y(x, z)) + Vector2(0, v.px_per_unit * 0.43),
			"alpha": DropArt.blink_alpha(float(p["until"]) - now, t, live)})
	return out


## Where each signpost's name tag goes over the 2.5D view: the posts `RoadsideArt.tags_near` the heir shows from above (on the ground
## floor of the open world only, as from above), each with its bottom middle over the top of its post's card: [{post, alpha, at (in
## the screen's map)}].
func signpost_tags_3d() -> Array:
	var v := view3d
	var out: Array = []
	if v == null or sb.space != "world" or sb.storey() != 0:
		return out
	var post_h := float(World3DView.setting("decor")["standing"]["signpost"])
	for t in RoadsideArt.tags_near(app.dynasty, sb.heir_point()):
		var pos: Vector2 = t["pos"]
		out.append({"post": t["post"], "view": t["view"], "alpha": t["alpha"], "at": Vector2(0, BAR) + v.project(pos.x, pos.y, v.stand_y(pos.x, pos.y) + post_h) - Vector2(0, 2.0)})
	return out


## Where the goal's arrow goes over the 2.5D view: its tile's middle projected at its ground (or, out of the chunks' tiles, at the
## focus's height: the view is orthographic, so it still lies the right way on the screen), and GoalView.mark_at of it, the marker over
## the tile or the arrow at the edge: {tile, p, mark} (in the screen's map), {} for no goal, a map pin (which wins) or off the open world.
func goal_mark_3d() -> Dictionary:
	var v := view3d
	if v == null or sb.space != "world":
		return {}
	var tile := GoalView.world_tile(app.dynasty)
	if tile == GameGoal.NONE:
		return {}
	var gx := float(tile.x) + 0.5
	var gz := float(tile.y) + 0.5
	var gy := v.stand_y(gx, gz) if v.visible_tiles.has_point(tile) else v.focus.y
	var origin := Vector2(0, BAR)
	var p := origin + v.project(gx, gz, gy)
	return {"tile": tile, "p": p, "mark": GoalView.mark_at(p, GoalView.world_rect(overlay, origin, goal_area()))}


## The part of the map the goal's arrow and its words keep to: all of it but the strip of a pad's hints along its foot.
func goal_area() -> Vector2:
	return Vector2(size.x, size.y - BAR - (app.pad.strip_h() if "pad" in app and app.pad != null else 0.0))


## What is drawn over the 2.5D view: the route and the mark where a click walks to, the creatures' level tags, the speech bubbles, the
## drops' rarity words, the signposts' name tags, the goal's arrow and a click's name tag, each placed with World3DView.project (the
## night's light and tint are the 3D view's own).
func _paint_3d(c: Control, origin: Vector2, colors: Dictionary) -> void:
	var v := view3d
	var cell: float = v.px_per_unit
	for t in sb.route:
		var rt: Vector2i = t
		if not v.visible_tiles.has_point(rt):   # (a long way: the ground of the tiles off the screen is not asked for)
			continue
		c.draw_circle(origin + v.project(float(rt.x) + 0.5, float(rt.y) + 0.5, v.stand_y(float(rt.x) + 0.5, float(rt.y) + 0.5)), maxf(2.0, cell * 0.12), _rgb(colors["route"]))
	if move_marker.active:
		var mt := Vector2(move_marker.tile) + Vector2(0.5, 0.5)
		move_marker.paint(c, origin + v.project(mt.x, mt.y, v.stand_y(mt.x, mt.y)), cell, _rgb(colors["route"]))
	var tags: Array = []
	for f in _last_figures:
		if f.has("creature") and GameSandbox.level_of(f["creature"]) > 0:
			var head: Vector2 = origin + v.project(float(f["x"]), float(f["z"]), v.stand_y(float(f["x"]), float(f["z"])) + float(f["h"]) * float(f.get("low", 1.0)))
			tags.append([head + Vector2(0, cell * 0.75 - 2.0), f["creature"]])
	_paint_level_tags(c, tags, cell)
	RaidArt.paint(c, sb, cell, func(key: String, kind: String, x: float, z: float, tall: float) -> Vector2:
		var at := _gpos(key, kind, x, z)
		return origin + v.project(at.x, at.y, v.stand_y(at.x, at.y) + tall * World3DView.figure_scale("creature_scale" if kind == "creature" else "person_scale")), _tag_font().y + 4.0)
	BeastArt.paint(c, sb, cell, func(x: float, z: float, tall: float, _creature: bool) -> Vector2:
		return origin + v.project(x, z, v.stand_y(x, z) + tall * World3DView.figure_scale("creature_scale")), _creature_at, SneakArt._tall, _tag_font().y + 4.0)
	SneakArt.paint(c, sb, cell, func(x: float, z: float, tall: float, creature: bool) -> Vector2:
		return origin + v.project(x, z, v.stand_y(x, z) + tall * World3DView.figure_scale("creature_scale" if creature else "person_scale")), _creature_at, Vector2(sb.heir) + heir_off + Vector2(0.5, 0.5), _tag_font().y + 4.0, _tag_font().x + 1)
	var heir_at := Vector2(sb.heir) + heir_off + Vector2(0.5, 0.5)
	FamilyArt.paint_names(c, app.dynasty, _bubble_pos, _bubbles, origin + v.project(heir_at.x, heir_at.y, v.stand_y(heir_at.x, heir_at.y)), cell)
	_paint_bubbles(c)
	_paint_signs(c, origin + v.project(heir_at.x, heir_at.y, v.stand_y(heir_at.x, heir_at.y)), cell)
	if GameUnderworld.here(sb):
		_paint_signs_below(c, origin + v.project(heir_at.x, heir_at.y, v.stand_y(heir_at.x, heir_at.y)), cell, func(pr: Dictionary) -> Vector2:
			var at := Vector2(float(pr["x"]) + 0.5, float(pr["z"]) + 0.5)
			return origin + v.project(at.x, at.y, v.stand_y(at.x, at.y) + float(setting("figure_tiles")) * World3DView.figure_scale("person_scale") * GameVillagers.scale_of(str(pr["race"]))))
	if GameDungeons.is_dungeon(sb.space):
		_paint_trap_signs(c, cell, func(x: float, z: float) -> Vector2: return origin + v.project(x, z, v.stand_y(x, z)))
	for t in drop_tags_3d():   # the drops' rarity words, the signposts' tags and the goal's arrow, as from above
		DropArt.paint_tag(c, t["drop"], t["at"], float(t["alpha"]))
	for t in signpost_tags_3d():
		RoadsideArt.paint_tag(c, t["view"], t["at"], float(t["alpha"]), RoadsideArt.tag_font_size(zoom))
	var gm := goal_mark_3d()
	if not gm.is_empty():
		GoalView.paint_world_at(c, gm["p"], sb.heir, Vector2(0, BAR), goal_area(), cell)
	if mode == "build":   # the piece's cell (or the house's plot) at the storey being built on, green where it may go
		var lift := World3DView.storey_lift(sb.build_level)
		var cell_t: Vector2i = sb.heir + facing_dir
		var legal := sb.build_check(build_kind, facing_dir.x, facing_dir.y) == ""
		var gc := Color(0.3, 0.9, 0.4, 0.9) if legal else Color(0.95, 0.3, 0.3, 0.9)
		_paint_cell_3d(c, origin, Rect2i(cell_t, Vector2i.ONE), lift, gc, true)
		if house_preview:
			var sz: Array = sb.house_sizes()[house_size]
			_paint_cell_3d(c, origin, sb.house_rect(int(sz[0]), int(sz[1]), facing_dir.x, facing_dir.y), lift, Color(0.95, 0.85, 0.3, 0.9), false)
	var name_at := func(pt: Vector2) -> Vector2: return origin + v.project(pt.x, pt.y, v.stand_y(pt.x, pt.y) + float(setting("figure_tiles"))) - Vector2(0, 6.0)
	_paint_raider_name(c, name_at)
	if not _name_tag.is_empty():
		if int(_name_tag["until"]) < Time.get_ticks_msec():
			_name_tag = {}
		else:
			_paint_tag_at(c, name_at.call(_name_tag["point"]), str(_name_tag["text"]))
			queue_redraw()


## A rectangle of tiles outlined on the 2.5D view at `lift` over the ground (each corner on its own column), filled faintly when `fill`.
func _paint_cell_3d(c: Control, origin: Vector2, r: Rect2i, lift: float, col: Color, fill: bool) -> void:
	var v := view3d
	var pts := PackedVector2Array()
	for k in [Vector2(r.position), Vector2(r.end.x, r.position.y), Vector2(r.end), Vector2(r.position.x, r.end.y)]:
		var q: Vector2 = k
		var gy := v.stand_y(clampf(q.x, float(r.position.x), float(r.end.x) - 0.01), clampf(q.y, float(r.position.y), float(r.end.y) - 0.01))
		pts.append(origin + v.project(q.x, q.y, gy + lift + 0.02))
	if fill:
		c.draw_colored_polygon(pts, Color(col.r, col.g, col.b, 0.25))
	pts.append(pts[0])
	c.draw_polyline(pts, col, maxf(2.0, v.px_per_unit * 0.08))


## What is drawn over the tiles: the night's tint, the route, creatures, companions, the build ghost, the heir and the touch stick.
func _paint(c: Control) -> void:
	if glow_layer != null:
		glow_layer.queue_redraw()   # the lights and the sky are drawn with the overlay (also when the screen is held still)
		sky_layer.queue_redraw()
	var d: GameDynasty = app.dynasty
	var area := Vector2(size.x, size.y - BAR)
	var origin := Vector2(0, BAR)
	var cell := _cell()
	var colors: Dictionary = GameSandbox.data()["colors"]
	var look := GameDay.look(d)
	var centre := Vector2(sb.heir) + cam
	if in_3d():
		_paint_3d(c, origin, colors)
		_paint_stick(c, origin, area)
		return
	if sb.space == "world":
		WorldLook.paint_grade(c, Rect2(origin, area), look)   # the sun's warmth by day, the night's tint as the light fails (indoors: no night, and none of the open world's route, creatures or companions to draw)
	var outdoors := sb.space == "world"   # indoors none of the open world's route, creatures or companions is on this floor
	var roams := outdoors or GameUnderworld.here(sb)   # where a click walks a long way
	for i in range(sb.route.size() if roams else 0):
		var rp := origin + (Vector2(sb.route[i]) + Vector2(0.5, 0.5) - centre) * cell + area * 0.5
		if not Rect2(origin, area).grow(cell).has_point(rp):
			continue
		c.draw_circle(rp, maxf(2.0, cell * 0.12), _rgb(colors["route"]))
	if roams and move_marker.active:
		move_marker.paint(c, origin + (Vector2(move_marker.tile) + Vector2(0.5, 0.5) - centre) * cell + area * 0.5, cell, _rgb(colors["route"]))   # where a click walks to
	if outdoors:
		SkyLife.paint_prints(c, d, sb.prints, origin, area, centre, cell)   # footprints in the snow (the look only)
		_paint_standing(c, origin, area, centre, cell, colors, float(look["light"]))
		GoalView.paint_world(c, d, origin, area, centre, cell, goal_area())   # the goal arrow (a map pin wins over it)
	elif GameUnderworld.here(sb):
		_paint_under(c, origin, area, centre, cell, colors)
	elif GameDelve.in_mine(sb):
		_paint_mine(c, origin, area, centre, cell, colors)
	elif GameDungeons.is_dungeon(sb.space):
		_paint_dungeon(c, origin, area, centre, cell, colors)
	else:
		_paint_interior(c, origin, area, centre, cell, colors)
		if sb.space == GameGoal.house_space():   # the family's names, and what they say
			FamilyArt.paint_names(c, d, _bubble_pos, _bubbles, origin + (Vector2(sb.heir) + heir_off + Vector2(0.5, 0.5) - centre) * cell + area * 0.5, cell)
			_paint_bubbles(c)
		elif not _bubble_pos.is_empty():   # (a keeper with a quest for the heir)
			_paint_bubbles(c)
			_paint_signs(c, origin + (Vector2(sb.heir) + heir_off + Vector2(0.5, 0.5) - centre) * cell + area * 0.5, cell)
	if mode == "build" and outdoors:
		var gp := origin + (Vector2(sb.heir + facing_dir) - centre) * cell + area * 0.5
		var legal := sb.build_check(build_kind, facing_dir.x, facing_dir.y) == ""
		var gc := Color(0.3, 0.9, 0.4, 0.9) if legal else Color(0.95, 0.3, 0.3, 0.9)
		c.draw_rect(Rect2(gp, Vector2(cell, cell)), gc, false, maxf(2.0, cell * 0.1))
	if mode == "build" and outdoors and house_preview:
		var sz: Array = sb.house_sizes()[house_size]
		var rc := sb.house_rect(int(sz[0]), int(sz[1]), facing_dir.x, facing_dir.y)
		var rp := origin + (Vector2(rc.position) - centre) * cell + area * 0.5
		c.draw_rect(Rect2(rp, Vector2(rc.size) * cell), Color(0.95, 0.85, 0.3, 0.9), false, maxf(2.0, cell * 0.1))
	_paint_stick(c, origin, area)


## The touch stick: where the thumb steers, or at rest a faint ring where it falls (UiSkin.draw_stick).
func _paint_stick(c: Control, origin: Vector2, area: Vector2) -> void:
	var radius := WorldInput.setting("touch_stick_radius_px")
	if fingers.steering():
		UiSkin.draw_stick(c, origin + fingers.origin, origin + fingers.knob(), radius, true)
	elif UiSettings.touch() and not _modal_open():   # the stick at rest: a faint ring and knob where the thumb falls
		var rest := origin + TouchControls.home_for(area)
		UiSkin.draw_stick(c, rest, rest, radius, false)


## The night's lights, drawn added to the picture: hearths and anvils the family built, camp fires and other glyphs that shine, and the
## lit windows of the town's buildings (WorldLook). Only the open world has any.
func _paint_glow(c: Control) -> void:
	if sb == null or sb.space != "world" or in_3d():
		return   # (the 2.5D view draws its own night lights: world3d_sky.gd)
	var look := GameDay.look(app.dynasty)
	if WorldLook.night_glow(look) <= 0.0:
		return
	var area := Vector2(size.x, size.y - BAR)
	var cell := _cell()
	var centre := Vector2(sb.heir) + cam
	var half := area / (2.0 * cell) + Vector2(4, 4)
	var view := Rect2i(floori(centre.x - half.x), floori(centre.y - half.y), ceili(half.x * 2.0), ceili(half.y * 2.0))
	var lights := WorldLook.glow_sources(app.dynasty, tile_view, view)
	lights.append_array(RoadsideArt.glow_sources(sb, heir_off))   # the camp fire
	lights.append_array(FestivalArt.glows(app.dynasty, view))   # a festival's lanterns
	lights.append_array(SettleArt.glows(app.dynasty, view))   # and the fire of a camp of the house's own
	WorldLook.paint_glow(c, lights, look, cell, Vector2(0, BAR), area, centre)
	SkyLife.paint_glow_halos(c, app.dynasty, view, Vector2(0, BAR), area, centre, cell)   # the glowcaps shine


## Fog, then rain or snow, then the vignette over the map (the weather only in the open world, and not with reduced motion).
func _paint_sky(c: Control) -> void:
	if sb == null:
		return
	var look := GameDay.look(app.dynasty)
	var rect := Rect2(Vector2(0, BAR), Vector2(size.x, size.y - BAR))
	if sb.space == "world":
		if not in_3d():
			WorldLook.paint_fog(c, rect, look)   # (2.5D: the fog is the 3D view's own depth fog)
		var cell := _cell()
		var heir_px := Vector2(0, BAR) + (Vector2(sb.heir) + heir_off + Vector2(0.5, 0.5) - (Vector2(sb.heir) + cam)) * cell + rect.size * 0.5
		if in_3d():
			var hp := Vector2(sb.heir) + heir_off + Vector2(0.5, 0.5)
			heir_px = Vector2(0, BAR) + view3d.project(hp.x, hp.y, view3d.stand_y(hp.x, hp.y))
			cell = view3d.px_per_unit
		SkyLife.paint_veil(c, app.dynasty, rect, heir_px, cell)   # past the heir's sight in fog and storm the world fades
		if not in_3d():
			WorldLook.paint_weather(c, rect, look)   # (2.5D: rain and snow fall in the 3D view)
	WorldLook.paint_vignette(c, rect, look)


## What stands on the open world's ground, drawn back to front (the ones further north first, so the ones in front cover them): the
## town buildings, the creatures, the companions and the heir, each as its sprite (a circle where there is none), dimmed at night.
func _paint_standing(c: Control, origin: Vector2, area: Vector2, centre: Vector2, cell: float, colors: Dictionary, light: float) -> void:
	var d: GameDynasty = app.dynasty
	var dim := Color.WHITE.darkened(float(setting("night_dim")) * (1.0 - light))
	var half := area / (2.0 * cell) + Vector2(3, 3)
	var view := Rect2i(floori(centre.x - half.x), floori(centre.y - half.y), ceili(half.x * 2.0), ceili(half.y * 2.0))
	var items: Array = []   # [depth, kind, thing]
	var tags: Array = []    # [screen point, creature agent]: the level tags, drawn over everything standing
	var live := DropArt.motion_on()
	_bubble_pos.clear()
	var walls := WallPaint.pieces_in(view)   # the towns' walls, a stretch, tower or lintel at a time
	_cast = SeasonLook.cast(GameDay.look(app.dynasty))
	WallPaint.shadows(c, walls, origin, area, centre, cell, _cast.z)
	WallPaint.ahead(view)
	for p in walls:
		items.append([float(p["depth"]), "wall", p])
	for b in GameTown.in_rect(view):
		items.append([float(b["z"] + b["h"]), "building", b])
	for w in GameVillagers.walkers_near(d, centre.x, centre.y, half.length(), GameDay.hour(d)) + GameTownGuard.walkers(sb, centre.x, centre.y, half.length()) + GameQuestRoad.people(sb, centre.x, centre.y, half.length()):
		items.append([float(w["z"]), "villager", w])
	for e in GameDungeonArt.entrances_in(view):
		items.append([float(e["rect"].end.y) - 0.1, "entrance", e])
	if sb.storey() == 0:
		for s in SettleArt.items_in(d, view):   # the fire, cart and smoke of the house's settlements (none without one)
			items.append([float(s["depth"]), "settle", s])
		for w in WorksArt.wells_in(d, view):   # the wells of its towns
			items.append([float(w.y) + 0.7, "well", w])
		for y in GameWorksYard.seen(d, view):   # their granaries and way-houses
			items.append([float((y["rect"] as Rect2i).end.y) - 0.05, "yard", y])
		for g in SkyLife.glow_tiles(d, view):   # the night's glowcaps
			items.append([float(int(g["z"])) + 0.4, "glow", g])
		for s in GameNightLife.stalls_in(d, view):   # the day's market stalls
			items.append([float(int(s["z"])) + 0.9, "stall", s])
		for s in GameTownLife.stalls_in(d, view):   # a town's market day: its stalls in the square
			items.append([float(int(s["z"])) + 0.9, "stall", s])
		for f in GameTownLife.fires_in(d, view) + GameTownGuard.fires_in(d, view):   # a town's festival: the feast fire; a threatened town's watch fires
			items.append([float(int(f["z"])) + 0.8, "fire", f])
		for s in FestivalArt.items_in(d, view):   # its stands, tables and lantern poles
			items.append([float(s["depth"]), "festival", s])
		for sq in GameTownLife.squares_in_bunting(d):   # and the bunting across its square
			for j in 2:
				var off := int(sq.get("off", 3))
				var row := {"x": int(sq["x"]), "z": int(sq["z"]) + (-off if j == 0 else off), "half": int(sq.get("half", 6)), "shift": j, "flags": FestivalArt.flags_of(d, sq)}
				if view.grow(8).has_point(Vector2i(row["x"], row["z"])):
					items.append([float(row["z"]) + 0.2, "bunting", row])
	if sb.storey() == 0:
		for g in GateArt.in_view(d, view):   # the waygates: arches of old stone with a ring of runes
			items.append([float((g["rect"] as Rect2i).end.y) - 0.5, "gate", g])
		for m in GameAirship.masts_in(view.grow(6), d):   # the towns' mooring masts, and the family's airship at hers
			items.append([float(int(m["z"])) + 0.9, "airship", m])
		for k in GameBoat.docks_in(d, view.grow(4)):   # the ferry's landing stages at the coastal towns' harbours
			items.append([float((k["water"] as Vector2i).y) + 0.4, "dock", k])
	if sb.storey() == 0:
		for t in GameTrials.sites(d):
			if view.has_point(Vector2i(int(t["x"]), int(t["z"]))):
				items.append([float(int(t["z"])) + 0.5, "site", t])
	if sb.storey() == 0:
		for p in GameDrops.lying(d):   # loot left where the dead fell
			if view.has_point(Vector2i(floori(float(p["x"])), floori(float(p["z"])))):
				items.append([float(p["z"]) + 0.2, "drop", p])
		for st in GameTraffic.all_wagons_in(d, view):   # a wagon and its trader on the road between two towns, the house's own too
			items.append([float(st["z"]) + 0.4, "caravan", st])
		if GameCamp.active(sb):
			items.append([float(sb.camp["z"]) + 0.5, "camp", null])
	for a in sb.creatures:
		items.append([float(a["z"]) + 0.5, "creature", a])
	for a in sb.landmark_dwellers() + GameHomeGuard.figures(sb):
		items.append([float(a["z"]) + 0.5, "creature", a])
	for a in sb.companions:
		if not a.has("aboard"):   # (those in the boat are drawn with the heir: `_crew`)
			items.append([float(a["z"]) + 0.5, "companion", a])
	for b in GameTownGuard.scars_in(d, view):   # a town of the house's that has fallen: boards over doors, and smoke
		items.append([float(b["z"] + b["h"]) + 0.05, "scar", b])
	for f in GameTownGuard.banners_in(d, view):   # and the banners of a host that holds a settlement
		items.append([float(f["z"]) + 0.8, "flag", f])
	for a in sb.followers():   # the kept creatures sent along and the raised dead
		if not a.has("aboard"):
			items.append([float(a["z"]) + 0.5, "kept", a])
	items.append([float(sb.heir.y) + 1.0, "heir", null])
	_by_row(items)
	for it in items:
		match str(it[1]):
			"wall":
				_paint_wall(c, it[2], origin, area, centre, cell, dim)
			"building":
				var b: Dictionary = it[2]
				var at := origin + (Vector2(float(b["x"]), float(b["z"])) - centre) * cell + area * 0.5
				var box := Rect2(at, Vector2(float(b["w"]), float(b["h"])) * cell)
				var lid := GameReveal.alpha(GameReveal.distance_to(Rect2i(int(b["x"]), int(b["z"]), int(b["w"]), int(b["h"])), float(sb.heir.x) + 0.5, float(sb.heir.y) + 0.5))
				WorldLook.paint_building_shadow(c, box, cell, _cast)
				var inside: Texture2D = BuildingArt.inside(str(b["kind"]), int(b["style"]), int(b["w"]), int(b["h"])) if lid < 1.0 else null
				if inside != null:   # the roof thins and the rooms show, with the people who live there
					c.draw_texture_rect(inside, box, false, dim)
					_paint_residents(c, GameFamilyHome.lived_in(d, b), at, cell, dim)
				c.draw_texture_rect(BuildingArt.texture(str(b["kind"]), int(b["style"]), int(b["w"]), int(b["h"]), GameVillagers.door_scale(b), LandHouseArt.of(b)), box, false, Color(dim.r, dim.g, dim.b, lid) if inside != null else dim)
			"scar":
				WatchArt.paint_scar(c, it[2], origin + (Vector2(it[2]["door"]) - centre) * cell + area * 0.5, cell, dim)
			"flag":
				WatchArt.paint_flag(c, it[2], origin, area, centre, cell, dim)
			"drop":
				var dp: Dictionary = it[2]
				var dat := origin + (Vector2(float(dp["x"]), float(dp["z"])) - centre) * cell + area * 0.5
				DropArt.paint(c, dp, dat, cell, dim, DropArt.clock(), float(dp["until"]) - d.world_seconds)
			"glow":
				SkyLife.paint_glowcap(c, it[2], origin, area, centre, cell)
			"settle":
				SettleArt.paint(c, it[2], origin, area, centre, cell, dim)
			"well":
				WorksArt.paint(c, it[2], origin, area, centre, cell, dim)
			"yard":
				WorksArt.paint_yard(c, it[2], origin, area, centre, cell, dim)
			"stall":
				SkyLife.paint_stall(c, it[2], origin, area, centre, cell, dim)
			"fire":
				TownLifeArt.paint_fire(c, it[2], origin, area, centre, cell, dim)
			"festival":
				FestivalArt.paint(c, it[2], origin, area, centre, cell, dim)
			"bunting":
				TownLifeArt.paint_bunting(c, it[2], origin, area, centre, cell, dim)
			"gate":
				var g: Dictionary = it[2]
				var gr: Rect2i = g["rect"]
				var gat := origin + (Vector2(gr.position) - centre) * cell + area * 0.5
				c.draw_texture_rect(GateArt.texture_of(d, str(g["id"])), Rect2(gat, Vector2(gr.size) * cell), false, dim)
			"airship":
				var ms: Dictionary = it[2]
				var look := AirshipArt.at_mast(d, str(ms["town"]))
				var foot := origin + (Vector2(float(int(ms["x"])) + 0.5, float(int(ms["z"])) + 1.0) - centre) * cell + area * 0.5
				var sz := Vector2(float(look["w"]), float(look["h"])) * cell
				if bool(look["ship"]):   # her shadow on the ground under the hull
					c.draw_set_transform(foot + Vector2(cell * 0.4, -cell * 0.2), 0.0, Vector2(1.0, 0.35))
					c.draw_circle(Vector2.ZERO, sz.x * 0.42, Color(0, 0, 0, 0.22))
					c.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
				c.draw_texture_rect(look["tex"], Rect2(foot - Vector2(sz.x * 0.5, sz.y), sz), false, dim)
			"dock":
				var kat := origin + (Vector2(it[2]["water"]) + Vector2(0.5, 1.0) - centre) * cell + area * 0.5
				var ks := Vector2(BoatArt.DOCK_W, BoatArt.DOCK_H) * cell
				c.draw_texture_rect(BoatArt.dock_texture(), Rect2(kat - Vector2(ks.x * 0.5, ks.y), ks), false, dim)
			"entrance":
				var e: Dictionary = it[2]
				var er: Rect2i = e["rect"]
				var eat := origin + (Vector2(er.position) - centre) * cell + area * 0.5
				c.draw_texture_rect(DungeonEntranceArt.texture(str(e["place"])), Rect2(eat, Vector2(er.size) * cell), false, dim)
			"villager":
				var w: Dictionary = it[2]
				var p := origin + (_gpos("v%s" % w["id"], "villager", float(w["x"]), float(w["z"])) - centre) * cell + area * 0.5
				var tex := _villager_tex(w)
				if tex != null:
					var fs := _figure_size(tex, cell) * float(w["scale"])
					var joy := FestivalArt.mirth(str(w.get("act", "")), str(w["id"]), d.world_seconds, live)
					_stand(c, _shown(_villager_frames(w), tex, "v%s" % w["id"], Vector2(float(w["x"]), float(w["z"]))), p + Vector2(0, cell * 0.3), fs, _villager_flip(w, int(w["dx"]) < 0) != bool(joy["turn"]), dim, cell, _lift("v%s" % w["id"], cell) + float(joy["lift"]) * cell)
					_bubble_pos[str(w["id"])] = p + Vector2(0, cell * 0.3 - fs.y)
			"site":
				var t: Dictionary = it[2]
				var tp := origin + (Vector2(float(t["x"]) + 0.5, float(t["z"]) + 0.5) - centre) * cell + area * 0.5
				var ring := Kit.good() if bool(t["passed"]) else Color(0.8, 0.55, 0.95)
				c.draw_set_transform(tp + Vector2(0, cell * 0.3), 0.0, Vector2(1.0, 0.4))   # a ring of standing stones on the ground, in perspective
				c.draw_arc(Vector2.ZERO, cell * 1.1, 0.0, TAU, 28, Color(ring.r, ring.g, ring.b, 0.9), maxf(2.0, cell * 0.12))
				c.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
				var mtex: Texture2D = SpriteArt.master(str(t["id"]))
				if mtex == null:
					mtex = SpriteArt.creature(str(t["master_id"]))
				if mtex == null:
					c.draw_circle(tp, maxf(2.0, cell * 0.3), ring)
				else:
					var ms := cell / 16.0 * float(setting("creature_pixel"))
					var mw := minf(mtex.get_width() * ms, cell * float(setting("creature_max_tiles")))
					var mh := mw * float(mtex.get_height()) / float(mtex.get_width())
					_stand(c, mtex, tp + Vector2(0, cell * 0.3), Vector2(mw, mh), false, dim, cell)   # the art faces left, and so does the master (a mirrored figure is drawn a box to the right, see _stand)   # the art faces left; the master turns to the heir
			"caravan":
				RoadsideArt.paint_caravan(c, it[2], origin, area, centre, cell, dim)
			"camp":
				RoadsideArt.paint_camp(c, sb, origin, area, centre, cell, dim)
			"creature":
				var a: Dictionary = it[2]
				if tile_view.covered(floori(float(a["x"])), floori(float(a["z"]))) or not GameWeatherFx.seen_by_heir(d, sb.heir_point(), float(a["x"]), float(a["z"])):
					continue   # under a whole roof, or out in the fog past the heir's sight: not seen
				var stands := GameBeastLife.stance(sb, a)
				var p := origin + (_gpos("c%s" % a["uid"], "creature", stands.x, stands.y) - centre) * cell + area * 0.5
				var tex: Texture2D = SpriteArt.creature(str(a["id"]))
				if tex == null:
					c.draw_circle(p, maxf(2.0, cell * 0.3), _rgb(colors["creature"]))
				else:
					var s := cell / 16.0 * float(setting("creature_pixel"))
					var w := minf(tex.get_width() * s, cell * float(setting("creature_max_tiles"))) * float(a.get("scale", 1.0)) * GameBeastLife.size_of(a)   # (a farm's hens are small)
					var h := w * float(tex.get_height()) / float(tex.get_width()) * GameBeastLife.low(a)
					if _brawls("c%s" % a["uid"], a):
						_east["c%s" % a["uid"]] = cos(float(a["heading"])) > 0.0
						_last_x["c%s" % a["uid"]] = float(a["x"])
					_stand(c, _shown(SpriteArt.creature_frames(str(a["id"])), tex, "c%s" % a["uid"], Vector2(float(a["x"]), float(a["z"]))), p + Vector2(0, cell * 0.3), Vector2(w, h), _faces_right("c%s" % a["uid"], float(a["x"])), dim, cell, _lift("c%s" % a["uid"], cell))   # the art faces left
				if GameSandbox.level_of(a) > 0:
					tags.append([p, a])
			"kept":
				var a: Dictionary = it[2]
				if tile_view.covered(floori(float(a["x"])), floori(float(a["z"]))):
					continue
				_stand_kept(c, a, origin, area, centre, cell, colors, dim)
			"companion":
				var a: Dictionary = it[2]
				if tile_view.covered(floori(float(a["x"])), floori(float(a["z"]))):
					continue
				var p := origin + (_gpos("p%s" % a["id"], "companion", float(a["x"]), float(a["z"])) - centre) * cell + area * 0.5
				var tex: Texture2D = _party_figure(str(a["id"]))
				_busy(a)
				if str(a["id"]) == selected_companion:   # the chosen one stands in a ring, and their post is marked
					c.draw_arc(p + Vector2(0, cell * 0.3), cell * 0.7, 0.0, TAU, 28, Kit.ACCENT, 2.0)
					if str(a["order"]) != GameCompanions.FOLLOW:
						var post := origin + (Vector2(float(a["post_x"]), float(a["post_z"])) - centre) * cell + area * 0.5
						c.draw_rect(Rect2(post - Vector2(3, 3), Vector2(6, 6)), Kit.ACCENT, false, 1.5)
				var pride := _riding_of(str(a["id"]))
				var pup := 0.0
				if not pride.is_empty():   # a companion's mount under them, as the heir's
					pup = (float(pride["seat"]) + float(pride["fly"])) * cell
					_stand(c, pride["tex"], p + Vector2(0, cell * 0.3), Vector2(float(pride["w"]), float(pride["h"])) * cell, _faces_right("p%s" % a["id"], float(a["x"])), dim, cell, _lift("p%s" % a["id"], cell) + float(pride["fly"]) * cell)
				if tex == null:
					c.draw_circle(p - Vector2(0, pup), maxf(2.0, cell * 0.3), _rgb(colors["companion"]))
				else:
					_stand(c, _shown(_party_frames(str(a["id"])), tex, "p%s" % a["id"], Vector2(float(a["x"]), float(a["z"]))), p + Vector2(0, cell * 0.3), _figure_size(tex, cell) * _party_scale(str(a["id"])), not _faces_right("p%s" % a["id"], float(a["x"])), dim, cell, _lift("p%s" % a["id"], cell) + pup)   # the art faces right
			"heir":
				var p := origin + (Vector2(sb.heir) + heir_off + Vector2(0.5, 0.5) - centre) * cell + area * 0.5
				var tex: Texture2D = SpriteArt.figure(d.heir)
				var ride := _riding()
				var up := 0.0
				if not ride.is_empty():   # the mount under the rider (its art faces left), a flier lifted off its shadow
					up = (float(ride["seat"]) + float(ride["fly"])) * cell
					_stand(c, ride["tex"], p + Vector2(0, cell * 0.3), Vector2(float(ride["w"]), float(ride["h"])) * cell, facing_dir.x >= 0, dim, cell, _lift("heir", cell) + float(ride["fly"]) * cell)
				for m in _crew():
					_stand(c, m["tex"], p + Vector2(float(m["dx"]), 0.29) * cell, Vector2(float(m["w"]), float(m["h"])) * cell, m["flip"], dim, cell, _lift("heir", cell) + up)
				if tex == null:
					c.draw_circle(p - Vector2(0, up), maxf(3.0, cell * 0.4), _rgb(colors["heir"]))
				else:
					_stand(c, _shown(SpriteArt.figure_frames(d.heir), tex, "heir", Vector2(sb.heir)), p + Vector2(0, cell * 0.3), _figure_size(tex, cell) * GameVillagers.scale_of(d.heir.race_id) * _crouch(), facing_dir.x < 0, dim, cell, _lift("heir", cell) + up)
				if ride.has("front"):   # the boat's near side, over the feet of those in her
					var fs := Vector2(float(ride["w"]), float(ride["h"])) * cell
					var fp := p + Vector2(0, cell * 0.4 - _lift("heir", cell))
					c.draw_set_transform(fp, 0.0, Vector2(-1.0 if facing_dir.x >= 0 else 1.0, 1.0))
					c.draw_texture_rect(ride["front"], Rect2(Vector2(-fs.x * 0.5, -fs.y), fs), false, dim)
					c.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	_paint_level_tags(c, tags, cell)
	RaidArt.paint(c, sb, cell, func(key: String, kind: String, x: float, z: float, tall: float) -> Vector2: return origin + (_gpos(key, kind, x, z) - centre) * cell + area * 0.5 - Vector2(0, (tall - 0.3) * cell))
	BeastArt.paint(c, sb, cell, func(x: float, z: float, tall: float, _creature: bool) -> Vector2: return origin + (Vector2(x, z) - centre) * cell + area * 0.5 - Vector2(0, (tall - 0.3) * cell), _creature_at, SneakArt._tall, 0.0)
	SneakArt.paint(c, sb, cell, func(x: float, z: float, tall: float, _creature: bool) -> Vector2: return origin + (Vector2(x, z) - centre) * cell + area * 0.5 - Vector2(0, (tall - 0.3) * cell), _creature_at, Vector2(sb.heir) + heir_off + Vector2(0.5, 0.5), 0.0, _tag_font().x + 1)
	FamilyArt.paint_names(c, d, _bubble_pos, _bubbles, origin + (Vector2(sb.heir) + heir_off + Vector2(0.5, 0.5) - centre) * cell + area * 0.5, cell)
	_paint_bubbles(c)
	_paint_signs(c, origin + (Vector2(sb.heir) + heir_off + Vector2(0.5, 0.5) - centre) * cell + area * 0.5, cell)
	if sb.storey() == 0:
		RoadsideArt.paint_tags(c, d, sb.heir_point(), origin, area, centre, cell, zoom)   # a signpost's name tag, once the heir is near
	_paint_name(c, origin, area, centre, cell)
	_paint_smoke(c, origin, area, centre, cell)


## The text a click's name tag shows: a creature's name carries its level and band mark ("Wolf  Lv 12 =").
func _named_text(named: Dictionary) -> String:
	if int(named.get("level", 0)) > 0:
		return "%s  Lv %s %s%s" % [str(named["name"]), GameText.num(int(named["level"])), GameLevels.mark(str(named["con"])), "  (%s)" % named["doing"] if named.has("doing") else ""]
	return str(named["name"])


## The colour of a band's tag, from the Kit's tokens (so high contrast and the colour-blind setting keep working).
static func band_color(id: String) -> Color:
	match GameLevels.color_token(id):
		"good":
			return Kit.good()
		"bad":
			return Kit.bad()
		"dim":
			return Kit.dim()
		"accent":
			return Kit.ACCENT
	return Kit.TEXT


## A level tag's letters: their size, and how many pixels high a line of them is.
func _tag_font() -> Vector2i:
	var fs := clampi(int(round(11.0 * maxf(zoom, 0.8))), 10, 15)
	return Vector2i(fs, ceili(ThemeDB.fallback_font.get_height(fs)))


## "Lv 12 =" over each creature of `tags` ([its point on the screen, the creature]), coloured by its band (grey, green, white, yellow, red for
## trivial to deadly) with the band's mark after it, so the colour is never the only cue, on a dark chip so it reads on any ground. In a crowd
## those that say the same share one, with how many they are.
func _paint_level_tags(c: Control, tags: Array, cell: float) -> void:
	var fs := _tag_font().x
	var font := ThemeDB.fallback_font
	var wide := func(text: String) -> Vector2: return font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
	var chips: Array = []
	for t in tags:
		var level := GameSandbox.level_of(t[1])
		var id := sb.con(level)
		chips.append({"text": "Lv %s %s" % [GameText.num(level), GameLevels.mark(id)], "band": id, "at": (t[0] as Vector2) - Vector2(0, cell * 0.75)})
	for t in spread_tags(chips, wide):
		var box: Rect2 = t["box"]
		c.draw_rect(box, Color(0.04, 0.04, 0.07, 0.72))
		c.draw_string(font, box.position + Vector2(3.0, box.size.y - 4.0), t["text"], HORIZONTAL_ALIGNMENT_LEFT, -1, fs, band_color(t["band"]))


## Where tags go so that none lies over another. `chips`: [{text, band, at (the bottom middle of each)}]; `wide` gives a text's size. Those of the same
## words that would touch become one over the highest of them ("Lv 16 v x3"); one that would still touch another stands above it.
## Returns [{text, band, box, n}], the lowest on the screen first.
static func spread_tags(chips: Array, wide: Callable) -> Array:
	var box_of := func(text: String, at: Vector2) -> Rect2:
		var sz: Vector2 = wide.call(text)
		return Rect2(at + Vector2(-sz.x * 0.5 - 3.0, -sz.y - 1.0), sz + Vector2(6.0, 3.0))
	var groups: Array = []
	for t in chips:
		groups.append({"word": t["text"], "text": t["text"], "band": t["band"], "n": 1, "x": (t["at"] as Vector2).x, "at": t["at"], "box": box_of.call(t["text"], t["at"])})
	var again := groups.size() > 1
	while again:   # (a shared one is wider and may touch the next: each round there is one fewer)
		again = false
		for i in groups.size():
			for j in range(i + 1, groups.size()):
				var a: Dictionary = groups[i]
				var b: Dictionary = groups[j]
				if a["word"] != b["word"] or not (a["box"] as Rect2).intersects(b["box"]):
					continue
				a["x"] += b["x"]
				a["n"] += b["n"]
				a["at"] = Vector2(float(a["x"]) / float(a["n"]), minf((a["at"] as Vector2).y, (b["at"] as Vector2).y))
				a["text"] = "%s x%d" % [a["word"], a["n"]]
				a["box"] = box_of.call(a["text"], a["at"])
				groups.remove_at(j)
				again = true
				break
			if again:
				break
	groups.sort_custom(func(a, b): return (a["at"] as Vector2).y > (b["at"] as Vector2).y or ((a["at"] as Vector2).y == (b["at"] as Vector2).y and (a["at"] as Vector2).x < (b["at"] as Vector2).x))
	for i in groups.size():
		var box: Rect2 = groups[i]["box"]
		var moved := true
		while moved:   # (only ever up, past each of those placed at most once)
			moved = false
			for j in i:
				var under: Rect2 = groups[j]["box"]
				if box.intersects(under):
					box.position.y = under.position.y - box.size.y - 1.0
					moved = true
		groups[i]["box"] = box
	return groups


## The smoke pot's cloud, over the zone it covers: soft grey puffs whose places are a hash of their number, drifting a little with the
## time (still with reduced motion). Look only: nothing here changes the game.
func _paint_smoke(c: Control, origin: Vector2, area: Vector2, centre: Vector2, cell: float) -> void:
	var cloud: Variant = GameSmoke.centre(app.dynasty)
	if cloud == null or sb.space != "world":
		return
	WorldLook.paint_smoke(c, cloud, GameSmoke.radius(), int(GameSmoke.data()["puffs"]), origin, area, centre, cell, GameSmoke.left(app.dynasty) / float(GameSmoke.data()["seconds"]))


## What a click just named, over the thing for a moment.
func _paint_name(c: Control, origin: Vector2, area: Vector2, centre: Vector2, cell: float) -> void:
	var name_at := func(pt: Vector2) -> Vector2: return origin + (pt - Vector2(0.0, 0.5) - centre) * cell + area * 0.5 - Vector2(0, cell * 0.9)   # (over the middle of what was clicked)
	_paint_raider_name(c, name_at)
	if _name_tag.is_empty():
		return
	if int(_name_tag["until"]) < Time.get_ticks_msec():
		_name_tag = {}
		return
	_paint_tag_at(c, name_at.call(_name_tag["point"]), str(_name_tag["text"]))


## A name tag whose bottom middle is at `at`.
func _paint_tag_at(c: Control, at: Vector2, text: String) -> void:
	var font := ThemeDB.fallback_font
	var sz := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 14)
	var box := Rect2(at + Vector2(-sz.x * 0.5 - 6.0, -sz.y - 4.0), sz + Vector2(12.0, 6.0))
	if UiSkin.screen_active(self):
		c.draw_style_box(UiSkin.plate_box(true), box.grow(5.0))
		c.draw_string(font, box.position + Vector2(6.0, sz.y), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, UiSkin.pal("ink"))
	else:
		c.draw_style_box(Kit.style(Color(0.1, 0.09, 0.14, 0.9), 5, Color(0.88, 0.7, 0.25)), box)
		c.draw_string(font, box.position + Vector2(6.0, sz.y), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.9, 0.88, 0.94))
	queue_redraw()


## One piece of a town's wall (WallPaint): a stretch of it, a tower (a gate's with the town's banner), the lintel over a passage (high above the
## ground, so a walker goes under it) or, by night, its shut leaf. A piece fades while the heir stands behind it, so they are never lost.
func _paint_wall(c: Control, p: Dictionary, origin: Vector2, area: Vector2, centre: Vector2, cell: float, dim: Color) -> void:
	var heir := Vector2(float(sb.heir.x) + 0.5, float(sb.heir.y) + 0.5)
	var place := str(p.get("place", ""))
	var shut := GameWalls.shut_now(app.dynasty)
	if shut and p["kind"] == "leaf":   # (the watch has it open while the heir goes through)
		shut = not WallPaint.is_gate(p, GameWalls.let_through(app.dynasty, heir.x, heir.y))
	WallPaint.paint(c, p, origin, area, centre, cell, dim, heir, shut, _banner(GameWalls.banner_of(place)) if place != "" else Color.WHITE)
	if place != "" and p["tower"]["gate"] != "" and KingdomArt.flies(app.dynasty, {"k": "jamb", "p": place}):   # a town of the house's: the family's banner over it
		KingdomArt.paint(c, app.dynasty, WallPaint.tower_head(p, origin, area, centre, cell), Color(dim.r, dim.g, dim.b, WallPaint.fade(p, heir)), KingdomArt.grand(app.dynasty, {"p": place}))


func _banner(place: String) -> Color:
	if not _banners.has(place):
		_banners[place] = Color.html(str(GameVillagers.data()["guards"]["colors"].get(place, "#b8403a")))
	return _banners[place]


## What people have just said, in a bubble over their heads (a few seconds; one line each, the longest wrapped).
func _paint_bubbles(c: Control) -> void:
	_bubble_top.clear()
	var now := Time.get_ticks_msec()
	var font := ThemeDB.fallback_font
	for id in _bubbles.keys():
		var b: Dictionary = _bubbles[id]
		if int(b["until"]) < now:
			_bubbles.erase(id)
			continue
		if not _bubble_pos.has(id):
			continue
		var head: Vector2 = _bubble_pos[id]
		var line := str(b["text"])
		var width := BUBBLE_W
		var rich: TextParagraph = b.get("rich")   # (some of the words are bold: QuestSign.paragraph)
		var sz := rich.get_size() if rich != null else font.get_multiline_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, width, 13)
		var box := Rect2(head + Vector2(-sz.x * 0.5 - 6.0, -sz.y - 16.0), sz + Vector2(12.0, 8.0))
		var paper := Color(0.96, 0.94, 0.86, 0.95)
		var ink := Color(0.1, 0.09, 0.14)
		if skinned:
			paper = UiSkin.pal("parch")
			ink = UiSkin.pal("ink")
			c.draw_style_box(UiSkin.plate_box(false), box.grow(5.0))
		else:
			c.draw_style_box(Kit.style(paper, 6, ink), box)
		c.draw_colored_polygon(PackedVector2Array([head + Vector2(-4, -8), head + Vector2(4, -8), head + Vector2(0, -2)]), paper)
		_bubble_top[id] = box.position.y - (5.0 if skinned else 0.0)
		if rich != null:
			rich.draw(c.get_canvas_item(), box.position + Vector2(6.0, 3.0), ink)
			continue
		c.draw_multiline_string(font, box.position + Vector2(6.0, 4.0 + 13.0), line, HORIZONTAL_ALIGNMENT_LEFT, width, 13, -1, ink)


## The signs over the people of a town who have a quest for the heir, or whose quest is done (GameNpcQuests), where they are drawn.
func _paint_signs(c: Control, heir_at: Vector2, cell: float) -> void:
	if _bubble_pos.is_empty():
		return
	var signs := {}
	if sb.space == "world":
		signs = GameNpcQuests.signs(app.dynasty, float(sb.heir.x), float(sb.heir.y))
	else:
		for id in _bubble_pos:
			signs[id] = GameNpcQuests.sign_of(app.dynasty, str(id))
			if signs[id] == "":
				signs.erase(id)
	if signs.is_empty():
		return
	QuestSign.paint(c, signs, _bubble_pos, _bubble_top, heir_at, cell)


## The same signs over the people of the underworld (GameUnderTales.sign_of); `head_of` says where the top of somebody's head is on the screen.
func _paint_signs_below(c: Control, heir_at: Vector2, cell: float, head_of: Callable) -> void:
	var signs := {}
	var heads := {}
	for pr in _people_below():
		var mark := GameUnderTales.sign_of(app.dynasty, str(pr["id"]))
		if mark != "":
			signs[str(pr["id"])] = mark
			heads[str(pr["id"])] = head_of.call(pr)
	under_signs = signs
	if not signs.is_empty():
		QuestSign.paint(c, signs, heads, {}, heir_at, cell)


## One of the kept creatures or raised dead, as a wild one is drawn from above: on the open world and in any interior.
func _stand_kept(c: Control, a: Dictionary, origin: Vector2, area: Vector2, centre: Vector2, cell: float, colors: Dictionary, dim: Color) -> void:
	var key := _kept_key(a)
	var tex := _kept_tex(a)
	var p := origin + (_gpos(key, "creature", float(a["x"]), float(a["z"])) - centre) * cell + area * 0.5
	if tex == null:
		c.draw_circle(p, maxf(2.0, cell * 0.3), _rgb(colors["companion"]))
		return
	var w := minf(tex.get_width() * cell / 16.0 * float(setting("creature_pixel")), cell * float(setting("creature_max_tiles")))
	var h := w * float(tex.get_height()) / float(tex.get_width())
	_stand(c, _shown(_kept_frames(a), tex, key, Vector2(float(a["x"]), float(a["z"]))), p + Vector2(0, cell * 0.3), Vector2(w, h), _faces_right(key, float(a["x"])), dim, cell, _lift(key, cell))   # the art faces left


## The underworld from above: what stands on its ground (under_flat.gd draws that) and the figures, back to front, each in the light of its tile.
func _paint_under(c: Control, origin: Vector2, area: Vector2, centre: Vector2, cell: float, colors: Dictionary) -> void:
	var d: GameDynasty = app.dynasty
	var me := Vector2(sb.heir) + heir_off + Vector2(0.5, 0.5)
	var extra := GameFieldSpells.light_tiles(d)
	var band := GameUnderworld.band(sb)
	var half := area / (2.0 * cell)
	_paint_below(c, origin, area, centre, cell, colors, under_flat.standing(Rect2(centre - half - Vector2(3, 1), half * 2.0 + Vector2(6, 6))),
		func(x: int, z: int) -> Color: return UnderArt.tint(d.seed_value, band, x, z, me, extra))
	_paint_signs_below(c, origin + (me - centre) * cell + area * 0.5, cell, func(pr: Dictionary) -> Vector2:
		var tex: Texture2D = _below_tex(pr)
		var tall := _figure_size(tex, cell).y * _below_scale(pr) if tex != null else cell
		return origin + (Vector2(float(pr["x"]) + 0.5, float(pr["z"]) + 0.5) - centre) * cell + area * 0.5 + Vector2(0, cell * 0.3 - tall))


## The figures below, a dungeon's or the underworld's: creatures, people, the party, those who follow and the heir, with what else stands there
## (`more`: [row, "thing", a thing of under_flat.gd]), back to front, each in the colour `tint_at` gives for its tile.
func _paint_below(c: Control, origin: Vector2, area: Vector2, centre: Vector2, cell: float, colors: Dictionary, more: Array, tint_at: Callable) -> void:
	var d: GameDynasty = app.dynasty
	var items: Array = more
	for a in sb.denizens:
		items.append([float(a["z"]) + 0.5, "foe", a])
	for pr in _people_below():
		items.append([float(pr["z"]) + 0.5, "person", pr])
	for a in sb.companions:
		items.append([float(a["z"]) + 0.5, "companion", a])
	for a in sb.followers():
		items.append([float(a["z"]) + 0.5, "kept", a])
	items.append([float(sb.heir.y) + 1.0, "heir", null])
	_by_row(items)
	for it in items:
		if str(it[1]) == "thing":
			UnderFlat.paint_thing(c, it[2], origin, area, centre, cell, Vector2(sb.heir) + heir_off + Vector2(0.5, 0.5), GameFieldSpells.light_tiles(d))
		elif str(it[1]) == "person":
			var pr: Dictionary = it[2]
			var p := origin + (Vector2(float(pr["x"]) + 0.5, float(pr["z"]) + 0.5) - centre) * cell + area * 0.5
			var tex: Texture2D = _below_tex(pr)
			if tex == null:
				c.draw_circle(p, maxf(3.0, cell * 0.35), Color.html(str(pr["color"])))
			else:
				_stand(c, _shown(_below_frames(pr), tex, "d%s" % pr.get("id", "%s,%s" % [pr["x"], pr["z"]]), Vector2(float(pr["x"]), float(pr["z"]))), p + Vector2(0, cell * 0.3), _figure_size(tex, cell) * _below_scale(pr), false, tint_at.call(int(pr["x"]), int(pr["z"])), cell)
		elif str(it[1]) == "kept":
			_stand_kept(c, it[2], origin, area, centre, cell, colors, tint_at.call(floori(float(it[2]["x"])), floori(float(it[2]["z"]))))
		elif str(it[1]) == "companion":
			var a: Dictionary = it[2]
			var p := origin + (_gpos("p%s" % a["id"], "companion", float(a["x"]), float(a["z"])) - centre) * cell + area * 0.5
			var tex: Texture2D = _party_figure(str(a["id"]))
			var pride := _riding_of(str(a["id"]))
			var pup := 0.0
			if not pride.is_empty():   # a companion's mount under them, as the heir's
				pup = float(pride["seat"]) * cell
				_stand(c, pride["tex"], p + Vector2(0, cell * 0.3), Vector2(float(pride["w"]), float(pride["h"])) * cell, _faces_right("p%s" % a["id"], float(a["x"])), tint_at.call(floori(float(a["x"])), floori(float(a["z"]))), cell, _lift("p%s" % a["id"], cell))
			if tex == null:
				c.draw_circle(p, maxf(2.0, cell * 0.3), _rgb(colors["companion"]))
			else:
				_stand(c, _shown(_party_frames(str(a["id"])), tex, "p%s" % a["id"], Vector2(float(a["x"]), float(a["z"]))), p + Vector2(0, cell * 0.3), _figure_size(tex, cell) * _party_scale(str(a["id"])), not _faces_right("p%s" % a["id"], float(a["x"])), tint_at.call(floori(float(a["x"])), floori(float(a["z"]))), cell, _lift("p%s" % a["id"], cell) + pup)
		elif str(it[1]) == "foe":
			var a: Dictionary = it[2]
			var p := origin + (_gpos("c%s" % a["uid"], "creature", float(a["x"]), float(a["z"])) - centre) * cell + area * 0.5
			var tex: Texture2D = SpriteArt.creature(str(a["id"]))
			if tex == null:
				c.draw_circle(p, maxf(2.0, cell * 0.3), _rgb(colors["creature"]))
			else:
				var s := cell / 16.0 * float(setting("creature_pixel"))
				var w := minf(tex.get_width() * s, cell * float(setting("creature_max_tiles"))) * _giant(str(a["id"]))
				var h := w * float(tex.get_height()) / float(tex.get_width())
				_stand(c, _shown(SpriteArt.creature_frames(str(a["id"])), tex, "c%s" % a["uid"], Vector2(float(a["x"]), float(a["z"]))), p + Vector2(0, cell * 0.3), Vector2(w, h), _faces_right("c%s" % a["uid"], float(a["x"])), tint_at.call(floori(float(a["x"])), floori(float(a["z"]))), cell, _lift("c%s" % a["uid"], cell))
		else:
			var p := origin + (Vector2(sb.heir) + heir_off + Vector2(0.5, 0.5) - centre) * cell + area * 0.5
			var tex: Texture2D = SpriteArt.figure(d.heir)
			var ride := _riding()
			var up := 0.0
			if not ride.is_empty():   # the mount under the rider (its art faces left)
				up = float(ride["seat"]) * cell
				_stand(c, ride["tex"], p + Vector2(0, cell * 0.3), Vector2(float(ride["w"]), float(ride["h"])) * cell, facing_dir.x >= 0, tint_at.call(sb.heir.x, sb.heir.y), cell, _lift("heir", cell))
			if tex == null:
				c.draw_circle(p, maxf(3.0, cell * 0.4), _rgb(colors["heir"]))
			else:
				_stand(c, _shown(SpriteArt.figure_frames(d.heir), tex, "heir", Vector2(sb.heir)), p + Vector2(0, cell * 0.3), _figure_size(tex, cell) * GameVillagers.scale_of(d.heir.race_id), facing_dir.x < 0, tint_at.call(sb.heir.x, sb.heir.y), cell, _lift("heir", cell) + up)


## A dungeon's floor seen by the heir: its creatures and the heir as sprites (a circle where there is none), then the dark over
## it all: each tile as dark as GameDungeonArt.darkness says (the heir's own light, torches, braziers and lava lighten it).
## A warning sign over each noticed trap still set, at the screen points `at` gives for its tile's middle.
func _paint_trap_signs(c: Control, cell: float, at: Callable) -> void:
	var font := c.get_theme_default_font()
	var r := maxf(7.0, cell * 0.28)
	for t in GameDungeons.layout(sb.space).get("traps", []):
		if not GameDungeons.trap_noticed(app.dynasty, sb.space, str(t["id"])):
			continue
		var p: Vector2 = at.call(float(t["x"]) + 0.5, float(t["z"]) + 0.5)
		var tri := PackedVector2Array([p + Vector2(0, -r), p + Vector2(r, r * 0.8), p + Vector2(-r, r * 0.8)])
		c.draw_colored_polygon(tri, Color(1.0, 0.82, 0.15))
		c.draw_polyline(tri + PackedVector2Array([tri[0]]), Color.BLACK, 2.0)
		var fs := maxi(8, int(r * 1.3))
		c.draw_string(font, p + Vector2(-r, r * 0.65), "!", HORIZONTAL_ALIGNMENT_CENTER, r * 2.0, fs, Color.BLACK)


func _paint_dungeon(c: Control, origin: Vector2, area: Vector2, centre: Vector2, cell: float, colors: Dictionary) -> void:
	var d: GameDynasty = app.dynasty
	_paint_below(c, origin, area, centre, cell, colors, [], func(_x: int, _z: int) -> Color: return Color.WHITE)
	var th := GameDungeonArt.theme(sb.space)
	if th.is_empty():
		return
	var tint: Array = th["light"]["tint"]
	var lights := GameDungeonArt.lights(sb.space)
	var light_extra := GameFieldSpells.light_tiles(d)
	for k in sb.interior:
		var t := GameInterior._parse(k)
		var at := origin + (Vector2(t) - centre) * cell + area * 0.5
		if at.x > origin.x + area.x or at.y > origin.y + area.y or at.x + cell < origin.x or at.y + cell < origin.y:
			continue
		var dark := GameDungeonArt.darkness(sb.space, t.x, t.y, sb.heir.x, sb.heir.y, lights, light_extra)
		if dark > 0.01:
			c.draw_rect(Rect2(at, Vector2(cell, cell)).grow(0.5), Color(float(tint[0]), float(tint[1]), float(tint[2]), dark))
	_paint_trap_signs(c, cell, func(x: float, z: float) -> Vector2: return origin + (Vector2(x, z) - centre) * cell + area * 0.5)


## The inside of a town building or the family's house: the person who works there and the heir, each as their figure, the one further
## north first. (A circle only where there is no art, as everywhere.)
## Down a mine or cave: the cave creatures and the heir, back to front, then the dark beyond the lamp's reach (`light_radius`).
func _paint_mine(c: Control, origin: Vector2, area: Vector2, centre: Vector2, cell: float, colors: Dictionary) -> void:
	var d: GameDynasty = app.dynasty
	var items: Array = []
	for a in sb.denizens:
		items.append([float(a["z"]) + 0.5, a])
	for a in sb.followers():
		items.append([float(a["z"]) + 0.5, a])
	items.append([float(sb.heir.y) + 1.0, null])
	_by_row(items)
	for it in items:
		if it[1] != null and (it[1] as Dictionary).has("cid"):
			_stand_kept(c, it[1], origin, area, centre, cell, colors, Color.WHITE)
		elif it[1] != null:
			var a: Dictionary = it[1]
			var p := origin + (_gpos("c%s" % a["uid"], "creature", float(a["x"]), float(a["z"])) - centre) * cell + area * 0.5
			var tex: Texture2D = SpriteArt.creature(str(a["id"]))
			if tex == null:
				c.draw_circle(p, maxf(2.0, cell * 0.3), _rgb(colors["creature"]))
			else:
				var s := cell / 16.0 * float(setting("creature_pixel"))
				var w := minf(tex.get_width() * s, cell * float(setting("creature_max_tiles")))
				var h := w * float(tex.get_height()) / float(tex.get_width())
				_stand(c, tex, p + Vector2(0, cell * 0.3), Vector2(w, h), false, Color.WHITE, cell)
		else:
			var hp := origin + (Vector2(sb.heir) + heir_off + Vector2(0.5, 0.5) - centre) * cell + area * 0.5
			var tex: Texture2D = SpriteArt.figure(d.heir)
			if tex == null:
				c.draw_circle(hp, maxf(3.0, cell * 0.4), _rgb(colors["heir"]))
			else:
				_stand(c, tex, hp + Vector2(0, cell * 0.3), _figure_size(tex, cell) * GameVillagers.scale_of(d.heir.race_id), facing_dir.x < 0, Color.WHITE, cell, _lift("heir", cell))
	var lamp := float(GameDelve.cfg("mines")["light_radius"]) + GameFieldSpells.light_tiles(d)
	var half := area / (2.0 * cell) + Vector2(1, 1)
	var me := Vector2(sb.heir) + Vector2(0.5, 0.5)
	for z in range(floori(centre.y - half.y), ceili(centre.y + half.y) + 1):
		for x in range(floori(centre.x - half.x), ceili(centre.x + half.x) + 1):
			var dist := (Vector2(x, z) + Vector2(0.5, 0.5)).distance_to(me)
			if dist <= lamp - 1.0:
				continue
			var dark := clampf((dist - (lamp - 1.0)) / 2.0, 0.0, 1.0) * 0.85
			c.draw_rect(Rect2(origin + (Vector2(x, z) - centre) * cell + area * 0.5, Vector2(cell, cell)), Color(0, 0, 0, dark))


## One of the heir's family in the rooms of the house, standing or in bed, their middle at `p`.
func _paint_kin(c: Control, k: Dictionary, p: Vector2, cell: float) -> void:
	var tex := _villager_tex(k)
	if tex == null:
		return
	var box := _figure_size(tex, cell) * float(k["scale"])
	if bool(k["asleep"]):   # lying along the bed (two tiles long, a tile deep), head to the west
		c.draw_set_transform(p, -PI / 2.0, Vector2.ONE)
		c.draw_texture_rect(tex, Rect2(-box * 0.45, box * 0.9), false)
		c.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		_bubble_pos[str(k["id"])] = p - Vector2(0, cell * 0.4)
		return
	_stand(c, _shown(_villager_frames(k), tex, "v%s" % k["id"], Vector2(k["cell"])), p + Vector2(0, cell * 0.3), box, _villager_flip(k, false), Color.WHITE, cell)
	_bubble_pos[str(k["id"])] = p + Vector2(0, cell * 0.3 - box.y)


func _paint_interior(c: Control, origin: Vector2, area: Vector2, centre: Vector2, cell: float, colors: Dictionary) -> void:
	var d: GameDynasty = app.dynasty
	var items: Array = []   # [depth, kind, thing]
	for pr in GamePeople.in_space(sb.space):
		items.append([float(GamePeople.cell_of(pr).y) + 1.0, "person", pr])
	_bubble_pos.clear()
	for k in GameFamilyHome.indoors(d) if sb.space == GameGoal.house_space() else []:   # the heir's family at home
		items.append([float(k["z"]) + 0.45, "kin", k])
	var realm := sb.realm_here()
	if realm != "":   # a realm's floor: its wildlife, its warden, the relic the warden asked for, and the party
		for a in sb.denizens:
			items.append([float(a["z"]) + 0.5, "foe", a])
		for a in sb.companions:
			items.append([float(a["z"]) + 0.5, "companion", a])
		items.append([float(GameRealmLife.warden_cell(realm).y) + 1.0, "warden", realm])
		if GameRealmLife.relic_on_floor(d, realm):
			items.append([float(GameRealmLife.relic_cell(realm).y) + 0.6, "relic", realm])
	for a in sb.followers():
		items.append([float(a["z"]) + 0.5, "kept", a])
	items.append([float(sb.heir.y) + 1.0, "heir", null])
	_by_row(items)
	var service: Dictionary = GameVillagers.data()["service"].get(str(GameSpaces.space(sb.space).get("layout", "")), {})
	if sb.realm_here() != "":   # a realm's arrival ground: its own colours over the plain floor, the return gate over the way in
		GateArt.paint_arrival(c, sb.realm_here(), sb.interior, origin, area, centre, cell)
	for it in items:
		if str(it[1]) == "person":
			var t := GamePeople.cell_of(it[2])
			var p := origin + (Vector2(t) + Vector2(0.5, 0.5) - centre) * cell + area * 0.5
			var tex: Texture2D = null
			if not service.is_empty():
				tex = SpriteArt.hero(str(service["race"]), str(service["class"]), Color.html(str(service["color"])))
			if tex == null:
				c.draw_circle(p, maxf(3.0, cell * 0.35), _rgb(colors["companion"]))
			else:
				_stand(c, tex, p + Vector2(0, cell * 0.3), _figure_size(tex, cell) * GameVillagers.scale_of(str(service["race"])), false, Color.WHITE, cell)
				_note_keeper(p + Vector2(0, cell * 0.3 - _figure_size(tex, cell).y * GameVillagers.scale_of(str(service["race"]))))
		elif str(it[1]) == "kin":
			_paint_kin(c, it[2], origin + (Vector2(it[2]["x"], it[2]["z"]) - centre) * cell + area * 0.5, cell)
		elif str(it[1]) == "foe":
			var a: Dictionary = it[2]
			var p := origin + (_gpos("c%s" % a["uid"], "creature", float(a["x"]), float(a["z"])) - centre) * cell + area * 0.5
			var tex: Texture2D = SpriteArt.creature(str(a["id"]))
			if tex == null:
				c.draw_circle(p, maxf(2.0, cell * 0.3), _rgb(colors["creature"]))
			else:
				var s := cell / 16.0 * float(setting("creature_pixel"))
				var w := minf(tex.get_width() * s, cell * float(setting("creature_max_tiles")))
				var h := w * float(tex.get_height()) / float(tex.get_width())
				_stand(c, _shown(SpriteArt.creature_frames(str(a["id"])), tex, "c%s" % a["uid"], Vector2(float(a["x"]), float(a["z"]))), p + Vector2(0, cell * 0.3), Vector2(w, h), _faces_right("c%s" % a["uid"], float(a["x"])), Color.WHITE, cell, _lift("c%s" % a["uid"], cell))
		elif str(it[1]) == "kept":
			_stand_kept(c, it[2], origin, area, centre, cell, colors, Color.WHITE)
		elif str(it[1]) == "companion":
			var a: Dictionary = it[2]
			var p := origin + (_gpos("p%s" % a["id"], "companion", float(a["x"]), float(a["z"])) - centre) * cell + area * 0.5
			var tex: Texture2D = _party_figure(str(a["id"]))
			if tex == null:
				c.draw_circle(p, maxf(2.0, cell * 0.3), _rgb(colors["companion"]))
			else:
				_stand(c, _shown(_party_frames(str(a["id"])), tex, "p%s" % a["id"], Vector2(float(a["x"]), float(a["z"]))), p + Vector2(0, cell * 0.3), _figure_size(tex, cell) * _party_scale(str(a["id"])), not _faces_right("p%s" % a["id"], float(a["x"])), Color.WHITE, cell, _lift("p%s" % a["id"], cell))
		elif str(it[1]) == "warden":
			var w: Dictionary = GameRealmLife.warden(str(it[2]))
			var wc := GameRealmLife.warden_cell(str(it[2]))
			var p := origin + (Vector2(wc) + Vector2(0.5, 0.5) - centre) * cell + area * 0.5
			var tex: Texture2D = SpriteArt.hero(str(w["race"]), str(w["class"]), Color.html(str(w["color"])))
			if tex == null:
				c.draw_circle(p, maxf(3.0, cell * 0.35), Color.html(str(w["color"])))
			else:
				_stand(c, tex, p + Vector2(0, cell * 0.3), _figure_size(tex, cell) * GameVillagers.scale_of(str(w["race"])), false, Color.WHITE, cell)
		elif str(it[1]) == "relic":
			var rc := GameRealmLife.relic_cell(str(it[2]))
			var p := origin + (Vector2(rc) + Vector2(0.5, 0.5) - centre) * cell + area * 0.5
			var glow: Color = GameGates.look(str(it[2])).get("glow", Color(0.9, 0.9, 0.6))
			var pulse := 1.0
			c.draw_circle(p, cell * 0.42 * pulse, Color(glow, 0.28))
			var r := cell * 0.22
			c.draw_colored_polygon(PackedVector2Array([p + Vector2(0, -r), p + Vector2(r * 0.7, 0), p + Vector2(0, r), p + Vector2(-r * 0.7, 0)]), glow)
		else:
			var hp := origin + (Vector2(sb.heir) + heir_off + Vector2(0.5, 0.5) - centre) * cell + area * 0.5
			var tex: Texture2D = SpriteArt.figure(d.heir)
			if tex == null:
				c.draw_circle(hp, maxf(3.0, cell * 0.4), _rgb(colors["heir"]))
			else:
				_stand(c, tex, hp + Vector2(0, cell * 0.3), _figure_size(tex, cell) * GameVillagers.scale_of(d.heir.race_id), facing_dir.x < 0, Color.WHITE, cell, _lift("heir", cell))


## Makes the figures of everyone who may be drawn now, together: the villagers, the heir and the companions (a figure first made while
## drawing makes the atlas upload mid-frame, which blanks the sprites drawn before it in that frame).
func _warm_figures() -> void:
	SpriteArt.begin_batch()
	var d: GameDynasty = app.dynasty
	SpriteArt.figure(d.heir)
	for pr in _people_below():
		_below_tex(pr)
	if sb.realm_here() != "":
		var w := GameRealmLife.warden(sb.realm_here())
		SpriteArt.hero(str(w["race"]), str(w["class"]), Color.html(str(w["color"])))
	var service: Dictionary = GameVillagers.data()["service"].get(str(GameSpaces.space(sb.space).get("layout", "")), {})
	if not service.is_empty():
		SpriteArt.hero(str(service["race"]), str(service["class"]), Color.html(str(service["color"])))   # the one who works in the building we are in
	for m in d.party.members:
		_party_figure(str(m["id"]))
	for b in GameTown.all():
		for r in GameVillagers.residents(b):
			_villager_tex(r)
			_villager_frames(r)
	for g in GameWalls.all_gates():
		for r in GameVillagers.guards(g):
			_villager_tex(r)
			_villager_frames(r)
	_warm_frames()
	SpriteArt.end_batch()


## Makes the walk and idle frames of everyone who may be drawn: the heir, the companions, the dungeon's people, the
## villagers and the creatures about (with the figures, in a batch: see _warm_figures). Frames made while drawing would
## blank the sprites drawn before them, so this runs before each frame is drawn, and costs a lookup once they are made.
func _warm_frames() -> void:
	var d: GameDynasty = app.dynasty
	SpriteArt.figure_frames(d.heir)
	FamilyArt.warm(d, sb.heir, sb.space)
	for m in d.party.members:
		_party_frames(str(m["id"]))
	for pr in _people_below():
		_below_frames(pr)
	for a in sb.creatures:
		SpriteArt.creature_frames(str(a["id"]))
	for a in sb.followers():
		_kept_tex(a)
		_kept_frames(a)
	for a in sb.denizens:
		SpriteArt.creature_frames(str(a["id"]))
	for a in sb.landmark_dwellers() + GameHomeGuard.figures(sb):
		SpriteArt.creature_frames(str(a["id"]))
	for w in GameTownGuard.walkers(sb, float(sb.heir.x), float(sb.heir.y), 80.0) + GameQuestRoad.people(sb, float(sb.heir.x), float(sb.heir.y), 80.0):   # the watch of the house's towns, those an errand is about (none without one)
		_villager_tex(w)
		_villager_frames(w)


## What a follower of sb.followers() is drawn by: its key, its picture (a raised one drained and pale) and its frames.
func _kept_key(a: Dictionary) -> String:
	return "u%s" % a["did"] if a.has("did") else "k%s" % a["cid"]


func _kept_tex(a: Dictionary) -> Texture2D:
	return SpriteArt.undead(str(a["species"])) if a.has("did") else SpriteArt.creature(str(a["species"]))


func _kept_frames(a: Dictionary) -> Dictionary:
	return SpriteArt.undead_frames(str(a["species"])) if a.has("did") else SpriteArt.creature_frames(str(a["species"]))


## The frame to draw for something at `pos`: its walk frames while it has moved in the last moment, its idle ones
## otherwise, and the plain `tex` when it has no frames. Cosmetic state only, kept per `key`, like _faces_right.
func _shown(frames: Dictionary, tex: Texture2D, key: String, pos: Vector2) -> Texture2D:
	if frames.is_empty():
		return tex
	var now := float(Time.get_ticks_msec()) / 1000.0
	var before: Variant = _last_pos.get(key)
	if before != null and (before as Vector2).distance_to(pos) > 0.001:
		_moved_at[key] = now
	_last_pos[key] = pos
	return SpriteMotion.pick(frames, key, SpriteMotion.still_moving(float(_moved_at.get(key, -1000.0)), now), now)


## A companion at work (at a node, or at their job) stands there with the frames of one who walks, so they look busy, not idle.
func _busy(a: Dictionary) -> void:
	if str(a["mode"]) == "work":
		_moved_at["p%s" % a["id"]] = float(Time.get_ticks_msec()) / 1000.0


## A villager's frames, as _villager_tex is their picture.
func _villager_frames(r: Dictionary) -> Dictionary:
	if r.has("look"):
		return SpriteArt.figure_frames(r["look"])
	if str(r.get("creature", "")) != "":
		return SpriteArt.creature_frames(str(r["creature"]))
	return SpriteArt.hero_frames(str(r["race"]), str(r["class"]), Color.html(str(r["color"])))


## A companion's frames, kept for as long as they stay the same level (like _party_figure).
func _party_frames(id: String) -> Dictionary:
	var d: GameDynasty = app.dynasty
	var m: Dictionary = d.party.member(id)
	if m.is_empty():
		return {}
	return SpriteArt.figure_frames(d.party.unit(d, m))


## A villager's picture: a person's figure in their race's colours, or a monster's own art.
func _villager_tex(r: Dictionary) -> Texture2D:
	if r.has("look"):   # one of the heir's own family, in their own look
		return SpriteArt.figure(r["look"])
	if str(r.get("creature", "")) != "":
		return SpriteArt.creature(str(r["creature"]))
	return SpriteArt.hero(str(r["race"]), str(r["class"]), Color.html(str(r["color"])))


## Whether to turn a villager's picture round: a person's art faces right and a monster's left; `left` is whether they look west.
func _villager_flip(r: Dictionary, left: bool) -> bool:
	return (not left) if str(r.get("creature", "")) != "" else left


## The people of a building with its roof off (GameVillagers: where they are at this hour; by night they lie in their beds).
func _paint_residents(c: Control, b: Dictionary, at: Vector2, cell: float, dim: Color) -> void:
	var d: GameDynasty = app.dynasty
	var hour := GameDay.hour(d)
	var night := GameDay.is_night(d)
	var who: Array = GameVillagers.residents(b)
	for i in who.size():
		var r: Dictionary = who[i]
		if not GameVillagers.present(d, b, i, hour):
			continue   # out in the street (or in the service they went to)
		var tex := _villager_tex(r)
		if tex == null:
			continue
		var sp: Dictionary = GameVillagers.spot(b, i, hour, night)
		var cellv: Vector2i = sp["cell"]
		if bool(sp["asleep"]):   # lying along the bed (two tiles long, a tile deep), head to the west
			var box := _figure_size(tex, cell) * 0.9 * float(r["scale"])
			c.draw_set_transform(at + (Vector2(cellv) + Vector2(1.0, 0.5)) * cell, -PI / 2.0, Vector2.ONE)
			c.draw_texture_rect(tex, Rect2(-box * 0.5, box), false, dim)
			c.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
			if r.has("look"):
				_bubble_pos[str(r["id"])] = at + (Vector2(cellv) + Vector2(1.0, 0.1)) * cell
		else:
			var rs := _figure_size(tex, cell) * float(r["scale"])
			var feet := at + (Vector2(cellv) + Vector2(0.5, 0.85)) * cell
			_stand(c, _shown(_villager_frames(r), tex, "v%s" % r["id"], Vector2(b["x"], b["z"]) + Vector2(cellv)), feet, rs, _villager_flip(r, false), dim, cell)
			_bubble_pos[str(r["id"])] = feet - Vector2(0, rs.y)


## Whether a creature or companion last moved to the east: it faces the way it last went (kept per key, for the look only).
## The same in the 2.5D view, as it is turned now: whether it last moved to what the screen shows as its right (east, in the view's own turn).
func _faces_right_3d(key: String, x: float, z: float) -> bool:
	var before: Variant = _last_x.get(key)
	var way := Vector2(x - float(before), z - float(_last_z.get(key, z))) if before != null else Vector2.ZERO
	_last_x[key] = x
	_last_z[key] = z
	var seen: Vector2 = view3d.unturned(way)
	if absf(seen.x) > 0.001:
		_east[key] = seen.x > 0.0
		_ways[key] = way
	return bool(_east.get(key, false))


## The view was turned (or put away for the one from above, `quarter` 0): those who stand still are turned with the ground, by the way they last went.
func _turn_figures(quarter: int) -> void:
	if quarter == _figures_quarter:
		return
	_figures_quarter = quarter
	for key in _ways:
		var seen: Vector2 = _ways[key] if quarter == 0 else view3d.unturned(_ways[key])
		if absf(seen.x) > 0.001:
			_east[key] = seen.x > 0.0


## The heir's facing across the screen: below 0 for left. From above it is their step west or east.
func _face_x() -> int:
	return roundi(view3d.unturned(Vector2(facing_dir)).x) if in_3d() else facing_dir.x


## Turns the 2.5D view by a quarter (1 right, -1 left), or back as it was (0). The view from above does not turn.
func turn_view(steps: int) -> void:
	_hud_wait = 0.0   # the minimap's arrow follows at once
	if not wants_3d():
		last_line = str(GameSandbox.data()["text"]["no_turn"])
	elif steps == 0:
		camera.turn_back()
	else:
		camera.turn_by(steps)


func _faces_right(key: String, x: float) -> bool:
	var before: Variant = _last_x.get(key)
	_last_x[key] = x
	if before != null and absf(x - float(before)) > 0.001:
		_east[key] = x > float(before)
	return bool(_east.get(key, false))


## How much larger than its kind a creature is drawn: the masters of the underworld (GameUnderLand.boss) stand far above the rest.
func _giant(id: String) -> float:
	return float(setting("giant_scale")) if not GameUnderLand.boss(id).is_empty() else 1.0


## A figure `figure_tiles` tall, whatever its pixels.
func _figure_size(tex: Texture2D, cell: float) -> Vector2:
	var h := cell * float(setting("figure_tiles"))
	return Vector2(h * float(tex.get_width()) / float(tex.get_height()), h)


## Draws a sprite standing with its feet at `feet`, on a shadow, turned the other way when `flip`. A turned figure is drawn through a transform that mirrors
## it about the middle of its box, so it stands on the same ground as the unturned one (a rect with a negative width does not: it is drawn a box to the right).
func _stand(c: Control, tex: Texture2D, feet: Vector2, box: Vector2, flip: bool, tint: Color, cell: float, lift: float = 0.0) -> void:
	if _cast.z > 0.01 and sb.space == "world":   # the sun's shadow, away from the feet
		var by := Vector2(_cast.x, _cast.y) * cell * float(SeasonLook.setting("figure_tall"))
		var r := box.x * 0.3
		c.draw_set_transform(feet + by * 0.5, by.angle(), Vector2((by.length() * 0.5 + r) / r, 0.5))
		c.draw_circle(Vector2.ZERO, r, Color(0, 0, 0, float(setting("shadow_alpha")) * 0.8 * _cast.z))
	c.draw_set_transform(feet, 0.0, Vector2(1.0, 0.4))
	c.draw_circle(Vector2.ZERO, box.x * 0.4, Color(0, 0, 0, float(setting("shadow_alpha"))))
	c.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	var at := feet - Vector2(box.x * 0.5, box.y - cell * 0.1 + lift)   # `lift`: the stride's bob, the shadow stays on the ground
	if flip:
		c.draw_set_transform(at + Vector2(box.x, 0.0), 0.0, Vector2(-1.0, 1.0))
		c.draw_texture_rect(tex, Rect2(Vector2.ZERO, box), false, tint)
		c.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	else:
		c.draw_texture_rect(tex, Rect2(at, box), false, tint)


## A companion's size against a human, by their race (a halfling is smaller, an orc larger).
func _party_scale(id: String) -> float:
	var m: Dictionary = app.dynasty.party.member(id)
	if m.is_empty():
		return 1.0
	var key := "%s:%d" % [id, int(m.get("level", 0))]
	if not _scales.has(key):
		_scales[key] = GameVillagers.scale_of(app.dynasty.party.unit(app.dynasty, m).race_id)
	return float(_scales[key])


## A companion's figure (their class in their race's colours), kept for as long as they stay the same level.
func _party_figure(id: String) -> Texture2D:
	var d: GameDynasty = app.dynasty
	var m: Dictionary = d.party.member(id)
	if m.is_empty():
		return null
	var key := "%s:%d" % [id, int(m.get("level", 0))]
	if not _figures.has(key):
		_figures[key] = SpriteArt.figure(d.party.unit(d, m))
	return _figures[key]


## The control over the tiles: it only hands its drawing back to the screen.
class Overlay extends Control:
	var screen: Control

	func _draw() -> void:
		if screen != null:
			screen._paint(self)


static func _rgb(v: Array) -> Color:
	return Color(float(v[0]), float(v[1]), float(v[2]))
