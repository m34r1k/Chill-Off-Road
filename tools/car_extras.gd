extends "res://tools/car_shape.gd"
## Everything that can be fitted to the SUV: roof racks and what they carry,
## front bars, a snorkel, ladder and mud flaps, what's under it (axles, springs,
## engine, gearbox, exhausts and skid plates), and the decals on its paint. None
## of it collides: what it does to the car is in the scripts.


# --- Roof --------------------------------------------------------------------------

const RACK_Y := ROOF_Y + 0.0925    ## Top of the rack's cross bars, where the load sits.

func build_rack(load_kind := "") -> ArrayMesh:
	var b := MeshBuilder.new()
	for side in [1.0, -1.0]:
		_box(b, "trim", Vector3(0.58 * side, ROOF_Y + 0.075, 0.75), Vector3(0.04, 0.035, 1.62))
		for z in [-0.02, 0.75, 1.52]:
			_box(b, "trim", Vector3(0.58 * side, ROOF_Y + 0.035, z), Vector3(0.05, 0.06, 0.06))
	for z in [0.15, 0.75, 1.35]:
		_box(b, "trim", Vector3(0.0, ROOF_Y + 0.08, z), Vector3(1.16, 0.025, 0.05))
	match load_kind:
		"lights":
			_light_bar(b)
		"gear":
			_gear(b)
		"tent":
			_tent(b)
	return b.commit(materials)


## A slim bar of ten lamps across the front of the rack. They share the
## headlights' material, so they come on together.
func _light_bar(b: MeshBuilder) -> void:
	var centre := Vector3(0.0, ROOF_Y + 0.15, -0.075)
	_chamfer_box(b, "trim", centre, Vector3(1.1, 0.085, 0.075), 0.014)
	for i in 10:
		var x := (i - 4.5) * 0.104
		b.quad("lamp", centre + Vector3(x - 0.043, -0.024, -0.0395), centre + Vector3(x + 0.043, -0.024, -0.0395),
				centre + Vector3(x + 0.043, 0.024, -0.0395), centre + Vector3(x - 0.043, 0.024, -0.0395), Vector3.FORWARD)
	for side in [1.0, -1.0]:
		_box(b, "trim", Vector3(0.5 * side, ROOF_Y + 0.085, -0.06), Vector3(0.035, 0.07, 0.05))


## Packed for a long trip: a hard case, two jerry cans, a bedroll, a duffel and
## a pair of traction boards.
func _gear(b: MeshBuilder) -> void:
	_hard_case(b, Vector3(-0.2, RACK_Y + 0.125, 0.24), Vector3(0.66, 0.25, 0.44))
	_jerry_can(b, Vector3(0.28, RACK_Y, 0.2))
	_jerry_can(b, Vector3(0.45, RACK_Y, 0.2))
	# Duffel: soft, so it sags a little in the middle.
	var bag := Vector3(-0.06, RACK_Y + 0.13, 0.79)
	_chamfer_box(b, "canvas", bag, Vector3(0.86, 0.26, 0.36), 0.07)
	for x in [-0.22, 0.22]:
		_chamfer_box(b, "trim", bag + Vector3(x, 0.0, 0.0), Vector3(0.045, 0.27, 0.37), 0.02)
	# Bedroll, tied down at the back.
	var rings := []
	for x in [-0.46, -0.44, 0.44, 0.46]:
		var r := 0.095 if absf(x) > 0.45 else 0.115
		var ring := []
		for k in 10:
			ring.append(Vector3(x, RACK_Y + 0.115 + r * cos(TAU * k / 10.0), 1.22 + r * sin(TAU * k / 10.0)))
		rings.append(ring)
	_loft(b, "cloth", rings)
	for x in [-0.25, 0.25]:
		var strap := []
		for end in [-0.018, 0.018]:
			var ring := []
			for k in 10:
				ring.append(Vector3(x + end, RACK_Y + 0.115 + 0.119 * cos(TAU * k / 10.0), 1.22 + 0.119 * sin(TAU * k / 10.0)))
			strap.append(ring)
		_loft(b, "trim", strap)
	_traction_boards(b)


func _hard_case(b: MeshBuilder, centre: Vector3, size: Vector3) -> void:
	_chamfer_box(b, "case", centre, size, 0.03)
	# The seam where the lid closes, ribs on top, and two latches facing forward.
	_chamfer_box(b, "trim", centre + Vector3(0.0, size.y * 0.16, 0.0), Vector3(size.x + 0.006, 0.014, size.z + 0.006), 0.005)
	for i in 3:
		_box(b, "case", centre + Vector3((i - 1) * size.x * 0.27, size.y * 0.5, 0.0), Vector3(0.05, 0.016, size.z * 0.78))
	for side in [1.0, -1.0]:
		_box(b, "metal", centre + Vector3(size.x * 0.28 * side, size.y * 0.12, -size.z * 0.5 - 0.004), Vector3(0.05, 0.06, 0.016))


