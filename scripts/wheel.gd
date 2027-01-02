class_name Wheel
extends RayCast3D
## One suspension corner. A downward ray acts as a spring + damper, and the
## tyre pushes the car along the ground with grip limited by how much weight
## is pressing on it. The wheel mesh is only a visual and has no collision.

signal popped                         ## The tyre has just lost its air.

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
@export var rolling_resistance := 170.0 ## What it takes to roll at all on firm ground (N).
@export var rolling_speed := 6.0      ## How much more that gets with speed (N per m/s).
@export var park_stiffness := 30000.0 ## Holds the car still on slopes when no pedal is pressed.

## Besides the centre ray, the tyre feels the ground this far ahead of and
## behind its centre (as a fraction of the radius), following the round tyre
## profile. That lets it climb onto rocks instead of sinking into them.
const PROBE_OFFSETS := [-0.75, 0.75]
const MAX_PLOUGH := 3200.0            ## Most that soft ground can hold one tyre back (N).
const PLOUGH_PUSH := 130.0            ## What it takes just to shove soft ground aside (N)...
const PLOUGH_SPEED := 60.0            ## ...and how much more that gets with speed (N per m/s).
const SPIN_GRIP := 0.9                ## A spinning tyre grips a little less than a rolling one.
const INERTIA := 1.3                  ## Of the wheel and tyre themselves (kg m²).

## Air pressure (psi): what the car's other numbers are set for, and the limits.
const PRESSURE_STANDARD := 28.0
const PRESSURE_LOW := 10.0
const PRESSURE_HIGH := 40.0

# What damage does.
const BEND_PULLS := 0.8               ## How much of a wheel's visible bend the tire follows.
const WOBBLE := 0.03                  ## How unevenly a badly bent wheel rolls (m).
const FLAT_GRIP := 0.68
const FLAT_PULL := 0.04               ## How far a flat front tire steers to its own side (radians).
const FLAT_THUMP := 0.015             ## How far loose rubber lifts it once every turn (m).
const FLAT_DRAG := 900.0              ## What it takes to drag a flat tire along (N).

const MAX_SINK := 0.3                 ## The firm ground under the deepest mud or snow (m).

var grounded := false
var compression := 0.0
var contact_point := Vector3.ZERO     ## Where the tyre touches the ground (when grounded).
var contact_velocity := Vector3.ZERO  ## How fast the tyre's contact patch moves over the ground.
var wheelspin := 0.0                  ## How much faster the tread moves than the ground (m/s).
var slip := 0.0                       ## 0 = rolling cleanly, 1 = spinning or sliding hard.
var surface_grip := 1.0               ## Grip of the ground under this tyre (mud is slippery).
## Soft ground (set by TerrainDeform): how deep the tyre settles into it (m)
## and how much heavier it rolls.
var sink_target := 0.0
var soft_drag := 1.0
## Roads are drawn a few centimetres above the ground the tyre really rolls on.
## The wheel is drawn that much higher, so it stands on the road instead of in
## it; how the car drives doesn't change. Set by TerrainFX.
var road_lift := 0.0
var sink := 0.0                       ## How deep the tyre has sunk in right now (m).
var squash := 0.0                     ## How far its own weight has pressed the tyre flat (m).

var sag := 0.0                        ## How far a broken spring has let the car down (m).
var holds := 0.0                      ## The most it could push along the ground in the last step (N).
var ground_speed := 0.0               ## How fast it rolls over the ground, the way it points (m/s).

## How hard it ran into, or came down on, what's under it in the last step (m/s),
## and what that is.
var blow := 0.0
var struck: Object
var struck_shape := 0

var _probes: Array[RayCast3D] = []
var _hub: Node3D                      # Knocked out of line by crashes.
var _flat := false
var _visual: Node3D
var _carrier: MeshInstance3D          # The brake and what the wheel turns on: moves with it, but doesn't spin.
var _tire: MeshInstance3D
var _rim: MeshInstance3D
var _spin := 0.0
var _spin_speed := 0.0
var _landing := false                 # Was in the air until this step.
var _parked := false
var _drag := 1.0
var _park_anchor := Vector3.ZERO
var _load := 0.0                      # Weight on the tyre, as a share of a quarter of the car.
var _raised := 0.0                    # How much of road_lift is applied right now.
var _ground := Vector3.DOWN           # Which way the ground is from the axle.
# What the air pressure does (see set_pressure).
var _softness := 0.012                # Squash under a quarter of the car (m).
var _sinking := 1.0
var _bite := 1.0
var _rolling := 1.0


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


