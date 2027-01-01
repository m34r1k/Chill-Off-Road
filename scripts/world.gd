class_name World
extends Node3D
## Streams the infinite world around the car in square chunks. Chunks are
## generated on background threads (nearest first), built into meshes on the
## main thread a few at a time, and get collision only when the car is close.
##
## Floating origin: once the car is far from (0, 0, 0) the whole world is
## shifted back so numbers stay small and nothing jitters. `origin_offset` is
## where the scene's origin sits in true world coordinates.

signal origin_shifted(offset: Vector3)

## What the ground under a tyre is made of.
enum Surface { GRASS, DIRT, MUD, SAND, GRAVEL, SNOW, WATER, ICE }
## Depth of the shallowest and the deepest snow (m).
const SNOW_SHALLOW := 0.05
const SNOW_DEEP := 0.26
const SURFACE_NAMES := ["Grass", "Dirt", "Mud", "Sand", "Gravel", "Snow", "Water", "Ice"]
## The camera stays out of the water, but everything else goes through it.
const WATER_LAYER := 2

@export var target_path: NodePath
@export var world_seed := 1337
@export var chunk_size := 64.0
@export var cell_size := 2.0
@export var view_radius := 7        ## In chunks. Fog hides the edge of this.
@export var collision_radius := 2   ## Chunks around the car that get collision.
@export var shift_threshold := 1024.0
@export var build_budget_ms := 4.0  ## Main-thread time per frame for building chunks.

var gen: WorldGen
var roads: RoadNetwork
## Trees that have been knocked over, so they stay down when their chunk
## reloads: Vector3i(chunk x, chunk z, prop index) -> [prop, lying Transform3D in the chunk, variant].
var fallen := {}
var leaning := {}         ## How trees that were hit but still stand lean: the same key -> Transform3D.
var origin_offset := Vector3.ZERO
var spawn_yaw := 0.0      ## Which way the car faces at the start: along the road.

var _target: Car
var _chunks := {}         # Vector2i -> Node3D
var _tasks := {}          # Vector2i -> WorkerThreadPool task id
var _results := {}        # Vector2i -> generated data, filled by worker threads
var _results_mutex := Mutex.new()
var _ready_to_build: Array[Dictionary] = []
var _max_tasks := 4
var _ground_material: StandardMaterial3D
var _road_material: ShaderMaterial
var _water_material: ShaderMaterial
var _ice_material: ShaderMaterial
var _spawn_world := Vector3.ZERO
var _near_roads: RoadNetwork.Field          # Roads around the car, for surface lookups.
var _near_roads_at := Vector2(INF, INF)


func _ready() -> void:
	gen = WorldGen.new(world_seed)
	roads = RoadNetwork.new(gen)
	PropLibrary.warm_up()
	_ground_material = LowPoly.vertex_color_material()
	_road_material = ShaderMaterial.new()
	_road_material.shader = preload("res://shaders/road.gdshader")
	_road_material.set_shader_parameter("mud_color", RoadNetwork.MUD_COLOR)
	_water_material = ShaderMaterial.new()
	_water_material.shader = preload("res://shaders/water.gdshader")
	_ice_material = ShaderMaterial.new()
	_ice_material.shader = preload("res://shaders/ice.gdshader")
	_target = get_node(target_path)
	_max_tasks = clampi(OS.get_processor_count() - 2, 2, 8)
	# Start somewhere peaceful: on a road through the nearest calm meadow.
	# That spot becomes the scene origin.
	_spawn_world = _find_spawn()
	_snap_spawn_to_road()
	origin_offset = Vector3(_spawn_world.x, 0.0, _spawn_world.z)


func _exit_tree() -> void:
	for id in _tasks.values():
		WorkerThreadPool.wait_for_task_completion(id)


func _process(_delta: float) -> void:
	var center := chunk_at(_target.global_position)
	_unload_far(center)
	_collect_finished()
	_request_missing(center)
	_build_some()
	_update_collision(center)
	_maybe_shift_origin()


## Height of the ground under a scene-space position.
func height_at_local(p: Vector3) -> float:
	return terrain_height(p.x + origin_offset.x, p.z + origin_offset.z)


## Height of the ground at a true world position, roads included: near a road
## the land is cut and filled to meet it, then eases back to its natural shape.
func terrain_height(x: float, z: float) -> float:
	return RoadNetwork.shaped_height(gen.height_at(x, z), roads.query(x, z, RoadNetwork.SHOULDER))


