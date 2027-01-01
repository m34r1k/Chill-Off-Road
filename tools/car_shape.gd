extends RefCounted
## What every part of the car model shares: its proportions, points on its
## surfaces, and the helpers that build flat-shaded geometry. The parts
## themselves are in car_body.gd, car_wheels.gd and car_extras.gd; build_car.gd
## bakes them.
##
## Car space: +X right, +Y up, -Z forward (the nose), in metres. The shapes are
## fitted to the car's physics, which they don't change: wheels at x ±0.95 with
## radius 0.42, and the two collision boxes in car.tscn.
##
## The cars are the same as far as the front doors. Where the rest is depends on the
## one that's being built (see CarSpecs).

# --- Proportions -----------------------------------------------------------------
const ARCH_RADIUS := 0.52       ## Wheel arch: roomy enough for suspension travel.
const ARCH_Y := -0.46           ## Height of the arch centre.
const SILL := -0.30             ## Bottom edge of the body sides.
const BELT := 0.40              ## Top of the doors, where the glass begins.
const HOOD_FRONT := 0.33        ## Height of the bonnet's front edge.
const NOSE_Z := -1.955
const RAKE := 0.06              ## How far the nose and tailgate lean in at the top.
const WINDSHIELD_Z := -0.62     ## Base of the windscreen.
const ROOF_Y := 1.0
const ROOF_FRONT_Z := -0.16
const DECK_W := 0.80            ## Half-width of the flat top (bonnet, cabin base).
const ROOF_W := 0.69            ## Half-width of the roof: the cabin tapers inward.
const CABIN_BASE := BELT - 0.01
const HOOD_BACK := -0.72        ## The hood's rear edge, where its hinges are.

var specs: Dictionary = CarSpecs.of("marmot"): ## The car that's being built.
	set(value):
		specs = value
		rear_axle = value.rear_axle
		tail_z = value.tail
		roof_rear_z = value.roof_rear
		rear_glass_z = value.rear_glass
		bed = value.bed
var rear_axle := 1.35
var tail_z := 1.935
var roof_rear_z := 1.68
var rear_glass_z := 1.86
var bed := Vector2.ZERO         ## Where a pickup's bed starts and ends.
var materials := {}   ## Name -> Material, filled in by build_car.gd.
var shell := {}       ## The parts modeled in Blender: name -> MeshBuilder, from read_shell().


## Reads what art/export_car.py wrote. Materials keep their names, without the
## ".001" Blender adds to copies.
static func read_shell(file: String) -> Dictionary:
	var document := GLTFDocument.new()
	var state := GLTFState.new()
	var error := document.append_from_file(ProjectSettings.globalize_path(file), state)
	assert(error == OK, "Can't read %s" % file)
	var scene := document.generate_scene(state)
	var parts := {}
	for node in scene.find_children("*", "MeshInstance3D", true, false):
		var b := MeshBuilder.new()
		var place := Transform3D.IDENTITY
		var at := node as Node3D
		while at:
			place = at.transform * place
			at = at.get_parent() as Node3D
		for i in node.mesh.get_surface_count():
			var arrays: Array = node.mesh.surface_get_arrays(i)
			var corners: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var order: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
			var name: String = node.mesh.surface_get_material(i).resource_name.get_slice(".", 0)
			for k in range(0, order.size(), 3):
				b._add(name, [place * corners[order[k]], place * corners[order[k + 1]], place * corners[order[k + 2]]])
		parts[String(node.name)] = b
	scene.free()
	return parts


# --- The body's surface ---------------------------------------------------------------

## Height of the top deck: the bonnet rising to the windscreen, then the beltline.
func _deck(z: float) -> float:
	if z < WINDSHIELD_Z:
		return lerpf(HOOD_FRONT, BELT, clampf(inverse_lerp(NOSE_Z + RAKE, WINDSHIELD_Z, z), 0.0, 1.0))
	return BELT


