class_name Winch
extends Node3D
## The winch on the front bumper, once it's fitted in the Tuning tab. The player hooks
## its rope to a tree or a big rock and reels it in to pull the car out of trouble, or
## lets it out to come down a slope gently.
##
## Holding the key marks everything in reach; looking around picks one, letting go hooks
## on to it. It runs off the battery, so it works with the engine off, or dead.

const REACH := 22.0                 ## How far away it can hook on (m).
const LONGEST := 26.0               ## All the rope there is (m).
const SHORTEST := 0.9
const PULL := 38000.0               ## Where the motor stalls (N).
const HOLDS := 62000.0              ## Where its brake starts to slip (N).
const STIFF := 160000.0             ## The rope (N per m it's stretched).
const CALMS := 9000.0               ## Takes the bounce out of it (N per m/s).
const SPEED_IN := 1.15              ## With nothing on the rope, and winding up slack (m/s).
const SPEED_SLACK := 3.5
const SPEED_OUT := 1.0
const BIG_ROCK := 0.24              ## How far a rock has to stick out of the ground (m)...
const WIDE_ROCK := 1.3              ## ...and how wide it has to be, for the strap to hold.
const STRAP_HEIGHT := 0.5           ## Round a tree of standard size (m).

const MOUTH := Vector3(0.0, -0.165, -2.1)      ## Where the rope comes out of the bumper.
const DRUM := Vector3(0.0, 0.035, -2.05)
const DRUM_RADIUS := 0.048
const ROPE := 0.017
const HOOK_LENGTH := 0.1
const BITS := 18                    ## Of the drawn rope.
const SIDES := 5
const NAMES := {WorldGen.Prop.CACTUS: "cactus", WorldGen.Prop.ROCK: "rock", WorldGen.Prop.RED_ROCK: "rock", WorldGen.Prop.PINE: "pine"}

enum {STOWED, THROWN, HOOKED, COMING_BACK}

var world: World                    ## Set by main.gd.
var vegetation: Vegetation
var state := STOWED
var aiming := false                 ## The player is choosing what to hook on to.
var anchors: Array[Dictionary] = [] ## What's in reach meanwhile.
var picked := {}                    ## The one it would be, or is, hooked to.
var motor := 0.0                    ## What the lever does: 1 = reeling in, -1 = letting out.
var tension := 0.0                  ## In the rope (N).
var length := 0.0                   ## How much rope is out (m).

var _car: Car
var _dents: CarDents
var _drum: MeshInstance3D
var _hook: MeshInstance3D
var _rope: MeshInstance3D
var _strap: MeshInstance3D
var _rope_material: Material = preload("res://models/materials/rope.tres")
var _flight := 0.0                  # 0 = at the bumper, 1 = there.
var _fly_time := 0.5
var _from := Vector3.ZERO           # Where the hook was let go.
var _blocked := false               # The key was already down when the game went on.
var _look_again := 0.0
var _was_slack := true
var _motor_sound: AudioStreamPlayer3D
var _clank: AudioStreamPlayer3D
var _humming := 0.0


func _ready() -> void:
	_car = get_parent()
	_dents = _car.get_node("Dents")
	_drum = _part(preload("res://models/extras/winch_drum.res"))
	_hook = _part(preload("res://models/extras/winch_hook.res"))
	_hook.position = MOUTH
	_rope = _part(ImmediateMesh.new())
	_strap = _part(null)
	for loose in [_rope, _strap]:
		loose.top_level = true
		loose.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_motor_sound = _player(preload("res://sounds/engine/winch.wav"), true)
	_clank = _player(preload("res://sounds/engine/hook.wav"), false)
	add_to_group("settings")
	apply_settings()


func apply_settings() -> void:
	visible = is_fitted()
	_rope.visible = visible
	if not visible:
		stow()


static func is_fitted() -> bool:
	return Settings.read("front") == CarStyle.WINCH


func is_hooked() -> bool:
	return state == HOOKED


## The motor is moving the car, so the car shouldn't stand on its brakes.
func is_pulling() -> bool:
	return motor != 0.0 and tension > 200.0


