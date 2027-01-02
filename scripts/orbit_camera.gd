class_name OrbitCamera
extends Node3D
## Third-person camera that orbits the car with the mouse or right stick.
## After a few seconds without camera input it drifts back behind the car.
## It can also show the car off while the game is paused (for the Tuning tab):
## closer, turning slowly round it, with the car to one side of the menu. For
## the engine it moves in over the open hood instead, and for the interior it
## looks in through the open door.
##
## C / the right stick sits the player in the driver's seat instead. Looking
## round works the same there.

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
@export var show_pitch_deg := -10.0
@export var show_turn := 0.16          ## Radians per second.

@export_group("Inside")
@export var inside_fov := 68.0
@export var inside_pitch_deg := -7.0   ## Where the driver looks by default.

## Where to look at the engine from, laid out like CarInterior.SPOTS.
const ENGINE := [Vector3(0.0, 0.16, -1.3), 2.95, 207.0, -37.0]
const MOST_TURN := 2.75                ## How far round the driver can look (radians).
const FAST := 32.0                     ## Speed (m/s) where the framing is at its widest.

var shake := Vector2.ZERO              ## Set by CarDamage after a crash (m).
var inside := false                    ## The player is in the driver's seat.
var scenic := false                    ## Shows the land as much as the car (the main menu).
var atmosphere: Atmosphere             ## Where the sun is, to show the car from its bright side.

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
var _far := 0.0                        # Eases to 1 while it's scenic.
var _show := 0.0                       # 0 = following the car, 1 = showing it off.
var _show_aside := 0.0
var _show_yaw := 0.0
var _show_pitch := 0.0
var _show_zoom := 1.0
var _show_idle := 0.0
var _part := ""                        # "engine" or "cabin" when that's shown rather than the whole car.
var _close := 0.0                      # 0 = the whole car, 1 = the part.
var _spot: Array = ENGINE              # What the camera is closing in on.
var _spot_at := Vector3.ZERO           # Eased, so it glides from one part to the next.
var _spot_width := 2.95
var _turned := 0.0                     # How much of making room for the menu is done by turning.
var _in := 0.0                         # 0 = outside, 1 = in the driver's seat.
var _look := Vector2.ZERO              # Where the driver looks: round and up (radians).
var _looks_at: Variant = null          # A part the driver is being shown (Vector3).
var _eye_at := CabinLayout.EYE         # Eased.
var _in_zoom := 0.0                    # Degrees.
var _show_light: OmniLight3D
var _show_glow := 0.0

@onready var _arm: SpringArm3D = $SpringArm3D
@onready var _camera: Camera3D = $SpringArm3D/Camera3D


func _ready() -> void:
	top_level = true
	_target = get_node(target_path)
	_arm.add_excluded_object(_target.get_rid())
	_arm.collision_mask |= 1 << (World.WATER_LAYER - 1)
	_follow_length = distance
	# Lights the car a little while it's being shown, when it's dark out.
	_show_light = OmniLight3D.new()
	_show_light.position = Vector3(-2.0, 2.2, -0.5)
	_show_light.omni_range = 16.0
	_show_light.omni_attenuation = 0.5
	_show_light.light_color = Color(1.0, 0.95, 0.88)
	_show_light.visible = false
	_camera.add_child(_show_light)
	_look.y = deg_to_rad(inside_pitch_deg)
	(_target.get_node("Interior") as CarInterior).changed.connect(_on_interior_changed)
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
## `part` moves in on the "engine" or the "cabin".
func show_car(on: bool, aside := 0.0, dark := 0.0, part := "") -> void:
	if part != _part:
		_part = part
		_show_zoom = 1.0
		_show_idle = INF
		_looks_at = null
		if part:
			_spot = ENGINE if part == "engine" else CarInterior.spot("cabin_glow")
			if _close == 0.0:
				_spot_at = _spot[0]
				_spot_width = _spot[1]
	if not on and inside:
		_look_ahead()
	if on:
		_show_aside = aside
		_show_glow = dark
		# Has to keep moving while the game is paused.
		process_mode = Node.PROCESS_MODE_ALWAYS
		if not _showing:
			_show_yaw = _front_yaw() if _show == 0.0 else _show_yaw
			_show_pitch = deg_to_rad(show_pitch_deg)
			_show_zoom = 1.0
			_show_idle = INF
	_showing = on


## The player has swapped something in the cabin: turn to it.
func _on_interior_changed(key: String) -> void:
	if not _showing or _part != "cabin":
		return
	_spot = CarInterior.spot(key)
	_looks_at = _spot[4] if _spot.size() > 4 else _spot[0]
	_show_idle = INF
	_show_zoom = 1.0


## Gets in or out of the car.
func change_view() -> void:
	inside = not inside
	_look_ahead()
	if inside:
		_in_zoom = 0.0
	else:
		_yaw = _heading_yaw()


func _look_ahead() -> void:
	_looks_at = null
	_look = Vector2(0.0, deg_to_rad(inside_pitch_deg))


## Shows the land from here on, with no gliding there.
func open_scenic(aside: float, dark: float) -> void:
	scenic = true
	show_car(true, aside, dark)
	_show = 1.0
	_far = 1.0


