class_name CarSpecs
## What makes one car different from another underneath its paint: where its models
## are, how long it is, what it weighs and where things break. Used both by the tools
## that build the models and by the game. What the player sees of a car (name,
## presets) is in Garage.
##
## All the cars share their front half, as far as the doors: engine bay, dashboard,
## front seats. Lengths are along the car, in the car's space (nose at -z), in meters.

const FRONT_AXLE := -1.35
const NOSE := -1.95

const ALL := {
	"marmot": {
		"shell": "res://art/suv.glb",
		"rear_axle": 1.35, "tail": 1.935, "rear_glass": 1.86, "roof_rear": 1.68,
		"cargo": Vector3.ZERO,
		"mass": 1500.0,
		"weight": 0.0,                       # Where its middle is, without an engine.
		"cabin": Vector2(-0.6, 1.3),         # The box round the cabin, from and to.
		"cage": 0.75,                        # Where the stiff part round the seats ends.
		"spare": Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(0.0, 0.13, 2.05)),
		"roofs": ["Bare", "Rack", "Light bar", "Travel gear", "Roof tent"],
		"roof_label": "Roof",
		"has_ladder": true,
		"panes": {
			"front": Vector3(0.0, 0.7, -0.39), "rear": Vector3(0.0, 0.7, 1.77),
			"left_1": Vector3(-0.75, 0.7, 0.05), "left_2": Vector3(-0.75, 0.7, 0.93), "left_3": Vector3(-0.75, 0.7, 1.55),
			"right_1": Vector3(0.75, 0.7, 0.05), "right_2": Vector3(0.75, 0.7, 0.93), "right_3": Vector3(0.75, 0.7, 1.55),
		},
		"show_width": 6.2,
		"bed": Vector2.ZERO,
		"spots": {},
	},
	"dingo": {
		"shell": "res://art/dingo.glb",
		"rear_axle": 1.75, "tail": 2.6, "rear_glass": 0.84, "roof_rear": 0.76,
		"cargo": Vector3(0.0, 0.226, 0.42),
		"mass": 1540.0,
		"weight": 0.2,
		"cabin": Vector2(-0.6, 0.86),
		"cage": 0.85,
		"spare": Transform3D(Basis(Vector3.BACK, PI * 0.5), Vector3(0.0, 0.112, 1.37)),
		"roofs": ["Bare", "Sport bar", "Light bar", "Travel gear", "Bed tent"],
		"roof_label": "Bed",
		"has_ladder": false,
		"panes": {
			"front": Vector3(0.0, 0.7, -0.39), "rear": Vector3(0.0, 0.7, 0.8),
			"left_1": Vector3(-0.75, 0.7, 0.05), "right_1": Vector3(0.75, 0.7, 0.05),
		},
		"show_width": 6.9,
		"bed": Vector2(0.905, 2.49),         # The front and the back of its inside.
		"spots": {"cargo": [Vector3(0.0, 0.1, 1.95), 2.0, -38.0, -38.0, Vector3(0.0, 0.2, 2.1), Vector3(-0.2, 0.8, 0.45)]},
	},
	"dingo_crew": {
		"shell": "res://art/dingo_crew.glb",
		"rear_axle": 2.26, "tail": 3.12, "rear_glass": 1.6, "roof_rear": 1.52,
		"cargo": Vector3(0.0, 0.226, 1.08),
		"mass": 1630.0,
		"weight": 0.45,
		"cabin": Vector2(-0.6, 1.62),
		"cage": 1.5,
		"spare": Transform3D(Basis(Vector3.BACK, PI * 0.5), Vector3(0.0, 0.112, 2.13)),
		"roofs": ["Bare", "Sport bar", "Light bar", "Travel gear", "Bed tent"],
		"roof_label": "Bed",
		"has_ladder": false,
		"panes": {
			"front": Vector3(0.0, 0.7, -0.39), "rear": Vector3(0.0, 0.7, 1.56),
			"left_1": Vector3(-0.75, 0.7, 0.05), "left_2": Vector3(-0.75, 0.7, 0.93),
			"right_1": Vector3(0.75, 0.7, 0.05), "right_2": Vector3(0.75, 0.7, 0.93),
		},
		"show_width": 7.6,
		"bed": Vector2(1.665, 3.01),
		"spots": {"cargo": [Vector3(0.0, 0.1, 2.6), 2.0, -38.0, -38.0, Vector3(0.0, 0.2, 2.75), Vector3(-0.2, 0.84, 1.2)]},
	},
}

static var _models := {}


## The car being driven.
static func now() -> Dictionary:
	return of(Settings.read("car"))


static func of(id: String) -> Dictionary:
	return ALL.get(id, ALL["marmot"])


## A model for the car being driven, by its place in res://models/. A car's own models
## are in a folder with its name; whatever isn't there is the same for all of them.
static func model(file: String) -> Mesh:
	var id: String = Settings.read("car")
	if not ALL.has(id):
		id = "marmot"
	var key := id + "/" + file
	if not _models.has(key):
		var own := "res://models/%s/%s" % [id, file]
		_models[key] = load(own if ResourceLoader.exists(own) else "res://models/" + file)
	return _models[key]
