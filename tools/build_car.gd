extends SceneTree
## Builds the low-poly off-road SUV and saves its meshes under res://models/,
## where scenes/car.tscn picks them up. Re-run after changing anything here:
##
##   Godot --headless --path . --script res://tools/build_car.gd
##
## Car space: +X right, +Y up, -Z forward (the nose), in metres. The shapes are
## fitted to the car's physics, which they don't change: wheels at x ±0.95 and
## z ±1.35 with radius 0.42, and the two collision boxes in car.tscn.
## Every face is flat shaded, so the facets read crisply.

const OUT := "res://models/"

# --- Proportions -----------------------------------------------------------------
const AXLE_Z := 1.35            ## Front axle at -AXLE_Z, rear at +AXLE_Z.
const ARCH_RADIUS := 0.52       ## Wheel arch: roomy enough for suspension travel.
const ARCH_Y := -0.46           ## Height of the arch centre.
const SILL := -0.30             ## Bottom edge of the body sides.
const BELT := 0.40              ## Top of the doors, where the glass begins.
const HOOD_FRONT := 0.33        ## Height of the bonnet's front edge.
const NOSE_Z := -1.955
const TAIL_Z := 1.935
const RAKE := 0.06              ## How far the nose and tailgate lean in at the top.
const WINDSHIELD_Z := -0.62     ## Base of the windscreen.
const ROOF_Y := 1.0
const ROOF_FRONT_Z := -0.16
const ROOF_REAR_Z := 1.68
const REAR_GLASS_Z := 1.86
const DECK_W := 0.80            ## Half-width of the flat top (bonnet, cabin base).
const ROOF_W := 0.69            ## Half-width of the roof: the cabin tapers inward.
const CABIN_BASE := BELT - 0.01

## Strips between neighbouring points of a body cross-section: [material, outward].
const BODY_STRIPS := [
	["paint", Vector3(0.0, 1.0, 0.0)],     # bonnet / top deck
	["paint", Vector3(0.6, 0.8, 0.0)],     # shoulder bevel
	["paint", Vector3(1.0, 0.15, 0.0)],    # upper side, leaning in
	["paint", Vector3(1.0, -0.1, 0.0)],    # lower side
	["paint", Vector3(0.6, -0.8, 0.0)],    # bottom chamfer, the lip of the arch
	["trim", Vector3(0.0, -1.0, 0.0)],     # wheel-well roof
	["trim", Vector3(1.0, 0.0, 0.0)],      # inner wheel-well wall
	["trim", Vector3(0.0, -1.0, 0.0)],     # underbody
]

var materials := {}


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT + "materials"))
	_make_materials()
	_save(_build_body(), "suv_body.res")
	_save(_build_glass(), "suv_glass.res")
	_save(_build_rack(), "suv_rack.res")
	_save(_build_headlight(-1.0), "suv_headlight_l.res")
	_save(_build_headlight(1.0), "suv_headlight_r.res")
	_save(_build_taillights(), "suv_taillights.res")
	_save(_build_wheel(), "suv_wheel.res")
	quit()


# --- Materials ---------------------------------------------------------------------

func _make_materials() -> void:
	# A muted terracotta with a soft satin coat: warm, but never toy-bright, and
	# low enough in sheen that blue sky doesn't wash it pink.
	_material("paint", {"albedo_color": Color(0.55, 0.32, 0.16), "roughness": 0.55, "specular": 0.35,
			"clearcoat_enabled": true, "clearcoat": 0.18, "clearcoat_roughness": 0.35})
	_material("trim", {"albedo_color": Color(0.11, 0.11, 0.12), "roughness": 0.8})
	_material("glass", {"albedo_color": Color(0.08, 0.1, 0.12), "roughness": 0.06, "metallic": 0.3})
	_material("metal", {"albedo_color": Color(0.55, 0.56, 0.57), "roughness": 0.35, "metallic": 0.65})
	_material("lamp", {"albedo_color": Color(1.0, 0.97, 0.9), "emission_enabled": true,
			"emission": Color(1.0, 0.92, 0.75), "emission_energy_multiplier": 0.6, "roughness": 0.2})
	_material("tail", {"albedo_color": Color(0.5, 0.06, 0.05), "emission_enabled": true,
			"emission": Color(1.0, 0.1, 0.06), "emission_energy_multiplier": 0.3, "roughness": 0.25})
	_material("rubber", {"albedo_color": Color(0.11, 0.11, 0.11), "roughness": 0.95})
	_material("rim", {"albedo_color": Color(0.3, 0.31, 0.32), "roughness": 0.4, "metallic": 0.55})


