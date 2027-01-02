## Screenshots of the game's key screens, drawn by the real renderer on a virtual display, for comparing with the
## ones kept in tests/screenshots so a change to a screen or to the art is seen in review.
##
## Needs a window, so under a virtual display (software rendering is enough):
##   xvfb-run -a -s "-screen 0 1280x720x24" godot --path . --rendering-driver opengl3 --audio-driver Dummy -s res://tools/screenshots.gd -- [mode=check|update|render] [dir=tests/screenshots] [out=/tmp/shots] [part=1/3] [only=name,name]
##   mode=render  just draw the screens into `out`
##   mode=check   draw them into `out`, compare each with `dir`/<name>.png and exit 1 on any that differ, any
##                with no stored image and any stored image no screen draws (differences go to out/diff)
##   part=1/3     only the first stretch of the screens (2/3 and 3/3 are the rest: PART_STARTS): CI draws them side by side
##   mode=update  draw them into `dir`: the new stored images (commit them with the change that moved them)
##   mode=store   draw the store's pictures (STORE_SHOTS: a few screens at 1920x1080, and the phone layout at
##                2532x1170) into `out` (default build/store). The virtual display must be at least that big:
##                xvfb-run -a -s "-screen 0 2600x1200x24" ... -- mode=store
## The screens are drawn with reduced motion, fixed seeds and the game's own fonts, so a run is repeatable.
extends SceneTree

const GameApp := preload("res://ui/play/game_app.gd")
const LessonOffer := preload("res://ui/play/lesson_offer.gd")
const World3DDungeon := preload("res://ui/play/world3d_dungeon.gd")
const UiSettings := preload("res://ui/play/ui_settings.gd")
const TouchHint := preload("res://ui/play/touch_hint.gd")
const SpriteArt := preload("res://ui/play/sprite_art.gd")
const Diff := preload("res://tools/screenshot_diff.gd")
const ShopPanel := preload("res://ui/play/shop_panel.gd")
const ChroniclePanel := preload("res://ui/play/chronicle_panel.gd")
const HousePanel := preload("res://ui/play/house_panel.gd")
const KingdomPanel := preload("res://ui/play/kingdom_panel.gd")
const TrialsPanel := preload("res://ui/play/trials_panel.gd")
const RealmsPanel := preload("res://ui/play/realms_panel.gd")
const LooksPanel := preload("res://ui/play/looks_panel.gd")
const CraftPanel := preload("res://ui/play/craft_panel.gd")
const HeirloomPanel := preload("res://ui/play/heirloom_panel.gd")
const MapPanel := preload("res://ui/play/map_panel.gd")
const SkillTreePanel := preload("res://ui/play/skill_tree_panel.gd")
const TavernPanel := preload("res://ui/play/tavern_panel.gd")
const BoardPanel := preload("res://ui/play/board_panel.gd")
const GraphicsSettings := preload("res://ui/play/graphics_settings.gd")
const SEED := 77   # the house's seed (and so the world's): a warrior of seed 77 founds it
const TMP := "user://screenshots_tmp/"
const DESKTOP := Vector2i(1280, 720)
const PHONE := Vector2i(844, 390)

## name, size, touch (the phone layout), and the screen to show. The screens are a NEW GAME's (the world, the towns, the dungeons and the far land
## laid out from the seed, as GameDynasty.new_game makes them), aimed through the data (GameTravel, GameWalls, GameWorldGen, GameDelve, the dungeons' rooms),
## so a change to the world moves the camera with it. The few `old_save_*` screens, whose screen is written `oldsave:<screen>`, are an OLD SAVE's
## (world_gen, town_gen, delve_gen and far_gen 0: the authored home map, its round-walled towns and its authored dungeon floors) so that stays drawn too.
const SHOTS := [
	["title", DESKTOP, false, "title"],
	["life", DESKTOP, false, "life"],
	["shop", DESKTOP, false, "shop"],
	["map", DESKTOP, false, "map"],
	["house", DESKTOP, false, "house"],
	["trials", DESKTOP, false, "trials"],
	["kingdom", DESKTOP, false, "held:kingdom"],
	["kingdom_watch", DESKTOP, false, "told:kingdom"],
	["kingdom_allies", DESKTOP, false, "ally:kingdom"],
	["looks", DESKTOP, false, "looks"],
	["skill_tree", DESKTOP, false, "skills"],
	["chronicle", DESKTOP, false, "chronicle"],
	["chronicle_titles", DESKTOP, false, "titles"],
	["chronicle_creatures", DESKTOP, false, "creatures"],
	["chronicle_farm", DESKTOP, false, "farm"],
	["chronicle_undead_gate", DESKTOP, false, "undead_gate"],
	["menu", DESKTOP, false, "menu"],
	["report", DESKTOP, false, "report"],
	["event", DESKTOP, false, "event"],
	["battle_town", DESKTOP, false, "battle:kingshold"],
	["battle_swamp", DESKTOP, false, "battle:mirefen"],
	["town", DESKTOP, false, "town"],
	["family_yard", DESKTOP, false, "family:yard"],
	["inheritance_disputed", DESKTOP, false, "inherit:disputed"],
	["inheritance_phone", PHONE, true, "inherit:claims"],
	["family_yard_25d", DESKTOP, false, "world25d_family:yard"],
	["family_inside", DESKTOP, false, "family:inside"],
	["family_inside_25d", DESKTOP, false, "world25d_family:inside"],
	["river", DESKTOP, false, "river"],
	["lake", DESKTOP, false, "lake"],
	["gate", DESKTOP, false, "gate"],
	["gate_held", DESKTOP, false, "held:gate"],
	["gate_host", DESKTOP, false, "host:gate"],
	["cave_mouth", DESKTOP, false, "mouth"],
	["settlement", DESKTOP, false, "settle:village"],
	["settle_offer", DESKTOP, false, "settle:offer"],
	["settle_town", DESKTOP, false, "settle:town"],
	["town_25d", DESKTOP, false, "world25d"],
	["gate_25d", DESKTOP, false, "world25d_gate"],
	["river_25d", DESKTOP, false, "world25d_river"],
	["settlement_25d", DESKTOP, false, "world25d_settle:village"],
	["settle_town_25d", DESKTOP, false, "world25d_settle:town"],
	["far_town", DESKTOP, false, "far_town"],
	["old_save_town", DESKTOP, false, "oldsave:town"],
	["old_save_gate", DESKTOP, false, "oldsave:gate"],
	["old_save_river", DESKTOP, false, "oldsave:river"],
	["homestead", DESKTOP, false, "homestead"],
	["dollhouse", DESKTOP, false, "dollhouse"],
	["family_rooms", DESKTOP, false, "rooms"],
	["family_rooms_25d", DESKTOP, false, "world25d_rooms"],
	["room_kitchen", DESKTOP, false, "rooms:kitchen"],
	["room_guide", DESKTOP, false, "rooms:guide"],
	["room_guide_phone", PHONE, true, "rooms:guide"],
	["trial_site", DESKTOP, false, "trial_site"],
	["turned", DESKTOP, false, "turned"],
	["wilds_forest", DESKTOP, false, "wilds_forest"],
	["wilds_swamp", DESKTOP, false, "wilds_swamp"],
	["wilds_fae", DESKTOP, false, "wilds_fae"],
	["wilds_tundra", DESKTOP, false, "wilds_tundra"],
	["wilds_farm", DESKTOP, false, "wilds_farm"],
	["dungeon_barrow", DESKTOP, false, "dungeon:hollow_barrow:ossuary"],
	["dungeon_floor", DESKTOP, false, "dungeon:hollow_barrow:stairs:floor2"],
	["dungeon_floor_25d", DESKTOP, false, "world25d_dungeon:hollow_barrow:stairs:floor3,all"],
	["far_dungeon_door", DESKTOP, false, "world25d_entrance:far"],
	["far_dungeon_floor", DESKTOP, false, "dungeon:far:stairs:floor2"],
	["far_dungeon_captive", DESKTOP, false, "dungeon:far_captive:captive"],
	["far_dungeon_lock_25d", DESKTOP, false, "world25d_dungeon:far_lock:lock:all"],
	["far_dungeon_deep", DESKTOP, false, "dungeon:far_lock:lock:deep"],
	["battle_guardian", DESKTOP, false, "guardian:deadly"],
	["dungeon_ember", DESKTOP, false, "dungeon:emberpeak:smelter"],
	["dungeon_warren", DESKTOP, false, "dungeon:goblin_warrens:barracks"],
	["old_save_dungeon_barrow", DESKTOP, false, "oldsave:dungeon:hollow_barrow:0,3"],
	["dungeon_entrance", DESKTOP, false, "entrance:the_rift"],
	["forge_inside", DESKTOP, false, "interior:hearthmere/forge"],
	["phone_life", PHONE, true, "life"],
	["phone_battle", PHONE, true, "battle:kingshold"],
	["kingdom_crown", DESKTOP, false, "crown:kingdom"],
	["kingdom_crown_phone", PHONE, true, "crown:kingdom"],
	["coronation", DESKTOP, false, "crown:coronation"],
	["succession_crown", DESKTOP, false, "crown:succession"],
	["world_map_crown", DESKTOP, false, "crown:worldmap"],
	["world_map_crown_25d", DESKTOP, false, "crown:worldmap25d"],
	["town_turned", DESKTOP, false, "turn1:world25d"],
	["autumn_25d", DESKTOP, false, "season1:world25d_homestead"],
	["winter", DESKTOP, false, "season2:town"],
	["winter_25d", DESKTOP, false, "season2:world25d"],
	["farm", DESKTOP, false, "farm"],
	["lair", DESKTOP, false, "lair"],
	["lair_25d", DESKTOP, false, "world25d_lair"],
	["lair_map", DESKTOP, false, "lair_map"],
	["farm_25d", DESKTOP, false, "season1:world25d_farm"],
	["farm_stock_25d", DESKTOP, false, "world25d_farm_stock"],
	["farm_raid_25d", DESKTOP, false, "world25d_farm_raid"],
	["farm_panel_phone", PHONE, true, "farm_panel"],
	["gate_turned", DESKTOP, false, "turn1:world25d_gate"],
	["river_turned", DESKTOP, false, "turn2:world25d_river"],
	["night_turned", DESKTOP, false, "turn2:world25d_night"],
	["dungeon_turned", DESKTOP, false, "turn3:oldsave:world25d_dungeon:hollow_barrow:0,3:all,open"],
	["town_turned_phone", PHONE, true, "turn3:world25d"],
	["settle_yard", DESKTOP, false, "settle:yard"],
	["settle_held_25d", DESKTOP, false, "world25d_settle:held"],
	["far_market", DESKTOP, false, "far_town_market"],
	["far_festival", DESKTOP, false, "far_town_festival"],
	["far_festival_25d", DESKTOP, false, "far_town_festival25d"],
	["festival_panel_phone", PHONE, true, "festival_panel"],
	["far_board", DESKTOP, false, "far_board"],
	["gate_alarm", DESKTOP, false, "alarm:gate"],
	["gate_alarm_25d", DESKTOP, false, "alarm:world25d_gate"],
	["ice_crossing", DESKTOP, false, "field_ice"],
	["ward", DESKTOP, false, "field_ward"],
	["sneak", DESKTOP, false, "sneak"],
	["sneak_25d", DESKTOP, false, "world25d_sneak"],
	["wild_life", DESKTOP, false, "wild_life"],
	["wild_life_25d", DESKTOP, false, "world25d_wild_life"],
	["board", DESKTOP, false, "board"],
	["errand_road", DESKTOP, false, "errand:gate"],
	["errand_captive", DESKTOP, false, "captive:gate"],
	["asker", DESKTOP, false, "asker:town"],
	["asker_25d", DESKTOP, false, "asker:world25d"],
	["asker_panel", DESKTOP, false, "asker_panel:town"],
	["under_fungus_25d", DESKTOP, false, "world25d_under:fungus"],
	["under_hold", DESKTOP, false, "under:hold_warden"],
	["under_root_25d", DESKTOP, false, "world25d_under:wyrm_hoard"],
	["under_map", DESKTOP, false, "under:hold_trader:map"],
	["under_dug_25d", DESKTOP, false, "world25d_under:darkrock:dug"],
	["under_dug", DESKTOP, false, "under:halls:dug"],
	["under_dug_phone", PHONE, true, "world25d_under:shore:dug"],
	["under_still_25d", DESKTOP, false, "world25d_under:still"],
	["under_still", DESKTOP, false, "under:still_blower:tale"],
	["under_tale", DESKTOP, false, "world25d_under:hold_elder:tale:folk"],
	["under_kindled_25d", DESKTOP, false, "world25d_under:kindle:burst"],
	["under_watch", DESKTOP, false, "under:watch_keeper"],
	["under_cradle_25d", DESKTOP, false, "world25d_under:sleeper_hoard"],
	["under_memory", DESKTOP, false, "under:memory"],
]

## The screens CI draws side by side (`part=`): each part is one stretch of SHOTS from the screen named here to the next part's. Named, and not dealt out by
## count: a few pictures show what the one before left behind (what a town or the ground keeps between two worlds), so a screen must keep its neighbour when others are added.
const PART_STARTS := ["title", "settlement_25d", "world_map_crown_25d"]