## A steel fuel can standing on `foot`: pressed ribs, three handles and a cap.
func _jerry_can(b: MeshBuilder, foot: Vector3) -> void:
	var size := Vector3(0.145, 0.38, 0.32)
	var centre := foot + Vector3(0.0, size.y * 0.5, 0.0)
	_chamfer_box(b, "jerry", centre, size, 0.032)
	for side in [1.0, -1.0]:
		for turn in [0.72, -0.72]:
			_box(b, "jerry", centre + Vector3(size.x * 0.5 * side, 0.0, 0.0), Vector3(0.014, 0.3, 0.026), Basis(Vector3.RIGHT, turn))
	for x in [-0.045, 0.0, 0.045]:
		_box(b, "jerry", foot + Vector3(x, size.y + 0.03, 0.03), Vector3(0.018, 0.018, 0.17))
	for z in [-0.045, 0.105]:
		_box(b, "jerry", foot + Vector3(0.0, size.y + 0.012, z), Vector3(0.11, 0.035, 0.018))
	_tube(b, "metal", [foot + Vector3(0.0, size.y - 0.02, -0.1), foot + Vector3(0.0, size.y + 0.035, -0.115)], 0.028, 8)


## Two traction boards strapped along the left side of the rack.
func _traction_boards(b: MeshBuilder) -> void:
	for layer in 2:
		var x := -0.625 - 0.034 * layer
		var outline := [Vector2(0.14, RACK_Y + 0.02), Vector2(0.14, RACK_Y + 0.17), Vector2(0.24, RACK_Y + 0.24),
				Vector2(1.24, RACK_Y + 0.24), Vector2(1.34, RACK_Y + 0.17), Vector2(1.34, RACK_Y + 0.02), Vector2(1.24, RACK_Y - 0.05), Vector2(0.24, RACK_Y - 0.05)]
		var rings := []
		for end in [0.011, -0.011]:
			var ring := []
			for p in outline:
				ring.append(Vector3(x + end, p.y, p.x))
			rings.append(ring)
		_loft(b, "boards", rings)
	# Grip studs on the outer board, and the hand holds at each end.
	for i in 8:
		for row in 2:
			_box(b, "boards", Vector3(-0.674, RACK_Y + 0.05 + 0.1 * row, 0.33 + i * 0.117), Vector3(0.02, 0.05, 0.05), Basis(Vector3.RIGHT, 0.4 if (i + row) % 2 else -0.4))
	for z in [0.195, 1.285]:
		_box(b, "trim", Vector3(-0.671, RACK_Y + 0.095, z), Vector3(0.004, 0.11, 0.032))
	for z in [0.45, 1.05]:
		_box(b, "trim", Vector3(-0.64, RACK_Y + 0.095, z), Vector3(0.082, 0.31, 0.026))


## A roof tent, folded flat under its cover.
func _tent(b: MeshBuilder) -> void:
	var z := 0.77
	_chamfer_box(b, "trim", Vector3(0.0, RACK_Y + 0.022, z), Vector3(1.2, 0.045, 1.44), 0.012)
	# The cover: fullest at the bottom, drawn in and softly domed on top.
	var rings := []
	for level in [[0.045, 0.57, 0.69, 0.05], [0.19, 0.575, 0.695, 0.07], [0.265, 0.52, 0.64, 0.1], [0.285, 0.36, 0.46, 0.1]]:
		var ring := []
		var w: float = level[1]
		var l: float = level[2]
		var c: float = level[3]
		for p in [Vector2(w, l - c), Vector2(w - c, l), Vector2(-w + c, l), Vector2(-w, l - c), Vector2(-w, -l + c), Vector2(-w + c, -l), Vector2(w - c, -l), Vector2(w, -l + c)]:
			ring.append(Vector3(p.x, RACK_Y + level[0], z + p.y))
		rings.append(ring)
	_loft(b, "canvas", rings)
	# The zip round the bottom, and two straps over the top.
	_chamfer_box(b, "cloth", Vector3(0.0, RACK_Y + 0.075, z), Vector3(1.155, 0.016, 1.395), 0.006)
	for at in [-0.34, 0.34]:
		var path := [Vector3(-0.58, RACK_Y + 0.03, z + at), Vector3(-0.583, RACK_Y + 0.19, z + at), Vector3(-0.525, RACK_Y + 0.27, z + at), Vector3(-0.36, RACK_Y + 0.291, z + at),
				Vector3(0.36, RACK_Y + 0.291, z + at), Vector3(0.525, RACK_Y + 0.27, z + at), Vector3(0.583, RACK_Y + 0.19, z + at), Vector3(0.58, RACK_Y + 0.03, z + at)]
		for i in path.size() - 1:
			var dz := Vector3(0.0, 0.0, 0.022)
			var middle: Vector3 = (path[i] + path[i + 1]) * 0.5
			b.quad("trim", path[i] - dz, path[i + 1] - dz, path[i + 1] + dz, path[i] + dz, middle - Vector3(0.0, RACK_Y + 0.05, middle.z))
		_box(b, "metal", Vector3(0.586, RACK_Y + 0.13, z + at), Vector3(0.012, 0.04, 0.055))


