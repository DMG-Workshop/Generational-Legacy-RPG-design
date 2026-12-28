## The product's name, tagline and store text (data/ui/product.json): the title screen, the window title, the About panel and docs/STORE.md all
## read it, so renaming the game is a change to that one file. Text only: nothing here touches the dynasty.
class_name GameProduct
extends RefCounted

const PATH := "res://data/ui/product.json"
const FALLBACK := {"name": "Generations", "short_name": "Generations", "full_name": "Generations", "tagline": "", "window_title": "{name}", "title_sub": "",
	"version_build": "{version} ({commit})", "version_source": "{version} (run from source)", "version_own": "{version} (own build)"}

static var _cache: Dictionary = {}


static func data() -> Dictionary:
	if _cache.is_empty():
		var parsed: Variant = GameData.read(PATH)
		if typeof(parsed) == TYPE_DICTIONARY:
			_cache = parsed
	return _cache


static func text(key: String) -> String:
	var v: Variant = data().get(key, FALLBACK.get(key, ""))
	return str(v) if typeof(v) == TYPE_STRING else str(FALLBACK.get(key, ""))


static func game_name() -> String:
	return text("name")


static func tagline() -> String:
	return text("tagline")


## The name as the title screen shows it.
static func title() -> String:
	return text("name").to_upper()


static func window_title() -> String:
	return text("window_title").replace("{name}", text("name"))


## A line from data with {name} filled in.
static func fill(line: String) -> String:
	return line.replace("{name}", text("name")).replace("{company}", text("company"))


static func store() -> Dictionary:
	var s: Variant = data().get("store", {})
	return s if typeof(s) == TYPE_DICTIONARY else {}


static func screenshots() -> Array:
	var s: Variant = data().get("screenshots", [])
	return s if typeof(s) == TYPE_ARRAY else []


## The store page as Markdown (docs/STORE.md is this text, made by tools/store_page.gd).
static func store_markdown() -> String:
	var st := store()
	var out: PackedStringArray = []
	out.append("# %s: store page" % game_name())
	out.append("")
	out.append("<!-- Made by tools/store_page.gd from data/ui/product.json. Edit the data, not this file. -->")
	out.append("")
	out.append("**Title:** %s" % game_name())
	out.append("")
	out.append("**Tagline:** %s" % tagline())
	out.append("")
	out.append("**Short description** (%d characters, the stores allow 80): %s" % [str(st.get("short", "")).length(), st.get("short", "")])
	out.append("")
	out.append("**Category:** %s. **Genres:** %s." % [st.get("category", ""), ", ".join(PackedStringArray(st.get("genres", [])))])
	out.append("")
	out.append("**Content note:** %s" % st.get("age_note", ""))
	out.append("")
	out.append("## Full description")
	out.append("")
	for p in st.get("long", []):
		out.append(fill(str(p)))
		out.append("")
	out.append("**Features**")
	out.append("")
	for f in st.get("features", []):
		out.append("- %s" % f)
	out.append("")
	out.append("**Keywords:** %s" % ", ".join(PackedStringArray(st.get("keywords", []))))
	out.append("")
	out.append("## Screenshots")
	out.append("")
	out.append("Draw the store's pictures with `tools/screenshots.gd` in `mode=store` (the command is at its top). The rows are in the order the store shows them; the preview is the stored 1280x720 test image, for a look without a display.")
	out.append("")
	out.append("| # | Picture | Caption | Preview |")
	out.append("|---|---|---|---|")
	var i := 1
	for s in screenshots():
		out.append("| %d | `%s.png` | %s | `%s` |" % [i, s.get("id", ""), s.get("caption", ""), s.get("preview", "")])
		i += 1
	out.append("")
	out.append("## Icon and splash")
	out.append("")
	out.append("The icon is `icon.svg`; `assets/product/icon_*.png` are made from it (1024 and 512 for the stores, a 432 foreground, background and one-colour layer for Android's adaptive icon). The splash is `assets/product/splash.png` (1920x1080), shown while the engine starts. Both carry the name, so remake them with `tools/product_art.sh` after a rename.")
	out.append("")
	out.append("## Renaming")
	out.append("")
	out.append("1. Change `name`, `short_name`, `full_name` and the tagline in `data/ui/product.json`.")
	out.append("2. Set `config/name` in `project.godot` to the same `full_name` (the data check fails when they differ).")
	out.append("3. Set `package/name` (Android) and `application/product_name` (Windows) in `export_presets.cfg`.")
	out.append("4. Run `tools/product_art.sh` to remake the splash, then `godot --headless --path . -s res://tools/store_page.gd` to remake this page.")
	out.append("5. Release file names (`GenerationalLegacy-*`) and the package id are kept so that updates still install over older builds.")
	out.append("")
	return "\n".join(out)