## Look-only extras (never compared, never stored): the world map with a town's card up, and the town with a map pin set, whose minimap
## shows the arrow. Made only when named in `only=`.
const LOOK_SHOTS := [
	["far_dungeon_captive_25d", DESKTOP, false, "world25d_dungeon:far_captive:captive:all"],
	["far_dungeon_deep_25d", DESKTOP, false, "world25d_dungeon:far_lock:lock:deep,all"],
	["sneak_phone", PHONE, true, "world25d_sneak"],
	["family_roof", DESKTOP, false, "family:roof"],
	["family_roof_25d", DESKTOP, false, "world25d_family:roof"],
	["family_night", DESKTOP, false, "family:night"],
	["family_night_25d", DESKTOP, false, "world25d_family:night"],
	["family_abed", DESKTOP, false, "family:abed"],
	["family_abed_25d", DESKTOP, false, "world25d_family:abed"],
	["board_phone", PHONE, true, "board"],
	["errand_road_25d", DESKTOP, false, "errand:world25d_gate"],
	["asker_done", DESKTOP, false, "asker_done:town"],
	["asker_done_25d", DESKTOP, false, "asker_done:world25d"],
	["asker_phone", PHONE, true, "asker:world25d"],
	["asker_panel_phone", PHONE, true, "asker_panel:town"],
	["errand_captive_25d", DESKTOP, false, "captive:world25d_gate"],
	["ring", DESKTOP, false, "ring"],
	["kingdom_phone", PHONE, true, "held:kingdom"],
	["settle_offer_phone", PHONE, true, "settle:offer"],
	["settle_card", DESKTOP, false, "settle:card"],
	["settle_pale", DESKTOP, false, "settle:pale"],
	["settle_pale_25d", DESKTOP, false, "world25d_settle:pale"],
	["settle_works", DESKTOP, false, "settle:works"],
	["settle_works_phone", PHONE, true, "settle:works"],
	["settle_begun", DESKTOP, false, "settle:begun"],
	["settle_begun_25d", DESKTOP, false, "world25d_settle:begun"],
	["settle_half", DESKTOP, false, "settle:half"],
	["settle_half_25d", DESKTOP, false, "world25d_settle:half"],
	["settle_night", DESKTOP, false, "settle:night"],
	["settle_night_25d", DESKTOP, false, "world25d_settle:night"],
	["settle_map", DESKTOP, false, "settle:map"],
	["settle_watch", DESKTOP, false, "settle:watch"],
	["settle_watch_25d", DESKTOP, false, "world25d_settle:watch"],
	["settle_held", DESKTOP, false, "settle:held"],
	["settle_yard_25d", DESKTOP, false, "world25d_settle:yard"],
	["settle_yard_begun", DESKTOP, false, "settle:yard_begun"],
	["settle_yard_begun_25d", DESKTOP, false, "world25d_settle:yard_begun"],
	["far_market_25d", DESKTOP, false, "far_town_market25d"],
	["kingdom_watch_phone", PHONE, true, "told:kingdom"],
	["kingdom_allies_phone", PHONE, true, "ally:kingdom"],
	["gate_allies", DESKTOP, false, "ally:gate"],
	["gate_allies_25d", DESKTOP, false, "ally:world25d_gate"],
	["town_envoy", DESKTOP, false, "ally:town"],
	["ally_event", DESKTOP, false, "ally:event_kept"],
	["world_map_allies", DESKTOP, false, "ally:worldmap"],
	["world_map_allies_25d", DESKTOP, false, "ally:worldmap25d"],
	["gate_held_25d", DESKTOP, false, "held:world25d_gate"],
	["gate_host_25d", DESKTOP, false, "host:world25d_gate"],
	["town_fallen", DESKTOP, false, "fallen:town"],
	["town_fallen_25d", DESKTOP, false, "fallen:world25d"],
	["kingdom_host", DESKTOP, false, "host:kingdom"],
	["town_host_event", DESKTOP, false, "host:event_kept"],
	["world_map_held", DESKTOP, false, "held:worldmap"],
	["world_map_held_25d", DESKTOP, false, "held:worldmap25d"],
	["jobs", DESKTOP, false, "jobs"],
	["jobs_25d", DESKTOP, false, "world25d_jobs"],
	["life_house", DESKTOP, false, "life_house"],
	["intro", DESKTOP, false, "intro"],
	["lesson_offer", DESKTOP, false, "lesson_offer"],
	["lesson_page", DESKTOP, false, "lesson_page"],
	["lesson_offer_phone", PHONE, true, "lesson_offer"],
	["life_house_phone", PHONE, true, "life_house"],
	["world_map", DESKTOP, false, "worldmap"],
	["world_map_phone", PHONE, true, "worldmap"],
	["world_map_25d", DESKTOP, false, "worldmap25d"],
	["world_map_25d_phone", PHONE, true, "worldmap25d"],
	["world_pin", DESKTOP, false, "worldpin"],
	["walk_ask", DESKTOP, false, "walkask"],
	["walk_ask_phone", PHONE, true, "walkask"],
	["walk_arrived", DESKTOP, false, "walkarrived"],
	["lake_25d", DESKTOP, false, "world25d_lake"],
	["far_town_25d", DESKTOP, false, "far_town25d"],
	["far_wilds", DESKTOP, false, "far_wilds"],
	["world_airship", DESKTOP, false, "airship"],
	["world_25d_airship", DESKTOP, false, "world25d_airship"],
	["world_boat", DESKTOP, false, "boat"],
	["world_25d_boat", DESKTOP, false, "world25d_boat"],
	["world_boat_crew", DESKTOP, false, "boat_crew"],
	["world_25d_boat_crew", DESKTOP, false, "world25d_boat_crew"],
	["boat_panel", DESKTOP, false, "boat_panel"],
	["boat_panel_phone", PHONE, true, "boat_panel"],
	["ferry_landing", DESKTOP, false, "boat_dock"],
	["ferry_landing_25d", DESKTOP, false, "world25d_boat_dock"],
	["ferry_panel", DESKTOP, false, "boat_ferry"],
	["ferry_panel_phone", PHONE, true, "boat_ferry"],
	["world_sea", DESKTOP, false, "sea_life"],
	["world_25d_sea", DESKTOP, false, "world25d_sea_life"],
	["battle_sea", DESKTOP, false, "sea_fight"],
	["battle_sea_25d", DESKTOP, false, "world25d_sea_fight"],
	["battle_sea_phone", PHONE, true, "sea_fight"],
	["roadside", DESKTOP, false, "roadside"],
	["roadside_night", DESKTOP, false, "roadside_night"],
	["gear_worn", DESKTOP, false, "gearworn"],
	["gear_worn_phone", PHONE, true, "gearworn"],
	["gear_mend", DESKTOP, false, "gearmend"],
	["gear_mend_phone", PHONE, true, "gearmend"],
	["gear_mend_home", DESKTOP, false, "gearmendhome"],
	["fishing_panel", DESKTOP, false, "fishing"],
	["fishing_book", DESKTOP, false, "fishbook"],
	["menu_pause", DESKTOP, false, "pause"],
	["menu_pause_phone", PHONE, true, "pause"],
	["menu_toasts", DESKTOP, false, "toasts"],
	["menu_title_new", DESKTOP, false, "title_new"],
	["menu_title_phone", PHONE, true, "title"],
	["menu_options_access", DESKTOP, false, "options:access"],
	["menu_options_graphics", DESKTOP, false, "options:graphics"],
	["menu_options_phone", PHONE, true, "options:sound"],
	["battle_boss", DESKTOP, false, "boss:hollow_king"],
	["battle_elite", DESKTOP, false, "elite:wolf"],
	["battle_beasts", DESKTOP, false, "beasts:kingshold"],
	["battle_beasts_phone", PHONE, true, "beasts:kingshold"],
	["battle_undead", DESKTOP, false, "undead:kingshold"],
	["battle_undead_phone", PHONE, true, "undead:kingshold"],
	["raise_dead", DESKTOP, false, "raise:kingshold"],
	["raise_dead_phone", PHONE, true, "raise:kingshold"],
	["battle_boss_phone", PHONE, true, "boss:vaerthax"],
	["death_summary", DESKTOP, false, "death"],
	["death_summary_phone", PHONE, true, "death"],
	["drops", DESKTOP, false, "drops"],
	["world_25d", DESKTOP, false, "world25d"],
	["world_25d_night", DESKTOP, false, "world25d_night"],
	["world_25d_fog_night", DESKTOP, false, "world25d_fog_night"],
	["world_25d_fog", DESKTOP, false, "world25d_fog"],
	["world_25d_homestead", DESKTOP, false, "world25d_homestead"],
	["world_25d_dollhouse", DESKTOP, false, "world25d_dollhouse"],
	["world_25d_upstairs", DESKTOP, false, "world25d_upstairs"],
	["world_25d_build", DESKTOP, false, "world25d_build"],
	["world_25d_gate", DESKTOP, false, "world25d_gate"],
	["world_25d_gate_night", DESKTOP, false, "world25d_gate_night"],
	["world_25d_preview", DESKTOP, false, "world25d_preview"],
	["world_25d_forest", DESKTOP, false, "world25d_forest"],
	["world_25d_snow", DESKTOP, false, "world25d_snow"],
	["world_25d_rain", DESKTOP, false, "world25d_rain"],
	["world_25d_interior", DESKTOP, false, "world25d_interior"],
	["world_25d_camp", DESKTOP, false, "world25d_camp"],
	["world_25d_drops", DESKTOP, false, "world25d_drops"],
	["world_25d_roadside", DESKTOP, false, "world25d_roadside"],
	["world_ride", DESKTOP, false, "world_ride:horse"],
	["world_25d_ride", DESKTOP, false, "world25d_ride:wolf"],
	["world_25d_ride_drake", DESKTOP, false, "world25d_ride:drake"],
	["world_25d_ride_party", DESKTOP, false, "world25d_ride:party"],
	["world_ride_party", DESKTOP, false, "world_ride:party"],
	["dead_wait_kingshold", DESKTOP, false, "dead_wait:kingshold"],
	["dead_wait_ironford", DESKTOP, false, "dead_wait:ironford"],
	["dead_wait_25d_kingshold", DESKTOP, false, "world25d_dead_wait:kingshold"],
	["dead_wait_25d_ironford", DESKTOP, false, "world25d_dead_wait:ironford"],
	["world_beasts", DESKTOP, false, "world_beasts"],
	["world_25d_beasts", DESKTOP, false, "world25d_beasts"],
	["dungeon_beasts", DESKTOP, false, "kept:dungeon:goblin_warrens:barracks"],
	["dungeon_beasts_25d", DESKTOP, false, "kept:world25d_dungeon:goblin_warrens:barracks:all"],
	["forge_beasts", DESKTOP, false, "kept:interior:hearthmere/forge"],
	["forge_beasts_25d", DESKTOP, false, "kept:world25d_interior"],
	["cave_beasts", DESKTOP, false, "kept:cave:0"],
	["cave_beasts_25d", DESKTOP, false, "kept:world25d_cave:0"],
	["mine_beasts_25d", DESKTOP, false, "kept:world25d_mine:1"],
	["world_25d_dungeon", DESKTOP, false, "oldsave:world25d_dungeon:hollow_barrow:0,3:all,open"],
	["world_25d_dungeon_boss", DESKTOP, false, "oldsave:world25d_dungeon:hollow_barrow:0,8:all"],
	["world_25d_dungeon_dark", DESKTOP, false, "oldsave:world25d_dungeon:the_rift:0,3"],
	["world_25d_dungeon_ember", DESKTOP, false, "oldsave:world25d_dungeon:emberpeak:5,7:all,open"],
	["world_25d_dungeon_temple", DESKTOP, false, "oldsave:world25d_dungeon:sunken_temple:-5,-1:all"],
	["world_25d_dungeon_warren", DESKTOP, false, "oldsave:world25d_dungeon:goblin_warrens:-4,-1:all,open"],
	["world_25d_dungeon_halls", DESKTOP, false, "oldsave:world25d_dungeon:deepstone_halls:11,-1:all,open"],
	["world_25d_mine", DESKTOP, false, "world25d_mine:0"],
	["world_25d_mine_deep", DESKTOP, false, "world25d_mine:2"],
	["under_camp_25d", DESKTOP, false, "world25d_under:camp_keeper"],
	["under_camp", DESKTOP, false, "under:camp_keeper"],
	["under_hold_25d", DESKTOP, false, "world25d_under:hold_warden"],
	["under_shore_25d", DESKTOP, false, "world25d_under:shore"],
	["under_ember_25d", DESKTOP, false, "world25d_under:ember"],
	["under_crystal_25d", DESKTOP, false, "world25d_under:crystal"],
	["under_halls_25d", DESKTOP, false, "world25d_under:shaft"],
	["under_ruin_25d", DESKTOP, false, "world25d_under:ruin"],
	["under_root", DESKTOP, false, "under:wyrm_hoard"],
	["under_fungus", DESKTOP, false, "under:fungus"],
	["under_folk", DESKTOP, false, "world25d_under:hold_trader:folk"],
	["under_fight_25d", DESKTOP, false, "world25d_under:shore:fight"],
	["under_fight_wyrm_25d", DESKTOP, false, "world25d_under:wyrm_hoard:fight"],
	["under_fight_ember", DESKTOP, false, "under:ember:fight"],
	["under_fight_fungus_25d", DESKTOP, false, "world25d_under:fungus:fight"],
	["under_still_phone", PHONE, true, "world25d_under:still_speaker:tale"],
	["under_tale_phone", PHONE, true, "world25d_under:hold_elder:tale:folk"],
	["under_still_glass", DESKTOP, false, "world25d_under:listening_glass"],
	["under_still_trade", DESKTOP, false, "under:still_trader:folk"],
	["under_tale_map", DESKTOP, false, "under:still_speaker:tale:map"],
	["under_gap_25d", DESKTOP, false, "world25d_under:gap"],
	["under_gap", DESKTOP, false, "under:gap"],
	["under_slag_25d", DESKTOP, false, "world25d_under:slag"],
	["under_slag", DESKTOP, false, "under:slag"],
	["under_kindle", DESKTOP, false, "under:kindle:burst"],
	["under_ash_fire_25d", DESKTOP, false, "world25d_under:ash_fire:burst"],
	["under_ash_25d", DESKTOP, false, "world25d_under:ash"],
	["under_forge_25d", DESKTOP, false, "world25d_under:forge"],
	["under_forge", DESKTOP, false, "under:forge"],
	["under_watch_25d", DESKTOP, false, "world25d_under:watch_keeper"],
	["under_hoist_25d", DESKTOP, false, "world25d_under:hoist"],
	["under_fire_25d", DESKTOP, false, "world25d_under:glass_fire:burst"],
	["under_banked", DESKTOP, false, "under:banked"],
	["under_banked_up_25d", DESKTOP, false, "world25d_under:banked_up"],
	["under_gap_up_25d", DESKTOP, false, "world25d_under:gap_up"],
	["under_memory_25d", DESKTOP, false, "world25d_under:memory"],
	["under_voice", DESKTOP, false, "under:first_voice"],
	["under_voice_25d", DESKTOP, false, "world25d_under:first_voice:folk"],
	["under_paleroot_25d", DESKTOP, false, "world25d_under:paleroot"],
	["under_mere_25d", DESKTOP, false, "world25d_under:mere"],
	["under_mere", DESKTOP, false, "under:mere"],
	["under_rime_25d", DESKTOP, false, "world25d_under:rime"],
	["under_rime", DESKTOP, false, "under:rime"],
	["under_far_door_25d", DESKTOP, false, "world25d_under:far_door"],
	["under_first_house_25d", DESKTOP, false, "world25d_under:first_house"],
	["under_hunt_25d", DESKTOP, false, "world25d_under:frozen_hunt"],
	["under_boat_25d", DESKTOP, false, "world25d_under:first_boat"],
	["under_root_end_25d", DESKTOP, false, "world25d_under:root_end"],
	["under_cradle", DESKTOP, false, "under:sleeper_hoard"],
	["under_kindled_map", DESKTOP, false, "under:hoist:map"],
	["under_first_map", DESKTOP, false, "under:memory:map"],
	["under_fight_slag_25d", DESKTOP, false, "world25d_under:slag:fight"],
	["under_fight_rime", DESKTOP, false, "under:rime:fight"],
	["under_fight_sleeper_25d", DESKTOP, false, "world25d_under:sleeper_hoard:fight"],
	["under_fight_memory_25d", DESKTOP, false, "world25d_under:first_house:fight"],
	["battle_25d", DESKTOP, false, "battle25d:kingshold"],
	["battle_25d_forest", DESKTOP, false, "battle25d:whisperwood"],
	["battle_25d_night", DESKTOP, false, "battle25d:mirefen:night"],
	["battle_25d_crypt", DESKTOP, false, "battle25d:hollow_barrow"],
	["battle_25d_boss", DESKTOP, false, "battle25d_boss:hollow_king"],
	["battle_25d_phone", PHONE, true, "battle25d:highcrag"],
	["title_25d", DESKTOP, false, "screens25d:title"],
	["title_25d_new", DESKTOP, false, "screens25d:title_new"],
	["title_25d_phone", PHONE, true, "screens25d:title"],
	["life_25d", DESKTOP, false, "screens25d:life"],
	["life_25d_phone", PHONE, true, "screens25d:life"],
	["life_25d_home", DESKTOP, false, "screens25d:life:hearthmere"],
	["life_25d_forest", DESKTOP, false, "screens25d:life:whisperwood:fog"],
	["life_25d_swamp", DESKTOP, false, "screens25d:life:mirefen:night"],
	["life_25d_dungeon", DESKTOP, false, "screens25d:life:hollow_barrow"],
	["realms", DESKTOP, false, "realms"],
	["realms_phone", PHONE, true, "realms"],
]

## The pictures for a store page: the same screens, bigger. Nothing compares them; they are made on demand.
const STORE_DESKTOP := Vector2i(1920, 1080)
const STORE_PHONE := Vector2i(2532, 1170)
const STORE_SHOTS := [
	["store_life", STORE_DESKTOP, false, "life"],
	["store_battle", STORE_DESKTOP, false, "battle:kingshold"],
	["store_battle_swamp", STORE_DESKTOP, false, "battle:mirefen"],
	["store_map", STORE_DESKTOP, false, "map"],
	["store_skill_tree", STORE_DESKTOP, false, "skills"],
	["store_chronicle", STORE_DESKTOP, false, "chronicle"],
	["store_phone_life", STORE_PHONE, true, "life"],
	["store_phone_battle", STORE_PHONE, true, "battle:kingshold"],
]

## The wilds shots: the place whose anchor they are taken from, and the offset in tiles (the same seed always: 77).
const WILDS_SPOTS := {
	"wilds_forest": ["whisperwood", 14, -8],
	"wilds_swamp": ["mirefen", 6, 4],
	"wilds_fae": ["elderglade", 0, 3],
	"wilds_tundra": ["frostreach", 12, 8],
}

var app: Node
var d: GameDynasty
var kept := false      # (look-only, `kept:` before a shot's screen) a wolf and an ogre were sent along and come into the interior with the heir
var held := false      # the shot's house holds towns (`held:<screen>`)
var shot_kind := ""   # the screen of the shot being taken, its prefixes gone
var alarm := false    # a wolf has come before the shot's gate, and the town has seen it (`alarm:<screen>`)
var town_trouble := "" # and what is the matter in one of them (`told:<screen>`: one is told of, the heir in that town; `host:<screen>`: a host before its gate; `fallen:<screen>`: it has just fallen; `ally:<screen>`: one is told of, an ally's riders stand there and its envoy waits)
var many_rooms := false   # the family house being raised is one of a room of each kind (_build_rooms)
var season := 0
var old_save := false   # the shot being drawn is an old save's (see SHOTS): the authored world


func _init() -> void:
	_run.call_deferred()