# --- The cabin --------------------------------------------------------------------------

## The flat side of the cabin with its three windows cut out, `lift` off its
## surface (negative = inside), plus the edges of the holes if `reveal` is set.
func _cabin_side(b: MeshBuilder, material: String, side: float, lift: float, facing: float, reveal := 0.0) -> void:
	var out := Vector3(side * facing, 0.1, 0.0)
	var at := func(z: float, y: float) -> Vector3: return _side_point(z, y, side, lift)
	var windows := _side_windows()
	var y0: float = windows[0][0].y
	var y1: float = windows[0][2].y
	for band in [[CABIN_BASE, y0], [y1, ROOF_Y]]:
		b.quad(material, at.call(_a_pillar_z(band[0]), band[0]), at.call(_d_pillar_z(band[0]), band[0]),
				at.call(_d_pillar_z(band[1]), band[1]), at.call(_a_pillar_z(band[1]), band[1]), out)
	# The pillars, each from one window's edge to the next.
	var low := [_a_pillar_z(y0)]
	var high := [_a_pillar_z(y1)]
	for window in windows:
		low.append_array([window[0].x, window[1].x])
		high.append_array([window[3].x, window[2].x])
	low.append(_d_pillar_z(y0))
	high.append(_d_pillar_z(y1))
	for i in range(0, low.size(), 2):
		b.quad(material, at.call(low[i], y0), at.call(low[i + 1], y0), at.call(high[i + 1], y1), at.call(high[i], y1), out)
	if reveal > 0.0:
		for window in windows:
			_reveal(b, material, window.map(func(p: Vector2) -> Vector3: return _side_point(p.x, p.y, side, lift)),
					window.map(func(p: Vector2) -> Vector3: return _side_point(p.x, p.y, side, lift + reveal)))


## A frame: a quad with a smaller one cut out of it.
func _frame(b: MeshBuilder, material: String, outer: Array, hole: Array, outward: Vector3) -> void:
	for i in 4:
		var k := (i + 1) % 4
		b.quad(material, outer[i], outer[k], hole[k], hole[i], outward)


## The edge of a hole through something thick, facing into the hole.
func _reveal(b: MeshBuilder, material: String, near: Array, far: Array) -> void:
	var middle := _centre(near)
	for i in near.size():
		var k := (i + 1) % near.size()
		b.quad(material, near[i], near[k], far[k], far[i], middle - (near[i] + near[k]) * 0.5)


func _windshield_quad() -> Array:
	return [Vector3(-DECK_W, CABIN_BASE, WINDSHIELD_Z), Vector3(DECK_W, CABIN_BASE, WINDSHIELD_Z),
			Vector3(ROOF_W, ROOF_Y, ROOF_FRONT_Z), Vector3(-ROOF_W, ROOF_Y, ROOF_FRONT_Z)]


func _rear_window_quad() -> Array:
	return [Vector3(DECK_W, CABIN_BASE, rear_glass_z), Vector3(-DECK_W, CABIN_BASE, rear_glass_z),
			Vector3(-ROOF_W, ROOF_Y, roof_rear_z), Vector3(ROOF_W, ROOF_Y, roof_rear_z)]


func _windshield_hole() -> Array:
	return _inset(_windshield_quad(), 0.075, 0.045, 0.06)


func _rear_window_hole() -> Array:
	return _inset(_rear_window_quad(), 0.07, 0.05, 0.05)


## Side windows as (z, y) outlines on the cabin side: front door, rear door, quarter.
## A single cab only has the first, a crew cab the first two.
func _side_windows() -> Array:
	var y0 := BELT + 0.05
	var y1 := ROOF_Y - 0.055
	var front := [Vector2(_a_pillar_z(y0) + 0.08, y0), Vector2(0.44, y0), Vector2(0.44, y1), Vector2(_a_pillar_z(y1) + 0.08, y1)]
	var rear := [Vector2(0.56, y0), Vector2(1.30, y0), Vector2(1.30, y1), Vector2(0.56, y1)]
	if bed != Vector2.ZERO:
		return [front] if rear_glass_z < 1.3 else [front, rear]
	return [
		front,
		rear,
		[Vector2(1.38, y0), Vector2(_d_pillar_z(y0) - 0.09, y0), Vector2(_d_pillar_z(y1) - 0.09, y1), Vector2(1.38, y1)],
	]