# --- Front -------------------------------------------------------------------------

func build_bar(kind: String) -> ArrayMesh:
	var b := MeshBuilder.new()
	if kind == "bull":
		_bull_bar(b)
	else:
		_winch(b)
	return b.commit(materials)


## A tube hoop round the grille, wings that pass under the headlights, and two
## round driving lamps.
func _bull_bar(b: MeshBuilder) -> void:
	_tube(b, "trim", [Vector3(-0.43, -0.2, -2.05), Vector3(-0.43, 0.24, -2.085), Vector3(-0.4, 0.345, -2.07), Vector3(-0.32, 0.395, -2.05),
			Vector3(0.32, 0.395, -2.05), Vector3(0.4, 0.345, -2.07), Vector3(0.43, 0.24, -2.085), Vector3(0.43, -0.2, -2.05)], 0.027, 8)
	_tube(b, "trim", [Vector3(-0.43, 0.06, -2.072), Vector3(0.43, 0.06, -2.072)], 0.021, 8)
	for side in [1.0, -1.0]:
		_tube(b, "trim", [Vector3(0.43 * side, 0.06, -2.072), Vector3(0.72 * side, 0.06, -2.045), Vector3(0.83 * side, 0.035, -1.995),
				Vector3(0.855 * side, -0.02, -1.97), Vector3(0.855 * side, -0.1, -1.96)], 0.021, 8)
		_box(b, "trim", Vector3(0.43 * side, -0.15, -2.045), Vector3(0.05, 0.17, 0.035))
		# Driving lamp: a round housing on the cross tube.
		var lamp := Vector3(0.17 * side, 0.165, -2.09)
		_tube(b, "trim", [lamp + Vector3(0.0, 0.0, 0.055), lamp + Vector3(0.0, 0.0, 0.02), lamp - Vector3(0.0, 0.0, 0.025)], 0.078, 10)
		_tube(b, "lamp", [lamp - Vector3(0.0, 0.0, 0.02), lamp - Vector3(0.0, 0.0, 0.031)], 0.064, 10)
		_box(b, "trim", lamp + Vector3(0.0, -0.085, 0.02), Vector3(0.03, 0.03, 0.03))


## A steel plate bumper top with a winch in its cradle, a hook, two shackles and
## a low hoop.
func _winch(b: MeshBuilder) -> void:
	_chamfer_box(b, "trim", Vector3(0.0, -0.045, -2.045), Vector3(0.86, 0.045, 0.15), 0.014)
	_chamfer_box(b, "trim", Vector3(0.0, -0.175, -2.055), Vector3(0.86, 0.15, 0.05), 0.014)
	# The winch: motor one side, gearbox the other, rope on the drum between.
	_tube(b, "trim", [Vector3(-0.3, 0.035, -2.05), Vector3(-0.15, 0.035, -2.05)], 0.06, 10)
	_tube(b, "trim", [Vector3(0.15, 0.035, -2.05), Vector3(0.27, 0.035, -2.05)], 0.066, 8)
	_tube(b, "metal", [Vector3(-0.155, 0.035, -2.05), Vector3(0.155, 0.035, -2.05)], 0.03, 8)
	_tube(b, "rope", [Vector3(-0.12, 0.035, -2.05), Vector3(-0.1, 0.035, -2.05), Vector3(0.1, 0.035, -2.05), Vector3(0.12, 0.035, -2.05)], 0.048, 10)
	# Fairlead, the rope coming through it, and the hook.
	_chamfer_box(b, "metal", Vector3(0.0, -0.165, -2.087), Vector3(0.24, 0.075, 0.02), 0.008)
	_box(b, "trim", Vector3(0.0, -0.165, -2.0985), Vector3(0.16, 0.026, 0.004))
	_tube(b, "rope", [Vector3(0.0, -0.165, -2.09), Vector3(0.0, -0.17, -2.112)], 0.01)
	_tube(b, "red", [Vector3(0.0, -0.16, -2.112), Vector3(0.0, -0.195, -2.118), Vector3(-0.022, -0.222, -2.118), Vector3(-0.045, -0.208, -2.118), Vector3(-0.044, -0.188, -2.118)], 0.009)
	for side in [1.0, -1.0]:
		var at := Vector3(0.33 * side, -0.18, -2.085)
		_box(b, "metal", at, Vector3(0.022, 0.06, 0.05))
		_tube(b, "red", [at + Vector3(-0.026, 0.0, -0.012), at + Vector3(-0.034, -0.04, -0.018), at + Vector3(-0.02, -0.072, -0.022),
				at + Vector3(0.02, -0.072, -0.022), at + Vector3(0.034, -0.04, -0.018), at + Vector3(0.026, 0.0, -0.012)], 0.01)
		_tube(b, "metal", [at + Vector3(-0.042, 0.0, -0.012), at + Vector3(0.042, 0.0, -0.012)], 0.009)
	_tube(b, "trim", [Vector3(-0.37, -0.04, -2.06), Vector3(-0.35, 0.09, -2.1), Vector3(-0.28, 0.155, -2.11),
			Vector3(0.28, 0.155, -2.11), Vector3(0.35, 0.09, -2.1), Vector3(0.37, -0.04, -2.06)], 0.023, 8)