func _material(name: String, properties: Dictionary) -> void:
	var material := StandardMaterial3D.new()
	for key in properties:
		material.set(key, properties[key])
	ResourceSaver.save(material, OUT + "materials/" + name + ".tres", ResourceSaver.FLAG_CHANGE_PATH)
	materials[name] = material


func _save(mesh: ArrayMesh, file: String) -> void:
	var error := ResourceSaver.save(mesh, OUT + file)
	var triangles := 0
	for i in mesh.get_surface_count():
		triangles += mesh.surface_get_array_index_len(i) / 3
	print("%-22s %d surfaces, %d triangles%s" % [file, mesh.get_surface_count(), triangles, "" if error == OK else "  ERROR %d" % error])


# --- Body --------------------------------------------------------------------------

func _build_body() -> ArrayMesh:
	var b := MeshBuilder.new()
	# The lower body is a run of cross-sections from nose to tail, joined into strips.
	var rings := []
	for station in _body_stations():
		rings.append(_body_ring(station[0], station[1]))
	for side in [1.0, -1.0]:
		for i in rings.size() - 1:
			for k in BODY_STRIPS.size():
				var strip: Array = BODY_STRIPS[k]
				b.quad(strip[0], _mx(rings[i][k], side), _mx(rings[i][k + 1], side),
						_mx(rings[i + 1][k + 1], side), _mx(rings[i + 1][k], side), _mx(strip[1], side))
	_cap(b, rings[0], Vector3(0.0, 0.1, -1.0))
	_cap(b, rings[rings.size() - 1], Vector3(0.0, 0.1, 1.0))
	_cabin(b)
	_pillars(b)
	_front_details(b)
	_rear_details(b)
	_flares(b)
	_side_details(b)
	return b.commit(materials)


## Where cross-sections sit along the car: the nose, nine round each wheel arch,
## the base of the windscreen, and the tail. [z, rake].
func _body_stations() -> Array:
	var stations := [[NOSE_Z, RAKE]]
	var start := asin((SILL - ARCH_Y) / ARCH_RADIUS)   # where the arch meets the sill
	for axle in [-AXLE_Z, AXLE_Z]:
		for k in 9:
			var a := lerpf(start, PI - start, k / 8.0)
			stations.append([axle - ARCH_RADIUS * cos(a), 0.0])
		if axle < 0.0:
			stations.append([WINDSHIELD_Z, 0.0])
	stations.append([TAIL_Z, -RAKE])
	return stations


## Right half of the body's cross-section at z, from the top centre round to the
## bottom centre. Over a wheel, the side's lower edge follows the arch, and an
## inner wall closes off the wheel well. A rake leans the higher points in.
func _body_ring(z: float, rake := 0.0) -> Array:
	var top := _deck(z + rake)
	var bottom := _side_bottom(z)
	var ring := [
		Vector3(0.0, top + 0.015, z),          # bonnet centre, very slightly crowned
		Vector3(DECK_W, top, z),
		Vector3(0.865, top - 0.05, z),
		Vector3(0.885, 0.15, z),               # character line: the widest point
		Vector3(0.875, bottom + 0.05, z),
		Vector3(0.85, bottom, z),
		Vector3(0.56, bottom, z),
		Vector3(0.56, SILL, z),
		Vector3(0.0, SILL, z),
	]
	if rake != 0.0:
		for i in ring.size():
			var p: Vector3 = ring[i]
			p.z += rake * clampf((p.y - SILL) / (top - SILL), 0.0, 1.0)
			ring[i] = p
	return ring


## Height of the top deck: the bonnet rising to the windscreen, then the beltline.
func _deck(z: float) -> float:
	if z < WINDSHIELD_Z:
		return lerpf(HOOD_FRONT, BELT, clampf(inverse_lerp(NOSE_Z + RAKE, WINDSHIELD_Z, z), 0.0, 1.0))
	return BELT


## Height of the lower edge of the body side: the sill, or the wheel arch.
func _side_bottom(z: float) -> float:
	var y := SILL
	for axle in [-AXLE_Z, AXLE_Z]:
		var d := absf(z - axle)
		if d < ARCH_RADIUS:
			y = maxf(y, ARCH_Y + sqrt(ARCH_RADIUS * ARCH_RADIUS - d * d))
	return y


