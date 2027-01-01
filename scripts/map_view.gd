class_name MapView
extends CanvasLayer
## Full-screen map of the world, opened with M / View (Back).
##
## The land is painted straight from the world generator into tiles on
## background threads: biome colours, soft hill shading from the north-west,
## and contour lines. Roads are drawn on top as crisp lines. Zoomed out, larger
## tiles at lower detail are used, so any zoom level paints quickly.
## While the map is closed, tiles around the car are painted ahead of time so
## it opens instantly.

## Fast travel: the player picked a spot and confirmed it.
## `target` is a world position on the ground, `yaw` the way to face there.
signal travel_requested(target: Vector3, yaw: float)

@export var world_path: NodePath
@export var car_path: NodePath

const MINIMAP_SIZE := 210.0            ## Diameter on screen (px).
const MINIMAP_MARGIN := 28.0
const MINIMAP_ZOOM := 1.4              ## Metres per pixel: about 150 m to the rim.
const SPEEDO_WIDTH := 150.0
const SPEEDO_HEIGHT := 54.0
const SPEEDO_GAP := 10.0
const SNAP_TO_ROAD_PIXELS := 28.0      ## A picked spot this close to a road (on screen) moves onto it.
const PIN_HIT_RADIUS := 24.0           ## Clicking this close to the pin confirms it.

const TILE_PIXELS := 128
const BASE_METERS_PER_PIXEL := 2.0     ## Detail of the finest tiles.
const MAX_LEVEL := 3                   ## Each level doubles a tile's size.
const MIN_ZOOM := 0.5                  ## Metres per screen pixel, closest.
const MAX_ZOOM := 12.0                 ## Metres per screen pixel, farthest.
const MAX_CACHED := 500
const PREFETCH_RADIUS := 3             ## Tiles around the car painted while driving.

const BACKGROUND := Color(0.11, 0.13, 0.15)
const ROAD_EDGE := Color(0.22, 0.16, 0.11, 0.9)
const ROAD_FILL := Color(0.96, 0.89, 0.72)
const INK := Color(0.96, 0.95, 0.9)
const SHADOW := Color(0.0, 0.0, 0.0, 0.45)
const ACCENT := Color(0.98, 0.78, 0.52)

var _world: World
var _car: Car
var _canvas: Control
var _hint: Label
var _open := false
var _minimap: Control
var _minimap_map: Control
var _minimap_frame: Control
var _speedo: Control
var _speedo_font: SystemFont

var _center := Vector2.ZERO      # World x/z at the middle of the screen.
var _zoom := 2.0                 # Metres per screen pixel.
var _dragging := false
var _drag_moved := false
var _press_at := Vector2.ZERO

var _has_pin := false            # A fast travel destination is picked.
var _pin := Vector3.ZERO         # World position of the destination.
var _pin_yaw := 0.0
var _pin_view := Vector2.ZERO    # Where the view was when the pin was placed.

var _textures := {}              # Vector3i(tile x, tile z, level) -> ImageTexture
var _tasks := {}                 # Vector3i -> WorkerThreadPool task id
var _road_tasks := {}            # Vector3i road link key -> task id
var _images := {}                # Vector3i -> Image, filled by worker threads
var _images_mutex := Mutex.new()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 15
	_world = get_node(world_path)
	_car = get_node(car_path)
	_build()
	_canvas.visible = false
	_build_minimap()


func _exit_tree() -> void:
	for id in _tasks.values() + _road_tasks.values():
		WorkerThreadPool.wait_for_task_completion(id)


func is_open() -> bool:
	return _open


func toggle() -> void:
	_open = not _open
	_canvas.visible = _open
	_minimap.visible = not _open
	get_tree().paused = _open
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if _open else Input.MOUSE_MODE_CAPTURED
	_dragging = false
	_has_pin = false
	if _open:
		_center = _car_world()
		_canvas.modulate.a = 0.0
		create_tween().tween_property(_canvas, "modulate:a", 1.0, 0.18)


