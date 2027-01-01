class_name Garage
## Every car there is, and the ready-made setups (presets) for each. To add a car, add
## it to `cars` here and to CarSpecs, build its models with tools/build_car.gd and make
## its thumbnail with tools/make_car_thumbs.gd.
##
## A preset lists only what differs from Settings.DEFAULTS, by the names used in the
## Tuning tab. The first preset is how the car leaves the factory. Presets only pick
## parts that anyone can pick there; they don't do anything else to the car.

const LAST_SETUP := "Last setup"     ## Where a setup that wasn't saved ends up.
const MOST_SAVED := 6

static var cars: Array[Dictionary] = [
	{
		"id": "marmot", "brand": "Hollis", "name": "Marmot", "kind": "SUV",
		"about": "Boxy, stocky and happy anywhere. Seats five and most of their luggage.",
		"presets": [
			{"name": "Stock", "about": "Just as it left the factory.", "set": {}},
			{"name": "Camp-Grade", "about": "V8, lockers and a tent on the roof. Home is where you stop.", "set": {
				"tire_pressure": 18.0, "tire": "Mud", "rim": "Steel", "rim_color": "Black", "paint": "Stone", "finish": "Matte",
				"decal": "Ridgeline", "ride_height": 0.07, "roof": "Roof tent", "front": "Winch", "lamp_color": "White",
				"engine": "V8", "boost": "Supercharger", "diff_front": "Locker", "diff_rear": "Locker", "skid_plates": "Engine and gearbox",
				"snorkel": true, "ladder": true, "mud_flaps": true, "cabin_wheel": "Rally", "cup": true, "cargo": true}},
			{"name": "Weekend", "about": "Two-tone and easygoing, for gravel roads and lakes.", "set": {
				"tire_pressure": 30.0, "tire": "Road", "rim": "Trail six", "rim_color": "Silver", "paint": "Glacier", "finish": "Gloss", "roof_color": "Ivory",
				"engine": "Straight six", "gearbox": "8-speed automatic", "shift_style": "Calm",
				"seat_color": "Saddle leather", "cabin_trim": "Walnut", "charm": "Pine tree", "cup": true}},
			{"name": "Long Haul", "about": "Diesel, long gears and everything you own on top.", "set": {
				"tire_pressure": 26.0, "rim": "Steel", "rim_color": "White", "paint": "Dune", "roof_color": "Ivory", "ride_height": 0.03,
				"roof": "Travel gear", "front": "Bull bar", "engine": "Turbo diesel", "gearbox": "8-speed automatic", "gearing": 0.9, "shift_style": "Calm",
				"diff_rear": "Limited slip", "skid_plates": "Engine", "snorkel": true, "ladder": true, "mud_flaps": true,
				"cabin_seats": "Captain", "seat_color": "Olive canvas", "cabin_wheel": "Truck", "dash_item": "Compass", "radio": true, "cup": true, "cargo": true}},
			{"name": "Mud Day", "about": "Tall, slow and unstoppable. Mostly.", "set": {
				"tire_pressure": 15.0, "tire": "Mud", "rim": "Beadlock", "rim_color": "Black", "paint": "Olive", "finish": "Matte", "roof_color": "Black",
				"ride_height": 0.12, "roof": "Bare", "front": "Winch", "engine": "Turbo diesel", "engine_tune": "Low revs", "gearing": 1.2, "low_range": "Crawler",
				"diff_front": "Locker", "diff_rear": "Locker", "skid_plates": "Engine and gearbox", "snorkel": true, "mud_flaps": true,
				"seat_color": "Olive canvas", "cabin_wheel": "Truck", "dash_item": "Tilt gauge"}},
			{"name": "Dune Run", "about": "Light and loud on soft sand tires.", "set": {
				"tire_pressure": 14.0, "tire": "Sand", "rim": "Turbine", "rim_color": "Bronze", "paint": "Mustard", "finish": "Satin", "roof_color": "Black", "decal": "Hood panel", "decal_color": "Black",
				"ride_height": 0.05, "roof": "Bare", "front": "Bull bar", "engine": "V6", "intake": true, "exhaust": "Straight", "boost": "Turbo", "engine_tune": "High revs", "flywheel": true,
				"gearbox": "6-speed manual", "diff_rear": "Limited slip", "skid_plates": "Engine", "spare_wheel": false,
				"cabin_wheel": "Sport", "cabin_seats": "Sport", "shift_knob": "Ball", "dash_item": "Cactus"}},
			{"name": "Old Timer", "about": "Wood, leather, five gears and no hurry at all.", "set": {
				"tire_marks": "White line", "rim": "Classic eight", "rim_color": "Silver", "paint": "Brick", "finish": "Gloss", "roof_color": "Ivory", "decal": "Retro bands",
				"roof": "Bare", "engine": "Straight six", "gearbox": "5-speed manual",
				"cabin_wheel": "Classic wood", "seat_color": "Cream leather", "cabin_trim": "Walnut", "shift_knob": "Wood", "dash_item": "Nodding dog", "charm": "Dice"}},
			{"name": "After Dark", "about": "Black on black, with amber light for empty roads.", "set": {
				"tire_marks": "Letters", "rim": "Twin five", "rim_color": "Black", "paint": "Charcoal", "finish": "Metallic", "tint": "Limo",
				"roof": "Light bar", "lamp_color": "Amber", "engine": "V8", "exhaust": "Sport", "gearbox": "8-speed automatic", "shift_style": "Sporty", "diff_rear": "Limited slip",
				"cabin_wheel": "Sport", "cabin_seats": "Sport", "seat_color": "Oxblood", "cabin_trim": "Piano black", "dial_light": "Red", "cabin_glow": "Sunset"}},
		],
	},
	{
		"id": "dingo", "brand": "Hollis", "name": "Dingo", "kind": "Pickup",
		"about": "The Marmot's working sister. Two seats, a long wheelbase and room for a load.",
		"presets": [
			{"name": "Stock", "about": "Just as it left the factory.", "set": {
				"paint": "Dune", "rim": "Steel", "roof": "Bare", "engine": "Turbo diesel"}},
			{"name": "Farm Gate", "about": "Muddy boots in the back, radio up front.", "set": {
				"tire_pressure": 30.0, "rim_color": "White", "paint": "Olive", "roof_color": "Ivory", "front": "Bull bar", "mud_flaps": true,
				"gearbox": "5-speed manual", "diff_rear": "Limited slip", "skid_plates": "Engine",
				"seat_color": "Olive canvas", "cabin_wheel": "Truck", "dash_item": "Nodding dog", "radio": true, "cup": true, "cargo": true}},
			{"name": "Outback", "about": "A tent over the bed and a winch for the way home.", "set": {
				"tire_pressure": 20.0, "tire": "Mud", "rim_color": "Black", "paint": "Terracotta", "finish": "Matte", "roof_color": "Black",
				"ride_height": 0.06, "roof": "Bed tent", "front": "Winch", "engine_tune": "Low revs",
				"diff_rear": "Locker", "skid_plates": "Engine and gearbox", "snorkel": true, "mud_flaps": true,
				"cabin_seats": "Captain", "seat_color": "Saddle leather", "dash_item": "Compass", "cup": true}},
			{"name": "Timberline", "about": "Low gears, lockers and a strong cable. Goes where the trees are.", "set": {
				"tire_pressure": 16.0, "tire": "Mud", "rim": "Beadlock", "rim_color": "Army green", "paint": "Pine", "finish": "Matte", "decal": "Ridgeline",
				"ride_height": 0.11, "roof": "Travel gear", "front": "Winch", "gearing": 1.2, "low_range": "Crawler",
				"diff_front": "Locker", "diff_rear": "Locker", "skid_plates": "Engine and gearbox", "snorkel": true, "mud_flaps": true,
				"cabin_wheel": "Rally", "dash_item": "Tilt gauge", "charm": "Pine tree", "radio": true}},
			{"name": "Dust Devil", "about": "Long, light and loud. Wants a desert all to itself.", "set": {
				"tire_pressure": 15.0, "tire": "Sand", "rim": "Twin five", "rim_color": "Bronze", "paint": "Ivory", "finish": "Satin", "roof_color": "Black",
				"decal": "Hood panel", "decal_color": "Rust", "ride_height": 0.08, "roof": "Light bar", "front": "Bull bar", "lamp_color": "Amber",
				"engine": "V8", "intake": true, "exhaust": "Straight", "engine_tune": "High revs", "flywheel": true, "gearbox": "6-speed manual", "shift_style": "Sporty",
				"diff_rear": "Limited slip", "skid_plates": "Engine",
				"cabin_wheel": "Sport", "cabin_seats": "Sport", "seat_color": "Oxblood", "shift_knob": "Ball", "dash_item": "Cactus"}},
			{"name": "Sunday Best", "about": "Polished and pinstriped, and never in a hurry.", "set": {
				"tire": "Road", "tire_marks": "White line", "rim": "Classic eight", "rim_color": "Silver", "paint": "Lake", "finish": "Gloss", "roof_color": "Ivory", "decal": "Retro bands",
				"engine": "Straight six", "gearbox": "5-speed manual", "spare_wheel": false,
				"cabin_wheel": "Classic wood", "seat_color": "Cream leather", "cabin_trim": "Walnut", "shift_knob": "Wood", "charm": "Dice"}},
			{"name": "Night Shift", "about": "All black, with a sport bar and a quiet V6.", "set": {
				"tire_marks": "Letters", "rim": "Turbine", "rim_color": "Black", "paint": "Charcoal", "finish": "Metallic", "tint": "Limo",
				"roof": "Sport bar", "lamp_color": "White", "engine": "V6", "exhaust": "Sport", "gearbox": "8-speed automatic", "diff_rear": "Limited slip", "spare_wheel": false,
				"cabin_wheel": "Sport", "cabin_seats": "Sport", "cabin_trim": "Piano black", "dial_light": "Blue", "cabin_glow": "Ice"}},
		],
	},
	{
		"id": "dingo_crew", "brand": "Hollis", "name": "Dingo Crew Cab", "kind": "Pickup",
		"about": "The Dingo with two more doors. Seats five, and the bed still fits a tent.",
		"presets": [
			{"name": "Stock", "about": "Just as it left the factory.", "set": {
				"paint": "Lake", "rim": "Steel", "roof": "Bare", "engine": "Turbo diesel"}},
			{"name": "Lake House", "about": "A snorkel and wet towels. Takes the short way, through the water.", "set": {
				"tire_pressure": 22.0, "rim": "Trail six", "rim_color": "White", "paint": "Glacier", "finish": "Gloss", "roof_color": "Ivory",
				"ride_height": 0.06, "roof": "Travel gear", "front": "Winch", "diff_rear": "Locker", "skid_plates": "Engine", "snorkel": true, "mud_flaps": true,
				"seat_color": "Saddle leather", "dash_item": "Compass", "cup": true}},
			{"name": "Night Crew", "about": "Five seats, ten lamps and a full load. Up before the sun.", "set": {
				"tire_pressure": 30.0, "rim_color": "Black", "paint": "Mustard", "roof_color": "Black", "roof": "Light bar", "front": "Bull bar", "lamp_color": "White",
				"gearbox": "5-speed manual", "diff_rear": "Limited slip", "skid_plates": "Engine", "mud_flaps": true,
				"seat_color": "Olive canvas", "cabin_wheel": "Truck", "dash_item": "Nodding dog", "radio": true, "cup": true, "cargo": true}},
			{"name": "First Snow", "about": "Soft tires and heavy blankets, for white peaks and frozen lakes.", "set": {
				"tire_pressure": 15.0, "tire": "Mud", "rim": "Beadlock", "rim_color": "Graphite", "paint": "Ivory", "finish": "Matte", "roof_color": "Stone", "decal": "Ridgeline", "decal_color": "Teal",
				"ride_height": 0.09, "roof": "Bed tent", "front": "Winch", "lamp_color": "Amber", "engine_tune": "Low revs", "low_range": "Crawler",
				"diff_front": "Locker", "diff_rear": "Locker", "skid_plates": "Engine and gearbox", "snorkel": true, "mud_flaps": true,
				"cabin_seats": "Captain", "cabin_wheel": "Rally", "dash_item": "Tilt gauge", "charm": "Bell", "cup": true}},
			{"name": "Homeward", "about": "Old colors, soft seats and everyone asleep in the back.", "set": {
				"tire": "Road", "tire_marks": "White line", "rim": "Classic eight", "rim_color": "Silver", "paint": "Plum", "finish": "Gloss", "roof_color": "Dune", "decal": "Retro bands",
				"engine": "V8", "gearbox": "4-speed automatic", "shift_style": "Calm", "spare_wheel": false,
				"cabin_wheel": "Classic wood", "cabin_seats": "Captain", "seat_color": "Cream leather", "cabin_trim": "Walnut", "shift_knob": "Wood", "charm": "Pine tree", "cup": true}},
			{"name": "Stormfront", "about": "Dark, quick and quiet, until you press the pedal.", "set": {
				"tire_marks": "Letters", "rim": "Twin five", "rim_color": "Black", "paint": "Stone", "finish": "Metallic", "roof_color": "Black", "tint": "Limo", "roof": "Sport bar", "lamp_color": "White",
				"engine": "V8", "exhaust": "Sport", "boost": "Supercharger", "gearbox": "8-speed automatic", "shift_style": "Sporty", "diff_rear": "Limited slip", "spare_wheel": false,
				"cabin_wheel": "Sport", "cabin_seats": "Sport", "seat_color": "Oxblood", "cabin_trim": "Piano black", "dial_light": "White"}},
		],
	},
]