## Jumps straight behind the car with no smoothing (used on spawn).
func snap() -> void:
	_yaw = _heading_yaw()
	_show_yaw = _front_yaw()
	_follow_point = _target.global_position + Vector3.UP * height_offset
	_place()


func _unhandled_input(event: InputEvent) -> void:
	if get_tree().paused:
		if _showing:
			_turn_show(event)
		return
	if event.is_action_pressed("change_view"):
		change_view()
	elif event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var speed: float = mouse_sensitivity * Settings.read("mouse_speed")
		_turn(event.relative * speed)
	elif event is InputEventMouseButton and event.pressed:
		match event.button_index:
			MOUSE_BUTTON_WHEEL_UP:
				_zoom(-1.0)
			MOUSE_BUTTON_WHEEL_DOWN:
				_zoom(1.0)
			MOUSE_BUTTON_LEFT:
				Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


## Looks round, from wherever the camera is now.
func _turn(by: Vector2) -> void:
	by.y *= _look_direction()
	_idle_time = 0.0
	if inside:
		_looks_at = null
		_look.x = clampf(_look.x - by.x, -MOST_TURN, MOST_TURN)
		_look.y = clampf(_look.y - by.y, -1.15, 0.8)
	else:
		_yaw -= by.x
		_pitch -= by.y


func _zoom(steps: float) -> void:
	if inside:
		_in_zoom = clampf(_in_zoom + steps * 4.0, -34.0, 14.0)
	else:
		distance += steps * zoom_step


## Dragging turns the car round while it's being shown; the wheel zooms.
func _turn_show(event: InputEvent) -> void:
	if _part == "cabin" and inside:
		if event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
			_turn(event.relative * mouse_sensitivity * 1.5 * Vector2(1.0, _look_direction()))
		elif event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			_zoom(-1.0 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0)
		return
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
		_far = move_toward(_far, 1.0 if scenic else 0.0, delta / 1.2)
		var turn := Input.get_axis("cam_left", "cam_right")
		if turn != 0.0 and _part == "cabin" and inside:
			_turn(Vector2(turn * stick_speed * delta, 0.0))
		elif turn != 0.0:
			_show_yaw -= turn * stick_speed * delta
			_show_idle = 0.0
		_close = move_toward(_close, 1.0 if _part and _showing else 0.0, delta / 1.1)
		# Sliding aside would put the open door in the way.
		_turned = move_toward(_turned, 1.0 if _part == "cabin" else 0.0, delta / 0.8)
		if _part:
			var glide := 1.0 - exp(-4.0 * delta)
			_spot_at = _spot_at.lerp(_spot[0], glide)
			_spot_width = lerpf(_spot_width, _spot[1], glide)
		if _show_idle > 2.5:
			if _part:
				# The open hood or door only shows what's behind it from one side, so sway there.
				var sway := 0.3 if _part == "engine" else 0.1
				var yaw := _heading_yaw() + deg_to_rad(_spot[2]) + sin(Time.get_ticks_msec() * 0.00035) * sway
				var ease_in := 1.0 - exp(-3.0 * delta)
				_show_yaw = lerp_angle(_show_yaw, yaw, ease_in)
				_show_pitch = lerpf(_show_pitch, deg_to_rad(_spot[3]), ease_in)
			else:
				_show_yaw += show_turn * lerpf(1.0, 0.3, _far) * delta
				if _close > 0.0:
					_show_pitch = lerpf(_show_pitch, deg_to_rad(show_pitch_deg), 1.0 - exp(-3.0 * delta))
	# Everything but the cabin is shown from outside, so get out for that.
	var seated := inside and (not _showing or _part == "cabin")
	_in = move_toward(_in, 1.0 if seated else 0.0, delta / 0.55)
	(_target.get_node("EngineSound") as EngineSound).inside = _in
	(_target.get_node("TireSound") as TireSound).inside = _in
	(_target.get_node("Interior") as CarInterior).inside = _in
	if _looks_at != null:
		_show_driver(delta)
	_place()
	if not _showing and _show == 0.0:
		_close = 0.0
		process_mode = Node.PROCESS_MODE_INHERIT