func _a_pillar_z(y: float) -> float:
	return lerpf(WINDSHIELD_Z, ROOF_FRONT_Z, inverse_lerp(CABIN_BASE, ROOF_Y, y))


func _d_pillar_z(y: float) -> float:
	return lerpf(rear_glass_z, roof_rear_z, inverse_lerp(CABIN_BASE, ROOF_Y, y))


# --- The driver's door ---------------------------------------------------------------------

const Layout := preload("res://scripts/cabin_layout.gd")

## The door's front edge above the belt line, alongside the windscreen pillar.
func _door_front(y: float) -> float:
	return maxf(_a_pillar_z(y) + 0.03, Layout.DOOR_FRONT)


## What MeshBuilder.take() needs to cut the door out of the car's left side.
func _door_planes() -> Array:
	var slope := (ROOF_FRONT_Z - WINDSHIELD_Z) / (ROOF_Y - CABIN_BASE)
	var forward := Vector3(0.0, slope, -1.0).normalized()
	return [
		Plane(Vector3.RIGHT, -0.5),
		Plane(Vector3.FORWARD, -Layout.DOOR_FRONT),
		Plane(Vector3.BACK, Layout.DOOR_BACK),
		Plane(Vector3.DOWN, -Layout.DOOR_BOTTOM),
		Plane(Vector3.UP, Layout.DOOR_TOP),
		Plane(forward, forward.dot(Vector3(0.0, CABIN_BASE, WINDSHIELD_Z + 0.03))),
	]


# --- Helpers -----------------------------------------------------------------------

## Mirrors a point (or direction) to the left side when side is -1.
func _mx(v: Vector3, side: float) -> Vector3:
	return Vector3(v.x * side, v.y, v.z)


## A point on the cabin's (sloping) side at (z, y), lifted off it by `lift`.
func _side_point(z: float, y: float, side: float, lift: float) -> Vector3:
	var x := lerpf(DECK_W, ROOF_W, inverse_lerp(CABIN_BASE, ROOF_Y, y))
	var normal := Vector3(ROOF_Y - CABIN_BASE, DECK_W - ROOF_W, 0.0).normalized()
	return _mx(Vector3(x, y, z) + normal * lift, side)


## Shrinks a quad [bottom-left, bottom-right, top-right, top-left] inside its frame.
func _inset(quad: Array, side: float, bottom: float, top: float) -> Array:
	var a: Vector3 = quad[0]
	var b: Vector3 = quad[1]
	var c: Vector3 = quad[2]
	var d: Vector3 = quad[3]
	var height := ((a + b) * 0.5).distance_to((c + d) * 0.5)
	var lo := bottom / height
	var hi := 1.0 - top / height
	var a2 := a.lerp(d, lo)
	var b2 := b.lerp(c, lo)
	var d2 := a.lerp(d, hi)
	var c2 := b.lerp(c, hi)
	var u0 := side / a2.distance_to(b2)
	var u1 := side / d2.distance_to(c2)
	return [a2.lerp(b2, u0), b2.lerp(a2, u0), c2.lerp(d2, u1), d2.lerp(c2, u1)]


## Moves a flat polygon off its surface by `distance`, along its own normal.
func _lift(points: Array, roughly: Vector3, distance: float) -> Array:
	var a: Vector3 = points[0]
	var b: Vector3 = points[1]
	var c: Vector3 = points[2]
	var normal := (c - a).cross(b - a).normalized()
	if normal.dot(roughly) < 0.0:
		normal = -normal
	var lifted := []
	for p in points:
		lifted.append(p + normal * distance)
	return lifted


