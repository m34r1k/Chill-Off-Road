class_name Hud
extends CanvasLayer
## What's on screen while driving: one dial with the map, speed and engine speed,
## and an optional info card. The player picks which are shown, how big they are and
## where they sit, either in the Esc menu or by dragging them (arranging mode).
## Also short notices, and the numbers for the Debug tab.

signal arranging_finished

@export var car_path: NodePath
@export var world_path: NodePath
@export var atmosphere_path: NodePath
@export var map_path: NodePath

const ARRANGE_TEXT := """Drag to move      Wheel to resize      Esc when you're done
Controller:  left stick moves      LB / RB picks      LT / RT resizes      B when you're done"""

## Where a piece can sit. Pieces in the same place stack up instead of overlapping.
const PLACES := ["Top left", "Top", "Top right", "Left", "Right", "Bottom left", "Bottom", "Bottom right", "Free"]
const PLACE_AT := [Vector2(0, 0), Vector2(0.5, 0), Vector2(1, 0), Vector2(0, 0.5), Vector2(1, 0.5), Vector2(0, 1), Vector2(0.5, 1), Vector2(1, 1)]
const FREE := 8
const PIECES := ["info", "minimap"]   ## From top to bottom when stacked.
const PIECE_NAMES := {"info": "Info card", "minimap": "Dial"}
const MIN_SIZE := 0.6
const MAX_SIZE := 1.8
const MARGIN := 28.0
const GAP := 10.0
const SNAP := 18.0                     ## Dragged pieces click to edges and centre lines this close (px).

## The ticks: how many of each, and the part of the circle they cover.
const TICKS := 26
const TICKS_FROM := -PI + 0.3
const TICKS_TO := -0.3
const RED_TICKS := 4                   ## The last of the engine's ticks: past its redline.
const RING := 30.0                     ## How wide the ring round the map is. The engine's ticks end at its edge (px).
const DIAL_ROOM := 34.0                ## What the ring and the number on it need round the map (px).
## The signs on the ring: where the first one on each side sits (below level),
## how far apart they are (radians), and how big a lit one is (px).
const SIGNS_FROM := -0.02
const SIGNS_APART := 0.255
const SIGN_SIZE := 13.5
const HOT := Color(0.95, 0.36, 0.28)

const COMPASS := ["N", "NE", "E", "SE", "S", "SW", "W", "NW"]
const INK := MapView.INK
const BACKGROUND := MapView.BACKGROUND

var arranging := false

var _car: Car
var _world: World
var _atmosphere: Atmosphere
var _map: MapView
var _winch: Winch
var _marks: Control          # What the winch can hook on to, while the player is choosing.
var _root: Control
var _pieces := {}            # name -> Control
var _minimap: Minimap
var _dial: Control           # Drawn over the map.
var _full_speed := 40.0      # Where the speed ticks end (m/s).
var _debug_panel: PanelContainer
var _debug: Label
var _notice: PanelContainer  # A few words about something that just happened.
var _notice_text: Label
var _notice_fade: Tween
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
	_pieces["minimap"] = _blank(_root)
	_minimap = Minimap.new(_map, _world, _car)
	_minimap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pieces["minimap"].add_child(_minimap)
	_dial = _blank(_pieces["minimap"])
	_dial.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_dial.draw.connect(_draw_dial)
	_pieces["info"] = _blank(_root)
	_pieces["info"].draw.connect(_draw_info)

	_build_debug()
	_build_notice()
	add_to_group("settings")
	add_to_group("hud")
	_car.diff_switched.connect(_on_diff_switched)
	_car.low_switched.connect(_on_low_switched)
	_car.engine_switched.connect(_on_engine_switched)
	_car.drivetrain.started.connect(_on_engine_started)
	_winch = _car.get_node("Winch")
	_marks = _blank(self)
	_marks.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_marks.draw.connect(_draw_marks)
	_arrange = _blank(self)
	_arrange.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_arrange.visible = false
	_arrange.draw.connect(_draw_arrange)


