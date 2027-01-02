class_name CarInterior
extends Node3D
## The inside of the car and the driver's door. Fits what's chosen in the Tuning
## tab and keeps everything that moves in step with the drive: steering wheel,
## pedals, shifter, handbrake, dials, and whatever dangles or nods.
##
## On the Interior page the door swings open to show the cabin, unless the
## player is already sitting in it.

signal changed(key: String)    ## The player swapped a part in the Tuning tab.

const FOLDER := "res://models/interior/"

## Each option as [name, file or color, ...]. The first is the standard one.
const WHEELS := [["Standard", "standard"], ["Sport", "sport"], ["Classic wood", "classic"], ["Rally", "rally"], ["Truck", "truck"]]
const SEATS := [["Standard", "standard"], ["Sport", "sport"], ["Captain", "captain"]]
const KNOBS := [["Standard", "standard"], ["Ball", "ball"], ["Wood", "wood"], ["T-handle", "handle"]]
const DASH_ITEMS := [["Nothing", ""], ["Compass", "compass"], ["Tilt gauge", "tilt"], ["Nodding dog", "dog"], ["Cactus", "cactus"]]
const CHARMS := [["Nothing", ""], ["Pine tree", "pine"], ["Dice", "dice"], ["Bell", "bell"]]
## Upholstery: name, main color, the color of the sides, roughness.
const SEAT_COLORS := [
	["Graphite cloth", Color(0.2, 0.195, 0.19), Color(0.12, 0.12, 0.12), 0.9],
	["Saddle leather", Color(0.4, 0.215, 0.1), Color(0.13, 0.1, 0.085), 0.55],
	["Cream leather", Color(0.66, 0.6, 0.48), Color(0.3, 0.25, 0.2), 0.55],
	["Oxblood", Color(0.3, 0.06, 0.055), Color(0.1, 0.075, 0.075), 0.55],
	["Olive canvas", Color(0.27, 0.28, 0.17), Color(0.15, 0.15, 0.12), 0.95],
	["Denim", Color(0.14, 0.21, 0.31), Color(0.1, 0.11, 0.13), 0.9],
]
## Inlays: name, color, how metallic, how rough. No color means the body's.
const TRIMS := [
	["Graphite", Color(0.3, 0.3, 0.295), 0.1, 0.55],
	["Walnut", Color(0.27, 0.13, 0.055), 0.0, 0.35],
	["Aluminum", Color(0.62, 0.62, 0.61), 0.35, 0.4],
	["Body color", null, 0.0, 0.45],
	["Piano black", Color(0.02, 0.02, 0.022), 0.1, 0.1],
	["Brass", Color(0.58, 0.4, 0.16), 0.4, 0.4],
]
const DIAL_LIGHTS := [
	["Amber", Color(1.0, 0.7, 0.38)], ["White", Color(0.9, 0.95, 1.0)], ["Green", Color(0.35, 1.0, 0.55)],
	["Blue", Color(0.35, 0.65, 1.0)], ["Red", Color(1.0, 0.25, 0.18)],
]
const GLOWS := [
	["Off", null], ["Warm", Color(1.0, 0.78, 0.5)], ["Ice", Color(0.55, 0.8, 1.0)],
	["Sunset", Color(1.0, 0.45, 0.3)], ["Forest", Color(0.45, 0.9, 0.55)],
]

## What the camera should look at when a setting changes: where it is, the width
## that should fit beside the menu (m), and which way it looks from outside
## (degrees from straight behind the car, and up or down). Where sitting inside
## calls for something else: what the driver looks at, and where they lean to.
const SPOTS := {
	"cabin_wheel": [Vector3(-0.37, 0.37, -0.17), 1.05, -70.0, -16.0],
	"cabin_seats": [Vector3(-0.2, 0.3, 0.3), 1.85, -91.0, -14.0, Vector3(0.37, 0.28, 0.35), Vector3(-0.45, 0.78, -0.02)],
	"seat_color": [Vector3(-0.2, 0.3, 0.3), 1.85, -91.0, -14.0, Vector3(0.37, 0.28, 0.35), Vector3(-0.45, 0.78, -0.02)],
	"cabin_trim": [Vector3(-0.05, 0.26, -0.28), 1.5, -68.0, -18.0],
	"shift_knob": [Vector3(-0.03, 0.08, -0.06), 0.62, -64.0, -45.0],
	"dial_light": [Vector3(-0.37, 0.38, -0.25), 0.6, -38.0, -16.0],
	"cabin_glow": [Vector3(-0.15, 0.28, 0.0), 2.1, -80.0, -15.0],
	"dash_item": [Vector3(0.0, 0.45, -0.4), 0.55, -70.0, -24.0],
	"charm": [Vector3(0.0, 0.77, -0.2), 0.5, -56.0, -3.0],
	"radio": [Vector3(0.22, 0.1, -0.27), 0.7, -60.0, -32.0],
	"cup": [Vector3(0.03, 0.06, 0.12), 0.62, -78.0, -38.0],
	"cargo": [Vector3(-0.1, 0.05, 1.6), 1.25, -96.0, -47.0, Vector3(-0.05, 0.0, 1.66), Vector3(-0.22, 0.88, 1.28)],
}
const DOOR_OPEN := 1.16        ## How far the door opens (radians).
const OPEN_TIME := 1.0
const SHUT_TIME := 0.7
const WAIT := 0.35             ## For the camera to get there first.
## Render layer of the cabin, so light in there doesn't reach the ground.
const LAYER := 1 << 10
const DAYLIGHT := 1.0         ## Light that finds its way in through the windows.

