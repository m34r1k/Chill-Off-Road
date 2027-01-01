extends "res://tools/car_shape.gd"
## The low-poly SUV itself: body, glass and lights.

## Strips between neighbouring points of a body cross-section: [material, outward].
const BODY_STRIPS := [
	["paint", Vector3(0.0, 1.0, 0.0)],     # bonnet / top deck
	["paint", Vector3(0.6, 0.8, 0.0)],     # shoulder bevel
	["paint", Vector3(1.0, 0.15, 0.0)],    # upper side, leaning in
	["paint", Vector3(1.0, -0.1, 0.0)],    # lower side
	["paint", Vector3(0.6, -0.8, 0.0)],    # bottom chamfer, the lip of the arch
	["trim", Vector3(0.0, -1.0, 0.0)],     # wheel-well roof
	["trim", Vector3(1.0, 0.0, 0.0)],      # inner wheel-well wall
	["trim", Vector3(0.0, -1.0, 0.0)],     # underbody
]


# --- Body --------------------------------------------------------------------------

func build_body() -> ArrayMesh:
	var b := MeshBuilder.new()
	# The lower body is a run of cross-sections from nose to tail, joined into strips.
	var rings := []
	for station in _body_stations():
		rings.append(_body_ring(station[0], station[1]))
	for side in [1.0, -1.0]:
		for i in rings.size() - 1:
			for k in BODY_STRIPS.size():
				var strip: Array = BODY_STRIPS[k]
				b.quad(strip[0], _mx(rings[i][k], side), _mx(rings[i][k + 1], side),
						_mx(rings[i + 1][k + 1], side), _mx(rings[i + 1][k], side), _mx(strip[1], side))
	_cap(b, rings[0], Vector3(0.0, 0.1, -1.0))
	_cap(b, rings[rings.size() - 1], Vector3(0.0, 0.1, 1.0))
	_cabin(b)
	_pillars(b)
	_front_details(b)
	_rear_details(b)
	_flares(b)
	_side_details(b)
	return b.commit(materials)


## Closes an end of the body (the front fascia or the tailgate).
func _cap(b: MeshBuilder, ring: Array, outward: Vector3) -> void:
	var outline := ring.duplicate()
	for i in range(ring.size() - 2, 0, -1):
		outline.append(_mx(ring[i], -1.0))
	var centre := Vector3.ZERO
	for p in outline:
		centre += p
	centre /= outline.size()
	for i in outline.size():
		b.tri("paint", centre, outline[i], outline[(i + 1) % outline.size()], outward)


## The glasshouse: tapered sides, a raked windscreen and a near-upright rear
## window. It has its own material, so it can be a different colour.
func _cabin(b: MeshBuilder) -> void:
	var rings := [
		_cabin_ring(WINDSHIELD_Z, CABIN_BASE, DECK_W),
		_cabin_ring(ROOF_FRONT_Z, ROOF_Y, ROOF_W),
		_cabin_ring(ROOF_REAR_Z, ROOF_Y, ROOF_W),
		_cabin_ring(REAR_GLASS_Z, CABIN_BASE, DECK_W),
	]
	var hints := [Vector3.UP, Vector3.RIGHT]
	for side in [1.0, -1.0]:
		for i in 3:
			for k in 2:
				b.quad("roof", _mx(rings[i][k], side), _mx(rings[i][k + 1], side),
						_mx(rings[i + 1][k + 1], side), _mx(rings[i + 1][k], side), _mx(hints[k], side))


func _cabin_ring(z: float, y: float, w: float) -> Array:
	return [Vector3(0.0, y, z), Vector3(w, y, z), Vector3(DECK_W, CABIN_BASE, z)]


## Blacked-out B and C pillars, so the side glass reads as one dark band.
func _pillars(b: MeshBuilder) -> void:
	var y0 := BELT + 0.05
	var y1 := ROOF_Y - 0.055
	for side in [1.0, -1.0]:
		for span in [[0.44, 0.56], [1.30, 1.38]]:
			b.fan("trim", [_side_point(span[0], y0, side, 0.003), _side_point(span[1], y0, side, 0.003),
					_side_point(span[1], y1, side, 0.003), _side_point(span[0], y1, side, 0.003)], Vector3(side, 0.1, 0.0))


