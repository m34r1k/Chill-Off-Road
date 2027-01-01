class_name Hud
extends CanvasLayer
## What's on screen while driving: the minimap, a digital speedometer and an
## optional info card. The player picks which are shown, how big they are and
## where they sit, either in the Esc menu or by dragging them (arranging mode).
## Also a controls hint that fades away, and the numbers for the Debug tab.

signal arranging_finished

@export var car_path: NodePath
@export var world_path: NodePath
@export var atmosphere_path: NodePath
@export var map_path: NodePath

const CONTROLS_TEXT := """Drive  W / S   or   RT / LT
Steer  A / D   or   left stick
Look  mouse   or   right stick      Zoom  wheel   or   D-pad
Handbrake  Space / A      Reset car  R / Y
Map  M / Back      Menu  Esc / Start"""
const ARRANGE_TEXT := """Drag to move      Wheel to resize      Esc when you're done
Controller:  left stick moves      LB / RB picks      LT / RT resizes      B when you're done"""

## Where a piece can sit. Pieces in the same place stack up instead of overlapping.
const PLACES := ["Top left", "Top", "Top right", "Left", "Right", "Bottom left", "Bottom", "Bottom right", "Free"]
const PLACE_AT := [Vector2(0, 0), Vector2(0.5, 0), Vector2(1, 0), Vector2(0, 0.5), Vector2(1, 0.5), Vector2(0, 1), Vector2(0.5, 1), Vector2(1, 1)]
const FREE := 8
const PIECES := ["info", "minimap", "speedo"]   ## From top to bottom when stacked.
const PIECE_NAMES := {"info": "Info card", "minimap": "Minimap", "speedo": "Speedometer"}
const MIN_SIZE := 0.6
const MAX_SIZE := 1.8
const MARGIN := 28.0
const GAP := 10.0
const SNAP := 18.0                     ## Dragged pieces click to edges and centre lines this close (px).

const COMPASS := ["N", "NE", "E", "SE", "S", "SW", "W", "NW"]
const INK := MapView.INK
const BACKGROUND := MapView.BACKGROUND

var arranging := false

var _car: Car
var _world: World
var _atmosphere: Atmosphere
var _map: MapView
var _root: Control
var _pieces := {}            # name -> Control
var _hint: Label
var _debug_panel: PanelContainer
var _debug: Label
var _arrange: Control        # Outlines and help, only while arranging.
var _digits: SystemFont
var _info_rows := []         # [[label, value]] shown on the info card.
var _picked := "minimap"
var _dragging := false
var _drag_from := Vector2.ZERO


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_car = get_node(car_path)
	_world = get_node(world_path)
	_atmosphere = get_node(atmosphere_path)
	_map = get_node(map_path)
	_digits = SystemFont.new()
	_digits.font_names = PackedStringArray(["Consolas", "Cascadia Mono", "Courier New", "monospace"])
	_digits.font_weight = 700

	_root = _blank(self)
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_pieces["minimap"] = Minimap.new(_map, _world, _car)
	_pieces["minimap"].mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_pieces["minimap"])
	_pieces["speedo"] = _blank(_root)
	_pieces["speedo"].draw.connect(_draw_speedo)
	_pieces["info"] = _blank(_root)
	_pieces["info"].draw.connect(_draw_info)

	_build_hint()
	_build_debug()
	_arrange = _blank(self)
	_arrange.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_arrange.visible = false
	_arrange.draw.connect(_draw_arrange)


func _blank(parent: Node) -> Control:
	var control := Control.new()
	control.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(control)
	return control


func _build_hint() -> void:
	_hint = Label.new()
	_hint.text = CONTROLS_TEXT
	_hint.add_theme_font_size_override("font_size", 18)
	_hint.add_theme_color_override("font_color", Color(1, 1, 1, 0.9))
	_hint.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.55))
	_hint.add_theme_constant_override("outline_size", 6)
	_hint.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_hint.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_hint.offset_left = 24.0
	_hint.offset_bottom = -24.0
	add_child(_hint)
	var fade := create_tween()
	fade.tween_interval(8.0)
	fade.tween_property(_hint, "modulate:a", 0.0, 2.0)