## The lake that a scene-space point is in, or right beside, or null.
func lake_at_local(p: Vector3) -> Lakes.Lake:
	var x := p.x + origin_offset.x
	var z := p.z + origin_offset.z
	var lake := gen.lakes.near(gen, x, z)
	return lake if lake and lake.edge(x, z) < 3.0 else null


## How deep the water is at a scene-space point (m); 0 where there's none, or ice.
func water_depth_local(p: Vector3) -> float:
	var lake := lake_at_local(p)
	return 0.0 if lake == null or lake.frozen else maxf(lake.level - ground_height_local(p), 0.0)


## The nearest dry and fairly level ground to a point in the water. Scene space, at
## the height of the ground.
func shore_near_local(p: Vector3) -> Vector3:
	var lake := lake_at_local(p)
	if lake == null:
		return p
	var here := Vector2(p.x + origin_offset.x, p.z + origin_offset.z)
	var best := here
	var best_score := INF
	for i in 48:
		for out in [5.0, 9.0]:
			var spot := lake.beside(TAU * i / 48.0, out)
			var weights := gen.biome_weights(spot.x, spot.y)
			var h := gen.height_with(spot.x, spot.y, weights)
			var score := spot.distance_to(here) + (1.0 - gen.flatness_at(spot.x, spot.y, h, weights)) * 250.0
			if score < best_score:
				best_score = score
				best = spot
	return Vector3(best.x - origin_offset.x, terrain_height(best.x, best.y), best.y - origin_offset.z)


## What the water's shader needs to know about the car.
func water_material() -> ShaderMaterial:
	return _water_material


## Distance from a scene-space position to the nearest road centre (INF if far).
func road_distance_local(p: Vector3) -> float:
	return roads.query(p.x + origin_offset.x, p.z + origin_offset.z, 60.0).x


## What the ground is made of at a scene-space point, and its colour there,
## as [Surface, Color], plus the depth in metres if it's mud, snow or water. `wetness` (0..1,
## from rain) turns dirt roads to mud. This matches how the road is drawn, so
## mud is only ever felt where the ground looks dark and muddy.
func surface_at_local(p: Vector3, wetness := 0.0) -> Array:
	var x := p.x + origin_offset.x
	var z := p.z + origin_offset.z
	var weights := gen.biome_weights(x, z)
	var lake := gen.lakes.near(gen, x, z)
	if lake and lake.edge(x, z) < 3.0:
		var under := lake.level - ground_height_local(p)
		if under > 0.03:
			if lake.frozen:
				return [Surface.ICE, WorldGen.ICE]
			return [Surface.WATER, WorldGen.WATER, under]
	var road := _roads_near(x, z).nearest(x, z, RoadNetwork.HALF_WIDTH + 1.0)
	if road.x < RoadNetwork.HALF_WIDTH + 0.3:
		var dirt := roads.dirt_color(weights)
		if road.x < RoadNetwork.HALF_WIDTH * RoadNetwork.MUD_EDGE:
			var patch := roads.mud_at(x, z, weights)
			var rain := wetness * 0.8 * roads.soak(weights)
			if maxf(patch, rain) > RoadNetwork.MUD_FELT:
				var softness := roads.softness_at(x, z)
				# Rain only softens the top of a dry road; patches go much deeper.
				var depth := maxf(patch * lerpf(RoadNetwork.MUD_SHALLOW, RoadNetwork.MUD_DEEP, softness),
						rain * lerpf(0.05, 0.1, softness))
				var color := roads.mud_color(dirt, maxf(patch, rain), softness if patch > rain else 0.0)
				return [Surface.MUD, color, depth]
		if weights[WorldGen.Biome.DESERT] > 0.5:
			return [Surface.SAND, dirt]
		if weights[WorldGen.Biome.ALPINE] > 0.5:
			return [Surface.GRAVEL, dirt]
		return [Surface.DIRT, dirt]

	var h := gen.height_with(x, z, weights)
	var flatness := gen.flatness_at(x, z, h, weights)
	var color := gen.ground_color_at(x, z, weights, flatness, h)
	var snow := gen.snow_at(x, z, weights, flatness, h)
	if snow > 0.45:
		return [Surface.SNOW, color, lerpf(SNOW_SHALLOW, SNOW_DEEP, roads.softness_at(x, z)) * snow]
	if weights[WorldGen.Biome.DESERT] > 0.5:
		return [Surface.SAND if flatness > 0.75 else Surface.GRAVEL, color]
	if flatness < 0.72:
		return [Surface.GRAVEL, color]
	return [Surface.GRASS, color]


