shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
// Streaks of rain that always face the camera, except inside the car: it's dry in there.

uniform vec4 color : source_color = vec4(0.75, 0.8, 0.9, 0.35);
uniform mat4 to_car = mat4(1.0);      // From the world to the car's space.

varying vec3 in_car;

void vertex() {
	vec3 side = normalize(cross(vec3(0.0, 1.0, 0.0), INV_VIEW_MATRIX[2].xyz));
	vec3 at = MODEL_MATRIX[3].xyz + side * VERTEX.x + vec3(0.0, VERTEX.y, 0.0);
	in_car = (to_car * vec4(at, 1.0)).xyz;
	VERTEX = (VIEW_MATRIX * vec4(at, 1.0)).xyz;
	MODELVIEW_MATRIX = mat4(1.0);
}

void fragment() {
	// The cabin: the windshield leans back, everything else is about straight.
	float front = mix(-0.75, -0.3, clamp((in_car.y - 0.4) / 0.55, 0.0, 1.0));
	if (abs(in_car.x) < 0.9 && in_car.y > -0.4 && in_car.y < 1.0 && in_car.z > front && in_car.z < 2.0) {
		discard;
	}
	ALBEDO = color.rgb;
	// Drops right in front of the eyes would only be big gray bars.
	ALPHA = color.a * smoothstep(0.6, 3.0, -VERTEX.z);
}
