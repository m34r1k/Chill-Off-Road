class_name PropLibrary
## Builds the low-poly meshes and collision shapes for everything scattered
## around the world. Most props come in a few variants with different
## silhouettes; each is built once and shared by every chunk (MultiMesh).
## Call warm_up() on the main thread before chunks start using it.

const TRUNK := Color(0.36, 0.26, 0.19)
const TWIG := Color(0.42, 0.34, 0.25)
const PINE_DARK := Color(0.18, 0.31, 0.22)
const PINE_MID := Color(0.22, 0.36, 0.25)
const PINE_LIGHT := Color(0.27, 0.41, 0.28)
const LEAF_GREEN := Color(0.35, 0.5, 0.27)
const AUTUMN_ORANGE := Color(0.74, 0.46, 0.24)
const AUTUMN_RED := Color(0.6, 0.28, 0.21)
const AUTUMN_YELLOW := Color(0.78, 0.64, 0.33)
const BUSH_GREEN := Color(0.3, 0.45, 0.24)
const DRY_BRUSH := Color(0.58, 0.49, 0.32)
const CACTUS_GREEN := Color(0.33, 0.47, 0.3)
const REED_GREEN := Color(0.38, 0.45, 0.24)
const REED_DRY := Color(0.62, 0.55, 0.35)
const REED_HEAD := Color(0.33, 0.21, 0.13)
const STONE := Color(0.52, 0.51, 0.48)
const RED_STONE := Color(0.66, 0.41, 0.3)

## How many different shapes each prop comes in (1 if not listed).
const VARIANTS := {
	WorldGen.Prop.PINE: 3,
	WorldGen.Prop.ROUND_TREE: 2,
	WorldGen.Prop.AUTUMN_ORANGE: 2,
	WorldGen.Prop.AUTUMN_RED: 2,
	WorldGen.Prop.AUTUMN_YELLOW: 2,
	WorldGen.Prop.BUSH: 2,
	WorldGen.Prop.CACTUS: 2,
	WorldGen.Prop.DRY_SHRUB: 2,
	WorldGen.Prop.ROCK: 3,
	WorldGen.Prop.RED_ROCK: 3,
	WorldGen.Prop.REEDS: 2,
}

## Props further than this (m) fade out, so small things don't cost much far away.
const DRAW_DISTANCE := {
	WorldGen.Prop.FLOWERS: 90.0,
	WorldGen.Prop.BUSH: 180.0,
	WorldGen.Prop.REEDS: 170.0,
	WorldGen.Prop.DRY_SHRUB: 160.0,
	WorldGen.Prop.ROCK: 300.0,
	WorldGen.Prop.RED_ROCK: 320.0,
}

static var _meshes := {}
static var _collisions := {}
static var _material: StandardMaterial3D


static func variants(prop: int) -> int:
	return VARIANTS.get(prop, 1)


static func warm_up() -> void:
	for prop in WorldGen.Prop.values():
		for variant in variants(prop):
			mesh(prop, variant)
			collision(prop, variant)


static func mesh(prop: int, variant := 0) -> ArrayMesh:
	var key := Vector2i(prop, variant)
	if not _meshes.has(key):
		_meshes[key] = _build_mesh(prop, variant)
	return _meshes[key]


## [Shape3D, Transform3D offset] for props you can bump into, or [] for none.
static func collision(prop: int, variant := 0) -> Array:
	var key := Vector2i(prop, variant)
	if not _collisions.has(key):
		_collisions[key] = _build_collision(prop, variant)
	return _collisions[key]


static func draw_distance(prop: int) -> float:
	return DRAW_DISTANCE.get(prop, 0.0)


