## Batch C2 (roadmap items 120-124): a boat and the islands, the deep hold, weather disasters, the house's roads and bridges, and its
## chart. Each starts from a choice on the Frontier panel (the disasters once the saga has begun), rolls on keyed dice, saves only when
## set and loads clean; a house with none of it plays exactly as before, and the autopilot meets none of it.
## Run: godot --headless --path . -s res://tests/test_game_frontier.gd
extends SceneTree

const FrontierPanel := preload("res://ui/play/frontier_panel.gd")

var checks := 0
var fails := 0


func ok(cond: bool, what: String) -> void:
	checks += 1
	if not cond:
		fails += 1
		print("FAIL: ", what)


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	GameData.load_all()
	GameDynasty.save_path = "user://test_frontier.json"
	ok(GameFrontier.validate().is_empty(), "the data validates: %s" % str(GameFrontier.validate()))
	test_untouched_numbers()
	test_boat()
	test_islands()
	test_hold()
	test_disasters()
	test_roads()
	test_chart()
	test_save()
	test_autopilot()
	await test_panel()
	print("frontier tests: %d checks, %d failures" % [checks, fails])
	quit(1 if fails > 0 else 0)


func _house(seed_value: int = 71) -> GameDynasty:
	var d := GameDynasty.new_game(seed_value, "Wren", "warrior", "faetouched", "human")
	d.pending_event = {}
	d.heir.gold = 5000
	d.world.weather_id = "clear"
	return d


func _clear(d: GameDynasty) -> void:
	d.world.weather_id = "clear"
	d.pending_event = {}


func test_untouched_numbers() -> void:
	var d := _house()
	ok(GameFrontier.mult(d, "price_mult") == 1.0 and GameFrontier.mult(d, "work_gold_mult") == 1.0, "no frontier: the multipliers are exactly 1")
	ok(GameFrontier.travel_years(d, "hearthmere", "greenvale", 0.25) == 0.25, "and a road takes exactly its years")
	var e := _house()
	var y0 := e.world.year
	var want := 0.25 * float(e.world.weather().get("travel", 1.0))
	var a := e.travel("greenvale")
	ok(e.world.year - y0 == want, "travel still passes exactly its years")
	ok(not e.saga.has("frontier"), "and leaves no frontier behind (%d lines)" % a.size())


func test_boat() -> void:
	var d := _house(72)
	ok(GameFrontier.boat_error(d) != "", "no boat away from a shipwright")
	ok(not GameFrontier.sail(d, "stormcoast")["ok"], "no sailing without a boat")
	d.world.visit("brinehaven")
	var gold := d.heir.gold
	ok(GameFrontier.buy_boat(d)["ok"] and GameFrontier.has_boat(d) and d.heir.gold == gold - GameFrontier.boat_price(d), "a boat is bought at Brinehaven")
	ok(GameFrontier.boat_error(d) != "", "and only once")
	_clear(d)
	var y := d.world.year
	var r := GameFrontier.sail(d, "stormcoast")
	ok(r["ok"] and d.world.location == "stormcoast", "the boat sails to the Stormcoast")
	ok(is_equal_approx(d.world.year - y, 0.125), "in half the road's time (%f)" % (d.world.year - y))
	_clear(d)
	ok(GameFrontier.sail(d, "sunken_temple")["ok"] and d.world.location == "sunken_temple", "and on along the coast where no road runs")
	_clear(d)
	d.world.visit("hearthmere")
	ok(GameFrontier.sail_error(d, "brinehaven") != "", "but not from inland")


