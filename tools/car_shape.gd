extends RefCounted
## What every part of the car model shares: its proportions, points on its
## surfaces, and the helpers that build flat-shaded geometry. The parts
## themselves are in car_body.gd, car_wheels.gd and car_extras.gd; build_car.gd
## bakes them.
##
## Car space: +X right, +Y up, -Z forward (the nose), in metres. The shapes are
## fitted to the car's physics, which they don't change: wheels at x ±0.95 and
## z ±1.35 with radius 0.42, and the two collision boxes in car.tscn.

# --- Proportions -----------------------------------------------------------------
const AXLE_Z := 1.35            ## Front axle at -AXLE_Z, rear at +AXLE_Z.
const ARCH_RADIUS := 0.52       ## Wheel arch: roomy enough for suspension travel.
const ARCH_Y := -0.46           ## Height of the arch centre.
const SILL := -0.30             ## Bottom edge of the body sides.
const BELT := 0.40              ## Top of the doors, where the glass begins.
const HOOD_FRONT := 0.33        ## Height of the bonnet's front edge.
const NOSE_Z := -1.955
const TAIL_Z := 1.935
const RAKE := 0.06              ## How far the nose and tailgate lean in at the top.
const WINDSHIELD_Z := -0.62     ## Base of the windscreen.
const ROOF_Y := 1.0
const ROOF_FRONT_Z := -0.16
const ROOF_REAR_Z := 1.68
const REAR_GLASS_Z := 1.86
const DECK_W := 0.80            ## Half-width of the flat top (bonnet, cabin base).
const ROOF_W := 0.69            ## Half-width of the roof: the cabin tapers inward.
const CABIN_BASE := BELT - 0.01

var materials := {}   ## Name -> Material, filled in by build_car.gd.


# --- The body's surface ---------------------------------------------------------------

## Where cross-sections sit along the car: the nose, nine round each wheel arch,
## the base of the windscreen, and the tail. [z, rake].
func _body_stations() -> Array:
	var stations := [[NOSE_Z, RAKE]]
	var start := asin((SILL - ARCH_Y) / ARCH_RADIUS)   # where the arch meets the sill
	for axle in [-AXLE_Z, AXLE_Z]:
		for k in 9:
			var a := lerpf(start, PI - start, k / 8.0)
			stations.append([axle - ARCH_RADIUS * cos(a), 0.0])
		if axle < 0.0:
			stations.append([WINDSHIELD_Z, 0.0])
	stations.append([TAIL_Z, -RAKE])
	return stations


## Right half of the body's cross-section at z, from the top centre round to the
## bottom centre. Over a wheel, the side's lower edge follows the arch, and an
## inner wall closes off the wheel well. A rake leans the higher points in.
func _body_ring(z: float, rake := 0.0) -> Array:
	var top := _deck(z + rake)
	var bottom := _side_bottom(z)
	var ring := [
		Vector3(0.0, top + 0.015, z),          # bonnet centre, very slightly crowned
		Vector3(DECK_W, top, z),
		Vector3(0.865, top - 0.05, z),
		Vector3(0.885, 0.15, z),               # character line: the widest point
		Vector3(0.875, bottom + 0.05, z),
		Vector3(0.85, bottom, z),
		Vector3(0.56, bottom, z),
		Vector3(0.56, SILL, z),
		Vector3(0.0, SILL, z),
	]
	if rake != 0.0:
		for i in ring.size():
			var p: Vector3 = ring[i]
			p.z += rake * clampf((p.y - SILL) / (top - SILL), 0.0, 1.0)
			ring[i] = p
	return ring


## Height of the top deck: the bonnet rising to the windscreen, then the beltline.
func _deck(z: float) -> float:
	if z < WINDSHIELD_Z:
		return lerpf(HOOD_FRONT, BELT, clampf(inverse_lerp(NOSE_Z + RAKE, WINDSHIELD_Z, z), 0.0, 1.0))
	return BELT