func _box(b: MeshBuilder, material: String, centre: Vector3, size: Vector3, basis := Basis.IDENTITY) -> void:
	var h := size * 0.5
	var faces := [
		[Vector3.RIGHT, Vector3(1, -1, -1), Vector3(1, 1, -1), Vector3(1, 1, 1), Vector3(1, -1, 1)],
		[Vector3.LEFT, Vector3(-1, -1, -1), Vector3(-1, -1, 1), Vector3(-1, 1, 1), Vector3(-1, 1, -1)],
		[Vector3.UP, Vector3(-1, 1, -1), Vector3(-1, 1, 1), Vector3(1, 1, 1), Vector3(1, 1, -1)],
		[Vector3.DOWN, Vector3(-1, -1, -1), Vector3(1, -1, -1), Vector3(1, -1, 1), Vector3(-1, -1, 1)],
		[Vector3.BACK, Vector3(-1, -1, 1), Vector3(1, -1, 1), Vector3(1, 1, 1), Vector3(-1, 1, 1)],
		[Vector3.FORWARD, Vector3(-1, -1, -1), Vector3(-1, 1, -1), Vector3(1, 1, -1), Vector3(1, -1, -1)],
	]
	for f in faces:
		var corners := []
		for i in range(1, 5):
			var unit: Vector3 = f[i]
			corners.append(centre + basis * (unit * h))
		b.quad(material, corners[0], corners[1], corners[2], corners[3], basis * f[0])


## Joins a run of closed outlines (each the same number of points) into a solid,
## closing the ends if asked. Faces point away from the middle, so it suits
## bars, tubes, blocks and cases.
func _loft(b: MeshBuilder, material: String, rings: Array, cap_start := true, cap_end := true) -> void:
	var centres := []
	for ring in rings:
		centres.append(_centre(ring))
	for i in rings.size() - 1:
		var middle: Vector3 = (centres[i] + centres[i + 1]) * 0.5
		for k in rings[i].size():
			var k2: int = (k + 1) % rings[i].size()
			var outward: Vector3 = (rings[i][k] + rings[i][k2] + rings[i + 1][k] + rings[i + 1][k2]) * 0.25 - middle
			b.quad(material, rings[i][k], rings[i][k2], rings[i + 1][k2], rings[i + 1][k], outward)
	if cap_start:
		b.fan(material, rings[0], centres[0] - centres[1])
	if cap_end:
		b.fan(material, rings[-1], centres[-1] - centres[-2])


func _centre(points: Array) -> Vector3:
	var sum := Vector3.ZERO
	for p in points:
		sum += p
	return sum / points.size()


## A round bar bent along a path.
func _tube(b: MeshBuilder, material: String, path: Array, radius: float, sides := 6) -> void:
	var rings := []
	var across := Vector3.ZERO
	for i in path.size():
		var before: Vector3 = (path[i] - path[maxi(i - 1, 0)]).normalized()
		var after: Vector3 = (path[mini(i + 1, path.size() - 1)] - path[i]).normalized()
		var along := (before + after).normalized()
		if i == 0:
			across = along.cross(Vector3.UP if absf(along.y) < 0.9 else Vector3.RIGHT).normalized()
		else:
			across = (across - along * across.dot(along)).normalized()
		var up := along.cross(across)
		var ring := []
		for k in sides:
			var a := TAU * (k + 0.5) / sides
			ring.append(path[i] + (across * cos(a) + up * sin(a)) * radius)
		rings.append(ring)
	_loft(b, material, rings)


## A tube that bends smoothly through the points.
func _hose(b: MeshBuilder, material: String, path: Array, radius: float, sides := 8) -> void:
	_tube(b, material, _smooth(path, 4), radius, sides)