## The mirror inside: where the glass is, how far its top leans back, and its size.
const MIRROR_AT := Vector3(0.0, 0.8735, -0.2)
const MIRROR_TILT := 0.12
const MIRROR_SIZE := Vector2(0.208, 0.05)
const MIRROR_NEAR := 20.0      ## From outside, the door mirrors work up to this far away (m): further than the camera goes.
## What the cabin is made of, to blacken it after an explosion.
const MATERIALS := ["seat", "seat_side", "inlay", "plastic", "liner", "carpet", "leather", "suede", "wood", "mirror", "gauge", "screen", "glow", "needle", "cabin_lamp"]
const SCORCHED := Color(0.02, 0.019, 0.018)

## How far the lever tips for each place of an automatic's shifter (radians).
const GATE := {"P": -0.3, "R": -0.1, "N": 0.09, "D": 0.28}

static var seat_material: StandardMaterial3D = preload("res://models/materials/seat.tres")
static var seat_side_material: StandardMaterial3D = preload("res://models/materials/seat_side.tres")
static var inlay_material: StandardMaterial3D = preload("res://models/materials/inlay.tres")
static var glow_material: StandardMaterial3D = preload("res://models/materials/glow.tres")
static var needle_material: StandardMaterial3D = preload("res://models/materials/needle.tres")
static var lamp_material: StandardMaterial3D = preload("res://models/materials/cabin_lamp.tres")

var atmosphere: Atmosphere     ## Set by main.gd. Tells the time, and how dark it is.

var inside := 0.0              ## 1 = the player sits in here. Set by the camera.

var _car: Car
var _dents: CarDents
var _sound: EngineSound
var _door: Node3D
var _door_parts: Array[MeshInstance3D] = []  # Its outside, its inside and its glass.
var _door_decal: MeshInstance3D
var _lining: MeshInstance3D
var _seats: MeshInstance3D
var _console: MeshInstance3D
var _cargo: MeshInstance3D
var _wheel: MeshInstance3D
var _lever: Node3D
var _knob: MeshInstance3D
var _low_lever: MeshInstance3D
var _switches: Array[MeshInstance3D] = []  # For the diff lockers, front and rear.
var _switch_lights: Array[StandardMaterial3D] = []
var _winch_plate: MeshInstance3D           # The winch's controls: fitted together with the winch.
var _winch_lever: MeshInstance3D
var _winch_light: StandardMaterial3D
var _handbrake: MeshInstance3D
var _pedals: Array[MeshInstance3D] = []
var _needles: Array[MeshInstance3D] = []
var _red_line: MeshInstance3D
var _dial_numbers: Array[Label3D] = []
var _gear_label: Label3D
var _signs: Array[Label3D] = []      # Front lock, low range, rear lock: light up between the dials.
var _axle_light: Array[StandardMaterial3D] = []  # The little axles round the lock signs' letters.
var _clock: Label3D
var _place: Label3D
var _gate_letters := {}
var _item: MeshInstance3D
var _item_moving: MeshInstance3D
var _tilts: Array[MeshInstance3D] = []
var _charm: MeshInstance3D
var _radio: MeshInstance3D
var _cup: MeshInstance3D
var _light: OmniLight3D
var _daylight: OmniLight3D

var _mirrors: Array[Dictionary] = []   # Each one's glass, view and camera. The first is the one inside.
var _materials := {}           # Each material, and its color when it isn't burnt.
var _turn := 0                 # Whose turn it is to be drawn.
var _burnt := 0.0
var _burning: Tween
var _dented := 0               # How many dents things in here have been shifted for.
var _mirror_cracks: Array[ShaderMaterial] = []  # Left and right.