static func _build_mesh(prop: int, variant: int) -> ArrayMesh:
	if _material == null:
		_material = LowPoly.vertex_color_material()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	match prop:
		WorldGen.Prop.PINE:
			_pine(st, variant)
		WorldGen.Prop.ROUND_TREE:
			_broadleaf(st, LEAF_GREEN, variant)
		WorldGen.Prop.AUTUMN_ORANGE:
			_broadleaf(st, AUTUMN_ORANGE, variant)
		WorldGen.Prop.AUTUMN_RED:
			_broadleaf(st, AUTUMN_RED, variant)
		WorldGen.Prop.AUTUMN_YELLOW:
			_broadleaf(st, AUTUMN_YELLOW, variant)
		WorldGen.Prop.BUSH:
			_bush(st, variant)
		WorldGen.Prop.CACTUS:
			_cactus(st, variant)
		WorldGen.Prop.DRY_SHRUB:
			_dry_shrub(st, variant)
		WorldGen.Prop.ROCK:
			_rock(st, STONE, variant)
		WorldGen.Prop.RED_ROCK:
			_rock(st, RED_STONE, variant)
		WorldGen.Prop.FLOWERS:
			_flowers(st)
		WorldGen.Prop.REEDS:
			_reeds(st, variant)
	var result := st.commit()
	result.surface_set_material(0, _material)
	return result


static func _build_collision(prop: int, variant: int) -> Array:
	match prop:
		WorldGen.Prop.PINE, WorldGen.Prop.ROUND_TREE, WorldGen.Prop.AUTUMN_ORANGE, WorldGen.Prop.AUTUMN_RED, WorldGen.Prop.AUTUMN_YELLOW:
			var trunk := CylinderShape3D.new()
			trunk.radius = 0.28
			trunk.height = 3.0
			return [trunk, Transform3D(Basis.IDENTITY, Vector3(0, 1.5, 0))]
		WorldGen.Prop.CACTUS:
			var column := CylinderShape3D.new()
			column.radius = 0.3
			column.height = 2.4
			return [column, Transform3D(Basis.IDENTITY, Vector3(0, 1.2, 0))]
		WorldGen.Prop.ROCK, WorldGen.Prop.RED_ROCK:
			# The main rock of the variant, as a convex hull matching its facets.
			var part: Array = _rock_parts(variant)[0]
			var points := PackedVector3Array()
			for tri in _rock_triangles(part[1]):
				for p in tri:
					points.append(part[0] * p)
			var hull := ConvexPolygonShape3D.new()
			hull.points = points
			return [hull, Transform3D.IDENTITY]
	return []


# --- Trees -------------------------------------------------------------------------

## Conifers: stacked cones, each tier nudged and turned a little so no two
## silhouettes line up. 0 = spruce, 1 = slender fir, 2 = broad and windswept.
static func _pine(st: SurfaceTool, variant: int) -> void:
	var trunk := [0.17, 1.2]
	var tiers := [[1.35, 1.55, 1.55], [1.1, 1.45, 2.35], [0.85, 1.3, 3.1], [0.55, 1.15, 3.8]]  # [radius, height, centre y]
	var lean := Vector3.ZERO
	match variant:
		1:
			trunk = [0.14, 1.6]
			tiers = [[1.0, 1.3, 1.75], [0.86, 1.25, 2.45], [0.7, 1.2, 3.1], [0.55, 1.1, 3.75], [0.36, 1.0, 4.35]]
		2:
			trunk = [0.19, 1.0]
			tiers = [[1.5, 1.5, 1.45], [1.15, 1.4, 2.25], [0.75, 1.3, 3.0]]
			lean = Vector3(0.22, 0.0, 0.08)
	_cylinder(st, trunk[0] * 0.75, trunk[0], trunk[1], 6, Vector3(0, trunk[1] * 0.5, 0), TRUNK, 0.08)
	for i in tiers.size():
		var tier: Array = tiers[i]
		var t := float(i) / (tiers.size() - 1)
		var nudge := Vector3(sin(i * 2.4 + variant), 0.0, cos(i * 1.7 + variant)) * 0.07
		var color := PINE_LIGHT if i == tiers.size() - 1 else (PINE_DARK if i % 2 == 0 else PINE_MID)
		_cylinder(st, 0.0, tier[0], tier[1], 7, Vector3(0, tier[2], 0) + lean * t + nudge, color, 0.14,
				Vector3(0.0, i * 0.55 + variant, 0.0))