func _unhandled_input(event: InputEvent) -> void:
	if not _open:
		# Don't open on top of the settings menu (it pauses the game too).
		if event.is_action_pressed("map") and not get_tree().paused:
			get_viewport().set_input_as_handled()
			toggle()
		return

	if event.is_action_pressed("map"):
		get_viewport().set_input_as_handled()
		toggle()
	elif event.is_action_pressed("menu") or event.is_action_pressed("ui_cancel"):
		# Back out of a picked destination first, then out of the map.
		get_viewport().set_input_as_handled()
		if _has_pin:
			_has_pin = false
		else:
			toggle()
	elif event.is_action_pressed("map_center"):
		get_viewport().set_input_as_handled()
		_center = _car_world()
	elif event.is_action_pressed("ui_accept"):
		# Keyboard / controller: pick the spot under the crosshair, and confirm
		# with a second press if the view hasn't moved since.
		get_viewport().set_input_as_handled()
		if _has_pin and _center.distance_to(_pin_view) < _zoom * 2.0:
			_travel()
		else:
			_place_pin(_center)
	elif event is InputEventMouseButton:
		var button := event as InputEventMouseButton
		if button.button_index == MOUSE_BUTTON_WHEEL_UP and button.pressed:
			_zoom_at(button.position, 1.0 / 1.2)
		elif button.button_index == MOUSE_BUTTON_WHEEL_DOWN and button.pressed:
			_zoom_at(button.position, 1.2)
		elif button.button_index == MOUSE_BUTTON_LEFT or button.button_index == MOUSE_BUTTON_RIGHT:
			if button.pressed:
				_dragging = true
				_drag_moved = false
				_press_at = button.position
			else:
				# A click (not a drag) picks a spot, or confirms the pin.
				if _dragging and not _drag_moved and button.button_index == MOUSE_BUTTON_LEFT:
					_click(button.position)
				_dragging = false
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion and _dragging:
		var motion := event as InputEventMouseMotion
		if not _drag_moved and motion.position.distance_to(_press_at) > 5.0:
			_drag_moved = true
			_center -= (motion.position - _press_at) * _zoom
		elif _drag_moved:
			_center -= motion.relative * _zoom
		get_viewport().set_input_as_handled()


func _click(screen: Vector2) -> void:
	if _has_pin and _to_screen(Vector2(_pin.x, _pin.z)).distance_to(screen) < PIN_HIT_RADIUS:
		_travel()
	else:
		_place_pin(_to_world(screen))


## Puts the destination pin on a road if the spot is close to one on screen
## (facing along it), otherwise on clear, gentle ground at the spot itself.
func _place_pin(spot: Vector2) -> void:
	var snap := maxf(SNAP_TO_ROAD_PIXELS * _zoom, 20.0)
	var rect := Rect2(spot - Vector2.ONE * snap, Vector2.ONE * snap * 2.0)
	var lines := _world.roads.known_roads_in(rect)
	if lines.is_empty():
		lines = _world.roads.roads_near(rect)
	var best := snap * snap
	_has_pin = false
	for points in lines:
		# Stay a little away from junctions, where roads cross at odd angles.
		for i in range(4, points.size() - 4):
			var d := Vector2(points[i].x, points[i].z).distance_squared_to(spot)
			if d < best:
				best = d
				_has_pin = true
				_pin = points[i]
				var along := points[i + 1] - points[i - 1]
				_pin_yaw = atan2(-along.x, -along.z)
	if not _has_pin:
		_has_pin = true
		var clear := _clear_spot_near(spot)
		_pin = Vector3(clear.x, _world.terrain_height(clear.x, clear.y), clear.y)
		var forward := -_car.global_basis.z
		_pin_yaw = atan2(-forward.x, -forward.z)
	_pin_view = _center


## The nearest spot (spiralling out up to ~60 m) that is fairly flat and has
## no tree, cactus or rock close by, so the car never lands inside one.
func _clear_spot_near(spot: Vector2) -> Vector2:
	var gen := _world.gen
	var chunk_size := _world.chunk_size
	var props_by_chunk := {}
	# In rugged country nothing may be flat enough: then use the flattest clear spot.
	var flattest := spot
	var best_flatness := -1.0
	for ring in range(0, 16):
		var steps := maxi(1, ring * 6)
		for k in steps:
			var angle := TAU * k / steps
			var p := spot + Vector2(cos(angle), sin(angle)) * ring * 4.0
			var weights := gen.biome_weights(p.x, p.y)
			var h := gen.height_with(p.x, p.y, weights)
			var flatness := gen.flatness_at(p.x, p.y, h, weights)
			if flatness < 0.9 and flatness <= best_flatness:
				continue
			if _blocked(p, gen, chunk_size, props_by_chunk):
				continue
			if flatness >= 0.9:
				return p
			best_flatness = flatness
			flattest = p
	return flattest