var _wanted := false
var _open := 0.0
var _waiting := 0.0
var _fitted := {}              # Setting -> what it was when last fitted.
var _row := 0.0                # Where the lever is: along its slot...
var _column := 0.0             # ...and across, in radians.
var _pulled := 0.0
var _demo := 0.0               # Time left of running the lever through its gate.
var _velocity := Vector3.ZERO
var _push := Vector3.ZERO      # What loose things feel: gravity and the car's own shoves (m/s²).
var _swing := Vector2.ZERO
var _swing_speed := Vector2.ZERO
var _nod := Vector2.ZERO
var _nod_speed := Vector2.ZERO
var _north := 0.0
var _north_speed := 0.0
var _until_text := 0.0
var _lit := 1.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_car = get_parent()
	_dents = _car.get_node("Dents")
	_sound = _car.get_node("EngineSound")
	# Everything a crash can bend goes through CarDents.
	_lining = _mesh(self)
	_dents.wear(_mesh(self), _load("dash"))
	_seats = _mesh(self)
	_console = _mesh(self)
	_cargo = _mesh(self)
	_door = Node3D.new()
	_door.position = CabinLayout.DOOR_HINGE
	add_child(_door)
	for i in 3:
		var node := _mesh(_door)
		node.position = -CabinLayout.DOOR_HINGE
		_door_parts.append(node)
	_dents.wear(_door_parts[1], _load("door"))
	_door_parts[0].layers = 1
	_door_parts[2].cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_door_decal = _mesh(_door)
	_door_decal.position = -CabinLayout.DOOR_HINGE
	for outside in [_door_parts[0], _door_parts[2], _door_decal, _cargo]:
		outside.set_instance_shader_parameter("all_over", CarMarks.PICTURED)

	_wheel = _small(self)
	_lever = Node3D.new()
	add_child(_lever)
	_small(_lever, "lever")
	_knob = _small(_lever)
	_low_lever = _small(self, "low_lever")
	for axle in 2:
		_switches.append(_small(self, "lock_switch"))
		var light := _small(_switches[axle], "lock_light")
		_switch_lights.append(light.mesh.surface_get_material(0).duplicate())
		light.material_override = _switch_lights[axle]
	_winch_plate = _small(self, "winch_plate")
	_winch_lever = _small(_winch_plate, "winch_lever")
	_winch_lever.position = Vector3(0.0, 0.0, 0.006)
	var lamp := _small(_winch_plate, "winch_light")
	_winch_light = lamp.mesh.surface_get_material(0).duplicate()
	lamp.material_override = _winch_light
	_handbrake = _small(self, "handbrake")
	for i in 3:
		_pedals.append(_small(self, "pedal_gas" if i == 0 else "pedal"))
	_build_dials()
	_item = _small(self)
	_item_moving = _small(_item)
	for i in 2:
		_tilts.append(_small(_item, "tilt_back" if i == 0 else ""))
	_charm = _small(self)
	_radio = _small(self, "radio")
	_cup = _small(self, "cup")
	_light = _lamp(Vector3(0.0, 0.86, 0.2), 2.2)
	_daylight = _lamp(Vector3(0.0, 0.66, 0.3), 3.2)
	_daylight.light_color = Color(1.0, 0.93, 0.83)
	_build_mirror(self, MIRROR_AT, Basis(Vector3.RIGHT, -MIRROR_TILT), MIRROR_SIZE, 12.0, Vector2(-0.07, 0.0), 120)
	for side in [-1.0, 1.0]:
		var turn := Basis(Vector3.UP, -CabinLayout.SIDE_MIRROR_TURN * side)
		var at: Vector3 = CabinLayout.SIDE_MIRROR_AT * Vector3(side, 1.0, 1.0) + turn * Vector3(0.0, 0.0, CabinLayout.SIDE_MIRROR_FACE + 0.001)
		_build_mirror(_door if side < 0.0 else self, at, turn, CabinLayout.SIDE_MIRROR_SIZE, 19.0, Vector2(-0.06, 0.13 * side), 170)
		var cracks := CarMarks.crack_layer()
		cracks.set_shader_parameter("hits", [Vector4(0.028 * side, 0.014, 0.0, 0.16)])
		cracks.set_shader_parameter("count", 1)
		cracks.set_shader_parameter("thin", 0.0007)
		_mirror_cracks.append(cracks)
	for file: String in MATERIALS:
		var material: StandardMaterial3D = load("res://models/materials/%s.tres" % file)
		_materials[material] = material.albedo_color
	add_to_group("settings")
	apply_settings()


## A small second picture of the world, looking back. Only drawn while it can be seen.
## `view` is how much it takes in (degrees, up and down), `aim` how far down and
## out to the right it looks (radians), `pixels` how high the picture is.
func _build_mirror(parent: Node3D, at: Vector3, turn: Basis, size: Vector2, view: float, aim: Vector2, pixels: int) -> void:
	var picture := SubViewport.new()
	picture.size = Vector2i(roundi(pixels * size.x / size.y), pixels)
	picture.positional_shadow_atlas_size = 0
	picture.msaa_3d = Viewport.MSAA_2X
	picture.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(picture)
	var camera := Camera3D.new()
	camera.fov = view
	camera.near = 0.05
	camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	picture.add_child(camera)
	var glass := QuadMesh.new()
	glass.size = size
	var material := ShaderMaterial.new()
	material.shader = preload("res://shaders/mirror.gdshader")
	material.set_shader_parameter("picture", picture.get_texture())
	material.set_shader_parameter("size", size)
	var node := _small(parent)
	node.material_override = material
	node.mesh = glass
	node.visible = false
	_mirrors.append({"glass": node, "picture": picture, "camera": camera, "at": at, "turn": turn, "reach": size.x * 0.48,
			"aim": Basis.from_euler(Vector3(aim.x, PI + aim.y, 0.0))})


func _build_dials() -> void:
	for i in 2:
		_needles.append(_small(self, "needle"))
		for k in 5:
			var number := _label(0.000115, 84)
			_dial_numbers.append(number)
	_red_line = _small(self)
	_gear_label = _label(0.00016, 96)
	for letter: String in ["F", "L", "R"]:
		var sign := _label(0.00013 if letter == "L" else 0.0001, 96)
		sign.text = letter
		_signs.append(sign)
		var light := StandardMaterial3D.new()
		light.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_axle_light.append(light)
		if letter == "L":
			continue
		for side in [-1.0, 1.0]:
			for bar in [[0.0068, Vector3(0.0022, 0.0078, 0.0004)], [0.0049, Vector3(0.0024, 0.0011, 0.0004)]]:
				var part := _small(sign)
				part.position.x = bar[0] * side
				var box := BoxMesh.new()
				box.size = bar[1]
				box.material = light
				part.mesh = box
	_clock = _label(0.00031, 96)
	_place = _label(0.00016, 96)
	for letter: String in GATE:
		_gate_letters[letter] = _label(0.00012, 96)
		_gate_letters[letter].text = letter


