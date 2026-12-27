## Takes the player's own folders and name out of a line before it goes into an error report (GameReport): an error can name a
## file by its full path, and a full path holds the name the computer knows the player by. The folder of the game's saves reads
## `user://`, a home folder `~`, and the account's or the computer's name standing alone `(name)`. The game's own paths (`res://`,
## `user://`) are left as they are. Pure but for `clean`, which asks the system for the folders and the names.
class_name GamePrivacy
extends RefCounted

const OWN_PATH := "(?:res|user|uid)://[^\\s\"')]*"
## Any home folder, whoever's: Windows, macOS, Linux (and a disk of the player's under /media). A name with spaces ends at the next slash.
const HOME_PATH := "(?:(?<!\\w)[A-Za-z]:)?[\\\\/]+(?:[Uu]sers|home|[Dd]ocuments and [Ss]ettings|media)[\\\\/]+(?:[^\\\\/\\n\"'<>|:*?]+(?=[\\\\/])|[^\\\\/\\s\"'<>|:*?,;()]+)"
const NAME_VARS := ["USER", "USERNAME", "LOGNAME", "COMPUTERNAME", "HOSTNAME"]
## Account names that name nobody, and words an error is made of: left in, or the report could not be read.
const NOT_NAMES := ["user", "root", "admin", "administrator", "player", "game", "guest", "owner", "default", "error", "script", "null", "nil", "steam", "deck", "windows", "linux", "android", "localhost"]


## `line` with this device's folders and names taken out.
static func clean(line: String) -> String:
	var names: Array = NAME_VARS.map(func(v): return OS.get_environment(v))
	var home := OS.get_environment("USERPROFILE")
	return strip(line, OS.get_user_data_dir(), home if home != "" else OS.get_environment("HOME"), names)


## The same, for a given save folder, home folder and list of names.
static func strip(line: String, saves: String = "", home: String = "", names: Array = []) -> String:
	var s := _folder(line, saves, "user:/")
	if home.trim_suffix("/") != "/root":   # (it names nobody, and is how the engine writes the top of the scene)
		s = _folder(s, home, "~")
	var pattern := "(%s)|(%s)" % [OWN_PATH, HOME_PATH]
	var own: Array = []
	for n in names:
		var name := str(n).strip_edges()
		if name.length() >= 3 and name.to_lower() not in NOT_NAMES:
			own.append("\\Q%s\\E" % name)
	own.sort_custom(func(a, b): return str(a).length() > str(b).length())   # "ann" would leave the rest of "ann-pc" standing
	if not own.is_empty():
		pattern += "|(?<!\\w)(?i:%s)(?!\\w)" % "|".join(PackedStringArray(own))
	var out := ""
	var at := 0
	for m in RegEx.create_from_string(pattern).search_all(s):
		out += s.substr(at, m.get_start() - at)
		out += m.get_string() if m.get_string(1) != "" else ("~" if m.get_string(2) != "" else "(name)")
		at = m.get_end()
	return out + s.substr(at)


## A folder's path written either way round (Windows mixes them, and doubles a backslash), as `short`.
static func _folder(s: String, folder: String, short: String) -> String:
	var f := folder.replace("\\", "/").trim_suffix("/")
	if f.length() < 4:
		return s
	for way in [f, f.replace("/", "\\"), f.replace("/", "\\\\")]:
		s = s.replacen(way, short)
	return s
