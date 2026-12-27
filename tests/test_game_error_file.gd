## The error file (GameErrorFile): an error the game logs is appended to user://crash_errors.txt the moment it happens, with
## its time, kind and place; a session start is marked; the file is cut to its last half once it passes max_bytes and never
## grows past it; a start puts the last run's lines aside, in place of the one before it; and clear() removes both. Nothing is sent.
## Run: godot --headless --path . -s res://tests/test_game_error_file.gd
extends SceneTree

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
	GameErrorFile.clear()
	test_writes()
	test_trim()
	test_runs()
	test_clear()
	GameErrorFile.max_bytes = 200000
	GameErrorFile.clear()
	print("error file tests: %d checks, %d failures" % [checks, fails])
	quit(1 if fails > 0 else 0)


func test_writes() -> void:
	GameErrorFile.install()
	ok(GameErrorFile.installed(), "the error file is installed")
	ok(GameErrorFile.text().begins_with("--- session start"), "a session start is marked at install")
	push_error("error file test one")
	var t := GameErrorFile.text()
	ok(t.find("error file test one") >= 0, "an error is written to the file as it happens")
	var error_line := ""
	for l in t.split("\n", false):
		if l.find("error file test one") >= 0:
			error_line = l
	ok(error_line.substr(0, 4).is_valid_int(), "the error line starts with the year, so it has a time")
	ok(error_line.find("ERROR:") >= 0, "the error line says it is an error")


func test_trim() -> void:
	GameErrorFile.clear()
	GameErrorFile.max_bytes = 2000
	for i in 60:
		push_error("trim test %d" % i)
	var size := GameErrorFile.text().length()
	ok(size <= 2000, "the file never grows past max_bytes (%d)" % size)
	var t := GameErrorFile.text()
	ok(t.find("trim test 59 (") >= 0, "the newest error is kept after a cut")
	ok(t.find("trim test 0 (") < 0, "the oldest errors are the ones cut")
	var first := t.split("\n", false)[0]
	ok(first.substr(0, 4).is_valid_int() or first.begins_with("GDScript") or first.begins_with(" ") or first.begins_with("--- "), "the cut starts at a whole line")


func _write(path: String, text: String) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(text)
	f.close()


## Each start begins a new file, so an old crash is never taken for the last run's.
func test_runs() -> void:
	GameErrorFile.clear()
	ok(GameErrorFile.this_run().is_empty() and GameErrorFile.last_run().is_empty(), "with no file no run has lines")
	_write(GameErrorFile.PATH, "--- session start A\nA ERROR: the bridge fell\n   at line 3\n")
	ok(GameErrorFile.this_run() == ["--- session start A", "A ERROR: the bridge fell", "   at line 3"], "a run's lines, its start first: %s" % str(GameErrorFile.this_run()))
	GameErrorFile.rotate()
	ok(GameErrorFile.last_run().size() == 3 and GameErrorFile.this_run().is_empty(), "the next start puts them aside as the last run's")
	_write(GameErrorFile.PATH, "--- session start B\n")
	ok(GameErrorFile.this_run().is_empty(), "a run that wrote only its start has no lines")
	GameErrorFile.rotate()
	ok(GameErrorFile.last_run().is_empty(), "and the start after that one has forgotten the bridge")
	_write(GameErrorFile.PATH, "--- session start A\nA ERROR: old\n--- session start B\nB ERROR: new\n")
	GameErrorFile.rotate()
	ok(GameErrorFile.last_run() == ["--- session start B", "B ERROR: new"], "of a file from before (every run in one) only the newest run counts")
	GameErrorFile.rotate()
	ok(GameErrorFile.last_run().is_empty(), "a run that left no file leaves nothing for the next")
	_write(GameErrorFile.LAST_PATH, "x")


func test_clear() -> void:
	GameErrorFile.clear()
	ok(not FileAccess.file_exists(GameErrorFile.PATH), "clear() removes the file")
	ok(not FileAccess.file_exists(GameErrorFile.LAST_PATH), "and the last run's")
	ok(GameErrorFile.text() == "", "an empty file reads as nothing")
