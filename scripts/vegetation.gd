class_name Vegetation
extends Node3D
## Plants that react to the car:
##  - bushes, dry shrubs, reeds and flower patches bend and squash flat as the car
##    pushes through them, scatter a few leaves, then slowly spring back;
##  - trees shake and drop leaves when bumped. Every knock uses up some of what a tree
##    can take: the faster, the more, and it leans a little further each time. Hit
##    fast enough it comes down at once, and even slow knocks do it in the end. It
##    stays down, leaving a trunk to crawl over.

@export var world_path: NodePath
@export var car_path: NodePath

const FALLS_AT := 30.0            ## One hit this fast fells a tree of standard size (km/h). A bigger one takes more...
const CACTUS_FALLS_AT := 18.0     ## ...and a cactus less.
const MOST_KNOCKS := 12           ## However slow they are, no tree stands more than this many.
const SAME_HIT := 0.5             ## Touching it again within this time is still the same knock (s).
const MOST_LEAN := 9.0            ## How far a tree leans just before it falls (degrees).
const BENDY := [WorldGen.Prop.BUSH, WorldGen.Prop.DRY_SHRUB, WorldGen.Prop.FLOWERS, WorldGen.Prop.REEDS]
const SPRING_BACK_TIME := 25.0    ## Seconds for a flattened bush to stand up again.
const FALL_TIME := 1.8            ## For a tree that's nudged over. One that's hit fast falls faster.
const LEAF_COLORS := {
	WorldGen.Prop.PINE: PropLibrary.PINE_MID,
	WorldGen.Prop.ROUND_TREE: PropLibrary.LEAF_GREEN,
	WorldGen.Prop.AUTUMN_ORANGE: PropLibrary.AUTUMN_ORANGE,
	WorldGen.Prop.AUTUMN_RED: PropLibrary.AUTUMN_RED,
	WorldGen.Prop.AUTUMN_YELLOW: PropLibrary.AUTUMN_YELLOW,
	WorldGen.Prop.CACTUS: PropLibrary.CACTUS_GREEN,
	WorldGen.Prop.BUSH: PropLibrary.BUSH_GREEN,
	WorldGen.Prop.DRY_SHRUB: PropLibrary.DRY_BRUSH,
	WorldGen.Prop.FLOWERS: Color(0.32, 0.48, 0.25),
	WorldGen.Prop.REEDS: PropLibrary.REED_GREEN,
}

var _world: World
var _car: Car
var _bent := {}     # Vector3i(chunk x, chunk z, prop index) -> {"amount", "dir", "touching"}
var _knocks := {}   # Vector3i -> {"worn" (0..1, falls at 1), "before", "cost", "time"} of its last knock
var _shaking := {}  # Vector3i -> Tween


func _ready() -> void:
	_world = get_node(world_path)
	_car = get_node(car_path)


func _process(delta: float) -> void:
	_touch_bushes(delta)
	for key in _bent.keys():
		var state: Dictionary = _bent[key]
		var chunk := _world.chunk_node(Vector2i(key.x, key.y))
		if chunk == null:
			_bent.erase(key)
			continue
		if not state.touching:
			state.amount = maxf(0.0, state.amount - delta / SPRING_BACK_TIME)
		state.touching = false
		_bend(chunk, key.z, state)
		if state.amount <= 0.0:
			_bent.erase(key)


## Finds bushes under the car's footprint and pushes them over.
func _touch_bushes(delta: float) -> void:
	var to_car := _car.global_transform.affine_inverse()
	var velocity := Vector3(_car.linear_velocity.x, 0.0, _car.linear_velocity.z)
	var speed := velocity.length()
	for chunk in _world.chunks_near(_car.global_position, 1):
		var data: Dictionary = chunk.get_meta("data")
		var coord: Vector2i = data.coord
		if not chunk.has_meta("bendy"):
			var list: Array[int] = []
			for i in data.props.size():
				if data.props[i][0] in BENDY:
					list.append(i)
			chunk.set_meta("bendy", list)
		for i: int in chunk.get_meta("bendy"):
			var item: Array = data.props[i]
			var xform: Transform3D = item[1]
			var at := chunk.position + xform.origin
			var local := to_car * at
			var reach := 0.45 * xform.basis.get_scale().x
			if absf(local.x) > 0.9 + reach or absf(local.z) > 2.0 + reach or local.y < -1.8 or local.y > 0.6:
				continue
			var key := Vector3i(coord.x, coord.y, i)
			var state: Dictionary = _bent.get_or_add(key, {"amount": 0.0, "dir": Vector3.ZERO, "touching": false})
			var push := velocity / speed if speed > 0.3 else Vector3(at.x - _car.global_position.x, 0.0, at.z - _car.global_position.z).normalized()
			if state.amount < 0.05 and speed > 1.0:
				Effects.burst(self, at + Vector3.UP * 0.3, "leaves", push, LEAF_COLORS[item[0]], 0.35)
			state.dir = (state.dir + push * 0.3).normalized() if state.dir != Vector3.ZERO else push
			state.amount = minf(1.0, state.amount + delta * (1.5 + speed * 0.4))
			state.touching = true


