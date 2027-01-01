class_name OrbitCamera
extends Node3D
## Third-person camera that orbits the car with the mouse or right stick.
## After a few seconds without camera input it drifts back behind the car.
## It can also show the car off while the game is paused (for the Tuning tab):
## closer, turning slowly round it, with the car to one side of the menu.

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
@export var speed_pull_back := 1.9     ## Extra distance at top speed (m).
@export var speed_fov_widen := 7.0     ## Extra field of view at top speed (degrees).
@export var look_ahead := 1.8          ## How far ahead of the car the view centres at top speed (m).
@export var framing_response := 1.2    ## How quickly the framing follows changes in speed.

@export_group("Showing the car")
@export var show_fov := 38.0
@export var show_width := 6.2          ## Metres across that should fit beside the menu.
@export var show_pitch_deg := -10.0
@export var show_turn := 0.16          ## Radians per second.

const FAST := 32.0                     ## Speed (m/s) where the framing is at its widest.

var shake := Vector2.ZERO              ## Set by CarDamage after a crash (m).

var _target: Car
var _yaw := 0.0
var _pitch := deg_to_rad(-15.0)
var _idle_time := 0.0
var _speed_framing := 0.0
var _base_fov := 65.0
# Where the camera is while following the car; showing it off starts from there.
var _follow_point := Vector3.ZERO
var _follow_length := 7.5
var _showing := false
var _show := 0.0                       # 0 = following the car, 1 = showing it off.
var _show_aside := 0.0
var _show_yaw := 0.0
var _show_pitch := 0.0
var _show_zoom := 1.0
var _show_idle := 0.0
var _show_light: OmniLight3D
var _show_glow := 0.0

@onready var _arm: SpringArm3D = $SpringArm3D
@onready var _camera: Camera3D = $SpringArm3D/Camera3D


func _ready() -> void:
	top_level = true
	_target = get_node(target_path)
	_arm.add_excluded_object(_target.get_rid())
	_follow_length = distance
	# Lights the car a little while it's being shown, when it's dark out.
	_show_light = OmniLight3D.new()
	_show_light.position = Vector3(-2.0, 2.2, -0.5)
	_show_light.omni_range = 16.0
	_show_light.omni_attenuation = 0.5
	_show_light.light_color = Color(1.0, 0.95, 0.88)
	_show_light.visible = false
	_camera.add_child(_show_light)
	add_to_group("settings")
	apply_settings()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	snap()


## Called at the start and whenever the player changes a setting.
func apply_settings() -> void:
	_base_fov = Settings.read("fov")
	_place()


## Shows the car off, or goes back to following it. `aside` is how far right of
## the middle of the screen it should sit (1 = the edge), `dark` how dark it is.
func show_car(on: bool, aside := 0.0, dark := 0.0) -> void:
	if on:
		_show_aside = aside
		_show_glow = dark
		# Has to keep moving while the game is paused.
		process_mode = Node.PROCESS_MODE_ALWAYS
		if not _showing:
			_show_yaw = _heading_yaw() + PI + 0.7 if _show == 0.0 else _show_yaw
			_show_pitch = deg_to_rad(show_pitch_deg)
			_show_zoom = 1.0
			_show_idle = INF
	_showing = on


## Jumps straight behind the car with no smoothing (used on spawn).
func snap() -> void:
	_yaw = _heading_yaw()
	_follow_point = _target.global_position + Vector3.UP * height_offset
	_place()


func _unhandled_input(event: InputEvent) -> void:
	if get_tree().paused:
		if _showing:
			_turn_show(event)
		return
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


## Dragging turns the car round while it's being shown; the wheel zooms.
func _turn_show(event: InputEvent) -> void:
	if event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
		_show_yaw -= event.relative.x * mouse_sensitivity * 2.5
		_show_pitch = clampf(_show_pitch - event.relative.y * mouse_sensitivity * 2.0, deg_to_rad(-60.0), deg_to_rad(8.0))
		_show_idle = 0.0
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_show_zoom = maxf(_show_zoom - 0.08, 0.55)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_show_zoom = minf(_show_zoom + 0.08, 1.4)


func _process(delta: float) -> void:
	if not get_tree().paused:
		_follow(delta)
	if _showing or _show > 0.0:
		_show = move_toward(_show, 1.0 if _showing else 0.0, delta / 0.9)
		_show_idle += delta
		var turn := Input.get_axis("cam_left", "cam_right")
		_show_yaw -= turn * stick_speed * delta
		if turn == 0.0 and _show_idle > 2.5:
			_show_yaw += show_turn * delta
	_place()
	if not _showing and _show == 0.0:
		process_mode = Node.PROCESS_MODE_INHERIT


## Puts the camera where it belongs: following the car, showing it off, or
## somewhere on the way from one to the other.
func _place() -> void:
	var t := smoothstep(0.0, 1.0, _show)
	var at := _follow_point
	var length := _follow_length
	var offset := shake
	if t > 0.0:
		# Far enough back for the whole car to fit in the space beside the menu.
		var view := get_viewport().get_visible_rect().size
		var half_width := tan(deg_to_rad(show_fov * 0.5)) * view.x / maxf(view.y, 1.0)
		var away := clampf(show_width * 0.5 / (half_width * maxf(1.0 - _show_aside, 0.2)), 5.0, 16.0) * _show_zoom
		at = at.lerp(_target.get_global_transform_interpolated().origin + Vector3.UP * 0.25, t)
		length = lerpf(length, away, t)
		offset = offset.lerp(Vector2(-_show_aside * half_width * away, 0.0), t)
	global_position = at
	rotation = Vector3(lerp_angle(_pitch, _show_pitch, t), lerp_angle(_yaw, _show_yaw, t), 0.0)
	_arm.spring_length = length
	_camera.fov = lerpf(_base_fov + speed_fov_widen * smoothstep(0.15, 1.0, _speed_framing), show_fov, t)
	_camera.h_offset = offset.x
	_camera.v_offset = offset.y
	_show_light.visible = t * _show_glow > 0.0
	_show_light.light_energy = 1.6 * t * _show_glow


func _follow(delta: float) -> void:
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
	var speed := clampf(Vector2(_target.linear_velocity.x, _target.linear_velocity.z).length() / FAST, 0.0, 1.0)
	_speed_framing = lerpf(_speed_framing, speed, 1.0 - exp(-framing_response * delta))
	var framing := smoothstep(0.15, 1.0, _speed_framing)
	var travel := Vector3(_target.linear_velocity.x, 0.0, _target.linear_velocity.z)
	var ahead := travel.normalized() * look_ahead * framing if travel.length() > 0.5 else Vector3.ZERO

	# Stick to where the car is drawn this frame (between physics steps), so it
	# never trails behind. Only the height is softened, to calm suspension bounce.
	var wanted := _target.get_global_transform_interpolated().origin + Vector3.UP * height_offset + ahead
	_follow_point = Vector3(
		wanted.x,
		lerpf(_follow_point.y, wanted.y, 1.0 - exp(-follow_sharpness * delta)),
		wanted.z)
	_follow_length = lerpf(_follow_length, distance + speed_pull_back * framing, 1.0 - exp(-8.0 * delta))


## 1, or -1 when the player wants up and down swapped.
func _look_direction() -> float:
	return -1.0 if Settings.read("invert_look") else 1.0


## Yaw that puts the camera directly behind the car's nose.
func _heading_yaw() -> float:
	var nose := -_target.get_global_transform_interpolated().basis.z
	return atan2(-nose.x, -nose.z)