# --- What's fitted -----------------------------------------------------------------------

func apply_settings() -> void:
	var first := _fitted.is_empty()
	var news := ""
	for key: String in SPOTS:
		var now: Variant = Settings.read(key)
		if _fitted.get(key) != now:
			_fitted[key] = now
			news = key
			if not first:
				_arrive(key)
	_dents.wear(_lining, CarSpecs.model("interior/lining.res"))
	_dents.wear(_door_parts[0], CarSpecs.model("door.res"))
	_dents.wear(_door_parts[2], CarSpecs.model("door_glass.res"))
	_dents.wear(_cargo, CarSpecs.model("interior/cargo.res"))
	# Outside, the lights in the cabin don't reach it.
	_cargo.layers = 1 | LAYER if CarSpecs.now().cargo == Vector3.ZERO else 1
	_tilts[1].mesh = CarSpecs.model("interior/tilt_side.res")
	_dents.wear(_seats, CarSpecs.model("interior/seats_%s.res" % _chosen(SEATS, "cabin_seats")[1]))
	_wheel.mesh = _load("wheel_" + _chosen(WHEELS, "cabin_wheel")[1])
	_knob.mesh = _load("knob_" + _chosen(KNOBS, "shift_knob")[1])
	_knob.position.y = CabinLayout.LEVER_LENGTH if _knob.get_meta("dropping", false) == false else _knob.position.y
	var automatic: bool = Drivetrain.GEARBOXES[clampi(Settings.read("gearbox"), 0, Drivetrain.GEARBOXES.size() - 1)].auto
	_dents.wear(_console, _load("console_auto" if automatic else "console_manual"))
	_pedals[2].visible = not automatic
	for letter in _gate_letters.values():
		letter.visible = automatic
	_cargo.visible = Settings.read("cargo")
	_radio.visible = Settings.read("radio")
	for axle in 2:
		_switches[axle].visible = Settings.read("diff_front" if axle == 0 else "diff_rear") == Drivetrain.LOCKER
		_signs[axle * 2].visible = _switches[axle].visible
	_winch_plate.visible = Winch.is_fitted()
	_cup.visible = Settings.read("cup")
	var item: String = _chosen(DASH_ITEMS, "dash_item")[1]
	_item.mesh = _load("item_" + item) if item else null
	_item_moving.mesh = _load("item_%s_moving" % item) if item and item != "tilt" else null
	_item_moving.position.y = {"compass": 0.0445, "dog": 0.0475, "cactus": 0.0265}.get(item, 0.0)
	for tilt in _tilts:
		tilt.visible = item == "tilt"
	var charm: String = _chosen(CHARMS, "charm")[1]
	_charm.mesh = _load("charm_" + charm) if charm else null

	var seat: Array = _chosen(SEAT_COLORS, "seat_color")
	_materials[seat_material] = seat[1]
	_materials[seat_side_material] = seat[2]
	seat_material.roughness = seat[3]
	seat_side_material.roughness = minf(seat[3] + 0.05, 1.0)
	var trim: Array = _chosen(TRIMS, "cabin_trim")
	_materials[inlay_material] = CarStyle.paint_color() if trim[1] == null else trim[1]
	inlay_material.metallic = trim[2]
	inlay_material.roughness = trim[3]
	_burn(_burnt)
	_number_dials()
	_place_still_things()
	_until_text = 0.0
	if news and not first:
		changed.emit(news)


## The part of the decal that lies on the door.
func set_decal(mesh: Mesh) -> void:
	_dents.wear(_door_decal, mesh)


## The fire has reached the cabin: everything goes black and nothing glows.
func scorch() -> void:
	_burning = create_tween()
	_burning.tween_method(_burn, 0.0, 1.0, 2.5)


func restore() -> void:
	if _burning:
		_burning.kill()
	_burn(0.0)


func _burn(amount: float) -> void:
	_burnt = amount
	for material: StandardMaterial3D in _materials:
		material.albedo_color = (_materials[material] as Color).lerp(SCORCHED, amount * 0.92)
	for label in [_gear_label, _clock, _place] + _dial_numbers + _gate_letters.values():
		label.transparency = amount


## New parts are put in rather than just appearing.
func _arrive(key: String) -> void:
	match key:
		"cabin_wheel":
			_slide(_wheel, "scale", Vector3.ONE * 0.6, Vector3.ONE)
		"shift_knob":
			_knob.set_meta("dropping", true)
			_slide(_knob, "position", Vector3(0.0, CabinLayout.LEVER_LENGTH + 0.09, 0.0), Vector3(0.0, CabinLayout.LEVER_LENGTH, 0.0)).tween_callback(_knob.remove_meta.bind("dropping"))
			_demo = 3.4
		"cabin_seats":
			_slide(_seats, "position", Vector3(0.0, 0.08, 0.0), Vector3.ZERO)
		"cargo":
			_slide(_cargo, "position", Vector3(0.0, 0.12, 0.0), Vector3.ZERO)
		"charm":
			_swing_speed = Vector2(2.0, 7.0)
		"dash_item":
			_nod_speed = Vector2(5.0, 2.0)
			_north_speed = 4.0


