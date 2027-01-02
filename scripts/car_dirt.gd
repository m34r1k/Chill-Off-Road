class_name CarDirt
extends Node3D
## The car gets dirty from what it drives through, and clean again in water.
##   mud     is flung up by the tires: thick round the wheel arches, in spatters behind
##           each wheel, over the tail, and up to the hood when going fast
##   sand    settles on the whole car as dust, until it's coated
##   dirt and gravel do the same, but thinner and mostly low down
##   water   washes off whatever it reaches, up to the water line; rain rinses slowly
## Fresh mud is dark and wet. It dries within a minute or two, gets paler and cracks.
##
## Mud also packs into lumps under the wheel arches. Bumps shake those loose, more easily
## once they're dry, and they fall off and tumble away. A hard knock takes dust off too.
##
## It's for looks only, in both modes. The dirt itself is drawn by CarMarks.

@export var car_path: NodePath
@export var world_path: NodePath
@export var atmosphere_path: NodePath
@export var terrain_fx_path: NodePath
@export var damage_path: NodePath

const EVERY := 0.1              ## Seconds between looks at the ground.
const ARCH := 0.55              ## How far round the axle the edge of a wheel arch is (m).
const FULL_SPEED := 14.0        ## Tires fling the most at this (m/s).
const MUD_FROM := 2.0           ## Slower than this only the tires get muddy.
## How fast dust settles (share of a full coat per second at full speed), and how much there can be.
const DUST := {World.Surface.SAND: [0.045, 1.0], World.Surface.DIRT: [0.014, 0.5], World.Surface.GRAVEL: [0.01, 0.38]}
const DRIES := 75.0             ## Seconds for mud to dry.
const RAIN_RINSES := 0.012      ## Share of it per second.
const WATER_RINSES := Vector2(1.3, 0.55)    ## The same for dust and mud under water, standing still...
const SPLASHES := 0.3           ## ...and how high above the water line that reaches, going fast (m).
const BELLY := -0.3             ## How high the underside is, in the car's space (m).
const SPARE_DUST := 0.35        ## The spare only gets what settles on it or is thrown that far.
const SPARE_MUD := 0.42
const LUMPS := 7                ## Lumps of mud round each wheel arch.
const MOST_LOOSE := 18          ## Lumps lying about at once.
const LIES_FOR := 9.0           ## Seconds.

## The car's sides as flat sheets: side, corners in the car's space. Hood, roof and what's
## behind it are at different heights. (Put together in _measure, as it depends on the car.)
var _sheets: Array = []
var _car: Car
var _world: World
var _atmosphere: Atmosphere
var _fx: TerrainFX
var _marks: CarMarks
var _dusty := 0.0               # Roughly how much dust there is, 0..1.
var _muddy := 0.0               # And mud, anywhere.
var _on_wheels := Vector2.ZERO  # Dust and mud on the tires and rims.
var _belly := Vector2.ZERO      # And on the underside, axles and all.
var _on_spare := Vector2.ZERO
var _dry := 0.0
var _mud_color := Color(0.2, 0.13, 0.08)
var _dust_color := Color(0.45, 0.35, 0.25)
var _until_look := 0.0
var _until_rinse := 1.0
var _dust_due := 0.0            # Settled, but too little to draw yet.
var _packed: Array[float] = [0.0, 0.0, 0.0, 0.0]    # How much mud is under each wheel arch, 0..1.
var _lumps: Array = []          # Per wheel: its MeshInstance3Ds.
var _loose: Array[RigidBody3D] = []
var _shapes: Array[ArrayMesh] = []
var _lump_material: StandardMaterial3D
var _rim_layer: ShaderMaterial
var _last_squeeze: Array[float] = [0.0, 0.0, 0.0, 0.0]


func _ready() -> void:
	_car = get_node(car_path)
	_world = get_node(world_path)
	_atmosphere = get_node(atmosphere_path)
	_fx = get_node(terrain_fx_path)
	_marks = _car.get_node("Marks")
	(get_node(damage_path) as CarDamage).crashed.connect(_on_crashed)
	_world.origin_shifted.connect(_on_origin_shifted)
	_car.replaced.connect(_on_replaced)
	_lump_material = StandardMaterial3D.new()
	for i in 4:
		_shapes.append(_lump_shape(i))
	for wheel in _car.wheels:
		var row: Array[MeshInstance3D] = []
		for i in LUMPS:
			var lump := MeshInstance3D.new()
			lump.visible = false
			_car.add_child(lump)
			row.append(lump)
		_lumps.append(row)
	_rim_layer = ShaderMaterial.new()
	_rim_layer.shader = preload("res://shaders/car_wear.gdshader")
	_rim_layer.render_priority = DrawOrder.CAR_DIRT
	_rim_layer.set_shader_parameter("scratchable", 0.0)
	_rim_layer.set_shader_parameter("mud_kinds", preload("res://textures/mud.png"))
	add_to_group("settings")
	add_to_group("car_dirt")
	_on_replaced()


