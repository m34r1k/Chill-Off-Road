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
##   - The engine has a condition from 1 to 0. What a crash costs it depends on
##     how hard the car hit (twice the speed does far more than twice the harm,
##     and a glancing blow does less) and on where: the nose, right in front of
##     the engine, counts in full, the doors a little, the back hardly at all.
##   - The bottom of the car counts too. A rock that slams into it hurts the
##     engine or the gearbox, whichever is above it, by how fast it slammed in.
##     A skid plate over that part takes most of the blow.
##   - The gearbox has a condition of its own. A worn one shifts slowly; at 0 it
##     breaks, and the engine can rev all it likes without moving the car.
##   - A worn engine steams, more and more the worse it gets.
##   - At 0 it smokes and dies over a few seconds, and catches fire if the last
##     hit was a hard one. Only a single huge hit blows the car up.
##   - Once the car is done for, a card says what happened and why.
## A wrecked car can be swapped for a fresh one with R / Y.

signal crashed(kmh: float, what: String)

@export var car_path: NodePath
@export var world_path: NodePath
@export var vegetation_path: NodePath
@export var camera_path: NodePath

const TREE_KNOCK_KMH := 5.0     ## Bumps this fast count as a knock on a tree.
## Speeds for a square, head-on hit. Anywhere else on the car it takes more.
const HARMLESS_KMH := 10.0      ## Up to this does the engine no harm.
const FIRE_KMH := 25.0          ## A finishing hit this hard starts a fire.
const EXPLODE_KMH := 37.0       ## One hit this hard uses up a whole healthy engine at once.
const GEARBOX_FROM := -0.65     ## Where along the car the engine ends and the gearbox starts...
const GEARBOX_TO := 0.65        ## ...and where that ends (m, the nose at -1.95).
const PLATE_LETS_THROUGH := 0.15  ## How much of a blow gets past a skid plate.
const STEAM_BELOW := 0.75       ## Engine condition where it starts to steam.
const ENGINE_DIES_IN := 7.0     ## Seconds of smoking before the engine stops.
const CRASH_WINDOW := 14        ## Physics steps (~0.12 s) a crash's speed loss must happen within.

enum State { FINE, BREAKING, WRECKED }

var engine := 1.0               ## The engine's condition: 1 = like new, 0 = dead.
var gearbox := 1.0              ## The gearbox's, the same way.
## Crashes that hurt either: {what, where, part, kmh, cost, left, under, plate}.
var hits: Array[Dictionary] = []
var state := State.FINE
var exploded := false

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
var _style: CarStyle
var _card_layer: CanvasLayer
var _card: PanelContainer
var _card_title: Label
var _card_text: Label
var _shake := 0.0
var _card_fade: Tween


func _ready() -> void:
	add_to_group("car_damage")
	_car = get_node(car_path)
	_world = get_node(world_path)
	_vegetation = get_node(vegetation_path)
	_camera = get_node(camera_path)
	_car.contact_monitor = true
	_car.max_contacts_reported = 8

	_style = _car.get_node("Style")

	# Steam, smoke and fire come out of the engine bay under the bonnet.
	var bay := Vector3(0.0, 0.45, -1.3)
	_steam = Effects.make_smoke(false)
	_smoke = Effects.make_smoke(true)
	_fire = Effects.make_fire()
	for emitter in [_steam, _smoke, _fire]:
		_car.add_child(emitter)
		emitter.position = bay
	_fire_light = OmniLight3D.new()
	_fire_light.light_color = Color(1.0, 0.55, 0.2)
	_fire_light.omni_range = 9.0
	_fire_light.light_energy = 0.0
	_fire_light.position = bay + Vector3.UP * 0.8
	_car.add_child(_fire_light)

	_build_card()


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
	if _car.wrecked and Input.is_action_just_pressed("reset_car"):
		repair()
	if _fire.emitting:
		_fire_light.light_energy = 2.2 + sin(Time.get_ticks_msec() * 0.023) * 0.5 + randf() * 0.6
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
	if before.length() - now.length() < 1.6 or now.length() > before.length() * 0.65:
		return
	var hit := _find_hit(before)
	if hit.is_empty():
		return
	_cooldown = 0.5
	_speeds.clear()
	_crash(hit, before)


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


