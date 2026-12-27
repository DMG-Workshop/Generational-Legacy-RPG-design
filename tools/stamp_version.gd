## Stamps the version of a build into project.godot and export_presets.cfg, before anything is exported. The workflows run it on their
## own copy of the project and commit nothing; run by hand it changes your files (`git checkout project.godot export_presets.cfg` undoes it).
##   godot --headless --path . -s res://tools/stamp_version.gd -- event=release tag=v0.2.0 run=57 commit=351ab1dd... [env=FILE] [channel=dev]
## A release (event=release) is its tag without the v; any other build is project.godot's version with `channel` (dev) after it. Then
## comes the run's number: 0.2.0+57, 0.1.0-dev+57. Windows and Apple take plain numbers only, so the exe is 0.2.0.57 and the Mac app
## 0.2.0, build 57. With env=, the lines VERSION_NAME, VERSION_CODE, VERSION_SHOWN (as the game shows it) and VERSION_FILE (the
## exe's) are added to FILE, which is how a workflow's later steps get them. It exits 1, saying why, on a tag that is not a version, a
## missing number or commit, or a file with nowhere to put them. tests/test_game_version.gd checks the parts.
extends SceneTree

const PROJECT := "res://project.godot"
const PRESETS := "res://export_presets.cfg"


func _init() -> void:
	var args := {}
	for a in OS.get_cmdline_user_args():
		args[a.get_slice("=", 0)] = a.substr(a.find("=") + 1)
	var why := _stamp(args)
	if why != "":
		print("::error::" + why)
	quit(1 if why != "" else 0)


func _stamp(args: Dictionary) -> String:
	var project := FileAccess.get_file_as_string(PROJECT)
	var p := plan(str(args.get("event", "")), str(args.get("tag", "")), str(args.get("run", "")), str(args.get("commit", "")), base_of(project), str(args.get("channel", "dev")))
	if p["error"] != "":
		return p["error"]
	var files := {PROJECT: stamp_project(project, p), PRESETS: stamp_presets(FileAccess.get_file_as_string(PRESETS), p)}
	for path in files:   # both are looked at before either is written
		if files[path]["error"] != "":
			return files[path]["error"]
	for path in files:
		var f := FileAccess.open(path, FileAccess.WRITE)
		if f == null:
			return "%s cannot be written." % path
		f.store_string(files[path]["text"])
		f.close()
	if str(args.get("env", "")) != "":
		var out := FileAccess.open(args["env"], FileAccess.READ_WRITE if FileAccess.file_exists(args["env"]) else FileAccess.WRITE)
		if out == null:
			return "%s cannot be written." % args["env"]
		out.seek_end()
		out.store_string("\n".join(env_lines(p)) + "\n")
		out.close()
	print("Stamped: %s." % ", ".join(env_lines(p)))
	return ""


## The X.Y.Z project.godot starts from ("" when it has none), whatever an earlier stamp put after it.
static func base_of(project: String) -> String:
	var m := RegEx.create_from_string("(?m)^config/version=\"(\\d+\\.\\d+\\.\\d+)").search(project)
	return m.get_string(1) if m != null else ""


## What to stamp: {error, name, plain, run, commit}.
static func plan(event: String, tag: String, run: String, commit: String, base: String, channel: String = "dev") -> Dictionary:
	var out := {"error": "", "name": "", "plain": "", "run": run, "commit": commit.substr(0, 7).to_lower()}
	var name := ""
	if event == "release":
		if not _is(tag, "v\\d+\\.\\d+\\.\\d+([-.][0-9A-Za-z.]+)?"):
			out["error"] = "The release tag must look like v1.2.3 (got '%s')." % tag.c_escape()
			return out
		name = tag.substr(1)
	elif base == "":
		out["error"] = "project.godot has no config/version like 1.2.3 to start from."
		return out
	elif not _is(channel, "[a-z]+"):
		out["error"] = "The channel must be a word such as dev (got '%s')." % channel.c_escape()
		return out
	else:
		name = "%s-%s" % [base, channel]
	if not _is(run, "[1-9]\\d{0,8}"):
		out["error"] = "The run's number is missing (got '%s')." % run.c_escape()
		return out
	if not _is(commit, "[0-9a-fA-F]{7,40}"):
		out["error"] = "The commit is missing (got '%s')." % commit.c_escape()
		return out
	out["name"] = "%s+%s" % [name, run]
	out["plain"] = RegEx.create_from_string("^\\d+\\.\\d+\\.\\d+").search(name).get_string()
	return out


static func _is(text: String, pattern: String) -> bool:
	return RegEx.create_from_string("\\A(?:%s)\\z" % pattern).search(text) != null


## A Windows file version: four numbers, none over 65535.
static func file_version(p: Dictionary) -> String:
	return "%s.%d" % [p["plain"], mini(int(p["run"]), 65535)]


static func env_lines(p: Dictionary) -> Array:
	return ["VERSION_NAME=" + p["name"], "VERSION_CODE=" + p["run"], "VERSION_SHOWN=" + GameVersion.words(p["name"], p["commit"], false), "VERSION_FILE=" + file_version(p)]


## project.godot with the version and the commit in it: {error, text}.
static func stamp_project(text: String, p: Dictionary) -> Dictionary:
	var out: Array = []
	var found := false
	for line in text.split("\n"):
		if line.begins_with("config/commit="):
			continue
		if line.begins_with("config/version="):
			found = true
			out.append("config/version=\"%s\"" % p["name"])
			out.append("config/commit=\"%s\"" % p["commit"])
		else:
			out.append(line)
	return {"error": "" if found else "project.godot has no config/version line.", "text": "\n".join(PackedStringArray(out))}


## export_presets.cfg with every platform's own way of saying it: {error, text}. Only the version lines change.
static func stamp_presets(text: String, p: Dictionary) -> Dictionary:
	var values := {
		"version/code": p["run"], "version/name": "\"%s\"" % p["name"],   # Android: the code only ever goes up, so a newer build installs over an older
		"application/short_version": "\"%s\"" % p["plain"], "application/version": "\"%s\"" % p["run"],   # macOS and iOS
		"application/file_version": "\"%s\"" % file_version(p), "application/product_version": "\"%s\"" % file_version(p),   # Windows
	}
	var missing := values.duplicate()
	var out: Array = []
	for line in text.split("\n"):
		var key := line.get_slice("=", 0)
		if values.has(key):
			missing.erase(key)
			line = "%s=%s" % [key, values[key]]
		out.append(line)
	return {"error": "" if missing.is_empty() else "export_presets.cfg has no line for %s." % ", ".join(PackedStringArray(missing.keys())), "text": "\n".join(PackedStringArray(out))}
