class_name Lakes
extends RefCounted
## Ponds and lakes, in every biome but the desert. In the mountains they're frozen.
##
## Each lies somewhere in its own cell of a grid: one grid for the lakes, and a finer
## one for the ponds. It goes where the ground is lowest and most level, a little
## below the lowest point of its shore so it can't run out, and the land is dug out
## and sloped to fit (see shaped()). Like everything else about the world that
## depends only on the place and the seed, and it's safe to use from worker threads.

enum { LAKE, POND }

const CELL := [520.0, 230.0]
const CHANCE := [0.8, 0.62]
const RADIUS := [Vector2(26.0, 58.0), Vector2(9.0, 17.0)]
const DEPTH := [Vector2(1.3, 2.3), Vector2(0.5, 1.15)]
const TRIES := 14                   ## Spots looked at in each cell.
const BANK := 34.0                  ## The widest slope down to the shore (m).
const WANDERS := 0.3                ## How far the shore strays from a plain oval.
const ICE_BED := 0.25               ## The ground lies this far under the ice (m).
const FORD := 0.3                   ## How deep the water is where a road goes through it (m).
const SNOWY := 0.5                  ## This much of a mountain, and it's frozen.

var _known := {}                    # Vector3i(cell x, cell z, kind) -> Lake, or null where there's none.
var _mutex := Mutex.new()
var _shore := FastNoiseLite.new()
var _seed := 0


class Lake:
	var center := Vector2.ZERO
	var radius := 0.0
	var level := 0.0                ## Height of the surface.
	var depth := 0.0                ## In the middle.
	var frozen := false
	var reach := 0.0                ## No land further than this from the middle is changed.
	var along := Vector2.RIGHT      # Which way it's longest...
	var stretch := 1.0              # ...and how much.
	var shore: FastNoiseLite
	var luck := 0.0

	## How far outside the shore a point is (m). Less than 0 is in the lake.
	func edge(x: float, z: float) -> float:
		var q := Vector2(x, z) - center
		q = Vector2(q.dot(along) / stretch, q.dot(along.orthogonal()) * stretch)
		var away := q.length()
		return away - _radius_to(q / away if away > 0.01 else Vector2.RIGHT)

	func _radius_to(way: Vector2) -> float:
		return radius * (1.0 + Lakes.WANDERS * shore.get_noise_2d(way.x * 1.25 + luck, way.y * 1.25 - luck))

	## A point `out` meters outside the shore, in one direction.
	func beside(angle: float, out: float) -> Vector2:
		var way := Vector2.from_angle(angle)
		var q := way * (_radius_to(way) + out)
		return center + along * q.x * stretch + along.orthogonal() * q.y / stretch


func _init(world_seed: int) -> void:
	_seed = world_seed
	_shore.seed = world_seed + 60
	_shore.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_shore.frequency = 1.0
	_shore.fractal_octaves = 2


## The lake that shapes the land at a point, or null. They never overlap.
func near(gen: WorldGen, x: float, z: float) -> Lake:
	for kind in 2:
		var size: float = CELL[kind]
		var lake := _lake(gen, Vector3i(floori(x / size), floori(z / size), kind))
		if lake and lake.center.distance_squared_to(Vector2(x, z)) < lake.reach * lake.reach:
			return lake
	return null


## Every lake that touches `rect`.
func inside(gen: WorldGen, rect: Rect2) -> Array[Lake]:
	var found: Array[Lake] = []
	for kind in 2:
		var size: float = CELL[kind]
		for cz in range(floori(rect.position.y / size), floori(rect.end.y / size) + 1):
			for cx in range(floori(rect.position.x / size), floori(rect.end.x / size) + 1):
				var lake := _lake(gen, Vector3i(cx, cz, kind))
				if lake and rect.grow(lake.reach).has_point(lake.center):
					found.append(lake)
	return found


## Height of the land once the lake has been dug out of it. `natural` is what it would be.
func shaped(lake: Lake, x: float, z: float, natural: float) -> float:
	var out := lake.edge(x, z)
	if out >= BANK:
		return natural
	if out <= 0.0:
		if lake.frozen:
			return lake.level - ICE_BED * smoothstep(0.0, 1.5, -out)
		var t := smoothstep(0.0, lake.radius * 0.75, -out)
		# The bed isn't quite smooth either.
		return lake.level - lake.depth * t - 0.16 * t * _shore.get_noise_2d(x * 0.13, z * 0.13)
	# The deeper the cut, the longer the slope down to the water.
	var width := clampf(absf(natural - lake.level) * 2.4, 7.0, BANK)
	var beach := lake.level + 0.06 * out
	return maxf(lerpf(beach, natural, smoothstep(0.0, width, out)), lake.level + 0.05 * minf(out, 6.0))