func _blocked(p: Vector2, gen: WorldGen, chunk_size: float, cache: Dictionary) -> bool:
	for dz in [-1, 0, 1]:
		for dx in [-1, 0, 1]:
			var coord := Vector2i(floori(p.x / chunk_size) + dx, floori(p.y / chunk_size) + dz)
			if not cache.has(coord):
				cache[coord] = gen.scatter(coord, chunk_size)
			var base := Vector2(coord) * chunk_size
			for item in cache[coord]:
				if item[0] == WorldGen.Prop.FLOWERS or item[0] == WorldGen.Prop.BUSH or item[0] == WorldGen.Prop.DRY_SHRUB:
					continue
				var xform: Transform3D = item[1]
				var reach := 4.0 + xform.basis.get_scale().x * (1.5 if item[0] in WorldGen.ROCKS else 0.5)
				if (base + Vector2(xform.origin.x, xform.origin.z)).distance_to(p) < reach:
					return true
	return false


func _travel() -> void:
	var target := _pin
	var yaw := _pin_yaw
	toggle()
	travel_requested.emit(target, yaw)


func _process(delta: float) -> void:
	_collect_finished()
	if _open:
		_steer_view(delta)
		# A rough layer first so the screen fills almost at once, then detail.
		var level := _level_for_zoom()
		if level < MAX_LEVEL:
			_request_tiles(_visible_tiles(level + 1))
		_request_tiles(_visible_tiles(level))
		# Roads that haven't been laid out yet appear as they're worked out.
		_request_roads()
		_canvas.queue_redraw()
	else:
		_minimap_map.queue_redraw()
		_minimap_frame.queue_redraw()
		_speedo.queue_redraw()
		if _tasks.is_empty() and _car.is_inside_tree():
			_prefetch()


## Panning and zooming from the keyboard and controller.
func _steer_view(delta: float) -> void:
	var pan := Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down")
	var keys := Vector2(
			float(Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_A)),
			float(Input.is_physical_key_pressed(KEY_S)) - float(Input.is_physical_key_pressed(KEY_W)))
	pan = (pan + keys).limit_length(1.0)
	_center += pan * 650.0 * _zoom * delta
	var zoom_input := Input.get_action_strength("map_zoom_out") - Input.get_action_strength("map_zoom_in")
	if absf(zoom_input) > 0.0:
		_zoom = clampf(_zoom * exp(zoom_input * 1.6 * delta), MIN_ZOOM, MAX_ZOOM)


func _zoom_at(screen_point: Vector2, factor: float) -> void:
	var before := _to_world(screen_point)
	_zoom = clampf(_zoom * factor, MIN_ZOOM, MAX_ZOOM)
	_center += before - _to_world(screen_point)


func _car_world() -> Vector2:
	var p := _car.global_position + _world.origin_offset
	return Vector2(p.x, p.z)


func _to_screen(world_xz: Vector2) -> Vector2:
	return (world_xz - _center) / _zoom + _canvas.size * 0.5


func _to_world(screen: Vector2) -> Vector2:
	return (screen - _canvas.size * 0.5) * _zoom + _center


# --- Tiles ---------------------------------------------------------------------

func _level_for_zoom() -> int:
	return clampi(floori(log(_zoom / BASE_METERS_PER_PIXEL) / log(2.0) + 0.3), 0, MAX_LEVEL)


static func _tile_meters(level: int) -> float:
	return TILE_PIXELS * BASE_METERS_PER_PIXEL * pow(2.0, level)


func _tiles_in(rect: Rect2, level: int) -> Array[Vector3i]:
	var size := _tile_meters(level)
	var tiles: Array[Vector3i] = []
	for tz in range(floori(rect.position.y / size), floori(rect.end.y / size) + 1):
		for tx in range(floori(rect.position.x / size), floori(rect.end.x / size) + 1):
			tiles.append(Vector3i(tx, tz, level))
	return tiles


func _view_rect() -> Rect2:
	var half := _canvas.size * 0.5 * _zoom
	return Rect2(_center - half, half * 2.0)


func _visible_tiles(level: int) -> Array[Vector3i]:
	var tiles := _tiles_in(_view_rect(), level)
	tiles.sort_custom(_nearer_to_center)
	return tiles


func _nearer_to_center(a: Vector3i, b: Vector3i) -> bool:
	return _tile_center(a).distance_squared_to(_center) < _tile_center(b).distance_squared_to(_center)


func _tile_center(tile: Vector3i) -> Vector2:
	var size := _tile_meters(tile.z)
	return (Vector2(tile.x, tile.y) + Vector2(0.5, 0.5)) * size


