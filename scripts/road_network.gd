class_name RoadNetwork
extends RefCounted
## A web of winding dirt roads across the infinite world.
##
## Junctions sit on a jittered grid, and neighbouring junctions are sometimes
## linked. Each link is laid out by bending it, again and again, toward the
## gentlest ground between its ends, so roads curve around hills, skirt cliffs
## and wind up mountains instead of running straight. A road's height is the
## terrain smoothed along its length, so it cuts through bumps and fills dips.
## Everything is deterministic, cached, and safe to use from worker threads.

const CELL := 600.0                 ## Spacing of the junction grid (m).
const LINK_CHANCE := [0.7, 0.6]     ## Chance a junction links east / south.
const HALF_WIDTH := 2.6             ## Half the width of the dirt surface.
const FLAT_EDGE := 3.8              ## The ground fully follows the road out to here...
const SHOULDER := 16.0              ## ...and is back to untouched terrain by here at most.
const STEP := 2.0                   ## Spacing of road points along a road.
const SMOOTH_RADIUS := 8            ## Points either side averaged for the road's height.
const WATER_COST := 9.0            ## Roads would rather go this many times as far than through a lake...
const POND_COST := -0.75           ## ...but will go a little out of their way to splash through a pond.
const MAX_GRADE := 0.28             ## Steepest climb allowed; steeper ground is cut or filled.

## Dirt colours per biome (same order as WorldGen.Biome).
const DIRT := [
	Color(0.56, 0.48, 0.38),  # Meadow
	Color(0.46, 0.39, 0.31),  # Pine forest
	Color(0.56, 0.46, 0.34),  # Autumn woods
	Color(0.71, 0.56, 0.4),   # Desert: compacted sand, a shade darker than the dunes
	Color(0.55, 0.49, 0.42),  # Alpine gravel
]

## Muddy stretches: dark, wet earth churned into ruts.
const MUD_COLOR := Color(0.29, 0.21, 0.14)
## How readily each biome's roads turn muddy (same order as WorldGen.Biome).
const MUD_BIOMES := [0.8, 1.0, 1.0, 0.0, 0.2]
const MUD_EDGE := 0.82              ## Mud reaches this far across; beyond it is the grassy fringe.
const MUD_FELT := 0.45              ## From this muddy on, tyres treat the road as mud.
const MUD_SHALLOW := 0.05           ## Depth of the shallowest and the deepest mud (m).
const MUD_DEEP := 0.26

var gen: WorldGen

var _links := {}   # Vector3i(cell x, cell z, direction) -> {"points", "rect"}
var _mutex := Mutex.new()
var _mud: FastNoiseLite
var _softness: FastNoiseLite


func _init(world_gen: WorldGen) -> void:
	gen = world_gen
	_mud = FastNoiseLite.new()
	_mud.seed = gen.world_seed + 50
	_mud.frequency = 0.012
	_mud.fractal_octaves = 2
	_softness = FastNoiseLite.new()
	_softness.seed = gen.world_seed + 51
	_softness.frequency = 0.03
	_softness.fractal_octaves = 2


## How muddy a road is here, 0 (dry) to 1 (deep mud). Patches come and go
## along a road, and are common in the woods, rare in the mountains, and never
## in the desert.
func mud_at(x: float, z: float, weights: PackedFloat32Array) -> float:
	return smoothstep(0.18, 0.36, _mud.get_noise_2d(x, z)) * soak(weights)


## How readily the soil here turns to mud, 0 (never) to 1.
func soak(weights: PackedFloat32Array) -> float:
	var biome := 0.0
	for i in WorldGen.BIOME_COUNT:
		biome += weights[i] * MUD_BIOMES[i]
	return smoothstep(0.3, 0.7, biome)


## Random softness of the ground, 0 (firm just below) to 1 (a deep hole). It
## wanders every few car lengths, so one patch of mud
## or field of snow can hide shallow and deep spots.
func softness_at(x: float, z: float) -> float:
	return smoothstep(-0.38, 0.38, _softness.get_noise_2d(x, z))


## Colour of muddy ground: the deeper it goes, the darker it looks.
func mud_color(dirt: Color, mud: float, softness: float) -> Color:
	return dirt.lerp(MUD_COLOR, mud * 0.85).darkened(0.3 * mud * softness)


