class_name CarDents
extends Node3D
## Bends the car where it gets hit.
##
## Every crash is remembered as a dent: where it landed, which way it pushed,
## how deep, and whether the thing was a post, a boulder or a wall. Each panel's
## corners are then moved by it: pushed in at the front, folding up behind, and
## back to normal where the metal is stiff. The same goes for whatever is bolted
## on, so bumpers, racks and decals follow the panel they're on.
##
## The car's collision shape is dented as well, in slices, so a nose wrapped
## round a tree really is, and the gap isn't just for show.
##
## Bending takes some tens of milliseconds, so it runs on another thread and the
## new panels are swapped in a few frames after the blow. Nothing runs, and the
## original meshes are used, while the car is whole.

const NARROW := 0.44           ## How wide the notch left by a post is (m).
const BROAD := 1.15            ## How far the panels beside it are dragged along (m).
const DEEPEST := 0.62          ## No single blow pushes further in than this (m).
const MOST := 0.85             ## Nor do all of them together move a point further (m).
const BREAKS_LAMP := 0.07      ## How far a lamp can be pushed before it breaks (m).
const BREAKS_GLASS := 0.055
const BENDS_WHEEL := 0.03      ## How far a wheel has to be pushed before it stays bent (m)...
const BREAKS_SPRING := 0.1     ## ...and before its spring and damper are done for as well.
const FLATTENS := 0.15         ## A wheel knocked this far loses its tire.

## Slices the collision box is cut into, across the nose and tail. The middle is cut in four.
const ACROSS := [-0.85, -0.51, -0.17, 0.17, 0.51, 0.85]
const END := 1.0               ## How long the pieces at the nose and tail are (m).
const HALF_HEIGHT := 0.35

## Materials of thin things lying on a panel. Once both are bent these are drawn
## this much nearer to the camera (m), so the panel doesn't poke through.
const ON_TOP := {"trim_on": 0.02, "decal": 0.02, "decal_soft": 0.02,
		"lamp": 0.027, "tail": 0.027, "glass": 0.027, "metal_on": 0.03}

## The car's panes of glass and lamps, by roughly where their middles are.
static var panes := {}
static var lamps := {}

var dents: Array[Dictionary] = []
var nose_crush := 0.0          ## How far the middle of the nose has been pushed in (m).

var _car: Car
var _skins := {}               # MeshInstance3D -> Bendable
var _busy := false
var _task := -1                # The worker's task, while there is one.
var _age := 0                  # Goes up with every repair, so late work is thrown away.
var _cells: Array[Dictionary] = []
var _broken := {}              # Panes and lamps that are gone.
var _cracked := {}             # Panes that are crazed but still in.
var _on_top := {}               # Material -> how much nearer.


## One mesh and how it's bent right now. Only touched by the worker while it's busy.
class Bendable:
	var source: Mesh
	var hood := false
	var surfaces := []             # [corners (indices into points), material, arrays from the mesh]
	var rest := PackedVector3Array()
	var points := PackedVector3Array()
	var shade := PackedFloat32Array()
	var done := 0                  # How many dents it has taken so far.
	var bent := []                 # The finished surfaces: [arrays, material].


func _ready() -> void:
	_car = get_parent()
	for file in ON_TOP:
		_on_top[load("res://models/materials/%s.tres" % file)] = ON_TOP[file]
	process_mode = Node.PROCESS_MODE_ALWAYS # the camera moves in the menu too
	_car.replaced.connect(_measure)
	_measure()
	set_process(false)


func _measure() -> void:
	panes = CarSpecs.now().panes
	var back: float = CarSpecs.now().tail - 0.035
	lamps = {"HeadlightL": Vector3(-0.625, 0.19, -1.92), "HeadlightR": Vector3(0.625, 0.19, -1.92),
			"TailL": Vector3(-0.75, 0.19, back), "TailR": Vector3(0.75, 0.19, back)}


## Puts a mesh on part of the car. If the car is already dented, so is the part.
func wear(part: MeshInstance3D, mesh: Mesh, hood := false) -> void:
	if _skins.has(part) and _skins[part].source == mesh:
		return
	part.mesh = mesh
	if mesh == null:
		_skins.erase(part)
		return
	var skin := Bendable.new()
	skin.source = mesh
	skin.hood = hood
	# Read now rather than in the middle of a crash: it has to wait for the graphics card.
	for i in mesh.get_surface_count():
		skin.surfaces.append([null, mesh.surface_get_material(i), mesh.surface_get_arrays(i)])
	_skins[part] = skin
	if not dents.is_empty():
		_start()


