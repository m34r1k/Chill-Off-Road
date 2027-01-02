class_name CarDamage
extends Node3D
## Crashes and what they do to the car.
##
## A crash is the car suddenly losing most of its speed while touching
## something side-on: a tree, a rock, a cliff. Driving up and over a rock
## keeps the car moving and doesn't count.
##   - Every crash throws up bits of whatever was hit (bark and leaves, rock
##     chips, dirt) and a few flakes of paint, and shakes the camera.
##   - Trees fall when hit fast enough or often enough (see Vegetation), and the car
##     carries on with the speed it has left. Only the part of the blow the tree
##     stood up to harms the car.
##   - The engine has a condition from 1 to 0. What a crash costs it depends on
##     how hard the car hit (twice the speed does far more than twice the harm,
##     and a glancing blow does less) and on where: the nose, right in front of
##     the engine, counts in full, the doors a little, the back hardly at all.
##   - The bottom of the car counts too. A rock that slams into it hurts the
##     engine or the gearbox, whichever is above it, by how fast it slammed in.
##     A skid plate over that part takes most of the blow.
##   - The gearbox has a condition of its own. A worn one shifts slowly; at 0 it
##     breaks, and the engine can rev all it likes without moving the car.
##   - Long before that, damage can be felt (see _feel): a worn engine pulls less
##     and misses beats, and steams more and more the worse it gets. A nose that's
##     pushed in leaks coolant: worked hard, the engine overheats, and holds back
##     until it has cooled down. A worn gearbox slips, lets go of its gear and
##     loses the top ones. Bent wheels pull to one side, wobble and steer badly,
##     and a flat tire drags (see Wheel). The player is told about each.
##   - Tires pop on their own: when one runs over a rock too fast, comes down on
##     the ground too hard, or meets a cactus. The air pressure matters: a soft
##     tire gives way round a rock but gets pinched in a hard landing, and a hard
##     one the other way round.
##   - Water in the engine stops it and wears it too (see Wading).
##   - At 0 it smokes and dies over a few seconds, and catches fire if the last
##     hit was a hard one. Only a single huge hit, at highway speed, blows the car
##     up. Either way the fire blackens it bit by bit, from the engine outward (see
##     CarBurn).
##   - Whatever is hit gets bent out of shape (see CarDents), by how fast it was
##     hit.
##   - Damage that only shows starts much earlier and never touches how the car drives
##     (see _touch). Every knock on the body leaves a ding and scuffed paint,
##     sliding along something scratches it (see CarMarks), and glass, lamps and mirrors
##     near a knock break. So rolling over ruins the bodywork and the windows, but the
##     car carries on, as long as it didn't come down hard enough to bend a wheel.
##   - Once the car is done for, a card says what happened and why.
## All of that is Real mode. In Chill mode nothing breaks, bends or pops: a crash
## only throws up bits of what was hit, and trees still fall.
## R / Y repairs all of it and sets the car upright; so does a button in the
## Tuning tab, without moving it.

signal crashed(kmh: float, what: String)

@export var car_path: NodePath
@export var world_path: NodePath
@export var vegetation_path: NodePath
@export var camera_path: NodePath

const TREE_KNOCK_KMH := 5.0     ## Bumps this fast count as a knock on a tree.
## Speeds for a square, head-on hit. Anywhere else on the car it takes more.
const HARMLESS_KMH := 10.0      ## Up to this does the engine no harm.
const FIRE_KMH := 25.0          ## A finishing hit this hard starts a fire.
const BREAKS_KMH := 65.0        ## One hit this hard finishes a healthy engine.
const EXPLODE_KMH := 100.0      ## One hit this hard blows the car up.
const STRIKE_BREAKS_KMH := 37.0 ## Slammed straight into from below, the engine and gearbox take less.
const GEARBOX_FROM := -0.65     ## Where along the car the engine ends and the gearbox starts...
const GEARBOX_TO := 0.65        ## ...and where that ends (m, the nose at -1.95).
const PLATE_LETS_THROUGH := 0.15  ## How much of a blow gets past a skid plate.
const STEAM_BELOW := 0.75       ## Engine condition where it starts to steam.
const HEATS := 0.3              ## How fast a leaking engine heats up when worked hard (1/s)...
const COOLS := 0.045            ## ...and how fast any engine cools (1/s).
const COOLED := 0.55            ## It gives full power again once it's down to this.
const SNOW_SOFTENS := 0.6       ## Landing in snow.
const PULL_FELT := 0.03         ## How far out of line the front wheels are before it's worth telling (radians).
## How fast a tire can hit something before it pops, at standard pressure (m/s).
const ROCK_POPS := 4.4          ## A rock: about 27 km/h over a small one.
const GROUND_POPS := 7.5        ## Open ground: a drop of about 3 m.
const SPINES_POP := 0.6         ## A cactus on the ground.
const TIRE_REACH := 0.75        ## How near a wheel a crash has to be to cut its tire (m).
const DROWNING := 0.3           ## What swallowing water costs the engine.
const MISSES_BELOW := 0.9       ## ...and where it starts to miss beats.
const ENGINE_DIES_IN := 7.0     ## Seconds of smoking before the engine stops.
const CRASH_WINDOW := 14        ## Physics steps (~0.12 s) a crash's speed loss must happen within.

const BAY := Vector3(0.0, 0.45, -1.3)   ## Where steam, smoke and flames come out.
const WHEEL_NAMES := ["front left wheel", "front right wheel", "rear left wheel", "rear right wheel"]
const TIRE_NAMES := ["front left", "front right", "rear left", "rear right"]

enum State { FINE, BREAKING, WRECKED }