func _request_tiles(tiles: Array[Vector3i]) -> void:
	for tile in tiles:
		if _tasks.size() >= _max_tasks():
			return
		if _textures.has(tile) or _tasks.has(tile):
			continue
		_tasks[tile] = WorkerThreadPool.add_task(_paint_tile.bind(tile), false, "map tile")


## The game is paused while the map is open, so the map can have most of the CPU.
func _max_tasks() -> int:
	return maxi(3, OS.get_processor_count() - 2)


func _request_roads() -> void:
	var free := _max_tasks() - _tasks.size() - _road_tasks.size()
	if free <= 0:
		return
	var view := _view_rect()
	var links := _world.roads.missing_links(view)
	var middle := Vector2(RoadNetwork.CELL, RoadNetwork.CELL)
	links.sort_custom(func(a: Vector3i, b: Vector3i) -> bool:
		return (Vector2(a.x, a.y) * RoadNetwork.CELL + middle).distance_squared_to(_center) \
				< (Vector2(b.x, b.y) * RoadNetwork.CELL + middle).distance_squared_to(_center))
	for key in links:
		if free <= 0:
			return
		if not _road_tasks.has(key):
			_road_tasks[key] = WorkerThreadPool.add_task(_world.roads.lay_link.bind(key), false, "map road")
			free -= 1


func _prefetch() -> void:
	var car := _car_world()
	var size := _tile_meters(0)
	var here := Vector2i(floori(car.x / size), floori(car.y / size))
	var wanted: Array[Vector3i] = []
	for dz in range(-PREFETCH_RADIUS, PREFETCH_RADIUS + 1):
		for dx in range(-PREFETCH_RADIUS, PREFETCH_RADIUS + 1):
			wanted.append(Vector3i(here.x + dx, here.y + dz, 0))
	var level1 := _tile_meters(1)
	for dz in range(-2, 3):
		for dx in range(-2, 3):
			wanted.append(Vector3i(floori(car.x / level1) + dx, floori(car.y / level1) + dz, 1))
	var saved_center := _center
	_center = car
	wanted.sort_custom(_nearer_to_center)
	_center = saved_center
	for tile in wanted:
		if not _textures.has(tile):
			_tasks[tile] = WorkerThreadPool.add_task(_paint_tile.bind(tile), false, "map tile")
			return


func _collect_finished() -> void:
	for key in _road_tasks.keys():
		if WorkerThreadPool.is_task_completed(_road_tasks[key]):
			WorkerThreadPool.wait_for_task_completion(_road_tasks[key])
			_road_tasks.erase(key)
	var made := 0
	for tile in _tasks.keys():
		if made >= 6:
			break
		if not WorkerThreadPool.is_task_completed(_tasks[tile]):
			continue
		WorkerThreadPool.wait_for_task_completion(_tasks[tile])
		_tasks.erase(tile)
		_images_mutex.lock()
		var image: Image = _images[tile]
		_images.erase(tile)
		_images_mutex.unlock()
		_textures[tile] = ImageTexture.create_from_image(image)
		made += 1
	if _textures.size() > MAX_CACHED:
		_forget_far_tiles()


func _forget_far_tiles() -> void:
	var focus := _center if _open else _car_world()
	var tiles := _textures.keys()
	tiles.sort_custom(func(a: Vector3i, b: Vector3i) -> bool:
		return _tile_center(a).distance_squared_to(focus) / pow(4.0, a.z) < _tile_center(b).distance_squared_to(focus) / pow(4.0, b.z))
	for i in range(MAX_CACHED * 3 / 4, tiles.size()):
		_textures.erase(tiles[i])