## Where the junction of a grid cell is, in world x/z.
func junction(cell: Vector2i) -> Vector2:
	return junction_of(cell, gen.world_seed)


static func junction_of(cell: Vector2i, world_seed: int) -> Vector2:
	return Vector2((cell.x + 0.2 + 0.6 * _hash(cell, 1, world_seed)) * CELL, (cell.y + 0.2 + 0.6 * _hash(cell, 2, world_seed)) * CELL)


## Every road that passes through `rect` (world x/z), as points [x, road height, z].
## Lays out any roads around here that haven't been worked out yet.
func roads_near(rect: Rect2) -> Array[PackedVector3Array]:
	var result: Array[PackedVector3Array] = []
	# Roads can bend a long way from the straight line between their junctions.
	var x0 := floori((rect.position.x - CELL * 1.6) / CELL)
	var x1 := floori((rect.end.x + CELL * 0.6) / CELL)
	var z0 := floori((rect.position.y - CELL * 1.6) / CELL)
	var z1 := floori((rect.end.y + CELL * 0.6) / CELL)
	for cz in range(z0, z1 + 1):
		for cx in range(x0, x1 + 1):
			for dir in 2:
				var road := _road(Vector2i(cx, cz), dir)
				if road.points.size() > 1 and road.rect.intersects(rect):
					result.append(road.points)
	return result


## Roads that could pass through `rect` but haven't been laid out yet, as keys
## for lay_link(). Lets callers spread the work over several threads.
func missing_links(rect: Rect2) -> Array[Vector3i]:
	var missing: Array[Vector3i] = []
	var x0 := floori((rect.position.x - CELL * 1.6) / CELL)
	var x1 := floori((rect.end.x + CELL * 0.6) / CELL)
	var z0 := floori((rect.position.y - CELL * 1.6) / CELL)
	var z1 := floori((rect.end.y + CELL * 0.6) / CELL)
	_mutex.lock()
	for cz in range(z0, z1 + 1):
		for cx in range(x0, x1 + 1):
			for dir in 2:
				var key := Vector3i(cx, cz, dir)
				if not _links.has(key):
					missing.append(key)
	_mutex.unlock()
	return missing


func lay_link(key: Vector3i) -> void:
	_road(Vector2i(key.x, key.y), key.z)


## Roads already laid out that pass through `rect`. Never computes new ones,
## so it is cheap enough to call every frame (the map uses this).
func known_roads_in(rect: Rect2) -> Array[PackedVector3Array]:
	var result: Array[PackedVector3Array] = []
	_mutex.lock()
	for road in _links.values():
		if road.points.size() > 1 and road.rect.intersects(rect):
			result.append(road.points)
	_mutex.unlock()
	return result


## Distance to the nearest road centre line and how high the road lies there,
## as Vector2(distance, height). Distance is INF if no road is within `reach`.
func query(x: float, z: float, reach: float) -> Vector2:
	var area := Rect2(x, z, 0.0, 0.0).grow(maxf(reach, Field.PULL) + STEP * 2.0)
	return Field.new(roads_near(area), area).nearest(x, z, reach)


## How much a point this far from a road takes the road's height (0..1).
## `cut` is how far the road sits above (+) or below (-) the natural ground:
## shallow cuts blend back quickly, deep ones get long, gentle banks.
static func blend_weight(distance: float, cut: float) -> float:
	var width := clampf(absf(cut) * 1.6, 3.0, SHOULDER - FLAT_EDGE)
	return 1.0 - smoothstep(FLAT_EDGE, FLAT_EDGE + width, distance)


## Ground height near a road, given the untouched height there and the nearest
## road (distance, road height) as returned by query() or Field.nearest().
static func shaped_height(natural: float, road: Vector2) -> float:
	if road.x == INF:
		return natural
	return lerpf(natural, road.y, blend_weight(road.x, road.y - natural))


func dirt_color(weights: PackedFloat32Array) -> Color:
	var color := Color(0.0, 0.0, 0.0)
	for i in WorldGen.BIOME_COUNT:
		color += DIRT[i] * weights[i]
	color.a = 1.0
	return color