static func validate() -> Array:
	var bad: Array = []
	var d := data()
	if d.is_empty():
		return ["product.json is missing or unreadable"]
	for k in ["name", "short_name", "full_name", "tagline", "window_title", "title_sub", "company", "version_build", "version_source", "version_own"]:
		if typeof(d.get(k)) != TYPE_STRING or str(d[k]).strip_edges() == "":
			bad.append("product.json: %s must be a non-empty string" % k)
	if not bad.is_empty():
		return bad
	for k in ["version_build", "version_source", "version_own"]:
		if not str(d[k]).contains("{version}") or (k == "version_build" and not str(d[k]).contains("{commit}")):
			bad.append("product.json: %s must hold {version}, and version_build {commit} too" % k)
	if str(d["name"]).length() > 30:
		bad.append("product.json: name is over 30 characters (a store title limit)")
	if str(d["tagline"]).length() > 80:
		bad.append("product.json: tagline is over 80 characters")
	var cfg := str(ProjectSettings.get_setting("application/config/name", ""))
	if cfg != str(d["full_name"]):
		bad.append("product.json: full_name '%s' is not application/config/name '%s' in project.godot" % [d["full_name"], cfg])
	var st := store()
	if str(st.get("short", "")).length() == 0 or str(st.get("short", "")).length() > 80:
		bad.append("product.json: store.short must be 1 to 80 characters")
	if typeof(st.get("long")) != TYPE_ARRAY or (st["long"] as Array).is_empty():
		bad.append("product.json: store.long must list paragraphs")
	for k in ["features", "keywords", "genres"]:
		if typeof(st.get(k)) != TYPE_ARRAY or (st[k] as Array).is_empty():
			bad.append("product.json: store.%s must be a list" % k)
	var sp: Variant = d.get("splash", {})
	if typeof(sp) != TYPE_DICTIONARY or not FileAccess.file_exists(str(sp.get("image", ""))):
		bad.append("product.json: splash.image must be a file that exists")
	var seen := {}
	if screenshots().size() < 5:
		bad.append("product.json: list at least 5 screenshots (the stores want 4 to 8)")
	for s in screenshots():
		if typeof(s) != TYPE_DICTIONARY:
			bad.append("product.json: a screenshot row is not an object")
			continue
		var id := str(s.get("id", ""))
		if id == "" or seen.has(id):
			bad.append("product.json: screenshot id '%s' is empty or listed twice" % id)
		seen[id] = true
		if str(s.get("caption", "")) == "" or str(s.get("caption", "")).length() > 100:
			bad.append("product.json: screenshot %s needs a caption of 1 to 100 characters" % id)
		if not FileAccess.file_exists("res://" + str(s.get("preview", "x"))):
			bad.append("product.json: screenshot %s has no preview file %s" % [id, s.get("preview", "")])
	var ic: Variant = d.get("icon", {})
	if typeof(ic) != TYPE_DICTIONARY:
		bad.append("product.json: icon must be an object")
	else:
		for f in ic.get("files", []):
			if not FileAccess.file_exists("res://" + str(f)):
				bad.append("product.json: icon file %s is missing" % f)
	return bad