## Turning it off in the menu cleans the car.
func apply_settings() -> void:
	if not Settings.read("dirt") and is_dirty():
		wash()


func is_dirty() -> bool:
	return _dusty > 0.01 or _muddy > 0.01 or _on_wheels.length() > 0.01 or _belly.length() > 0.01 or _on_spare.length() > 0.01 or _marks.is_dirty()


## All clean.
func wash() -> void:
	_dusty = 0.0
	_muddy = 0.0
	_dust_due = 0.0
	_on_wheels = Vector2.ZERO
	_belly = Vector2.ZERO
	_on_spare = Vector2.ZERO
	_packed = [0.0, 0.0, 0.0, 0.0]
	_marks.wash()
	_show_lumps()
	_show()


func _on_replaced() -> void:
	_measure()
	wash()


func _measure() -> void:
	var specs := CarSpecs.now()
	var nose := CarSpecs.NOSE
	var tail: float = specs.tail
	var cabin: Vector2 = specs.cabin
	# Hooks and winches stick out a little further than the bumpers.
	var front := nose - 0.15
	var back := tail + 0.15
	_sheets = [
		[CarMarks.Face.LEFT, [Vector3(-0.87, 1.17, front), Vector3(-0.87, 1.17, back), Vector3(-0.87, -0.58, back), Vector3(-0.87, -0.58, front)]],
		[CarMarks.Face.RIGHT, [Vector3(0.87, 1.17, front), Vector3(0.87, 1.17, back), Vector3(0.87, -0.58, back), Vector3(0.87, -0.58, front)]],
		[CarMarks.Face.TOP, [Vector3(-0.89, 0.34, front), Vector3(-0.89, 0.36, cabin.x), Vector3(0.89, 0.36, cabin.x), Vector3(0.89, 0.34, front)]],
		[CarMarks.Face.TOP, [Vector3(-0.89, 1.0, cabin.x), Vector3(-0.89, 1.0, cabin.y), Vector3(0.89, 1.0, cabin.y), Vector3(0.89, 1.0, cabin.x)]],
		[CarMarks.Face.TOP, [Vector3(-0.89, 0.3, cabin.y), Vector3(-0.89, 0.3, back), Vector3(0.89, 0.3, back), Vector3(0.89, 0.3, cabin.y)]],
		[CarMarks.Face.FRONT, [Vector3(-0.89, 1.17, nose), Vector3(0.89, 1.17, nose), Vector3(0.89, -0.58, nose), Vector3(-0.89, -0.58, nose)]],
		[CarMarks.Face.BACK, [Vector3(-0.89, 1.17, tail), Vector3(0.89, 1.17, tail), Vector3(0.89, -0.58, tail), Vector3(-0.89, -0.58, tail)]],
	]


func _physics_process(delta: float) -> void:
	if not Settings.read("dirt") or _car.freeze or _car.is_recovering():
		return
	_shake_loose(delta)
	_until_look -= delta
	if _until_look > 0.0:
		return
	_until_look = EVERY
	var was_dirty := is_dirty()
	_soil(EVERY)
	_rinse(EVERY)
	_dry = minf(_dry + EVERY / DRIES, 1.0)
	if is_dirty() or was_dirty:
		if not was_dirty:
			# It never gets dirty the same way twice.
			_marks.set_dirt("luck", Vector2(randf(), randf()))
			_rim_layer.set_shader_parameter("luck", Vector2(randf(), randf()))
		_show()


# --- Getting dirty ------------------------------------------------------------------------

