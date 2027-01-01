extends "res://tools/car_shape.gd"
## The car itself: body, engine bay, hood, glass and lights. The outside is
## modeled in Blender (see art/); what's hidden behind it is added here.
## Panels are cut up finely, so crashes can bend them (see scripts/car_dents.gd).

const FINE := 0.19             ## Longest edge on a panel (m).

# --- Body --------------------------------------------------------------------------

## The body, and the driver's door cut out of it: {"body", "door"}.
func build_body() -> Dictionary:
	var b: MeshBuilder = shell.Body
	_engine_bay(b)
	var door := b.take(_door_planes())
	_mirror(b, 1.0)
	_mirror(door, -1.0)
	var coarse := {"trim": 0.32, "plate": 0.32, "metal": 0.3}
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


## The hood, with a pressed frame and a sound-proofing mat underneath. Built where
## it lies when shut.
func build_hood() -> ArrayMesh:
	var b: MeshBuilder = shell.Hood
	var z0 := NOSE_Z + RAKE + 0.003
	var z1 := HOOD_BACK - 0.005
	const W := DECK_W - 0.007
	var top := func(x: float, z: float) -> Vector3: return Vector3(x, _deck(z) + 0.015 * (1.0 - absf(x) / DECK_W), z)
	var low := func(x: float, z: float, by: float) -> Vector3: return top.call(x, z) - Vector3(0.0, by, 0.0)
	for side in [1.0, -1.0]:
		b.quad("paint", low.call(0.0, z0, 0.014), low.call(W * side, z0, 0.014), low.call(W * side, z1, 0.014), low.call(0.0, z1, 0.014), Vector3.DOWN)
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
	return (shell.DoorGlass if door else shell.Glass).commit(materials, FINE)


## The headlight on one side, and the fog light below it.
func build_headlight(side: float) -> ArrayMesh:
	return (shell.HeadlightR if side > 0.0 else shell.HeadlightL).commit(materials, 0.17)


func build_taillights() -> ArrayMesh:
	return shell.TailLights.commit(materials, 0.17)