func test_islands() -> void:
	var d := _house(73)
	d.world.visit("brinehaven")
	ok(GameFrontier.voyage_error(d, "gullrock") != "", "no voyage without a boat")
	GameFrontier.buy_boat(d)
	ok(GameFrontier.catch(d, "gullrock", 0) == GameFrontier.catch(d, "gullrock", 0) and GameFrontier.catch(d, "gullrock", 0).size() == 3, "a catch is keyed: three casts, the same each time")
	var y := d.world.year
	var gold := d.heir.gold
	var r := GameFrontier.voyage(d, "gullrock")
	ok(r["ok"] and d.world.location == "brinehaven" and d.world.year > y, "a voyage out to Gullrock and back takes time and ends at the harbour")
	ok(GameCraft.have(d, "fish") == int(r["fish"]) and int(r["fish"]) > 0 and d.heir.gold > gold, "the fishing ground fills the stores and the purse")
	ok(GameCraft.have(d, "amber") == 3 and GameFrontier.isle_visits(d, "gullrock") == 1, "the first visit finds the drowned purse")
	_clear(d)
	GameFrontier.voyage(d, "gullrock")
	ok(GameCraft.have(d, "amber") == 3 and GameFrontier.isle_visits(d, "gullrock") == 2, "only once")
	ok(GameWorld.place("gullrock").is_empty(), "the island is no place on the road map")
	var seen := {}
	for n in 60:
		for f in GameFrontier.catch(d, "drowned_crown", n):
			seen[str(f["rarity"])] = true
	ok(seen.has("common") and seen.has("rare"), "the rarity table gives common and rare fish (%s)" % str(seen.keys()))


func test_hold() -> void:
	var d := _house(74)
	ok(GameFrontier.seek_error(d) != "" and not GameFrontier.seek_hold(d)["ok"], "the hold is hidden until the house digs deep")
	d.mine = {"world": {"dug": {"3,4": [[0, int(GameFrontier.data()["hold"]["open_depth"])]]}}}
	ok(GameFrontier.deepest(d) == int(GameFrontier.data()["hold"]["open_depth"]), "the deepest dig is read from the mine")
	ok(GameFrontier.seek_hold(d)["ok"] and GameFrontier.hold_open(d), "then the dwarves open their gates")
	var e := _house(75)
	e.mine = {"world": {"dug": {"0,0": [[0, 2]]}, "gateways": [{"region": "0,0", "at": [0, 2, 0]}]}}
	ok(GameFrontier.seek_error(e) == "", "a deep gateway opens it too")
	ok(GameFrontier.trade_error(d) != "", "no trade away from the hold's doors")
	d.world.visit("ironford")
	var gold := d.heir.gold
	var r := GameFrontier.buy_ware(d, 2)
	ok(r["ok"] and GameCraft.have(d, "mithril") == 1 and d.heir.gold < gold, "mithril is bought into the stores")
	ok(GameFrontier.standing(d) == int(GameFrontier.data()["hold"]["per_buy"]), "and the standing rises")
	GameCraft.add_material(d, "fish", 12)
	gold = d.heir.gold
	ok(GameFrontier.sell_goods(d, "fish")["ok"] and GameCraft.have(d, "fish") == 7 and d.heir.gold > gold, "fish are sold by the lot")
	ok(not GameFrontier.sell_goods(d, "honey")["ok"], "not what the stores lack")
	var plain := GameFrontier.ware_price(d, 2)
	var h: Dictionary = d.saga["frontier"]["hold"]
	h["standing"] = 50
	ok(GameFrontier.ware_price(d, 2) < plain and str(GameFrontier.tier(d)["name"]) == "Friend of the Hold", "a friend of the hold pays less")


func test_disasters() -> void:
	var d := _house(76)
	var none: Array = []
	GameFrontier.data()["disasters"]["chance"] = 1.0
	GameFrontier.on_years(d, 3.0, none)
	ok(none.is_empty() and d.saga.is_empty(), "no disaster before the saga has begun")
	d.saga["formation"] = "pincer"   # the saga has begun
	for i in 6:
		d.built["%d,-1,0" % i] = "wall"
	GameCraft.add_material(d, "wheat", 10)
	var y := int(d.world.year)
	var lines := GameFrontier.strike(d, "hearthmere", "wildfire", y)
	ok(d.damage.size() == 4, "a wildfire at home damages four built pieces (%d)" % d.damage.size())
	ok(GameCraft.have(d, "wheat") < 10, "and spoils the stores")
	ok(lines.size() == 2, "and says so")
	d.world.visit("hearthmere")
	ok(GameFrontier.mult(d, "price_mult") > 1.0 and GameSaga.mult(d, "price_mult") > 1.0, "prices rise in the town struck")
	d.world.visit("kingshold")
	ok(GameFrontier.mult(d, "price_mult") == 1.0, "and nowhere else")
	d.world.visit("hearthmere")
	var high := GameFrontier.strike_price(d, "hearthmere")
	ok(GameFrontier.build_defence(d, "firebreak")["ok"] and "firebreak" in GameFrontier.defences(d, "hearthmere"), "a firebreak is paid for")
	ok(GameFrontier.strike_price(d, "hearthmere") < high, "and eases the prices")
	d.damage = {}
	GameFrontier.strike(d, "hearthmere", "wildfire", y + 1)
	ok(d.damage.size() == 1, "the next wildfire damages one piece, not four (%d)" % d.damage.size())
	ok(GameFrontier.defence_error(d, "firebreak") != "", "a defence is built once")
	ok(GameFrontier.defence_error(d, "levee") != "" or GameCraft.have(d, "stone") >= 15, "a levee needs stone")
	var msgs: Array = []
	GameFrontier.on_years(d, 1.0, msgs)
	ok(not msgs.is_empty() and not GameFrontier.strikes(d).is_empty(), "each year on keyed dice a disaster may strike")
	d.world.year += 5.0
	GameFrontier.data()["disasters"]["chance"] = 0.0
	GameFrontier.on_years(d, 1.0, [])
	ok(GameFrontier.strikes(d).is_empty(), "and in time it passes")
	GameFrontier._cache = {}