## Broadleaf trees: a forked trunk and an asymmetric crown of a few clumps.
static func _broadleaf(st: SurfaceTool, leaves: Color, variant: int) -> void:
	if variant == 0:
		_cylinder(st, 0.13, 0.2, 2.1, 6, Vector3(0, 1.05, 0), TRUNK, 0.08)
		_cylinder(st, 0.05, 0.09, 1.0, 5, Vector3(0.3, 2.15, 0.12), TRUNK, 0.06, Vector3(0.25, 0.0, -0.6))
		_blob(st, Vector3(0.05, 2.85, 0.0), Vector3(2.4, 1.9, 2.3), leaves.darkened(0.07))
		_blob(st, Vector3(0.75, 3.35, 0.35), Vector3(1.55, 1.3, 1.5), leaves)
		_blob(st, Vector3(-0.62, 3.25, -0.45), Vector3(1.25, 1.05, 1.25), leaves.lightened(0.06))
	else:
		_cylinder(st, 0.12, 0.19, 2.5, 6, Vector3(0, 1.25, 0), TRUNK, 0.08)
		_cylinder(st, 0.05, 0.08, 0.9, 5, Vector3(-0.25, 2.45, -0.1), TRUNK, 0.06, Vector3(-0.2, 0.0, 0.55))
		_blob(st, Vector3(0.1, 3.1, 0.05), Vector3(2.0, 2.3, 1.9), leaves.darkened(0.06))
		_blob(st, Vector3(-0.25, 4.0, -0.1), Vector3(1.35, 1.25, 1.3), leaves.lightened(0.05))
		_blob(st, Vector3(0.6, 2.7, -0.5), Vector3(1.0, 0.9, 1.0), leaves)


# --- Shrubs and cacti --------------------------------------------------------------

static func _bush(st: SurfaceTool, variant: int) -> void:
	if variant == 0:
		_blob(st, Vector3(0, 0.32, 0), Vector3(0.9, 0.6, 0.85), BUSH_GREEN.darkened(0.06), 5, 3)
		_blob(st, Vector3(0.38, 0.27, 0.22), Vector3(0.6, 0.48, 0.6), BUSH_GREEN, 5, 3)
		_blob(st, Vector3(-0.3, 0.24, -0.25), Vector3(0.55, 0.42, 0.5), BUSH_GREEN.lightened(0.05), 5, 3)
	else:
		_blob(st, Vector3(0, 0.3, 0), Vector3(1.0, 0.55, 0.8), BUSH_GREEN.darkened(0.04), 5, 3)
		_blob(st, Vector3(-0.35, 0.36, 0.15), Vector3(0.55, 0.5, 0.55), BUSH_GREEN.lightened(0.05), 5, 3)


static func _dry_shrub(st: SurfaceTool, variant: int) -> void:
	var flip := 1.0 if variant == 0 else -1.0
	_blob(st, Vector3(0, 0.22, 0), Vector3(0.65, 0.38, 0.6), DRY_BRUSH, 5, 3)
	_blob(st, Vector3(0.22 * flip, 0.2, -0.18), Vector3(0.38, 0.3, 0.38), DRY_BRUSH.lightened(0.06), 5, 3)
	# A few bare twigs poking out.
	for i in 3:
		var a := i * 2.1 + variant
		_cylinder(st, 0.008, 0.018, 0.42, 4, Vector3(cos(a) * 0.22, 0.42, sin(a) * 0.22), TWIG, 0.0,
				Vector3(sin(a) * 0.5, 0.0, -cos(a) * 0.5))


## Columnar cacti with arms that turn upward at an elbow.
static func _cactus(st: SurfaceTool, variant: int) -> void:
	var green := CACTUS_GREEN
	var height := 2.6 if variant == 0 else 2.0
	_cylinder(st, 0.22, 0.27, height, 7, Vector3(0, height * 0.5, 0), green, 0.05)
	_cylinder(st, 0.0, 0.22, 0.22, 7, Vector3(0, height + 0.11, 0), green.lightened(0.05), 0.04)
	var arms := [[1.0, 1.0, 0.45, 0.85]] if variant == 1 else [[1.0, 1.05, 0.42, 0.85], [-1.0, 1.45, 0.34, 0.6]]
	for arm in arms:
		var s: float = arm[0]
		var y: float = arm[1]
		var reach: float = arm[2]
		var rise: float = arm[3]
		_cylinder(st, 0.12, 0.12, reach, 6, Vector3(s * (0.16 + reach * 0.5), y, 0), green, 0.04, Vector3(0, 0, PI / 2))
		_cylinder(st, 0.11, 0.13, rise, 6, Vector3(s * (0.2 + reach), y + rise * 0.5 - 0.05, 0), green, 0.04)
		_cylinder(st, 0.0, 0.11, 0.14, 6, Vector3(s * (0.2 + reach), y + rise + 0.02, 0), green.lightened(0.05), 0.04)