func forget(part: MeshInstance3D) -> void:
	_skins.erase(part)


func is_dented() -> bool:
	return not dents.is_empty()


## Where a point of the car has ended up after everything that hit it.
func where(p: Vector3, hood := false) -> Vector3:
	for dent in dents:
		p = moved(p, dent, hood)
	return p


## Something hit the car at `at`, pushing along `dir` (both in the car's space).
## kind: "post" (a tree), "lump" (a rock) or "flat" (the ground, a cliff).
## Returns how far it went in.
func push(at: Vector3, dir: Vector3, kmh: float, kind: String) -> float:
	dir = dir.normalized()
	# How much there is to crush before the stiff cage round the seats: the closer
	# to it, the less gives. The nose is long and soft, the doors are neither.
	var room := 0.5
	var soft := 1.0
	if absf(dir.z) > absf(dir.x) and absf(dir.z) > absf(dir.y):
		room = clampf(-0.5 - at.z if dir.z > 0.0 else at.z - CarSpecs.now().cage, 0.3, 1.4)
		soft = 1.0 if dir.z > 0.0 else 0.8
	elif absf(dir.y) > absf(dir.x):
		room = 0.45
		soft = 0.65
	else:
		room = clampf(absf(at.x) - 0.25, 0.3, 0.6)
		soft = 0.75
	var depth := minf(clampf(0.0115 * (kmh - 9.0), 0.0, DEEPEST) * soft, room / 1.65)
	if depth < 0.012:
		return 0.0
	var narrow := NARROW
	var broad := BROAD
	var upright := 0.25        # A post is as hard at the top as at the bottom.
	var focus := 0.62
	match kind:
		"lump":
			narrow = 0.5
			broad = 0.95
			upright = 0.9
		"flat":
			narrow = 0.9
			broad = 1.6
			upright = 0.5
			focus = 0.3
	_add({"at": at, "dir": dir, "depth": depth, "reach": room, "narrow": narrow * narrow, "broad": broad * broad,
			"upright": upright, "focus": focus, "seed": randf() * TAU, "nose": dir.z > 0.6 and at.z < -0.9})
	return depth


## The car has blown up: panels burst outward, everything breaks.
func blast() -> void:
	_add({"blast": true, "depth": 0.3, "seed": randf() * TAU})


## Fire blackens what's round `at`.
func soot(at: Vector3, radius: float, strength: float) -> void:
	_add({"soot": strength, "at": at, "radius": radius, "depth": 0.0})


## Like new.
func clear() -> void:
	_age += 1
	dents.clear()
	_broken.clear()
	_cracked.clear()
	nose_crush = 0.0
	for part: MeshInstance3D in _skins.keys():
		var old: Bendable = _skins[part]
		var skin := Bendable.new()
		skin.source = old.source
		skin.hood = old.hood
		if not _busy and not old.rest.is_empty():
			# Already taken apart: no need to do that again.
			skin.surfaces = old.surfaces
			skin.rest = old.rest
			skin.points = old.rest.duplicate()
			skin.shade.resize(old.rest.size())
			skin.shade.fill(1.0)
		else:
			for s in old.surfaces:
				skin.surfaces.append([null, s[1], s[2]])
		_skins[part] = skin
		part.mesh = old.source
	set_process(false)
	for material: StandardMaterial3D in _on_top:
		material.z_clip_scale = 1.0
	for cell in _cells:
		cell.shape.queue_free()
	_cells.clear()
	(_car.get_node("BodyShape") as CollisionShape3D).disabled = false
	for wheel in _car.wheels:
		wheel.mend()
	_show_lamps()


func _add(dent: Dictionary) -> void:
	dents.append(dent)
	if not dent.has("soot"):
		_break_things(dent)
		_bend_wheels(dent)
		_dent_shape(dent)
		if dent.get("nose", false) or dent.has("blast"):
			nose_crush = maxf(nose_crush, dent.depth)
		set_process(true)
	_start()


