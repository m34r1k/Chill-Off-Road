class_name TerrainDeform
extends Node3D
## Soft ground gives way under the tyres. On mud, sand and snow each tyre
## settles into the surface, rolls a little heavier, and presses a rut into
## the ground with the pushed-aside earth heaped up along both sides. Ruts
## stay where they were made (the last kilometre or so of driving), so you can
## look back and see the way you came.
##
## A rut is a strip of low geometry laid over the terrain, built a
## few sections at a time as the tyre rolls on. Its shader (rut.gdshader)
## draws it on top of the ground beneath, the way a decal does, so the
## terrain chunks never need rebuilding.

@export var car_path: NodePath
@export var world_path: NodePath
@export var terrain_fx_path: NodePath

## How each soft surface gives way:
##   sink  how far the tyre settles in (m)
##   berm  height of the heaped edges either side of the rut (m)
##   drag  how much heavier the tyre rolls
## Mud and snow are deeper in some spots than others: the tyre sinks as deep as
## the ground is there, and berm and drag go from the first value where it's
## shallowest to the second where it's deepest (`depth`, in m).
const SOFT := {
	World.Surface.MUD: {"depth": [RoadNetwork.MUD_SHALLOW, RoadNetwork.MUD_DEEP], "berm": [0.04, 0.13], "drag": [1.8, 7.5]},
	World.Surface.SAND: {"sink": 0.05, "berm": 0.05, "drag": 1.8},
	World.Surface.SNOW: {"depth": [World.SNOW_SHALLOW, World.SNOW_DEEP], "berm": [0.05, 0.14], "drag": [1.6, 6.0]},
}
const SPACING := 0.45            ## Metres between cross-sections along a rut.
const BREAK_DISTANCE := 3.0      ## A bigger jump (fast travel, reset) starts a new rut.
const SECTIONS_PER_STRIP := 24   ## The rut being pressed is rebuilt as it grows, so keep it short.
const MAX_STRIPS := 400          ## Oldest ruts disappear past this (~1 km of driving).
const DRAW_DISTANCE := 150.0
## Across a rut, from one side to the other (m): outer edge, berm crest,
## floor edge, floor edge, berm crest, outer edge. The floor is a little wider
## than the 0.34 m tyre, and wider still under one with little air in it.
const PROFILE := [-0.33, -0.2, -0.15, 0.15, 0.2, 0.33]
const RAISED := [0.0, 1.0, 0.0, 0.0, 1.0, 0.0]
## Colour of each of those points: 0 the ground beside it, 1 heaped edge, 2 floor.
const POINT_COLOR := [0, 1, 2, 2, 1, 0]
const RUT_SHADER := preload("res://shaders/rut.gdshader")

var _car: Car
var _world: World
var _fx: TerrainFX
var _material: ShaderMaterial
var _ruts: Array[Rut] = []                  # The rut each tyre is pressing right now.
var _finished: Array[MeshInstance3D] = []   # Oldest first.
var _serial := 0


## One cross-section of a rut.
class Section:
	var centre := Vector3.ZERO          # True world position under the tyre.
	var side := Vector3.RIGHT           # Across the rut, flat.
	var ground := PackedFloat32Array()  # Ground height at each PROFILE point.
	var spread := 1.0                   # How much wider than PROFILE it is.
	var berm := 0.0
	var colors := []                    # [ground, slope, floor]; alpha = wetness.


## The stretch of rut one tyre is pressing.
class Rut:
	var sections: Array[Section] = []
	var node: MeshInstance3D
	var origin := Vector3.ZERO          # True world position the mesh is built around.
	var surface := -1


func _ready() -> void:
	add_to_group("terrain_deform")
	_car = get_node(car_path)
	_world = get_node(world_path)
	_fx = get_node(terrain_fx_path)
	_material = ShaderMaterial.new()
	_material.shader = RUT_SHADER
	for wheel in _car.wheels:
		_ruts.append(Rut.new())
	_world.origin_shifted.connect(_on_origin_shifted)


## How many finished stretches of rut are lying about (for the debug panel).
func strip_count() -> int:
	return _finished.size()


