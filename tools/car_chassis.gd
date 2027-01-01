extends "res://tools/car_shape.gd"
## What the car stands on: a ladder frame with the engine, gearbox and tank in it,
## two solid axles, the arms, rods, shafts and springs between them, and the hubs
## and brakes inside the wheels. scripts/chassis.gd puts them together and moves
## them. None of it collides.

const Place := preload("res://scripts/chassis_layout.gd")


# --- The frame ---------------------------------------------------------------------

func build_frame() -> ArrayMesh:
	var b := MeshBuilder.new()
	for side in [1.0, -1.0]:
		_rail(b, side)
	var rungs := [-1.79, 0.42, 1.04, tail_z - 0.155]
	# A longer frame gets more of them, up to just ahead of the axle.
	for z in [1.45, 1.96]:
		if z < rear_axle - 0.25:
			rungs.append(z)
	for z: float in rungs:
		_chamfer_box(b, "case", Vector3(0.0, -0.322, z), Vector3(1.0, 0.044, 0.075), 0.01)
	_engine(b)
	_gearbox(b)
	_tank(b)
	_steering_box(b)
	return b.commit(materials, 0.3)


## One side of the ladder, with everything that hangs from it.
func _rail(b: MeshBuilder, side: float) -> void:
	_chamfer_box(b, "case", Vector3(Place.RAIL_X * side, -0.3325, (tail_z - 1.935) * 0.5), Vector3(0.06, 0.065, 1.805 + tail_z), 0.008)
	for axle in 2:
		var z := CarSpecs.FRONT_AXLE if axle == 0 else rear_axle
		# Ears that hold the arm, and its bushing.
		var eye := Place.moved(Place.ARM_ON_FRAME[axle], axle, rear_axle)
		for off in [-0.031, 0.031]:
			_chamfer_box(b, "case", Vector3((eye.x + off) * side, -0.392, eye.z), Vector3(0.011, 0.08, 0.085), 0.004)
		_bushing(b, Vector3(eye.x * side, eye.y, eye.z), 0.078)
		# A rubber for the axle to land on.
		_pipe(b, "trim", [Vector3(Place.RAIL_X * side, -0.36, z), Vector3(Place.RAIL_X * side, -0.385, z), Vector3(Place.RAIL_X * side, -0.402, z)], [0.034, 0.03, 0.018], 8)
		# The tower the spring pushes up against: a plate and its gussets, out from the frame.
		var x := Place.SPRING_ON_AXLE.x
		var top := Place.SPRING_TOP
		_box(b, "case", Vector3(0.643 * side, top + 0.008, z), Vector3(0.18, 0.012, 0.17))
		_tube(b, "case", [Vector3(x * side, top + 0.004, z), Vector3(x * side, top - 0.016, z)], 0.074, 10)
		for off in [-0.08, 0.08]:
			var a := Vector3(0.556 * side, top, z + off)
			var c := Vector3(0.73 * side, top, z + off)
			var d := Vector3(0.556 * side, -0.2, z + off)
			b.tri("case", a, c, d, Vector3(0.0, 0.0, 1.0))
			b.tri("case", a, c, d, Vector3(0.0, 0.0, -1.0))
	# The engine's mounts, with a rubber block in each.
	_chamfer_box(b, "case", Vector3(0.375 * side, -0.33, -0.96), Vector3(0.25, 0.03, 0.07), 0.008)
	_chamfer_box(b, "trim", Vector3(0.44 * side, -0.33, -0.96), Vector3(0.05, 0.05, 0.085), 0.01)
	# And the bar that keeps each axle under the car.
	var axle := 0 if side < 0.0 else 1
	var at := Place.moved(Place.TRACK_ON_FRAME[axle], axle, rear_axle)
	_chamfer_box(b, "case", Vector3(at.x, -0.385, at.z), Vector3(0.05, 0.07, 0.05), 0.008)
	_tube(b, "metal", [at + Vector3(0.0, 0.0, -0.036), at + Vector3(0.0, 0.0, 0.036)], 0.014, 6)