func _arg(key: String, default: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with(key + "="):
			return a.substr(key.length() + 1)
	return default


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _run() -> void:
	GameData.load_all()
	var mode := _arg("mode", "render")
	var dir := _arg("dir", "tests/screenshots")
	var out := _arg("out", "build/store" if mode == "store" else "/tmp/shots")
	var only := _arg("only", "")
	var names: Array = Array(only.split(",", false))
	var part := part_of(_arg("part", "1/1"))
	if part == Vector2i.ZERO or part.y not in [1, PART_STARTS.size()]:
		print("part= must be like 1/%d: which of the parts of PART_STARTS." % PART_STARTS.size())
		quit(2)
		return
	if DisplayServer.get_name() == "headless":
		print("This needs a window: run it under a virtual display (see the top of tools/screenshots.gd).")
		quit(2)
		return
	var target := dir if mode == "update" else out
	DirAccess.make_dir_recursive_absolute(target)
	DirAccess.make_dir_recursive_absolute(TMP)
	GameDynasty.save_path = TMP + "save.json"
	UiSettings.path = TMP + "settings.cfg"
	UiSettings.scale = float(OS.get_environment("SHOT_SCALE")) if OS.get_environment("SHOT_SCALE") != "" else 1.0
	TouchHint.finger = false
	LessonOffer.enabled = false   # no advisor's offer in a stored image
	UiSettings.set_access("reduced_motion", true)
	# Every sprite a texture of its own here (a page too small for any), not a place on a page shared with those drawn before it: at a scale that is no whole
	# number a pixel can fall on the very edge between two of a sprite's, and its place on the page then decides which it shows, so a picture would hang on the
	# pictures drawn before it. (The shared pages are test_game_art_style's.)
	SpriteArt._atlas = TextureAtlas.new(16, 0)
	var made: Array = []
	var screen := DisplayServer.screen_get_size()
	for shot in (STORE_SHOTS if mode == "store" else SHOTS + (LOOK_SHOTS if mode == "render" and not names.is_empty() else [])):
		if shot[1].x > screen.x or shot[1].y > screen.y:
			print("The display is %dx%d, too small for %s (%dx%d): see the top of tools/screenshots.gd." % [screen.x, screen.y, shot[0], shot[1].x, shot[1].y])
			quit(2)
			return
		if not names.is_empty() and shot[0] not in names:
			continue
		if part.y > 1 and part_with(shot[0]) != part.x:
			continue
		var img := await _shoot(shot)
		if img == null:
			print("FAILED to draw %s" % shot[0])
			quit(1)
			return
		img.save_png("%s/%s.png" % [target, shot[0]])
		made.append(shot[0])
		print("drew %s (%dx%d)" % [shot[0], img.get_width(), img.get_height()])
	for f in DirAccess.get_files_at(TMP):
		DirAccess.remove_absolute(TMP + f)
	if mode != "check":
		quit(0)
		return
	quit(_check(dir, out, made, not names.is_empty()))


## "2/3" as (2, 3); (0, 0) for anything that is not one of so many parts.
static func part_of(words: String) -> Vector2i:
	var p := words.split("/")
	if p.size() != 2 or not p[0].is_valid_int() or not p[1].is_valid_int() or int(p[1]) < 1 or int(p[0]) < 1 or int(p[0]) > int(p[1]):
		return Vector2i.ZERO
	return Vector2i(int(p[0]), int(p[1]))


## The part a screen of SHOTS is in, from 1; 0 for any other.
static func part_with(name: String) -> int:
	var at := 0
	for s in SHOTS:
		if s[0] in PART_STARTS:
			at += 1
		if s[0] == name:
			return at
	return 0


## Compares what was drawn in `out` with `dir`. Returns the exit code.
func _check(dir: String, out: String, made: Array, partial: bool) -> int:
	var bad := 0
	DirAccess.make_dir_recursive_absolute(out + "/diff")
	for n in made:
		var stored := "%s/%s.png" % [dir, n]
		if not FileAccess.file_exists(stored):
			print("NEW      %s has no stored image in %s" % [n, dir])
			bad += 1
			continue
		var r := Diff.compare(Image.load_from_file(stored), Image.load_from_file("%s/%s.png" % [out, n]))
		if r["ok"]:
			print("same     %s (%d pixels differ, worst %d)" % [n, r["differing"], r["worst"]])
		else:
			print("DIFFERS  %s: %s" % [n, r["reason"]])
			bad += 1
			if r["diff"] != null:
				(r["diff"] as Image).save_png("%s/diff/%s.png" % [out, n])
	if not partial:
		var drawn := {}
		for s in SHOTS:
			drawn[s[0]] = true
		for f in DirAccess.get_files_at(dir):
			if f.get_extension() == "png" and not drawn.has(f.get_basename()):
				print("STALE    %s is stored but no screen draws it" % f)
				bad += 1
	print("%d screens, %d not as stored." % [made.size(), bad])
	return 1 if bad > 0 else 0


## Draws one screen and returns the window's image.
func _shoot(shot: Array) -> Image:
	UiSettings.force_mobile = 1 if shot[2] else 0
	UiSettings.force_touch = 1 if shot[2] else 0
	UiSettings.store("round_hint", shot[0] != "battle_town")   # (a party battle's tip is told once on a device: in this one picture, whatever is drawn before it)
	root.size = shot[1]
	if app != null:
		app.queue_free()
		await _frames(2)
	app = GameApp.new()
	root.add_child(app)
	await _frames(3)
	app.closed_badly = false   # a run of this tool that was killed is not something to draw on the title
	var what: String = shot[3]
	var turn := int(_arg("turn", "0"))   # (look-only: `turn=1` to 3 draws a shot with the 2.5D view turned; a stored one says so itself, `turn1:<screen>`)
	if what.begins_with("turn") and what.substr(5, 1) == ":":
		turn = int(what.substr(4, 1))
		what = what.substr(6)
	season = int(_arg("season", "0"))   # (look-only: `season=1` to 3, the seasons after the summer the shots open in; a stored one says so itself, `season2:<screen>`)
	if what.begins_with("season") and what.substr(7, 1) == ":":
		season = int(what.substr(6, 1))
		what = what.substr(8)
	old_save = what.begins_with("oldsave:")
	if old_save:
		what = what.trim_prefix("oldsave:")
	kept = what.begins_with("kept:")
	what = what.trim_prefix("kept:")
	alarm = what.begins_with("alarm:")
	what = what.trim_prefix("alarm:")
	var errand := what.get_slice(":", 0) if what.begins_with("errand:") or what.begins_with("captive:") else ""   # a traveller the heir escorts, or a captive to be freed (GameQuestRoad)
	what = what.trim_prefix("errand:").trim_prefix("captive:")
	var asker := what.get_slice(":", 0) if what.begins_with("asker") else ""   # somebody of the town with a quest for the heir (GameNpcQuests)
	what = what.trim_prefix(asker + ":") if asker != "" else what
	town_trouble = what.get_slice(":", 0) if what.begins_with("host:") or what.begins_with("fallen:") or what.begins_with("told:") or what.begins_with("ally:") or what.begins_with("crown:") else ""
	held = what.begins_with("held:") or town_trouble != ""   # the house holds towns (GameKingdom)
	what = what.trim_prefix("held:").trim_prefix("host:").trim_prefix("fallen:").trim_prefix("told:").trim_prefix("ally:").trim_prefix("crown:")
	GraphicsSettings.set_world_view("25d" if what.begins_with("world25d") or what in ["far_town25d", "far_town_market25d", "far_town_festival25d"] or what.begins_with("battle25d") or what.begins_with("screens25d") or what == "worldmap25d" else "top")   # (look-only) the 2.5D world view (and battle stage), else the view from above
	if _arg("show", "") != "":   # (look-only) draw another screen in this shot
		what = _arg("show", "")
	if what.begins_with("screens25d:"):   # (look-only) the title and the life screen with their 2.5D backdrops
		await _screens25d(what.substr(11))
	elif what == "title":
		app.show_title()
	elif what == "title_new":   # (look-only) the founding form, the title's second page
		app.show_title()
		await _frames(2)
		app.current._show_page("new")
	elif what.begins_with("options:"):   # (look-only) the options on one tab
		app.show_title()
		await _frames(2)
		var om: Control = app.open_menu()
		om._select(what.get_slice(":", 1))
	else:
		shot_kind = what
		_game()
		if kept:
			_send_beasts()
		if held:
			_hold_towns()
		await _screen(what)
		if town_trouble == "host" and app.current != null and "sb" in app.current:
			_meet_host(app.current)
		if alarm and app.current != null and "sb" in app.current:
			_raise_alarm(app.current)
		if errand != "" and app.current != null and "sb" in app.current:
			_show_errand(app.current, errand)
		if asker != "" and app.current != null and "sb" in app.current:
			_show_asker(app.current, asker)
		if town_trouble == "ally":
			await _show_pacts()
		if town_trouble == "fallen" and app.current != null and "sb" in app.current:   # before one of the boarded doors
			app.current.sb.heir = (GameTownGuard.scars_in(d, Rect2i(0, 0, 2000, 2000))[0]["door"] as Vector2i) + Vector2i(4, 6)
			app.current._warm_figures()
			app.current._process(0.0)
	var cur: Node = app.current
	if cur != null and "view3d" in cur and cur.view3d != null:
		if turn != 0:
			_turn_view(cur, turn)
		cur.view3d.finish()   # (the 2.5D view streams in over a few frames: the shot shows it whole)
	_hush_saved()
	await _frames(8)
	app.place_report()   # (the Report button looks for its corner every fifth of a second: here at once, so the shot does not hang on the machine's speed)
	await _frames(1)
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()


## A notice under way in the open world: a traveller some steps behind the heir on the road out of Hearthmere, or a captive at the camp nearest Greenvale.
func _show_errand(scr: Control, which: String) -> void:
	var sb: GameSandbox = scr.sb
	var type := "escort" if which == "errand" else "rescue"
	var id := "made:hearthmere:1:0:1:%s:%s:%d" % ([type, "ironford", 7] if type == "escort" else [type, "greenvale", 3])
	d.quests.active = [{"id": id, "progress": 0, "gen": 1, "by": d.heir.name, "due": d.world.year + 6.0}]
	if type == "escort":
		var g := aim_gate("hearthmere")
		sb.heir = (g["outer"] as Vector2i) + (g["dir"] as Vector2i) * 7 + Vector2i(4, 0)
		sb.travellers = [GameCompanions.new_agent(0, id, float(sb.heir.x) + 2.0, float(sb.heir.y) + 0.8)]
	else:
		sb.heir = (GameQuestRoad.site(d, GameQuests.def(id))["tile"] as Vector2i) + Vector2i(2, 1)
	sb.creatures = []
	sb.landed += 1   # (the new ground is drawn whole at once)
	scr._warm_figures()
	scr._process(0.0)


## The heir comes up to somebody in the street who has a quest for them (GameNpcQuests) and calls out; `asker_done`: whose quest is done;
## `asker_panel`: and is spoken to.
func _show_asker(scr: Control, which: String) -> void:
	var sb: GameSandbox = scr.sb
	d.heir.level = maxi(d.heir.level, 5)
	sb.rest_until = INF
	var npc := ""
	for n in 40:   # (the first turn of the board that has one of them out of doors, with a thing they lost)
		var hour := GameDay.hour(d)
		var c := GameWorldGen.anchor("hearthmere")
		GameVillagers.walkers_near(d, float(c["x"]), float(c["z"]), 60.0, hour)
		for w in GameVillagers.walkers_near(d, float(c["x"]), float(c["z"]), 60.0, hour):
			var s := GameNpcQuests.standing(d, str(w["id"]))
			var at := Vector2i(floori(float(w["x"])), floori(float(w["z"]))) + Vector2i(2, 1)
			if npc == "" and not s.is_empty() and GameQuests.kind(s["q"]) == "visit" and GamePath.passable(GamePath.world_ground(d), Vector3i(at.x, GameBuild.SURFACE, at.y), {"water": false, "ignore_blocks": false}):
				npc = str(w["id"])
				sb.heir = at
				if which == "asker_done":
					d.quests.active = [{"id": s["id"], "progress": 1, "gen": d.gen, "by": d.heir.name, "due": d.world.year + 5.0}]
		if npc != "":
			break
		d.world.year += 3.0
	sb.creatures = []
	sb.landed += 1   # (the new ground is drawn whole at once)
	scr._warm_figures()
	scr._greet_wait = 60.0   # (nobody else speaks)
	scr._process(0.0)
	var talk := GameNpcQuests.talk(d, GameTalk.nearby(d, float(sb.heir.x), float(sb.heir.y), GameDay.hour(d), 6.0, 0.1).filter(func(w): return w["id"] == npc)[0])
	scr._say(npc, str(talk["bare"]), str(talk["key"]), int(talk["at"]))
	if which == "asker_panel":
		scr._open_talk(talk)
	scr.set_process(false)


## A wolf before the gate the heir stands at, some ticks after its guards have seen it (GameTownAlarm): one calls out, others have heard, and
## somebody who was coming home runs for a door.
func _raise_alarm(scr: Control) -> void:
	var sb: GameSandbox = scr.sb
	var day := float(GameDay.setting("day_seconds"))
	d.world_seconds = floorf(day * fposmod(float(_arg("hour", "8.0")) / 24.0 - float(GameDay.setting("start_phase")), 1.0) / 5.0) * 5.0
	var g := aim_gate("hearthmere")
	sb.heir = (g["centre"] as Vector2i) - (g["dir"] as Vector2i) * 2
	var at: Vector2i = (g["centre"] as Vector2i) + (g["dir"] as Vector2i) * 5
	var a := GameBehaviour.new_agent(900, "wolf", float(at.x) + 0.5, float(at.y) + 0.5)
	a["level"] = 1
	sb.creatures = [a]
	for i in int(_arg("ticks", "5")):
		sb.tick += 1
		GameTownAlarm.tick(sb)
	for w in GameTownAlarm.runners(d):
		print("alarm: ", w["id"], " ", w["alarm"], " ", w["x"], ",", w["z"])
	for s in GameTownAlarm.take_shouts(d):
		scr._say(str(s["id"]), str(s["text"]))
	scr._warm_figures()
	scr._process(0.0)
	scr._refresh_panes()
	scr.set_process(false)


## The heir of an open world held still (`_open_world`) casts a spell for a use outside a fight, as the Cast panel does, and what came of it is
## drawn. For the ice they first go to the nearest bank it can be cast from; for the ward a wolf is set by them, which some ticks drive off.
func _cast_field(spell: String, use: String) -> void:
	var scr: Control = app.current
	var sb: GameSandbox = scr.sb
	d.heir.class_id = "mage"   # (a warrior has not the mana)
	d.heir.spells.append(spell)
	d.heir.full_heal()
	if use == "freeze":
		var best := GameWorldGen.NOWHERE
		var best_d := INF
		var ground := GamePath.world_ground(d)
		for dz in range(-24, 25):
			for dx in range(-24, 25):
				var at := sb.heir + Vector2i(dx, dz)
				if Vector2(dx, dz).length() < best_d and GamePath.passable(ground, Vector3i(at.x, GameBuild.SURFACE, at.y), {"water": false, "ignore_blocks": false}) \
						and bool(GameFieldSpells.crossing(d, {"x": at.x, "z": at.y, "dx": 0, "dz": 0})["ok"]):
					best = at
					best_d = Vector2(dx, dz).length()
		sb.heir = best
		scr.zoom = 1.6   # (near enough to see them on the far bank)
	sb.creatures = []
	if use == "repel":
		sb.rest_until = INF   # (no other comes)
		var wolf := GameBehaviour.new_agent(900, "wolf", sb.heir_point().x + 1.5, sb.heir_point().y + 1.5)
		wolf["level"] = d.heir.level
		wolf["mode"] = "chase"
		sb.creatures = [wolf]
	var hunter: Array = sb.creatures.duplicate()
	var r: Dictionary = sb.cast(spell, use, scr.facing_dir)
	print("cast %s: %s, the heir at %s with %d mana" % [spell, str(r["text"]), str(sb.heir), d.heir.mp])
	scr.cam = Vector2.ZERO
	scr._process(0.0)
	await _settle(scr)
	if use == "repel":
		sb.creatures = hunter   # (the settling lets none stay)
		for i in 2:
			sb.step(1)
		sb.creatures = sb.creatures.filter(func(a): return int(a["uid"]) == 900)
		print("the wolf: ", sb.creatures.map(func(a): return [a["mode"], Vector2(a["x"], a["z"]) - sb.heir_point()]))
	d.world_seconds = 5.0   # (the status line shows the time; the ward began at 0)
	d.clock_carry = 0.0
	scr.last_line = str(r["text"])
	scr._warm_figures()
	scr._process(0.0)
	scr._refresh_status()
	scr._refresh_panes()
	scr.queue_redraw()
	scr.overlay.queue_redraw()
	await _frames(3)
	scr.toast.set_process(false)   # (the news, laid out by now, stays however slow the machine is)


## Turns the 2.5D view of a sandbox screen `turn` quarters round, at once (nothing is stored: the next shot is as it always was), and
## holds the world still, so a stored picture is the same however many frames the machine makes meanwhile.
func _turn_view(scr: Control, turn: int) -> void:
	scr.camera.turns = turn
	scr.view3d.turn_to(turn, true)
	scr.sb.d.world_seconds = floorf((scr.sb.d.world_seconds + 0.01) / 5.0) * 5.0   # (every shot is set to a whole five seconds; the frames since ran the clock on a little)
	scr.sb.d.clock_carry = 0.0
	scr._warm_figures()
	scr._process(0.0)
	scr._refresh_panes()
	scr.set_process(false)


## (look-only) The title (its menu, or the founding page) or the life screen with the 2.5D backdrop: `title`, `title_new`, or
## `life[:place[:fog|night]]` (the house of _game moved to `place`, in a fog or at night).
func _screens25d(what: String) -> void:
	if what.begins_with("title"):
		app.show_title()
		await _frames(2)
		if what == "title_new":
			app.current._show_page("new")
		return
	var parts := what.split(":")
	_game()
	if parts.size() > 1:
		d.world.visit(parts[1])
	if parts.size() > 2 and parts[2] == "fog":
		d.world.weather_id = "fog"
	if parts.size() > 2 and parts[2] == "night":
		d.world_seconds = float(GameDay.setting("day_seconds")) * fposmod(0.0 - float(GameDay.setting("start_phase")), 1.0)
	await _screen("life")


## A founded house with a party, always the same: a warrior of seed 77 in the king's town. A new game, as a player founds one (the home map, towns, dungeons
## and far land laid out from the seed), unless the shot is an old save's (`oldsave:`, or the look-only option world=0): then the generations an old save has,
## all 0, so the authored map, towns and dungeon floors. (Look-only: seed=N draws another world, towns=authored keeps the authored towns in a new world.)
func _game() -> void:
	app.new_game("Tess", "warrior", "faetouched", int(_arg("seed", str(SEED))), "human")
	app.dynasty.world.seasons_turned += season
	d = app.dynasty
	if old_save or _arg("world", "") == "0":
		d.world_gen = 0
		d.far_gen = 0
		GameWorldGen.sync(d)
		d.town_gen = 0
		GameTownPlan.use(d.seed_value, 0)
		d.delve_gen = 0
		GameDungeonPlan.use_world(d)
	elif _arg("towns", "") == "authored":
		d.town_gen = 0
		GameTownPlan.use(d.seed_value, 0)
	d.pending_event = {}
	d.heir.level = 18
	d.heir.gold = 1800
	d.world.visit("kingshold")
	d.world.weather_id = "clear"
	for id in ["bren_cask", "sister_oriel"]:
		d.party.members.append({"id": id, "name": GameParty.def(id)["name"], "hp": 1, "mp": 0, "level": 18, "gen": 1,
			"due": 0.0, "battles": 0, "hired_gen": 1, "diseases": []})
		d.party.history[id] = {"name": GameParty.def(id)["name"], "status": "serving", "gen": 1, "first_gen": 1, "battles": 0,
			"fallen": [], "line": 0, "past": [], "born": d.world.year - 30.0, "rolled": d.world.year}
	d.party.rest(d)
	d.heir.full_heal()
	d.heir.age = maxf(d.heir.age, d.heir.family_min_age())
	d.found_family()
	d.journal.clear()
	d.heir.equipment["weapon"] = "steel_sword"
	d.heir.equipment["armor"] = "chainmail"
	# Those of the towns with a quest for the heir: their ways about town are worked out now, whatever was drawn before. In play that takes some frames, and
	# a mark on the minimap stands at the person's door until it is done.
	for town in GameNotices.towns():
		for id in GameNpcQuests.ids(d, str(town)):
			var asker := GameNpcQuests.find(GameNpcQuests.npc_of(id))
			GameVillagers.trip_of(d, asker["b"], asker["i"])


## The host has come down the road to the gate nearest the heir and the watch is at blows with it (GameTownGuard).
func _meet_host(scr: Control) -> void:
	scr.sb.heir = aim_gate("hearthmere")["inner"]
	scr.sb.standoff = {}   # (begun, perhaps, at the gate nearest to where the heir was set down first)
	for i in 400:
		scr.sb.creatures = []
		scr.sb.rest_until = INF
		scr.sb.step(1)
		if str(scr.sb.standoff.get("phase", "")) == "clash" and int(scr.sb.standoff["t"]) == 4:
			break
	scr.sb.creatures = []
	scr._warm_figures()
	scr._hud_wait = 0.0   # (the minimap marks them as they stand now)
	scr._process(0.0)
	scr.queue_redraw()
	scr.overlay.queue_redraw()


## The house holds Hearthmere, calm and paying with a watch, and Ironford, near its end with a host gathering, and courts Brinehaven, where the heir stands.
func _hold_towns() -> void:
	d.world.year = 40.0
	for id in ["hearthmere", "ironford", "brinehaven"]:
		var t := GameKingdom.town(d, id)
		var at := {"id": id, "name": t["name"], "x": t["x"], "z": t["z"], "arch": t["arch"]}
		if id == "brinehaven":
			at.merge({"gifts": 30, "year": 40, "given": 10, "deeds": 15, "service": 41})
			GameKingdom._put(d, "regard", [at])
			continue
		at.merge({"kind": "town", "since": 12 if id == "hearthmere" else 31, "paid": 3000, "homes": GameKingdom.homes_of(t), "order": 66 if id == "hearthmere" else 14, "low": 0 if id == "hearthmere" else 1,
			"tax": "fair" if id == "hearthmere" else "high", "share": 25, "chest": 420, "feast": -1})
		GameKingdom._put(d, "holdings", GameKingdom.holdings(d) + [at])
	d.kingdom_gen = GameKingdom.CURRENT
	GameWatch._write(GameKingdom.holding(d, "hearthmere"), {"n": 7, "grade": 1, "paid": 2, "captain": 28, "lost": 40 if town_trouble == "fallen" else -1})
	GameWatch._put_threat(d, "hearthmere" if town_trouble in ["host", "told", "ally"] else "ironford", "bandits", "", 110, 39 if town_trouble == "host" else 40, 40 if town_trouble == "host" else -1, 40 if town_trouble == "host" else -1)
	if town_trouble == "host":
		GameEvents.begin(d, "town_invasion", "kingdom")
		d.pending_event.merge({"place": "hearthmere", "town": "Hearthmere", "foe": GameWatch.host(d)}, true)
	d.bloodline["crest"] = {"shape": "round", "field": "azure", "charge": "star"}
	if town_trouble == "ally":
		_swear_pacts()
	if town_trouble == "crown":
		_raise_crown()
	d.world.visit("hearthmere" if town_trouble in ["host", "told", "ally", "crown"] else "brinehaven")
	d.world.weather_id = "clear"   # (arriving rolled its own)


## The realm of Northmark: Hearthmere its capital, Kingshold sworn to it, a daughter or son in Brinehaven, and Ironford held back (GameCrown).
func _raise_crown() -> void:
	GameKingdom._put(d, "regard", [])
	GameWatch._put_threat(d, "", "", "", 0, -1, -1, 40)
	var t := GameKingdom.town(d, "brinehaven")
	GameKingdom._put(d, "holdings", GameKingdom.holdings(d) + [{"id": "brinehaven", "kind": "town", "name": t["name"], "x": t["x"], "z": t["z"], "arch": t["arch"], "since": 36, "paid": 3000, "homes": GameKingdom.homes_of(t),
		"order": 63, "low": 0, "tax": "fair", "share": 25, "chest": 210, "feast": -1}])
	var iron := GameKingdom.holding(d, "ironford")
	iron.merge({"order": 58, "low": 0, "tax": "fair"}, true)
	d.world.visit("kingshold")
	GameLeague._open(d, "kingshold").merge({"kind": "ally", "bond": 91, "since": 12, "seen": 40}, true)
	while d.heir.children.size() < 3:
		d.heir.family_founded = false
		d.found_family()
	d.journal.clear()
	d.world.year = 10.0
	GameFamilyDrama.begin(d)
	d.world.year = 40.0
	d.heir.age = 47.0
	d.house_goals["done"] = {"rule_ironford": {"gen": 1, "year": 20, "heir": "Tess", "mult": 1.0}}
	d.heir.gold = 9000
	GameCrown.raise(d, "Northmark", "hearthmere", "roads")
	GameCrown._write(d, {"sworn": ["kingshold"]})
	var towns := ["brinehaven", "ironford"]
	for i in mini(towns.size(), d.heir.children.size()):
		GameCrown.appoint(d, towns[i], "%d:0:" % d.heir.children[i].id)
	if not shot_kind in ["coronation", "succession"]:
		GameCrown._write(d, {"since": 24, "governors": GameCrown.governors(d).slice(0, 1), "back": {"town": "ironford", "name": "Berin " + d.dynasty_name, "since": 37, "tried": -1}})


## Brinehaven is an ally, its riders with Hearthmere and its envoy waiting for gold; Kingshold trades (GameLeague).
func _swear_pacts() -> void:
	for p in [["brinehaven", "ally", 78], ["kingshold", "trade", 52]]:
		d.world.visit(p[0])
		GameLeague._open(d, p[0]).merge({"kind": p[1], "bond": p[2], "since": 31, "seen": 40, "sent": 40}, true)
	GameLeague.send_for(d, "brinehaven")
	GameLeague._put_request(d, "brinehaven", "ally_gold", 180, 40, 40)
	GameLeague._come(d, GameLeague.pact(d, "brinehaven"), [])


## The Kingdom panel scrolled to the house's pacts, the ally's buttons open.
func _show_pacts() -> void:
	var p := app.find_child("KingdomScroll", true, false)
	if p == null:
		return
	var panel: Node = p.get_parent()
	while not ("_deal" in panel):
		panel = panel.get_parent()
	panel._deal = "brinehaven"
	panel._build()
	await _frames(3)
	(p as ScrollContainer).scroll_vertical = int((panel.find_child("HearEnvoy", true, false) as Control).position.y) - 70


func _screen(what: String) -> void:
	app.show_state()
	await _frames(3)
	if what.begins_with("dungeon:") or what.begins_with("entrance:"):
		await _dungeon(what)
		return
	if what.begins_with("world25d_dungeon:") or what.begins_with("world25d_entrance:"):   # (look-only) a dungeon in 2.5D: `world25d_dungeon:<place>:<x>,<z>[:all,open]`
		await _dungeon(what.trim_prefix("world25d_"))
		return
	if what.begins_with("cave:") or what.begins_with("world25d_cave:"):   # (look-only) a cave behind a mouth, from above or in 2.5D
		await _cave(int(what.get_slice(":", 1)))
		return
	if what.begins_with("under:") or what.begins_with("world25d_under:"):   # the underworld: `under:<a land's id, or a way's, a landmark's or somebody's>[:map or folk]`
		await _under(what.trim_prefix("world25d_"))
		return
	if what.begins_with("world25d_mine:"):   # (look-only) a mine in 2.5D: `world25d_mine:<levels down>`, tunnels cut east from the way down
		await _mine(int(what.get_slice(":", 1)))
		return
	if what.begins_with("settle:") or what.begins_with("world25d_settle:"):   # a ruin the house has raised (GameSettle), or could: `settle:<stage>`
		await _settlement(what.get_slice(":", 1))
		return
	if what.begins_with("interior:"):
		await _interior(what)
		return
	if what.begins_with("family:") or what.begins_with("world25d_family:"):   # the heir's family about their house by day, in its rooms at supper, or (look-only) abed there (`night`), or seen under its lifted roof at noon (`roof`) and by night (`abed`)
		await _family(what.get_slice(":", 1))
		return
	if what.begins_with("waygate_"):   # (look-only) a waygate: show=waygate_lit, waygate_ruined, waygate_night, waygate_panel or waygate_realm
		await _waygate(what)
		return
	match what:
		"world25d", "world25d_night", "world25d_fog", "world25d_fog_night":   # (look-only) the 2.5D view of the home town with the party and two creatures, by day and by night, clear or in fog
			if what.begins_with("world25d_fog"):
				d.world.weather_id = "fog"
			await _open_world("town")
			if what.ends_with("night"):
				d.world_seconds = float(GameDay.setting("day_seconds")) * fposmod(0.0 - float(GameDay.setting("start_phase")), 1.0)
				app.current._process(0.0)
				await _frames(2)
		"field_ice":   # the heir has cast a frost spell at the river's bank (GameFieldSpells) and stands on the other one, the news told
			await _open_world("river")
			await _cast_field("cone_of_frost", "freeze")
		"field_ward":   # a ward laid in the forest: a wolf that was coming for the heir has turned away, and the status pane counts it down
			await _open_world("wilds_forest")
			await _cast_field("ward", "repel")
		"world25d_river", "world25d_lake":   # the 2.5D view beside the river (its fords, the cliffs, the town's wall behind) or (look-only) the lake
			await _open_world(what.trim_prefix("world25d_"))
		"mouth", "mouth_mine":   # the heir a few tiles from the nearest cave mouth to Hearthmere (GameDelve's), or (look-only: `show=mouth_mine`) with an adit and a shaft opened beside it
			await _open_world(what)
		"world25d_forest", "world25d_snow", "world25d_rain":   # (look-only, batch 3) the 2.5D view in a forest, the tundra in snow, the swamp in rain
			var wild: String = {"world25d_forest": "wilds_forest", "world25d_snow": "wilds_tundra", "world25d_rain": "wilds_swamp"}[what]
			d.world.weather_id = {"world25d_forest": "clear", "world25d_snow": "snow", "world25d_rain": "rain"}[what]
			UiSettings.set_access("reduced_motion", false)
			await _open_world(wild)
			if what == "world25d_snow":   # a trail of footprints behind the heir
				for k in 8:
					app.current.sb.prints.append({"x": app.current.sb.heir.x - 8 + k, "z": app.current.sb.heir.y + (k % 2), "at": d.world_seconds - float(8 - k)})
			app.current._process(0.0)
			await _frames(4)
		"world_ride:horse", "world25d_ride:wolf", "world25d_ride:drake", "world25d_ride:party", "world_ride:party":   # (look-only) the heir riding a mount of the family's ranch, from above or in 2.5D
			var sp := what.get_slice(":", 1)
			d.house[GameHouse.RANCH] = maxi(1, int(d.house.get(GameHouse.RANCH, 0)))
			var kinds: Array = ["horse", "wolf"] if sp == "party" else [sp]   # `party`: the heir on a horse, each companion on a wolf
			var riders: Array = [""]
			if sp == "party":
				for m in d.party.members:
					riders.append(str(m["id"]))
			for i in riders.size():
				d.heir.inventory.append("saddle")
				var e := GameRoster.add(d, str(kinds[mini(i, kinds.size() - 1)]), "Rook")
				e["age"] = GameRanch.adult_at(e)
				e["stage"] = "adult"
				e["mood"] = 80
				if str(riders[i]) == "":
					GameMount.ride(d, int(e["id"]))
				else:
					GameMount.lend(d, int(e["id"]), str(riders[i]))
			UiSettings.set_access("reduced_motion", false)
			await _open_world("wilds_forest" if sp in ["drake", "party"] and not what.begins_with("world25d") else ("wilds_forest" if sp == "drake" else "town"))   # a flier over the trees, a walker in the street
			app.current._process(0.0)
			await _frames(4)
		"world_beasts", "world25d_beasts":   # (look-only) two kept creatures sent along, walking behind the heir and the party (GameCreatureAllies), from above or in 2.5D
			_send_beasts()
			await _open_world("town")
			var bscr: Control = app.current
			var bat: Vector2 = bscr.sb.heir_point()
			bscr.sb.kept_walkers = GameCreatureAllies.reconcile_walkers(d, [], bat.x, bat.y)
			for k in bscr.sb.kept_walkers.size():   # a little way behind, one each side
				bscr.sb.kept_walkers[k]["x"] = bat.x - 1.6 - float(k) * 0.4
				bscr.sb.kept_walkers[k]["z"] = bat.y + 1.1 - float(k) * 2.0
			bscr._warm_figures()
			bscr._process(0.0)
			bscr.queue_redraw()
			await _frames(3)
			bscr.overlay.queue_redraw()
			await _frames(2)
		"world25d_airship":   # (look-only) the family's sky galleon at the mooring mast of Hearthmere, in 2.5D
			await _open_world("airship25d")
		"world25d_boat":   # (look-only) the family's cutter under the heir on a lake, in 2.5D
			await _open_world("boat25d")
		"boat_crew", "world25d_boat_crew":   # (look-only) the cutter with a companion and a wolf sent along aboard (a second kept creature, an ogre, lies below)
			for pair in [["wolf", "Ash"], ["ogre", "Brakk"]]:
				var ke := GameRoster.add(d, str(pair[0]), str(pair[1]))
				ke["age"] = GameRanch.egg_years(ke) + float(GameRanch.size_of(str(pair[0]))["young"]) + 0.5
				ke["stage"] = GameRanch.stage_at(ke, float(ke["age"]))
				GameCreatureAllies.set_follow(d, int(ke["id"]), true)
			await _open_world("boat25d")
		"farm", "farm_stock", "farm_raid", "world25d_farm", "world25d_farm_stock", "world25d_farm_raid":   # a farm that feeds a town
			await _open_world(what.trim_prefix("world25d_"))
		"lair", "world25d_lair":   # a minor legend asleep in its lair near home
			await _open_world("lair")
		"lair_map":   # the world map with the legends the family has heard of
			for id in ["skarra", "ysh", "old_scratch", "queen_shrill", "grumm", "ashmaw"]:
				GameWorldLegends.hear(d, GameWorldLegends.lair(d, id))
			d.slain_bosses["ysh"] = 1
			await _open_world("worldmap")
		"festival_panel":   # a turn at the wrestling, its first round won or lost
			await _open_world("far_town_festival")
			var town_at := str(GameTownLife.fires(d)[0]["place"])
			for id in GameFestival.acts_of(str(GameTownLife.festival_def(town_at)["id"])):
				if str(GameFestival.act_def(id)["kind"]) == "bout":
					app.current._open_festival(town_at, str(id))
					break
			await _frames(4)
		"farm_panel":
			await _open_world("farm")
			app.current._open_used(GameFarmland.use(app.current.sb))
			await _frames(4)
		"boat_dock", "world25d_boat_dock", "boat_ferry", "boat_panel":   # (look-only) the ferry's landing stage at Brinehaven's harbour, the ferryman's panel, and the boat's with its voyages
			await _open_world(what.trim_prefix("world25d_"))
		"sea_life", "world25d_sea_life", "sea_fight", "world25d_sea_fight":   # (look-only) the cutter with the creatures of the sea round her (GameSeaLife), and a fight with three of them on her deck
			await _open_world("boat25d")
			var sea: Control = app.current
			sea.sb.creatures.clear()
			if what.ends_with("sea_life"):
				var kinds := ["reef_crab", "drowned_sailor", "siren", "storm_ray", "sea_serpent", "kraken_spawn"]
				for i in kinds.size():
					var by := Vector2i(roundi(4.0 * cos(TAU * i / 6.0)), roundi(3.0 * sin(TAU * i / 6.0)))
					sea.sb.creatures.append(GameSeaLife._agent(sea.sb, kinds[i], sea.sb.heir.x + by.x, sea.sb.heir.y + by.y))
				sea._warm_figures()
				sea._process(0.0)
				sea.queue_redraw()
				await _frames(2)
				sea.overlay.queue_redraw()
				await _frames(2)
			else:
				d.start_encounter(["drowned_sailor", "sea_serpent", "siren"], "", 1.0, [2, 2, 2])
				d.mark_map_fight()
				sea._process(0.0)
				await _frames(6)
		"world25d_interior":   # (look-only, batch 3) the forge of Hearthmere as a room in 2.5D
			await _interior("hearthmere/forge")
		"world25d_camp":   # (look-only, batch 3) a camp by the road at night, its tent and fire lit, and a smoke pot's cloud beside it
			await _open_world("roadside_night")
			var scr2: Control = app.current
			GameSmoke.light(d, float(scr2.sb.heir.x) + 5.5, float(scr2.sb.heir.y) - 2.5)
			scr2._process(0.0)
			await _frames(3)
		"world25d_homestead", "world25d_dollhouse", "world25d_upstairs", "world25d_build", "world25d_gate", "world25d_gate_night", "world25d_preview":
			# (look-only) the 2.5D view of the family's two-storey house (inside it with its lid lifted, or at its door with the lid half
			# lifted, upstairs, or building upstairs), and of a town gate by day and shut at night
			var at := what.substr(9)
			await _open_world("gate" if at.begins_with("gate") else ("dollhouse" if at == "dollhouse" else "homestead"))
			var scr: Control = app.current
			if at == "upstairs" or at == "build":
				scr.sb.heir_y = GameBuild.SURFACE - 1
				scr.sb.build_level = 1
			if at == "build":
				scr._set_mode("build")
				scr.facing_dir = Vector2i(1, 0)
			if at == "gate_night":
				d.world_seconds = float(GameDay.setting("day_seconds")) * fposmod(0.0 - float(GameDay.setting("start_phase")), 1.0)
			if at == "preview":   # the picture for docs/world25d_preview.png: the family's house by its plot, the town's wall and roofs beyond
				var plot := GameBuild.base()
				scr.sb.heir = Vector2i(int(plot["x"]) - 20, int(plot["z"]) - 3)
				scr.sb.companions = GameCompanions.agents_for(d, float(scr.sb.heir.x) + 0.5, float(scr.sb.heir.y) + 0.5)
				scr.zoom = 0.7
				for n in scr.find_children("*", "Control", true, false):
					if n.has_meta("pane_hud") or n.name == "TutorialTip":
						n.visible = false   # (the panes that stay up and the tip would hide the picture's corners)
			scr._process(0.0)
			scr.overlay.queue_redraw()
			await _frames(3)
		"ring", "worldmap", "worldmap25d", "worldpin", "walkask", "walkarrived", "airship", "boat", "drops", "town", "river", "lake", "homestead", "dollhouse", "trial_site", "turned", "gate", "smoke", "sneak", "world25d_sneak", "wild_life", "world25d_wild_life", "fishing", "fishbook", "gearworn", "gearmend", "gearmendhome", "roadside", "roadside_night", "world25d_drops", "world25d_roadside", "wilds_forest", "wilds_swamp", "wilds_fae", "wilds_tundra", "wilds_farm", "far_town", "far_town25d", "far_town_market", "far_town_market25d", "far_town_festival", "far_town_festival25d", "far_wilds":
			await _open_world(what)
		"rooms", "world25d_rooms", "rooms:kitchen", "rooms:guide", "rooms:build":   # a house of one room of each kind (GameRooms), its kitchen in use, the guide of the build bar, or (look-only) that bar
			many_rooms = true
			await _open_world("homestead")
			many_rooms = false
			var ms: Control = app.current
			ms.zoom = 1.2
			if what in ["rooms:guide", "rooms:build"]:
				ms._set_mode("build")
			ms._process(0.0)
			ms.queue_redraw()
			ms.overlay.queue_redraw()
			await _frames(3)
			if what in ["rooms:kitchen", "rooms:guide"]:
				ms._open_room(what.trim_prefix("rooms:") if what == "rooms:kitchen" else "")
		"life":
			pass
		"jobs", "world25d_jobs":   # (look-only) a companion at the build job by the family's house, the orders panel open, and the menu on them up
			GameCompanions.set_order(d, "bren_cask", "build")
			await _open_world("homestead")
			var js: Control = app.current
			for k in 60:
				js.sb.companions = GameCompanions.step_all(d, js.sb.companions, GameCompanions.view(d, js.sb.heir_point().x, js.sb.heir_point().y), k)["agents"]
			js.selected_companion = "sister_oriel"
			js.last_line = str(GameCompanions.set_order(d, "sister_oriel", "mine")["text"])
			js._toggle_orders()
			js._process(0.0)
			await _frames(3)
			js.selected_companion = ""
			var jr := Vector2(js.size.x, js.size.y - js.BAR)
			for a in js.sb.companions:
				if str(a["id"]) == "bren_cask":
					var jp: Vector2 = (Vector2(float(a["x"]), float(a["z"])) - js.sb.heir_point()) * js._cell() + jr * 0.5
					if what == "jobs":
						js._thing_menu(jp, jr, jp + Vector2(0, js.BAR))
			await _frames(3)
		"lesson_offer", "lesson_page":   # (look-only) the advisor in the corner offering the open world's first lesson, or a page of it read
			await _open_world("homestead")
			UiSettings.lessons_later = []
			UiSettings.set_lessons(true)
			UiSettings.lessons_reset()
			LessonOffer.enabled = true
			var card: Control = LessonOffer.offer(app.current, "open_world")
			LessonOffer.enabled = false
			await _frames(3)
			if what == "lesson_page" and card != null:
				card.show_lesson()
				await _frames(3)
		"intro":   # (look-only) the world's intro over the first life screen
			UiSettings.set_intro_seen(false)
			LessonOffer.enabled = true
			app.current._intro()
			LessonOffer.enabled = false
			await _frames(4)
		"life_house":   # (look-only) the house panel opened from the life screen, as a pane in the skin
			app.current._open(HousePanel)
			await _frames(4)
		"menu":
			app.open_menu()
		"pause", "toasts":   # (look-only) the open world paused, or with news up
			await _open_world("homestead")
			if what == "pause":
				app.current.open_pause()
			else:
				for line in ["You find a coin.", "Hartwin greets you.", "The forge is hot.", "Rain begins."]:
					app.current.last_line = line
					await _frames(2)
		"report":
			GameErrorFile.clear()   # what this machine's own runs wrote down is not in the picture
			app.open_menu()
			app.open_report()
		"death":   # (look-only) the death summary shown before the succession: a slain heir with a house, an heirloom and a title
			d.heirlooms.append({"name": "Crown of Ash", "boss": "Ash King", "gen": 1})
			d.house = {"hall": 2, "yard": 1}
			d.heir.kills = {"wolf": 14, "bandit": 6}
			d.heir.battles_won = 17
			d.killer_id = "wolf"
			d.killer_info = {"id": "wolf", "name": "Elite Wolf", "level": 21, "con": "hard"}
			d._die("slain in battle")
			app.show_state()
		"event_kept":   # (look-only: `host:event_kept`) the event of a host before a town
			app.show_state()
		"event":
			GameEvents.begin(d, "elven_wardens")
			app.show_state()
		"inherit:disputed", "inherit:claims":   # who inherits (GameHeirship): a brother will not accept the heir, or who may have the house and what can be done
			await _inherit(what.get_slice(":", 1))
		"titles":
			d.heir.battles_won = 30   # the Blooded and the Veteran, one worn; the house's first titles come with its generations
			d.gen = 10
			GameTitles.update(d)
			GameTitles.wear(d, "veteran")
			var c := ChroniclePanel.new()
			c.dynasty = d
			c.on_change = func(): pass
			app.current.add_child(c)
			await _frames(3)
			for tc in c.get_children():
				_select_tab(tc, "Titles")
		"creatures":
			GameRoster.add(d, "wolf", "Ash")
			GameRoster.add(d, "drake", "Ember")
			d.heir.gold = 1000
			GameRanch.on_years(d, 4.0, [])   # the wolf is grown, the egg has hatched, the whelp is still young
			var ash: Dictionary = d.roster[0]
			var fen := GameRoster.add(d, "frost_wolf", "Fen")   # a grown frost wolf; the pair's young is a cross-breed
			fen["stage"] = "adult"
			fen["age"] = 5.0
			fen["sex"] = GameSex.opposite(str(ash["sex"]))
			ash["breeding"] = true
			fen["breeding"] = true
			var pair_rng := RandomNumberGenerator.new()
			pair_rng.seed = 7
			if str(ash["sex"]) == GameSex.FEMALE:
				GameBreeding._birth(d, ash, fen, pair_rng)
			else:
				GameBreeding._birth(d, fen, ash, pair_rng)
			if _arg("naming", "") != "":   # (look-only) the pair chosen on the dropdown, a named line, and the naming box open
				GameBreeding.set_mate(d, int(ash["id"]), int(fen["id"]))
				GameBreeding.set_line_name(d, int(d.roster[-1]["id"]), "Ashen Hollow")
			var cp := ChroniclePanel.new()
			cp.dynasty = d
			cp.on_change = func(): pass
			if _arg("pane", "") == "1":
				cp.set_meta("pane", "chronicle_panel")
			app.current.add_child(cp)
			await _frames(3)
			for tc in cp.get_children():
				_select_tab(tc, "Creatures")
			if _arg("naming", "") != "":
				await _frames(2)
				cp._name_line(int(d.roster[-1]["id"]))
				await _frames(4)
		"undead_gate":   # (look-only) the Chronicle's Creatures tab for a necromancer at Ironford's toll gate, a raised skeleton waiting outside the walls (GameUndeadWelcome)
			d.heir.class_id = "necromancer"
			d.heir.gold = 1000
			d.world.visit("ironford")
			d.world.location = "ironford"
			d.undead.append({"id": d._take_id(), "species": "skeleton", "name": GameRaiseDead.text("risen_name", {"foe": str(GameCombat.creature_def("skeleton")["name"])}), "until": d.world.year + 4.0})
			GameUndeadWelcome.on_arrive(d, "ironford", [])
			var ug := ChroniclePanel.new()
			ug.dynasty = d
			ug.on_change = func(): pass
			app.current.add_child(ug)
			await _frames(3)
			for tc in ug.get_children():
				_select_tab(tc, "Creatures")
		"realms":   # (look-only) the Realms screen: two gates open, a wolf a year into settling in the Verdant Court, a drake just sent to the Void
			d.heir.gold = 1000
			d.house[GameHouse.RANCH] = maxi(2, int(d.house.get(GameHouse.RANCH, 0)))
			for pair in [["wolf", "Ash"], ["drake", "Ember"], ["thornhound", "Bramble"]]:
				var ke := GameRoster.add(d, str(pair[0]), str(pair[1]))
				ke["stage"] = "adult"
				ke["age"] = GameRanch.adult_at(ke)
			GameRoster.add(d, "drake", "Shell")   # still an egg: it cannot cross
			for r in ["verdant", "void"]:
				d.set_flag(GameRealms.gate_flag(r))
			GameRealms.move(d, int(d.roster[0]["id"]), "verdant")
			GameRanch.on_years(d, 2.0, [])
			var rp: Control = RealmsPanel.new()
			rp.dynasty = d
			rp.on_change = func(): pass
			if _arg("pane", "") == "1":
				rp.set_meta("pane", "realms_panel")
			app.current.add_child(rp)
			await _frames(2)
			rp._send(int(d.roster[1]["id"]), "void")
			await _frames(3)
		"farm":
			d.heir.gold = 1000
			for pair in [["sheep", "Dolly"], ["cattle", "Bluebell"], ["chicken", "Hen"]]:
				GameFarm.buy(d, str(pair[0]))
				d.roster.back()["name"] = str(pair[1])
			d.roster[0]["stage"] = "adult"   # the sheep is grown and gives wool
			d.roster[0]["age"] = 4.0
			d.roster[0]["mood"] = 90
			var fp := ChroniclePanel.new()
			fp.dynasty = d
			fp.on_change = func(): pass
			if _arg("pane", "") == "1":
				fp.set_meta("pane", "chronicle_panel")
			app.current.add_child(fp)
			await _frames(3)
			for tc in fp.get_children():
				_select_tab(tc, "Creatures")
			await _frames(2)
			var tab_node := fp.find_child("Creatures", true, false)
			if tab_node is ScrollContainer:
				(tab_node as ScrollContainer).scroll_vertical = 100000   # down to the Market
			await _frames(2)
		"coronation":   # the family round the throne, over the life screen
			var cs: Control = load("res://ui/play/coronation_scene.gd").new()
			cs.dynasty = d
			app.current.add_child(cs)
			await _frames(3)
		"succession":   # the heir has died: who follows, and what the governors would do
			d._die("old age")
			var proud: GameHeir = d.heir.children[1]   # who governs Ironford, and is of the temper to hold it back from the first
			proud.traits.append_array(GameData.traits_in(["blessing"]).slice(0, 3))
			for n in range(100, 400):
				GameFamilyDrama._row(d, "kids", "id", proud.id)["id"] = n
				proud.id = n
				GameCrown._write(d, {"governors": GameCrown.governors(d).filter(func(g): return g["town"] != "ironford") + [{"town": "ironford", "id": n, "name": proud.full_name(), "gen": 0}]})
				if GameCrown.foretell(d, 0)[0]["bad"]:
					break
			app._death_seen = d.gen   # (past the summary of the life)
			app.show_state()
			await _frames(3)
		"shop", "map", "house", "trials", "looks", "skills", "chronicle", "tavern", "board", "far_board", "kingdom":
			var cls = {"shop": ShopPanel, "map": MapPanel, "house": HousePanel, "trials": TrialsPanel, "looks": LooksPanel, "skills": SkillTreePanel, "chronicle": ChroniclePanel, "tavern": TavernPanel, "board": BoardPanel, "far_board": BoardPanel, "kingdom": KingdomPanel}[what]
			if _arg("panel", "") != "":   # (look-only) another panel in the "looks" shot: panel=craft or panel=heirlooms
				cls = {"craft": CraftPanel, "heirlooms": HeirloomPanel}[_arg("panel", "")]
				GameCraft.add_material(d, "iron", 6)
				GameCraft.add_material(d, "leather", 3)
				d.heirlooms.append({"name": "Wolfsbane", "boss": "the Wolf King", "gen": 1})
				d.heirlooms.append({"name": "Ashen Crown", "boss": "the Ash Queen", "gen": 1, "level": 2, "worked_gen": 1, "smiths": ["Tess"]})
				d.heir.inventory.append("steel_sword")
			if what == "board":   # (look-only) a notice or two taken up, so the board has progress to show
				var posted: Array = GameData.quests.filter(func(q): return d.quests.is_posted(d, q))
				if not posted.is_empty():
					var town: String = str(posted[0]["giver"])
					d.world.visit(town)
					d.world.location = town
					for q in d.quests.postings(d, town).slice(0, 2):
						d.quests.accept(d, str(q["id"]))
					if d.quests.postings(d, town).is_empty() and not d.quests.active.is_empty():
						d.quests.active[0]["progress"] = 1
			if what == "far_board":   # the board of a far town, one of its notices taken up
				var far: Dictionary = aim_far(d, "town")["place"]
				d.world.stand_in(str(far["archetype"]), "", str(far["id"]))
				d.quests.accept(d, GameNotices.ids(d, str(far["id"]))[1])
			var p: Control = cls.new()
			if "dynasty" in p:
				p.dynasty = d
			if "on_change" in p:
				p.on_change = func(): pass
			if "on_travel" in p:
				p.on_travel = func(_to): pass
			if _arg("gens", "") != "":   # (look-only) a few generations on, so the tree has something to draw
				for i in int(_arg("gens", "0")):
					d._die("old age")
					d.choose_heir(0)
			if what == "shop" and _arg("shoptab", "") != "":   # (look-only) open on another of the town's shops
				p.start_tab = _arg("shoptab", "")
			if _arg("pane", "") == "1":   # as a pane over the world, where the interface skin is worn (a look-only option)
				p.set_meta("pane", p.get_script().resource_path.get_file().get_basename())
			app.current.add_child(p)
			if _arg("tab", "") != "":
				for tc in p.get_children():
					_select_tab(tc, _arg("tab", ""))
				await _frames(2)
		_:
			if what.contains("dead_wait:"):   # (look-only) a necromancer's heir in a gate of <town>, the raised dead turned away and waiting outside (GameDeadWalk), from above or in 2.5D; gate=N picks the gate
				await _dead_wait(what.get_slice(":", 1))
			elif what.begins_with("battle25d"):   # (look-only) a fight on the 2.5D stage: battle25d:<place>[:night] or battle25d_boss:<legend>
				if what.begins_with("battle25d_boss"):
					d.heir.level = 30
					d.heir.hp = d.heir.max_hp()
					var lc := GameCombat.creature_def(what.get_slice(":", 1))
					var lf := d._begin_battle([d._make_enemy(lc, 1.0, 1.0, 25)], "legend")
					GameVariety.dress_boss(d, lf.enemies[0])
					lf.variety = true
				else:
					d.world.visit(what.get_slice(":", 1))
					d.world.location = what.get_slice(":", 1)
					if what.get_slice(":", 2) == "night":
						var ds: Dictionary = GameDay.data()["settings"]
						d.world_seconds = (1.0 - fposmod(float(ds["start_phase"]), 1.0)) * float(ds["day_seconds"])   # midnight
					d.start_hunt("hunt")
				d.auto_battle = false
				app.show_state()
			elif what.begins_with("boss:"):   # (look-only) a legend's fight of the open world: the title card, its lair, a phase on the way
				var c := GameCombat.creature_def(what.get_slice(":", 1))
				d.heir.level = 30
				d.heir.hp = d.heir.max_hp()
				var lg := d._begin_battle([d._make_enemy(c, 1.0, 1.0, 25)], "legend")
				GameVariety.dress_boss(d, lg.enemies[0])
				lg.variety = true
				d.auto_battle = false
				app.show_state()
			elif what.begins_with("guardian:"):   # the guardian of a far dungeon of a rank, with those who stand by it (GameFarDungeons.arm)
				d.heir.level = 30
				d.heir.hp = d.heir.max_hp()
				d.start_champion("ghoul", 30, {"rank": "lesser", "legend": "", "name": "Old Marrow of the Drowned Vault", "key": "shot", "roll": 0, "far": what.get_slice(":", 1), "guards": ["cave_spider", "gallery_beetle"], "kin": {"hp": 80.0, "atk": 20.0, "defense": 4.0}})
				d.auto_battle = false
				app.show_state()
			elif what.begins_with("elite:"):   # (look-only) a pack with an elite and a heavy blow winding up
				d.heir.level = 20
				d.heir.hp = d.heir.max_hp()
				var pack := d.start_encounter([what.get_slice(":", 1), what.get_slice(":", 1), what.get_slice(":", 1)], "", 1.0, [20, 20, 20], [[1, 1], [2, 2], [3, 3]])
				GameVariety._give(d, pack.enemies[0], "swift")
				GameVariety.add_pattern(d, pack.enemies[1], "heavy", GameVariety.keyed(1, "shot", 0))
				pack.enemies[1]["v"]["pt"]["heavy"]["wind_t"] = 0
				d.auto_battle = false
				app.show_state()
			elif what.begins_with("beasts:"):   # (look-only) a hunt with two kept creatures fighting beside the heir and the party (GameCreatureAllies)
				d.world.visit(what.get_slice(":", 1))
				d.world.location = what.get_slice(":", 1)
				for pair in [["wolf", "Ash"], ["drake", "Ember"]]:
					var ke := GameRoster.add(d, str(pair[0]), str(pair[1]))
					ke["age"] = GameRanch.egg_years(ke) + float(GameRanch.size_of(str(pair[0]))["young"]) + 0.5
					ke["stage"] = GameRanch.stage_at(ke, float(ke["age"]))
					GameCreatureAllies.set_follow(d, int(ke["id"]), true)
				d.start_hunt("hunt")
				d.auto_battle = false
				app.show_state()
			elif what.begins_with("undead:"):   # (look-only) a hunt with two raised dead fighting beside the heir and the party (GameRaiseDead)
				d.world.visit(what.get_slice(":", 1))
				d.world.location = what.get_slice(":", 1)
				for sp in ["skeleton", "ogre"]:
					d.undead.append({"id": d._take_id(), "species": sp, "name": GameRaiseDead.text("risen_name", {"foe": str(GameCombat.creature_def(sp)["name"])}), "until": d.world.year + 4.0})
				d.start_hunt("hunt")
				d.auto_battle = false
				app.show_state()
			elif what.begins_with("raise:"):   # (look-only) a necromancer's won fight: the result screen with the Raise choice (GameRaiseDead)
				d.world.visit(what.get_slice(":", 1))
				d.world.location = what.get_slice(":", 1)
				d.heir.class_id = "necromancer"
				d.auto_battle = false
				var won := d.start_encounter(["wolf", "skeleton", "wraith"], "", 1.0, [18, 18, 18])
				app.show_state()
				await _frames(3)
				for e in won.enemies:
					e["hp"] = 0
				won.result = "victory"
				app.current._show_result()
			elif what.begins_with("battle:"):
				d.world.visit(what.get_slice(":", 1))
				d.world.location = what.get_slice(":", 1)
				d.start_hunt("hunt")
				d.auto_battle = false
				app.show_state()


## (look-only) Lets the land round the heir stream in and the tile view fill (the world held still: the screen is stepped by hand with no
## time passing) until nothing is waiting, at most `cap` frames.
func _settle(scr: Control, cap: int = 240) -> void:
	for i in cap:
		GameChunkStream.finish()
		GameFarPlaces.settle()   # (far from home the blocks round the heir's own come in over the next frames)
		scr.sb.creatures.clear()   # (no creature may come in while it fills)
		scr._hud_wait = 0.0   # (the goals and the panes are worked out again for the new place: no time passes here)
		scr._process(0.0)
		await process_frame
		if GameChunkStream.pending() == 0 and int(scr.tile_view.waiting) == 0 and (scr.view3d == null or not scr.in_3d() or int(scr.view3d.waiting) == 0):
			break
	scr.sb.creatures.clear()


## Opens the tab called `name` of the first TabContainer found under `n`.
func _select_tab(n: Node, name: String) -> void:
	if n is TabContainer:
		var tab := (n as TabContainer).get_node_or_null(name)
		if tab != null:
			(n as TabContainer).current_tab = tab.get_index()
		return
	for c in n.get_children():
		_select_tab(c, name)


## The aims of a new game's shots, found from the world's data (the places, the plans of the towns, the water, the cave mouths) and not from authored
## coordinates, so a change to how the world is laid out moves the camera with it. Static and pure, so tests/test_game_screenshots.gd holds each to
## finding something for the shots' seed (a change to the world that leaves one nothing fails there, saying which).

## A gate of a town for the gate shots: the one whose way out is north (its arch faces the viewer, the heir standing south of it inside the wall), else the first.
static func aim_gate(place: String) -> Dictionary:
	var gates := GameWalls.gates(place)
	for g in gates:
		if (g["dir"] as Vector2i) == Vector2i(0, -1):
			return g
	return gates[0] if not gates.is_empty() else {}


## Open ground outside the north gate of Hearthmere (a dozen tiles out on its road): where the heir stands when a shot wants no place in particular.
static func aim_outdoors(d: GameDynasty) -> Vector2i:
	var g := aim_gate("hearthmere")
	if g.is_empty():
		return GameTravel.anchor_tile("hearthmere") + Vector2i(0, 40)
	return clear_spot(d, (g["outer"] as Vector2i) + (g["dir"] as Vector2i) * 12)


## A tile of dry ground by the nearest river to Hearthmere that is not in its wall (NOWHERE if there is no river within `reach` tiles).
static func aim_river(d: GameDynasty, reach: int = 120) -> Vector2i:
	return aim_water(d, "river", reach)


## A tile of dry ground by the nearest lake to Hearthmere (NOWHERE if there is none within `reach` tiles; seed 77's is 114 off).
static func aim_lake(d: GameDynasty, reach: int = 200) -> Vector2i:
	return aim_water(d, "lake", reach, 2)


## A tile of dry ground by the nearest water of a kind (GameWorldGen.body_at's: "river", "lake") to Hearthmere that is not in its wall
## (NOWHERE if there is none within `reach` tiles), dry for `room` tiles all round (the companions beside the heir).
static func aim_water(d: GameDynasty, body: String, reach: int, room: int = 0) -> Vector2i:
	var home := GameTravel.anchor_tile("hearthmere")
	var best := GameWorldGen.NOWHERE
	var best_d := 1.0e18
	for dz in range(-reach, reach + 1, 2):
		for dx in range(-reach, reach + 1, 2):
			var dist := Vector2(dx, dz).length()
			if dist < best_d and dist > GameWalls.radius("hearthmere") + 8.0 and GameWorldGen.body_at(d.seed_value, home.x + dx, home.y + dz) == body:
				best = Vector2i(home.x + dx, home.y + dz)
				best_d = dist
	if GameWorldGen.is_nowhere(best):
		return best
	for r in range(2, 9):   # the nearest dry tile, a few tiles from the water
		for dz in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(absi(dx), absi(dz)) == r and _dry_round(d, best + Vector2i(dx, dz), room):
					return best + Vector2i(dx, dz)
	return best


## Whether a tile and those within `room` of it are dry.
static func _dry_round(d: GameDynasty, at: Vector2i, room: int) -> bool:
	for z in range(at.y - room, at.y + room + 1):
		for x in range(at.x - room, at.x + room + 1):
			if GameWorldGen.tile(d, x, z)["water"]:
				return false
	return true


## A place of a kind ("town", "wilds", or "dungeon": one of three floors or more) of the far world, from GameFarPlaces' own blocks: the first found in the rings of blocks round the home map
## from `from` blocks out (12 of 640 tiles: 7,000 tiles from home and more) to `to`; {} if there is none. A town must be a walled one as the seed lays it
## out (its plan has a wall and a gate whose way out is north, which `gate` keeps in the world's tiles as GameWalls.gates does), so never a ruin's
## ground nor a town with no plan. {place, gate}.
static func aim_far(d: GameDynasty, kind: String, from: int = 12, to: int = 20) -> Dictionary:
	for r in range(from, to + 1):
		for bz in range(-r, r + 1):
			for bx in range(-r, r + 1):
				var b := Vector2i(bx, bz)
				if maxi(absi(bx), absi(bz)) != r or not GameFarPlaces.exists(b):
					continue
				for p in GameFarPlaces.places_of(d.seed_value, b):
					if str(p["type"]) != kind or (kind == "dungeon" and int(GameFarDungeons.make(d.seed_value, p)["floors"]) < 3):
						continue
					if kind != "town":
						return {"place": p, "gate": {}}
					var plan := GameFarPlaces.plan_of(p)
					if (plan.get("wall", {}) as Dictionary).is_empty():
						continue
					for g in plan["gates"]:
						if (g["dir"] as Vector2i) == Vector2i(0, -1):
							return {"place": p, "gate": g}
	return {}


## The cave mouth nearest Hearthmere (NOWHERE if there is none within `reach` tiles).
static func aim_mouth(d: GameDynasty, reach: float = 400.0) -> Vector2i:
	var home := GameTravel.anchor_tile("hearthmere")
	var best := GameWorldGen.NOWHERE
	var best_d := 1.0e18
	for m in GameDelve.mouths_near(d, home.x, home.y, reach):
		var dist := Vector2(int(m["x"]) - home.x, int(m["z"]) - home.y).length()
		if dist < best_d:
			best_d = dist
			best = Vector2i(int(m["x"]), int(m["z"]))
	return best


## (look-only) The nearest tile to `from` with flat, dry open ground round it (no tree, rock or town) where the drops' row lies, so
## nothing stands in front of them in 2.5D.
static func clear_spot(d: GameDynasty, from: Vector2i) -> Vector2i:
	for r in 40:
		for dz in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(absi(dx), absi(dz)) != r:
					continue
				var at := from + Vector2i(dx, dz)
				var h := int(GameWorldGen.tile(d, at.x, at.y)["height"])
				var ok := true
				for z in range(at.y - 3, at.y + 5):
					if not ok:
						break
					for x in range(at.x - 7, at.x + 8):
						var t := GameWorldGen.tile(d, x, z)
						if t["water"] or not (t["node"] as Dictionary).is_empty() or GameSandbox.in_town(x, z) or absi(int(t["height"]) - h) > 1:
							ok = false
							break   # (one bad tile rules the spot out; reading the rest was most of the time a picture took)
				if ok:
					return at
	return from


## The heir in a gate of `town` (its first toward the south, or gate=N) with three raised dead who wait outside it; with away=N the heir is N tiles out
## on the open ground, the dead walking behind.
func _dead_wait(town: String) -> void:
	d.heir.class_id = "necromancer"
	d.world.visit(town)
	d.world.location = town
	for sp in ["skeleton", "wolf", "ogre"]:
		d.undead.append({"id": d._take_id(), "species": sp, "name": GameRaiseDead.text("risen_name", {"foe": str(GameCombat.creature_def(sp)["name"])}), "until": d.world.year + 4.0})
	GameUndeadWelcome.on_arrive(d, town, [])
	var gates := GameWalls.gates(town)
	var south := gates.filter(func(g): return (g["dir"] as Vector2i).y > 0)
	var gate: Dictionary = gates[int(_arg("gate", "0"))] if _arg("gate", "") != "" else (south[0] if not south.is_empty() else gates[0])
	var at: Vector2i = gate["outer"]
	if _arg("away", "") != "":
		at = clear_spot(d, at + (gate["dir"] as Vector2i) * int(_arg("away", "0")))
	d.sandbox_at = {"x": at.x, "z": at.y, "gen": d.gen, "place": town}
	app.show_sandbox()
	await _frames(3)
	var scr: Control = app.current
	scr.set_process(false)
	scr.sb.creatures.clear()
	scr.sb.step(1)
	scr.sb.creatures.clear()
	scr._warm_figures()
	scr._process(0.0)
	await _frames(4)
	scr.overlay.queue_redraw()
	await _frames(2)


## The open world with the party in it: the home town with its buildings and two creatures near, or a river with its fords.
## The house's own settlement at a ruin of its world, from above or in 2.5D: `begun` (scaffolding), `half` (the walls up, the roofs bare), `village` (nine homes, two
## of them waiting for people, the settlers' cart on the green), `night`, `card` (its card in the Kingdom panel), `map`, or `watch` (its guards about), `held` (by a host), or `offer` (the panel at the ruin before
## anything is raised, the ground paced out), or `yard` (with a granary and a way-house; `yard_begun` one of them in its scaffolding), or `town` and `pale` (grown, on its market day, within a wall or a palisade), `works` (that town's card). Look-only: ruin=N takes another ruin, slope=2 one with a lot two steps high, zoom=Z.
func _settlement(stage: String) -> void:
	var n := int(_arg("ruin", "0"))
	var lm := {}
	var mid := GameWorldGen.home_bounds().get_center()
	for l in GameWildsSites.within(d, float(mid.x), float(mid.y), 320.0):
		if str(l["kind"]) != "ruin" or GameSettle.place_error(d, l) != "":
			continue
		var found := GameSettle.survey(d, l)
		var steep: bool = (found["lots"] as Array).any(func(q): return _rise(q) >= 2)
		if (found["lots"] as Array).size() < 11 or (steep != (_arg("slope", "") == "2")):
			continue
		n -= 1
		if n < 0:
			lm = l
			break
	var id := str(lm["id"])
	d.wilds["found"] = [id]
	d.wilds["used"] = {id: {"gen": d.gen, "n": 1}}
	d.wilds["cleared"] = {id: d.gen}
	d.heir.gold = 5000
	GameCraft.add_material(d, "oak", 60)
	GameCraft.add_material(d, "stone", 60)
	if stage != "offer":
		GameSettle.raise_hall(d, lm, "Stonewick")
		var h := GameKingdom.holding(d, GameSettle.id_of(lm))
		d.world.year = floorf(d.world.year) + (0.7 if stage == "half" else 0.1)
		var y := int(floorf(d.world.year))
		var lots: Array = h["site"]["lots"]
		var going: bool = stage in ["begun", "half"]
		lots[0][5] = y + (1 if going else 0)
		for i in range(1, 3 if going else 11):
			lots[i][4] = "house"
			lots[i][5] = y + (1 if going or i == 10 else 0)
		h["homes"] = 0 if going else 7
		h["order"] = 74
		h["chest"] = 310
		h["site"]["came"] = -1 if going else y
		if stage == "watch":
			GameWatch._write(h, {"n": 8, "grade": 1, "captain": y})
		elif stage == "held":
			GameWatch._write(h, {"lost": y, "taken": y, "foe": "bandits"})
		elif stage in ["town", "pale", "works", "yard", "yard_begun"]:   # grown: a market, shops, a well and a palisade or a wall
			GameSettle.more_lots(d, h, 6, 2)
			lots = h["site"]["lots"]
			var shops := ["store", "forge", "tavern", "bakery"].slice(0, 4 if stage == "town" else 2)
			for i in lots.size():
				if i > 10 and i <= 10 + shops.size():
					lots[i][4] = shops[i - 11]
					lots[i][5] = y
			lots[10][5] = y
			h["homes"] = 10
			h["chest"] = 420
			GameWorks._write(h, {"market": y, "list": ["well", "palisade", "wall"].slice(0, 3 if stage == "town" else 2), "more": 12})
			if stage.begins_with("yard"):   # a granary and a way-house too, or the way-house still in its scaffolding
				GameWorks._write(h, {"list": ["well", "granary", "palisade"] if stage == "yard_begun" else ["well", "granary", "wayhouse", "palisade"], "doing": {"id": "wayhouse", "year": y + 1} if stage == "yard_begun" else {}})
			GameWatch._write(h, {"n": 6, "grade": 1})
		GameSettle.changed()
	var stand := Vector2i(int(lm["x"]), int(lm["z"]) + 2)
	if _arg("stand", "") != "" and stage != "offer":   # (look-only) the heir by the first home: beside, behind or door
		var b: Dictionary = GameSettle.buildings_of(d, GameKingdom.holding(d, GameSettle.id_of(lm)))[1]
		stand = {"beside": Vector2i(int(b["x"]) - 1, int(b["z"]) + 1), "behind": Vector2i(int(b["x"]) + 1, int(b["z"]) - 1)}.get(_arg("stand", ""), GameSettle.door_of([b["x"], b["z"], b["w"], b["h"]]))
	d.sandbox_at = {"x": stand.x, "z": stand.y, "gen": d.gen, "place": str(d.world.location)}
	var hour := float(GameDay.setting("day_seconds")) * fposmod((0.0 if stage == "night" else 0.46) - float(GameDay.setting("start_phase")), 1.0)
	d.world_seconds = hour
	for i in 4:   # (a town with a market is seen on its market day)
		if stage in ["town", "pale", "yard", "yard_begun"] and not GameTownLife.market_today(d, GameSettle.id_of(lm)):
			hour += float(GameDay.setting("day_seconds"))
			d.world_seconds = hour
	app.show_sandbox()
	var scr: Control = app.current
	scr._greet_wait = INF   # (nobody calls out: their words would hang in the air for some seconds of the machine's own clock)
	await _frames(4)
	scr.set_process(false)   # nothing moves: the picture is the same every time
	d.world_seconds = hour   # (the few frames above ran the world clock, and with it whoever walks about, by as much as the machine took over them)
	d.clock_carry = 0.0
	scr.sb.creatures.clear()
	scr.sb.companions = GameCompanions.agents_for(d, float(scr.sb.heir.x) + 0.5, float(scr.sb.heir.y) + 0.5)
	scr._warm_figures()
	scr.sb.rest_until = INF
	scr.zoom = float(_arg("zoom", "0.4" if stage in ["town", "pale", "yard", "yard_begun"] else "0.6"))
	scr._process(0.0)   # (the view takes the zoom before a panel opens over it and holds it)
	await _frames(2)
	if stage in ["offer", "card", "works"]:
		if stage == "offer":
			scr._use()
		else:   # (Use would speak to whoever passes)
			scr._open_kingdom()
		await _frames(3)
		for c in scr.get_children():
			if "settle" in c and stage == "offer":
				load("res://ui/play/settle_rows.gd")._pace(c, lm)
		if stage == "works":   # down to what is asked and built
			for c in scr.find_children("*", "ScrollContainer", true, false):
				c.scroll_vertical = int(_arg("scroll", "470"))
	elif stage == "map":
		scr._open_world_map()
	scr._process(0.0)
	await _frames(6)
	scr.overlay.queue_redraw()
	await _frames(3)


## How far the ground under a surveyed lot rises.
func _rise(q: Array) -> int:
	var hs: Array = []
	for dz in int(q[3]):
		for dx in int(q[2]):
			hs.append(GameWorldGen.height_at(d.seed_value, int(q[0]) + dx, int(q[1]) + dz))
	return int(hs.max()) - int(hs.min())


func _open_world(what: String) -> void:
	if what.begins_with("gear"):   # (look-only) a heavy pack and worn gear: what the panes say of it, or the forge's keys to mend it
		d.heir.equipment = {"weapon": "steel_sword", "armor": "plate_armor", "trinket": ""}
		d.heir.inventory = ["sunblade", "iron_sword"]
		while GameCarry.pace(d.heir) < 1.25:
			d.heir.inventory.append("iron_mace")
		d.heir.gear_wear = {"steel_sword": 50, "plate_armor": 20, "sunblade": 60}
	var town := what in ["town", "ring", "worldmap", "worldmap25d", "worldpin", "walkask", "walkarrived"]
	var spot := Vector2i(160, 296) if town else Vector2i(143, 206)   # (an old save's authored map: the market square, and open ground by the river)
	if d.world_gen > 0:   # a new game's world: aimed through the data, not by authored coordinates
		spot = aim_outdoors(d)
		if what == "river":
			spot = aim_river(d)
		if what == "lake":
			spot = aim_lake(d)

	if WILDS_SPOTS.has(what):
		var wa := GameWorldGen.anchor(str(WILDS_SPOTS[what][0]))
		spot = Vector2i(int(wa["x"]) + int(WILDS_SPOTS[what][1]), int(wa["z"]) + int(WILDS_SPOTS[what][2]))   # the town: the street between the store and the tavern
	if what == "wilds_farm":   # the nearest abandoned farm to Greenvale's anchor: a cottage with a door a person can walk through, a haystack and wheat
		var ga := GameWorldGen.anchor("greenvale")
		var best := 1000000.0
		for r in range(0, 160, 8):
			for ang in 24:
				var px := int(ga["x"]) + int(round(cos(float(ang) / 24.0 * TAU) * r))
				var pz := int(ga["z"]) + int(round(sin(float(ang) / 24.0 * TAU) * r))
				for lm in GameWildsSites.within(d, px, pz, 10.0):
					if str(lm["kind"]) == "farm" and Vector2(float(lm["x"]) - float(ga["x"]), float(lm["z"]) - float(ga["z"])).length() < best:
						best = Vector2(float(lm["x"]) - float(ga["x"]), float(lm["z"]) - float(ga["z"])).length()
						spot = Vector2i(int(lm["x"]) + 2, int(lm["z"]) + 1)
	if what == "lair":
		GameWorldGen.sync(d)
		var sleeper := GameWorldLegends.get_lair(d, "lair:gant_redhand")
		spot = Vector2i(int(sleeper["x"]) + 1, int(sleeper["z"]) + 2)
	if what.begins_with("farm"):   # a farm outside Hearthmere (GameFarmland): its crops, its stock, or raiders on it
		var kind := "stock" if what.ends_with("stock") else "crops"
		var farm := GameFarmland.get_farm(d, GameFarmland.make_id("hearthmere", kind))
		if what.ends_with("raid"):
			while not GameFarmland.raided(d, str(farm["id"])) or str(d.world.season()["id"]) != "summer":
				d.world.year += 0.25
		spot = Vector2i(int(farm["x"]) - 1, int(farm["z"]) + 1)
	if what == "airship" or what == "airship25d":   # (look-only) the family's airship at the mooring mast of Hearthmere (a skiff from above, a galleon in 2.5D)
		d.airship = {"kind": "skiff" if what == "airship" else "galleon", "name": "Lark", "moored": "hearthmere"}
		spot = GameAirship.arrival("hearthmere") + Vector2i(-3, 3)
	if what == "mouth" or what == "mouth_mine":   # the heir a few tiles from the nearest cave mouth, or (look-only) with an adit and a shaft opened beside it
		var at := aim_mouth(d)
		if _arg("mouth_at", "") != "":
			at = Vector2i(int(_arg("mouth_at", "").get_slice(",", 0)), int(_arg("mouth_at", "").get_slice(",", 1)))
		if what == "mouth_mine":
			GameDelve._st_w(d)["mines"] = [{"x": at.x + 5, "z": at.y + 1, "kind": "adit", "gen": 1}, {"x": at.x + 2, "z": at.y + 4, "kind": "shaft", "gen": 1}]
		print("cave mouth at %d,%d" % [at.x, at.y])
		spot = at + Vector2i(1, 3)
	if what == "gate":
		var gate: Dictionary = GameWalls.gates("hearthmere")[0] if d.town_gen == 0 else aim_gate("hearthmere")   # the north gate, seen from inside the wall, its two guards at their posts
		spot = (gate["inner"] as Vector2i) - (gate["dir"] as Vector2i) * 5 if d.town_gen > 0 else (gate["inner"] as Vector2i) + Vector2i(0, 5)
	if town and d.town_gen > 0:   # the market square of Hearthmere as the seed lays it out
		spot = GameTravel.anchor_tile("hearthmere") + Vector2i(0, 1)
	if what == "homestead" or what == "dollhouse":
		var plot := GameBuild.base()
		spot = Vector2i(int(plot["x"]), int(plot["z"])) + (Vector2i.ZERO if what == "homestead" else Vector2i(0, 4))   # inside the house, or at its door with the roof half lifted
		if many_rooms:
			_build_rooms()
			spot = Vector2i(int(plot["x"]) + 1, int(plot["z"]) - 3)   # in the training hall
		else:
			_build_house()
	if what == "turned" and d.world_gen > 0:   # on the family's plot (ground the town and the wilds leave alone), a few tiles from where the house stands
		var tp := GameBuild.base()
		spot = Vector2i(int(tp["x"]), int(tp["z"])) + Vector2i(7, 5)
	if what == "trial_site":   # a trial the family has found: its master stands at its ring of stones
		d.trials["steps"] = {str(GameTrials.placed(d.seed_value, "material")[0]["id"]): 1}
		var site: Dictionary = GameTrials.sites(d)[0]
		spot = Vector2i(int(site["x"]) + 2, int(site["z"]) + 2)
	if what in ["boat_dock", "boat_ferry", "boat_panel"]:
		spot = GameBoat.harbour(d, "brinehaven", GameTravel.anchor_tile("brinehaven"))["shore"]
		if what == "boat_panel":
			d.boat = {"kind": "cutter", "name": "Petrel", "aboard": false}
	if what == "fishing" or what == "fishbook" or what == "boat" or what == "boat25d":   # (look-only) the heir at the bank of a lake with a rod, a few worms and some fish in the book (or, `boat`, aboard the family's boat on it)
		if what.begins_with("boat"):
			d.boat = {"kind": "rowboat" if what == "boat" else "cutter", "name": "Petrel", "aboard": false}
		else:
			d.heir.inventory.append_array(["fishing_rod", "worm_bait", "worm_bait"])
		var size := GameWorldGen.home_size()
		for z in range(2, size - 2, 2):
			for x in range(2, size - 2, 2):
				if GameWorldGen.body_at(d.seed_value, x, z) == "" and str(GameFishing.spot(d, x, z).get("body", "")) == "lake" and spot != Vector2i(x, z) and not GameFishing.spot(d, x, z).is_empty():
					spot = Vector2i(x, z)
					break
			if GameFishing.spot(d, spot.x, spot.y).get("body", "") == "lake":
				break
		for r in ([] if what.begins_with("boat") else [["fish_perch", 22.0, "fair"], ["fish_perch", 31.5, "fine"], ["fish_trout", 40.0, "fine"], ["fish_carp", 62.0, "fair"], ["fish_eel", 70.0, "fair"], ["fish_minnow", 6.0, "fair"]]):
			GameFishing.land(d, {"item": r[0], "cm": r[1], "size": r[2]})
	if what.begins_with("far_"):   # a walled town of the far world, over 7,000 tiles from home, the heir inside its north gate, or (look-only) its wilds
		var far := aim_far(d, "town" if what.begins_with("far_town") else "wilds")
		var p: Dictionary = far["place"]
		var g: Dictionary = far["gate"]
		spot = Vector2i(int(p["x"]), int(p["z"])) + (Vector2i(0, 4) if g.is_empty() else (g["inner"] as Vector2i) - (g["dir"] as Vector2i) * 5)
		if what.begins_with("far_town_market"):   # held by the house, on its market day, with a granary
			var held := GameKingdom.town(d, str(p["id"]))
			GameKingdom._put(d, "holdings", [{"id": held["id"], "kind": "town", "name": held["name"], "x": held["x"], "z": held["z"], "arch": held["arch"], "since": 1, "paid": 3000, "homes": 16, "order": 66, "low": 0, "tax": "fair", "share": 25, "chest": 420, "feast": -1,
				"works": {"market": 1, "list": ["granary"], "doing": {}, "more": 0}}])
			d.kingdom_gen = GameKingdom.CURRENT
			spot = Vector2i(int(p["x"]), int(p["z"])) + Vector2i(0, 3)
		if what.begins_with("far_town_festival"):   # nobody's town but its own people's, on the evening of its festival
			spot = Vector2i(int(p["x"]), int(p["z"])) + Vector2i(0, 3)
	d.world.visit("hearthmere")
	Engine.time_scale = 0.0   # (the world's clock waits for these frames: someone on the way to work would stand further on by however long they took)
	app.show_sandbox()
	await _frames(3)
	Engine.time_scale = 1.0
	var scr: Control = app.current
	scr.set_process(false)   # nothing moves: the picture is the same every time
	d.world_seconds = 0.0   # (the few frames above ran the world clock a little: the status line shows the time)
	d.clock_carry = 0.0
	if what.begins_with("far_"):   # set down as a flight does (the far places round the heir followed, so the town is in the ground)
		GameFarPlaces.follow(d.seed_value, spot.x, spot.y)
		var ground := GamePath.world_ground(d)
		spot = GameFarTravel.free_near(spot, 24, func(c: Vector2i) -> bool: return GameFarTravel.standable(ground, c))
		GameTravel.set_down(scr.sb, spot, "")
		for place in GameTown.far_ids():   # (a window has their days worked out over the next seconds: here they are known at once)
			for b in GameTown.far_buildings(place) if Vector2(GameTown.middle(place)).distance_to(Vector2(spot)) < 200.0 else []:
				for i in GameVillagers.residents(b).size():
					GameVillagers.trip_of(d, b, i)
		if what.begins_with("far_town_market"):
			d.world_seconds = float(GameDay.setting("day_seconds")) * fposmod(0.46 - float(GameDay.setting("start_phase")), 1.0)
			for i in 4:
				if not GameTownLife.market_today(d, str(GameKingdom.holdings(d)[0]["id"])):
					d.world_seconds += float(GameDay.setting("day_seconds"))
			scr._greet_wait = INF
		if what.begins_with("far_town_festival"):
			var town_id := GameFarLife.town_of_space(GameSpaces.at_tile(spot.x, spot.y))
			d.world_seconds = float(GameDay.setting("day_seconds")) * fposmod((0.86 if what.ends_with("25d") else 0.745) - float(GameDay.setting("start_phase")), 1.0)
			for i in int(GameTownLife.setting("festival_cycle")):
				if GameTownLife.festival_on(d, town_id).is_empty():
					d.world_seconds += float(GameDay.setting("day_seconds"))
			scr._greet_wait = INF
			var fire: Dictionary = GameTownLife.fires(d)[0]   # (beside the feast fire)
			var beside := Vector2i(int(fire["x"]) - 2, int(fire["z"]) + 2)
			if what.ends_with("25d"):   # after the feast, among the stands with the lanterns lit
				GameTownLife.feast(d, fire)
				var row := GameFestival.stands(d)
				row.sort_custom(func(a, b): return int(a["x"]) + int(a["z"]) < int(b["x"]) + int(b["z"]))
				beside = Vector2i(int(row[0]["x"]) + 2, int(row[0]["z"]) + 2)
			spot = GameFarTravel.free_near(beside, 6, func(c: Vector2i) -> bool: return GameFarTravel.standable(ground, c))
			GameTravel.set_down(scr.sb, spot, "")
	else:
		scr.sb.heir = spot
	scr.sb.creatures.clear()
	scr.sb.companions = GameCompanions.agents_for(d, float(spot.x) + 0.5, float(spot.y) + 0.5)
	scr._warm_figures()
	if town:
		_town_creatures(scr, spot)
	if WILDS_SPOTS.has(what):
		scr.sb.refresh()
		scr.sb.creatures.clear()
	if what == "smoke":   # (look only: `show=smoke`) creatures of every band with their level tags, and a smoke pot's cloud over the zone
		d.heir.inventory.append("smoke_pot")
		d.world_seconds = 20.0
		var at: Vector2 = scr.sb.heir_point()
		var bands := [[4, -6.5, -2.0, "slime"], [12, 6.5, -3.0, "wolf"], [18, -4.0, 4.0, "wolf"], [24, 5.0, 3.5, "slime"], [40, 0.5, -5.5, "wolf"]]
		for k in bands.size():
			var ag := GameBehaviour.new_agent(920 + k, str(bands[k][3]), at.x + float(bands[k][1]), at.y + float(bands[k][2]))
			ag["level"] = int(bands[k][0])
			scr.sb.creatures.append(ag)
		scr.sb.use_smoke()
		scr._refresh_panes()
	if what in ["roadside", "roadside_night", "world25d_drops", "world25d_roadside"]:   # (look only) a road with its signpost, a caravan passing and a camp at night (in 2.5D by day, by the post)
		var found := false
		for k in 2000:
			d.world_seconds = float(k) * 3.0
			for st in GameCaravans.out(d):
				for p in GameRoads.posts(d):
					if str(p["kind"]) != "gate" and Vector2(float(p["x"]) + 0.5, float(p["z"]) + 0.5).distance_to(Vector2(float(st["x"]), float(st["z"]))) < 5.0 and not found:
						found = true
						scr.sb.heir = Vector2i(int(p["x"]) + (7 if what in ["roadside", "world25d_drops"] else 2), int(p["z"]) + 3)
			if found:
				break
		if what == "roadside_night":
			d.world_seconds = 105.0
			scr.sb.camp = {"x": scr.sb.heir.x - 1, "z": scr.sb.heir.y, "since": d.world_seconds, "rests": 2, "cooks": 2}
		scr.sb.refresh()
		scr.sb.creatures.clear()
	if what == "drops" or what == "world25d_drops":   # (look-only) loot of every kind and rarity lying on the ground by the heir, one with its time nearly out (in 2.5D on open ground by a road)
		if what == "world25d_drops":
			scr.sb.heir = clear_spot(d, scr.sb.heir)
		var at2: Vector2 = scr.sb.heir_point()
		scr.sb.creatures.clear()
		var seen := {}
		var rr := RandomNumberGenerator.new()
		rr.seed = 3
		for i in 4000:
			var iid := GameLoot.roll_item(rr, 8, 60.0)
			seen[GameLoot.rarity_name(iid)] = iid
		var row: Array = [{"kind": "gold", "gold": 85}, {"kind": "potion", "n": 2}, {"kind": "material", "mats": {"iron": 3}}, {"kind": "essence", "ess": {"keen": 1}}, {"kind": "egg", "species": "wolf", "name": "Pip", "born": "egg"}]
		for r in ["common", "fine", "rare", "epic", "legendary", "mythic"]:
			if seen.has(r):
				row.append({"kind": "item", "item": seen[r]})
		for i in row.size():
			var p: Dictionary = row[i]
			p["uid"] = i + 1
			p["gid"] = 1
			p["x"] = at2.x - 4.5 + float(i % 6) * 1.9
			p["z"] = at2.y + 1.0 + float(i / 6) * 1.8
			p["until"] = 20.0 if i == 1 else 900.0
			p["sick"] = []
		d.drops = row
		d.world_seconds = 5.0
	if what == "turned":   # the heir faces left (the art faces right): a turned figure must stand on its shadow, as an unturned one does
		scr.facing_dir = Vector2i(-1, 0)
	scr.zoom = 0.75 if what.begins_with("far_town_market") else 2.0 if what == "far_town_festival25d" else 1.5 if what.begins_with("far_town_festival") else 2.6 if what.begins_with("boat") else 1.6 if what == "airship" or what == "world25d_roadside" else 2.0 if what == "wilds_farm" else 1.3 if WILDS_SPOTS.has(what) else 1.8 if what == "homestead" or what == "dollhouse" or what == "trial_site" or what == "turned" else 2.4 if what == "mouth" or what == "mouth_mine" else (2.4 if what == "drops" or what == "world25d_drops" else (1.0 if town or what == "smoke" or what.begins_with("far_") else ((1.0 if GraphicsSettings.world_view() == "25d" else 1.5) if what == "gate" else 0.75)))
	scr.cam = Vector2.ZERO
	scr._process(0.0)
	if what.begins_with("far_") or what == "river" or d.world_gen > 0:   # (the river is far from where the screen opened: its tiles are filled a few a frame; so is every place of a new game's world)
		await _settle(scr)
		if town:
			_town_creatures(scr, spot)   # (the settling lets none stay)
	if what in ["boat_ferry", "boat_panel"]:
		scr._open_boat()
		await _frames(6)
	if what == "boat" or what == "boat25d":   # aboard: launched into the lake from the bank, the camera on the water
		scr.sb.creatures.clear()
		var shore: Vector2i = scr.sb.heir
		scr.sb.board_boat()
		var out: Vector2i = scr.sb.heir - shore
		for i in 3:   # a few tiles out from the bank, by hand
			scr.sb.move(out.x, out.y)
		scr.sb.kept_walkers = GameCreatureAllies.reconcile_walkers(d, [], scr.sb.heir_point().x, scr.sb.heir_point().y)
		GameBoat.muster(scr.sb)
		scr._warm_figures()
		scr.sb.foot_hold = 0.0
		scr.cam = Vector2.ZERO
		scr._process(0.0)
		await _frames(2)
	if what in ["sneak", "world25d_sneak"]:   # a heir who sneaks on the family's open plot: an ogre that knows nothing (its ring), a wolf that has just noticed, one that looks for them
		scr.sb.heir = Vector2i(int(GameBuild.base()["x"]), int(GameBuild.base()["z"])) + Vector2i(2, 2)
		scr.sb.landed += 1
		scr.sb.companions = []
		scr.sb.sneaking = true
		scr.zoom = 1.8
		scr._warm_figures()
		scr.cam = Vector2.ZERO
		scr._process(0.0)
		scr.sb.creatures.clear()
		var me: Vector2 = scr.sb.heir_point()
		for k in [["ogre", -3.5, 1.5, "idle"], ["wolf", 3.5, -2.0, "alert"], ["wolf", 3.0, 2.0, "search"]]:
			var one := GameBehaviour.new_agent(930 + scr.sb.creatures.size(), str(k[0]), me.x + float(k[1]), me.y + float(k[2]))
			one["mode"] = str(k[3])
			one["heading"] = 2.4
			one["level"] = 12
			scr.sb.creatures.append(one)
		scr.set_process(false)
		scr._warm_figures()
		scr._sync_tiles()
		scr._refresh_panes()
		scr._refresh_status()
	if what in ["wild_life", "world25d_wild_life"]:   # the creatures' own life on the family's open plot: a pack asleep by its leader, two in a brawl, one that has lost heart
		scr.sb.heir = Vector2i(int(GameBuild.base()["x"]), int(GameBuild.base()["z"])) + Vector2i(2, 2)
		scr.sb.landed += 1
		scr.sb.companions = []
		scr.zoom = 1.8
		scr._warm_figures()
		scr.cam = Vector2.ZERO
		scr._process(0.0)
		scr.sb.creatures.clear()
		var me: Vector2 = scr.sb.heir_point()
		var rows := [["wolf", -4.5, -1.5, {"mode": "sleep", "leader": true}], ["wolf", -3.0, 0.8, {"mode": "sleep"}], ["wolf", -5.6, 1.6, {"mode": "sleep"}], ["ogre", 3.2, -1.6, {"mode": "brawl", "hit": scr.sb.tick, "heading": 0.0}],
			["harpy", 4.8, -1.6, {"mode": "brawl", "hit": -9, "struck": scr.sb.tick, "heading": PI}], ["wolf", 0.6, -3.0, {"leader": true}], ["goblin", 3.6, 2.2, {"mode": "flee", "shaken": 1 << 30}]]
		for k in rows:
			var one := GameBehaviour.new_agent(930 + scr.sb.creatures.size(), str(k[0]), me.x + float(k[1]), me.y + float(k[2]))
			one["level"] = 12
			one["life"] = true
			one.merge(k[3], true)
			scr.sb.creatures.append(one)
		scr.sb.beasts["fallen"] = [{"id": "goblin", "x": me.x + 1.8, "z": me.y + 1.0, "at": scr.sb.tick - 3}]
		scr.set_process(false)
		scr._warm_figures()
		scr._sync_tiles()
		scr._refresh_panes()
		scr._refresh_status()
	scr.queue_redraw()
	await _frames(2)   # (the world is held still, so the map is drawn again by hand once everything is made: a figure made while drawing blanks those drawn before it in that frame)
	scr.overlay.queue_redraw()
	await _frames(2)
	if what == "ring":   # (look-only) the panel ring up, in the middle of the screen
		scr._radial_open(true)
		scr._radial.sticky = true
		await _frames(2)
	if what == "gearworn":
		scr._refresh_panes()
		scr._refresh_status()
		if _arg("pane", "") == "pack":
			scr._open_pack("")
		elif not UiSettings.touch():   # (a phone: the status line says it)
			scr._open_figure()
		await _frames(3)
	if what == "gearmend":
		scr._open_service("shop", "forge")
		await _frames(3)
	if what == "gearmendhome":
		scr._open_workshop("home")
		await _frames(2)
		for tc in scr.get_children():
			_select_tab(tc, "Mend")
		await _frames(3)
	if what == "worldpin":   # (look-only) a pin on Kingshold: the arrow on the minimap, the line in the status pane
		GameTravel.set_pin(d, "kingshold")
		scr._refresh_panes()
		scr._refresh_status()
		await _frames(2)
	if what == "fishing":
		UiSettings.set_access("reduced_motion", false)   # (the timing bar only runs with motion on)
		scr._fish()
		await _frames(2)
		for c in scr.get_children():
			if c.has_method("cast") and c.has_method("tap"):
				c.cast()
				c.step(c.wait + 0.01)
				c.t = 0.3
		await _frames(3)
	if what == "fishbook":
		scr._open_popup(scr.Chronicle)
		await _frames(3)
		for c in scr.get_children():
			var tabs := c.find_children("*", "TabContainer", true, false)
			for t in tabs:
				var f: Node = t.get_node_or_null("Fishing")
				if f != null:
					t.current_tab = f.get_index()
		await _frames(3)
	if what == "walkask" or what == "walkarrived":   # (look-only) Walk there to Kingshold: the card asking with the tiles and the time, or the heir arrived
		scr._open_world_map()
		await _frames(3)
		for c in scr.get_children():
			if c.has_method("select") and c.has_method("_ask_walk"):
				c.select("kingshold")
				await _frames(2)
				(c.find_child("WalkButton", true, false) as Button).pressed.emit()
				for i in 400:
					if bool(c.trip.get("done", true)):
						break
					await _frames(1)
				await _frames(2)
				if what == "walkarrived":
					GameTravelTime._cache["trip"]["meet_share"] = 0.0   # (no creature on the road for the picture)
					(c.find_child("WalkGoButton", true, false) as Button).pressed.emit()
					GameTravelTime._cache["trip"]["meet_share"] = 0.02
		await _frames(6)
	if what == "worldmap" or what == "worldmap25d":   # (look-only) the world map with a town's card up (in 2.5D: the relief model, with a pin on Kingshold)
		if what == "worldmap25d":
			GameTravel.set_pin(d, "kingshold")
			d.world.visit("whisperwood")
			d.world.visit("hearthmere")
		scr._open_world_map()
		await _frames(3)
		for c in scr.get_children():
			if c.has_method("select"):
				if c.map3d != null:
					c.map3d.finish_fine()   # (the finer model comes from the workers when it comes: here at once, so every picture has it)
				c.select(_arg("town", "ironford"))
				if _arg("zoom", "") != "":   # (look-only) zoom=N: the map zoomed in on the heir
					c.view.zoom = float(_arg("zoom", "1"))
					c._find_heir()
		await _frames(3)


## The "Saved" mark fades by the real clock, so whether it is still up when a shot is taken depends on how fast the machine is: no
## stored screen shows it.
func _hush_saved() -> void:
	if app.save_icon != null:
		app.save_icon.set_process(false)
		app.save_icon.visible = false


## The wolf and the slime that stand in the market square shots.
func _town_creatures(scr: Control, spot: Vector2i) -> void:
	scr.sb.creatures.append(GameBehaviour.new_agent(900, "wolf", float(spot.x) - 5.5, float(spot.y) + 2.5))
	scr.sb.creatures.append(GameBehaviour.new_agent(901, "slime", float(spot.x) + 7.5, float(spot.y) - 3.5))


## A waygate seen from in front (the heir two tiles from the arch): `waygate_lit` (Hearthmere's, which starts awake), `waygate_ruined` (Highcrag's, cracked and
## mossy among fallen stones), `waygate_night` (the lit one in the dark, its glow on the ground), `waygate_panel` (the panel open over the lit one) and
## `waygate_realm` (the Verdant Gate repaired and stepped through, the heir in the realm's arrival ground). Look-only: no stored picture is made from them.
func _waygate(what: String) -> void:
	var realm := what.get_slice(":", 1) if what.begins_with("waygate_realm:") else "verdant"   # `waygate_realm:<realm>` for any of the seven (hollow, dragon_isles, elemental, clockwork, dream, void)
	if what.begins_with("waygate_realm"):
		what = "waygate_realm"
	var gid := "highcrag_arch" if what == "waygate_ruined" else (("%s_gate" % realm) if what == "waygate_realm" else "hearthmere_arch")
	d.gen = 3
	d.heir.gold = 900
	d.world.visit("hearthmere")
	app.show_sandbox()
	await _frames(3)
	var scr: Control = app.current
	scr.set_process(false)
	d.world_seconds = 0.0
	d.clock_carry = 0.0
	if what == "waygate_night":
		d.world_seconds = float(GameDay.setting("day_seconds")) * fposmod(0.0 - float(GameDay.setting("start_phase")), 1.0)
	if what == "waygate_realm":
		var fixed := {}
		for i in GameGates.slot_count(gid):
			fixed["%s:%d" % [gid, i]] = 0
		d.gates["fixed"] = fixed
	var front := GameGates.front_of(d, gid)
	scr.sb.heir = front
	scr.sb.creatures.clear()
	scr.sb.companions = []
	scr.zoom = 2.0 if what != "waygate_realm" else 1.4
	if what == "waygate_realm":
		var r: Dictionary = scr.sb.step_through(gid, "realm:" + realm)
		print("realm step: ", r["text"])
		scr._warm_figures()
	scr.cam = Vector2.ZERO
	scr._process(0.0)
	scr.queue_redraw()
	if what == "waygate_panel":
		scr._open_gate(gid)
	await _frames(3)
	scr.overlay.queue_redraw()
	scr.glow_layer.queue_redraw()
	await _frames(3)


## (look-only) Two grown creatures of the ranch, a wolf and an ogre, sent along with the party.
func _send_beasts() -> void:
	for pair in [["wolf", "Ash"], ["ogre", "Brakk"]]:
		var e := GameRoster.add(d, str(pair[0]), str(pair[1]))
		e["age"] = GameRanch.egg_years(e) + float(GameRanch.size_of(str(pair[0]))["young"]) + 0.5
		e["stage"] = GameRanch.stage_at(e, float(e["age"]))
		GameCreatureAllies.set_follow(d, int(e["id"]), true)


## The heir's family at home (GameFamilyHome): a spouse, a child of every size, and a twin of the heir's who stands by the house.
func _family(where: String) -> void:
	d.heir.age = 45.0
	GameFamilyDrama.begin(d)
	d.heir.children = d.heir.children.slice(0, 1)
	var ages := [16, 11, 6, 1]
	while d.heir.children.size() < ages.size():
		var c := GameHeir.new()
		c.id = 900 + d.heir.children.size()
		c.name = ["Mira", "Corin", "Wynn", "Odo"][d.heir.children.size()]
		c.surname = d.dynasty_name
		c.race_id = d.heir.race_id
		c.class_id = ["ranger", "mage", "warrior", "cleric"][d.heir.children.size()]
		c.parent_names = [d.heir.name, d.heir.spouse.name]
		d.heir.children.append(c)
	d.bloodline["drama"].erase("kids")
	GameFamilyDrama.note_children(d)
	for i in ages.size():
		d.bloodline["drama"]["kids"][i]["born"] = floori(d.world.year) - ages[i]
	d.bloodline["kin"] = [{"name": "Bram " + d.dynasty_name, "race_id": d.heir.race_id, "class_id": "rogue", "gen": d.gen, "role": "twin"}]
	d.world.visit("hearthmere")
	app.show_sandbox()
	await _frames(3)
	var scr: Control = app.current
	scr.set_process(false)
	var hour: float = {"yard": 10.6, "inside": 18.5, "roof": 12.5, "night": 23.0, "abed": 23.0}[where]
	d.world_seconds = float(GameDay.setting("day_seconds")) * fposmod(hour / 24.0 - float(GameDay.setting("start_phase")), 1.0)
	d.clock_carry = 0.0
	while not GameFamilyHome.warm(d):
		pass
	scr.sb.creatures.clear()
	scr.sb.companions = []
	var door: Vector2i = GameFamilyHome.house()["door"]
	scr.sb.heir = door
	if where in ["inside", "night"]:
		scr.sb.use()
		scr.sb.heir = GameInterior.entry() + Vector2i(0, 1)
		scr.zoom = 2.5
	elif where == "yard":
		scr.sb.heir = door + Vector2i(7, 1)
		scr.zoom = 1.6
	scr._greet_wait = INF
	scr._warm_figures()
	scr.cam = Vector2.ZERO
	scr._process(0.0)
	scr._refresh_panes()
	scr.queue_redraw()
	await _frames(2)
	scr.overlay.queue_redraw()
	await _frames(2)


## Who inherits (GameHeirship) on the Bloodline panel: `disputed` a brother stands against the new heir, with an old branch at feud; `claims`
## three grown children, the one the heir is dealing with opened.
func _inherit(which: String) -> void:
	d.heir.age = 52.0
	d.world.year = 60.0
	d.heir.gold = 3200
	d.bloodline["drama"] = {"open": true, "since": 20}
	var kids: Array = []
	for i in 3:
		var c := GameHeir.new()
		c.id = 900 + i
		c.name = ["Mira", "Corin", "Wynn"][i]
		c.surname = d.dynasty_name
		c.race_id = d.heir.race_id
		c.class_id = ["ranger", "mage", "warrior"][i]
		kids.append(c)
	d.heir.children = kids
	GameFamilyDrama.note_children(d)
	for i in 3:
		d.bloodline["drama"]["kids"][i]["born"] = 60 - [28, 25, 21][i]
	d.bloodline["drama"]["favour"] = {"id": 901, "year": 55}
	var who := {"name": "Mira " + d.dynasty_name, "race_id": d.heir.race_id, "class_id": "ranger"}
	if which == "disputed":
		d.bloodline["drama"]["dispute"] = who.merged({"kid": false, "speaker": "", "sore": 72, "gap": 6, "voices": [{"name": "Wynn", "for": true}, {"name": "Odo", "for": false}], "until": 62, "refused": false})
		d.bloodline["drama"]["branches"] = [{"name": "Bram " + d.dynasty_name, "race_id": d.heir.race_id, "class_id": "rogue", "gen": d.gen, "since": 41, "mood": "feud", "wins": 1, "raids": 2, "raid": 61, "seat": "Low Mill"}]
	else:
		d.bloodline["drama"]["heed"] = [{"id": 900, "n": -10, "talk": 58}]
		d.bloodline["drama"]["pledges"] = [{"id": 902, "kind": "post"}]
	var p: Control = load("res://ui/play/bloodline_panel.gd").new()
	p.dynasty = d
	p.on_change = func(): pass
	app.current.add_child(p)
	await _frames(3)
	if which == "claims":
		p._deal = 900
		p._build()
		await _frames(3)
		var scroll: ScrollContainer = p.find_child("BloodlineScroll", true, false)
		scroll.scroll_vertical = 100000
		await _frames(2)
		var at: Control = p.find_child("Talk", true, false)
		scroll.scroll_vertical = int(at.global_position.y - scroll.global_position.y) + scroll.scroll_vertical - 130
	await _frames(3)


## The inside of a town building (`interior:<town>/<service>`): the heir at the way out, the person who works there across the floor, both as
## figures (they were once a circle and a coloured block).
func _interior(what: String) -> void:
	var space := what.trim_prefix("interior:")
	d.world.visit(space.get_slice("/", 0))
	app.show_sandbox()
	await _frames(3)
	var scr: Control = app.current
	scr.set_process(false)
	d.world_seconds = 0.0
	d.clock_carry = 0.0
	var door: Dictionary = GameSpaces.space("world/" + space)["door"]
	scr.sb.creatures.clear()
	scr.sb.companions = []
	scr.sb.heir = Vector2i(int(door["x"]), int(door["z"]))
	scr.sb.use()
	scr.zoom = 2.5
	scr._warm_figures()
	scr.cam = Vector2.ZERO
	scr._process(0.0)
	scr._refresh_panes()   # (they follow a timer, stopped here)
	scr.queue_redraw()
	await _frames(2)
	scr.overlay.queue_redraw()
	await _frames(2)


## A dungeon seen from inside (`dungeon:<place>:<x>,<z>`: the heir at that cell of its floor, in the dark of its theme, creatures
## standing still) or its entrance seen from the open world (`entrance:<place>`). The floor is the world's (GameDungeonPlan: a new game's, an old
## save's authored one, see _game), so the cell is best a room's id or `boss` (the middle of that room, or of the lair): the authored cells
## (the `oldsave:` shots) are coordinates of the authored floor. The place `far` is a dungeon of the far world (aim_far).
func _dungeon(what: String) -> void:
	var parts := what.split(":")
	GameDungeonPlan.use_world(d)
	var place := parts[1] if parts[1] != "far" else str(aim_far(d, "dungeon")["place"]["id"])
	if parts[1] in ["far_captive", "far_lock"]:   # (a dungeon of the far world with a captive, or a locked room: GameFarFinds; the cell is then beside them, on their floor)
		place = far_with(d, parts[1].trim_prefix("far_"))
	var opts: Array = Array(parts[3].split(",")) if parts.size() > 3 else []
	d.gen = 60
	d.world.visit("hearthmere")
	app.show_sandbox()
	await _frames(3)
	var scr: Control = app.current
	scr.set_process(false)
	d.world_seconds = 0.0
	d.clock_carry = 0.0
	var door: Dictionary = GameSpaces.space("world/" + place)["door"]
	scr.sb.creatures.clear()
	scr.sb.companions = []
	if what.begins_with("entrance:"):
		scr.sb.heir = Vector2i(int(door["x"]), int(door["z"]) + 3)
		if parts[1] == "far":   # (a far block stands only when the heir is near)
			scr.sb.heir.y -= 1
			scr.sb.refresh()
			scr.sb.creatures.clear()
		scr.zoom = 1.6
	else:
		scr.sb.heir = Vector2i(int(door["x"]), int(door["z"]))
		scr.sb.use()
		var on := "world/" + place
		for o in opts:   # (`floor2`: down the stairs to that floor, GameDungeonFloors; `stairs` for the cell is then beside those that lead on)
			if str(o).begins_with("floor"):
				on = GameDungeonFloors.space_of(place, int(str(o).trim_prefix("floor")))
				scr.sb.change_floor(on, GameInterior.entry(), "")
				scr.sb.companions = []
		if parts[1] in ["far_captive", "far_lock"]:
			on = GameDungeonFloors.space_of(place, int(GameFarFinds.spec(place)[parts[2]]["floor"]))
			scr.sb.change_floor(on, GameInterior.entry(), "")
			scr.sb.companions = []
		var xz := parts[2].split(",")
		if parts[2] in ["captive", "lock"]:
			var by: Dictionary = GameDungeons.layout(on)["people" if parts[2] == "captive" else "locks"][0]
			for a in [Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				if str(scr.sb.interior.get(GameInterior.key(int(by["x"]) + a.x, int(by["z"]) + a.y), "")) == "floor":
					scr.sb.heir = Vector2i(int(by["x"]), int(by["z"])) + a
					break
			if "deep" in opts:   # (the creatures that live only under the ground, round the heir)
				scr.sb.denizens = []
				var ids: Array = GameData.creatures.filter(func(c): return c.get("deep", false)).map(func(c): return str(c["id"]))
				var spots: Array = scr.sb.interior.keys().filter(func(k): return str(scr.sb.interior[k]) == "floor").map(func(k): return GameInterior._parse(k))
				spots.sort_custom(func(m, n): return (m - scr.sb.heir).length() < (n - scr.sb.heir).length())
				var apart: Array = [Vector2(scr.sb.heir)]
				for i in ids.size():
					var clear: Array = spots.filter(func(s): return apart.all(func(q): return (Vector2(s) - q).length() >= 3.0))
					var c: Vector2i = clear[0]
					apart.append(Vector2(c))
					scr.sb.denizens.append(GameBehaviour.new_agent(7000 + i, ids[i], c.x + 0.5, c.y + 0.5))
		elif parts[2] == "stairs":
			var st := GameDungeonFloors.stairs(on)
			var to: Vector2i = st["down"] if st["down"] != GameDungeonFloors.NOWHERE else st["out"]
			for a in [Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				if GameInterior.passable(scr.sb.interior, to.x + a.x, to.y + a.y):
					scr.sb.heir = to + a
					break
		elif xz.size() == 2:
			scr.sb.heir = Vector2i(int(xz[0]), int(xz[1]))
		else:
			scr.sb.heir = _room_middle(on, parts[2], scr.sb.interior)
		scr.zoom = 1.8
		if "all" in opts:   # (look-only, 2.5D) every room already walked, so the whole floor is drawn
			var seen: Dictionary = World3DDungeon.seen_of(d.seed_value, on)
			for r in GameSpaces.rooms(on):
				seen[str(r["id"])] = true
		if "open" in opts:   # (look-only, 2.5D) the containers of the heir's room opened and its traps found
			var room := GameSpaces.room_at(on, scr.sb.heir.x, scr.sb.heir.y)
			var lay := GameDungeons.layout(on)
			for c in lay["containers"]:
				if str(c["room"]) == room and not c.has("key"):
					GameDungeons.mark(d, "o", place, str(c["id"]))
			for t in lay["traps"]:
				GameDungeons.mark(d, "t", place, str(t["id"]))
	if kept and what.begins_with("dungeon:"):   # (the creatures of the dungeon out of the way, to see the heir's own)
		scr.sb.denizens = []
		scr.sb.walkers_in()
	scr.sb.landed += 1   # set down here: the view is drawn whole, as after a flight (not a few chunks a frame)
	scr.camera.snap_to(Vector2(scr.sb.heir) + Vector2(0.5, 0.5))   # (the view on the heir at once, not gliding from the door)
	scr._warm_figures()
	scr.cam = Vector2.ZERO
	scr._process(0.0)
	scr._refresh_panes()   # (they follow a timer, stopped here)
	scr.queue_redraw()
	await _frames(2)
	scr.overlay.queue_redraw()
	await _frames(2)


## The first dungeon of the far world, from 12 blocks out, that has a `captive` or a `lock` (GameFarFinds).
static func far_with(d: GameDynasty, what: String) -> String:
	for i in 200:
		for p in GameFarPlaces.places_of(d.seed_value, Vector2i(12, i - 100)):
			var id := str(p["id"])
			if str(p["type"]) == "dungeon" and not (GameFarFinds.lock_of(id) if what == "lock" else GameFarFinds.spec(id)["captive"] as Dictionary).is_empty():
				return id
	return ""


## The floor cell nearest the middle of a dungeon's room (`boss`: its lair) that the heir can stand on.
func _room_middle(space: String, room: String, cells: Dictionary) -> Vector2i:
	for r in GameSpaces.rooms(space):
		if str(r["id"]) == room or (room == "boss" and str(r.get("role", "")) == "boss_lair"):
			var rect: Array = r["rect"]
			var mid := Vector2(float(rect[0]) + float(rect[2]) / 2.0 - 0.5, float(rect[1]) + float(rect[3]) / 2.0 - 0.5)
			var best := Vector2i(int(rect[0]), int(rect[1]))
			var best_d := 1e9
			for dz in int(rect[3]):
				for dx in int(rect[2]):
					var c := Vector2i(int(rect[0]) + dx, int(rect[1]) + dz)
					if GameInterior.passable(cells, c.x, c.y) and Vector2(c).distance_to(mid) < best_d:
						best_d = Vector2(c).distance_to(mid)
						best = c
			return best
	return Vector2i.ZERO


## (look-only) A cave behind a cave mouth (`cave:<n>`, `world25d_cave:<n>`): the n-th mouth of the hills nearest the start, gone
## into, the heir a few steps in.
func _cave(n: int) -> void:
	d.gen = 60
	d.world.visit("hearthmere")
	app.show_sandbox()
	await _frames(3)
	var scr: Control = app.current
	scr.set_process(false)
	d.world_seconds = 0.0
	d.clock_carry = 0.0
	var home := GameSpaces.map_tile(GameSpaces.of_place("hearthmere"))
	var mouths := GameDelve.mouths_near(d, home.x, home.y, 400.0)
	mouths.sort_custom(func(a, b): return Vector2(int(a["x"]) - home.x, int(a["z"]) - home.y).length() < Vector2(int(b["x"]) - home.x, int(b["z"]) - home.y).length())
	var m: Dictionary = mouths[mini(n, mouths.size() - 1)]
	scr.sb.creatures.clear()
	scr.sb.companions = []
	scr.sb.heir = Vector2i(int(m["x"]), int(m["z"]))
	scr.sb.refresh()
	GameDelve.enter(scr.sb)
	scr.sb.denizens = []
	var p := GameDelve.mouth_pocket(d, int(m["x"]), int(m["z"]))
	print("cave %d at %d,%d: %s, %d cells" % [n, int(m["x"]), int(m["z"]), str(p.get("style", "old")), (p["cells"] as Dictionary).size()])
	scr.zoom = 1.4
	scr._warm_figures()
	scr.cam = Vector2.ZERO
	scr._process(0.0)
	scr._refresh_panes()   # (they follow a timer, stopped here)
	scr.queue_redraw()
	await _frames(2)
	scr.overlay.queue_redraw()
	await _frames(2)


## The underworld (`under:<id>[:tale][:map | folk | walk | burst]`; `tale`: with errands of several steps under way): the heir in the middle of the first cavern of a land, or a step south of a way, a landmark or
## somebody; with the map open, or what is said there, the ground of the band walked over before (`map`).
func _under(what: String) -> void:
	d.gen = 60
	d.world.visit("hearthmere")
	d.heir.gold = 900
	app.show_sandbox()
	await _frames(3)
	var scr: Control = app.current
	scr.set_process(false)
	d.world_seconds = 0.0
	d.clock_carry = 0.0
	scr.sb.creatures.clear()
	var id := what.get_slice(":", 1)
	if what.contains(":tale"):
		d.under = {"errands": {"letter_home": {"state": "done", "progress": 1, "pick": "home"}, "long_quarrel": {"state": "taken", "progress": 0, "step": 2}, "lamp_glass": {"state": "taken", "progress": 0, "step": 1}}}
		GameCraft.add_material(d, "crystal", 5 - GameCraft.have(d, "crystal"))
	for band in GameUnderLand.bands():
		var lay := GameUnderLand.layout(d.seed_value, str(band))
		var at := GameWorldGen.NOWHERE
		for sp in lay["spots"]:
			if str(sp["id"]) == id:
				at = sp["at"] + Vector2i(1, 2)
		for c in lay["caverns"]:
			if at == GameWorldGen.NOWHERE and str(c["land"]) == id:
				at = Vector2i(c["c"])
		if at == GameWorldGen.NOWHERE:
			continue
		if what.ends_with(":map"):
			for c in lay["caverns"]:
				if int(c["i"]) % 5 != 4:
					GameUnderworld.set_down(scr.sb, str(band), Vector2i(c["c"]))
			for sp in lay["spots"]:
				if str(sp["kind"]) == "mark" and GameUnderworld.found(d, "c:%s:%d" % [band, int(sp["cavern"])]):
					GameUnderworld.find(d, "m:" + str(sp["id"]))
		GameUnderworld.set_down(scr.sb, str(band), at)
		for r in range(0, 8):   # (the nearest ground to stand on)
			var stand := GameWorldGen.NOWHERE
			for dz in range(-r, r + 1):
				for dx in range(-r, r + 1):
					if stand == GameWorldGen.NOWHERE and GameUnderLand.walkable(str(scr.sb.interior.get(GameInterior.key(at.x + dx, at.y + dz), ""))) and GameInterior.passable(scr.sb.interior, at.x + dx, at.y + dz):
						stand = at + Vector2i(dx, dz)
			if stand != GameWorldGen.NOWHERE:
				GameUnderworld.set_down(scr.sb, str(band), stand)
				break
		break
	if what.ends_with(":burst"):   # (the nearest of the cracks as it bursts)
		var t := GameUnderworld.NOWHERE
		for z in range(-9, 10):
			for x in range(-9, 10):
				var q: Vector2i = scr.sb.heir + Vector2i(x, z)
				if GameUnderHeat.is_vent(str(scr.sb.interior.get(GameInterior.key(q.x, q.y), ""))) and Vector2(q).distance_to(Vector2(scr.sb.heir)) < Vector2(t).distance_to(Vector2(scr.sb.heir)):
					t = q
		for n in int(GameUnderHeat.cfg("beat")):
			if t != GameUnderworld.NOWHERE and GameUnderHeat.state_at(scr.sb, t.x, t.y) != "burst":
				scr.sb.tick += 1
	if what.ends_with(":dug"):
		_dig_under(scr)
	scr._warm_figures()
	scr.cam = Vector2.ZERO
	scr._process(0.0)
	scr._refresh_panes()
	if what.ends_with(":map"):
		scr._open_world_map()
	elif what.ends_with(":folk"):
		scr._open_under(id)
	elif what.ends_with(":fight"):   # the nearest creature, or the wyrm, and all of its kind close by
		var near: Array = scr.sb.denizens.duplicate()
		near.sort_custom(func(a, b): return bool(a["boss"]) or (not bool(b["boss"]) and Vector2(float(a["x"]), float(a["z"])).distance_to(scr.sb.heir_point()) < Vector2(float(b["x"]), float(b["z"])).distance_to(scr.sb.heir_point())))
		for a in near.slice(0, 3):
			a["mode"] = "chase"
			a["x"] = scr.sb.heir_point().x
			a["z"] = scr.sb.heir_point().y
		GameUnderLife.begin(scr.sb, near[0])
		scr._open_fight()
		await _frames(20)
	scr._refresh_status()
	scr.queue_redraw()
	await _frames(4)
	scr.overlay.queue_redraw()
	await _frames(2)


## A tunnel into the wall near the heir with the most ore round it, with a side to it, and the heir in it on a stoneback, facing the rock.
func _dig_under(scr: Control) -> void:
	var sb: GameSandbox = scr.sb
	var band := GameUnderworld.band(sb)
	var best := {"ore": -1}
	for z in range(-22, 23):
		for x in range(-22, 23):
			var t := sb.heir + Vector2i(x, z)
			if not GameUnderLand.walkable(GameUnderDig.kind_at(d, band, t.x, t.y)):
				continue
			for s in GameUnderLand.SIDES:
				var side := Vector2i(s.y, s.x)
				var cuts: Array = range(1, 7).map(func(n): return t + s * n) + range(1, 4).map(func(n): return t + s * 4 + side * n)
				if not cuts.all(func(q): return GameUnderDig._ground_why(d.seed_value, band, q) == "" and not GameUnderLand.walkable(GameUnderDig.kind_at(d, band, q.x, q.y))):
					continue
				var ore := 0
				for q in cuts:
					for v in GameUnderLand.SIDES:
						if q + v not in cuts and GameUnderDig.seam_at(d.seed_value, band, (q + v).x, (q + v).y) != "":
							ore += 1
				if ore > int(best["ore"]):
					best = {"ore": ore, "at": t, "way": s, "cuts": cuts}
	for q in best["cuts"]:
		d.heir.hp = d.heir.max_hp()
		GameUnderDig.cut(d, band, q)
	var e := GameRoster.add(d, "stoneback", "Slate")
	e["age"] = GameRanch.adult_at(e) - 0.1
	e["stage"] = "adult"
	e["mounted"] = true
	GameUnderworld.set_down(sb, band, (best["cuts"] as Array)[1])
	sb.denizens = []
	scr.facing_dir = best["way"]


## A mine on the first hill that will take one (look-only): the way in, `levels` ladders down, and a tunnel cut east and then south from where the heir stands.
func _mine(levels: int) -> void:
	d.gen = 60
	d.world.visit("hearthmere")
	d.heir.gold = 5000
	GameCraft.add_material(d, "oak", 20)   # a mine costs timber
	app.show_sandbox()
	await _frames(3)
	var scr: Control = app.current
	scr.set_process(false)
	d.world_seconds = 0.0
	d.clock_carry = 0.0
	var hill := GameWorldGen.NOWHERE
	var home := GameTravel.anchor_tile("hearthmere")
	for r in range(30, 600, 3):   # the nearest hill to Hearthmere that takes a mine, looked for outward
		for k in 96:
			var p := home + Vector2i(Vector2.from_angle(TAU * float(k) / 96.0) * float(r))
			if GameWorldGen.is_nowhere(hill) and GameWorldGen.in_world(p.x, p.y) and str(GameWorldGen.tile(d, p.x, p.y)["biome"]) in ["hills", "mountains"] and GameDelve.why_not_open(d, p.x, p.y) == "":
				hill = p
	scr.sb.creatures.clear()
	scr.sb.companions = []
	scr.sb.heir = hill
	scr.sb.refresh()
	scr._dig()
	scr._dig()
	for i in levels:
		scr._climb(1)
		scr._climb(1)
	var at: Vector2i = scr.sb.heir
	for i in 6:   # a tunnel east, then south
		scr.facing_dir = Vector2i(1, 0) if i < 4 else Vector2i(0, 1)
		scr._dig()
		scr.sb.heir = at + scr.facing_dir
		at = scr.sb.heir
	if kept:
		scr.sb.step(16)   # they come along the tunnel
	scr.zoom = 1.8
	scr._warm_figures()
	scr.cam = Vector2.ZERO
	scr._process(0.0)
	scr._refresh_panes()   # (they follow a timer, stopped here)
	scr.queue_redraw()
	await _frames(2)
	scr.overlay.queue_redraw()
	await _frames(2)


## A house of eight rooms on the homestead plot, a room of each kind that is used by hand (GameRooms), with no roof over them.
func _build_rooms() -> void:
	var base := GameBuild.base()
	var ox := int(base["x"]) - 9
	var oz := int(base["z"]) - 5
	var s := GameBuild.SURFACE
	for x in 17:
		for z in 9:
			d.built[GameBuild.key(ox + x, s, oz + z)] = "wall" if x % 4 == 0 or z % 4 == 0 else "floor"
	var furnish := [["hearth", "table"], ["bookshelf", "bookshelf", "table"], ["dummy", "dummy"], ["anvil", "hearth"], ["altar"], ["cabinet", "bed"], ["strongbox"], ["table", "table"]]
	for m in {"meat": 6, "herb": 4, "wheat": 1}:
		GameCraft.add_material(d, m, {"meat": 6, "herb": 4, "wheat": 1}[m])
	for i in furnish.size():
		var rx := ox + (i % 4) * 4
		var rz := oz + (i / 4) * 4
		for k in furnish[i].size():
			d.built[GameBuild.key(rx + 1 + k + (1 if furnish[i].size() == 1 else 0), s, rz + 1)] = furnish[i][k]
		d.built[GameBuild.key(rx + 2, s, oz + 4 if i < 4 else oz + 8)] = "door"


## A family house on the homestead plot: walls round floor, two doors, a bed, an anvil and hearth, a trough, stairs, a road to the door, and an upper floor and roof.
func _build_house() -> void:
	var base := GameBuild.base()
	var ox := int(base["x"]) - 5
	var oz := int(base["z"]) - 4
	var s := GameBuild.SURFACE
	for x in 9:
		for z in 6:
			var edge := x == 0 or x == 8 or z == 0 or z == 5 or x == 4
			d.built[GameBuild.key(ox + x, s, oz + z)] = "wall" if edge else "floor"
			d.built[GameBuild.key(ox + x, s - 1, oz + z)] = "wall" if (x == 0 or x == 8 or z == 0 or z == 5) else "floor"
			d.built[GameBuild.key(ox + x, s - 2, oz + z)] = "roof"
	d.built[GameBuild.key(ox + 2, s, oz + 5)] = "door"
	d.built[GameBuild.key(ox + 4, s, oz + 2)] = "door"
	d.built[GameBuild.key(ox + 1, s, oz + 1)] = "bed"
	d.built[GameBuild.key(ox + 6, s, oz + 1)] = "anvil"
	d.built[GameBuild.key(ox + 7, s, oz + 1)] = "hearth"
	d.built[GameBuild.key(ox + 2, s, oz + 3)] = "stairs"
	d.built[GameBuild.key(ox + 6, s, oz + 3)] = "trough"
	for z in range(6, 10):
		d.built[GameBuild.key(ox + 2, s, oz + z)] = "road"