# --- Sides and back ------------------------------------------------------------------

## Out of the right wing, along the shoulder and up the windscreen pillar.
func build_snorkel() -> ArrayMesh:
	var b := MeshBuilder.new()
	_chamfer_box(b, "trim", Vector3(0.885, 0.255, -1.02), Vector3(0.05, 0.13, 0.25), 0.018)
	_tube(b, "trim", [Vector3(0.9, 0.255, -1.02), Vector3(0.915, 0.285, -0.9), Vector3(0.9, 0.34, -0.75), Vector3(0.858, 0.43, -0.645),
			Vector3(0.83, 0.52, -0.575), Vector3(0.745, 0.985, -0.225), Vector3(0.74, 1.09, -0.2)], 0.035, 8)
	for t in [0.25, 0.75]:
		var at := Vector3(0.83, 0.52, -0.575).lerp(Vector3(0.745, 0.985, -0.225), t)
		_box(b, "trim", at + Vector3(-0.025, 0.0, 0.01), Vector3(0.07, 0.03, 0.06))
	# The head, with a slatted mouth facing forward.
	var head := Vector3(0.74, 1.14, -0.215)
	_chamfer_box(b, "trim", head, Vector3(0.1, 0.15, 0.12), 0.018)
	for i in 4:
		_box(b, "metal", head + Vector3(0.0, -0.042 + i * 0.028, -0.061), Vector3(0.066, 0.009, 0.006))
	return b.commit(materials)


func build_mud_flaps() -> ArrayMesh:
	var b := MeshBuilder.new()
	for axle in [-AXLE_Z, AXLE_Z]:
		for side in [1.0, -1.0]:
			var lean := Basis(Vector3.RIGHT, -0.14)
			var top := Vector3(0.855 * side, -0.285, axle + 0.515)
			_chamfer_box(b, "trim", top + lean * Vector3(0.0, -0.165, 0.0), Vector3(0.3, 0.33, 0.018), 0.006, lean)
			_box(b, "metal", top + lean * Vector3(0.0, -0.31, 0.011), Vector3(0.28, 0.022, 0.004), lean)
	return b.commit(materials)


## A ladder up the right of the tailgate, hooked over the roof.
func build_ladder() -> ArrayMesh:
	var b := MeshBuilder.new()
	var path := [Vector3(0.0, -0.13, 1.955), Vector3(0.0, -0.1, 1.995), Vector3(0.0, 0.4, 1.955), Vector3(0.0, 0.97, 1.765), Vector3(0.0, 1.045, 1.705), Vector3(0.0, 1.05, 1.6), Vector3(0.0, 1.0, 1.58)]
	for x in [0.41, 0.6]:
		_tube(b, "trim", path.map(func(p: Vector3) -> Vector3: return p + Vector3(x, 0.0, 0.0)), 0.015)
	for y in [0.0, 0.2, 0.4, 0.6, 0.8]:
		var z := lerpf(1.995, 1.955, inverse_lerp(-0.1, 0.4, y)) if y <= 0.4 else lerpf(1.955, 1.765, inverse_lerp(0.4, 0.97, y))
		_tube(b, "trim", [Vector3(0.41, y, z), Vector3(0.6, y, z)], 0.013)
	for x in [0.41, 0.6]:
		_box(b, "trim", Vector3(x, 0.36, 1.92), Vector3(0.03, 0.03, 0.07))
	return b.commit(materials)


# --- Underneath ----------------------------------------------------------------------

