class_name CarDamage
extends Node3D
## Crashes and what they do to the car.
##
## A crash is the car suddenly losing most of its speed while touching
## something side-on: a tree, a rock, a cliff. Driving up and over a rock
## keeps the car moving and doesn't count.
##   - Every crash throws up bits of whatever was hit (bark and leaves, rock
##     chips, dirt) and a few flakes of paint, and shakes the camera.
##   - Trees take a knock and fall after a dozen (see Vegetation).
##   - After STEAM_AFTER real crashes the radiator steams a little.
##   - After CRASHES_TO_BREAK the engine smokes and dies over a few seconds;
##     if that last crash was faster than FIRE_KMH, it then catches fire.
##   - Any crash faster than EXPLODE_KMH blows the car up on the spot.
## A wrecked car can be swapped for a fresh one with R / Y.

signal crashed(kmh: float, what: String)

@export var car_path: NodePath
@export var world_path: NodePath
@export var vegetation_path: NodePath
@export var camera_path: NodePath

const TREE_KNOCK_KMH := 5.0     ## Bumps this fast count as a knock on a tree.
const DAMAGE_KMH := 12.0        ## Crashes this fast count toward breaking the car.
const STEAM_AFTER := 5
const CRASHES_TO_BREAK := 9
const FIRE_KMH := 25.0
const EXPLODE_KMH := 37.0
const ENGINE_DIES_IN := 7.0     ## Seconds of smoking before the engine stops.
const CRASH_WINDOW := 14        ## Physics steps (~0.12 s) a crash's speed loss must happen within.

enum State { FINE, BREAKING, WRECKED }

var crashes := 0
var state := State.FINE
var exploded := false
var last_crash_kmh := 0.0

var _car: Car
var _world: World
var _vegetation: Vegetation
var _camera: Camera3D
var _speeds: Array[Vector3] = []   # Horizontal velocity over the last few physics steps.
var _cooldown := 0.0
var _burn_when_dead := false
var _steam: GPUParticles3D
var _smoke: GPUParticles3D
var _fire: GPUParticles3D
var _fire_light: OmniLight3D
var _paint: StandardMaterial3D
var _paint_color: Color
var _glass: StandardMaterial3D
var _glass_color: Color
var _prompt: Label
var _shake := 0.0
var _prompt_fade: Tween


func _ready() -> void:
	add_to_group("car_damage")
	_car = get_node(car_path)
	_world = get_node(world_path)
	_vegetation = get_node(vegetation_path)
	_camera = get_node(camera_path)
	_car.contact_monitor = true
	_car.max_contacts_reported = 8

	_paint = (_car.get_node("Body") as MeshInstance3D).get_active_material(0) as StandardMaterial3D
	_paint_color = _paint.albedo_color
	_glass = (_car.get_node("Cabin") as MeshInstance3D).get_active_material(0) as StandardMaterial3D
	_glass_color = _glass.albedo_color

	# Steam, smoke and fire come out of the engine bay under the bonnet.
	var engine := Vector3(0.0, 0.45, -1.3)
	_steam = Effects.make_smoke(false)
	_smoke = Effects.make_smoke(true)
	_fire = Effects.make_fire()
	for emitter in [_steam, _smoke, _fire]:
		_car.add_child(emitter)
		emitter.position = engine
	_fire_light = OmniLight3D.new()
	_fire_light.light_color = Color(1.0, 0.55, 0.2)
	_fire_light.omni_range = 9.0
	_fire_light.light_energy = 0.0
	_fire_light.position = engine + Vector3.UP * 0.8
	_car.add_child(_fire_light)

	var layer := CanvasLayer.new()
	layer.layer = 5
	add_child(layer)
	_prompt = Label.new()
	_prompt.text = "Your car is done for.   Press R / Y for a fresh one."
	_prompt.add_theme_font_size_override("font_size", 26)
	_prompt.add_theme_color_override("font_color", Color(0.98, 0.95, 0.88))
	_prompt.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.6))
	_prompt.add_theme_constant_override("outline_size", 8)
	_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_KEEP_WIDTH, 0)
	_prompt.offset_top = -170.0
	_prompt.offset_bottom = -130.0
	_prompt.modulate.a = 0.0
	layer.add_child(_prompt)


func _process(delta: float) -> void:
	if _car.wrecked and Input.is_action_just_pressed("reset_car"):
		repair()
	if _fire.emitting:
		_fire_light.light_energy = 2.2 + sin(Time.get_ticks_msec() * 0.023) * 0.5 + randf() * 0.6
	# A brief, smooth camera shake after a crash: small, and gone in a moment.
	_shake = move_toward(_shake, 0.0, delta * 2.2)
	var t := Time.get_ticks_msec() * 0.001
	var amount: float = _shake * _shake * 0.12 * Settings.read("camera_shake")
	_camera.h_offset = (sin(t * 37.0) + sin(t * 23.0 + 1.7) * 0.6) * amount
	_camera.v_offset = (sin(t * 29.0 + 0.6) + sin(t * 41.0) * 0.5) * amount


func _physics_process(delta: float) -> void:
	if _car.freeze or _car.is_recovering():
		_speeds.clear()
		return
	if state == State.BREAKING:
		_car.power = move_toward(_car.power, 0.0, delta / ENGINE_DIES_IN)
		if _car.power <= 0.0:
			_die()

	var v := _car.linear_velocity
	var now := Vector3(v.x, 0.0, v.z)
	_speeds.append(now)
	if _speeds.size() > CRASH_WINDOW:
		_speeds.pop_front()
	_cooldown -= delta
	if _cooldown > 0.0:
		return
	# A crash: a big part of the speed gone within about a tenth of a second.
	var before := Vector3.ZERO
	for s in _speeds:
		if s.length() > before.length():
			before = s
	if before.length() - now.length() < 1.6 or now.length() > before.length() * 0.65:
		return
	var hit := _find_hit(before)
	if hit.is_empty():
		return
	_cooldown = 0.5
	_speeds.clear()
	_crash(hit, before)