func _bend(chunk: Node3D, index: int, state: Dictionary) -> void:
	var instance = chunk.get_meta("instances")[index]
	if instance == null:
		return
	var original: Transform3D = chunk.get_meta("data").props[index][1]
	var amount: float = state.amount
	var axis := Vector3.UP.cross(state.dir)
	if axis.length() < 0.01:
		axis = Vector3.RIGHT
	var lean := Basis(axis.normalized(), deg_to_rad(55.0) * amount)
	var squash := Basis.from_scale(Vector3(1.0 + 0.3 * amount, 1.0 - 0.62 * amount, 1.0 + 0.3 * amount))
	instance[0].set_instance_transform(instance[1], Transform3D(lean * squash * original.basis, original.origin))


## How fast one hit has to be to fell a tree (km/h).
static func falls_at(prop: int, size: float) -> float:
	return (CACTUS_FALLS_AT if prop == WorldGen.Prop.CACTUS else FALLS_AT) * size


## A tree (or cactus) took a knock at `at`, this fast. `push` is the car's direction,
## `strength` 0..1 how many bits fly. Returns how much of its speed the car keeps: 0
## if the tree still stands, and more the less of the blow it took to fell it.
func hit_tree(chunk: Node3D, index: int, at: Vector3, push: Vector3, strength: float, kmh: float) -> float:
	var data: Dictionary = chunk.get_meta("data")
	var coord: Vector2i = data.coord
	var key := Vector3i(coord.x, coord.y, index)
	if _world.fallen.has(key):
		return 0.0
	var prop: int = data.props[index][0]
	var xform: Transform3D = data.props[index][1]
	var size := xform.basis.get_scale().x
	# Like the energy of the hit, what it does to the tree grows with the square of the speed.
	var cost := maxf(pow(kmh / falls_at(prop, size), 2.0), 1.0 / MOST_KNOCKS)
	var now := Engine.get_physics_frames() / float(Engine.physics_ticks_per_second)
	var knock: Dictionary = _knocks.get_or_add(key, {"worn": 0.0, "before": 0.0, "cost": 0.0, "time": -10.0})
	if now - knock.time < SAME_HIT:
		if cost <= knock.cost:
			return 0.0
	else:
		knock.before = knock.worn
		knock.time = now
	knock.cost = cost
	knock.worn = knock.before + cost

	var leaves: Color = LEAF_COLORS.get(prop, Color(0.38, 0.58, 0.28))
	if prop == WorldGen.Prop.CACTUS:
		Effects.burst(self, at, "cactus", -push, leaves, 1.0 + strength)
	else:
		Effects.burst(self, at, "bark", -push, leaves, 1.0 + strength)
		var canopy := chunk.position + xform.origin + Vector3.UP * 2.6 * size
		Effects.burst(self, canopy, "leaves", push, leaves, 0.7 + strength)

	if knock.worn > 0.999:
		var kept := sqrt(clampf(1.0 - (1.0 - knock.before) / cost, 0.0, 1.0))
		_knocks.erase(key)
		_fell(chunk, index, push, kept)
		return kept
	# It gives a little, the way it was pushed.
	var flat := Vector3(push.x, 0.0, push.z)
	if flat.length() > 0.1:
		var lean: float = deg_to_rad(MOST_LEAN) * (knock.worn - knock.before)
		var base: Transform3D = _world.leaning.get(key, xform)
		_world.leaning[key] = Transform3D(Basis(Vector3.UP.cross(flat).normalized(), lean) * base.basis, base.origin)
	_shake(chunk, index, push, strength)
	return 0.0


## Something tied to this tree has just pulled tight.
func tug(chunk: Node3D, index: int, way: Vector3) -> void:
	_shake(chunk, index, way, 0.0)
	var original: Transform3D = chunk.get_meta("data").props[index][1]
	var prop: int = chunk.get_meta("data").props[index][0]
	if prop != WorldGen.Prop.CACTUS:
		Effects.burst(self, chunk.position + original.origin + Vector3.UP * 2.6 * original.basis.get_scale().x, "leaves", way, LEAF_COLORS.get(prop, Color(0.38, 0.58, 0.28)), 0.4)


func _shake(chunk: Node3D, index: int, push: Vector3, strength: float) -> void:
	var instance = chunk.get_meta("instances")[index]
	if instance == null:
		return
	var coord: Vector2i = chunk.get_meta("data").coord
	var key := Vector3i(coord.x, coord.y, index)
	var stands: Transform3D = _world.leaning.get(key, chunk.get_meta("data").props[index][1])
	var axis := Vector3.UP.cross(Vector3(push.x, 0.0, push.z))
	if axis.length() < 0.01:
		return
	axis = axis.normalized()
	var swing := deg_to_rad(lerpf(3.0, 9.0, strength))
	var wobble := func(t: float) -> void:
		var angle := sin(t * TAU * 2.5) * (1.0 - t) * swing
		instance[0].set_instance_transform(instance[1], Transform3D(Basis(axis, angle) * stands.basis, stands.origin))
	_stop_shaking(key)
	_shaking[key] = chunk.create_tween()
	_shaking[key].tween_method(wobble, 0.0, 1.0, 0.9)
	_shaking[key].tween_callback(func() -> void: _shaking.erase(key))