func _soil(delta: float) -> void:
	var dust := 0.0
	var most := 0.0
	for i in _car.wheels.size():
		var wheel := _car.wheels[i]
		var surface := _fx.surface_under(i)
		if not wheel.grounded or surface < 0:
			continue
		var speed := Vector2(wheel.contact_velocity.x, wheel.contact_velocity.z).length()
		var pace := clampf(speed / FULL_SPEED + wheel.slip * 0.25, 0.0, 1.0)
		if surface == World.Surface.MUD:
			if speed + absf(wheel.wheelspin) > 0.5:
				_on_wheels.y = minf(_on_wheels.y + delta * 0.3, 0.85)
				_dry = move_toward(_dry, 0.0, delta * 0.5)
				_mud_color = _mud_color.lerp(_fx.color_under(i).lerp(TerrainFX.MUD_TINT, 0.35).darkened(0.12), 0.1)
			if speed + absf(wheel.wheelspin) * 0.5 > MUD_FROM:
				_fling(i, pace, clampf(_fx.depth_under(i) / 0.15, 0.5, 1.4))
		elif DUST.has(surface):
			var share: Array = DUST[surface]
			dust += share[0] * pace * delta * 0.25
			most = maxf(most, share[1])
			_dust_color = _dust_color.lerp(_fx.color_under(i).lightened(0.12), 0.03)
			_on_wheels.x = minf(_on_wheels.x + delta * 0.15 * pace, share[1])
		if speed > 3.0 and surface != World.Surface.MUD:
			# The treads clear themselves on firm ground.
			_on_wheels.y = maxf(_on_wheels.y - delta * 0.02 * pace, minf(_on_wheels.y, 0.35))
	if _dusty < most:
		_dust_due += dust
	if _dust_due > 0.012:
		_settle(_dust_due, most)
		_dust_due = 0.0


## Dust over the whole car: more toward the back and the bottom. In sand that evens out.
func _settle(amount: float, most: float) -> void:
	_dusty = minf(_dusty + amount, 1.0)
	# The wheels stir it up right there.
	_belly.x = minf(_belly.x + amount * 1.6, maxf(_belly.x, most))
	_on_spare.x = minf(_on_spare.x + amount * SPARE_DUST, maxf(_on_spare.x, most * SPARE_DUST))
	var even := smoothstep(0.5, 1.0, most)
	var specs := CarSpecs.now()
	for sheet in _sheets:
		var points := PackedVector2Array()
		var colors := PackedColorArray()
		for corner: Vector3 in sheet[1]:
			var back := inverse_lerp(CarSpecs.NOSE, specs.tail, corner.z)
			var low := inverse_lerp(1.17, -0.58, corner.y)
			points.append(CarMarks.spot_on(sheet[0], corner))
			colors.append(Color(0.0, amount * lerpf(0.35 + 0.35 * back + 0.75 * low, 1.0 + 0.15 * back, even), 0.0))
		_marks.sheet(sheet[0], points, colors)


## What one tire throws at the car in a tenth of a second.
func _fling(i: int, pace: float, plenty: float) -> void:
	var wheel := _car.wheels[i]
	var side := CarMarks.Face.LEFT if wheel.position.x < 0.0 else CarMarks.Face.RIGHT
	var middle := Vector3(wheel.position.x, _arch_height(wheel), wheel.position.z)
	var amount := pace * plenty
	_muddy = minf(_muddy + 0.01 * amount, 1.0)
	_belly.y = minf(_belly.y + 0.006 * amount, 0.8)
	_packed[i] = minf(_packed[i] + 0.009 * amount, 1.0)
	if wheel.position.z > 0.0:
		# In the bed of a pickup it's out of the way.
		_on_spare.y = minf(_on_spare.y + 0.004 * amount, SPARE_MUD if CarSpecs.now().cargo == Vector3.ZERO else SPARE_MUD * 0.7)
	# Round the arch, thickest behind and over the top of the wheel.
	for n in _times(2.6 * amount + 0.5):
		var turn := randf_range(-0.15, 1.05) * PI
		var out := ARCH + randfn(0.02, 0.05)
		var at := middle + Vector3(0.0, sin(turn) * out, cos(turn) * out)
		_marks.dab(side, CarMarks.spot_on(side, at), randf_range(0.06, 0.15), Color(0.0, 0.0, randf_range(0.05, 0.14)))
	# Thrown back along the body, higher the faster it goes.
	for n in _times(6.5 * amount):
		var back := ARCH + absf(randfn(0.0, 0.3 + 0.5 * pace))
		var at := middle + Vector3(0.0, 0.05 + randfn(0.18 * pace, 0.13 + 0.2 * pace), back)
		_marks.dab(side, CarMarks.spot_on(side, at), randf_range(0.03, 0.11), Color(0.0, 0.0, randf_range(0.05, 0.2)))
	if wheel.position.z > 0.0:
		for n in _times(4.5 * amount):
			var at := Vector3(wheel.position.x * 0.8 + randfn(0.0, 0.2), randfn(-0.15 + 0.2 * pace, 0.2), 0.0)
			_marks.dab(CarMarks.Face.BACK, CarMarks.spot_on(CarMarks.Face.BACK, at), randf_range(0.04, 0.12), Color(0.0, 0.0, randf_range(0.04, 0.13)))
	else:
		for n in _times(1.8 * amount):
			var at := Vector3(wheel.position.x + randfn(0.0, 0.18), randfn(-0.32, 0.1), 0.0)
			_marks.dab(CarMarks.Face.FRONT, CarMarks.spot_on(CarMarks.Face.FRONT, at), randf_range(0.03, 0.1), Color(0.0, 0.0, randf_range(0.04, 0.12)))
		# Flung forward off the front tires, and driven into.
		if pace > 0.6:
			for n in _times(1.4 * (pace - 0.5) * plenty):
				var at := Vector3(wheel.position.x + randfn(0.0, 0.3), 0.0, randf_range(-1.85, 0.9))
				_marks.dab(CarMarks.Face.TOP, CarMarks.spot_on(CarMarks.Face.TOP, at), randf_range(0.03, 0.08), Color(0.0, 0.0, randf_range(0.08, 0.22)))