## Height of the ground exactly as it is drawn under a scene-space point: the
## flat terrain triangles, which can sit a few centimetres off the smooth
## height_at_local inside a cell. Falls back to that if the chunk isn't built.
func ground_height_local(p: Vector3) -> float:
	var coord := chunk_at(p)
	var chunk: Node3D = _chunks.get(coord)
	if chunk == null:
		return height_at_local(p)
	var vertices: PackedVector3Array = chunk.get_meta("data").vertices
	var cells := int(chunk_size / cell_size)
	var gx := (p.x + origin_offset.x - coord.x * chunk_size) / cell_size
	var gz := (p.z + origin_offset.z - coord.y * chunk_size) / cell_size
	var ix := clampi(floori(gx), 0, cells - 1)
	var iz := clampi(floori(gz), 0, cells - 1)
	var fx := gx - ix
	var fz := gz - iz
	# Each cell is two triangles, (a, b, c) then (b, d, c); see _generate().
	var i := (iz * cells + ix) * 6
	if fx + fz <= 1.0:
		var a := vertices[i].y
		return a + (vertices[i + 1].y - a) * fx + (vertices[i + 2].y - a) * fz
	var d := vertices[i + 4].y
	return d + (vertices[i + 5].y - d) * (1.0 - fx) + (vertices[i + 3].y - d) * (1.0 - fz)


## How far the dirt-track ribbon sits above the terrain at a scene-space point
## (0 off the road).
func road_lift_local(p: Vector3) -> float:
	var x := p.x + origin_offset.x
	var z := p.z + origin_offset.z
	var road := _roads_near(x, z).nearest(x, z, RoadNetwork.HALF_WIDTH + 0.5)
	if road.x > RoadNetwork.HALF_WIDTH:
		return 0.0
	return road_lift(road.x / RoadNetwork.HALF_WIDTH)


## The track's gentle crown: highest along the middle (across = 0), settling
## towards the ground at the edges (across = ±1).
static func road_lift(across: float) -> float:
	return 0.035 + 0.05 * (1.0 - absf(across))


## Roads around a true world position, cached for lookups near the car.
func _roads_near(x: float, z: float) -> RoadNetwork.Field:
	var here := Vector2(x, z)
	if here.distance_to(_near_roads_at) > 40.0:
		_near_roads_at = here
		_near_roads = RoadNetwork.Field.new(roads.roads_near(Rect2(here - Vector2.ONE * 70.0, Vector2.ONE * 140.0)))
	return _near_roads


## Rain darkens the dirt roads, turning them to mud where the soil allows it.
func set_wetness(amount: float) -> void:
	_road_material.set_shader_parameter("wetness", amount)


## Moves the scene origin to a world position (fast travel). Everything that
## listens to origin_shifted keeps its place; far chunks unload on their own.
func recenter(world_point: Vector3) -> void:
	_shift(Vector3(world_point.x, 0.0, world_point.z) - origin_offset)


func chunk_at(p: Vector3) -> Vector2i:
	var world := p + origin_offset
	return Vector2i(floori(world.x / chunk_size), floori(world.z / chunk_size))


## True once the ground under this point is solid.
func has_collision_at(p: Vector3) -> bool:
	var chunk: Node3D = _chunks.get(chunk_at(p))
	return chunk != null and chunk.has_node("Body")


## Distance that is always loaded, in every direction, wherever the car is
## inside its current chunk.
func view_distance() -> float:
	return (view_radius - 1.5) * chunk_size


func loaded_count() -> int:
	return _chunks.size()


func queued_count() -> int:
	return _tasks.size() + _ready_to_build.size()


func _wanted(coord: Vector2i, center: Vector2i, radius: int) -> bool:
	var d := coord - center
	return d.x * d.x + d.y * d.y <= radius * radius


func _unload_far(center: Vector2i) -> void:
	for coord in _chunks.keys():
		if not _wanted(coord, center, view_radius + 1):
			_chunks[coord].queue_free()
			_chunks.erase(coord)


