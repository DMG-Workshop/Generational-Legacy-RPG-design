## Whether a thing the open world's action bar offers can be done now, asked without doing it: "" when it can, else the very line doing it
## would say. The gamepad's and the phone's ring greys a slot by it (ui/play/quick_rings.gd). The rules stay where they are (GameForage,
## GameWoods, GameFishing, GameCamp, GameSmoke, GameCompanions); nothing here costs, draws or changes anything.
class_name GameSlots
extends RefCounted


static func why_not(sb: GameSandbox, id: String) -> String:
	var d := sb.d
	match id:
		"forage":
			if sb.space != "world":
				return GameForage.text("indoors")
			if sb.storey() > 0:
				return GameForage.text("upstairs")
			return GameForage.text("nothing") if GameForage.in_reach(d, sb.heir.x, sb.heir.y).is_empty() else ""
		"chop":
			if sb.space != "world":
				return GameWoods.text("indoors")
			if sb.storey() > 0:
				return GameWoods.text("upstairs")
			if d.battle != null:
				return GameWoods.text("fight")
			var t := GameWoods.nearest(d, sb.heir.x, sb.heir.y)
			return GameWoods.text("no_tree") if t.is_empty() else GameWoods.why_not(d, int(t["x"]), int(t["z"]))
		"fish":
			var r := sb.fish()   # (looks only: the panel is what fishes)
			return "" if bool(r["ok"]) else str(r["text"])
		"camp":
			return "" if GameCamp.active(sb) else GameCamp.why_not(sb)
		"smoke":
			return smoke(sb)
		"orders":
			return str(GameSandbox.data()["text"]["no_companions"]) if d.party.members.is_empty() else ""
	return ""


## Why no smoke pot can be broken here, or "" (GameSandbox.use_smoke asks this first).
static func smoke(sb: GameSandbox) -> String:
	var d := sb.d
	if sb.space != "world":
		return GameSmoke.text("indoors")
	if sb.storey() > 0:
		return GameSmoke.text("upstairs")
	if d.battle != null:
		return GameSmoke.text("fight")
	if GameSmoke.count(d.heir) <= 0:
		return GameSmoke.text("none", {"heir": d.heir.name})
	if GameSmoke.active(d) and GameSmoke.covers(d, sb.heir_point().x, sb.heir_point().y) and GameSmoke.left(d) > float(GameSmoke.data()["seconds"]) * 0.5:
		return GameSmoke.text("already", {"left": GameSmoke.clock_text(GameSmoke.left(d))})
	return ""