var engine := 1.0               ## The engine's condition: 1 = like new, 0 = dead.
var gearbox := 1.0              ## The gearbox's, the same way.
## Crashes that hurt either: {what, where, part, kmh, cost, left, under, plate}.
var hits: Array[Dictionary] = []
var state := State.FINE
var exploded := false
var leak := 0.0                 ## How badly the radiator leaks, 0..1.
var heat := 0.0                 ## 0 = normal, 1 = overheated.

var _told := {}                 # Faults the player knows about.
var _popped: Array[int] = []        # Tires that have just popped, and aren't told about yet...
var _pop_cause := ""                # ...and what did it.
var _tell_in := 0.0
var _tire_rest := 1.0               # Seconds until tires can pop again.
var _luck := [1.0, 1.0, 1.0, 1.0]   # No two tires give way at quite the same moment.
var _car: Car
var _world: World
var _vegetation: Vegetation
var _camera: OrbitCamera
var _speeds: Array[Vector3] = []   # Horizontal velocity over the last few physics steps.
var _cooldown := 0.0
var _velocity := Vector3.ZERO     # As it was one physics step ago.
var _spin := Vector3.ZERO
var _burn_when_dead := false
var _last_straw := 0             # Index in `hits` of the one that finished the engine.
var _steam: GPUParticles3D
var _smoke: GPUParticles3D
var _fire: GPUParticles3D
var _fire_light: OmniLight3D
var _burn: CarBurn
var _dents: CarDents
var _bay: EngineBay
var _marks: CarMarks
var _sore: Array = []             # Spots that have just been hit: [where on the car, how far around (m), seconds left].
var _card_layer: CanvasLayer
var _card: PanelContainer
var _card_title: Label
var _card_text: Label
var _shake := 0.0
var _card_fade: Tween


func _ready() -> void:
	add_to_group("car_damage")
	add_to_group("settings")
	_car = get_node(car_path)
	_world = get_node(world_path)
	_vegetation = get_node(vegetation_path)
	_camera = get_node(camera_path)
	_car.contact_monitor = true
	_car.max_contacts_reported = 24

	_burn = CarBurn.new()
	_car.add_child(_burn)
	_dents = _car.get_node("Dents")
	_marks = CarMarks.new()
	_marks.name = "Marks"
	_car.add_child(_marks)
	_dents.set_marks(_marks)
	_dents.shattered.connect(_on_shattered)
	_bay = _car.get_node("EngineBay")
	for i in _car.wheels.size():
		_car.wheels[i].popped.connect(_on_popped.bind(i))
	_car.replaced.connect(repair.bind(false))

	# Steam, smoke and fire come out of the engine bay under the bonnet.
	_steam = Effects.make_smoke(false)
	_smoke = Effects.make_smoke(true)
	_fire = Effects.make_fire()
	for emitter in [_steam, _smoke, _fire]:
		_car.add_child(emitter)
		emitter.position = BAY
	_fire_light = OmniLight3D.new()
	_fire_light.light_color = Color(1.0, 0.55, 0.2)
	_fire_light.omni_range = 9.0
	_fire_light.light_energy = 0.0
	_fire_light.position = BAY + Vector3.UP * 0.8
	_car.add_child(_fire_light)

	_build_card()


## Going over to Chill mode takes any damage with it.
func apply_settings() -> void:
	if Settings.chill() and (state != State.FINE or is_damaged()):
		repair(false)


func _build_card() -> void:
	_card_layer = CanvasLayer.new()
	_card_layer.layer = 5
	add_child(_card_layer)
	_card = PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(Hud.BACKGROUND, 0.88)
	style.set_corner_radius_all(12)
	style.border_color = Color(Hud.INK, 0.25)
	style.set_border_width_all(1)
	style.set_content_margin_all(20)
	_card.add_theme_stylebox_override("panel", style)
	_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card.modulate.a = 0.0
	_card_layer.add_child(_card)
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 10)
	_card.add_child(rows)
	_card_title = _card_label(rows, 26, 1.0)
	_card_text = _card_label(rows, 18, 0.9)
	_card_label(rows, 16, 0.65).text = "Press R / Y for a fresh car"
	# At the top, over the sky, so the wreck stays in view.
	_card.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_card.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_card.offset_top = 36.0
	_card.offset_bottom = 36.0


func _card_label(parent: Control, size: int, strength: float) -> Label:
	var label := Label.new()
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", Color(Hud.INK, strength))
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size.x = 540.0
	parent.add_child(label)
	return label


## The card steps aside for the menu and the map, which pause the game.
func _notification(what: int) -> void:
	if _card_layer and (what == NOTIFICATION_PAUSED or what == NOTIFICATION_UNPAUSED):
		_card_layer.visible = what == NOTIFICATION_UNPAUSED


func _process(delta: float) -> void:
	if Input.is_action_just_pressed("reset_car"):
		_car.recover(repair.bind(false))
	for emitter in [_steam, _smoke, _fire]:
		if emitter.emitting:
			emitter.visible = true
	if _fire.emitting:
		_fire_light.light_energy = 2.2 + sin(Time.get_ticks_msec() * 0.023) * 0.5 + randf() * 0.6
		# The flames follow the burn along the car.
		var along := smoothstep(CarBurn.NOSE, CarBurn.ALL * 0.7, _burn.reach)
		_fire.position = BAY + Vector3(0.0, 0.0, 1.0) * along
		_fire.amount_ratio = lerpf(0.65, 1.0, along)
		(_fire.process_material as ParticleProcessMaterial).emission_box_extents = Vector3(0.6, 0.1 + 0.2 * along, 0.7 + 0.9 * along)
	# A brief, smooth camera shake after a crash: small, and gone in a moment.
	_shake = move_toward(_shake, 0.0, delta * 2.2)
	var t := Time.get_ticks_msec() * 0.001
	var amount: float = _shake * _shake * 0.12 * Settings.read("camera_shake")
	_camera.shake = Vector2(sin(t * 37.0) + sin(t * 23.0 + 1.7) * 0.6, sin(t * 29.0 + 0.6) + sin(t * 41.0) * 0.5) * amount