func _collect_finished() -> void:
	for coord in _tasks.keys():
		if WorkerThreadPool.is_task_completed(_tasks[coord]):
			WorkerThreadPool.wait_for_task_completion(_tasks[coord])
			_tasks.erase(coord)
			_results_mutex.lock()
			var data: Dictionary = _results[coord]
			_results.erase(coord)
			_results_mutex.unlock()
			_ready_to_build.append(data)


func _request_missing(center: Vector2i) -> void:
	if _tasks.size() >= _max_tasks:
		return
	var missing: Array[Vector2i] = []
	for dz in range(-view_radius, view_radius + 1):
		for dx in range(-view_radius, view_radius + 1):
			var coord := center + Vector2i(dx, dz)
			if _wanted(coord, center, view_radius) and not _chunks.has(coord) and not _tasks.has(coord) and not _is_waiting(coord):
				missing.append(coord)
	missing.sort_custom(_closer.bind(center))
	for coord in missing:
		if _tasks.size() >= _max_tasks:
			break
		_tasks[coord] = WorkerThreadPool.add_task(_generate.bind(coord), false, "chunk")


func _closer(a: Vector2i, b: Vector2i, center: Vector2i) -> bool:
	return (a - center).length_squared() < (b - center).length_squared()


func _is_waiting(coord: Vector2i) -> bool:
	for data in _ready_to_build:
		if data.coord == coord:
			return true
	return false


func _build_some() -> void:
	if _ready_to_build.is_empty():
		return
	var center := chunk_at(_target.global_position)
	_ready_to_build.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return _closer(a.coord, b.coord, center))
	var start := Time.get_ticks_usec()
	while not _ready_to_build.is_empty() and Time.get_ticks_usec() - start < build_budget_ms * 1000.0:
		var data: Dictionary = _ready_to_build.pop_front()
		if _wanted(data.coord, center, view_radius + 1) and not _chunks.has(data.coord):
			_build_chunk(data)


func _update_collision(center: Vector2i) -> void:
	for coord in _chunks:
		var d: Vector2i = (coord - center).abs()
		var distance := maxi(d.x, d.y)
		var chunk: Node3D = _chunks[coord]
		if distance <= collision_radius and not chunk.has_node("Body"):
			_add_collision(chunk)
		elif distance > collision_radius + 1 and chunk.has_node("Body"):
			var body := chunk.get_node("Body")
			chunk.remove_child(body)
			body.queue_free()


func _maybe_shift_origin() -> void:
	var p := _target.global_position
	if absf(p.x) < shift_threshold and absf(p.z) < shift_threshold:
		return
	if _target.is_recovering():
		return
	_shift(Vector3(snappedf(p.x, chunk_size), 0.0, snappedf(p.z, chunk_size)))


func _shift(offset: Vector3) -> void:
	origin_offset += offset
	for chunk in _chunks.values():
		chunk.position -= offset
	origin_shifted.emit(offset)


# --- Worker thread ---------------------------------------------------------

