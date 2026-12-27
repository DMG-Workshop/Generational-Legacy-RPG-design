## The minimap's ground, kept as the heir moves (rendering only): the colours of the tiles round them in a picture that wraps round (tile
## (x, z) is at pixel (x mod side, z mod side)), so a step asks only for the tiles that come into it, not for every tile of the picture again
## (some thousands: a third of a second each quarter of a second, the worst stutter of a ride). `margin` tiles beyond the picture are read
## ahead, those the heir is heading for first, `pump` reading at most so many tiles a frame. The picture is always whole: a tile of it
## that was not read ahead in time is read as it is asked for. A piece built or taken down shows at once; land whose places changed (a far town
## come up) is read again by `pump` before anything else, some frames' worth; and every kept tile is read again now and then. `reads` counts tiles, for the tests.
extends RefCounted

const MARGIN := 12
const AGAIN := 2        # kept tiles read again a frame when nothing else is to be read
const LOOKAHEAD := 400  # tiles listed at a time to be read ahead (some frames' worth)

var d: GameDynasty
var radius := 20
var reads := 0          # tiles read so far (tests)
var late := 0           # of them, tiles of the picture that were not read ahead in time, after the first picture (tests)
var _side := 0
var _ring: Image
var _known := PackedByteArray()   # 1 where the pixel holds its tile of the square round `_at`, 2 where what it holds may be out of date
var _stale: Array = []            # those tiles
var _at := Vector2i.ZERO
var _set := false
var _way := Vector2i.ZERO         # the way the heir last went
var _todo: Array = []             # tiles to read ahead
var _i := 0
var _rest := false                # every tile of the square is read
var _built := {}                  # what was built when last looked at
var _built_hash := 0
var _land := 0
var _roll := 0
var _changed := false             # a pixel changed since the last picture
var _colors := {}


func setup(dyn: GameDynasty, r: int) -> void:
	d = dyn
	radius = r
	_side = (r + MARGIN) * 2 + 1
	_ring = Image.create(_side, _side, false, Image.FORMAT_RGBA8)
	_known.resize(_side * _side)
	_known.fill(0)
	_built = d.built.duplicate()
	_built_hash = d.built.hash()
	_land = GameWorldGen.land_rev()


## The colour of a tile.
func _color(t: Vector2i) -> Color:
	var k := GameMiniMap.picture_kind(d, t.x, t.y)
	if not _colors.has(k):
		var standing: Dictionary = GameSandbox.data()["minimap"]
		var tiles: Dictionary = GameSandbox.data()["tiles"]["colors"]
		var c: Array = standing[k] if standing.has(k) else tiles.get(k, tiles.get("built", [0.5, 0.42, 0.3]))
		_colors[k] = Color(float(c[0]), float(c[1]), float(c[2]))
	return _colors[k]


func _slot(t: Vector2i) -> int:
	return posmod(t.y, _side) * _side + posmod(t.x, _side)


func _read(t: Vector2i) -> void:
	var c := _color(t)
	var x := posmod(t.x, _side)
	var z := posmod(t.y, _side)
	if not _changed and _ring.get_pixel(x, z).to_rgba32() != c.to_rgba32():
		_changed = true
	_ring.set_pixel(x, z, c)
	_known[z * _side + x] = 1
	reads += 1


func _within(t: Vector2i, r: int) -> bool:
	return absi(t.x - _at.x) <= r and absi(t.y - _at.y) <= r


## Brings the square to be round `to`: the pixels of the rows and columns it leaves now stand for the ones it enters, not read yet.
func _move(to: Vector2i) -> void:
	var r := radius + MARGIN
	var by := to - _at
	if not _set or maxi(absi(by.x), absi(by.y)) > r:
		_known.fill(0)
	else:
		for step in absi(by.x):
			var x := to.x + (r - step) * signi(by.x)
			for z in _side:
				_known[z * _side + posmod(x, _side)] = 0
		for step in absi(by.y):
			var z := posmod(to.y + (r - step) * signi(by.y), _side)
			for x in _side:
				_known[z * _side + x] = 0
	_way = by.sign()
	_at = to
	_todo = []
	_i = 0
	_rest = false


