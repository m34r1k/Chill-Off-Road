extends "res://tools/car_shape.gd"
## The inside of a car: lining, dashboard, console, seats, and everything that
## can be swapped in the Tuning tab. Anything that moves is built round the point
## it turns on; where that goes is in scripts/cabin_layout.gd.

const FLOOR := -0.272
const WALL := 0.80             ## Half-width between the door linings.
const THICK := 0.035           ## Of the lining above the belt line.
const CEILING := 0.962
const FRONT := -0.725
var _rear: float: ## Where the cabin ends.
	get: return rear_glass_z - (0.025 if bed == Vector2.ZERO else 0.03)


# --- Lining ------------------------------------------------------------------------

## The lining of the cabin, and the part of it on the driver's door: {"lining", "door"}.
func build_lining() -> Dictionary:
	var b := MeshBuilder.new()
	# Floor with a tunnel down the middle, and the toe boards.
	# In a wagon the floor goes on between the rear wheel arches, and no further out, or it
	# would show in the wheel wells. The same goes for the tailgate.
	var wide := _rear if bed != Vector2.ZERO else 0.8
	b.quad("carpet", Vector3(-WALL, FLOOR, FRONT), Vector3(WALL, FLOOR, FRONT), Vector3(WALL, FLOOR, wide), Vector3(-WALL, FLOOR, wide), Vector3.UP)
	if wide < _rear:
		b.quad("carpet", Vector3(-0.535, FLOOR, wide), Vector3(0.535, FLOOR, wide), Vector3(0.535, FLOOR, _rear), Vector3(-0.535, FLOOR, _rear), Vector3.UP)
	var tunnel := []
	for z in [FRONT, minf(0.8, _rear)]:
		tunnel.append([Vector3(-0.15, FLOOR, z), Vector3(-0.1, -0.13, z), Vector3(0.1, -0.13, z), Vector3(0.15, FLOOR, z)])
	_loft(b, "carpet", tunnel)
	b.quad("carpet", Vector3(-WALL, 0.0, FRONT), Vector3(WALL, 0.0, FRONT), Vector3(WALL, FLOOR, -0.5), Vector3(-WALL, FLOOR, -0.5), Vector3(0.0, 0.5, 1.0))
	b.quad("plastic", Vector3(-WALL, 0.0, FRONT), Vector3(WALL, 0.0, FRONT), Vector3(WALL, CABIN_BASE, FRONT + 0.06), Vector3(-WALL, CABIN_BASE, FRONT + 0.06), Vector3.BACK)
	# Rear wheel arches, and the tailgate.
	for side in [1.0, -1.0] if bed == Vector2.ZERO else []:
		# Only what's seen from the cabin: the other sides would cover the wheel wells.
		var arch := []
		for z in [0.8, 0.9, _rear]:
			var h := 0.085 if z > 0.85 else -0.1
			arch.append([Vector3(0.84 * side, FLOOR, z), Vector3(0.84 * side, h, z), Vector3(0.58 * side, h, z), Vector3(0.535 * side, h - 0.04, z), Vector3(0.535 * side, FLOOR, z)])
		for i in 2:
			for k in range(1, 4):
				b.quad("carpet", arch[i][k], arch[i][k + 1], arch[i + 1][k + 1], arch[i + 1][k], Vector3(-side, 1.0 if k < 3 else 0.0, 0.0))
		b.fan("carpet", arch[0], Vector3.FORWARD)
	var sill := 0.08 if wide < _rear else FLOOR
	b.quad("plastic", Vector3(-WALL, sill, _rear), Vector3(WALL, sill, _rear), Vector3(WALL, CABIN_BASE, _rear), Vector3(-WALL, CABIN_BASE, _rear), Vector3.FORWARD)
	if wide < _rear:
		b.quad("plastic", Vector3(-0.55, FLOOR, _rear), Vector3(0.55, FLOOR, _rear), Vector3(0.55, sill, _rear), Vector3(-0.55, sill, _rear), Vector3.FORWARD)
	_chamfer_box(b, "plastic", Vector3(0.0, 0.1, _rear - 0.012), Vector3(1.1, 0.38, 0.03), 0.012)
	for side in [1.0, -1.0]:
		# Walls up to the windows, and a ledge where the cabin narrows.
		b.quad("plastic", Vector3(WALL * side, FLOOR, FRONT), Vector3(WALL * side, FLOOR, _rear), Vector3(WALL * side, CABIN_BASE - 0.005, _rear), Vector3(WALL * side, CABIN_BASE - 0.005, FRONT), Vector3(-side, 0.0, 0.0))
		var inner := absf(_side_point(0.0, CABIN_BASE, side, -THICK).x)
		b.quad("plastic", Vector3(WALL * side, CABIN_BASE - 0.005, FRONT), Vector3(WALL * side, CABIN_BASE - 0.005, _rear), Vector3(inner * side, CABIN_BASE, _rear), Vector3(inner * side, CABIN_BASE, FRONT), Vector3(-side * 0.3, 1.0, 0.0))
		_cabin_side(b, "liner", side, -THICK, -1.0, THICK)
		# Belts on the middle pillars.
		_belt_strap(b, side)
	# Round the windshield and rear window.
	for pane in [[_windshield_quad(), _windshield_hole(), Vector3(0.0, 0.6, -0.8)], [_rear_window_quad(), _rear_window_hole(), Vector3(0.0, 0.3, 1.0)]]:
		var outer := _lift(pane[0], pane[2], -THICK)
		var hole := _lift(pane[1], pane[2], -THICK)
		_frame(b, "liner", outer, hole, -pane[2])
		_reveal(b, "liner", hole, pane[1])
	b.quad("liner", Vector3(-ROOF_W, CEILING, ROOF_FRONT_Z - 0.03), Vector3(ROOF_W, CEILING, ROOF_FRONT_Z - 0.03), Vector3(ROOF_W, CEILING, roof_rear_z + 0.03), Vector3(-ROOF_W, CEILING, roof_rear_z + 0.03), Vector3.DOWN)
	_overhead(b)
	var door := b.take(_door_planes())
	_door_card(b, 1.0)
	_door_card(door, -1.0)
	if _rear > 1.0:
		for side in [1.0, -1.0]:
			_rear_card(b, side)
	_door_edges(b, door)
	return {"lining": b.commit(materials, 0.3), "door": door.commit(materials, 0.3)}


## The thickness of the door, and of the hole it leaves, all the way round.
func _door_edges(body: MeshBuilder, door: MeshBuilder) -> void:
	var loop := []      # [outer, inner], from the bottom of the hinge side, up and over.
	var upright := [[Layout.DOOR_BOTTOM, 0.875], [0.15, 0.885], [0.35, 0.865],
			[CABIN_BASE - 0.005, absf(_side_point(0.0, CABIN_BASE, -1.0, 0.0).x) + 0.002]]
	for p in upright:
		loop.append([Vector3(-p[1], p[0], Layout.DOOR_FRONT), Vector3(-WALL, p[0], Layout.DOOR_FRONT)])
	for p in [[_door_front(CABIN_BASE), CABIN_BASE], [_door_front(Layout.DOOR_TOP), Layout.DOOR_TOP], [Layout.DOOR_BACK, Layout.DOOR_TOP], [Layout.DOOR_BACK, CABIN_BASE]]:
		loop.append([_side_point(p[0], p[1], -1.0, 0.0), _side_point(p[0], p[1], -1.0, -THICK)])
	upright.reverse()
	for p in upright:
		loop.append([Vector3(-p[1], p[0], Layout.DOOR_BACK), Vector3(-WALL, p[0], Layout.DOOR_BACK)])
	var middle := Vector3(-0.8, 0.3, -0.05)
	for i in loop.size():
		var a: Array = loop[i]
		var c: Array = loop[(i + 1) % loop.size()]
		var into: Vector3 = middle - (a[0] + c[0]) * 0.5
		into.x = 0.0
		var material := "roof" if minf(a[0].y, c[0].y) > 0.36 else "paint"
		body.quad(material, a[0], c[0], c[1], a[1], into)
		door.quad(material, a[0], c[0], c[1], a[1], -into)
	# Hinges, the catch, and a sill plate to step over.
	for y in [-0.08, 0.2]:
		_box(body, "metal", Vector3(-0.845, y, Layout.DOOR_FRONT + 0.008), Vector3(0.03, 0.05, 0.016))
	_box(body, "metal", Vector3(-0.84, 0.12, Layout.DOOR_BACK - 0.008), Vector3(0.025, 0.04, 0.016))
	_box(body, "plate", Vector3(-0.838, Layout.DOOR_BOTTOM + 0.002, -0.05), Vector3(0.05, 0.006, 0.8))


