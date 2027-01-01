class_name LowPoly
## Helpers for building flat-shaded, vertex-coloured meshes: the low-poly look.
## Every triangle gets its own normal, so faces read as crisp facets.


## Adds one triangle. If `outward` is given, the winding is fixed so the face
## points that way (Godot draws clockwise triangles as front faces).
static func add_triangle(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, color: Color, outward := Vector3.ZERO) -> void:
	var normal := (c - a).cross(b - a)
	if normal.length_squared() < 1e-12:
		return
	normal = normal.normalized()
	if outward != Vector3.ZERO and normal.dot(outward) < 0.0:
		var swap := b
		b = c
		c = swap
		normal = -normal
	st.set_color(color)
	st.set_normal(normal)
	st.add_vertex(a)
	st.add_vertex(b)
	st.add_vertex(c)


## Adds a primitive shape (cylinder, cone, sphere...) as flat-shaded facets.
## `wobble` pushes each vertex in or out a little so shapes look hand-made;
## vertices at the same spot move together, so the surface never cracks.
static func add_part(st: SurfaceTool, primitive: PrimitiveMesh, xform: Transform3D, color: Color, wobble := 0.0) -> void:
	for tri in part_triangles(primitive, xform, wobble):
		add_triangle(st, tri[0], tri[1], tri[2], color, (tri[0] + tri[1] + tri[2]) / 3.0 - xform.origin)


## The triangles of a primitive after transforming and wobbling, as [a, b, c] arrays.
static func part_triangles(primitive: PrimitiveMesh, xform: Transform3D, wobble := 0.0) -> Array:
	var arrays := primitive.get_mesh_arrays()
	var source: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var triangles := []
	for i in range(0, indices.size(), 3):
		triangles.append([
			xform * _wobbled(source[indices[i]], wobble),
			xform * _wobbled(source[indices[i + 1]], wobble),
			xform * _wobbled(source[indices[i + 2]], wobble),
		])
	return triangles


static func _wobbled(p: Vector3, amount: float) -> Vector3:
	if amount == 0.0:
		return p
	var k := float(absi(hash(p.snapped(Vector3.ONE * 0.001))) % 1000) / 1000.0
	return p * (1.0 + (k - 0.5) * amount)


static func vertex_color_material() -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	material.roughness = 1.0
	return material


## Small per-face brightness wobble so flat areas don't look plastic.
static func vary(color: Color, rng: RandomNumberGenerator, amount := 0.04) -> Color:
	var k := 1.0 + rng.randf_range(-amount, amount)
	return Color(color.r * k, color.g * k, color.b * k)