func _physics_process(delta: float) -> void:
	var velocity_before := _velocity
	var spin_before := _spin
	_velocity = _car.linear_velocity
	_spin = _car.angular_velocity
	if _car.freeze or _car.is_recovering():
		_speeds.clear()
		_velocity = Vector3.ZERO
		_spin = Vector3.ZERO
		if _car.is_recovering():
			_cooldown = 1.0 # being set down again isn't a crash
			_tire_rest = 1.0
		return
	# Turning a failing engine off is a way to stop it from getting any worse.
	if state == State.BREAKING and _car.drivetrain.running:
		_car.power = move_toward(_car.power, 0.0, delta / ENGINE_DIES_IN)
		if _car.power <= 0.0:
			_die()

	_warm(delta)
	_check_tires(delta)
	var v := _car.linear_velocity
	var now := Vector3(v.x, 0.0, v.z)
	_speeds.append(now)
	if _speeds.size() > CRASH_WINDOW:
		_speeds.pop_front()
	_cooldown -= delta
	for spot in _sore:
		spot[2] -= delta
	_sore = _sore.filter(func(spot: Array) -> bool: return spot[2] > 0.0)
	if _cooldown > 0.0:
		_touch(velocity_before, spin_before)
		return
	var strike := _find_strike(velocity_before, spin_before)
	if not strike.is_empty():
		_cooldown = 0.5
		_speeds.clear()
		_crash(strike, velocity_before)
		return
	# A crash: a big part of the speed gone within about a tenth of a second.
	var before := Vector3.ZERO
	for s in _speeds:
		if s.length() > before.length():
			before = s
	var hit := {}
	if before.length() - now.length() >= 1.6 and now.length() <= before.length() * 0.65:
		hit = _find_hit(before)
	if hit.is_empty():
		_touch(velocity_before, spin_before)
		return
	_cooldown = 0.5
	_speeds.clear()
	_crash(hit, before)


## Pops tires that have just been hit too hard by what's under them.
func _check_tires(delta: float) -> void:
	if _tell_in > 0.0:
		_tell_in -= delta
		if _tell_in <= 0.0:
			_tell()
	_tire_rest -= delta
	if Settings.chill():
		return
	for i in _car.wheels.size():
		var wheel := _car.wheels[i]
		if wheel.blow < 0.5:
			_luck[i] = randf_range(0.95, 1.2)
		elif _tire_rest <= 0.0 and not wheel.is_flat():
			var under := _under(wheel)
			var limit := tire_limit(under, Settings.read("tire_pressure"))
			if under == "the ground":
				limit *= 1.0 + 2.0 * wheel.sink_target # mud, sand and snow are soft to land in
			if wheel.blow > limit * _luck[i]:
				_pop(i, under)


## What a tire is standing on.
func _under(wheel: Wheel) -> String:
	var body := wheel.struck as StaticBody3D
	if body == null:
		return "the ground"
	if body.has_meta("fallen"):
		return "a cactus" if body.get_meta("fallen") == WorldGen.Prop.CACTUS else "a fallen tree"
	var shape := body.shape_owner_get_owner(body.shape_find_owner(wheel.struck_shape)) as Node
	if shape and shape.has_meta("prop_index"):
		var prop := _prop(body, shape)
		if prop in WorldGen.ROCKS:
			return "a rock"
		return "a cactus" if prop == WorldGen.Prop.CACTUS else "a tree"
	return "the ground"


## How fast a tire with this much air in it can hit something and survive (m/s).
static func tire_limit(what: String, psi: float) -> float:
	var soft := clampf(inverse_lerp(Wheel.PRESSURE_STANDARD, Wheel.PRESSURE_LOW, psi), 0.0, 1.0)
	var hard := clampf(inverse_lerp(Wheel.PRESSURE_STANDARD, Wheel.PRESSURE_HIGH, psi), 0.0, 1.0)
	match what:
		"a rock":
			return ROCK_POPS * (1.0 + 0.3 * soft - 0.2 * hard)
		"a cactus":
			return SPINES_POP
	return GROUND_POPS * (1.0 - 0.3 * soft + 0.15 * hard)


func _pop(i: int, cause: String) -> void:
	if not _car.wheels[i].is_flat():
		_pop_cause = cause
		_car.wheels[i].puncture()


## A tire has lost its air: cut, burst, or knocked off its rim in a crash.
func _on_popped(i: int) -> void:
	if exploded:
		return
	var wheel := _car.wheels[i]
	var out := _car.global_basis.x * signf(wheel.position.x)
	Effects.burst(self, _car.to_global(wheel.hub().origin) + out * 0.15 - _car.global_basis.y * 0.2, "tire", out + _velocity * 0.12, _world.surface_at_local(wheel.global_position)[1])
	_shake = maxf(_shake, 0.45)
	_popped.append(i)
	_tell_in = 0.15 # others may be about to go as well


## The contact that stopped the car: something side-on (not the ground below).
## "square" is how directly it was hit: 1 = straight into it, 0 = scraping past.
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
				"normal": normal,
				"square": score,
				"collider": body_state.get_contact_collider_object(i),
				"shape": body_state.get_contact_collider_shape(i),
			}
	if best.is_empty():
		return best
	# A flat bumper touches in several points: the middle of them is where it hit.
	var sum := Vector3.ZERO
	var count := 0
	for i in body_state.get_contact_count():
		if body_state.get_contact_collider_object(i) == best.collider \
				and body_state.get_contact_collider_shape(i) == best.shape \
				and body_state.get_contact_local_normal(i).dot(best.normal) > 0.9:
			sum += body_state.get_contact_local_position(i)
			count += 1
	best.at = sum / count
	return best


