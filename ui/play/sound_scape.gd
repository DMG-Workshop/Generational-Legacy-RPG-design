## What sounds where and when (the data is data/ui/soundscape.json): the music of a place, the beds of weather,
## night, town and dungeon that loop under it, the ground a footstep falls on, and the sounds of things that
## happen to the heir, read by comparing one snapshot of the world with the last. Pure functions of the dynasty
## and the open-world screen's sandbox: no node, no dice, nothing saved, nothing written to the dynasty. Sound
## (ui/play/sound.gd) owns the players and calls these.
extends RefCounted

const PATH := "res://data/ui/soundscape.json"

static var _cache: Dictionary = {}


static func data() -> Dictionary:
	if _cache.is_empty():
		_cache = GameData.load_json(PATH)
	return _cache


## Built data is forgotten (tests that change it).
static func forget() -> void:
	_cache = {}


# ---------------------------------------------------------------- the ground under a step

## The kind of ground a name stands for: a kind itself, an alias of one, else the default.
static func kind_of(name: String) -> String:
	var f: Dictionary = data()["footsteps"]
	if (f["kinds"] as Dictionary).has(name):
		return name
	return str(f["aliases"].get(name, f["default"]))


## The cue of a footstep on a kind of ground (any name kind_of knows).
static func step_cue(name: String) -> String:
	return str(data()["footsteps"]["kinds"][kind_of(name)])


## The ground the heir stands on, from the screen's sandbox: a room's floor, a dungeon's stone, water, a town's
## cobbles, snow while it snows, else the biome's. "grass" for anything unknown.
static func ground_kind(d: GameDynasty, sb: GameSandbox) -> String:
	var f: Dictionary = data()["footsteps"]
	var ctx := context(d, sb)
	if bool(ctx["dungeon"]):
		return kind_of(str(f["dungeon"]))
	if bool(ctx["indoors"]):
		return kind_of(str(f["indoors"]))
	if sb != null and sb.storey() > 0:
		return kind_of(str(f["upstairs"]))
	if bool(ctx["water"]):
		return kind_of(str(f["water"]))
	if bool(ctx["town"]):
		return kind_of(str(f["town"]))
	if str(ctx["precip"]) == "snow":
		return kind_of(str(f["snowing"]))
	return kind_of(str(f["biomes"].get(str(ctx["biome"]), f["default"])))


# ---------------------------------------------------------------- where the heir is

## Where the heir is, for the music and the beds: {fight, foes (the ids of those fought), indoors, dungeon, under (the land of the
## cavern in the underworld, "" elsewhere), town, biome, water, night, precip, fog, weather, feast (`feast`, under the open sky only)}. Without a sandbox (the text game's screens) the heir is in the open wilds of the plains.
static func context(d: GameDynasty, sb: GameSandbox) -> Dictionary:
	var look := GameDay.look(d)
	var ctx := {"fight": d.battle != null, "foes": foes(d), "indoors": false, "dungeon": false, "under": "", "town": false, "biome": "plains", "water": false,
		"night": bool(look["night"]), "precip": str(look["precip"]), "fog": float(look["fog"]), "weather": str(look["weather"])}
	if sb == null:
		return ctx
	if sb.space != "world":
		ctx["indoors"] = true
		if GameUnderworld.here(sb):
			ctx["dungeon"] = true
			ctx["under"] = str(GameUnderworld.cavern(sb)["land"])
		else:
			ctx["dungeon"] = GameDungeons.is_dungeon(sb.space)
		return ctx
	var t := GameWorldGen.tile(d, sb.heir.x, sb.heir.y)
	ctx["biome"] = str(t["biome"])
	ctx["water"] = bool(t["water"])
	ctx["town"] = _in_town(sb.heir.x, sb.heir.y)
	ctx["feast"] = feast(d, sb)
	return ctx