func _slide(part: Node3D, property: String, from: Variant, to: Variant) -> Tween:
	part.set(property, from)
	var tween := part.create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_property(part, property, to, 0.45)
	return tween


## Swings the door open to show the cabin, or shuts it.
func show_cabin(on: bool) -> void:
	if on and not _wanted:
		_waiting = WAIT
	_wanted = on


func is_open() -> bool:
	return _open > 0.0


# --- Moving along -------------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	if get_tree().paused:
		return
	var shove := (_car.linear_velocity - _velocity) / delta
	_velocity = _car.linear_velocity
	if _car.freeze or shove.length() > 150.0:
		shove = Vector3.ZERO
	_push = _push.lerp(shove, 1.0 - exp(-25.0 * delta))


func _process(delta: float) -> void:
	_waiting -= delta
	if not _wanted:
		_open = move_toward(_open, 0.0, delta / SHUT_TIME)
	elif _waiting <= 0.0:
		_open = move_toward(_open, 1.0, delta / OPEN_TIME)
	_door.rotation.y = -DOOR_OPEN * (_open * _open * (3.0 - 2.0 * _open))

	var size := _wheel.scale
	_wheel.basis = Basis(Vector3.RIGHT, -CabinLayout.WHEEL_TILT) * Basis(Vector3.BACK, -deg_to_rad(_car.steering.wheel)) * Basis.from_scale(size)
	_move_lever(delta)
	_pulled = move_toward(_pulled, 1.0 if _car.handbrake_pulled else 0.0, delta * 6.0)
	_handbrake.rotation.x = lerpf(0.06, 0.55, _pulled)
	_low_lever.rotation.x = move_toward(_low_lever.rotation.x, 0.25 if _car.drivetrain.low else -0.25, delta * 2.5)
	var drive := _car.drivetrain
	for axle in 2:
		var on: float = 1.0 if drive.diff_locked[axle] else 0.0
		_switches[axle].rotation.x = move_toward(_switches[axle].rotation.x, lerpf(0.05, -0.45, on), delta * 5.0)
		_switch_lights[axle].emission_energy_multiplier = lerpf(0.0, 3.0, on)
		_switch_lights[axle].albedo_color = Color(0.75, 0.13, 0.05) * lerpf(0.15, 1.0, on)
	var winch := _car.get_node("Winch") as Winch
	_winch_lever.rotation.x = move_toward(_winch_lever.rotation.x, winch.motor * 0.38, delta * 4.0)
	_winch_light.emission_energy_multiplier = 3.0 if winch.is_hooked() else 0.0
	_winch_light.albedo_color = Color(0.75, 0.13, 0.05) * (1.0 if winch.is_hooked() else 0.15)
	var lit := [drive.diff_locked[0], drive.low, drive.diff_locked[1]]
	for i in 3:
		var color := (Color(1.0, 0.6, 0.14) if lit[i] else Color(0.27, 0.265, 0.255)).lerp(Color(0.02, 0.02, 0.02), _burnt)
		_signs[i].modulate = color
		_axle_light[i].albedo_color = color
	var clutch := 1.0 if drive.is_shifting() else 0.0
	var pressed := [_car.gas_pedal, _car.brake_pedal, clutch]
	for i in 3:
		_pedals[i].rotation.x = lerpf(_pedals[i].rotation.x, pressed[i] * 0.3, 1.0 - exp(-18.0 * delta))

	var rpm := _sound.turning() if get_tree().paused else drive.rpm
	_turn_needle(0, rpm / 8000.0, delta)
	_turn_needle(1, Settings.speed(absf(_car.forward_speed())) / _full_speed(), delta)
	_dangle(minf(delta, 0.04))
	_reflect()
	_shine()
	_until_text -= delta
	if _until_text <= 0.0:
		_until_text = 0.2
		_write()
	if _dents.dents.size() != _dented:
		_place_still_things()
		_dented = _dents.dents.size()
	for i in 2:
		var cracks := _mirror_cracks[i] if _dents.is_broken(CarDents.MIRRORS[i]) else null
		var mirror: Material = _mirrors[i + 1].glass.material_override
		if mirror.next_pass != cracks:
			mirror.next_pass = cracks