## Where the names in a preset come from.
static var _lists := {
	"tire": CarStyle.TIRES, "tire_marks": CarStyle.TIRE_MARKS, "rim": CarStyle.RIMS, "rim_color": CarStyle.RIM_COLORS,
	"paint": CarStyle.PAINTS, "finish": CarStyle.FINISHES, "roof_color": CarStyle.ROOF_COLORS, "decal": CarStyle.DECALS,
	"decal_color": CarStyle.DECAL_COLORS, "tint": CarStyle.TINTS, "front": CarStyle.FRONTS,
	"lamp_color": CarStyle.LAMP_COLORS, "skid_plates": CarStyle.SKID_PLATES,
	"engine": Drivetrain.ENGINES, "exhaust": Drivetrain.EXHAUSTS, "boost": Drivetrain.BOOSTS, "engine_tune": Drivetrain.TUNES,
	"gearbox": Drivetrain.GEARBOXES, "low_range": Drivetrain.LOW_RANGES, "shift_style": Drivetrain.SHIFT_STYLES,
	"diff_front": Drivetrain.DIFFS, "diff_rear": Drivetrain.DIFFS,
	"cabin_wheel": CarInterior.WHEELS, "cabin_seats": CarInterior.SEATS, "seat_color": CarInterior.SEAT_COLORS,
	"cabin_trim": CarInterior.TRIMS, "shift_knob": CarInterior.KNOBS, "dial_light": CarInterior.DIAL_LIGHTS,
	"cabin_glow": CarInterior.GLOWS, "dash_item": CarInterior.DASH_ITEMS, "charm": CarInterior.CHARMS,
}