static func _flowers(st: SurfaceTool) -> void:
	# A little patch of leaves with soft, flat-faced blossoms on short stems.
	var petals := [Color(0.95, 0.94, 0.9), Color(0.92, 0.8, 0.36), Color(0.88, 0.6, 0.68), Color(0.68, 0.62, 0.86)]
	var spots := [Vector3(0, 0, 0), Vector3(0.35, 0, 0.2), Vector3(-0.3, 0, 0.25), Vector3(0.1, 0, -0.35), Vector3(-0.25, 0, -0.2)]
	_blob(st, Vector3(0, 0.04, 0), Vector3(0.9, 0.14, 0.8), Color(0.32, 0.48, 0.25))
	for i in spots.size():
		var stem := 0.16 + 0.05 * (i % 3)
		_cylinder(st, 0.015, 0.015, stem, 4, spots[i] + Vector3(0, stem * 0.5, 0), Color(0.3, 0.46, 0.24), 0.0)
		_cylinder(st, 0.1, 0.07, 0.04, 6, spots[i] + Vector3(0, stem, 0), petals[i % petals.size()], 0.0)
		_cylinder(st, 0.035, 0.035, 0.05, 5, spots[i] + Vector3(0, stem + 0.02, 0), Color(0.92, 0.74, 0.27), 0.0)