func test_roads() -> void:
	var d := _house(77)
	ok(GameFrontier.fund_error(d, "hearthmere", "ironford") != "", "a road needs stone and timber")
	GameCraft.add_material(d, "stone", 50)
	GameCraft.add_material(d, "oak", 50)
	ok(GameFrontier.fund_error(d, "ironford", "kingshold") != "", "and is funded from one of its towns")
	var gold := d.heir.gold
	ok(GameFrontier.fund_road(d, "hearthmere", "ironford")["ok"] and d.heir.gold < gold and GameCraft.have(d, "stone") == 30, "the road to Ironford is funded")
	ok(not GameFrontier.road_built(d, "hearthmere", "ironford") and GameFrontier.ride_error(d, "ironford") != "", "it takes years to build")
	var msgs: Array = []
	d.world.year += 2.0
	GameFrontier.on_years(d, 2.0, msgs)
	ok(GameFrontier.road_built(d, "ironford", "hearthmere") and msgs.any(func(m): return "finished" in str(m)), "then it is finished, and told")
	ok(GameFrontier.mult(d, "work_gold_mult") > 1.0, "work in a town on the house's road pays more")
	d.world.visit("kingshold")
	ok(GameFrontier.mult(d, "work_gold_mult") == 1.0, "not elsewhere")
	d.world.visit("hearthmere")
	_clear(d)
	var y := d.world.year
	ok(GameFrontier.ride(d, "ironford")["ok"] and d.world.location == "ironford" and is_equal_approx(d.world.year - y, 0.5), "the house rides its road to Ironford in half a year (the old way, by Greenvale, is three seasons)")
	_clear(d)
	GameCraft.add_material(d, "stone", 50)
	GameCraft.add_material(d, "oak", 50)
	GameFrontier.fund_road(d, "ironford", "kingshold")
	d.saga["frontier"]["roads"][GameFrontier.road_key("ironford", "kingshold")] = d.world.year
	ok(is_equal_approx(GameFrontier.travel_years(d, "ironford", "kingshold", 0.75), 0.5), "a direct road link the house built is walked at the road's pace")
	y = d.world.year
	d.travel("kingshold")
	ok(is_equal_approx(d.world.year - y, 0.5), "GameDynasty.travel asks it (%f)" % (d.world.year - y))


func test_chart() -> void:
	var d := _house(78)
	ok(GameFrontier.chart_error(d, "kingshold") != "", "a place never walked cannot be charted")
	ok(GameFrontier.chart_place(d, "hearthmere")["ok"] and "hearthmere" in GameFrontier.chart(d), "home is charted")
	ok(GameFrontier.chart_error(d, "hearthmere") != "", "once")
	d.world.visit("greenvale")
	d.world.visit("hearthmere")
	GameFrontier.chart_place(d, "greenvale")
	ok(is_equal_approx(GameFrontier.travel_years(d, "hearthmere", "greenvale", 0.25), 0.225), "a charted road is a little quicker")
	ok(GameFrontier.travel_years(d, "hearthmere", "whisperwood", 0.5) == 0.5, "an uncharted one is not")
	ok(GameFrontier.sell_chart_error(d) != "", "only a cartographer buys it")
	d.world.visit("brinehaven")
	ok(GameFrontier.sell_chart_error(d) != "", "and only a chart of three places or more")
	GameFrontier.chart_place(d, "brinehaven")
	var gold := d.heir.gold
	ok(GameFrontier.sell_chart(d)["ok"] and d.heir.gold == gold + GameFrontier.chart_value(d), "the chart is sold at Brinehaven")
	ok(not GameFrontier.sell_chart(d)["ok"], "once")
	d._die("old age")
	d.choose_heir(0)
	ok(GameFrontier.chart(d).size() == 3 and GameFrontier.chart_sold(d), "the next heir keeps the chart")
	ok(GameFrontier.chart_note("mirefen") != GameFrontier.data()["chart"]["note_default"], "places carry notes")


