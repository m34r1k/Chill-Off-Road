extends SceneTree
## Bakes the cars and everything that can be fitted to them into res://models/,
## where CarSpecs.model() and scripts/car_style.gd pick them up. Re-run after
## changing anything here, in the car_*.gd files next to it, or in the model made in
## Blender (after art/export_car.py has written that out):
##
##   Godot --headless --path . --script res://tools/build_car.gd
##
## Every face is flat shaded, so the facets read crisply.

const OUT := "res://models/"
const Body := preload("res://tools/car_body.gd")
const Wheels := preload("res://tools/car_wheels.gd")
const Extras := preload("res://tools/car_extras.gd")
const UnderHood := preload("res://tools/car_engine.gd")
const Under := preload("res://tools/car_chassis.gd")
const Inside := preload("res://tools/car_interior.gd")

var materials := {}


func _initialize() -> void:
	for folder in ["materials", "wheels", "extras", "engine", "interior", "chassis"]:
		_folder(folder)
	_make_materials()
	for id: String in CarSpecs.ALL:
		_build_car(id)

	var wheels: RefCounted = _maker(Wheels)
	for kind in ["all_terrain", "mud", "road", "bar", "sand"]:
		_save(wheels.build_tire(kind), "wheels/tire_%s.res" % kind)
	for kind in ["trail", "steel", "beadlock", "twin", "turbine", "classic"]:
		_save(wheels.build_rim(kind), "wheels/rim_%s.res" % kind)

	var extras: RefCounted = _maker(Extras)
	for kind in ["bull", "winch"]:
		_save(extras.build_bar(kind), "extras/front_%s.res" % kind)
	_save(extras.build_winch_drum(), "extras/winch_drum.res")
	_save(extras.build_winch_hook(), "extras/winch_hook.res")
	_save(extras.build_snorkel(), "extras/snorkel.res")
	for kind in ["engine", "gearbox"]:
		_save(extras.build_skid_plate(kind), "extras/skid_%s.res" % kind)

	var chassis: RefCounted = _maker(Under)
	for front in [true, false]:
		var end := "front" if front else "rear"
		_save(chassis.build_axle(front), "chassis/axle_%s.res" % end)
		for kind in ["open", "slip", "locker"]:
			_save(chassis.build_cover(front, kind), "chassis/cover_%s_%s.res" % [end, kind])
		_save(chassis.build_hub(front, -1.0), "chassis/hub_%s_left.res" % end)
		_save(chassis.build_hub(front, 1.0), "chassis/hub_%s_right.res" % end)
	_save(chassis.build_spring(), "chassis/spring.res")
	_save(chassis.build_link(true), "chassis/arm.res")
	_save(chassis.build_link(false), "chassis/rod.res")
	_save(chassis.build_shaft(), "chassis/shaft.res")
	_save(chassis.build_joint(false), "chassis/joint.res")
	_save(chassis.build_joint(true), "chassis/joint_sleeve.res")

	var engine: RefCounted = _maker(UnderHood)
	_save(engine.build_fittings(), "engine/fittings.res")
	_save(engine.build_fan(), "engine/fan.res")
	_save(engine.build_crank_pulley(), "engine/pulley.res")
	_save(engine.build_strut(false), "engine/strut.res")
	_save(engine.build_strut(true), "engine/strut_rod.res")
	_save(engine.build_simple(), "engine/simple.res")
	for kind: String in UnderHood.ENGINES:
		_save(engine.build_engine(kind), "engine/%s.res" % kind)
		for level in 3:
			_save(engine.build_exhaust(kind, level), "engine/%s_exhaust_%d.res" % [kind, level])
		for free in 2:
			for boost in 3:
				_save(engine.build_air(kind, free == 1, boost), "engine/%s_air_%d_%d.res" % [kind, free, boost])

	var inside: RefCounted = _maker(Inside)
	_save(inside.build_lining().door, "interior/door.res")
	_save(inside.build_dash(), "interior/dash.res")
	_save(inside.build_console(false), "interior/console_auto.res")
	_save(inside.build_console(true), "interior/console_manual.res")
	for kind in ["standard", "sport", "classic", "rally", "truck"]:
		_save(inside.build_wheel(kind), "interior/wheel_%s.res" % kind)
	for kind in ["standard", "ball", "wood", "handle"]:
		_save(inside.build_knob(kind), "interior/knob_%s.res" % kind)
	_save(inside.build_lever(), "interior/lever.res")
	_save(inside.build_low_lever(), "interior/low_lever.res")
	_save(inside.build_lock_switch(false), "interior/lock_switch.res")
	_save(inside.build_lock_switch(true), "interior/lock_light.res")
	for part in ["plate", "lever", "light"]:
		_save(inside.build_winch_part(part), "interior/winch_%s.res" % part)
	_save(inside.build_handbrake(), "interior/handbrake.res")
	_save(inside.build_pedal(true), "interior/pedal_gas.res")
	_save(inside.build_pedal(false), "interior/pedal.res")
	_save(inside.build_needle(), "interior/needle.res")
	for kind in ["compass", "tilt", "dog", "cactus"]:
		var item: Array = inside.build_dash_item(kind)
		_save(item[0], "interior/item_%s.res" % kind)
		if kind != "tilt":
			_save(item[1], "interior/item_%s_moving.res" % kind)
	_save(inside.build_tilt_car(false), "interior/tilt_back.res")
	for kind in ["pine", "dice", "bell"]:
		_save(inside.build_charm(kind), "interior/charm_%s.res" % kind)
	_save(inside.build_radio(), "interior/radio.res")
	_save(inside.build_cup(), "interior/cup.res")
	quit()