func _process(_delta: float) -> void:
	for i in _car.wheels.size():
		var wheel := _car.wheels[i]
		var surface := _fx.surface_under(i)
		var soft: Dictionary = SOFT.get(surface, {})
		if soft.has("depth"):
			soft = _at_depth(soft, _fx.depth_under(i))
		wheel.sink_target = soft.get("sink", 0.0)
		wheel.soft_drag = soft.get("drag", 1.0)
		if soft.is_empty() or not wheel.grounded or _car.freeze:
			_end_rut(i)
		else:
			_press(i, wheel, surface, soft)


## How mud or snow of a given depth (m) gives way.
func _at_depth(limits: Dictionary, depth: float) -> Dictionary:
	var t := clampf(inverse_lerp(limits.depth[0], limits.depth[1], depth), 0.0, 1.0)
	return {"sink": depth, "berm": lerpf(limits.berm[0], limits.berm[1], t), "drag": lerpf(limits.drag[0], limits.drag[1], t)}


func _press(i: int, wheel: Wheel, surface: int, soft: Dictionary) -> void:
	var here := wheel.contact_point
	var rut := _ruts[i]
	var side := Vector3(wheel.global_basis.x.x, 0.0, wheel.global_basis.x.z).normalized()
	if not rut.sections.is_empty():
		var last := rut.sections[-1]
		var step := Vector3(here.x + _world.origin_offset.x - last.centre.x, 0.0, here.z + _world.origin_offset.z - last.centre.z)
		if step.length() > BREAK_DISTANCE or surface != rut.surface:
			_end_rut(i)
			rut = _ruts[i]
		elif step.length() < SPACING:
			return
		else:
			side = Vector3(step.z, 0.0, -step.x).normalized()
			if side.dot(last.side) < 0.0:
				side = -side # reversing: keep the strip from twisting

	if rut.sections.is_empty():
		# A fresh rut starts flat and rises to full depth over its first section.
		rut.surface = surface
		rut.origin = here + _world.origin_offset
		_attach_node(rut)
		rut.sections.append(_section(here, side, surface, 0.0, i))
		return

	rut.sections.append(_section(here, side, surface, soft.berm, i))
	if rut.sections.size() >= SECTIONS_PER_STRIP:
		_split(i)
	else:
		_rebuild(rut)


## Measures the ground across the tyre's path at a scene-space point.
func _section(at: Vector3, side: Vector3, surface: int, berm: float, wheel_index: int) -> Section:
	var s := Section.new()
	s.centre = at + _world.origin_offset
	s.side = side
	s.berm = berm
	s.spread = _car.wheels[wheel_index].spread()
	# On a dirt track the rut is pressed into the track's ribbon, which sits a
	# few centimetres above the terrain.
	var lift := _world.road_lift_local(at)
	for u: float in PROFILE:
		s.ground.append(_world.ground_height_local(at + side * u * s.spread) + lift)
	s.colors = _colors(surface, _fx.color_under(wheel_index))
	return s


## Rut colours from the ground colour, as [ground, slope, floor]. Alpha is how
## wet and glossy it looks.
func _colors(surface: int, ground: Color) -> Array:
	var slope: Color
	var floor: Color
	match surface:
		World.Surface.MUD:
			# Churned edges; the bottom is dark and damp. Much shinier than this
			# and it mirrors the sky, which turns brown mud blue.
			slope = _wet(ground.darkened(0.18), 0.0)
			floor = _wet(ground.darkened(0.1).lerp(Color(0.24, 0.15, 0.08), 0.45), 0.1)
		World.Surface.SAND:
			# Loose, pale sand pushed up; the packed bottom a shade darker.
			slope = _wet(ground.lightened(0.05), 0.0)
			floor = _wet(ground.darkened(0.14), 0.05)
		_:
			# Fresh snow heaped up bright; the pressed bottom a cool blue-grey.
			slope = _wet(ground.lightened(0.02), 0.0)
			floor = _wet(ground.darkened(0.12).lerp(Color(0.66, 0.72, 0.82), 0.12), 0.1)
	return [_wet(ground, 0.0), slope, floor]


