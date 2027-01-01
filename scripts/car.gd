class_name Car
extends RigidBody3D
## Raycast-suspension off-roader. Reads the pedals and steering, asks the
## Drivetrain what the engine delivers, then lets each Wheel child push the
## body. All four wheels are driven (4x4).

@export_group("Pedals")
@export var brake_force := 13500.0
@export var throttle_speed := 4.0    ## How quickly the throttle opens, so a key isn't a hammer (per second).

@export_group("Steering")
@export var steer_speed := 3.5       ## How quickly the wheels turn toward the input (per second).

@export_group("Handling")
@export var center_of_mass_offset := Vector3(0.0, -0.4, 0.0)
@export var air_drag := 0.72         ## Of a tall, square car (N per (m/s)²).

@export_group("Recovery")
@export var flip_recover_delay := 2.0 ## Seconds upside-down before the car rights itself.
@export var recover_height := 1.5
@export var kill_height := -60.0

var wheels: Array[Wheel] = []
var spawn_transform := Transform3D.IDENTITY
var surface_grip := 1.0 ## Multiplies tyre grip; weather lowers it slightly when wet.
var distance_driven := 0.0 ## Metres driven on the ground this session.
var power := 1.0           ## Engine health: 1 = fine, 0 = the engine has died.
var drivetrain := Drivetrain.new()
var wrecked := false       ## Done for: no driving, and R asks for a fresh car instead.

var _steer := 0.0
var _throttle := 0.0
var _last_speed := 0.0
var _gaining := 0.0                 # Forward acceleration, smoothed (m/s²).
var _flipped_time := 0.0
var _recovering := false
var _headlights_on := false
var _recover_tween: Tween

var _brake_glow := 0.0

@onready var _beams: Array[SpotLight3D] = [$BeamL, $BeamR]
@onready var _lamp_material := ($HeadlightL as MeshInstance3D).get_active_material(0) as StandardMaterial3D
@onready var _tail_material := ($TailLights as MeshInstance3D).get_active_material(0) as StandardMaterial3D


## Furthest the front wheels turn at each speed: [m/s, degrees]. Any more and
## they'd only slide.
const STEERING := [[0.0, 34.0], [12.0, 20.0], [20.0, 11.0], [30.0, 6.0], [45.0, 3.4], [65.0, 2.2]]
const STANDARD_MASS := 1500.0
const REVERSE_SPEED := 9.0            ## Where the throttle eases off when backing up (m/s).


func _ready() -> void:
	center_of_mass_mode = CENTER_OF_MASS_MODE_CUSTOM
	add_to_group("settings")
	apply_settings()
	for child in get_children():
		if child is Wheel:
			wheels.append(child)
	spawn_transform = global_transform
	# Everything else can read what's fitted now that the wheels are known.
	get_tree().call_group.call_deferred("settings", "apply_settings")


## Fits the engine and gearbox from the Tuning tab, and what they and the skid
## plates weigh. A heavier engine makes the nose heavier.
func apply_settings() -> void:
	drivetrain.fit()
	var plates: float = CarStyle.skid_plate_mass()
	mass = STANDARD_MASS + drivetrain.mass + plates
	center_of_mass = center_of_mass_offset + Vector3(0.0, 0.0, -1.1 * drivetrain.mass / mass)


func _physics_process(delta: float) -> void:
	if _recovering or freeze:
		drivetrain.step(0.0, 0, true, 0.0, 0.0, 0.0, mass, delta)
		return

	var speed := forward_speed()
	var accel := Input.get_action_strength("accelerate")
	var back := Input.get_action_strength("brake")
	if wrecked:
		# With only the gearbox gone the engine still revs, but that's all.
		accel = accel if drivetrain.broken and power > 0.0 else 0.0
		back = 0.0

	if Input.is_action_just_pressed("shift_up"):
		drivetrain.shift(1)
	if Input.is_action_just_pressed("shift_down"):
		drivetrain.shift(-1)
	if Input.is_action_just_pressed("low_range"):
		drivetrain.toggle_low(speed)

	# One pedal brakes when moving the other way, and drives otherwise.
	var drive := 0.0
	var braking := 0.0
	if accel > 0.0:
		if speed < -1.0:
			braking = accel
		else:
			drive += accel
	if back > 0.0:
		if speed > 1.0:
			braking = maxf(braking, back)
		else:
			drive -= back
	if Input.is_action_pressed("handbrake"):
		braking = 1.0
	var hold := accel < 0.05 and back < 0.05 and absf(speed) < 1.0

	if drive < 0.0:
		drive *= clampf((REVERSE_SPEED + speed) / 2.0, 0.0, 1.0)
	_throttle = move_toward(_throttle, absf(drive), (throttle_speed if absf(drive) > _throttle else 9.0) * delta)
	_gaining = lerpf(_gaining, (speed - _last_speed) / delta, 1.0 - exp(-6.0 * delta))
	_last_speed = speed
	var turning := 0.0
	for wheel in wheels:
		turning += wheel.turning() / wheels.size()
	drivetrain.power = power
	var torque := drivetrain.step(_throttle, signi(roundi(signf(drive))), hold, turning, speed / wheels[0].radius, _gaining, mass, delta)
	# Part of the push goes into spinning up the flywheel along with the car.
	var inertia := drivetrain.felt_inertia()
	var radius := wheels[0].radius
	var drive_per_wheel := torque / radius / wheels.size() * mass / (mass + inertia / (radius * radius))
	var brake_per_wheel := brake_force * braking / wheels.size()

	# Steering gets gentler as speed rises.
	var steer_input := 0.0 if wrecked else Input.get_axis("steer_left", "steer_right")
	_steer = move_toward(_steer, steer_input, steer_speed * delta)
	var steer_angle := deg_to_rad(_steering_lock(absf(speed))) * _steer

	for wheel in wheels:
		if wheel.steers:
			wheel.rotation.y = -steer_angle
		wheel.simulate(self, drive_per_wheel, brake_per_wheel, hold, drivetrain.spin_inertia() / wheels.size(), delta)

	# Tail lights: soft when the headlights are on, bright while braking.
	_brake_glow = move_toward(_brake_glow, 1.0 if braking > 0.05 else 0.0, delta * 10.0)
	_tail_material.emission_energy_multiplier = lerpf(1.2 if _headlights_on else 0.3, 3.0, _brake_glow)

	apply_central_force(-linear_velocity * linear_velocity.length() * air_drag)
	if grounded_wheel_count() > 0:
		distance_driven += Vector2(linear_velocity.x, linear_velocity.z).length() * delta

	_check_flip(delta)
	if Input.is_action_just_pressed("reset_car") and not wrecked:
		recover()
	if global_position.y < kill_height:
		place(spawn_transform)


