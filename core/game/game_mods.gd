## Data mods. A mod is a folder in user://mods/ holding a mod.json (its id, name, version, author, description and
## the mods it needs) and a data/ folder that mirrors the game's own: each JSON file in it patches the game's file
## of the same path when that file is read (`GameData.load_json` asks `apply`). Objects merge key by key (null
## removes a key); a list whose entries all carry an "id" merges by id (a known id is patched, a new one added,
## {"id": x, "$remove": true} takes one away); any other list is replaced; a file with "$replace": true replaces
## the game's file outright, and a file the game does not have is the whole of it. No code is loaded: a mod is
## data only.
##
## Which mods are on, and in what order, is the player's choice, kept in user://mods.cfg (never the save). Mods
## apply from the start of a run: turning one on or off takes a restart. Before a set of mods is played the
## game's own checks run over the patched data (`check`); a set that fails is turned off and the reason kept to
## show. The set's fingerprint (ids, versions and every file's text) is remembered once it passes, so the check
## runs again only when something changes. Saves and replays record the mods they were made with.
## With no mod on, `apply` returns the game's own data untouched, so nothing of the game moves.
class_name GameMods
extends RefCounted

const DIR := "user://mods/"
const CFG := "user://mods.cfg"
const MANIFEST := "mod.json"
const ID_OK := "abcdefghijklmnopqrstuvwxyz0123456789_"

static var dir := DIR            # tests point this at their own folder
static var cfg_path := CFG
static var only: Array = []      # when set (tools/mod_check.gd, tests): these folders are the active mods, whatever mods.cfg says
static var _active: Array = []
static var _resolved := false
static var _files: Dictionary = {}   # "data/x/y.json" -> [[mod id, parsed]] in load order


static func reset() -> void:
	_active = []
	_resolved = false
	_files = {}


# ---------------------------------------------------------------- the mods found

## Every mod folder found: [{id, name, version, author, description, requires, folder, problems}] by folder name.
static func scan() -> Array:
	var out: Array = []
	if not DirAccess.dir_exists_absolute(dir):
		return out
	var folders := Array(DirAccess.get_directories_at(dir))
	folders.sort()
	for f in folders:
		out.append(read_mod(dir.path_join(f)))
	return out


## One mod folder: its manifest, cleaned, and what is wrong with it ([] when it can be played).
static func read_mod(folder: String) -> Dictionary:
	var m := {"id": "", "name": folder.get_file(), "version": "", "author": "", "description": "", "requires": [], "folder": folder, "problems": []}
	var path := folder.path_join(MANIFEST)
	if not FileAccess.file_exists(path):
		m["problems"].append("it has no %s" % MANIFEST)
		return m
	var v: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if typeof(v) != TYPE_DICTIONARY:
		m["problems"].append("%s does not parse" % MANIFEST)
		return m
	for k in ["id", "name", "version", "author", "description"]:
		if typeof(v.get(k)) == TYPE_STRING:
			m[k] = str(v[k])
	if typeof(v.get("requires")) == TYPE_ARRAY:
		m["requires"] = (v["requires"] as Array).filter(func(x): return typeof(x) == TYPE_STRING)
	if not id_ok(str(m["id"])):
		m["problems"].append("its id must be lower-case letters, digits and _ (got '%s')" % m["id"])
	if str(m["name"]).strip_edges() == "" or str(m["version"]).strip_edges() == "":
		m["problems"].append("it needs a name and a version")
	if not DirAccess.dir_exists_absolute(folder.path_join("data")):
		m["problems"].append("it has no data folder")
	for rel in data_files(folder):
		var j := JSON.new()   # parsed quietly: a mod's broken file is a problem to show, not an error in the log
		if j.parse(FileAccess.get_file_as_string(folder.path_join(rel))) != OK or typeof(j.data) != TYPE_DICTIONARY:
			m["problems"].append("%s does not parse as a JSON object" % rel)
	return m


static func id_ok(id: String) -> bool:
	if id == "" or id.length() > 48:
		return false
	for c in id:
		if not ID_OK.contains(c):
			return false
	return true