## The car being driven.
static func current() -> Dictionary:
	return find(Settings.read("car"))


static func find(id: String) -> Dictionary:
	for car in cars:
		if car.id == id:
			return car
	return cars[0]


static func thumbnail(car: Dictionary) -> Texture2D:
	return load("res://images/cars/%s.png" % car.id)


## Every tuning setting as it is with one of a car's presets.
static func setup(car: Dictionary, preset: Dictionary) -> Dictionary:
	var values: Dictionary = Settings.DEFAULTS["tuning"].duplicate()
	for layer: Dictionary in [car.presets[0].set, preset.set]:
		for key: String in layer:
			values[key] = _index(car.id, key, layer[key]) if layer[key] is String else layer[key]
	return values


static func stock(car: Dictionary) -> Dictionary:
	return setup(car, car.presets[0])


static func _index(car: String, key: String, name: String) -> int:
	var options: Array = CarSpecs.of(car).roofs if key == "roof" else _lists[key]
	for i in options.size():
		var option: Variant = options[i]
		if (option if option is String else (option.name if option is Dictionary else option[0])) == name:
			return i
	push_error("No %s called %s" % [key, name])
	return 0


## Whether the car being driven is set up just like this.
static func is_fitted(values: Dictionary) -> bool:
	for key: String in values:
		var now: Variant = Settings.read(key)
		if not (is_equal_approx(now, values[key]) if now is float else now == values[key]):
			return false
	return true


