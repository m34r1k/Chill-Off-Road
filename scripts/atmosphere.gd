class_name Atmosphere
extends Node
## Owns time of day, cloud density and weather. Every frame it turns those
## settings into sky colours, sun and moon lights, fog, rain and headlights.
## Changes blend in over a few seconds so nothing ever snaps.

enum Weather { CLEAR, MISTY, RAIN }
const WEATHER_NAMES := ["Clear", "Misty", "Rain"]


const PRESETS := {
	"Dawn": 6.25,
	"Morning": 8.5,
	"Noon": 12.5,
	"Golden hour": 18.0,
	"Dusk": 19.3,
	"Night": 23.0,
}

## Sky colours through the day: [hour, zenith, horizon (toward the sun), sun].
## Kept warm-gold at the ends of the day rather than pink, with a deep blue
## zenith, so warm light and cool shade read clearly against each other.
const PALETTE := [
	[0.0, Color(0.02, 0.03, 0.08), Color(0.06, 0.08, 0.16), Color(0.5, 0.3, 0.3)],
	[4.5, Color(0.03, 0.04, 0.1), Color(0.1, 0.1, 0.2), Color(0.6, 0.35, 0.3)],
	[5.5, Color(0.11, 0.14, 0.3), Color(0.58, 0.42, 0.4), Color(1.0, 0.5, 0.32)],
	[6.5, Color(0.22, 0.33, 0.58), Color(0.98, 0.72, 0.48), Color(1.0, 0.64, 0.38)],
	[8.5, Color(0.25, 0.46, 0.8), Color(0.74, 0.82, 0.9), Color(1.0, 0.89, 0.75)],
	[12.5, Color(0.2, 0.43, 0.82), Color(0.68, 0.79, 0.91), Color(1.0, 0.95, 0.87)],
	[16.0, Color(0.22, 0.43, 0.79), Color(0.78, 0.8, 0.84), Color(1.0, 0.87, 0.7)],
	[17.75, Color(0.25, 0.37, 0.63), Color(1.0, 0.76, 0.48), Color(1.0, 0.67, 0.37)],
	[19.0, Color(0.14, 0.17, 0.37), Color(0.94, 0.52, 0.34), Color(1.0, 0.45, 0.25)],
	[20.0, Color(0.05, 0.06, 0.18), Color(0.28, 0.2, 0.34), Color(0.7, 0.3, 0.3)],
	[24.0, Color(0.02, 0.03, 0.08), Color(0.06, 0.08, 0.16), Color(0.5, 0.3, 0.3)],
]

@export var environment_path: NodePath
@export var sun_path: NodePath
@export var moon_path: NodePath
@export var car_path: NodePath

@export_group("Sun")
@export var sunrise := 6.0
@export var sunset := 19.0
@export var max_sun_elevation_deg := 65.0

@export_group("Flow")
@export var day_length_minutes := 24.0 ## Real minutes for a full day when time flows.
@export var wind := Vector2(0.006, 0.002) ## How fast clouds drift.

## How far the world is loaded; fog is fully opaque by here. Set by main.gd.
var view_distance := 350.0

## Settings the player chooses (the menu writes these).
var time_of_day := 18.0
var flow := false
var cloud_coverage := 0.35
var weather := Weather.CLEAR

## Clouds keep drifting even while the game is paused (in the main menu).
var drifting := false

# What is currently shown; eases toward the settings above.
var _time := 18.0
var _coverage := 0.35
var _mist := 0.0
var _rain := 0.0
var _wet := 0.0
var _cloud_offset := Vector2.ZERO

var _environment: Environment
var _sky: ShaderMaterial
var _sun: DirectionalLight3D
var _moon: DirectionalLight3D
var _car: Car
var _interior: CarInterior
var _rain_particles: GPUParticles3D
var _rain_material: ShaderMaterial


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_environment = (get_node(environment_path) as WorldEnvironment).environment
	_sky = _environment.sky.sky_material
	_sun = get_node(sun_path)
	_moon = get_node(moon_path)
	_car = get_node(car_path)
	_interior = _car.get_node("Interior")
	_build_rain()
	load_settings()
	snap()


func _process(delta: float) -> void:
	var paused := get_tree().paused
	if flow and not paused:
		time_of_day = fposmod(time_of_day + delta * 24.0 / (day_length_minutes * 60.0), 24.0)
	if not paused or drifting:
		_cloud_offset += wind * delta

	_time = fposmod(_time + wrapf(time_of_day - _time, -12.0, 12.0) * _ease(2.5, delta), 24.0)
	var target_coverage := maxf(cloud_coverage, 0.85) if weather == Weather.RAIN else cloud_coverage
	_coverage = lerpf(_coverage, target_coverage, _ease(1.5, delta))
	_mist = lerpf(_mist, 1.0 if weather == Weather.MISTY else 0.0, _ease(0.8, delta))
	_rain = lerpf(_rain, 1.0 if weather == Weather.RAIN else 0.0, _ease(0.8, delta))
	if not get_tree().paused:
		_wet = move_toward(_wet, 1.0, delta / 20.0) if _rain > 0.5 else move_toward(_wet, 0.0, delta / 90.0)
	_apply()


