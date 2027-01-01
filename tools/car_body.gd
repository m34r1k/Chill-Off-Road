extends "res://tools/car_shape.gd"
## The low-poly SUV itself: body, engine bay, hood, glass and lights. Panels are
## cut up finely, so crashes can bend them (see scripts/car_dents.gd).

const FINE := 0.19             ## Longest edge on a panel (m).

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

## The body, and the driver's door cut out of it: {"body", "door"}.
func build_body() -> Dictionary:
	var b := MeshBuilder.new()
	# The lower body is a run of cross-sections from nose to tail, joined into strips.
	var rings := []
	for station in _body_stations():
		rings.append(_body_ring(station[0], station[1]))
	for side in [1.0, -1.0]:
		for i in rings.size() - 1:
			for k in BODY_STRIPS.size():
				# The hood is a part of its own, over the engine bay.
				if k == 0 and rings[i + 1][0].z <= HOOD_BACK + 0.001:
					continue
				# Nor is there anything over the seats but the cabin.
				if k == 0 and rings[i][0].z >= WINDSHIELD_Z - 0.001 and rings[i + 1][0].z <= REAR_GLASS_Z + 0.001:
					continue
				var strip: Array = BODY_STRIPS[k]
				b.quad(strip[0], _mx(rings[i][k], side), _mx(rings[i][k + 1], side),
						_mx(rings[i + 1][k + 1], side), _mx(rings[i + 1][k], side), _mx(strip[1], side))
	_cap(b, rings[0], Vector3(0.0, 0.1, -1.0))
	_cap(b, rings[rings.size() - 1], Vector3(0.0, 0.1, 1.0))
	_engine_bay(b)
	_cabin(b)
	_pillars(b)
	_front_details(b)
	_rear_details(b)
	_flares(b)
	_side_details(b)
	var door := b.take(_door_planes())
	_mirror(b, 1.0)
	_mirror(door, -1.0)
	var coarse := {"trim": 0.32, "metal": 0.3}
	return {"body": b.commit(materials, FINE, coarse), "door": door.commit(materials, FINE, coarse)}


const BAY_FRONT := -1.872
const BAY_BACK := -0.738
const BAY_SHELF := 0.075       ## Just over the wheel wells.
const BAY_FLOOR := -0.285

## The box under the hood: painted inner wings with a shelf over each wheel, the
## firewall behind, and the crossmember the hood latches to in front.
func _engine_bay(b: MeshBuilder) -> void:
	for side in [1.0, -1.0]:
		var in_x := Vector3(-side, 0.0, 0.0)
		# A gutter round the opening, then the wing.
		var z0 := NOSE_Z + RAKE
		var t0 := _deck(z0)
		var t1 := _deck(HOOD_BACK)
		b.quad("paint", Vector3(0.8 * side, t0, z0), Vector3(0.8 * side, t1, HOOD_BACK), Vector3(0.796 * side, t1 - 0.035, HOOD_BACK), Vector3(0.796 * side, t0 - 0.035, z0), in_x)
		b.quad("trim", Vector3(0.796 * side, t0 - 0.035, z0), Vector3(0.796 * side, t1 - 0.035, HOOD_BACK), Vector3(0.755 * side, t1 - 0.035, HOOD_BACK), Vector3(0.755 * side, t0 - 0.035, z0), Vector3.UP)
		b.quad("paint", Vector3(0.755 * side, t0 - 0.035, z0), Vector3(0.755 * side, t1 - 0.035, HOOD_BACK), Vector3(0.755 * side, BAY_SHELF, HOOD_BACK), Vector3(0.755 * side, BAY_SHELF, z0), in_x)
		b.quad("paint", Vector3(0.755 * side, BAY_SHELF, NOSE_Z + RAKE), Vector3(0.755 * side, BAY_SHELF, HOOD_BACK), Vector3(0.55 * side, BAY_SHELF, HOOD_BACK), Vector3(0.55 * side, BAY_SHELF, NOSE_Z + RAKE), Vector3.UP)
		b.quad("paint", Vector3(0.55 * side, BAY_SHELF, NOSE_Z + RAKE), Vector3(0.55 * side, BAY_SHELF, HOOD_BACK), Vector3(0.55 * side, BAY_FLOOR, HOOD_BACK), Vector3(0.55 * side, BAY_FLOOR, NOSE_Z + RAKE), in_x)
		# Firewall with a mat on it, and the scuttle above.
		b.quad("trim", Vector3(0.0, BAY_FLOOR, BAY_BACK), Vector3(0.8 * side, BAY_FLOOR, BAY_BACK), Vector3(0.8 * side, 0.34, BAY_BACK), Vector3(0.0, 0.34, BAY_BACK), Vector3.FORWARD)
		b.quad("paint", Vector3(0.0, 0.34, BAY_BACK), Vector3(0.8 * side, 0.34, BAY_BACK), Vector3(0.8 * side, _deck(HOOD_BACK), HOOD_BACK), Vector3(0.0, _deck(HOOD_BACK) + 0.015, HOOD_BACK), Vector3(0.0, 1.0, -0.5))
		b.quad("trim", Vector3(0.0, BAY_FLOOR, NOSE_Z + RAKE), Vector3(0.55 * side, BAY_FLOOR, NOSE_Z + RAKE), Vector3(0.55 * side, BAY_FLOOR, HOOD_BACK), Vector3(0.0, BAY_FLOOR, HOOD_BACK), Vector3.UP)
		# Behind the grille.
		b.quad("paint", Vector3(0.0, HOOD_FRONT + 0.012, NOSE_Z + RAKE), Vector3(0.8 * side, HOOD_FRONT, NOSE_Z + RAKE), Vector3(0.79 * side, HOOD_FRONT - 0.05, BAY_FRONT), Vector3(0.0, HOOD_FRONT - 0.04, BAY_FRONT), Vector3(0.0, 1.0, 0.5))
		b.quad("trim", Vector3(0.0, HOOD_FRONT - 0.04, BAY_FRONT), Vector3(0.79 * side, HOOD_FRONT - 0.05, BAY_FRONT), Vector3(0.79 * side, BAY_FLOOR, BAY_FRONT), Vector3(0.0, BAY_FLOOR, BAY_FRONT), Vector3.BACK)


