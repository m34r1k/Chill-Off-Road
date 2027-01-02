class_name EngineBay
extends Node3D
## The hood and what's under it.
##
## On the Engine page of the Tuning tab the hood lifts by itself and shows the
## engine that's fitted, with every part of it: thousands of faces that nobody
## would see while driving. So they're only loaded just before the hood moves,
## and let go once it's shut again. Out on the drive there's nothing under a
## closed hood; if a crash has bent it open or blown it off, a few plain shapes
## stand in.

const HINGE := Vector3(0.0, 0.385, -0.72)
const OPEN := 0.98             ## How far the hood opens (radians).
const OPEN_TIME := 1.2
const SHUT_TIME := 0.8
const WAIT := 0.45             ## For the camera to get there before the hood moves.
const FOLDER := "res://models/engine/"
const FAN := Vector3(0.0, 0.0, -1.675)
const PULLEY := Vector3(0.0, -0.1, -1.555)
## The struts that hold it up: where they stand, and where they meet the hood.
const STRUT_FOOT := Vector3(0.772, 0.27, -1.0)
const STRUT_HEAD := Vector3(0.735, 0.325, -1.36)
const STRUT_TUBE := 0.27
const LOOSE_AT := Vector3(0.0, 0.5, -1.31)     ## Where the hood starts from when it's blown off.

var gone := false              ## The hood has been blown off.

var _car: Car
var _dents: CarDents
var _hood: Node3D
var _panel: MeshInstance3D
var _decal: MeshInstance3D
var _struts: Array[Node3D] = []
var _rods: Array[Node3D] = []
var _simple: MeshInstance3D
var _light: OmniLight3D
var _wanted := false
var _open := 0.0
var _waiting := 0.0
var _detail: Node3D            # Everything that's only there while the hood is up.
var _parts := {}               # "engine", "air", "exhaust" -> {file, node}
var _fan: Node3D
var _pulley: Node3D
var _loose: RigidBody3D        # The hood after it has come off.
var _shaking := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_car = get_parent()
	_dents = _car.get_node("Dents")
	_hood = Node3D.new()
	_hood.position = HINGE
	add_child(_hood)
	_panel = _mesh(_hood, null)
	_decal = _mesh(_hood, null)
	for part in [_panel, _decal]:
		part.position = -HINGE
	_dents.wear(_panel, CarSpecs.model("hood.res"), true)
	_simple = _mesh(self, null)
	_dents.wear(_simple, preload("res://models/engine/simple.res"))
	_simple.visible = false
	_simple.set_instance_shader_parameter("all_over", CarMarks.UNDERNEATH)
	# A work lamp, so the engine isn't lost in the hood's shadow.
	_light = OmniLight3D.new()
	_light.position = Vector3(0.1, 0.95, -1.75)
	_light.omni_range = 2.4
	_light.light_color = Color(1.0, 0.96, 0.9)
	_light.visible = false
	add_child(_light)
	add_to_group("settings")


## The part of the decal that lies on the hood.
func set_decal(mesh: Mesh) -> void:
	_dents.wear(_decal, mesh, true)


## Opens the hood to show the engine, or shuts it.
func show_engine(on: bool) -> void:
	if on and not _wanted:
		_waiting = WAIT
	_wanted = on
	if on and _detail == null:
		_load_detail()


func is_open() -> bool:
	return _open > 0.0


func apply_settings() -> void:
	_dents.wear(_panel, CarSpecs.model("hood.res"), true)
	if _detail:
		_fit(true)


## The blast throws the hood off.
func blow_off(push: Vector3) -> void:
	if gone:
		return
	gone = true
	_loose = RigidBody3D.new()
	_loose.mass = 22.0
	_loose.top_level = true
	_loose.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_ON
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.55, 0.07, 1.15)
	shape.shape = box
	_loose.add_child(shape)
	for part in [_panel, _decal]:
		var copy := _mesh(_loose, part.mesh)
		copy.position = Vector3(0.0, -0.37, 1.31)
	add_child(_loose)
	_loose.add_collision_exception_with(_car)
	_loose.global_transform = _car.global_transform * Transform3D(Basis.IDENTITY, LOOSE_AT)
	_loose.linear_velocity = _car.linear_velocity * 0.5 + Vector3.UP * 8.5 + push
	_loose.angular_velocity = Vector3(randf_range(3.0, 6.0), randf_range(-2.0, 2.0), randf_range(-3.0, 3.0))
	_loose.reset_physics_interpolation()


## Is this a piece of the hood that has come off?
func is_loose(part: Node) -> bool:
	return _loose != null and _loose.is_ancestor_of(part)


## Where the car would be if the hood that came off were still on it.
func hood_frame() -> Transform3D:
	return _loose.get_global_transform_interpolated() * Transform3D(Basis.IDENTITY, LOOSE_AT).affine_inverse()


