class_name RoadSurface
extends RefCounted
## Draws the dirt tracks of one chunk onto its ground. Across a track: a soft edge that
## melts into the land beside it, a dusty verge, a wheel rut, a middle strip where grass
## comes and goes, then the same again mirrored.
##
## Where tracks meet, each point is coloured by how far it is from all of them at once.
## So they run together into one worn patch of dirt with rounded corners, instead of
## lying across each other.

## Points across a track, in half widths. Ruts sit under the car's wheels, about a metre
## either side of the middle.
const ACROSS := [-1.1, -0.86, -0.62, -0.42, -0.18, 0.18, 0.42, 0.62, 0.86, 1.1]
const NEAR := 14.0               ## Another track within this changes how this one is drawn (m).
## The worn patch where tracks cross or end: rings of points round the middle (m).
const RINGS := [1.3, 2.6, 3.7, 4.8, 6.0, 7.4]
const SPOKES := 20

var _ground: ChunkGround
var _field: RoadNetwork.Field
var _roads: RoadNetwork
var _gen: WorldGen
var _vertices := PackedVector3Array()
var _normals := PackedVector3Array()
var _colors := PackedColorArray()
var _cover := PackedVector2Array()
var _indices := PackedInt32Array()
var _hidden := PackedByteArray()  # 1: lies on another track, which is drawn there already. 2: beside the road.


## What a track is made of at some point along it.
class Look:
	var dirt: Color
	var rut: Color
	var middle: Color
	var verge: Color
	var soak := 0.0


func _init(ground: ChunkGround, field: RoadNetwork.Field, roads: RoadNetwork, gen: WorldGen) -> void:
	_ground = ground
	_field = field
	_roads = roads
	_gen = gen


## The mesh, or nothing if no road comes by. Each chunk draws the stretches whose middle
## falls inside it.
func build() -> Dictionary:
	var size := _ground.cells * _ground.cell
	var rect := Rect2(_ground.base, Vector2.ONE * size)
	var meets := PackedVector2Array()
	var inside := []              # Per road, the stretches drawn here.
	for li in _field.lines.size():
		var points := _field.lines[li]
		var here := PackedInt32Array()
		var row := -1
		var row_of := -1          # Which point of the road that row is at.
		for i in points.size() - 1:
			var mid := (points[i] + points[i + 1]) * 0.5
			if not rect.has_point(Vector2(mid.x, mid.z)):
				continue
			here.append(i)
			if row_of != i:
				row = _add_row(li, i)
			var next := _add_row(li, i + 1)
			for j in ACROSS.size() - 1:
				_add_triangle(row + j, row + j + 1, next + j)
				_add_triangle(row + j + 1, next + j + 1, next + j)
			row = next
			row_of = i + 1
		inside.append(here)
		for end: Vector3 in [points[0], points[points.size() - 1]]:
			_note_meeting(meets, Vector2(end.x, end.z), rect)
	for a in inside.size():
		for b in range(a + 1, inside.size()):
			_find_crossings(_field.lines[a], inside[a], _field.lines[b], inside[b], rect, meets)
	for spot in meets:
		_add_patch(spot)
	if _indices.is_empty():
		return {}
	return {"vertices": _vertices, "normals": _normals, "colors": _colors, "cover": _cover, "indices": _indices}


func _note_meeting(meets: PackedVector2Array, spot: Vector2, rect: Rect2) -> void:
	if not rect.has_point(spot):
		return
	for other in meets:
		if other.distance_to(spot) < 3.0:
			return
	meets.append(spot)


func _find_crossings(one: PackedVector3Array, here: PackedInt32Array, two: PackedVector3Array, there: PackedInt32Array, rect: Rect2, meets: PackedVector2Array) -> void:
	for i in here:
		var a := Vector2(one[i].x, one[i].z)
		var b := Vector2(one[i + 1].x, one[i + 1].z)
		for j in there:
			var c := Vector2(two[j].x, two[j].z)
			if absf(c.x - a.x) > 6.0 or absf(c.y - a.y) > 6.0:
				continue
			var spot = Geometry2D.segment_intersects_segment(a, b, c, Vector2(two[j + 1].x, two[j + 1].z))
			if spot != null:
				_note_meeting(meets, spot, rect)


