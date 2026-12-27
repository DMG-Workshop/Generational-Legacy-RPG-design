## One version for every build (GameVersion, tools/stamp_version.gd): what a release, another build, a run from source and a program
## exported by hand call themselves; that the stamp puts it in project.godot and in every preset's own lines and touches nothing else; that
## a bad tag, number or commit stops the build; that About, a report and the error file say it; and that the workflows stamp before they build.
## Run: godot --headless --path . -s res://tests/test_game_version.gd
extends SceneTree

const Stamp := preload("res://tools/stamp_version.gd")
const AboutPanel := preload("res://ui/play/about_panel.gd")
const COMMIT := "351ab1dd3aab5fbf0bd0b6a7b1b5f5b0a9f0c1d2"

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
	test_words()
	test_plan()
	test_stamp()
	test_base()
	test_workflows()
	await test_shown()
	print("version tests: %d checks, %d failures" % [checks, fails])
	quit(1 if fails > 0 else 0)


func test_words() -> void:
	ok(GameVersion.words("0.2.0+57", "351ab1d", false) == "0.2.0+57 (351ab1d)", "a stamped build says its number and commit: %s" % GameVersion.words("0.2.0+57", "351ab1d", false))
	ok(GameVersion.words("0.2.0+57", "351ab1d", true) == "0.2.0+57 (351ab1d)", "however it is run")
	ok(GameVersion.words("0.1.0", "", true).contains("source") and not GameVersion.words("0.1.0", "", false).contains("source"), "a run from source says so, and a program exported by hand does not")
	ok(GameVersion.words("0.1.0", "", false) != "0.1.0", "but says it is nobody's numbered build")
	ok(GameVersion.commit() != "" or GameVersion.text() == GameVersion.words(GameVersion.number(), "", true), "this run is from source: %s" % GameVersion.text())


func test_plan() -> void:
	var r := Stamp.plan("release", "v0.2.0", "57", COMMIT, "0.1.0")
	ok(r["error"] == "" and r["name"] == "0.2.0+57" and r["plain"] == "0.2.0" and r["commit"] == "351ab1d", "a release is its tag and the run's number: %s" % str(r))
	ok(Stamp.plan("release", "v1.2.3-rc.1", "58", COMMIT, "0.1.0")["name"] == "1.2.3-rc.1+58" and Stamp.plan("release", "v1.2.3-rc.1", "58", COMMIT, "0.1.0")["plain"] == "1.2.3", "a suffix stays in the name and out of the plain numbers")
	var d := Stamp.plan("workflow_dispatch", "", "59", COMMIT, "0.1.0")
	ok(d["name"] == "0.1.0-dev+59" and d["plain"] == "0.1.0", "another build is the project's version, dev and the run's number: %s" % str(d))
	ok(Stamp.plan("schedule", "", "4", COMMIT, "0.1.0", "weekly")["name"] == "0.1.0-weekly+4", "and the weekly one says weekly")
	ok(Stamp.plan("workflow_dispatch", "", "60", COMMIT, "0.1.0")["name"] != d["name"], "two runs never share a version")
	for tag in ["", "0.2.0", "v0.2", "v1.2.3 beta", "v1.2.3\nX=1", "latest", "v1.2.3\n"]:
		ok(Stamp.plan("release", tag, "57", COMMIT, "0.1.0")["error"].contains("v1.2.3"), "the tag '%s' stops the build" % tag.c_escape())
	for bad in [["", COMMIT, "0.1.0", "dev"], ["x", COMMIT, "0.1.0", "dev"], ["0", COMMIT, "0.1.0", "dev"], ["5", "", "0.1.0", "dev"], ["5", "main", "0.1.0", "dev"], ["5", COMMIT, "", "dev"], ["5", COMMIT, "0.1.0", "a b"]]:
		ok(Stamp.plan("push", "", bad[0], bad[1], bad[2], bad[3])["error"] != "", "and so does a build with %s" % str(bad))
	ok(Stamp.file_version({"plain": "0.2.0", "run": "57"}) == "0.2.0.57" and Stamp.file_version({"plain": "0.2.0", "run": "70000"}) == "0.2.0.65535", "a Windows file version is four numbers Windows can hold")
	ok(Stamp.env_lines(r) == ["VERSION_NAME=0.2.0+57", "VERSION_CODE=57", "VERSION_SHOWN=0.2.0+57 (351ab1d)", "VERSION_FILE=0.2.0.57"], "the workflow's later steps get it: %s" % str(Stamp.env_lines(r)))


func _changed(a: String, b: String) -> Array:
	var x := Array(a.split("\n"))
	var y := Array(b.split("\n"))
	return y.filter(func(l): return not x.has(l))


