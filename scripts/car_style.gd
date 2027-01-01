class_name CarStyle
extends Node3D
## Dresses the car the way the player set it up in the Tuning tab: paint,
## decals, tires, rims, what's bolted on, how high it rides and how much air is
## in the tires. Only the last two change how it drives; the rest is for looks.
## (The engine and gearbox are in Drivetrain; this only shows what fits under the floor.)
## Also keeps the axles and springs under the car in step with its wheels.

## Each option as [name, mesh or colour, ...]. The first is the standard one,
## except for the roof, which comes with its rack.
const TIRES := [
	["All-terrain", preload("res://models/wheels/tire_all_terrain.res")],
	["Mud", preload("res://models/wheels/tire_mud.res")],
	["Road", preload("res://models/wheels/tire_road.res")],
	["Army bar", preload("res://models/wheels/tire_bar.res")],
	["Sand", preload("res://models/wheels/tire_sand.res")],
]
const TIRE_MARKS := ["Plain", "Letters", "White line"]
const RIMS := [
	["Trail six", preload("res://models/wheels/rim_trail.res")],
	["Steel", preload("res://models/wheels/rim_steel.res")],
	["Beadlock", preload("res://models/wheels/rim_beadlock.res")],
	["Twin five", preload("res://models/wheels/rim_twin.res")],
	["Turbine", preload("res://models/wheels/rim_turbine.res")],
	["Classic eight", preload("res://models/wheels/rim_classic.res")],
]
## Rim colours: name, colour, how metallic, how rough.
const RIM_COLORS := [
	["Graphite", Color(0.3, 0.31, 0.32), 0.55, 0.4],
	["Silver", Color(0.62, 0.63, 0.64), 0.6, 0.35],
	["Black", Color(0.06, 0.06, 0.065), 0.2, 0.5],
	["Bronze", Color(0.45, 0.3, 0.15), 0.6, 0.4],
	["White", Color(0.8, 0.78, 0.73), 0.0, 0.5],
	["Army green", Color(0.25, 0.28, 0.17), 0.0, 0.6],
]
## Earthy, slightly greyed colours that sit well in the landscape.
const PAINTS := [
	["Terracotta", Color(0.55, 0.32, 0.16)],
	["Brick", Color(0.42, 0.13, 0.09)],
	["Mustard", Color(0.64, 0.44, 0.12)],
	["Dune", Color(0.66, 0.55, 0.38)],
	["Ivory", Color(0.78, 0.74, 0.64)],
	["Olive", Color(0.29, 0.32, 0.18)],
	["Pine", Color(0.1, 0.22, 0.15)],
	["Glacier", Color(0.45, 0.58, 0.6)],
	["Lake", Color(0.14, 0.28, 0.38)],
	["Plum", Color(0.27, 0.13, 0.19)],
	["Stone", Color(0.38, 0.38, 0.36)],
	["Charcoal", Color(0.1, 0.105, 0.115)],
]
## Paint finishes: name, metallic, roughness, clear coat, clear coat roughness.
const FINISHES := [
	["Satin", 0.0, 0.55, 0.18, 0.35],
	["Gloss", 0.0, 0.5, 0.4, 0.08],
	["Matte", 0.0, 0.95, 0.0, 0.5],
	["Metallic", 0.45, 0.42, 0.45, 0.15],
]
const ROOF_COLORS := [
	["Same as body", null],
	["Ivory", Color(0.78, 0.74, 0.64)],
	["Black", Color(0.07, 0.07, 0.075)],
	["Stone", Color(0.38, 0.38, 0.36)],
	["Dune", Color(0.66, 0.55, 0.38)],
	["Pine", Color(0.1, 0.22, 0.15)],
]
const DECALS := [
	["None", null],
	["Hood stripes", preload("res://models/extras/decal_stripes.res")],
	["Retro bands", preload("res://models/extras/decal_retro.res")],
	["Ridgeline", preload("res://models/extras/decal_ridge.res")],
	["Hood panel", preload("res://models/extras/decal_hood.res")],
]
const DECAL_COLORS := [
	["Ivory", Color(0.8, 0.76, 0.66)],
	["Black", Color(0.07, 0.07, 0.075)],
	["Amber", Color(0.72, 0.45, 0.1)],
	["Rust", Color(0.4, 0.16, 0.09)],
	["Teal", Color(0.14, 0.36, 0.37)],
	["Moss", Color(0.34, 0.4, 0.2)],
]
const TINTS := [
	["Smoke", Color(0.08, 0.1, 0.12)],
	["Bronze", Color(0.17, 0.11, 0.05)],
	["Green", Color(0.05, 0.14, 0.1)],
	["Blue", Color(0.05, 0.12, 0.22)],
]
const ROOFS := [
	["Bare", null],
	["Rack", preload("res://models/extras/roof_rack.res")],
	["Light bar", preload("res://models/extras/roof_lights.res")],
	["Travel gear", preload("res://models/extras/roof_gear.res")],
	["Roof tent", preload("res://models/extras/roof_tent.res")],
]
const FRONTS := [
	["Standard", null],
	["Bull bar", preload("res://models/extras/front_bull.res")],
	["Winch", preload("res://models/extras/front_winch.res")],
]
## Same order as Drivetrain.EXHAUSTS.
const EXHAUSTS := [
	preload("res://models/extras/exhaust_standard.res"),
	preload("res://models/extras/exhaust_sport.res"),
	preload("res://models/extras/exhaust_straight.res"),
]
const LAMP_COLORS := [["Warm", Color(1.0, 0.92, 0.75)], ["White", Color(0.9, 0.95, 1.0)], ["Amber", Color(1.0, 0.68, 0.2)]]

