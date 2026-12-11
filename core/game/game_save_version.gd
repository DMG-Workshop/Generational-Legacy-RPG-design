## Save versions: the number a save file carries, and the chain of steps that brings a save from an older
## game up to this one before it is read, one step per version, each tested. A save from a newer game is
## turned away rather than read wrongly. Logic only (GameSaves calls it before GameDynasty.from_dict).
class_name GameSaveVersion
extends RefCounted

## The version this game writes.
##   1: the dynasty between fights (every save from before versions were checked says 1).
##   2: a fight in progress may be saved with it, under "battle" (see GameDynasty.to_save).
const CURRENT := 2


## The version a save says it has: 1 when it says none (saves from before versions were checked), 0 when what it
## says is not a version (not a whole number from 1 up, or too big to be one), so it is never read.
static func of(d: Dictionary) -> int:
	var v = d.get("version", null)
	if v == null:
		return 1
	if typeof(v) == TYPE_INT:
		return v if v >= 1 and v <= CURRENT + 1000000 else 0
	if typeof(v) == TYPE_FLOAT and is_finite(v) and v == floorf(v) and v >= 1.0 and v <= float(CURRENT + 1000000):
		return int(v)
	return 0


## Whether this game can read the save: its version is a real one, and not from a newer game.
static func readable(d: Dictionary) -> bool:
	return of(d) >= 1 and of(d) <= CURRENT


## Upgrades `d` in place, step by step, to CURRENT. "" when it can be read, else why it cannot.
static func upgrade(d: Dictionary) -> String:
	var v := of(d)
	if v < 1:
		return GameMessages.text("life", "save_bad_version")
	if v > CURRENT:
		return GameMessages.text("life", "replay_newer")
	while v < CURRENT:
		match v:
			1:
				_to_2(d)
		v += 1
		d["version"] = v
	return ""


## 1 to 2: version 2 only adds a fight in progress, which no version 1 save holds, so nothing else moves.
static func _to_2(d: Dictionary) -> void:
	d.erase("battle")