## Puts the camera where it belongs: following the car, showing it off, or
## somewhere on the way from one to the other.
func _place() -> void:
	var t := smoothstep(0.0, 1.0, _show)
	var at := _follow_point
	var length := _follow_length
	var offset := shake
	var aside := 0.0
	if t > 0.0:
		# Far enough back for the whole car to fit in the space beside the menu.
		var view := get_viewport().get_visible_rect().size
		var half_width := tan(deg_to_rad(show_fov * 0.5)) * view.x / maxf(view.y, 1.0)
		var close := smoothstep(0.0, 1.0, _close)
		var away := clampf(CarSpecs.now().show_width * 0.5 / (half_width * maxf(1.0 - _show_aside, 0.2)), 5.0, 16.0)
		away = lerpf(away, clampf(_spot_width * 0.5 / (half_width * maxf(1.0 - _show_aside, 0.2)), 0.7, 7.0), close) * _show_zoom
		var back := smoothstep(0.0, 1.0, _far)
		away *= lerpf(1.0, 1.75, back)
		var car := _target.get_global_transform_interpolated()
		at = at.lerp((car.origin + Vector3.UP * lerpf(0.25, 0.9, back)).lerp(car * _spot_at, close), t)
		length = lerpf(length, away, t)
		var turn := smoothstep(0.0, 1.0, _turned)
		offset = offset.lerp(Vector2(-_show_aside * half_width * away * (1.0 - turn), 0.0), t)
		aside = atan(_show_aside * half_width) * turn * t
	var turned := Basis.from_euler(Vector3(lerp_angle(_pitch, _show_pitch, t), lerp_angle(_yaw, _show_yaw, t), 0.0))
	var fov := lerpf(_base_fov + speed_fov_widen * smoothstep(0.15, 1.0, _speed_framing), show_fov, t)
	if _in > 0.0:
		# Fixed to the car, so the cabin stays put and the world moves.
		var s := smoothstep(0.0, 1.0, _in)
		var car := _target.get_global_transform_interpolated().orthonormalized()
		_eye_at = _eye_at.lerp(_eye(), 1.0 - exp(-6.0 * get_process_delta_time()))
		at = at.lerp(car * _eye_at, s)
		turned = turned.slerp(car.basis * Basis.from_euler(Vector3(_look.y, _look.x, 0.0)), s).orthonormalized()
		length = lerpf(length, 0.0, s)
		fov = lerpf(fov, inside_fov + _base_fov - 65.0 + _in_zoom, s)
		offset = offset.lerp(shake * 0.3, s)
		aside *= 1.0 - s
	global_transform = Transform3D(turned, at)
	_arm.spring_length = length
	_camera.fov = fov
	_camera.rotation.y = aside
	_camera.h_offset = offset.x
	_camera.v_offset = offset.y
	_show_light.visible = t * _show_glow * (1.0 - _in) > 0.0
	_show_light.light_energy = 1.6 * t * _show_glow


func _follow(delta: float) -> void:
	var look := Input.get_vector("cam_left", "cam_right", "cam_up", "cam_down")
	if look != Vector2.ZERO:
		var turn: float = stick_speed * Settings.read("stick_speed") * delta
		_turn(Vector2(look.x, look.y * 0.7) * turn)
	else:
		_idle_time += delta

	if not (_target.get_node("Winch") as Winch).is_hooked():
		_zoom(Input.get_axis("cam_zoom_in", "cam_zoom_out") * 7.5 * delta)
	distance = clampf(distance, min_distance, max_distance)
	_pitch = clampf(_pitch, deg_to_rad(min_pitch_deg), deg_to_rad(max_pitch_deg))

	if Settings.read("recenter") and _idle_time > recenter_delay and _target.forward_speed() > 2.0:
		var back := 1.0 - exp(-recenter_speed * delta)
		_yaw = lerp_angle(_yaw, _heading_yaw(), back)
		if inside:
			_look = _look.lerp(Vector2(0.0, deg_to_rad(inside_pitch_deg)), back * 1.6)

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


## The driver's eyes, in the car's space. Looking far round, they lean past the seat.
func _eye() -> Vector3:
	var round_back := smoothstep(1.3, 2.4, absf(_look.x))
	var eye := CabinLayout.EYE + Vector3(0.17 * round_back, 0.0, -0.06 * round_back)
	if _looks_at == null:
		return eye
	return _spot[5] if _spot.size() > 5 else eye + (_looks_at as Vector3 - eye).limit_length(0.06)


## Turns the driver's head until the part sits in the space beside the menu.
func _show_driver(delta: float) -> void:
	var to: Vector3 = (_looks_at as Vector3) - _eye_at
	var view := get_viewport().get_visible_rect().size
	var half_width := tan(deg_to_rad(_camera.fov * 0.5)) * view.x / maxf(view.y, 1.0)
	var wanted := Vector2(atan2(-to.x, -to.z) + atan(_show_aside * half_width), atan2(to.y, Vector2(to.x, to.z).length()))
	wanted = Vector2(clampf(wanted.x, -MOST_TURN, MOST_TURN), clampf(wanted.y, -1.15, 0.8))
	_look = _look.lerp(wanted, 1.0 - exp(-4.5 * delta))


## 1, or -1 when the player wants up and down swapped.
func _look_direction() -> float:
	return -1.0 if Settings.read("invert_look") else 1.0


## Yaw that puts the camera directly behind the car's nose.
## Looks at the car's face from a little to one side: the one the sun is on.
func _front_yaw() -> float:
	var front := _heading_yaw() + PI
	var sun := atmosphere.sun_direction() if atmosphere else Vector3.DOWN
	var other := front - 0.7
	front += 0.7
	if sun.y > -0.1 and Vector2(sin(other), cos(other)).dot(Vector2(sun.x, sun.z)) > Vector2(sin(front), cos(front)).dot(Vector2(sun.x, sun.z)):
		return other
	return front


func _heading_yaw() -> float:
	var nose := -_target.get_global_transform_interpolated().basis.z
	return atan2(-nose.x, -nose.z)