## A finned oil pan, its flange, and the drain plug.
func _engine(b: MeshBuilder) -> void:
	_chamfer_box(b, "trim", Vector3(0.0, -0.308, -0.92), Vector3(0.5, 0.025, 0.5), 0.008)
	_chamfer_box(b, "case", Vector3(0.0, -0.335, -0.9), Vector3(0.42, 0.07, 0.4), 0.02)
	for i in 6:
		_box(b, "case", Vector3(-0.15 + i * 0.06, -0.372, -0.93), Vector3(0.012, 0.012, 0.28))
	_tube(b, "metal", [Vector3(0.0, -0.368, -0.745), Vector3(0.0, -0.382, -0.745)], 0.02, 6)
	for side in [1.0, -1.0]:
		for z in [-1.13, -0.85, -0.71]:
			_tube(b, "metal", [Vector3(0.232 * side, -0.318, z), Vector3(0.232 * side, -0.328, z)], 0.009, 6)


## The bell housing, a ribbed case drawing in towards the back, and the transfer
## case, which sends a shaft to each axle.
func _gearbox(b: MeshBuilder) -> void:
	var rings := []
	for station in [[-0.68, 0.2, -0.372], [-0.6, 0.2, -0.372], [-0.46, 0.145, -0.358], [0.0, 0.125, -0.352], [0.06, 0.14, -0.36]]:
		var w: float = station[1]
		var low: float = station[2]
		rings.append([Vector3(w, -0.3, station[0]), Vector3(w, low + 0.025, station[0]), Vector3(w - 0.035, low, station[0]),
				Vector3(-w + 0.035, low, station[0]), Vector3(-w, low + 0.025, station[0]), Vector3(-w, -0.3, station[0])])
	_loft(b, "cast", rings)
	for i in 5:
		_box(b, "cast", Vector3(0.0, -0.355, -0.42 + i * 0.09), Vector3(0.25, 0.016, 0.014))
	_chamfer_box(b, "metal", Vector3(0.0, -0.33, -0.665), Vector3(0.43, 0.085, 0.018), 0.006)
	_chamfer_box(b, "cast", Vector3(0.07, -0.335, 0.19), Vector3(0.36, 0.1, 0.27), 0.025)
	for i in 4:
		_box(b, "cast", Vector3(0.07, -0.386, 0.1 + i * 0.06), Vector3(0.26, 0.01, 0.012))
	for axle in 2:
		var at: Vector3 = Place.SHAFT_FROM[axle]
		var way := 1.0 if axle == 0 else -1.0   # back to the case
		_pipe(b, "cast", [at + Vector3(0.0, 0.0, way * 0.13), at + Vector3(0.0, 0.0, way * 0.05)], [0.062, 0.046], 10)
		_tube(b, "metal", [at + Vector3(0.0, 0.0, way * 0.055), at + Vector3(0.0, 0.0, way * 0.035)], 0.05, 10)


## The fuel tank, strapped up between the frame and the rear shaft.
func _tank(b: MeshBuilder) -> void:
	_chamfer_box(b, "trim", Vector3(0.275, -0.352, 0.735), Vector3(0.35, 0.105, 0.46), 0.03)
	for z in [0.62, 0.85]:
		_chamfer_box(b, "metal", Vector3(0.275, -0.353, z), Vector3(0.36, 0.115, 0.03), 0.032)
		_box(b, "metal", Vector3(0.475, -0.312, z), Vector3(0.05, 0.01, 0.03))


func _steering_box(b: MeshBuilder) -> void:
	var at := Place.STEERING_BOX
	_chamfer_box(b, "cast", at + Vector3(0.0, 0.01, -0.01), Vector3(0.11, 0.1, 0.15), 0.02)
	_tube(b, "metal", [at + Vector3(0.0, -0.03, 0.0), at + Vector3(0.0, -0.06, 0.0)], 0.022, 8)
	# Its shaft comes down from the steering column.
	_tube(b, "metal", [at + Vector3(0.0, 0.02, 0.06), Vector3(-0.44, -0.29, -1.3)], 0.013, 6)


## A rubber-bushed bolt across the car.
func _bushing(b: MeshBuilder, at: Vector3, wide: float) -> void:
	_tube(b, "trim", [at - Vector3(0.023, 0.0, 0.0), at + Vector3(0.023, 0.0, 0.0)], 0.034, 10)
	_tube(b, "metal", [at - Vector3(wide * 0.5, 0.0, 0.0), at + Vector3(wide * 0.5, 0.0, 0.0)], 0.013, 6)


# --- Axles and hubs ------------------------------------------------------------------

