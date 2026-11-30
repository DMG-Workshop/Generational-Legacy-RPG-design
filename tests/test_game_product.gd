## The product's name, tagline and store text (core/game/game_product.gd, data/ui/product.json): one file feeds the title screen, the window
## title, the About panel and docs/STORE.md; the store pictures listed are the ones tools/screenshots.gd draws; the art files exist.
## Run: godot --headless --path . -s res://tests/test_game_product.gd
extends SceneTree

const GameApp := preload("res://ui/play/game_app.gd")
const Shots := preload("res://tools/screenshots.gd")
const MenuKit := preload("res://ui/play/menu_kit.gd")

var fails := 0
var checks := 0


func ok(cond: bool, what: String) -> void:
	checks += 1
	if not cond:
		fails += 1
		print("FAIL: ", what)


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	GameData.load_all()
	ok(GameProduct.validate().is_empty(), "the product data is sound: %s" % str(GameProduct.validate()))
	ok(GameProduct.game_name() != "" and GameProduct.tagline() != "", "a name and a tagline")
	ok(GameProduct.title() == GameProduct.game_name().to_upper(), "the title is the name in capitals")
	ok(GameProduct.window_title() == GameProduct.game_name(), "the window title is the name")
	ok(GameProduct.fill("{name} lives") == GameProduct.game_name() + " lives", "{name} is filled in")
	# Renaming is one data change: the same code with another name shows it everywhere.
	var keep: Dictionary = GameProduct._cache.duplicate(true)
	GameProduct._cache["name"] = "Testname"
	ok(GameProduct.title() == "TESTNAME" and GameProduct.window_title() == "Testname", "a renamed product is the new name")
	ok("Testname" in GameProduct.store_markdown().get_slice("\n", 0), "the store page follows the name")
	GameProduct._cache = keep
	# The screens read it.
	var app := GameApp.new()
	root.add_child(app)
	await process_frame
	await process_frame
	ok(root.title == GameProduct.window_title(), "the window title is set")
	app.show_title()
	await process_frame
	ok(app.current.title_label.text == GameProduct.title(), "the title screen shows the product's name")
	ok(MenuKit.data()["main"]["titles"]["menu"] == "{name}", "menus.json holds no second copy of the name")
	app.queue_free()
	# The store pictures listed are the ones the screenshot tool draws, and every one has a preview and a caption.
	var drawn := {}
	for s in Shots.STORE_SHOTS:
		drawn[s[0]] = true
	for s in GameProduct.screenshots():
		ok(drawn.has(s["id"]), "%s is drawn by tools/screenshots.gd mode=store" % s["id"])
	ok(GameProduct.screenshots().size() >= 5 and GameProduct.screenshots().size() <= 8, "four to eight store pictures")
	ok(str(GameProduct.store()["short"]).length() <= 80, "the short text fits")
	# Bad data is found.
	var bad: Dictionary = GameProduct._cache.duplicate(true)
	bad["full_name"] = "Something Else"
	bad["store"]["short"] = "x".repeat(81)
	var before := GameProduct._cache
	GameProduct._cache = bad
	ok(GameProduct.validate().size() >= 2, "a name that is not the project's and a long short text are caught")
	GameProduct._cache = before
	# The stored store page is the one the data makes.
	ok(FileAccess.get_file_as_string("res://docs/STORE.md") == GameProduct.store_markdown(), "docs/STORE.md is made from the data (run tools/store_page.gd)")
	print("product tests: %d checks, %d failures" % [checks, fails])
	quit(1 if fails > 0 else 0)