## Worker thread: paints one tile of the map.
func _paint_tile(tile: Vector3i) -> void:
	var gen := _world.gen
	var size := _tile_meters(tile.z)
	var step := size / TILE_PIXELS
	var origin := Vector2(tile.x, tile.y) * size

	# Heights (and the biome mix for each) with a one-pixel border, so the
	# shading matches across tile edges.
	var n := TILE_PIXELS + 2
	var heights := PackedFloat32Array()
	heights.resize(n * n)
	var all_weights := []
	all_weights.resize(n * n)
	for j in n:
		for i in n:
			var x := origin.x + (i - 0.5) * step
			var z := origin.y + (j - 0.5) * step
			var weights := gen.biome_weights(x, z)
			all_weights[j * n + i] = weights
			heights[j * n + i] = gen.height_with(x, z, weights)

	var contour := 10.0 if tile.z == 0 else 20.0 * pow(2.0, tile.z - 1)
	var light := Vector3(-0.55, 0.75, -0.55).normalized()
	var bytes := PackedByteArray()
	bytes.resize(TILE_PIXELS * TILE_PIXELS * 3)
	var o := 0
	for j in TILE_PIXELS:
		for i in TILE_PIXELS:
			var k := (j + 1) * n + (i + 1)
			var h := heights[k]
			var dx := (heights[k + 1] - heights[k - 1]) / (2.0 * step)
			var dz := (heights[k + n] - heights[k - n]) / (2.0 * step)
			var flatness := 1.0 / sqrt(1.0 + dx * dx + dz * dz)
			var color := gen.ground_color_at(origin.x + (i + 0.5) * step, origin.y + (j + 0.5) * step, all_weights[k], flatness, h)
			# Exaggerated relief reads better from above.
			var relief := Vector3(-dx * 2.5, 1.0, -dz * 2.5).normalized()
			var shade := clampf(0.6 + 0.4 * relief.dot(light) / light.y, 0.45, 1.25)
			var band := floorf(h / contour)
			if band != floorf(heights[k + 1] / contour) or band != floorf(heights[k + n] / contour):
				shade *= 0.86
			bytes[o] = clampi(int(color.r * shade * 255.0), 0, 255)
			bytes[o + 1] = clampi(int(color.g * shade * 255.0), 0, 255)
			bytes[o + 2] = clampi(int(color.b * shade * 255.0), 0, 255)
			o += 3
	var image := Image.create_from_data(TILE_PIXELS, TILE_PIXELS, false, Image.FORMAT_RGB8, bytes)

	_images_mutex.lock()
	_images[tile] = image
	_images_mutex.unlock()


# --- Drawing -------------------------------------------------------------------

func _draw_map() -> void:
	var view := _view_rect()
	_canvas.draw_rect(Rect2(Vector2.ZERO, _canvas.size), BACKGROUND)

	# Coarser tiles first as a fallback, finer ones on top.
	var level := _level_for_zoom()
	for l in range(MAX_LEVEL, level - 1, -1):
		var size := _tile_meters(l)
		for tile in _tiles_in(view, l):
			var texture: ImageTexture = _textures.get(tile)
			if texture == null:
				continue
			var top_left := _to_screen(Vector2(tile.x, tile.y) * size)
			# A hair of overlap hides seams between tiles.
			_canvas.draw_texture_rect(texture, Rect2(top_left, Vector2.ONE * size / _zoom).grow(0.5), false)

	_draw_roads(view)
	_draw_car()
	_draw_crosshair()
	if _has_pin:
		_draw_pin()
	# A soft band behind the controls hint and scale bar keeps them readable.
	var band := 76.0
	var colors := PackedColorArray([Color(BACKGROUND, 0.0), Color(BACKGROUND, 0.0), Color(BACKGROUND, 0.7), Color(BACKGROUND, 0.7)])
	var top := _canvas.size.y - band
	_canvas.draw_polygon(PackedVector2Array([Vector2(0, top - 30), Vector2(_canvas.size.x, top - 30),
			Vector2(_canvas.size.x, top + 10), Vector2(0, top + 10)]), colors)
	_canvas.draw_rect(Rect2(0, top + 10, _canvas.size.x, band), Color(BACKGROUND, 0.7))
	_draw_scale_bar()
	_draw_north()


func _draw_roads(view: Rect2) -> void:
	var stride := maxi(1, floori(_zoom * 1.5 / RoadNetwork.STEP))
	var outer := clampf(10.0 / _zoom, 3.0, 9.0)
	var inner := outer * 0.45
	var lines: Array[PackedVector2Array] = []
	for points in _world.roads.known_roads_in(view.grow(50.0)):
		var line := PackedVector2Array()
		for i in range(0, points.size(), stride):
			line.append(_to_screen(Vector2(points[i].x, points[i].z)))
		var last := points[points.size() - 1]
		line.append(_to_screen(Vector2(last.x, last.z)))
		lines.append(line)
	for line in lines:
		_canvas.draw_polyline(line, ROAD_EDGE, outer, true)
	for line in lines:
		_canvas.draw_polyline(line, ROAD_FILL, inner, true)