## The contact that stopped the car: something side-on (not the ground below).
func _find_hit(before: Vector3) -> Dictionary:
	var body_state := PhysicsServer3D.body_get_direct_state(_car.get_rid())
	if body_state == null:
		return {}
	var direction := before.normalized()
	var best := {}
	var best_score := 0.25
	for i in body_state.get_contact_count():
		var normal := body_state.get_contact_local_normal(i)
		if absf(normal.y) > 0.75:
			continue
		var score := absf(normal.dot(direction))
		if score > best_score:
			best_score = score
			best = {
				"at": body_state.get_contact_local_position(i),
				"collider": body_state.get_contact_collider_object(i),
				"shape": body_state.get_contact_collider_shape(i),
			}
	return best


func _crash(hit: Dictionary, before: Vector3) -> void:
	var kmh := before.length() * 3.6
	last_crash_kmh = kmh
	var direction := before.normalized()
	var strength := clampf((kmh - 5.0) / 35.0, 0.0, 1.0)
	var at: Vector3 = hit.at

	# What was hit, and the bits it throws up.
	var collider: Object = hit.collider
	var handled := false
	var what := "ground"
	if collider is StaticBody3D and not collider.has_meta("fallen"):
		var body := collider as StaticBody3D
		var owner_id := body.shape_find_owner(hit.shape)
		var shape_node := body.shape_owner_get_owner(owner_id) as Node
		if shape_node and shape_node.has_meta("prop_index"):
			var chunk := body.get_parent() as Node3D
			var index: int = shape_node.get_meta("prop_index")
			var prop: int = chunk.get_meta("data").props[index][0]
			if prop in WorldGen.TREES:
				what = "tree"
				if kmh >= TREE_KNOCK_KMH:
					_vegetation.hit_tree(chunk, index, at, direction, strength)
				handled = true
			elif prop in WorldGen.ROCKS:
				what = "rock"
				var rock := Color(0.72, 0.43, 0.31) if prop == WorldGen.Prop.RED_ROCK else Color(0.56, 0.54, 0.5)
				Effects.burst(self, at, "rock", -direction, rock, 0.6 + strength)
				handled = true
	if not handled:
		var ground: Color = _world.surface_at_local(at)[1]
		Effects.burst(self, at, "dirt", -direction, ground, 0.6 + strength)
	Effects.burst(self, at, "paint", direction, _paint.albedo_color, 0.5 + strength)
	_shake = maxf(_shake, 0.2 + 0.6 * strength)
	crashed.emit(kmh, what)

	if kmh < DAMAGE_KMH or state == State.WRECKED:
		return
	crashes += 1
	if kmh > EXPLODE_KMH:
		_explode()
	elif state == State.BREAKING:
		_burn_when_dead = _burn_when_dead or kmh > FIRE_KMH
	elif crashes >= CRASHES_TO_BREAK:
		_break_down(kmh > FIRE_KMH)
	elif crashes >= STEAM_AFTER:
		_steam.emitting = true


## The engine is failing: thick smoke, and the power fades away.
func _break_down(burn: bool) -> void:
	state = State.BREAKING
	_burn_when_dead = burn
	_steam.emitting = false
	_smoke.emitting = true


func _die() -> void:
	state = State.WRECKED
	_car.wrecked = true
	_car.power = 0.0
	if _burn_when_dead:
		_ignite()
	_show_prompt(2.0)


func _explode() -> void:
	state = State.WRECKED
	exploded = true
	_car.wrecked = true
	_car.power = 0.0
	Effects.explosion(self, _car.global_position + Vector3.UP * 0.5, _paint_color)
	# The blast throws the car up and gives it a spin.
	_car.apply_central_impulse(Vector3.UP * _car.mass * 6.0 + Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)) * _car.mass * 1.5)
	_car.apply_torque_impulse(Vector3(randf_range(-1, 1), randf_range(-0.5, 0.5), randf_range(-1, 1)) * _car.mass * 1.6)
	var scorch := create_tween().set_parallel()
	scorch.tween_property(_paint, "albedo_color", Color(0.14, 0.12, 0.11), 0.6)
	scorch.tween_property(_glass, "albedo_color", Color(0.05, 0.05, 0.05), 0.6)
	_steam.emitting = false
	_smoke.emitting = true
	_ignite()
	_shake = 1.4
	_show_prompt(3.0)


func _ignite() -> void:
	_fire.emitting = true


func _show_prompt(after: float) -> void:
	if _prompt_fade:
		_prompt_fade.kill()
	_prompt_fade = create_tween()
	_prompt_fade.tween_interval(after)
	_prompt_fade.tween_property(_prompt, "modulate:a", 1.0, 0.8)


## A fresh car: damage gone, paint back, set upright where it stands.
func repair() -> void:
	state = State.FINE
	crashes = 0
	exploded = false
	_burn_when_dead = false
	for emitter in [_steam, _smoke, _fire]:
		emitter.emitting = false
	_fire_light.light_energy = 0.0
	_paint.albedo_color = _paint_color
	_glass.albedo_color = _glass_color
	if _prompt_fade:
		_prompt_fade.kill()
	_prompt.modulate.a = 0.0
	_car.power = 1.0
	_car.wrecked = false
	_car.recover()