## Everything on the inside of a front door.
func _door_card(b: MeshBuilder, side: float) -> void:
	_chamfer_box(b, "plastic", Vector3(0.79 * side, 0.07, -0.05), Vector3(0.05, 0.55, 1.02), 0.014)
	_chamfer_box(b, "seat", Vector3(0.768 * side, 0.215, -0.05), Vector3(0.03, 0.12, 0.92), 0.01)
	_box(b, "inlay", Vector3(0.765 * side, 0.305, -0.05), Vector3(0.018, 0.03, 0.96))
	_chamfer_box(b, "seat_side", Vector3(0.735 * side, 0.105, 0.1), Vector3(0.085, 0.05, 0.44), 0.014)
	_chamfer_box(b, "plastic", Vector3(0.745 * side, -0.14, 0.12), Vector3(0.06, 0.11, 0.5), 0.014)
	# Pull handle, window switches and the speaker.
	_tube(b, "metal", [Vector3(0.752 * side, 0.235, -0.36), Vector3(0.732 * side, 0.235, -0.345), Vector3(0.732 * side, 0.235, -0.24), Vector3(0.752 * side, 0.235, -0.225)], 0.007)
	for z in [-0.06, -0.025]:
		_box(b, "trim", Vector3(0.735 * side, 0.133, z), Vector3(0.03, 0.008, 0.022))
	_disc(b, "trim", Vector3(0.764 * side, -0.07, -0.4), Vector3(-side, 0.0, 0.0), 0.078, 0.008, 14)
	_disc(b, "case", Vector3(0.757 * side, -0.07, -0.4), Vector3(-side, 0.0, 0.0), 0.062, 0.004, 14)
	_disc(b, "metal", Vector3(0.752 * side, -0.07, -0.4), Vector3(-side, 0.0, 0.0), 0.02, 0.004, 10)


func _rear_card(b: MeshBuilder, side: float) -> void:
	var low := 0.07 if bed == Vector2.ZERO else 0.01 # over the wheel
	_chamfer_box(b, "plastic", Vector3(0.79 * side, (0.35 + low) * 0.5, 0.92), Vector3(0.05, 0.35 - low, 0.76), 0.014)
	_chamfer_box(b, "seat", Vector3(0.768 * side, 0.215, 0.92), Vector3(0.03, 0.12, 0.68), 0.01)
	_box(b, "inlay", Vector3(0.765 * side, 0.305, 0.92), Vector3(0.018, 0.03, 0.72))
	_chamfer_box(b, "seat_side", Vector3(0.74 * side, 0.125, 0.96), Vector3(0.075, 0.045, 0.32), 0.014)
	if bed == Vector2.ZERO:
		_chamfer_box(b, "plastic", Vector3(0.79 * side, 0.24, 1.58), Vector3(0.05, 0.24, 0.48), 0.014)
	else:
		# The door's shelf, as low as on the front ones: there's no wheel in the way.
		_chamfer_box(b, "plastic", Vector3(0.79 * side, -0.07, 0.92), Vector3(0.05, 0.27, 0.76), 0.014)
		_chamfer_box(b, "plastic", Vector3(0.745 * side, -0.14, 0.86), Vector3(0.06, 0.11, 0.42), 0.014)


func _belt_strap(b: MeshBuilder, side: float) -> void:
	var z := 0.53
	var top := _side_point(z, 0.84, side, -THICK - 0.008)
	var low := Vector3(0.765 * side, -0.1, z + 0.02)
	var bend := _side_point(z, 0.42, side, -THICK - 0.008)
	for pair in [[top, bend], [bend, low]]:
		var along := Vector3(0.0, 0.0, 0.021)
		b.quad("trim", pair[0] - along, pair[0] + along, pair[1] + along, pair[1] - along, Vector3(-side, 0.0, 0.0))
	_chamfer_box(b, "plastic", top, Vector3(0.016, 0.05, 0.055), 0.006)
	_chamfer_box(b, "plastic", low + Vector3(0.0, -0.06, 0.0), Vector3(0.03, 0.14, 0.06), 0.008)


## Mirror, visors, lamp and handles, up by the ceiling.
func _overhead(b: MeshBuilder) -> void:
	var turn := Basis(Vector3.RIGHT, -0.12)
	_chamfer_box(b, "plastic", Vector3(0.0, 0.875, -0.215), Vector3(0.23, 0.066, 0.026), 0.01, turn)
	var face := Vector3(0.0, 0.875, -0.215) + turn * Vector3(0.0, 0.0, 0.0136)
	b.quad("mirror", face + turn * Vector3(-0.104, -0.025, 0), face + turn * Vector3(0.104, -0.025, 0), face + turn * Vector3(0.104, 0.025, 0), face + turn * Vector3(-0.104, 0.025, 0), Vector3.BACK)
	_tube(b, "plastic", [Vector3(0.0, 0.89, -0.225), Vector3(0.0, 0.935, -0.235)], 0.008)
	for side in [1.0, -1.0]:
		_chamfer_box(b, "liner", Vector3(0.35 * side, 0.94, -0.105), Vector3(0.36, 0.018, 0.13), 0.007, Basis(Vector3.RIGHT, 0.1))
	_chamfer_box(b, "plastic", Vector3(0.0, CEILING - 0.008, 0.16), Vector3(0.17, 0.022, 0.1), 0.008)
	for x in [-0.04, 0.04]:
		_box(b, "cabin_lamp", Vector3(x, CEILING - 0.02, 0.16), Vector3(0.055, 0.004, 0.06))
	var handles := [[1.0, 0.1]]
	if _rear > 1.0:
		handles.append_array([[1.0, 0.95], [-1.0, 0.95]])
		_chamfer_box(b, "plastic", Vector3(0.0, CEILING - 0.008, 1.05), Vector3(0.12, 0.02, 0.07), 0.008)
		_box(b, "cabin_lamp", Vector3(0.0, CEILING - 0.019, 1.05), Vector3(0.08, 0.004, 0.045))
	for spot in handles:
		var at := func(z: float, drop: float) -> Vector3: return Vector3((0.655 - drop * 0.2) * spot[0], CEILING - 0.012 - drop, spot[1] + z)
		_tube(b, "plastic", [at.call(-0.11, 0.0), at.call(-0.085, 0.035), at.call(0.085, 0.035), at.call(0.11, 0.0)], 0.0085)


# --- Dashboard and console -------------------------------------------------------------

