shader_type spatial;
render_mode skip_vertex_transform, cull_back;

// Tyre ruts pressed into soft ground (see terrain_deform.gd). They lie right
// on the terrain, so like a decal they are nudged a few centimetres toward
// the camera (a little more far away, where depth is less precise) and
// always draw on top of the ground beneath them. Moving a point along its
// own view ray leaves it in the same place on screen.

uniform float bias = 0.05;
uniform float bias_per_metre = 0.002;
// Overlapping ruts get slightly different nudges so one always wins cleanly
// instead of flickering.
instance uniform float layer = 0.0;

vec3 srgb_to_linear(vec3 c) {
	return mix(pow((c + 0.055) / 1.055, vec3(2.4)), c / 12.92, lessThan(c, vec3(0.04045)));
}

void vertex() {
	VERTEX = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	NORMAL = normalize((MODELVIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	float dist = max(length(VERTEX), 0.001);
	float pull = min(bias + layer * 0.004 + dist * bias_per_metre, dist * 0.5);
	VERTEX -= VERTEX / dist * pull;
}

void fragment() {
	// Vertex colours match the terrain's (sRGB); alpha is how wet it looks.
	ALBEDO = srgb_to_linear(COLOR.rgb);
	ROUGHNESS = mix(1.0, 0.3, COLOR.a);
	SPECULAR = mix(0.5, 0.65, COLOR.a);
}