## Whole times, now and then one more.
static func _times(amount: float) -> int:
	return int(amount) + (1 if randf() < fmod(amount, 1.0) else 0)


## Where the axle is when the car just stands there. The body doesn't follow the springs.
func _arch_height(wheel: Wheel) -> float:
	return wheel.position.y - wheel.rest_length * 0.5


# --- Getting clean ------------------------------------------------------------------------

func _rinse(delta: float) -> void:
	if not is_dirty():
		return
	_until_rinse -= delta
	if _until_rinse <= 0.0:
		_until_rinse = 1.0
		var rain := _atmosphere.raining()
		if rain > 0.2:
			_rinse_all(RAIN_RINSES * rain)
			_dry = move_toward(_dry, 0.0, 0.05)
	var lake := _world.lake_at_local(_car.global_position)
	if lake == null or lake.frozen:
		return
	var speed := _car.linear_velocity.length()
	var level: float = lake.level + SPLASHES * clampf(speed / 7.0, 0.0, 1.0)
	var rate := WATER_RINSES * delta * (1.0 + speed * 0.35)
	var frame := _car.global_transform
	var covered := 0.0
	for sheet in _sheets:
		var under := _below(sheet[1], frame, level)
		if under.size() < 3:
			continue
		var points := PackedVector2Array()
		var colors := PackedColorArray()
		for corner in under:
			points.append(CarMarks.spot_on(sheet[0], corner))
			colors.append(Color(0.0, minf(rate.x, 1.0), minf(rate.y, 1.0)))
		_marks.sheet(sheet[0], points, colors, true)
		covered += _size(points) / _size(PackedVector2Array((sheet[1] as Array).map(func(c: Vector3) -> Vector2: return CarMarks.spot_on(sheet[0], c)))) / _sheets.size()
	if covered > 0.0:
		_dry = move_toward(_dry, 0.0, delta)
		_dusty = maxf(_dusty - _dusty * covered * rate.x, 0.0)
		_muddy = maxf(_muddy - _muddy * covered * rate.y, 0.0)
	if level > (frame * Vector3(0.0, BELLY, 0.0)).y:
		_belly = (_belly - rate).max(Vector2.ZERO)
	if level > (frame * (_car.get_node("SpareWheel") as Node3D).position).y:
		_on_spare = (_on_spare - rate).max(Vector2.ZERO)
	for i in _car.wheels.size():
		var wheel := _car.wheels[i]
		var over := level - (frame * Vector3(wheel.position.x, _arch_height(wheel), wheel.position.z)).y
		if over > 0.0:
			_on_wheels = (_on_wheels - rate * 0.25).max(Vector2.ZERO)
		if over > 0.2:
			_packed[i] = maxf(_packed[i] - rate.y * 0.8, 0.0)
	_show_lumps()