## The lowest a road may lie here: clear of the shore, and not deep where it goes
## through the water. On ice it lies just on top. -INF where there's no lake.
func road_floor(gen: WorldGen, x: float, z: float) -> float:
	var lake := near(gen, x, z)
	if lake == null:
		return -INF
	var out := lake.edge(x, z)
	if out > 20.0:
		return -INF
	if out < 0.0:
		return lake.level + (0.12 if lake.frozen else -FORD * smoothstep(0.0, 5.0, -out))
	return lake.level + maxf(0.3 * smoothstep(0.0, 5.0, out), 0.12 if lake.frozen else 0.0)


func _lake(gen: WorldGen, key: Vector3i) -> Lake:
	_mutex.lock()
	var known := _known.has(key)
	var lake: Lake = _known.get(key)
	_mutex.unlock()
	if known:
		return lake
	lake = _find_place(gen, key)
	# Two threads may look for the same one at once; they find the same.
	_mutex.lock()
	_known[key] = lake
	_mutex.unlock()
	return lake


func _find_place(gen: WorldGen, key: Vector3i) -> Lake:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector4i(key.x, key.y, key.z + 7, _seed))
	var kind := key.z
	if rng.randf() > CHANCE[kind]:
		return null
	var lake := Lake.new()
	lake.shore = _shore
	lake.luck = rng.randf() * 500.0
	lake.radius = lerpf(RADIUS[kind].x, RADIUS[kind].y, pow(rng.randf(), 1.4))
	lake.depth = lerpf(DEPTH[kind].x, DEPTH[kind].y, rng.randf())
	lake.stretch = rng.randf_range(1.0, 1.28)
	lake.along = Vector2.from_angle(rng.randf() * TAU)
	lake.reach = lake.radius * lake.stretch * (1.0 + WANDERS) + BANK * lake.stretch
	# It has to fit in its own cell, slopes and all, so that only one cell has to be looked at.
	var size: float = CELL[kind]
	var room := size - lake.reach * 2.0
	var best := Vector2.INF
	var best_relief := INF
	for i in TRIES:
		lake.center = Vector2(key.x, key.y) * size + Vector2.ONE * lake.reach + Vector2(rng.randf(), rng.randf()) * room
		if not _welcome(gen, lake, kind):
			continue
		var land := _land_round(gen, lake)
		if land.y - land.x < best_relief:
			best_relief = land.y - land.x
			best = lake.center
	if best == Vector2.INF:
		return null
	var alpine := gen.biome_weights(best.x, best.y)[WorldGen.Biome.ALPINE]
	# On a hillside it would have to be dug in too deep. In the mountains that's how they lie.
	if best_relief > (2.2 + lake.radius * 0.17) * lerpf(1.0, 3.4, alpine):
		return null
	lake.center = best
	lake.level = _land_round(gen, lake).x - 0.35
	lake.frozen = alpine > SNOWY
	return lake


## Not in the desert, not where roads meet, and a pond not on top of a lake.
func _welcome(gen: WorldGen, lake: Lake, kind: int) -> bool:
	for p in [lake.center, lake.beside(0.0, 10.0), lake.beside(TAU / 3.0, 10.0), lake.beside(TAU / 1.5, 10.0)]:
		if gen.biome_weights(p.x, p.y)[WorldGen.Biome.DESERT] > 0.06:
			return false
	var cell := Vector2i((lake.center / RoadNetwork.CELL).floor())
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			var at := RoadNetwork.junction_of(cell + Vector2i(dx, dz), _seed)
			if lake.edge(at.x, at.y) < 30.0:
				return false
	if kind == POND:
		var space := Rect2(lake.center, Vector2.ZERO).grow(lake.reach)
		var big: float = CELL[LAKE]
		for cz in range(floori(space.position.y / big), floori(space.end.y / big) + 1):
			for cx in range(floori(space.position.x / big), floori(space.end.x / big) + 1):
				var other := _lake(gen, Vector3i(cx, cz, LAKE))
				if other and other.center.distance_to(lake.center) < other.reach + lake.reach:
					return false
	return true


## The lowest and highest ground along the shore and a little way out.
func _land_round(gen: WorldGen, lake: Lake) -> Vector2:
	var low := INF
	var high := -INF
	for i in 20:
		for out in [1.0, 7.0]:
			var p := lake.beside(TAU * i / 20.0, out)
			var h := gen.land_at(p.x, p.y)
			low = minf(low, h)
			high = maxf(high, h)
	return Vector2(low, high)
