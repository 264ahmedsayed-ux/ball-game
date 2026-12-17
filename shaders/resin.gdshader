shader_type spatial;
// Amber resin: thick translucent honey-gold with trapped bubbles and fossil flecks, a warm
// backlit core, slow drip-like flow streaks and a wet highlight. Transparent.
#include "res://shaders/common.gdshaderinc"

uniform vec4 amber : source_color = vec4(1.0, 0.55, 0.07, 1.0);
uniform vec4 deep : source_color = vec4(0.5, 0.17, 0.02, 1.0);

varying vec3 v_obj;
varying vec3 v_scale;
varying flat vec4 v_cd;

void vertex() {
	v_obj = VERTEX;
	v_scale = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	v_cd = INSTANCE_CUSTOM;
}

void fragment() {
	float flash = v_cd.z;
	vec2 size = v_scale.xy;
	vec2 p = v_obj.xy * size;
	float e = border_dist(v_obj, v_scale);

	// Colour depth: bright backlit core, darker brown toward the thick borders.
	float core = smoothstep(0.0, 0.9, e);
	float flow = vnoise(vec2(p.x * 2.6, p.y * 0.55 + TIME * 0.03)) * 0.6 + vnoise(vec2(p.x * 6.0, p.y * 1.4)) * 0.3;
	vec3 col = mix(deep.rgb, amber.rgb, clamp(core * 0.8 + flow * 0.45, 0.0, 1.0));

	// Trapped bubbles: one per 0.8 m cell, bright rim and a pin-point highlight.
	vec2 g = p * 1.25;
	vec2 gi = floor(g);
	vec2 gf = fract(g);
	float hr = h21(gi + 3.0);
	vec2 c = vec2(0.25 + 0.5 * h21(gi), 0.25 + 0.5 * h21(gi + 9.0));
	float rad = 0.05 + 0.13 * hr * hr;
	float present = step(0.35, h21(gi + 21.0));
	float bd = length(gf - c);
	float ring = (1.0 - smoothstep(rad - 0.015, rad, bd)) - (1.0 - smoothstep(rad - 0.05, rad - 0.03, bd));
	float spot = 1.0 - smoothstep(0.0, rad * 0.35, length(gf - c + vec2(-rad * 0.35, rad * 0.35)));
	float inside = 1.0 - smoothstep(rad - 0.02, rad, bd);

	// Fossil flecks: tiny dark slivers frozen in the resin.
	vec2 g2 = p * 1.9 + vec2(4.0, 1.0);
	vec2 g2i = floor(g2);
	vec2 g2f = fract(g2) - 0.5 - (vec2(h21(g2i), h21(g2i + 5.0)) - 0.5) * 0.5;
	float ang = h21(g2i + 2.0) * 3.14159;
	vec2 rv = vec2(cos(ang) * g2f.x + sin(ang) * g2f.y, -sin(ang) * g2f.x + cos(ang) * g2f.y);
	float fleck = (1.0 - smoothstep(0.02, 0.045, abs(rv.y))) * (1.0 - smoothstep(0.08, 0.14, abs(rv.x))) * step(0.7, h21(g2i + 13.0));

	// Wet highlight along the upper-left and a glossy edge lip.
	vec3 n = normalize(NORMAL);
	vec3 v = normalize(VIEW);
	float fres = pow(1.0 - clamp(dot(n, v), 0.0, 1.0), 2.5);
	float sheen = smoothstep(0.55, 1.0, 0.5 + 0.5 * sin((p.x * 0.9 - p.y * 1.2) * 1.4 + 0.5)) * 0.35;
	float lip = 1.0 - smoothstep(0.02, 0.09, e);
	float breath = 0.5 + 0.5 * sin(TIME * 1.6 + p.x * 0.4);

	vec3 albedo = col;
	albedo = mix(albedo, albedo * 0.3, fleck * 0.85);
	albedo = mix(albedo, vec3(1.0, 0.85, 0.5), ring * present * 0.7 + inside * present * 0.12);
	ALBEDO = albedo;
	ALPHA = clamp(mix(0.92, 0.7, core) - inside * present * 0.15 - fleck * 0.0 + lip * 0.1, 0.0, 1.0);
	ROUGHNESS = 0.08;
	SPECULAR = 0.9;
	EMISSION = amber.rgb * (0.38 + 0.38 * core + 0.1 * breath) * (0.7 + flow * 0.5)
		+ vec3(1.0, 0.85, 0.55) * (spot * present * 1.2 + sheen * 0.6 + lip * 0.5 + fres * 0.3)
		+ vec3(flash * 0.9);
}
