shader_type spatial;
render_mode world_vertex_coords, cull_back;

// Tire rubber. Where a tire presses on the ground its underside goes flat and
// its sides bulge, more so the less air is in it. The wheel mesh keeps turning
// through that shape, so it's worked out here from where the ground is rather
// than built into the mesh.

uniform vec3 albedo : source_color = vec3(0.11);
uniform float roughness = 0.95;
uniform float radius = 0.42;
uniform float bulge = 0.75;   // How far the sides push out for every metre pressed in.
// Which way the ground is from the axle (world space), and how far the tire is
// pressed in there (m).
instance uniform vec4 contact = vec4(0.0, -1.0, 0.0, 0.0);

void vertex() {
	if (contact.w > 0.0005) {
		vec3 axle = normalize(MODEL_MATRIX[0].xyz);
		vec3 down = contact.xyz;
		vec3 p = VERTEX - NODE_POSITION_WORLD;
		float across = dot(p, axle);
		float from_axle = length(p - axle * across);
		float depth = dot(p, down);
		// How close to straight down this point is.
		float low = smoothstep(0.72, 1.0, depth / max(from_axle, 0.001));
		float side = clamp((from_axle - 0.272) / 0.053, 0.0, 1.0) * (1.0 - 0.75 * smoothstep(0.37, 0.415, from_axle));
		p += axle * sign(across) * side * low * contact.w * bulge;
		p -= down * max(depth - (radius - contact.w), 0.0);
		VERTEX = NODE_POSITION_WORLD + p;
	}
}

void fragment() {
	ALBEDO = albedo;
	ROUGHNESS = roughness;
	SPECULAR = 0.4;
}