## The lever follows the gears: P R N D for an automatic, the whole H for a manual.
func _move_lever(delta: float) -> void:
	_demo = maxf(_demo - delta, 0.0)
	var drive := _car.drivetrain
	var row := 0.0
	var column := 0.0
	var letter := "R" if drive.gear < 0 else "D"
	if drive.automatic:
		if _demo > 0.0:
			letter = ["D", "N", "R", "P", "R", "N"][clampi(int(_demo / 0.56), 0, 5)]
		row = GATE[letter]
	else:
		var gear := drive.gear
		if _demo > 0.0:
			gear = [1, -1, 4, 3, 2, 1][clampi(int(_demo / 0.56), 0, 5)]
		var side := (gear - 1) / 2
		var ahead := gear % 2 == 1
		if gear < 0:
			# Right and back with five gears, left and ahead with six.
			side = 2 if drive.gears.size() < 6 else -1
			ahead = drive.gears.size() >= 6
		row = -0.24 if ahead else 0.24
		column = (1 - side) * 0.15
	# Across only through neutral, like the real thing.
	var fast := delta * (2.6 if drive.automatic else 4.5)
	if absf(_column - column) > 0.002:
		_row = move_toward(_row, 0.0, fast)
		if absf(_row) < 0.02:
			_column = move_toward(_column, column, fast)
	else:
		_row = move_toward(_row, row, fast)
	_lever.rotation = Vector3(_row, 0.0, _column)
	for name: String in _gate_letters:
		var lit := absf(_row - GATE[name]) < 0.08
		_gate_letters[name].modulate = _dial_color() if lit else Color(0.5, 0.5, 0.48)


func _turn_needle(which: int, amount: float, delta: float) -> void:
	var to := lerpf(CabinLayout.DIAL_FROM, CabinLayout.DIAL_TO, clampf(amount, 0.0, 1.03))
	var angle: float = _needles[which].get_meta("angle", CabinLayout.DIAL_FROM)
	angle = lerpf(angle, to, 1.0 - exp(-14.0 * delta))
	_needles[which].set_meta("angle", angle)
	_needles[which].basis = (_needles[which].get_meta("tilt") as Basis) * Basis(Vector3.BACK, angle)


## Whatever hangs or nods, on springs of its own.
func _dangle(delta: float) -> void:
	var turn := _car.global_basis.orthonormalized().inverse()
	var feels := turn * (Vector3.DOWN * 9.8 - (Vector3.ZERO if get_tree().paused else _push))
	# The way "down" seems to lean: x = towards the back, y = to the right.
	var lean := Vector2(atan2(feels.z, maxf(-feels.y, 1.0)), atan2(feels.x, maxf(-feels.y, 1.0))).clampf(-0.8, 0.8)
	_swing_speed += ((lean - _swing) * 95.0 - _swing_speed * 1.3) * delta
	_swing = (_swing + _swing_speed * delta).clampf(-1.0, 1.0)
	_charm.rotation = Vector3(-_swing.x, 0.0, _swing.y)
	_nod_speed += ((lean * 0.55 - _nod) * 130.0 - _nod_speed * 2.6) * delta
	_nod = (_nod + _nod_speed * delta).clampf(-0.5, 0.5)
	match _chosen(DASH_ITEMS, "dash_item")[1]:
		"compass":
			var off := wrapf(-_car.global_rotation.y - _north, -PI, PI)
			_north_speed += (off * 22.0 - _north_speed * 3.2) * delta
			_north = wrapf(_north + _north_speed * delta, -PI, PI)
			_item_moving.rotation = Vector3(_nod.x * 0.4, _north, -_nod.y * 0.4)
		"dog":
			_item_moving.rotation = Vector3(_nod.x * 1.1, 0.0, -_nod.y * 0.9)
		"cactus":
			_item_moving.rotation = Vector3(_nod.x * 0.35, 0.0, -_nod.y * 0.35)
		"tilt":
			var b := _car.global_basis
			var angles := [atan2(b.x.y, b.y.y), asin(clampf(-b.z.y, -1.0, 1.0))]
			for i in 2:
				_tilts[i].basis = Basis(Vector3.RIGHT, -0.16) * Basis(Vector3.BACK, lerp_angle(_tilts[i].get_meta("angle", 0.0), angles[i], 1.0 - exp(-8.0 * delta)))
				_tilts[i].set_meta("angle", lerp_angle(_tilts[i].get_meta("angle", 0.0), angles[i], 1.0 - exp(-8.0 * delta)))


## Keeps the mirrors looking back. The ones in view take turns, one each frame: they're
## small, and each is a picture of the whole world.
func _reflect() -> void:
	var from_seat := inside > 0.3 or _open > 0.3
	var eye := get_viewport().get_camera_3d()
	var near := from_seat
	if eye and not near:
		# The glass only shows from behind.
		var at := _car.to_local(eye.global_position)
		near = at.z > CabinLayout.SIDE_MIRROR_AT.z and at.length() < MIRROR_NEAR
	var next := -1
	for i in _mirrors.size():
		var glass: MeshInstance3D = _mirrors[i].glass
		# The door mirrors always show their picture, even while it isn't kept up to date:
		# swapping it for plain glass at some distance is something you'd notice.
		glass.visible = _burnt == 0.0 and (from_seat or i > 0)
	for k in _mirrors.size():
		var i := (_turn + 1 + k) % _mirrors.size()
		var glass: MeshInstance3D = _mirrors[i].glass
		if near and glass.visible and (eye == null or eye.is_position_in_frustum(glass.global_position)):
			next = i
			break
	if next >= 0:
		_turn = next
		var mirror := _mirrors[next]
		var car := _car.get_global_transform_interpolated().orthonormalized()
		var place: Transform3D = mirror.glass.transform
		if mirror.glass.get_parent() == _door:
			place = _door.transform * place
		# A bent mirror looks a bit off, but not so far that it only shows the ceiling.
		var bent := Basis.IDENTITY.slerp((place.basis * (mirror.turn as Basis).inverse()).orthonormalized(), 0.2)
		mirror.camera.global_transform = car * Transform3D(bent * (mirror.aim as Basis), place * Vector3(0.0, 0.0, 0.02))
		mirror.picture.render_target_update_mode = SubViewport.UPDATE_ONCE


