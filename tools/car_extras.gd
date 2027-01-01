extends "res://tools/car_shape.gd"
## Everything that can be fitted to a car: roof racks and what they carry,
## front bars, a snorkel, ladder and mud flaps, exhausts and skid plates, and the
## decals on its paint. None of it collides: what it does to the car is in the scripts.


# --- Roof --------------------------------------------------------------------------

const RACK_Y := ROOF_Y + 0.0925    ## Top of the rack's cross bars, where the load sits.

func build_rack(load_kind := "") -> ArrayMesh:
	var b := MeshBuilder.new()
	if bed != Vector2.ZERO:
		_bed_rack(b, load_kind)
		return b.commit(materials, 0.3)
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
	return b.commit(materials, 0.3)


## What a pickup has instead: a sport bar behind the cab, with or without lamps, or a
## rack that stands on the sides of the bed.
func _bed_rack(b: MeshBuilder, load_kind: String) -> void:
	var above := MeshBuilder.new()
	if load_kind in ["", "lights"]:
		var hoop := bed.x + 0.095
		for z in [hoop, hoop + 0.15]:
			_tube(b, "trim", [Vector3(-0.755, 0.42, z), Vector3(-0.69, 0.88, z), Vector3(-0.655, 0.99, z), Vector3(-0.56, 1.045, z),
					Vector3(0.56, 1.045, z), Vector3(0.655, 0.99, z), Vector3(0.69, 0.88, z), Vector3(0.755, 0.42, z)], 0.029, 8)
		for side in [1.0, -1.0]:
			# Plates that tie the two hoops together, and a leg back to the side of the bed.
			for at in [Vector3(0.737, 0.55, hoop + 0.075), Vector3(0.711, 0.73, hoop + 0.075)]:
				_chamfer_box(b, "trim", _mx(at, side), Vector3(0.02, 0.07, 0.15), 0.006, Basis(Vector3.BACK, 0.14 * side))
			_tube(b, "trim", [_mx(Vector3(0.692, 0.87, hoop + 0.16), side), _mx(Vector3(0.712, 0.72, hoop + 0.38), side), _mx(Vector3(0.757, 0.42, hoop + 0.76), side)], 0.025, 8)
			for foot in [[hoop + 0.075, 0.27], [hoop + 0.76, 0.13]]:
				_chamfer_box(b, "trim", _mx(Vector3(0.762, 0.424, foot[0]), side), Vector3(0.085, 0.018, foot[1]), 0.005)
				for dz in [-0.35, 0.35]:
					_tube(b, "metal", [_mx(Vector3(0.79, 0.43, foot[0] + foot[1] * dz), side), _mx(Vector3(0.79, 0.44, foot[0] + foot[1] * dz), side)], 0.009, 6)
		for x in [-0.3, 0.3]:
			_chamfer_box(b, "trim", Vector3(x, 1.045, hoop + 0.075), Vector3(0.05, 0.022, 0.15), 0.006)
		_tube(b, "trim", [Vector3(-0.728, 0.6, hoop + 0.15), Vector3(0.728, 0.6, hoop + 0.15)], 0.02, 8)
		if load_kind == "lights":
			_light_bar(above)
			above.shift(Vector3(0.0, 0.025, hoop + 0.065))
			b.add(above)
		return
	const TOP := 0.78
	# On a short bed the posts stand closer together, and the top sticks out past them.
	var mid := (bed.x + bed.y) * 0.5 + 0.0225
	var post := minf((bed.y - bed.x) * 0.5 - 0.0725, 0.72)
	var reach := maxf(post, 0.68)
	for side in [1.0, -1.0]:
		_chamfer_box(b, "trim", Vector3(0.58 * side, TOP - 0.0175, mid), Vector3(0.04, 0.035, reach * 2.0 + 0.12), 0.006)
		_tube(b, "trim", [Vector3(0.69 * side, 0.6, mid - post - 0.02), Vector3(0.69 * side, 0.6, mid + post + 0.02)], 0.016, 8)
		for z in [mid - post, mid, mid + post]:
			_tube(b, "trim", [Vector3(0.757 * side, 0.42, z), Vector3(0.69 * side, 0.6, z), Vector3(0.6 * side, 0.755, z)], 0.022, 8)
			_chamfer_box(b, "trim", Vector3(0.762 * side, 0.424, z), Vector3(0.085, 0.018, 0.13), 0.005)
	for i in 5:
		_box(b, "trim", Vector3(0.0, TOP - 0.0125, mid + reach * (i - 2) * 0.5), Vector3(1.16, 0.025, 0.05))
	if load_kind == "gear":
		_gear(above)
		above.shift(Vector3(0.0, TOP - RACK_Y, mid - 0.75))
	else:
		_tent(above)
		above.shift(Vector3(0.0, TOP - RACK_Y, mid - 0.77))
	b.add(above)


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
	return b.commit(materials, 0.22)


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
	# Fairlead. The rope's drum and the hook move, so they're built on their own.
	_chamfer_box(b, "metal", Vector3(0.0, -0.165, -2.087), Vector3(0.24, 0.075, 0.02), 0.008)
	_box(b, "trim", Vector3(0.0, -0.165, -2.0985), Vector3(0.16, 0.026, 0.004))
	for side in [1.0, -1.0]:
		var at := Vector3(0.33 * side, -0.18, -2.085)
		_box(b, "metal", at, Vector3(0.022, 0.06, 0.05))
		_tube(b, "red", [at + Vector3(-0.026, 0.0, -0.012), at + Vector3(-0.034, -0.04, -0.018), at + Vector3(-0.02, -0.072, -0.022),
				at + Vector3(0.02, -0.072, -0.022), at + Vector3(0.034, -0.04, -0.018), at + Vector3(0.026, 0.0, -0.012)], 0.01)
		_tube(b, "metal", [at + Vector3(-0.042, 0.0, -0.012), at + Vector3(0.042, 0.0, -0.012)], 0.009)
	_tube(b, "trim", [Vector3(-0.37, -0.04, -2.06), Vector3(-0.35, 0.09, -2.1), Vector3(-0.28, 0.155, -2.11),
			Vector3(0.28, 0.155, -2.11), Vector3(0.35, 0.09, -2.1), Vector3(0.37, -0.04, -2.06)], 0.023, 8)


