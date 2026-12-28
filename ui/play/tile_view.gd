## The open world drawn as tiles (roadmap item 3 of the open-world plan). The ground is split into square chunks of
## `chunk` tiles, each a TileMapLayer that is filled once from the generated world (GameWorldGen.tile) and kept while it is
## near the view; chunks beyond `keep` chunks of the view are freed. A tile's look is its kind: a biome, water, or the
## piece built on it (a built piece covers the ground). The atlas is one row of flat colours made in code (the colours are
## data, `tiles` in data/world/sandbox.json); sprite art later replaces `make_tileset` and nothing else. A rendering node:
## it reads the dynasty and draws, it never changes it. Chunk and kind rules are static so the tests need no scene. A storey
## above the ground is shown by `set_level`: the ground dims and that storey's pieces are drawn over it in layers of their own.
class_name TileView
extends Node2D

const LEAST := 0.4       # the least part of its share the ground beyond the screen gets in a busy frame (left_of)
const UiSettings := preload("res://ui/play/ui_settings.gd")
const RenderOrigin := preload("res://ui/play/render_origin.gd")

var d: GameDynasty
var org := Vector2i.ZERO  # the render origin (whole tiles, RenderOrigin): the layers and the view sit at (world - org), so float32 stays fine far from (0, 0); (0, 0) over the home
var rebases := 0          # times the origin moved (tests)
var layers := {}          # Vector2i chunk -> TileMapLayer
var tile_set: TileSet
var fills := 0            # chunks filled so far (for tests)
var fill_budget := 0      # most chunks one show_view may fill (0: no limit); the nearest to the view come first, the rest on the next calls (roadmap item 36)
var opening_ms := 0.0   # over 0 while the world opens behind its loading screen: the first view too is filled bit by bit, this long a frame
var staged := false       # the open world screen's view: what it shows is always filled at once, the margin beyond it is read ahead a few rows a frame (_show_staged)
var rows_read := 0        # rows of tiles read so far (tests)
const MARGIN_FRAMES := 60
const AHEAD := 12.0        # tiles on the way the view is going a margin chunk is judged by
var _going := Vector2.ZERO  # the way the view has been going, 1 long at a steady pace
var _centre_was := Vector2.ZERO
var _pace := 0            # rows of the margin (and a fill a chunk) a frame reads at least, whatever its time, so it is all there within two MARGIN_FRAMES
var _jumped := false      # the staged view is still filling the screen after such a jump
var _reads := {}          # Vector2i chunk -> what the seed says of its tiles, read so far (_read_rows); let go once the chunk is filled or no longer wanted
var _cleared := false   # set_interior dropped everything: the next show_view fills the screen whole (else it shows black where no chunk is yet)
var spent_ms := 0.0      # what this frame has already taken before the view is shown (`left_of`)
var waiting := 0          # chunks the last show_view wanted but left for later because of the budget
var interior_id := ""     # the interior shown instead of the open world ("" shows the world)
var interior := {}        # its cells, "x,z" -> floor, door, exit or wall (GameInterior.cells); nothing is drawn elsewhere
var dungeon: DungeonView = null   # a dungeon's floor in its own theme (GameDungeonArt), drawn in place of the chunks while the heir is in one
var level := 0            # the storey shown: 0 is the ground; above it the ground is dimmed and that storey's pieces are drawn over it
var uppers := {}          # Vector2i chunk -> TileMapLayer of the shown storey's pieces (empty cells where nothing is built)
var decor := {}           # Vector2i chunk -> TileMapLayer of what lies on the ground under the nodes: tones, tufts, flowers, a landmark (GameWilds, GameWildsSites)
var things := {}          # Vector2i chunk -> TileMapLayer of what stands on the ground: nodes (trees, herbs, bones, rock) and dug shafts
var roofs := {}           # Vector2i chunk -> TileMapLayer of the roofs seen from outside (a doll house's lid): shown on the ground floor only
var roof_steps := {}      # "x,z" -> how far a roof has lifted (GameReveal: 1 to steps; a roof not listed is whole)
var edges := {}           # Vector2i chunk -> TileMapLayer of the soft edges between kinds of ground and the foam along a shore (GroundArt), under the decor
var _season_rev := 0      # SeasonLook.rev this view's tile set is painted for
var shadows := {}         # Vector2i chunk -> TileMapLayer of the soft shadows under what stands on the ground (light from the north-west)
var glows := {}           # Vector2i chunk -> {Vector2i tile: glyph} of the standing things that shine at night (light.json glow.glyphs), for WorldLook
var _all: Array = []      # kinds(), made once
var _still := false       # whether the water holds its first frame (reduced motion)
var _heir_tile := Vector2i(-100000, -100000)
var _roofs_dirty := true
var _paved_rev := 0       # GameTraffic.paved_rev the kept chunks were drawn with (a road the house built since: drawn again)
var _road_lines: Array = []   # the house's built roads near the chunk being drawn
var _land_rev := 0        # GameWorldGen.land_rev() the kept chunks were drawn with (a far block's places loaded later: drawn again)

const JOINS := 16         # a wall's look by which sides have a wall or door beside it (N 1, E 2, S 4, W 8), the tiles after the kinds in the atlas
const ROOF_ALT := 100     # the alternative tile of a roof lifted k steps is ROOF_ALT + k (faded by k of `steps`)


static func settings() -> Dictionary:
	return GameSandbox.data()["tiles"]


## The kinds a tile can look like, in atlas order: the biomes, water, then the buildable pieces.
static func kinds() -> Array:
	var out: Array = GamePath.data()["terrain"].keys()
	out.append("water")
	for id in GameBuild.pieces():
		out.append(id)
	var nodes: Array = GameWorldGen.data()["nodes"].keys()
	nodes.sort()
	for n in nodes:
		out.append(n)   # what GameWorldGen puts on a tile: drawn over the ground in `things`
	out.append("dug")   # a shaft dug at the first depth, also in `things`
	out.append("person")   # someone standing in an interior (GamePeople)
	out.append("exit")   # an interior's way out (its floor, doors and walls use the floor, door and wall colours)
	out.append("deep")   # water over a bed well under the sea level (GameRelief.kind)
	out.append("snow")   # the high peaks
	out.append("ford")   # the shallows across a river (GameRelief.kind), walked
	out.append_array(GameWilds.glyph_ids())   # the look of the wilds: ground tones and decor, tree looks, landmarks (wilds.json)
	out.append_array(GameTraffic.glyph_ids())   # the paving and the decks of the roads the house builds (traffic.json)
	out.append_array(GameRoads.glyph_ids())   # the worn trails along the roads and the signpost (roads.json)
	out.append_array(GameDelve.glyph_ids())   # mines and caves: rock, floors, veins, ladders, chests; head frames and cave mouths (mining.json)
	return out