## What a given z_clip_scale is worth in meters grows with the square of the
## distance, so it's worked out again for wherever the camera is now.
func _process(_delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	var away := maxf(camera.global_position.distance_to(_car.global_position), 1.5)
	for material: StandardMaterial3D in _on_top:
		material.z_clip_scale = 1.0 - _on_top[material] * camera.near / (away * away)


# --- Bending ------------------------------------------------------------------------

## Where a dent moves a point to. `plain` leaves out the folds, for the
## collision shape.
static func moved(p: Vector3, dent: Dictionary, hood := false, plain := false) -> Vector3:
	if dent.has("soot"):
		return p
	var swirl: float = dent.seed
	if dent.has("blast"):
		if plain:
			return p
		# Out from the middle of the car, each panel by its own amount.
		var from := Vector3(p.x, maxf(p.y - 0.1, 0.0), p.z * 0.25)
		var puff := 0.05 + 0.05 * sin(p.x * 3.1 + swirl) * sin(p.z * 2.3 + swirl * 2.0) + 0.045 * _fold(p.z * 1.15 + p.y * 1.3 + swirl)
		puff *= smoothstep(-0.3, 0.1, p.y)
		return p + from.normalized() * puff + _ripple(p, swirl) * 0.014
	var rel: Vector3 = p - dent.at
	var dir: Vector3 = dent.dir
	var t := rel.dot(dir)
	if t >= dent.reach:
		return p
	var aside := rel - dir * t
	aside.y *= dent.upright
	var far := aside.length_squared()
	var press: float = dent.depth * (dent.focus * exp(-far / dent.narrow) + (1.0 - dent.focus) * exp(-far / dent.broad))
	if press < 0.002:
		return p
	# Pushed all the way at the front, less and less towards the stiff part.
	var s: float = clampf(t / dent.reach, 0.0, 1.0)
	var left := 1.0 - s
	var to := p + dir * press * left * left * (1.0 + 2.0 * s)
	if plain:
		return to
	# What's squeezed has to go somewhere: it folds, mostly outward.
	var squeezed := press * (0.3 + 2.5 * s * left)
	var outward := Vector3(signf(p.x) * smoothstep(0.55, 0.86, absf(p.x)), smoothstep(0.05, 0.34, p.y) * (0.45 if absf(p.x) > 0.86 else 1.0), 0.0)
	outward -= dir * outward.dot(dir)
	to += outward * squeezed * (0.12 + 0.3 * _fold(t * 3.0 + sin(aside.x * 2.2 + aside.y * 3.0 + swirl) * 0.3 + swirl))
	to += _ripple(p, swirl) * squeezed * 0.1
	if hood and dent.nose:
		# Held at its hinges and pushed from the front, the hood folds up in the middle.
		var z := clampf(inverse_lerp(-1.9, -0.72, p.z), 0.0, 1.0)
		var rise := 0.5 * press + 0.13 * sqrt(press)
		to.y += rise * minf(z / 0.46, (1.0 - z) / 0.54)
	return to


## Ridges and valleys, two to a fold, between -1 and 1.
static func _fold(x: float) -> float:
	return sin(x * PI)


static func _ripple(p: Vector3, swirl: float) -> Vector3:
	return Vector3(sin(p.y * 9.0 + p.z * 6.0 + swirl), sin(p.x * 7.0 + p.z * 6.5 + swirl * 1.7), sin(p.x * 6.0 + p.y * 10.0 + swirl * 2.3))


func _start() -> void:
	if _busy:
		return
	var work := []
	for part: MeshInstance3D in _skins.keys():
		if not is_instance_valid(part):
			_skins.erase(part)
		elif _skins[part].done < dents.size():
			work.append([part, _skins[part]])
	if work.is_empty():
		return
	_busy = true
	var list := dents.duplicate()
	_task = WorkerThreadPool.add_task(_bend.bind(work, list, _broken.duplicate(), _cracked.duplicate(), _age))


## Runs on a worker thread.
func _bend(work: Array, list: Array, broken: Dictionary, cracked: Dictionary, age: int) -> void:
	for item in work:
		var skin: Bendable = item[1]
		if skin.rest.is_empty():
			_unpack(skin)
		for i in range(skin.done, list.size()):
			_press(skin, list[i])
		skin.done = list.size()
		skin.bent = []
		for surface in skin.surfaces:
			skin.bent.append([_facets(skin, surface[0], surface[1], broken, cracked), surface[1]])
	_finish.call_deferred(work, age)


func _finish(work: Array, age: int) -> void:
	_collect()
	_busy = false
	if age == _age:
		for item in work:
			if is_instance_valid(item[0]) and _skins.get(item[0]) == item[1]:
				var mesh := ArrayMesh.new()
				for surface in item[1].bent:
					if surface[0].is_empty():
						continue
					mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, surface[0])
					mesh.surface_set_material(mesh.get_surface_count() - 1, surface[1])
				(item[0] as MeshInstance3D).mesh = mesh
	# More may have happened meanwhile.
	_start()