## Letting go of the map or the menu with the same button isn't meant for the winch.
func _notification(what: int) -> void:
	if what == NOTIFICATION_UNPAUSED:
		_blocked = true
	elif what == NOTIFICATION_PAUSED:
		aiming = false
		if _motor_sound:
			_motor_sound.stop()


func _physics_process(delta: float) -> void:
	_listen(delta)
	motor = 0.0
	tension = 0.0
	if state == HOOKED:
		if not _holds():
			return
		motor = Input.get_action_strength("winch_in") - Input.get_action_strength("winch_out")
		motor = signf(motor) if absf(motor) > 0.3 else 0.0
		_pull(delta)


# --- Hooking on ---------------------------------------------------------------------------

func _listen(delta: float) -> void:
	if _blocked:
		_blocked = Input.is_action_pressed("winch")
		return
	if _car.freeze:
		aiming = false
		return
	if Input.is_action_just_pressed("winch"):
		if not is_fitted():
			_tell(["There's no winch. Fit one under Tuning, Body."], false)
		elif state in [THROWN, HOOKED]:
			let_go()
			_tell(["Unhooked"], false)
		else:
			aiming = true
			_look_again = 0.0
	if not aiming:
		return
	_look_again -= delta
	if _look_again <= 0.0:
		_look_again = 0.25
		anchors = find_anchors()
	picked = _aimed_at()
	if not Input.is_action_pressed("winch"):
		aiming = false
		if picked.is_empty():
			_tell(["Nothing to hook on to within %s. It takes a tree or a big rock." % Settings.distance_text(REACH)], false)
		else:
			hook(picked)


## Trees still standing and rocks big enough, in reach and not behind the car.
func find_anchors() -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	var mouth := _car.to_global(MOUTH)
	var nose := -_car.global_basis.z
	for chunk in world.chunks_near(mouth, 1):
		var data: Dictionary = chunk.get_meta("data")
		for i in data.props.size():
			var prop: int = data.props[i][0]
			if not prop in WorldGen.TREES and not prop in WorldGen.ROCKS:
				continue
			var xform: Transform3D = data.props[i][1]
			var way := chunk.position + xform.origin - mouth
			if way.length() > REACH or Vector3(way.x, 0.0, way.z).normalized().dot(nose) < -0.15:
				continue
			if world.fallen.has(Vector3i(data.coord.x, data.coord.y, i)):
				continue
			var anchor := _measure(chunk, i)
			if not anchor.is_empty():
				found.append(anchor)
	return found


## Where the strap goes round something, in its chunk's space. Empty if it's too small.
func _measure(chunk: Node3D, index: int) -> Dictionary:
	var item: Array = chunk.get_meta("data").props[index]
	var xform: Transform3D = item[1]
	var size := xform.basis.get_scale().x
	var anchor := {"chunk": chunk, "index": index, "name": NAMES.get(item[0], "tree"), "tree": item[0] in WorldGen.TREES}
	var loop := PackedVector3Array()
	if anchor.tree:
		var thick: float = (0.25 if item[0] == WorldGen.Prop.CACTUS else 0.17) * size
		var at := xform.origin + Vector3.UP * STRAP_HEIGHT * size
		for k in 10:
			loop.append(at + Vector3(cos(TAU * k / 10.0), 0.0, sin(TAU * k / 10.0)) * thick)
		anchor.middle = at
		anchor.radius = thick
	else:
		var hull: ConvexPolygonShape3D = PropLibrary.collision(item[0], item[2])[0]
		var points: PackedVector3Array = xform * hull.points
		var top := -INF
		var left := INF
		var right := -INF
		for p in points:
			top = maxf(top, p.y)
			left = minf(left, p.x)
			right = maxf(right, p.x)
		var ground := world.ground_height_local(chunk.position + xform.origin)
		if top - ground < BIG_ROCK or right - left < WIDE_ROCK:
			return {}
		var level := lerpf(ground, top, 0.5)
		loop = _slice(points, level)
		if loop.size() < 3:
			return {}
		anchor.middle = Vector3(xform.origin.x, level, xform.origin.z)
	anchor.loop = loop
	return anchor


