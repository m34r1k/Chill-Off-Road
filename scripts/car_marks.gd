class_name CarMarks
extends Node
## What rolling over and scraping along things does to how the car looks: scratched
## paint, dirt ground into it, cracks in the windshield and the door mirrors. None of it
## changes how the car drives.
##
## Scratches are drawn, a stroke at a time, into a picture of the car from five sides:
## left, right, top, front and back. A see-through layer over the paint (car_wear.gdshader)
## shows it. Both are only there once there's something to show. Dust and mud go into the
## same picture, in colors of their own, so each can be wiped off without the others
## (see CarDirt).

## The picture: how big it is, how many pixels to a meter, and what's in its corner
## (the left, top and nose ends of the car). The shader has the same numbers.
const SIZE := Vector2i(1024, 1368)
const SCALE := 190.0
const CORNER := Vector3(0.9, 1.2, 2.05)
const ROW := 342.0             ## Each side's share of the height.

enum Face { LEFT, RIGHT, TOP, FRONT, BACK }

const SCRAPES_FROM := 0.5      ## Sliding slower than this leaves nothing (m/s).
const MOST_STROKES := 900      ## Waiting to be drawn at once.
const MOST_CRACKS := 8
## What shows through where the paint is scratched. Light paints get a dark undercoat, or
## it wouldn't show.
const PALE := Color(0.66, 0.63, 0.58)
const DARK := Color(0.24, 0.23, 0.22)
const STEEL := Color(0.5, 0.5, 0.52)
## Which materials show scratches.
const SCRATCHED := ["paint", "roof", "decal", "decal_soft", "trim", "trim_on"]
const PLASTIC := ["trim", "trim_on"]
## These only get dirty.
const DIRTY := ["glass", "lamp", "tail", "metal_on", "metal", "plate", "label", "orange", "red",
		"case", "boards", "canvas", "cloth", "jerry", "cast", "iron", "spring", "tank",
		"engine_blue", "engine_green", "wood", "wrap", "cabin_lamp"] # the luggage
## What a part's "all_over" says if it doesn't have dust and mud of its own (see car_wear.gdshaderinc).
const PICTURED := Vector2(-1.0, -1.0)
const UNDERNEATH := Vector2(-2.0, -2.0)

var _car: Car
var _picture: SubViewport
var _canvas: Node2D
var _eraser: Node2D
var _strokes: Array = []       # [from, to, width, color], in pixels.
var _blobs: Array = []         # [Rect2, color].
var _sheets: Array = []        # [corners, colors].
var _wipes: Array = []         # The same, for what's wiped off.
var _layers := {}              # StandardMaterial3D -> its ShaderMaterial.
var _pane_inside: ShaderMaterial  # The glass's dirt from behind, under the one from the front.
var _glass: ShaderMaterial
var _from_seats := false       # Is that where the camera is?
var _cracks: Array[Vector4] = []
var _scratched := false
var _dirty := false
var _blob: GradientTexture2D
var _strokes_made := 0


func _ready() -> void:
	_car = get_parent()
	process_mode = Node.PROCESS_MODE_ALWAYS # the camera moves in the menu too
	_picture = SubViewport.new()
	_picture.size = SIZE
	_picture.disable_3d = true
	_picture.transparent_bg = true # black, that is: untouched
	_picture.render_target_clear_mode = SubViewport.CLEAR_MODE_ONCE
	_picture.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(_picture)
	_canvas = _easel(CanvasItemMaterial.BLEND_MODE_ADD, _draw_marks)
	_eraser = _easel(CanvasItemMaterial.BLEND_MODE_SUB, _wipe)
	_blob = GradientTexture2D.new()
	_blob.fill = GradientTexture2D.FILL_RADIAL
	_blob.fill_from = Vector2(0.5, 0.5)
	_blob.fill_to = Vector2(0.5, 0.0)
	_blob.gradient = Gradient.new()
	_blob.gradient.offsets = PackedFloat32Array([0.0, 0.5, 1.0])
	_blob.gradient.colors = PackedColorArray([Color.WHITE, Color(1, 1, 1, 0.55), Color(1, 1, 1, 0)])
	for file: String in SCRATCHED + DIRTY:
		var layer := ShaderMaterial.new()
		layer.shader = preload("res://shaders/pane_wear.gdshader") if file == "glass" else preload("res://shaders/car_wear.gdshader")
		layer.render_priority = DrawOrder.CAR_DIRT # soot goes on top (see CarBurn)
		layer.set_shader_parameter("marks", _picture.get_texture())
		layer.set_shader_parameter("mud_kinds", preload("res://textures/mud.png"))
		layer.set_shader_parameter("scratchable", 1.0 if file in SCRATCHED else 0.0)
		if file == "label":
			layer.set_shader_parameter("cover", 0.97) # so white that it would shine through
		_layers[load("res://models/materials/%s.tres" % file)] = layer
		if file == "glass":
			_pane_inside = layer.duplicate()
			_pane_inside.shader = preload("res://shaders/pane_inside.gdshader")
	_glass = crack_layer()
	set_process(false)
	add_to_group("settings")
	apply_settings()