func _front_details(b: MeshBuilder) -> void:
	_bumper(b, true)
	# Skid plate under the nose.
	b.quad("metal", Vector3(-0.5, -0.31, NOSE_Z - 0.04), Vector3(0.5, -0.31, NOSE_Z - 0.04),
			Vector3(0.5, -0.37, NOSE_Z + 0.5), Vector3(-0.5, -0.37, NOSE_Z + 0.5), Vector3(0.0, -1.0, -0.3))
	# Grille with three slim bars, and dark bezels the headlights sit in.
	_front_rect(b, "trim", -0.40, 0.40, 0.05, 0.26, 0.004)
	for y in [0.105, 0.155, 0.205]:
		_front_rect(b, "metal", -0.38, 0.38, y - 0.009, y + 0.009, 0.008)
	for side in [1.0, -1.0]:
		_front_rect(b, "trim", 0.445 * side, 0.815 * side, 0.10, 0.28, 0.004)
	# Dark cowl along the base of the windscreen.
	var r0 := _body_ring(-0.71)
	var r1 := _body_ring(WINDSHIELD_Z - 0.005)
	for side in [1.0, -1.0]:
		var lift := Vector3(0.0, 0.004, 0.0)
		b.quad("trim", _mx(r0[0], side) + lift, _mx(r0[1], side) + lift, _mx(r1[1], side) + lift, _mx(r1[0], side) + lift, Vector3.UP)


func _rear_details(b: MeshBuilder) -> void:
	_bumper(b, false)
	for side in [1.0, -1.0]:
		_rear_rect(b, "trim", 0.645 * side, 0.855 * side, 0.03, 0.355, 0.004)
	# Bracket the spare wheel hangs from.
	_box(b, "trim", Vector3(0.0, 0.13, _rear_point(0.0, 0.13, 0.0).z + 0.03), Vector3(0.14, 0.14, 0.06))


## A bumper across the nose or tail, its corners swept back round the body.
func _bumper(b: MeshBuilder, front: bool) -> void:
	var out := -1.0 if front else 1.0
	var face := NOSE_Z if front else TAIL_Z
	var top := -0.04 if front else -0.06
	# Cross-section as (distance out from the body, height).
	var profile := [Vector2(-0.06, top), Vector2(0.05, top - 0.01), Vector2(0.09, top - 0.07),
			Vector2(0.09, -0.24), Vector2(0.055, -0.31), Vector2(-0.06, -0.31)]
	var hints := [Vector3(0.0, 1.0, 0.2 * out), Vector3(0.0, 0.6, 0.8 * out), Vector3(0.0, 0.0, out),
			Vector3(0.0, -0.6, 0.8 * out), Vector3(0.0, -1.0, 0.0), Vector3(0.0, 0.0, -out)]
	var sections := []
	for x in [-0.90, -0.80, 0.80, 0.90]:
		var sweep := 0.07 if absf(x) > 0.85 else 0.0
		var section := []
		for p in profile:
			var reach: float = p.x - sweep if p.x > 0.0 else p.x
			section.append(Vector3(x, p.y, face + out * reach))
		sections.append(section)
	for i in 3:
		for k in profile.size():
			var k2 := (k + 1) % profile.size()
			b.quad("trim", sections[i][k], sections[i][k2], sections[i + 1][k2], sections[i + 1][k], hints[k])
	b.fan("trim", sections[0], Vector3(-1.0, 0.0, 0.0))
	b.fan("trim", sections[3], Vector3(1.0, 0.0, 0.0))