## Closes an end of the body (the front fascia or the tailgate).
func _cap(b: MeshBuilder, ring: Array, outward: Vector3) -> void:
	var outline := ring.duplicate()
	for i in range(ring.size() - 2, 0, -1):
		outline.append(_mx(ring[i], -1.0))
	var centre := Vector3.ZERO
	for p in outline:
		centre += p
	centre /= outline.size()
	for i in outline.size():
		b.tri("paint", centre, outline[i], outline[(i + 1) % outline.size()], outward)


## The glasshouse: tapered sides, a raked windscreen and a near-upright rear window.
func _cabin(b: MeshBuilder) -> void:
	var rings := [
		_cabin_ring(WINDSHIELD_Z, CABIN_BASE, DECK_W),
		_cabin_ring(ROOF_FRONT_Z, ROOF_Y, ROOF_W),
		_cabin_ring(ROOF_REAR_Z, ROOF_Y, ROOF_W),
		_cabin_ring(REAR_GLASS_Z, CABIN_BASE, DECK_W),
	]
	var hints := [Vector3.UP, Vector3.RIGHT]
	for side in [1.0, -1.0]:
		for i in 3:
			for k in 2:
				b.quad("paint", _mx(rings[i][k], side), _mx(rings[i][k + 1], side),
						_mx(rings[i + 1][k + 1], side), _mx(rings[i + 1][k], side), _mx(hints[k], side))


func _cabin_ring(z: float, y: float, w: float) -> Array:
	return [Vector3(0.0, y, z), Vector3(w, y, z), Vector3(DECK_W, CABIN_BASE, z)]


## Blacked-out B and C pillars, so the side glass reads as one dark band.
func _pillars(b: MeshBuilder) -> void:
	var y0 := BELT + 0.05
	var y1 := ROOF_Y - 0.055
	for side in [1.0, -1.0]:
		for span in [[0.44, 0.56], [1.30, 1.38]]:
			b.fan("trim", [_side_point(span[0], y0, side, 0.003), _side_point(span[1], y0, side, 0.003),
					_side_point(span[1], y1, side, 0.003), _side_point(span[0], y1, side, 0.003)], Vector3(side, 0.1, 0.0))


func _front_details(b: MeshBuilder) -> void:
	_bumper(b, true)
	# Skid plate under the nose.
	b.quad("metal", Vector3(-0.5, -0.31, NOSE_Z - 0.04), Vector3(0.5, -0.31, NOSE_Z - 0.04),
			Vector3(0.5, -0.37, NOSE_Z + 0.5), Vector3(-0.5, -0.37, NOSE_Z + 0.5), Vector3(0.0, -1.0, -0.3))
	# Grille with three slim bars, and dark bezels the headlights sit in.
	_front_rect(b, "trim", -0.40, 0.40, 0.05, 0.26, 0.004)
	for y in [0.105, 0.155, 0.205]:
		_front_rect(b, "metal", -0.38, 0.38, y - 0.009, y + 0.009, 0.008)
	for side in [1.0, -1.0]:
		_front_rect(b, "trim", 0.445 * side, 0.815 * side, 0.10, 0.28, 0.004)
	# Dark cowl along the base of the windscreen.
	var r0 := _body_ring(-0.71)
	var r1 := _body_ring(WINDSHIELD_Z - 0.005)
	for side in [1.0, -1.0]:
		var lift := Vector3(0.0, 0.004, 0.0)
		b.quad("trim", _mx(r0[0], side) + lift, _mx(r0[1], side) + lift, _mx(r1[1], side) + lift, _mx(r1[0], side) + lift, Vector3.UP)


func _rear_details(b: MeshBuilder) -> void:
	_bumper(b, false)
	for side in [1.0, -1.0]:
		_rear_rect(b, "trim", 0.645 * side, 0.855 * side, 0.03, 0.355, 0.004)
	# Bracket the spare wheel hangs from.
	_box(b, "trim", Vector3(0.0, 0.13, _rear_point(0.0, 0.13, 0.0).z + 0.03), Vector3(0.14, 0.14, 0.06))