## Fast road lookups in one area: everything is sorted into buckets, so each lookup
## only checks what's close by.
##
## Every road has worked out its own height, and where two come together those rarely
## match. So the height of the road at a spot isn't that of the nearest one. It is drawn
## from every road round about, the near ones far more than the rest. That makes one
## smooth height for any spot, and roads that meet always meet level.
class Field:
	const BUCKET := 18.0
	const PULL := 24.0           ## Roads further off than this have no say in the height (m).
	const EASE := 8.0            ## Over about how far one road's height eases into another's (m).
	const MEET := 1.5            ## How far roads round off into each other where they meet (m).
	var lines: Array[PackedVector3Array]
	var _segments := {}          # Vector2i -> ids, as (line, point it starts from)
	var _points := {}            # Vector2i -> every other road point

	## `area` must reach PULL further than any lookup.
	func _init(road_lines: Array[PackedVector3Array], area: Rect2) -> void:
		lines = road_lines
		for li in lines.size():
			var points := lines[li]
			var last := points.size() - 1
			for i in points.size():
				var p := points[i]
				if not area.has_point(Vector2(p.x, p.z)):
					continue
				if i < last:
					_segments.get_or_add(Vector2i(floori(p.x / BUCKET), floori(p.z / BUCKET)), []).append(Vector2i(li, i))
				if i % 2 == 0 or i == last:
					_points.get_or_add(Vector2i(floori(p.x / PULL), floori(p.z / PULL)), []).append(p)

	## Distance to the nearest road and the road height here; (INF, 0) if none is in reach.
	func nearest(x: float, z: float, reach: float) -> Vector2:
		var d := distance(x, z, reach)
		return Vector2(d, height(x, z)) if d < INF else Vector2(INF, 0.0)

	## Where roads come together this is a little less than to either of them, so they run
	## into one another with rounded corners.
	func distance(x: float, z: float, reach: float) -> float:
		return INF if _segments.is_empty() else merged(distances(x, z, reach))

	static func merged(apart: PackedFloat32Array) -> float:
		var least := INF
		for d in apart:
			least = minf(least, d)
		if least == INF:
			return INF
		var sum := 0.0
		for d in apart:
			if d < INF:
				sum += exp((least - d) / MEET)
		return maxf(least - MEET * log(sum), 0.0)

	## The same for each road by itself. INF for those out of reach.
	func distances(x: float, z: float, reach: float) -> PackedFloat32Array:
		var least := PackedFloat32Array()
		least.resize(lines.size())
		least.fill(INF)
		var spot := Vector2(x, z)
		var r := ceili((reach + RoadNetwork.STEP * 1.5) / BUCKET)
		var cx := floori(x / BUCKET)
		var cz := floori(z / BUCKET)
		for dz in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var list = _segments.get(Vector2i(cx + dx, cz + dz))
				if list == null:
					continue
				for id: Vector2i in list:
					var a := lines[id.x][id.y]
					var b := lines[id.x][id.y + 1]
					var closest := Geometry2D.get_closest_point_to_segment(spot, Vector2(a.x, a.z), Vector2(b.x, b.z))
					least[id.x] = minf(least[id.x], spot.distance_squared_to(closest))
		for li in least.size():
			least[li] = sqrt(least[li]) if least[li] <= reach * reach else INF
		return least

	func height(x: float, z: float) -> float:
		var sum := 0.0
		var total := 0.0
		var cx := floori(x / PULL)
		var cz := floori(z / PULL)
		for dz in range(-1, 2):
			for dx in range(-1, 2):
				var list = _points.get(Vector2i(cx + dx, cz + dz))
				if list == null:
					continue
				for p: Vector3 in list:
					var far := (p.x - x) * (p.x - x) + (p.z - z) * (p.z - z)
					if far < PULL * PULL:
						var w := (1.0 - far / (PULL * PULL)) / (far + EASE * EASE)
						w *= w
						sum += p.y * w
						total += w
		return sum / total if total > 0.0 else 0.0