## The festival heard from where the heir stands under the sky: {track, level}, {} for none. Its tune (`scape.festival`: a home festival's `own`, else that
## of the far town's land) is at full within `near` tiles of the feast fire, dies away to `faint` at the town's wall and is lost `beyond` tiles outside it.
## Nobody plays while a host stands before the gate (GameTownAlarm.raided_feast).
static func feast(d: GameDynasty, sb: GameSandbox) -> Dictionary:
	var s: Dictionary = data()["scape"]["festival"]
	var at := sb.heir_point()
	for f in GameTownLife.fires(d):
		var place := str(f["place"])
		var wall := GameWalls.radius(place)
		var far := at.distance_to(Vector2(float(f["x"]) + 0.5, float(f["z"]) + 0.5))
		if far > wall + float(s["beyond"]) or GameTownAlarm.raided_feast(sb) == place:
			continue
		return {"track": feast_track(str(f["festival"]), str(GameWorldGen.tile(d, int(f["x"]), int(f["z"]))["biome"])), "level": feast_level(far, wall)}
	return {}


static func feast_track(festival: String, land: String) -> String:
	var s: Dictionary = data()["scape"]["festival"]
	return str(s["own"].get(festival, s["lands"].get(land, s["lands"]["plains"])))


## How loud the tune is `far` tiles from the fire of a town whose wall is `wall` tiles off, 0 to 1: it falls evenly to the ear.
static func feast_level(far: float, wall: float) -> float:
	var s: Dictionary = data()["scape"]["festival"]
	return pow(float(s["faint"]), clampf(inverse_lerp(float(s["near"]), maxf(float(s["near"]) + 1.0, wall), far), 0.0, 1.0))


## The ids of the foes of the fight going on; [] without one.
static func foes(d: GameDynasty) -> Array:
	return [] if d == null or d.battle == null else d.battle.enemies.map(func(e): return str(e.get("id", "")))


## The track of a fight: that of a foe with music of its own, else `usual`.
static func fight_track(d: GameDynasty, usual: String) -> String:
	return _fight(foes(d), usual)


static func _fight(ids: Array, usual: String) -> String:
	var own: Dictionary = data()["scape"]["foes"]
	for id in ids:
		if own.has(str(id)):
			return str(own[str(id)])
	return usual


## Whether a tile is in a town: the ground of a place that is a town, or a town's cleared ground.
static func _in_town(x: int, z: int) -> bool:
	if GameWalls.cleared(x, z):
		return true
	var id := GameSpaces.at_tile(x, z)
	if id == GameSpaces.root_id():
		return false
	return str(GameWorld.place(str(GameSpaces.space(id).get("place", ""))).get("type", "")) == "town"


# ---------------------------------------------------------------- music and beds

## The track for a place (a context): the fight's, a cavern's in the underworld, a dungeon's, a room's, a festival's, a town's, the night's in the wilds, else the biome's.
static func track(ctx: Dictionary) -> String:
	var s: Dictionary = data()["scape"]
	if bool(ctx["fight"]):
		return _fight(ctx.get("foes", []), str(s["fight"]))
	if str(ctx.get("under", "")) != "":
		return str(s["under"].get(str(ctx["under"]), s["dungeon"]))
	if bool(ctx["dungeon"]):
		return str(s["dungeon"])
	if bool(ctx["indoors"]):
		return str(s["indoors"])
	if not (ctx.get("feast", {}) as Dictionary).is_empty():
		return str(ctx["feast"]["track"])
	if bool(ctx["town"]):
		return str(s["town"])
	if bool(ctx["night"]):
		return str(s["night"])
	return str(s["biomes"].get(str(ctx["biome"]), s["default"]))


## How loud the place's track is, 0 to 1: a festival's by how near its fire is, any other at full.
static func track_level(ctx: Dictionary) -> float:
	var f: Dictionary = ctx.get("feast", {})
	return float(f["level"]) if not f.is_empty() and track(ctx) == str(f["track"]) else 1.0


static func _put(out: Dictionary, name: String, level: float) -> void:
	out[name] = maxf(float(out.get(name, 0.0)), clampf(level, 0.0, 1.0))