func _easel(blend: CanvasItemMaterial.BlendMode, draw: Callable) -> Node2D:
	var canvas := Node2D.new()
	canvas.material = CanvasItemMaterial.new()
	(canvas.material as CanvasItemMaterial).blend_mode = blend
	canvas.draw.connect(draw)
	_picture.add_child(canvas)
	return canvas


## Cracks for a pane of glass, as its material's next pass.
static func crack_layer() -> ShaderMaterial:
	var layer := ShaderMaterial.new()
	layer.shader = preload("res://shaders/cracks.gdshader")
	layer.render_priority = 2
	return layer


func apply_settings() -> void:
	for material: StandardMaterial3D in _layers:
		var layer: ShaderMaterial = _layers[material]
		var plastic: bool = material.resource_path.get_file().get_basename() in PLASTIC
		var light := material.albedo_color.get_luminance() > 0.42
		layer.set_shader_parameter("under", Color(0.25, 0.25, 0.25) if plastic else material.albedo_color.lerp(DARK if light else PALE, 0.75))
		layer.set_shader_parameter("bare", Color(0.34, 0.34, 0.34) if plastic else STEEL)
		layer.set_shader_parameter("metal", 0.0 if plastic else 0.75)
		var specs := CarSpecs.now()
		layer.set_shader_parameter("cabin", specs.cabin)
		layer.set_shader_parameter("see_through", 1.0 if Settings.chill() else 0.0)
		layer.set_shader_parameter("back", 1.87 if specs.cargo == Vector3.ZERO else specs.cabin.y)
	for property in ["cabin", "see_through", "back"]:
		_pane_inside.set_shader_parameter(property, _layers[CarStyle.glass_material].get_shader_parameter(property))


## Is there damage to see? Dirt isn't any.
func has_any() -> bool:
	return _scratched or not _cracks.is_empty()


## Like new, but as dirty as it was.
func clear() -> void:
	_scratched = false
	_strokes.clear()
	_cracks.clear()
	_wipe_all(Color(1, 0, 0))
	_show_layers()


func is_dirty() -> bool:
	return _dirty


## Takes off all the dirt, and nothing else.
func wash() -> void:
	_dirty = false
	_blobs.clear()
	_sheets.clear()
	_wipe_all(Color(0, 1, 1))
	_show_layers()


func _wipe_all(color: Color) -> void:
	_wipes.append([PackedVector2Array([Vector2.ZERO, Vector2(SIZE.x, 0), Vector2(SIZE), Vector2(0, SIZE.y)]), PackedColorArray([color, color, color, color])])
	set_process(true)


## The layers are only there while they have something to show.
func _show_layers() -> void:
	for material: StandardMaterial3D in _layers:
		var layer: ShaderMaterial = _layers[material]
		var cracks: Material = _glass if material == CarStyle.glass_material and not _cracks.is_empty() else null
		layer.next_pass = cracks
		if material == CarStyle.glass_material:
			_pane_inside.next_pass = layer
			layer = _pane_inside
		material.next_pass = layer if _dirty or (_scratched and material.resource_path.get_file().get_basename() in SCRATCHED) else cracks
	_sort_windows()


## Dirty windows hide what's behind them, whether that's the road or a cloud of dust.
func _sort_windows() -> void:
	var first := DrawOrder.WINDOWS_FROM_SEATS if _from_seats else DrawOrder.WINDOWS
	_pane_inside.render_priority = first
	_layers[CarStyle.glass_material].render_priority = first + 1
	CarStyle.glass_material.render_priority = first + 2 if _dirty else 0
	_glass.render_priority = first + 3 if _dirty else 2
	CarStyle.glass_material.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_ALWAYS if _dirty else BaseMaterial3D.DEPTH_DRAW_OPAQUE_ONLY


# --- Dirt ---------------------------------------------------------------------------------

## The same for every layer: what the dust and the mud look like.
func set_dirt(property: String, value: Variant) -> void:
	for layer: ShaderMaterial in _layers.values() + [_pane_inside]:
		layer.set_shader_parameter(property, value)


## A soft round spot. `at` and `radius` in meters, on one side of the car (see spot_on).
func dab(side: Face, at: Vector2, radius: float, color: Color) -> void:
	if _blobs.size() > MOST_STROKES:
		return
	var box := Rect2((at - Vector2.ONE * radius) * SCALE, Vector2.ONE * radius * 2.0 * SCALE)
	var shift := _shift(side)
	var room := _room(side)
	if not room.encloses(box):
		return
	_blobs.append([Rect2(box.position + shift, box.size), color])
	_get_dirty()


