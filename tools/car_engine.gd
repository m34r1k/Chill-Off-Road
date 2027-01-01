extends "res://tools/car_shape.gd"
## What's under the hood: the five engines with their intakes, boost and
## exhausts, and everything round them in the bay. This is the detailed version,
## shown only while the hood is up in the Tuning tab (see scripts/engine_bay.gd),
## plus the plain stand-in seen through a crumpled hood while driving.
##
## The engine sits lengthwise, its belts facing the radiator. It breathes in on
## the car's right (+x), where the air filter and the snorkel are, and out on
## the left; the V engines breathe in through the middle and out on both sides.

const ENGINES := ["four", "six", "v6", "v8", "diesel"]
const SPECS := {
	"four": {"count": 4, "pitch": 0.1, "bank": 0.0, "block": "cast", "cover": "case"},
	"six": {"count": 6, "pitch": 0.102, "bank": 0.0, "block": "engine_blue", "cover": "engine_blue"},
	"v6": {"count": 3, "pitch": 0.118, "bank": 30.0, "block": "cast", "cover": "case"},
	"v8": {"count": 4, "pitch": 0.112, "bank": 45.0, "block": "iron", "cover": "engine_red"},
	"diesel": {"count": 4, "pitch": 0.118, "bank": 0.0, "block": "iron", "cover": "engine_green", "turbo": true},
}
const FRONT := -1.47           ## Front face of the block.
const CRANK_Y := -0.1
const BELT_Z := -1.555
const FAN := Vector3(0.0, 0.0, -1.675)
const CRANK := Vector3(0.0, CRANK_Y, BELT_Z)


func _length(spec: Dictionary) -> float:
	return spec.count * spec.pitch + 0.05


## Where each cylinder is along the car.
func _cylinder(spec: Dictionary, i: int) -> float:
	return FRONT + 0.025 + (i + 0.5) * spec.pitch


# --- The engine itself --------------------------------------------------------------

func build_engine(kind: String) -> ArrayMesh:
	var b := MeshBuilder.new()
	var spec: Dictionary = SPECS[kind]
	if spec.bank == 0.0:
		_inline(b, kind, spec)
	else:
		_vee(b, kind, spec)
	_front_of_engine(b, spec)
	# The bell housing and the start of the gearbox, back to the firewall.
	var back := FRONT + _length(spec)
	if back < -0.8:
		_pipe(b, "cast", [Vector3(0, -0.11, back - 0.005), Vector3(0, -0.11, back + 0.03), Vector3(0, -0.115, minf(back + 0.16, -0.745))], [0.175, 0.175, 0.13], 14)
		for i in 7:
			var a := PI * (i + 0.5) / 7.0
			_stud(b, Vector3(0.158 * cos(a), -0.11 + 0.158 * sin(a), back + 0.03), Vector3.BACK, 0.009)
	return b.commit(materials)


func _inline(b: MeshBuilder, kind: String, spec: Dictionary) -> void:
	var length := _length(spec)
	var middle := FRONT + length * 0.5
	# The block, with a rib between cylinders and a core plug at each.
	_chamfer_box(b, spec.block, Vector3(0.0, -0.085, middle), Vector3(0.24, 0.29, length), 0.02)
	_chamfer_box(b, spec.block, Vector3(0.0, -0.2, middle), Vector3(0.29, 0.07, length - 0.01), 0.015)
	for side in [1.0, -1.0]:
		for i in int(spec.count):
			var z := _cylinder(spec, i)
			_tube(b, "metal", [Vector3(0.118 * side, -0.05, z), Vector3(0.1235 * side, -0.05, z)], 0.022, 10)
			if i > 0:
				_box(b, spec.block, Vector3(0.122 * side, -0.085, z - spec.pitch * 0.5), Vector3(0.014, 0.22, 0.016))
	# Gasket and head.
	_box(b, "trim", Vector3(0.0, 0.0625, middle), Vector3(0.246, 0.005, length - 0.002))
	var head := "cast" if kind != "six" else "engine_blue"
	_chamfer_box(b, head, Vector3(0.0, 0.107, middle), Vector3(0.236, 0.086, length - 0.008), 0.012)
	match kind:
		"four":
			_twin_cam_cover(b, spec, middle, length)
		"six":
			_six_cover(b, spec, middle, length)
		"diesel":
			_diesel_cover(b, spec, middle, length)


## Two cam boxes with the ignition coils sunk in the valley between them.
func _twin_cam_cover(b: MeshBuilder, spec: Dictionary, middle: float, length: float) -> void:
	for side in [1.0, -1.0]:
		_chamfer_box(b, "case", Vector3(0.066 * side, 0.182, middle), Vector3(0.088, 0.066, length - 0.02), 0.018)
		for i in int(spec.count) + 1:
			var z: float = FRONT + 0.032 + i * (length - 0.064) / spec.count
			_stud(b, Vector3(0.113 * side, 0.155, z), Vector3.UP, 0.009)
			if i < int(spec.count):
				_box(b, "case", Vector3(0.066 * side, 0.2165, z + spec.pitch * 0.5), Vector3(0.058, 0.006, 0.014))
	_box(b, "case", Vector3(0.0, 0.17, middle), Vector3(0.06, 0.04, length - 0.03))
	for i in int(spec.count):
		_coil(b, Vector3(0.0, 0.19, _cylinder(spec, i)), Vector3.UP)
	_loom(b, [Vector3(0.022, 0.214, _cylinder(spec, 0) - 0.03), Vector3(0.022, 0.216, middle), Vector3(0.022, 0.214, _cylinder(spec, spec.count - 1) + 0.02), Vector3(0.06, 0.2, FRONT + length + 0.02), Vector3(0.2, 0.12, FRONT + length + 0.07)], 0.007)
	_oil_cap(b, Vector3(-0.066, 0.215, FRONT + 0.075))
	_dipstick(b, Vector3(-0.13, 0.05, FRONT + 0.26))


## An old, tall tin cover in the block's color, and a distributor with its leads.
func _six_cover(b: MeshBuilder, spec: Dictionary, middle: float, length: float) -> void:
	_chamfer_box(b, "engine_blue", Vector3(0.0, 0.156, middle), Vector3(0.2, 0.014, length - 0.02), 0.004)
	_chamfer_box(b, "engine_blue", Vector3(0.0, 0.198, middle), Vector3(0.168, 0.078, length - 0.045), 0.026)
	for i in 3:
		_box(b, "engine_blue", Vector3(-0.036 + i * 0.036, 0.2395, middle + 0.05), Vector3(0.009, 0.006, length - 0.24))
	for side in [1.0, -1.0]:
		for i in 7:
			_stud(b, Vector3(0.091 * side, 0.163, FRONT + 0.035 + i * (length - 0.07) / 6.0), Vector3.UP, 0.008)
	_oil_cap(b, Vector3(0.0, 0.236, FRONT + 0.07), "metal")
	# Distributor: a cap with a lead to every plug, along the side of the head.
	var cap := Vector3(0.175, 0.09, FRONT + 0.24)
	_tube(b, "cast", [cap + Vector3(-0.02, -0.14, 0.0), cap], 0.02, 8)
	_pipe(b, "orange", [cap, cap + Vector3(0, 0.02, 0), cap + Vector3(0, 0.045, 0)], [0.036, 0.036, 0.028], 10)
	for i in int(spec.count):
		var a: float = TAU * i / spec.count
		var z := _cylinder(spec, i)
		var from := cap + Vector3(0.02 * cos(a), 0.045, 0.02 * sin(a))
		_hose(b, "trim", [from, from + Vector3(0.0, 0.022, 0.0), Vector3(0.165, 0.165 + 0.004 * i, lerpf(from.z, z, 0.55)), Vector3(0.15, 0.13, z), Vector3(0.12, 0.1, z)], 0.0055, 5)
	_dipstick(b, Vector3(-0.13, 0.05, FRONT + 0.4))