func _blank(parent: Node) -> Control:
	var control := Control.new()
	control.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(control)
	return control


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


func _build_notice() -> void:
	_notice = PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(BACKGROUND, 0.82)
	style.set_corner_radius_all(10)
	style.content_margin_left = 18.0
	style.content_margin_right = 18.0
	style.content_margin_top = 9.0
	style.content_margin_bottom = 10.0
	_notice.add_theme_stylebox_override("panel", style)
	_notice.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_notice.modulate.a = 0.0
	add_child(_notice)
	_notice_text = Label.new()
	_notice_text.add_theme_font_size_override("font_size", 17)
	_notice_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_notice.add_child(_notice_text)


## Shows a few short lines at the top for a moment.
func tell(lines: PackedStringArray, color: Color) -> void:
	hush()
	_notice_text.text = "\n".join(lines)
	_notice_text.add_theme_color_override("font_color", color)
	_notice.modulate.a = 1.0
	_notice_fade = create_tween().set_pause_mode(Tween.TWEEN_PAUSE_STOP)
	_notice_fade.tween_interval(1.6 + 1.5 * lines.size())
	_notice_fade.tween_property(_notice, "modulate:a", 0.0, 0.8)


func hush() -> void:
	if _notice_fade:
		_notice_fade.kill()
	_notice.modulate.a = 0.0


func _on_low_switched(worked: bool) -> void:
	if not worked:
		tell(["Nearly stop to change the range."], INK)
	elif _car.drivetrain.low:
		tell(["Low range on"], Settings.accent())
	else:
		tell(["Low range off"], INK)


func _on_engine_switched() -> void:
	if not _car.drivetrain.running and _car.drivetrain.cranking <= 0.0:
		tell(["Engine off"], INK)


func _on_engine_started(worked: bool) -> void:
	if not worked and _car.drivetrain.flooded:
		tell(["It won't start with its air intake under water. R / Y takes you back to the shore."], Settings.accent())
	elif not worked:
		tell(["The engine won't start. R / Y repairs the car."], Settings.accent())


func _on_diff_switched(axle: int, worked: bool) -> void:
	var which := "front" if axle == 0 else "rear"
	if not worked:
		tell(["There's no %s locker. Fit one under Tuning, Gearbox." % which], INK)
	elif _car.drivetrain.diff_locked[axle]:
		tell(["%s differential locked" % which.capitalize()], Settings.accent())
	else:
		tell(["%s differential open" % which.capitalize()], INK)


func _process(delta: float) -> void:
	var driving := not get_tree().paused
	_notice.visible = driving and not _map.is_open()
	if _notice.modulate.a > 0.0:
		_notice.size = _notice.get_combined_minimum_size()
		_notice.position = Vector2(roundf((_root.size.x - _notice.size.x) * 0.5), 28.0)
	_root.visible = not _map.is_open()
	_root.modulate.a = 1.0 if arranging else float(Settings.read("hud_opacity"))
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
	_minimap.visible = Settings.read("minimap_on")
	if _minimap.visible:
		_minimap.refresh()
	_marks.queue_redraw()
	_dial.queue_redraw()
	_pieces["info"].queue_redraw()


# --- Layout -----------------------------------------------------------------------

func _shown(piece: String) -> bool:
	if piece == "minimap":
		return Settings.read("minimap_on") or Settings.read("speedo_on") or Settings.read("speedo_number")
	return Settings.read(piece + "_on") and not _info_rows.is_empty()


func _scale(piece: String) -> float:
	return clampf(Settings.read(piece + "_size"), MIN_SIZE, MAX_SIZE)


func _size_of(piece: String) -> Vector2:
	var k := _scale(piece)
	match piece:
		"minimap":
			return Vector2.ONE * roundf((Minimap.BASE_SIZE + DIAL_ROOM * 2.0) * k)
	return (Vector2(210.0, 20.0 + 25.0 * _info_rows.size()) * k).round()