## Everything that depends on which car it's for (see CarSpecs), into its own folder.
func _build_car(id: String) -> void:
	for folder in ["", "/extras", "/interior", "/chassis"]:
		_folder(id + folder)
	var body: RefCounted = _maker(Body, id)
	var parts: Dictionary = body.build_body()
	_save(parts.body, id + "/body.res")
	_save(parts.door, id + "/door.res")
	_save(body.build_hood(), id + "/hood.res")
	_save(body.build_glass(false), id + "/glass.res")
	_save(body.build_glass(true), id + "/door_glass.res")
	_save(body.build_headlight(-1.0), id + "/headlight_l.res")
	_save(body.build_headlight(1.0), id + "/headlight_r.res")
	_save(body.build_taillights(), id + "/taillights.res")

	var extras: RefCounted = _maker(Extras, id)
	_save(extras.build_rack(), id + "/extras/roof_rack.res")
	for kind in ["lights", "gear", "tent"]:
		_save(extras.build_rack(kind), id + "/extras/roof_%s.res" % kind)
	if CarSpecs.of(id).has_ladder:
		_save(extras.build_ladder(), id + "/extras/ladder.res")
	_save(extras.build_mud_flaps(), id + "/extras/mud_flaps.res")
	for kind in ["standard", "sport", "straight"]:
		_save(extras.build_exhaust(kind), id + "/extras/exhaust_%s.res" % kind)
	for kind in ["stripes", "retro", "ridge", "hood"]:
		if kind != "hood":
			_save(extras.build_decal(kind, false), id + "/extras/decal_%s.res" % kind)
		if kind in ["retro", "ridge"]:
			_save(extras.build_decal(kind, false, true), id + "/extras/decal_%s_door.res" % kind)
		if kind in ["stripes", "hood"]:
			_save(extras.build_decal(kind, true), id + "/extras/decal_%s_hood.res" % kind)

	_save(_maker(Under, id).build_frame(), id + "/chassis/frame.res")
	var inside: RefCounted = _maker(Inside, id)
	_save(inside.build_lining().lining, id + "/interior/lining.res")
	for kind in ["standard", "sport", "captain"]:
		_save(inside.build_seats(kind), id + "/interior/seats_%s.res" % kind)
	_save(inside.build_tilt_car(true), id + "/interior/tilt_side.res")
	_save(inside.build_cargo(), id + "/interior/cargo.res")


## One of the car_*.gd builders, for one of the cars.
func _maker(script: GDScript, id := "marmot") -> RefCounted:
	var maker: RefCounted = script.new()
	maker.materials = materials
	maker.specs = CarSpecs.of(id)
	if script == Body or script == Extras:
		maker.shell = Body.read_shell(maker.specs.shell)
	return maker


func _folder(name: String) -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT + name))


# --- Materials ---------------------------------------------------------------------

