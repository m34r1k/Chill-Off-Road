class_name Effects
## One-off particle bursts (crash debris, leaves, explosions) and the lasting
## smoke and fire a damaged car gives off. All particles live in world space.

static var _solid: StandardMaterial3D
static var _soft: StandardMaterial3D
static var _glow: StandardMaterial3D
static var _meshes := {}


## A short burst of bits flying out from `at`, mostly along `push`.
## kind: "bark", "leaves", "rock", "dirt", "cactus", "paint", "water".
static func burst(parent: Node, at: Vector3, kind: String, push: Vector3, color := Color.WHITE, strength := 1.0) -> void:
	var direction := push.normalized() if push.length() > 0.01 else Vector3.UP
	match kind:
		"bark":
			_spray(parent, at, direction + Vector3.UP * 0.6, "chip", Color(0.45, 0.32, 0.21), roundi(18 * strength), Vector2(2.5, 6.0), Vector2(0.09, 0.2), 50.0)
			_spray(parent, at, direction + Vector3.UP * 0.6, "chip", Color(0.62, 0.48, 0.32), roundi(8 * strength), Vector2(2.0, 5.0), Vector2(0.05, 0.12), 50.0)
			_spray(parent, at + Vector3.UP * 0.8, direction, "leaf", color, roundi(14 * strength), Vector2(1.0, 3.0), Vector2(0.9, 1.4), 70.0, -2.5, 2.0)
		"leaves":
			_spray(parent, at, Vector3.UP, "leaf", color, roundi(30 * strength), Vector2(0.4, 1.8), Vector2(0.9, 1.5), 180.0, -2.5, 2.8)
		"rock":
			_spray(parent, at, direction + Vector3.UP * 0.5, "chip", color, roundi(16 * strength), Vector2(2.0, 5.0), Vector2(0.06, 0.14), 50.0)
			_puffs(parent, at, direction, Color(color.lightened(0.2), 0.4), roundi(6 * strength), 1.0)
		"dirt":
			_spray(parent, at, direction, "clump", color, roundi(12 * strength), Vector2(1.5, 4.0), Vector2(0.06, 0.14), 50.0)
			_puffs(parent, at, direction, Color(color.lightened(0.15), 0.45), roundi(6 * strength), 1.2)
		"water":
			_spray(parent, at, direction, "clump", Color(0.62, 0.72, 0.74), roundi(46 * strength), Vector2(2.0, 3.5 + 4.5 * strength), Vector2(0.025, 0.08), 38.0, -9.8, 1.1)
			_puffs(parent, at, direction, Color(0.85, 0.9, 0.9, 0.3), roundi(9 * strength), 1.1)
		"cactus":
			_spray(parent, at, direction, "chip", color, roundi(14 * strength), Vector2(1.5, 4.0), Vector2(0.05, 0.1), 50.0)
		"tire":
			# The air blows dust and scraps of rubber out from under the rim.
			_spray(parent, at, direction + Vector3.UP * 0.3, "chip", Color(0.12, 0.12, 0.12), roundi(18 * strength), Vector2(2.0, 5.5), Vector2(0.02, 0.055), 45.0)
			_puffs(parent, at, direction, Color(color.lightened(0.35), 0.55), roundi(12 * strength), 0.9)
		"dust":
			_puffs(parent, at, direction, Color(color, 0.5), roundi(14 * strength), 1.6)
		"glass":
			_spray(parent, at, direction, "chip", Color(0.7, 0.8, 0.78), roundi(34 * strength), Vector2(0.8, 3.6), Vector2(0.012, 0.035), 70.0, -9.8, 1.0)
		"paint":
			_spray(parent, at, -direction, "chip", color, roundi(8 * strength), Vector2(1.0, 3.0), Vector2(0.03, 0.07), 60.0)