## A bumper across the nose or tail, its corners swept back round the body.
func _bumper(b: MeshBuilder, front: bool) -> void:
	var out := -1.0 if front else 1.0
	var face := NOSE_Z if front else TAIL_Z
	var top := -0.04 if front else -0.06
	# Cross-section as (distance out from the body, height).
	var profile := [Vector2(-0.06, top), Vector2(0.05, top - 0.01), Vector2(0.09, top - 0.07),
			Vector2(0.09, -0.24), Vector2(0.055, -0.31), Vector2(-0.06, -0.31)]
	var hints := [Vector3(0.0, 1.0, 0.2 * out), Vector3(0.0, 0.6, 0.8 * out), Vector3(0.0, 0.0, out),
			Vector3(0.0, -0.6, 0.8 * out), Vector3(0.0, -1.0, 0.0), Vector3(0.0, 0.0, -out)]
	var sections := []
	for x in [-0.90, -0.80, 0.80, 0.90]:
		var sweep := 0.07 if absf(x) > 0.85 else 0.0
		var section := []
		for p in profile:
			var reach: float = p.x - sweep if p.x > 0.0 else p.x
			section.append(Vector3(x, p.y, face + out * reach))
		sections.append(section)
	for i in 3:
		for k in profile.size():
			var k2 := (k + 1) % profile.size()
			b.quad("trim", sections[i][k], sections[i][k2], sections[i + 1][k2], sections[i + 1][k], hints[k])
	b.fan("trim", sections[0], Vector3(-1.0, 0.0, 0.0))
	b.fan("trim", sections[3], Vector3(1.0, 0.0, 0.0))


## Dark plastic flares round both wheel arches.
func _flares(b: MeshBuilder) -> void:
	var start := asin((SILL - ARCH_Y) / ARCH_RADIUS)
	# Cross-section as (x, distance from the arch centre).
	var section := [Vector2(0.86, ARCH_RADIUS + 0.06), Vector2(1.015, ARCH_RADIUS + 0.045),
			Vector2(1.02, ARCH_RADIUS - 0.005), Vector2(0.86, ARCH_RADIUS - 0.005)]
	for side in [1.0, -1.0]:
		for axle in [-AXLE_Z, AXLE_Z]:
			var previous := []
			for k in 9:
				var a := lerpf(start, PI - start, k / 8.0)
				# Fullest over the top of the wheel, tapering into the body at the ends.
				var fullness := 0.45 + 0.55 * (sin(a) - sin(start)) / (1.0 - sin(start))
				var ring := []
				for p in section:
					var x: float = 0.86 + (p.x - 0.86) * fullness
					var r: float = ARCH_RADIUS + (p.y - ARCH_RADIUS) * (0.6 + 0.4 * fullness)
					ring.append(Vector3(x * side, ARCH_Y + r * sin(a), axle - r * cos(a)))
				if k > 0:
					var mid := lerpf(start, PI - start, (k - 0.5) / 8.0)
					var radial := Vector3(0.0, sin(mid), -cos(mid))
					var hints := [radial + Vector3(side * 0.4, 0.0, 0.0), Vector3(side, 0.0, 0.0), -radial, Vector3(-side, 0.0, 0.0)]
					for j in 4:
						var j2 := (j + 1) % 4
						b.quad("trim", previous[j], ring[j], ring[j2], previous[j2], hints[j])
				previous = ring
				if k == 0:
					b.fan("trim", ring, Vector3(0.0, -cos(start), -sin(start)))
				elif k == 8:
					b.fan("trim", ring, Vector3(0.0, -cos(start), sin(start)))


func _side_details(b: MeshBuilder) -> void:
	for side in [1.0, -1.0]:
		# Side steps between the wheels.
		_box(b, "trim", Vector3(0.885 * side, -0.335, 0.0), Vector3(0.16, 0.05, 1.46))
		# Door handles.
		for z in [-0.12, 0.86]:
			_box(b, "trim", Vector3(0.878 * side, 0.29, z), Vector3(0.025, 0.022, 0.11))
		# Mirrors: body-coloured housing on a dark stalk, dark glass facing back.
		var turn := Basis(Vector3.UP, deg_to_rad(-8.0 * side))
		var housing := Vector3(0.96 * side, 0.54, -0.47)
		_box(b, "paint", housing, Vector3(0.17, 0.10, 0.075), turn)
		_box(b, "trim", Vector3(0.86 * side, 0.5, -0.47), Vector3(0.08, 0.03, 0.035))
		var back := housing + turn * Vector3(0.0, 0.0, 0.0395)
		b.quad("trim", back + turn * Vector3(-0.07, -0.038, 0.0), back + turn * Vector3(0.07, -0.038, 0.0),
				back + turn * Vector3(0.07, 0.038, 0.0), back + turn * Vector3(-0.07, 0.038, 0.0), turn * Vector3.BACK)
	# Door shut lines: thin dark strips following the body's facets.
	for z in [-0.60, 0.50, 1.33]:
		var ring := _body_ring(z)
		for side in [1.0, -1.0]:
			for k in [2, 3]:
				var p: Vector3 = ring[k]
				var q: Vector3 = ring[k + 1]
				var n := Vector3(p.y - q.y, q.x - p.x, 0.0).normalized() * 0.003
				var dz := Vector3(0.0, 0.0, 0.005)
				b.quad("trim", _mx(p + n - dz, side), _mx(q + n - dz, side), _mx(q + n + dz, side), _mx(p + n + dz, side), Vector3(side, 0.0, 0.0))