## Every glyph there is: those of sandbox.json and those of the wilds.
static func all_glyphs() -> Dictionary:
	var out: Dictionary = (settings().get("glyphs", {}) as Dictionary).duplicate()
	out.merge(GameWilds.glyphs())
	out.merge(GameTraffic.glyphs())
	out.merge(GameRoads.glyphs())
	out.merge(GameDelve.glyphs())
	return out


## The kind a tile is drawn as: the piece built on it, else deep or shallow water, snow on the high peaks, or its biome
## (GameRelief.kind).
static func kind_for(tile: Dictionary, built: String) -> String:
	if built != "":
		return built
	return GameRelief.kind(tile)


## The alternative tile a brightness step is drawn with: 0 is the colour as it is, then +1, -1, +2, -2 and so on, so a tile
## set in without an alternative is never shaded by mistake.
static func alt_for(step: int) -> int:
	if step == 0:
		return 0
	return absi(step) * 2 - (1 if step > 0 else 0)


## The alternative a tile is set with: the light step of bare ground (land only; water, anything built and anything that is
## not the open world's ground are not shaded).
func _alt_at(x: int, z: int, built: String, water: bool) -> int:
	if built != "" or water or interior_id != "":
		return 0
	return alt_for(GameRelief.step_at(d, x, z))


## The chunk a tile is in (floored, so negative tiles work).
static func chunk_of(x: int, z: int) -> Vector2i:
	var n := int(settings()["chunk"])
	return Vector2i(floori(float(x) / n), floori(float(z) / n))


## The chunks that cover a view centred on `centre` (in tiles) with `half` tiles each way, plus `keep` chunks all round.
static func wanted(centre: Vector2, half: Vector2, keep: int) -> Array:
	var lo := chunk_of(floori(centre.x - half.x), floori(centre.y - half.y))
	var hi := chunk_of(floori(centre.x + half.x), floori(centre.y + half.y))
	var out: Array = []
	for cz in range(lo.y - keep, hi.y + keep + 1):
		for cx in range(lo.x - keep, hi.x + keep + 1):
			out.append(Vector2i(cx, cz))
	return out


## The atlas: one `px` square of flat colour per kind, left to right, with a darker edge so the grid shows.
static func make_tileset() -> TileSet:
	var px := int(settings()["px"])
	var all := kinds()
	var img := Image.create(px * (all.size() + JOINS), px, false, Image.FORMAT_RGBA8)
	var colors: Dictionary = settings()["colors"]
	var glyphs: Dictionary = all_glyphs()
	for i in all.size():
		if glyphs.has(all[i]):
			_paint_glyph(img, i * px, px, SeasonLook.glyph(all[i], glyphs[all[i]]))   # a thing on the ground: clear but for its drawing
			continue
		var c := Color(float(colors[all[i]][0]), float(colors[all[i]][1]), float(colors[all[i]][2]))
		img.fill_rect(Rect2i(i * px, 0, px, px), c.darkened(0.12))
		img.fill_rect(Rect2i(i * px + 1, 1, px - 2, px - 2), c)
	_paint_joins(img, all.find("wall") * px, all.size() * px, px)
	var src := TileSetAtlasSource.new()
	src.texture = ImageTexture.create_from_image(img)
	src.set_meta("image", img)   # (a change of season paints its trees over: `_follow_light`)
	src.texture_region_size = Vector2i(px, px)
	var steps := int(GameRelief.setting("steps"))
	for i in all.size():
		src.create_tile(Vector2i(i, 0))
		for step in range(-steps, steps + 1):
			if step == 0:
				continue
			var alt := alt_for(step)
			src.create_alternative_tile(Vector2i(i, 0), alt)
			var m := GameRelief.light(step)
			src.get_tile_data(Vector2i(i, 0), alt).modulate = Color(m, m, m)
	for m in JOINS:
		src.create_tile(Vector2i(all.size() + m, 0))   # the wall joined every way there is, no alternatives
	var roof_i := all.find("roof")
	var lift := int(GameReveal.setting("steps"))
	for k in range(1, lift):
		src.create_alternative_tile(Vector2i(roof_i, 0), ROOF_ALT + k)
		src.get_tile_data(Vector2i(roof_i, 0), ROOF_ALT + k).modulate = Color(1, 1, 1, 1.0 - float(k) / float(lift))
	var ts := TileSet.new()
	ts.tile_size = Vector2i(px, px)
	ts.add_source(src, 0)
	ts.add_source(GroundArt.ground_source(all, UiSettings.reduced_motion()), 1)   # the ground in its variants, and water that moves
	return ts


## The wall at `from` (the wall's own tile) drawn again at `to` for each join mask: a side with no wall or door beside it gets an
## edge line (`wall_edge`), a side with one is open, so walls run on into each other and a corner is a corner.
static func _paint_joins(img: Image, from: int, to: int, px: int) -> void:
	var block := maxi(1, px / 8)
	var e: Array = settings().get("wall_edge", [0.2, 0.17, 0.15])
	var edge := Color(float(e[0]), float(e[1]), float(e[2]))
	for m in JOINS:
		var x0 := to + m * px
		img.blit_rect(img, Rect2i(from, 0, px, px), Vector2i(x0, 0))
		if m & 4:   # a wall to the south: the shadow row at the foot gives way to stone
			img.blit_rect(img, Rect2i(x0, px - 2 * block, px, block), Vector2i(x0, px - block))
		if not (m & 1):
			img.fill_rect(Rect2i(x0, 0, px, block), edge)
		if not (m & 4):
			img.fill_rect(Rect2i(x0, px - block, px, block), edge)
		if not (m & 2):
			img.fill_rect(Rect2i(x0 + px - block, 0, block, px), edge)
		if not (m & 8):
			img.fill_rect(Rect2i(x0, 0, block, px), edge)


## Which sides of a wall at (x, y, z) have a wall or a door beside them: N (z - 1) 1, E 2, S 4, W 8.
static func join_mask(dyn: GameDynasty, x: int, y: int, z: int) -> int:
	var m := 0
	for pair in [[1, 0, -1], [2, 1, 0], [4, 0, 1], [8, -1, 0]]:
		var k := GameBuild.kind_at(dyn, x + int(pair[1]), y, z + int(pair[2]))
		if k == "wall" or k == "door":
			m |= int(pair[0])
	return m


func _all_kinds() -> Array:
	if _all.is_empty():
		_all = kinds()
	return _all