## The JSON files of a mod, as paths under it ("data/combat/martial.json"), sorted.
static func data_files(folder: String) -> Array:
	var out: Array = []
	var todo: Array = ["data"]
	while not todo.is_empty():
		var rel: String = todo.pop_back()
		var abs := folder.path_join(rel)
		for sub in DirAccess.get_directories_at(abs):
			todo.append(rel.path_join(sub))
		for f in DirAccess.get_files_at(abs):
			if f.ends_with(".json"):
				out.append(rel.path_join(f))
	out.sort()
	return out


# ---------------------------------------------------------------- the player's choice (user://mods.cfg)

static func _cfg() -> ConfigFile:
	var c := ConfigFile.new()
	c.load(cfg_path)
	return c


## The ids the player has turned on, in the order they apply.
static func chosen() -> Array:
	var v: Variant = _cfg().get_value("mods", "on", [])
	return (v as Array).filter(func(x): return typeof(x) == TYPE_STRING) if typeof(v) == TYPE_ARRAY else []


static func set_chosen(ids: Array) -> void:
	var c := _cfg()
	c.set_value("mods", "on", ids.duplicate())
	c.save(cfg_path)


## Turns a mod on (last in the order) or off. Takes effect at the next start.
static func set_on(id: String, on: bool) -> void:
	var ids := chosen()
	ids.erase(id)
	if on:
		ids.append(id)
	set_chosen(ids)


## Moves a chosen mod one place earlier (-1) or later (1) in the order; a later mod wins where two change one thing.
static func move(id: String, by: int) -> void:
	var ids := chosen()
	var i := ids.find(id)
	if i < 0:
		return
	var j := clampi(i + by, 0, ids.size() - 1)
	ids.remove_at(i)
	ids.insert(j, id)
	set_chosen(ids)


## Why the last set of mods was turned off ("" when it was not), and the problems found.
static func refused() -> Dictionary:
	var c := _cfg()
	return {"reason": str(c.get_value("mods", "refused", "")), "problems": c.get_value("mods", "problems", [])}


static func clear_refused() -> void:
	var c := _cfg()
	if c.has_section_key("mods", "refused"):
		c.erase_section_key("mods", "refused")
	if c.has_section_key("mods", "problems"):
		c.erase_section_key("mods", "problems")
	c.save(cfg_path)


# ---------------------------------------------------------------- the mods in play

## The mods in play this run, in the order they apply: [{id, name, version, folder, ...}]. A chosen mod that is
## missing, has problems, or needs a mod that is not on is left out (`why_off` says why).
static func active() -> Array:
	if _resolved:
		return _active
	_resolved = true
	_active = []
	var found := {}
	if not only.is_empty():
		for f in only:
			var m := read_mod(str(f))
			found[m["id"]] = m
		for f in only:
			_active.append(read_mod(str(f)))
		_active = _active.filter(func(m): return (m["problems"] as Array).is_empty())
	else:
		for m in scan():
			found[m["id"]] = m
		for id in chosen():
			if found.has(id) and why_off(found[id], chosen(), found) == "":
				_active.append(found[id])
	# a mod needed by another applies first, whatever the chosen order says
	var ordered: Array = []
	var placing := {}
	for m in _active:
		_place(m, found, ordered, placing)
	_active = ordered
	_files = {}
	for m in _active:
		for rel in data_files(str(m["folder"])):
			var v: Variant = JSON.parse_string(FileAccess.get_file_as_string(str(m["folder"]).path_join(rel)))
			if typeof(v) == TYPE_DICTIONARY:
				if not _files.has(rel):
					_files[rel] = []
				_files[rel].append([m["id"], v])
	return _active


static func _place(m: Dictionary, found: Dictionary, ordered: Array, placing: Dictionary) -> void:
	if ordered.has(m) or placing.has(m["id"]):
		return
	placing[m["id"]] = true
	for r in m["requires"]:
		if found.has(r):
			_place(found[r], found, ordered, placing)
	ordered.append(m)