func _smooth(path: Array, steps: int) -> Array:
	var points := []
	for i in path.size() - 1:
		var before: Vector3 = path[maxi(i - 1, 0)]
		var after: Vector3 = path[mini(i + 2, path.size() - 1)]
		for k in steps:
			points.append((path[i] as Vector3).cubic_interpolate(path[i + 1], before, after, float(k) / steps))
	points.append(path[-1])
	return points


## Like _tube, but with a radius for each point of the path.
func _pipe(b: MeshBuilder, material: String, path: Array, radii: Array, sides: int) -> void:
	var rings := []
	var across := Vector3.ZERO
	for i in path.size():
		var along := ((path[mini(i + 1, path.size() - 1)] as Vector3) - (path[maxi(i - 1, 0)] as Vector3)).normalized()
		if i == 0:
			across = along.cross(Vector3.UP if absf(along.y) < 0.9 else Vector3.RIGHT).normalized()
		else:
			across = (across - along * across.dot(along)).normalized()
		var up := along.cross(across)
		var ring := []
		for k in sides:
			var a := TAU * (k + 0.5) / sides
			ring.append(path[i] + (across * cos(a) + up * sin(a)) * radii[i])
		rings.append(ring)
	_loft(b, material, rings)


## A box with its edges cut off, for cases, housings and anything soft.
func _chamfer_box(b: MeshBuilder, material: String, centre: Vector3, size: Vector3, cut: float, basis := Basis.IDENTITY) -> void:
	var h := size * 0.5
	var rings := []
	for end in [[-h.z, cut], [-h.z + cut, 0.0], [h.z - cut, 0.0], [h.z, cut]]:
		var x: float = h.x - end[1]
		var y: float = h.y - end[1]
		var c: float = cut - end[1] * 0.6
		var ring := []
		for p in [Vector2(x, y - c), Vector2(x - c, y), Vector2(-x + c, y), Vector2(-x, y - c),
				Vector2(-x, -y + c), Vector2(-x + c, -y), Vector2(x - c, -y), Vector2(x, -y + c)]:
			ring.append(centre + basis * Vector3(p.x, p.y, end[0]))
		rings.append(ring)
	_loft(b, material, rings)