func _road(cell: Vector2i, dir: int) -> Dictionary:
	var key := Vector3i(cell.x, cell.y, dir)
	_mutex.lock()
	var known = _links.get(key)
	_mutex.unlock()
	if known != null:
		return known

	var points := PackedVector3Array()
	if _hash01(cell, 3 + dir) < LINK_CHANCE[dir]:
		var other := cell + (Vector2i(1, 0) if dir == 0 else Vector2i(0, 1))
		points = _lay_road(junction(cell), junction(other), key)
	var road := {"points": points, "rect": _bounds(points)}
	# Two threads may lay out the same road at once; they get identical results.
	_mutex.lock()
	_links[key] = road
	_mutex.unlock()
	return road


func _lay_road(a: Vector2, b: Vector2, key: Vector3i) -> PackedVector3Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector4i(key.x, key.y, key.z, gen.world_seed))
	var route := PackedVector2Array([a])
	# It may not stray further than roads_near() looks for it.
	var room := Rect2(Vector2(key.x, key.y) * CELL, Vector2.ONE * CELL).grow_individual(CELL * 0.55, CELL * 0.55, CELL * 1.55, CELL * 1.55)
	_bend(a, b, rng, route, room)
	route = _smooth(route, 3)
	var points := _resample(route)
	_settle_heights(points)
	return points


## Splits a->b at the midpoint that gives the gentlest climb, then repeats on
## each half. Appends the route after `a`, ending with `b`.
func _bend(a: Vector2, b: Vector2, rng: RandomNumberGenerator, route: PackedVector2Array, room: Rect2) -> void:
	var length := a.distance_to(b)
	if length < 35.0:
		route.append(b)
		return
	var mid := (a + b) * 0.5
	var across := (b - a).orthogonal().normalized()
	var spread := length * 0.4
	var best := mid
	var best_cost := INF
	for i in 11:
		var offset := lerpf(-spread, spread, i / 10.0) + rng.randf_range(-0.04, 0.04) * length
		var candidate := (mid + across * offset).clamp(room.position, room.end)
		# A little randomness keeps flat-ground roads meandering naturally.
		var cost := (_effort(a, candidate) + _effort(candidate, b)) * (1.0 + rng.randf() * 0.08)
		if cost < best_cost:
			best_cost = cost
			best = candidate
	_bend(a, best, rng, route, room)
	_bend(best, b, rng, route, room)


## How hard a stretch is to drive: its length, made costlier by steep grades and by water.
func _effort(p: Vector2, q: Vector2) -> float:
	var samples := clampi(ceili(p.distance_to(q) / 12.0), 3, 8)
	var cost := 0.0
	var prev := p
	var prev_h := gen.height_at(p.x, p.y)
	for i in range(1, samples + 1):
		var s := p.lerp(q, float(i) / samples)
		var h := gen.height_at(s.x, s.y)
		var ds := maxf(prev.distance_to(s), 0.01)
		var grade := (h - prev_h) / ds
		cost += ds * (1.0 + 60.0 * grade * grade)
		var lake := gen.lakes.near(gen, s.x, s.y)
		if lake and lake.edge(s.x, s.y) < 6.0:
			cost += ds * (POND_COST if lake.radius < 20.0 and not lake.frozen else WATER_COST)
		prev = s
		prev_h = h
	return cost


## Chaikin corner cutting: rounds the bends while keeping both ends in place.
func _smooth(route: PackedVector2Array, iterations: int) -> PackedVector2Array:
	for k in iterations:
		var out := PackedVector2Array([route[0]])
		for i in route.size() - 1:
			out.append(route[i].lerp(route[i + 1], 0.25))
			out.append(route[i].lerp(route[i + 1], 0.75))
		out.append(route[route.size() - 1])
		route = out
	return route


## Evenly spaced points every STEP metres, ending exactly on the junction.
func _resample(route: PackedVector2Array) -> PackedVector3Array:
	var points := PackedVector3Array([Vector3(route[0].x, 0.0, route[0].y)])
	var need := STEP
	for i in route.size() - 1:
		var p := route[i]
		var q := route[i + 1]
		var seg := p.distance_to(q)
		var along := 0.0
		while seg - along >= need:
			along += need
			var s := p.lerp(q, along / seg)
			points.append(Vector3(s.x, 0.0, s.y))
			need = STEP
		need -= seg - along
	var end := route[route.size() - 1]
	if Vector2(points[points.size() - 1].x, points[points.size() - 1].z).distance_to(end) < STEP * 0.5:
		points.remove_at(points.size() - 1)
	points.append(Vector3(end.x, 0.0, end.y))
	return points