## Height of the lower edge of the body side: the sill, or the wheel arch.
func _side_bottom(z: float) -> float:
	var y := SILL
	for axle in [-AXLE_Z, AXLE_Z]:
		var d := absf(z - axle)
		if d < ARCH_RADIUS:
			y = maxf(y, ARCH_Y + sqrt(ARCH_RADIUS * ARCH_RADIUS - d * d))
	return y


# --- Helpers -----------------------------------------------------------------------

## Mirrors a point (or direction) to the left side when side is -1.
func _mx(v: Vector3, side: float) -> Vector3:
	return Vector3(v.x * side, v.y, v.z)


## A point on the cabin's (sloping) side at (z, y), lifted off it by `lift`.
func _side_point(z: float, y: float, side: float, lift: float) -> Vector3:
	var x := lerpf(DECK_W, ROOF_W, inverse_lerp(CABIN_BASE, ROOF_Y, y))
	var normal := Vector3(ROOF_Y - CABIN_BASE, DECK_W - ROOF_W, 0.0).normalized()
	return _mx(Vector3(x, y, z) + normal * lift, side)


func _front_normal() -> Vector3:
	return Vector3(0.0, RAKE, -(HOOD_FRONT - SILL)).normalized()


func _rear_normal() -> Vector3:
	return Vector3(0.0, RAKE, BELT - SILL).normalized()


## A point on the raked front fascia at (x, y), lifted off it by `lift`.
func _front_point(x: float, y: float, lift: float) -> Vector3:
	var t := clampf((y - SILL) / (HOOD_FRONT - SILL), 0.0, 1.0)
	return Vector3(x, y, NOSE_Z + RAKE * t) + _front_normal() * lift


## A point on the raked tailgate at (x, y), lifted off it by `lift`.
func _rear_point(x: float, y: float, lift: float) -> Vector3:
	var t := clampf((y - SILL) / (BELT - SILL), 0.0, 1.0)
	return Vector3(x, y, TAIL_Z - RAKE * t) + _rear_normal() * lift


func _front_rect(b: MeshBuilder, material: String, x0: float, x1: float, y0: float, y1: float, lift: float) -> void:
	b.quad(material, _front_point(x0, y0, lift), _front_point(x1, y0, lift), _front_point(x1, y1, lift), _front_point(x0, y1, lift), _front_normal())


func _rear_rect(b: MeshBuilder, material: String, x0: float, x1: float, y0: float, y1: float, lift: float) -> void:
	b.quad(material, _rear_point(x0, y0, lift), _rear_point(x1, y0, lift), _rear_point(x1, y1, lift), _rear_point(x0, y1, lift), _rear_normal())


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
	var _tools := {}
	var _order: Array[String] = []

	## Adds a triangle facing roughly `outward` (the winding is fixed to match).
	func tri(material: String, a: Vector3, b: Vector3, c: Vector3, outward: Vector3) -> void:
		var normal := (c - a).cross(b - a)
		if normal.length_squared() < 1e-12:
			return
		normal = normal.normalized()
		if normal.dot(outward) < 0.0:
			var swap := b
			b = c
			c = swap
			normal = -normal
		var st := _tool(material)
		st.set_normal(normal)
		st.add_vertex(a)
		st.add_vertex(b)
		st.add_vertex(c)

	## A quad given as four corners in order round its edge.
	func quad(material: String, a: Vector3, b: Vector3, c: Vector3, d: Vector3, outward: Vector3) -> void:
		tri(material, a, b, c, outward)
		tri(material, a, c, d, outward)

	## A convex polygon.
	func fan(material: String, points: Array, outward: Vector3) -> void:
		for i in range(1, points.size() - 1):
			tri(material, points[0], points[i], points[i + 1], outward)

	func commit(materials: Dictionary) -> ArrayMesh:
		var mesh := ArrayMesh.new()
		for name in _order:
			var st: SurfaceTool = _tools[name]
			st.index()
			st.set_material(materials[name])
			st.commit(mesh)
		return mesh

	func _tool(material: String) -> SurfaceTool:
		if not _tools.has(material):
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			_tools[material] = st
			_order.append(material)
		return _tools[material]