## A solid axle with its differential. The car places one between each pair of
## wheels, so it rides up and down with them.
func build_axle() -> ArrayMesh:
	var b := MeshBuilder.new()
	_tube(b, "trim", [Vector3(-0.79, 0.0, 0.0), Vector3(-0.2, 0.0, 0.0), Vector3(-0.02, 0.0, 0.0), Vector3(0.79, 0.0, 0.0)], 0.036, 8)
	var rings := []
	for end in [[-0.14, 0.05], [-0.08, 0.1], [0.08, 0.1], [0.14, 0.05]]:
		var ring := []
		for k in 8:
			ring.append(Vector3(end[0], end[1] * cos(TAU * (k + 0.5) / 8.0), end[1] * 1.15 * sin(TAU * (k + 0.5) / 8.0)))
		rings.append(ring)
	_loft(b, "metal", rings)
	for side in [1.0, -1.0]:
		_tube(b, "trim", [Vector3(0.7 * side, 0.0, 0.0), Vector3(0.76 * side, 0.0, 0.0)], 0.07, 8)
		# Seats for the coil springs.
		_tube(b, "trim", [Vector3(0.665 * side, 0.03, 0.0), Vector3(0.665 * side, 0.05, 0.0)], 0.062, 8)
	return b.commit(materials)


## A coil spring round its damper, one metre tall: the car squashes it to fit.
func build_spring() -> ArrayMesh:
	var b := MeshBuilder.new()
	const TURNS := 6
	const STEPS := 9
	var path := []
	for i in TURNS * STEPS + 1:
		var a := TAU * i / STEPS
		path.append(Vector3(0.056 * cos(a), float(i) / (TURNS * STEPS), 0.056 * sin(a)))
	_tube(b, "spring", path, 0.013, 5)
	_tube(b, "trim", [Vector3.ZERO, Vector3(0.0, 0.55, 0.0)], 0.024, 8)
	_tube(b, "metal", [Vector3(0.0, 0.55, 0.0), Vector3(0.0, 1.0, 0.0)], 0.012, 6)
	return b.commit(materials)


## The bottom of the engine, the gearbox and transfer case behind it, and the
## shafts to both axles. They hang just below the floor, where rocks find them.
func build_underside() -> ArrayMesh:
	var b := MeshBuilder.new()
	# Engine: a finned oil pan, its flange, and the drain plug.
	_chamfer_box(b, "trim", Vector3(0.0, -0.308, -0.92), Vector3(0.5, 0.025, 0.5), 0.008)
	_chamfer_box(b, "case", Vector3(0.0, -0.335, -0.9), Vector3(0.42, 0.07, 0.4), 0.02)
	for i in 6:
		_box(b, "case", Vector3(-0.15 + i * 0.06, -0.372, -0.93), Vector3(0.012, 0.012, 0.28))
	_tube(b, "metal", [Vector3(0.0, -0.368, -0.745), Vector3(0.0, -0.382, -0.745)], 0.02, 6)
	for side in [1.0, -1.0]:
		for z in [-1.13, -0.99, -0.85, -0.71]:
			_tube(b, "metal", [Vector3(0.232 * side, -0.318, z), Vector3(0.232 * side, -0.328, z)], 0.009, 6)
	# Gearbox: the bell housing, a ribbed case drawing in towards the back.
	var rings := []
	for station in [[-0.68, 0.2, -0.372], [-0.6, 0.2, -0.372], [-0.46, 0.145, -0.358], [0.0, 0.125, -0.352], [0.06, 0.14, -0.36]]:
		var w: float = station[1]
		var low: float = station[2]
		rings.append([Vector3(w, -0.3, station[0]), Vector3(w, low + 0.025, station[0]), Vector3(w - 0.035, low, station[0]),
				Vector3(-w + 0.035, low, station[0]), Vector3(-w, low + 0.025, station[0]), Vector3(-w, -0.3, station[0])])
	_loft(b, "case", rings)
	for i in 5:
		_box(b, "case", Vector3(0.0, -0.355, -0.42 + i * 0.09), Vector3(0.25, 0.016, 0.014))
	_chamfer_box(b, "metal", Vector3(0.0, -0.33, -0.665), Vector3(0.43, 0.085, 0.018), 0.006)
	# Transfer case, offset to the side the front shaft leaves from.
	_chamfer_box(b, "case", Vector3(0.07, -0.335, 0.19), Vector3(0.36, 0.085, 0.27), 0.025)
	_tube(b, "trim", [Vector3(0.0, -0.345, 0.32), Vector3(0.0, -0.35, 0.37)], 0.045, 8)
	_tube(b, "trim", [Vector3(0.19, -0.345, 0.06), Vector3(0.19, -0.35, 0.01)], 0.042, 8)
	# A crossmember holds it up.
	_chamfer_box(b, "trim", Vector3(0.0, -0.325, 0.42), Vector3(1.05, 0.04, 0.07), 0.01)
	# Shafts, with their joints, down to where the axles sit at rest.
	for shaft in [[Vector3(0.0, -0.352, 0.37), Vector3(0.0, -0.49, 1.2)], [Vector3(0.19, -0.345, 0.01), Vector3(0.08, -0.425, -1.24)]]:
		_tube(b, "metal", shaft, 0.021, 8)
		for end in 2:
			var at: Vector3 = (shaft[end] as Vector3).lerp(shaft[1 - end], 0.05)
			_chamfer_box(b, "trim", at, Vector3(0.062, 0.062, 0.07), 0.016)
	return b.commit(materials)