## Why a chosen mod is not in play ("" when it is).
static func why_off(m: Dictionary, on: Array, found: Dictionary) -> String:
	if not (m["problems"] as Array).is_empty():
		return str(m["problems"][0])
	for r in m["requires"]:
		if not found.has(r):
			return "it needs the mod %s, which is not installed" % r
		if not on.has(r):
			return "it needs the mod %s, which is not on" % r
	return ""


## The ids and versions of the mods in play, as saves and replays record them: [{id, version}].
static func stamp() -> Array:
	return active().map(func(m): return {"id": str(m["id"]), "version": str(m["version"])})


## A save's or replay's record of its mods, cleaned: [{id, version}] of text, anything else dropped.
static func load_stamp(v: Variant) -> Array:
	var out: Array = []
	if typeof(v) != TYPE_ARRAY:
		return out
	for m in v:
		if typeof(m) == TYPE_DICTIONARY and typeof(m.get("id")) == TYPE_STRING and id_ok(str(m["id"])):
			out.append({"id": str(m["id"]), "version": str(m.get("version", ""))})
	return out


## A line saying how `recorded` (a save's or replay's stamp) differs from the mods in play ("" when the same).
static func differs(recorded: Array) -> String:
	var now := stamp()
	if JSON.stringify(recorded) == JSON.stringify(now):
		return ""
	var names := func(list: Array) -> String: return "no mods" if list.is_empty() else ", ".join(list.map(func(m): return "%s %s" % [m.get("id", "?"), m.get("version", "")]))
	return "made with %s; playing with %s" % [names.call(recorded), names.call(now)]


## A fingerprint of the mods in play and every file they bring: the check runs again only when it changes.
static func fingerprint() -> String:
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	for m in active():
		ctx.update(("%s|%s|" % [m["id"], m["version"]]).to_utf8_buffer())
		for rel in data_files(str(m["folder"])):
			ctx.update(rel.to_utf8_buffer())
			ctx.update(FileAccess.get_file_as_bytes(str(m["folder"]).path_join(rel)))
	return ctx.finish().hex_encode()


# ---------------------------------------------------------------- patching

## The game's file at `path` (res://data/...) as parsed, patched by every mod in play that has the same file.
static func apply(path: String, base: Variant) -> Variant:
	if not path.begins_with("res://data/"):
		return base
	active()
	var rel := path.trim_prefix("res://")
	if not _files.has(rel):
		return base
	var out: Variant = base.duplicate(true) if typeof(base) in [TYPE_DICTIONARY, TYPE_ARRAY] else base
	for pair in _files[rel]:
		out = patch(out, pair[1])
	return out


## `over` laid on `base` by the rules at the top of this file. Pure: neither argument is changed.
static func patch(base: Variant, over: Variant) -> Variant:
	if typeof(over) == TYPE_DICTIONARY and _marked(over, "$replace"):
		var whole: Dictionary = over.duplicate(true)
		whole.erase("$replace")
		return whole
	if typeof(base) == TYPE_DICTIONARY and typeof(over) == TYPE_DICTIONARY:
		var out: Dictionary = base.duplicate(true)
		for k in over:
			if str(k) == "$replace" or str(k) == "$remove":
				continue   # a marker that is not true (a table, nothing, text) means nothing here
			if over[k] == null:
				out.erase(k)
			elif out.has(k):
				out[k] = patch(out[k], over[k])
			else:
				out[k] = _clean(over[k])
		return out
	if typeof(base) == TYPE_ARRAY and typeof(over) == TYPE_ARRAY and _by_id(base) and _by_id(over):
		var out: Array = (base as Array).duplicate(true)
		for row in over:
			var at := -1
			for i in out.size():
				if str(out[i]["id"]) == str(row["id"]):
					at = i
					break
			if _marked(row, "$remove"):
				if at >= 0:
					out.remove_at(at)
			elif at >= 0:
				out[at] = patch(out[at], row)
			else:
				out.append(_clean(row))
		return out
	return _clean(over)