## A solid axle: two tubes into the housing with the differential, whose nose the
## shaft bolts to. The front one ends in the ball joints its wheels steer on.
func build_axle(front: bool) -> ArrayMesh:
	var b := MeshBuilder.new()
	var axle := 0 if front else 1
	var way := 1.0 if front else -1.0        # To the shaft.
	var mid: float = Place.DIFF_X[axle]
	_tube(b, "case", [Vector3(-0.86, 0.0, 0.0), Vector3(mid, 0.0, 0.0), Vector3(0.86, 0.0, 0.0)], 0.043, 10)
	_pipe(b, "case", [Vector3(mid - 0.22, 0, 0), Vector3(mid - 0.13, 0, 0), Vector3(mid - 0.08, 0, 0), Vector3(mid + 0.08, 0, 0), Vector3(mid + 0.13, 0, 0), Vector3(mid + 0.22, 0, 0)],
			[0.046, 0.07, 0.105, 0.105, 0.07, 0.046], 10)
	var nose := []
	for z in [-0.085, -0.03, 0.05, 0.12, 0.19, 0.225]:
		nose.append(Vector3(mid, 0.0, z * way))
	_pipe(b, "case", nose, [0.118, 0.126, 0.112, 0.072, 0.05, 0.05], 12)
	_tube(b, "metal", [Vector3(mid, 0.0, 0.222 * way), Vector3(mid, 0.0, 0.236 * way)], 0.054, 10)
	for side in [1.0, -1.0]:
		if front:
			_pipe(b, "metal", [Vector3(0.82 * side, 0, 0), Vector3(0.845 * side, 0, 0), Vector3(0.885 * side, 0, 0), Vector3(0.925 * side, 0, 0), Vector3(0.945 * side, 0, 0)],
					[0.045, 0.066, 0.077, 0.066, 0.03], 12)
		else:
			_pipe(b, "case", [Vector3(0.8 * side, 0, 0), Vector3(0.84 * side, 0, 0), Vector3(0.93 * side, 0, 0)], [0.045, 0.062, 0.062], 10)
		# The seat the spring stands on.
		var foot := Place.SPRING_ON_AXLE
		_tube(b, "case", [Vector3(foot.x * side, 0.01, 0.0), Vector3(foot.x * side, foot.y, 0.0)], 0.074, 10)
		# Ears for the arm.
		var eye := Place.ARM_ON_AXLE
		for off in [-0.031, 0.031]:
			_chamfer_box(b, "case", Vector3((eye.x + off) * side, -0.055, 0.0), Vector3(0.011, 0.12, 0.085), 0.004)
		_bushing(b, Vector3(eye.x * side, eye.y, eye.z), 0.078)
	# An arm out to the track bar.
	var at: Vector3 = Place.TRACK_ON_AXLE[axle]
	_chamfer_box(b, "case", Vector3(at.x, 0.035, at.z * 0.5), Vector3(0.05, 0.05, absf(at.z) + 0.01), 0.008)
	_tube(b, "metal", [at + Vector3(0.0, 0.0, -0.034), at + Vector3(0.0, 0.0, 0.034)], 0.014, 6)
	return b.commit(materials)


## The differential's cover, away from the shaft. A locker's is painted, ribbed
## and has the air line that works it.
func build_cover(front: bool, kind: String) -> ArrayMesh:
	var b := MeshBuilder.new()
	var way := -1.0 if front else 1.0
	var mid: float = Place.DIFF_X[0 if front else 1]
	var coat: String = {"open": "case", "slip": "metal", "locker": "orange"}[kind]
	var path := []
	for z in [0.083, 0.1, 0.13, 0.148]:
		path.append(Vector3(mid, 0.0, z * way))
	_pipe(b, coat, path, [0.126, 0.126, 0.095, 0.05], 12)
	for k in 8:
		var a := TAU * (k + 0.5) / 8.0
		var at := Vector3(mid + 0.112 * cos(a), 0.112 * sin(a), 0.1 * way)
		_tube(b, "metal", [at, at + Vector3(0.0, 0.0, 0.009 * way)], 0.011, 6)
	if kind == "locker":
		for off in [-0.05, 0.0, 0.05]:
			_box(b, coat, Vector3(mid + off, 0.0, 0.136 * way), Vector3(0.012, 0.11, 0.03))
		_hose(b, "red", [Vector3(mid + 0.06, 0.09, 0.03 * way), Vector3(mid + 0.07, 0.14, 0.02 * way), Vector3(mid + 0.16, 0.1, 0.0), Vector3(mid + 0.3, 0.056, 0.0)], 0.008, 6)
	return b.commit(materials)