## Cast and ribbed, with the injectors on top and steel lines from a shared rail.
func _diesel_cover(b: MeshBuilder, spec: Dictionary, middle: float, length: float) -> void:
	_chamfer_box(b, "engine_green", Vector3(-0.02, 0.19, middle), Vector3(0.18, 0.076, length - 0.02), 0.016)
	for i in 9:
		_box(b, "engine_green", Vector3(-0.035, 0.2295, FRONT + 0.13 + i * 0.037), Vector3(0.12, 0.007, 0.01))
	for side in [1.0, -1.0]:
		for i in 5:
			_stud(b, Vector3(-0.02 + 0.083 * side, 0.2275, FRONT + 0.03 + i * (length - 0.06) / 4.0), Vector3.UP, 0.01)
	var rail := Vector3(0.155, 0.185, 0.0)
	_tube(b, "metal", [rail + Vector3(0, 0, FRONT + 0.04), rail + Vector3(0, 0, FRONT + length - 0.05)], 0.014, 8)
	for i in int(spec.count):
		var z := _cylinder(spec, i)
		_tube(b, "metal", [Vector3(0.055, 0.215, z), Vector3(0.055, 0.25, z)], 0.014, 8)
		_box(b, "trim", Vector3(0.055, 0.257, z), Vector3(0.026, 0.02, 0.034))
		_hose(b, "metal", [rail + Vector3(0, 0.012, z + 0.02), rail + Vector3(-0.005, 0.05, z + 0.02), Vector3(0.105, 0.252, z + 0.01), Vector3(0.066, 0.238, z)], 0.0045, 5)
		_box(b, "cast", rail + Vector3(-0.018, 0, z - 0.03), Vector3(0.03, 0.022, 0.016))
	_loom(b, [Vector3(0.05, 0.262, FRONT + 0.06), Vector3(0.035, 0.268, middle), Vector3(0.05, 0.262, FRONT + length - 0.06), Vector3(0.1, 0.2, FRONT + length + 0.03), Vector3(0.24, 0.12, FRONT + length + 0.08)], 0.006)
	_oil_cap(b, Vector3(-0.045, 0.226, FRONT + 0.07))
	# Fuel filter on the side of the block.
	_pipe(b, "trim", [Vector3(0.175, -0.07, FRONT + 0.3), Vector3(0.175, 0.035, FRONT + 0.3)], [0.036, 0.036], 12)
	_pipe(b, "cast", [Vector3(0.175, 0.035, FRONT + 0.3), Vector3(0.175, 0.06, FRONT + 0.3)], [0.041, 0.041], 12)
	_dipstick(b, Vector3(-0.13, 0.05, FRONT + 0.36))


func _vee(b: MeshBuilder, kind: String, spec: Dictionary) -> void:
	var length := _length(spec)
	var middle := FRONT + length * 0.5
	_chamfer_box(b, spec.block, Vector3(0.0, -0.17, middle), Vector3(0.3, 0.13, length), 0.03)
	_chamfer_box(b, spec.block, Vector3(0.0, -0.06, middle), Vector3(0.2, 0.18, length - 0.01), 0.03)
	for side in [1.0, -1.0]:
		var turn := _bank(spec, side)
		var at := func(x: float, y: float, z: float) -> Vector3: return Vector3(0.0, CRANK_Y, 0.0) + turn * Vector3(x * side, y, 0.0) + Vector3(0.0, 0.0, z)
		_chamfer_box(b, spec.block, at.call(0.0, 0.12, middle), Vector3(0.16, 0.19, length - 0.01), 0.018, turn)
		for i in int(spec.count):
			_tube(b, "metal", [at.call(0.078, 0.13, _cylinder(spec, i)), at.call(0.0835, 0.13, _cylinder(spec, i))], 0.02, 10)
		_box(b, "trim", at.call(0.0, 0.2165, middle), Vector3(0.172, 0.005, length - 0.008), turn)
		_chamfer_box(b, "cast", at.call(0.0, 0.25, middle), Vector3(0.176, 0.064, length - 0.012), 0.012, turn)
		if kind == "v8":
			# Finned covers in red crackle paint, leads run over them in a tidy row.
			_chamfer_box(b, "engine_red", at.call(0.008, 0.31, middle), Vector3(0.124, 0.06, length - 0.05), 0.018, turn)
			for i in 5:
				_box(b, "metal", at.call(-0.024 + i * 0.016, 0.3405, middle), Vector3(0.005, 0.006, length - 0.15), turn)
			for i in 4:
				_stud(b, at.call(-0.05, 0.325, FRONT + 0.07 + i * (length - 0.14) / 3.0), turn * Vector3.UP, 0.008)
			for i in int(spec.count):
				var z := _cylinder(spec, i)
				_hose(b, "orange", [Vector3(0.045 * side, 0.15, FRONT + length - 0.02), at.call(-0.03, 0.352, lerpf(z, FRONT + length, 0.6)), at.call(0.03, 0.352, z + 0.03), at.call(0.083, 0.325, z), at.call(0.1, 0.27, z)], 0.0055, 5)
			_oil_cap(b, at.call(0.008, 0.338, FRONT + 0.065), "metal", turn * Vector3.UP) if side > 0.0 else null
		else:
			_chamfer_box(b, "case", at.call(0.006, 0.305, middle), Vector3(0.14, 0.055, length - 0.03), 0.016, turn)
			for i in int(spec.count):
				_coil(b, at.call(0.02, 0.326, _cylinder(spec, i)), turn * Vector3.UP)
				_box(b, "case", at.call(0.0, 0.333, _cylinder(spec, i) - spec.pitch * 0.5), Vector3(0.11, 0.006, 0.01), turn)
			_loom(b, [at.call(-0.03, 0.34, FRONT + 0.05), at.call(-0.028, 0.345, middle), at.call(-0.03, 0.34, FRONT + length - 0.04), at.call(-0.06, 0.28, FRONT + length + 0.03), Vector3(0.26 * side, 0.1, FRONT + length + 0.12)], 0.007)
			if side < 0.0:
				_oil_cap(b, at.call(0.02, 0.332, FRONT + 0.045), "trim", turn * Vector3.UP)
	_dipstick(b, Vector3(-0.22 if kind == "v6" else -0.3, 0.02, FRONT + 0.3))


## Tilts a cylinder bank outward.
func _bank(spec: Dictionary, side: float) -> Basis:
	return Basis(Vector3.BACK, deg_to_rad(-spec.bank * side))