## The beds under the music, as {bed: level 0 to 1}, from the weather (GameDay.look: precipitation, fog), the biome's
## wind, the night, the town and the dungeon. Weather and night are quieter indoors.
static func beds(ctx: Dictionary) -> Dictionary:
	var a: Dictionary = data()["ambience"]
	var out := {}
	if bool(ctx["dungeon"]):
		for b in a["under"].get(str(ctx.get("under", "")), a["dungeon"]):
			_put(out, str(b[0]), float(b[1]))
		return out
	var weather := {}
	for b in a["precip"].get(str(ctx["precip"]), []):
		_put(weather, str(b[0]), float(b[1]))
	for b in a["weather"].get(str(ctx["weather"]), []):
		_put(weather, str(b[0]), float(b[1]))
	if float(ctx["fog"]) > float(a["fog"]["above"]):
		for b in a["fog"]["beds"]:
			_put(weather, str(b[0]), float(b[1]))
	if not bool(ctx["indoors"]):
		_put(weather, "wind", float(a["wind_biomes"].get(str(ctx["biome"]), 0.0)))
	var night := {}
	if bool(ctx["night"]) and not bool(ctx["indoors"]):
		var nb: Dictionary = a["night"]["biomes"]
		for b in nb.get(str(ctx["biome"]), a["night"]["default"]):
			_put(night, str(b[0]), float(b[1]) * (float(a["town_night"]) if bool(ctx["town"]) else 1.0))
	var muffle := float(a["indoors_muffle"]) if bool(ctx["indoors"]) else 1.0
	for src in [weather, night]:
		for k in src:
			if float(src[k]) > 0.0:
				_put(out, str(k), float(src[k]) * muffle)
	if bool(ctx["indoors"]):
		for b in a["indoors"]:
			_put(out, str(b[0]), float(b[1]))
	elif bool(ctx["town"]):
		for b in a["town"]:
			_put(out, str(b[0]), float(b[1]))
	return out


# ---------------------------------------------------------------- what happened

## What is read from the world to tell what happened since the last look: {heir, level, gold, bag, gear, quests, chasers, space, fight}.
static func snapshot(d: GameDynasty, sb: GameSandbox) -> Dictionary:
	var h := d.heir
	var chasers := 0
	var space := "world"
	if sb != null:
		space = sb.space
		for a in sb.creatures:
			if str(a.get("mode", "")) == "chase":
				chasers += 1
		for a in sb.denizens:
			if str(a.get("mode", "")) == "chase":
				chasers += 1
	return {"heir": h.id, "level": h.level, "gold": h.gold, "bag": h.inventory.size(),
		"gear": [str(h.equipment.get("weapon", "")), str(h.equipment.get("armor", "")), str(h.equipment.get("trinket", ""))],
		"quests": d.quests.done.size(), "chasers": chasers, "space": space, "fight": d.battle != null}


## The things that happened between two snapshots, in the order they are heard: door_open, door_close, pickup, coins,
## spend, equip, level_up, quest, alert, fight. Nothing for the first look ({}) or when the heir is another one
## (a succession is not a purchase).
static func events(prev: Dictionary, now: Dictionary) -> Array:
	var out: Array = []
	if prev.is_empty() or int(prev["heir"]) != int(now["heir"]):
		return out
	if str(prev["space"]) != str(now["space"]):
		if str(prev["space"]) == "world":
			out.append("door_open")
		elif str(now["space"]) == "world":
			out.append("door_close")
	if int(now["bag"]) > int(prev["bag"]):
		out.append("pickup")
	if int(now["gold"]) > int(prev["gold"]):
		out.append("coins")
	elif int(now["gold"]) < int(prev["gold"]):
		out.append("spend")
	for i in 3:
		if str(now["gear"][i]) != "" and str(now["gear"][i]) != str(prev["gear"][i]):
			out.append("equip")
			break
	if int(now["level"]) > int(prev["level"]):
		out.append("level_up")
	if int(now["quests"]) > int(prev["quests"]):
		out.append("quest")
	if bool(now["fight"]) and not bool(prev["fight"]):
		out.append("fight")
	elif int(now["chasers"]) > 0 and int(prev["chasers"]) == 0:
		out.append("alert")
	return out


# ---------------------------------------------------------------- the data