## What the plates under the car cover, and what they weigh (kg).
const SKID_PLATES := [["None", 0.0], ["Engine", 16.0], ["Engine and gearbox", 34.0]]

const MIN_RIDE := -0.05
const MAX_RIDE := 0.12

## The materials the car's parts share, as they come from tools/build_car.gd.
static var paint_material: StandardMaterial3D = preload("res://models/materials/paint.tres")
static var roof_material: StandardMaterial3D = preload("res://models/materials/roof.tres")
static var decal_material: StandardMaterial3D = preload("res://models/materials/decal.tres")
static var decal_soft_material: StandardMaterial3D = preload("res://models/materials/decal_soft.tres")
static var glass_material: StandardMaterial3D = preload("res://models/materials/glass.tres")
static var rim_material: StandardMaterial3D = preload("res://models/materials/rim.tres")
static var lamp_material: StandardMaterial3D = preload("res://models/materials/lamp.tres")
static var tire_letters_material: ShaderMaterial = preload("res://models/materials/tire_letters.tres")
static var tire_line_material: ShaderMaterial = preload("res://models/materials/tire_line.tres")

const SPRING_X := 0.665           ## Where the springs stand on the axle.
const SPRING_TOP := 0.05          ## Where they meet the body.
const SCORCHED := Color(0.14, 0.12, 0.11)

var _car: Car
var _wheels: Array[Wheel] = []    # Front left, front right, rear left, rear right.
var _wheel_height := 0.0          # Of the wheels' mounts, at standard ride height.
var _axles: Array[MeshInstance3D] = []
var _springs: Array[MeshInstance3D] = []
var _exhaust: MeshInstance3D
var _plates: Array[MeshInstance3D] = []
var _burnt := false
var _scorch: Tween


func _ready() -> void:
	_car = get_parent()
	for wheel in ["WheelFL", "WheelFR", "WheelRL", "WheelRR"]:
		_wheels.append(_car.get_node(wheel))
	_wheel_height = _wheels[0].position.y
	for i in 2:
		_axles.append(_part(preload("res://models/extras/axle.res")))
		for side in 2:
			_springs.append(_part(preload("res://models/extras/spring.res")))
	_part(preload("res://models/extras/underside.res"))
	_exhaust = _part(EXHAUSTS[0])
	_plates.append(_part(preload("res://models/extras/skid_engine.res")))
	_plates.append(_part(preload("res://models/extras/skid_gearbox.res")))
	add_to_group("settings")
	apply_settings()


func _physics_process(_delta: float) -> void:
	_place_axles()


## The names in one of the lists above, for the menu.
static func names(options: Array) -> Array:
	return options.map(func(option: Variant) -> String: return option if option is String else option[0])


static func colors(options: Array) -> Array:
	return options.map(func(option: Array) -> Variant: return option[1])


static func skid_plate_mass() -> float:
	return _chosen(SKID_PLATES, "skid_plates")[1]


static func paint_color() -> Color:
	return _chosen(PAINTS, "paint")[1]


## Called at the start and whenever the player changes a setting.
func apply_settings() -> void:
	_dress()
	_set_up_wheels()
	if not _burnt:
		_colour()


## The explosion has burnt the paint off and blackened the glass.
func scorch() -> void:
	_burnt = true
	_scorch = create_tween().set_parallel()
	for material in [paint_material, roof_material, decal_material, decal_soft_material]:
		_scorch.tween_property(material, "albedo_color", SCORCHED, 0.6)
	_scorch.tween_property(glass_material, "albedo_color", Color(0.05, 0.05, 0.05), 0.6)


## A fresh car, back in its own colours.
func restore() -> void:
	if _scorch:
		_scorch.kill()
	_burnt = false
	_colour()