func build_dash() -> ArrayMesh:
	var b := MeshBuilder.new()
	# A soft top over a face that leans away, and a shelf below.
	var outline := [Vector2(-0.69, 0.375), Vector2(-0.46, 0.405), Vector2(-0.35, 0.402), Vector2(-0.305, 0.372), Vector2(-0.318, 0.335), Vector2(-0.325, 0.2), Vector2(-0.345, 0.125), Vector2(-0.42, 0.07), Vector2(-0.70, 0.05)]
	var rings := []
	for x in [-0.785, -0.4, 0.0, 0.4, 0.785]:
		rings.append(outline.map(func(p: Vector2) -> Vector3: return Vector3(x, p.y, p.x)))
	_loft(b, "plastic", rings)
	# Trim strips, and the glovebox under the passenger's.
	_chamfer_box(b, "inlay", Vector3(0.455, 0.285, -0.317), Vector3(0.58, 0.062, 0.022), 0.006)
	_chamfer_box(b, "inlay", Vector3(-0.665, 0.285, -0.317), Vector3(0.19, 0.062, 0.022), 0.006)
	_chamfer_box(b, "plastic", Vector3(0.44, 0.175, -0.327), Vector3(0.46, 0.115, 0.03), 0.012, Basis(Vector3.RIGHT, 0.12))
	_box(b, "metal", Vector3(0.44, 0.215, -0.307), Vector3(0.07, 0.014, 0.012))
	# A rail to hang on to.
	_hose(b, "leather", [Vector3(0.27, 0.338, -0.31), Vector3(0.285, 0.345, -0.27), Vector3(0.34, 0.345, -0.258), Vector3(0.57, 0.345, -0.258), Vector3(0.625, 0.345, -0.27), Vector3(0.64, 0.338, -0.31)], 0.0115)
	for x in [-0.665, 0.69]:
		_vent(b, Vector3(x, 0.352, -0.307), Vector2(0.13, 0.036))
	# The middle: vents, screen, a row of knobs.
	_chamfer_box(b, "plastic", Vector3(0.0, 0.265, -0.322), Vector3(0.3, 0.25, 0.06), 0.014, Basis(Vector3.RIGHT, -Layout.SCREEN_TILT))
	var lean := Basis(Vector3.RIGHT, -Layout.SCREEN_TILT)
	_chamfer_box(b, "trim", Layout.SCREEN_AT - lean * Vector3(0.0, 0.0, 0.008), Vector3(0.235, 0.1, 0.014), 0.005, lean)
	_panel(b, "screen", Layout.SCREEN_AT + lean * Vector3(0.0, 0.0, 0.0002), lean, Vector2(0.216, 0.082))
	for x in [-0.085, 0.085]:
		_vent(b, Layout.SCREEN_AT + lean * Vector3(x, 0.082, -0.012), Vector2(0.11, 0.034), lean)
	for x in [-0.088, 0.0, 0.088]:
		var at: Vector3 = Layout.SCREEN_AT + lean * Vector3(x, -0.1, -0.006)
		_disc(b, "metal", at, lean * Vector3.BACK, 0.0235, 0.006, 14)
		_disc(b, "trim", at + lean * Vector3(0.0, 0.0, 0.012), lean * Vector3.BACK, 0.019, 0.024, 12)
		_box(b, "glow", at + lean * Vector3(0.0, 0.011, 0.0245), Vector3(0.003, 0.012, 0.001), lean)
	for i in 5:
		_box(b, "trim", Layout.SCREEN_AT + lean * Vector3((i - 2) * 0.046, -0.063, -0.003), Vector3(0.038, 0.014, 0.008), lean)
	_cluster(b)
	# Steering column with its two stalks.
	var tilt := Basis(Vector3.RIGHT, -Layout.WHEEL_TILT)
	var axis := tilt * Vector3.BACK
	_pipe(b, "plastic", [Layout.WHEEL_AT - axis * 0.2, Layout.WHEEL_AT - axis * 0.13, Layout.WHEEL_AT - axis * 0.045, Layout.WHEEL_AT - axis * 0.03], [0.05, 0.046, 0.036, 0.028], 10)
	for side in [1.0, -1.0]:
		var root: Vector3 = Layout.WHEEL_AT - axis * 0.065
		_tube(b, "trim", [root + tilt * Vector3(0.03 * side, 0.0, 0.0), root + tilt * Vector3(0.1 * side, 0.016, 0.0), root + tilt * Vector3(0.135 * side, 0.022, 0.004)], 0.0065)
	# Fuse box, hood release and the brackets for the pedals.
	_chamfer_box(b, "trim", Vector3(-0.37, 0.05, -0.6), Vector3(0.34, 0.06, 0.1), 0.01)
	return b.commit(materials, 0.24)


## The hood over the dials, their faces, and the marks on them.
func _cluster(b: MeshBuilder) -> void:
	var tilt := Basis(Vector3.RIGHT, -Layout.DIALS_TILT)
	var at: Vector3 = Layout.DIALS_AT
	_chamfer_box(b, "plastic", at - tilt * Vector3(0.0, 0.0, 0.05), Vector3(0.29, 0.138, 0.085), 0.016, tilt)
	# A visor round the top and sides keeps the sun off.
	var visor := [Vector2(-0.14, -0.05), Vector2(-0.14, 0.05), Vector2(-0.118, 0.068), Vector2(0.118, 0.068), Vector2(0.14, 0.05), Vector2(0.14, -0.05)]
	for i in visor.size() - 1:
		var p: Vector2 = visor[i]
		var q: Vector2 = visor[i + 1]
		var n := Vector2(-(q.y - p.y), q.x - p.x).normalized() * 0.008
		var ring := []
		for z in [-0.012, 0.045]:
			ring.append([at + tilt * Vector3(p.x, p.y, z), at + tilt * Vector3(q.x, q.y, z), at + tilt * Vector3(q.x + n.x, q.y + n.y, z), at + tilt * Vector3(p.x + n.x, p.y + n.y, z)])
		_loft(b, "plastic", ring)
	_panel(b, "gauge", at - tilt * Vector3(0.0, 0.0, 0.006), tilt, Vector2(0.268, 0.122))
	for dial in 2:
		var middle := at + tilt * Vector3(Layout.DIAL_APART * (1.0 if dial == 1 else -1.0), 0.0, 0.0)
		# Only a ring: a whole disc behind the face would poke through it after a crash.
		for i in 28:
			var corners := []
			for p in [[i, 0.053], [i, 0.057], [i + 1, 0.057], [i + 1, 0.053]]:
				var turn: float = p[0] * TAU / 28.0
				corners.append(middle + tilt * Vector3(sin(turn) * p[1], cos(turn) * p[1], -0.0008))
			b.quad("metal", corners[0], corners[1], corners[2], corners[3], tilt * Vector3.BACK)
		_disc(b, "gauge", middle - tilt * Vector3(0.0, 0.0, 0.002), tilt * Vector3.BACK, 0.0535, 0.0025, 28)
		for i in 17:
			var a := lerpf(Layout.DIAL_FROM, Layout.DIAL_TO, i / 16.0)
			var big := i % 2 == 0
			var size := Vector3(0.0018 if big else 0.001, 0.0085 if big else 0.005, 0.0004)
			_box(b, "glow", middle + tilt * (Basis(Vector3.BACK, a) * Vector3(0.0, 0.0495 - size.y * 0.5, 0.0)), size, tilt * Basis(Vector3.BACK, a))


func _vent(b: MeshBuilder, at: Vector3, size: Vector2, turn := Basis.IDENTITY) -> void:
	_chamfer_box(b, "metal", at, Vector3(size.x + 0.01, size.y + 0.01, 0.01), 0.004, turn)
	_box(b, "gauge", at + turn * Vector3(0.0, 0.0, 0.0045), Vector3(size.x, size.y, 0.003), turn)
	for i in 3:
		_box(b, "trim", at + turn * Vector3(0.0, (i - 1) * size.y * 0.3, 0.008), Vector3(size.x, 0.004, 0.008), turn * Basis(Vector3.RIGHT, 0.5))
	_box(b, "trim", at + turn * Vector3(0.0, 0.0, 0.011), Vector3(0.005, size.y, 0.008), turn)


## Between the seats: shifter, cup holders, handbrake and armrest.
func build_console(manual: bool) -> ArrayMesh:
	var b := MeshBuilder.new()
	var rings := []
	for p in [[-0.33, 0.14, 0.11], [-0.24, 0.05, 0.12], [-0.17, 0.012, 0.125], [0.2, 0.022, 0.125], [0.36, 0.022, 0.12]]:
		rings.append([Vector3(p[2], FLOOR, p[0]), Vector3(p[2], p[1] - 0.02, p[0]), Vector3(p[2] - 0.016, p[1], p[0]), Vector3(-p[2] + 0.016, p[1], p[0]), Vector3(-p[2], p[1] - 0.02, p[0]), Vector3(-p[2], FLOOR, p[0])])
	_loft(b, "plastic", rings)
	_chamfer_box(b, "plastic", Vector3(0.0, -0.1, 0.45), Vector3(0.235, 0.3, 0.2), 0.012)
	_chamfer_box(b, "seat", Vector3(0.0, 0.072, 0.44), Vector3(0.225, 0.05, 0.25), 0.018)
	# The plate the levers come out of.
	_chamfer_box(b, "inlay", Vector3(0.0, 0.0165, -0.065), Vector3(0.216, 0.008, 0.175), 0.003)
	var plate := Vector3(Layout.LEVER_AT.x, 0.0212, Layout.LEVER_AT.z)
	if manual:
		# A leather boot round the lever.
		var boot := []
		for r in [[0.021, 0.05], [0.032, 0.046], [0.038, 0.034], [0.056, 0.028], [0.06, 0.017], [0.082, 0.0105]]:
			var ring := []
			for k in 10:
				var a := TAU * (k + 0.5) / 10.0
				ring.append(Vector3(plate.x + cos(a) * r[1], r[0], plate.z + sin(a) * r[1]))
			boot.append(ring)
		_loft(b, "leather", boot)
		_disc(b, "metal", plate, Vector3.UP, 0.055, 0.003, 18)
	else:
		_chamfer_box(b, "gauge", plate, Vector3(0.062, 0.004, 0.13), 0.0018)
		_box(b, "trim", plate + Vector3(-0.011, 0.0024, 0.0), Vector3(0.014, 0.001, 0.112))
	_chamfer_box(b, "gauge", Vector3(Layout.LOW_LEVER_AT.x, 0.0212, Layout.LOW_LEVER_AT.z), Vector3(0.03, 0.004, 0.085), 0.0018)
	# Two cup holders and a tray.
	for x in [-0.05, 0.05]:
		var at := Vector3(x, 0.0215, Layout.CUP_AT.z)
		if x < 0.0:
			at.z -= 0.075
		_disc(b, "metal", at, Vector3.UP, 0.041, 0.005, 16)
		_disc(b, "gauge", at + Vector3.UP * 0.001, Vector3.UP, 0.036, 0.005, 16)
	_chamfer_box(b, "gauge", Vector3(Layout.HANDBRAKE_AT.x, 0.0225, 0.23), Vector3(0.045, 0.004, 0.2), 0.0018)
	return b.commit(materials, 0.2)