## The timing cover, and the alternator, water pump and compressor on one belt.
func _front_of_engine(b: MeshBuilder, spec: Dictionary) -> void:
	var vee: bool = spec.bank > 0.0
	var wide := 0.25 if not vee else 0.3
	var outline := [Vector2(-wide * 0.42, -0.21), Vector2(wide * 0.42, -0.21), Vector2(wide * 0.5, -0.12), Vector2(wide * 0.5, 0.02), Vector2(wide * 0.36, 0.13), Vector2(-wide * 0.36, 0.13), Vector2(-wide * 0.5, 0.02), Vector2(-wide * 0.5, -0.12)]
	_loft(b, "cast", [outline.map(func(p: Vector2) -> Vector3: return Vector3(p.x, p.y, FRONT + 0.005)), outline.map(func(p: Vector2) -> Vector3: return Vector3(p.x, p.y, FRONT - 0.022)),
			outline.map(func(p: Vector2) -> Vector3: return Vector3(p.x * 0.9, p.y * 0.9 - 0.004, FRONT - 0.03))])
	for p in outline:
		_stud(b, Vector3(p.x * 0.93, p.y * 0.93 - 0.003, FRONT - 0.026), Vector3.FORWARD, 0.008)
	# Water pump, in the middle, with the fan's shaft through it.
	_pipe(b, "cast", [Vector3(0, 0.0, FRONT - 0.02), Vector3(0, 0.0, FRONT - 0.055)], [0.055, 0.045], 12)
	_tube(b, "metal", [Vector3(0, 0, FRONT - 0.05), Vector3(0, 0, FAN.z)], 0.014, 8)
	var right := Vector2(0.215, 0.045) if not vee else Vector2(0.27, -0.01)
	var left := Vector2(-0.2, -0.02) if not vee else Vector2(-0.265, -0.05)
	# Alternator: two halves with cooling slots, and its cable.
	_pipe(b, "cast", [Vector3(right.x, right.y, -1.5), Vector3(right.x, right.y, -1.495), Vector3(right.x, right.y, -1.43), Vector3(right.x, right.y, -1.415)], [0.05, 0.06, 0.06, 0.045], 12)
	_pipe(b, "trim", [Vector3(right.x, right.y, -1.468), Vector3(right.x, right.y, -1.456)], [0.062, 0.062], 12)
	for i in 8:
		var a := TAU * i / 8.0
		_box(b, "trim", Vector3(right.x + 0.036 * cos(a), right.y + 0.036 * sin(a), -1.5005), Vector3(0.014, 0.014, 0.003), Basis(Vector3.BACK, a))
	_box(b, "cast", Vector3(right.x * 0.75, right.y + 0.04, -1.47), Vector3(0.1, 0.018, 0.02))
	# Air conditioning compressor.
	_pipe(b, "trim", [Vector3(left.x, left.y, -1.5), Vector3(left.x, left.y, -1.4)], [0.052, 0.052], 10)
	_pipe(b, "cast", [Vector3(left.x, left.y, -1.4), Vector3(left.x, left.y, -1.37)], [0.055, 0.045], 10)
	# Pulleys that don't visibly turn, and the belt round all of them.
	var wheels := [[right, 0.034], [left, 0.05], [Vector2(0.0, 0.0), 0.05], [Vector2(0.105 if not vee else 0.13, -0.055), 0.026]]
	for w in wheels:
		_pulley(b, Vector3(w[0].x, w[0].y, BELT_Z), w[1])
	_belt(b, [[right, 0.036], [left, 0.052], [Vector2(0.0, CRANK_Y), 0.07]], BELT_Z, 0.026)


## The crank pulley. It turns while the engine revs, so it's a part of its own,
## centred on its axle.
func build_crank_pulley() -> ArrayMesh:
	var b := MeshBuilder.new()
	_pulley(b, Vector3.ZERO, 0.068, 5)
	return b.commit(materials)


## Seven blades on a finned clutch, centred on the axle.
func build_fan() -> ArrayMesh:
	var b := MeshBuilder.new()
	_pipe(b, "trim", [Vector3(0, 0, 0.022), Vector3(0, 0, -0.022)], [0.06, 0.06], 12)
	_pipe(b, "cast", [Vector3(0, 0, -0.02), Vector3(0, 0, -0.03)], [0.05, 0.04], 12)
	for i in 8:
		var a := TAU * i / 8.0
		_box(b, "cast", Vector3(0.03 * cos(a), 0.03 * sin(a), -0.033), Vector3(0.03, 0.005, 0.012), Basis(Vector3.BACK, a))
	for i in 7:
		var turn := Basis(Vector3.BACK, TAU * i / 7.0)
		var blade := [Vector3(0.055, -0.02, 0.014), Vector3(0.18, -0.046, 0.022), Vector3(0.186, 0.03, -0.02), Vector3(0.055, 0.02, -0.014)]
		var thick := Vector3(0.0, 0.0, 0.004)
		var front := blade.map(func(p: Vector3) -> Vector3: return turn * (p - thick))
		var back := blade.map(func(p: Vector3) -> Vector3: return turn * (p + thick))
		_loft(b, "trim", [front, back])
	return b.commit(materials)


# --- Air in ---------------------------------------------------------------------------

## Everything from the air filter to the cylinders. `free` swaps the filter box
## for an open cone; `boost` is 0 none, 1 turbo, 2 supercharger.
func build_air(kind: String, free: bool, boost: int) -> ArrayMesh:
	var b := MeshBuilder.new()
	var spec: Dictionary = SPECS[kind]
	var vee: bool = spec.bank > 0.0
	var turbo: bool = boost == 1 or spec.get("turbo", false)
	var blower := boost == 2
	var inlet := _blower(b, spec, vee) if blower else (_vee_plenum(b, kind, spec) if vee else _side_plenum(b, kind, spec))
	var pipe := "metal" if free else "trim"
	# Where the filter hands the air over.
	var source := _cone(b) if free else _airbox(b)
	var out := Vector3(-1.0, 0.0, 0.0)
	# The blower is fed from behind, everything else from the front.
	var rear := [Vector3(0.44, 0.215, -1.42), Vector3(0.43, 0.235, -1.25), Vector3(0.4, 0.22, -1.07), inlet + Vector3(0.1, 0.0, 0.055), inlet + Vector3(0.0, 0.0, 0.045), inlet]
	if not turbo:
		var path := [source, source + out * 0.05]
		if blower:
			path += rear
		elif vee:
			path += [Vector3(0.28, 0.24, -1.615), Vector3(0.1, 0.245, -1.63), inlet + Vector3(0.0, 0.0, -0.07), inlet]
		else:
			path += [inlet + Vector3(0.03, 0.02, -0.11), inlet + Vector3(0.0, 0.0, -0.06), inlet]
		if free:
			_hose(b, pipe, path, 0.036, 12)
		else:
			_bellows(b, pipe, path, 0.037)
		_clamp(b, source + out * 0.02, out, 0.041)
		return b.commit(materials)
	# Filter to turbo, over the front of the engine.
	var big := 1.18 if boost == 1 and spec.get("turbo", false) else (0.9 if spec.get("turbo", false) else 1.0)
	var snail := Vector3(-0.37, 0.085, -1.47) if not vee else Vector3(-0.405, 0.1, -1.49)
	var mouth := snail + Vector3(0.0, 0.0, -0.062 * big)
	_hose(b, pipe, [source, source + out * 0.05, Vector3(0.3, 0.255, -1.628), Vector3(-0.02, 0.262, -1.632), Vector3(-0.27, 0.245, -1.635), mouth + Vector3(0.0, 0.03, -0.085), mouth + Vector3(0.0, 0.0, -0.04), mouth], 0.032, 12)
	_clamp(b, source + out * 0.02, out, 0.037)
	_clamp(b, mouth + Vector3(0, 0, -0.012), Vector3.BACK, 0.037)
	_turbo(b, snail, big)
	# Through the intercooler, in front of the radiator, and back to the engine.
	var outlet := snail + Vector3(-0.055 * big, -0.05 * big, -0.03 * big)
	_intercooler(b)
	_hose(b, "metal", [outlet, outlet + Vector3(-0.02, -0.07, -0.02), Vector3(-0.49, -0.08, -1.66), Vector3(-0.5, -0.07, -1.8), Vector3(-0.47, -0.06, -1.845), Vector3(-0.42, -0.06, -1.85)], 0.026, 10)
	var back_to := [Vector3(0.42, -0.06, -1.85), Vector3(0.47, -0.06, -1.845), Vector3(0.5, -0.05, -1.8), Vector3(0.46, 0.0, -1.66)]
	if blower:
		back_to += [Vector3(0.42, 0.08, -1.5), Vector3(0.43, 0.17, -1.3), Vector3(0.4, 0.21, -1.08), inlet + Vector3(0.1, 0.0, 0.055), inlet + Vector3(0.0, 0.0, 0.045), inlet]
	elif vee:
		back_to += [Vector3(0.38, 0.1, -1.6), Vector3(0.22, 0.2, -1.6), Vector3(0.07, 0.235, -1.59), inlet + Vector3(0.0, 0.0, -0.045), inlet]
	else:
		back_to += [Vector3(0.38, 0.08, -1.6), inlet + Vector3(0.0, 0.0, -0.06), inlet]
	_hose(b, "metal", back_to, 0.028, 10)
	_clamp(b, inlet + Vector3(0, 0, 0.02 if blower else -0.02), Vector3.BACK, 0.033, "engine_blue")
	_clamp(b, Vector3(0.49, -0.052, -1.81), Vector3(0.5, 0.2, 1.0).normalized(), 0.033, "engine_blue")
	_clamp(b, Vector3(-0.495, -0.072, -1.78), Vector3.BACK, 0.031, "engine_blue")
	return b.commit(materials)


