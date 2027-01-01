class_name Car
extends RigidBody3D
## Raycast-suspension off-roader. Reads the pedals and steering, asks the
## Drivetrain what the engine delivers, then lets each Wheel child push the
## body. All four wheels are driven (4x4): the two axles turn together, and each
## has a differential that decides how its two wheels share the work.

@export_group("Pedals")
@export var brake_force := 13500.0
@export var throttle_speed := 4.0    ## How quickly the throttle opens, so a key isn't a hammer (per second).

@export_group("Steering")
@export var steer_speed := 3.5       ## How quickly the wheels turn toward the input (per second).

@export_group("Handling")
@export var center_of_mass_offset := Vector3(0.0, -0.4, 0.0)
@export var air_drag := 0.72         ## Of a tall, square car (N per (m/s)²).

@export_group("Recovery")
@export var flip_recover_delay := 2.0 ## Seconds upside-down before the car rights itself (Chill mode only).
@export var recover_height := 1.2
@export var kill_height := -60.0

signal righting                                 ## Wants the screen dark for a moment, then set_upright().
signal replaced                                ## It's another car now.
signal engine_switched                         ## The player turned the engine on or off.
signal low_switched(worked: bool)              ## The player reached for low range.
signal diff_switched(axle: int, worked: bool)  ## The player reached for a diff lock.

var wheels: Array[Wheel] = []    ## Front left, front right, rear left, rear right.
var spawn_transform := Transform3D.IDENTITY
var surface_grip := 1.0 ## Multiplies tyre grip; weather lowers it slightly when wet.
var distance_driven := 0.0 ## Metres driven on the ground this session.
var power := 1.0           ## Engine health: 1 = fine, 0 = the engine has died.
var drivetrain := Drivetrain.new()
## Given a spot, returns where the car can really be put down (scene space). Set by Wading.
var footing := Callable()
var wrecked := false       ## Done for: no driving until it has been repaired.

## Where the pedals and the handbrake are, for the interior (0..1).
var gas_pedal := 0.0
var brake_pedal := 0.0
var handbrake_pulled := false

var _steer := 0.0
var _throttle := 0.0
var _last_speed := 0.0
var _gaining := 0.0                 # Forward acceleration, smoothed (m/s²).
var _flipped_time := 0.0
var _weight := Vector3.ZERO            # Where the weight is while the car is on its wheels.
var _tires: Array[CollisionShape3D] = []  # Solid only while it's rolling over.
var _recovering := false
var _headlights_on := false
var _when_dark := Callable()

var _brake_glow := 0.0
var _id := ""                          # Which car this is (see CarSpecs).
var _key_held := false                 # The starter turns for as long as the key is held.
var _held := 0.0                       # How long the stick has been pressed to switch the engine.

@onready var _winch: Winch = $Winch
@onready var _beams: Array[SpotLight3D] = [$BeamL, $BeamR]
@onready var _lamp_material := ($HeadlightL as MeshInstance3D).get_active_material(0) as StandardMaterial3D
@onready var _tail_material := ($TailLights as MeshInstance3D).get_active_material(0) as StandardMaterial3D


## The weight sits low, for good handling. That low, the car would also roll back
## onto its wheels from any side, so once it's over this far (as the cosine of the
## angle: about 55 degrees, and fully by 80) the weight moves up to here (m).
const TIPS_FROM := 0.57
const TIPS_BY := 0.17
const TIPPED_WEIGHT := 0.05

## Furthest the front wheels turn at each speed: [m/s, degrees]. Any more and
## they'd only slide.
const STEERING := [[0.0, 34.0], [12.0, 20.0], [20.0, 11.0], [30.0, 6.0], [45.0, 3.4], [65.0, 2.2]]
const STANDS := 0.93                  ## Roughly how high the car's middle is over the ground (m).
const HOLD_TO_SWITCH := 0.45          ## With a controller (s).
const REVERSE_SPEED := 9.0            ## Where the throttle eases off when backing up (m/s).


