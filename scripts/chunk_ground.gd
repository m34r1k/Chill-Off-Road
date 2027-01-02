class_name ChunkGround
extends RefCounted
## The ground of one chunk as it is drawn and driven on: a grid of corners, with two
## triangles per cell. Light and colour run smoothly from corner to corner (the shader,
## ground.gdshader, adds what's finer than that). Whatever
## lies on the ground (the roads) asks here how high it is, so nothing floats or sinks.
## It also answers for corners just outside the chunk, which its neighbours will agree
## with.

var base: Vector2                ## The chunk's own corner, in world x/z.
var cells: int                   ## Cells along one side.
var cell: float                  ## Size of one (m).

var _gen: WorldGen
var _roads: RoadNetwork
var _field: RoadNetwork.Field
var _across: int                 # Corners along one side, with one extra all round.
var _heights := PackedFloat32Array()
var _road_distance := PackedFloat32Array()
var _weights := []
var _outside := {}               # Vector2i -> height, for corners further out.


func _init(gen: WorldGen, roads: RoadNetwork, field: RoadNetwork.Field, at: Vector2, count: int, size: float) -> void:
	_gen = gen
	_roads = roads
	_field = field
	base = at
	cells = count
	cell = size
	_across = cells + 3
	_heights.resize(_across * _across)
	_road_distance.resize(_across * _across)
	_weights.resize(_across * _across)
	for iz in _across:
		for ix in _across:
			var x := base.x + (ix - 1) * cell
			var z := base.y + (iz - 1) * cell
			var i := iz * _across + ix
			var weights := gen.biome_weights(x, z)
			var road := field.nearest(x, z, RoadNetwork.SHOULDER)
			_weights[i] = weights
			_road_distance[i] = road.x
			_heights[i] = RoadNetwork.shaped_height(gen.height_with(x, z, weights), road)


## Everything the chunk's mesh needs. `faces` is the same ground as bare triangles, for
## collision: each cell is (a, b, c) then (b, d, c), see World.ground_height_local.
func mesh_data() -> Dictionary:
	var side := cells + 1
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var soil := PackedColorArray()
	var rock := PackedByteArray()
	var cliffs := PackedVector2Array()
	var layers := PackedVector2Array()
	vertices.resize(side * side)
	normals.resize(side * side)
	soil.resize(side * side)
	rock.resize(side * side * 4)
	cliffs.resize(side * side)
	layers.resize(side * side)
	for iz in side:
		for ix in side:
			var i := iz * side + ix
			var h := corner_height(ix, iz)
			var j := (iz + 1) * _across + ix + 1
			var weights: PackedFloat32Array = _weights[j]
			var x := base.x + ix * cell
			var z := base.y + iz * cell
			vertices[i] = Vector3(ix * cell, h, iz * cell)
			normals[i] = corner_normal(ix, iz)
			var bare := _gen.bare_soil_at(x, z, weights, 1.0, h)
			# Ground beside a road is a little worn and dusty, fading quickly into the wild.
			var worn := 1.0 - smoothstep(RoadNetwork.HALF_WIDTH - 0.4, RoadNetwork.HALF_WIDTH + 2.4, _road_distance[j])
			if worn > 0.0:
				bare = bare.lerp(_roads.dirt_color(weights), worn * 0.5)
			var steep := _gen.ground_color(weights, 0.0, h)
			var holds := _holds_soil(ix, iz)
			bare = steep.lerp(bare, holds)
			bare.a = _gen.snow_at(x, z, weights, 1.0, h) * (1.0 - worn * 0.6) * holds
			soil[i] = bare
			rock.encode_u32(i * 4, steep.to_abgr32())
			# Where steep faces show layers of rock, and which layer this is.
			cliffs[i] = Vector2(weights[WorldGen.Biome.DESERT], weights[WorldGen.Biome.ALPINE])
			layers[i] = Vector2(_gen.rock_layer(x, z, h), 0.0)
	var indices := PackedInt32Array()
	indices.resize(cells * cells * 6)
	var faces := PackedVector3Array()
	faces.resize(cells * cells * 6)
	var k := 0
	for iz in cells:
		for ix in cells:
			var a := iz * side + ix
			for corner: int in [a, a + 1, a + side, a + 1, a + side + 1, a + side]:
				indices[k] = corner
				faces[k] = vertices[corner]
				k += 1
	return {"vertices": vertices, "normals": normals, "soil": soil, "rock": rock, "cliffs": cliffs, "layers": layers, "indices": indices, "faces": faces}


func corner_height(ix: int, iz: int) -> float:
	if ix >= -1 and iz >= -1 and ix <= cells + 1 and iz <= cells + 1:
		return _heights[(iz + 1) * _across + ix + 1]
	var key := Vector2i(ix, iz)
	if not _outside.has(key):
		var x := base.x + ix * cell
		var z := base.y + iz * cell
		_outside[key] = RoadNetwork.shaped_height(_gen.height_at(x, z), _field.nearest(x, z, RoadNetwork.SHOULDER))
	return _outside[key]


func corner_normal(ix: int, iz: int) -> Vector3:
	# From all eight neighbours, or ridges that run askew to the grid look like saws.
	var nw := corner_height(ix - 1, iz - 1)
	var ne := corner_height(ix + 1, iz - 1)
	var sw := corner_height(ix - 1, iz + 1)
	var se := corner_height(ix + 1, iz + 1)
	var west := nw + sw + 2.0 * corner_height(ix - 1, iz)
	var east := ne + se + 2.0 * corner_height(ix + 1, iz)
	var north := nw + ne + 2.0 * corner_height(ix, iz - 1)
	var south := sw + se + 2.0 * corner_height(ix, iz + 1)
	return Vector3(west - east, 8.0 * cell, north - south).normalized()


## Snow and soil slide off a crest that falls away steeply on both sides, 0..1. (Its own
## slope is level, so without this the snow on sharp ridges looks like a row of teeth.)
func _holds_soil(ix: int, iz: int) -> float:
	var h := corner_height(ix, iz)
	var falls := Vector2(absf(corner_height(ix - 1, iz) - h) + absf(corner_height(ix + 1, iz) - h),
			absf(corner_height(ix, iz - 1) - h) + absf(corner_height(ix, iz + 1) - h)) / (2.0 * cell)
	return 1.0 - smoothstep(0.9, 1.5, falls.length())


## Height of the drawn ground at a point, measured from the chunk's corner.
func height(x: float, z: float) -> float:
	var ix := floori(x / cell)
	var iz := floori(z / cell)
	var fx := x / cell - ix
	var fz := z / cell - iz
	var b := corner_height(ix + 1, iz)
	var c := corner_height(ix, iz + 1)
	if fx + fz <= 1.0:
		var a := corner_height(ix, iz)
		return a + (b - a) * fx + (c - a) * fz
	var d := corner_height(ix + 1, iz + 1)
	return d + (c - d) * (1.0 - fx) + (b - d) * (1.0 - fz)


func normal(x: float, z: float) -> Vector3:
	var ix := floori(x / cell)
	var iz := floori(z / cell)
	var fx := x / cell - ix
	var fz := z / cell - iz
	return corner_normal(ix, iz).lerp(corner_normal(ix + 1, iz), fx).lerp(
			corner_normal(ix, iz + 1).lerp(corner_normal(ix + 1, iz + 1), fx), fz).normalized()