## The row carries the marker as plain true (bool() of a table or nothing is an error, so the value is compared, not converted).
static func _marked(row: Dictionary, marker: String) -> bool:
	return typeof(row.get(marker)) == TYPE_BOOL and row[marker] == true


static func _by_id(list: Array) -> bool:
	return not list.is_empty() and list.all(func(r): return typeof(r) == TYPE_DICTIONARY and r.has("id"))


## A mod's own value with its markers taken out.
static func _clean(v: Variant) -> Variant:
	if typeof(v) == TYPE_DICTIONARY:
		var out := {}
		for k in v:
			if str(k) != "$remove" and str(k) != "$replace" and v[k] != null:
				out[k] = _clean(v[k])
		return out
	if typeof(v) == TYPE_ARRAY:
		return (v as Array).map(func(x): return _clean(x))
	return v


# ---------------------------------------------------------------- checking a set before it is played

const CHECKER := "res://tools/check_data.gd"
const MAX_SHOWN := 40


## Every problem the game's own checks find in the data with the mods in play ([] when it is sound): first the
## shape of what the mods add (`shape_problems`), then every system's own checks on the patched data.
static func check() -> Array:
	active()
	var out := marker_problems()
	if not out.is_empty():
		return out   # the data cannot be read as the game needs it, so the game's own checks would only trip over it
	out = shape_problems()
	var cd: Script = load(CHECKER)
	if cd == null or not cd.has_method("mod_problems"):
		return out + ["the game's data checker is missing"]
	return out + cd.call("mod_problems")


## What a mod's file does that cannot be played at all, found from the files alone (before any system reads them):
## a "$replace" or "$remove" that is not true or false, and a game file left without a section the game reads
## (replaced by something short, or a section set to null).
static func marker_problems() -> Array:
	active()
	var out: Array = []
	for rel in _files:
		for pair in _files[rel]:
			_markers(pair[1], "%s (%s)" % [rel, pair[0]], out)
		var path := "res://" + str(rel)
		if not FileAccess.file_exists(path):
			continue
		var base: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		var now: Variant = apply(path, base)
		if typeof(base) != TYPE_DICTIONARY:
			continue
		if typeof(now) != TYPE_DICTIONARY:
			out.append("%s: the file is no longer a table" % rel)
			continue
		for k in base:
			if not now.has(k):
				out.append("%s: the game's %s is gone (a file that replaces it must keep every section)" % [rel, k])
	return out


static func _markers(v: Variant, where: String, out: Array) -> void:
	if typeof(v) == TYPE_DICTIONARY:
		for k in v:
			if (str(k) == "$replace" or str(k) == "$remove") and not (typeof(v[k]) == TYPE_BOOL):
				out.append("%s: %s must be true or false, not %s" % [where, k, _kind(v[k])])
			_markers(v[k], where, out)
	elif typeof(v) == TYPE_ARRAY:
		for x in v:
			_markers(x, where, out)


## What the mods add has the shape of what the game already has: a new entry of a list kept by id, or of a table
## of three or more tables, must have every key all the game's own entries share, with a value of the same kind
## (a number, text, true or false, a list or a table). A creature with no attack would pass a system that never
## thought to ask, and stop the game in a fight; this asks for every system at once.
static func shape_problems() -> Array:
	active()
	var out: Array = []
	for rel in _files:
		var path := "res://" + str(rel)
		if not FileAccess.file_exists(path):
			continue
		var base: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		_shape(base, apply(path, base), str(rel), out, 0)
	return out


static func _kind(v: Variant) -> String:
	match typeof(v):
		TYPE_INT, TYPE_FLOAT:
			return "a number"
		TYPE_STRING:
			return "text"
		TYPE_BOOL:
			return "true or false"
		TYPE_ARRAY:
			return "a list"
		TYPE_DICTIONARY:
			return "a table"
	return "nothing"


## The keys (and the kind of each) that every one of `rows` has; {} when there are fewer than three.
static func _shared(rows: Array) -> Dictionary:
	if rows.size() < 3 or not rows.all(func(r): return typeof(r) == TYPE_DICTIONARY):
		return {}
	var out := {}
	for k in rows[0]:
		var kind := _kind(rows[0][k])
		if rows.all(func(r): return r.has(k) and _kind(r[k]) == kind):
			out[k] = kind
	return out