## Rain reaches everything.
func _rinse_all(share: float) -> void:
	for sheet in _sheets:
		var points := PackedVector2Array()
		var colors := PackedColorArray()
		for corner: Vector3 in sheet[1]:
			points.append(CarMarks.spot_on(sheet[0], corner))
			colors.append(Color(0.0, share, share * 0.6))
		_marks.sheet(sheet[0], points, colors, true)
	_dusty = maxf(_dusty - share, 0.0)
	_muddy = maxf(_muddy - share * 0.6, 0.0)
	_on_wheels = (_on_wheels - Vector2(share, share * 0.6)).max(Vector2.ZERO)
	_on_spare = (_on_spare - Vector2(share, share * 0.6)).max(Vector2.ZERO)


## The part of a flat piece that's below `level`.
static func _below(corners: Array, frame: Transform3D, level: float) -> Array[Vector3]:
	var inside: Array[Vector3] = []
	for i in corners.size():
		var a: Vector3 = corners[i]
		var b: Vector3 = corners[(i + 1) % corners.size()]
		var above_a := (frame * a).y - level
		var above_b := (frame * b).y - level
		if above_a <= 0.0:
			inside.append(a)
		if (above_a <= 0.0) != (above_b <= 0.0):
			inside.append(a.lerp(b, above_a / (above_a - above_b)))
	return inside


static func _size(points: PackedVector2Array) -> float:
	var twice := 0.0
	for i in points.size():
		twice += points[i].cross(points[(i + 1) % points.size()])
	return maxf(absf(twice) * 0.5, 0.0001)


# --- Showing it ---------------------------------------------------------------------------

func _show() -> void:
	_marks.set_dirt("dry", _dry)
	_marks.set_dirt("mud_color", _mud_color)
	_marks.set_dirt("dust_color", _dust_color)
	_marks.set_dirt("belly", _belly)
	_rim_layer.set_shader_parameter("dry", _dry)
	_rim_layer.set_shader_parameter("mud_color", _mud_color)
	_rim_layer.set_shader_parameter("dust_color", _dust_color)
	var on_rims := Vector2(_on_wheels.x, _on_wheels.y * 0.75)
	for wheel in _car.wheels:
		wheel.soil_rim(on_rims)
	(_car.get_node("SpareWheel/Rim") as MeshInstance3D).set_instance_shader_parameter("all_over", Vector2(_on_spare.x, _on_spare.y * 0.5))
	(_car.get_node("SpareWheel/Tire") as MeshInstance3D).set_instance_shader_parameter("stored", _on_spare)
	CarStyle.rim_material.next_pass = _rim_layer if _on_wheels.length() > 0.01 or _on_spare.length() > 0.01 else null
	var wet_color := _mud_color.darkened(0.3)
	var dry_color := _mud_color.lerp(Color(0.5, 0.45, 0.4), 0.25).lightened(0.12)
	var mud := wet_color.lerp(dry_color, _dry)
	for rubber: ShaderMaterial in [preload("res://models/materials/rubber.tres"), CarStyle.tire_letters_material, CarStyle.tire_line_material]:
		rubber.set_shader_parameter("mud", Color(mud, _on_wheels.y))
		rubber.set_shader_parameter("dust", Color(_dust_color, _on_wheels.x))
	_lump_material.albedo_color = mud.darkened(0.08)
	_lump_material.roughness = lerpf(0.55, 1.0, _dry)
	_show_lumps()


# --- Lumps --------------------------------------------------------------------------------

## They grow one after the other, each in its own place under the arch.
func _show_lumps() -> void:
	for i in _lumps.size():
		for n in LUMPS:
			var lump: MeshInstance3D = _lumps[i][n]
			var size := clampf(_packed[i] * LUMPS * 1.15 - n, 0.0, 1.0)
			if size > 0.25 and not lump.visible:
				_seat(lump, _car.wheels[i])
			lump.visible = size > 0.25
			if lump.visible:
				lump.scale = lump.get_meta("size") * size


## Somewhere round the arch, mostly behind the wheel, half hidden by its edge.
func _seat(lump: MeshInstance3D, wheel: Wheel) -> void:
	lump.mesh = _shapes.pick_random()
	lump.material_override = _lump_material
	var turn := (1.0 - sqrt(randf()) if randf() < 0.75 else randf()) * PI
	var out := ARCH - randf_range(0.01, 0.05)
	var side := signf(wheel.position.x)
	lump.position = Vector3(side * randf_range(0.9, 1.0), _arch_height(wheel) + sin(turn) * out, wheel.position.z + cos(turn) * out)
	# Flat against the arch, long way round it.
	lump.basis = Basis(Vector3.RIGHT, -turn) * Basis(Vector3.BACK, randf_range(-0.4, 0.4))
	lump.set_meta("size", Vector3(randf_range(0.07, 0.13), randf_range(0.06, 0.13), randf_range(0.04, 0.07)))
	lump.set_meta("turned", lump.basis)
	lump.reset_physics_interpolation()