## Tasks have to be picked up once they're done, or they crash the game as it quits.
func _collect() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1


func _exit_tree() -> void:
	_collect()


## Finds the points that faces share, so each is only moved once and stays one
## point: nothing tears.
func _unpack(skin: Bendable) -> void:
	var known := {}
	for surface in skin.surfaces:
		var vertices: PackedVector3Array = surface[2][Mesh.ARRAY_VERTEX]
		var indices := (surface[2][Mesh.ARRAY_INDEX] as PackedInt32Array).duplicate()
		var which := PackedInt32Array()
		which.resize(vertices.size())
		for i in vertices.size():
			var at: int = known.get(vertices[i], -1)
			if at < 0:
				at = skin.rest.size()
				known[vertices[i]] = at
				skin.rest.append(vertices[i])
			which[i] = at
		for i in indices.size():
			indices[i] = which[indices[i]]
		surface[0] = indices
	skin.points = skin.rest.duplicate()
	skin.shade.resize(skin.rest.size())
	skin.shade.fill(1.0)


func _press(skin: Bendable, dent: Dictionary) -> void:
	var points := skin.points
	var shade := skin.shade
	if dent.has("soot"):
		for i in points.size():
			var near: float = 1.0 - smoothstep(0.35, 1.0, points[i].distance_to(dent.at) / dent.radius)
			shade[i] = minf(shade[i], 1.0 - dent.soot * near)
		skin.shade = shade
		return
	var rest := skin.rest
	var hood := skin.hood
	for i in points.size():
		var p := points[i]
		var to := moved(p, dent, hood)
		if to == p:
			continue
		var off := to - rest[i]
		if off.length_squared() > MOST * MOST:
			to = rest[i] + off.limit_length(MOST)
		points[i] = to
		# Paint cracks and darkens where the metal creases.
		shade[i] = minf(shade[i], 1.0 - minf(to.distance_to(p) * 0.9, 0.4))
	skin.points = points
	skin.shade = shade


## The bent points as flat faces again, each with its own new direction.
func _facets(skin: Bendable, corners: PackedInt32Array, material: Material, broken: Dictionary, cracked: Dictionary) -> Array:
	var points := skin.points
	var shade := skin.shade
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	vertices.resize(corners.size())
	normals.resize(corners.size())
	colors.resize(corners.size())
	var glass := material == CarStyle.glass_material
	var tail: bool = material.resource_path.ends_with("/tail.tres")
	var n := 0
	for i in range(0, corners.size(), 3):
		var ia := corners[i]
		var ib := corners[i + 1]
		var ic := corners[i + 2]
		var a := points[ia]
		var b := points[ib]
		var c := points[ic]
		var normal := (c - a).cross(b - a).normalized()
		if glass or tail:
			var middle := (skin.rest[ia] + skin.rest[ib] + skin.rest[ic]) / 3.0
			var chance := _chance(middle)
			if tail and broken.has("TailL" if middle.x < 0.0 else "TailR"):
				continue
			if glass:
				var pane := pane_at(middle)
				if broken.has(pane):
					# Only splinters are left, mostly along the edges of the frame.
					var out := absf(middle.y - panes[pane].y) / 0.24
					if chance > 0.55 * smoothstep(0.35, 0.9, out) + 0.03:
						continue
				elif cracked.has(pane):
					normal = (normal + Vector3(chance - 0.5, fposmod(chance * 7.3, 1.0) - 0.5, fposmod(chance * 13.7, 1.0) - 0.5) * 0.35).normalized()
		vertices[n] = a
		vertices[n + 1] = b
		vertices[n + 2] = c
		normals[n] = normal
		normals[n + 1] = normal
		normals[n + 2] = normal
		colors[n] = Color(shade[ia], shade[ia], shade[ia])
		colors[n + 1] = Color(shade[ib], shade[ib], shade[ib])
		colors[n + 2] = Color(shade[ic], shade[ic], shade[ic])
		n += 3
	if n == 0:
		return []
	vertices.resize(n)
	normals.resize(n)
	colors.resize(n)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	return arrays


## Always the same number (0..1) for the same spot.
static func _chance(p: Vector3) -> float:
	return fposmod(sin(p.x * 127.1 + p.y * 311.7 + p.z * 74.7) * 43758.5453, 1.0)


