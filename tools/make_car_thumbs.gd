extends SceneTree
## Photographs every car in Garage.cars, as it leaves the factory, for the Cars tab.
## Needs a window, so without --headless:
##
##   Godot --path . --script res://tools/make_car_thumbs.gd

const SIZE := Vector2i(576, 360)
const CORNER := 22.0


func _initialize() -> void:
	# A settings file of its own, so the player's isn't touched.
	Settings.path = "user://thumbs_%d.cfg" % OS.get_process_id()
	_run()


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://images/cars"))
	for car in Garage.cars:
		Settings.read("fov")
		Settings._values["car"] = car.id
		Settings.put_all(Garage.stock(car))
		var view := SubViewport.new()
		view.size = SIZE
		view.own_world_3d = true
		view.msaa_3d = Viewport.MSAA_8X
		view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		root.add_child(view)
		var body: RigidBody3D = load("res://scenes/car.tscn").instantiate()
		body.freeze = true
		view.add_child(body)
		_light(view)
		await create_timer(1.0).timeout
		var picture := view.get_texture().get_image()
		picture.convert(Image.FORMAT_RGBA8)
		_round(picture)
		picture.save_png("res://images/cars/%s.png" % car.id)
		print("images/cars/%s.png" % car.id)
		view.queue_free()
	quit()


## A plain studio: warm light from the side on a pale floor.
func _light(view: SubViewport) -> void:
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color(0.62, 0.66, 0.66)
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.75, 0.84, 1.0)
	environment.ambient_light_energy = 0.55
	environment.tonemap_mode = Environment.TONE_MAPPER_ACES
	environment.fog_enabled = true
	environment.fog_light_color = Color(0.62, 0.66, 0.66)
	environment.fog_mode = Environment.FOG_MODE_DEPTH
	environment.fog_density = 1.0
	environment.fog_depth_begin = 13.0
	environment.fog_depth_end = 55.0
	var sky := WorldEnvironment.new()
	sky.environment = environment
	view.add_child(sky)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42.0, -128.0, 0.0)
	sun.light_color = Color(1.0, 0.93, 0.82)
	sun.light_energy = 1.9
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 30.0
	view.add_child(sun)
	var floor := MeshInstance3D.new()
	floor.mesh = PlaneMesh.new()
	floor.mesh.size = Vector2(300.0, 300.0)
	floor.position.y = -0.94
	var ground := StandardMaterial3D.new()
	ground.albedo_color = Color(0.5, 0.5, 0.46)
	ground.roughness = 1.0
	floor.material_override = ground
	view.add_child(floor)
	var camera := Camera3D.new()
	camera.fov = 18.5
	view.add_child(camera)
	camera.look_at_from_position(Vector3(-5.6, 1.5, -7.6), Vector3(0.0, 0.02, 0.0))
	camera.make_current()


func _round(picture: Image) -> void:
	var half := Vector2(SIZE) * 0.5
	for y in SIZE.y:
		for x in SIZE.x:
			var past := ((Vector2(x + 0.5, y + 0.5) - half).abs() - half + Vector2.ONE * CORNER).max(Vector2.ZERO)
			var inside := clampf(CORNER - past.length() + 0.5, 0.0, 1.0)
			if inside < 1.0:
				picture.set_pixel(x, y, Color(picture.get_pixel(x, y), inside))
