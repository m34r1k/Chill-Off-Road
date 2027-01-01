extends SceneTree
## Bakes the SUV and everything that can be fitted to it into res://models/,
## where scenes/car.tscn and scripts/car_style.gd pick them up. Re-run after
## changing anything here or in the car_*.gd files next to it:
##
##   Godot --headless --path . --script res://tools/build_car.gd
##
## Every face is flat shaded, so the facets read crisply.

const OUT := "res://models/"
const Body := preload("res://tools/car_body.gd")
const Wheels := preload("res://tools/car_wheels.gd")
const Extras := preload("res://tools/car_extras.gd")

var materials := {}


func _initialize() -> void:
	for folder in ["materials", "wheels", "extras"]:
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT + folder))
	_make_materials()

	var body := Body.new()
	body.materials = materials
	_save(body.build_body(), "suv_body.res")
	_save(body.build_glass(), "suv_glass.res")
	_save(body.build_headlight(-1.0), "suv_headlight_l.res")
	_save(body.build_headlight(1.0), "suv_headlight_r.res")
	_save(body.build_taillights(), "suv_taillights.res")

	var wheels := Wheels.new()
	wheels.materials = materials
	for kind in ["all_terrain", "mud", "road", "bar", "sand"]:
		_save(wheels.build_tire(kind), "wheels/tire_%s.res" % kind)
	for kind in ["trail", "steel", "beadlock", "twin", "turbine", "classic"]:
		_save(wheels.build_rim(kind), "wheels/rim_%s.res" % kind)

	var extras := Extras.new()
	extras.materials = materials
	_save(extras.build_rack(), "extras/roof_rack.res")
	for kind in ["lights", "gear", "tent"]:
		_save(extras.build_rack(kind), "extras/roof_%s.res" % kind)
	for kind in ["bull", "winch"]:
		_save(extras.build_bar(kind), "extras/front_%s.res" % kind)
	_save(extras.build_snorkel(), "extras/snorkel.res")
	_save(extras.build_ladder(), "extras/ladder.res")
	_save(extras.build_mud_flaps(), "extras/mud_flaps.res")
	_save(extras.build_axle(), "extras/axle.res")
	_save(extras.build_spring(), "extras/spring.res")
	_save(extras.build_underside(), "extras/underside.res")
	for kind in ["standard", "sport", "straight"]:
		_save(extras.build_exhaust(kind), "extras/exhaust_%s.res" % kind)
	for kind in ["engine", "gearbox"]:
		_save(extras.build_skid_plate(kind), "extras/skid_%s.res" % kind)
	for kind in ["stripes", "retro", "ridge", "hood"]:
		_save(extras.build_decal(kind), "extras/decal_%s.res" % kind)
	quit()


# --- Materials ---------------------------------------------------------------------

## The ones the player can recolour (paint, roof, decals, rims, glass, lamps and
## tire markings) are set by CarStyle when the game runs; these are the defaults.
func _make_materials() -> void:
	# A muted terracotta with a soft satin coat: warm, but never toy-bright, and
	# low enough in sheen that blue sky doesn't wash it pink.
	for name in ["paint", "roof"]:
		_material(name, {"albedo_color": Color(0.55, 0.32, 0.16), "roughness": 0.55,
				"clearcoat_enabled": true, "clearcoat": 0.18, "clearcoat_roughness": 0.35})
	_material("decal", {"albedo_color": Color(0.8, 0.76, 0.66), "roughness": 0.6})
	_material("decal_soft", {"albedo_color": Color(0.68, 0.55, 0.42), "roughness": 0.6})
	_material("trim", {"albedo_color": Color(0.11, 0.11, 0.12), "roughness": 0.8})
	_material("glass", {"albedo_color": Color(0.08, 0.1, 0.12), "roughness": 0.06, "metallic": 0.3})
	_material("metal", {"albedo_color": Color(0.55, 0.56, 0.57), "roughness": 0.35, "metallic": 0.65})
	_material("plate", {"albedo_color": Color(0.5, 0.51, 0.53), "roughness": 0.45, "metallic": 0.55})
	_material("lamp", {"albedo_color": Color(1.0, 0.97, 0.9), "emission_enabled": true,
			"emission": Color(1.0, 0.92, 0.75), "emission_energy_multiplier": 0.6, "roughness": 0.2})
	_material("tail", {"albedo_color": Color(0.5, 0.06, 0.05), "emission_enabled": true,
			"emission": Color(1.0, 0.1, 0.06), "emission_energy_multiplier": 0.3, "roughness": 0.25})
	_material("rim", {"albedo_color": Color(0.3, 0.31, 0.32), "roughness": 0.4, "metallic": 0.55})
	# Things carried or bolted on.
	_material("canvas", {"albedo_color": Color(0.47, 0.42, 0.31), "roughness": 0.95})
	_material("cloth", {"albedo_color": Color(0.26, 0.31, 0.33), "roughness": 0.95})
	_material("case", {"albedo_color": Color(0.24, 0.25, 0.25), "roughness": 0.7})
	_material("jerry", {"albedo_color": Color(0.25, 0.28, 0.17), "roughness": 0.6})
	_material("boards", {"albedo_color": Color(0.66, 0.36, 0.11), "roughness": 0.75})
	_material("rope", {"albedo_color": Color(0.42, 0.45, 0.47), "roughness": 0.9})
	_material("red", {"albedo_color": Color(0.5, 0.11, 0.08), "roughness": 0.5})
	_material("spring", {"albedo_color": Color(0.6, 0.36, 0.13), "roughness": 0.5})
	# Rubber gives where it meets the ground (see the shader).
	_rubber("rubber", Color(0.11, 0.11, 0.11), 0.75)
	# The markings bulge a hair more than the rubber, so they stay on top of it.
	_rubber("tire_letters", Color(0.15, 0.15, 0.15), 0.85)
	_rubber("tire_line", Color(0.11, 0.11, 0.11), 0.85)


func _material(name: String, properties: Dictionary) -> void:
	var material := StandardMaterial3D.new()
	for key in properties:
		material.set(key, properties[key])
	_keep(name, material)


func _rubber(name: String, color: Color, bulge: float) -> void:
	var material := ShaderMaterial.new()
	material.shader = preload("res://shaders/tire.gdshader")
	material.set_shader_parameter("albedo", color)
	material.set_shader_parameter("bulge", bulge)
	_keep(name, material)


func _keep(name: String, material: Material) -> void:
	var path := OUT + "materials/" + name + ".tres"
	ResourceSaver.save(material, path)
	# So meshes point to the file rather than each keeping a copy of their own:
	# recoloring the one material then recolors every part that uses it.
	material.take_over_path(path)
	materials[name] = material


func _save(mesh: ArrayMesh, file: String) -> void:
	var error := ResourceSaver.save(mesh, OUT + file)
	var triangles := 0
	for i in mesh.get_surface_count():
		triangles += mesh.surface_get_array_index_len(i) / 3
	print("%-28s %d surfaces, %d triangles%s" % [file, mesh.get_surface_count(), triangles, "" if error == OK else "  ERROR %d" % error])