## Road height: the terrain averaged along the road, pinned at both junctions
## to a height every road meeting there agrees on, then kept below MAX_GRADE.
func _settle_heights(points: PackedVector3Array) -> void:
	var n := points.size()
	var natural := PackedFloat32Array()
	natural.resize(n)
	for i in n:
		natural[i] = gen.height_at(points[i].x, points[i].z)
	var start_height := _junction_height(points[0])
	var end_height := _junction_height(points[n - 1])
	var heights := _moving_average(natural, SMOOTH_RADIUS)
	for i in n:
		var from_end := mini(i, n - 1 - i) * STEP
		var pin := 1.0 - smoothstep(0.0, SMOOTH_RADIUS * STEP, from_end)
		heights[i] = lerpf(heights[i], start_height if i < n / 2 else end_height, pin)
	heights[0] = start_height
	heights[n - 1] = end_height
	# Limit the grade both ways (cutting into hills and filling dips where the
	# land is too steep), then round off the kinks that leaves.
	_limit_grade(heights)
	heights = _moving_average(heights, 4)
	heights[0] = start_height
	heights[n - 1] = end_height
	_limit_grade(heights)
	_keep_dry(points, heights)
	for i in n:
		points[i].y = heights[i]


## Lifts a road out of any lake it runs along or through, with a ramp either side.
func _keep_dry(points: PackedVector3Array, heights: PackedFloat32Array) -> void:
	var n := heights.size()
	var lifted := false
	for i in range(1, n - 1):
		var least := gen.lakes.road_floor(gen, points[i].x, points[i].z)
		if heights[i] < least:
			heights[i] = least
			lifted = true
	if not lifted:
		return
	var rise := MAX_GRADE * 0.5 * STEP
	for i in range(1, n - 1):
		heights[i] = maxf(heights[i], heights[i - 1] - rise)
	for i in range(n - 2, 0, -1):
		heights[i] = maxf(heights[i], heights[i + 1] - rise)


## Clamps every step to MAX_GRADE, working in from both (fixed) ends.
func _limit_grade(heights: PackedFloat32Array) -> void:
	var n := heights.size()
	var rise := MAX_GRADE * STEP
	for i in range(1, n - 1):
		heights[i] = clampf(heights[i], heights[i - 1] - rise, heights[i - 1] + rise)
	for i in range(n - 2, 0, -1):
		heights[i] = clampf(heights[i], heights[i + 1] - rise, heights[i + 1] + rise)


## The ground at a junction, averaged over a small area so a junction on a
## bumpy slope still gets a sensible height. Depends only on the position.
func _junction_height(p: Vector3) -> float:
	var sum := 0.0
	for dz in range(-2, 3):
		for dx in range(-2, 3):
			sum += gen.height_at(p.x + dx * 8.0, p.z + dz * 8.0)
	return sum / 25.0


func _moving_average(values: PackedFloat32Array, radius: int) -> PackedFloat32Array:
	var n := values.size()
	var out := PackedFloat32Array()
	out.resize(n)
	for i in n:
		var lo := maxi(0, i - radius)
		var hi := mini(n - 1, i + radius)
		var sum := 0.0
		for j in range(lo, hi + 1):
			sum += values[j]
		out[i] = sum / (hi - lo + 1)
	return out


func _bounds(points: PackedVector3Array) -> Rect2:
	if points.is_empty():
		return Rect2()
	var rect := Rect2(points[0].x, points[0].z, 0.0, 0.0)
	for p in points:
		rect = rect.expand(Vector2(p.x, p.z))
	return rect.grow(SHOULDER + 2.0)


func _hash01(cell: Vector2i, salt: int) -> float:
	return _hash(cell, salt, gen.world_seed)


static func _hash(cell: Vector2i, salt: int, world_seed: int) -> float:
	return float(absi(hash(Vector4i(cell.x, cell.y, salt, world_seed))) % 100000) / 100000.0