# --- Glass, roof rack and lights -----------------------------------------------------

func _build_glass() -> ArrayMesh:
	var b := MeshBuilder.new()
	var windscreen := _inset([Vector3(-DECK_W, CABIN_BASE, WINDSHIELD_Z), Vector3(DECK_W, CABIN_BASE, WINDSHIELD_Z),
			Vector3(ROOF_W, ROOF_Y, ROOF_FRONT_Z), Vector3(-ROOF_W, ROOF_Y, ROOF_FRONT_Z)], 0.075, 0.045, 0.06)
	b.fan("glass", _lift(windscreen, Vector3(0.0, 0.6, -0.8), 0.004), Vector3(0.0, 0.6, -0.8))
	var rear := _inset([Vector3(DECK_W, CABIN_BASE, REAR_GLASS_Z), Vector3(-DECK_W, CABIN_BASE, REAR_GLASS_Z),
			Vector3(-ROOF_W, ROOF_Y, ROOF_REAR_Z), Vector3(ROOF_W, ROOF_Y, ROOF_REAR_Z)], 0.07, 0.05, 0.05)
	b.fan("glass", _lift(rear, Vector3(0.0, 0.3, 1.0), 0.004), Vector3(0.0, 0.3, 1.0))
	for side in [1.0, -1.0]:
		for window in _side_windows():
			var points := []
			for p in window:
				points.append(_side_point(p.x, p.y, side, 0.004))
			b.fan("glass", points, Vector3(side, 0.1, 0.0))
	return b.commit(materials)


## Side windows as (z, y) outlines on the cabin side: front door, rear door, quarter.
func _side_windows() -> Array:
	var y0 := BELT + 0.05
	var y1 := ROOF_Y - 0.055
	return [
		[Vector2(_a_pillar_z(y0) + 0.08, y0), Vector2(0.44, y0), Vector2(0.44, y1), Vector2(_a_pillar_z(y1) + 0.08, y1)],
		[Vector2(0.56, y0), Vector2(1.30, y0), Vector2(1.30, y1), Vector2(0.56, y1)],
		[Vector2(1.38, y0), Vector2(_d_pillar_z(y0) - 0.09, y0), Vector2(_d_pillar_z(y1) - 0.09, y1), Vector2(1.38, y1)],
	]


func _a_pillar_z(y: float) -> float:
	return lerpf(WINDSHIELD_Z, ROOF_FRONT_Z, inverse_lerp(CABIN_BASE, ROOF_Y, y))


func _d_pillar_z(y: float) -> float:
	return lerpf(REAR_GLASS_Z, ROOF_REAR_Z, inverse_lerp(CABIN_BASE, ROOF_Y, y))


func _build_rack() -> ArrayMesh:
	var b := MeshBuilder.new()
	for side in [1.0, -1.0]:
		_box(b, "trim", Vector3(0.58 * side, ROOF_Y + 0.075, 0.75), Vector3(0.04, 0.035, 1.62))
		for z in [-0.02, 0.75, 1.52]:
			_box(b, "trim", Vector3(0.58 * side, ROOF_Y + 0.035, z), Vector3(0.05, 0.06, 0.06))
	for z in [0.15, 0.75, 1.35]:
		_box(b, "trim", Vector3(0.0, ROOF_Y + 0.08, z), Vector3(1.16, 0.025, 0.05))
	return b.commit(materials)


## One headlight lens, standing slightly proud of its bezel.
func _build_headlight(side: float) -> ArrayMesh:
	var b := MeshBuilder.new()
	var outline := [Vector2(0.48, 0.13), Vector2(0.765, 0.13), Vector2(0.79, 0.19),
			Vector2(0.765, 0.255), Vector2(0.48, 0.255), Vector2(0.462, 0.19)]
	_lens(b, "lamp", outline, side, true)
	return b.commit(materials)


