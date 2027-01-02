class_name TerrainFX
extends Node3D
## Bits of ground thrown up by the tyres, depending on what each one drives on:
##   mud     dark lumps and a spray of wet droplets, only on the dark mud itself
##   dirt    brown dust puffs and a few small clods
##   sand    big pale dust clouds
##   grass   now and then a thin blade of grass
##   gravel  little grey chips and a faint dust
##   water   a fan of spray, and rings that spread over the surface
##   snow    nothing, and nor does ice
## The faster the car goes, the more they throw up (sliding adds a little), and
## crawling through mud throws up none at all. Rain turns dirt to mud.

@export var car_path: NodePath
@export var world_path: NodePath
@export var atmosphere_path: NodePath

## Tyres grip a little less in mud and on the bed of a lake, and hardly at all on ice.
const GRIP := {World.Surface.MUD: 0.88, World.Surface.WATER: 0.85, World.Surface.ICE: 0.19}

## How strongly each kind of particle shows on each surface (0 = none).
const STYLE := {
	World.Surface.GRASS: {"blade": 1.0},
	World.Surface.DIRT: {"puff": 0.75, "chip": 0.6},
	World.Surface.MUD: {"clump": 1.0, "drop": 1.0},
	World.Surface.SAND: {"puff": 1.0, "chip": 0.3},
	World.Surface.GRAVEL: {"chip": 0.9, "puff": 0.22},
	World.Surface.SNOW: {},
	World.Surface.WATER: {"splash": 1.0, "ring": 1.0},
	World.Surface.ICE: {},
}
## Size of the dust puffs per surface.
const PUFF_SIZE := {World.Surface.DIRT: 1.0, World.Surface.SAND: 1.8, World.Surface.GRAVEL: 0.7}
const KINDS := ["puff", "chip", "clump", "drop", "blade", "splash", "ring"]
const FULL_SPEED := 14.0        ## Speed (m/s) at which tyres throw up the most.
const MUD_TINT := Color(0.34, 0.22, 0.12)   ## Keeps flying mud a warm brown against the blue skylight.
const MUD_MIN_SPEED := 3.3      ## Below this (12 km/h) mud just squelches: no particles.

var _car: Car
var _world: World
var _atmosphere: Atmosphere
var _wheels: Array[WheelFX] = []
var _next_check := 0
var _meshes := {}


## The emitters for one tyre and what it's currently driving on.
class WheelFX:
	var wheel: Wheel
	var emitters := {}       # kind -> GPUParticles3D
	var surface := -1
	var color := Color.WHITE
	var depth := 0.0         # How deep the mud or snow is here (m).


func _ready() -> void:
	_car = get_node(car_path)
	_world = get_node(world_path)
	_atmosphere = get_node(atmosphere_path)
	_build_meshes()
	for wheel in _car.wheels:
		var fx := WheelFX.new()
		fx.wheel = wheel
		for kind in KINDS:
			var emitter := _make_emitter(kind)
			add_child(emitter)
			fx.emitters[kind] = emitter
		_wheels.append(fx)


## What the tyre under `wheel` is driving on, or -1 if it's in the air.
func surface_under(wheel_index: int) -> int:
	return _wheels[wheel_index].surface if wheel_index < _wheels.size() else -1


## Colour of the ground under that tyre (from the last surface check).
func color_under(wheel_index: int) -> Color:
	return _wheels[wheel_index].color if wheel_index < _wheels.size() else Color.WHITE


## How deep the mud or snow under that tyre is (m); 0 on anything else.
func depth_under(wheel_index: int) -> float:
	return _wheels[wheel_index].depth if wheel_index < _wheels.size() else 0.0


func _process(_delta: float) -> void:
	var wet := _atmosphere.wetness()
	_world.set_wetness(wet)
	if _car.freeze:
		# Waiting for the ground (start, fast travel): forget the old surfaces.
		for fx in _wheels:
			fx.surface = -1
	# Looking up the ground is a little costly, so one tyre is checked per frame.
	if not _wheels.is_empty():
		_next_check = (_next_check + 1) % _wheels.size()
		var fx := _wheels[_next_check]
		if fx.wheel.grounded:
			var found := _world.surface_at_local(fx.wheel.contact_point, wet)
			fx.surface = found[0]
			fx.color = found[1]
			fx.depth = found[2] if found.size() > 2 else 0.0
			fx.wheel.road_lift = _world.road_lift_local(fx.wheel.contact_point)
			fx.wheel.surface_grip = GRIP.get(fx.surface, 1.0)
	for fx in _wheels:
		_drive(fx)