## The rope on its drum, turn beside turn, about its own axis.
func build_winch_drum() -> ArrayMesh:
	var b := MeshBuilder.new()
	var rings := []
	for i in 13:
		var ring := []
		var r := 0.049 if i % 2 == 1 else 0.0445
		for k in 10:
			ring.append(Vector3(lerpf(-0.12, 0.12, i / 12.0), r * cos(TAU * k / 10.0), r * sin(TAU * k / 10.0)))
		rings.append(ring)
	_loft(b, "rope", rings)
	# Where the rope's end is clamped down, which shows that it's turning.
	_box(b, "metal", Vector3(0.108, 0.047, 0.0), Vector3(0.014, 0.012, 0.022))
	return b.commit(materials)


## Hangs down from the end of the rope.
func build_winch_hook() -> ArrayMesh:
	var b := MeshBuilder.new()
	_tube(b, "metal", [Vector3(0.0, 0.012, 0.0), Vector3(0.0, -0.014, 0.0)], 0.0145, 8)
	_tube(b, "red", [Vector3(0.0, -0.01, 0.0), Vector3(0.0, -0.032, 0.0), Vector3(0.02, -0.05, 0.0), Vector3(0.021, -0.073, 0.0), Vector3(0.0, -0.09, 0.0), Vector3(-0.022, -0.08, 0.0), Vector3(-0.026, -0.058, 0.0)], 0.0085)
	_tube(b, "metal", [Vector3(-0.025, -0.06, 0.0), Vector3(0.0, -0.034, 0.0)], 0.004, 6)
	return b.commit(materials)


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
	return b.commit(materials, 0.22)


func build_mud_flaps() -> ArrayMesh:
	var b := MeshBuilder.new()
	for axle in [CarSpecs.FRONT_AXLE, rear_axle]:
		for side in [1.0, -1.0]:
			var lean := Basis(Vector3.RIGHT, -0.14)
			var top := Vector3(0.855 * side, -0.285, axle + 0.515)
			_chamfer_box(b, "trim", top + lean * Vector3(0.0, -0.165, 0.0), Vector3(0.3, 0.33, 0.018), 0.006, lean)
			_box(b, "metal", top + lean * Vector3(0.0, -0.31, 0.011), Vector3(0.28, 0.022, 0.004), lean)
	return b.commit(materials, 0.3)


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
	return b.commit(materials, 0.3)


# --- Underneath ----------------------------------------------------------------------