## The atlas cell of a kind at a place: a wall joined to its neighbours, anything else its own tile.
func _coords(kind: String, x: int, y: int, z: int) -> Vector2i:
	var all := _all_kinds()
	if kind == "wall" and interior_id == "":
		return Vector2i(all.size() + join_mask(d, x, y, z), 0)
	return Vector2i(all.find(kind), 0)


## The kind a layer's cell shows (a joined wall is a wall), or "" for an empty cell.
static func cell_kind(layer: TileMapLayer, local: Vector2i) -> String:
	if layer.get_cell_source_id(local) < 0:
		return ""
	var all := kinds()
	var cx := layer.get_cell_atlas_coords(local).x
	return "wall" if cx >= all.size() else str(all[cx])


## Paints an 8 by 8 glyph into the atlas at x0, each pixel a block of px / 8 (a '.' or a character with no colour stays clear).
static func _paint_glyph(img: Image, x0: int, px: int, glyph: Dictionary) -> void:
	var rows: Array = glyph["rows"]
	var pal: Dictionary = glyph["palette"]
	var block := maxi(1, px / 8)
	for y in rows.size():
		var row := str(rows[y])
		for x in row.length():
			var ch := row.substr(x, 1)
			if not pal.has(ch):
				continue
			var c: Array = pal[ch]
			var col := Color(float(c[0]), float(c[1]), float(c[2]), float(c[3]) if c.size() > 3 else 1.0)
			img.fill_rect(Rect2i(x0 + x * block, y * block, block, block), col)


func setup(dyn: GameDynasty) -> void:
	d = dyn
	SeasonLook.follow(str(d.world.season()["id"]))
	SeasonLook.finish()
	_season_rev = SeasonLook.rev
	_reads.clear()
	_land_rev = GameWorldGen.land_rev()
	_paved_rev = GameTraffic.paved_rev(d)
	tile_set = make_tileset()
	_still = UiSettings.reduced_motion()
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST


## The season's colours and the shadows' fall, a little of each a frame (all now with `whole`).
func _follow_light(whole: bool) -> void:
	SeasonLook.follow(str(d.world.season()["id"]))
	if whole:
		SeasonLook.finish()
	SeasonLook.tick()
	GroundArt.light_shadows(SeasonLook.cast_step(GameDay.look(d)), whole or layers.is_empty())
	if _season_rev == SeasonLook.rev or not SeasonLook.settled():
		return
	_season_rev = SeasonLook.rev
	((tile_set.get_source(1) as TileSetAtlasSource).texture as ImageTexture).update(GroundArt.ground_image(_all_kinds()))
	var flat := tile_set.get_source(0) as TileSetAtlasSource
	var img: Image = flat.get_meta("image")
	var px := int(settings()["px"])
	var glyphs := all_glyphs()
	for id in SeasonLook.glyphs():
		var x0 := _all_kinds().find(id) * px
		if x0 >= 0:
			img.fill_rect(Rect2i(x0, 0, px, px), Color(0, 0, 0, 0))
			_paint_glyph(img, x0, px, SeasonLook.glyph(id, glyphs[id]))
	(flat.texture as ImageTexture).update(img)


## Keeps the chunks of a view (centre and half-size in tiles) and frees the others. `whole` (the view just after the heir was set
## down somewhere new: a flight, a coach, a waygate) fills every chunk on screen now, whatever the budget; only the margin waits.
func show_view(centre: Vector2, half: Vector2, whole: bool = false) -> void:
	_rebase(Vector2i.ZERO if interior_id != "" else RenderOrigin.next(org, centre.x, centre.y))
	if dungeon != null:
		return   # a dungeon is drawn whole
	_follow_light(whole)
	if interior_id == "":
		GameChunkStream.follow(d.seed_value, floori(centre.x), floori(centre.y))   # the land round the view is worked out ahead (nothing in a test)
	if _still != UiSettings.reduced_motion():
		_still = UiSettings.reduced_motion()   # the option changed: the water plays or holds
		GroundArt.set_still(tile_set.get_source(1), kinds(), _still)
	var want := wanted(centre, half, int(settings()["keep"]))
	var gone := centre - _centre_was
	_going = Vector2.ZERO if gone.length() > 4.0 else _going.lerp(gone.normalized(), 0.2)
	if _going.length() < 0.05:
		_going = Vector2.ZERO
	_centre_was = centre
	var fills_now := 0
	if _land_rev != GameWorldGen.land_rev():   # the places changed (a far block loaded): the kept chunks they reach are drawn again, now
		var n := int(settings()["chunk"])
		var changed := GameWorldGen.land_changes_since(_land_rev)
		_reads.clear()   # (what was read of the chunks to come may be of the land before)
		for c in layers.keys() if interior_id == "" else []:
			for r in changed:
				if Rect2i(c.x * n, c.y * n, n, n).grow(1).intersects(r):   # (a chunk's soft edges read the ring round it)
					_drop(c)
					if want.has(c):
						_fill(c)
						fills_now += 1
					break
		_land_rev = GameWorldGen.land_rev()
	var paved_now := GameTraffic.paved_rev(d) if interior_id == "" else _paved_rev
	if paved_now != _paved_rev:   # a road of the house's is finished: what is kept is drawn again
		_paved_rev = paved_now
		for c in layers.keys():
			_drop(c)
	var missing: Array = []
	for c in want:
		if not layers.has(c):
			missing.append(c)
	if staged and fill_budget > 0 and interior_id == "":
		_show_staged(missing, centre, half, whole or _cleared)
		_cleared = false
		for c in layers.keys():
			if not want.has(c):
				_drop(c)
		return
	if fill_budget > 0 and missing.size() > fill_budget:
		var mid := chunk_of(floori(centre.x), floori(centre.y))
		missing.sort_custom(func(a: Vector2i, b: Vector2i): return (a - mid).length_squared() < (b - mid).length_squared())   # nearest the middle first
	waiting = 0
	var on_screen := {}
	if whole or _cleared:
		for c in wanted(centre, half, 0):
			on_screen[c] = true
	for c in missing:
		if fill_budget > 0 and fills_now >= fill_budget and not on_screen.has(c):
			waiting += 1
			continue
		_fill(c)   # a new chunk gets its storey layer here when a storey is shown
		fills_now += 1
	_cleared = false
	for c in layers.keys():
		if not want.has(c):
			_drop(c)


