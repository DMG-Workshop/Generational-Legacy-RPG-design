## The cracks of the Kindled Deep that burst (data/world/under_below.json: a land's `vents`, a landmark's `ring`, and `heat`). They are tiles of
## the ground (`uw_vent:<land>`, made by GameUnderLand), never on a way that is kept clear, but for the rings that lie round the three fires.
## Each group of cracks goes round in `beat` ticks of the sandbox: dark, then glowing and hissing for `glow` ticks, then bursting for `burst`.
## It is fair: an heir is told of them in words the first time they are near some, and no crack hurts a heir who has not been told and then had
## the whole of one warning. A burst takes a share of their health once and never the last of it. A route keeps off the cracks when there is
## another way, and a heir who walks by a route stops before one that is not dark until it is.
## When a crack bursts is read from the tick and the seed; only the wound is a change to the family (GameUnderworld.command `heat`).
class_name GameUnderHeat
extends RefCounted

const L := preload("res://core/game/game_under_land.gd")
const VENT := "uw_vent"


static func cfg(key: String) -> float:
	return float(L.data()["heat"][key])


static func is_vent(kind: String) -> bool:
	return kind.begins_with(VENT)


## Whether a band has any cracks.
static func in_band(band: String) -> bool:
	var dat := L.data()
	for ch in "".join(PackedStringArray(dat["bands"][band]["templates"][0])):
		if dat["lands"][str(dat["caverns"][ch]["land"])].has("vents"):
			return true
	return false


## Where in its turn a crack begins, 0 up to 1, in eighths: one number for a group of them, and one for each ring.
static func phase(sv: int, band: String, x: int, z: int) -> float:
	for s in L.layout(sv, band)["rings"]:
		if Vector2(s["at"] - Vector2i(x, z)).length() <= float(s["ring"][1]) + 0.01:
			return float(int(L.u([sv, "under_heat", band, str(s["id"])]) * 8.0)) / 8.0
	var n := int(cfg("group"))
	return float(int(L.u([sv, "under_heat", band, floori(float(x) / n), floori(float(z) / n)]) * 8.0)) / 8.0


## How far a crack of a phase is in its turn at a tick, 0 up to 1.
static func turn(tick: float, ph: float) -> float:
	return fposmod(tick / cfg("beat") + ph, 1.0)


## "dark", "glow" or "burst" for a share of a turn.
static func state(t: float) -> String:
	if t >= 1.0 - cfg("burst") / cfg("beat"):
		return "burst"
	return "glow" if t >= 1.0 - (cfg("burst") + cfg("glow")) / cfg("beat") else "dark"


static func state_at(sb: GameSandbox, x: int, z: int) -> String:
	return state(turn(float(sb.tick), phase(sb.d.seed_value, GameUnderworld.band(sb), x, z)))


static func _kind(sb: GameSandbox, t: Vector2i) -> String:
	return str(sb.interior.get(GameInterior.key(t.x, t.y), ""))


## The nearest crack within `near` tiles of the heir, NOWHERE for none.
static func near(sb: GameSandbox) -> Vector2i:
	var best := GameUnderworld.NOWHERE
	var best_d := cfg("near") + 0.01
	var r := ceili(cfg("near"))
	for dz in range(-r, r + 1):
		for dx in range(-r, r + 1):
			var t := sb.heir + Vector2i(dx, dz)
			if Vector2(dx, dz).length() < best_d and is_vent(_kind(sb, t)):
				best_d = Vector2(dx, dz).length()
				best = t
	return best


## Whether a tile is a crack, or has so many round it that nobody comes there but over one (looked for no farther than a few dozen tiles).
static func ringed(sb: GameSandbox, t: Vector2i) -> bool:
	if not in_band(GameUnderworld.band(sb)):
		return false
	if is_vent(_kind(sb, t)):
		return true
	var seen := {t: true}
	var queue: Array = [t]
	while not queue.is_empty() and seen.size() < 80:
		var at: Vector2i = queue.pop_back()
		if at == sb.heir:
			return false
		for s in L.SIDES:
			var q: Vector2i = at + s
			if not seen.has(q) and GameInterior.passable(sb.interior, q.x, q.y) and not is_vent(_kind(sb, q)):
				seen[q] = true
				queue.append(q)
	return queue.is_empty()