func _steering_lock(speed: float) -> float:
	for i in STEERING.size() - 1:
		if speed < STEERING[i + 1][0]:
			return lerpf(STEERING[i][1], STEERING[i + 1][1], inverse_lerp(STEERING[i][0], STEERING[i + 1][0], speed))
	return STEERING[-1][1]


## Speed along the car's nose (m/s). Negative when reversing.
func forward_speed() -> float:
	return -global_basis.z.dot(linear_velocity)


func grounded_wheel_count() -> int:
	var count := 0
	for wheel in wheels:
		if wheel.grounded:
			count += 1
	return count


## Fades the headlights on or off.
func set_headlights(on: bool) -> void:
	if on == _headlights_on:
		return
	_headlights_on = on
	# Also while paused, so choosing a time of day in the menu shows them.
	var tween := create_tween().set_parallel().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	for beam in _beams:
		tween.tween_property(beam, "light_energy", 5.0 if on else 0.0, 0.8)
	tween.tween_property(_lamp_material, "emission_energy_multiplier", 4.0 if on else 0.6, 0.8)


## Teleports the car and makes this its respawn point.
func place(xform: Transform3D) -> void:
	# A teleport cancels any recovery that was under way.
	if _recover_tween:
		_recover_tween.kill()
		_recover_tween = null
	if _recovering:
		_recovering = false
		_flipped_time = 0.0
		freeze = false
	spawn_transform = xform
	global_transform = xform
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	reset_physics_interpolation()


## Moves the car when the world re-centres itself (floating origin).
func shift_origin(offset: Vector3) -> void:
	global_position -= offset
	spawn_transform.origin -= offset
	for wheel in wheels:
		wheel.shift_origin(offset)
	reset_physics_interpolation()


func is_recovering() -> bool:
	return _recovering


## Gently lifts the car and turns it upright, keeping the way it was facing.
func recover() -> void:
	if _recovering:
		return
	_recovering = true
	freeze_mode = FREEZE_MODE_KINEMATIC
	freeze = true
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO

	var heading := -global_basis.z
	heading.y = 0.0
	if heading.length() < 0.1:
		heading = global_basis.y
		heading.y = 0.0
	if heading.length() < 0.1:
		heading = Vector3.FORWARD

	var ground_y := _ground_height_below(global_position)
	var target_position := Vector3(global_position.x, ground_y + recover_height, global_position.z)
	var from := global_transform
	var to := Transform3D(Basis.looking_at(heading.normalized(), Vector3.UP), target_position)

	_recover_tween = create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	_recover_tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_recover_tween.tween_method(func(t: float) -> void: global_transform = from.interpolate_with(to, t), 0.0, 1.0, 1.4)
	_recover_tween.tween_callback(_end_recover)


func _end_recover() -> void:
	_recover_tween = null
	freeze = false
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	_flipped_time = 0.0
	_recovering = false


func _check_flip(delta: float) -> void:
	if wrecked:
		return
	var upright := global_basis.y.dot(Vector3.UP)
	if upright < 0.3 and linear_velocity.length() < 3.0:
		_flipped_time += delta
		if _flipped_time > flip_recover_delay:
			recover()
	else:
		_flipped_time = 0.0


func _ground_height_below(point: Vector3) -> float:
	var query := PhysicsRayQueryParameters3D.create(point + Vector3.UP * 300.0, point + Vector3.DOWN * 200.0)
	query.exclude = [get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	return hit.position.y if hit else point.y