func _drive(fx: WheelFX) -> void:
	var wheel := fx.wheel
	var active := wheel.grounded and not _car.freeze and fx.surface >= 0
	var velocity := Vector3(wheel.contact_velocity.x, 0.0, wheel.contact_velocity.z)
	var speed := velocity.length()
	var intensity := _intensity(fx, speed) if active else 0.0
	var style: Dictionary = STYLE.get(fx.surface, {})

	# Emitters face along the tyre's travel; particles fly backwards and up.
	var heading := velocity / speed if speed > 0.5 else Vector3(-_car.global_basis.z.x, 0.0, -_car.global_basis.z.z).normalized()
	if heading.length_squared() < 0.5:
		heading = Vector3.FORWARD
	var xform := Transform3D(Basis.looking_at(heading, Vector3.UP), wheel.contact_point + Vector3.UP * 0.08)
	# Mud comes off the back of the tyre, from the top of the mud it is sunk in.
	var mud_xform := xform.translated_local(Vector3(0.0, 0.08, wheel.radius * 0.7))

	for kind in KINDS:
		var emitter: GPUParticles3D = fx.emitters[kind]
		var amount: float = style.get(kind, 0.0) * intensity
		if amount < 0.03:
			emitter.emitting = false
			continue
		emitter.global_transform = mud_xform if kind in ["clump", "drop"] else xform
		if kind in ["splash", "ring"]:
			# From the surface, not from the bed where the tyre is.
			emitter.global_position.y = wheel.contact_point.y + fx.depth + 0.03
		emitter.amount_ratio = clampf(amount, 0.0, 1.0)
		var material := emitter.process_material as ParticleProcessMaterial
		material.color = _tint(kind, fx.surface, fx.color)
		var push := lerpf(0.55, 1.3, intensity)
		material.initial_velocity_min = emitter.get_meta("speed_min") * push
		material.initial_velocity_max = emitter.get_meta("speed_max") * push
		if kind == "puff":
			var size: float = PUFF_SIZE.get(fx.surface, 1.0)
			material.scale_min = 0.55 * size
			material.scale_max = 0.95 * size
		emitter.emitting = true


## How much a tyre throws up, 0..1: speed decides, sliding adds a little.
func _intensity(fx: WheelFX, speed: float) -> float:
	if fx.surface == World.Surface.MUD:
		if speed < MUD_MIN_SPEED:
			return 0.0
		var pace := clampf(inverse_lerp(MUD_MIN_SPEED, FULL_SPEED, speed), 0.0, 1.0)
		# Shallow mud has less to give than deep mud.
		var plenty := remap(clampf(fx.depth, 0.05, 0.2), 0.05, 0.2, 0.65, 1.25)
		return clampf((pace + fx.wheel.slip * 0.2 * pace) * plenty, 0.0, 1.0)
	if fx.surface == World.Surface.WATER:
		return clampf(smoothstep(0.4, 9.0, speed) * clampf(fx.depth / 0.12, 0.3, 1.0), 0.0, 1.0)
	return clampf(smoothstep(1.0, FULL_SPEED, speed) + fx.wheel.slip * 0.3, 0.0, 1.0)


## Particle colour from the ground colour under the tyre.
func _tint(kind: String, surface: int, ground: Color) -> Color:
	match kind:
		"puff":
			match surface:
				World.Surface.SAND:
					return Color(ground.darkened(0.06), 0.7)
				World.Surface.GRAVEL:
					return Color(ground.lightened(0.15), 0.25)
			# Dust looks a little paler than the earth it comes from.
			return Color(ground.lightened(0.15), 0.45)
		"chip":
			return Color(0.55, 0.54, 0.52) if surface == World.Surface.GRAVEL else ground.darkened(0.1)
		"clump":
			return ground.lerp(MUD_TINT, 0.6)
		"drop":
			return ground.lerp(MUD_TINT, 0.6).darkened(0.1)
		"blade":
			return ground.darkened(0.05)
		"splash":
			return Color(0.66, 0.75, 0.77)
		"ring":
			return Color(0.74, 0.81, 0.82, 0.26)
	return ground


# --- Building the emitters ---------------------------------------------------------