func _generate(coord: Vector2i) -> void:
	var cells := int(chunk_size / cell_size)
	var count := cells + 1
	var base := Vector2(coord) * chunk_size
	var area := Rect2(base, Vector2.ONE * chunk_size).grow(RoadNetwork.SHOULDER + 4.0)
	var field := RoadNetwork.Field.new(roads.roads_near(area))

	var heights := PackedFloat32Array()
	heights.resize(count * count)
	var road_distance := PackedFloat32Array()
	road_distance.resize(count * count)
	var weights := []
	weights.resize(count * count)
	for iz in count:
		for ix in count:
			var x := base.x + ix * cell_size
			var z := base.y + iz * cell_size
			var w := gen.biome_weights(x, z)
			var i := iz * count + ix
			weights[i] = w
			var road := field.nearest(x, z, RoadNetwork.SHOULDER)
			road_distance[i] = road.x
			heights[i] = RoadNetwork.shaped_height(gen.height_with(x, z, w), road)

	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector3i(coord.x, coord.y, gen.world_seed))
	for iz in cells:
		for ix in cells:
			var i00 := iz * count + ix
			var i10 := i00 + 1
			var i01 := i00 + count
			var i11 := i01 + 1
			var a := Vector3(ix * cell_size, heights[i00], iz * cell_size)
			var b := Vector3((ix + 1) * cell_size, heights[i10], iz * cell_size)
			var c := Vector3(ix * cell_size, heights[i01], (iz + 1) * cell_size)
			var d := Vector3((ix + 1) * cell_size, heights[i11], (iz + 1) * cell_size)
			_add_ground_triangle(vertices, normals, colors, a, b, c, [weights[i00], weights[i10], weights[i01]],
					(road_distance[i00] + road_distance[i10] + road_distance[i01]) / 3.0, base, rng)
			_add_ground_triangle(vertices, normals, colors, b, d, c, [weights[i10], weights[i11], weights[i01]],
					(road_distance[i10] + road_distance[i11] + road_distance[i01]) / 3.0, base, rng)

	var props := []
	for item in gen.scatter(coord, chunk_size):
		var xform: Transform3D = item[1]
		var x := base.x + xform.origin.x
		var z := base.y + xform.origin.z
		# Keep the spawn point clear so the car never starts inside a tree.
		if Vector2(x - _spawn_world.x, z - _spawn_world.z).length() < 10.0:
			continue
		var road := field.nearest(x, z, RoadNetwork.SHOULDER)
		if road.x < RoadNetwork.SHOULDER:
			# Trees stand back from the road so branches don't hang over it;
			# rocks and flowers can sit right at its edge.
			var keep_out := 7.0 if item[0] in WorldGen.TREES else RoadNetwork.HALF_WIDTH + 1.6
			if road.x < keep_out:
				continue
			var natural := gen.height_at(x, z)
			xform.origin.y += RoadNetwork.shaped_height(natural, road) - natural
			item = [item[0], xform, item[2]]
		props.append(item)

	var data := {"coord": coord, "vertices": vertices, "normals": normals, "colors": colors, "props": props}
	_add_road_surface(data, field, base)
	_add_water(data, heights, base)
	_results_mutex.lock()
	_results[coord] = data
	_results_mutex.unlock()


func _add_ground_triangle(vertices: PackedVector3Array, normals: PackedVector3Array, colors: PackedColorArray,
		a: Vector3, b: Vector3, c: Vector3, corner_weights: Array, road_distance: float, base: Vector2,
		rng: RandomNumberGenerator) -> void:
	var normal := (c - a).cross(b - a).normalized()
	var blend := PackedFloat32Array()
	blend.resize(WorldGen.BIOME_COUNT)
	for i in WorldGen.BIOME_COUNT:
		blend[i] = (corner_weights[0][i] + corner_weights[1][i] + corner_weights[2][i]) / 3.0
	var centre := (a + b + c) / 3.0
	var color := gen.ground_color_at(base.x + centre.x, base.y + centre.z, blend, normal.y, centre.y)
	# Ground beside a road is a little worn and dusty, fading quickly into the wild.
	var worn := 1.0 - smoothstep(RoadNetwork.HALF_WIDTH - 0.4, RoadNetwork.HALF_WIDTH + 2.4, road_distance)
	if worn > 0.0:
		color = color.lerp(roads.dirt_color(blend), worn * 0.5)
	var k := 1.0 + rng.randf_range(-0.04, 0.04)
	color = Color(color.r * k, color.g * k, color.b * k)
	for p in [a, b, c]:
		vertices.append(p)
		normals.append(normal)
		colors.append(color)