## The big one: a fireball, flying wreckage and a plume of black smoke.
static func explosion(parent: Node, at: Vector3, paint: Color) -> void:
	# Fireball.
	var fire := _emitter(parent, "flame", 120, 1.0)
	var fm := _process(fire, Vector3.UP, 180.0, Vector2(3.0, 8.0), Vector2(2.0, 3.6), Vector3(0.0, 2.5, 0.0))
	fm.damping_min = 5.0
	fm.damping_max = 7.0
	fm.emission_sphere_radius = 1.2
	fm.scale_curve = _curve([Vector2(0.0, 0.4), Vector2(0.25, 1.0), Vector2(1.0, 0.6)])
	fm.color_ramp = _ramp([[0.0, Color(1.0, 0.92, 0.6, 1.0)], [0.2, Color(1.0, 0.6, 0.15, 0.95)], [0.5, Color(0.75, 0.2, 0.05, 0.7)], [0.75, Color(0.18, 0.1, 0.07, 0.45)], [1.0, Color(0.1, 0.08, 0.07, 0.0)]])
	_fire_once(fire, at)
	# Wreckage.
	_spray(parent, at, Vector3.UP, "chip", paint, 26, Vector2(5.0, 13.0), Vector2(0.1, 0.3), 75.0, -9.8, 2.6)
	_spray(parent, at, Vector3.UP, "chip", Color(0.15, 0.14, 0.13), 18, Vector2(4.0, 11.0), Vector2(0.08, 0.22), 75.0, -9.8, 2.6)
	# Smoke rising after.
	var smoke := _emitter(parent, "puff", 40, 4.5)
	var sm := _process(smoke, Vector3.UP, 60.0, Vector2(1.0, 3.5), Vector2(2.0, 3.5), Vector3(0.0, 1.2, 0.0))
	sm.damping_min = 1.0
	sm.damping_max = 1.5
	sm.emission_sphere_radius = 1.0
	sm.scale_curve = _curve([Vector2(0.0, 0.4), Vector2(1.0, 1.0)])
	sm.color_ramp = _ramp([[0.0, Color(0.1, 0.09, 0.08, 0.0)], [0.1, Color(0.12, 0.11, 0.1, 0.8)], [1.0, Color(0.3, 0.3, 0.3, 0.0)]])
	smoke.explosiveness = 0.6
	_fire_once(smoke, at)
	# A bright flash.
	var flash := OmniLight3D.new()
	flash.light_color = Color(1.0, 0.7, 0.35)
	flash.omni_range = 30.0
	flash.light_energy = 16.0
	parent.add_child(flash)
	flash.global_position = at + Vector3.UP
	var fade := flash.create_tween()
	fade.tween_property(flash, "light_energy", 0.0, 0.8).set_ease(Tween.EASE_OUT)
	fade.tween_callback(flash.queue_free)


## Lasting smoke from the engine. Thin and pale when `dark` is false (a
## steaming radiator), thick and black when the engine is wrecked.
static func make_smoke(dark: bool) -> GPUParticles3D:
	var smoke := _emitter(null, "puff", 36 if dark else 14, 3.0 if dark else 2.0)
	var m := _process(smoke, Vector3.UP, 15.0, Vector2(0.8, 1.6), Vector2(0.7, 1.2) if dark else Vector2(0.4, 0.7), Vector3(0.0, 1.4, 0.0))
	m.damping_min = 0.6
	m.damping_max = 1.0
	m.emission_sphere_radius = 0.25
	m.scale_curve = _curve([Vector2(0.0, 0.3), Vector2(1.0, 1.6)])
	var base := Color(0.13, 0.12, 0.11) if dark else Color(0.85, 0.85, 0.85)
	m.color_ramp = _ramp([[0.0, Color(base, 0.0)], [0.12, Color(base, 0.75 if dark else 0.4)], [1.0, Color(base.lightened(0.2), 0.0)]])
	smoke.emitting = false
	return smoke


static func make_fire() -> GPUParticles3D:
	var fire := _emitter(null, "flame", 140, 0.9)
	var m := _process(fire, Vector3.UP, 12.0, Vector2(0.5, 1.5), Vector2(0.8, 1.4), Vector3(0.0, 3.5, 0.0))
	m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	m.emission_box_extents = Vector3(0.6, 0.1, 0.7)
	fire.sorting_offset = 1.0
	m.scale_curve = _curve([Vector2(0.0, 0.6), Vector2(0.3, 1.0), Vector2(1.0, 0.1)])
	m.color_ramp = _ramp([[0.0, Color(1.0, 0.85, 0.45, 0.0)], [0.1, Color(1.0, 0.7, 0.25, 0.9)], [0.45, Color(1.0, 0.4, 0.1, 0.75)], [1.0, Color(0.45, 0.1, 0.04, 0.0)]])
	fire.emitting = false
	return fire


# --- Building blocks -------------------------------------------------------------

static func _spray(parent: Node, at: Vector3, direction: Vector3, mesh: String, color: Color, amount: int,
		speed: Vector2, size: Vector2, spread: float, gravity := -9.8, lifetime := 1.2) -> void:
	if amount <= 0:
		return
	var p := _emitter(parent, mesh, amount, lifetime)
	var m := _process(p, direction, spread, speed, size, Vector3(0.0, gravity, 0.0))
	m.color = color
	m.angular_velocity_min = -400.0
	m.angular_velocity_max = 400.0
	m.scale_curve = _curve([Vector2(0.0, 1.0), Vector2(0.75, 1.0), Vector2(1.0, 0.0)])
	if mesh == "leaf":
		m.damping_min = 1.5
		m.damping_max = 3.0
		m.hue_variation_min = -0.03
		m.hue_variation_max = 0.03
	_fire_once(p, at)