## A filter box on the right wing, its lid clipped down.
func _airbox(b: MeshBuilder) -> Vector3:
	var c := Vector3(0.615, 0.13, -1.62)
	_chamfer_box(b, "trim", c, Vector3(0.25, 0.1, 0.27), 0.018)
	_chamfer_box(b, "trim", c + Vector3(0, 0.055, 0), Vector3(0.27, 0.014, 0.29), 0.005)
	_chamfer_box(b, "trim", c + Vector3(0, 0.09, 0), Vector3(0.25, 0.065, 0.27), 0.024)
	for i in 5:
		_box(b, "trim", c + Vector3(-0.08 + i * 0.04, 0.1245, 0.02), Vector3(0.012, 0.006, 0.17))
	for z in [-0.08, 0.08]:
		_box(b, "metal", c + Vector3(-0.137, 0.055, z), Vector3(0.006, 0.05, 0.022))
	_box(b, "label", c + Vector3(0.0, 0.1235, -0.105), Vector3(0.11, 0.004, 0.028))
	var source := c + Vector3(-0.12, 0.085, 0.0)
	_tube(b, "trim", [source + Vector3(0.03, 0, 0), source + Vector3(-0.03, 0, 0)], 0.034, 12)
	return source


## An open, pleated cone behind a heat shield.
func _cone(b: MeshBuilder) -> Vector3:
	var at := Vector3(0.5, 0.2, -1.62)
	var rings := []
	for end in [[0.0, 0.052], [0.19, 0.077]]:
		var ring := []
		for i in 36:
			var a := TAU * i / 36.0
			var r: float = end[1] * (1.0 if i % 2 == 0 else 0.86)
			ring.append(at + Vector3(end[0], r * cos(a), r * sin(a)))
		rings.append(ring)
	# Pleats fold in and out, so their faces can't be found from the middle alone.
	for i in 36:
		var i2 := (i + 1) % 36
		var a := TAU * (i + 0.5) / 36.0
		b.quad("red", rings[0][i], rings[0][i2], rings[1][i2], rings[1][i], Vector3(-0.1, cos(a), sin(a)))
	_pipe(b, "trim", [at + Vector3(-0.02, 0, 0), at + Vector3(0.008, 0, 0)], [0.056, 0.056], 14)
	_pipe(b, "metal", [at + Vector3(0.185, 0, 0), at + Vector3(0.2, 0, 0), at + Vector3(0.205, 0, 0)], [0.08, 0.08, 0.05], 14)
	# The shield keeps the engine's heat off it.
	_box(b, "metal", Vector3(0.6, 0.165, -1.505), Vector3(0.28, 0.18, 0.005))
	_box(b, "metal", Vector3(0.6, 0.256, -1.513), Vector3(0.28, 0.005, 0.02))
	_box(b, "metal", Vector3(0.6, 0.079, -1.6), Vector3(0.28, 0.006, 0.19))
	return at + Vector3(-0.02, 0, 0)


## Beside an inline engine: a log with one runner to each cylinder. Returns
## where the air goes in.
func _side_plenum(b: MeshBuilder, kind: String, spec: Dictionary) -> Vector3:
	var x := 0.3
	var y := 0.15
	var length := _length(spec)
	var back := FRONT + length - 0.05
	var material := {"four": "case", "six": "engine_blue", "diesel": "cast"}[kind] as String
	_pipe(b, material, [Vector3(x, y, FRONT + 0.03), Vector3(x, y, FRONT + 0.05), Vector3(x, y, back - 0.02), Vector3(x, y, back)], [0.034, 0.045, 0.045, 0.03], 10)
	for i in int(spec.count):
		var z := _cylinder(spec, i)
		_hose(b, material, [Vector3(x, y - 0.02, z), Vector3(x - 0.055, y - 0.055, z), Vector3(x - 0.11, y - 0.06, z), Vector3(0.112, 0.1, z)], 0.022, 8)
		_box(b, material, Vector3(0.121, 0.1, z), Vector3(0.012, 0.062, 0.066))
		_box(b, material, Vector3(x, y + 0.043, z), Vector3(0.05, 0.008, 0.012))
		if kind != "diesel":
			_tube(b, "cast" if kind == "six" else "orange", [Vector3(0.15, 0.13, z), Vector3(0.172, 0.157, z)], 0.008, 6)
	if kind != "diesel":
		_tube(b, "metal", [Vector3(0.172, 0.157, FRONT + 0.05), Vector3(0.172, 0.157, back)], 0.008, 6)
	return _throttle_body(b, Vector3(x, y, FRONT + 0.03))


## On top of a V: a wide box, its runners crossing down to both banks.
func _vee_plenum(b: MeshBuilder, kind: String, spec: Dictionary) -> Vector3:
	var length := _length(spec)
	var middle := FRONT + length * 0.5
	var y := 0.222 if kind == "v8" else 0.232
	var material := "cast" if kind == "v8" else "case"
	_chamfer_box(b, material, Vector3(0.0, y, middle), Vector3(0.16, 0.062, length - 0.09), 0.02)
	for i in 4 if kind == "v8" else 3:
		_box(b, material, Vector3(-0.045 + i * 0.03 if kind == "v8" else -0.04 + i * 0.04, y + 0.033, middle), Vector3(0.01, 0.008, length - 0.17))
	_box(b, "label" if kind == "v6" else "metal", Vector3(0.0, y + 0.0385, middle), Vector3(0.08, 0.004, 0.05))
	for side in [1.0, -1.0]:
		var turn := _bank(spec, side)
		for i in int(spec.count):
			var z := _cylinder(spec, i)
			var port := Vector3(0.0, CRANK_Y, z) + turn * Vector3(-0.085 * side, 0.25, 0.0)
			_hose(b, material, [Vector3(0.06 * side, y - 0.005, z), Vector3(0.1 * side, y - 0.015, z), port + turn * Vector3(-0.03 * side, 0.03, 0.0), port], 0.022, 8)
	# Fuel rails either side.
		if kind == "v8":
			_tube(b, "metal", [Vector3(0.095 * side, y - 0.06, FRONT + 0.05), Vector3(0.095 * side, y - 0.06, FRONT + length - 0.05)], 0.008, 6)
	return _throttle_body(b, Vector3(0.0, y, FRONT + 0.05))