func _layout() -> void:
	var stacks := {}
	for piece: String in PIECES:
		var control: Control = _pieces[piece]
		control.visible = _shown(piece)
		if not control.visible:
			continue
		control.size = _size_of(piece)
		if piece == "minimap":
			_minimap.position = Vector2.ONE * roundf(DIAL_ROOM * _scale(piece))
			_minimap.size = control.size - _minimap.position * 2.0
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


# --- Dial and info card -------------------------------------------------------

func _draw_card(c: Control, k: float) -> void:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(BACKGROUND, 0.88)
	style.set_corner_radius_all(roundi(10.0 * k))
	style.border_color = Color(INK, 0.25)
	style.set_border_width_all(1)
	c.draw_style_box(style, Rect2(Vector2.ZERO, c.size))


## One circle for everything: the map in the middle, and a ring round it. Ticks
## on the ring's edge show how fast the engine turns, ticks inside the map's rim
## how fast the car goes. They light up from left to right. The engine's end in a
## red section that starts exactly at its redline, and can always be seen. Below
## them the ring carries the signs.
func _draw_dial() -> void:
	var c := _dial
	var k := _scale("minimap")
	var middle := c.size * 0.5
	var radius := Minimap.BASE_SIZE * 0.5 * k
	var accent := Settings.accent()
	var drive := _car.drivetrain
	var map: bool = Settings.read("minimap_on")
	if not map:
		c.draw_circle(middle, radius, Color(BACKGROUND, 0.72), true, -1.0, true)
		c.draw_arc(middle, radius - 4.0 * k, 0.0, TAU, 96, Color(INK, 0.35), 1.5 * k, true)
	var edge := radius + RING * k
	c.draw_arc(middle, radius + RING * 0.5 * k, 0.0, TAU, 128, Color(BACKGROUND, 0.84), RING * k, true)
	c.draw_arc(middle, edge, 0.0, TAU, 128, Color(INK, 0.35), 1.5 * k, true)
	if Settings.read("speedo_on"):
		# Something dark behind the inner ticks, so they show on snow as well.
		if map:
			c.draw_arc(middle, radius - 12.0 * k, TICKS_FROM - 0.05, TICKS_TO + 0.05, 64, Color(BACKGROUND, 0.6), 17.0 * k, true)
		var speed := clampf(_car_speed() / maxf(_full_speed, 1.0), 0.0, 1.0)
		var turned := clampf(drive.rpm / drive.redline * (TICKS - RED_TICKS) / TICKS, 0.0, 1.0)
		for i in TICKS:
			var t := float(i) / (TICKS - 1)
			var out := Vector2.from_angle(lerpf(TICKS_FROM, TICKS_TO, t))
			var rpm_lit := clampf(turned * TICKS - i, 0.0, 1.0)
			var red := i >= TICKS - RED_TICKS
			_tick(c, middle + out * (edge - 15.0 * k), middle + out * edge, HOT if red else INK, rpm_lit, k, 0.65 if red else 0.25)
			_tick(c, middle + out * (radius - 17.0 * k), middle + out * (radius - 7.0 * k), accent, clampf(speed * TICKS - i, 0.0, 1.0), k)
		# The red section's outer edge.
		var step := (TICKS_TO - TICKS_FROM) / (TICKS - 1)
		var red_from := TICKS_TO - step * (RED_TICKS - 0.6)
		c.draw_arc(middle, edge, red_from, TICKS_TO + step * 0.2, 16, HOT, 2.6 * k, true)
	_draw_signs(c, middle, radius + RING * 0.5 * k, k)
	if Settings.read("speedo_number"):
		_draw_number(c, middle + Vector2(0.0, radius + RING * 0.5 * k if map else 0.0), k)