func _build_debug() -> void:
	_debug_panel = PanelContainer.new()
	var background := StyleBoxFlat.new()
	background.bg_color = Color(0.05, 0.06, 0.08, 0.72)
	background.set_corner_radius_all(10)
	background.set_content_margin_all(14)
	_debug_panel.add_theme_stylebox_override("panel", background)
	_debug_panel.position = Vector2(16.0, 16.0)
	_debug_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_debug_panel)
	_debug = Label.new()
	var mono := SystemFont.new()
	mono.font_names = _digits.font_names
	_debug.add_theme_font_override("font", mono)
	_debug.add_theme_font_size_override("font_size", 15)
	_debug.add_theme_color_override("font_color", Color(0.92, 0.95, 0.9))
	_debug_panel.add_child(_debug)


func _process(delta: float) -> void:
	var driving := not get_tree().paused
	_root.visible = not _map.is_open()
	_root.modulate.a = 1.0 if arranging else float(Settings.read("hud_opacity"))
	_hint.visible = driving and Settings.read("controls_hint")
	_debug_panel.visible = driving and Settings.read("debug_overlay")
	if _debug_panel.visible:
		var lines := PackedStringArray()
		for row in debug_rows():
			lines.append("%-12s%s" % row)
		_debug.text = "\n".join(lines)
		_debug_panel.reset_size()
	if not _root.visible:
		return
	if arranging:
		_arrange_with_sticks(delta)
		_arrange.queue_redraw()
	if Settings.read("info_on"):
		_info_rows = _info()
	_layout()
	_pieces["minimap"].refresh()
	_pieces["speedo"].queue_redraw()
	_pieces["info"].queue_redraw()


# --- Layout -----------------------------------------------------------------------

func _shown(piece: String) -> bool:
	return Settings.read(piece + "_on") and not (piece == "info" and _info_rows.is_empty())


func _scale(piece: String) -> float:
	return clampf(Settings.read(piece + "_size"), MIN_SIZE, MAX_SIZE)


func _size_of(piece: String) -> Vector2:
	var k := _scale(piece)
	match piece:
		"minimap":
			return Vector2.ONE * roundf(Minimap.BASE_SIZE * k)
		"speedo":
			return (Vector2(150.0, 54.0) * k).round()
	return (Vector2(210.0, 20.0 + 25.0 * _info_rows.size()) * k).round()


func _layout() -> void:
	var stacks := {}
	for piece: String in PIECES:
		var control: Control = _pieces[piece]
		control.visible = _shown(piece)
		if not control.visible:
			continue
		control.size = _size_of(piece)
		var place := clampi(Settings.read(piece + "_place"), 0, FREE)
		if place == FREE:
			var at: Vector2 = Settings.read(piece + "_at")
			control.position = _placed(at.clamp(Vector2.ZERO, Vector2.ONE), control.size)
		else:
			stacks.get_or_add(place, []).append(control)
	for place: int in stacks:
		var total := Vector2(0.0, -GAP)
		for control: Control in stacks[place]:
			total = Vector2(maxf(total.x, control.size.x), total.y + GAP + control.size.y)
		var corner := _placed(PLACE_AT[place], total)
		for control: Control in stacks[place]:
			control.position = Vector2(roundf(corner.x + (total.x - control.size.x) * 0.5), corner.y)
			corner.y += control.size.y + GAP


## Top-left corner for something of this size sitting `at` 0..1 across and down.
func _placed(at: Vector2, size: Vector2) -> Vector2:
	return (Vector2.ONE * MARGIN + at * _room(size)).round()


func _room(size: Vector2) -> Vector2:
	return (_root.size - size - Vector2.ONE * MARGIN * 2.0).max(Vector2.ONE)


# --- Arranging --------------------------------------------------------------------

func start_arranging() -> void:
	arranging = true
	_arrange.visible = true
	_dragging = false
	_picked = ""
	_cycle_pick(1)


func _finish_arranging() -> void:
	arranging = false
	_arrange.visible = false
	arranging_finished.emit()