## How dark it is out, 0 (day) to 1 (night).
func darkness() -> float:
	return 1.0 - smoothstep(-0.08, 0.1, _sun_direction(_time).y)


## How wet the ground is, 0..1. Soaks up over a rainy spell and dries slowly.
func raining() -> float:
	return _rain


func wetness() -> float:
	return _wet


## Jump straight to the current settings with no blending.
func snap() -> void:
	_wet = 1.0 if weather == Weather.RAIN else 0.0
	_time = time_of_day
	_coverage = maxf(cloud_coverage, 0.85) if weather == Weather.RAIN else cloud_coverage
	_mist = 1.0 if weather == Weather.MISTY else 0.0
	_rain = 1.0 if weather == Weather.RAIN else 0.0
	_apply()


## Next to the other settings, which tests keep somewhere else.
static func _settings_path() -> String:
	return Settings.path.get_base_dir().path_join("atmosphere.cfg")


func save_settings() -> void:
	var config := ConfigFile.new()
	config.set_value("atmosphere", "time_of_day", time_of_day)
	config.set_value("atmosphere", "flow", flow)
	config.set_value("atmosphere", "cloud_coverage", cloud_coverage)
	config.set_value("atmosphere", "weather", weather)
	config.save(_settings_path())


func load_settings() -> void:
	var config := ConfigFile.new()
	if config.load(_settings_path()) != OK:
		return
	time_of_day = config.get_value("atmosphere", "time_of_day", time_of_day)
	flow = config.get_value("atmosphere", "flow", flow)
	cloud_coverage = config.get_value("atmosphere", "cloud_coverage", cloud_coverage)
	weather = config.get_value("atmosphere", "weather", weather)


func _apply() -> void:
	var sun_dir := _sun_direction(_time)
	var colors := _sample_palette(_time)
	var zenith: Color = colors[0]
	var horizon: Color = colors[1]
	var sun_color: Color = colors[2]
	var daylight := smoothstep(-0.08, 0.2, sun_dir.y)
	var night := 1.0 - smoothstep(-0.25, 0.0, sun_dir.y)
	var low_sun := (1.0 - smoothstep(0.0, 0.5, sun_dir.y)) * daylight

	# Heavy cloud, mist and rain wash colour out of the sky.
	var gloom := clampf((_coverage - 0.55) / 0.45, 0.0, 1.0) * 0.55 + _rain * 0.35 + _mist * 0.15
	zenith = _desaturate(zenith, gloom).darkened(_rain * 0.25)
	horizon = _desaturate(horizon, gloom * 0.8).darkened(_rain * 0.15)
	# Facing away from a low sun, the horizon is cooler: a pale, softly blue haze
	# (blended from the zenith, not the warm horizon, so it never turns lilac).
	var pale_blue := _desaturate(zenith.lightened(0.42), 0.35)
	var horizon_away := horizon.lerp(pale_blue, 0.7 * low_sun * (1.0 - gloom))

	_sky.set_shader_parameter("zenith_color", zenith)
	_sky.set_shader_parameter("horizon_color", horizon)
	_sky.set_shader_parameter("horizon_away_color", horizon_away)
	_sky.set_shader_parameter("ground_color", horizon.lerp(horizon_away, 0.5).darkened(0.5))
	_sky.set_shader_parameter("sun_direction", sun_dir)
	_sky.set_shader_parameter("sun_color", sun_color)
	_sky.set_shader_parameter("sun_glow", 0.5 * (1.0 - gloom))
	_sky.set_shader_parameter("moon_direction", -sun_dir)
	_sky.set_shader_parameter("night", night * (1.0 - _coverage * 0.7))
	_sky.set_shader_parameter("cloud_coverage", _coverage)
	_sky.set_shader_parameter("cloud_offset", _cloud_offset)
	var cloud_lit := Color(0.12, 0.14, 0.2).lerp(Color.WHITE.lerp(sun_color, 0.35), daylight)
	_sky.set_shader_parameter("cloud_light_color", cloud_lit.darkened(_rain * 0.35))
	# Cloud shade: a soft grey leaning toward the sky's own colour, never a hole.
	var cloud_shade := _desaturate(cloud_lit.lerp(zenith, 0.25), 0.7).darkened(0.16 + _rain * 0.3)
	_sky.set_shader_parameter("cloud_shadow_color", cloud_shade)

	# Sun and moon. Only one of them casts shadows at a time.
	var cloud_dimming := lerpf(1.0, 0.3, _coverage * _coverage)
	_sun.visible = sun_dir.y > -0.1
	if _sun.visible:
		_sun.global_basis = Basis.looking_at(-sun_dir)
		_sun.light_color = sun_color
		_sun.light_energy = 1.3 * daylight * cloud_dimming * (1.0 - 0.4 * _rain)
	_moon.visible = night > 0.01
	if _moon.visible:
		_moon.global_basis = Basis.looking_at(sun_dir)
		_moon.light_energy = 0.35 * night * lerpf(1.0, 0.4, _coverage)

	# Shade is lit by the open sky, so it leans cool and blue against the warm
	# sun. At night the sky is nearly black: lean on a soft moonlit blue instead.
	var skylight := _desaturate(zenith, 0.25).lerp(Color(0.66, 0.74, 0.88), 0.4)
	_environment.ambient_light_color = skylight.lerp(Color(0.38, 0.45, 0.62), night)
	_environment.ambient_light_sky_contribution = lerpf(0.5, 0.3, night)
	_environment.ambient_light_energy = lerpf(1.0, 0.85, daylight)
	# Haze: clear close by, thickening with distance, and fully opaque just
	# before the edge of the loaded world so distant hills melt into the sky.
	_environment.fog_light_color = horizon.lerp(horizon_away, 0.5)
	_environment.fog_sun_scatter = lerpf(0.12, 0.35, low_sun) * (1.0 - gloom)
	_environment.fog_depth_end = lerpf(lerpf(view_distance, view_distance * 0.6, _rain), 140.0, _mist)
	_environment.fog_depth_begin = lerpf(view_distance * 0.12, 5.0, _mist)
	_environment.fog_depth_curve = lerpf(1.6, 1.0, maxf(_mist, _rain))
	# The mist right around the camera stays out of the car when the player sits inside.
	_environment.fog_height_density = _mist * 0.12 * (1.0 - _interior.inside)
	_environment.fog_sky_affect = _mist * 0.5 + _rain * 0.3

	_car.surface_grip = lerpf(1.0, 0.88, _rain)
	_car.set_headlights(daylight * (1.0 - 0.5 * _rain) < 0.3)
	_update_rain(daylight)


