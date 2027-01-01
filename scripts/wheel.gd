class_name Wheel
extends RayCast3D
## One suspension corner. A downward ray acts as a spring + damper, and the
## tyre pushes the car along the ground with grip limited by how much weight
## is pressing on it. The wheel mesh is only a visual and has no collision.

@export_group("Shape")
@export var radius := 0.42
@export var width := 0.34

@export_group("Suspension")
@export var rest_length := 0.5        ## Travel from fully extended to fully compressed (m).
@export var stiffness := 20000.0      ## Spring rate (N/m). Lower = softer, bouncier.
@export var damping := 2400.0         ## Shock absorber (NÂ·s/m). Higher = settles faster.
@export var bump_stiffness := 80000.0 ## Extra spring near the end of travel, so it never bottoms out hard.

@export_group("Tyre")
@export var steers := false
@export var grip := 1.1               ## Friction coefficient against the ground.
@export var side_grip := 0.5          ## Fraction of sideways slide cancelled per physics step.
@export var rolling_resistance := 40.0
@export var park_stiffness := 30000.0 ## Holds the car still on slopes when no pedal is pressed.

## Besides the centre ray, the tyre feels the ground this far ahead of and
## behind its centre (as a fraction of the radius), following the round tyre
## profile. That lets it climb onto rocks instead of sinking into them.
const PROBE_OFFSETS := [-0.75, 0.75]
const MAX_PLOUGH := 1700.0            ## Most that soft ground can hold one tyre back (N).
const WHEEL_MESH := preload("res://models/suv_wheel.res")

var grounded := false
var compression := 0.0
var contact_point := Vector3.ZERO     ## Where the tyre touches the ground (when grounded).
var contact_velocity := Vector3.ZERO  ## How fast the tyre's contact patch moves over the ground.
var slip := 0.0                       ## 0 = rolling cleanly, 1 = spinning or sliding hard.
var surface_grip := 1.0               ## Grip of the ground under this tyre (mud is slippery).
## Soft ground (set by TerrainDeform): how deep the tyre settles into it (m)
## and how much heavier it rolls.
var sink_target := 0.0
var soft_drag := 1.0
var sink := 0.0                       ## How deep the tyre has sunk in right now (m).

var _probes: Array[RayCast3D] = []
var _visual: Node3D
var _spin := 0.0
var _spin_speed := 0.0
var _parked := false
var _drag := 1.0
var _park_anchor := Vector3.ZERO


func _ready() -> void:
	target_position = Vector3(0.0, -(rest_length + radius), 0.0)
	for offset in PROBE_OFFSETS:
		var probe := RayCast3D.new()
		probe.enabled = false # only updated on demand in simulate()
		probe.position = Vector3(0.0, 0.0, offset * radius)
		probe.target_position = Vector3(0.0, -(rest_length + _profile(probe.position.z)), 0.0)
		if get_parent() is CollisionObject3D:
			probe.add_exception(get_parent())
		add_child(probe)
		_probes.append(probe)
	_build_visual()