## The points across a road at one of its own points. Returns the first one's number.
func _add_row(li: int, i: int) -> int:
	var first := _vertices.size()
	var points := _field.lines[li]
	var p := points[i]
	var before := points[maxi(i - 1, 0)]
	var after := points[mini(i + 1, points.size() - 1)]
	var along := Vector2(after.x - before.x, after.z - before.z).normalized()
	var side := Vector2(along.y, -along.x)
	var look := _look_at(p.x, p.z, p.y)
	var wander := 1.0 + 0.14 * _gen.variation(p.x * 3.0, p.z * 3.0)
	# How close the next road is, and whether it's one that's drawn on top of this one.
	var apart := INF
	var under := false
	if _field.lines.size() > 1:
		var distances := _field.distances(p.x, p.z, NEAR)
		for other in distances.size():
			if other != li and distances[other] < apart:
				apart = distances[other]
			if other < li and distances[other] < NEAR:
				under = true
	for across: float in ACROSS:
		var out := across * (wander if absf(across) > 1.0 else 1.0) * RoadNetwork.HALF_WIDTH
		var at := Vector2(p.x, p.z) + side * out
		if apart < NEAR:
			_add_merged_point(at, look, 0.012 if not under else 0.0, li)
		else:
			_add_point(at, look, 1.1 if absf(across) > 1.0 else absf(across), 0.0, 0.0, false)
	return first


## Worn ground round the spot where roads cross or end.
func _add_patch(spot: Vector2) -> void:
	var look := _look_at(spot.x, spot.y, _ground.height(spot.x - _ground.base.x, spot.y - _ground.base.y))
	var middle := _vertices.size()
	_add_merged_point(spot, look, 0.024)
	for ring: float in RINGS:
		for k in SPOKES:
			_add_merged_point(spot + Vector2.from_angle(TAU * k / SPOKES) * ring, look, 0.024)
	for k in SPOKES:
		var next := (k + 1) % SPOKES
		_add_triangle(middle, middle + 1 + k, middle + 1 + next)
		for ring in RINGS.size() - 1:
			var a := middle + 1 + ring * SPOKES
			_add_triangle(a + k, a + next, a + SPOKES + k)
			_add_triangle(a + next, a + SPOKES + next, a + SPOKES + k)


## A point somewhere near more than one road. `li` is the road it's drawn for, if any.
func _add_merged_point(at: Vector2, look: Look, lift: float, li := -1) -> void:
	var distances := _field.distances(at.x, at.y, NEAR)
	var closest := INF
	var second := INF
	var hidden := false
	for other in distances.size():
		var d := distances[other]
		if d < closest:
			second = closest
			closest = d
		elif d < second:
			second = d
		if other < li and d < RoadNetwork.HALF_WIDTH * 0.8:
			hidden = true
	# Nobody keeps to the ruts where roads meet.
	var open := 1.0 - smoothstep(3.0, 9.0, second)
	_add_point(at, look, minf(RoadNetwork.Field.merged(distances) / RoadNetwork.HALF_WIDTH, 1.1), open, lift, hidden)


func _add_point(at: Vector2, look: Look, across: float, open: float, lift: float, hidden: bool) -> void:
	var x := at.x - _ground.base.x
	var z := at.y - _ground.base.y
	var middle := look.middle.lerp(look.dirt, open)
	var rut := look.rut.lerp(look.dirt, open)
	var color: Color
	if across < 0.42:
		color = middle.lerp(rut, smoothstep(0.18, 0.42, across))
	elif across < 0.86:
		color = rut.lerp(look.verge, smoothstep(0.62, 0.86, across))
	else:
		color = look.verge
	color.a = look.soak # how far rain can turn this to mud
	_vertices.append(Vector3(x, _ground.height(x, z) + World.road_lift(minf(across, 1.0)) + lift, z))
	_normals.append(_ground.normal(x, z))
	_colors.append(color)
	_cover.append(Vector2(clampf((1.1 - across) / 0.24, 0.0, 1.0), 0.0))
	_hidden.append(1 if hidden else (2 if across >= 1.1 else 0))


func _add_triangle(a: int, b: int, c: int) -> void:
	if _hidden[a] and _hidden[a] == _hidden[b] and _hidden[b] == _hidden[c]:
		return
	var p := _vertices[a]
	var q := _vertices[b]
	var r := _vertices[c]
	# Always facing up, also where a tight bend folds the inside of a road over.
	if (r.z - p.z) * (q.x - p.x) - (r.x - p.x) * (q.z - p.z) < 0.0:
		_indices.append_array([a, c, b])
	else:
		_indices.append_array([a, b, c])


func _look_at(x: float, z: float, height: float) -> Look:
	var look := Look.new()
	var weights := _gen.biome_weights(x, z)
	var mud := _roads.mud_at(x, z, weights)
	var grass := _gen.soil_color_at(x, z, weights, 1.0, height)
	var grassy := (0.2 + 0.4 * smoothstep(-0.3, 0.5, _gen.variation(x * 2.5, z * 2.5))) * (1.0 - mud * 0.8)
	look.soak = _roads.soak(weights)
	look.dirt = _roads.mud_color(_roads.dirt_color(weights), mud, _roads.softness_at(x, z))
	look.rut = look.dirt.darkened(0.07 + mud * 0.14)
	look.middle = look.dirt.lerp(grass, grassy)
	look.verge = look.dirt.lerp(grass, 0.15 * (1.0 - mud))
	return look