## From the engine back, along the left of the gearbox.
##   standard  a big silencer and one plain tailpipe
##   sport     a slim silencer and two polished tips
##   straight  no silencer at all: a fat pipe out of the side, ahead of the wheel
func build_exhaust(kind: String) -> ArrayMesh:
	var b := MeshBuilder.new()
	var thick := 0.034 if kind == "straight" else 0.026
	var run := [Vector3(-0.2, -0.33, -0.86), Vector3(-0.3, -0.342, -0.72), Vector3(-0.34, -0.342, -0.3)]
	if kind == "straight":
		_tube(b, "metal", run + [Vector3(-0.36, -0.342, 0.18), Vector3(-0.46, -0.342, 0.42), Vector3(-0.7, -0.335, 0.56), Vector3(-0.915, -0.33, 0.62)], thick, 8)
		_tube(b, "metal", [Vector3(-0.85, -0.332, 0.604), Vector3(-0.93, -0.33, 0.626)], 0.045, 10)
		_tube(b, "trim", [Vector3(-0.925, -0.33, 0.625), Vector3(-0.932, -0.33, 0.627)], 0.036, 10)
		_box(b, "trim", Vector3(-0.72, -0.305, 0.565), Vector3(0.03, 0.03, 0.05))
		return b.commit(materials)
	_tube(b, "metal", run + [Vector3(-0.38, -0.342, 0.12)], thick, 8)
	var fat := Vector3(0.25, 0.085, 0.5) if kind == "standard" else Vector3(0.17, 0.075, 0.4)
	_chamfer_box(b, "metal", Vector3(-0.4, -0.344, 0.66), fat, 0.03)
	for z in [-0.17, 0.17]:
		_chamfer_box(b, "trim", Vector3(-0.4, -0.344, 0.66 + z), Vector3(fat.x + 0.012, fat.y + 0.008, 0.02), 0.03)
	_tube(b, "metal", [Vector3(-0.38, -0.342, 0.1), Vector3(-0.4, -0.344, 0.45)], thick, 8)
	# Over the axle and out at the back.
	_tube(b, "metal", [Vector3(-0.4, -0.344, 0.88), Vector3(-0.43, -0.335, 1.05), Vector3(-0.47, -0.322, 1.3), Vector3(-0.5, -0.335, 1.6), Vector3(-0.5, -0.345, 1.9)], thick, 8)
	if kind == "standard":
		_tube(b, "trim", [Vector3(-0.5, -0.345, 1.86), Vector3(-0.5, -0.348, 1.97)], 0.032, 8)
	else:
		_tube(b, "metal", [Vector3(-0.5, -0.335, 1.6), Vector3(0.0, -0.335, 1.66), Vector3(0.5, -0.345, 1.78), Vector3(0.5, -0.345, 1.9)], thick, 8)
		for side in [1.0, -1.0]:
			for off in [-0.045, 0.045]:
				var at := Vector3(0.5 * side + off, -0.345, 1.88)
				_tube(b, "metal", [at, at + Vector3(0.0, -0.002, 0.115)], 0.04, 10)
				_tube(b, "trim", [at + Vector3(0.0, -0.002, 0.113), at + Vector3(0.0, -0.002, 0.117)], 0.031, 10)
	return b.commit(materials)


## Steel plate bolted under the vulnerable parts, pressed with ribs so it slides
## over rocks. "engine": a ramp under the bumper and a tray under the oil pan,
## either side of the axle. "gearbox": a long tray from there to the crossmember.
func build_skid_plate(kind: String) -> ArrayMesh:
	var b := MeshBuilder.new()
	if kind == "gearbox":
		_plate(b, [[-0.64, -0.383, 0.33], [-0.58, -0.396, 0.34], [0.38, -0.396, 0.34], [0.46, -0.37, 0.33]], [-0.2, 0.0, 0.2], [-0.56, 0.36])
		for x in [-0.24, 0.24]:
			_bolt(b, Vector3(x, -0.396, -0.1))
		return b.commit(materials)
	_plate(b, [[-2.005, -0.235, 0.36], [-1.93, -0.33, 0.39], [-1.84, -0.386, 0.4], [-1.57, -0.396, 0.37], [-1.53, -0.385, 0.36]], [-0.22, -0.073, 0.073, 0.22], [-1.9, -1.6])
	_plate(b, [[-1.15, -0.38, 0.33], [-1.1, -0.396, 0.34], [-0.72, -0.396, 0.34], [-0.66, -0.386, 0.33]], [-0.2, 0.0, 0.2], [-1.08, -0.74])
	return b.commit(materials)