func _input(event: InputEvent) -> void:
	if not arranging:
		return
	if event.is_action_pressed("ui_cancel") or event.is_action_pressed("menu") or event.is_action_pressed("ui_accept"):
		_finish_arranging()
	elif event.is_action_pressed("tab_next"):
		_cycle_pick(1)
	elif event.is_action_pressed("tab_previous"):
		_cycle_pick(-1)
	elif event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT:
			_dragging = false
			if event.pressed:
				var hit := _piece_at(event.position)
				if hit != "":
					_picked = hit
					_dragging = true
					_drag_from = event.position - _pieces[hit].position
		elif event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			var over := _piece_at(event.position)
			if over != "":
				_picked = over
				_resize(0.05 if event.button_index == MOUSE_BUTTON_WHEEL_UP else -0.05)
	elif event is InputEventMouseMotion:
		if _dragging:
			_move_to(event.position - _drag_from, true)
	get_viewport().set_input_as_handled()


func _arrange_with_sticks(delta: float) -> void:
	if _picked == "":
		return
	var move := Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down")
	if move != Vector2.ZERO:
		_free_all()
		var at: Vector2 = Settings.read(_picked + "_at")
		Settings.put(_picked + "_at", (at + move * 420.0 * delta / _room(_pieces[_picked].size)).clamp(Vector2.ZERO, Vector2.ONE))
	var grow := Input.get_axis("map_zoom_out", "map_zoom_in")
	if absf(grow) > 0.0:
		_resize(grow * 0.7 * delta)


func _cycle_pick(step: int) -> void:
	var shown := PIECES.filter(_shown)
	if not shown.is_empty():
		_picked = shown[posmod(shown.find(_picked) + step, shown.size())] if _picked in shown else shown[0]


func _piece_at(point: Vector2) -> String:
	for piece: String in PIECES:
		var control: Control = _pieces[piece]
		if control.visible and control.get_rect().grow(6.0).has_point(point):
			return piece
	return ""


## Lets every piece stand on its own where it is now, so moving one out of a
## stack doesn't make the others jump.
func _free_all() -> void:
	for piece: String in PIECES:
		var control: Control = _pieces[piece]
		if control.visible and Settings.read(piece + "_place") != FREE:
			Settings.put(piece + "_at", ((control.position - Vector2.ONE * MARGIN) / _room(control.size)).clamp(Vector2.ZERO, Vector2.ONE))
			Settings.put(piece + "_place", FREE)


func _move_to(corner: Vector2, snap: bool) -> void:
	_free_all()
	var room := _room(_pieces[_picked].size)
	var at := ((corner - Vector2.ONE * MARGIN) / room).clamp(Vector2.ZERO, Vector2.ONE)
	if snap:
		for axis in 2:
			for line in [0.0, 0.5, 1.0]:
				if absf(at[axis] - line) * room[axis] < SNAP:
					at[axis] = line
	Settings.put(_picked + "_at", at)


func _resize(amount: float) -> void:
	Settings.put(_picked + "_size", clampf(Settings.read(_picked + "_size") + amount, MIN_SIZE, MAX_SIZE))