## From the engine back, along the left of the gearbox.
##   standard  a big silencer and one plain tailpipe
##   sport     a slim silencer and two polished tips
##   straight  no silencer at all: a fat pipe out of the side, ahead of the wheel
func build_exhaust(kind: String) -> ArrayMesh:
	var b := MeshBuilder.new()
	var thick := 0.034 if kind == "straight" else 0.026
	var run := [Vector3(-0.2, -0.33, -0.86), Vector3(-0.3, -0.342, -0.72), Vector3(-0.33, -0.345, -0.3)]
	if kind == "straight":
		# Under the frame and out to the side.
		_tube(b, "metal", run + [Vector3(-0.34, -0.365, 0.1), Vector3(-0.38, -0.405, 0.3), Vector3(-0.48, -0.412, 0.43), Vector3(-0.7, -0.405, 0.48), Vector3(-0.9, -0.4, 0.5)], thick, 8)
		_tube(b, "metal", [Vector3(-0.84, -0.402, 0.494), Vector3(-0.935, -0.399, 0.503)], 0.045, 10)
		_tube(b, "trim", [Vector3(-0.93, -0.399, 0.5025), Vector3(-0.937, -0.399, 0.5032)], 0.036, 10)
		_hanger(b, Vector3(-0.74, -0.405, 0.483), -0.33)
		_hanger(b, Vector3(-0.335, -0.35, -0.16), -0.3)
		return b.commit(materials, 0.3)
	_tube(b, "metal", run + [Vector3(-0.33, -0.372, 0.0), Vector3(-0.33, -0.375, 0.45)], thick, 8)
	var fat := Vector3(0.25, 0.1, 0.5) if kind == "standard" else Vector3(0.17, 0.085, 0.4)
	_chamfer_box(b, "metal", Vector3(-0.33, -0.366, 0.72), fat, 0.03)
	for z in [-0.17, 0.17]:
		_chamfer_box(b, "trim", Vector3(-0.33, -0.366, 0.72 + z), Vector3(fat.x + 0.012, fat.y + 0.008, 0.02), 0.03)
		_hanger(b, Vector3(-0.33 - fat.x * 0.5, -0.34, 0.72 + z), -0.3)
	# Over the axle and out at the back: those are further away on a longer car.
	var axle := rear_axle - 1.35
	var tail := tail_z - 1.935
	_tube(b, "metal", [Vector3(-0.33, -0.37, 0.92), Vector3(-0.35, -0.366, 1.08 + axle), Vector3(-0.385, -0.335, 1.24 + axle), Vector3(-0.4, -0.332, 1.48 + axle), Vector3(-0.42, -0.372, 1.68 + axle), Vector3(-0.43, -0.372, 1.9 + tail)], thick, 8)
	_hanger(b, Vector3(-0.425, -0.372, 1.72 + tail), -0.3)
	if axle > 0.5:
		_hanger(b, Vector3(-0.34, -0.368, 1.46), -0.3)
	if kind == "standard":
		_tube(b, "trim", [Vector3(-0.43, -0.372, 1.86 + tail), Vector3(-0.43, -0.375, 1.97 + tail)], 0.032, 8)
	else:
		_tube(b, "metal", [Vector3(-0.42, -0.372, 1.68 + tail), Vector3(0.0, -0.376, 1.7 + tail), Vector3(0.42, -0.372, 1.79 + tail), Vector3(0.43, -0.372, 1.9 + tail)], thick, 8)
		_hanger(b, Vector3(0.42, -0.372, 1.8 + tail), -0.3)
		for side in [1.0, -1.0]:
			for off in [-0.045, 0.045]:
				var at := Vector3(0.43 * side + off, -0.372, 1.88 + tail)
				_tube(b, "metal", [at, at + Vector3(0.0, -0.002, 0.115)], 0.04, 10)
				_tube(b, "trim", [at + Vector3(0.0, -0.002, 0.113), at + Vector3(0.0, -0.002, 0.117)], 0.031, 10)
	return b.commit(materials, 0.3)


## A strap that holds a pipe up to the floor.
func _hanger(b: MeshBuilder, at: Vector3, top: float) -> void:
	_box(b, "trim", Vector3(at.x, (at.y + top) * 0.5, at.z), Vector3(0.018, maxf(top - at.y, 0.02), 0.03))
	_box(b, "trim", Vector3(at.x, top - 0.004, at.z), Vector3(0.05, 0.01, 0.04))