func _draw_car() -> void:
	var at := _to_screen(_car_world())
	var forward := -_car.global_basis.z
	var dir := Vector2(forward.x, forward.z)
	dir = dir.normalized() if dir.length() > 0.01 else Vector2.UP
	var side := dir.orthogonal()
	var pulse := 0.5 + 0.5 * sin(Time.get_ticks_msec() / 400.0)
	_canvas.draw_circle(at, 16.0 + pulse * 6.0, Color(ACCENT, 0.18 * (1.0 - pulse) + 0.08))
	var tip := at + dir * 14.0
	var left := at - dir * 9.0 + side * 9.0
	var right := at - dir * 9.0 - side * 9.0
	var notch := at - dir * 4.0
	var shape := PackedVector2Array([tip, left, notch, right])
	var offset := Vector2(1.5, 2.0)
	var shadow := PackedVector2Array()
	for p in shape:
		shadow.append(p + offset)
	_canvas.draw_colored_polygon(shadow, SHADOW)
	_canvas.draw_colored_polygon(shape, ACCENT)
	shape.append(tip)
	_canvas.draw_polyline(shape, Color(0.2, 0.12, 0.06), 1.5, true)


## Small cross in the middle: what keyboard / controller picking aims at.
func _draw_crosshair() -> void:
	var at := _canvas.size * 0.5
	for dir in [Vector2.RIGHT, Vector2.LEFT, Vector2.UP, Vector2.DOWN]:
		_canvas.draw_line(at + dir * 4.0 + Vector2(1, 1), at + dir * 11.0 + Vector2(1, 1), SHADOW, 2.0)
		_canvas.draw_line(at + dir * 4.0, at + dir * 11.0, Color(INK, 0.75), 2.0)


func _draw_pin() -> void:
	var font := ThemeDB.fallback_font
	var at := _to_screen(Vector2(_pin.x, _pin.z))
	var head := at + Vector2(0.0, -30.0)
	_canvas.draw_set_transform(at, 0.0, Vector2(1.0, 0.4))
	_canvas.draw_circle(Vector2.ZERO, 9.0, SHADOW)
	_canvas.draw_set_transform(Vector2.ZERO)
	_canvas.draw_line(at, head, Color(0.2, 0.12, 0.06), 3.0, true)
	_canvas.draw_circle(head + Vector2(1.5, 2.0), 11.0, SHADOW)
	_canvas.draw_circle(head, 11.0, ACCENT)
	_canvas.draw_circle(head, 4.0, Color(0.2, 0.12, 0.06))

	var distance := _car_world().distance_to(Vector2(_pin.x, _pin.z))
	var how_far := "%d m" % roundi(distance) if distance < 1000.0 else "%.1f km" % (distance / 1000.0)
	var lines := ["Fast travel here?   %s" % how_far, "Click the pin  ·  Enter / A to go      Esc / B to cancel"]
	var sizes := [20, 15]
	var top := head + Vector2(22.0, -14.0)
	var width := 0.0
	for i in lines.size():
		width = maxf(width, font.get_string_size(lines[i], HORIZONTAL_ALIGNMENT_LEFT, -1, sizes[i]).x)
	var box := Rect2(top + Vector2(-10.0, -6.0), Vector2(width + 20.0, 58.0))
	# Keep the label on screen.
	box.position.x = minf(box.position.x, _canvas.size.x - box.size.x - 10.0)
	box.position.y = clampf(box.position.y, 10.0, _canvas.size.y - box.size.y - 90.0)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(BACKGROUND, 0.82)
	style.set_corner_radius_all(8)
	_canvas.draw_style_box(style, box)
	_canvas.draw_string(font, box.position + Vector2(10.0, 26.0), lines[0], HORIZONTAL_ALIGNMENT_LEFT, -1, sizes[0], ACCENT)
	_canvas.draw_string(font, box.position + Vector2(10.0, 48.0), lines[1], HORIZONTAL_ALIGNMENT_LEFT, -1, sizes[1], Color(INK, 0.85))


func _draw_scale_bar() -> void:
	# Pick a round distance that is about 120-260 px long.
	var meters := 10.0
	for candidate in [10.0, 20.0, 50.0, 100.0, 200.0, 500.0, 1000.0, 2000.0, 5000.0]:
		meters = candidate
		if candidate / _zoom >= 120.0:
			break
	var length := meters / _zoom
	var font := ThemeDB.fallback_font
	var base := Vector2(_canvas.size.x - 40.0 - length, _canvas.size.y - 44.0)
	_canvas.draw_line(base + Vector2(1, 1), base + Vector2(length + 1, 1), SHADOW, 3.0)
	_canvas.draw_line(base, base + Vector2(length, 0), INK, 3.0)
	for x in [0.0, length]:
		_canvas.draw_line(base + Vector2(x, -6), base + Vector2(x, 0), INK, 2.0)
	var text := "%d m" % meters if meters < 1000.0 else "%d km" % (meters / 1000.0)
	_canvas.draw_string(font, base + Vector2(0, -12), text, HORIZONTAL_ALIGNMENT_CENTER, length, 18, INK)