## The hood: a skin with a slight crown, its edges folded down, and a pressed
## frame with a sound-proofing mat underneath. Built where it lies when shut.
func build_hood() -> ArrayMesh:
	var b := MeshBuilder.new()
	var z0 := NOSE_Z + RAKE + 0.003
	var z1 := HOOD_BACK - 0.005
	const W := DECK_W - 0.007
	const THICK := 0.03
	var top := func(x: float, z: float) -> Vector3: return Vector3(x, _deck(z) + 0.015 * (1.0 - absf(x) / DECK_W), z)
	var low := func(x: float, z: float, by: float) -> Vector3: return top.call(x, z) - Vector3(0.0, by, 0.0)
	for side in [1.0, -1.0]:
		b.quad("paint", top.call(0.0, z0), top.call(W * side, z0), top.call(W * side, z1), top.call(0.0, z1), Vector3.UP)
		b.quad("paint", low.call(0.0, z0, 0.014), low.call(W * side, z0, 0.014), low.call(W * side, z1, 0.014), low.call(0.0, z1, 0.014), Vector3.DOWN)
		b.quad("paint", top.call(W * side, z0), top.call(W * side, z1), low.call(W * side, z1, THICK), low.call(W * side, z0, THICK), Vector3(side, 0.0, 0.0))
		b.quad("paint", top.call(0.0, z0), top.call(W * side, z0), low.call(W * side, z0, THICK), low.call(0.0, z0, THICK), Vector3.FORWARD)
		b.quad("paint", top.call(0.0, z1), top.call(W * side, z1), low.call(W * side, z1, THICK), low.call(0.0, z1, THICK), Vector3.BACK)
		# The frame: along the edges, across both ends, and a V down to the latch.
		for bar in [[[W - 0.05, z0 + 0.04], [W - 0.05, z1 - 0.04]], [[0.0, z0 + 0.045], [W - 0.05, z0 + 0.045]], [[0.0, z1 - 0.045], [W - 0.05, z1 - 0.045]],
				[[0.1, z0 + 0.05], [W - 0.1, z1 - 0.06]]]:
			_hood_bar(b, top, Vector2(bar[0][0] * side, bar[0][1]), Vector2(bar[1][0] * side, bar[1][1]))
		# The mat, in two halves between the bars.
		var mat := [Vector2(0.0, z0 + 0.12), Vector2(0.07, z0 + 0.12), Vector2(0.53, z1 - 0.12), Vector2(0.0, z1 - 0.12)]
		b.fan("trim_on", mat.map(func(p: Vector2) -> Vector3: return low.call(p.x * side, p.y, 0.019)), Vector3.DOWN)
	# The loop that the latch grabs.
	_tube(b, "metal", [low.call(-0.03, z0 + 0.045, 0.03), low.call(-0.03, z0 + 0.045, 0.06), low.call(0.03, z0 + 0.045, 0.06), low.call(0.03, z0 + 0.045, 0.03)], 0.005)
	return b.commit(materials, 0.17)