## Which way the sun is right now.
func sun_direction() -> Vector3:
	return _sun_direction(_time)


## The sun rises in the east, arcs over, sets in the west, then keeps going
## round underneath the world at night (the moon is always opposite it).
func _sun_direction(hour: float) -> Vector3:
	var phase: float
	if hour >= sunrise and hour < sunset:
		phase = PI * (hour - sunrise) / (sunset - sunrise)
	else:
		phase = PI + PI * fposmod(hour - sunset, 24.0) / (24.0 - (sunset - sunrise))
	var elevation := deg_to_rad(max_sun_elevation_deg) * sin(phase)
	return Vector3(cos(phase) * cos(elevation), sin(elevation), -sin(phase) * cos(elevation) * 0.6).normalized()


func _sample_palette(hour: float) -> Array:
	for i in PALETTE.size() - 1:
		var a: Array = PALETTE[i]
		var b: Array = PALETTE[i + 1]
		if hour <= b[0]:
			var t := smoothstep(0.0, 1.0, inverse_lerp(a[0], b[0], hour))
			return [a[1].lerp(b[1], t), a[2].lerp(b[2], t), a[3].lerp(b[3], t)]
	return [PALETTE[0][1], PALETTE[0][2], PALETTE[0][3]]


func _desaturate(color: Color, amount: float) -> Color:
	var gray := color.get_luminance()
	return color.lerp(Color(gray, gray, gray * 1.05), clampf(amount, 0.0, 1.0))


func _ease(rate: float, delta: float) -> float:
	return 1.0 - exp(-rate * delta)


func _build_rain() -> void:
	var process := ParticleProcessMaterial.new()
	process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	process.emission_box_extents = Vector3(30.0, 1.0, 30.0)
	process.direction = Vector3.DOWN
	process.spread = 3.0
	process.initial_velocity_min = 16.0
	process.initial_velocity_max = 20.0
	process.gravity = Vector3(0.0, -9.8, 0.0)

	_rain_material = ShaderMaterial.new()
	_rain_material.shader = preload("res://shaders/rain.gdshader")
	var streak := QuadMesh.new()
	streak.size = Vector2(0.025, 0.6)
	streak.material = _rain_material

	_rain_particles = GPUParticles3D.new()
	_rain_particles.amount = 4000
	_rain_particles.lifetime = 1.4
	_rain_particles.local_coords = false
	_rain_particles.process_material = process
	_rain_particles.draw_pass_1 = streak
	_rain_particles.visibility_aabb = AABB(Vector3(-40, -40, -40), Vector3(80, 60, 80))
	_rain_particles.emitting = false
	add_child(_rain_particles)


func _update_rain(daylight: float) -> void:
	_rain_particles.emitting = _rain > 0.02
	_rain_particles.amount_ratio = _rain
	_rain_material.set_shader_parameter("color", Color(0.75, 0.8, 0.9, 0.35 * lerpf(0.3, 1.0, daylight)))
	if _car:
		_rain_material.set_shader_parameter("to_car", Projection(_car.get_global_transform_interpolated().affine_inverse()))
	var camera := get_viewport().get_camera_3d()
	if camera:
		_rain_particles.global_position = camera.global_position + Vector3.UP * 14.0
		# Mist hugs the ground around the player, wherever the terrain is.
		_environment.fog_height = camera.global_position.y + 2.0
