shader_type spatial;
// Energy ribbons strung between formations: additive, light pulses flowing along them.
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled;

uniform vec4 accent : source_color = vec4(0.4, 0.95, 0.9, 1.0);

varying float v_x;

void vertex() {
	v_x = VERTEX.x;
}

void fragment() {
	float flow = 0.5 + 0.5 * sin(v_x * 14.0 - TIME * 3.0);
	float edge = 1.0 - abs(v_x);
	ALBEDO = accent.rgb * (0.7 + 1.5 * flow * flow);
	ALPHA = clamp(0.35 + 0.65 * flow, 0.0, 1.0) * smoothstep(0.0, 0.12, edge);
}
