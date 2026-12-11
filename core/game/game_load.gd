## Reading saved values back whatever they hold: every from_dict / load path takes a field through one of these,
## so a damaged or hand-edited save (a number where a list belongs, a word where a number belongs, null, 1e300)
## loads as the default for that field instead of stopping the load with a script error, and a huge number never
## becomes a loop of that many steps. A value of the right kind passes through unchanged, so a good save loads
## exactly as before. Logic only.
class_name GameLoad
extends RefCounted

## The widest whole number a field is read as: far beyond any real count, and safe to add to.
const BIG := 1000000000000000


## `v` when it is a dictionary, else an empty one (or `def`).
static func dict(v: Variant, def: Dictionary = {}) -> Dictionary:
	return v if typeof(v) == TYPE_DICTIONARY else def.duplicate()


## `v` when it is an array, else an empty one.
static func arr(v: Variant) -> Array:
	return v if typeof(v) == TYPE_ARRAY else []


## The dictionaries in `v` (a list), in order; anything else in it is dropped.
static func dicts(v: Variant) -> Array:
	return arr(v).filter(func(x): return typeof(x) == TYPE_DICTIONARY)


## The text entries in `v` (a list), in order; anything else in it is dropped.
static func strs(v: Variant) -> Array:
	return arr(v).filter(func(x): return typeof(x) == TYPE_STRING)


## True for a finite number.
static func is_num(v: Variant) -> bool:
	return (typeof(v) == TYPE_INT) or (typeof(v) == TYPE_FLOAT and is_finite(v))


## `v` as a whole number between `lo` and `hi`, or `def` when it is not a finite number.
static func whole(v: Variant, def: int = 0, lo: int = -BIG, hi: int = BIG) -> int:
	if typeof(v) == TYPE_INT:
		return clampi(v, lo, hi)
	if typeof(v) == TYPE_FLOAT and is_finite(v):
		return int(clampf(v, float(lo), float(hi)))
	return def


## `v` as a number between `lo` and `hi`, or `def` when it is not a finite number.
static func num(v: Variant, def: float = 0.0, lo: float = -1e15, hi: float = 1e15) -> float:
	return clampf(float(v), lo, hi) if is_num(v) else def


## `v` when it is text, else `def`.
static func text(v: Variant, def: String = "") -> String:
	return v if typeof(v) == TYPE_STRING else def


## `v` when it is true or false, else `def`.
static func flag(v: Variant, def: bool = false) -> bool:
	return v if typeof(v) == TYPE_BOOL else def


## The entries of `v` (a dictionary) whose values are finite numbers, as they are; anything else is dropped.
static func nums(v: Variant) -> Dictionary:
	var out := {}
	var src := dict(v)
	for k in src:
		if is_num(src[k]):
			out[k] = src[k]
	return out
