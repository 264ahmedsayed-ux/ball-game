shader_type spatial;
// Suspended energy formations: each orb orbits its formation axis (computed here, so the CPU does
// nothing per frame). Additive, no depth write. Instance data: x = phase, y = orbit radius,
// z = angular speed, w = orb size (metres). The instance transform origin is the orbit centre.
render_mode unshaded, blend_add, depth_draw_never, cull_back, fog_disabled;

uniform vec4 accent : source_color = vec4(0.75, 0.5, 1.0, 1.0);
uniform float brightness = 1.25;

varying flat vec4 v_cd;

void vertex() {
	v_cd = INSTANCE_CUSTOM;
	float a = INSTANCE_CUSTOM.x + TIME * INSTANCE_CUSTOM.z;
	vec3 off = vec3(cos(a), sin(a * 1.7 + INSTANCE_CUSTOM.x) * 0.12, sin(a)) * INSTANCE_CUSTOM.y;
	VERTEX = VERTEX * INSTANCE_CUSTOM.w + off;
}

void fragment() {
	float ndv = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	float tw = 0.75 + 0.25 * sin(TIME * 2.0 + v_cd.x * 13.0);
	float core = pow(ndv, 1.5);
	ALBEDO = mix(accent.rgb * (0.7 + 0.5 * core), vec3(1.0, 0.97, 0.92), pow(core, 4.0) * 0.4) * brightness * tw;
	ALPHA = 0.35 + 0.65 * core;
}