## Everything else that touches the body: coming down on its roof or side, or scraping
## past a tree. This is where the damage comes from that can only be seen.
func _touch(velocity: Vector3, spin: Vector3) -> void:
	var body_state := PhysicsServer3D.body_get_direct_state(_car.get_rid())
	if body_state == null or body_state.get_contact_count() == 0:
		return
	for patch in _patches(body_state, velocity, spin):
		var kmh: float = patch.closing * 3.6
		var at: Vector3 = patch.at
		var kind := "flat"
		var collider := patch.collider as StaticBody3D
		var owner: Node = collider.shape_owner_get_owner(collider.shape_find_owner(patch.shape)) if collider else null
		if owner and owner.has_meta("prop_index"):
			kind = "post" if _prop(collider, owner) in WorldGen.TREES else "lump"
			if kind == "post" and kmh > HARMLESS_KMH and not _is_sore(at):
				_vegetation.hit_tree(collider.get_parent(), owner.get_meta("prop_index"), at, velocity.normalized(), clampf((kmh - 5.0) / 35.0, 0.0, 1.0), kmh)
		if Settings.chill():
			if kmh > HARMLESS_KMH:
				_sore.append([_car.to_local(at), 0.45, 0.3])
			continue
		_mark(patch, kind, kmh, velocity)


func _mark(patch: Dictionary, kind: String, kmh: float, velocity: Vector3) -> void:
	var at: Vector3 = patch.at
	if patch.tire:
		# It takes a good deal to hurt the car through its tires.
		if kmh >= CarDents.BENDS_WHEELS_KMH and not _is_sore(at):
			_dent(at, patch.normal, velocity.normalized(), kmh, kind)
		return
	var surface := _world.surface_at_local(at) if kind == "flat" else [World.Surface.GRAVEL, Color.BLACK]
	var snow: bool = surface[0] == World.Surface.SNOW
	var dirty: bool = kind == "flat" and not surface[0] in [World.Surface.SNOW, World.Surface.ICE, World.Surface.WATER]
	var to_car := _car.global_basis.inverse()
	var normal: Vector3 = to_car * (patch.normal as Vector3)
	var moving: Vector3 = to_car * (patch.moving as Vector3)
	var points: PackedVector3Array = patch.points
	if not snow:
		# Somewhere on whatever part of it is touching.
		var spot := points[randi() % points.size()].lerp(points[randi() % points.size()], randf())
		_marks.scrape(spot, normal, moving, dirty)
	else:
		kmh *= SNOW_SOFTENS
	if kmh < CarDents.DINGS_FROM or _is_sore(at):
		return
	_marks.scuff(points, normal, moving, kmh * (0.3 if snow else 1.0), dirty)
	_dents.shock(points, kmh)
	if kmh > HARMLESS_KMH:
		_shake = maxf(_shake, clampf(kmh / 60.0, 0.0, 0.6))
		if dirty:
			Effects.burst(self, at, "dirt", Vector3.UP, surface[1], clampf(kmh / 45.0, 0.2, 1.0))
		_dent(at, patch.normal, velocity.normalized(), kmh, kind, true)
	else:
		_sore.append([_car.to_local(at), 0.35, 0.3])
		_dents.ding(_car.to_local(at), _inward(normal, _car.to_local(at)), kmh)


## The contacts of this moment, put together by what they touch and which way that
## faces. `closing` is how fast the two came together (m/s), `at` where that was
## fastest, `points` all of it in the car's space. Not the underside: see _find_strike.
func _patches(body_state: PhysicsDirectBodyState3D, velocity: Vector3, spin: Vector3) -> Array[Dictionary]:
	var patches: Array[Dictionary] = []
	for i in body_state.get_contact_count():
		var at := body_state.get_contact_local_position(i)
		var normal := body_state.get_contact_local_normal(i)
		var spot := _car.to_local(at)
		if spot.y < -0.2 and absf(normal.dot(_car.global_basis.y)) > 0.6:
			continue
		var moving := velocity + spin.cross(at - _car.global_position)
		var closing := absf(moving.dot(normal))
		var collider := body_state.get_contact_collider_object(i)
		var tire := _car.is_tire(body_state.get_contact_local_shape(i))
		var mine: Dictionary = {}
		for patch in patches:
			if patch.collider == collider and patch.tire == tire and normal.dot(patch.normal) > 0.9 and (not tire or spot.distance_to(patch.points[0]) < 0.6):
				mine = patch
				break
		if mine.is_empty():
			mine = {"collider": collider, "shape": body_state.get_contact_collider_shape(i), "tire": tire, "points": PackedVector3Array(), "closing": -1.0}
			patches.append(mine)
		mine.points.append(spot)
		if closing > mine.closing:
			mine.closing = closing
			mine.at = at
			mine.normal = normal
			mine.moving = moving
	return patches


func _is_sore(at: Vector3) -> bool:
	var spot := _car.to_local(at)
	for sore in _sore:
		if spot.distance_to(sore[0]) < sore[1]:
			return true
	return false


## Whichever way along `normal` goes into the car. All in the car's space.
static func _inward(normal: Vector3, at: Vector3) -> Vector3:
	return -normal if normal.dot(at - Vector3(0.0, 0.2, at.z * 0.8)) > 0.0 else normal


func _on_shattered(at: Vector3) -> void:
	var out := _car.global_basis * (at - Vector3(0.0, 0.3, at.z)).normalized()
	Effects.burst(self, _car.to_global(at), "glass", out + _velocity * 0.1, Color.WHITE, 1.0 if absf(at.x) < 0.9 and at.y > 0.4 else 0.4)


func _prop(body: StaticBody3D, shape: Node) -> int:
	return body.get_parent().get_meta("data").props[shape.get_meta("prop_index")][0]