## The dirt track itself: a thin ribbon laid on the flattened ground. Across it:
## a grassy fringe matching the land beside it, a dusty verge, a wheel rut, a
## centre strip where grass comes and goes, then the same again mirrored. The
## outer edge wanders a little so the track never looks ruled on.
## Each chunk draws the road segments whose middle falls inside it.
func _add_road_surface(data: Dictionary, field: RoadNetwork.Field, base: Vector2) -> void:
	# Ruts sit under the car's wheels, about a metre either side of the centre.
	const ACROSS := [-1.0, -0.82, -0.54, -0.22, 0.22, 0.54, 0.82, 1.0]
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var chunk_rect := Rect2(base, Vector2.ONE * chunk_size)
	var offset := Vector3(base.x, 0.0, base.y)
	for points in field.lines:
		var n := points.size()
		for i in n - 1:
			var mid := (points[i] + points[i + 1]) * 0.5
			if not chunk_rect.has_point(Vector2(mid.x, mid.z)):
				continue
			var weights := gen.biome_weights(mid.x, mid.z)
			var mud := roads.mud_at(mid.x, mid.z, weights)
			var dirt := roads.mud_color(roads.dirt_color(weights), mud, roads.softness_at(mid.x, mid.z))
			var soak := roads.soak(weights)
			var grass := gen.ground_color_at(mid.x, mid.z, weights, 1.0, mid.y)
			var centre_grass := (0.2 + 0.4 * smoothstep(-0.3, 0.5, gen.variation(mid.x * 2.5, mid.z * 2.5))) * (1.0 - mud * 0.8)
			var fringe := grass.lerp(dirt, 0.4)
			var verge := dirt.lerp(grass, 0.15 * (1.0 - mud))
			var rut := dirt.darkened(0.07 + mud * 0.14)
			var middle := dirt.lerp(grass, centre_grass)
			var band_colors := [fringe, verge, rut, middle, rut, verge, fringe]
			var k := 0.97 + float(absi(hash(Vector2i(floori(mid.x), floori(mid.z)))) % 1000) / 1000.0 * 0.06
			var sections := []
			for j in [i, i + 1]:
				var side := _road_side(points, j)
				var p: Vector3 = points[j]
				var wander := 1.0 + 0.14 * gen.variation(p.x * 3.0, p.z * 3.0)
				var row := PackedVector3Array()
				for across in ACROSS:
					var out: float = across * (wander if absf(across) > 0.9 else 1.0)
					row.append(p - offset + side * out * RoadNetwork.HALF_WIDTH + Vector3(0.0, road_lift(across), 0.0))
				sections.append(row)
			for band in 7:
				var color: Color = band_colors[band]
				# Alpha: how far rain can turn this band to mud (not the grassy fringe).
				color = Color(color.r * k, color.g * k, color.b * k, 0.0 if band in [0, 6] else soak)
				var a: Vector3 = sections[0][band]
				var b: Vector3 = sections[0][band + 1]
				var c: Vector3 = sections[1][band]
				var d: Vector3 = sections[1][band + 1]
				_add_up_triangle(vertices, normals, colors, a, b, c, color)
				_add_up_triangle(vertices, normals, colors, b, d, c, color)
	if not vertices.is_empty():
		data["road_vertices"] = vertices
		data["road_normals"] = normals
		data["road_colors"] = colors


## The surface of any lake in this chunk, with the same triangles as the ground under
## it. It runs on a little way into the shore, which hides its edge.
func _add_water(data: Dictionary, heights: PackedFloat32Array, base: Vector2) -> void:
	var cells := int(chunk_size / cell_size)
	var count := cells + 1
	var sheets := []
	for lake in gen.lakes.inside(gen, Rect2(base, Vector2.ONE * chunk_size)):
		var edges := PackedFloat32Array()
		edges.resize(count * count)
		for iz in count:
			for ix in count:
				edges[iz * count + ix] = lake.edge(base.x + ix * cell_size, base.y + iz * cell_size)
		var vertices := PackedVector3Array()
		var places := PackedVector2Array()
		var depths := PackedVector2Array()
		var shades := PackedColorArray()
		for iz in cells:
			for ix in cells:
				var i := iz * count + ix
				if minf(minf(edges[i], edges[i + 1]), minf(edges[i + count], edges[i + count + 1])) > 0.5:
					continue
				for triangle in [[i, i + 1, i + count], [i + 1, i + count + 1, i + count]]:
					var shade := Color(absi(hash(Vector3i(triangle[0], triangle[1], data.coord.x * 31 + data.coord.y))) % 1000 / 1000.0, 0.0, 0.0)
					for k: int in triangle:
						var at := Vector2(k % count, k / count) * cell_size
						vertices.append(Vector3(at.x, lake.level, at.y))
						places.append(base + at - lake.center)
						depths.append(Vector2(-edges[k] if lake.frozen else lake.level - heights[k], 0.0))
						shades.append(shade)
		if not vertices.is_empty():
			sheets.append({"frozen": lake.frozen, "vertices": vertices, "places": places, "depths": depths, "shades": shades})
	if not sheets.is_empty():
		data["water"] = sheets


## Unit vector pointing to the road's left at point j, flat on the ground.
func _road_side(points: PackedVector3Array, j: int) -> Vector3:
	var before := points[maxi(j - 1, 0)]
	var after := points[mini(j + 1, points.size() - 1)]
	var along := Vector3(after.x - before.x, 0.0, after.z - before.z).normalized()
	return Vector3(along.z, 0.0, -along.x)


