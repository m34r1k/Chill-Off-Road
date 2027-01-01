class_name Settings
## Everything the player can choose in the Esc menu apart from the sky (which
## Atmosphere keeps), remembered between sessions. Also turns speeds, distances
## and times into text in the player's units.
##
## Most things simply read a setting when they need it. Nodes that have to act
## on a change join the "settings" group and get apply_settings() called.

const SPEED_UNITS := ["km/h", "mph", "m/s"]
const SPEED_SCALE := [3.6, 2.236936, 1.0]   ## From metres per second.
const DISTANCE_UNITS := ["Metric", "Imperial"]
const CLOCKS := ["24-hour", "12-hour"]
const FRAME_LIMITS := [0, 30, 60, 120, 144]
const UI_SCALES := [0.75, 0.9, 1.0, 1.1, 1.25, 1.5, 1.75, 2.0]
const ACCENTS := [Color(0.98, 0.78, 0.52), Color(0.62, 0.9, 0.7), Color(0.6, 0.82, 0.98), Color(0.97, 0.66, 0.66), Color(0.95, 0.95, 0.92)]
const ACCENT_NAMES := ["Amber", "Mint", "Sky", "Rose", "White"]

const METERS_PER_FOOT := 0.3048
const METERS_PER_MILE := 1609.344

## Every setting, by menu tab, with its default.
const DEFAULTS := {
	"general": {
		"speed_unit": 0, "distance_unit": 0, "clock": 0,
		"fov": 65.0, "camera_shake": 1.0,
		"fullscreen": false, "vsync": true, "frame_limit": 0,
	},
	"interface": {
		"ui_scale": 2, "hud_opacity": 1.0, "accent": 0, "controls_hint": true,
		# Each HUD piece: shown, size, place (an index into Hud.PLACES) and, when
		# the place is free, where it sits (0..1 across and down the screen).
		"minimap_on": true, "minimap_size": 1.0, "minimap_place": 7, "minimap_at": Vector2(1.0, 1.0),
		"minimap_zoom": 1, "minimap_turns": true,
		"speedo_on": true, "speedo_size": 1.0, "speedo_place": 7, "speedo_at": Vector2(1.0, 1.0),
		"info_on": false, "info_size": 1.0, "info_place": 2, "info_at": Vector2(1.0, 0.0),
		"info_time": true, "info_heading": true, "info_height": true,
		"info_biome": true, "info_ground": false, "info_driven": false,
	},
	"controls": {
		"mouse_speed": 1.0, "stick_speed": 1.0, "invert_look": false, "recenter": true,
	},
	"debug": {
		"debug_overlay": false,
	},
}

static var path := "user://settings.cfg"
static var _values := {}


static func read(key: String) -> Variant:
	if _values.is_empty():
		_load()
	return _values[key]


static func put(key: String, value: Variant) -> void:
	if read(key) == value:
		return
	_values[key] = value
	_notify()


static func reset(tab: String) -> void:
	read("fov") # make sure everything is loaded
	_values.merge(DEFAULTS[tab], true)
	_notify()


static func save() -> void:
	var config := ConfigFile.new()
	for tab in DEFAULTS:
		for key in DEFAULTS[tab]:
			config.set_value(tab, key, read(key))
	config.save(path)


static func _load() -> void:
	var config := ConfigFile.new()
	config.load(path) # a missing file just leaves the defaults
	for tab in DEFAULTS:
		for key in DEFAULTS[tab]:
			var fallback: Variant = DEFAULTS[tab][key]
			var value: Variant = config.get_value(tab, key, fallback)
			_values[key] = value if typeof(value) == typeof(fallback) else fallback


static func _notify() -> void:
	(Engine.get_main_loop() as SceneTree).call_group("settings", "apply_settings")


static func accent() -> Color:
	return _pick(ACCENTS, "accent")


## Sets the window up: full screen, vsync, frame limit and interface size.
static func apply_window(window: Window) -> void:
	# Never so big that the menu stops fitting in the window.
	var fits := maxf(minf(window.size.x / 660.0, window.size.y / 400.0), 0.5)
	var scale := minf(_pick(UI_SCALES, "ui_scale"), fits)
	if not is_equal_approx(window.content_scale_factor, scale):
		window.content_scale_factor = scale
	Engine.max_fps = _pick(FRAME_LIMITS, "frame_limit")
	if DisplayServer.get_name() == "headless":
		return
	var full: bool = read("fullscreen")
	if full != (window.mode == Window.MODE_FULLSCREEN):
		window.mode = Window.MODE_FULLSCREEN if full else Window.MODE_WINDOWED
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if read("vsync") else DisplayServer.VSYNC_DISABLED)


# --- Units ------------------------------------------------------------------------

static func imperial() -> bool:
	return read("distance_unit") == 1


static func speed_unit() -> String:
	return _pick(SPEED_UNITS, "speed_unit")


## A speed in m/s as a number in the player's unit.
static func speed(mps: float) -> float:
	return mps * _pick(SPEED_SCALE, "speed_unit")


static func speed_text(mps: float) -> String:
	return "%.0f %s" % [speed(mps), speed_unit()]


## How far away something is, or how far you've come.
static func distance_text(meters: float) -> String:
	if imperial():
		var feet := meters / METERS_PER_FOOT
		return "%.0f ft" % feet if feet < 1000.0 else "%.1f mi" % (meters / METERS_PER_MILE)
	return "%.0f m" % meters if meters < 1000.0 else "%.1f km" % (meters / 1000.0)


static func height_text(meters: float) -> String:
	return "%.0f ft" % (meters / METERS_PER_FOOT) if imperial() else "%.0f m" % meters


## Small depths: ruts, mud and snow.
static func depth_text(meters: float) -> String:
	return "%.0f in" % (meters / METERS_PER_FOOT * 12.0) if imperial() else "%.0f cm" % (meters * 100.0)


static func clock_text(hour: float) -> String:
	var minutes := posmod(int(hour * 60.0 + 0.001), 1440)
	var h := minutes / 60
	if read("clock") == 0:
		return "%02d:%02d" % [h, minutes % 60]
	return "%d:%02d %s" % [posmod(h - 1, 12) + 1, minutes % 60, "am" if h < 12 else "pm"]


static func _pick(options: Array, key: String) -> Variant:
	return options[clampi(read(key), 0, options.size() - 1)]