static func _puffs(parent: Node, at: Vector3, direction: Vector3, color: Color, amount: int, size: float) -> void:
	if amount <= 0:
		return
	var p := _emitter(parent, "puff", amount, 1.6)
	var m := _process(p, direction + Vector3.UP * 0.5, 50.0, Vector2(0.8, 2.0), Vector2(0.6 * size, 1.0 * size), Vector3(0.0, 0.3, 0.0))
	m.color = color
	m.damping_min = 2.0
	m.damping_max = 2.5
	m.scale_curve = _curve([Vector2(0.0, 0.4), Vector2(1.0, 1.0)])
	m.color_ramp = _ramp([[0.0, Color(1, 1, 1, 0)], [0.12, Color(1, 1, 1, 1)], [1.0, Color(1, 1, 1, 0)]])
	_fire_once(p, at)


static func _emitter(parent: Node, mesh: String, amount: int, lifetime: float) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = maxi(amount, 1)
	p.lifetime = lifetime
	p.local_coords = false
	p.fixed_fps = 0
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.visibility_aabb = AABB(Vector3(-25.0, -10.0, -25.0), Vector3(50.0, 40.0, 50.0))
	p.draw_pass_1 = _mesh(mesh)
	if parent:
		parent.add_child(p)
	return p


static func _process(p: GPUParticles3D, direction: Vector3, spread: float, speed: Vector2, size: Vector2, gravity: Vector3) -> ParticleProcessMaterial:
	var m := ParticleProcessMaterial.new()
	m.direction = direction
	m.spread = spread
	m.initial_velocity_min = speed.x
	m.initial_velocity_max = speed.y
	m.scale_min = size.x
	m.scale_max = size.y
	m.gravity = gravity
	m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	m.emission_sphere_radius = 0.2
	p.process_material = m
	return m


## Emits everything at once, then frees the emitter when the last bit is gone.
static func _fire_once(p: GPUParticles3D, at: Vector3) -> void:
	p.global_position = at
	p.one_shot = true
	if p.explosiveness == 0.0:
		p.explosiveness = 0.92
	p.emitting = true
	p.get_tree().create_timer(p.lifetime + 0.5, false).timeout.connect(p.queue_free)


static func _mesh(kind: String) -> Mesh:
	if _meshes.has(kind):
		return _meshes[kind]
	if _solid == null:
		# Particle colours already arrive in linear space: no sRGB conversion.
		_solid = StandardMaterial3D.new()
		_solid.vertex_color_use_as_albedo = true
		_solid.roughness = 0.9
		_soft = StandardMaterial3D.new()
		_soft.vertex_color_use_as_albedo = true
		_soft.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_soft.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		_soft.billboard_keep_scale = true
		_soft.disable_receive_shadows = true
		_soft.albedo_texture = _blob_texture()
		_glow = StandardMaterial3D.new()
		_glow.vertex_color_use_as_albedo = true
		_glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		# Normal blending (not additive) so flames stay orange against snow and sky.
		_glow.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_glow.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		_glow.billboard_keep_scale = true
		_glow.albedo_texture = _blob_texture()
	var mesh: Mesh
	match kind:
		"chip":
			var box := BoxMesh.new()
			box.material = _solid
			mesh = box
		"clump":
			var sphere := SphereMesh.new()
			sphere.radius = 0.5
			sphere.height = 0.8
			sphere.radial_segments = 5
			sphere.rings = 2
			sphere.material = _solid
			mesh = sphere
		"leaf":
			# A flat little diamond: reads as a leaf from any angle.
			var leaf := SphereMesh.new()
			leaf.radius = 0.1
			leaf.height = 0.07
			leaf.radial_segments = 4
			leaf.rings = 1
			leaf.material = _solid
			mesh = leaf
		"puff":
			var quad := QuadMesh.new()
			quad.size = Vector2(1.2, 1.2)
			quad.material = _soft
			mesh = quad
		"flame":
			var quad := QuadMesh.new()
			quad.size = Vector2(1.0, 1.0)
			quad.material = _glow
			mesh = quad
	_meshes[kind] = mesh
	return mesh


static func _blob_texture() -> GradientTexture2D:
	var blob := Gradient.new()
	blob.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
	blob.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.55), Color(1, 1, 1, 0)])
	var texture := GradientTexture2D.new()
	texture.gradient = blob
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(0.5, 0.0)
	texture.width = 64
	texture.height = 64
	return texture


static func _curve(points: Array) -> CurveTexture:
	var curve := Curve.new()
	for p in points:
		curve.add_point(p)
	var texture := CurveTexture.new()
	texture.curve = curve
	return texture


## [[offset, Color], ...] -> gradient texture.
static func _ramp(stops: Array) -> GradientTexture1D:
	var gradient := Gradient.new()
	var offsets := PackedFloat32Array()
	var colors := PackedColorArray()
	for s in stops:
		offsets.append(s[0])
		colors.append(s[1])
	gradient.offsets = offsets
	gradient.colors = colors
	var texture := GradientTexture1D.new()
	texture.gradient = gradient
	return texture