## Everything that can be picked for the car being driven, as [name, about, values]:
## its presets, then what the player has saved.
static func choices() -> Array:
	var car := current()
	var list: Array = car.presets.map(func(preset: Dictionary) -> Array: return [preset.name, preset.about, setup(car, preset)])
	for own: Dictionary in Settings.saved_setups(car.id):
		list.append([own.name, "What you had before picking a preset." if own.name == LAST_SETUP else "Saved by you.", own.values])
	return list


## Which of choices() the car is wearing, or -1 when it's something else.
static func fitted() -> int:
	var list := choices()
	for i in list.size():
		if is_fitted(list[i][2]):
			return i
	return -1


## Dresses the car. If that would throw away a setup that isn't saved anywhere, it's
## kept as "Last setup".
static func fit(values: Dictionary) -> void:
	var new := values.duplicate()
	if fitted() < 0:
		_keep(LAST_SETUP)
	Settings.put_all(new)


## Saves the car as it is now.
static func save_setup() -> void:
	var names := Settings.saved_setups(current().id).map(func(own: Dictionary) -> String: return own.name)
	var number := 1
	while "My setup %d" % number in names:
		number += 1
	_keep("My setup %d" % number)


static func _keep(name: String) -> void:
	var own := Settings.saved_setups(current().id)
	var values := {}
	for key: String in Settings.DEFAULTS["tuning"]:
		values[key] = Settings.read(key)
	for entry: Dictionary in own:
		if entry.name == name:
			entry.values = values
			return
	own.append({"name": name, "values": values})


static func can_save() -> bool:
	return fitted() < 0 and Settings.saved_setups(current().id).filter(func(own: Dictionary) -> bool: return own.name != LAST_SETUP).size() < MOST_SAVED


## Forgets one of the player's own setups, given its place in choices().
static func forget(choice: int) -> void:
	Settings.saved_setups(current().id).remove_at(choice - current().presets.size())


## Gets into another car. Each one keeps its own setup.
static func drive(id: String) -> void:
	if id != Settings.read("car"):
		Settings.switch_car(id, stock(find(id)))