## The outline of a rock at one height. Its corners come in threes, one face after another.
static func _slice(points: PackedVector3Array, level: float) -> PackedVector3Array:
	var cut := PackedVector2Array()
	for i in range(0, points.size(), 3):
		for k in 3:
			var a := points[i + k]
			var b := points[i + (k + 1) % 3]
			if (a.y < level) != (b.y < level):
				var p := a.lerp(b, (level - a.y) / (b.y - a.y))
				cut.append(Vector2(p.x, p.z))
	var loop := PackedVector3Array()
	var outline := Geometry2D.convex_hull(cut)
	for i in outline.size() - 1: # the last is the first again
		loop.append(Vector3(outline[i].x, level, outline[i].y))
	return loop


## Of everything in reach, what the player is looking towards. Nearer ones win a tie.
func _aimed_at() -> Dictionary:
	var camera := get_viewport().get_camera_3d()
	var view := -camera.global_basis.z if camera else -_car.global_basis.z
	view = Vector3(view.x, 0.0, view.z).normalized()
	var best := {}
	var least := INF
	for anchor in anchors:
		if not is_instance_valid(anchor.chunk):
			continue
		var way: Vector3 = place_of(anchor) - _car.global_position
		way.y = 0.0
		var score := view.angle_to(way.normalized()) + way.length() * 0.018
		if score < least:
			least = score
			best = anchor
	return best


func place_of(anchor: Dictionary) -> Vector3:
	return (anchor.chunk as Node3D).position + anchor.middle


## Throws the hook at something and ties it on.
func hook(anchor: Dictionary) -> void:
	picked = anchor
	_settle_on()
	state = THROWN
	_flight = 0.0
	var away := _car.to_global(MOUTH).distance_to(_catch())
	_fly_time = 0.25 + away / 45.0
	length = away
	_strap.visible = false


## Picks the corner of a rock that faces the car. On a trunk it slides round.
func _settle_on() -> void:
	if picked.tree:
		return
	var way := _car.to_global(MOUTH) - place_of(picked)
	var most := -INF
	for p: Vector3 in picked.loop:
		var out := (p - (picked.middle as Vector3)).dot(way.normalized())
		if out > most:
			most = out
			picked.corner = p


## Where the hook holds on.
func _catch() -> Vector3:
	var middle := place_of(picked)
	if not picked.tree:
		return (picked.chunk as Node3D).position + picked.corner
	var way := _car.to_global(MOUTH) - middle
	way.y = 0.0
	return middle + way.normalized() * (picked.radius + 0.012)


func let_go() -> void:
	if state == HOOKED:
		_clank.pitch_scale = 1.2
		_clank.volume_linear = 0.25
		_clank.play()
	if state in [THROWN, HOOKED]:
		_from = _catch() if is_instance_valid(picked.get("chunk")) else _car.to_global(MOUTH)
		state = COMING_BACK
		_flight = 1.0
		_fly_time = 0.25 + _car.to_global(MOUTH).distance_to(_from) / 30.0
	_strap.visible = false
	picked = {}


## Back on the bumper at once: the car has been moved.
func stow() -> void:
	state = STOWED
	aiming = false
	picked = {}
	tension = 0.0
	motor = 0.0
	_strap.visible = false
	(_rope.mesh as ImmediateMesh).clear_surfaces()
	_hook.transform = Transform3D(Basis.IDENTITY, MOUTH)


## Whether what it's hooked to is still there.
func _holds() -> bool:
	if not is_instance_valid(picked.get("chunk")):
		stow()
		return false
	var coord: Vector2i = (picked.chunk as Node3D).get_meta("data").coord
	if world.fallen.has(Vector3i(coord.x, coord.y, picked.index)):
		let_go()
		_tell(["The %s came down." % picked.get("name", "tree")], false)
		return false
	return true


# --- Pulling ----------------------------------------------------------------------------------