## The missing chunks of the screen's view (`staged`): those the screen shows are filled now, whatever it takes, so nothing is ever seen
## to come late; the margin round it, which a walk reaches some seconds later, is read a few rows a frame, the first to come into view first, until `fill_ms` of
## the frame is spent (twice that for one half way in), and a chunk is filled once its rows are read (at most `fill_budget` a frame, none past the time but the first thing
## done). A margin chunk whose land a worker is about to bring is left till it is there. (A view that jumps to where
## nothing is kept without being told the heir was set down there, `whole`, comes in `fill_budget` chunks a frame, as it always did.)
## A wide margin (zoomed right out it is dozens of chunks, over which `fill_ms` alone would take many seconds) is there within two
## MARGIN_FRAMES all the same: a frame does its share of the rows whatever the time (`_pace`; one row, for the few chunks a walk brings).
func _show_staged(missing: Array, centre: Vector2, half: Vector2, whole: bool) -> void:
	var t0 := Time.get_ticks_usec()
	waiting = 0
	for c in _reads.keys():
		if not missing.has(c):
			_reads.erase(c)   # (it went out of the view before it was filled)
	if missing.is_empty():
		_pace = 0
		return
	var mid := chunk_of(floori(centre.x), floori(centre.y))
	missing.sort_custom(func(a: Vector2i, b: Vector2i): return (a - mid).length_squared() < (b - mid).length_squared())   # nearest the middle first
	var seen := {}
	for c in wanted(centre, half, 0):
		seen[c] = true
	if whole or layers.is_empty():
		_jumped = false
	elif not seen.keys().any(func(c: Vector2i) -> bool: return layers.has(c)):
		_jumped = true
	var rest: Array = []
	var worked := false
	var filled := 0
	for c in missing:
		if not seen.has(c):
			rest.append(c)
		elif (_jumped and filled >= fill_budget) or (opening_ms > 0.0 and worked and Time.get_ticks_usec() - t0 >= int(opening_ms * 1000.0)):
			waiting += 1
		else:
			_fill(c)
			filled += 1
			worked = true
	if waiting > 0:   # (what the screen shows first)
		waiting += rest.size()
		return
	_jumped = false
	if rest.is_empty():
		return
	var gap := {}   # how many tiles beyond the screen each begins, and will once the view has gone on as it goes: the first to be seen is read first
	for c in rest:
		gap[c] = minf(tiles_beyond(c, centre, half), tiles_beyond(c, centre + _going * AHEAD, half))
	rest.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return gap[a] < gap[b] if gap[a] != gap[b] else (a - mid).length_squared() < (b - mid).length_squared())
	var ms := float(settings().get("fill_ms", 0.0))
	var near := tiles_beyond(rest[0], centre, half) / float(settings()["chunk"])
	if gap[rest[0]] <= 0.0 and _going != Vector2.ZERO:
		ms *= clampf(3.0 - 2.0 * near, 1.0, 3.0)   # (a gallop: it is seen within the second, so more of this frame now, the more the nearer it is, rather than a whole chunk in one then)
	elif near < 0.5:
		ms *= 2.0
	var deadline := t0 + int(left_of(ms, spent_ms) * 1000.0)
	var n := int(settings()["chunk"])
	var left := 0   # (a chunk's rows, the ring round it, and its layers)
	for c in rest:
		left += n + 2 - (int(_reads[c]["rows"]) if _reads.has(c) else 0)
	_pace = maxi(_pace, left / MARGIN_FRAMES)
	var made := 0
	var did := 0
	for c in rest:
		if made >= fill_budget or (worked and did >= _pace and Time.get_ticks_usec() >= deadline) or land_coming(d.seed_value, c):
			waiting += 1
			continue
		var from := int(_reads[c]["rows"]) if _reads.has(c) else 0
		var whole_read := _read_rows(c, deadline, _pace - did)
		did += int(_reads[c]["rows"]) - from
		if whole_read and ((from > n and not worked) or did < _pace or Time.get_ticks_usec() < deadline):   # (`from` over `n`: read to the end in a frame before)
			_fill(c)
			made += 1
			did += 1
		else:
			waiting += 1   # (the rest of its rows, or its layers, next frame)
		worked = true


## How much of what a view shows (centre and half-size in tiles) is filled, 0 to 1.
func screen_share(centre: Vector2, half: Vector2) -> float:
	var seen := wanted(centre, half, 0)
	return float(seen.filter(func(c: Vector2i) -> bool: return layers.has(c)).size()) / maxf(1.0, float(seen.size()))


## What a frame gives to the ground beyond the screen: its share, less what the rest of the frame has already taken (a step, a creature come,
## a pane), but always LEAST of it, so a run of busy frames still gets on. What is not done now is done in the lighter frames after.
static func left_of(share: float, spent: float) -> float:
	return maxf(share * LEAST, share - maxf(spent, 0.0))


## How many tiles a chunk lies beyond a view (centre and half-size in tiles); 0 when it touches it.
static func tiles_beyond(c: Vector2i, centre: Vector2, half: Vector2) -> float:
	var n := float(settings()["chunk"])
	var lo := Vector2(c) * n - (centre + half)
	var hi := (centre - half) - Vector2(c + Vector2i.ONE) * n
	return maxf(maxf(maxf(lo.x, lo.y), maxf(hi.x, hi.y)), 0.0)


## Whether the land of a view's chunk or of one beside it (its edges and the look of its ground read a little way over) is on its way
## from a worker.
static func land_coming(seed_value: int, c: Vector2i) -> bool:
	if GameChunkStream.effective() != GameChunkStream.Mode.THREADED:
		return false
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			if GameChunkStream.coming(seed_value, c.x + dx, c.y + dz):
				return true
	return false


## Frees a kept chunk's layers.
func _drop(c: Vector2i) -> void:
	(layers[c] as TileMapLayer).queue_free()
	layers.erase(c)
	for group in [uppers, decor, things, roofs, edges, shadows]:
		if (group as Dictionary).has(c):
			(group[c] as TileMapLayer).queue_free()
			(group as Dictionary).erase(c)
	glows.erase(c)


## Shows a storey (0 is the ground). Above the ground, the ground tiles are dimmed by `below_shade` and the pieces built at that
## storey are drawn over them; going back to 0 puts the ground back and lets the storey's tiles go.
func set_level(n: int) -> void:
	var top := int(GameBuild.setting("max_storeys")) + 1   # one more for the roofs over the top storey
	n = clampi(n, 0, 0 if interior_id != "" else top)   # an interior has one floor
	if n == level:
		return
	level = n
	for c in uppers.keys():
		(uppers[c] as TileMapLayer).queue_free()
	uppers.clear()
	for c in things:
		(things[c] as TileMapLayer).visible = level == 0   # the ground's trees and shafts are not on a storey
	for c in decor:
		(decor[c] as TileMapLayer).visible = level == 0
	for c in roofs:
		(roofs[c] as TileMapLayer).visible = level == 0   # a storey is looked at from inside: no lid
	for c in shadows:
		(shadows[c] as TileMapLayer).visible = level == 0
	var shade := float(settings()["below_shade"]) if level > 0 else 1.0
	for c in layers:
		(layers[c] as TileMapLayer).modulate = Color(shade, shade, shade)
	for c in edges:
		(edges[c] as TileMapLayer).modulate = Color(shade, shade, shade)
	for c in layers:
		if level > 0:
			_fill_upper(c)


