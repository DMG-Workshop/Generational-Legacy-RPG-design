## Works out the world of the house most likely to be opened next while the title screen is up: the newest save's, or, on the founding form with no
## seed typed, that of the seed the new house will get. The shores and rivers and the town plans on workers, the land where the heir stands, then
## the ways of the people of the town there a little a frame, and the 2.5D view's painted ground and trees. All of it is a function of the seed and
## is kept where the open world looks for it, so WorldOpening finds it done; nothing is written and no save is changed. While the shores are
## being made nothing else may ask anything of the land: whoever would (`GameApp`) asks `finish` first, or waits while `busy`.
extends Node

const World3DView := preload("res://ui/play/world3d_view.gd")
const Art := preload("res://ui/play/world3d_art.gd")
const GraphicsSettings := preload("res://ui/play/graphics_settings.gd")
const MS := 8.0             # how much of a frame the work on the main thread may take

var d: GameDynasty = null   # a house read or founded only to ask by; never the one that is played
var step := ""              # "shores", "towns", "people", "art" or "done"; "" before anything is asked for
var _begun := false          # the shores have been asked for
var _jobs := {}
var _heir := Vector2i.ZERO
var _homes: Array = []      # [house, resident] whose way is still to be found


## Begins on a house's world (dropping what was under way for another). The same one again goes on.
func want(dyn: GameDynasty) -> void:
	if dyn == null or not GameFarPlaces.threaded():
		return
	if d != null and _world(d) == _world(dyn):
		return
	finish()
	d = dyn
	step = "shores"


static func _world(x: GameDynasty) -> Array:
	return [x.seed_value, x.world_gen, x.far_gen, x.town_gen]


## Whether a worker is at the shores and rivers, and the land may not be asked for.
func busy() -> bool:
	return step == "shores" and not GameChunkStream.shores_done()


## Lets go of the work, waiting for the shores if they are being made: what is made stays.
func finish() -> void:
	if _begun:
		GameChunkStream.drain()
		GameFarPlaces.wait_prefetch()   # (its workers read the same land)
	_begun = false
	_jobs = {}
	_homes = []
	d = null
	step = ""


func _exit_tree() -> void:
	finish()


func _process(_delta: float) -> void:
	if _begun and (GameWorldGen.world_seed() != d.seed_value or GameWorldGen.world_gen() != d.world_gen):
		finish()   # (another world has been put in force: it is not wanted any more)
	match step:
		"shores":
			if not _begun:
				GameTownPlan.use(d.seed_value, d.town_gen)
				GameWorldGen.sync(d)
				GameChunkStream.begin_shores()
				_begun = true
			elif GameChunkStream.shores_done():
				_jobs = GameTownPlan.start_homes()
				step = "towns"
		"towns":
			if GameTownPlan.take_homes(_jobs, d.seed_value, d.town_gen) > 0:
				return
			GameSettle.sync(d)
			var s := GameSandbox.new()
			s.d = d
			_heir = s.stands_at()
			for place in GameTown.towns():
				if Vector2(GameTown.middle(str(place)) - _heir).length() < 90.0:
					for b in GameTown.buildings(str(place)):
						if str(b["kind"]) == "house":
							for i in GameVillagers.residents(b).size():
								_homes.append([b, i])
			step = "people"
		"people":
			GameChunkStream.follow(d.seed_value, _heir.x, _heir.y)
			var until := Time.get_ticks_usec() + int(MS * 1000.0)
			while not _homes.is_empty() and Time.get_ticks_usec() < until:
				if GameVillagers.trip_ahead(d, _homes[0][0], _homes[0][1], 60):
					_homes.pop_front()
			if _homes.is_empty():
				step = "art"
		"art":
			if GraphicsSettings.world_view() == "25d":
				Art.ground_atlas(int(World3DView.setting("decor")["texture_px"]))
				Art.tree_atlas(World3DView.setting("trees"))
			step = "done"
		"done":
			GameChunkStream.follow(d.seed_value, _heir.x, _heir.y)