static func _shape(base: Variant, now: Variant, where: String, out: Array, depth: int) -> void:
	if depth > 4:
		return
	if typeof(base) == TYPE_ARRAY and typeof(now) == TYPE_ARRAY and _by_id(base):
		var known := {}
		for r in base:
			known[str(r["id"])] = r
		var need := _shared(base)
		for r in now:
			if typeof(r) != TYPE_DICTIONARY or not r.has("id"):
				out.append("%s: an entry has no id" % where)
			elif not known.has(str(r["id"])):
				_lacks(r, need, "%s: the new entry %s" % [where, r["id"]], out)
			else:
				_shape(known[str(r["id"])], r, "%s %s" % [where, r["id"]], out, depth + 1)
		return
	if typeof(base) == TYPE_DICTIONARY and typeof(now) == TYPE_DICTIONARY:
		var need := _shared(base.values()) if base.size() >= 3 and base.values().all(func(v): return typeof(v) == TYPE_DICTIONARY) else {}
		for k in now:
			if not base.has(k):
				if not need.is_empty():
					if typeof(now[k]) != TYPE_DICTIONARY:
						out.append("%s: %s must be a table like the others beside it" % [where, k])
					else:
						_lacks(now[k], need, "%s: the new %s" % [where, k], out)
			elif _kind(base[k]) != _kind(now[k]):
				out.append("%s: %s must be %s, as the game has it" % [where, k, _kind(base[k])])
			elif typeof(base[k]) in [TYPE_DICTIONARY, TYPE_ARRAY]:
				_shape(base[k], now[k], "%s.%s" % [where, k] if not where.ends_with(".json") else "%s %s" % [where, k], out, depth + 1)


static func _lacks(row: Dictionary, need: Dictionary, what: String, out: Array) -> void:
	for k in need:
		if not row.has(k):
			out.append("%s has no %s (every one of its kind has it)" % [what, k])
		elif _kind(row[k]) != need[k]:
			out.append("%s: %s must be %s" % [what, k, need[k]])


## Asked first thing at start-up: {ok, restart, problems}. With no mod in play, or a set already checked (its
## fingerprint remembered), ok at once; else the checks run, and a set with problems is turned off (nothing is
## chosen any more), the problems kept for the Mods screen, and `restart` asks for a fresh start without them,
## since every system has read the patched data by then.
static func boot() -> Dictionary:
	if active().is_empty():
		return {"ok": true, "restart": false, "problems": []}
	var fp := fingerprint()
	var c := _cfg()
	if str(c.get_value("mods", "passed", "")) == fp:
		return {"ok": true, "restart": false, "problems": []}
	var found := check()
	if found.is_empty():
		c.set_value("mods", "passed", fp)
		c.save(cfg_path)
		clear_refused()
		return {"ok": true, "restart": false, "problems": []}
	var names := ", ".join(active().map(func(m): return str(m["name"])))
	set_chosen([])
	c = _cfg()
	c.set_value("mods", "refused", "These mods were turned off because the game's checks found problems with them: %s." % names)
	c.set_value("mods", "problems", found.slice(0, MAX_SHOWN))
	c.save(cfg_path)
	return {"ok": false, "restart": true, "problems": found}



# ---------------------------------------------------------------- words and importing

const TEXT_PATH := "res://data/ui/mods.json"
static var _text: Dictionary = {}


static func settings() -> Dictionary:
	if _text.is_empty():
		var v: Variant = JSON.parse_string(FileAccess.get_file_as_string(TEXT_PATH)) if FileAccess.file_exists(TEXT_PATH) else null
		_text = v if typeof(v) == TYPE_DICTIONARY else {"text": {}, "import": {}}
	return _text


static func text(key: String, vars: Dictionary = {}) -> String:
	var line := str((settings().get("text", {}) as Dictionary).get(key, key))
	for k in vars:
		line = line.replace("{%s}" % k, str(vars[k]))
	return line