func _ready() -> void:
	center_of_mass_mode = CENTER_OF_MASS_MODE_CUSTOM
	add_to_group("settings")
	apply_settings()
	for child in get_children():
		if child is Wheel:
			wheels.append(child)
			var tire := CollisionShape3D.new()
			tire.shape = CylinderShape3D.new()
			tire.shape.radius = child.radius * 0.97
			tire.shape.height = child.width
			tire.rotation.z = PI * 0.5
			tire.disabled = true
			_tires.append(tire)
	for tire in _tires:
		add_child(tire)
	spawn_transform = global_transform
	# Everything else can read what's fitted now that the wheels are known.
	get_tree().call_group.call_deferred("settings", "apply_settings")


## Fits the engine and gearbox from the Tuning tab, and what they and the skid
## plates weigh. A heavier engine makes the nose heavier.
func apply_settings() -> void:
	if _id != Settings.read("car"):
		_become(Settings.read("car"))
	drivetrain.fit()
	var plates: float = CarStyle.skid_plate_mass()
	mass = CarSpecs.now().mass + drivetrain.mass + plates
	_weight = center_of_mass_offset + Vector3(0.0, 0.0, CarSpecs.now().weight - 1.1 * drivetrain.mass / mass)
	_tip()


## Turns into another car: as long as that one is, and standing where this one was.
## The models are swapped by whatever wears them, as with any other setting.
func _become(id: String) -> void:
	var first := _id == ""
	_id = id
	var specs := CarSpecs.now()
	for wheel: Wheel in [$WheelRL, $WheelRR]:
		wheel.position.z = specs.rear_axle
	var body := ($BodyShape as CollisionShape3D)
	(body.shape as BoxShape3D).size.z = specs.tail + 0.015 - CarSpecs.NOSE
	body.position.z = (specs.tail + 0.015 + CarSpecs.NOSE) * 0.5
	var cabin := ($CabinShape as CollisionShape3D)
	(cabin.shape as BoxShape3D).size.z = specs.cabin.y - specs.cabin.x
	cabin.position.z = (specs.cabin.x + specs.cabin.y) * 0.5
	var spare: Transform3D = specs.spare
	($SpareWheel as Node3D).transform = Transform3D(spare.basis * Basis.from_scale(Vector3.ONE * 0.85), spare.origin)
	if first:
		return
	_winch.stow()
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	replaced.emit()
	if not _recovering:
		_stand(STANDS)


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

	_listen_for_engine(delta)
	if Input.is_action_just_pressed("shift_up"):
		drivetrain.shift(1)
	if Input.is_action_just_pressed("shift_down"):
		drivetrain.shift(-1)
	if Input.is_action_just_pressed("low_range"):
		low_switched.emit(drivetrain.toggle_low(speed))
	for axle in 2:
		if Input.is_action_just_pressed("lock_front" if axle == 0 else "lock_rear"):
			diff_switched.emit(axle, drivetrain.toggle_diff(axle))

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
	gas_pedal = absf(drive)
	brake_pedal = braking
	handbrake_pulled = Input.is_action_pressed("handbrake")
	if handbrake_pulled:
		braking = 1.0
	# Standing still it's parked, unless the winch is moving it.
	var coasting := accel < 0.05 and back < 0.05
	var hold := coasting and absf(speed) < 1.0 and not _winch.is_pulling()

	if drive < 0.0:
		drive *= clampf((REVERSE_SPEED + speed) / 2.0, 0.0, 1.0)
	_throttle = move_toward(_throttle, absf(drive), (throttle_speed if absf(drive) > _throttle else 9.0) * delta)
	_gaining = lerpf(_gaining, (speed - _last_speed) / delta, 1.0 - exp(-6.0 * delta))
	_last_speed = speed
	var turning := 0.0
	for wheel in wheels:
		turning += wheel.turning() / wheels.size()
	drivetrain.power = power
	var torque := drivetrain.step(_throttle, signi(roundi(signf(drive))), hold or (coasting and _winch.is_pulling()), turning, speed / wheels[0].radius, _gaining, mass, delta)
	# Part of the push goes into spinning up the flywheel along with the car.
	var inertia := drivetrain.felt_inertia()
	var radius := wheels[0].radius
	var shares := _share_out(torque / radius * mass / (mass + inertia / (radius * radius)))
	var brake_per_wheel := brake_force * braking / wheels.size()

	# Steering gets gentler as speed rises.
	var steer_input := 0.0 if wrecked else Input.get_axis("steer_left", "steer_right")
	# Bent front wheels make it heavy, and it won't turn all the way.
	var bend := (wheels[0].bent() + wheels[1].bent()) * 0.5
	_steer = move_toward(_steer, steer_input, steer_speed * (1.0 - 0.6 * bend) * delta)
	var steer_angle := deg_to_rad(_steering_lock(absf(speed))) * _steer * (1.0 - 0.35 * bend)

	for i in wheels.size():
		var wheel := wheels[i]
		if wheel.steers:
			wheel.rotation.y = -steer_angle
		wheel.simulate(self, shares[i], brake_per_wheel, hold, 0.0 if hold else _scrub(i), drivetrain.spin_inertia() / wheels.size(), delta)
		if not wheel.grounded and shares[i] == 0.0 and brake_per_wheel == 0.0:
			wheel.turn_with(speed / radius, delta)
	for axle in 2:
		if drivetrain.diff_locked[axle]:
			wheels[axle * 2].lock_to(wheels[axle * 2 + 1])

	# Tail lights: soft when the headlights are on, bright while braking.
	_brake_glow = move_toward(_brake_glow, 1.0 if braking > 0.05 else 0.0, delta * 10.0)
	_tail_material.emission_energy_multiplier = lerpf(1.2 if _headlights_on else 0.3, 3.0, _brake_glow)

	apply_central_force(-linear_velocity * linear_velocity.length() * air_drag)
	if grounded_wheel_count() > 0:
		distance_driven += Vector2(linear_velocity.x, linear_velocity.z).length() * delta

	_check_flip(delta)
	if global_position.y < kill_height:
		place(spawn_transform)