func _throttle_body(b: MeshBuilder, at: Vector3) -> Vector3:
	_pipe(b, "cast", [at, at + Vector3(0, 0, -0.012)], [0.046, 0.046], 10)
	_pipe(b, "metal", [at + Vector3(0, 0, -0.01), at + Vector3(0, 0, -0.06)], [0.036, 0.036], 12)
	_box(b, "trim", at + Vector3(0.042, 0.0, -0.035), Vector3(0.03, 0.045, 0.04))
	return at + Vector3(0, 0, -0.055)


## A roots supercharger in place of the intake, its snout on the belt.
func _blower(b: MeshBuilder, spec: Dictionary, vee: bool) -> Vector3:
	var at := Vector3(0.0, 0.222, -1.27) if vee else Vector3(0.275, 0.16, -1.27)
	var size := Vector3(0.205, 0.088, 0.33)
	_chamfer_box(b, "cast", at, size, 0.03)
	for i in 9:
		_box(b, "cast", at + Vector3(0.0, 0.046, -0.132 + i * 0.033), Vector3(0.15, 0.008, 0.01))
	for end in [-1.0, 1.0]:
		_chamfer_box(b, "metal", at + Vector3(0, 0, 0.16 * end), Vector3(0.215, 0.096, 0.016), 0.03)
		for x in [-0.085, 0.085]:
			_stud(b, at + Vector3(x, 0.0, 0.168 * end), Vector3(0, 0, end), 0.009)
	# Snout, pulley, and a belt of its own down to the crank.
	_pipe(b, "metal", [at + Vector3(0, 0, -0.16), at + Vector3(0, 0, -0.2), at + Vector3(0, 0, BELT_Z - 0.035 - at.z)], [0.045, 0.028, 0.026], 12)
	var z := BELT_Z - 0.03
	_pulley(b, Vector3(at.x, at.y, z), 0.04)
	_belt(b, [[Vector2(at.x, at.y), 0.042], [Vector2(0.0, CRANK_Y), 0.06]], z, 0.022)
	_pulley(b, Vector3(0.0, CRANK_Y, z), 0.058)
	# Runners out from under it.
	for side in [1.0, -1.0] if vee else [-1.0]:
		var turn := _bank(spec, side)
		for i in int(spec.count):
			var c := _cylinder(spec, i)
			if vee:
				var port := Vector3(0.0, CRANK_Y, c) + turn * Vector3(-0.085 * side, 0.25, 0.0)
				_hose(b, "cast", [Vector3(0.05 * side, at.y - 0.03, clampf(c, at.z - 0.14, at.z + 0.14)), Vector3(0.09 * side, at.y - 0.05, c), port], 0.023, 8)
			else:
				_hose(b, "cast", [Vector3(at.x - 0.06, at.y - 0.03, clampf(c, at.z - 0.14, at.z + 0.14)), Vector3(at.x - 0.11, at.y - 0.055, c), Vector3(0.112, 0.1, c)], 0.022, 8)
				_box(b, "cast", Vector3(0.121, 0.1, c), Vector3(0.012, 0.062, 0.066))
	var inlet := at + Vector3(0.0, 0.0, 0.17)
	_pipe(b, "metal", [inlet + Vector3(0, 0, -0.01), inlet + Vector3(0, 0, 0.03)], [0.04, 0.036], 12)
	return inlet + Vector3(0, 0, 0.028)


## Compressor in front, exhaust turbine behind, each in its snail shell.
func _turbo(b: MeshBuilder, at: Vector3, big: float) -> void:
	for half in [["cast", -0.034, 1.0], ["iron", 0.05, 0.92]]:
		var c := at + Vector3(0.0, 0.0, half[1] * big)
		var path := []
		var radii := []
		for i in 15:
			var t := i / 14.0
			var a := lerpf(-0.5, TAU - 0.9, t)
			var r: float = 0.05 * big * half[2]
			path.append(c + Vector3(-sin(a + 2.2) * r, cos(a + 2.2) * r, 0.0))
			radii.append(lerpf(0.03, 0.013, t) * big * half[2])
		_pipe(b, half[0], path, radii, 8)
		_pipe(b, half[0], [c + Vector3(0, 0, -0.016 * big), c + Vector3(0, 0, 0.016 * big)], [0.048 * big, 0.048 * big], 14)
	_pipe(b, "metal", [at + Vector3(0, 0, -0.045 * big), at + Vector3(0, 0, -0.07 * big)], [0.032 * big, 0.034 * big], 14)
	_pipe(b, "iron", [at + Vector3(0, 0, -0.02 * big), at + Vector3(0, 0, 0.035 * big)], [0.03 * big, 0.03 * big], 10)
	# Oil lines, the wastegate's canister, and the pipe from the manifold.
	_hose(b, "metal", [at + Vector3(0, 0.028 * big, 0.005), at + Vector3(0.02, 0.07 * big, 0.01), at + Vector3(0.1, 0.06, 0.02), Vector3(-0.13, 0.03, at.z + 0.05)], 0.006, 6)
	_pipe(b, "metal", [at + Vector3(-0.075 * big, 0.055 * big, -0.02), at + Vector3(-0.075 * big, 0.055 * big, 0.025)], [0.024, 0.024], 10)
	_tube(b, "metal", [at + Vector3(-0.075 * big, 0.055 * big, 0.02), at + Vector3(-0.04 * big, 0.04 * big, 0.065 * big)], 0.004, 5)
	_hose(b, "iron", [at + Vector3(0.045 * big, -0.02, 0.05 * big), at + Vector3(0.09, -0.05, 0.08), Vector3(-0.2, 0.03, at.z + 0.17)], 0.024 * big, 10)
	_hose(b, "iron", [at + Vector3(0, 0, 0.06 * big), at + Vector3(0.0, -0.01, 0.11 * big), at + Vector3(0.05, -0.12, 0.18), Vector3(-0.26, -0.24, -1.08)], 0.03 * big, 10)


func _intercooler(b: MeshBuilder) -> void:
	_box(b, "cast", Vector3(0.0, -0.06, -1.85), Vector3(0.76, 0.2, 0.034))
	for i in 7:
		_box(b, "trim", Vector3(0.0, -0.135 + i * 0.025, -1.85), Vector3(0.74, 0.007, 0.037))
	for side in [1.0, -1.0]:
		_chamfer_box(b, "metal", Vector3(0.4 * side, -0.06, -1.85), Vector3(0.06, 0.215, 0.04), 0.012)


# --- Exhaust --------------------------------------------------------------------------

