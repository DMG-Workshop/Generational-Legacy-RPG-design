## What the menus say of a saved game (words in data/ui/menus.json `saved_games`): the card on the title, a slot's line, how long ago it
## was played and what would be lost by deleting it. All of it is read from `GameSaves.peek`, and nothing here touches a save.
extends RefCounted

const PATH := "res://data/ui/menus.json"
const AGO := ["now", "minutes", "hour", "hours", "yesterday", "days", "weeks", "months", "year", "years", "unknown"]
const WORDS := ["house", "heir", "year", "first_year", "place", "under", "fight", "succession", "ended", "creative", "hard", "played", "from_backup",
	"damaged_title", "damaged", "newer", "damaged_too", "not_opened", "slot_empty", "slot_damaged", "slot_newer", "slot", "slots_about", "slots_none", "continue",
	"delete", "delete_title", "delete_ask", "delete_damaged", "delete_last", "delete_last_damaged", "delete_yes", "keep", "deleted",
	"deleted_damaged", "undo", "not_deleted", "kept_about", "kept_damaged", "restore", "restored", "restored_damaged", "not_restored",
	"swap_title", "swap_ask", "swap_yes", "swap_no", "a_house", "a_damaged", "new_goes", "new_full", "replace_title", "replace_about",
	"replace", "replace_ask", "replace_damaged", "replace_yes"]

static var fake_now := 0   # tests and pictures: the time it is, as Unix time
static var _cache: Dictionary = {}


static func words() -> Dictionary:
	if _cache.is_empty():
		_cache = GameData.read(PATH)["saved_games"]
	return _cache


static func text(key: String, vals: Dictionary = {}) -> String:
	return str(words()[key]).format(vals)


## The words of `peek`'s summary for a line: its numbers written out.
static func vals(info: Dictionary) -> Dictionary:
	return {"slot": info["slot"], "house": info["house"], "heir": info["heir"], "race": info["race"], "class": info["class"],
		"level": GameText.num(int(info["level"])), "gen": GameText.num(int(info["gen"]))}


# ---------------------------------------------------------------- when

static func ago(saved: int) -> String:
	var now := fake_now if fake_now > 0 else int(Time.get_unix_time_from_system())
	return ago_at(saved, now, int(Time.get_time_zone_from_system()["bias"]) * 60)


## How long before `now` (Unix time) a moment was, the days counted by the calendar of a place `offset` seconds from Greenwich: a game
## left late last night was played yesterday. A time well after now (a clock that was set back) is an unknown one.
static func ago_at(saved: int, now: int, offset: int = 0) -> String:
	var w: Dictionary = words()["ago"]
	var secs := now - saved
	if saved <= 0 or secs < -86400:
		return str(w["unknown"])
	if secs < 120:
		return str(w["now"])
	if secs < 3600:
		return _n(w["minutes"], secs / 60)
	var days := floori((now + offset) / 86400.0) - floori((saved + offset) / 86400.0)
	if days <= 0:
		return str(w["hour"]) if secs < 7200 else _n(w["hours"], secs / 3600)
	if days == 1:
		return str(w["yesterday"])
	if days < 14:
		return _n(w["days"], days)
	if days < 60:
		return _n(w["weeks"], days / 7)
	if days < 365:
		return _n(w["months"], days / 30)
	return str(w["year"]) if days < 730 else _n(w["years"], days / 365)


static func _n(line: Variant, n: int) -> String:
	return str(line).format({"n": n})


# ---------------------------------------------------------------- what

## The year, the last stop and what stands out of a game (a fight, Creative, hard mode), in one line.
static func state_line(info: Dictionary) -> String:
	var out: Array = [text("year", {"year": GameText.num(int(info["year"]))}) if int(info["year"]) > 0 else text("first_year")]
	if str(info["state"]) in ["succession", "ended"]:
		out.append(text(str(info["state"])))
	elif bool(info["under"]):
		out.append(text("under"))
	elif str(info["place"]) != "":
		out.append(text("place", {"place": info["place"]}))
	if bool(info["fight"]):
		out.append(text("fight"))
	out.append_array(marks(info))
	return " ".join(out)


static func marks(info: Dictionary) -> Array:
	var out: Array = []
	if not (info["creative"] as Dictionary).is_empty():
		out.append(text("creative"))
	if not (info["hard"] as Dictionary).is_empty():
		out.append(text("hard", {"summary": GameHardMode.summary(info["hard"])}))
	return out


## When it was played last, or that only its backup can be read.
static func played_line(info: Dictionary) -> String:
	return text("from_backup", {"ago": ago(int(info["backup_saved"]))}) if bool(info["restorable"]) else text("played", {"ago": ago(int(info["saved"]))})


## A slot on its button.
static func slot_line(info: Dictionary) -> String:
	if bool(info["valid"]):
		return text("slot", vals(info)) + (GameHardMode.text("slot_mark") if bool(info["ironman"]) else "")
	if bool(info["exists"]):
		return text("slot_newer" if str(info["why"]) == "newer" else "slot_damaged", vals(info))
	return text("slot_empty", vals(info))


## "House Ashford, generation 7", or a save that cannot be read.
static func name_of(info: Dictionary) -> String:
	return text("a_house", vals(info)) if bool(info["valid"]) else text("a_damaged")


## What a question of deleting (`key` "delete_ask") or replacing ("replace_ask") a slot's game says, with the deleted game it would push out.
static func lost(key: String, damaged_key: String, info: Dictionary, deleted: Dictionary) -> String:
	var out := text(key if bool(info["valid"]) else damaged_key, vals(info))
	if bool(deleted["exists"]):
		out += " " + text("delete_last" if bool(deleted["valid"]) else "delete_last_damaged", vals(deleted))
	return out


static func validate(w: Dictionary) -> Array:
	var bad: Array = []
	for k in WORDS:
		if typeof(w.get(k)) != TYPE_STRING or str(w[k]) == "":
			bad.append("menus.json: saved_games.%s has no words" % k)
	for k in AGO:
		if typeof(w.get("ago")) != TYPE_DICTIONARY or str(w["ago"].get(k, "")) == "":
			bad.append("menus.json: saved_games.ago.%s has no words" % k)
	for k in ["delete_ask", "replace_ask"]:
		for v in ["{house}", "{gen}"]:
			if not str(w.get(k, "")).contains(v):
				bad.append("menus.json: saved_games.%s must name what would be lost (%s)" % [k, v])
	return bad