## Installs a mod from a .zip at `path`: {ok, message, id}. The zip holds one mod, its mod.json at the top or in one
## folder; only its JSON and text files are unpacked (`import.kept`), never code, and a path that would climb out
## of the mod's folder is refused. It goes to the mods folder under its id, replacing an older copy, and is not
## turned on: the player does that.
static func import_zip(path: String) -> Dictionary:
	var lim: Dictionary = settings().get("import", {})
	var kept: Array = lim.get("kept", ["json", "txt", "md"])
	var zip := ZIPReader.new()
	if zip.open(path) != OK:
		return {"ok": false, "message": "That file is not a .zip the game can read.", "id": ""}
	var files := zip.get_files()
	if files.size() > int(lim.get("max_files", 2000)):
		zip.close()
		return {"ok": false, "message": "That zip holds too many files for a mod.", "id": ""}
	var root := ""
	for f in files:
		if f.get_file() == MANIFEST and f.count("/") <= 1:
			root = f.get_base_dir()
			break
	if root == "" and not files.has(MANIFEST):
		zip.close()
		return {"ok": false, "message": "That zip has no mod.json at its top.", "id": ""}
	var manifest: Variant = JSON.parse_string(zip.read_file(root.path_join(MANIFEST) if root != "" else MANIFEST).get_string_from_utf8())
	var id := str(manifest.get("id", "")) if typeof(manifest) == TYPE_DICTIONARY else ""
	if not id_ok(id):
		zip.close()
		return {"ok": false, "message": "The mod's id must be lower-case letters, digits and _.", "id": ""}
	var to := dir.path_join(id)
	var total := 0
	var plan: Array = []
	for f in files:
		if f.ends_with("/") or (root != "" and not f.begins_with(root + "/")):
			continue
		var rel := f.trim_prefix(root + "/") if root != "" else f
		if rel.begins_with("/") or rel.contains("..") or rel.contains("\\") or rel.contains(":"):
			zip.close()
			return {"ok": false, "message": "That zip has a file that would land outside the mod's folder.", "id": ""}
		if not kept.has(rel.get_extension().to_lower()):
			continue   # only data and words: anything else (code, pictures for now) is left out
		var bytes := zip.read_file(f)
		total += bytes.size()
		if total > int(lim.get("max_bytes", 20000000)):
			zip.close()
			return {"ok": false, "message": "That mod is too big.", "id": ""}
		plan.append([rel, bytes])
	zip.close()
	_remove_tree(to)
	for pair in plan:
		var out := to.path_join(str(pair[0]))
		DirAccess.make_dir_recursive_absolute(out.get_base_dir())
		var fw := FileAccess.open(out, FileAccess.WRITE)
		if fw == null:
			return {"ok": false, "message": "The mod could not be written to the mods folder.", "id": id}
		fw.store_buffer(pair[1])
		fw.close()
	var m := read_mod(to)
	return {"ok": (m["problems"] as Array).is_empty(), "id": id,
		"message": text("imported", {"name": m["name"], "version": m["version"]}) if (m["problems"] as Array).is_empty() else "Installed, but: %s" % m["problems"][0]}


static func _remove_tree(path: String) -> void:
	if not DirAccess.dir_exists_absolute(path):
		return
	for sub in DirAccess.get_directories_at(path):
		_remove_tree(path.path_join(sub))
	for f in DirAccess.get_files_at(path):
		DirAccess.remove_absolute(path.path_join(f))
	DirAccess.remove_absolute(path)


static func restart_possible() -> bool:
	return not (OS.has_feature("mobile") or OS.has_feature("web"))


## Restarts the game where the platform can (a computer): true when it will; false on a phone, where the player
## closes the game and opens it again.
static func restart(tree: SceneTree) -> bool:
	if OS.has_feature("mobile") or OS.has_feature("web"):
		return false
	OS.set_restart_on_exit(true, OS.get_cmdline_args())
	tree.quit()
	return true