## Dim until it's its turn, then bright.
func _tick(c: Control, from: Vector2, to: Vector2, color: Color, lit: float, k: float, dim := 0.25) -> void:
	c.draw_line(from, to, Color(color, lerpf(dim, 1.0, lit)), lerpf(2.2, 3.0, lit) * k, true)


## Gear, speed and unit on a small plate. Unused leading digits stay faintly
## lit, like a real dashboard display.
func _draw_number(c: Control, at: Vector2, k: float) -> void:
	var accent := Settings.accent()
	var plate := Rect2(at - Vector2(66.0, 17.0) * k, Vector2(132.0, 34.0) * k)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(BACKGROUND, 0.92)
	style.set_corner_radius_all(roundi(17.0 * k))
	style.border_color = Color(INK, 0.3)
	style.set_border_width_all(1)
	c.draw_style_box(style, plate)
	var number := clampi(roundi(Settings.speed(_car_speed())), 0, 999)
	var digits := "%03d" % number
	var lit := str(number).length()
	var size := roundi(26.0 * k)
	var wide := _digits.get_string_size("8", HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var base := at.y + size * 0.35
	c.draw_string(_digits, Vector2(plate.position.x + 9.0 * k, at.y + 5.0 * k), _gear_text(), HORIZONTAL_ALIGNMENT_CENTER, 28.0 * k, roundi(15.0 * k), Color(INK, 0.85))
	var x := at.x - wide * 1.5
	for i in 3:
		c.draw_string(_digits, Vector2(x, base), digits[i], HORIZONTAL_ALIGNMENT_LEFT, -1, size, accent if i >= 3 - lit else Color(accent, 0.13))
		x += wide
	c.draw_string(_digits, Vector2(x + 3.0 * k, at.y + 4.5 * k), Settings.speed_unit(), HORIZONTAL_ALIGNMENT_LEFT, -1, roundi(12.0 * k), Color(INK, 0.65))


## The signs on the ring, each in a place of its own. Faint while there's nothing
## to say, a bright badge when there is. On the left what the player switches, on
## the right what's wrong with the car.
func _draw_signs(c: Control, middle: Vector2, along: float, k: float) -> void:
	var drive := _car.drivetrain
	var accent := Settings.accent()
	var signs := [[0, -1, "low", accent if drive.low else Color.TRANSPARENT]]
	for axle in 2:
		# Only what's fitted can be switched.
		if drive.diffs[axle] == Drivetrain.LOCKER:
			signs.append([1 + axle, -1, "front" if axle == 0 else "rear", accent if drive.diff_locked[axle] else Color.TRANSPARENT])
	if Winch.is_fitted():
		signs.append([3, -1, "winch", accent if _winch.is_hooked() else Color.TRANSPARENT])
	var damage := get_tree().get_first_node_in_group("car_damage") as CarDamage
	if damage and not Settings.chill():
		var bent := 0.0
		for wheel in _car.wheels:
			bent = maxf(bent, 1.0 if wheel.is_flat() else wheel.bent())
		signs.append([0, 1, "heat", _warning(damage.heat > 0.5, drive.limp)])
		signs.append([1, 1, "engine", _warning(damage.engine < 0.85, damage.engine < 0.35)])
		signs.append([2, 1, "gears", _warning(damage.gearbox < 0.85, damage.gearbox < 0.35)])
		signs.append([3, 1, "wheels", _warning(bent > 0.12, bent > 0.5)])
	for sign: Array in signs:
		var angle: float = SIGNS_FROM + SIGNS_APART * sign[0]
		var at := middle + Vector2(cos(angle) * sign[1], sin(angle)) * along
		var on: bool = sign[3].a > 0.0
		if on:
			c.draw_circle(at, SIGN_SIZE * k, sign[3], true, -1.0, true)
		_draw_sign(c, sign[2], at, k, BACKGROUND if on else Color(INK, 0.3), sign[3] if on else BACKGROUND)


## A ring on everything the winch's hook can reach, and the one it would take.
func _draw_marks() -> void:
	var camera := get_viewport().get_camera_3d()
	if not _winch.aiming or camera == null:
		return
	var font := ThemeDB.fallback_font
	var accent := Settings.accent()
	for anchor in _winch.anchors:
		if not is_instance_valid(anchor.chunk):
			continue
		var place := _winch.place_of(anchor)
		if camera.is_position_behind(place):
			continue
		var at := camera.unproject_position(place)
		var on: bool = anchor == _winch.picked
		_marks.draw_circle(at, 9.0 if on else 6.0, Color(BACKGROUND, 0.55), true, -1.0, true)
		_marks.draw_arc(at, 9.0 if on else 6.0, 0.0, TAU, 24, accent if on else Color(INK, 0.7), 2.4 if on else 1.5, true)
		if on:
			_marks.draw_circle(at, 4.0, accent, true, -1.0, true)
			var text := "%s   %s" % [String(anchor.name).capitalize(), Settings.distance_text(place.distance_to(_car.to_global(Winch.MOUTH)))]
			var wide := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
			var corner := at + Vector2(-wide * 0.5, -20.0)
			_marks.draw_string_outline(font, corner, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, 6, Color(BACKGROUND, 0.8))
			_marks.draw_string(font, corner, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, accent)


func _warning(wrong: bool, badly: bool) -> Color:
	return Color.TRANSPARENT if not wrong else (HOT if badly else Color(0.97, 0.72, 0.3))


## One sign, drawn in `ink` on a ground of `behind`.
func _draw_sign(c: Control, sign: String, at: Vector2, k: float, ink: Color, behind: Color) -> void:
	c.draw_set_transform(at, 0.0, Vector2.ONE * k)
	match sign:
		"low":
			_sign_text(c, "LOW", at, 13, ink, k)
		"front", "rear":
			# An axle with its two wheels.
			for side in [-1.0, 1.0]:
				c.draw_rect(Rect2(side * 8.5 - 1.75, -5.5, 3.5, 11.0), ink)
				c.draw_line(Vector2(side * 4.6, 0.0), Vector2(side * 8.0, 0.0), ink, 1.8, true)
			_sign_text(c, "F" if sign == "front" else "R", at, 14, ink, k)
		"winch":
			# A hook.
			c.draw_line(Vector2(0.5, -8.5), Vector2(0.5, -3.5), ink, 2.2, true)
			c.draw_arc(Vector2(0.0, 1.6), 5.0, -PI * 0.45, PI * 0.95, 16, ink, 2.6, true)
			c.draw_line(Vector2(-3.4, -5.6), Vector2(4.4, -5.6), ink, 1.8, true)
		"heat":
			# A thermometer in water.
			c.draw_line(Vector2(0.0, -7.5), Vector2(0.0, 2.0), ink, 3.0, true)
			c.draw_circle(Vector2(0.0, 2.5), 3.4, ink, true, -1.0, true)
			for y in [-5.8, -2.6]:
				c.draw_line(Vector2(1.5, y), Vector2(5.0, y), ink, 1.5, true)
			for side in [-1.0, 1.0]:
				c.draw_polyline(PackedVector2Array([Vector2(side * 5.0, 3.4), Vector2(side * 7.0, 4.6), Vector2(side * 9.0, 3.4)]), ink, 1.5, true)
			c.draw_polyline(PackedVector2Array([Vector2(-6.0, 8.2), Vector2(-3.0, 7.2), Vector2(0.0, 8.2), Vector2(3.0, 7.2), Vector2(6.0, 8.2)]), ink, 1.5, true)
		"engine":
			c.draw_colored_polygon(PackedVector2Array([Vector2(-5.5, -3.5), Vector2(3.0, -3.5), Vector2(5.5, -1.0), Vector2(5.5, 5.5), Vector2(-2.0, 5.5), Vector2(-5.5, 2.5)]), ink)
			c.draw_rect(Rect2(-3.5, -6.8, 6.0, 1.8), ink)
			c.draw_rect(Rect2(-1.4, -5.5, 1.8, 2.5), ink)
			c.draw_rect(Rect2(-9.0, -2.5, 1.8, 6.0), ink)
			c.draw_rect(Rect2(-7.5, -0.4, 2.5, 1.8), ink)
			c.draw_rect(Rect2(6.8, -1.5, 2.0, 7.0), ink)
			c.draw_rect(Rect2(5.0, 1.0, 2.5, 1.8), ink)
		"gears":
			for i in 8:
				var out := Vector2.from_angle(TAU * i / 8.0)
				c.draw_line(out * 5.0, out * 8.8, ink, 3.2, true)
			c.draw_circle(Vector2.ZERO, 6.4, ink, true, -1.0, true)
			c.draw_circle(Vector2.ZERO, 2.8, Color(behind, 1.0), true, -1.0, true)
		"wheels":
			# A tire from the front, out of true.
			c.draw_set_transform(at, 0.3, Vector2.ONE * k)
			c.draw_rect(Rect2(-4.2, -8.0, 8.4, 16.0), ink)
			for y in [-4.8, -1.6, 1.6, 4.8]:
				c.draw_polyline(PackedVector2Array([Vector2(-4.2, y - 1.2), Vector2(0.0, y + 0.8), Vector2(4.2, y - 1.2)]), Color(behind, 1.0), 1.1, true)
	c.draw_set_transform(Vector2.ZERO)


## Letters in the middle of a sign, rendered at the size they end up so they're sharp.
func _sign_text(c: Control, text: String, at: Vector2, size: int, ink: Color, k: float) -> void:
	var fine := roundi(size * k)
	var wide := _digits.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fine).x
	c.draw_set_transform(Vector2.ZERO)
	c.draw_string(_digits, at + Vector2(-wide * 0.5, fine * 0.33), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fine, ink)