func test_save() -> void:
	var d := _house(79)
	ok(not d.to_dict().has("saga"), "a house with none saves no saga")
	d.world.visit("brinehaven")
	GameFrontier.buy_boat(d)
	GameFrontier.chart_place(d, "hearthmere")
	d.saga["frontier"]["isles"] = {"gullrock": 2}
	d.saga["frontier"]["hold"] = {"standing": 33}
	d.saga["frontier"]["strikes"] = {"ironford": {"kind": "flood", "until": 4.0}}
	d.saga["frontier"]["defences"] = {"hearthmere": ["levee"]}
	d.saga["frontier"]["roads"] = {"hearthmere|ironford": 3.0}
	d.saga["frontier"]["chart_sold"] = true
	var back := GameDynasty.from_dict(JSON.parse_string(JSON.stringify(d.to_dict())))
	ok(back.saga.get("frontier") == d.saga["frontier"], "the frontier is kept whole: %s" % str(back.saga.get("frontier")))
	var bad := d.to_dict()
	bad["saga"] = {"frontier": {"boat": "yes", "isles": {"atlantis": 3, "gullrock": "x"}, "hold": 5, "strikes": {"nowhere": {"kind": "flood", "until": 3}, "ironford": {"kind": "meteor", "until": 3}},
		"defences": {"hearthmere": ["moat", 4]}, "roads": {"ironford|hearthmere": 2.0, "a|b": 1}, "chart": ["atlantis", 7], "chart_sold": "true"}}
	ok(GameDynasty.from_dict(bad).saga.is_empty(), "damaged entries are dropped")
	bad["saga"] = {"frontier": "boat"}
	ok(GameDynasty.from_dict(bad).saga.is_empty(), "a damaged frontier is dropped")
	var old := d.to_dict()
	old.erase("saga")
	var o := GameDynasty.from_dict(old)
	ok(o.saga.is_empty() and not GameFrontier.has_boat(o) and GameFrontier.chart(o).is_empty(), "an old save without the frontier loads")


func test_autopilot() -> void:
	var d := GameDynasty.new_game(3, "Bot", "warrior", "faetouched", "human")
	d.pending_event = {}
	var bot := GameBot.new()
	var guard := 0
	while d.gen < 3 and guard < 3000:
		guard += 1
		bot.step(d)
	ok(d.saga.is_empty(), "the autopilot meets none of it")


func test_panel() -> void:
	var host := Control.new()
	root.add_child(host)
	var d := _house(80)
	d.world.visit("brinehaven")
	var changed := [0]
	var p: Control = FrontierPanel.new()
	p.dynasty = d
	p.on_change = func(): changed[0] += 1
	host.add_child(p)
	await process_frame
	ok(p.find_child("FrontierScroll", true, false) is ScrollContainer and p.find_child("SeekHold", true, false) != null, "the Frontier draws")
	ok((p.find_child("SeekHold", true, false) as Button).disabled, "a closed way is disabled, with its reason")
	(p.find_child("BuyBoat", true, false) as Button).pressed.emit()
	await process_frame
	ok(GameFrontier.has_boat(d) and changed[0] == 1, "a boat is bought from it")
	ok(p.find_child("Isle_gullrock", true, false) != null and p.find_child("Sail_stormcoast", true, false) != null, "and the sea opens")
	(p.find_child("ChartHere", true, false) as Button).pressed.emit()
	await process_frame
	ok("brinehaven" in GameFrontier.chart(d), "a place is charted from it")
	(p.find_child("Isle_gullrock", true, false) as Button).pressed.emit()
	await process_frame
	ok(GameFrontier.isle_visits(d, "gullrock") == 1, "and a voyage made")
	host.queue_free()
	await process_frame