## Dials and lamps: brighter when it's dark out, or while the door is open.
func _shine() -> void:
	var dark := atmosphere.darkness() if atmosphere else 0.0
	glow_material.emission = _dial_color()
	# With the engine off only the battery is left to light them.
	_lit = move_toward(_lit, 1.0 if _car.drivetrain.running else 0.3, get_process_delta_time() * 2.5)
	var works := (1.0 - _burnt) * _lit
	glow_material.albedo_color = Color(0.72, 0.71, 0.68).lerp(_dial_color(), 0.35).lerp(SCORCHED, _burnt)
	glow_material.emission_energy_multiplier = lerpf(0.35, 1.5, dark) * works
	needle_material.emission_energy_multiplier = lerpf(0.4, 1.7, dark) * works
	var glow: Variant = _chosen(GLOWS, "cabin_glow")[1]
	var color: Color = Color(1.0, 0.95, 0.88) if glow == null else glow
	_light.light_color = color
	_light.light_energy = (0.0 if glow == null else 0.7 * dark * works) + _open * lerpf(0.3, 0.6, dark)
	_light.visible = _light.light_energy > 0.0
	_daylight.light_energy = DAYLIGHT * (1.0 - dark)
	_daylight.visible = dark < 1.0
	lamp_material.emission = color
	lamp_material.emission_energy_multiplier = ((0.0 if glow == null else 1.6 * dark) + _open * 1.2) * works


# --- Dials and screen ----------------------------------------------------------------------

func _full_speed() -> float:
	return [200.0, 120.0, 60.0][clampi(Settings.read("speed_unit"), 0, 2)]


func _dial_color() -> Color:
	return _chosen(DIAL_LIGHTS, "dial_light")[1]


func _number_dials() -> void:
	for i in 10:
		_dial_numbers[i].text = str(i * 2) if i < 5 else str(roundi(_full_speed() * (i - 5) / 4.0))
		_dial_numbers[i].modulate = Color(0.86, 0.85, 0.8).lerp(_dial_color(), 0.5)
	for label in [_gear_label, _clock, _place]:
		label.modulate = Color(0.9, 0.89, 0.85).lerp(_dial_color(), 0.55)
	# The red part starts where the fitted engine's does.
	var engine: Dictionary = Drivetrain.ENGINES[clampi(Settings.read("engine"), 0, Drivetrain.ENGINES.size() - 1)]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_normal(Vector3.BACK)
	st.set_material(needle_material)
	var from: float = (engine.redline + (300.0 if Settings.read("engine_tune") == 2 else 0.0)) / 8000.0
	for i in 10:
		var corners := []
		for k in 2:
			var a := lerpf(CabinLayout.DIAL_FROM, CabinLayout.DIAL_TO, lerpf(from, 1.0, (i + k) / 10.0))
			for r in [0.0495, 0.0525]:
				corners.append(Vector3(-sin(a) * r, cos(a) * r, 0.0))
		for p in [0, 1, 3, 0, 3, 2]:
			st.add_vertex(corners[p])
	_red_line.mesh = st.commit()


func _write() -> void:
	var drive := _car.drivetrain
	_gear_label.text = "R" if drive.gear < 0 else ("D%d" % drive.gear if drive.automatic else str(drive.gear))
	_clock.text = Settings.clock_text(atmosphere.time_of_day) if atmosphere else ""
	var nose := -_car.global_basis.z
	var heading := posmod(roundi(atan2(nose.x, -nose.z) / (TAU / 8.0)), 8)
	_place.text = "%s    %d%s" % [Hud.COMPASS[heading], roundi(absf(rad_to_deg(asin(clampf(nose.y, -1.0, 1.0))))), "°"]