## Every cue and track the soundscape names, so nothing it plays is left out of the sounds' own check.
static func used_names() -> Array:
	var dat := data()
	var out: Array = []
	for k in ["click", "hover", "tab", "open", "close"]:
		out.append(str(dat["ui"][k]))
	out.append_array((dat["footsteps"]["kinds"] as Dictionary).values())
	out.append_array((dat["world"] as Dictionary).values())
	var s: Dictionary = dat["scape"]
	for k in ["fight", "dungeon", "indoors", "town", "night", "default"]:
		out.append(str(s[k]))
	out.append_array((s["biomes"] as Dictionary).values())
	out.append_array((s["under"] as Dictionary).values())
	out.append_array((s["foes"] as Dictionary).values())
	out.append_array((s["festival"]["own"] as Dictionary).values())
	out.append_array((s["festival"]["lands"] as Dictionary).values())
	var a: Dictionary = dat["ambience"]
	var lists: Array = [a["dungeon"], a["town"], a["indoors"], a["fog"]["beds"], a["night"]["default"]]
	lists.append_array((a["precip"] as Dictionary).values())
	lists.append_array((a["weather"] as Dictionary).values())
	lists.append_array((a["night"]["biomes"] as Dictionary).values())
	lists.append_array((a["under"] as Dictionary).values())
	for l in lists:
		for b in l:
			out.append(str(b[0]))
	if not (a["wind_biomes"] as Dictionary).is_empty():
		out.append("wind")
	return out


