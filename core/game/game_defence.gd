## How well a place is defended (roadmap item 61): one pure sum of the lines that stand between raiders and what they came for.
## It knows no dynasty, no dice and no data file: the caller hands in what the place has (`parts`) and how much each thing counts
## (`rules`), so the family's home (GameRaids.defence_of, the rules in data/creatures/raids.json "defence") and later a town can
## share it.
##   parts: guards 0 to 1 (how full the watch of guards is), defenders [power, ...] (1 is a plain able fighter), walls and gates
##     (pieces standing, a damaged one counting for less), captain (how good a captain leads them, 0 with none)
##   rules: per_defender, defenders_max, walls_full, walls_max, gates_full, gates_max, gate_walls, per_captain, captain_max
## Each line stops a share of whoever gets past the others, so every one built helps, each a little less than the last, and only a full
## watch of guards ever reaches the whole.
class_name GameDefence
extends RefCounted

const LINES := ["guards", "defenders", "captain", "walls", "gates"]


## {share: 0 to 1, lines: {line: its own share, 0 to 1}}.
static func strength(parts: Dictionary, rules: Dictionary) -> Dictionary:
	var fighters := 0.0
	for p in parts.get("defenders", []):
		fighters += maxf(0.0, float(p))
	var walls := maxf(0.0, float(parts.get("walls", 0.0)))
	# a gate with no wall to stand in keeps nobody out
	var gates := maxf(0.0, float(parts.get("gates", 0.0))) if walls >= float(rules["gate_walls"]) else 0.0
	var lines := {
		"guards": clampf(float(parts.get("guards", 0.0)), 0.0, 1.0),
		"defenders": minf(float(rules["defenders_max"]), fighters * float(rules["per_defender"])),
		"captain": clampf(float(parts.get("captain", 0.0)) * float(rules["per_captain"]), 0.0, float(rules["captain_max"])),
		"walls": minf(1.0, walls / float(rules["walls_full"])) * float(rules["walls_max"]),
		"gates": minf(1.0, gates / float(rules["gates_full"])) * float(rules["gates_max"]),
	}
	var through := 1.0
	for k in LINES:
		through *= 1.0 - float(lines[k])
	return {"share": 1.0 - through, "lines": lines}


## The share a defence keeps against attackers of `force` (1 an ordinary band; 1.5 is half as strong again).
static func against(share: float, force: float) -> float:
	return clampf(share / maxf(0.01, force), 0.0, 1.0)


## Problems with a set of rules, one line each, each starting with `where`.
static func rule_errors(rules: Variant, where: String) -> Array:
	var bad: Array = []
	if typeof(rules) != TYPE_DICTIONARY:
		return ["%s is missing" % where]
	for k in ["per_defender", "defenders_max", "walls_max", "gates_max", "per_captain", "captain_max"]:
		if not GameLoad.is_num(rules.get(k)) or float(rules[k]) < 0.0 or float(rules[k]) >= 1.0:
			bad.append("%s.%s must be from 0 to under 1" % [where, k])
	for k in ["walls_full", "gates_full", "gate_walls"]:
		if not GameLoad.is_num(rules.get(k)) or float(rules[k]) < 1.0:
			bad.append("%s.%s must be 1 or more" % [where, k])
	return bad