static func pane_at(p: Vector3) -> String:
	if absf(p.x) < 0.69:
		return "rear" if p.z > 0.3 else "front"
	var pane := ("left_" if p.x < 0.0 else "right_") + ("1" if p.z < 0.5 else ("2" if p.z < 1.34 else "3"))
	return pane if panes.has(pane) else "rear"


# --- What breaks with it -----------------------------------------------------------------

func _break_things(dent: Dictionary) -> void:
	if dent.has("blast"):
		for key in panes.keys() + lamps.keys():
			_broken[key] = true
	else:
		for pane: String in panes:
			if moved(panes[pane], dent, false, true).distance_to(panes[pane]) > BREAKS_GLASS:
				_broken[pane] = true
		for lamp: String in lamps:
			if moved(lamps[lamp], dent, false, true).distance_to(lamps[lamp]) > BREAKS_LAMP:
				_broken[lamp] = true
		# A hard blow to the nose twists the frame of the windshield.
		if dent.nose and dent.depth > 0.2:
			_cracked["front"] = true
	_show_lamps()


## A broken headlight is a dark hole without a beam.
func _show_lamps() -> void:
	for side in ["L", "R"]:
		var whole := not _broken.has("Headlight" + side)
		(_car.get_node("Headlight" + side) as Node3D).visible = whole
		(_car.get_node("Beam" + side) as Node3D).visible = whole


func is_broken(part: String) -> bool:
	return _broken.has(part)


## Wheels near the blow are knocked back and out of line.
func _bend_wheels(dent: Dictionary) -> void:
	for wheel in _car.wheels:
		var side := signf(wheel.position.x)
		if dent.has("blast"):
			wheel.knock(Vector3(0.0, 0.0, randf_range(-0.04, 0.04)), randf_range(-0.28, 0.28), side * randf_range(0.05, 0.22), true)
			wheel.sag = randf_range(0.06, 0.2)
			continue
		var at := Vector3(wheel.position.x * 0.94, -0.25, wheel.position.z)
		var off := moved(at, dent, false, true) - at
		if off.length() < BENDS_WHEEL:
			continue
		# The nearer the front of the wheel is to the blow, the more that end turns in.
		var toe := side * off.z * 2.2 - off.x * 1.8
		wheel.knock(off * 0.5, clampf(toe, -0.32, 0.32), side * minf(off.length() * 0.7, 0.2), off.length() > FLATTENS)
		if off.length() > BREAKS_SPRING:
			wheel.sag = clampf(wheel.sag + off.length() * 0.45, 0.0, 0.12)


# --- The shape that hits things ------------------------------------------------------------

func _dent_shape(dent: Dictionary) -> void:
	if dent.has("blast") or dent.depth < 0.05 or absf(dent.dir.y) > 0.8:
		return
	if _cells.is_empty():
		_cut_shape()
	for cell in _cells:
		var corners: PackedVector3Array = cell.corners
		var points := PackedVector3Array()
		for i in corners.size():
			corners[i] = moved(corners[i], dent, false, true)
			points.append(corners[i] + Vector3.UP * HALF_HEIGHT)
			points.append(corners[i] + Vector3.DOWN * HALF_HEIGHT)
		cell.corners = corners
		(cell.shape.shape as ConvexPolygonShape3D).points = points


## Swaps the plain box for slices that can each be pushed in.
func _cut_shape() -> void:
	var outlines := []
	var nose := CarSpecs.NOSE
	var tail: float = CarSpecs.now().tail + 0.015
	for end in [[nose, nose + END], [tail - END, tail]]:
		for i in ACROSS.size() - 1:
			outlines.append([ACROSS[i], ACROSS[i + 1], end[0], end[1]])
	for i in 4:
		outlines.append([ACROSS[0], ACROSS[-1], lerpf(nose + END, tail - END, i * 0.25), lerpf(nose + END, tail - END, (i + 1) * 0.25)])
	for o in outlines:
		var shape := CollisionShape3D.new()
		shape.shape = ConvexPolygonShape3D.new()
		_car.add_child(shape)
		_cells.append({"shape": shape, "corners": PackedVector3Array([Vector3(o[0], 0, o[2]), Vector3(o[1], 0, o[2]), Vector3(o[1], 0, o[3]), Vector3(o[0], 0, o[3])])})
	(_car.get_node("BodyShape") as CollisionShape3D).disabled = true