# --- Seats -----------------------------------------------------------------------------

## Both front seats and the bench behind them.
func build_seats(kind: String) -> ArrayMesh:
	var b := MeshBuilder.new()
	for side in [1.0, -1.0]:
		var seat := MeshBuilder.new()
		_front_seat(seat, kind)
		seat.shift(Vector3(Layout.SEAT_X * side, 0.0, 0.0))
		b.add(seat)
	if _rear > 1.0:
		_bench(b, kind)
	return b.commit(materials, 0.26)


func _front_seat(b: MeshBuilder, kind: String) -> void:
	# Rails and base.
	for x in [-0.16, 0.16]:
		_box(b, "metal", Vector3(x, FLOOR + 0.015, 0.25), Vector3(0.03, 0.03, 0.46))
	_chamfer_box(b, "plastic", Vector3(0.0, -0.17, 0.26), Vector3(0.4, 0.15, 0.42), 0.02)
	var lean := Basis(Vector3.RIGHT, 0.2)
	var flat := Basis(Vector3.RIGHT, 0.07)
	var back := Vector3(0.0, 0.03, 0.44)         # Where the backrest starts.
	var on := func(x: float, y: float, z: float) -> Vector3: return back + lean * Vector3(x, y, z)
	match kind:
		"sport":
			_chamfer_box(b, "seat_side", Vector3(0.0, -0.06, 0.24), Vector3(0.45, 0.11, 0.5), 0.028, flat)
			_pleats(b, "seat", Vector3(0.0, 0.0, 0.22), flat, Vector2(0.27, 0.42), 5, 0.02)
			for x in [-0.19, 0.19]:
				_chamfer_box(b, "seat_side", Vector3(x, 0.005, 0.23), Vector3(0.085, 0.1, 0.5), 0.03, flat * Basis(Vector3.BACK, -signf(x) * 0.25))
				_chamfer_box(b, "seat_side", on.call(x, 0.24, -0.035), Vector3(0.08, 0.44, 0.16), 0.03, lean * Basis(Vector3.UP, signf(x) * 0.3))
				_chamfer_box(b, "seat_side", on.call(x * 0.92, 0.5, -0.005), Vector3(0.1, 0.16, 0.1), 0.03, lean * Basis(Vector3.BACK, signf(x) * 0.35))
			# One tall shell with the headrest built in, and slots for a harness.
			_chamfer_box(b, "trim", on.call(0.0, 0.3, 0.06), Vector3(0.4, 0.64, 0.045), 0.02, lean)
			_chamfer_box(b, "seat_side", on.call(0.0, 0.3, 0.025), Vector3(0.34, 0.62, 0.07), 0.03, lean)
			_pleats(b, "seat", on.call(0.0, 0.25, -0.02), lean * Basis(Vector3.RIGHT, PI * 0.5), Vector2(0.24, 0.42), 6, 0.018)
			_chamfer_box(b, "seat_side", on.call(0.0, 0.645, 0.02), Vector3(0.25, 0.16, 0.085), 0.03, lean)
			for x in [-0.07, 0.07]:
				_chamfer_box(b, "metal", on.call(x, 0.515, -0.011), Vector3(0.062, 0.03, 0.012), 0.005, lean)
				_box(b, "gauge", on.call(x, 0.515, -0.0165), Vector3(0.046, 0.014, 0.003), lean)
		"captain":
			_chamfer_box(b, "seat", Vector3(0.0, -0.045, 0.25), Vector3(0.47, 0.13, 0.5), 0.042, flat)
			_pleats(b, "seat", Vector3(0.0, 0.025, 0.24), flat, Vector2(0.36, 0.42), 3, 0.034)
			_chamfer_box(b, "seat", on.call(0.0, 0.28, 0.025), Vector3(0.46, 0.6, 0.12), 0.045, lean)
			_pleats(b, "seat", on.call(0.0, 0.28, -0.04), lean * Basis(Vector3.RIGHT, PI * 0.5), Vector2(0.34, 0.46), 4, 0.034)
			_chamfer_box(b, "seat", on.call(0.0, 0.665, 0.01), Vector3(0.3, 0.14, 0.1), 0.04, lean)
			for x in [-0.245, 0.245]:
				_chamfer_box(b, "seat_side", Vector3(x, 0.165, 0.32), Vector3(0.06, 0.05, 0.32), 0.02)
				_tube(b, "trim", [Vector3(x, 0.15, 0.46), Vector3(x, 0.17, 0.5)], 0.016)
			for x in [-0.05, 0.05]:
				_tube(b, "metal", [on.call(x, 0.56, 0.025), on.call(x, 0.62, 0.025)], 0.007)
		_:
			_chamfer_box(b, "seat_side", Vector3(0.0, -0.055, 0.25), Vector3(0.45, 0.115, 0.48), 0.03, flat)
			_pleats(b, "seat", Vector3(0.0, 0.004, 0.24), flat, Vector2(0.3, 0.42), 4, 0.016)
			for x in [-0.19, 0.19]:
				_chamfer_box(b, "seat_side", Vector3(x, -0.005, 0.25), Vector3(0.07, 0.07, 0.46), 0.024, flat)
				_chamfer_box(b, "seat_side", on.call(x, 0.26, -0.018), Vector3(0.075, 0.46, 0.11), 0.028, lean)
			_chamfer_box(b, "seat_side", on.call(0.0, 0.27, 0.03), Vector3(0.43, 0.56, 0.1), 0.034, lean)
			_pleats(b, "seat", on.call(0.0, 0.27, -0.024), lean * Basis(Vector3.RIGHT, PI * 0.5), Vector2(0.28, 0.46), 5, 0.016)
			_chamfer_box(b, "seat", on.call(0.0, 0.655, 0.015), Vector3(0.25, 0.13, 0.085), 0.03, lean)
			for x in [-0.05, 0.05]:
				_tube(b, "metal", [on.call(x, 0.54, 0.025), on.call(x, 0.61, 0.025)], 0.007)
	# The knob that tips the back, and the buckle.
	_disc(b, "trim", Vector3(-0.238 if kind != "captain" else -0.243, -0.05, 0.43), Vector3.LEFT, 0.035, 0.02, 12)


## A cushion made of rolls side by side, lying in the plane of `turn` with its top along +y.
func _pleats(b: MeshBuilder, material: String, at: Vector3, turn: Basis, size: Vector2, count: int, height: float) -> void:
	var step := size.y / count
	for i in count:
		var z := (i - (count - 1) * 0.5) * step
		_chamfer_box(b, material, at + turn * Vector3(0.0, 0.0, z), Vector3(size.x, height, step * 0.985), minf(height * 0.42, step * 0.3), turn)


func _bench(b: MeshBuilder, kind: String) -> void:
	var lean := Basis(Vector3.RIGHT, 0.2)
	var flat := Basis(Vector3.RIGHT, 0.07)
	var thick := 0.03 if kind == "captain" else 0.016
	_chamfer_box(b, "plastic", Vector3(0.0, -0.19, 1.04), Vector3(1.0, 0.13, 0.4), 0.02)
	_chamfer_box(b, "seat_side", Vector3(0.0, -0.06, 1.02), Vector3(1.05, 0.12, 0.46), 0.03, flat)
	_chamfer_box(b, "seat_side", Vector3(0.0, 0.25, 1.29), Vector3(1.05, 0.52, 0.1), 0.034, lean)
	_chamfer_box(b, "plastic", Vector3(0.0, 0.25, 1.29) + lean * Vector3(0.0, 0.0, 0.055), Vector3(1.03, 0.5, 0.02), 0.008, lean)
	for x in [-0.345, 0.0, 0.345]:
		_pleats(b, "seat", Vector3(x, 0.002, 1.01), flat, Vector2(0.31 if x != 0.0 else 0.28, 0.4), 4, thick)
		_pleats(b, "seat", Vector3(x, 0.25, 1.29) + lean * Vector3(0.0, 0.0, -0.052), lean * Basis(Vector3.RIGHT, PI * 0.5), Vector2(0.31 if x != 0.0 else 0.28, 0.42), 5, thick)
		_chamfer_box(b, "seat", Vector3(x, 0.25, 1.29) + lean * Vector3(0.0, 0.325, 0.0), Vector3(0.24 if x != 0.0 else 0.18, 0.11, 0.07), 0.026, lean)
		for dx in [-0.04, 0.04]:
			_tube(b, "metal", [Vector3(x + dx, 0.25, 1.29) + lean * Vector3(0.0, 0.25, 0.0), Vector3(x + dx, 0.25, 1.29) + lean * Vector3(0.0, 0.3, 0.0)], 0.006)


