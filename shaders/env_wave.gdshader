shader_type spatial;
// Tide Gallery wave bands: wide, low, flat ribbons of light with slow horizontal flow lines. Additive,
// no depth write. Mesh: x in [-1, 1] (long axis), z in [-0.5, 0.5]. Instance custom: x = seed.
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled;

uniform vec4 accent : source_color = vec4(0.3, 0.95, 0.85, 1.0);

varying float v_x;
varying float v_z;
varying float v_seed;

void vertex() {
	v_x = VERTEX.x;
	v_z = VERTEX.z;
	v_seed = INSTANCE_CUSTOM.x;
	VERTEX.y += sin(TIME * 0.8 + VERTEX.x * 5.0 + INSTANCE_CUSTOM.x * 6.28) * 0.012;
}

void fragment() {
	float flow = 0.5 + 0.5 * sin(v_x * 9.0 - TIME * 1.2 + v_seed * 12.0);
	float edge = smoothstep(1.0, 0.7, abs(v_x));
	float crest = smoothstep(0.5, 0.15, abs(v_z));
	ALBEDO = accent.rgb * (0.9 + 0.9 * flow);
	ALPHA = clamp((0.35 + 0.45 * flow) * edge * (0.4 + 0.6 * crest), 0.0, 1.0);
}
