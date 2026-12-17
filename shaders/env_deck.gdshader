shader_type spatial;
// The flight deck: dark glossy glass with glowing rails, cross seams and a row of lantern
// diamonds. Pattern is in WORLD space, so it streams past the camera and sells the speed.
uniform vec4 deck_color : source_color = vec4(0.045, 0.035, 0.1, 1.0);
uniform vec4 accent : source_color = vec4(1.0, 0.6, 0.25, 1.0);
uniform float half_width = 7.0;

varying vec3 v_world;

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = v_world.xz;
	float ax = abs(p.x);
	float rail = (1.0 - smoothstep(0.03, 0.09, abs(ax - (half_width - 0.35)))) ;
	float rail_glow = exp(-abs(ax - (half_width - 0.35)) * 3.0) * 0.3;
	float seam_dist = (0.5 - abs(fract(p.y / 5.0) - 0.5)) * 5.0;
	float cross_seam = 1.0 - smoothstep(0.02, 0.07, seam_dist);
	cross_seam *= 1.0 - smoothstep(half_width * 0.35, half_width - 0.6, ax);
	vec2 dc = vec2(p.x, fract(p.y / 7.0 - 0.5) * 7.0 - 3.5);
	float diamond = 1.0 - smoothstep(0.55, 0.62, abs(dc.x) * 1.0 + abs(dc.y) * 0.55);
	float diamond_edge = diamond * smoothstep(0.38, 0.5, abs(dc.x) + abs(dc.y) * 0.55);
	float dash = step(0.5, fract(p.y / 2.0)) * (1.0 - smoothstep(0.03, 0.07, abs(ax - 2.6)));
	float fade = 1.0 - smoothstep(60.0, 110.0, length(v_world - CAMERA_POSITION_WORLD));
	ALBEDO = deck_color.rgb;
	ROUGHNESS = 0.18;
	METALLIC = 0.25;
	SPECULAR = 0.6;
	EMISSION = accent.rgb * (rail * 0.9 + rail_glow + cross_seam * 0.22 + diamond_edge * 0.8 + diamond * 0.05 + dash * 0.35) * fade;
}