## Bends the car. Returns how far in it went (m).
func _dent(at: Vector3, normal: Vector3, direction: Vector3, kmh: float, kind: String, rolled := false) -> float:
	if _is_sore(at):
		return 0.0
	_sore.append([_car.to_local(at), 0.6 if rolled else 1.3, 0.35 if rolled else 0.5])
	# Away from whatever it was, and partly against the way the car was going.
	if normal.dot(direction) > 0.0:
		normal = -normal
	var to_car := _car.global_basis.inverse()
	return _dents.push(_car.to_local(at), to_car * (normal * 0.75 - direction * 0.35), kmh, kind, rolled)


## Something slamming into the bottom of the car, hard enough to do harm. Found
## from how fast the two came together rather than from lost speed, since a rock
## can wreck a gearbox without slowing the car much.
func _find_strike(velocity: Vector3, spin: Vector3) -> Dictionary:
	var body_state := PhysicsServer3D.body_get_direct_state(_car.get_rid())
	if body_state == null:
		return {}
	var hardest := {}
	var fastest := HARMLESS_KMH / 3.6
	for i in body_state.get_contact_count():
		var at := body_state.get_contact_local_position(i)
		var normal := body_state.get_contact_local_normal(i)
		if _car.to_local(at).y > -0.2 or absf(normal.dot(_car.global_basis.y)) < 0.6:
			continue
		if normal.dot(_car.global_basis.y) < 0.0:
			normal = -normal
		var closing := -(velocity + spin.cross(at - _car.global_position)).dot(normal)
		if closing > fastest:
			fastest = closing
			hardest = {
				"at": at,
				"normal": normal,
				"impact": closing * 3.6,
				"collider": body_state.get_contact_collider_object(i),
				"shape": body_state.get_contact_collider_shape(i),
			}
	return hardest


## What a hit costs the engine when the engine takes all of it: 1 finishes a healthy
## one. The harm grows with the square of the speed, like the energy of a real crash.
static func harm(kmh: float) -> float:
	var spare := HARMLESS_KMH * HARMLESS_KMH
	return maxf(kmh * kmh - spare, 0.0) / (BREAKS_KMH * BREAKS_KMH - spare)


## Which part of the car was hit, in words, and how much of the blow (0..1)
## reaches the engine, or the gearbox if that's the `part`. All in the car's own
## space: the nose is at -z, the left at -x.
static func part_hit(at: Vector3, normal: Vector3, direction: Vector3, tall := false) -> Dictionary:
	var side := "left" if at.x < 0.0 else "right"
	var along := absf(normal.z)
	var across := absf(normal.x)
	# The engine sits in the front: the farther back the blow, the less it gets.
	var nearness := 1.0 - smoothstep(-1.6, 1.2, at.z)
	if at.y > 0.45:
		return {"where": "with the cabin", "share": 0.3}
	if at.y < -0.2 and absf(normal.y) > maxf(along, across):
		# The engine hangs low in the nose, the gearbox under the seats. Out to
		# the sides there's only floor below them.
		var below := lerpf(1.0, 0.4, smoothstep(0.35, 0.75, absf(at.x)))
		if at.z < GEARBOX_FROM:
			return {"where": "with the bottom of the engine", "share": below, "under": true}
		if at.z < GEARBOX_TO:
			return {"where": "with the bottom of the gearbox", "share": below, "under": true, "part": "gearbox"}
		return {"where": "with the underside, at the back", "share": 0.05, "under": true, "part": "gearbox"}
	var corner := at.z < -1.5 and direction.z < -0.7
	if along >= across or corner:
		if at.z > 0.0:
			return {"where": "with the back", "share": 0.05}
		# Something low catches the lip below the bumper, not the grille. A tree
		# is too tall for that: it gets the whole nose.
		if at.y < -0.2 and not tall:
			return {"where": "with the bottom of the engine", "share": lerpf(1.0, 0.5, smoothstep(0.4, 0.8, absf(at.x))), "under": true}
		var off_center := smoothstep(0.35, 0.85, absf(at.x))
		return {
			"where": "head-on" if off_center < 0.3 else "with the front %s corner" % side,
			"share": lerpf(1.0, 0.65, off_center),
		}
	var where := "with the %s side" % side
	if at.z < -0.8:
		where = "with the %s side, right by the engine" % side
	elif at.z > 1.0:
		where = "with the back %s corner" % side
	return {"where": where, "share": lerpf(0.05, 0.6, nearness)}