func _dress() -> void:
	_show("Decal", _chosen(DECALS, "decal")[1])
	_show("Roof", _chosen(ROOFS, "roof")[1])
	_show("Front", _chosen(FRONTS, "front")[1])
	_exhaust.mesh = _chosen(EXHAUSTS, "exhaust")
	for i in _plates.size():
		_plates[i].visible = Settings.read("skid_plates") > i
	for part in [["SpareWheel", "spare_wheel"], ["Snorkel", "snorkel"], ["Ladder", "ladder"], ["MudFlaps", "mud_flaps"]]:
		(_car.get_node(part[0]) as Node3D).visible = Settings.read(part[1])
	var tire: Mesh = _chosen(TIRES, "tire")[1]
	var rim: Mesh = _chosen(RIMS, "rim")[1]
	(_car.get_node("SpareWheel/Tire") as MeshInstance3D).mesh = tire
	(_car.get_node("SpareWheel/Rim") as MeshInstance3D).mesh = rim
	for wheel in _wheels:
		wheel.set_meshes(tire, rim)


func _show(node: String, mesh: Mesh) -> void:
	(_car.get_node(node) as MeshInstance3D).mesh = mesh


func _colour() -> void:
	var paint := paint_color()
	var finish: Array = _chosen(FINISHES, "finish")
	var roof: Variant = _chosen(ROOF_COLORS, "roof_color")[1]
	paint_material.albedo_color = paint
	roof_material.albedo_color = paint if roof == null else roof
	for material: StandardMaterial3D in [paint_material, roof_material]:
		material.metallic = finish[1]
		material.roughness = finish[2]
		material.clearcoat_enabled = finish[3] > 0.0
		material.clearcoat = finish[3]
		material.clearcoat_roughness = finish[4]
	var decal: Color = _chosen(DECAL_COLORS, "decal_color")[1]
	decal_material.albedo_color = decal
	decal_soft_material.albedo_color = decal.lerp(paint, 0.5)
	glass_material.albedo_color = _chosen(TINTS, "tint")[1]

	var rim: Array = _chosen(RIM_COLORS, "rim_color")
	rim_material.albedo_color = rim[1]
	rim_material.metallic = rim[2]
	rim_material.roughness = rim[3]
	var marks: int = Settings.read("tire_marks")
	var white := Color(0.74, 0.72, 0.67)
	tire_letters_material.set_shader_parameter("albedo", white if marks == 1 else Color(0.15, 0.15, 0.15))
	tire_line_material.set_shader_parameter("albedo", white if marks == 2 else Color(0.11, 0.11, 0.11))

	var lamp: Color = _chosen(LAMP_COLORS, "lamp_color")[1]
	lamp_material.emission = lamp
	lamp_material.albedo_color = lamp.lerp(Color.WHITE, 0.6)
	for beam in ["BeamL", "BeamR"]:
		(_car.get_node(beam) as SpotLight3D).light_color = lamp.lerp(Color.WHITE, 0.25)


## Ride height and tire pressure. The body moves straight away rather than
## being thrown up by its springs, so the change also shows while paused.
func _set_up_wheels() -> void:
	var height: float = _wheel_height - clampf(Settings.read("ride_height"), MIN_RIDE, MAX_RIDE)
	var rise := 0.0
	var grounded := 0
	for wheel in _wheels:
		var raised := wheel.position.y - height
		wheel.position.y = height
		wheel.set_pressure(Settings.read("tire_pressure"))
		if wheel.grounded:
			grounded += 1
			rise += raised
			if get_tree().paused:
				rise -= wheel.settle()
	rise /= _wheels.size()
	if grounded >= 2 and absf(rise) > 0.0001:
		_car.global_position += _car.global_basis.y * rise
		_car.reset_physics_interpolation()
	_place_axles()


## Each axle lies between its two wheels; the springs reach from it to the body.
func _place_axles() -> void:
	for i in 2:
		var left := _wheels[i * 2]
		var right := _wheels[i * 2 + 1]
		var tilt := atan2(right.axle_height() - left.axle_height(), right.position.x - left.position.x)
		var middle := Vector3(0.0, (left.axle_height() + right.axle_height()) * 0.5, left.position.z)
		_axles[i].transform = Transform3D(Basis(Vector3.BACK, tilt), middle)
		for side in 2:
			var x := SPRING_X if side == 1 else -SPRING_X
			var foot := middle + Vector3(x, x * tan(tilt) + 0.045, 0.0)
			_springs[i * 2 + side].transform = Transform3D(Basis.from_scale(Vector3(1.0, maxf(SPRING_TOP - foot.y, 0.08), 1.0)), foot)


func _part(mesh: Mesh) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.mesh = mesh
	add_child(part)
	return part


static func _chosen(options: Array, key: String) -> Variant:
	return options[clampi(Settings.read(key), 0, options.size() - 1)]
