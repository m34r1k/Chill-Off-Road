extends Node3D
## Starts the drive: places the car at the world's spawn, holds it still until
## the ground under it exists, fades in, and keeps everything in step when the
## world re-centres itself. Also carries out fast travel from the map, and puts a
## whole new scene in place of this one for another world or the main menu.

@onready var _world: World = $World
@onready var _car: Car = $Car
@onready var _camera: OrbitCamera = $CameraRig
@onready var _atmosphere: Atmosphere = $Atmosphere
@onready var _map: MapView = $Map
@onready var _start: StartMenu = $Start

var _waiting_for_ground := true
var _travelling := false
var _menu_open := false                # The main menu looks after the car until the player drives off.
var _cover: ColorRect
var _leaving := false
var _blink: Tween            # While the screen is dark for the car to be set upright.


func _ready() -> void:
	# Only the car moves in physics steps, so only it is smoothed between them.
	# Everything else (camera, world, lights) already moves every frame.
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_car.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_ON

	add_to_group("settings")
	apply_settings()
	get_window().size_changed.connect(apply_settings)

	if _start.is_active():
		# The land keeps loading behind the menu, with everything else at a standstill.
		_world.process_mode = Node.PROCESS_MODE_ALWAYS
		_atmosphere.drifting = true
	_start.world_picked.connect(_change_world)
	_start.drive_off.connect(_drive_off)
	($Menu as SettingsMenu).leave_requested.connect(_change_world.bind(_world.plan, StartMenu.Stage.TITLE))

	var spawn := Vector3(0.0, _world.height_at_local(Vector3.ZERO) + 1.2, 0.0)
	var yaw := _world.spawn_yaw
	if not _world.plan.has_spot:
		# Either way along the road will do: the one toward the sun shows the car in a good light.
		var sun := _atmosphere.sun_direction()
		if Vector2(sin(yaw), cos(yaw)).dot(Vector2(sun.x, sun.z)) > 0.0:
			yaw += PI
	_car.place(Transform3D(Basis(Vector3.UP, yaw), spawn))
	_car.freeze = true
	_camera.atmosphere = _atmosphere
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
	if _waiting_for_ground and not _menu_open and _world.has_collision_at(_car.global_position):
		_waiting_for_ground = false
		_travelling = false
		_car.freeze = false
		# Having been moved doesn't count as being on the move.
		_car.linear_velocity = Vector3.ZERO
		_car.angular_velocity = Vector3.ZERO
		if _start.is_active():
			_open_menu()
			return
		# Keeps fading even if the map or menu pauses the game meanwhile.
		var fade := create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		fade.tween_property(_cover, "color:a", 0.0, 1.2)

	# Safety net: if the car ever slips under the ground, lift it back out.
	if not _waiting_for_ground and _car.global_position.y < _world.height_at_local(_car.global_position) - 8.0:
		_car.recover()


## Lets the car settle on its springs and some of the land load, then stops the clock
## and shows the world behind the main menu.
func _open_menu() -> void:
	_car.drivetrain.running = false
	_menu_open = true
	var still := 0
	for i in 480:
		await get_tree().physics_frame
		still = still + 1 if _car.grounded_wheel_count() > 2 and _car.linear_velocity.length() < 0.08 else 0
		if still > 24:
			break
	_start.freeze()
	var enough := 70 if StartMenu.stage == StartMenu.Stage.TITLE else 30
	for i in 240:
		if _world.loaded_count() >= enough:
			break
		await get_tree().process_frame
	create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS).tween_property(_cover, "color:a", 0.0, 1.0)


## The player has picked a world and a car: start the engine.
func _drive_off() -> void:
	_menu_open = false
	_world.process_mode = Node.PROCESS_MODE_INHERIT
	_atmosphere.drifting = false
	_car.drivetrain.running = false # another car comes with its engine on
	_car.drivetrain.switch_engine()


## Goes dark and starts again in another world, or at another stage of the main menu.
func _change_world(plan: WorldPlan, stage: StartMenu.Stage) -> void:
	if _leaving:
		return
	_leaving = true
	remember()
	if _blink:
		_blink.kill()
	var fade := create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	fade.tween_property(_cover, "color:a", 1.0, 0.35)
	await fade.finished
	WorldPlan.current = plan
	StartMenu.stage = stage
	var tree := get_tree()
	tree.paused = false
	var parent := get_parent()
	var is_current := tree.current_scene == self
	parent.remove_child(self)
	var fresh: Node = load("res://scenes/main.tscn").instantiate()
	parent.add_child(fresh)
	if is_current:
		tree.current_scene = fresh
	queue_free()


## Notes where the car is, so the player can carry on from there another time.
func note_spot() -> void:
	var at := _car.global_position + _world.origin_offset
	var nose := -_car.global_basis.z
	_world.plan.spot = Vector2(at.x, at.z)
	_world.plan.yaw = atan2(-nose.x, -nose.z)
	_world.plan.has_spot = true


func remember() -> void:
	if _start.is_active() or _waiting_for_ground:
		return
	note_spot()
	_world.plan.remember()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and is_node_ready():
		remember()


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