func _crash(hit: Dictionary, before: Vector3) -> void:
	var kmh := before.length() * 3.6
	var direction := before.normalized()
	var strength := clampf((kmh - 5.0) / 35.0, 0.0, 1.0)
	var at: Vector3 = hit.at

	# What was hit, and the bits it throws up.
	var collider: Object = hit.collider
	var handled := false
	var what := "the ground"
	var impact: float = hit.impact if hit.has("impact") else kmh * hit.square
	var kept := 0.0         # Of the speed, by going right through a tree.
	if collider is StaticBody3D and collider.has_meta("fallen"):
		what = "a fallen cactus" if collider.get_meta("fallen") == WorldGen.Prop.CACTUS else "a fallen tree"
	elif collider is StaticBody3D:
		var body := collider as StaticBody3D
		var owner_id := body.shape_find_owner(hit.shape)
		var shape_node := body.shape_owner_get_owner(owner_id) as Node
		if shape_node and shape_node.has_meta("prop_index"):
			var chunk := body.get_parent() as Node3D
			var index: int = shape_node.get_meta("prop_index")
			var prop := _prop(body, shape_node)
			if prop in WorldGen.TREES:
				what = "a cactus" if prop == WorldGen.Prop.CACTUS else "a tree"
				if kmh >= TREE_KNOCK_KMH:
					kept = _vegetation.hit_tree(chunk, index, at, direction, strength, impact)
				handled = true
			elif prop in WorldGen.ROCKS:
				what = "a rock"
				var rock := Color(0.72, 0.43, 0.31) if prop == WorldGen.Prop.RED_ROCK else Color(0.56, 0.54, 0.5)
				Effects.burst(self, at, "rock", -direction, rock, 0.6 + strength)
				handled = true
	if not handled:
		var ground: Color = _world.surface_at_local(at)[1]
		Effects.burst(self, at, "dirt", -direction, ground, 0.6 + strength)
	if kept > 0.0:
		_car.linear_velocity = Vector3(before.x * kept, _car.linear_velocity.y, before.z * kept)
		_car.angular_velocity *= 0.3
		impact *= sqrt(1.0 - kept * kept) # the rest of it went on through
	if Settings.chill():
		_shake = maxf(_shake, 0.1 + 0.3 * strength)
		crashed.emit(kmh, what)
		return
	Effects.burst(self, at, "paint", direction, CarStyle.paint_material.albedo_color, 0.5 + strength)
	_shake = maxf(_shake, 0.2 + 0.6 * strength)
	crashed.emit(kmh, what)

	var kind := "post" if what in ["a tree", "a cactus"] else ("lump" if what in ["a rock", "a fallen tree", "a fallen cactus"] else "flat")
	var to_car := _car.global_basis.inverse()
	if _popped.is_empty():
		_pop_cause = "the crash"
	if what in ["a rock", "a cactus", "a fallen cactus"] and _tire_rest <= 0.0:
		_cut_tires(at, "a rock" if what == "a rock" else "a cactus", impact / 3.6)
	var depth := _dent(at, hit.normal, direction, impact, kind)
	if not hit.has("impact"):
		var spot := _car.to_local(at)
		var sliding := to_car * before * sqrt(1.0 - hit.square * hit.square)
		_marks.scuff(PackedVector3Array([spot + Vector3(-0.15, 0.0, 0.0), spot + Vector3(0.15, 0.1, 0.0)]), to_car * (hit.normal as Vector3), sliding, impact, false)
		_dents.shock(PackedVector3Array([spot]), impact)
	if depth > 0.05 and not hit.has("impact") and kept == 0.0:
		# The nose gives way, so the car keeps going that little bit further.
		_car.linear_velocity = direction * minf(before.length() * 0.45, depth / 0.07)

	_tell.call_deferred()
	if state == State.WRECKED:
		return
	var part := part_hit(_car.to_local(at), to_car * (hit.normal as Vector3), to_car * direction, what in ["a tree", "a cactus"])
	var under: bool = part.get("under", false)
	var which: String = part.get("part", "engine")
	var plates: int = Settings.read("skid_plates")
	var plate := under and plates >= (2 if which == "gearbox" else 1)
	# Slamming down on open ground spreads the blow; a rock drives it into one spot.
	var spread := 0.4 if under and what == "the ground" else 1.0
	var blow: float = harm(impact) * part.share * spread * (PLATE_LETS_THROUGH if plate else 1.0)
	var cost := blow / harm(STRIKE_BREAKS_KMH) if hit.has("impact") else blow
	var hot := blow >= harm(FIRE_KMH)
	if cost <= 0.0:
		return
	var left := gearbox if which == "gearbox" else engine
	hits.append({"what": what, "where": part.where, "part": which, "kmh": kmh, "cost": cost, "left": left, "under": under, "plate": plate, "hot": hot})
	if which == "gearbox":
		gearbox = maxf(gearbox - cost, 0.0)
		_feel()
		if gearbox <= 0.0:
			_break_gearbox()
		return
	engine = maxf(engine - cost, 0.0)
	if _car.to_local(at).z < -1.2:
		leak = minf(leak + cost * 1.25, 1.0)
	_feel()
	if blow >= harm(EXPLODE_KMH):
		_explode()
	elif state == State.BREAKING:
		_burn_when_dead = _burn_when_dead or hot
	elif engine <= 0.0:
		_break_down(hot)


## A crash into something sharp takes the tires right next to it.
func _cut_tires(at: Vector3, what: String, speed: float) -> void:
	if speed < tire_limit(what, Settings.read("tire_pressure")):
		return
	var spot := _car.to_local(at)
	for i in _car.wheels.size():
		var wheel := _car.wheels[i].position
		if Vector2(spot.x - wheel.x, spot.z - wheel.z).length() < TIRE_REACH and (spot.y < 0.3 or what == "a cactus"):
			_pop(i, what)


## How much of its power an engine in this condition still has.
static func strength(condition: float) -> float:
	return 1.0 - 0.78 * pow(1.0 - condition, 0.65)


## Passes the damage on to the parts that drive the car.
func _feel() -> void:
	var drive := _car.drivetrain
	drive.wear = 1.0 - gearbox
	drive.roughness = clampf(1.0 - engine / MISSES_BELOW, 0.0, 1.0)
	if state == State.FINE:
		_car.power = strength(engine)


## A leaking engine heats up when it's worked and cools when it isn't.
func _warm(delta: float) -> void:
	var drive := _car.drivetrain
	if state == State.WRECKED:
		drive.limp = false
		return
	var work := drive.throttle * (0.4 + 0.6 * drive.rpm / drive.redline)
	var air := 1.0 + 0.8 * clampf(absf(_car.forward_speed()) / 15.0, 0.0, 1.0)
	heat = clampf(heat + (work * leak * HEATS - COOLS * air * (1.0 - 0.6 * leak)) * delta, 0.0, 1.0)
	if heat >= 1.0 and not drive.limp:
		drive.limp = true
		_tell()
	elif heat < COOLED and drive.limp:
		drive.limp = false
		_tell()
	if state == State.FINE:
		var steam := maxf(remap(engine, STEAM_BELOW, 0.0, 0.3, 1.0) if engine < STEAM_BELOW else 0.0, heat * 0.9 if heat > 0.35 else 0.0)
		_steam.emitting = steam > 0.0
		if steam > 0.0:
			_steam.amount_ratio = steam