## Dirties, or with `off` cleans, a piece of one side. Each corner has its own color.
func sheet(side: Face, corners: PackedVector2Array, colors: PackedColorArray, off := false) -> void:
	if corners.size() < 3 or (off and not _dirty and not _scratched):
		return
	var points := PackedVector2Array()
	for corner in corners:
		points.append((corner * SCALE).clamp(Vector2.ZERO, _room(side).size) + _shift(side))
	if off:
		_wipes.append([points, colors])
		set_process(true)
	else:
		_sheets.append([points, colors])
		_get_dirty()


## Where a point of the car is on one side of the picture, in meters.
static func spot_on(side: Face, at: Vector3) -> Vector2:
	match side:
		Face.LEFT, Face.RIGHT:
			return Vector2(at.z + CORNER.z, CORNER.y - at.y)
		Face.TOP:
			return Vector2(at.z + CORNER.z, at.x + CORNER.x)
	return Vector2(at.x + CORNER.x, CORNER.y - at.y)


static func _shift(side: Face) -> Vector2:
	return Vector2(ROW, ROW * 3.0) if side == Face.BACK else Vector2(0.0, ROW * side)


static func _room(side: Face) -> Rect2:
	return Rect2(0.0, 0.0, ROW if side >= Face.FRONT else float(SIZE.x), ROW)


func _get_dirty() -> void:
	set_process(true)
	if not _dirty:
		_dirty = true
		_show_layers()


# --- Scratches and cracks -----------------------------------------------------------------

## The car slides along something at `at`, which pushes along `normal`, with
## `velocity` (m/s), for one physics step. All in the car's own space.
func scrape(at: Vector3, normal: Vector3, velocity: Vector3, dirty: bool) -> void:
	var slide := velocity - normal * velocity.dot(normal)
	var speed := slide.length()
	if speed < SCRAPES_FROM:
		return
	# The faster it goes, the more of these there are in a second.
	var strokes := minf(speed * 0.6, 4.0)
	while randf() < strokes:
		strokes -= 1.0
		_scratch(at + _scatter(normal, 0.05), normal, slide / speed, randf_range(0.06, 0.3), randf_range(0.14, 0.6))
	if dirty and randf() < 0.3:
		_smear(at, normal, slide / speed)


## A knock: short scratches all over whatever landed. `points` are the ends of that.
func scuff(points: PackedVector3Array, normal: Vector3, velocity: Vector3, kmh: float, dirty: bool) -> void:
	var slide := velocity - normal * velocity.dot(normal)
	var along := slide.normalized() if slide.length() > 0.3 else _scatter(normal, 1.0).normalized()
	var hard := clampf(kmh / 20.0, 0.15, 1.0)
	for i in roundi(8.0 + 62.0 * hard):
		# Never spread quite evenly.
		var spot := points[randi() % points.size()].lerp(points[randi() % points.size()], randf() * randf())
		_scratch(spot + _scatter(normal, 0.04 + 0.1 * hard), normal, (along + _scatter(normal, 0.3)).normalized(), randf_range(0.03, 0.07 + 0.2 * hard), randf_range(0.2, 0.5 + 0.5 * hard))
		if dirty and i % 5 == 0:
			_smear(spot + _scatter(normal, 0.1), normal, along)


## The windshield got hit near `at`, which is a point on it. `reach`: how far the cracks run (m).
func crack(at: Vector3, across: Vector3, up: Vector3, reach: float) -> void:
	for i in _cracks.size():
		# The same spot again: they only run further.
		if Vector3(_cracks[i].x, _cracks[i].y, _cracks[i].z).distance_to(at) < 0.14:
			_cracks[i].w = maxf(_cracks[i].w, reach) + 0.05
			_show_cracks()
			return
	if _cracks.size() < MOST_CRACKS:
		_cracks.append(Vector4(at.x, at.y, at.z, reach))
	_glass.set_shader_parameter("across", across)
	_glass.set_shader_parameter("up", up)
	_show_cracks()


func _show_cracks() -> void:
	var list := _cracks.duplicate()
	list.resize(MOST_CRACKS)
	_glass.set_shader_parameter("hits", list)
	_glass.set_shader_parameter("count", _cracks.size())
	_show_layers()
	set_process(true)


func report() -> String:
	return "%d scratches, %d cracks" % [_strokes_made, _cracks.size()]


## Somewhere near, along the surface.
func _scatter(normal: Vector3, far: float) -> Vector3:
	var off := Vector3(randfn(0.0, far), randfn(0.0, far), randfn(0.0, far))
	return off - normal * off.dot(normal)