## Steel plate bolted under the vulnerable parts, pressed with ribs so it slides
## over rocks. "engine": a ramp under the bumper and a tray under the oil pan,
## either side of the axle. "gearbox": a long tray from there to the end of the transfer case.
func build_skid_plate(kind: String) -> ArrayMesh:
	var b := MeshBuilder.new()
	if kind == "gearbox":
		_plate(b, [[-0.64, -0.383, 0.33], [-0.58, -0.4, 0.34], [0.19, -0.4, 0.34], [0.265, -0.378, 0.33]], [-0.2, 0.0, 0.2], [-0.56, 0.17], -0.3)
		for x in [-0.24, 0.24]:
			_bolt(b, Vector3(x, -0.4, -0.1))
		return b.commit(materials, 0.25)
	_plate(b, [[-2.005, -0.235, 0.36], [-1.93, -0.33, 0.39], [-1.84, -0.386, 0.4], [-1.57, -0.396, 0.37], [-1.53, -0.385, 0.36]], [-0.22, -0.073, 0.073, 0.22], [-1.9, -1.6])
	_plate(b, [[-1.15, -0.38, 0.33], [-1.1, -0.396, 0.34], [-0.72, -0.396, 0.34], [-0.66, -0.386, 0.33]], [-0.2, 0.0, 0.2], [-1.08, -0.74])
	return b.commit(materials, 0.25)


## One plate. sections: [z, y, half its width] from front to back. ribs: where
## they run along it (x), between the two z in `span`. notch: the right half starts
## only here (z), to let the front shaft by.
func _plate(b: MeshBuilder, sections: Array, ribs: Array, span: Array, notch := -INF) -> void:
	const THICK := 0.012
	const LIP := 0.05      ## The sides turn up, which stiffens it.
	for i in sections.size() - 1:
		var s0: Array = sections[i]
		var s1: Array = sections[i + 1]
		for side in [1.0, -1.0]:
			s0 = sections[i]
			if side > 0.0 and s0[0] < notch:
				if s1[0] <= notch:
					continue
				var t := inverse_lerp(s0[0], s1[0], notch)
				s0 = [notch, lerpf(s0[1], s1[1], t), lerpf(s0[2], s1[2], t)]
			elif side < 0.0 and s0[0] < notch:
				# The edge the notch leaves along the middle.
				var end := minf(s1[0], notch)
				var low := Vector3(0.0, _plate_y(sections, end), end)
				b.quad("plate", Vector3(0.0, s0[1], s0[0]), low, low + Vector3(0.0, THICK, 0.0), Vector3(0.0, s0[1] + THICK, s0[0]), Vector3.RIGHT)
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
			if s0[0] == sections[0][0] or s0[0] == notch:
				b.quad("plate", mid0, edge0, edge0 + over, mid0 + over, Vector3.FORWARD)
				b.quad("plate", edge0, up0, up0 + over, edge0 + over, Vector3.FORWARD)
			if i == sections.size() - 2:
				b.quad("plate", mid1, edge1, edge1 + over, mid1 + over, Vector3.BACK)
				b.quad("plate", edge1, up1, up1 + over, edge1 + over, Vector3.BACK)
	# Pressed ribs follow the plate's shape.
	for x: float in ribs:
		var start: float = maxf(span[0], notch + 0.06) if x > -0.05 else span[0]
		var path := [start]
		for s in sections:
			if s[0] > start + 0.02 and s[0] < span[1] - 0.02:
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
			var along := maxf(z, notch + 0.05) if side > 0.0 else z
			_bolt(b, Vector3((sections[1][2] - 0.045) * side, _plate_y(sections, along), along))


func _plate_y(sections: Array, z: float) -> float:
	for i in sections.size() - 1:
		if z <= sections[i + 1][0]:
			return lerpf(sections[i][1], sections[i + 1][1], clampf(inverse_lerp(sections[i][0], sections[i + 1][0], z), 0.0, 1.0))
	return sections[-1][1]


func _bolt(b: MeshBuilder, at: Vector3) -> void:
	_tube(b, "trim", [at, at + Vector3(0.0, -0.004, 0.0)], 0.022, 8)
	_tube(b, "metal", [at, at + Vector3(0.0, -0.011, 0.0)], 0.012, 6)


# --- Decals --------------------------------------------------------------------------

const DECAL_LIFT := 0.002   ## Just under the lines round the tailgate.

## `hood` picks the part that lies on the hood, which moves with it, or the rest.
func build_decal(kind: String, hood: bool, door := false) -> ArrayMesh:
	var b := MeshBuilder.new()
	match kind:
		"stripes":
			_hood_stripes(b, hood)
		"retro":
			_retro_stripes(b)
		"ridge":
			_ridgeline(b)
		"hood":
			_hood_panel(b)
	# What's on the driver's door opens with it.
	var on_door := b.take(_door_planes())
	return (on_door if door else b).commit(materials, 0.17)