func _add_up_triangle(vertices: PackedVector3Array, normals: PackedVector3Array, colors: PackedColorArray,
		a: Vector3, b: Vector3, c: Vector3, color: Color) -> void:
	var normal := (c - a).cross(b - a)
	if normal.y < 0.0:
		var swap := b
		b = c
		c = swap
		normal = -normal
	normal = normal.normalized()
	for p in [a, b, c]:
		vertices.append(p)
		normals.append(normal)
		colors.append(color)


# --- Main thread building ----------------------------------------------------

func _build_chunk(data: Dictionary) -> void:
	var coord: Vector2i = data.coord
	var chunk := Node3D.new()
	chunk.name = "Chunk_%d_%d" % [coord.x, coord.y]
	chunk.position = Vector3(coord.x * chunk_size, 0.0, coord.y * chunk_size) - origin_offset
	chunk.set_meta("data", data)

	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = data.vertices
	arrays[Mesh.ARRAY_NORMAL] = data.normals
	arrays[Mesh.ARRAY_COLOR] = data.colors
	var ground_mesh := ArrayMesh.new()
	ground_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	ground_mesh.surface_set_material(0, _ground_material)
	var ground := MeshInstance3D.new()
	ground.mesh = ground_mesh
	chunk.add_child(ground)

	# One MultiMesh per kind of prop. `instances` remembers where each prop
	# ended up, so bushes can be bent and trees knocked down later.
	var groups := {}   # Vector2i(prop, variant) -> prop indices
	for i in data.props.size():
		if not fallen.has(Vector3i(coord.x, coord.y, i)):
			groups.get_or_add(Vector2i(data.props[i][0], data.props[i][2]), []).append(i)
	var instances := []
	instances.resize(data.props.size())
	for kind: Vector2i in groups:
		var prop := kind.x
		var indices: Array = groups[kind]
		var multimesh := MultiMesh.new()
		multimesh.transform_format = MultiMesh.TRANSFORM_3D
		multimesh.mesh = PropLibrary.mesh(prop, kind.y)
		multimesh.instance_count = indices.size()
		for k in indices.size():
			multimesh.set_instance_transform(k, leaning.get(Vector3i(coord.x, coord.y, indices[k]), data.props[indices[k]][1]))
			instances[indices[k]] = [multimesh, k]
		var instance := MultiMeshInstance3D.new()
		instance.multimesh = multimesh
		var fade_at := PropLibrary.draw_distance(prop)
		if fade_at > 0.0:
			instance.visibility_range_end = fade_at
			instance.visibility_range_end_margin = 20.0
			instance.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		if prop == WorldGen.Prop.FLOWERS:
			instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		chunk.add_child(instance)

	if data.has("road_vertices"):
		var road_arrays := []
		road_arrays.resize(Mesh.ARRAY_MAX)
		road_arrays[Mesh.ARRAY_VERTEX] = data.road_vertices
		road_arrays[Mesh.ARRAY_NORMAL] = data.road_normals
		road_arrays[Mesh.ARRAY_COLOR] = data.road_colors
		var road_mesh := ArrayMesh.new()
		road_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, road_arrays)
		road_mesh.surface_set_material(0, _road_material)
		var road := MeshInstance3D.new()
		road.name = "Road"
		road.mesh = road_mesh
		road.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		chunk.add_child(road)

	for sheet: Dictionary in data.get("water", []):
		var water_arrays := []
		water_arrays.resize(Mesh.ARRAY_MAX)
		water_arrays[Mesh.ARRAY_VERTEX] = sheet.vertices
		var up := PackedVector3Array()
		up.resize(sheet.vertices.size())
		up.fill(Vector3.UP)
		water_arrays[Mesh.ARRAY_NORMAL] = up
		water_arrays[Mesh.ARRAY_TEX_UV] = sheet.places
		water_arrays[Mesh.ARRAY_TEX_UV2] = sheet.depths
		water_arrays[Mesh.ARRAY_COLOR] = sheet.shades
		var water_mesh := ArrayMesh.new()
		water_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, water_arrays)
		water_mesh.surface_set_material(0, _ice_material if sheet.frozen else _water_material)
		var water := MeshInstance3D.new()
		water.name = "Ice" if sheet.frozen else "Water"
		water.mesh = water_mesh
		water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		chunk.add_child(water)

	chunk.set_meta("instances", instances)
	for key in fallen:
		if key.x == coord.x and key.y == coord.y:
			chunk.add_child(Vegetation.make_fallen_tree(fallen[key][0], fallen[key][1], fallen[key][2]))

	add_child(chunk)
	_chunks[coord] = chunk