## Called by the car once per physics step.
## drive_force: push along the ground (N). brake_force: max braking (N).
## hold: no pedals and nearly stopped, so act like a parked car.
func simulate(car: Car, drive_force: float, brake_force: float, hold: bool, delta: float) -> void:
	# Whichever ray finds the highest ground decides where the tyre sits.
	var travel := INF
	var hit := Vector3.ZERO
	var normal := Vector3.UP
	force_raycast_update()
	if is_colliding():
		hit = get_collision_point()
		normal = get_collision_normal()
		travel = global_position.distance_to(hit) - radius
	for probe in _probes:
		probe.force_raycast_update()
		if probe.is_colliding():
			var probe_travel := probe.global_position.distance_to(probe.get_collision_point()) - _profile(probe.position.z)
			if probe_travel < travel:
				travel = probe_travel
				hit = probe.get_collision_point()
				normal = probe.get_collision_normal()

	grounded = travel < INF
	if not grounded:
		compression = 0.0
		slip = 0.0
		_parked = false
		_spin_speed = lerpf(_spin_speed, signf(drive_force) * 12.0, 1.0 - exp(-2.0 * delta))
		_update_visual(rest_length, delta)
		return

	# In soft ground the tyre settles below the surface, easing in and out so
	# driving from grass onto snow is a gentle dip rather than a drop.
	sink = move_toward(sink, sink_target, delta * 0.5)
	_drag = move_toward(_drag, soft_drag, delta * 10.0)
	travel += sink

	var up := global_basis.y
	var hit_offset := hit - car.global_position

	# Suspension: spring pushes up, damper resists the chassis moving up/down.
	compression = maxf(rest_length - travel, 0.0)
	var mount_velocity := car.linear_velocity + car.angular_velocity.cross(global_position - car.global_position)
	var compress_speed := -mount_velocity.dot(up)
	var wheel_load := stiffness * compression + damping * compress_speed
	var bump_start := rest_length * 0.85
	if compression > bump_start:
		wheel_load += (compression - bump_start) * bump_stiffness
	wheel_load = maxf(wheel_load, 0.0)

	# Tyre directions, flattened onto the ground surface.
	var forward := (-global_basis.z).slide(normal).normalized()
	var side := global_basis.x.slide(normal).normalized()
	var patch_velocity := car.linear_velocity + car.angular_velocity.cross(hit_offset)
	var forward_speed := patch_velocity.dot(forward)
	var side_speed := patch_velocity.dot(side)
	var mass_share := car.mass / car.wheels.size()

	var longitudinal := drive_force - forward_speed * rolling_resistance
	var lateral := -side_speed * mass_share / delta * side_grip
	if brake_force > 0.0:
		longitudinal += clampf(-forward_speed * mass_share / delta, -brake_force, brake_force)

	# Parked: pin the contact point in place so the car doesn't creep downhill.
	if hold:
		if not _parked or hit.distance_to(_park_anchor) > 0.25:
			_parked = true
			_park_anchor = hit
		var pull := (_park_anchor - hit) * park_stiffness
		longitudinal += pull.dot(forward) - forward_speed * mass_share / delta * 0.5
		lateral += pull.dot(side)
	else:
		_parked = false

	# Grip limit: the harder the tyre is pressed down, the more it can push.
	var limit := wheel_load * grip * car.surface_grip * surface_grip
	var tyre_force := Vector2(longitudinal, lateral).limit_length(limit)

	# Spinning (asking for more push than the ground gives) or sliding sideways.
	contact_point = hit
	contact_velocity = patch_velocity
	var spinning := 0.0
	if drive_force != 0.0 or brake_force > 0.0:
		spinning = clampf((absf(longitudinal) - limit) / maxf(limit, 1.0), 0.0, 1.0)
	slip = maxf(spinning, clampf(absf(side_speed) / 4.0, 0.0, 1.0))

	# Soft ground pushes back on the tyre as it ploughs through. That isn't grip,
	# so it never costs steering; the cap keeps hitting a deep hole at speed a
	# firm tug rather than a crash.
	var plough := clampf(forward_speed * rolling_resistance * (_drag - 1.0), -MAX_PLOUGH, MAX_PLOUGH)
	car.apply_force(up * wheel_load + forward * (tyre_force.x - plough) + side * tyre_force.y, hit_offset)

	_spin_speed = forward_speed / radius
	_update_visual(travel, delta)


## Height of the tyre's underside above its lowest point, `along` metres
## ahead of or behind the centre.
func _profile(along: float) -> float:
	return sqrt(maxf(radius * radius - along * along, 0.0))


func shift_origin(offset: Vector3) -> void:
	_park_anchor -= offset


func _update_visual(travel: float, delta: float) -> void:
	var target_y := -clampf(travel, -radius * 0.3, rest_length)
	_visual.position.y = lerpf(_visual.position.y, target_y, 1.0 - exp(-30.0 * delta))
	_spin += _spin_speed * delta
	_visual.rotation.x = -_spin


func _build_visual() -> void:
	_visual = Node3D.new()
	_visual.position.y = -rest_length * 0.6
	add_child(_visual)

	# The tyre and rim mesh (built by tools/build_car.gd) is sized for a 0.42 m
	# radius and 0.34 m width, and scaled to match if those change.
	var instance := MeshInstance3D.new()
	instance.mesh = WHEEL_MESH
	instance.scale = Vector3(width / 0.34, radius / 0.42, radius / 0.42)
	# The rim faces +X, so wheels on the left side turn it round to face out.
	if position.x < 0.0:
		instance.rotation.y = PI
	_visual.add_child(instance)
