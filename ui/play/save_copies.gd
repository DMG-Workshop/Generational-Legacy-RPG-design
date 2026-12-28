## Copies of the houses outside the game's own folder. On Android uninstalling the game takes everything the game keeps with it, and a new
## build has to be installed that way unless every build is signed with one key (docs/RELEASING.md). So each time the game is left there it
## writes the same file as Export to file, one a house, into Documents/Generations, which an uninstall leaves alone; after a new install the
## title's Import from file brings a house back. Nothing is sent anywhere. An iron-man house has no copies, as it has no backups. A copy that cannot
## be written changes nothing else, and the options' Save page says so. Tests point `fake_dir` at a folder. Nothing here touches a save.
extends RefCounted

const FOLDER := "Generations"
const TRIES := 5   # a file left by an earlier install is not ours to write over: the next number is tried

const UiSettings := preload("res://ui/play/ui_settings.gd")

static var fake_dir := ""
static var last := {}              # {ok, path, error} of the last copy written or tried, {} before the first
static var _done := {}             # slot -> the hash of the save last copied
static var _paths := {}            # slot -> [house, path] this run writes to


## Whether copies are kept on this device at all (Android; a computer's games leave the saves alone when they are removed).
static func available() -> bool:
	return fake_dir != "" or OS.get_name() == "Android"


static func on() -> bool:
	return available() and str(UiSettings.stored("save_copies", "on")) != "off"


static func set_on(v: bool) -> void:
	UiSettings.store("save_copies", "on" if v else "off")


static func folder() -> String:
	return fake_dir if fake_dir != "" else OS.get_system_dir(OS.SYSTEM_DIR_DOCUMENTS).path_join(FOLDER)


## The name of a slot's copy: one a house and slot, whatever the generation, so a long house keeps one file.
static func file_name(slot: int, number: int = 1) -> String:
	var base := RegEx.create_from_string("-gen\\d+$").sub(GameSaves.file_name(slot).get_basename(), "")
	return "%s-slot%d%s.%s" % [base, slot, "" if number <= 1 else "-%d" % number, GameSaves.FILE_EXT]


## Writes the copies of the slots whose save has changed since the last. Returns how many were written.
static func keep() -> int:
	if not on():
		return 0
	var made := 0
	for slot in range(1, GameSaves.slots() + 1):
		var info := GameSaves.peek(slot)
		if not info["valid"] or GameSaves.why_no_export(slot) != "":
			continue
		var stamp := FileAccess.get_md5(GameSaves.path_for(slot))
		if str(_done.get(slot, "")) == stamp and stamp != "":
			continue
		if _write(slot, str(info["house"])):
			_done[slot] = stamp
			made += 1
	return made


static func _write(slot: int, house: String) -> bool:
	var dir := folder()
	DirAccess.make_dir_recursive_absolute(dir)
	var known: Array = _paths.get(slot, ["", ""])
	var tries: Array = [known[1]] if known[0] == house and known[1] != "" else []
	for n in range(1, TRIES + 1):
		tries.append(dir.path_join(file_name(slot, n)))
	for path in tries:
		if GameSaves.export_file(slot, path)["ok"] and GameSaves.import_file(path)["ok"]:   # (read back: a copy that cannot be read is none)
			_paths[slot] = [house, path]
			last = {"ok": true, "path": path, "error": ""}
			return true
	last = {"ok": false, "path": "", "error": "No copy could be written to %s. Use Export to file instead." % dir}
	return false


## A line on the copies, for the options and the title's slots.
static func line() -> String:
	if not last.is_empty() and not bool(last["ok"]):
		return str(last["error"])
	return "Each time you leave the game, a copy of every house (but an iron-man one) is put in Documents/%s, where it stays if the game is uninstalled. After installing again, choose Import from file on the title's save slots to bring one back." % FOLDER