## Lumps drop off when the wheel under them gets knocked, or by themselves once dry.
func _shake_loose(delta: float) -> void:
	for i in _car.wheels.size():
		var wheel := _car.wheels[i]
		var jolt := absf(wheel.compression - _last_squeeze[i]) / delta
		_last_squeeze[i] = wheel.compression
		if _packed[i] < 0.05:
			continue
		# The fuller it is, the less holds them.
		var moving := clampf(_car.linear_velocity.length() / 8.0, 0.0, 1.0)
		var chance := smoothstep(0.25, 1.6, jolt) * lerpf(2.5, 7.0, _dry) + moving * (0.35 * pow(_packed[i], 3.0) + 0.06 * _dry)
		if randf() < chance * delta:
			_drop_lump(i)


func _drop_lump(i: int) -> void:
	var row: Array = _lumps[i].filter(func(lump: MeshInstance3D) -> bool: return lump.visible)
	if row.is_empty():
		return
	var lump: MeshInstance3D = row.back()
	_packed[i] = maxf(_packed[i] - 1.0 / (LUMPS * 1.15), 0.0)
	lump.visible = false
	# It leaves a bare patch.
	var side := CarMarks.Face.LEFT if lump.position.x < 0.0 else CarMarks.Face.RIGHT
	var at := CarMarks.spot_on(side, lump.position)
	var ring := PackedVector2Array()
	var colors := PackedColorArray()
	for n in 7:
		ring.append(at + Vector2.from_angle(TAU * n / 7.0) * randf_range(0.04, 0.09))
		colors.append(Color(0.0, 0.0, randf_range(0.15, 0.4)))
	_marks.sheet(side, ring, colors, true)
	while _loose.size() >= MOST_LOOSE:
		_loose.pop_front().queue_free()
	var body := RigidBody3D.new()
	body.mass = 0.6
	body.collision_layer = 0
	body.angular_damp = 2.0
	body.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_ON
	var copy := MeshInstance3D.new()
	copy.mesh = lump.mesh
	copy.scale = lump.scale
	copy.material_override = _lump_material.duplicate()
	body.add_child(copy)
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	(shape.shape as BoxShape3D).size = lump.scale * 0.7
	body.add_child(shape)
	add_child(body)
	body.add_collision_exception_with(_car)
	body.global_transform = Transform3D((lump.global_basis).orthonormalized(), lump.global_position)
	var out := _car.global_basis.x * signf(lump.position.x)
	body.linear_velocity = _car.linear_velocity * 0.75 + _car.angular_velocity.cross(lump.global_position - _car.global_position) + out * randf_range(0.2, 0.9)
	body.angular_velocity = Vector3(randfn(0.0, 5.0), randfn(0.0, 5.0), randfn(0.0, 5.0))
	body.reset_physics_interpolation()
	_loose.append(body)
	var gone := body.create_tween()
	gone.tween_interval(LIES_FOR)
	gone.tween_property(copy, "scale", Vector3.ONE * 0.001, 0.6)
	gone.tween_callback(func() -> void:
		_loose.erase(body)
		body.queue_free())


## A crash shakes off dust and most of the lumps.
func _on_crashed(kmh: float, _what: String) -> void:
	for i in _packed.size():
		for n in LUMPS:
			if randf() < kmh / 50.0:
				_drop_lump(i)
	if _dusty > 0.15:
		Effects.burst(self, _car.to_global(Vector3(0.0, 0.3, 0.0)), "dust", Vector3.UP, _dust_color, clampf(_dusty * kmh / 30.0, 0.2, 1.0))


func _on_origin_shifted(offset: Vector3) -> void:
	for body in _loose:
		body.global_position -= offset
		body.reset_physics_interpolation()


func _lump_shape(n: int) -> ArrayMesh:
	var sphere := SphereMesh.new()
	sphere.radius = 0.5
	sphere.height = 1.0
	sphere.radial_segments = 6 + n % 2
	sphere.rings = 3
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	LowPoly.add_part(st, sphere, Transform3D(Basis(Vector3.UP, n * 1.3), Vector3.ZERO), Color.WHITE, 0.55 + 0.12 * n)
	return st.commit()