func _draw_north() -> void:
	var font := ThemeDB.fallback_font
	var at := Vector2(_canvas.size.x - 56.0, 64.0)
	_canvas.draw_circle(at, 24.0, Color(BACKGROUND, 0.65))
	_canvas.draw_colored_polygon(PackedVector2Array([at + Vector2(0, -17), at + Vector2(7, 3), at + Vector2(-7, 3)]), ACCENT)
	_canvas.draw_string(font, at + Vector2(-20, 19), "N", HORIZONTAL_ALIGNMENT_CENTER, 40, 15, INK)


# --- Minimap ---------------------------------------------------------------------
# A round map in the corner while driving. It turns with the car, so the way
# you're heading is always up, and uses the same painted tiles as the big map.

func _build_minimap() -> void:
	_minimap = Control.new()
	_minimap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_minimap)
	_minimap.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	# The minimap circle, with the speedometer underneath it.
	_minimap.offset_left = -MINIMAP_SIZE - MINIMAP_MARGIN
	_minimap.offset_top = -MINIMAP_SIZE - SPEEDO_GAP - SPEEDO_HEIGHT - MINIMAP_MARGIN
	_minimap.offset_right = -MINIMAP_MARGIN
	_minimap.offset_bottom = -MINIMAP_MARGIN

	# The circle drawn here is only used as a mask for the map inside it.
	var mask := Control.new()
	mask.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mask.clip_children = CanvasItem.CLIP_CHILDREN_ONLY
	mask.position = Vector2.ZERO
	mask.size = Vector2.ONE * MINIMAP_SIZE
	mask.draw.connect(func() -> void: mask.draw_circle(mask.size * 0.5, MINIMAP_SIZE * 0.5, Color.WHITE, true, -1.0, true))
	_minimap.add_child(mask)

	_speedo = Control.new()
	_speedo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_speedo.position = Vector2((MINIMAP_SIZE - SPEEDO_WIDTH) * 0.5, MINIMAP_SIZE + SPEEDO_GAP)
	_speedo.size = Vector2(SPEEDO_WIDTH, SPEEDO_HEIGHT)
	_speedo.draw.connect(_draw_speedo)
	_minimap.add_child(_speedo)
	_speedo_font = SystemFont.new()
	_speedo_font.font_names = PackedStringArray(["Consolas", "Cascadia Mono", "Courier New", "monospace"])
	_speedo_font.font_weight = 700

	_minimap_map = Control.new()
	_minimap_map.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_minimap_map.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_minimap_map.set_anchors_preset(Control.PRESET_FULL_RECT)
	_minimap_map.draw.connect(_draw_minimap)
	mask.add_child(_minimap_map)

	_minimap_frame = Control.new()
	_minimap_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_minimap_frame.position = Vector2.ZERO
	_minimap_frame.size = Vector2.ONE * MINIMAP_SIZE
	_minimap_frame.draw.connect(_draw_minimap_frame)
	_minimap.add_child(_minimap_frame)