## Dark plastic flares round both wheel arches.
func _flares(b: MeshBuilder) -> void:
	var start := asin((SILL - ARCH_Y) / ARCH_RADIUS)
	# Cross-section as (x, distance from the arch centre).
	var section := [Vector2(0.86, ARCH_RADIUS + 0.06), Vector2(1.015, ARCH_RADIUS + 0.045),
			Vector2(1.02, ARCH_RADIUS - 0.005), Vector2(0.86, ARCH_RADIUS - 0.005)]
	for side in [1.0, -1.0]:
		for axle in [-AXLE_Z, AXLE_Z]:
			var previous := []
			for k in 9:
				var a := lerpf(start, PI - start, k / 8.0)
				# Fullest over the top of the wheel, tapering into the body at the ends.
				var fullness := 0.45 + 0.55 * (sin(a) - sin(start)) / (1.0 - sin(start))
				var ring := []
				for p in section:
					var x: float = 0.86 + (p.x - 0.86) * fullness
					var r: float = ARCH_RADIUS + (p.y - ARCH_RADIUS) * (0.6 + 0.4 * fullness)
					ring.append(Vector3(x * side, ARCH_Y + r * sin(a), axle - r * cos(a)))
				if k > 0:
					var mid := lerpf(start, PI - start, (k - 0.5) / 8.0)
					var radial := Vector3(0.0, sin(mid), -cos(mid))
					var hints := [radial + Vector3(side * 0.4, 0.0, 0.0), Vector3(side, 0.0, 0.0), -radial, Vector3(-side, 0.0, 0.0)]
					for j in 4:
						var j2 := (j + 1) % 4
						b.quad("trim", previous[j], ring[j], ring[j2], previous[j2], hints[j])
				previous = ring
				if k == 0:
					b.fan("trim", ring, Vector3(0.0, -cos(start), -sin(start)))
				elif k == 8:
					b.fan("trim", ring, Vector3(0.0, -cos(start), sin(start)))


func _side_details(b: MeshBuilder) -> void:
	for side in [1.0, -1.0]:
		# Side steps between the wheels.
		_box(b, "trim", Vector3(0.885 * side, -0.335, 0.0), Vector3(0.16, 0.05, 1.46))
		# Door handles.
		for z in [-0.12, 0.86]:
			_box(b, "trim", Vector3(0.878 * side, 0.29, z), Vector3(0.025, 0.022, 0.11))
		# Mirrors: body-coloured housing on a dark stalk, dark glass facing back.
		var turn := Basis(Vector3.UP, deg_to_rad(-8.0 * side))
		var housing := Vector3(0.96 * side, 0.54, -0.47)
		_box(b, "paint", housing, Vector3(0.17, 0.10, 0.075), turn)
		_box(b, "trim", Vector3(0.86 * side, 0.5, -0.47), Vector3(0.08, 0.03, 0.035))
		var back := housing + turn * Vector3(0.0, 0.0, 0.0395)
		b.quad("trim", back + turn * Vector3(-0.07, -0.038, 0.0), back + turn * Vector3(0.07, -0.038, 0.0),
				back + turn * Vector3(0.07, 0.038, 0.0), back + turn * Vector3(-0.07, 0.038, 0.0), turn * Vector3.BACK)
	# Door shut lines: thin dark strips following the body's facets.
	for z in [-0.60, 0.50, 1.33]:
		var ring := _body_ring(z)
		for side in [1.0, -1.0]:
			for k in [2, 3]:
				var p: Vector3 = ring[k]
				var q: Vector3 = ring[k + 1]
				var n := Vector3(p.y - q.y, q.x - p.x, 0.0).normalized() * 0.003
				var dz := Vector3(0.0, 0.0, 0.005)
				b.quad("trim", _mx(p + n - dz, side), _mx(q + n - dz, side), _mx(q + n + dz, side), _mx(p + n + dz, side), Vector3(side, 0.0, 0.0))


# --- Glass and lights -----------------------------------------------------