## Collects flat-shaded triangles per material and turns them into one mesh.
class MeshBuilder:
	var _faces := {}                 # Material -> corners, three to a triangle, wound to face out.
	var _order: Array[String] = []

	## Adds a triangle facing roughly `outward` (the winding is fixed to match).
	func tri(material: String, a: Vector3, b: Vector3, c: Vector3, outward: Vector3) -> void:
		var normal := (c - a).cross(b - a)
		if normal.length_squared() < 1e-12:
			return
		if not _faces.has(material):
			_faces[material] = PackedVector3Array()
			_order.append(material)
		if normal.dot(outward) < 0.0:
			_faces[material].append_array([a, c, b])
		else:
			_faces[material].append_array([a, b, c])

	## A quad given as four corners in order round its edge.
	func quad(material: String, a: Vector3, b: Vector3, c: Vector3, d: Vector3, outward: Vector3) -> void:
		tri(material, a, b, c, outward)
		tri(material, a, c, d, outward)

	## A convex polygon.
	func fan(material: String, points: Array, outward: Vector3) -> void:
		for i in range(1, points.size() - 1):
			tri(material, points[0], points[i], points[i + 1], outward)

	## A copy of the faces of one material that look roughly `toward`.
	func facing(material: String, toward: Vector3, least: float) -> MeshBuilder:
		var found := MeshBuilder.new()
		var corners: PackedVector3Array = _faces.get(material, PackedVector3Array())
		for i in range(0, corners.size(), 3):
			if (corners[i + 2] - corners[i]).cross(corners[i + 1] - corners[i]).normalized().dot(toward) > least:
				found._add(material, [corners[i], corners[i + 1], corners[i + 2]])
		return found

	## Everything in another builder, all of it in one material.
	func add_as(material: String, other: MeshBuilder) -> void:
		for name in other._order:
			for i in range(0, other._faces[name].size(), 3):
				_add(material, [other._faces[name][i], other._faces[name][i + 1], other._faces[name][i + 2]])

	## Moves everything built so far.
	func shift(by: Vector3) -> void:
		for name in _order:
			var corners: PackedVector3Array = _faces[name]
			for i in corners.size():
				corners[i] += by
			_faces[name] = corners

	## Cuts out whatever lies inside all of these planes (on the side they point
	## away from) and returns it.
	func take(planes: Array) -> MeshBuilder:
		var taken := MeshBuilder.new()
		for name in _order.duplicate():
			var corners: PackedVector3Array = _faces[name]
			_faces[name] = PackedVector3Array()
			for i in range(0, corners.size(), 3):
				var rest: Array = [corners[i], corners[i + 1], corners[i + 2]]
				for plane: Plane in planes:
					var inside := []
					var outside := []
					for k in rest.size():
						var p: Vector3 = rest[k]
						var q: Vector3 = rest[(k + 1) % rest.size()]
						var dp := plane.distance_to(p)
						var dq := plane.distance_to(q)
						(inside if dp <= 0.0 else outside).append(p)
						if dp * dq < 0.0:
							var cut := p.lerp(q, dp / (dp - dq))
							inside.append(cut)
							outside.append(cut)
					_add(name, outside)
					rest = inside
					if rest.size() < 3:
						break
				taken._add(name, rest)
		return taken

	## A convex polygon that's already wound the right way.
	func _add(name: String, points: Array) -> void:
		for i in range(1, points.size() - 1):
			if (points[i + 1] - points[0]).cross(points[i] - points[0]).length_squared() < 1e-12:
				continue
			if not _faces.has(name):
				_faces[name] = PackedVector3Array()
				_order.append(name)
			_faces[name].append_array([points[0], points[i], points[i + 1]])

	## Everything from another builder as well.
	func add(other: MeshBuilder) -> void:
		for name in other._order:
			if not _faces.has(name):
				_faces[name] = PackedVector3Array()
				_order.append(name)
			_faces[name].append_array(other._faces[name])

	## `finest` cuts faces up until no edge is longer than that (m). It looks the
	## same, but gives a crash something to bend. 0 leaves them whole. Materials
	## in `coarse` have a limit of their own.
	func commit(materials: Dictionary, finest := 0.0, coarse := {}) -> ArrayMesh:
		var mesh := ArrayMesh.new()
		for name in _order:
			if _faces[name].is_empty():
				continue
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			var corners: PackedVector3Array = _faces[name]
			for i in range(0, corners.size(), 3):
				var normal := (corners[i + 2] - corners[i]).cross(corners[i + 1] - corners[i]).normalized()
				st.set_normal(normal)
				_cut(st, corners[i], corners[i + 1], corners[i + 2], coarse.get(name, finest))
			st.index()
			st.set_material(materials[name])
			st.commit(mesh)
		return mesh

	## Halves the longest edge until they're all short enough. Neighbours always
	## halve the edge they share at the same point, so no cracks open up.
	func _cut(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, finest: float) -> void:
		var ab := a.distance_squared_to(b)
		var bc := b.distance_squared_to(c)
		var ca := c.distance_squared_to(a)
		var longest := maxf(ab, maxf(bc, ca))
		if finest <= 0.0 or longest <= finest * finest:
			st.add_vertex(a)
			st.add_vertex(b)
			st.add_vertex(c)
		elif longest == ab:
			var m := (a + b) * 0.5
			_cut(st, a, m, c, finest)
			_cut(st, m, b, c, finest)
		elif longest == bc:
			var m := (b + c) * 0.5
			_cut(st, a, b, m, finest)
			_cut(st, a, m, c, finest)
		else:
			var m := (c + a) * 0.5
			_cut(st, a, b, m, finest)
			_cut(st, m, b, c, finest)