# --- Steering wheels ---------------------------------------------------------------------

## Built flat: the rim in the xy plane, +z towards the driver.
func build_wheel(kind: String) -> ArrayMesh:
	var b := MeshBuilder.new()
	match kind:
		"sport":
			# Flat at the bottom, fat where the hands go, with a mark at the top.
			_rim(b, 0.178, 0.0165, func(a: float) -> String: return "needle" if absf(a) < 0.085 else ("seat" if absf(absf(a) - 1.45) < 0.52 else "leather"), 0.0, -0.118)
			for spoke in [[1.72, 0.03], [-1.72, 0.03]]:
				_spoke(b, "metal", spoke[0], 0.05, 0.166, 0.034, 0.024, 0.009)
			for x in [-0.03, 0.03]:
				_spoke(b, "metal", PI - x * 6.0, 0.045, 0.118, 0.016, 0.014, 0.008)
			_hub(b, 0.052, "plastic", 0.022)
			for side in [1.0, -1.0]:
				for y in [0.012, -0.012]:
					_box(b, "glow", Vector3(0.083 * side, y * 0.6 - 0.012, 0.0055), Vector3(0.016, 0.006, 0.002))
		"classic":
			# A thin wooden rim on three drilled spokes.
			_rim(b, 0.186, 0.0115, func(_a: float) -> String: return "wood", 0.0)
			for a in [PI * 0.5, -PI * 0.5, PI]:
				_spoke(b, "metal", a, 0.03, 0.18, 0.036, 0.022, 0.004)
				for r in [[0.075, 0.0105], [0.108, 0.009], [0.137, 0.0075]]:
					var at: Vector3 = Basis(Vector3.BACK, a) * Vector3(0.0, r[0], 0.0024)
					_disc(b, "gauge", at, Vector3.BACK, r[1], 0.001, 10)
			for i in 12:
				var at: Vector3 = Basis(Vector3.BACK, TAU * (i + 0.5) / 12.0) * Vector3(0.0, 0.186, 0.0108)
				_disc(b, "metal", at, Vector3.BACK, 0.003, 0.002, 6)
			_disc(b, "metal", Vector3(0.0, 0.0, 0.004), Vector3.BACK, 0.046, 0.016, 20)
			_disc(b, "wood", Vector3(0.0, 0.0, 0.014), Vector3.BACK, 0.033, 0.012, 18)
			_disc(b, "metal", Vector3(0.0, 0.0, 0.021), Vector3.BACK, 0.012, 0.004, 12)
		"rally":
			# The rim stands well forward of the hub, all in suede.
			_rim(b, 0.175, 0.0165, func(a: float) -> String: return "yellow" if absf(a) < 0.09 else "suede", 0.045)
			for a in [PI * 0.5 + 0.12, -PI * 0.5 - 0.12, PI]:
				var turn := Basis(Vector3.BACK, a)
				var path := [[0.035, 0.0], [0.07, 0.004], [0.13, 0.036], [0.168, 0.044]]
				for i in 3:
					var p: Array = path[i]
					var q: Array = path[i + 1]
					var w0 := 0.021 - i * 0.003
					var ring := []
					for end in [[p, w0], [q, w0 - 0.003]]:
						ring.append([turn * Vector3(-end[1], end[0][0], end[0][1] - 0.003), turn * Vector3(end[1], end[0][0], end[0][1] - 0.003), turn * Vector3(end[1], end[0][0], end[0][1] + 0.003), turn * Vector3(-end[1], end[0][0], end[0][1] + 0.003)])
					_loft(b, "trim", ring)
			_disc(b, "trim", Vector3(0.0, 0.0, 0.002), Vector3.BACK, 0.042, 0.018, 18)
			for i in 6:
				_disc(b, "metal", Basis(Vector3.BACK, TAU * i / 6.0) * Vector3(0.0, 0.032, 0.012), Vector3.BACK, 0.0045, 0.004, 6)
			_disc(b, "yellow", Vector3(0.0, 0.0, 0.014), Vector3.BACK, 0.019, 0.012, 14)
		"truck":
			# Big and thin, with four spokes and a wide pad.
			_rim(b, 0.2, 0.0125, func(_a: float) -> String: return "leather", 0.0)
			for a in [1.18, -1.18, 2.1, -2.1]:
				_spoke(b, "plastic", a, 0.05, 0.196, 0.026, 0.02, 0.01)
			_chamfer_box(b, "plastic", Vector3(0.0, -0.002, 0.008), Vector3(0.185, 0.078, 0.036), 0.014)
			_chamfer_box(b, "seat_side", Vector3(0.0, -0.002, 0.026), Vector3(0.14, 0.05, 0.008), 0.0035)
			_box(b, "metal", Vector3(0.0, -0.002, 0.031), Vector3(0.06, 0.009, 0.003))
		_:
			_rim(b, 0.182, 0.0145, func(a: float) -> String: return "seat_side" if absf(absf(a) - 1.4) < 0.42 else "leather", 0.0)
			for a in [1.66, -1.66]:
				_spoke(b, "plastic", a, 0.045, 0.172, 0.044, 0.03, 0.013)
				_chamfer_box(b, "metal", Basis(Vector3.BACK, a) * Vector3(0.0, 0.112, 0.008), Vector3(0.026, 0.05, 0.006), 0.0028, Basis(Vector3.BACK, a))
			_spoke(b, "metal", PI, 0.045, 0.172, 0.04, 0.03, 0.01)
			_hub(b, 0.058, "plastic", 0.024)
			_chamfer_box(b, "metal", Vector3(0.0, 0.002, 0.0255), Vector3(0.036, 0.011, 0.004), 0.0018)
	_disc(b, "plastic", Vector3(0.0, 0.0, -0.016), Vector3.BACK, 0.03, 0.034, 12)
	return b.commit(materials)


## A steering wheel's rim. `material` gets the angle from the top and picks what
## it's wrapped in; `chop` flattens the bottom at that height.
func _rim(b: MeshBuilder, radius: float, thick: float, material: Callable, forward: float, chop := -INF) -> void:
	const STEPS := 40
	const SIDES := 8
	var rings := []
	for i in STEPS + 1:
		var a := TAU * i / STEPS
		var out := Vector3(-sin(a), cos(a), 0.0)
		var at := out * radius
		if at.y < chop:
			# Towards the ends of the flat part the corner is rounded off.
			at.y = lerpf(chop, at.y, 0.12)
		var ring := []
		for k in SIDES:
			var c := TAU * (k + 0.5) / SIDES
			ring.append(at + out * cos(c) * thick + Vector3(0.0, 0.0, forward + sin(c) * thick * 1.08))
		rings.append(ring)
	for i in STEPS:
		var a := wrapf(TAU * (i + 0.5) / STEPS, -PI, PI)
		_loft(b, material.call(a), [rings[i], rings[i + 1]], false, false)


func _spoke(b: MeshBuilder, material: String, angle: float, from: float, to: float, wide: float, narrow: float, thick: float) -> void:
	var turn := Basis(Vector3.BACK, angle)
	var rings := []
	for end in [[from, wide], [lerpf(from, to, 0.5), lerpf(wide, narrow, 0.8)], [to, narrow]]:
		var w: float = end[1] * 0.5
		var c := thick * 0.3
		rings.append([Vector3(-w, 0, -thick * 0.5), Vector3(w, 0, -thick * 0.5), Vector3(w, 0, thick * 0.5 - c), Vector3(w - c, 0, thick * 0.5), Vector3(-w + c, 0, thick * 0.5), Vector3(-w, 0, thick * 0.5 - c)].map(func(p: Vector3) -> Vector3: return turn * (p + Vector3(0.0, end[0], 0.0))))
	_loft(b, material, rings)


## The pad in the middle: a rounded shape, wider than it's tall.
func _hub(b: MeshBuilder, size: float, material: String, height: float) -> void:
	var rings := []
	for r in [[1.0, -0.006], [1.0, height * 0.55], [0.84, height]]:
		var ring := []
		for k in 14:
			var a := TAU * (k + 0.5) / 14.0
			ring.append(Vector3(cos(a) * size * 1.12 * r[0], sin(a) * size * 0.92 * r[0], r[1]))
		rings.append(ring)
	_loft(b, material, rings)