## What the wheel turns on: the brake, and in front the knuckle with its steering
## arm. Measured from the middle of the wheel.
func build_hub(front: bool, side: float) -> ArrayMesh:
	var b := MeshBuilder.new()
	var across := func(x: float) -> Vector3: return Vector3(x * side, 0.0, 0.0)
	_tube(b, "metal", [across.call(-0.012), across.call(0.01)], 0.172, 24)
	_tube(b, "case", [across.call(0.0), across.call(0.047)], 0.09, 12)
	var tilt := Basis(Vector3.RIGHT, -0.7)
	_chamfer_box(b, "cast", tilt * Vector3(0.0, 0.0, 0.155) + across.call(-0.004), Vector3(0.078, 0.12, 0.062), 0.012, tilt)
	if not front:
		_pipe(b, "case", [across.call(-0.06), across.call(-0.045), across.call(-0.012)], [0.07, 0.085, 0.085], 10)
		return b.commit(materials)
	_pipe(b, "case", [across.call(-0.092), across.call(-0.07), across.call(-0.012)], [0.082, 0.098, 0.098], 12)
	for up in [1.0, -1.0]:
		_tube(b, "metal", [Vector3(-0.052 * side, 0.09 * up, 0.0), Vector3(-0.052 * side, 0.118 * up, 0.0)], 0.024, 8)
	var end := Place.STEER_ARM
	_tube(b, "case", [Vector3(-0.05 * side, -0.06, -0.06), Vector3(-0.13 * side, -0.06, -0.155), Vector3(end.x * side, end.y, end.z)], 0.018, 8)
	_tube(b, "trim", [Vector3(end.x * side, end.y - 0.03, end.z), Vector3(end.x * side, end.y + 0.032, end.z)], 0.024, 8)
	return b.commit(materials)


# --- What goes between them ---------------------------------------------------------------
# Each is one meter long, up from its foot, and stretched to fit.

## A coil spring round its damper.
func build_spring() -> ArrayMesh:
	var b := MeshBuilder.new()
	const TURNS := 6
	const STEPS := 10
	var path := []
	for i in TURNS * STEPS + 1:
		var a := TAU * i / STEPS
		path.append(Vector3(0.055 * cos(a), float(i) / (TURNS * STEPS), 0.055 * sin(a)))
	_tube(b, "spring", path, 0.0145, 6)
	_tube(b, "case", [Vector3.ZERO, Vector3(0.0, 0.6, 0.0)], 0.03, 8)
	_tube(b, "metal", [Vector3(0.0, 0.6, 0.0), Vector3(0.0, 1.0, 0.0)], 0.014, 6)
	return b.commit(materials)


## A stout arm, or a slim rod.
func build_link(stout: bool) -> ArrayMesh:
	var b := MeshBuilder.new()
	_tube(b, "case" if stout else "metal", [Vector3.ZERO, Vector3(0.0, 1.0, 0.0)], 0.024 if stout else 0.0145, 8)
	return b.commit(materials)


func build_shaft() -> ArrayMesh:
	var b := MeshBuilder.new()
	_tube(b, "metal", [Vector3.ZERO, Vector3(0.0, 1.0, 0.0)], 0.027, 10)
	return b.commit(materials)


## A universal joint, its middle at the origin. The one by the gearbox has the
## sleeve that lets the shaft get longer and shorter.
func build_joint(sleeve: bool) -> ArrayMesh:
	var b := MeshBuilder.new()
	for off in [-0.032, 0.032]:
		_chamfer_box(b, "case", Vector3(off, 0.022, 0.0), Vector3(0.016, 0.075, 0.05), 0.005)
		_chamfer_box(b, "case", Vector3(0.0, -0.018, off), Vector3(0.05, 0.07, 0.016), 0.005)
	for axis in [Vector3.RIGHT, Vector3.BACK]:
		_tube(b, "metal", [axis * -0.044, axis * 0.044], 0.014, 8)
	_tube(b, "case", [Vector3(0.0, 0.05, 0.0), Vector3(0.0, 0.2 if sleeve else 0.075, 0.0)], 0.036, 10)
	if sleeve:
		_tube(b, "metal", [Vector3(0.0, 0.19, 0.0), Vector3(0.0, 0.205, 0.0)], 0.041, 10)
	return b.commit(materials)