func _pull(delta: float) -> void:
	var mouth := _car.global_transform * _dents.where(MOUTH)
	var way := _catch() - mouth
	var away := way.length()
	way /= maxf(away, 0.01)
	var arm := mouth - _car.global_position
	var closing := (_car.linear_velocity + _car.angular_velocity.cross(arm)).dot(way)
	var stretch := away - length
	if stretch > 0.0:
		tension = maxf(stretch * STIFF - closing * CALMS, 0.0)
		if stretch * STIFF > HOLDS:
			length = away - HOLDS / STIFF # the brake gives
		tension = minf(tension, HOLDS)
		_car.apply_force(way * tension, arm)
		if _was_slack and tension > 4000.0 and picked.tree and vegetation:
			vegetation.tug(picked.chunk, picked.index, -way)
	_was_slack = stretch < -0.05 or (_was_slack and stretch <= 0.0)
	if motor > 0.0 and away > SHORTEST:
		# The more there is on the rope, the slower it comes in.
		var speed := SPEED_SLACK if stretch < -0.1 else SPEED_IN * clampf(1.0 - tension / PULL, 0.0, 1.0)
		length = maxf(length - speed * delta, SHORTEST * 0.8)
		_drum.rotation.x += speed * delta / DRUM_RADIUS
	elif motor < 0.0 and length < minf(away + 1.2, LONGEST):
		length += SPEED_OUT * delta
		_drum.rotation.x -= SPEED_OUT * delta / DRUM_RADIUS
	else:
		motor = 0.0


# --- What it looks and sounds like -------------------------------------------------------------

func _process(delta: float) -> void:
	if not visible:
		return
	_drum.position = _dents.where(DRUM)
	match state:
		THROWN:
			_flight = minf(_flight + delta / _fly_time, 1.0)
			if not is_instance_valid(picked.get("chunk")):
				stow()
			elif _flight >= 1.0:
				_catch_on()
		COMING_BACK:
			_flight = maxf(_flight - delta / _fly_time, 0.0)
			_drum.rotation.x += delta * 40.0
			if _flight <= 0.0:
				stow()
	if state != STOWED:
		_draw_rope()
	else:
		_hook.position = _dents.where(MOUTH)
	# The motor labors when there's a lot on the rope.
	_humming = move_toward(_humming, absf(motor) if state == HOOKED else (0.5 if state == COMING_BACK else 0.0), delta * 7.0)
	if _humming > 0.01:
		var inside := (_car.get_node("EngineSound") as EngineSound).inside
		_motor_sound.volume_linear = _humming * lerpf(0.5, 0.85, tension / PULL) * lerpf(1.0, 0.55, inside)
		_motor_sound.pitch_scale = lerpf(0.5, 1.0, _humming) * (1.15 if motor < 0.0 else lerpf(1.1, 0.62, clampf(tension / PULL, 0.0, 1.0)))
		if not _motor_sound.playing:
			_motor_sound.play()
	elif _motor_sound.playing:
		_motor_sound.stop()


func _catch_on() -> void:
	state = HOOKED
	length = _car.to_global(MOUTH).distance_to(_catch()) + 0.12
	_was_slack = true
	_clank.pitch_scale = randf_range(0.95, 1.05)
	_clank.volume_linear = 0.6
	_clank.play()
	_strap.mesh = _tie()
	_strap.visible = true
	_tell(["Hooked to a %s" % picked.name, "G / D-pad up reels in, H / D-pad down lets out, T / B unhooks"], true)


## The strap round whatever it is, as a flat band.
func _tie() -> Mesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var loop: PackedVector3Array = picked.loop
	var middle: Vector3 = picked.middle
	for i in loop.size():
		var ends := []
		for p: Vector3 in [loop[i], loop[(i + 1) % loop.size()]]:
			var out := Vector3(p.x - middle.x, 0.0, p.z - middle.z).normalized()
			for up in [-0.035, 0.035]:
				ends.append(p - middle + out * 0.014 + Vector3.UP * up)
		st.set_normal(Vector3(ends[0].x + ends[2].x, 0.0, ends[0].z + ends[2].z).normalized())
		for k in [0, 1, 2, 2, 1, 3]:
			st.add_vertex(ends[k])
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.5, 0.33, 0.1)
	material.roughness = 0.9
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	st.set_material(material)
	return st.commit()


