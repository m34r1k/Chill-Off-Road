class_name CarBurn
extends Node
## Fire blackening the car bit by bit. It starts where the flames are, over the
## engine, and eats its way outward. An engine fire only takes the nose; after an
## explosion it goes on until the whole car is black, cabin and wheels included.
##
## It's one see-through layer over everything on the car (burn.gdshader), which is
## only there while something is burnt.

const SOURCE := Vector3(0.0, 0.35, -1.3)    ## Over the engine, in the car's space.
const NOSE := 1.35             ## How far an engine fire gets (m).
const ALL := 6.0               ## Far enough for the tail of the longest car.
const NOSE_TIME := 3.0         ## Seconds until the nose is black...
const SLOW_NOSE_TIME := 8.0    ## ...or this many if there was no explosion.
const REST_TIME := 9.0         ## ...and for the rest of the car after that.
const CLOSER := 0.035          ## In front of whatever lies on the body (m, see CarDents).

var reach := 0.0               ## How far it has burnt (m).

var _car: Car
var _layer: ShaderMaterial
var _hood_layer: ShaderMaterial    # For the hood once it has come off: it's somewhere else.
var _covered: Array[MeshInstance3D] = []
var _tween: Tween
var _cabin_gone := false


func _ready() -> void:
	_car = get_parent()
	_layer = ShaderMaterial.new()
	_layer.shader = preload("res://shaders/burn.gdshader")
	_layer.set_shader_parameter("source", SOURCE)
	_hood_layer = _layer.duplicate()
	set_process(false)
	process_mode = Node.PROCESS_MODE_ALWAYS # the camera moves in the menu too


## Sets it going. `all`: the whole car burns, not only the nose.
func start(all: bool) -> void:
	if not is_processing():
		for part: MeshInstance3D in _car.find_children("*", "MeshInstance3D", true, false):
			_cover(part)
		get_tree().node_added.connect(_on_added)
		set_process(true)
	if _tween:
		_tween.kill()
	_glow(1.0)
	_tween = create_tween().set_pause_mode(Tween.TWEEN_PAUSE_STOP)
	_tween.tween_property(self, "reach", NOSE, NOSE_TIME if all else SLOW_NOSE_TIME)
	if all:
		_tween.tween_property(self, "reach", ALL, REST_TIME).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	_tween.tween_method(_glow, 1.0, 0.0, 4.0)


## Like new.
func clear() -> void:
	if _tween:
		_tween.kill()
	reach = 0.0
	_cabin_gone = false
	(_car.get_node("Interior") as CarInterior).restore()
	if not is_processing():
		return
	set_process(false)
	get_tree().node_added.disconnect(_on_added)
	for part in _covered:
		if is_instance_valid(part):
			part.material_overlay = null
	_covered.clear()


func _glow(amount: float) -> void:
	_layer.set_shader_parameter("ember", amount)
	_hood_layer.set_shader_parameter("ember", amount)


func _cover(part: MeshInstance3D) -> void:
	var bay: EngineBay = _car.get_node("EngineBay")
	part.material_overlay = _hood_layer if bay.is_loose(part) else _layer
	_covered.append(part)


## Parts that turn up later: the hood flying off, the engine when the hood opens.
func _on_added(node: Node) -> void:
	if node is MeshInstance3D and _car.is_ancestor_of(node):
		_cover(node)


func _process(_delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	var bay: EngineBay = _car.get_node("EngineBay")
	for layer: ShaderMaterial in [_layer, _hood_layer]:
		layer.set_shader_parameter("reach", reach)
		if camera:
			var away := maxf(camera.global_position.distance_to(_car.global_position), 1.5)
			layer.set_shader_parameter("closer", 1.0 - CLOSER * camera.near / (away * away))
	_layer.set_shader_parameter("to_car", _car.get_global_transform_interpolated().affine_inverse())
	if bay.gone:
		_hood_layer.set_shader_parameter("to_car", bay.hood_frame().affine_inverse())
	if reach > NOSE + 0.01 and not _cabin_gone:
		_cabin_gone = true # the dials go out
		(_car.get_node("Interior") as CarInterior).scorch()
