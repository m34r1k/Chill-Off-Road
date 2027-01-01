shader_type spatial;

// The dirt track. Rain darkens it, and where the soil can turn muddy (vertex
// alpha, 0..1) it soaks into the same dark mud as the muddy patches, in step
// with what the tyres feel (see World.surface_at_local).

uniform float wetness : hint_range(0.0, 1.0) = 0.0;
uniform vec3 mud_color : source_color = vec3(0.29, 0.21, 0.14);

vec3 srgb_to_linear(vec3 c) {
	return mix(pow((c + 0.055) / 1.055, vec3(2.4)), c / 12.92, lessThan(c, vec3(0.04045)));
}

void fragment() {
	vec3 dry = srgb_to_linear(COLOR.rgb);
	// Never lighter than it already is, so deep patches stay the darkest.
	vec3 soaked = mix(dry, min(dry, mud_color), wetness * COLOR.a * 0.8);
	float damp = mix(1.0, 0.7, wetness * (1.0 - COLOR.a * 0.7));
	ALBEDO = soaked * damp * damp;
	ROUGHNESS = mix(1.0, 0.4, wetness);
}