## Everything that's wrong and can be felt, worst first: [name, how bad (so that
## it's told again when it gets worse), what to tell the player].
func faults() -> Array[Array]:
	var list: Array[Array] = []
	var drive := _car.drivetrain
	if drive.limp:
		list.append(["heat", 1, "Overheated. The engine holds back until it cools down, so ease off."])
	if state == State.BREAKING:
		list.append(["engine", 9, "The engine is dying."])
	elif engine < 0.97:
		var left := roundi(strength(engine) * 100.0)
		list.append(["engine", int((1.0 - engine) * 6.0), ("Engine damaged: %d%% of its power left" % left) + (", and it's misfiring." if engine < MISSES_BELOW else ".")])
	if leak > 0.22 and not drive.limp:
		list.append(["leak", int(leak * 2.0), "The radiator leaks. Push it hard and the engine overheats."])
	var gone := drive.gears.size() - drive.top_gear()
	if not drive.broken and gearbox < 0.9:
		var text := "Gearbox damaged: it shifts slowly" + (" and slips." if gearbox < 0.8 else ".")
		if gone > 0:
			text = "Gearbox damaged: it slips, and gear %d is the highest left." % drive.top_gear()
		list.append(["gearbox", gone + (1 if gearbox < 0.8 else 0), text])
	var toe := (_car.wheels[0].toe() + _car.wheels[1].toe()) * 0.5
	var bent := PackedStringArray()
	var flat: Array[int] = []
	for i in _car.wheels.size():
		if _car.wheels[i].is_flat():
			flat.append(i)
		if _car.wheels[i].bent() > 0.12:
			bent.append(WHEEL_NAMES[i])
	var pull := ""
	if absf(toe) > PULL_FELT:
		pull = " The steering pulls to the %s." % ("left" if toe > 0.0 else "right")
	if not flat.is_empty():
		list.append(["flat", flat.size(), "Flat %s: %s.%s" % ["tire" if flat.size() == 1 else "tires", _tire_names(flat), _flat_effect(flat)]])
	if not bent.is_empty():
		list.append(["bent", bent.size(), "%s: bent.%s" % [_sentence(bent), pull]])
	return list


## "front left, front right and rear left".
func _list(words: PackedStringArray) -> String:
	if words.size() < 2:
		return "".join(words)
	return ", ".join(words.slice(0, -1)) + " and " + words[-1]


func _tire_names(tires: Array[int]) -> String:
	return _list(PackedStringArray(tires.map(func(i: int) -> String: return TIRE_NAMES[i])))


func _sentence(words: PackedStringArray) -> String:
	var text := _list(words)
	return text[0].to_upper() + text.substr(1)


## What these flat tires (numbers) do to the driving. One in front pulls the
## steering to its side.
func _flat_effect(tires: Array[int]) -> String:
	var text := " It drags" if tires.size() == 1 else " They drag"
	if tires.has(0) != tires.has(1):
		text += (" and pulls" if tires.size() == 1 else " and pull") + " to the %s" % ("left" if tires.has(0) else "right")
	return text + "."


## What popped, and why.
func _pop_text() -> String:
	_popped.sort()
	var tires := "all four tires" if _popped.size() == 4 else "your %s %s" % [_tire_names(_popped), "tire" if _popped.size() == 1 else "tires"]
	var text := "POP! You hit the ground too hard and burst %s."
	match _pop_cause:
		"a rock":
			text = "POP! A sharp rock cut %s."
		"a cactus":
			text = "POP! Cactus spines went through %s."
		"a tree", "a fallen tree":
			text = "POP! A tree trunk burst %s."
		"the crash":
			text = "POP! The crash burst %s."
	return text % tires + _flat_effect(_popped)


## The engine has swallowed water and stopped. In Real mode it's the worse for it.
func drown(news: String) -> void:
	if not Settings.chill() and state != State.WRECKED:
		hits.append({"what": "water", "where": "", "part": "engine", "kmh": 0.0, "cost": DROWNING, "left": engine, "under": false, "plate": false, "hot": false})
		engine = maxf(engine - DROWNING, 0.0)
		_feel()
		if engine <= 0.0:
			_last_straw = hits.size() - 1
			_burn_when_dead = false
			_die()
			return
	_tell(news)


## Tells the player what has just gone wrong, or got worse, after any other `news`.
func _tell(news := "") -> void:
	var now := {}
	var lines := PackedStringArray([news] if news else [])
	for fault in faults():
		now[fault[0]] = fault[1]
		if fault[0] == "flat" and not _popped.is_empty():
			continue # says so itself
		if fault[1] > _told.get(fault[0], -1):
			lines.append(fault[2])
	if _told.has("heat") and not now.has("heat") and state == State.FINE:
		lines.append("The engine has cooled down.")
	_told = now
	if not _popped.is_empty():
		lines.insert(0, _pop_text())
		_popped.clear()
		_tell_in = 0.0
	if state != State.WRECKED and not lines.is_empty():
		get_tree().call_group("hud", "tell", lines.slice(0, 4), Settings.accent())


## The engine is failing: thick smoke, and the power fades away.
func _break_down(burn: bool) -> void:
	state = State.BREAKING
	_last_straw = hits.size() - 1
	_burn_when_dead = burn
	_steam.emitting = false
	_smoke.emitting = true


## The gears are in pieces. The engine still runs, but nothing turns the wheels.
func _break_gearbox() -> void:
	_last_straw = hits.size() - 1
	state = State.WRECKED
	_car.wrecked = true
	_car.drivetrain.broken = true
	Effects.burst(self, _car.to_global(Vector3(0.0, -0.35, 0.0)), "rock", Vector3.DOWN, Color(0.4, 0.4, 0.42), 1.2)
	_show_card(1.2)


