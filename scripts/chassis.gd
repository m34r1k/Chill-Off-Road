class_name Chassis
extends Node3D
## Keeps everything under the car joined up. The axles run from wheel to wheel,
## and the arms, rods, springs and shafts reach from them to the frame, however
## the suspension moves, the wheels steer or a crash has bent things.

const Place := preload("res://scripts/chassis_layout.gd")
const FOLDER := "res://models/chassis/"
const SHAFT_TURNS := 3.9          ## How much faster the shafts turn than the wheels.
const FASTEST := 45.0             ## Any faster and they'd only flicker (rad/s).

var _car: Car
var _dents: CarDents
var _axles: Array[MeshInstance3D] = []
var _covers: Array[MeshInstance3D] = []
var _springs: Array[MeshInstance3D] = []
var _arms: Array[MeshInstance3D] = []
var _tracks: Array[MeshInstance3D] = []
var _shafts: Array[MeshInstance3D] = []
var _joints: Array[MeshInstance3D] = []
var _tie: MeshInstance3D
var _drag: MeshInstance3D
var _pitman: MeshInstance3D
var _turned := 0.0
var _fixed := {}                  # Points on the frame, where the dents have left them.
var _dented := -1
var _frame: MeshInstance3D


func _ready() -> void:
	_car = get_parent()
	_dents = _car.get_node("Dents")
	_frame = _part("")
	for axle in 2:
		_axles.append(_part("axle_front" if axle == 0 else "axle_rear"))
		_covers.append(_part(""))
		_tracks.append(_part("rod", false))
		_shafts.append(_part("shaft", false))
		_joints.append(_part("joint_sleeve", false))
		_joints.append(_part("joint", false))
		for side in 2:
			_springs.append(_part("spring"))
			_arms.append(_part("arm", false))
			(_car.get_node(["WheelFL", "WheelFR", "WheelRL", "WheelRR"][axle * 2 + side]) as Wheel).set_hub(
					load(FOLDER + "hub_%s_%s.res" % ["front" if axle == 0 else "rear", "left" if side == 0 else "right"]))
	_tie = _part("rod", false)
	_drag = _part("rod", false)
	_pitman = _part("arm", false)
	add_to_group("settings")
	apply_settings()


func apply_settings() -> void:
	_dents.wear(_frame, CarSpecs.model("chassis/frame.res"))
	_dented = -1
	for axle in 2:
		var fitted: int = clampi(Settings.read("diff_front" if axle == 0 else "diff_rear"), 0, 2)
		_covers[axle].mesh = load(FOLDER + "cover_%s_%s.res" % ["front" if axle == 0 else "rear", ["open", "slip", "locker"][fitted]])


func _physics_process(delta: float) -> void:
	if _car.wheels.is_empty():
		return
	var turning := 0.0
	for wheel in _car.wheels:
		turning += wheel.turning() * 0.25
	_turned = wrapf(_turned + clampf(turning * SHAFT_TURNS, -FASTEST, FASTEST) * delta, 0.0, TAU)
	place()


func place() -> void:
	if _car.wheels.is_empty():
		return
	if _dented != _dents.dents.size():
		_dented = _dents.dents.size()
		_find_fixed()
	for axle in 2:
		# The axle lies between the middles of its two wheels.
		var left := _car.wheels[axle * 2].hub()
		var right := _car.wheels[axle * 2 + 1].hub()
		var across := right.origin - left.origin
		var x := across.normalized()
		var z := (Vector3.BACK - x * x.z).normalized()
		var lies := Transform3D(Basis(across / (Place.WHEEL_X * 2.0), z.cross(x), z), (left.origin + right.origin) * 0.5)
		_axles[axle].transform = lies
		_covers[axle].transform = lies
		_stretch(_tracks[axle], _fixed.track[axle], lies * Place.TRACK_ON_AXLE[axle])
		for side in 2:
			var flip := Vector3(-1.0 if side == 0 else 1.0, 1.0, 1.0)
			_stretch(_springs[axle * 2 + side], lies * (Place.SPRING_ON_AXLE * flip), _fixed.spring[axle * 2 + side])
			_stretch(_arms[axle * 2 + side], _fixed.arm[axle * 2 + side], lies * (Place.ARM_ON_AXLE * flip))
		# The shaft, and the joints at its ends, which turn with it.
		var from: Vector3 = _fixed.shaft[axle]
		var to := lies * Vector3(Place.DIFF_X[axle], 0.0, Place.PINION_Z[axle])
		_stretch(_shafts[axle], from, to)
		var along := _along((to - from).normalized()) * Basis(Vector3.UP, _turned)
		_joints[axle * 2].transform = Transform3D(along, from)
		_joints[axle * 2 + 1].transform = Transform3D(along * Basis(Vector3.RIGHT, PI), to)
		if axle == 0:
			_steer(left, right)


## The tie rod joins the two knuckles. The drag link pushes one of them, worked by
## the arm on the steering box.
func _steer(left: Transform3D, right: Transform3D) -> void:
	_stretch(_tie, left * (Place.STEER_ARM * Vector3(-1.0, 1.0, 1.0)), right * Place.STEER_ARM)
	var end := right * Place.DRAG_ON_ARM
	var moved := end.x - (Place.WHEEL_X + Place.DRAG_ON_ARM.x)
	var pitman: Vector3 = _fixed.pitman + Vector3(clampf(moved, -0.14, 0.14), 0.0, 0.0)
	_stretch(_drag, pitman, end)
	_stretch(_pitman, _fixed.box + Vector3(0.0, -0.05, 0.0), pitman)


func _find_fixed() -> void:
	_fixed = {"track": [], "spring": [], "arm": [], "shaft": [],
			"box": _dents.where(Place.STEERING_BOX), "pitman": _dents.where(Place.PITMAN_END)}
	var rear: float = CarSpecs.now().rear_axle
	for axle in 2:
		_fixed.track.append(_dents.where(Place.moved(Place.TRACK_ON_FRAME[axle], axle, rear)))
		_fixed.shaft.append(_dents.where(Place.SHAFT_FROM[axle]))
		for side in [-1.0, 1.0]:
			_fixed.spring.append(_dents.where(Vector3(Place.SPRING_ON_AXLE.x * side, Place.SPRING_TOP, CarSpecs.FRONT_AXLE if axle == 0 else rear)))
			_fixed.arm.append(_dents.where(Place.moved(Place.ARM_ON_FRAME[axle], axle, rear) * Vector3(side, 1.0, 1.0)))


## Lays a part that's a meter long between two points.
func _stretch(part: MeshInstance3D, from: Vector3, to: Vector3) -> void:
	var length := maxf(from.distance_to(to), 0.05)
	part.transform = Transform3D(_along((to - from) / length) * Basis.from_scale(Vector3(1.0, length, 1.0)), from)


## Turned so that up points this way.
func _along(way: Vector3) -> Basis:
	var z := (Vector3.RIGHT if absf(way.x) < 0.8 else Vector3.BACK).cross(way).normalized()
	return Basis(way.cross(z), way, z)


func _part(file: String, shadow := true) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	if file != "":
		part.mesh = load(FOLDER + file + ".res")
	if not shadow:
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(part)
	part.set_instance_shader_parameter("all_over", CarMarks.UNDERNEATH)
	return part