## Chunk node for a chunk coordinate, or null if it isn't loaded.
func chunk_node(coord: Vector2i) -> Node3D:
	return _chunks.get(coord)


## Loaded chunks within `radius` chunks of a scene-space point.
func chunks_near(p: Vector3, radius := 1) -> Array[Node3D]:
	var center := chunk_at(p)
	var result: Array[Node3D] = []
	for dz in range(-radius, radius + 1):
		for dx in range(-radius, radius + 1):
			var chunk: Node3D = _chunks.get(center + Vector2i(dx, dz))
			if chunk:
				result.append(chunk)
	return result


func _add_collision(chunk: Node3D) -> void:
	var data: Dictionary = chunk.get_meta("data")
	var body := StaticBody3D.new()
	body.name = "Body"
	var ground := CollisionShape3D.new()
	var faces := ConcavePolygonShape3D.new()
	faces.set_faces(data.vertices)
	ground.shape = faces
	body.add_child(ground)
	for sheet: Dictionary in data.get("water", []):
		var surface := CollisionShape3D.new()
		var sheet_faces := ConcavePolygonShape3D.new()
		sheet_faces.set_faces(sheet.vertices)
		surface.shape = sheet_faces
		if sheet.frozen:
			body.add_child(surface)
			continue
		var stop := StaticBody3D.new()
		stop.name = "WaterTop"
		stop.collision_layer = 1 << (WATER_LAYER - 1)
		stop.collision_mask = 0
		stop.add_child(surface)
		body.add_child(stop)
	var coord: Vector2i = data.coord
	for i in data.props.size():
		var item: Array = data.props[i]
		var shape := PropLibrary.collision(item[0], item[2])
		if shape.is_empty() or fallen.has(Vector3i(coord.x, coord.y, i)):
			continue
		var collider := CollisionShape3D.new()
		collider.name = "Prop_%d" % i
		collider.shape = shape[0]
		collider.transform = item[1] * shape[1]
		# Lets a crash find out exactly which tree or rock it hit.
		collider.set_meta("prop_index", i)
		body.add_child(collider)
	chunk.add_child(body)


## Searches outward from (0, 0) for gentle meadow ground to start on.
func _find_spawn() -> Vector3:
	for ring in range(0, 80):
		for i in maxi(1, ring * 8):
			var angle := TAU * i / maxf(1.0, ring * 8.0)
			var x := cos(angle) * ring * 120.0
			var z := sin(angle) * ring * 120.0
			var weights := gen.biome_weights(x, z)
			if weights[WorldGen.Biome.MEADOW] < 0.85:
				continue
			if gen.lakes.near(gen, x, z):
				continue
			var h := gen.height_with(x, z, weights)
			var slope := absf(gen.height_at(x + 4.0, z) - h) + absf(gen.height_at(x, z + 4.0) - h)
			if slope < 0.6:
				return Vector3(x, h, z)
	return Vector3.ZERO


## Moves the spawn onto the best nearby stretch of road: calm meadow, gentle
## grade, not too far away. Also faces the car along the road.
func _snap_spawn_to_road() -> void:
	const SEARCH := 450.0
	var around := Vector2(_spawn_world.x, _spawn_world.z)
	var best_score := -INF
	var best := Vector3.ZERO
	var best_dir := Vector3.FORWARD
	for points in roads.roads_near(Rect2(around - Vector2.ONE * SEARCH, Vector2.ONE * SEARCH * 2.0)):
		# Stay clear of junctions, where roads meet at odd angles.
		for i in range(15, points.size() - 15, 5):
			var p := points[i]
			var distance := around.distance_to(Vector2(p.x, p.z))
			if distance > SEARCH or gen.lakes.road_floor(gen, p.x, p.z) > -INF:
				continue
			var grade := absf(points[i + 3].y - points[i - 3].y) / (6.0 * RoadNetwork.STEP)
			var meadow := gen.biome_weights(p.x, p.z)[WorldGen.Biome.MEADOW]
			var score := meadow - grade * 6.0 - distance / 1500.0
			if score > best_score:
				best_score = score
				best = p
				best_dir = points[i + 1] - points[i - 1]
	if best_score == -INF:
		return
	_spawn_world = best
	spawn_yaw = atan2(-best_dir.x, -best_dir.z)