func _make_emitter(kind: String) -> GPUParticles3D:
	var material := ParticleProcessMaterial.new()
	material.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	material.emission_sphere_radius = 0.15
	material.inherit_velocity_ratio = 0.3
	var emitter := GPUParticles3D.new()
	emitter.local_coords = false
	emitter.fixed_fps = 0
	emitter.emitting = false
	emitter.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	emitter.visibility_aabb = AABB(Vector3(-30.0, -10.0, -30.0), Vector3(60.0, 30.0, 60.0))
	emitter.process_material = material
	emitter.draw_pass_1 = _meshes[kind]
	var speed := Vector2.ZERO

	match kind:
		"puff":
			# Soft dust that swells, drifts up a little and fades away.
			emitter.amount = 24
			emitter.lifetime = 1.8
			material.direction = Vector3(0.0, 0.5, 1.0)
			material.spread = 35.0
			material.gravity = Vector3(0.0, 0.25, 0.0)
			material.damping_min = 1.5
			material.damping_max = 2.0
			speed = Vector2(0.8, 2.2)
			material.scale_curve = _curve([Vector2(0.0, 0.35), Vector2(0.4, 0.8), Vector2(1.0, 1.0)])
			material.color_ramp = _fade([Vector2(0.0, 0.0), Vector2(0.12, 1.0), Vector2(0.5, 0.7), Vector2(1.0, 0.0)])
		"chip":
			# Small clods or stones that pop out and fall back.
			emitter.amount = 16
			emitter.lifetime = 0.7
			material.direction = Vector3(0.0, 0.8, 1.0)
			material.spread = 30.0
			material.gravity = Vector3(0.0, -9.8, 0.0)
			speed = Vector2(1.5, 3.5)
			material.scale_min = 0.035
			material.scale_max = 0.075
			material.scale_curve = _curve([Vector2(0.0, 1.0), Vector2(0.8, 1.0), Vector2(1.0, 0.0)])
			material.angular_velocity_min = -360.0
			material.angular_velocity_max = 360.0
		"clump":
			# Heavy lumps torn off the back of the tyre, tumbling back to earth.
			emitter.amount = 48
			emitter.lifetime = 1.1
			_across_tyre(material)
			material.direction = Vector3(0.0, 1.0, 0.75)
			material.spread = 18.0
			material.gravity = Vector3(0.0, -9.8, 0.0)
			speed = Vector2(1.8, 5.2)
			material.scale_min = 0.05
			material.scale_max = 0.17
			material.particle_flag_rotate_y = true
			material.angle_min = 0.0
			material.angle_max = 360.0
			material.angular_velocity_min = -300.0
			material.angular_velocity_max = 300.0
			material.color_initial_ramp = _shades()
			material.scale_curve = _curve([Vector2(0.0, 0.8), Vector2(0.1, 1.0), Vector2(0.9, 1.0), Vector2(1.0, 0.0)])
		"drop":
			# A fan of small wet droplets, stretched along the way they fly.
			emitter.amount = 130
			emitter.lifetime = 0.8
			_across_tyre(material)
			material.direction = Vector3(0.0, 0.9, 1.0)
			material.spread = 32.0
			material.gravity = Vector3(0.0, -9.8, 0.0)
			material.damping_min = 0.3
			material.damping_max = 1.2
			speed = Vector2(1.6, 6.0)
			material.scale_min = 0.018
			material.scale_max = 0.055
			material.particle_flag_align_y = true
			material.color_initial_ramp = _shades()
			material.scale_curve = _curve([Vector2(0.0, 1.0), Vector2(0.8, 0.8), Vector2(1.0, 0.0)])
		"blade":
			# The odd thin blade of grass, tumbling off the tyre.
			emitter.amount = 6
			emitter.lifetime = 0.7
			material.direction = Vector3(0.0, 0.9, 1.0)
			material.spread = 30.0
			material.gravity = Vector3(0.0, -6.0, 0.0)
			speed = Vector2(1.2, 2.6)
			material.scale_min = 0.8
			material.scale_max = 1.3
			material.particle_flag_align_y = true
			material.scale_curve = _curve([Vector2(0.0, 1.0), Vector2(0.8, 1.0), Vector2(1.0, 0.0)])

		"splash":
			# A sheet of drops thrown up and out to the sides.
			emitter.amount = 90
			emitter.lifetime = 0.85
			_across_tyre(material)
			material.direction = Vector3(0.0, 1.0, 0.35)
			material.spread = 48.0
			material.gravity = Vector3(0.0, -9.8, 0.0)
			speed = Vector2(1.0, 4.4)
			material.scale_min = 0.02
			material.scale_max = 0.06
			material.particle_flag_align_y = true
			material.scale_curve = _curve([Vector2(0.0, 1.0), Vector2(0.8, 0.9), Vector2(1.0, 0.0)])
		"ring":
			# Rings that widen and fade where the tyre has been.
			emitter.amount = 7
			emitter.lifetime = 1.9
			material.inherit_velocity_ratio = 0.0
			material.direction = Vector3.UP
			material.spread = 0.0
			material.gravity = Vector3.ZERO
			material.scale_min = 0.8
			material.scale_max = 1.25
			material.scale_curve = _curve([Vector2(0.0, 0.25), Vector2(1.0, 1.0)])
			material.color_ramp = _fade([Vector2(0.0, 0.0), Vector2(0.1, 1.0), Vector2(1.0, 0.0)])

	emitter.set_meta("speed_min", speed.x)
	emitter.set_meta("speed_max", speed.y)
	return emitter