# --- What moves ----------------------------------------------------------------------------

## The shift lever's rod. The knob goes on top of it.
func build_lever() -> ArrayMesh:
	var b := MeshBuilder.new()
	_pipe(b, "metal", [Vector3.ZERO, Vector3(0.0, 0.05, 0.0), Vector3(0.0, Layout.LEVER_LENGTH, 0.0)], [0.009, 0.0075, 0.006], 8)
	return b.commit(materials)


func build_knob(kind: String) -> ArrayMesh:
	var b := MeshBuilder.new()
	match kind:
		"ball":
			_turned(b, "label", [[0.0, 0.008], [0.003, 0.015], [0.01, 0.0215], [0.019, 0.0245], [0.029, 0.0225], [0.037, 0.0155], [0.0415, 0.006]], 14)
			# The gear pattern on top.
			for x in [-0.006, 0.0, 0.006]:
				_box(b, "gauge", Vector3(x, 0.0415, 0.0), Vector3(0.0013, 0.0015, 0.012))
			_box(b, "gauge", Vector3(0.0, 0.0415, 0.0), Vector3(0.012, 0.0015, 0.0013))
			_turned(b, "metal", [[-0.01, 0.0095], [0.002, 0.0095]], 10)
		"wood":
			_turned(b, "wood", [[0.0, 0.0125], [0.012, 0.0135], [0.028, 0.0185], [0.045, 0.0235], [0.058, 0.0225], [0.066, 0.0155], [0.069, 0.007]], 14)
			_turned(b, "metal", [[-0.012, 0.0115], [-0.008, 0.0135], [0.002, 0.0135]], 12)
			_disc(b, "metal", Vector3(0.0, 0.0685, 0.0), Vector3.UP, 0.0085, 0.003, 12)
		"handle":
			# A T-shaped grip, as on an old truck.
			_pipe(b, "metal", [Vector3(-0.048, 0.024, 0.0), Vector3(-0.043, 0.024, 0.0), Vector3(0.0, 0.024, 0.0), Vector3(0.043, 0.024, 0.0), Vector3(0.048, 0.024, 0.0)], [0.009, 0.0135, 0.0125, 0.0135, 0.009], 10)
			_turned(b, "metal", [[-0.008, 0.0095], [0.012, 0.0095]], 10)
			_disc(b, "needle", Vector3(0.0495, 0.024, 0.0), Vector3.RIGHT, 0.006, 0.005, 10)
		_:
			var rings := []
			for r in [[0.0, 0.011, 0.012], [0.02, 0.0135, 0.016], [0.045, 0.0175, 0.023], [0.06, 0.0165, 0.022], [0.067, 0.011, 0.015]]:
				var ring := []
				for k in 12:
					var a := TAU * (k + 0.5) / 12.0
					ring.append(Vector3(cos(a) * r[1], r[0], sin(a) * r[2]))
				rings.append(ring)
			_loft(b, "leather", rings)
			_chamfer_box(b, "inlay", Vector3(0.0, 0.0672, 0.0), Vector3(0.016, 0.003, 0.022), 0.0013)
			_turned(b, "metal", [[-0.008, 0.0125], [0.003, 0.0125]], 12)
	return b.commit(materials)


## The little lever for low range.
func build_low_lever() -> ArrayMesh:
	var b := MeshBuilder.new()
	_pipe(b, "metal", [Vector3.ZERO, Vector3(0.0, 0.105, 0.0)], [0.006, 0.0045], 8)
	_turned(b, "trim", [[0.1, 0.007], [0.108, 0.011], [0.122, 0.0125], [0.134, 0.0095], [0.138, 0.004]], 10)
	return b.commit(materials)


## A rocker switch for a diff locker, tipping about its middle, and its light.
func build_lock_switch(light: bool) -> ArrayMesh:
	var b := MeshBuilder.new()
	if light:
		_box(b, "needle", Vector3(0.0, 0.0045, 0.0108), Vector3(0.018, 0.0035, 0.002))
	else:
		_chamfer_box(b, "metal", Vector3(0.0, 0.0, 0.001), Vector3(0.048, 0.023, 0.006), 0.002)
		_chamfer_box(b, "trim", Vector3(0.0, 0.0, 0.005), Vector3(0.041, 0.017, 0.012), 0.003)
	return b.commit(materials)


## The winch's controls, on the slope ahead of the shifter: a slotted plate with a lamp
## hole, the lever that goes in it, and the lamp.
func build_winch_part(part: String) -> ArrayMesh:
	var b := MeshBuilder.new()
	match part:
		"plate":
			_chamfer_box(b, "trim", Vector3(0.0, -0.004, 0.0), Vector3(0.062, 0.016, 0.086), 0.004)
			_chamfer_box(b, "gauge", Vector3(0.0, 0.0044, 0.006), Vector3(0.024, 0.003, 0.06), 0.001)
			for side in [-1.0, 1.0]:
				_disc(b, "metal", Vector3(0.0235 * side, 0.0045, 0.034), Vector3.UP, 0.0035, 0.002, 6)
				# Arrows along the slot: pull back to reel in.
				b.fan("glow", [Vector3(0.021 * side - 0.004, 0.0046, 0.0), Vector3(0.021 * side + 0.004, 0.0046, 0.0), Vector3(0.021 * side, 0.0046, 0.009 * side)], Vector3.UP)
		"lever":
			_pipe(b, "metal", [Vector3.ZERO, Vector3(0.0, 0.062, 0.0)], [0.005, 0.0042], 8)
			_tube(b, "red", [Vector3(-0.021, 0.066, 0.0), Vector3(-0.018, 0.066, 0.0), Vector3(0.018, 0.066, 0.0), Vector3(0.021, 0.066, 0.0)], 0.0088, 8)
		"light":
			_chamfer_box(b, "needle", Vector3(0.0, 0.005, -0.0335), Vector3(0.016, 0.005, 0.007), 0.0015)
	return b.commit(materials)


## Lies along -z from its pivot.
func build_handbrake() -> ArrayMesh:
	var b := MeshBuilder.new()
	_pipe(b, "metal", [Vector3(0.0, 0.0, 0.01), Vector3(0.0, 0.004, -0.07)], [0.0085, 0.0085], 8)
	_pipe(b, "leather", [Vector3(0.0, 0.004, -0.06), Vector3(0.0, 0.006, -0.08), Vector3(0.0, 0.011, -0.15), Vector3(0.0, 0.012, -0.185), Vector3(0.0, 0.012, -0.192)], [0.011, 0.0145, 0.0155, 0.0145, 0.011], 10)
	_pipe(b, "metal", [Vector3(0.0, 0.012, -0.19), Vector3(0.0, 0.012, -0.204)], [0.0065, 0.0065], 8)
	return b.commit(materials)


## Hangs from its pivot.
func build_pedal(gas: bool) -> ArrayMesh:
	var b := MeshBuilder.new()
	_tube(b, "trim", [Vector3(0.0, 0.04, -0.02), Vector3(0.0, -0.05, -0.01), Vector3(0.0, -0.135, 0.005)], 0.0075)
	var size := Vector3(0.048, 0.125, 0.014) if gas else Vector3(0.072, 0.058, 0.014)
	var turn := Basis(Vector3.RIGHT, -0.5)
	var at := Vector3(0.0, -0.165 if gas else -0.15, 0.016)
	_chamfer_box(b, "metal", at, size, 0.005, turn)
	var bars := 5 if gas else 3
	for i in bars:
		_box(b, "trim", at + turn * Vector3(0.0, (i - (bars - 1) * 0.5) * size.y / (bars + 0.3), 0.0078), Vector3(size.x * 0.76, 0.008, 0.003), turn)
	return b.commit(materials)


func build_needle() -> ArrayMesh:
	var b := MeshBuilder.new()
	b.fan("needle", [Vector3(-0.0014, -0.009, 0.0022), Vector3(0.0014, -0.009, 0.0022), Vector3(0.0005, 0.044, 0.0022), Vector3(-0.0005, 0.044, 0.0022)], Vector3.BACK)
	_disc(b, "trim", Vector3(0.0, 0.0, 0.0025), Vector3.BACK, 0.0062, 0.004, 12)
	return b.commit(materials)


# --- Things to put in it ---------------------------------------------------------------------