## One press turns the engine off. To start it, the key has to be held until it
## catches. A controller's stick is held for both, and then does the rest by itself.
func _listen_for_engine(delta: float) -> void:
	if _key_held and not Input.is_action_pressed("engine"):
		_key_held = false
		if drivetrain.cranking > 0.0:
			drivetrain.stop_cranking()
			get_tree().call_group("hud", "tell", ["Hold V until the engine starts."], Settings.accent())
	_held = _held + delta if Input.is_action_pressed("engine_hold") else 0.0
	var key := Input.is_action_just_pressed("engine")
	if key or (_held >= HOLD_TO_SWITCH and _held - delta < HOLD_TO_SWITCH):
		if drivetrain.cranking <= 0.0:
			_key_held = key and not drivetrain.running
		drivetrain.switch_engine()
		engine_switched.emit()
	elif not drivetrain.running and drivetrain.cranking <= 0.0 and not wrecked and Input.is_action_just_pressed("accelerate"):
		get_tree().call_group("hud", "tell", ["The engine is off. Hold V / left stick to start it."], Settings.accent())


## How hard each wheel is asked to push, out of `total` (N). The front and rear
## axle get half each, and what one can't put down goes to the other. Within an
## axle both wheels get the same, until the differential lets the one with more
## grip take more. Whatever nothing can hold spins the wheels that gave up first.
func _share_out(total: float) -> Array[float]:
	var shares: Array[float] = [0.0, 0.0, 0.0, 0.0]
	var wanted := absf(total)
	var most := [0.0, 0.0]
	for axle in 2:
		var diff := drivetrain.diff(axle)
		var a := wheels[axle * 2].holds
		var b := wheels[axle * 2 + 1].holds
		most[axle] = (minf(a, b) + minf(maxf(a, b), minf(a, b) * diff.holds + diff.preload if diff.holds < INF else INF)) * 0.97
	var front := minf(wanted * 0.5, most[0])
	var rear := minf(wanted - front, most[1])
	front = minf(wanted - rear, most[0])
	var spare := (wanted - front - rear) * 0.5
	for axle in 2:
		var push: float = front if axle == 0 else rear
		var weak := axle * 2 if wheels[axle * 2].holds <= wheels[axle * 2 + 1].holds else axle * 2 + 1
		var strong := axle * 4 + 1 - weak
		shares[weak] = minf(push * 0.5, wheels[weak].holds * 0.97)
		shares[strong] = push - shares[weak]
		if drivetrain.diff_locked[axle]:
			shares[weak] += spare * 0.5
			shares[strong] += spare * 0.5
		else:
			shares[weak] += spare
	if total < 0.0:
		for i in shares.size():
			shares[i] = -shares[i]
	return shares