## A fresh car.
func restore() -> void:
	gone = false
	if _loose:
		_loose.queue_free()
		_loose = null


## The world has re-centred itself: bring the lost hood along.
func shift_origin(offset: Vector3) -> void:
	if _loose:
		_loose.global_position -= offset
		_loose.reset_physics_interpolation()


func _process(delta: float) -> void:
	_waiting -= delta
	if not _wanted:
		_open = move_toward(_open, 0.0, delta / SHUT_TIME)
	elif _waiting <= 0.0:
		_open = move_toward(_open, 1.0, delta / OPEN_TIME)
	# A crushed nose springs the latch.
	var ajar := clampf((_dents.nose_crush - 0.12) * 0.3, 0.0, 0.14)
	var t := _open * _open * (3.0 - 2.0 * _open)
	_hood.rotation.x = lerpf(ajar, OPEN, t)
	_hood.visible = not gone
	_light.visible = _open > 0.0
	_light.light_energy = 0.85 * t
	if _open == 0.0 and not _wanted and _detail:
		# Shut: nobody can see it, so it can go.
		for part in _parts.values():
			_dents.forget(part.node)
		_detail.queue_free()
		_detail = null
		_parts.clear()
		_struts.clear()
		_rods.clear()
	_simple.visible = _detail == null and (gone or _dents.nose_crush > 0.05)
	if _detail:
		_place_struts()
		_run_engine(delta)


func _load_detail() -> void:
	_detail = Node3D.new()
	add_child(_detail)
	_put("fittings", "fittings", false)
	_fan = _mesh(_detail, load(FOLDER + "fan.res"))
	_pulley = _mesh(_detail, load(FOLDER + "pulley.res"))
	for side in 2:
		_struts.append(_mesh(_detail, load(FOLDER + "strut.res")))
		_rods.append(_mesh(_detail, load(FOLDER + "strut_rod.res")))
	_fit(false)


## Puts in whatever is chosen in the Tuning tab. New parts are lowered in.
func _fit(lower: bool) -> void:
	var kind: String = ["four", "six", "v6", "v8", "diesel"][clampi(Settings.read("engine"), 0, 4)]
	var boost := clampi(Settings.read("boost"), 0, 2)
	_put("engine", kind, lower)
	_put("exhaust", "%s_exhaust_%d" % [kind, clampi(Settings.read("exhaust"), 0, 2)], lower)
	_put("air", "%s_air_%d_%d" % [kind, 1 if Settings.read("intake") else 0, boost], lower)


func _put(slot: String, file: String, lower: bool) -> void:
	if _parts.has(slot):
		if _parts[slot].file == file:
			return
		_dents.forget(_parts[slot].node)
		_parts[slot].node.queue_free()
	var part := _mesh(_detail, null)
	_dents.wear(part, load(FOLDER + file + ".res"))
	_parts[slot] = {"file": file, "node": part}
	if not lower:
		return
	part.position.y = 0.3
	var drop := part.create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	drop.tween_property(part, "position:y", 0.0, 0.5)


func _place_struts() -> void:
	for i in 2:
		var side := 1.0 if i == 1 else -1.0
		var foot := _dents.where(STRUT_FOOT * Vector3(side, 1, 1))
		var head := HINGE + _hood.basis * (_dents.where(STRUT_HEAD * Vector3(side, 1, 1), true) - HINGE)
		var up := (head - foot).normalized()
		var turn := Basis(Quaternion(Vector3.UP, up))
		_struts[i].transform = Transform3D(turn * Basis.from_scale(Vector3(1.0, STRUT_TUBE, 1.0)), foot)
		_rods[i].transform = Transform3D(turn * Basis.from_scale(Vector3(1.0, foot.distance_to(head) - 0.02, 1.0)), foot + up * 0.02)
		_struts[i].visible = not gone
		_rods[i].visible = not gone


## While the engine revs in the menu, it turns its fan and rocks on its mounts.
func _run_engine(delta: float) -> void:
	var sound := _car.get_node("EngineSound") as EngineSound
	var speed := minf(sound.turning() * TAU / 60.0 * 0.09, 46.0)
	_fan.position = _dents.where(FAN)
	_pulley.position = _dents.where(PULLEY)
	_fan.rotation.z -= speed * delta
	_pulley.rotation.z -= speed * 1.15 * delta
	_shaking += delta * 70.0
	var rock := clampf(speed / 46.0, 0.0, 1.0)
	for slot in ["engine", "air", "exhaust"]:
		_parts[slot].node.rotation.z = (sin(_shaking) * 0.0016 + 0.007 * rock) * rock


func _mesh(parent: Node, mesh: Mesh) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.mesh = mesh
	if parent == _detail:
		part.set_instance_shader_parameter("all_over", Vector2.ZERO) # on show, so it's clean
	parent.add_child(part)
	return part