## Two stripes over the hood and roof, each with a thin line beside it.
func _hood_stripes(b: MeshBuilder, hood: bool) -> void:
	for side in [1.0, -1.0]:
		for band in [["decal", 0.07, 0.235], ["decal_soft", 0.255, 0.275]]:
			var x0: float = band[1] * side
			var x1: float = band[2] * side
			if hood:
				_wrap(b, band[0], "Hood", "paint", Vector3.UP, [Vector2(x0, -3.0), Vector2(x1, -3.0), Vector2(x1, 0.0), Vector2(x0, 0.0)])
				continue
			_wrap(b, band[0], "Body", "roof", Vector3.UP, [Vector2(x0, -3.0), Vector2(x1, -3.0), Vector2(x1, 3.0), Vector2(x0, 3.0)], 0.0, 0.8)
			# Down the tailgate, above the bumper, unless there's a name across it.
			if band[0] == "decal" and bed == Vector2.ZERO:
				_wrap(b, band[0], "Body", "paint", Vector3.BACK, [Vector2(x0, -0.06), Vector2(x1, -0.06), Vector2(x1, BELT - 0.006), Vector2(x0, BELT - 0.006)])


## Three bands along the flanks under the shoulder line, thinner towards the top,
## their ends cut at a slant.
func _retro_stripes(b: MeshBuilder) -> void:
	var bands := [["decal", -0.126, -0.094, 0.0], ["decal_soft", -0.087, -0.064, 0.1], ["decal", -0.057, -0.042, 0.2]]
	# The shoulder line climbs as far as the doors.
	var line := func(z: float) -> float: return lerpf(0.238, 0.287, clampf(inverse_lerp(NOSE_Z, WINDSHIELD_Z, z), 0.0, 1.0))
	for side in [1.0, -1.0]:
		for band in bands:
			var knots := [-1.74 + band[3], WINDSHIELD_Z, tail_z - 0.195 - band[3]]
			for i in 2:
				var z0: float = knots[i]
				var z1: float = knots[i + 1]
				var slant0: float = 0.06 if i == 0 else 0.0
				var slant1: float = -0.06 if i == 1 else 0.0
				_wrap(b, band[0], "Body", "paint", Vector3(side, 0.0, 0.0), [Vector2(z0, line.call(z0) + band[1]), Vector2(z1, line.call(z1) + band[1]),
						Vector2(z1 + slant1, line.call(z1 + slant1) + band[2]), Vector2(z0 + slant0, line.call(z0 + slant0) + band[2])])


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
				_wrap(b, layer[0], "Body", "paint", Vector3(side, 0.0, 0.0), [Vector2(z0, -0.243), Vector2(z1, -0.243), Vector2(z1, points[i + 1][1]), Vector2(z0, points[i][1])], layer[2])


## A dark-on-paint panel over the middle of the hood, like a rally car's.
func _hood_panel(b: MeshBuilder) -> void:
	for side in [1.0, -1.0]:
		for shape in [["decal", [Vector2(0.0, -1.8), Vector2(0.5, -1.8), Vector2(0.56, -1.72), Vector2(0.64, -0.76), Vector2(0.0, -0.76)]],
				["decal_soft", [Vector2(0.59, -1.72), Vector2(0.605, -1.72), Vector2(0.685, -0.76), Vector2(0.67, -0.76)]]]:
			_wrap(b, shape[0], "Hood", "paint", Vector3.UP, shape[1].map(func(p: Vector2) -> Vector2: return Vector2(p.x * side, p.y)))


## Lays a convex shape on part of the shell like a sticker, so that it follows every
## bend. It's pressed on against `from` (one of the axes), and its corners are given
## along the other two: (x, z) from above, (z, y) from the side, (x, y) from behind.
## Faces that are turned further away than `least` are left alone.
func _wrap(b: MeshBuilder, material: String, part: String, on: String, from: Vector3, outline: Array, lift := 0.0, least := 0.35) -> void:
	var place := func(p: Vector2) -> Vector3:
		if from.x != 0.0:
			return Vector3(0.0, p.y, p.x)
		return Vector3(p.x, 0.0, p.y) if from.y != 0.0 else Vector3(p.x, p.y, 0.0)
	var corners := outline.map(place)
	var middle := _centre(corners)
	var planes := []
	for i in corners.size():
		var edge: Vector3 = corners[(i + 1) % corners.size()] - corners[i]
		var out := edge.cross(from).normalized()
		if out.dot(corners[i] - middle) < 0.0:
			out = -out
		planes.append(Plane(out, out.dot(corners[i])))
	if from.x != 0.0:
		planes.append(Plane(-from, -0.76))     # Only the outside, not the far side of a bed.
	var sticker: MeshBuilder = shell[part].facing(on, from, least).take(planes)
	sticker.shift(from * (DECAL_LIFT + lift))
	b.add_as(material, sticker)