## Sets how much air is in the tyre. A soft tyre spreads out: it grips better
## and floats over mud, sand and snow, but rolls heavier on firm ground and
## lets the car sit lower. A hard one is the other way round.
func set_pressure(psi: float) -> void:
	# 1 = as soft as it goes, 0 = standard, -1 = as hard as it goes.
	var soft := inverse_lerp(PRESSURE_STANDARD, PRESSURE_LOW, psi) if psi < PRESSURE_STANDARD else -inverse_lerp(PRESSURE_STANDARD, PRESSURE_HIGH, psi)
	_softness = lerpf(0.012, 0.065, soft) if soft > 0.0 else lerpf(0.012, 0.005, -soft)
	_sinking = 1.0 - (0.35 if soft > 0.0 else 0.25) * soft
	_bite = 1.0 + (0.12 if soft > 0.0 else 0.08) * soft
	_rolling = 1.0 + (1.2 if soft > 0.0 else 0.25) * soft


## Settles the tyre at its present weight at once, and returns how much lower
## the car sits for it (m). For changes made while the game is paused.
func settle() -> float:
	if not grounded:
		return 0.0
	var before := squash
	squash = _squash_target()
	_shape_tire()
	return squash - before


## How much dust (x) and mud (y) lies on the rim and everything bolted to it, 0..1.
func soil_rim(dirt: Vector2) -> void:
	_rim.set_instance_shader_parameter("all_over", dirt)


## Dresses the wheel. Tyre and rim meshes are made for a 0.42 m radius.
func set_meshes(tire: Mesh, rim: Mesh) -> void:
	_tire.mesh = tire
	_rim.mesh = rim


func set_hub(mesh: Mesh) -> void:
	_carrier.mesh = mesh


## A crash has hit the wheel: it's shoved over by `off` (m) and points the wrong
## way (radians). Hard enough, and the tyre has lost its air.
func knock(off: Vector3, toe: float, camber: float, flat: bool) -> void:
	_hub.position = (_hub.position + off).limit_length(0.13)
	_hub.rotation.y = clampf(_hub.rotation.y + toe, -0.4, 0.4)
	_hub.rotation.z = clampf(_hub.rotation.z + camber, -0.3, 0.3)
	if flat:
		puncture()


## Lets the air out, all at once.
func puncture() -> void:
	if not _flat:
		_flat = true
		popped.emit()


## How far out of shape it is: 0 = straight, 1 = as bent as it gets.
func bent() -> float:
	return clampf(_hub.position.length() / 0.13 * 0.5 + absf(_hub.rotation.y) / 0.32 * 0.6, 0.0, 1.0)


## Which way a bend makes it point (radians, positive = to the left).
func toe() -> float:
	return _hub.rotation.y


func is_flat() -> bool:
	return _flat


## Where the middle of the wheel is and how it's turned, in the car's space.
func hub() -> Transform3D:
	return transform * _hub.transform * Transform3D(Basis.IDENTITY, Vector3(0.0, _visual.position.y, 0.0))


## Turned by the rest of the drivetrain rather than by the ground.
func turn_with(rate: float, delta: float) -> void:
	_spin_speed = lerpf(_spin_speed, rate, 1.0 - exp(-8.0 * delta))


## Both wheels of a locked axle turn at the same speed: neither spins unless both do.
func lock_to(other: Wheel) -> void:
	if grounded and other.grounded:
		var both := wheelspin if absf(wheelspin) < absf(other.wheelspin) else other.wheelspin
		wheelspin = both
		other.wheelspin = both
	elif grounded:
		other._spin_speed = _spin_speed
	elif other.grounded:
		_spin_speed = other._spin_speed


## Straight and full of air again.
func mend() -> void:
	_hub.transform = Transform3D.IDENTITY
	_flat = false
	sag = 0.0


## How much wider than usual the tyre's footprint is.
func spread() -> float:
	return 1.0 + squash * 2.0