## One plate. sections: [z, y, half its width] from front to back. ribs: where
## they run along it (x), between the two z in `span`.
func _plate(b: MeshBuilder, sections: Array, ribs: Array, span: Array) -> void:
	const THICK := 0.012
	const LIP := 0.05      ## The sides turn up, which stiffens it.
	for i in sections.size() - 1:
		var s0: Array = sections[i]
		var s1: Array = sections[i + 1]
		for side in [1.0, -1.0]:
			var edge0 := Vector3(s0[2] * side, s0[1], s0[0])
			var edge1 := Vector3(s1[2] * side, s1[1], s1[0])
			var mid0 := Vector3(0.0, s0[1], s0[0])
			var mid1 := Vector3(0.0, s1[1], s1[0])
			var up0 := edge0 + Vector3(LIP * 0.8 * side, LIP * 0.7, 0.0)
			var up1 := edge1 + Vector3(LIP * 0.8 * side, LIP * 0.7, 0.0)
			var over := Vector3(0.0, THICK, 0.0)
			b.quad("plate", mid0, edge0, edge1, mid1, Vector3(0.0, -1.0, -0.2))
			b.quad("plate", edge0, up0, up1, edge1, Vector3(0.6 * side, -0.8, 0.0))
			b.quad("plate", mid0 + over, edge0 + over, edge1 + over, mid1 + over, Vector3.UP)
			b.quad("plate", edge0 + over, up0 + over, up1 + over, edge1 + over, Vector3(-0.6 * side, 0.8, 0.0))
			b.quad("plate", up0, up0 + over, up1 + over, up1, Vector3(side, 0.0, 0.0))
			if i == 0:
				b.quad("plate", mid0, edge0, edge0 + over, mid0 + over, Vector3.FORWARD)
				b.quad("plate", edge0, up0, up0 + over, edge0 + over, Vector3.FORWARD)
			if i == sections.size() - 2:
				b.quad("plate", mid1, edge1, edge1 + over, mid1 + over, Vector3.BACK)
				b.quad("plate", edge1, up1, up1 + over, edge1 + over, Vector3.BACK)
	# Pressed ribs follow the plate's shape.
	for x: float in ribs:
		var path := [span[0]]
		for s in sections:
			if s[0] > span[0] + 0.02 and s[0] < span[1] - 0.02:
				path.append(s[0])
		path.append(span[1])
		for i in path.size() - 1:
			var a := Vector3(x, _plate_y(sections, path[i]), path[i])
			var c := Vector3(x, _plate_y(sections, path[i + 1]), path[i + 1])
			var w := Vector3(0.019, 0.0, 0.0)
			var t := Vector3(0.009, -0.009, 0.0)
			b.quad("plate", a + Vector3(t.x, t.y, 0), a + Vector3(-t.x, t.y, 0), c + Vector3(-t.x, t.y, 0), c + Vector3(t.x, t.y, 0), Vector3.DOWN)
			for side in [1.0, -1.0]:
				b.quad("plate", a + w * side, a + Vector3(t.x * side, t.y, 0), c + Vector3(t.x * side, t.y, 0), c + w * side, Vector3(side, -0.7, 0.0))
			if i == 0:
				b.quad("plate", a - w, a + w, a + Vector3(t.x, t.y, 0), a + Vector3(-t.x, t.y, 0), Vector3.FORWARD)
			if i == path.size() - 2:
				b.quad("plate", c - w, c + w, c + Vector3(t.x, t.y, 0), c + Vector3(-t.x, t.y, 0), Vector3.BACK)
	for z: float in [span[0] + 0.03, span[1] - 0.03]:
		for side in [1.0, -1.0]:
			_bolt(b, Vector3((sections[1][2] - 0.045) * side, _plate_y(sections, z), z))


func _plate_y(sections: Array, z: float) -> float:
	for i in sections.size() - 1:
		if z <= sections[i + 1][0]:
			return lerpf(sections[i][1], sections[i + 1][1], clampf(inverse_lerp(sections[i][0], sections[i + 1][0], z), 0.0, 1.0))
	return sections[-1][1]


func _bolt(b: MeshBuilder, at: Vector3) -> void:
	_tube(b, "trim", [at, at + Vector3(0.0, -0.004, 0.0)], 0.022, 8)
	_tube(b, "metal", [at, at + Vector3(0.0, -0.011, 0.0)], 0.012, 6)


# --- Decals --------------------------------------------------------------------------

const DECAL_LIFT := 0.002   ## Just under the door shut lines and handles.

func build_decal(kind: String) -> ArrayMesh:
	var b := MeshBuilder.new()
	match kind:
		"stripes":
			_hood_stripes(b)
		"retro":
			_retro_stripes(b)
		"ridge":
			_ridgeline(b)
		"hood":
			_hood_panel(b)
	return b.commit(materials)