## What a hit costs the engine when the engine takes all of it. The harm grows
## with the square of the speed, like the energy of a real crash.
static func harm(kmh: float) -> float:
	var spare := HARMLESS_KMH * HARMLESS_KMH
	return maxf(kmh * kmh - spare, 0.0) / (EXPLODE_KMH * EXPLODE_KMH - spare)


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
	if collider is StaticBody3D and collider.has_meta("fallen"):
		what = "a fallen tree"
	elif collider is StaticBody3D:
		var body := collider as StaticBody3D
		var owner_id := body.shape_find_owner(hit.shape)
		var shape_node := body.shape_owner_get_owner(owner_id) as Node
		if shape_node and shape_node.has_meta("prop_index"):
			var chunk := body.get_parent() as Node3D
			var index: int = shape_node.get_meta("prop_index")
			var prop: int = chunk.get_meta("data").props[index][0]
			if prop in WorldGen.TREES:
				what = "a cactus" if prop == WorldGen.Prop.CACTUS else "a tree"
				if kmh >= TREE_KNOCK_KMH:
					_vegetation.hit_tree(chunk, index, at, direction, strength)
				handled = true
			elif prop in WorldGen.ROCKS:
				what = "a rock"
				var rock := Color(0.72, 0.43, 0.31) if prop == WorldGen.Prop.RED_ROCK else Color(0.56, 0.54, 0.5)
				Effects.burst(self, at, "rock", -direction, rock, 0.6 + strength)
				handled = true
	if not handled:
		var ground: Color = _world.surface_at_local(at)[1]
		Effects.burst(self, at, "dirt", -direction, ground, 0.6 + strength)
	Effects.burst(self, at, "paint", direction, CarStyle.paint_material.albedo_color, 0.5 + strength)
	_shake = maxf(_shake, 0.2 + 0.6 * strength)
	crashed.emit(kmh, what)

	if state == State.WRECKED:
		return
	var to_car := _car.global_basis.inverse()
	var part := part_hit(_car.to_local(at), to_car * (hit.normal as Vector3), to_car * direction, what in ["a tree", "a cactus"])
	var under: bool = part.get("under", false)
	var which: String = part.get("part", "engine")
	var plates: int = Settings.read("skid_plates")
	var plate := under and plates >= (2 if which == "gearbox" else 1)
	# Slamming down on open ground spreads the blow; a rock drives it into one spot.
	var spread := 0.4 if under and what == "the ground" else 1.0
	var impact: float = hit.impact if hit.has("impact") else kmh * hit.square
	var cost: float = harm(impact) * part.share * spread * (PLATE_LETS_THROUGH if plate else 1.0)
	if cost <= 0.0:
		return
	var left := gearbox if which == "gearbox" else engine
	hits.append({"what": what, "where": part.where, "part": which, "kmh": kmh, "cost": cost, "left": left, "under": under, "plate": plate})
	if which == "gearbox":
		gearbox = maxf(gearbox - cost, 0.0)
		_car.drivetrain.wear = 1.0 - gearbox
		if gearbox <= 0.0:
			_break_gearbox()
		return
	engine = maxf(engine - cost, 0.0)
	if cost >= 1.0:
		_explode()
	elif state == State.BREAKING:
		_burn_when_dead = _burn_when_dead or cost >= harm(FIRE_KMH)
	elif engine <= 0.0:
		_break_down(cost >= harm(FIRE_KMH))
	elif engine < STEAM_BELOW:
		_steam.emitting = true
		_steam.amount_ratio = remap(engine, STEAM_BELOW, 0.0, 0.3, 1.0)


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
	_style.scorch()
	_steam.emitting = false
	_smoke.emitting = true
	_ignite()
	_shake = 1.4
	_show_card(2.5)


func _ignite() -> void:
	_fire.emitting = true


func _show_card(after: float) -> void:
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
		if earlier.size() == 1:
			text += " An earlier crash had already worn the %s down to %d%%.\nThat one: %s." % [last.part, worn, worst_text]
		else:
			text += " Earlier crashes had already worn the %s down to %d%%.\nThe worst of those: %s." % [last.part, worn, worst_text]
	if _burn_when_dead and not _car.drivetrain.broken:
		if last.cost >= harm(FIRE_KMH):
			text += "\nThe last hit was hard enough to start a fire."
		else:
			text += "\nAnother hard hit while it was failing started a fire."
	return text


## A fresh car: damage gone, paint back, set upright where it stands.
func repair() -> void:
	state = State.FINE
	engine = 1.0
	gearbox = 1.0
	_car.drivetrain.wear = 0.0
	_car.drivetrain.broken = false
	hits.clear()
	_last_straw = 0
	exploded = false
	_burn_when_dead = false
	for emitter in [_steam, _smoke, _fire]:
		emitter.emitting = false
	_fire_light.light_energy = 0.0
	_style.restore()
	if _card_fade:
		_card_fade.kill()
	_card.modulate.a = 0.0
	_car.power = 1.0
	_car.wrecked = false
	_car.recover()