## Everything that stands somewhere of its own, moved along if that got bent.
func _place_still_things() -> void:
	_wheel.position = _dents.where(CabinLayout.WHEEL_AT)
	_lever.position = _dents.where(CabinLayout.LEVER_AT)
	_low_lever.position = _dents.where(CabinLayout.LOW_LEVER_AT)
	_handbrake.position = _dents.where(CabinLayout.HANDBRAKE_AT)
	_winch_plate.transform = Transform3D(Basis(Vector3.RIGHT, CabinLayout.WINCH_LEVER_TILT), _dents.where(CabinLayout.WINCH_LEVER_AT))
	for axle in 2:
		_switches[axle].position = _dents.where(CabinLayout.LOCK_SWITCHES_AT + Vector3(CabinLayout.LOCK_SWITCH_APART * (1.0 if axle == 1 else -1.0), 0.0, 0.0))
	for i in 3:
		_pedals[i].position = _dents.where(CabinLayout.PEDALS_AT[i])
	_item.position = _dents.where(CabinLayout.DASH_SPOT)
	_item.rotation.x = 0.06
	_charm.position = _dents.where(CabinLayout.HOOK)
	for mirror in _mirrors:
		var glass: MeshInstance3D = mirror.glass
		glass.transform = _lying(mirror.at, mirror.turn, mirror.reach)
		# As crushed as what it sits in.
		var across: Vector3 = (mirror.turn as Basis).x * mirror.reach
		var size: float = _dents.where(mirror.at + across).distance_to(_dents.where(mirror.at - across)) / (2.0 * mirror.reach)
		glass.scale = Vector3(clampf(size, 0.6, 1.0), clampf(size, 0.8, 1.0), 1.0)
		if glass.get_parent() == _door:
			glass.position -= CabinLayout.DOOR_HINGE
	_cup.position = _dents.where(CabinLayout.CUP_AT)
	_radio.position = _dents.where(Vector3(0.235, 0.085, -0.3)) - Vector3(0.235, 0.085, -0.3)
	var flat := Basis(Vector3.RIGHT, -CabinLayout.DIALS_TILT)
	for i in 2:
		var dial := _lying(CabinLayout.DIALS_AT + flat * Vector3(CabinLayout.DIAL_APART * (1.0 if i == 1 else -1.0), 0.0, 0.0), flat, 0.05)
		var middle := dial.origin
		var tilt := dial.basis
		_needles[i].set_meta("tilt", tilt)
		if i == 1:
			_gear_label.transform = Transform3D(tilt, middle + tilt * Vector3(0.0, -0.0345, 0.0006))
		_needles[i].position = middle
		if i == 0:
			_red_line.transform = Transform3D(tilt, middle + tilt * Vector3(0.0, 0.0, 0.0002))
		for k in 5:
			var a := lerpf(CabinLayout.DIAL_FROM, CabinLayout.DIAL_TO, k / 4.0)
			_dial_numbers[i * 5 + k].transform = Transform3D(tilt, middle + tilt * Vector3(-sin(a) * 0.0335, cos(a) * 0.0335, 0.0006))
	for i in 3:
		_signs[i].transform = _lying(CabinLayout.DIALS_AT + flat * Vector3((i - 1) * CabinLayout.SIGN_APART, CabinLayout.SIGNS_UP, 0.0), flat, 0.02).translated_local(Vector3(0.0, 0.0, 0.0006))
	var face := _lying(CabinLayout.SCREEN_AT, Basis(Vector3.RIGHT, -CabinLayout.SCREEN_TILT), 0.07)
	var lean := face.basis
	var screen := face.origin
	_clock.transform = Transform3D(lean, screen + lean * Vector3(0.0, 0.0095, 0.001))
	_place.transform = Transform3D(lean, screen + lean * Vector3(0.0, -0.0235, 0.001))
	for i in 2:
		_tilts[i].position = Vector3(0.0, 0.034, 0.0) + Basis(Vector3.RIGHT, -0.16) * Vector3(-0.036 if i == 0 else 0.036, 0.0, 0.0195)
	var gate := _dents.where(Vector3(CabinLayout.LEVER_AT.x, 0.0236, CabinLayout.LEVER_AT.z))
	for name: String in _gate_letters:
		_gate_letters[name].transform = Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), gate + Vector3(0.014, 0.0, GATE[name] * 0.14))


## Where something flat lies now that used to lie like `was`. Bends along with
## what's around it, measured `reach` to each side.
func _lying(at: Vector3, was: Basis, reach: float) -> Transform3D:
	var side := _dents.where(at + was.x * reach) - _dents.where(at - was.x * reach)
	var up := _dents.where(at + was.y * reach * 0.3) - _dents.where(at - was.y * reach * 0.3)
	var front := side.cross(up).normalized()
	side = side.normalized()
	# What it lies on may bulge in between, so stay a little clear of that.
	return Transform3D(Basis(side, front.cross(side), front), _dents.where(at) + front * (0.005 if _dents.is_dented() else 0.0))


# --- Helpers ------------------------------------------------------------------------------

func _mesh(parent: Node) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.layers = 1 | LAYER
	part.set_instance_shader_parameter("all_over", Vector2.ZERO) # no dirt in here
	parent.add_child(part)
	return part


## Something too small for its shadow to matter.
func _small(parent: Node, file := "") -> MeshInstance3D:
	var part := _mesh(parent)
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if file:
		part.mesh = _load(file)
	return part


func _lamp(at: Vector3, reach: float) -> OmniLight3D:
	var lamp := OmniLight3D.new()
	lamp.position = at
	lamp.omni_range = reach
	lamp.omni_attenuation = 0.8
	lamp.light_specular = 0.15
	lamp.light_cull_mask = LAYER
	add_child(lamp)
	return lamp


func _label(pixel: float, size: int) -> Label3D:
	var label := Label3D.new()
	label.pixel_size = pixel
	label.font_size = size
	label.outline_size = 0
	label.double_sided = false
	label.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(label)
	return label


static func _load(file: String) -> Mesh:
	return load(FOLDER + file + ".res")


## What the camera should look at for a setting (see SPOTS). Some of it is elsewhere
## on some cars.
static func spot(key: String) -> Array:
	return CarSpecs.now().spots.get(key, SPOTS[key])


static func _chosen(options: Array, key: String) -> Variant:
	return options[clampi(Settings.read(key), 0, options.size() - 1)]