## Stuck on top of the dash: [what stays still, what moves]. Built on y = 0.
func build_dash_item(kind: String) -> Array:
	var still := MeshBuilder.new()
	var moving := MeshBuilder.new()
	match kind:
		"compass":
			# A ball in a cup; the ball keeps pointing north.
			_turned(still, "trim", [[0.0, 0.03], [0.006, 0.03], [0.01, 0.018], [0.02, 0.024], [0.03, 0.0335], [0.034, 0.0335]], 16)
			_turned(still, "metal", [[0.034, 0.0345], [0.038, 0.0345]], 16)
			_tube(still, "needle", [Vector3(0.0, 0.036, 0.0335), Vector3(0.0, 0.056, 0.0295)], 0.0012, 4)
			_turned(moving, "label", [[-0.005, 0.0275], [0.007, 0.0275]], 24)
			_turned(moving, "gauge", [[-0.024, 0.014], [-0.005, 0.0272]], 16)
			_turned(moving, "gauge", [[0.007, 0.0272], [0.016, 0.0215], [0.022, 0.01], [0.0235, 0.002]], 16)
			for i in 24:
				var turn := Basis(Vector3.UP, TAU * i / 24.0)
				var tall := 0.007 if i % 6 == 0 else (0.0045 if i % 3 == 0 else 0.0025)
				# North is the wide red mark. It faces whoever looks north at it.
				_box(moving, "needle" if i == 0 else "gauge", turn * Vector3(0.0, 0.006 - tall * 0.5, 0.0277), Vector3(0.005 if i == 0 else 0.0014, tall, 0.0006), turn)
		"tilt":
			# How far the car leans: side to side on the left, nose up or down on the right.
			_chamfer_box(still, "trim", Vector3(0.0, 0.034, 0.0), Vector3(0.155, 0.066, 0.034), 0.01, Basis(Vector3.RIGHT, -0.16))
			var lean := Basis(Vector3.RIGHT, -0.16)
			for x in [-0.036, 0.036]:
				var at := Vector3(0.0, 0.034, 0.0) + lean * Vector3(x, 0.0, 0.0165)
				_disc(still, "metal", at, lean * Vector3.BACK, 0.0305, 0.003, 22)
				_disc(still, "gauge", at + lean * Vector3(0.0, 0.0, 0.0012), lean * Vector3.BACK, 0.0278, 0.002, 22)
				for i in 13:
					var a := deg_to_rad(-90.0 + 15.0 * i)
					for half in [0.0, PI]:
						_box(still, "needle" if i < 3 or i > 9 else "glow", at + lean * (Basis(Vector3.BACK, a * 0.5 + PI * 0.5 + half) * Vector3(0.0, 0.0245, 0.0024)), Vector3(0.0008, 0.004 if i % 2 == 0 else 0.0025, 0.0003), lean * Basis(Vector3.BACK, a * 0.5 + PI * 0.5 + half))
		"dog":
			# Sits there nodding along.
			_chamfer_box(still, "trim", Vector3(0.0, 0.003, 0.0), Vector3(0.05, 0.006, 0.066), 0.0025)
			_chamfer_box(still, "wrap", Vector3(0.0, 0.028, -0.006), Vector3(0.03, 0.036, 0.03), 0.01, Basis(Vector3.RIGHT, -0.25))
			_chamfer_box(still, "wrap", Vector3(0.0, 0.0145, -0.017), Vector3(0.037, 0.018, 0.026), 0.007)
			_tube(still, "wrap", [Vector3(0.0, 0.012, -0.028), Vector3(0.004, 0.02, -0.036), Vector3(0.004, 0.031, -0.037)], 0.0032, 5)
			for x in [-0.009, 0.009]:
				_tube(still, "wrap", [Vector3(x, 0.03, 0.008), Vector3(x, 0.006, 0.014)], 0.0045, 6)
				_chamfer_box(still, "label", Vector3(x, 0.0085, 0.0175), Vector3(0.01, 0.006, 0.013), 0.0025)
			_chamfer_box(still, "red", Vector3(0.0, 0.0445, -0.001), Vector3(0.025, 0.005, 0.025), 0.0022)
			_chamfer_box(moving, "wrap", Vector3(0.0, 0.0155, 0.0), Vector3(0.035, 0.029, 0.031), 0.01)
			_chamfer_box(moving, "label", Vector3(0.0, 0.0105, 0.019), Vector3(0.018, 0.014, 0.018), 0.005)
			_chamfer_box(moving, "gauge", Vector3(0.0, 0.0165, 0.0275), Vector3(0.008, 0.006, 0.005), 0.002)
			for x in [-1.0, 1.0]:
				_chamfer_box(moving, "iron", Vector3(0.0195 * x, 0.016, -0.002), Vector3(0.006, 0.023, 0.014), 0.0025, Basis(Vector3.BACK, 0.18 * x))
				_disc(moving, "gauge", Vector3(0.009 * x, 0.0205, 0.0158), Vector3.BACK, 0.0026, 0.0012, 8)
		"cactus":
			_turned(still, "red", [[0.0, 0.017], [0.022, 0.0225], [0.022, 0.025], [0.029, 0.025], [0.029, 0.02]], 12)
			_turned(still, "carpet", [[0.0255, 0.0205], [0.0265, 0.01]], 10)
			_turned(moving, "engine_green", [[0.0, 0.0095], [0.008, 0.0125], [0.028, 0.0135], [0.043, 0.0115], [0.051, 0.006]], 8)
			for x in [[1.0, 0.016], [-1.0, 0.024]]:
				_pipe(moving, "engine_green", [Vector3(0.0, x[1], 0.0), Vector3(0.019 * x[0], x[1] + 0.001, 0.0), Vector3(0.0225 * x[0], x[1] + 0.007, 0.0), Vector3(0.0225 * x[0], x[1] + 0.02, 0.0), Vector3(0.0225 * x[0], x[1] + 0.024, 0.0)], [0.006, 0.006, 0.0062, 0.0058, 0.003], 7)
			_turned(moving, "orange", [[0.05, 0.004], [0.053, 0.008], [0.058, 0.0055]], 7)
	return [still.commit(materials), moving.commit(materials)]


## One half of the tilt gauge's display: the car from behind, or from the side.
func build_tilt_car(from_side: bool) -> ArrayMesh:
	var b := MeshBuilder.new()
	var shapes := []
	if from_side:
		# The nose is to the right.
		var wheels := [-0.011, 0.011]
		if bed == Vector2.ZERO:
			shapes = [[-0.0175, -0.0035, 0.0175, 0.0025], [-0.0165, 0.0025, 0.0055, 0.009]]
		elif rear_glass_z < 1.3:
			shapes = [[-0.0225, -0.0035, 0.0185, 0.0025], [-0.0066, 0.0025, 0.0045, 0.009]]
			wheels = [-0.0148, 0.0131]
		else:
			shapes = [[-0.0245, -0.0035, 0.0195, 0.0025], [-0.0108, 0.0025, 0.0068, 0.009]]
			wheels = [-0.0168, 0.0143]
		for x: float in wheels:
			_disc(b, "glow", Vector3(x, -0.0042, 0.0), Vector3.BACK, 0.0045, 0.0006, 10)
	else:
		shapes = [[-0.0105, -0.0035, 0.0105, 0.0035], [-0.0085, 0.0035, 0.0085, 0.0105], [-0.0115, -0.009, -0.0065, -0.0035], [0.0065, -0.009, 0.0115, -0.0035]]
	for s in shapes:
		b.quad("glow", Vector3(s[0], s[1], 0), Vector3(s[2], s[1], 0), Vector3(s[2], s[3], 0), Vector3(s[0], s[3], 0), Vector3.BACK)
	return b.commit(materials)