## Shows an interior's floor in place of the open world (`id` "" goes back to the world). Everything drawn is dropped and
## drawn again from the new cells at the next `show_view`.
func set_interior(id: String, cells: Dictionary) -> void:
	if id == interior_id:
		return
	interior_id = id
	interior = cells
	_cleared = true
	_reads.clear()
	for c in layers.keys():
		(layers[c] as TileMapLayer).queue_free()
	layers.clear()
	for c in uppers.keys():
		(uppers[c] as TileMapLayer).queue_free()
	uppers.clear()
	for c in decor.keys():
		(decor[c] as TileMapLayer).queue_free()
	decor.clear()
	for c in things.keys():
		(things[c] as TileMapLayer).queue_free()
	things.clear()
	for c in roofs.keys():
		(roofs[c] as TileMapLayer).queue_free()
	roofs.clear()
	for c in edges.keys():
		(edges[c] as TileMapLayer).queue_free()
	edges.clear()
	for c in shadows.keys():
		(shadows[c] as TileMapLayer).queue_free()
	shadows.clear()
	glows.clear()
	roof_steps.clear()
	level = 0   # an interior has one floor
	if dungeon != null:
		dungeon.queue_free()
		dungeon = null
	if id != "" and GameDungeons.is_dungeon(id):
		dungeon = DungeonView.new()
		dungeon.setup(d, id, cells)
		add_child(dungeon)


## Where a chunk's layers sit: its first tile's place in pixels (of the tile art), relative to the render origin.
func chunk_pos(c: Vector2i) -> Vector2:
	var n := int(settings()["chunk"])
	return Vector2(c.x * n - org.x, c.y * n - org.y) * float(int(settings()["px"]))


## Moves the render origin to `to`: every layer is put where it now belongs (nothing is drawn again).
func _rebase(to: Vector2i) -> void:
	if to == org:
		return
	org = to
	rebases += 1
	for group in [layers, uppers, decor, things, roofs, edges, shadows]:
		for c in group:
			(group[c] as TileMapLayer).position = chunk_pos(c)


## Places the view: the tile `centre` goes to the middle of `area` (the map's rectangle, top-left at `origin`), `cell` pixels a tile.
func place(origin: Vector2, area: Vector2, centre: Vector2, cell: float, light: float) -> void:
	var px := float(int(settings()["px"]))
	scale = Vector2(cell / px, cell / px)
	position = origin + area * 0.5 - Vector2(centre.x - float(org.x), centre.y - float(org.y)) * cell   # (the render origin's place: see `org`)
	modulate = Color(light, light, light)


## What the seed says of an open world chunk's tiles, read a row at a time until the clock passes `deadline` (Time.get_ticks_usec; -1
## none), `least` rows a call at least; true once all of it is read. `tile` (GameWorldGen.tile), `kind` (the ground's look), `step` (the relief's
## alternative of bare ground) and `ground` (what lies on bare ground) of each tile, and in `grid` the ground kinds with the ring of tiles
## round the chunk, for the soft edges. What is built, dug, felled or gathered is not in it: `_fill` asks that when it draws.
func _read_rows(c: Vector2i, deadline: int, least: int = 1) -> bool:
	var n := int(settings()["chunk"])
	var w := n + 2
	if not _reads.has(c):
		if n == GameWorldGen.SURF_SIDE:
			GameChunkStream.fill_now(d.seed_value, c.x, c.y)   # (the land of all its tiles together, unless it is kept: far cheaper than one by one)
		var tiles: Array = []
		tiles.resize(n * n)
		var ks := PackedStringArray()
		ks.resize(n * n)
		var gs := PackedStringArray()
		gs.resize(n * n)
		var ss := PackedInt32Array()
		ss.resize(n * n)
		var gr := PackedStringArray()
		gr.resize(w * w)
		_reads[c] = {"rows": 0, "tile": tiles, "kind": ks, "ground": gs, "step": ss, "grid": gr}
	var rd: Dictionary = _reads[c]
	var r := int(rd["rows"])
	if r > n:
		return true
	var tile_a: Array = rd["tile"]
	var kind_a: PackedStringArray = rd["kind"]
	var ground_a: PackedStringArray = rd["ground"]
	var step_a: PackedInt32Array = rd["step"]
	var grid: PackedStringArray = rd["grid"]
	while r <= n:
		if r == n:   # the tiles round the chunk, so an edge across a chunk's border is drawn from both sides
			for i in w:
				for pos in [Vector2i(i - 1, -1), Vector2i(i - 1, n), Vector2i(-1, i - 1), Vector2i(n, i - 1)]:
					var at: int = (pos.y + 1) * w + pos.x + 1
					if grid[at] == "":
						grid[at] = _ground_kind(c.x * n + pos.x, c.y * n + pos.y)
		else:
			for dx in n:
				var x := c.x * n + dx
				var z := c.y * n + r
				var j := r * n + dx
				var tile := GameWorldGen.tile(d, x, z)   # once for the ground and what stands on it
				var look := GameRelief.drawn(d.seed_value, x, z, tile)
				tile_a[j] = tile
				kind_a[j] = GameRelief.kind(look)
				grid[(r + 1) * w + dx + 1] = kind_a[j]
				step_a[j] = 0 if bool(tile["water"]) else alt_for(GameRelief.step_at(d, x, z))
				ground_a[j] = _ground_decor(x, z, look)
		r += 1
		rows_read += 1
		least -= 1
		if least <= 0 and deadline >= 0 and Time.get_ticks_usec() >= deadline:
			break
	rd["rows"] = r
	rd["kind"] = kind_a
	rd["ground"] = ground_a
	rd["step"] = step_a
	rd["grid"] = grid
	return r > n