## Called by the car once per physics step.
## drive_force: push along the ground (N). brake_force: max braking (N).
## hold: no pedals and nearly stopped, so act like a parked car.
## scrub: push from the other wheel of the axle through a locked differential (N).
## turning_inertia: what has to speed up along with the wheel when it spins (kg m²).
func simulate(car: Car, drive_force: float, brake_force: float, hold: bool, scrub: float, turning_inertia: float, delta: float) -> void:
	# Whichever ray finds the highest ground decides where the tyre sits.
	var travel := INF
	var hit := Vector3.ZERO
	var normal := Vector3.UP
	force_raycast_update()
	if is_colliding():
		hit = get_collision_point()
		normal = get_collision_normal()
		travel = global_position.distance_to(hit) - radius
		struck = get_collider()
		struck_shape = get_collider_shape()
	for probe in _probes:
		probe.force_raycast_update()
		if probe.is_colliding():
			var probe_travel := probe.global_position.distance_to(probe.get_collision_point()) - _profile(probe.position.z)
			if probe_travel < travel:
				travel = probe_travel
				hit = probe.get_collision_point()
				normal = probe.get_collision_normal()
				struck = probe.get_collider()
				struck_shape = probe.get_collider_shape()

	grounded = travel < INF
	if not grounded:
		blow = 0.0
		struck = null
		compression = 0.0
		holds = 0.0
		slip = 0.0
		_parked = false
		_spin_speed += (drive_force * radius / (INERTIA + turning_inertia) - _spin_speed * 0.3) * delta
		if brake_force > 0.0:
			_spin_speed = move_toward(_spin_speed, 0.0, brake_force * radius / INERTIA * delta)
		wheelspin = 0.0
		_landing = true
		squash = move_toward(squash, 0.0, delta * 0.4)
		_load = 0.0
		_update_visual(rest_length, delta)
		return

	# In soft ground the tyre settles below the surface, easing in and out so
	# driving from grass onto snow is a gentle dip rather than a drop.
	sink = move_toward(sink, minf(sink_target * _sinking, MAX_SINK), delta * 0.5)
	_drag = move_toward(_drag, 1.0 + (soft_drag - 1.0) * _sinking, delta * 10.0)
	# The tyre itself gives too, more with less air in it.
	squash = lerpf(squash, _squash_target(), 1.0 - exp(-14.0 * delta))
	travel += sink + squash + sag
	# A bent wheel rolls like an egg.
	var damaged := bent()
	if damaged > 0.0:
		travel += sin(_spin) * WOBBLE * damaged * clampf(absf(_spin_speed) / 12.0, 0.0, 1.0)

	if _flat:
		travel -= FLAT_THUMP * pow(maxf(sin(_spin), 0.0), 6.0) * clampf(absf(_spin_speed) / 6.0, 0.0, 1.0)

	var up := global_basis.y
	var hit_offset := hit - car.global_position

	# Suspension: spring pushes up, damper resists the chassis moving up/down.
	compression = maxf(rest_length - travel, 0.0)
	var mount_velocity := car.linear_velocity + car.angular_velocity.cross(global_position - car.global_position)
	var compress_speed := -mount_velocity.dot(up)
	blow = maxf(-mount_velocity.dot(normal), 0.0)
	# The blow that broke the spring has emptied the damper too.
	var wheel_load := stiffness * compression + damping * compress_speed * (1.0 - 0.75 * clampf(sag / 0.05, 0.0, 1.0))
	var bump_start := rest_length * 0.85
	if compression > bump_start:
		wheel_load += (compression - bump_start) * bump_stiffness
	wheel_load = maxf(wheel_load, 0.0)
	_load = wheel_load / (car.mass * 9.8 / car.wheels.size())
	_ground = _ground.lerp(-normal, 1.0 - exp(-12.0 * delta)).normalized() if _ground.dot(normal) < 0.0 else -normal

	# Tyre directions, flattened onto the ground surface.
	var pull := -signf(position.x) * FLAT_PULL if _flat and steers else 0.0
	var aim := global_basis * Basis(Vector3.UP, _hub.rotation.y * BEND_PULLS + pull)
	var forward := (-aim.z).slide(normal).normalized()
	var side := aim.x.slide(normal).normalized()
	var patch_velocity := car.linear_velocity + car.angular_velocity.cross(hit_offset)
	var forward_speed := patch_velocity.dot(forward)
	var side_speed := patch_velocity.dot(side)
	ground_speed = forward_speed
	var mass_share := car.mass / car.wheels.size()

	# Grip limit: the harder the tyre is pressed down, the more it can push.
	var limit := wheel_load * grip * _bite * car.surface_grip * surface_grip * (FLAT_GRIP if _flat else 1.0)
	brake_force *= 1.0 - 0.6 * damaged # the brake is bent as well
	if _landing:
		_landing = false
		wheelspin = clampf(_spin_speed * radius - forward_speed, -20.0, 20.0)
	holds = limit * 0.94 * (SPIN_GRIP if wheelspin != 0.0 else 1.0)
	var push := _drive(drive_force, limit * 0.94, brake_force > 0.0, turning_inertia, delta)

	# Rolling drag fades out as the tyre stops, or it would push the car back.
	var rolling := clampf(forward_speed / 0.5, -1.0, 1.0)
	var longitudinal := push + scrub - (rolling_resistance * rolling + rolling_speed * forward_speed) * _rolling
	var lateral := -side_speed * mass_share / delta * side_grip
	if brake_force > 0.0:
		longitudinal += clampf(-forward_speed * mass_share / delta, -brake_force, brake_force)

	# Parked: pin the contact point in place so the car doesn't creep downhill.
	if hold:
		if not _parked or hit.distance_to(_park_anchor) > 0.25:
			_parked = true
			_park_anchor = hit
		var hold_back := (_park_anchor - hit) * park_stiffness
		longitudinal += hold_back.dot(forward) - forward_speed * mass_share / delta * 0.5
		lateral += hold_back.dot(side)
	else:
		_parked = false

	var tyre_force := Vector2(longitudinal, lateral).limit_length(limit)

	# Spinning (asking for more push than the ground gives) or sliding sideways.
	contact_point = hit
	contact_velocity = patch_velocity
	var spinning := clampf(absf(wheelspin) / 5.0, 0.0, 1.0)
	if brake_force > 0.0:
		spinning = clampf((absf(longitudinal) - limit) / maxf(limit, 1.0), 0.0, 1.0)
	slip = maxf(spinning, clampf(absf(side_speed) / 4.0, 0.0, 1.0))

	# Soft ground pushes back on the tyre as it ploughs through. That isn't grip,
	# so it never costs steering; the cap keeps hitting a deep hole at speed a
	# firm tug rather than a crash.
	var plough := clampf((PLOUGH_PUSH * rolling + PLOUGH_SPEED * forward_speed) * (_drag - 1.0), -MAX_PLOUGH, MAX_PLOUGH)
	if _flat:
		plough += FLAT_DRAG * rolling # the same goes for loose rubber
	car.apply_force(up * wheel_load + forward * (tyre_force.x - plough) + side * tyre_force.y, hit_offset)

	_spin_speed = (forward_speed + wheelspin) / radius
	_update_visual(travel - sag, delta) # the spring has given way, not the ground