func _build_meshes() -> void:
	# Particle colours already arrive in linear space, so no sRGB conversion here.
	var solid := StandardMaterial3D.new()
	solid.vertex_color_use_as_albedo = true
	solid.roughness = 0.9

	# Dust: soft round billboards that always face the camera.
	var soft := StandardMaterial3D.new()
	soft.vertex_color_use_as_albedo = true
	soft.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	soft.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	soft.billboard_keep_scale = true
	soft.roughness = 1.0
	soft.disable_receive_shadows = true
	var blob := Gradient.new()
	blob.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
	blob.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.55), Color(1, 1, 1, 0)])
	var blob_texture := GradientTexture2D.new()
	blob_texture.gradient = blob
	blob_texture.fill = GradientTexture2D.FILL_RADIAL
	blob_texture.fill_from = Vector2(0.5, 0.5)
	blob_texture.fill_to = Vector2(0.5, 0.0)
	blob_texture.width = 64
	blob_texture.height = 64
	soft.albedo_texture = blob_texture

	var puff := QuadMesh.new()
	puff.size = Vector2(1.4, 1.4)
	puff.material = soft
	_meshes["puff"] = puff

	var chip := BoxMesh.new()
	chip.material = solid
	_meshes["chip"] = chip

	# Mud: damp but not glossy, or it mirrors the sky and turns grey. Lumps are lopsided.
	var wet := StandardMaterial3D.new()
	wet.vertex_color_use_as_albedo = true
	wet.roughness = 0.8
	wet.metallic_specular = 0.2
	_meshes["clump"] = _lump(Vector3(1.0, 0.7, 0.8), 6, 3, 0.7, wet)
	_meshes["drop"] = _lump(Vector3(0.7, 2.2, 0.7), 5, 2, 0.2, wet)

	# Water: bright little drops, and a flat ring.
	var clear := StandardMaterial3D.new()
	clear.vertex_color_use_as_albedo = true
	clear.roughness = 0.25
	_meshes["splash"] = _lump(Vector3(0.7, 1.7, 0.7), 5, 2, 0.15, clear)
	var ring := PlaneMesh.new()
	ring.size = Vector2(2.4, 2.4)
	var ripple := soft.duplicate() as StandardMaterial3D
	ripple.billboard_mode = BaseMaterial3D.BILLBOARD_DISABLED
	ripple.render_priority = DrawOrder.RIPPLES
	var band := Gradient.new()
	band.offsets = PackedFloat32Array([0.0, 0.7, 0.84, 0.92, 1.0])
	band.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 0.04), Color(1, 1, 1, 0.75), Color(1, 1, 1, 0.1), Color(1, 1, 1, 0)])
	var band_texture := blob_texture.duplicate() as GradientTexture2D
	band_texture.gradient = band
	band_texture.width = 128
	band_texture.height = 128
	ripple.albedo_texture = band_texture
	ring.material = ripple
	_meshes["ring"] = ring

	var blade := BoxMesh.new()
	blade.size = Vector3(0.025, 0.2, 0.008)
	blade.material = solid
	_meshes["blade"] = blade


## A faceted blob about 1 m across before stretching.
func _lump(stretch: Vector3, segments: int, rings: int, wobble: float, material: Material) -> ArrayMesh:
	var sphere := SphereMesh.new()
	sphere.radius = 0.5
	sphere.height = 1.0
	sphere.radial_segments = segments
	sphere.rings = rings
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	LowPoly.add_part(st, sphere, Transform3D(Basis.from_scale(stretch), Vector3.ZERO), Color.WHITE, wobble)
	var mesh := st.commit()
	mesh.surface_set_material(0, material)
	return mesh


## Particles start anywhere across the width of the tyre.
func _across_tyre(material: ParticleProcessMaterial) -> void:
	material.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	material.emission_box_extents = Vector3(0.17, 0.05, 0.1)


## Each bit of mud is a slightly different shade.
func _shades() -> GradientTexture1D:
	var gradient := Gradient.new()
	gradient.colors = PackedColorArray([Color(0.72, 0.72, 0.72), Color.WHITE])
	var texture := GradientTexture1D.new()
	texture.gradient = gradient
	return texture


func _curve(points: Array) -> CurveTexture:
	var curve := Curve.new()
	for p in points:
		curve.add_point(p)
	var texture := CurveTexture.new()
	texture.curve = curve
	return texture


## A white gradient whose alpha follows the given (offset, alpha) points.
func _fade(points: Array) -> GradientTexture1D:
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array()
	gradient.colors = PackedColorArray()
	for p in points:
		gradient.add_point(p.x, Color(1.0, 1.0, 1.0, p.y))
	var texture := GradientTexture1D.new()
	texture.gradient = gradient
	return texture