func _fill(c: Vector2i) -> void:
	var n := int(settings()["chunk"])
	var rd := {}
	if interior_id == "":
		_read_rows(c, -1)
		rd = _reads[c]
		_reads.erase(c)
	var layer := TileMapLayer.new()
	layer.tile_set = tile_set
	layer.position = chunk_pos(c)
	add_child(layer)
	var all := _all_kinds()
	_road_lines = GameTraffic.paved_in(d, Rect2i(c * n, Vector2i(n, n))) if interior_id == "" else []
	var over: TileMapLayer = null
	var under: TileMapLayer = null
	var rim: TileMapLayer = null
	var cast: TileMapLayer = null
	var shining := {}
	var w := n + 2
	var grid: PackedStringArray = rd.get("grid", PackedStringArray())   # the ground kind of each tile of the chunk and the ring of tiles round it, for the soft edges
	var dug_any := d.mine.has(GameWorldGen.MINE_SITE)
	var cols := {}   # a kind -> its column in the atlas
	var alts := PackedInt32Array()
	var covered_tiles := PackedByteArray()
	if interior_id == "":
		rim = _overlay_layer(layer.position, true)   # between the ground and what lies on it
		edges[c] = rim
		cast = _overlay_layer(layer.position, level == 0)
		shadows[c] = cast
		glows[c] = shining
		alts.resize(n * n)
		covered_tiles.resize(n * n)
		under = TileMapLayer.new()
		under.tile_set = tile_set
		under.position = layer.position
		under.visible = level == 0
		add_child(under)
		decor[c] = under
		over = TileMapLayer.new()
		over.tile_set = tile_set
		over.position = layer.position
		over.visible = level == 0
		add_child(over)
		things[c] = over
		var lid := TileMapLayer.new()
		lid.tile_set = tile_set
		lid.position = layer.position
		lid.visible = level == 0
		add_child(lid)
		roofs[c] = lid
	for dz in n:
		for dx in n:
			var x := c.x * n + dx
			var z := c.y * n + dz
			if interior_id != "":
				var ik := _kind_at(x, z)
				if ik != "":
					layer.set_cell(Vector2i(dx, dz), 0, Vector2i(all.find(ik), 0))
				continue
			var j := dz * n + dx
			var tile: Dictionary = rd["tile"][j]
			var built := GameBuild.kind_at(d, x, GameBuild.SURFACE, z)
			var alt: int = rd["step"][j] if built == "" else 0
			_set_ground(layer, Vector2i(dx, dz), rd["kind"][j] if built == "" else built, x, z, alt)
			alts[dz * n + dx] = alt
			covered_tiles[dz * n + dx] = 1 if built != "" else 0
			var ground: String = rd["ground"][j] if built == "" else ""
			if built == "" and not _road_lines.is_empty():
				ground = _paved_over(ground, x, z)   # (dynasty state: asked as it is drawn, never read ahead)
			if ground != "":
				if not cols.has(ground):
					cols[ground] = all.find(ground)
				under.set_cell(Vector2i(dx, dz), 0, Vector2i(cols[ground], 0))
			var thing := _thing_from(tile, built, x, z, dug_any)
			if thing != "":
				if not cols.has(thing):
					cols[thing] = all.find(thing)
				over.set_cell(Vector2i(dx, dz), 0, Vector2i(cols[thing], 0))
			if thing == "" and ground == "":
				if not d.built.is_empty() and GameReveal.roofed(d, x, z):
					_set_roof(Vector2i(x, z), c)
				continue
			var shape := _shadow_shape(thing, ground)
			if shape != "":
				cast.set_cell(Vector2i(dx, dz), 1, GroundArt.shadow_cell(shape))
			var shine := _shining(thing, ground)
			if shine != "":
				shining[Vector2i(x, z)] = shine
			if not d.built.is_empty() and GameReveal.roofed(d, x, z):
				_set_roof(Vector2i(x, z), c)
	if interior_id == "":
		for dz in n:
			for dx in n:
				if covered_tiles[dz * n + dx] == 0:
					var i := (dz + 1) * w + dx + 1
					_set_edge(rim, Vector2i(dx, dz), grid[i], [grid[i - w], grid[i - w + 1], grid[i + 1], grid[i + w + 1], grid[i + w], grid[i + w - 1], grid[i - 1], grid[i - w - 1]], alts[dz * n + dx])
	layers[c] = layer
	fills += 1
	if level > 0:
		var shade := float(settings()["below_shade"])
		layer.modulate = Color(shade, shade, shade)
		if rim != null:
			rim.modulate = Color(shade, shade, shade)
		_fill_upper(c)


## A layer over the chunk's ground for the soft edges or the shadows (the overlay tile set).
func _overlay_layer(at: Vector2, shown: bool) -> TileMapLayer:
	var l := TileMapLayer.new()
	l.tile_set = GroundArt.overlay_set()
	l.position = at
	l.visible = shown
	add_child(l)
	return l


## Sets a ground tile: in the variants atlas (source 1) when the kind has a look in ground.json, else the flat one.
func _set_ground(layer: TileMapLayer, local: Vector2i, kind: String, x: int, z: int, alt: int) -> void:
	if interior_id == "" and GroundArt.has_kind(kind):
		layer.set_cell(local, 1, GroundArt.cell_for(_all_kinds(), kind, x, z), alt)
	else:
		layer.set_cell(local, 0, _coords(kind, x, GameBuild.SURFACE, z), alt)


## The ground kind a tile is drawn as, whatever is built on it.
func _ground_kind(x: int, z: int) -> String:
	return GameRelief.kind(GameRelief.drawn(d.seed_value, x, z, GameWorldGen.ground(d, x, z)))


## Sets (or clears) a tile's soft edge from the ground kinds round it, clockwise from the north: n, ne, e, se, s, sw, w, nw.
func _set_edge(rim: TileMapLayer, local: Vector2i, kind: String, ring: Array, alt: int) -> void:
	var same := true
	for k in ring:
		if k != kind:
			same = false
			break
	var e := Vector2i(-1, -1)
	if not same:
		e = GroundArt.edge_for(kind, {"n": ring[0], "ne": ring[1], "e": ring[2], "se": ring[3], "s": ring[4], "sw": ring[5], "w": ring[6], "nw": ring[7]})
	if e.x < 0:
		rim.erase_cell(local)
	else:
		rim.set_cell(local, 0, e, alt)


## The shadow shape of what stands on a tile (its node, else what lies on the ground), "" for none.
static func _shadow_shape(thing: String, ground: String) -> String:
	var s := GroundArt.shadow_of(thing) if thing != "" else ""
	if s == "" and ground != "":
		s = GroundArt.shadow_of(ground)
	return s


## The glyph on a tile that shines at night, "" for none.
static func _shining(thing: String, ground: String) -> String:
	var glow: Dictionary = GroundArt.light_data()["glow"]["glyphs"]
	if thing != "" and glow.has(thing):
		return thing
	if ground != "" and glow.has(ground):
		return ground
	return ""