## 0: a cast log under a heat shield. 1: polished tubes, one to a cylinder.
## 2: fat ones, wrapped.
func build_exhaust(kind: String, level: int) -> ArrayMesh:
	var b := MeshBuilder.new()
	var spec: Dictionary = SPECS[kind]
	var vee: bool = spec.bank > 0.0
	var back := minf(FRONT + _length(spec), -0.9)
	for side in [1.0, -1.0] if vee else [-1.0]:
		var ports := []
		var turn := _bank(spec, side)
		for i in int(spec.count):
			var z := _cylinder(spec, i)
			ports.append(Vector3(0.0, CRANK_Y, z) + turn * Vector3(0.088 * side, 0.25, 0.0) if vee else Vector3(-0.118, 0.1, z))
		var out := turn * Vector3(side, 0.0, 0.0)
		var side_x: float = absf(ports[0].x)
		var collector := Vector3((side_x + 0.085) * side, -0.17, back - 0.02)
		var down := [collector, collector + Vector3(-0.01 * side, -0.05, 0.05), Vector3(0.2 * side, -0.275, back + 0.12)]
		for p: Vector3 in ports:
			_box(b, "iron" if level == 0 else "metal", p + out * 0.004, Vector3(0.012, 0.06, 0.07), turn)
			for z in [-0.027, 0.027]:
				_stud(b, p + out * 0.008 + Vector3(0, 0, z), out, 0.007)
		if level == 0:
			var log_at: Vector3 = ports[0] + out * 0.055
			_pipe(b, "iron", [Vector3(log_at.x, log_at.y, ports[0].z - 0.035), Vector3(log_at.x, log_at.y, ports[0].z - 0.015), Vector3(log_at.x, log_at.y, ports[-1].z + 0.02)], [0.02, 0.029, 0.032], 8)
			for p: Vector3 in ports:
				_tube(b, "iron", [p, p + out * 0.055], 0.023, 8)
			_hose(b, "iron", [Vector3(log_at.x, log_at.y, ports[-1].z), Vector3(log_at.x + 0.01 * side, log_at.y - 0.05, ports[-1].z + 0.02), collector] + down.slice(1), 0.028, 8)
			# The shield: pressed tin with dimples, standing off the log.
			var mid: float = (ports[0].z + ports[-1].z) * 0.5
			var long: float = ports[-1].z - ports[0].z + 0.06
			var lean := Basis(Vector3.BACK, (0.5 if not vee else 0.9) * -side)
			_chamfer_box(b, "metal", log_at + lean * Vector3(0, 0.043, 0) + Vector3(0, 0, mid - log_at.z), Vector3(0.085, 0.006, long), 0.0025, lean)
			for i in int(long / 0.05):
				_box(b, "metal", log_at + lean * Vector3(0, 0.047, 0) + Vector3(0, 0, mid - log_at.z - long * 0.5 + 0.035 + i * 0.05), Vector3(0.055, 0.005, 0.022), lean)
			continue
		var thick := 0.017 if level == 1 else 0.022
		var material := "metal" if level == 1 else "wrap"
		for i in ports.size():
			var p: Vector3 = ports[i]
			var reach := 0.07 + 0.012 * (ports.size() - 1 - i)
			var sweep := [p, p + out * reach * 0.7, Vector3(p.x, p.y, p.z) + out * reach + Vector3(0.0, -0.035, 0.02),
					Vector3(collector.x + 0.012 * side * (1.0 if i % 2 == 0 else -1.0), lerpf(p.y, collector.y, 0.72), lerpf(p.z, collector.z, 0.72)),
					collector + Vector3(0.016 * (1.0 if i % 2 == 0 else -1.0), 0.016 * (1.0 if i / 2 % 2 == 0 else -1.0), -0.02)]
			_hose(b, material, sweep, thick, 8)
			if level == 2:
				_clamp(b, p + out * 0.03, out, thick + 0.003)
		_pipe(b, "metal", [collector + Vector3(0, 0, -0.03), collector + Vector3(0, 0, 0.0), collector + Vector3(-0.006 * side, -0.03, 0.04)], [0.046, 0.046, 0.032], 10)
		_hose(b, "metal", down, 0.026 if level == 1 else 0.034, 10)
	return b.commit(materials)


# --- Around the engine ------------------------------------------------------------------

func build_fittings() -> ArrayMesh:
	var b := MeshBuilder.new()
	_radiator(b)
	_battery(b)
	_left_side(b)
	_right_side(b)
	# Where the hood latches, on the crossmember.
	_chamfer_box(b, "trim", Vector3(0.0, 0.27, -1.85), Vector3(1.3, 0.035, 0.035), 0.008)
	_chamfer_box(b, "metal", Vector3(0.0, 0.285, -1.845), Vector3(0.1, 0.02, 0.045), 0.006)
	_box(b, "trim", Vector3(0.0, 0.2965, -1.845), Vector3(0.05, 0.004, 0.014))
	# Tops of the suspension, and a brace between them round the back.
	for side in [1.0, -1.0]:
		var top := Vector3(0.665 * side, 0.0, -1.35)
		_pipe(b, "paint", [top + Vector3(0, 0.07, 0), top + Vector3(0, 0.098, 0), top + Vector3(0, 0.108, 0)], [0.1, 0.085, 0.075], 12)
		_pipe(b, "trim", [top + Vector3(0, 0.106, 0), top + Vector3(0, 0.122, 0)], [0.04, 0.03], 10)
		_stud(b, top + Vector3(0, 0.12, 0), Vector3.UP, 0.014)
		for i in 3:
			var a := TAU * i / 3.0 + 0.5
			_stud(b, top + Vector3(0.06 * cos(a), 0.107, 0.06 * sin(a)), Vector3.UP, 0.01)
	# Loom along the firewall and up the left wing, in clips.
	_loom(b, [Vector3(0.66, 0.25, -0.765), Vector3(0.3, 0.262, -0.757), Vector3(-0.1, 0.262, -0.757), Vector3(-0.56, 0.25, -0.765), Vector3(-0.725, 0.24, -0.82), Vector3(-0.735, 0.225, -1.2), Vector3(-0.735, 0.22, -1.44)], 0.011)
	for x in [0.5, 0.1, -0.35]:
		_box(b, "trim", Vector3(x, 0.262, -0.752), Vector3(0.02, 0.036, 0.022))
	for z in [-1.0, -1.25]:
		_box(b, "trim", Vector3(-0.744, 0.226, z), Vector3(0.022, 0.034, 0.02))
	return b.commit(materials, 0.14) # the long ones have to bend with the nose


func _radiator(b: MeshBuilder) -> void:
	var z := -1.8
	_box(b, "case", Vector3(0.0, 0.0, z), Vector3(0.78, 0.42, 0.036))
	for i in 16:
		_box(b, "cast", Vector3(-0.36 + i * 0.048, 0.0, z), Vector3(0.006, 0.415, 0.04))
	for y in [0.222, -0.222]:
		_chamfer_box(b, "trim", Vector3(0.0, y, z), Vector3(0.82, 0.045, 0.056), 0.012)
	for i in 14:
		_box(b, "trim", Vector3(-0.364 + i * 0.056, 0.246, z), Vector3(0.01, 0.006, 0.05))
	_pipe(b, "metal", [Vector3(-0.24, 0.24, z), Vector3(-0.24, 0.262, z), Vector3(-0.24, 0.27, z)], [0.027, 0.027, 0.02], 12)
	# The shroud: a plate with a round hole, its rim reaching back over the fan.
	var steps := 24
	for i in steps:
		var a0 := TAU * i / steps
		var a1 := TAU * (i + 1) / steps
		var c0 := FAN + Vector3(cos(a0), sin(a0), 0.0) * 0.198
		var c1 := FAN + Vector3(cos(a1), sin(a1), 0.0) * 0.198
		c0.z = -1.735
		c1.z = -1.735
		var back := Vector3(0, 0, 0.06)
		var edge0 := _to_frame(a0)
		var edge1 := _to_frame(a1)
		b.quad("trim", c0, c1, edge1, edge0, Vector3.BACK)
		var out := Vector3(cos((a0 + a1) * 0.5), sin((a0 + a1) * 0.5), 0.0)
		b.quad("trim", c0, c1, c1 + back, c0 + back, -out)
		b.quad("trim", c0 * Vector3(1.03, 1.03, 1), c1 * Vector3(1.03, 1.03, 1), c1 * Vector3(1.03, 1.03, 1) + back, c0 * Vector3(1.03, 1.03, 1) + back, out)
		b.quad("trim", c0 + back, c1 + back, c1 * Vector3(1.03, 1.03, 1) + back, c0 * Vector3(1.03, 1.03, 1) + back, Vector3.BACK)
		b.quad("trim", edge0, edge1, edge1 + Vector3(0, 0, -0.045), edge0 + Vector3(0, 0, -0.045), out)
	# Top and bottom hoses.
	_hose(b, "trim", [Vector3(0.3, 0.225, -1.775), Vector3(0.3, 0.235, -1.73), Vector3(0.27, 0.235, -1.67), Vector3(0.18, 0.2, -1.6), Vector3(0.09, 0.14, -1.53), Vector3(0.06, 0.12, -1.49)], 0.022, 10)
	_clamp(b, Vector3(0.3, 0.232, -1.755), Vector3.BACK, 0.025)
	_hose(b, "trim", [Vector3(-0.3, -0.22, -1.775), Vector3(-0.3, -0.22, -1.7), Vector3(-0.18, -0.16, -1.6), Vector3(-0.05, -0.02, -1.51)], 0.022, 8)