func _wet(color: Color, wetness: float) -> Color:
	return Color(color.r, color.g, color.b, wetness)


## The rut has grown long enough: keep it as it is and carry on with a new
## one, starting from the same section so there's no gap.
func _split(i: int) -> void:
	var rut := _ruts[i]
	_rebuild(rut)
	_keep(rut.node)
	var last := rut.sections[-1]
	var next := Rut.new()
	next.surface = rut.surface
	next.origin = last.centre
	_attach_node(next)
	next.sections.append(last)
	_ruts[i] = next


## The tyre has left soft ground (or the air, or was moved): taper the rut
## off and leave it be.
func _end_rut(i: int) -> void:
	var rut := _ruts[i]
	if rut.sections.is_empty():
		return
	if rut.sections.size() >= 2:
		rut.sections[-1].berm = 0.0
		_rebuild(rut)
		_keep(rut.node)
	else:
		rut.node.queue_free()
	_ruts[i] = Rut.new()


func _keep(node: MeshInstance3D) -> void:
	_finished.append(node)
	while _finished.size() > MAX_STRIPS:
		_finished.pop_front().queue_free()


func _attach_node(rut: Rut) -> void:
	var node := MeshInstance3D.new()
	node.mesh = ArrayMesh.new()
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.visibility_range_end = DRAW_DISTANCE
	node.position = Vector3(rut.origin.x - _world.origin_offset.x, 0.0, rut.origin.z - _world.origin_offset.z)
	add_child(node)
	# Neighbouring ruts get different nudges toward the camera (see the shader).
	node.set_instance_shader_parameter("layer", float(_serial % 6))
	_serial += 1
	rut.node = node


func _rebuild(rut: Rut) -> void:
	var mesh := rut.node.mesh as ArrayMesh
	mesh.clear_surfaces()
	if rut.sections.size() < 2:
		return
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	var across := PROFILE.size()
	for section in rut.sections:
		vertices.append_array(_row(section, rut.origin))
	for k in rut.sections.size():
		var section := rut.sections[k]
		var before := maxi(k - 1, 0) * across
		var after := mini(k + 1, rut.sections.size() - 1) * across
		var here := k * across
		# The lie of the land under the rut: it's shaded partly as that, so the heaped
		# edges stay as soft as the ground they came from.
		var land := _upward(vertices[here + across - 1] - vertices[here], vertices[after] - vertices[before])
		for j in across:
			var side := vertices[here + mini(j + 1, across - 1)] - vertices[here + maxi(j - 1, 0)]
			var own := _upward(side, vertices[after + j] - vertices[before + j])
			normals.append(land if j == 0 or j == across - 1 else land.lerp(own, 0.6).normalized())
			colors.append(section.colors[POINT_COLOR[j]])
			if k > 0 and j > 0:
				var c := here + j
				_add_triangle(indices, vertices, c - across - 1, c - across, c - 1)
				_add_triangle(indices, vertices, c - across, c, c - 1)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, _material)


## The points across one section, relative to the rut's origin.
func _row(s: Section, origin: Vector3) -> PackedVector3Array:
	var row := PackedVector3Array()
	for j in PROFILE.size():
		var u: float = PROFILE[j] * s.spread
		row.append(Vector3(s.centre.x + s.side.x * u - origin.x, s.ground[j] + RAISED[j] * s.berm, s.centre.z + s.side.z * u - origin.z))
	return row


func _upward(a: Vector3, b: Vector3) -> Vector3:
	var normal := a.cross(b)
	if normal.length_squared() < 1e-10:
		return Vector3.UP
	return (normal if normal.y > 0.0 else -normal).normalized()


## Adds a triangle facing up.
func _add_triangle(indices: PackedInt32Array, vertices: PackedVector3Array, a: int, b: int, c: int) -> void:
	if (vertices[c] - vertices[a]).cross(vertices[b] - vertices[a]).y < 0.0:
		indices.append_array([a, c, b])
	else:
		indices.append_array([a, b, c])


func _on_origin_shifted(offset: Vector3) -> void:
	for node in _finished:
		node.position -= offset
	for rut in _ruts:
		if rut.node:
			rut.node.position -= offset
