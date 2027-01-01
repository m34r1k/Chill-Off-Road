class_name Wading
extends Node
## The car in the water. It pushes back the deeper and the faster the car goes in,
## and carries some of its weight, so the tires have less to grip with.
##
## The engine breathes through an opening low in the nose, or up by the roof with a
## snorkel. With that under water for more than a moment, the engine swallows water
## and stops, and won't start again until the opening is back in the air. In Real
## mode that also harms it. An engine that's off doesn't swallow anything, and the
## winch runs without one.

@export var car_path: NodePath
@export var world_path: NodePath
@export var damage_path: NodePath

const INTAKE := Vector3(0.7, 0.1, -1.45)        ## Where the engine gets its air...
const SNORKEL := Vector3(0.74, 1.14, -0.215)    ## ...and with a snorkel.
const GULPS := 1.1                  ## How long it takes to drown (s).
const CARRIES := 0.5                ## The share of its weight the car loses when its body is all under.
const DRAG_SLOW := 420.0            ## What it takes to push the body through the water (N per m/s)...
const DRAG_FAST := 520.0            ## ...and how that grows with speed (N per (m/s)²).
const WHEEL_DRAG := Vector2(70.0, 26.0)         ## The same for each wheel, per meter of depth.
const HARDEST := 1.15               ## It never pushes back harder than this many times the car's weight.
const BOTTOM := -0.42               ## Of the body, and how tall the part that floats is (m).
const TALL := 0.84
const TOO_DEEP := 0.55              ## In deeper water than this, R / Y goes back to the shore (m).
const WADE := preload("res://sounds/water/wade.wav")
const SPLASH := preload("res://sounds/water/splash.wav")

var depth := 0.0                    ## How deep the water is under the car (m).
var under := 0.0                    ## How much of the body is in it, 0..1.
var flooded := false                ## The intake is under water.

var _car: Car
var _world: World
var _damage: CarDamage
var _gulped := 0.0
var _dry := 1.0                     # Seconds since it was last in the water.
var _wade: AudioStreamPlayer3D
var _splash: AudioStreamPlayer3D
var _murk: ColorRect


func _ready() -> void:
	_car = get_node(car_path)
	_world = get_node(world_path)
	_damage = get_node(damage_path)
	_car.footing = _footing
	_wade = _player(WADE)
	_splash = _player(SPLASH)
	# What you see from under the surface.
	var layer := CanvasLayer.new()
	layer.layer = -1
	add_child(layer)
	_murk = ColorRect.new()
	_murk.color = Color(0.06, 0.17, 0.17, 0.62)
	_murk.set_anchors_preset(Control.PRESET_FULL_RECT)
	_murk.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_murk.visible = false
	layer.add_child(_murk)


## Where the engine breathes, in the car's space.
static func breathes_at() -> Vector3:
	return SNORKEL if Settings.read("snorkel") else INTAKE


## How deep the car can go before the engine drowns (m).
static func deepest() -> float:
	return Car.STANDS + breathes_at().y + Settings.read("ride_height")


func _physics_process(delta: float) -> void:
	depth = 0.0
	under = 0.0
	flooded = false
	_dry += delta
	var lake := _world.lake_at_local(_car.global_position) if not _car.freeze else null
	if lake and not lake.frozen:
		_float(lake.level)
		if depth > 0.1:
			if _dry > 0.7:
				_hit_water(lake.level)
			_dry = 0.0
		flooded = (_car.global_transform * breathes_at()).y < lake.level
	_breathe(delta)


## The push of the water on the body, in six places so the car can nose down into it,
## and on the wheels.
func _float(level: float) -> void:
	var specs := CarSpecs.now()
	var most := _car.mass * 9.8 * HARDEST
	var push := Vector3.ZERO
	for side in [-0.75, 0.75]:
		for z: float in [CarSpecs.NOSE + 0.3, (CarSpecs.NOSE + specs.tail) * 0.5, specs.tail - 0.3]:
			var offset := _car.global_basis * Vector3(side, BOTTOM + TALL * 0.5, z)
			var low := _car.global_position.y + offset.y - TALL * 0.5
			var wet := clampf((level - low) / TALL, 0.0, 1.0)
			if wet == 0.0:
				continue
			under += wet / 6.0
			var v := _car.linear_velocity + _car.angular_velocity.cross(offset)
			var drag := -v * (DRAG_SLOW + DRAG_FAST * v.length()) * wet / 6.0
			_car.apply_force(drag.limit_length(most / 6.0) + Vector3.UP * _car.mass * 9.8 * CARRIES * wet / 6.0, offset)
	for wheel in _car.wheels:
		if not wheel.grounded:
			continue
		var at := level - wheel.contact_point.y
		if at <= 0.0:
			continue
		depth = maxf(depth, at)
		var v := Vector3(wheel.contact_velocity.x, 0.0, wheel.contact_velocity.z)
		push -= v * (WHEEL_DRAG.x + WHEEL_DRAG.y * v.length()) * minf(at, 0.6)
	_car.apply_central_force(push.limit_length(most * 0.5))
	if depth == 0.0 and under > 0.0:
		depth = level - _world.ground_height_local(_car.global_position)


