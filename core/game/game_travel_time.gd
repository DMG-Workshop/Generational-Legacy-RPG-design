## How long a trip takes, by distance (data/world/travel_time.json, checked by tools/check_data.gd). Every trip (on foot, a coach, an
## airship, a beacon, a waygate) costs a mode's `base_days` plus `days_per_tile` a tile, in days of the heir's life. The days reach the
## world as world-clock seconds (`seconds`, at balance.json clock_seconds_per_year), which the caller feeds to GameClock.feed, so ageing,
## the seasons, wages, disease and the death roll all come round through GameDynasty.pass_time as for any other time: there is no side
## path. On foot (`walk`) each tile walked by hand on the open world pays it (GameSandbox.move) and a walk ordered from the map pays its
## route's tiles at once (GameWalkTrip); a rider pays it times the mount's pace (`ride_days_per_tile`). Logic only, no dice, nothing saved.
class_name GameTravelTime
extends RefCounted

const PATH := "res://data/world/travel_time.json"
const MODES := ["walk", "coach", "airship", "boat", "beacon", "waygate", "realm_gate"]
const WORDS := ["under_day", "day", "days", "weeks", "months", "year", "years"]

static var _cache: Dictionary = {}


static func data() -> Dictionary:
	if _cache.is_empty():
		_cache = GameData.load_json(PATH)
	return _cache


static func days_per_year() -> float:
	return maxf(1.0, float(data().get("days_per_year", 365.0)))


static func mode(id: String) -> Dictionary:
	var m: Variant = (data().get("modes", {}) as Dictionary).get(id, {})
	return m if typeof(m) == TYPE_DICTIONARY else {}


## Days a tile of a mode costs, times `pace` (an airship hull's).
static func days_per_tile(id: String, pace: float = 1.0) -> float:
	return maxf(0.0, float(mode(id).get("days_per_tile", 0.0))) * maxf(0.0, pace)


## Days a trip of `tiles` tiles by a mode takes: its base and its rate a tile (times `pace`).
static func days(id: String, tiles: int, pace: float = 1.0) -> float:
	return maxf(0.0, float(mode(id).get("base_days", 0.0))) + float(maxi(0, tiles)) * days_per_tile(id, pace)


## World-clock seconds that live through `d` days (what GameClock.feed is given).
static func seconds_of(d: float) -> float:
	return maxf(0.0, d) / days_per_year() * GameClock.seconds_per_year()


## Days that `secs` world-clock seconds are.
static func days_of(secs: float) -> float:
	return maxf(0.0, secs) / GameClock.seconds_per_year() * days_per_year()


## World-clock seconds of a trip of `tiles` tiles by a mode (times `pace`).
static func seconds(id: String, tiles: int, pace: float = 1.0) -> float:
	return seconds_of(days(id, tiles, pace))


## Days a tile walked on foot costs (the `walk` mode).
static func foot_days_per_tile() -> float:
	return days_per_tile("walk")


## Days a tile on foot costs at a mount's `pace` (GameMount: below 1 is quicker; 1 on foot): the walk's rate times it.
static func ride_days_per_tile(pace: float = 1.0) -> float:
	return days_per_tile("walk", clampf(pace, 0.05, 1.0) if is_finite(pace) else 1.0)


## The words of a span of days for a panel ("less than a day", "4 days", "3 weeks", "7 months", "a year", "5.0 years").
static func words(d: float) -> String:
	var w: Dictionary = data().get("words", {})
	if not is_finite(d) or d < 1.0:
		return str(w.get("under_day", ""))
	if d < 1.5:
		return str(w.get("day", ""))
	if d < float(w.get("days_below", 14)):
		return str(w.get("days", "")).format({"n": GameText.num(int(round(d)))})
	if d < float(w.get("weeks_below", 61)):
		return str(w.get("weeks", "")).format({"n": GameText.num(int(round(d / 7.0)))})
	var months := int(round(d / days_per_year() * 12.0))
	if months < 12:
		return str(w.get("months", "")).format({"n": GameText.num(maxi(2, months))})
	var years := snappedf(d / days_per_year(), 0.1)
	if is_equal_approx(years, 1.0):
		return str(w.get("year", ""))
	return str(w.get("years", "")).format({"n": GameText.group_numbers("%.1f" % years)})