## How fast the wheel is turning (rad/s).
func turning() -> float:
	return _spin_speed


## How far it has turned since the start (radians).
func turned() -> float:
	return _spin


## The part of the drive that reaches the ground. Ask for more than the tyre
## can grip and the rest spins the wheel up, until the push eases off again.
func _drive(wanted: float, most: float, braking: bool, turning_inertia: float, delta: float) -> float:
	if wheelspin == 0.0 and absf(wanted) <= most:
		return wanted
	var way := signf(wheelspin) if wheelspin != 0.0 else signf(wanted)
	var push := way * most * SPIN_GRIP
	var before := wheelspin
	wheelspin += (wanted - push) * radius * radius / (INERTIA + turning_inertia) * delta
	if braking:
		wheelspin = move_toward(wheelspin, 0.0, 60.0 * delta)
	if before != 0.0 and signf(wheelspin) != signf(before):
		wheelspin = 0.0 # caught up with the ground: rolling cleanly again
	wheelspin = clampf(wheelspin, -45.0, 45.0)
	return push


## Height of the tyre's underside above its lowest point, `along` metres
## ahead of or behind the centre.
func _profile(along: float) -> float:
	return sqrt(maxf(radius * radius - along * along, 0.0))


func _squash_target() -> float:
	if _flat:
		return 0.1
	return _softness * clampf(_load, 0.0, 1.8)


func shift_origin(offset: Vector3) -> void:
	_park_anchor -= offset


func _update_visual(travel: float, delta: float) -> void:
	_raised = lerpf(_raised, road_lift if grounded else 0.0, 1.0 - exp(-12.0 * delta))
	var target_y := _raised - clampf(travel, -radius * 0.3, rest_length)
	_visual.position.y = lerpf(_visual.position.y, target_y, 1.0 - exp(-30.0 * delta))
	_spin += _spin_speed * delta
	_visual.rotation.x = -_spin
	_carrier.position.y = _visual.position.y
	_shape_tire()


## Flattens the tyre against the ground (see tire.gdshader).
func _shape_tire() -> void:
	# Only the part of it in the plane of the wheel: a tyre can't flatten sideways.
	var down := _ground.slide(global_basis.x).normalized()
	_tire.set_instance_shader_parameter("contact", Vector4(down.x, down.y, down.z, squash))
	var blur := smoothstep(8.0, 26.0, absf(_spin_speed))
	_tire.set_instance_shader_parameter("blur", blur)
	_rim.set_instance_shader_parameter("blur", blur)


func _build_visual() -> void:
	_visual = Node3D.new()
	_visual.position.y = -rest_length * 0.6
	_hub = Node3D.new()
	add_child(_hub)
	_hub.add_child(_visual)
	_carrier = MeshInstance3D.new()
	_carrier.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_carrier.set_instance_shader_parameter("all_over", CarMarks.UNDERNEATH)
	_hub.add_child(_carrier)

	# The meshes (built by tools/build_car.gd, chosen by CarStyle) are sized for
	# a 0.42 m radius and 0.34 m width, and scaled to match if those change.
	var turned := Node3D.new()
	turned.scale = Vector3(width / 0.34, radius / 0.42, radius / 0.42)
	# Rims face +X, so wheels on the left side turn round to face out.
	if position.x < 0.0:
		turned.rotation.y = PI
	_visual.add_child(turned)
	_tire = MeshInstance3D.new()
	_rim = MeshInstance3D.new()
	turned.add_child(_tire)
	turned.add_child(_rim)
