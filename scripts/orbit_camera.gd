class_name OrbitCamera
extends Node3D
## Third-person camera that orbits the car with the mouse or right stick.
## After a few seconds without camera input it drifts back behind the car.

@export var target_path: NodePath
@export var height_offset := 1.2

@export_group("Distance")
@export var distance := 7.5
@export var min_distance := 4.0
@export var max_distance := 14.0
@export var zoom_step := 0.8

@export_group("Look")
@export var mouse_sensitivity := 0.0025
@export var stick_speed := 2.6         ## Radians per second at full stick.
@export var min_pitch_deg := -65.0
@export var max_pitch_deg := 10.0

@export_group("Follow")
@export var follow_sharpness := 10.0
@export var recenter_delay := 2.5      ## Seconds of no camera input before drifting back.
@export var recenter_speed := 1.2

@export_group("Speed framing")
## As the car speeds up, the camera eases back a little, widens slightly and
## looks a touch ahead, so there's more of the road in view. All gentle.
@export var speed_pull_back := 1.3     ## Extra distance at top speed (m).
@export var speed_fov_widen := 4.0     ## Extra field of view at top speed (degrees).
@export var look_ahead := 1.2          ## How far ahead of the car the view centres at top speed (m).
@export var framing_response := 1.2    ## How quickly the framing follows changes in speed.

var _target: Car
var _yaw := 0.0
var _pitch := deg_to_rad(-15.0)
var _idle_time := 0.0
var _speed_framing := 0.0
var _base_fov := 65.0

@onready var _arm: SpringArm3D = $SpringArm3D
@onready var _camera: Camera3D = $SpringArm3D/Camera3D


func _ready() -> void:
	top_level = true
	_target = get_node(target_path)
	_arm.add_excluded_object(_target.get_rid())
	_arm.spring_length = distance
	add_to_group("settings")
	apply_settings()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	snap()


## Called at the start and whenever the player changes a setting.
func apply_settings() -> void:
	_base_fov = Settings.read("fov")
	_camera.fov = _base_fov + speed_fov_widen * smoothstep(0.15, 1.0, _speed_framing)


## Jumps straight behind the car with no smoothing (used on spawn).
func snap() -> void:
	_yaw = _heading_yaw()
	global_position = _target.global_position + Vector3.UP * height_offset
	rotation = Vector3(_pitch, _yaw, 0.0)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var speed: float = mouse_sensitivity * Settings.read("mouse_speed")
		_yaw -= event.relative.x * speed
		_pitch -= event.relative.y * speed * _look_direction()
		_idle_time = 0.0
	elif event is InputEventMouseButton and event.pressed:
		match event.button_index:
			MOUSE_BUTTON_WHEEL_UP:
				distance -= zoom_step
			MOUSE_BUTTON_WHEEL_DOWN:
				distance += zoom_step
			MOUSE_BUTTON_LEFT:
				Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _process(delta: float) -> void:
	var look := Input.get_vector("cam_left", "cam_right", "cam_up", "cam_down")
	if look != Vector2.ZERO:
		var turn: float = stick_speed * Settings.read("stick_speed") * delta
		_yaw -= look.x * turn
		_pitch -= look.y * turn * 0.7 * _look_direction()
		_idle_time = 0.0
	else:
		_idle_time += delta

	distance += Input.get_axis("cam_zoom_in", "cam_zoom_out") * 6.0 * delta
	distance = clampf(distance, min_distance, max_distance)
	_pitch = clampf(_pitch, deg_to_rad(min_pitch_deg), deg_to_rad(max_pitch_deg))

	if Settings.read("recenter") and _idle_time > recenter_delay and _target.forward_speed() > 2.0:
		_yaw = lerp_angle(_yaw, _heading_yaw(), 1.0 - exp(-recenter_speed * delta))

	# Speed framing, eased so it never jumps when the car bumps or brakes.
	var speed := clampf(Vector2(_target.linear_velocity.x, _target.linear_velocity.z).length() / _target.max_speed, 0.0, 1.0)
	_speed_framing = lerpf(_speed_framing, speed, 1.0 - exp(-framing_response * delta))
	var framing := smoothstep(0.15, 1.0, _speed_framing)
	var travel := Vector3(_target.linear_velocity.x, 0.0, _target.linear_velocity.z)
	var ahead := travel.normalized() * look_ahead * framing if travel.length() > 0.5 else Vector3.ZERO

	# Stick to where the car is drawn this frame (between physics steps), so it
	# never trails behind. Only the height is softened, to calm suspension bounce.
	var follow_point := _target.get_global_transform_interpolated().origin + Vector3.UP * height_offset + ahead
	global_position = Vector3(
		follow_point.x,
		lerpf(global_position.y, follow_point.y, 1.0 - exp(-follow_sharpness * delta)),
		follow_point.z)
	rotation = Vector3(_pitch, _yaw, 0.0)
	_arm.spring_length = lerpf(_arm.spring_length, distance + speed_pull_back * framing, 1.0 - exp(-8.0 * delta))
	_camera.fov = _base_fov + speed_fov_widen * framing


## 1, or -1 when the player wants up and down swapped.
func _look_direction() -> float:
	return -1.0 if Settings.read("invert_look") else 1.0


## Yaw that puts the camera directly behind the car's nose.
func _heading_yaw() -> float:
	var nose := -_target.get_global_transform_interpolated().basis.z
	return atan2(-nose.x, -nose.z)