## A stand of reeds: thin blades that lean apart, and a few with a brown head on top.
static func _reeds(st: SurfaceTool, variant: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 40 + variant
	for i in 15 + variant * 5:
		var turn := rng.randf() * TAU
		var away := sqrt(rng.randf()) * (0.55 + 0.2 * variant)
		var foot := Vector3(cos(turn) * away, -0.45, sin(turn) * away * 0.75)
		var tall := rng.randf_range(0.95, 1.65)
		var lean := Vector3(cos(turn), 0.0, sin(turn)) * rng.randf_range(0.05, 0.3) + Vector3(0.08, 0.0, 0.0)
		var tip := foot + Vector3(0.0, tall, 0.0) + lean * tall
		var color := REED_GREEN.lerp(REED_DRY, rng.randf() * 0.75)
		if i % 4 == 0:
			_stalk(st, foot, tip, 0.012, color.lightened(0.05))
			_stalk(st, tip - (tip - foot).normalized() * 0.2, tip, 0.032, REED_HEAD)
			continue
		# A blade: two thin facets that bend over at the top.
		var wide := Vector3(-sin(turn + 0.6), 0.0, cos(turn + 0.6)) * 0.028
		var mid := foot.lerp(tip, 0.6) - lean * 0.12 * tall
		for way: float in [1.0, -1.0]:
			var out := Vector3(cos(turn), 0.4, sin(turn)) * way
			LowPoly.add_triangle(st, foot - wide, foot + wide, mid + wide, color.darkened(0.06), out)
			LowPoly.add_triangle(st, foot - wide, mid + wide, mid - wide, color.darkened(0.06), out)
			LowPoly.add_triangle(st, mid - wide, mid + wide, tip, color.lightened(0.05), out)


static func _stalk(st: SurfaceTool, from: Vector3, to: Vector3, thick: float, color: Color) -> void:
	var up := (to - from).normalized()
	var side := up.cross(Vector3.FORWARD).normalized()
	_cylinder(st, thick, thick, from.distance_to(to), 5, (from + to) * 0.5, color, 0.0, Basis(side, up, side.cross(up)).get_euler())


# --- Rocks -------------------------------------------------------------------------

## Angular rocks: a coarse sphere pushed in and out per vertex, then cut flat
## on the bottom and top so the facets read like split stone.
## 0 = boulder, 1 = standing slab, 2 = a boulder with two small stones.
static func _rock(st: SurfaceTool, color: Color, variant: int) -> void:
	for part in _rock_parts(variant):
		var xform: Transform3D = part[0]
		for tri in _rock_triangles(part[1]):
			var a: Vector3 = xform * tri[0]
			var b: Vector3 = xform * tri[1]
			var c: Vector3 = xform * tri[2]
			var centre := (a + b + c) / 3.0
			var normal := (c - a).cross(b - a).normalized()
			# Weathered, paler tops; a gentle face-to-face variation everywhere.
			var k := 0.94 + float(absi(hash(centre.snapped(Vector3.ONE * 0.01))) % 1000) / 1000.0 * 0.12
			var face := Color(color.r * k, color.g * k, color.b * k)
			if absf(normal.y) > 0.55:
				face = face.lightened(0.07)
			LowPoly.add_triangle(st, a, b, c, face, centre - xform.origin)


## [placement, seed] for each stone in a rock variant.
static func _rock_parts(variant: int) -> Array:
	match variant:
		1:
			return [[Transform3D(Basis(Vector3.BACK, 0.12) * Basis.from_scale(Vector3(0.75, 1.15, 0.6)), Vector3(0, 0.38, 0)), 2]]
		2:
			return [
				[Transform3D(Basis.from_scale(Vector3(0.95, 0.66, 0.9)), Vector3(0, 0.18, 0)), 3],
				[Transform3D(Basis.from_scale(Vector3(0.45, 0.36, 0.42)), Vector3(0.72, 0.08, 0.35)), 4],
				[Transform3D(Basis.from_scale(Vector3(0.36, 0.3, 0.38)), Vector3(-0.56, 0.06, 0.5)), 5],
			]
	return [[Transform3D(Basis.from_scale(Vector3(1.15, 0.72, 1.0)), Vector3(0, 0.2, 0)), 1]]


static func _rock_triangles(seed_value: int) -> Array:
	var sphere := SphereMesh.new()
	sphere.radius = 0.5
	sphere.height = 1.0
	sphere.radial_segments = 6
	sphere.rings = 3
	var arrays := sphere.get_mesh_arrays()
	var source: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var turn := Basis(Vector3.UP, seed_value * 1.37) * Basis(Vector3.RIGHT, seed_value * 0.61)
	var shaped := PackedVector3Array()
	for v in source:
		# Copies of a vertex along the sphere's seam get the same push.
		var key := Vector4i(roundi(v.x * 1000.0), roundi(v.y * 1000.0), roundi(v.z * 1000.0), seed_value)
		var k := float(absi(hash(key)) % 1000) / 1000.0
		var p := turn * v * (0.78 + 0.45 * k)
		p.y = clampf(p.y, -0.16, 0.3)
		shaped.append(p)
	var triangles := []
	for i in range(0, indices.size(), 3):
		triangles.append([shaped[indices[i]], shaped[indices[i + 1]], shaped[indices[i + 2]]])
	return triangles


# --- Building blocks ---------------------------------------------------------------

static func _cylinder(st: SurfaceTool, top: float, bottom: float, height: float, sides: int, center: Vector3,
		color: Color, wobble := 0.12, rotation := Vector3.ZERO) -> void:
	var shape := CylinderMesh.new()
	shape.top_radius = top
	shape.bottom_radius = bottom
	shape.height = height
	shape.radial_segments = sides
	shape.rings = 1
	LowPoly.add_part(st, shape, Transform3D(Basis.from_euler(rotation), center), color, wobble)


static func _blob(st: SurfaceTool, center: Vector3, size: Vector3, color: Color, sides := 6, rings := 4) -> void:
	var shape := SphereMesh.new()
	shape.radius = 0.5
	shape.height = 1.0
	shape.radial_segments = sides
	shape.rings = rings
	LowPoly.add_part(st, shape, Transform3D(Basis.from_scale(size), center), color, 0.3)