func _draw_arrange() -> void:
	var c := _arrange
	var font := ThemeDB.fallback_font
	var accent := Settings.accent()
	c.draw_rect(Rect2(Vector2.ZERO, c.size), Color(0, 0, 0, 0.25))
	for axis_x in [0.0, 0.5, 1.0]:
		var x := lerpf(MARGIN, c.size.x - MARGIN, axis_x)
		c.draw_dashed_line(Vector2(x, MARGIN), Vector2(x, c.size.y - MARGIN), Color(INK, 0.15), 1.0, 8.0)
	for axis_y in [0.0, 0.5, 1.0]:
		var y := lerpf(MARGIN, c.size.y - MARGIN, axis_y)
		c.draw_dashed_line(Vector2(MARGIN, y), Vector2(c.size.x - MARGIN, y), Color(INK, 0.15), 1.0, 8.0)
	for piece: String in PIECES:
		var control: Control = _pieces[piece]
		if not control.visible:
			continue
		var rect := control.get_rect().grow(6.0)
		var on := piece == _picked
		c.draw_rect(rect, accent if on else Color(INK, 0.4), false, 2.0 if on else 1.0)
		if on:
			var text := "%s   %d%%" % [PIECE_NAMES[piece], roundi(_scale(piece) * 100.0)]
			var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
			var x := clampf(rect.get_center().x - width * 0.5, 8.0, maxf(c.size.x - width - 8.0, 8.0))
			var y := rect.position.y - 10.0 if rect.position.y > 34.0 else rect.end.y + 22.0
			c.draw_string_outline(font, Vector2(x, y), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, 6, Color(0, 0, 0, 0.6))
			c.draw_string(font, Vector2(x, y), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, accent)
	var lines := ARRANGE_TEXT.split("\n")
	for i in lines.size():
		var width := font.get_string_size(lines[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x
		var at := Vector2((c.size.x - width) * 0.5, c.size.y * 0.38 + i * 30.0)
		c.draw_string_outline(font, at, lines[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 18, 8, Color(0, 0, 0, 0.6))
		c.draw_string(font, at, lines[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 18, INK if i == 0 else Color(INK, 0.75))


# --- Speedometer and info card -------------------------------------------------------

func _draw_card(c: Control, k: float) -> void:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(BACKGROUND, 0.88)
	style.set_corner_radius_all(roundi(10.0 * k))
	style.border_color = Color(INK, 0.25)
	style.set_border_width_all(1)
	c.draw_style_box(style, Rect2(Vector2.ZERO, c.size))


## Three LCD-style digits. Unused leading digits stay faintly lit, like a real
## dashboard display.
func _draw_speedo() -> void:
	var c: Control = _pieces["speedo"]
	var k := _scale("speedo")
	_draw_card(c, k)
	var accent := Settings.accent()
	var flat_speed := Vector2(_car.linear_velocity.x, _car.linear_velocity.z).length()
	var number := clampi(roundi(Settings.speed(flat_speed)), 0, 999)
	var digits := "%03d" % number
	var lit := str(number).length()
	var size := roundi(40.0 * k)
	var digit_width := _digits.get_string_size("8", HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var x := 16.0 * k
	var baseline := c.size.y * 0.5 + size * 0.36
	for i in 3:
		c.draw_string(_digits, Vector2(x, baseline), digits[i], HORIZONTAL_ALIGNMENT_LEFT, -1, size,
				accent if i >= 3 - lit else Color(accent, 0.13))
		x += digit_width + 2.0 * k
	c.draw_string(_digits, Vector2(x + 8.0 * k, baseline - 2.0 * k), Settings.speed_unit(), HORIZONTAL_ALIGNMENT_LEFT, -1, roundi(16.0 * k), Color(INK, 0.7))


func _info() -> Array:
	var rows := []
	var local := _car.global_position
	var world := local + _world.origin_offset
	if Settings.read("info_time"):
		rows.append(["Time", Settings.clock_text(_atmosphere.time_of_day)])
	if Settings.read("info_heading"):
		var heading := _heading_degrees()
		rows.append(["Heading", "%s  %.0f°" % [COMPASS[int(round(heading / 45.0)) % 8], heading]])
	if Settings.read("info_height"):
		rows.append(["Height", Settings.height_text(local.y)])
	if Settings.read("info_biome"):
		rows.append(["Biome", WorldGen.BIOME_NAMES[_world.gen.dominant_biome(_world.gen.biome_weights(world.x, world.z))]])
	if Settings.read("info_ground"):
		var found := _world.surface_at_local(local, _atmosphere.wetness())
		var depth := "  " + Settings.depth_text(found[2]) if found.size() > 2 else ""
		rows.append(["Ground", World.SURFACE_NAMES[found[0]] + depth])
	if Settings.read("info_driven"):
		rows.append(["Driven", Settings.distance_text(_car.distance_driven)])
	return rows


func _draw_info() -> void:
	var c: Control = _pieces["info"]
	var k := _scale("info")
	var font := ThemeDB.fallback_font
	_draw_card(c, k)
	var size := roundi(15.0 * k)
	for i in _info_rows.size():
		var y := (28.0 + 25.0 * i) * k
		c.draw_string(font, Vector2(14.0 * k, y), _info_rows[i][0], HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color(INK, 0.6))
		c.draw_string(font, Vector2(80.0 * k, y), _info_rows[i][1], HORIZONTAL_ALIGNMENT_RIGHT, c.size.x - 94.0 * k, size, INK)


func _heading_degrees() -> float:
	var nose := -_car.global_basis.z
	return fposmod(rad_to_deg(atan2(nose.x, -nose.z)), 360.0)


# --- Debug numbers ------------------------------------------------------------------

## Everything the Debug tab lists, as [label, value]. An empty label is a gap.
func debug_rows() -> Array:
	var local := _car.global_position
	var world := local + _world.origin_offset
	var gen := _world.gen
	var weights := gen.biome_weights(world.x, world.z)
	var climate := gen.climate(world.x, world.z)
	var ground := _world.terrain_height(world.x, world.z)
	var road := _world.road_distance_local(local)
	var chunk := _world.chunk_at(local)
	var heading := _heading_degrees()
	var fps := Engine.get_frames_per_second()
	var found := _world.surface_at_local(local, _atmosphere.wetness())
	var gap := ["", ""]

	var rows := [
		["fps", "%d   (%.1f ms)" % [fps, 1000.0 / maxf(fps, 1.0)]],
		["position", "x %.1f   y %.1f   z %.1f" % [world.x, world.y, world.z]],
		["scene", "x %.1f   z %.1f   (origin %+.0f, %+.0f)" % [local.x, local.z, _world.origin_offset.x, _world.origin_offset.z]],
		["chunk", "%d, %d   loaded %d   queued %d" % [chunk.x, chunk.y, _world.loaded_count(), _world.queued_count()]],
		["seed", "%d" % gen.world_seed],
		gap,
		["biome", WorldGen.BIOME_NAMES[gen.dominant_biome(weights)]],
		["blend", _blend_text(weights)],
		["climate", "temperature %+.2f   moisture %+.2f" % [climate.x, climate.y]],
		["ground", "height %s   slope %.0f°" % [Settings.height_text(ground), _slope_degrees(world, ground)]],
		["surface", World.SURFACE_NAMES[found[0]] + ("   %s deep" % Settings.depth_text(found[2]) if found.size() > 2 else "")],
		["wetness", "%d%%" % roundi(_atmosphere.wetness() * 100.0)],
		["road", "on the road" if road < RoadNetwork.HALF_WIDTH else (Settings.distance_text(road) + " away" if road < INF else "none nearby")],
		gap,
		["heading", "%s  %.0f°" % [COMPASS[int(round(heading / 45.0)) % 8], heading]],
		["speed", Settings.speed_text(absf(_car.forward_speed()))],
		["wheels", "%d of %d on the ground" % [_car.grounded_wheel_count(), _car.wheels.size()]],
		["driven", Settings.distance_text(_car.distance_driven)],
	]
	var deform := get_tree().get_first_node_in_group("terrain_deform") as TerrainDeform
	if deform:
		var sunk := 0.0
		for wheel in _car.wheels:
			sunk = maxf(sunk, wheel.sink)
		rows.append(["ruts", "tyres sunk %s   %d stretches" % [Settings.depth_text(sunk), deform.strip_count()]])
	var damage := get_tree().get_first_node_in_group("car_damage") as CarDamage
	if damage:
		var states := ["fine", "engine failing", "wrecked"]
		rows.append(["damage", "%s%s   engine %d%%" % [states[damage.state], " (exploded)" if damage.exploded else "", roundi(_car.power * 100.0)]])
		rows.append(["crashes", "%d of %d   last at %s" % [damage.crashes, CarDamage.CRASHES_TO_BREAK, Settings.speed_text(damage.last_crash_kmh / 3.6)]])
	rows.append(gap)
	rows.append(["time", Settings.clock_text(_atmosphere.time_of_day) + ("   (flowing)" if _atmosphere.flow else "")])
	rows.append(["sky", "clouds %d%%   %s" % [roundi(_atmosphere.cloud_coverage * 100.0), Atmosphere.WEATHER_NAMES[_atmosphere.weather].to_lower()]])
	return rows


func _blend_text(weights: PackedFloat32Array) -> String:
	var parts := PackedStringArray()
	for i in WorldGen.BIOME_COUNT:
		if weights[i] >= 0.01:
			parts.append("%s %d%%" % [WorldGen.BIOME_NAMES[i], roundi(weights[i] * 100.0)])
	return "  ·  ".join(parts)


func _slope_degrees(world: Vector3, ground: float) -> float:
	var dx := _world.terrain_height(world.x + 1.0, world.z) - ground
	var dz := _world.terrain_height(world.x, world.z + 1.0) - ground
	return rad_to_deg(atan(sqrt(dx * dx + dz * dz)))