## In a bend the outer wheel has farther to go. Tied together they can't, so the
## two drag at each other and the car would rather go straight on.
func _scrub(index: int) -> float:
	var drag: float = drivetrain.diff(index / 2).drag
	if drag == 0.0:
		return 0.0
	var own := wheels[index]
	var other := wheels[index + 1 if index % 2 == 0 else index - 1]
	if not own.grounded or not other.grounded:
		return 0.0
	var most := minf(own.holds, other.holds) * (0.75 if drag > 1000.0 else 0.25)
	return clampf((other.ground_speed - own.ground_speed) * 0.5 * drag, -most, most)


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
	if _winch:
		_winch.stow()
	# A teleport cancels any recovery that was under way.
	if _recovering:
		_in_the_dark()
		_recovering = false
		_flipped_time = 0.0
		freeze = false
		freeze_mode = FREEZE_MODE_STATIC
	spawn_transform = xform
	global_transform = xform
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	_tip()
	reset_physics_interpolation()


## Moves the car when the world re-centres itself (floating origin).
func shift_origin(offset: Vector3) -> void:
	global_position -= offset
	spawn_transform.origin -= offset
	for wheel in wheels:
		wheel.shift_origin(offset)
	_winch.shift_origin(offset)
	reset_physics_interpolation()


func is_recovering() -> bool:
	return _recovering


## Holds the car still while the screen goes dark (see main.gd), and then puts it back
## on its wheels. `when_dark` is for anything else nobody should see happen.
func recover(when_dark := Callable()) -> void:
	if _recovering or freeze:
		return
	_recovering = true
	_when_dark = when_dark
	_winch.stow()
	_harden_tires(false)
	freeze_mode = FREEZE_MODE_KINEMATIC
	freeze = true
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	righting.emit()


func _in_the_dark() -> void:
	if _when_dark.is_valid():
		_when_dark.call()
	_when_dark = Callable()


## Puts the car on its wheels where it is, keeping the way it was facing.
func set_upright() -> void:
	if not _recovering: # it has been moved somewhere else meanwhile
		return
	_in_the_dark()
	if footing.is_valid():
		global_position = footing.call(global_position)
	_stand(recover_height)
	freeze = false
	freeze_mode = FREEZE_MODE_STATIC
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	_recovering = false


## Puts the car level with the ground, this far up, facing the way it did.
func _stand(up: float) -> void:
	var heading := -global_basis.z
	heading.y = 0.0
	if heading.length() < 0.1:
		heading = global_basis.y
		heading.y = 0.0
	if heading.length() < 0.1:
		heading = Vector3.FORWARD

	var ground_y := _ground_height_below(global_position)
	var target_position := Vector3(global_position.x, ground_y + up, global_position.z)
	global_transform = _beside_things(Transform3D(Basis.looking_at(heading.normalized(), Vector3.UP), target_position), up)
	_flipped_time = 0.0
	reset_physics_interpolation()