## The words of a trip that takes `secs` world-clock seconds.
static func words_of_seconds(secs: float) -> String:
	return words(days_of(secs))


static func validate() -> Array:
	var bad: Array = []
	var dat := data()
	if dat.is_empty():
		return ["travel_time.json: missing or unreadable"]
	var dpy := float(dat.get("days_per_year", 0.0))
	if dpy < 300.0 or dpy > 400.0:
		bad.append("travel_time.json: days_per_year must be 300 to 400")
	var modes: Variant = dat.get("modes", {})
	if typeof(modes) != TYPE_DICTIONARY:
		return bad + ["travel_time.json: modes must be a table"]
	for id in MODES:
		var m: Variant = (modes as Dictionary).get(id)
		if typeof(m) != TYPE_DICTIONARY or not (m as Dictionary).has("days_per_tile") or not (m as Dictionary).has("base_days"):
			bad.append("travel_time.json: the mode '%s' needs days_per_tile and base_days" % id)
			continue
		var r := float(m["days_per_tile"])
		var b := float(m["base_days"])
		if not is_finite(r) or not is_finite(b) or r < 0.0 or r > 1.0 or b < 0.0 or b > 30.0:
			bad.append("travel_time.json: the mode '%s' needs days_per_tile of 0 to 1 and base_days of 0 to 30" % id)
	for id in (modes as Dictionary):
		if str(id) not in MODES:
			bad.append("travel_time.json: '%s' is no mode of travel (%s)" % [id, ", ".join(PackedStringArray(MODES))])
	if not bad.is_empty():
		return bad
	for id in ["walk", "coach", "airship", "boat", "beacon", "waygate"]:
		if days_per_tile(id) <= 0.0:
			bad.append("travel_time.json: the mode '%s' must take some time a tile" % id)
	# the order of the ways to travel: on foot slowest, then the coach, the airship, the beacon
	if not (days_per_tile("airship") < days_per_tile("coach")):
		bad.append("travel_time.json: an airship must be quicker a tile than a coach")
	if not (days_per_tile("coach") < days_per_tile("walk")):
		bad.append("travel_time.json: a coach must be quicker a tile than walking (%.3f days a tile)" % days_per_tile("walk"))
	var quickest := 1.0   # the quickest mount there is, fully trained: still slower a tile than an airship
	for sp in GameMount.data().get("mounts", {}):
		var m: Dictionary = GameMount.data()["mounts"][sp]
		quickest = minf(quickest, minf(float(m.get("pace", 1.0)), float(m.get("trained_pace", m.get("pace", 1.0)))))
	if not (ride_days_per_tile(quickest) > days_per_tile("airship")):
		bad.append("travel_time.json: the quickest mount (pace %.2f) must still be slower a tile than an airship" % quickest)
	var on_foot := days("walk", 128000) / dpy
	if on_foot < 10.0 or on_foot > 30.0:
		bad.append("travel_time.json: walking across the 128,000-tile world should take 10 to 30 years, not %.1f" % on_foot)
	if not (days_per_tile("airship") < days_per_tile("boat") and days_per_tile("boat") < days_per_tile("walk")):
		bad.append("travel_time.json: a boat must be slower a tile than an airship and quicker than walking")
	if days_per_tile("beacon") > days_per_tile("airship"):
		bad.append("travel_time.json: a beacon must be no slower a tile than an airship")
	var cross := days("airship", 128000) / dpy
	if cross < 3.0 or cross > 8.0:
		bad.append("travel_time.json: crossing the 128,000-tile world by airship should take 3 to 8 years, not %.1f" % cross)
	var w: Variant = dat.get("words", {})
	if typeof(w) != TYPE_DICTIONARY:
		return bad + ["travel_time.json: words must be a table"]
	for k in WORDS:
		if str((w as Dictionary).get(k, "")).strip_edges() == "":
			bad.append("travel_time.json: words.%s is missing" % k)
	for k in ["days", "weeks", "months", "years"]:
		if not str((w as Dictionary).get(k, "")).contains("{n}"):
			bad.append("travel_time.json: words.%s must say {n}" % k)
	var db := int((w as Dictionary).get("days_below", 0))
	var wb := int((w as Dictionary).get("weeks_below", 0))
	if db < 2 or wb <= db or wb > 120:
		bad.append("travel_time.json: words needs days_below of at least 2 and weeks_below above it, at most 120")
	return bad
