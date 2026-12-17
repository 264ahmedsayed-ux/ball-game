shader_type spatial;
// Ember Spark core: a white-hot centre, swirling molten bands and a glowing orange shell.
// Unshaded HDR colour so the scene glow turns it into a bright, soft star.
// Instance data: INSTANCE_CUSTOM = (age_scale, seed, 0, 0)
render_mode unshaded, fog_disabled;
#include "res://shaders/common.gdshaderinc"

varying flat vec4 v_cd;

void vertex() {
	v_cd = INSTANCE_CUSTOM;
}

void fragment() {
	vec3 n = normalize(NORMAL);
	vec3 v = normalize(VIEW);
	float ndv = clamp(dot(n, v), 0.0, 1.0);
	float t = TIME * 5.0 + v_cd.y * 20.0;
	vec2 sw = n.xy * 3.0 + vec2(sin(t * 0.7), cos(t * 0.9));
	float s1 = vnoise(sw * 1.5 + vec2(t * 0.6, -t * 0.4));
	float s2 = vnoise(sw * 3.7 - vec2(t * 1.1, t * 0.5));
	float swirl = s1 * 0.6 + s2 * 0.4;
	float hot = pow(ndv, 2.2);
	vec3 deep = vec3(0.85, 0.1, 0.02);
	vec3 mid = vec3(1.0, 0.45, 0.06);
	vec3 white = vec3(1.0, 0.95, 0.7);
	vec3 col = mix(deep, mid, smoothstep(0.2, 0.8, swirl * 0.7 + hot * 0.5));
	col = mix(col, white, smoothstep(0.5, 1.0, hot * (0.8 + 0.4 * swirl)));
	float shell = pow(1.0 - ndv, 3.0);
	col += vec3(1.0, 0.35, 0.05) * shell * 1.2;
	ALBEDO = col * (1.5 + 1.8 * hot);
}