func _car_speed() -> float:
	return Vector2(_car.linear_velocity.x, _car.linear_velocity.z).length()


## The speed ticks run up to what this engine and gearbox can reach.
func apply_settings() -> void:
	_full_speed = _car.drivetrain.performance(_car, 1.0)[0]


func _gear_text() -> String:
	var drive := _car.drivetrain
	if not drive.running:
		return "OFF"
	if drive.gear < 0:
		return "R"
	return ("D%d" if drive.automatic else "%d") % drive.gear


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
	var drive := _car.drivetrain
	var low := "  low range" if drive.low else ""
	rows.append(["drivetrain", "%s   %.0f rpm   gear %s%s%s" % [drive.engine.name, drive.rpm, _gear_text(), low, "   slipping" if not drive.locked else ""]])
	var damage := get_tree().get_first_node_in_group("car_damage") as CarDamage
	if damage:
		var states := ["running", "failing", "wrecked"]
		rows.append(["engine", "%d%%   %s%s" % [roundi(damage.engine * 100.0), states[damage.state], " (exploded)" if damage.exploded else ""]])
		rows.append(["gearbox", "%d%%%s" % [roundi(damage.gearbox * 100.0), "   broken" if _car.drivetrain.broken else ""]])
		rows.append(["heat", "%d%%   leak %d%%%s" % [roundi(damage.heat * 100.0), roundi(damage.leak * 100.0), "   overheated" if drive.limp else ""]])
		rows.append(["bent", "FL %d%%   FR %d%%   RL %d%%   RR %d%%" % _car.wheels.map(func(wheel: Wheel) -> int: return roundi(wheel.bent() * 100.0))])
		if not damage.hits.is_empty():
			var hit: Dictionary = damage.hits.back()
			rows.append(["last crash", "%s %s at %s   cost %.1f%%" % [hit.what, hit.where, Settings.speed_text(hit.kmh / 3.6), hit.cost * 100.0]])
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