func _build_taillights() -> ArrayMesh:
	var b := MeshBuilder.new()
	var outline := [Vector2(0.67, 0.05), Vector2(0.83, 0.05), Vector2(0.83, 0.33), Vector2(0.67, 0.33)]
	for side in [1.0, -1.0]:
		_lens(b, "tail", outline, side, false)
	return b.commit(materials)


func _lens(b: MeshBuilder, material: String, outline: Array, side: float, front: bool) -> void:
	var face := []
	var base := []
	var centre := Vector3.ZERO
	for p in outline:
		var x: float = p.x * side
		face.append(_front_point(x, p.y, 0.012) if front else _rear_point(x, p.y, 0.01))
		base.append(_front_point(x, p.y, 0.003) if front else _rear_point(x, p.y, 0.003))
		centre += face[face.size() - 1]
	centre /= outline.size()
	var normal := _front_normal() if front else _rear_normal()
	b.fan(material, face, normal)
	for i in outline.size():
		var i2 := (i + 1) % outline.size()
		var edge_mid: Vector3 = (face[i] + face[i2]) * 0.5
		b.quad(material, face[i], face[i2], base[i2], base[i], edge_mid - centre)


# --- Wheel -------------------------------------------------------------------------

## A chunky all-terrain tyre with alternating tread lugs, on a six-spoke rim.
## The rim faces +X; wheels on the left side turn it round.
func _build_wheel() -> ArrayMesh:
	var b := MeshBuilder.new()
	const N := 16
	const TREAD := 0.13
	const LUG := 0.42
	const GROOVE := 0.398
	var shoulder := Vector2(0.17, 0.37)
	var bead := Vector2(0.155, 0.275)
	for k in N:
		var a0 := TAU * k / N
		var a1 := TAU * (k + 1) / N
		var mid := (a0 + a1) * 0.5
		var radial := Vector3(0.0, cos(mid), sin(mid))
		var lug := k % 2 == 0
		var r := LUG if lug else GROOVE
		b.quad("rubber", _wp(-TREAD, r, a0), _wp(TREAD, r, a0), _wp(TREAD, r, a1), _wp(-TREAD, r, a1), radial)
		for s in [1.0, -1.0]:
			b.quad("rubber", _wp(TREAD * s, r, a0), _wp(shoulder.x * s, shoulder.y, a0),
					_wp(shoulder.x * s, shoulder.y, a1), _wp(TREAD * s, r, a1), radial + Vector3(s, 0.0, 0.0))
			b.quad("rubber", _wp(shoulder.x * s, shoulder.y, a0), _wp(bead.x * s, bead.y, a0),
					_wp(bead.x * s, bead.y, a1), _wp(shoulder.x * s, shoulder.y, a1), Vector3(s, 0.0, 0.0) + radial * 0.3)
		# The step down from a lug into the groove next to it.
		var next := GROOVE if lug else LUG
		var tangent := Vector3(0.0, -sin(a1), cos(a1))
		var facing := tangent if lug else -tangent
		b.quad("rubber", _wp(-TREAD, r, a1), _wp(TREAD, r, a1), _wp(TREAD, next, a1), _wp(-TREAD, next, a1), facing)
		for s in [1.0, -1.0]:
			b.tri("rubber", _wp(TREAD * s, r, a1), _wp(TREAD * s, next, a1), _wp(shoulder.x * s, shoulder.y, a1), facing)

	# Rim: a flange, a dished face, and a dark recess the spokes stand out of.
	var flange := Vector2(0.162, 0.262)
	var dish := Vector2(0.118, 0.212)
	const RECESS := 0.08
	for k in N:
		var a0 := TAU * k / N
		var a1 := TAU * (k + 1) / N
		var radial := Vector3(0.0, cos((a0 + a1) * 0.5), sin((a0 + a1) * 0.5))
		b.quad("rim", _wp(bead.x, bead.y, a0), _wp(flange.x, flange.y, a0), _wp(flange.x, flange.y, a1), _wp(bead.x, bead.y, a1), Vector3.RIGHT)
		b.quad("rim", _wp(flange.x, flange.y, a0), _wp(dish.x, dish.y, a0), _wp(dish.x, dish.y, a1), _wp(flange.x, flange.y, a1), Vector3.RIGHT - radial * 0.3)
		b.quad("rim", _wp(dish.x, dish.y, a0), _wp(RECESS, dish.y, a0), _wp(RECESS, dish.y, a1), _wp(dish.x, dish.y, a1), -radial)
		b.tri("rubber", Vector3(RECESS, 0.0, 0.0), _wp(RECESS, dish.y, a0), _wp(RECESS, dish.y, a1), Vector3.RIGHT)
		b.tri("rubber", Vector3(-bead.x, 0.0, 0.0), _wp(-bead.x, bead.y, a0), _wp(-bead.x, bead.y, a1), Vector3.LEFT)
	for s in 6:
		var a := TAU * s / 6.0
		var top := [_wp(0.128, 0.07, a - 0.4), _wp(0.128, 0.205, a - 0.12), _wp(0.128, 0.205, a + 0.12), _wp(0.128, 0.07, a + 0.4)]
		var floor := [_wp(RECESS, 0.07, a - 0.4), _wp(RECESS, 0.205, a - 0.12), _wp(RECESS, 0.205, a + 0.12), _wp(RECESS, 0.07, a + 0.4)]
		b.fan("rim", top, Vector3.RIGHT)
		var centre := _wp(0.128, 0.14, a)
		for i in 4:
			var i2 := (i + 1) % 4
			var out: Vector3 = (top[i] + top[i2]) * 0.5 - centre
			out.x = 0.0
			b.quad("rim", top[i], top[i2], floor[i2], floor[i], out)
	# Hub: a hexagonal boss with a shallow point.
	for i in 6:
		var a0 := TAU * i / 6.0 + TAU / 12.0
		var a1 := a0 + TAU / 6.0
		var radial := Vector3(0.0, cos(a0 + TAU / 12.0), sin(a0 + TAU / 12.0))
		b.quad("rim", _wp(RECESS, 0.075, a0), _wp(0.14, 0.075, a0), _wp(0.14, 0.075, a1), _wp(RECESS, 0.075, a1), radial)
		b.tri("rim", _wp(0.14, 0.075, a0), Vector3(0.158, 0.0, 0.0), _wp(0.14, 0.075, a1), Vector3.RIGHT + radial * 0.3)
	return b.commit(materials)