static func hint(sb: GameSandbox) -> String:
	return GameUnderworld.text("heat_hint") if near(sb) != GameUnderworld.NOWHERE else ""


## Whether a heir on a route waits before the next tile: a crack that is not dark, while the one they stand on is no crack.
static func holds(sb: GameSandbox) -> bool:
	return GameUnderworld.here(sb) and not sb.route.is_empty() and is_vent(_kind(sb, sb.route[0])) and not is_vent(_kind(sb, sb.heir)) and state_at(sb, sb.route[0].x, sb.route[0].y) != "dark"


## A tick below (GameUnderLife.tick): the warning, and the fire for a heir who stands on a crack as it bursts.
static func tick(sb: GameSandbox) -> void:
	var t := near(sb)
	if t == GameUnderworld.NOWHERE:
		return
	if sb.heat_told < 0:
		if state_at(sb, t.x, t.y) != "glow":
			return
		sb.heat_told = sb.tick
		sb.log.append({"kind": "dungeon", "text": GameUnderworld.text("heat_warn")})
		return
	if not is_vent(_kind(sb, sb.heir)) or state_at(sb, sb.heir.x, sb.heir.y) != "burst" or sb.tick - sb.heat_hurt < int(cfg("burst")) or sb.tick - sb.heat_told < int(cfg("glow")):
		return
	sb.heat_hurt = sb.tick
	for l in GameUnderworld.command(sb.d, {"do": "heat"})["lines"]:
		sb.log.append({"kind": "dungeon", "text": str(l)})


## The wound of a burst: never the last of the heir's health, and nothing to one who cannot be hurt. {ok, lines}.
static func burn(d: GameDynasty) -> Dictionary:
	var most := float(d.heir.max_hp())
	var hurt := clampi(roundi(most * cfg("hurt")), 0, maxi(0, d.heir.hp - maxi(1, ceili(most * cfg("leave")))))
	if d.heir.unkillable:
		hurt = 0
	d.heir.hp -= hurt
	return {"ok": true, "lines": [GameUnderworld.text("heat_burst" if hurt > 0 else "heat_spared", {"h": d.heir.name, "n": GameText.num(hurt)})]}


static func validate() -> Array:
	var bad: Array = []
	var dat := L.data()
	var h: Dictionary = dat.get("heat", {})
	for k in ["beat", "glow", "burst", "group", "hurt", "leave", "near"]:
		if float(h.get(k, 0.0)) <= 0.0:
			return ["under_below.json: heat.%s is missing" % k]
	if float(h["beat"]) < 2.0 * (float(h["glow"]) + float(h["burst"])):
		bad.append("under_below.json: the cracks must be dark at least half of the time")
	if float(h["glow"]) < 4.0:
		bad.append("under_below.json: the cracks burst without a fair warning")
	if float(h["hurt"]) > 0.25 or float(h["leave"]) >= 1.0:
		bad.append("under_below.json: a burst hurts too much")
	for id in dat["lands"]:
		if dat["lands"][id].has("vents") and (float(dat["lands"][id]["vents"].get("over", 0.0)) < 0.5 or float(dat["lands"][id]["vents"]["over"]) >= 1.0):
			bad.append("under_below.json: the cracks of %s are everywhere or nowhere" % id)
	for id in dat["landmarks"]:
		if dat["landmarks"][id].has("ring"):
			var r: Array = dat["landmarks"][id]["ring"]
			if r.size() != 2 or float(r[0]) < 1.5 or float(r[1]) <= float(r[0]) or float(r[1]) > 4.0:
				bad.append("under_below.json: the ring of %s must leave room to stand, and be no wider than 4 tiles" % id)
	return bad
