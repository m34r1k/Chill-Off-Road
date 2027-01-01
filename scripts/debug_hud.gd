extends CanvasLayer
## A controls hint that fades away, plus an F3 / Back debug panel with
## position, biome, climate, time and world-streaming numbers.
## There is deliberately no speedometer or score on screen while driving.

@export var car_path: NodePath
@export var world_path: NodePath
@export var atmosphere_path: NodePath

const CONTROLS_TEXT := """Drive  W / S   or   RT / LT
Steer  A / D   or   left stick
Look  mouse   or   right stick      Zoom  wheel   or   D-pad
Handbrake  Space / A      Reset car  R / Y
Map  M / Back      Time, clouds & weather  Esc / Start      Debug  F3 / L3"""

const COMPASS := ["N", "NE", "E", "SE", "S", "SW", "W", "NW"]
const WEATHER_NAMES := ["Clear", "Misty", "Rain"]

var _car: Car
var _world: World
var _atmosphere: Atmosphere
var _hint: Label
var _panel: PanelContainer
var _debug: Label


func _ready() -> void:
	_car = get_node(car_path)
	_world = get_node(world_path)
	_atmosphere = get_node(atmosphere_path)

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

	_panel = PanelContainer.new()
	var background := StyleBoxFlat.new()
	background.bg_color = Color(0.05, 0.06, 0.08, 0.72)
	background.set_corner_radius_all(10)
	background.set_content_margin_all(14)
	_panel.add_theme_stylebox_override("panel", background)
	_panel.position = Vector2(16.0, 16.0)
	_panel.visible = false
	add_child(_panel)

	var mono := SystemFont.new()
	mono.font_names = PackedStringArray(["Consolas", "Cascadia Mono", "Courier New", "monospace"])
	_debug = Label.new()
	_debug.add_theme_font_override("font", mono)
	_debug.add_theme_font_size_override("font_size", 15)
	_debug.add_theme_color_override("font_color", Color(0.92, 0.95, 0.9))
	_panel.add_child(_debug)


func _process(_delta: float) -> void:
	if Input.is_action_just_pressed("toggle_debug"):
		_panel.visible = not _panel.visible
	if _panel.visible:
		_debug.text = _debug_text()
		_panel.reset_size()


func _debug_text() -> String:
	var local := _car.global_position
	var world := local + _world.origin_offset
	var gen := _world.gen
	var weights := gen.biome_weights(world.x, world.z)
	var climate := gen.climate(world.x, world.z)
	var ground := _world.terrain_height(world.x, world.z)
	var slope := _slope_degrees(world, ground)
	var road := _world.road_distance_local(local)
	var chunk := _world.chunk_at(local)
	var nose := -_car.global_basis.z
	var heading := fposmod(rad_to_deg(atan2(nose.x, -nose.z)), 360.0)
	var fps := Engine.get_frames_per_second()

	var lines := PackedStringArray()
	lines.append("CHILL OFF-ROAD   debug   (F3 / L3 to hide)")
	lines.append("")
	lines.append("fps        %d   (%.1f ms)" % [fps, 1000.0 / maxf(fps, 1.0)])
	lines.append("position   x %.1f   y %.1f   z %.1f" % [world.x, world.y, world.z])
	lines.append("scene pos  x %.1f   z %.1f   (origin %+.0f, %+.0f)" % [local.x, local.z, _world.origin_offset.x, _world.origin_offset.z])
	lines.append("chunk      %d, %d   loaded %d   queued %d" % [chunk.x, chunk.y, _world.loaded_count(), _world.queued_count()])
	lines.append("")
	lines.append("biome      %s" % WorldGen.BIOME_NAMES[gen.dominant_biome(weights)])
	lines.append("blend      %s" % _blend_text(weights))
	lines.append("climate    temperature %+.2f   moisture %+.2f" % [climate.x, climate.y])
	lines.append("ground     height %.1f m   slope %.0f°" % [ground, slope])
	var found := _world.surface_at_local(local, _atmosphere.wetness())
	var surface: int = found[0]
	var depth := " %.0f cm deep" % (found[2] * 100.0) if found.size() > 2 else ""
	lines.append("surface    %s%s   (ground wetness %d%%)" % [World.SURFACE_NAMES[surface], depth, roundi(_atmosphere.wetness() * 100.0)])
	var deform := get_tree().get_first_node_in_group("terrain_deform") as TerrainDeform
	if deform:
		var sunk := 0.0
		for wheel in _car.wheels:
			sunk = maxf(sunk, wheel.sink)
		lines.append("ruts       tyres sunk %.0f cm   %d stretches of rut" % [sunk * 100.0, deform.strip_count()])
	lines.append("road       %s" %("on the road" if road < RoadNetwork.HALF_WIDTH else ("%.0f m away" % road if road < INF else "none within 60 m")))
	lines.append("")
	lines.append("heading    %s  %.0f°" % [COMPASS[int(round(heading / 45.0)) % 8], heading])
	lines.append("speed      %.0f km/h   wheels on ground %d / %d" % [absf(_car.forward_speed()) * 3.6, _car.grounded_wheel_count(), _car.wheels.size()])
	lines.append("driven     %.2f km" % (_car.distance_driven / 1000.0))
	var damage := get_tree().get_first_node_in_group("car_damage") as CarDamage
	if damage:
		var states := ["fine", "engine failing", "wrecked"]
		lines.append("damage     crashes %d / %d   engine %d%%   %s%s   last crash %.0f km/h" % [damage.crashes, CarDamage.CRASHES_TO_BREAK,
				roundi(_car.power * 100.0), states[damage.state], " (exploded)" if damage.exploded else "", damage.last_crash_kmh])
	lines.append("")
	lines.append("time       %s%s" % [_clock(_atmosphere.time_of_day), "   (flowing)" if _atmosphere.flow else ""])
	lines.append("sky        clouds %d%%   weather %s" % [roundi(_atmosphere.cloud_coverage * 100.0), WEATHER_NAMES[_atmosphere.weather]])
	lines.append("seed       %d" % gen.world_seed)
	return "\n".join(lines)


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


func _clock(hour: float) -> String:
	return "%02d:%02d" % [int(hour), int(fmod(hour, 1.0) * 60.0)]