## Draws (or clears) the roof over a column in its chunk's lid layer, lifted as far as `roof_steps` says.
func _set_roof(cell: Vector2i, c: Vector2i) -> void:
	if not roofs.has(c):
		return
	var n := int(settings()["chunk"])
	var local := Vector2i(cell.x - c.x * n, cell.y - c.y * n)
	var layer: TileMapLayer = roofs[c]
	var step := int(roof_steps.get("%d,%d" % [cell.x, cell.y], 0))
	if not GameReveal.roofed(d, cell.x, cell.y) or step >= int(GameReveal.setting("steps")):
		layer.erase_cell(local)
	else:
		layer.set_cell(local, 0, Vector2i(kinds().find("roof"), 0), 0 if step == 0 else ROOF_ALT + step)


## Tells the view where the heir is (tiles): the roofs near them lift, those far off go back on. Only does work when the heir's tile
## changes or something was built or taken down.
func set_heir(x: float, z: float) -> void:
	if interior_id != "" or level != 0:
		return
	var t := Vector2i(floori(x), floori(z))
	if t == _heir_tile and not _roofs_dirty:
		return
	_heir_tile = t
	_roofs_dirty = false
	var want := GameReveal.roof_steps(d, float(t.x) + 0.5, float(t.y) + 0.5)
	var changed: Array = []
	for k in roof_steps:
		if int(want.get(k, 0)) != int(roof_steps[k]):
			changed.append(k)
	for k in want:
		if int(roof_steps.get(k, 0)) != int(want[k]):
			changed.append(k)
	roof_steps = want
	for k in changed:
		var parts := str(k).split(",")
		var cell := Vector2i(int(parts[0]), int(parts[1]))
		_set_roof(cell, chunk_of(cell.x, cell.y))


## Whether a column is under a roof that is whole (what is under it is not seen: the screen draws nobody there).
func covered(x: int, z: int) -> bool:
	return interior_id == "" and level == 0 and not roof_steps.has("%d,%d" % [x, z]) and not d.built.is_empty() and GameReveal.roofed(d, x, z)


## The pieces of the shown storey in a chunk, as a layer over the ground's: a tile where something is built, none elsewhere.
func _fill_upper(c: Vector2i) -> void:
	var n := int(settings()["chunk"])
	var layer := TileMapLayer.new()
	layer.tile_set = tile_set
	layer.position = chunk_pos(c)
	add_child(layer)
	var all := kinds()
	for dz in n:
		for dx in n:
			var kind := GameBuild.kind_at(d, c.x * n + dx, GameBuild.SURFACE - level, c.y * n + dz)
			if kind != "":
				layer.set_cell(Vector2i(dx, dz), 0, _coords(kind, c.x * n + dx, GameBuild.SURFACE - level, c.y * n + dz))
	uppers[c] = layer


## What stands on a tile: its node (a tree, herb patch, bone pile or outcrop) unless it has been gathered or something is built
## there, else a shaft dug at the first depth, else nothing.
## (`dug_any` false says nothing was dug from the open world, so it is not asked tile by tile.)
func _thing_from(tile: Dictionary, built: String, x: int, z: int, dug_any: bool = true) -> String:
	if built != "":
		return ""
	var node: Dictionary = tile.get("node", {})
	if not node.is_empty() and not bool(tile.get("water", false)):
		var look := GameWoods.look_of(d, x, z, tile)   # the node's own glyph, a tree's species, a felled tree's stump or sapling
		if look != "":
			return look
	if interior_id == "":
		var way := GameDelve.entrance_at(d, x, z)
		if not way.is_empty():
			return {"shaft": "mine_head", "adit": "mine_adit"}.get(str(way["kind"]), "cave_mouth")   # the family's mine, or a cave mouth
	if dug_any and GameMine.is_dug(d, GameWorldGen.MINE_SITE, x, 0, z):
		return "dug"
	if interior_id == "" and not GameRoads.post_at(d, x, z).is_empty():
		return "signpost"   # a signpost beside the road (GameRoads.posts)
	return ""


## What lies on a tile's ground, under its node: a landmark's glyph, else a tone or decoration of the wilds, nothing where
## something is built.
func _decor_from(tile: Dictionary, built: String, x: int, z: int) -> String:
	if built != "":
		return ""
	return _paved_over(_ground_decor(x, z, GameRelief.drawn(d.seed_value, x, z, tile)), x, z)


## What lies on a tile once the roads the house built are laid over it: over all but a landmark.
func _paved_over(ground: String, x: int, z: int) -> String:
	if _road_lines.is_empty() or interior_id != "" or GameWildsSites.glyph_at(d, x, z) != "":
		return ground
	var paving := GameTraffic.glyph_at(d, _road_lines, x, z)
	return ground if paving == "" else paving


## What the seed lays on a tile with nothing built: a landmark, a trail or what grows there, `look` being the tile as it is drawn (GameRelief.drawn).
func _ground_decor(x: int, z: int, look: Dictionary) -> String:
	var site := GameWildsSites.glyph_at(d, x, z)
	if site != "":
		return site
	var trail := GameRoads.trail_at(d, x, z) if interior_id == "" else ""
	if trail != "":
		return trail   # a road's worn trail lies over the ground's own tones
	return GameWilds.ground_glyph(d.seed_value, look)   # (what grows on the ground as it is drawn)


func _thing_at(x: int, z: int) -> String:
	if interior_id != "":
		return ""
	return _thing_from(GameWorldGen.tile(d, x, z), GameBuild.kind_at(d, x, GameBuild.SURFACE, z), x, z)


func _kind_at(x: int, z: int) -> String:
	if interior_id != "":
		return str(interior.get("%d,%d" % [x, z], ""))   # nothing where the interior has no cell
	return kind_for(GameRelief.drawn(d.seed_value, x, z, GameWorldGen.tile(d, x, z)), GameBuild.kind_at(d, x, GameBuild.SURFACE, z))