## Two stripes over the hood and roof, each with a thin line beside it.
func _hood_stripes(b: MeshBuilder) -> void:
	for side in [1.0, -1.0]:
		for band in [["decal", 0.07, 0.235], ["decal_soft", 0.255, 0.275]]:
			_on_hood(b, band[0], [Vector2(band[1], NOSE_Z + RAKE + 0.012), Vector2(band[2], NOSE_Z + RAKE + 0.012), Vector2(band[2], -0.715), Vector2(band[1], -0.715)], side)
			var y := ROOF_Y + DECAL_LIFT
			b.quad(band[0], Vector3(band[1] * side, y, ROOF_FRONT_Z), Vector3(band[2] * side, y, ROOF_FRONT_Z), Vector3(band[2] * side, y, ROOF_REAR_Z), Vector3(band[1] * side, y, ROOF_REAR_Z), Vector3.UP)
			# Down the tailgate, above the bumper.
			if band[0] == "decal":
				b.quad(band[0], _rear_point(band[1] * side, -0.05, DECAL_LIFT), _rear_point(band[2] * side, -0.05, DECAL_LIFT),
						_rear_point(band[2] * side, BELT - 0.01, DECAL_LIFT), _rear_point(band[1] * side, BELT - 0.01, DECAL_LIFT), _rear_normal())


## Three bands along the flanks, thinner towards the top, their ends cut at a slant.
func _retro_stripes(b: MeshBuilder) -> void:
	var bands := [["decal", 0.163, 0.2, 0.0], ["decal_soft", 0.208, 0.235, 0.1], ["decal", 0.243, 0.26, 0.2]]
	for side in [1.0, -1.0]:
		for band in bands:
			var from: float = -1.72 + band[3]
			var to: float = 1.72 - band[3]
			var knots := [from, WINDSHIELD_Z, to]
			for i in 2:
				var slant0: float = 0.06 if i == 0 else 0.0
				var slant1: float = -0.06 if i == 1 else 0.0
				b.quad(band[0], _flank(knots[i], band[1], side), _flank(knots[i + 1], band[1], side),
						_flank(knots[i + 1] + slant1, band[2], side), _flank(knots[i] + slant0, band[2], side), Vector3(side, 0.1, 0.0))


## A mountain ridge across the doors, with a paler one behind it.
func _ridgeline(b: MeshBuilder) -> void:
	var back := [[-0.74, -0.16], [-0.58, 0.0], [-0.5, -0.045], [-0.28, 0.115], [-0.13, -0.01], [0.0, 0.055], [0.2, -0.07], [0.42, 0.085], [0.56, 0.0], [0.66, 0.04], [0.74, -0.06]]
	var front := [[-0.74, -0.2], [-0.62, -0.15], [-0.44, -0.07], [-0.33, -0.115], [-0.1, 0.03], [0.03, -0.075], [0.12, -0.035], [0.3, -0.14], [0.5, -0.045], [0.63, -0.13], [0.74, -0.16]]
	for side in [1.0, -1.0]:
		for layer in [["decal_soft", back, 0.0], ["decal", front, 0.0008]]:
			var points: Array = layer[1]
			for i in points.size() - 1:
				var z0: float = points[i][0]
				var z1: float = points[i + 1][0]
				b.quad(layer[0], _door(z0, -0.243, side, layer[2]), _door(z1, -0.243, side, layer[2]),
						_door(z1, points[i + 1][1], side, layer[2]), _door(z0, points[i][1], side, layer[2]), Vector3(side, -0.1, 0.0))


## A dark-on-paint panel over the middle of the hood, like a rally car's.
func _hood_panel(b: MeshBuilder) -> void:
	for side in [1.0, -1.0]:
		_on_hood(b, "decal", [Vector2(0.0, -1.8), Vector2(0.5, -1.8), Vector2(0.56, -1.72), Vector2(0.64, -0.76), Vector2(0.0, -0.76)], side)
		_on_hood(b, "decal_soft", [Vector2(0.59, -1.72), Vector2(0.605, -1.72), Vector2(0.685, -0.76), Vector2(0.67, -0.76)], side)


## A flat shape on the hood, its corners given as (x, z).
func _on_hood(b: MeshBuilder, material: String, corners: Array, side: float) -> void:
	var points := []
	for c in corners:
		points.append(Vector3(c.x * side, _deck(c.y) + 0.015 * (1.0 - c.x / DECK_W) + DECAL_LIFT, c.y))
	b.fan(material, points, Vector3.UP)


## A point on the upper flank, between the character line and the shoulder.
func _flank(z: float, y: float, side: float) -> Vector3:
	var shoulder := _deck(z) - 0.05
	return _mx(Vector3(lerpf(0.885, 0.865, inverse_lerp(0.15, shoulder, y)) + DECAL_LIFT, y, z), side)


## A point on the lower doors, between the wheel arches.
func _door(z: float, y: float, side: float, lift: float) -> Vector3:
	return _mx(Vector3(lerpf(0.875, 0.885, inverse_lerp(SILL + 0.05, 0.15, y)) + DECAL_LIFT + lift, y, z), side)