func _hood_bar(b: MeshBuilder, top: Callable, from: Vector2, to: Vector2) -> void:
	var across := (to - from).orthogonal().normalized() * 0.03
	var at := func(p: Vector2, by: float) -> Vector3: return top.call(p.x, p.y) - Vector3(0.0, by, 0.0)
	var inner := across * 0.6
	b.quad("paint", at.call(from + inner, 0.03), at.call(from - inner, 0.03), at.call(to - inner, 0.03), at.call(to + inner, 0.03), Vector3.DOWN)
	for s in [1.0, -1.0]:
		b.quad("paint", at.call(from + across * s, 0.014), at.call(from + inner * s, 0.03), at.call(to + inner * s, 0.03), at.call(to + across * s, 0.014), Vector3(across.x * s, -0.03, across.y * s))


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
	_frame(b, "roof", _windshield_quad(), _windshield_hole(), Vector3(0.0, 0.6, -0.8))
	_frame(b, "roof", _rear_window_quad(), _rear_window_hole(), Vector3(0.0, 0.3, 1.0))
	b.quad("roof", Vector3(-ROOF_W, ROOF_Y, ROOF_FRONT_Z), Vector3(ROOF_W, ROOF_Y, ROOF_FRONT_Z),
			Vector3(ROOF_W, ROOF_Y, ROOF_REAR_Z), Vector3(-ROOF_W, ROOF_Y, ROOF_REAR_Z), Vector3.UP)
	for side in [1.0, -1.0]:
		_cabin_side(b, "roof", side, 0.0, 1.0)


## Blacked-out B and C pillars, so the side glass reads as one dark band.
func _pillars(b: MeshBuilder) -> void:
	var y0 := BELT + 0.05
	var y1 := ROOF_Y - 0.055
	for side in [1.0, -1.0]:
		for span in [[0.44, 0.56], [1.30, 1.38]]:
			b.fan("trim_on", [_side_point(span[0], y0, side, 0.003), _side_point(span[1], y0, side, 0.003),
					_side_point(span[1], y1, side, 0.003), _side_point(span[0], y1, side, 0.003)], Vector3(side, 0.1, 0.0))


func _front_details(b: MeshBuilder) -> void:
	_bumper(b, true)
	# Skid plate under the nose.
	b.quad("metal", Vector3(-0.5, -0.31, NOSE_Z - 0.04), Vector3(0.5, -0.31, NOSE_Z - 0.04),
			Vector3(0.5, -0.37, NOSE_Z + 0.5), Vector3(-0.5, -0.37, NOSE_Z + 0.5), Vector3(0.0, -1.0, -0.3))
	# Grille with three slim bars, and dark bezels the headlights sit in.
	_front_rect(b, "trim_on", -0.40, 0.40, 0.05, 0.26, 0.004)
	for y in [0.105, 0.155, 0.205]:
		_front_rect(b, "metal_on", -0.38, 0.38, y - 0.009, y + 0.009, 0.008)
	for side in [1.0, -1.0]:
		_front_rect(b, "trim_on", 0.445 * side, 0.815 * side, 0.10, 0.28, 0.004)
	# Dark cowl along the base of the windscreen.
	var r0 := _body_ring(-0.71)
	var r1 := _body_ring(WINDSHIELD_Z - 0.005)
	for side in [1.0, -1.0]:
		var lift := Vector3(0.0, 0.004, 0.0)
		b.quad("trim_on", _mx(r0[0], side) + lift, _mx(r0[1], side) + lift, _mx(r1[1], side) + lift, _mx(r1[0], side) + lift, Vector3.UP)


func _rear_details(b: MeshBuilder) -> void:
	_bumper(b, false)
	for side in [1.0, -1.0]:
		_rear_rect(b, "trim_on", 0.645 * side, 0.855 * side, 0.03, 0.355, 0.004)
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
	# Door shut lines: thin dark strips following the body's facets.
	for z in [-0.60, 0.50, 1.33]:
		var ring := _body_ring(z)
		for side in [1.0, -1.0]:
			for k in [2, 3]:
				var p: Vector3 = ring[k]
				var q: Vector3 = ring[k + 1]
				var n := Vector3(p.y - q.y, q.x - p.x, 0.0).normalized() * 0.003
				var dz := Vector3(0.0, 0.0, 0.005)
				b.quad("trim_on", _mx(p + n - dz, side), _mx(q + n - dz, side), _mx(q + n + dz, side), _mx(p + n + dz, side), Vector3(side, 0.0, 0.0))