## Problems with the soundscape data against the sounds in `snd` (sound.json's data), one readable line each; [] when it is sound.
static func validate(snd: Dictionary) -> Array:
	var bad: Array = []
	var dat := data()
	for k in ["fx_voices", "bed_voices", "watch_seconds", "fade", "ui", "footsteps", "world", "scape", "ambience", "captions"]:
		if not dat.has(k):
			bad.append("soundscape.json: %s is missing" % k)
	if not bad.is_empty():
		return bad
	var cues: Dictionary = snd["cues"]
	var tracks: Dictionary = snd["tracks"]
	var bed_defs: Dictionary = snd["beds"]
	if int(dat["fx_voices"]) < 1 or int(dat["fx_voices"]) > 16 or int(dat["bed_voices"]) < 1 or int(dat["bed_voices"]) > 8:
		bad.append("soundscape.json: fx_voices must be 1 to 16 and bed_voices 1 to 8")
	if float(dat["watch_seconds"]) <= 0.0 or float(dat["watch_seconds"]) > 2.0:
		bad.append("soundscape.json: watch_seconds must be above 0 and at most 2")
	for k in ["music", "bed"]:
		if not dat["fade"].has(k) or float(dat["fade"][k]) < 0.0 or float(dat["fade"][k]) > 10.0:
			bad.append("soundscape.json: fade.%s must be 0 to 10 seconds" % k)
	for k in ["click", "hover", "tab", "open", "close"]:
		if not cues.has(str(dat["ui"].get(k, ""))):
			bad.append("soundscape.json: ui.%s is not a cue" % k)
	for k in ["hover_gap", "quiet_seconds"]:
		if not dat["ui"].has(k) or float(dat["ui"][k]) < 0.0 or float(dat["ui"][k]) > 10.0:
			bad.append("soundscape.json: ui.%s must be 0 to 10 seconds" % k)
	var f: Dictionary = dat["footsteps"]
	for k in f["kinds"]:
		if not cues.has(str(f["kinds"][k])):
			bad.append("soundscape.json: footsteps kind '%s' plays '%s', which is not a cue" % [k, f["kinds"][k]])
	if not (f["kinds"] as Dictionary).has(str(f["default"])):
		bad.append("soundscape.json: footsteps.default is not a kind")
	for k in f["aliases"]:
		if not (f["kinds"] as Dictionary).has(str(f["aliases"][k])):
			bad.append("soundscape.json: footsteps alias '%s' names '%s', which is not a kind" % [k, f["aliases"][k]])
		if (f["kinds"] as Dictionary).has(str(k)):
			bad.append("soundscape.json: footsteps alias '%s' is a kind already" % k)
	for k in ["water", "town", "dungeon", "indoors", "upstairs", "snowing"]:
		if not (f["kinds"] as Dictionary).has(str(f.get(k, ""))):
			bad.append("soundscape.json: footsteps.%s is not a kind" % k)
	for b in GameWorldGen.data()["biomes"]:
		if not f["biomes"].has(str(b)):
			bad.append("soundscape.json: footsteps has no ground for the biome '%s'" % b)
		if not dat["scape"]["biomes"].has(str(b)):
			bad.append("soundscape.json: scape has no track for the biome '%s'" % b)
	for b in f["biomes"]:
		if not (f["kinds"] as Dictionary).has(str(f["biomes"][b])):
			bad.append("soundscape.json: biome '%s' has the ground '%s', which is not a kind" % [b, f["biomes"][b]])
	for k in ["hear_tiles", "others_db", "far_db"]:
		if not f.has(k) or typeof(f[k]) not in [TYPE_INT, TYPE_FLOAT]:
			bad.append("soundscape.json: footsteps.%s must be a number" % k)
	if not bad.is_empty():
		return bad
	if float(f["gap"]) < 0.0 or float(f["gap"]) > 2.0 or float(f["alternate"]) < 0.0 or float(f["alternate"]) > 0.3:
		bad.append("soundscape.json: footsteps gap must be 0 to 2 seconds and alternate 0 to 0.3")
	for k in ["door_open", "door_close", "pickup", "coins", "spend", "equip", "level_up", "quest", "alert", "fight", "bell"]:
		if not cues.has(str(dat["world"].get(k, ""))):
			bad.append("soundscape.json: world.%s is not a cue" % k)
	if typeof(dat["world"].get("bell_far_db")) not in [TYPE_INT, TYPE_FLOAT] or float(dat["world"]["bell_far_db"]) > 0.0:
		bad.append("soundscape.json: world.bell_far_db must be a number of decibels, 0 or less")
	var s: Dictionary = dat["scape"]
	for k in ["under", "foes"]:
		if typeof(s.get(k)) != TYPE_DICTIONARY or (k == "under" and typeof(dat["ambience"].get(k)) != TYPE_DICTIONARY):
			return bad + ["soundscape.json: scape and ambience need the underworld's part (under) and scape the foes'"]
	for k in ["fight", "dungeon", "indoors", "town", "night", "default"]:
		if not tracks.has(str(s.get(k, ""))):
			bad.append("soundscape.json: scape.%s is not a track" % k)
	for b in s["biomes"]:
		if not tracks.has(str(s["biomes"][b])):
			bad.append("soundscape.json: scape biome '%s' plays '%s', which is not a track" % [b, s["biomes"][b]])
	for group in ["under", "foes"]:
		for k in s[group]:
			if not tracks.has(str(s[group][k])):
				bad.append("soundscape.json: scape.%s '%s' plays '%s', which is not a track" % [group, k, s[group][k]])
	var lands: Dictionary = GameUnderLand.data()["lands"]
	for group in ["scape", "ambience"]:
		for k in lands:
			if not dat[group]["under"].has(k):
				bad.append("soundscape.json: %s.under has nothing for the land '%s' of the underworld" % [group, k])
		for k in dat[group]["under"]:
			if not lands.has(k):
				bad.append("soundscape.json: %s.under lists '%s', which is no land of the underworld" % [group, k])
	for k in s["foes"]:
		if not GameData.creatures.any(func(c): return str(c["id"]) == str(k)):
			bad.append("soundscape.json: scape.foes lists '%s', which is not a creature" % k)
	bad.append_array(_feast_problems(s.get("festival"), tracks))
	var a: Dictionary = dat["ambience"]
	var lists: Array = [a["dungeon"], a["town"], a["indoors"], a["fog"]["beds"], a["night"]["default"]]
	lists.append_array((a["precip"] as Dictionary).values())
	lists.append_array((a["weather"] as Dictionary).values())
	lists.append_array((a["night"]["biomes"] as Dictionary).values())
	lists.append_array((a["under"] as Dictionary).values())
	for l in lists:
		for b in l:
			if typeof(b) != TYPE_ARRAY or (b as Array).size() != 2 or not bed_defs.has(str(b[0])) or float(b[1]) <= 0.0 or float(b[1]) > 1.0:
				bad.append("soundscape.json: an ambience entry %s must be [a bed, a level above 0 and at most 1]" % str(b))
	for k in a["precip"]:
		if not ["rain", "snow"].has(str(k)):
			bad.append("soundscape.json: ambience.precip lists '%s', which GameDay never gives" % k)
	for k in a["weather"]:
		if not GameData.world["weather"].any(func(w): return str(w["id"]) == str(k)):
			bad.append("soundscape.json: ambience.weather lists '%s', which is not a weather" % k)
	for k in a["wind_biomes"]:
		if not GameWorldGen.data()["biomes"].has(str(k)) or float(a["wind_biomes"][k]) <= 0.0 or float(a["wind_biomes"][k]) > 1.0:
			bad.append("soundscape.json: ambience.wind_biomes '%s' must be a biome with a level above 0 and at most 1" % k)
	for k in a["night"]["biomes"]:
		if not GameWorldGen.data()["biomes"].has(str(k)):
			bad.append("soundscape.json: ambience.night lists '%s', which is not a biome" % k)
	if not bed_defs.has("wind"):
		bad.append("soundscape.json: there is no 'wind' bed, which the biomes' wind plays")
	if float(a["fog"]["above"]) < 0.0 or float(a["fog"]["above"]) > 1.0:
		bad.append("soundscape.json: ambience.fog.above must be 0 to 1")
	for k in ["indoors_muffle", "town_night"]:
		if float(a[k]) < 0.0 or float(a[k]) > 1.0:
			bad.append("soundscape.json: ambience.%s must be 0 to 1" % k)
	var c: Dictionary = dat["captions"]
	for k in c["cues"]:
		if not cues.has(str(k)):
			bad.append("soundscape.json: a caption for '%s', which is not a cue" % k)
		if str(c["cues"][k]).strip_edges() == "":
			bad.append("soundscape.json: the caption for '%s' is empty" % k)
	for k in c["beds"]:
		if not bed_defs.has(str(k)):
			bad.append("soundscape.json: a caption for '%s', which is not a bed" % k)
	for k in bed_defs:
		if not c["beds"].has(str(k)):
			bad.append("soundscape.json: the bed '%s' has no caption" % k)
	if float(c["seconds"]) <= 0.0 or float(c["seconds"]) > 10.0 or int(c["max_lines"]) < 1 or int(c["max_lines"]) > 6 or str(c.get("creature", "")) == "":
		bad.append("soundscape.json: captions need seconds above 0 and at most 10, max_lines 1 to 6 and a creature line")
	return bad


