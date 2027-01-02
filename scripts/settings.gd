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
const MODES := ["Chill", "Real"]              ## Chill: nothing ever breaks.
const CLOCKS := ["24-hour", "12-hour"]
const FRAME_LIMITS := [0, 30, 60, 120, 144]
const UI_SCALES := [0.75, 0.9, 1.0, 1.1, 1.25, 1.5, 1.75, 2.0]
const ACCENTS := [Color(0.98, 0.78, 0.52), Color(0.62, 0.9, 0.7), Color(0.6, 0.82, 0.98), Color(0.97, 0.66, 0.66), Color(0.95, 0.95, 0.92)]
const ACCENT_NAMES := ["Amber", "Mint", "Sky", "Rose", "White"]

const METERS_PER_FOOT := 0.3048
const METERS_PER_MILE := 1609.344

## Every setting, by menu tab, with its default.
const DEFAULTS := {
	"game": {"mode": 0}, # on the General tab, but resetting that leaves it alone
	"general": {
		"speed_unit": 0, "distance_unit": 0, "clock": 0,
		"fov": 65.0, "camera_shake": 1.0, "dirt": true, "volume": 0.8, "engine_volume": 1.0,
		"fullscreen": false, "vsync": true, "frame_limit": 0,
	},
	"interface": {
		"ui_scale": 2, "hud_opacity": 1.0, "accent": 0,
		# Each HUD piece: shown, size, place (an index into Hud.PLACES) and, when
		# the place is free, where it sits (0..1 across and down the screen).
		"minimap_on": true, "minimap_size": 1.0, "minimap_place": 7, "minimap_at": Vector2(1.0, 1.0),
		"minimap_zoom": 1, "minimap_turns": true,
		# Ticks for speed and engine speed round the same circle, and the numbers on it.
		"speedo_on": true, "speedo_number": true,
		"info_on": false, "info_size": 1.0, "info_place": 2, "info_at": Vector2(1.0, 0.0),
		"info_time": true, "info_heading": true, "info_height": true,
		"info_biome": true, "info_ground": false, "info_driven": false,
	},
	"garage": {"car": "marmot"}, # which of Garage.cars is being driven
	# The car itself. Lists of names and colours are in CarStyle. Each car has its own.
	"tuning": {
		"tire_pressure": 28.0,   # psi
		"tire": 0, "tire_marks": 0, "rim": 0, "rim_color": 0,
		"paint": 0, "finish": 0, "roof_color": 0, "decal": 0, "decal_color": 0, "tint": 0,
		"ride_height": 0.0,      # m above standard
		"roof": 1, "front": 0, "lamp_color": 0,
		# What's under the hood and the floor. Lists are in Drivetrain and CarStyle.
		"engine": 2, "intake": false, "exhaust": 0, "boost": 0, "engine_tune": 0, "flywheel": false,
		"gearbox": 1, "gearing": 1.0, "low_range": 0, "shift_style": 1, "diff_front": 0, "diff_rear": 0, "skid_plates": 0,
		"spare_wheel": true, "snorkel": false, "ladder": false, "mud_flaps": false,
		# The cabin. Lists are in CarInterior.
		"cabin_wheel": 0, "cabin_seats": 0, "seat_color": 0, "cabin_trim": 0, "shift_knob": 0,
		"dial_light": 0, "cabin_glow": 1, "dash_item": 0, "charm": 0, "radio": false, "cup": false, "cargo": false,
	},
	"controls": {
		"mouse_speed": 1.0, "stick_speed": 1.0, "invert_look": false, "recenter": true,
		"steering": 0,             # Steering.SIMPLE or FULL
	},
	"debug": {
		"debug_overlay": false,
	},
}

static var path := "user://settings.cfg"
static var _values := {}
static var _parked := {}     # Car -> tuning, for the cars that aren't being driven.
static var _saved := {}      # Car -> setups the player has saved, as [{"name", "values"}].


static func read(key: String) -> Variant:
	if _values.is_empty():
		_load()
	return _values[key]


static func put(key: String, value: Variant) -> void:
	if read(key) == value:
		return
	_values[key] = value
	_notify()


## Several at once, so everything only has to adapt once.
static func put_all(values: Dictionary) -> void:
	read("fov") # make sure everything is loaded
	_values.merge(values, true)
	_notify()


static func reset(tab: String) -> void:
	put_all(Garage.stock(Garage.current()) if tab == "tuning" else DEFAULTS[tab])


## The player's own setups for a car. Changing the list changes what's saved.
static func saved_setups(car: String) -> Array:
	read("fov")
	if not _saved.has(car):
		_saved[car] = []
	return _saved[car]


## Parks this car with its tuning, and takes the other one's (or `stock`, the first time).
static func switch_car(car: String, stock: Dictionary) -> void:
	var tuning := {}
	for key in DEFAULTS["tuning"]:
		tuning[key] = read(key)
	_parked[_values["car"]] = tuning
	var next := stock.duplicate()
	next.merge(_parked.get(car, {}), true)
	_parked.erase(car)
	next["car"] = car
	put_all(next)


static func save() -> void:
	var config := ConfigFile.new()
	for tab in DEFAULTS:
		for key in DEFAULTS[tab]:
			config.set_value(tab, key, read(key))
	config.set_value("garage", "parked", _parked)
	config.set_value("garage", "saved", _saved)
	config.save(path)


static func _load() -> void:
	var config := ConfigFile.new()
	var played_before := config.load(path) == OK # a missing file just leaves the defaults
	for tab in DEFAULTS:
		for key in DEFAULTS[tab]:
			var fallback: Variant = DEFAULTS[tab][key]
			var value: Variant = config.get_value(tab, key, fallback)
			_values[key] = value if typeof(value) == typeof(fallback) else fallback
	_parked = config.get_value("garage", "parked", {})
	_saved = config.get_value("garage", "saved", {})
	# New players start in Chill mode. Anyone who played before there were modes
	# is used to damage, and keeps it.
	if played_before and not config.has_section_key("game", "mode"):
		_values["mode"] = MODES.find("Real")


static func _notify() -> void:
	(Engine.get_main_loop() as SceneTree).call_group("settings", "apply_settings")


## Whether crashes, rocks and hard landings leave the car as it was.
static func chill() -> bool:
	return read("mode") == 0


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


## Tire pressure: bar with metric units, psi with imperial ones.
static func pressure_text(psi: float) -> String:
	return "%.0f psi" % psi if imperial() else "%.1f bar" % (psi * 0.0689476)


static func torque_text(newton_meters: float) -> String:
	return "%.0f lb-ft" % (newton_meters * 0.737562) if imperial() else "%.0f Nm" % newton_meters


static func power_text(watts: float) -> String:
	return "%.0f hp" % (watts / 745.7) if imperial() else "%.0f hp (%.0f kW)" % [watts / 745.7, watts / 1000.0]


static func weight_text(kilos: float) -> String:
	return "%.0f lb" % (kilos * 2.20462) if imperial() else "%.0f kg" % kilos


static func clock_text(hour: float) -> String:
	var minutes := posmod(int(hour * 60.0 + 0.001), 1440)
	var h := minutes / 60
	if read("clock") == 0:
		return "%02d:%02d" % [h, minutes % 60]
	return "%d:%02d %s" % [posmod(h - 1, 12) + 1, minutes % 60, "am" if h < 12 else "pm"]


static func _pick(options: Array, key: String) -> Variant:
	return options[clampi(read(key), 0, options.size() - 1)]