## A point on a wheel: `x` across the tyre, `r` from the axle, at angle `a`.
func _wp(x: float, r: float, a: float) -> Vector3:
	return Vector3(x, r * cos(a), r * sin(a))


# --- Helpers -----------------------------------------------------------------------

## Mirrors a point (or direction) to the left side when side is -1.
func _mx(v: Vector3, side: float) -> Vector3:
	return Vector3(v.x * side, v.y, v.z)


## A point on the cabin's (sloping) side at (z, y), lifted off it by `lift`.
func _side_point(z: float, y: float, side: float, lift: float) -> Vector3:
	var x := lerpf(DECK_W, ROOF_W, inverse_lerp(CABIN_BASE, ROOF_Y, y))
	var normal := Vector3(ROOF_Y - CABIN_BASE, DECK_W - ROOF_W, 0.0).normalized()
	return _mx(Vector3(x, y, z) + normal * lift, side)


func _front_normal() -> Vector3:
	return Vector3(0.0, RAKE, -(HOOD_FRONT - SILL)).normalized()


func _rear_normal() -> Vector3:
	return Vector3(0.0, RAKE, BELT - SILL).normalized()


## A point on the raked front fascia at (x, y), lifted off it by `lift`.
func _front_point(x: float, y: float, lift: float) -> Vector3:
	var t := clampf((y - SILL) / (HOOD_FRONT - SILL), 0.0, 1.0)
	return Vector3(x, y, NOSE_Z + RAKE * t) + _front_normal() * lift


## A point on the raked tailgate at (x, y), lifted off it by `lift`.
func _rear_point(x: float, y: float, lift: float) -> Vector3:
	var t := clampf((y - SILL) / (BELT - SILL), 0.0, 1.0)
	return Vector3(x, y, TAIL_Z - RAKE * t) + _rear_normal() * lift


func _front_rect(b: MeshBuilder, material: String, x0: float, x1: float, y0: float, y1: float, lift: float) -> void:
	b.quad(material, _front_point(x0, y0, lift), _front_point(x1, y0, lift), _front_point(x1, y1, lift), _front_point(x0, y1, lift), _front_normal())


func _rear_rect(b: MeshBuilder, material: String, x0: float, x1: float, y0: float, y1: float, lift: float) -> void:
	b.quad(material, _rear_point(x0, y0, lift), _rear_point(x1, y0, lift), _rear_point(x1, y1, lift), _rear_point(x0, y1, lift), _rear_normal())