static func _feast_problems(f: Variant, tracks: Dictionary) -> Array:
	if typeof(f) != TYPE_DICTIONARY or not (f as Dictionary).has_all(["near", "beyond", "faint", "own", "lands"]):
		return ["soundscape.json: scape.festival needs near, beyond, faint, own and lands"]
	var bad: Array = []
	if float(f["near"]) < 0.0 or float(f["near"]) > 20.0 or float(f["beyond"]) < 0.0 or float(f["beyond"]) > 40.0:
		bad.append("soundscape.json: scape.festival near must be 0 to 20 tiles and beyond 0 to 40")
	if float(f["faint"]) <= 0.0 or float(f["faint"]) > 1.0:
		bad.append("soundscape.json: scape.festival faint must be above 0 and at most 1")
	for group in ["own", "lands"]:
		for k in f[group]:
			if not tracks.has(str(f[group][k])):
				bad.append("soundscape.json: scape.festival.%s '%s' plays '%s', which is not a track" % [group, k, f[group][k]])
	var festivals: Dictionary = GameFestival.data()["festivals"]
	for k in festivals:
		if not str(k).begins_with("far_") and not f["own"].has(k):
			bad.append("soundscape.json: scape.festival.own has no tune for '%s'" % k)
	for k in f["own"]:
		if not festivals.has(k):
			bad.append("soundscape.json: scape.festival.own lists '%s', which is no festival" % k)
	for k in GameFestival.data()["lands"]:
		if not f["lands"].has(k):
			bad.append("soundscape.json: scape.festival.lands has no tune for the '%s'" % k)
	for k in f["lands"]:
		if not GameFestival.data()["lands"].has(k):
			bad.append("soundscape.json: scape.festival.lands lists '%s', which is no land" % k)
	return bad