func _stop_shaking(key: Vector3i) -> void:
	if _shaking.has(key):
		_shaking[key].kill()
		_shaking.erase(key)


## Topples a tree away from the car, and to the side it was hit on, so the car can get
## past. `kept` is how much of its speed the car still has. The tree stays down for good.
func _fell(chunk: Node3D, index: int, push: Vector3, kept: float) -> void:
	var data: Dictionary = chunk.get_meta("data")
	var coord: Vector2i = data.coord
	var key := Vector3i(coord.x, coord.y, index)
	var prop: int = data.props[index][0]
	var original: Transform3D = data.props[index][1]
	var variant: int = data.props[index][2]
	var size := original.basis.get_scale().x

	# Hide the standing tree and take away its collider, which can't wait: the car is
	# on its way through.
	_stop_shaking(key)
	var stood: Transform3D = _world.leaning.get(key, original)
	_world.leaning.erase(key)
	var instance = chunk.get_meta("instances")[index]
	if instance != null:
		instance[0].set_instance_transform(instance[1], Transform3D(Basis.from_scale(Vector3.ONE * 0.001), original.origin - Vector3.UP * 50.0))
	var body := chunk.get_node_or_null("Body")
	if body:
		var collider := body.get_node_or_null("Prop_%d" % index)
		if collider:
			collider.disabled = true
			collider.queue_free()

	var direction := Vector3(push.x, 0.0, push.z).normalized()
	if direction.length() < 0.5:
		direction = Vector3.FORWARD
	var beside := (chunk.position + original.origin - _car.global_position).dot(direction.cross(Vector3.UP))
	direction = direction.rotated(Vector3.UP, -lerpf(0.25, 0.9, kept) * (1.0 if beside >= 0.0 else -1.0))
	var axis := Vector3.UP.cross(direction).normalized()
	var lying := Transform3D(Basis(axis, deg_to_rad(84.0)) * original.basis, original.origin)
	_world.fallen[key] = [prop, lying, variant]

	# The fall: slow at first, faster and faster, then a little bounce.
	var falling := MeshInstance3D.new()
	falling.mesh = PropLibrary.mesh(prop, variant)
	falling.transform = stood
	chunk.add_child(falling)
	var tip := func(angle: float) -> void:
		# Whatever it already leaned, it has made up for by the time it's down.
		falling.transform = Transform3D(Basis(axis, deg_to_rad(angle)) * stood.interpolate_with(original, angle / 84.0).basis, original.origin)
	var tween := falling.create_tween()
	tween.tween_method(tip, 0.0, 84.0, lerpf(FALL_TIME, 1.1, kept)).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_method(tip, 84.0, 78.0, 0.15).set_ease(Tween.EASE_OUT)
	tween.tween_method(tip, 78.0, 84.0, 0.25).set_ease(Tween.EASE_IN)
	tween.tween_callback(func() -> void:
		var landed := chunk.position + original.origin + direction * 3.0 * size + Vector3.UP * 0.5
		Effects.burst(self, landed, "leaves", Vector3.UP, LEAF_COLORS.get(prop, Color(0.38, 0.58, 0.28)), 1.2)
		Effects.burst(self, landed, "dirt", Vector3.UP, Color(0.45, 0.36, 0.26), 0.8)
		var trunk := make_fallen_tree(prop, lying, variant)
		chunk.add_child(trunk)
		falling.queue_free()
		_harden(trunk))


## Keeps a tree that has just come down from being solid until the car is clear of it.
## A trunk appearing inside the car would throw it into the air.
func _harden(trunk: Node3D) -> void:
	var body := trunk.get_node_or_null("Trunk")
	if body == null:
		return
	var collider: CollisionShape3D = body.get_child(0)
	collider.disabled = true
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = collider.shape
	query.margin = 0.05
	while true:
		await get_tree().physics_frame
		if not is_instance_valid(collider):
			return
		query.transform = collider.global_transform
		var found := get_world_3d().direct_space_state.intersect_shape(query, 16)
		if not found.any(func(hit: Dictionary) -> bool: return hit.collider == _car):
			collider.disabled = false
			return


## A tree lying on the ground, with its trunk solid so it can be climbed over.
static func make_fallen_tree(prop: int, xform: Transform3D, variant := 0) -> Node3D:
	var root := Node3D.new()
	root.name = "FallenTree"
	var mesh := MeshInstance3D.new()
	mesh.mesh = PropLibrary.mesh(prop, variant)
	mesh.transform = xform
	root.add_child(mesh)
	var shape := PropLibrary.collision(prop, variant)
	if not shape.is_empty():
		var body := StaticBody3D.new()
		body.name = "Trunk"
		body.set_meta("fallen", prop)
		var collider := CollisionShape3D.new()
		collider.shape = shape[0]
		collider.transform = xform * shape[1]
		body.add_child(collider)
		root.add_child(body)
	return root
