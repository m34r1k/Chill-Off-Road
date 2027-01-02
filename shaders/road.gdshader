shader_type spatial;
render_mode depth_draw_never;

// The dirt track. Rain darkens it, and where the soil can turn muddy (vertex
// alpha, 0..1) it soaks into the same dark mud as the muddy patches, in step
// with what the tyres feel (see World.surface_at_local). UV.x is 1 on the track and runs
// out to 0 at its edge, where it crumbles away into the land.

uniform float wetness : hint_range(0.0, 1.0) = 0.0;
uniform vec3 mud_color : source_color = vec3(0.29, 0.21, 0.14);
uniform sampler2D grain : repeat_enable, filter_linear_mipmap_anisotropic;
uniform float chunk = 64.0;

varying vec2 place;

vec3 srgb_to_linear(vec3 c) {
	return mix(pow((c + 0.055) / 1.055, vec3(2.4)), c / 12.92, lessThan(c, vec3(0.04045)));
}

void vertex() {
	place = VERTEX.xz;
}

void fragment() {
	float broad = texture(grain, place / chunk * 4.0).r - 0.5;
	float fine = texture(grain, place / chunk * 19.0).r - 0.5;
	vec3 dry = srgb_to_linear(COLOR.rgb);
	// Never lighter than it already is, so deep patches stay the darkest.
	vec3 soaked = mix(dry, min(dry, mud_color), wetness * COLOR.a * 0.8);
	float damp = mix(1.0, 0.7, wetness * (1.0 - COLOR.a * 0.7));
	ALBEDO = soaked * damp * damp * (1.0 + broad * 0.14 + fine * 0.24);
	ROUGHNESS = mix(1.0, 0.4, wetness);
	ALPHA = smoothstep(0.15, 0.85, UV.x + (broad + fine) * 0.7 * (1.0 - UV.x));
}