## The ones the player can recolour (paint, roof, decals, rims, glass, lamps and
## tire markings) are set by CarStyle when the game runs; these are the defaults.
func _make_materials() -> void:
	# A muted terracotta with a soft satin coat: warm, but never toy-bright, and
	# low enough in sheen that blue sky doesn't wash it pink.
	for name in ["paint", "roof"]:
		_material(name, {"albedo_color": Color(0.55, 0.32, 0.16), "roughness": 0.55,
				"clearcoat_enabled": true, "clearcoat": 0.18, "clearcoat_roughness": 0.35,
				"vertex_color_use_as_albedo": true}) # crashes darken it where it's bent
	_on_top("decal", {"albedo_color": Color(0.8, 0.76, 0.66), "roughness": 0.6, "vertex_color_use_as_albedo": true})
	_on_top("decal_soft", {"albedo_color": Color(0.68, 0.55, 0.42), "roughness": 0.6, "vertex_color_use_as_albedo": true})
	_material("trim", {"albedo_color": Color(0.11, 0.11, 0.12), "roughness": 0.8})
	_on_top("trim_on", {"albedo_color": Color(0.11, 0.11, 0.12), "roughness": 0.8})
	# Only its outside is drawn, so from the driver's seat the view is clear.
	_on_top("glass", {"albedo_color": Color(0.08, 0.1, 0.12, 0.5), "roughness": 0.06, "metallic": 0.3,
			"transparency": BaseMaterial3D.TRANSPARENCY_ALPHA})
	_material("metal", {"albedo_color": Color(0.55, 0.56, 0.57), "roughness": 0.35, "metallic": 0.65})
	_on_top("metal_on", {"albedo_color": Color(0.55, 0.56, 0.57), "roughness": 0.35, "metallic": 0.65})
	_material("plate", {"albedo_color": Color(0.5, 0.51, 0.53), "roughness": 0.45, "metallic": 0.55})
	_on_top("lamp", {"albedo_color": Color(1.0, 0.97, 0.9), "emission_enabled": true,
			"emission": Color(1.0, 0.92, 0.75), "emission_energy_multiplier": 0.6, "roughness": 0.2})
	_on_top("tail", {"albedo_color": Color(0.5, 0.06, 0.05), "emission_enabled": true,
			"emission": Color(1.0, 0.1, 0.06), "emission_energy_multiplier": 0.3, "roughness": 0.25})
	_material("rim", {"albedo_color": Color(0.3, 0.31, 0.32), "roughness": 0.4, "metallic": 0.55})
	# Under the hood.
	_material("cast", {"albedo_color": Color(0.47, 0.475, 0.47), "roughness": 0.62, "metallic": 0.35})
	_material("iron", {"albedo_color": Color(0.17, 0.155, 0.145), "roughness": 0.75, "metallic": 0.2})
	_material("engine_blue", {"albedo_color": Color(0.1, 0.27, 0.36), "roughness": 0.5})
	_material("engine_red", {"albedo_color": Color(0.43, 0.075, 0.05), "roughness": 0.72})
	_material("engine_green", {"albedo_color": Color(0.17, 0.25, 0.17), "roughness": 0.6})
	_material("orange", {"albedo_color": Color(0.68, 0.27, 0.06), "roughness": 0.6})
	_material("yellow", {"albedo_color": Color(0.8, 0.58, 0.1), "roughness": 0.55})
	_material("tank", {"albedo_color": Color(0.7, 0.7, 0.63), "roughness": 0.45})
	_material("label", {"albedo_color": Color(0.78, 0.76, 0.7), "roughness": 0.7})
	_material("wrap", {"albedo_color": Color(0.42, 0.35, 0.25), "roughness": 0.95})
	# Inside. CarInterior colors the seats, inlays and lights.
	_material("seat", {"albedo_color": Color(0.2, 0.195, 0.19), "roughness": 0.85})
	_material("seat_side", {"albedo_color": Color(0.12, 0.12, 0.12), "roughness": 0.8})
	_material("inlay", {"albedo_color": Color(0.3, 0.31, 0.32), "roughness": 0.45, "metallic": 0.4})
	_material("plastic", {"albedo_color": Color(0.095, 0.095, 0.1), "roughness": 0.9})
	_material("liner", {"albedo_color": Color(0.42, 0.405, 0.375), "roughness": 1.0})
	_material("carpet", {"albedo_color": Color(0.1, 0.095, 0.09), "roughness": 1.0})
	_material("leather", {"albedo_color": Color(0.065, 0.063, 0.062), "roughness": 0.6})
	_material("suede", {"albedo_color": Color(0.05, 0.05, 0.053), "roughness": 1.0})
	_material("wood", {"albedo_color": Color(0.33, 0.165, 0.07), "roughness": 0.4})
	_material("mirror", {"albedo_color": Color(0.3, 0.31, 0.32), "roughness": 0.3, "metallic": 1.0})
	_material("gauge", {"albedo_color": Color(0.02, 0.021, 0.023), "roughness": 0.7})
	_material("screen", {"albedo_color": Color(0.015, 0.02, 0.025), "roughness": 0.15})
	_material("glow", {"albedo_color": Color(0.75, 0.73, 0.68), "emission_enabled": true, "emission": Color(1.0, 0.75, 0.45), "emission_energy_multiplier": 0.3})
	_material("needle", {"albedo_color": Color(0.75, 0.13, 0.05), "emission_enabled": true, "emission": Color(1.0, 0.16, 0.05), "emission_energy_multiplier": 0.35})
	_material("cabin_lamp", {"albedo_color": Color(0.8, 0.78, 0.7), "emission_enabled": true, "emission": Color(1.0, 0.85, 0.6), "emission_energy_multiplier": 0.0})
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


## For thin things lying on a panel. After a crash both bend, never quite alike,
## so CarDents draws these a touch nearer to keep the panel from poking through.
func _on_top(name: String, properties: Dictionary) -> void:
	_material(name, properties.merged({"use_z_clip_scale": true, "z_clip_scale": 1.0}))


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
