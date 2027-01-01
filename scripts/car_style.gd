class_name CarStyle
extends Node3D
## Dresses the car the way the player set it up in the Tuning tab: paint,
## decals, tires, rims, what's bolted on, how high it rides and how much air is
## in the tires. Only the last two change how it drives; the rest is for looks.
## (The engine and gearbox are in Drivetrain; this only shows what fits under the floor, and Chassis what it stands on.)

## Each option as [name, mesh or colour, ...]. The first is the standard one,
## except for the roof, which comes with its rack. Meshes given by their file are
## different for each car (see CarSpecs.model).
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
## Decals have more meshes for the parts on the hood and the driver's door, which
## move with those.
const DECALS := [
	["None", null, null, null],
	["Hood stripes", "extras/decal_stripes.res", "extras/decal_stripes_hood.res", null],
	["Retro bands", "extras/decal_retro.res", null, "extras/decal_retro_door.res"],
	["Ridgeline", "extras/decal_ridge.res", null, "extras/decal_ridge_door.res"],
	["Hood panel", null, "extras/decal_hood_hood.res", null],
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
	["Smoke", Color(0.08, 0.1, 0.12, 0.4)],
	["Bronze", Color(0.17, 0.11, 0.05, 0.45)],
	["Green", Color(0.05, 0.14, 0.1, 0.45)],
	["Blue", Color(0.05, 0.12, 0.22, 0.45)],
	["Clear", Color(0.1, 0.13, 0.14, 0.2)],
	["Limo", Color(0.03, 0.035, 0.04, 0.88)],
]
## On the roof or the bed. What they're called is in CarSpecs, as each car has its own.
const ROOFS := [null, "extras/roof_rack.res", "extras/roof_lights.res", "extras/roof_gear.res", "extras/roof_tent.res"]
const FRONTS := [
	["Standard", null],
	["Bull bar", preload("res://models/extras/front_bull.res")],
	["Winch", preload("res://models/extras/front_winch.res")],
]
const WINCH := 2 ## Which of these it is (see winch.gd).
## Same order as Drivetrain.EXHAUSTS.
const EXHAUSTS := [
	"extras/exhaust_standard.res",
	"extras/exhaust_sport.res",
	"extras/exhaust_straight.res",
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

## What's always on the car: node and model.
const BODY := {
	"Body": "body.res", "Cabin": "glass.res", "HeadlightL": "headlight_l.res", "HeadlightR": "headlight_r.res", "TailLights": "taillights.res",
	"Snorkel": "extras/snorkel.res", "Ladder": "extras/ladder.res", "MudFlaps": "extras/mud_flaps.res",
}
const SCORCHED := Color(0.14, 0.12, 0.11)

var _car: Car
var _dents: CarDents
var _wheels: Array[Wheel] = []    # Front left, front right, rear left, rear right.
var _wheel_height := 0.0          # Of the wheels' mounts, at standard ride height.
var _exhaust: MeshInstance3D
var _plates: Array[MeshInstance3D] = []
var _burnt := false
var _scorch: Tween


func _ready() -> void:
	_car = get_parent()
	_dents = _car.get_node("Dents")
	for wheel in ["WheelFL", "WheelFR", "WheelRL", "WheelRR"]:
		_wheels.append(_car.get_node(wheel))
	_wheel_height = _wheels[0].position.y
	_exhaust = _part(null)
	for plate: Mesh in [preload("res://models/extras/skid_engine.res"), preload("res://models/extras/skid_gearbox.res")]:
		_plates.append(_part(null))
		_dents.wear(_plates[-1], plate)
	add_to_group("settings")
	apply_settings()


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
	_scorch.tween_property(glass_material, "albedo_color", Color(0.05, 0.05, 0.05, 0.8), 0.6)
	(_car.get_node("Interior") as CarInterior).scorch()


## A fresh car, back in its own colours.
func restore() -> void:
	if _scorch:
		_scorch.kill()
	_burnt = false
	_colour()
	(_car.get_node("Interior") as CarInterior).restore()


## Everything a crash can bend goes through CarDents.
func _dress() -> void:
	for part: String in BODY:
		if part != "Ladder" or CarSpecs.now().has_ladder:
			_show(part, _model(BODY[part]))
	var decal: Array = _chosen(DECALS, "decal")
	_show("Decal", _model(decal[1]))
	(_car.get_node("EngineBay") as EngineBay).set_decal(_model(decal[2]))
	(_car.get_node("Interior") as CarInterior).set_decal(_model(decal[3]))
	_show("Roof", _model(_chosen(ROOFS, "roof")))
	_show("Front", _chosen(FRONTS, "front")[1])
	_dents.wear(_exhaust, _model(_chosen(EXHAUSTS, "exhaust")))
	for i in _plates.size():
		_plates[i].visible = Settings.read("skid_plates") > i
	for part in [["SpareWheel", "spare_wheel"], ["Snorkel", "snorkel"], ["Ladder", "ladder"], ["MudFlaps", "mud_flaps"]]:
		(_car.get_node(part[0]) as Node3D).visible = Settings.read(part[1])
	if not CarSpecs.now().has_ladder:
		(_car.get_node("Ladder") as Node3D).visible = false
	var tire: Mesh = _chosen(TIRES, "tire")[1]
	var rim: Mesh = _chosen(RIMS, "rim")[1]
	(_car.get_node("SpareWheel/Tire") as MeshInstance3D).mesh = tire
	(_car.get_node("SpareWheel/Rim") as MeshInstance3D).mesh = rim
	for wheel in _wheels:
		wheel.set_meshes(tire, rim)


static func _model(file: Variant) -> Mesh:
	return null if file == null else CarSpecs.model(file)


func _show(node: String, mesh: Mesh) -> void:
	_dents.wear(_car.get_node(node), mesh)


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
	(_car.get_node("Chassis") as Chassis).place()


func _part(mesh: Mesh) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.mesh = mesh
	add_child(part)
	return part


static func _chosen(options: Array, key: String) -> Variant:
	return options[clampi(Settings.read(key), 0, options.size() - 1)]
