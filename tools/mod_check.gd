## Checks mods before they are shared: the named mod folders are applied in the order given (and nothing else, so
## what is installed does not matter), each one's mod.json is read, and every check the game runs on its own data
## runs on the data as they patch it. Prints the problems, one per line, and exits 1 if there are any.
## Run: godot --headless --path . -s res://tools/mod_check.gd -- path/to/mod [path/to/another_mod ...]
## (a folder may be given as an absolute path or as one under the game's folder). docs/MODDING.md says how a mod is made.
extends SceneTree


func _init() -> void:
	var folders: Array = []
	for a in OS.get_cmdline_user_args():
		var p := str(a)
		if not p.is_absolute_path() and not p.begins_with("res://") and not p.begins_with("user://"):
			p = ProjectSettings.globalize_path("res://").path_join(p)
		folders.append(p)
	if folders.is_empty():
		print("Name one or more mod folders: -- path/to/mod")
		quit(1)
		return
	var found: Array = []
	for f in folders:
		var m := GameMods.read_mod(f)
		print("%s %s (%s)" % [m["name"], m["version"], f])
		for p in m["problems"]:
			found.append("%s: %s" % [m["name"], p])
	if found.is_empty():
		GameMods.only = folders
		GameMods.reset()
		found = GameMods.check()
	for p in found:
		print(p)
	print("%d problem%s with the mods" % [found.size(), "" if found.size() == 1 else "s"])
	quit(1 if found.size() > 0 else 0)
