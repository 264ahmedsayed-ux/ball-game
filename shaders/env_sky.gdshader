shader_type sky;
// Star-Lantern sky: a deep gradient, drifting nebula bands, a field of twinkling stars and a vast
// lantern glow on the horizon where the lane leads. Cheap (2 noise octaves); the twinkle only runs
// in the camera pass, so the radiance cube map is not re-rendered every frame.
#include "res://shaders/common.gdshaderinc"

uniform vec4 top_color : source_color = vec4(0.05, 0.04, 0.13, 1.0);
uniform vec4 horizon_color : source_color = vec4(0.2, 0.1, 0.3, 1.0);
uniform vec4 nebula_color : source_color = vec4(0.7, 0.4, 1.0, 1.0);
uniform vec4 lantern_color : source_color = vec4(1.0, 0.6, 0.3, 1.0);
uniform float star_amount = 1.0;

void sky() {
	vec3 d = EYEDIR;
	float y = d.y;
	vec3 col = mix(horizon_color.rgb, top_color.rgb, smoothstep(-0.05, 0.75, y));
	col = mix(col, top_color.rgb * 0.45, smoothstep(0.0, -0.5, y));
	float u = atan(d.x, -d.z);
	vec2 q = vec2(u * 1.6, y * 2.6);
	float neb = vnoise(q + vec2(3.0, 1.0)) * 0.6 + vnoise(q * 2.4 + 9.0) * 0.4;
	float band = smoothstep(0.35, 0.8, neb) * smoothstep(-0.1, 0.35, y) * (1.0 - smoothstep(0.55, 0.95, y));
	col += nebula_color.rgb * band * 0.34;
	float aurora = pow(max(0.0, sin(u * 3.0 + y * 4.0 + neb * 3.0)), 6.0) * smoothstep(0.05, 0.4, y) * (1.0 - smoothstep(0.4, 0.8, y));
	col += nebula_color.rgb * aurora * 0.12;
	// stars
	vec2 sg = vec2(u * 38.0, y * 38.0);
	vec2 cell = floor(sg);
	vec2 f = fract(sg) - 0.5;
	float hs = h21(cell);
	float star = step(0.93, hs) * (1.0 - smoothstep(0.0, 0.17 + 0.1 * h21(cell + 4.0), length(f - (vec2(h21(cell + 1.0), h21(cell + 2.0)) - 0.5) * 0.5)));
	float twinkle = 1.0;
	if (!AT_CUBEMAP_PASS) {
		twinkle = 0.7 + 0.3 * sin(TIME * (1.0 + hs * 3.0) + hs * 60.0);
	}
	col += vec3(0.85, 0.9, 1.0) * star * twinkle * star_amount * smoothstep(-0.1, 0.25, y) * 1.6;
	// the lantern glow ahead
	vec3 fwd = normalize(vec3(0.0, 0.1, -1.0));
	float c = max(0.0, dot(d, fwd));
	float halo = pow(c, 18.0) * 0.55 + pow(c, 120.0) * 1.6 + pow(c, 700.0) * 3.5;
	float ang = atan(d.y - fwd.y, d.x - fwd.x);
	float rays = 0.8 + 0.2 * sin(ang * 14.0);
	col += lantern_color.rgb * halo * rays;
	COLOR = col;
}