func build_glass() -> ArrayMesh:
	var b := MeshBuilder.new()
	var windscreen := _inset([Vector3(-DECK_W, CABIN_BASE, WINDSHIELD_Z), Vector3(DECK_W, CABIN_BASE, WINDSHIELD_Z),
			Vector3(ROOF_W, ROOF_Y, ROOF_FRONT_Z), Vector3(-ROOF_W, ROOF_Y, ROOF_FRONT_Z)], 0.075, 0.045, 0.06)
	b.fan("glass", _lift(windscreen, Vector3(0.0, 0.6, -0.8), 0.004), Vector3(0.0, 0.6, -0.8))
	var rear := _inset([Vector3(DECK_W, CABIN_BASE, REAR_GLASS_Z), Vector3(-DECK_W, CABIN_BASE, REAR_GLASS_Z),
			Vector3(-ROOF_W, ROOF_Y, ROOF_REAR_Z), Vector3(ROOF_W, ROOF_Y, ROOF_REAR_Z)], 0.07, 0.05, 0.05)
	b.fan("glass", _lift(rear, Vector3(0.0, 0.3, 1.0), 0.004), Vector3(0.0, 0.3, 1.0))
	for side in [1.0, -1.0]:
		for window in _side_windows():
			var points := []
			for p in window:
				points.append(_side_point(p.x, p.y, side, 0.004))
			b.fan("glass", points, Vector3(side, 0.1, 0.0))
	return b.commit(materials)


## Side windows as (z, y) outlines on the cabin side: front door, rear door, quarter.
func _side_windows() -> Array:
	var y0 := BELT + 0.05
	var y1 := ROOF_Y - 0.055
	return [
		[Vector2(_a_pillar_z(y0) + 0.08, y0), Vector2(0.44, y0), Vector2(0.44, y1), Vector2(_a_pillar_z(y1) + 0.08, y1)],
		[Vector2(0.56, y0), Vector2(1.30, y0), Vector2(1.30, y1), Vector2(0.56, y1)],
		[Vector2(1.38, y0), Vector2(_d_pillar_z(y0) - 0.09, y0), Vector2(_d_pillar_z(y1) - 0.09, y1), Vector2(1.38, y1)],
	]


func _a_pillar_z(y: float) -> float:
	return lerpf(WINDSHIELD_Z, ROOF_FRONT_Z, inverse_lerp(CABIN_BASE, ROOF_Y, y))


func _d_pillar_z(y: float) -> float:
	return lerpf(REAR_GLASS_Z, ROOF_REAR_Z, inverse_lerp(CABIN_BASE, ROOF_Y, y))


## One headlight lens, standing slightly proud of its bezel.
func build_headlight(side: float) -> ArrayMesh:
	var b := MeshBuilder.new()
	var outline := [Vector2(0.48, 0.13), Vector2(0.765, 0.13), Vector2(0.79, 0.19),
			Vector2(0.765, 0.255), Vector2(0.48, 0.255), Vector2(0.462, 0.19)]
	_lens(b, "lamp", outline, side, true)
	return b.commit(materials)


func build_taillights() -> ArrayMesh:
	var b := MeshBuilder.new()
	var outline := [Vector2(0.67, 0.05), Vector2(0.83, 0.05), Vector2(0.83, 0.33), Vector2(0.67, 0.33)]
	for side in [1.0, -1.0]:
		_lens(b, "tail", outline, side, false)
	return b.commit(materials)


func _lens(b: MeshBuilder, material: String, outline: Array, side: float, front: bool) -> void:
	var face := []
	var base := []
	var centre := Vector3.ZERO
	for p in outline:
		var x: float = p.x * side
		face.append(_front_point(x, p.y, 0.012) if front else _rear_point(x, p.y, 0.01))
		base.append(_front_point(x, p.y, 0.003) if front else _rear_point(x, p.y, 0.003))
		centre += face[face.size() - 1]
	centre /= outline.size()
	var normal := _front_normal() if front else _rear_normal()
	b.fan(material, face, normal)
	for i in outline.size():
		var i2 := (i + 1) % outline.size()
		var edge_mid: Vector3 = (face[i] + face[i2]) * 0.5
		b.quad(material, face[i], face[i2], base[i2], base[i], edge_mid - centre)