## Swings from the mirror: hangs down from the origin.
func build_charm(kind: String) -> ArrayMesh:
	var b := MeshBuilder.new()
	match kind:
		"pine":
			_tube(b, "label", [Vector3.ZERO, Vector3(0.0, -0.035, 0.0)], 0.0009, 4)
			for tier in [[-0.035, 0.0115, -0.053], [-0.046, 0.0165, -0.07], [-0.06, 0.0205, -0.087]]:
				for face in [1.0, -1.0]:
					b.fan("engine_green", [Vector3(0.0, tier[0], 0.0016 * face), Vector3(tier[1], tier[2], 0.0016 * face), Vector3(-tier[1], tier[2], 0.0016 * face)], Vector3(0.0, 0.0, face))
			_box(b, "wrap", Vector3(0.0, -0.092, 0.0), Vector3(0.007, 0.011, 0.0032))
		"dice":
			for die in [[-0.011, -0.055, 0.5], [0.012, -0.072, -0.3]]:
				var at := Vector3(die[0], die[1], 0.0)
				_tube(b, "label", [Vector3.ZERO, at + Vector3(0.0, 0.011, 0.0)], 0.0009, 4)
				var turn := Basis(Vector3.UP, die[2])
				_chamfer_box(b, "label", at, Vector3(0.024, 0.024, 0.024), 0.0028, turn)
				for face in [[Vector3.BACK, 5], [Vector3.RIGHT, 3], [Vector3.LEFT, 4], [Vector3.FORWARD, 2], [Vector3.DOWN, 6]]:
					var n: Vector3 = face[0]
					var u := n.cross(Vector3.UP if absf(n.y) < 0.5 else Vector3.RIGHT)
					var v := n.cross(u)
					for p in {2: [[-1, 1], [1, -1]], 3: [[-1, 1], [0, 0], [1, -1]], 4: [[-1, 1], [1, -1], [1, 1], [-1, -1]], 5: [[-1, 1], [1, -1], [1, 1], [-1, -1], [0, 0]], 6: [[-1, 1], [1, -1], [1, 1], [-1, -1], [-1, 0], [1, 0]]}[face[1]]:
						_disc(b, "gauge", at + turn * (n * 0.0121 + (u * p[0] + v * p[1]) * 0.0058), turn * n, 0.0021, 0.0006, 7)
		"bell":
			_tube(b, "rope", [Vector3.ZERO, Vector3(0.0, -0.042, 0.0)], 0.0014, 5)
			_turned(b, "yellow", [[-0.076, 0.0175], [-0.073, 0.0165], [-0.06, 0.0115], [-0.049, 0.0095], [-0.044, 0.0065], [-0.042, 0.002]], 12)
			_turned(b, "iron", [[-0.083, 0.002], [-0.08, 0.0045], [-0.074, 0.003]], 8)
			_chamfer_box(b, "red", Vector3(0.0, -0.03, 0.0), Vector3(0.016, 0.006, 0.006), 0.002)
	return b.commit(materials)


func build_radio() -> ArrayMesh:
	var b := MeshBuilder.new()
	var at := Vector3(0.235, 0.085, -0.3)
	_box(b, "metal", at + Vector3(0.0, 0.026, -0.03), Vector3(0.17, 0.006, 0.06))
	_chamfer_box(b, "trim", at, Vector3(0.155, 0.046, 0.11), 0.007)
	_box(b, "metal", at + Vector3(0.0, 0.0, 0.055), Vector3(0.14, 0.034, 0.003))
	_box(b, "glow", at + Vector3(-0.012, 0.006, 0.057), Vector3(0.036, 0.014, 0.001))
	for x in [-0.052, 0.03, 0.055]:
		_disc(b, "trim", at + Vector3(x, -0.002, 0.061), Vector3.BACK, 0.0095, 0.012, 10)
	# The mike in its clip, and a coiled cord back to the set.
	var mike := at + Vector3(0.1, 0.0, 0.045)
	_chamfer_box(b, "trim", mike, Vector3(0.036, 0.056, 0.024), 0.008)
	_box(b, "gauge", mike + Vector3(0.0, 0.01, 0.0125), Vector3(0.02, 0.018, 0.001))
	var cord := []
	for i in 73:
		var t := i / 72.0
		var along := mike + Vector3(-0.075 * t, -0.028 - sin(t * PI) * 0.075, 0.0)
		cord.append(along + Vector3(0.0, sin(t * TAU * 12.0), cos(t * TAU * 12.0)) * 0.0055)
	_tube(b, "trim", cord, 0.0016, 4)
	return b.commit(materials)


## Stands in the cup holder.
func build_cup() -> ArrayMesh:
	var b := MeshBuilder.new()
	_turned(b, "label", [[-0.01, 0.025], [0.055, 0.032], [0.085, 0.0345]], 16)
	_turned(b, "wrap", [[0.022, 0.0298], [0.024, 0.0306], [0.058, 0.0338], [0.06, 0.033]], 16)
	_turned(b, "trim", [[0.083, 0.036], [0.088, 0.0365], [0.092, 0.033], [0.095, 0.032]], 16)
	return b.commit(materials)


## A cooler, a rolled blanket and a crate, behind the bench or in the bed.
func build_cargo() -> ArrayMesh:
	var b := MeshBuilder.new()
	_chamfer_box(b, "engine_blue", Vector3(-0.3, -0.12, 1.63), Vector3(0.38, 0.26, 0.3), 0.02)
	_chamfer_box(b, "label", Vector3(-0.3, 0.035, 1.63), Vector3(0.395, 0.06, 0.315), 0.018)
	_tube(b, "metal", [Vector3(-0.48, -0.0, 1.63), Vector3(-0.5, 0.03, 1.63), Vector3(-0.49, 0.085, 1.63), Vector3(-0.11, 0.085, 1.63), Vector3(-0.1, 0.03, 1.63), Vector3(-0.12, 0.0, 1.63)], 0.007)
	var crate := Vector3(0.24, -0.15, 1.63)
	for x in [-0.19, 0.19]:
		for z in [-0.13, 0.13]:
			_box(b, "wood", crate + Vector3(x, 0.0, z), Vector3(0.025, 0.24, 0.025))
	for y in [-0.08, 0.0, 0.08]:
		for z in [-0.145, 0.145]:
			_box(b, "wood", crate + Vector3(0.0, y, z), Vector3(0.41, 0.06, 0.012))
		for x in [-0.205, 0.205]:
			_box(b, "wood", crate + Vector3(x, y, 0.0), Vector3(0.012, 0.06, 0.28))
	_box(b, "wood", crate + Vector3(0.0, -0.11, 0.0), Vector3(0.39, 0.012, 0.28))
	# In the crate: a lantern and two flasks.
	_turned_at(b, "trim", crate + Vector3(-0.1, -0.1, 0.0), [[0.0, 0.05], [0.03, 0.05], [0.035, 0.035]], 12)
	_turned_at(b, "cabin_lamp", crate + Vector3(-0.1, -0.1, 0.0), [[0.035, 0.034], [0.13, 0.034]], 12)
	_turned_at(b, "red", crate + Vector3(-0.1, -0.1, 0.0), [[0.13, 0.046], [0.16, 0.036], [0.19, 0.014]], 12)
	for f in [[0.03, -0.05, "engine_green"], [0.12, 0.04, "metal"]]:
		_turned_at(b, f[2], crate + Vector3(f[0], -0.1, f[1]), [[0.0, 0.034], [0.17, 0.034], [0.19, 0.022]], 12)
		_turned_at(b, "trim", crate + Vector3(f[0], -0.1, f[1]), [[0.19, 0.024], [0.225, 0.022]], 12)
	# The blanket, rolled up on the cooler.
	_pipe(b, "red", [Vector3(-0.47, 0.13, 1.62), Vector3(-0.465, 0.13, 1.62), Vector3(-0.135, 0.13, 1.62), Vector3(-0.13, 0.13, 1.62)], [0.05, 0.062, 0.062, 0.05], 12)
	for x in [-0.4, -0.2]:
		_pipe(b, "wrap", [Vector3(x - 0.013, 0.13, 1.62), Vector3(x + 0.013, 0.13, 1.62)], [0.0645, 0.0645], 12)
	b.shift(specs.cargo)
	return b.commit(materials, 0.3)


# --- Helpers ---------------------------------------------------------------------------

## A flat panel facing +z of `turn`.
func _panel(b: MeshBuilder, material: String, at: Vector3, turn: Basis, size: Vector2) -> void:
	var h := size * 0.5
	b.quad(material, at + turn * Vector3(-h.x, -h.y, 0), at + turn * Vector3(h.x, -h.y, 0), at + turn * Vector3(h.x, h.y, 0), at + turn * Vector3(-h.x, h.y, 0), turn * Vector3.BACK)


## A short cylinder centred on `at`.
func _disc(b: MeshBuilder, material: String, at: Vector3, axis: Vector3, radius: float, thick: float, sides: int) -> void:
	_pipe(b, material, [at - axis * thick * 0.5, at + axis * thick * 0.5], [radius, radius], sides)


## A shape turned on a lathe, standing on the origin: [height, radius] from the bottom up.
func _turned(b: MeshBuilder, material: String, profile: Array, sides: int) -> void:
	_turned_at(b, material, Vector3.ZERO, profile, sides)


func _turned_at(b: MeshBuilder, material: String, at: Vector3, profile: Array, sides: int) -> void:
	var rings := []
	for p in profile:
		var ring := []
		for k in sides:
			var a := TAU * (k + 0.5) / sides
			ring.append(at + Vector3(cos(a) * p[1], p[0], sin(a) * p[1]))
		rings.append(ring)
	_loft(b, material, rings)