func _breathe(delta: float) -> void:
	var drive := _car.drivetrain
	drive.flooded = flooded
	if not flooded or not drive.running or _car.wrecked:
		_gulped = maxf(_gulped - delta, 0.0)
		return
	_gulped += delta
	if randf() < 7.0 * delta:
		drive.missed.emit()
	if _gulped < GULPS:
		return
	_gulped = 0.0
	drive.switch_engine()
	var advice := "" if Settings.read("snorkel") else " A snorkel lets it breathe up by the roof (Tuning, Body)."
	_damage.drown("The engine swallowed water and stopped. R / Y takes you back to the shore." + advice)


## The car has just driven, or fallen, into the water.
func _hit_water(level: float) -> void:
	var speed := _car.linear_velocity.length()
	if speed < 2.5:
		return
	var strength := clampf(inverse_lerp(2.5, 15.0, speed), 0.15, 1.0)
	var way := _car.linear_velocity.normalized()
	for wheel in _car.wheels:
		if wheel.contact_point.y < level + 0.1:
			var at := Vector3(wheel.contact_point.x, level, wheel.contact_point.z)
			Effects.burst(self, at, "water", (way + Vector3.UP * 0.9).normalized(), Color.WHITE, strength)
	_splash.volume_linear = lerpf(0.25, 1.2, strength)
	_splash.pitch_scale = randf_range(0.92, 1.08)
	_splash.play()


func _process(delta: float) -> void:
	var specs := CarSpecs.now()
	var car := _car.get_global_transform_interpolated()
	var water := _world.water_material()
	water.set_shader_parameter("to_car", Projection(car.affine_inverse()))
	water.set_shader_parameter("cabin_from", Vector3(-0.79, -0.3, -0.64))
	water.set_shader_parameter("cabin_to", Vector3(0.79, 0.99, specs.rear_glass - 0.03))
	water.set_shader_parameter("hull", Vector2(CarSpecs.NOSE, specs.tail))
	var speed := Vector2(_car.linear_velocity.x, _car.linear_velocity.z).length()
	water.set_shader_parameter("churn", clampf(speed / 7.0, 0.0, 1.0))

	_wade.global_position = _car.global_position
	_splash.global_position = _car.global_position
	var loud := clampf(speed / 6.0, 0.0, 1.0) * clampf(depth / 0.35, 0.0, 1.0) * 0.8
	_wade.volume_linear = lerpf(_wade.volume_linear, loud, 1.0 - exp(-7.0 * delta))
	_wade.pitch_scale = lerpf(0.8, 1.15, clampf(speed / 9.0, 0.0, 1.0))
	_wade.stream_paused = _wade.volume_linear < 0.005

	var eye := get_viewport().get_camera_3d()
	_murk.visible = false
	if eye:
		var lake := _world.lake_at_local(eye.global_position)
		_murk.visible = lake != null and not lake.frozen and eye.global_position.y < lake.level


## Where to set the car down when it's put back on its wheels: not in deep water.
func _footing(p: Vector3) -> Vector3:
	return p if _world.water_depth_local(p) < TOO_DEEP else _world.shore_near_local(p)


func _player(stream: AudioStreamWAV) -> AudioStreamPlayer3D:
	var player := AudioStreamPlayer3D.new()
	player.stream = stream
	player.unit_size = 9.0
	player.panning_strength = 0.4
	player.attenuation_filter_cutoff_hz = 20500.0
	player.volume_linear = 0.0
	add_child(player)
	if stream == WADE:
		stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
		stream.loop_end = int(stream.get_length() * stream.mix_rate)
		player.play()
	return player