## Shrinks a quad [bottom-left, bottom-right, top-right, top-left] inside its frame.
func _inset(quad: Array, side: float, bottom: float, top: float) -> Array:
	var a: Vector3 = quad[0]
	var b: Vector3 = quad[1]
	var c: Vector3 = quad[2]
	var d: Vector3 = quad[3]
	var height := ((a + b) * 0.5).distance_to((c + d) * 0.5)
	var lo := bottom / height
	var hi := 1.0 - top / height
	var a2 := a.lerp(d, lo)
	var b2 := b.lerp(c, lo)
	var d2 := a.lerp(d, hi)
	var c2 := b.lerp(c, hi)
	var u0 := side / a2.distance_to(b2)
	var u1 := side / d2.distance_to(c2)
	return [a2.lerp(b2, u0), b2.lerp(a2, u0), c2.lerp(d2, u1), d2.lerp(c2, u1)]


## Moves a flat polygon off its surface by `distance`, along its own normal.
func _lift(points: Array, roughly: Vector3, distance: float) -> Array:
	var a: Vector3 = points[0]
	var b: Vector3 = points[1]
	var c: Vector3 = points[2]
	var normal := (c - a).cross(b - a).normalized()
	if normal.dot(roughly) < 0.0:
		normal = -normal
	var lifted := []
	for p in points:
		lifted.append(p + normal * distance)
	return lifted


func _box(b: MeshBuilder, material: String, centre: Vector3, size: Vector3, basis := Basis.IDENTITY) -> void:
	var h := size * 0.5
	var faces := [
		[Vector3.RIGHT, Vector3(1, -1, -1), Vector3(1, 1, -1), Vector3(1, 1, 1), Vector3(1, -1, 1)],
		[Vector3.LEFT, Vector3(-1, -1, -1), Vector3(-1, -1, 1), Vector3(-1, 1, 1), Vector3(-1, 1, -1)],
		[Vector3.UP, Vector3(-1, 1, -1), Vector3(-1, 1, 1), Vector3(1, 1, 1), Vector3(1, 1, -1)],
		[Vector3.DOWN, Vector3(-1, -1, -1), Vector3(1, -1, -1), Vector3(1, -1, 1), Vector3(-1, -1, 1)],
		[Vector3.BACK, Vector3(-1, -1, 1), Vector3(1, -1, 1), Vector3(1, 1, 1), Vector3(-1, 1, 1)],
		[Vector3.FORWARD, Vector3(-1, -1, -1), Vector3(-1, 1, -1), Vector3(1, 1, -1), Vector3(1, -1, -1)],
	]
	for f in faces:
		var corners := []
		for i in range(1, 5):
			var unit: Vector3 = f[i]
			corners.append(centre + basis * (unit * h))
		b.quad(material, corners[0], corners[1], corners[2], corners[3], basis * f[0])


## Collects flat-shaded triangles per material and turns them into one mesh.
class MeshBuilder:
	var _tools := {}
	var _order: Array[String] = []

	## Adds a triangle facing roughly `outward` (the winding is fixed to match).
	func tri(material: String, a: Vector3, b: Vector3, c: Vector3, outward: Vector3) -> void:
		var normal := (c - a).cross(b - a)
		if normal.length_squared() < 1e-12:
			return
		normal = normal.normalized()
		if normal.dot(outward) < 0.0:
			var swap := b
			b = c
			c = swap
			normal = -normal
		var st := _tool(material)
		st.set_normal(normal)
		st.add_vertex(a)
		st.add_vertex(b)
		st.add_vertex(c)

	## A quad given as four corners in order round its edge.
	func quad(material: String, a: Vector3, b: Vector3, c: Vector3, d: Vector3, outward: Vector3) -> void:
		tri(material, a, b, c, outward)
		tri(material, a, c, d, outward)

	## A convex polygon.
	func fan(material: String, points: Array, outward: Vector3) -> void:
		for i in range(1, points.size() - 1):
			tri(material, points[0], points[i], points[i + 1], outward)

	func commit(materials: Dictionary) -> ArrayMesh:
		var mesh := ArrayMesh.new()
		for name in _order:
			var st: SurfaceTool = _tools[name]
			st.index()
			st.set_material(materials[name])
			st.commit(mesh)
		return mesh

	func _tool(material: String) -> SurfaceTool:
		if not _tools.has(material):
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			_tools[material] = st
			_order.append(material)
		return _tools[material]