## Where a line from the fan's middle meets the shroud's square frame.
func _to_frame(a: float) -> Vector3:
	var d := Vector2(cos(a), sin(a))
	var reach := minf(0.37 / maxf(absf(d.x), 0.001), 0.212 / maxf(absf(d.y), 0.001))
	return Vector3(d.x * reach, d.y * reach, -1.735)


func _battery(b: MeshBuilder) -> void:
	var c := Vector3(-0.625, 0.165, -1.64)
	_box(b, "trim", c + Vector3(0, -0.085, 0), Vector3(0.24, 0.012, 0.3))
	_chamfer_box(b, "case", c, Vector3(0.19, 0.155, 0.26), 0.008)
	_chamfer_box(b, "trim", c + Vector3(0, 0.084, 0), Vector3(0.196, 0.022, 0.266), 0.007)
	_box(b, "label", c + Vector3(0.0975, 0.0, 0.0), Vector3(0.003, 0.07, 0.17))
	_box(b, "engine_blue", c + Vector3(0.099, 0.016, 0.0), Vector3(0.002, 0.024, 0.17))
	_tube(b, "metal", [c + Vector3(-0.11, 0.1, 0.0), c + Vector3(0.11, 0.1, 0.0)], 0.007, 6)
	for end in [-1.0, 1.0]:
		_tube(b, "metal", [c + Vector3(0.108 * end, 0.1, 0.0), c + Vector3(0.108 * end, -0.08, 0.0)], 0.004, 5)
		var post := c + Vector3(0.03, 0.095, 0.09 * end)
		_tube(b, "metal", [post, post + Vector3(0, 0.018, 0)], 0.011, 8)
		_chamfer_box(b, "red" if end > 0.0 else "trim", post + Vector3(0, 0.018, 0), Vector3(0.045, 0.02, 0.034), 0.006)
	_hose(b, "red", [c + Vector3(0.05, 0.112, 0.09), c + Vector3(0.12, 0.11, 0.13), c + Vector3(0.14, 0.02, 0.24), Vector3(-0.5, 0.08, -1.3), Vector3(-0.63, 0.13, -1.17), Vector3(-0.65, 0.15, -1.12)], 0.008, 6)
	_hose(b, "trim", [c + Vector3(0.05, 0.112, -0.09), c + Vector3(0.12, 0.1, -0.1), c + Vector3(0.13, -0.02, -0.08), Vector3(-0.53, 0.03, -1.7)], 0.008, 6)


## The driver's side: brake servo and its fluid, and the fuse box.
func _left_side(b: MeshBuilder) -> void:
	var c := Vector3(-0.44, 0.13, -0.745)
	_pipe(b, "trim", [c, c + Vector3(0, 0, -0.03), c + Vector3(0, 0, -0.045), c + Vector3(0, 0, -0.085), c + Vector3(0, 0, -0.1)], [0.1, 0.108, 0.112, 0.095, 0.05], 16)
	_pipe(b, "metal", [c + Vector3(0, 0, -0.045), c + Vector3(0, 0, -0.053)], [0.115, 0.115], 16)
	_pipe(b, "cast", [c + Vector3(0, 0, -0.095), c + Vector3(0, 0, -0.24)], [0.026, 0.024], 10)
	_chamfer_box(b, "tank", c + Vector3(0, 0.055, -0.165), Vector3(0.075, 0.06, 0.12), 0.014)
	_pipe(b, "orange", [c + Vector3(0, 0.083, -0.19), c + Vector3(0, 0.102, -0.19)], [0.026, 0.024], 12)
	for z in [-0.13, -0.2]:
		_hose(b, "metal", [c + Vector3(-0.022, 0.0, z), c + Vector3(-0.06, -0.01, z), c + Vector3(-0.1, -0.05, z + 0.03), Vector3(-0.56, 0.03, -0.77)], 0.004, 5)
	# Vacuum hose to the engine.
	_hose(b, "trim", [c + Vector3(0.07, 0.05, -0.08), c + Vector3(0.12, 0.08, -0.12), Vector3(-0.2, 0.2, -0.84), Vector3(-0.1, 0.14, -0.88)], 0.009, 6)
	var box := Vector3(-0.665, 0.13, -1.06)
	_chamfer_box(b, "trim", box, Vector3(0.14, 0.08, 0.22), 0.01)
	_chamfer_box(b, "trim", box + Vector3(0, 0.05, 0), Vector3(0.15, 0.03, 0.23), 0.01)
	for i in 4:
		_box(b, "trim", box + Vector3(0, 0.067, -0.07 + i * 0.03), Vector3(0.1, 0.005, 0.012))
	_box(b, "orange", box + Vector3(0.0, 0.0665, 0.07), Vector3(0.05, 0.004, 0.035))


## The passenger's side: coolant, washer water and the engine's computer.
func _right_side(b: MeshBuilder) -> void:
	var c := Vector3(0.665, 0.145, -1.09)
	_chamfer_box(b, "tank", c, Vector3(0.14, 0.12, 0.2), 0.026)
	_box(b, "tank", c, Vector3(0.146, 0.008, 0.206))
	_pipe(b, "trim", [c + Vector3(0, 0.058, 0.04), c + Vector3(0, 0.085, 0.04), c + Vector3(0, 0.092, 0.04)], [0.03, 0.03, 0.022], 12)
	_box(b, "label", c + Vector3(0, 0.0615, -0.045), Vector3(0.06, 0.003, 0.05))
	_hose(b, "trim", [c + Vector3(-0.06, -0.03, -0.06), c + Vector3(-0.14, -0.05, -0.08), Vector3(0.44, 0.06, -1.4), Vector3(0.42, 0.14, -1.68), Vector3(0.36, 0.2, -1.775)], 0.01, 6)
	_pipe(b, "trim", [Vector3(0.69, 0.08, -0.9), Vector3(0.69, 0.17, -0.9)], [0.022, 0.022], 8)
	_pipe(b, "engine_blue", [Vector3(0.69, 0.165, -0.9), Vector3(0.69, 0.185, -0.9), Vector3(0.69, 0.19, -0.9)], [0.034, 0.034, 0.026], 12)
	# The computer: a finned case with two big plugs.
	var box := Vector3(0.52, 0.16, -0.775)
	_chamfer_box(b, "cast", box, Vector3(0.18, 0.13, 0.04), 0.008)
	for i in 6:
		_box(b, "cast", box + Vector3(-0.065 + i * 0.026, 0.0, -0.022), Vector3(0.008, 0.11, 0.01))
	for x in [-0.045, 0.045]:
		_box(b, "trim", box + Vector3(x, -0.072, -0.005), Vector3(0.06, 0.024, 0.03))
		_loom(b, [box + Vector3(x, -0.08, -0.005), box + Vector3(x, -0.12, -0.02), Vector3(0.4 + x, 0.0, -0.8), Vector3(0.24, 0.0, -0.86)], 0.009)


