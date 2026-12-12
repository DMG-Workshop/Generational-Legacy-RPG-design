## The render origin of the world views (pure arithmetic, no nodes, no core): float32 vertices, node positions and screen offsets lose
## precision far from (0, 0) (a tile at 64,000 steps 1/128 tile), so the 2D and 2.5D views draw everything at (world - origin) and
## re-base the origin when the camera has moved far from it. The origin is whole tiles, a multiple of `SNAP` (so a chunk of any
## size dividing it starts on a whole local tile), and (0, 0) over the home square, so the home's pictures are what they always were.
## Tile coordinates are ints and fractions are doubles (GDScript floats): the subtraction is exact; only the small local result goes
## into a Vector2/Vector3.
class_name RenderOrigin
extends RefCounted

const SNAP := 256        # the origin is a multiple of this many tiles (16 chunks of 16)
const LIMIT := 4000.0    # tiles the camera may drift from the origin before the view re-bases (float32 ulp at 4,096 is 0.0005 tile)


## The origin for a camera at world (x, z): each coordinate rounded to the nearest multiple of SNAP (halves toward +).
static func snap(x: float, z: float, step: int = SNAP) -> Vector2i:
	return Vector2i(roundi(x / float(step)) * step, roundi(z / float(step)) * step)


## Whether a view with origin `org` should re-base for a camera at world (x, z): it is more than `limit` tiles away on either axis.
static func needs_rebase(org: Vector2i, x: float, z: float, limit: float = LIMIT) -> bool:
	return absf(x - float(org.x)) > limit or absf(z - float(org.y)) > limit


## The origin the view should have for a camera at (x, z): the one it has while the camera is within `limit` of it, else the camera's snap.
static func next(org: Vector2i, x: float, z: float, limit: float = LIMIT, step: int = SNAP) -> Vector2i:
	return snap(x, z, step) if needs_rebase(org, x, z, limit) else org


## A world tile coordinate as drawn: world less origin (exact in doubles, then small enough for float32).
static func local(org: Vector2i, x: float, z: float) -> Vector2:
	return Vector2(x - float(org.x), z - float(org.y))


## The world coordinates of a local point, as two doubles [x, z] (a Vector2 would round them to float32 again).
static func world(org: Vector2i, lx: float, lz: float) -> Array:
	return [lx + float(org.x), lz + float(org.y)]


## The whole tile under a local point (floored, so negatives work), in world tile coordinates.
static func tile_of(org: Vector2i, lx: float, lz: float) -> Vector2i:
	return Vector2i(floori(lx) + org.x, floori(lz) + org.y)