## A door mirror: a body-colored shell round the glass, on an arm that stands on
## the top of the door.
func _mirror(b: MeshBuilder, side: float) -> void:
	var turn := Basis(Vector3.UP, -Layout.SIDE_MIRROR_TURN * side)
	var at := _mx(Layout.SIDE_MIRROR_AT, side)
	var glass: Vector2 = Layout.SIDE_MIRROR_SIZE
	# The shell, rounded off towards the front.
	var rings := []
	for r in [[-0.052, 0.55], [-0.04, 0.8], [-0.012, 0.97], [0.03, 1.0]]:
		var h: Vector2 = (glass * 0.5 + Vector2(0.014, 0.014)) * r[1]
		var c: float = 0.02 * r[1]
		rings.append([Vector2(h.x, h.y - c), Vector2(h.x - c, h.y), Vector2(-h.x + c, h.y), Vector2(-h.x, h.y - c),
				Vector2(-h.x, -h.y + c), Vector2(-h.x + c, -h.y), Vector2(h.x - c, -h.y), Vector2(h.x, -h.y + c)
				].map(func(p: Vector2) -> Vector3: return at + turn * Vector3(p.x, p.y, r[0])))
	_loft(b, "paint", rings)
	_chamfer_box(b, "trim", at + turn * Vector3(0.0, 0.0, 0.029), Vector3(glass.x + 0.014, glass.y + 0.014, 0.012), 0.004, turn)
	var back := at + turn * Vector3(0.0, 0.0, Layout.SIDE_MIRROR_FACE)
	var w := glass * 0.5
	b.quad("mirror", back + turn * Vector3(-w.x, -w.y, 0.0), back + turn * Vector3(w.x, -w.y, 0.0),
			back + turn * Vector3(w.x, w.y, 0.0), back + turn * Vector3(-w.x, w.y, 0.0), turn * Vector3.BACK)
	# The arm: out of a foot on the door's shoulder, up into the shell.
	_chamfer_box(b, "trim", _mx(Vector3(0.843, 0.382, -0.47), side), Vector3(0.07, 0.024, 0.11), 0.008, Basis(Vector3.BACK, -0.55 * side))
	var arm := []
	for r in [[Vector3(0.838, 0.375, -0.47), 0.016, 0.042], [Vector3(0.872, 0.43, -0.472), 0.013, 0.034], [Vector3(0.925, 0.478, -0.474), 0.012, 0.028], [Vector3(0.95, 0.51, -0.475), 0.014, 0.028]]:
		var across: Vector3 = Vector3(0.75, -0.66, 0.0) * r[1]
		var along := Vector3(0.0, 0.0, r[2])
		arm.append([r[0] + across + along * 0.6, r[0] + across - along * 0.6, r[0] - along, r[0] - across - along * 0.6, r[0] - across + along * 0.6, r[0] + along].map(func(p: Vector3) -> Vector3: return _mx(p, side)))
	_loft(b, "trim", arm)


# --- Glass and lights -----------------------------------------------------

## All the windows, or just the one in the driver's door.
func build_glass(door: bool) -> ArrayMesh:
	var b := MeshBuilder.new()
	var panes := _panes(0.004)
	for i in panes.size():
		if (i == DOOR_PANE) == door:
			b.fan("glass", panes[i][0], panes[i][1])
	return b.commit(materials, FINE)


const DOOR_PANE := 5           ## Which of the panes below that is.


## Every window as [outline, which way it faces], `lift` above the cabin.
func _panes(lift: float) -> Array:
	var windscreen := _windshield_hole()
	var rear := _rear_window_hole()
	var panes := [
		[_lift(windscreen, Vector3(0.0, 0.6, -0.8), lift), Vector3(0.0, 0.6, -0.8)],
		[_lift(rear, Vector3(0.0, 0.3, 1.0), lift), Vector3(0.0, 0.3, 1.0)],
	]
	for side in [1.0, -1.0]:
		for window in _side_windows():
			var points := []
			for p in window:
				points.append(_side_point(p.x, p.y, side, lift))
			panes.append([points, Vector3(side, 0.1, 0.0)])
	return panes


## One headlight lens, standing slightly proud of its bezel.
func build_headlight(side: float) -> ArrayMesh:
	var b := MeshBuilder.new()
	var outline := [Vector2(0.48, 0.13), Vector2(0.765, 0.13), Vector2(0.79, 0.19),
			Vector2(0.765, 0.255), Vector2(0.48, 0.255), Vector2(0.462, 0.19)]
	_lens(b, "lamp", outline, side, true)
	return b.commit(materials, 0.17)


func build_taillights() -> ArrayMesh:
	var b := MeshBuilder.new()
	var outline := [Vector2(0.67, 0.05), Vector2(0.83, 0.05), Vector2(0.83, 0.33), Vector2(0.67, 0.33)]
	for side in [1.0, -1.0]:
		_lens(b, "tail", outline, side, false)
	return b.commit(materials, 0.17)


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