func _die() -> void:
	state = State.WRECKED
	_car.wrecked = true
	_car.power = 0.0
	if _burn_when_dead:
		_ignite()
	_show_card(1.0)


func _explode() -> void:
	state = State.WRECKED
	exploded = true
	_last_straw = hits.size() - 1
	engine = 0.0
	_car.wrecked = true
	_car.power = 0.0
	Effects.explosion(self, _car.global_position + Vector3.UP * 0.5, CarStyle.paint_color())
	# The blast throws the car up and gives it a spin.
	_car.apply_central_impulse(Vector3.UP * _car.mass * 6.0 + Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)) * _car.mass * 1.5)
	_car.apply_torque_impulse(Vector3(randf_range(-1, 1), randf_range(-0.5, 0.5), randf_range(-1, 1)) * _car.mass * 1.6)
	_dents.blast()
	_bay.blow_off(Vector3(randf_range(-2.0, 2.0), 0.0, randf_range(-2.0, 2.0)))
	_steam.emitting = false
	_smoke.emitting = true
	_ignite()
	_shake = 1.4
	_show_card(2.5)


func _ignite() -> void:
	_fire.emitting = true
	_burn.start(exploded)


func _show_card(after: float) -> void:
	get_tree().call_group("hud", "hush")
	_card_title.text = "Your gearbox broke" if _car.drivetrain.broken else "Your car blew up" if exploded else ("Your engine caught fire" if _burn_when_dead else "Your engine died")
	_card_title.add_theme_color_override("font_color", Settings.accent())
	_card_text.text = why()
	_card.offset_bottom = _card.offset_top # shrink to fit; it grows to hold the text
	if _card_fade:
		_card_fade.kill()
	_card_fade = create_tween()
	_card_fade.tween_interval(after)
	_card_fade.tween_property(_card, "modulate:a", 1.0, 0.8)


## Why the car is done for, in a few plain sentences.
func why() -> String:
	if hits.is_empty():
		return ""
	var last := hits[_last_straw]
	var text := "You hit %s %s at %s." % [last.what, last.where, Settings.speed_text(last.kmh / 3.6)]
	if last.what == "water":
		text = "Water got into the engine." + ("" if Settings.read("snorkel") else " Without a snorkel it breathes through the nose.")
	if last.under:
		text = "You came down on %s at %s, and it hit the bottom of the %s." if last.what == "the ground" else "You drove onto %s at %s, and it hit the bottom of the %s."
		text = text % [last.what, Settings.speed_text(last.kmh / 3.6), last.part]
		text += " Even the skid plate couldn't soak that up." if last.plate else " There was no skid plate to take the blow."
		if exploded:
			return text
	if exploded:
		if last.where == "head-on":
			return text + " The engine is right behind the nose, so it took the whole hit."
		return text + " At that speed, enough of the hit reached the engine to blow it up."
	var earlier := hits.slice(0, _last_straw).filter(func(hit: Dictionary) -> bool: return hit.part == last.part)
	if not earlier.is_empty():
		var worst: Dictionary = earlier[0]
		for hit: Dictionary in earlier:
			if hit.cost > worst.cost:
				worst = hit
		var worn := maxi(roundi(last.left * 100.0), 1)
		var worst_text := "%s, %s, at %s" % [worst.what, worst.where, Settings.speed_text(worst.kmh / 3.6)]
		if worst.what == "water":
			text += " Water it swallowed earlier had already worn it down to %d%%." % worn
		elif earlier.size() == 1:
			text += " An earlier crash had already worn the %s down to %d%%.\nThat one: %s." % [last.part, worn, worst_text]
		else:
			text += " Earlier crashes had already worn the %s down to %d%%.\nThe worst of those: %s." % [last.part, worn, worst_text]
	if _burn_when_dead and not _car.drivetrain.broken:
		if last.hot:
			text += "\nThe last hit was hard enough to start a fire."
		else:
			text += "\nAnother hard hit while it was failing started a fire."
	return text


func is_damaged() -> bool:
	return engine < 1.0 or gearbox < 1.0 or _dents.is_dented() or _dents.has_broken() or _marks.has_any() or _car.wheels.any(func(wheel: Wheel) -> bool: return wheel.is_flat())


func get_car() -> Car:
	return _car


## Takes the smoke and flames away while somebody is looking at the engine.
func clear_view(on: bool) -> void:
	for emitter in [_steam, _smoke, _fire]:
		emitter.visible = not on and emitter.emitting
	_fire_light.visible = not on


## A fresh car: damage gone, paint back, set upright where it stands.
func repair(upright := true) -> void:
	state = State.FINE
	engine = 1.0
	gearbox = 1.0
	leak = 0.0
	heat = 0.0
	_told.clear()
	_popped.clear()
	_tell_in = 0.0
	get_tree().call_group("hud", "hush")
	_car.drivetrain.limp = false
	_car.drivetrain.broken = false
	_car.drivetrain.cranking = 0.0
	_car.drivetrain.running = true
	hits.clear()
	_last_straw = 0
	exploded = false
	_burn_when_dead = false
	for emitter in [_steam, _smoke, _fire]:
		emitter.emitting = false
		if get_tree().paused:
			emitter.visible = false # it would hang in the air until the menu shuts
	_fire_light.light_energy = 0.0
	_burn.clear()
	_dents.clear()
	_marks.clear()
	_sore.clear()
	(_car.get_node("Chassis") as Chassis).place() # the game may be paused
	_bay.restore()
	if _card_fade:
		_card_fade.kill()
	_card.modulate.a = 0.0
	_feel()
	_car.wrecked = false
	if upright:
		_car.recover()