## Shifts a spot sideways until the car fits there. A nose that was wrapped round
## a tree would otherwise be whole again inside the trunk, and get thrown out of it.
func _beside_things(spot: Transform3D, up: float) -> Transform3D:
	var box := BoxShape3D.new()
	var body := ($BodyShape as CollisionShape3D)
	box.size = Vector3(1.9, 0.7, (body.shape as BoxShape3D).size.z + 0.2)
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = box
	query.collision_mask = collision_mask # it can stand in water
	query.exclude = [get_rid()]
	for attempt in 8:
		query.transform = spot * body.transform
		# Pairs of points: how deep the car is in something, and where it would be out.
		var points := get_world_3d().direct_space_state.collide_shape(query, 16)
		var out := Vector3.ZERO
		for i in range(0, points.size(), 2):
			var push := points[i + 1] - points[i]
			push.y = 0.0
			if push.length() > out.length():
				out = push
		if out.length() < 0.005:
			break
		spot.origin += out + out.normalized() * 0.03
	return _along_ground(spot, up)


## Tilts a spot to match the ground there, so that on a slope the car comes down
## on all four wheels rather than tipping over.
func _along_ground(spot: Transform3D, up_by: float) -> Transform3D:
	var feet: Array[Vector3] = []
	for wheel in wheels:
		var foot := spot * Vector3(wheel.position.x, 0.0, wheel.position.z)
		feet.append(Vector3(foot.x, _ground_height_below(foot), foot.z))
	# Front left, front right, rear left, rear right: the two diagonals span the ground.
	var up := (feet[1] - feet[2]).cross(feet[0] - feet[3]).normalized()
	if up.y < 0.0:
		up = -up
	if up.y > 0.7:
		spot.basis = Basis.looking_at((-spot.basis.z).slide(up).normalized(), up)
	spot.origin.y = (feet[0].y + feet[1].y + feet[2].y + feet[3].y) * 0.25
	spot.origin += spot.basis.y * up_by
	return spot


## In Real mode a car that has gone over stays there, lying on its side or roof.
func _tip() -> void:
	var tipped := 0.0 if Settings.chill() else smoothstep(TIPS_FROM, TIPS_BY, global_basis.y.y)
	var weight := Vector3(_weight.x, lerpf(_weight.y, TIPPED_WEIGHT, tipped), _weight.z)
	if center_of_mass.distance_to(weight) > 0.01 or (tipped == 0.0 and center_of_mass != weight):
		center_of_mass = weight
	_harden_tires(tipped > 0.0)


## Normally the wheels are only rays. To lie on its side the car needs real ones.
func _harden_tires(on: bool) -> void:
	for i in _tires.size():
		if _tires[i].disabled == on:
			_tires[i].disabled = not on
			if on:
				_tires[i].position = wheels[i].hub().origin


## In Chill mode a flipped car is put back on its wheels. In Real mode it stays as it
## fell until the player rights it, and is only told how.
func _check_flip(delta: float) -> void:
	_tip()
	if wrecked:
		return
	var upright := global_basis.y.dot(Vector3.UP)
	if upright < 0.3 and linear_velocity.length() < 3.0:
		var before := _flipped_time
		_flipped_time += delta
		if _flipped_time > flip_recover_delay:
			if Settings.chill():
				recover()
			elif before <= flip_recover_delay:
				get_tree().call_group("hud", "tell", ["Flipped over. R / Y repairs the car and sets it upright."], Settings.accent())
	else:
		_flipped_time = 0.0


func _ground_height_below(point: Vector3) -> float:
	var query := PhysicsRayQueryParameters3D.create(point + Vector3.UP * 300.0, point + Vector3.DOWN * 200.0)
	query.exclude = [get_rid()]
	query.collision_mask = collision_mask
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	return hit.position.y if hit else point.y