## Redraws one tile (after something is built or taken down there), when its chunk is kept.
func refresh_cell(x: int, z: int, spread: bool = true) -> void:
	if dungeon != null:
		dungeon.refresh_cell(x, z)
		return
	if spread and interior_id == "":
		for off in [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]:
			var k := GameBuild.kind_at(d, x + off.x, GameBuild.SURFACE, z + off.y)
			var ku := GameBuild.kind_at(d, x + off.x, GameBuild.SURFACE - level, z + off.y) if level > 0 else ""
			if k == "wall" or ku == "wall":
				refresh_cell(x + off.x, z + off.y, false)   # a wall beside joins to this one
	var c := chunk_of(x, z)
	if not layers.has(c):
		return
	var n := int(settings()["chunk"])
	_road_lines = GameTraffic.paved_in(d, Rect2i(x, z, 1, 1)) if interior_id == "" else []
	var here := _kind_at(x, z)
	var local := Vector2i(x - c.x * n, z - c.y * n)
	if here == "":
		(layers[c] as TileMapLayer).erase_cell(local)
	else:
		var wet := interior_id == "" and bool(GameWorldGen.tile(d, x, z)["water"])
		var built_here := GameBuild.kind_at(d, x, GameBuild.SURFACE, z) if interior_id == "" else "interior"
		var alt_here := _alt_at(x, z, built_here, wet)
		_set_ground(layers[c], local, here, x, z, alt_here)
		if edges.has(c) and interior_id == "":
			if built_here != "":
				(edges[c] as TileMapLayer).erase_cell(local)   # a built piece covers the ground, edges and all
			else:
				var ring: Array = []
				for off in [Vector2i(0, -1), Vector2i(1, -1), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1), Vector2i(-1, 1), Vector2i(-1, 0), Vector2i(-1, -1)]:
					ring.append(_ground_kind(x + off.x, z + off.y))
				_set_edge(edges[c], local, _ground_kind(x, z), ring, alt_here)
	if edges.has(c) and here == "":
		(edges[c] as TileMapLayer).erase_cell(local)
	if decor.has(c):
		var ground := "" if interior_id != "" else _decor_from(GameWorldGen.tile(d, x, z), GameBuild.kind_at(d, x, GameBuild.SURFACE, z), x, z)
		if ground == "":
			(decor[c] as TileMapLayer).erase_cell(local)
		else:
			(decor[c] as TileMapLayer).set_cell(local, 0, Vector2i(kinds().find(ground), 0))
	if things.has(c):
		var thing := _thing_at(x, z)
		if thing == "":
			(things[c] as TileMapLayer).erase_cell(local)
		else:
			(things[c] as TileMapLayer).set_cell(local, 0, Vector2i(kinds().find(thing), 0))
	if shadows.has(c):
		var cast: TileMapLayer = shadows[c]
		var ground_now := "" if interior_id != "" else _decor_from(GameWorldGen.tile(d, x, z), GameBuild.kind_at(d, x, GameBuild.SURFACE, z), x, z)
		var thing_now := _thing_at(x, z)
		var shape := _shadow_shape(thing_now, ground_now)
		if shape == "":
			cast.erase_cell(local)
		else:
			cast.set_cell(local, 1, GroundArt.shadow_cell(shape))
		var shine := _shining(thing_now, ground_now)
		if shine == "":
			(glows[c] as Dictionary).erase(Vector2i(x, z))
		else:
			(glows[c] as Dictionary)[Vector2i(x, z)] = shine
	if roofs.has(c) and interior_id == "":
		_set_roof(Vector2i(x, z), c)
		_roofs_dirty = true
	if level > 0 and uppers.has(c):
		var kind := GameBuild.kind_at(d, x, GameBuild.SURFACE - level, z)
		if kind == "":
			(uppers[c] as TileMapLayer).erase_cell(local)
		else:
			(uppers[c] as TileMapLayer).set_cell(local, 0, _coords(kind, x, GameBuild.SURFACE - level, z))


static func validate() -> Array:
	var bad: Array = []
	var s: Dictionary = settings() if GameSandbox.data().has("tiles") else {}
	for k in ["px", "chunk", "keep", "colors", "below_shade"]:
		if not s.has(k):
			bad.append("sandbox.json: tiles.%s is missing" % k)
	if not bad.is_empty():
		return bad
	if int(s["px"]) < 4 or int(s["chunk"]) < 4 or int(s["keep"]) < 0:
		bad.append("sandbox.json: tiles px and chunk must be at least 4 and keep 0 or more")
	if int(s.get("fills_per_frame", 0)) < 0:
		bad.append("sandbox.json: tiles.fills_per_frame must be 0 (no limit) or more")
	if float(s.get("fill_ms", 1.0)) <= 0.0:
		bad.append("sandbox.json: tiles.fill_ms must be above 0")
	if float(s["below_shade"]) <= 0.0 or float(s["below_shade"]) > 1.0:
		bad.append("sandbox.json: tiles.below_shade must be above 0 and at most 1")
	var glyphs: Dictionary = all_glyphs()
	for k in glyphs:
		if not kinds().has(k):
			bad.append("sandbox.json: tiles.glyphs has '%s', which is not a kind" % k)
			continue
		var g: Dictionary = glyphs[k]
		if not g.has("rows") or not g.has("palette") or typeof(g["rows"]) != TYPE_ARRAY or (g["rows"] as Array).size() != 8:
			bad.append("sandbox.json: glyph '%s' needs 8 rows and a palette" % k)
			continue
		for row in g["rows"]:
			if str(row).length() != 8:
				bad.append("sandbox.json: glyph '%s' has a row that is not 8 wide" % k)
			for ch in str(row):
				if ch != "." and not g["palette"].has(ch):
					bad.append("sandbox.json: glyph '%s' uses '%s', which its palette lacks" % [k, ch])
		for ch in g["palette"]:
			var col: Array = g["palette"][ch]
			if col.size() < 3 or col.size() > 4:
				bad.append("sandbox.json: glyph '%s' palette '%s' needs [r, g, b] or [r, g, b, a]" % [k, ch])
	for pk in GameBuild.pieces():
		if glyphs.has(pk):
			for row in glyphs[pk].get("rows", []):
				for ch in str(row):
					if ch == "." or (glyphs[pk]["palette"].has(ch) and (glyphs[pk]["palette"][ch] as Array).size() > 3):
						bad.append("sandbox.json: the built piece '%s' has a glyph that is clear in places: it is the whole tile, so every pixel needs a colour" % pk)
						break
	for nk in GameWorldGen.data()["nodes"]:
		if not glyphs.has(nk):
			bad.append("sandbox.json: the node '%s' has no glyph to be drawn with" % nk)
	if not glyphs.has("dug"):
		bad.append("sandbox.json: a dug shaft has no glyph")
	for k in kinds():
		if (GameWilds.glyphs().has(k) or GameRoads.glyphs().has(k) or GameTraffic.glyphs().has(k) or GameDelve.glyphs().has(k)) and not s["colors"].has(k):
			continue   # a glyph's kind is clear but for its drawing: it needs no flat colour
		if not s["colors"].has(k) or typeof(s["colors"][k]) != TYPE_ARRAY or (s["colors"][k] as Array).size() != 3:
			bad.append("sandbox.json: tiles.colors has no [r, g, b] for '%s'" % k)
	return bad