## A gas strut that holds the hood up, in two parts: the tube on the body and the
## rod that slides out of it. Both are one metre long, pointing up.
func build_strut(rod: bool) -> ArrayMesh:
	var b := MeshBuilder.new()
	if rod:
		_tube(b, "metal", [Vector3.ZERO, Vector3.UP], 0.0055, 6)
	else:
		_tube(b, "trim", [Vector3.ZERO, Vector3.UP], 0.011, 8)
	return b.commit(materials)


## What shows through a bent or missing hood out on the drive: a handful of plain
## shapes in about the right places.
func build_simple() -> ArrayMesh:
	var b := MeshBuilder.new()
	_box(b, "iron", Vector3(0.0, -0.07, -1.24), Vector3(0.28, 0.27, 0.46))
	_chamfer_box(b, "case", Vector3(0.0, 0.13, -1.24), Vector3(0.36, 0.13, 0.44), 0.03)
	_chamfer_box(b, "cast", Vector3(0.0, 0.215, -1.25), Vector3(0.16, 0.05, 0.32), 0.015)
	_box(b, "case", Vector3(0.0, 0.0, -1.79), Vector3(0.82, 0.46, 0.06))
	_chamfer_box(b, "trim", Vector3(0.615, 0.16, -1.62), Vector3(0.26, 0.17, 0.28), 0.02)
	_chamfer_box(b, "case", Vector3(-0.625, 0.165, -1.64), Vector3(0.2, 0.17, 0.27), 0.01)
	_tube(b, "trim", [Vector3(-0.44, 0.13, -0.745), Vector3(-0.44, 0.13, -0.85)], 0.105, 10)
	_chamfer_box(b, "tank", Vector3(0.665, 0.145, -1.09), Vector3(0.14, 0.12, 0.2), 0.02)
	_tube(b, "trim", [Vector3(0.45, 0.2, -1.62), Vector3(0.2, 0.23, -1.6), Vector3(0.0, 0.215, -1.42)], 0.036, 6)
	return b.commit(materials, 0.2)


# --- Small parts ----------------------------------------------------------------------

func _stud(b: MeshBuilder, at: Vector3, up: Vector3, size: float) -> void:
	_tube(b, "metal", [at, at + up * size * 0.9], size, 6)


## An ignition coil with its plug and a bolt.
func _coil(b: MeshBuilder, at: Vector3, up: Vector3) -> void:
	var turn := Basis(Quaternion(Vector3.UP, up))
	_chamfer_box(b, "trim", at + up * 0.014, Vector3(0.05, 0.028, 0.034), 0.006, turn)
	_box(b, "case", at + up * 0.014 + turn * Vector3(0.0, 0.0, 0.026), Vector3(0.024, 0.02, 0.024), turn)
	_stud(b, at + up * 0.028 + turn * Vector3(-0.014, 0.0, 0.0), up, 0.006)


func _oil_cap(b: MeshBuilder, at: Vector3, material := "trim", up := Vector3.UP) -> void:
	_pipe(b, material, [at, at + up * 0.014, at + up * 0.018], [0.027, 0.027, 0.02], 12)
	_box(b, material, at + up * 0.022, Vector3(0.036, 0.01, 0.009), Basis(Quaternion(Vector3.UP, up)))


func _dipstick(b: MeshBuilder, at: Vector3) -> void:
	var side := signf(at.x)
	_hose(b, "metal", [at + Vector3(0.0, -0.14, 0.0), at, at + Vector3(0.02 * side, 0.08, 0.01), at + Vector3(0.035 * side, 0.14, 0.02)], 0.005, 5)
	_pipe(b, "yellow", [at + Vector3(0.035 * side, 0.14, 0.02), at + Vector3(0.038 * side, 0.165, 0.022)], [0.011, 0.011], 8)


func _loom(b: MeshBuilder, path: Array, radius: float) -> void:
	_hose(b, "trim", path, radius, 6)


## A band round a pipe, with the head of its screw.
func _clamp(b: MeshBuilder, at: Vector3, along: Vector3, radius: float, material := "metal") -> void:
	var half := along.normalized() * (0.007 if material == "metal" else 0.022)
	_pipe(b, material, [at - half, at + half], [radius, radius], 12)
	if material == "metal":
		var across := along.cross(Vector3.RIGHT if absf(along.x) < 0.8 else Vector3.BACK).normalized()
		if across.y < 0.0:
			across = -across
		_box(b, "metal", at + across * (radius + 0.003), Vector3(0.016, 0.01, 0.014))


## A grooved pulley facing the front.
func _pulley(b: MeshBuilder, at: Vector3, radius: float, spokes := 0) -> void:
	var w := Vector3(0, 0, 0.016)
	_pipe(b, "iron", [at + w, at + w * 0.6, at - w * 0.6, at - w], [radius, radius * 0.94, radius * 0.94, radius], 20)
	_pipe(b, "metal", [at - w, at - w * 1.25], [radius * 0.35, radius * 0.3], 10)
	for i in spokes:
		var a := TAU * i / spokes
		_pipe(b, "trim", [at - w + Vector3(cos(a), sin(a), 0.0) * radius * 0.66, at - w * 1.05 + Vector3(cos(a), sin(a), 0.0) * radius * 0.66], [radius * 0.17, radius * 0.17], 8)


## A belt pulled tight round wheels given as [middle, radius].
func _belt(b: MeshBuilder, wheels: Array, z: float, width: float) -> void:
	var points := PackedVector2Array()
	for w in wheels:
		for i in 24:
			points.append(w[0] + Vector2.from_angle(TAU * i / 24.0) * w[1])
	var loop := Geometry2D.convex_hull(points)
	var middle := Vector2.ZERO
	for p in loop:
		middle += p / loop.size()
	for i in loop.size() - 1:
		var p := loop[i]
		var q := loop[i + 1]
		var out := (q - p).orthogonal().normalized()
		if out.dot((p + q) * 0.5 - middle) < 0.0:
			out = -out
		var n := Vector3(out.x, out.y, 0.0)
		var front := Vector3(0, 0, z - width * 0.5)
		var back := Vector3(0, 0, z + width * 0.5)
		var a := Vector3(p.x, p.y, 0.0)
		var c := Vector3(q.x, q.y, 0.0)
		b.quad("trim", a + n * 0.004 + front, c + n * 0.004 + front, c + n * 0.004 + back, a + n * 0.004 + back, n)
		b.quad("trim", a + front, c + front, c + back, a + back, -n)
		b.quad("trim", a + front, c + front, c + n * 0.004 + front, a + n * 0.004 + front, Vector3.FORWARD)
		b.quad("trim", a + back, c + back, c + n * 0.004 + back, a + n * 0.004 + back, Vector3.BACK)


## A ribbed rubber duct.
func _bellows(b: MeshBuilder, material: String, path: Array, radius: float) -> void:
	var smooth := _smooth(path, 7)
	var radii := []
	for i in smooth.size():
		radii.append(radius * (1.0 if i < 4 or i > smooth.size() - 5 else (1.08 if i % 2 == 0 else 0.9)))
	_pipe(b, material, smooth, radii, 12)