## A few fine lines side by side, as grit leaves them. Now and then one goes deep.
func _scratch(at: Vector3, normal: Vector3, along: Vector3, length: float, depth: float) -> void:
	var aside := along.cross(normal).normalized()
	for i in randi_range(2, 5):
		var deep := minf(depth * randf_range(0.6, 1.5), 1.0)
		_stroke(at + aside * randfn(0.0, 0.012) + along * randfn(0.0, 0.03), normal, along * length * randf_range(0.5, 1.2), 0.7 + deep * 0.9, Color(deep, 0.0, 0.0))


func _smear(at: Vector3, normal: Vector3, along: Vector3) -> void:
	if not Settings.read("dirt"):
		return
	_get_dirty()
	_stroke(at, normal, along * randf_range(0.08, 0.3), randf_range(6.0, 16.0), Color(0.0, randf_range(0.08, 0.24), 0.0))


## Draws on every side of the picture that the surface can be seen from.
func _stroke(at: Vector3, normal: Vector3, along: Vector3, width: float, color: Color) -> void:
	if _strokes.size() > MOST_STROKES:
		return
	# The surface faces away from whatever it touches.
	var faces := normal if normal.dot(at - Vector3(0.0, 0.2, at.z * 0.8)) > 0.0 else -normal
	# On an edge, both sides of it get their share.
	if absf(at.x) > 0.68:
		faces.x += signf(at.x) * randf() * 0.6
	if at.y > 0.9 or (at.y > 0.25 and at.z < -0.8):
		faces.y += randf() * 0.6
	var from := at - along * 0.5
	var to := at + along * 0.5
	if absf(faces.x) > 0.35:
		_on_side(0.0 if at.x < 0.0 else ROW, Vector2(from.z, -from.y), Vector2(to.z, -to.y), Vector2(CORNER.z, CORNER.y), Rect2(0.0, 0.0, SIZE.x, ROW), width, color)
	if faces.y > 0.35:
		_on_side(ROW * 2.0, Vector2(from.z, from.x), Vector2(to.z, to.x), Vector2(CORNER.z, CORNER.x), Rect2(0.0, 0.0, SIZE.x, ROW), width, color)
	if absf(faces.z) > 0.35:
		var start := 0.0 if faces.z < 0.0 else ROW
		_on_side(ROW * 3.0, Vector2(from.x, -from.y), Vector2(to.x, -to.y), Vector2(CORNER.x, CORNER.y), Rect2(start, 0.0, ROW, ROW), width, color)


func _on_side(row: float, from: Vector2, to: Vector2, corner: Vector2, room: Rect2, width: float, color: Color) -> void:
	from = (from + corner) * SCALE
	to = (to + corner) * SCALE
	var inside := Rect2(0.0, 0.0, room.size.x, room.size.y).grow(-width)
	if not inside.has_point(from) or not inside.has_point(to):
		return
	var shift := Vector2(room.position.x, row)
	_strokes.append([from + shift, to + shift, width, color])
	_strokes_made += 1
	if not _scratched:
		_scratched = true
		_show_layers()
	set_process(true)


func _process(_delta: float) -> void:
	if not (_strokes.is_empty() and _blobs.is_empty() and _sheets.is_empty() and _wipes.is_empty()):
		_canvas.queue_redraw()
		_eraser.queue_redraw()
		_picture.render_target_update_mode = SubViewport.UPDATE_ONCE
	var seated := (_car.get_node("Interior") as CarInterior).inside > 0.5
	if seated != _from_seats:
		_from_seats = seated
		_sort_windows()
	# As near to the camera as whatever it lies on (see CarDents).
	for material: StandardMaterial3D in _layers:
		_layers[material].set_shader_parameter("closer", material.z_clip_scale)
	for layer in [_glass, _pane_inside]:
		layer.set_shader_parameter("closer", CarStyle.glass_material.z_clip_scale)


func _draw_marks() -> void:
	for patch: Array in _sheets:
		_canvas.draw_polygon(patch[0], patch[1])
	for blob: Array in _blobs:
		_canvas.draw_texture_rect(_blob, blob[0], false, blob[1])
	for stroke: Array in _strokes:
		# They begin and end faintly.
		var from: Vector2 = stroke[0]
		var to: Vector2 = stroke[1]
		var color: Color = stroke[3]
		_canvas.draw_polyline_colors([from, from.lerp(to, 0.3), from.lerp(to, 0.75), to], [Color(0, 0, 0), color, color * 0.8, Color(0, 0, 0)], stroke[2], true)
	_sheets.clear()
	_blobs.clear()
	_strokes.clear()


func _wipe() -> void:
	for patch: Array in _wipes:
		_eraser.draw_polygon(patch[0], patch[1])
	_wipes.clear()
