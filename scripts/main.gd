extends Node3D
## Starts the drive: places the car at the world's spawn, holds it still until
## the ground under it exists, fades in, and keeps everything in step when the
## world re-centres itself. Also carries out fast travel from the map.

@onready var _world: World = $World
@onready var _car: Car = $Car
@onready var _camera: OrbitCamera = $CameraRig
@onready var _atmosphere: Atmosphere = $Atmosphere
@onready var _map: MapView = $Map

var _waiting_for_ground := true
var _travelling := false
var _cover: ColorRect
var _blink: Tween            # While the screen is dark for the car to be set upright.


func _ready() -> void:
	# Only the car moves in physics steps, so only it is smoothed between them.
	# Everything else (camera, world, lights) already moves every frame.
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_car.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_ON

	add_to_group("settings")
	apply_settings()
	get_window().size_changed.connect(apply_settings)

	var spawn := Vector3(0.0, _world.height_at_local(Vector3.ZERO) + 1.2, 0.0)
	_car.place(Transform3D(Basis(Vector3.UP, _world.spawn_yaw), spawn))
	_car.freeze = true
	_camera.snap()
	_atmosphere.view_distance = _world.view_distance()
	(_car.get_node("Interior") as CarInterior).atmosphere = _atmosphere
	(_car.get_node("Winch") as Winch).world = _world
	(_car.get_node("Winch") as Winch).vegetation = $Vegetation
	_world.origin_shifted.connect(_on_origin_shifted)
	_map.travel_requested.connect(_fast_travel)
	_car.righting.connect(_set_car_upright)

	# A dark cover hides the world until the ground has loaded (at the start
	# and after fast travel).
	var layer := CanvasLayer.new()
	layer.layer = 20
	add_child(layer)
	_cover = ColorRect.new()
	_cover.color = Color(0.07, 0.09, 0.11)
	_cover.set_anchors_preset(Control.PRESET_FULL_RECT)
	_cover.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_cover)


func apply_settings() -> void:
	Settings.apply_window(get_window())


func _process(_delta: float) -> void:
	if _waiting_for_ground and _world.has_collision_at(_car.global_position):
		_waiting_for_ground = false
		_travelling = false
		_car.freeze = false
		# Having been moved doesn't count as being on the move.
		_car.linear_velocity = Vector3.ZERO
		_car.angular_velocity = Vector3.ZERO
		# Keeps fading even if the map or menu pauses the game meanwhile.
		var fade := create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		fade.tween_property(_cover, "color:a", 0.0, 1.2)

	# Safety net: if the car ever slips under the ground, lift it back out.
	if not _waiting_for_ground and _car.global_position.y < _world.height_at_local(_car.global_position) - 8.0:
		_car.recover()


## Goes dark, puts the car back on its wheels, gives it a moment to settle on its
## springs, and comes back.
func _set_car_upright() -> void:
	if _travelling: # already going dark, and about to be put down somewhere else
		return
	if _blink:
		_blink.kill()
	# Carries on if the menu pauses the game meanwhile, or that would be dark too.
	_blink = create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	_blink.tween_property(_cover, "color:a", 1.0, 0.3)
	_blink.tween_callback(func() -> void:
		var before := _car.global_position
		_car.set_upright()
		if before.distance_to(_car.global_position) > 6.0: # back on the shore of a lake
			_camera.snap())
	_blink.tween_interval(0.4)
	_blink.tween_property(_cover, "color:a", 0.0, 0.6)


## Fades out, moves the car to `target` (world position) facing `yaw`, and
## fades back in once the ground there has loaded.
func _fast_travel(target: Vector3, yaw: float) -> void:
	if _travelling or _waiting_for_ground:
		return
	_travelling = true
	if _blink:
		_blink.kill()
	var fade := create_tween()
	fade.tween_property(_cover, "color:a", 1.0, 0.4)
	fade.tween_callback(_arrive.bind(target, yaw))


func _arrive(target: Vector3, yaw: float) -> void:
	_world.recenter(target)
	var spot := Vector3(0.0, _world.height_at_local(Vector3.ZERO) + 1.2, 0.0)
	_car.place(Transform3D(Basis(Vector3.UP, yaw), spot))
	_car.freeze = true
	_camera.snap()
	_waiting_for_ground = true


func _on_origin_shifted(offset: Vector3) -> void:
	_car.shift_origin(offset)
	(_car.get_node("EngineBay") as EngineBay).shift_origin(offset)
	_camera.global_position -= offset
