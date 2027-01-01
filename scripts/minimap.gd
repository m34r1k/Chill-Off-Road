class_name Minimap
extends Control
## Round map of the land around the car, drawn from the same painted tiles as
## the big map. It turns so the way you're heading is up, or keeps north up.

const BASE_SIZE := 210.0              ## Diameter at normal size (px).
const ZOOMS := [0.8, 1.4, 2.6]        ## Metres per pixel: close, normal, far.

const BACKGROUND := MapView.BACKGROUND
const INK := MapView.INK
const SHADOW := MapView.SHADOW

var _map: MapView
var _world: World
var _car: Car
var _mask: Control
var _land: Control
var _frame: Control


func _init(map: MapView, world: World, car: Car) -> void:
	_map = map
	_world = world
	_car = car
	# The circle drawn here only masks the map inside it.
	_mask = _layer(self)
	_mask.clip_children = CanvasItem.CLIP_CHILDREN_ONLY
	_mask.draw.connect(func() -> void: _mask.draw_circle(size * 0.5, size.x * 0.5, Color.WHITE, true, -1.0, true))
	_land = _layer(_mask)
	_land.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_land.draw.connect(_draw_land)
	_frame = _layer(self)
	_frame.draw.connect(_draw_frame)


func _layer(parent: Control) -> Control:
	var layer := Control.new()
	layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	parent.add_child(layer)
	return layer


func refresh() -> void:
	_mask.queue_redraw()
	_land.queue_redraw()
	_frame.queue_redraw()


## Angle of the car's heading, clockwise from north.
func _heading() -> float:
	var forward := -_car.get_global_transform_interpolated().basis.z
	return atan2(forward.x, -forward.z)


## How far the map is turned: fully with the car, or not at all.
func _turn() -> float:
	return -_heading() if Settings.read("minimap_turns") else 0.0


func _draw_land() -> void:
	var c := _land
	var middle := size * 0.5
	var p := _car.global_position + _world.origin_offset
	var car := Vector2(p.x, p.z)
	var zoom: float = ZOOMS[clampi(Settings.read("minimap_zoom"), 0, ZOOMS.size() - 1)]
	var reach := size.x * 0.75 * zoom
	var around := Rect2(car - Vector2.ONE * reach, Vector2.ONE * reach * 2.0)
	c.draw_rect(Rect2(Vector2.ZERO, size), BACKGROUND)
	c.draw_set_transform(middle, _turn(), Vector2.ONE)
	for level in [1, 0]:
		var tile_size := MapView.tile_meters(level)
		for tile in _map.tiles_in(around, level):
			var texture := _map.tile_texture(tile)
			if texture:
				var top_left := (Vector2(tile.x, tile.y) * tile_size - car) / zoom
				c.draw_texture_rect(texture, Rect2(top_left, Vector2.ONE * tile_size / zoom).grow(0.5), false)
	for points in _world.roads.known_roads_in(around):
		var line := PackedVector2Array()
		for i in range(0, points.size(), 2):
			line.append((Vector2(points[i].x, points[i].z) - car) / zoom)
		var last := points[points.size() - 1]
		line.append((Vector2(last.x, last.z) - car) / zoom)
		c.draw_polyline(line, MapView.ROAD_EDGE, 5.0, true)
		c.draw_polyline(line, MapView.ROAD_FILL, 2.4, true)
	c.draw_set_transform(Vector2.ZERO)


func _draw_frame() -> void:
	var c := _frame
	var middle := size * 0.5
	var radius := size.x * 0.5
	var accent := Settings.accent()
	c.draw_arc(middle, radius - 1.5, 0.0, TAU, 64, Color(BACKGROUND, 0.9), 4.0, true)
	c.draw_arc(middle, radius - 4.0, 0.0, TAU, 64, Color(INK, 0.35), 1.5, true)
	# You: pointing up when the map turns, otherwise pointing where you're heading.
	var facing := _heading() + _turn()
	var shape := PackedVector2Array([Vector2(0, -10), Vector2(7, 7), Vector2(0, 3), Vector2(-7, 7)])
	var shadow := PackedVector2Array()
	for i in shape.size():
		shape[i] = middle + shape[i].rotated(facing)
		shadow.append(shape[i] + Vector2(1, 1.5))
	c.draw_colored_polygon(shadow, SHADOW)
	c.draw_colored_polygon(shape, accent)
	# North marker riding round the rim.
	var north := middle + Vector2.UP.rotated(_turn()) * (radius - (32.0 * size.x / BASE_SIZE if Settings.read("speedo_on") else 18.0))
	c.draw_circle(north, 11.0, Color(BACKGROUND, 0.92), true, -1.0, true)
	c.draw_string(ThemeDB.fallback_font, north + Vector2(-10, 5.5), "N", HORIZONTAL_ALIGNMENT_CENTER, 20, 15, accent)
