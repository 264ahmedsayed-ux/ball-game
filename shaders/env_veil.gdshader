shader_type spatial;
// The light curtains that mark the edge of the flight lane (side walls + ceiling): faint hanging
// threads of light that brighten toward the deck. Additive, depth-write off. Balls bounce here.
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled;

uniform vec4 accent : source_color = vec4(0.75, 0.5, 1.0, 1.0);
uniform float strength = 0.3;

varying vec3 v_world;
varying float v_kind;   // 0 = side veil, 1 = ceiling

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_kind = UV.x;
}

void fragment() {
	float along = v_world.z;
	float lateral = v_kind < 0.5 ? v_world.y : v_world.x;
	float thread = pow(abs(sin(along * 1.3 + sin(lateral * 0.9) * 0.5)), 24.0);
	float thread2 = pow(abs(sin(along * 0.37 + 1.7)), 40.0);
	float tw = 0.65 + 0.35 * sin(TIME * 1.1 + along * 0.21);
	float h = v_kind < 0.5 ? clamp((v_world.y + 3.0) / 6.0, 0.0, 1.0) : 0.35;
	float base = v_kind < 0.5 ? pow(1.0 - h, 2.2) : 0.12;
	float dist = length(v_world - CAMERA_POSITION_WORLD);
	float fade = (1.0 - smoothstep(25.0, 90.0, dist)) * smoothstep(0.5, 4.0, dist);
	float a = (base * 0.55 + thread * 0.3 * (0.4 + base) + thread2 * 0.2) * tw * fade * strength;
	ALBEDO = accent.rgb * 1.6;
	ALPHA = clamp(a, 0.0, 1.0);
}