## Lists the next tiles to be read ahead: ring after ring out from the picture, on the sides the heir is heading for first.
func _list() -> void:
	_todo = []
	_i = 0
	for pass_no in 2:
		for q in range(radius + 1, radius + MARGIN + 1):
			for s in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var ahead: bool = (s.x != 0 and s.x == _way.x) or (s.y != 0 and s.y == _way.y)
				if ahead != (pass_no == 0):
					continue
				for i in range(-q, q + 1):
					var t: Vector2i = _at + (Vector2i(s.x * q, i) if s.x != 0 else Vector2i(i, s.y * q))
					if _known[_slot(t)] == 0:
						_todo.append(t)
			if _todo.size() >= LOOKAHEAD:
				return
	_rest = _todo.is_empty()


## Marks what changed under the kept tiles: a piece built or taken down is read again now (few), land whose places changed as it comes.
func _changes() -> void:
	var h := d.built.hash()
	if h != _built_hash:
		_built_hash = h
		for from in [d.built, _built]:
			for k in from:
				if d.built.get(k) != _built.get(k):
					var p := str(k).split(",")
					var t := Vector2i(int(p[0]), int(p[2]))
					if _within(t, radius + MARGIN):
						_read(t)
		_built = d.built.duplicate()
	var rev := GameWorldGen.land_rev()
	if rev != _land:
		var all := Rect2i(_at - Vector2i(radius + MARGIN, radius + MARGIN), Vector2i(_side, _side))
		for r in GameWorldGen.land_changes_since(_land):
			var part := (r as Rect2i).intersection(all)
			if part == all:   # (another land altogether: nothing of it is shown)
				_known.fill(0)
				_todo = []
				_i = 0
				_rest = false
				break
			for z in range(part.position.y, part.end.y):
				for x in range(part.position.x, part.end.x):
					var t := Vector2i(x, z)
					if _known[_slot(t)] == 1:
						_known[_slot(t)] = 2
						_stale.append(t)
		_land = rev


## Reads up to `most` tiles ahead of need, and starts none after `ms` milliseconds (0: no limit): call it each frame. Nothing before the
## first picture.
func pump(most: int, ms: float = 0.0) -> void:
	if not _set:
		return
	var left := most
	var deadline := Time.get_ticks_usec() + int(ms * 1000.0)
	while left > 0 and (ms <= 0.0 or left == most or Time.get_ticks_usec() < deadline):
		if not _stale.is_empty():
			var old: Vector2i = _stale.pop_back()
			if _known[_slot(old)] == 2 and _within(old, radius + MARGIN):
				_read(old)
				left -= 1
			continue
		if _i >= _todo.size():
			if not _rest:
				_list()
			if _todo.is_empty():
				break
		var t: Vector2i = _todo[_i]
		_i += 1
		if _known[_slot(t)] == 0:   # (a corner is on two sides)
			_read(t)
			left -= 1
	if _rest and _stale.is_empty():
		for k in mini(AGAIN, left):
			_roll = (_roll + 1) % (_side * _side)
			_read(_at + Vector2i(_roll % _side, _roll / _side) - Vector2i(radius + MARGIN, radius + MARGIN))


## The picture round a tile, a pixel a tile, north up, whole; null when it is the one given last.
func picture(centre: Vector2i) -> Image:
	var first := not _set
	var moved := first or centre != _at
	if moved:
		_move(centre)
		_set = true
	_changes()
	for z in range(centre.y - radius, centre.y + radius + 1):
		var row := posmod(z, _side) * _side
		var a := posmod(centre.x - radius, _side)
		if _known.find(0, row + a) >= row + mini(_side, a + radius * 2 + 1) and (a + radius * 2 + 1 <= _side or _known.find(0, row) >= row + a + radius * 2 + 1 - _side):
			continue   # (the row is read: seen without asking tile by tile)
		for x in range(centre.x - radius, centre.x + radius + 1):
			if _known[row + posmod(x, _side)] == 0:
				_read(Vector2i(x, z))
				if not first:
					late += 1
	if not moved and not _changed:
		return null
	_changed = false
	var n := radius * 2 + 1
	var out := Image.create(n, n, false, Image.FORMAT_RGBA8)
	var x0 := posmod(centre.x - radius, _side)
	var z0 := posmod(centre.y - radius, _side)
	var w0 := mini(n, _side - x0)
	var h0 := mini(n, _side - z0)
	for part in [[Rect2i(x0, z0, w0, h0), Vector2i.ZERO], [Rect2i(0, z0, n - w0, h0), Vector2i(w0, 0)], [Rect2i(x0, 0, w0, n - h0), Vector2i(0, h0)], [Rect2i(0, 0, n - w0, n - h0), Vector2i(w0, h0)]]:
		if (part[0] as Rect2i).has_area():
			out.blit_rect(_ring, part[0], part[1])
	return out