## From the bumper to the hook: straight when it's tight, hanging and lying on the
## ground when it isn't.
func _draw_rope() -> void:
	var car := _car.get_global_transform_interpolated()
	var start := car * _dents.where(MOUTH)
	var end := start
	if state == COMING_BACK:
		end = start.lerp(_from, _flight)
	else:
		end = start.lerp(_catch(), _flight)
		_strap.global_position = place_of(picked)
	var way := (end - start).normalized() if end.distance_to(start) > 0.01 else -car.basis.z
	if state == THROWN:
		end.y += sin(_flight * PI) * minf(length * 0.12, 1.4)
	var eye := end - way * HOOK_LENGTH
	# The hook hangs from the rope's end, so its own "down" points along the rope.
	var side := way.cross(Vector3.UP).normalized() if absf(way.y) < 0.98 else car.basis.x
	_hook.global_transform = Transform3D(Basis(way.cross(side), -way, side).orthonormalized(), eye)
	_hook.reset_physics_interpolation()

	var chord := start.distance_to(eye)
	var spare := maxf(length - start.distance_to(end), 0.0) if state == HOOKED else 0.15
	var sag := sqrt(0.375 * chord * spare)
	var line := PackedVector3Array()
	var space := get_world_3d().direct_space_state
	for i in BITS + 1:
		var t := float(i) / BITS
		var p := start.lerp(eye, t) + Vector3.DOWN * sag * 4.0 * t * (1.0 - t)
		if state == THROWN:
			p.y += sin(_flight * PI) * sin(t * PI) * 0.2
		if i > 0 and i < BITS:
			var ray := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 3.0, p + Vector3.DOWN * 0.05)
			ray.exclude = [_car.get_rid()]
			ray.collision_mask = 1
			var under := space.intersect_ray(ray)
			if under and under.normal.y > 0.3:
				p.y = maxf(p.y, under.position.y + ROPE)
		line.append(p)
	_rope.global_transform = Transform3D(Basis.IDENTITY, start)
	_skin(line, start)


func _skin(line: PackedVector3Array, from: Vector3) -> void:
	var mesh := _rope.mesh as ImmediateMesh
	mesh.clear_surfaces()
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES, _rope_material)
	var rings := []
	for i in line.size():
		var along := (line[mini(i + 1, line.size() - 1)] - line[maxi(i - 1, 0)]).normalized()
		var side := along.cross(Vector3.UP).normalized() if absf(along.y) < 0.98 else Vector3.RIGHT
		var up := side.cross(along)
		var ring := []
		for k in SIDES:
			var a := TAU * k / SIDES
			ring.append(side * cos(a) + up * sin(a))
		rings.append(ring)
	for i in line.size() - 1:
		for k in SIDES:
			var n := (k + 1) % SIDES
			for c: Array in [[i, k], [i, n], [i + 1, k], [i + 1, k], [i, n], [i + 1, n]]:
				var out: Vector3 = rings[c[0]][c[1]]
				mesh.surface_set_normal(out)
				mesh.surface_add_vertex(line[c[0]] - from + out * ROPE)
	mesh.surface_end()


## The world has re-centred itself: bring the loose end along.
func shift_origin(offset: Vector3) -> void:
	_from -= offset


func _tell(lines: PackedStringArray, good: bool) -> void:
	get_tree().call_group("hud", "tell", lines, Settings.accent() if good else Hud.INK)


func _part(mesh: Mesh) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.mesh = mesh
	add_child(part)
	return part


func _player(stream: AudioStreamWAV, loops: bool) -> AudioStreamPlayer3D:
	if loops:
		stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
		stream.loop_end = roundi(stream.get_length() * stream.mix_rate)
	var player := AudioStreamPlayer3D.new()
	player.stream = stream
	player.position = DRUM
	player.unit_size = 9.0
	player.panning_strength = 0.5
	player.attenuation_filter_cutoff_hz = 20500.0
	add_child(player)
	return player