func test_stamp() -> void:
	var p := Stamp.plan("release", "v0.2.0", "57", COMMIT, "0.1.0")
	var project := FileAccess.get_file_as_string("res://project.godot")
	var once: Dictionary = Stamp.stamp_project(project, p)
	ok(once["error"] == "" and _changed(project, once["text"]) == ["config/version=\"0.2.0+57\"", "config/commit=\"351ab1d\""], "project.godot gets the version and the commit and nothing else: %s" % str(_changed(project, once["text"])))
	var cf := ConfigFile.new()
	ok(cf.parse(once["text"]) == OK and cf.get_value("application", "config/version") == "0.2.0+57" and cf.get_value("application", "config/commit") == "351ab1d", "in the section the game reads them from")
	ok(Stamp.stamp_project(once["text"], p)["text"] == once["text"] and Stamp.base_of(once["text"]) == "0.2.0", "stamping again is the same")
	var presets := FileAccess.get_file_as_string("res://export_presets.cfg")
	var done: Dictionary = Stamp.stamp_presets(presets, p)
	ok(done["error"] == "", "the presets take it: %s" % done["error"])
	cf = ConfigFile.new()
	ok(cf.parse(done["text"]) == OK, "and still parse")
	var want := {
		"Android": {"version/code": 57, "version/name": "0.2.0+57"},
		"Windows": {"application/file_version": "0.2.0.57", "application/product_version": "0.2.0.57"},
		"macOS": {"application/short_version": "0.2.0", "application/version": "57"},
		"iOS": {"application/short_version": "0.2.0", "application/version": "57"},
	}
	for sec in cf.get_sections():
		if sec.ends_with(".options"):
			continue
		for platform in want:
			if str(cf.get_value(sec, "platform")).begins_with(platform):
				for k in want[platform]:
					ok(cf.get_value(sec + ".options", k) == want[platform][k], "%s: %s is %s" % [cf.get_value(sec, "name"), k, str(cf.get_value(sec + ".options", k))])
	for l in _changed(presets, done["text"]):
		ok(str(l).get_slice("=", 0) in ["version/code", "version/name", "application/short_version", "application/version", "application/file_version", "application/product_version"], "only version lines change: %s" % l)
	ok(done["text"].split("\n").size() == presets.split("\n").size(), "and no line is lost")
	ok(Stamp.stamp_presets("[preset.0]\nname=\"x\"", p)["error"] != "" and Stamp.stamp_project("[application]", p)["error"] != "", "a file with nowhere to put it stops the build")


## Built by hand, with no stamp, every platform still says the project's own version.
func test_base() -> void:
	var base := Stamp.base_of(FileAccess.get_file_as_string("res://project.godot"))
	ok(base != "", "the project has a base version")
	var cf := ConfigFile.new()
	cf.load("res://export_presets.cfg")
	for sec in cf.get_sections():
		for k in ["version/name", "application/short_version", "application/product_version"]:
			if sec.ends_with(".options") and cf.has_section_key(sec, k):
				ok(str(cf.get_value(sec, k)) == base, "%s %s is the project's %s: %s" % [sec, k, base, cf.get_value(sec, k)])


func test_workflows() -> void:
	for file in ["release.yml", "weekly.yml"]:
		var yml := FileAccess.get_file_as_string("res://.github/workflows/" + file)
		var at := yml.find("tools/stamp_version.gd --")
		ok(at > 0 and at < yml.find("--export-"), "%s stamps the version before its first export" % file)
		ok(not yml.contains("sed -i"), "%s has no second way of doing it" % file)


func test_shown() -> void:
	ok(GameReport.game_version() == GameVersion.text() and GameReport.build(null)["game"] == GameVersion.text(), "a report names the build")
	var longest := GameVersion.words("10.20.30-rc.10+999999999", "351ab1d", false)
	var r := GameReport.build(null)
	r["game"] = longest
	ok(GameReport.from_text(GameReport.to_text(r))["report"]["game"] == longest, "a long one is not cut when the report is read")
	var a := AboutPanel.new()
	root.add_child(a)
	await process_frame
	var labels: Array = a.find_children("*", "Label", true, false).map(func(l): return (l as Label).text)
	ok(labels.any(func(t): return str(t).contains(GameVersion.text())), "About shows it: %s" % str(labels.slice(0, 3)))
	a.queue_free()
	GameErrorFile.clear()
	GameErrorFile.install()
	ok(GameErrorFile.text().contains(GameVersion.text()), "and the error file says which build wrote it")
	GameErrorFile.clear()
