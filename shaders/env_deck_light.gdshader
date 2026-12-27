shader_type spatial;
// A thin film of key light added over the deck. The deck itself is almost black and self-lit, so a
// shadow on it would not show; the film goes dark in shadow and gives obstacles a grounded shape.
// Only drawn while shadows are on (High quality).
render_mode blend_add, depth_draw_never, ambient_light_disabled, specular_disabled, fog_disabled;

uniform vec4 film_color : source_color = vec4(0.36, 0.30, 0.46, 1.0);
uniform float strength = 0.42;

varying vec3 v_world;

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	// Gone before the shadow distance ends, so no edge shows where shadows stop.
	float fade = 1.0 - smoothstep(25.0, 48.0, length(v_world - CAMERA_POSITION_WORLD));
	ALBEDO = film_color.rgb * strength * fade;
}

void light() {
	if (LIGHT_IS_DIRECTIONAL) {
		DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * clamp(dot(NORMAL, LIGHT), 0.0, 1.0) / PI;
	}
}