## Digital speedometer: three LCD-style digits in km/h. Unused leading
## digits stay faintly lit, like a real dashboard display.
func _draw_speedo() -> void:
	var c := _speedo
	var style := StyleBoxFlat.new()
	style.bg_color = Color(BACKGROUND, 0.88)
	style.set_corner_radius_all(10)
	style.border_color = Color(INK, 0.25)
	style.set_border_width_all(1)
	c.draw_style_box(style, Rect2(Vector2.ZERO, c.size))

	var kmh := clampi(roundi(Vector3(_car.linear_velocity.x, 0.0, _car.linear_velocity.z).length() * 3.6), 0, 999)
	var digits := "%03d" % kmh
	var lit := str(kmh).length()
	var size := 40
	var digit_width := _speedo_font.get_string_size("8", HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var x := 16.0
	var baseline := c.size.y * 0.5 + size * 0.36
	for i in 3:
		var on := i >= 3 - lit
		_speedo_font.draw_string(c.get_canvas_item(), Vector2(x, baseline), digits[i], HORIZONTAL_ALIGNMENT_LEFT, -1, size,
				ACCENT if on else Color(ACCENT, 0.13))
		x += digit_width + 2.0
	_speedo_font.draw_string(c.get_canvas_item(), Vector2(x + 8.0, baseline - 2.0), "km/h", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(INK, 0.7))


## Angle of the car's heading, clockwise from north.
func _heading() -> float:
	var forward := -_car.get_global_transform_interpolated().basis.z
	return atan2(forward.x, -forward.z)


func _draw_minimap() -> void:
	var c := _minimap_map
	var middle := c.size * 0.5
	var car := _car_world()
	var reach := MINIMAP_SIZE * 0.75 * MINIMAP_ZOOM
	var around := Rect2(car - Vector2.ONE * reach, Vector2.ONE * reach * 2.0)
	c.draw_rect(Rect2(Vector2.ZERO, c.size), BACKGROUND)
	# Turn the map so the car's heading points up.
	c.draw_set_transform(middle, -_heading(), Vector2.ONE)
	for level in [1, 0]:
		var size := _tile_meters(level)
		for tile in _tiles_in(around, level):
			var texture: ImageTexture = _textures.get(tile)
			if texture:
				var top_left := (Vector2(tile.x, tile.y) * size - car) / MINIMAP_ZOOM
				c.draw_texture_rect(texture, Rect2(top_left, Vector2.ONE * size / MINIMAP_ZOOM).grow(0.5), false)
	for points in _world.roads.known_roads_in(around):
		var line := PackedVector2Array()
		for i in range(0, points.size(), 2):
			line.append((Vector2(points[i].x, points[i].z) - car) / MINIMAP_ZOOM)
		var last := points[points.size() - 1]
		line.append((Vector2(last.x, last.z) - car) / MINIMAP_ZOOM)
		c.draw_polyline(line, ROAD_EDGE, 5.0, true)
		c.draw_polyline(line, ROAD_FILL, 2.4, true)
	c.draw_set_transform(Vector2.ZERO)


func _draw_minimap_frame() -> void:
	var c := _minimap_frame
	var middle := c.size * 0.5
	var radius := MINIMAP_SIZE * 0.5
	c.draw_arc(middle, radius - 1.5, 0.0, TAU, 64, Color(BACKGROUND, 0.9), 4.0, true)
	c.draw_arc(middle, radius - 4.0, 0.0, TAU, 64, Color(INK, 0.35), 1.5, true)
	# You, always pointing up.
	var shape := PackedVector2Array([middle + Vector2(0, -10), middle + Vector2(7, 7), middle + Vector2(0, 3), middle + Vector2(-7, 7)])
	var shadow := PackedVector2Array()
	for p in shape:
		shadow.append(p + Vector2(1, 1.5))
	c.draw_colored_polygon(shadow, SHADOW)
	c.draw_colored_polygon(shape, ACCENT)
	# North marker riding round the rim.
	var heading := _heading()
	var north := middle + Vector2(-sin(heading), -cos(heading)) * (radius - 4.0)
	c.draw_circle(north, 11.0, Color(BACKGROUND, 0.92), true, -1.0, true)
	c.draw_string(ThemeDB.fallback_font, north + Vector2(-10, 5.5), "N", HORIZONTAL_ALIGNMENT_CENTER, 20, 15, ACCENT)


func _build() -> void:
	_canvas = Control.new()
	_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_canvas.draw.connect(_draw_map)
	add_child(_canvas)

	var title := Label.new()
	title.text = "Map"
	title.add_theme_font_size_override("font_size", 30)
	title.add_theme_color_override("font_color", INK)
	title.add_theme_color_override("font_shadow_color", SHADOW)
	title.add_theme_constant_override("shadow_offset_x", 2)
	title.add_theme_constant_override("shadow_offset_y", 2)
	title.position = Vector2(40.0, 28.0)
	_canvas.add_child(title)

	_hint = Label.new()
	_hint.text = "Fast travel  click / A      Zoom  wheel / + − / RT LT      Move  drag / WASD / left stick      Centre  C / R3      Close  M / Back"
	_hint.add_theme_font_size_override("font_size", 17)
	_hint.add_theme_color_override("font_color", Color(INK, 0.85))
	_hint.add_theme_color_override("font_shadow_color", SHADOW)
	_hint.add_theme_constant_override("shadow_offset_x", 1)
	_hint.add_theme_constant_override("shadow_offset_y", 1)
	_canvas.add_child(_hint)
	_hint.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT, Control.PRESET_MODE_MINSIZE, 36)
